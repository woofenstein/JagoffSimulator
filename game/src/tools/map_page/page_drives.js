// The drives: between two places the reader picks, and those the map file has a time for.

// `line` is the way driven, `ends` joins it to its two places, and `by` says which roads it keeps to, if not any.
const trip = { start: null, end: null, by: "", line: null, ends: null };

function say(words, why = "") {
	byId("drive-say").textContent = words;
	byId("drive-why").textContent = why;
	byId("drive-why").hidden = why === "";
}

function clearTrip() {
	Object.assign(trip, { start: null, end: null, by: "", line: null, ends: null });
	byId("drive-times").hidden = true;
	byId("drive-limited").hidden = true;
	byId("drive-clear").hidden = true;
	say(press + " a place to start a drive.");
	redraw();
}

function pickStop(x, y) {
	const place = nearestOf(stops, x, y);
	if (!place) {
		say("There are no places on this map to drive between.");
		return;
	}
	if (!trip.start || trip.end) {
		clearTrip();
		trip.start = place;
		byId("drive-clear").hidden = false;
		say("From " + place.name, "Now " + press.toLowerCase() + " the place to drive to.");
	} else if (place === trip.start) {
		say("From " + place.name, "That is " + place.name + " again. " + press + " a different place to drive to.");
	} else {
		trip.end = place;
		finishTrip();
	}
	redraw();
}

function finishTrip() {
	const { start, end } = trip;
	const drive = data.drives[driveIndex(start.index, end.index, stops.length)];
	if (!drive) {
		sayNoWay();
		return;
	}
	say(start.name + " to " + end.name);
	showDrive(drive, ...(start.index < end.index ? [start, end] : [end, start]));
	listLimited();
}

function sayNoWay() {
	const { start, end, by } = trip;
	const cutOff = [start, end].filter((place) => !place.is_by_road).map((place) => place.name);
	say("No way " + (by || "by road") + " from " + start.name + " to " + end.name,
		cutOff.length ? "No road reaches " + cutOff.join(" or ") + " on this map yet."
			: by ? "Roads of that kind do not run all the way between them on this map yet."
			: "Their roads are not joined to each other on this map yet.");
}

// Puts a drive on the map and its times on the card. It is held as driven from `first` to `last`.
function showDrive(drive, first, last) {
	const line = driveLine(drive, data.pieces, roads, data.unit);
	const end = line.length - 2;
	trip.line = new Path2D();
	addLine(trip.line, line, false);
	trip.ends = new Path2D();
	addLine(trip.ends, [first.at[0], first.at[1], line[0], line[1]], false);
	addLine(trip.ends, [last.at[0], last.at[1], line[end], line[end + 1]], false);
	byId("drive-normal").textContent = timeWords(drive[0]);
	byId("drive-least").textContent = timeWords(drive[1]);
	byId("drive-times").hidden = false;
	return line;
}

// Under the quickest drive, the times between the same two places by the roads that a drive aimed for keeps to.
function listLimited() {
	const ends = [trip.start.number, trip.end.number];
	const limited = data.targets.filter((target) => target.by && ends.includes(target.from) && ends.includes(target.to));
	byId("drive-limited").replaceChildren(...limited.map((target) => {
		const row = document.createElement("div");
		const by = document.createElement("dt");
		by.textContent = capital(target.by);
		const time = document.createElement("dd");
		time.textContent = target.drive ? timeWords(target.drive[0]) : "no way";
		row.append(by, time);
		return row;
	}));
	byId("drive-limited").hidden = limited.length === 0;
}

// --- Drives aimed for ---

function listTargets() {
	byId("targets").hidden = data.targets.length === 0;
	byId("targets-list").replaceChildren(...data.targets.map((target) => {
		const [start, end] = [data.places[target.from], data.places[target.to]];
		const button = document.createElement("button");
		button.type = "button";
		const line = (className, text) => {
			const span = document.createElement("span");
			span.className = className;
			span.textContent = text;
			button.append(span);
		};
		line("words", start.name + " to " + end.name);
		line("time", target.drive ? [timeWords(target.drive[0]), target.by].join(" ").trim() : "No way " + (target.by || "by road"));
		line("where", "I aimed for " + target.asked);
		button.addEventListener("click", () => showTarget(target));
		const item = document.createElement("li");
		item.append(button);
		return item;
	}));
}

function showTarget(target) {
	if (isNarrow()) foldPanel(true);
	editNote(null);
	shown = null;
	clearTrip();
	Object.assign(trip, { start: data.places[target.from], end: data.places[target.to], by: target.by });
	byId("drive-clear").hidden = false;
	const { start, end } = trip;
	if (target.drive) {
		say(start.name + " to " + end.name, (target.by ? capital(target.by) + ". " : "") + "I aimed for " + target.asked + ".");
		bringIntoView([...showDrive(target.drive, start, end), ...start.at, ...end.at]);
	} else {
		sayNoWay();
		bringIntoView([...start.at, ...end.at]);
	}
}

// Moves the map, and shows more of it when need be, so that all these points are clear of the card.
function bringIntoView(line) {
	const card = byId("drive");
	const part = openPart();
	const [cardRight, cardBottom] = [card.offsetLeft + card.offsetWidth, card.offsetTop + card.offsetHeight];
	const box = boxOf(line);
	const [left, top] = toScreen(box[0], box[1]);
	const [right, bottom] = toScreen(box[2], box[3]);
	const isInside = left > part.left + 20 && top > part.top + 20 && right < part.right - 20 && bottom < part.bottom - 20;
	if (isInside && (left > cardRight || top > cardBottom)) return;
	if (isNarrow()) part.top = cardBottom;
	else part.left = cardRight;
	const room = [part.right - part.left - 60, part.bottom - part.top - 60].map((pixels) => Math.max(pixels, 40));
	const scale = Math.min(view.scale, room[0] / Math.max(box[2] - box[0], 1), room[1] / Math.max(box[3] - box[1], 1));
	centerOn((box[0] + box[2]) / 2, (box[1] + box[3]) / 2, scale, part);
}
