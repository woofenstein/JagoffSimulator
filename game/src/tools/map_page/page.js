// What the reader does with the map: drives, notes, the panel, and the mouse, touch and keys.

// --- Drives ---

const trip = { start: null, end: null, line: null, ends: null };

function say(words, why = "") {
	byId("drive-say").textContent = words;
	byId("drive-why").textContent = why;
	byId("drive-why").hidden = why === "";
}

function clearTrip() {
	Object.assign(trip, { start: null, end: null, line: null, ends: null });
	byId("drive-times").hidden = true;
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
		const cutOff = [start, end].filter((place) => !place.is_by_road).map((place) => place.name);
		say("No way by road from " + start.name + " to " + end.name,
			cutOff.length ? "No road reaches " + cutOff.join(" or ") + " on this map yet." : "Their roads are not joined to each other on this map yet.");
		return;
	}
	const line = driveLine(drive, data.pieces, roads, data.unit);
	const last = line.length - 2;
	const [first, second] = start.index < end.index ? [start, end] : [end, start];
	trip.line = new Path2D();
	addLine(trip.line, line, false);
	trip.ends = new Path2D();
	addLine(trip.ends, [first.at[0], first.at[1], line[0], line[1]], false);
	addLine(trip.ends, [second.at[0], second.at[1], line[last], line[last + 1]], false);
	say(start.name + " to " + end.name);
	byId("drive-normal").textContent = timeWords(drive[0]);
	byId("drive-least").textContent = timeWords(drive[1]);
	byId("drive-times").hidden = false;
}

// --- Notes ---

const KEPT_AS = "jagoff-simulator-map-notes-round-" + data.round;
let notebook = readNotes(readKept());
let openNote = null;
let isAdding = false;

// A browser may refuse to keep anything for a page opened from a file. The notes then last as long as the page.
function readKept() {
	try {
		return window.localStorage.getItem(KEPT_AS);
	} catch (error) {
		return null;
	}
}

function keepNotes() {
	try {
		window.localStorage.setItem(KEPT_AS, JSON.stringify(notebook));
	} catch (error) {
		// Nothing to be done, and nothing the reader needs to know.
	}
}

function listNotes() {
	const list = byId("notes-list");
	list.replaceChildren(...notebook.notes.map((note) => {
		const button = document.createElement("button");
		button.type = "button";
		const number = document.createElement("span");
		number.className = "number";
		number.textContent = note.number;
		const words = document.createElement("span");
		words.className = "words";
		words.textContent = note.text || "Nothing written yet";
		const where = document.createElement("span");
		where.className = "where";
		const place = noteWhere(note, data.grid, data.places);
		where.textContent = place[0].toUpperCase() + place.slice(1);
		button.append(number, words, where);
		button.addEventListener("click", () => {
			if (isNarrow()) foldPanel(true);
			byId("layer-notes").checked = true;
			readLayers();
			editNote(note);
			centerOn(note.x, note.y, Math.max(view.scale, 0.2));
		});
		const item = document.createElement("li");
		item.append(button);
		return item;
	}));
	byId("notes-none").hidden = notebook.notes.length > 0;
	byId("notes-copy").disabled = notebook.notes.length === 0;
	byId("notes-said").textContent = "";
}

function addNote(x, y) {
	if (x < LEFT || x > RIGHT || y < TOP || y > BOTTOM) return;
	const note = { number: notebook.next, x: Math.round(x), y: Math.round(y), text: "" };
	notebook.next += 1;
	notebook.notes.push(note);
	byId("layer-notes").checked = true;
	readLayers();
	keepNotes();
	listNotes();
	editNote(note);
}

function editNote(note) {
	openNote = note;
	byId("note").hidden = !note;
	if (note) {
		byId("note-title").textContent = "Note " + note.number;
		byId("note-text").value = note.text;
		placeNoteCard();
		byId("note-text").focus({ preventScroll: true });
	}
	redraw();
}

function deleteNote(note) {
	notebook.notes = notebook.notes.filter((other) => other !== note);
	keepNotes();
	listNotes();
	editNote(null);
}

// Beside its number, and always in full view. On a phone the style sheet puts it at the top.
function placeNoteCard() {
	if (!openNote || isNarrow()) return;
	const card = byId("note");
	const part = openPart();
	const [x, y] = toScreen(openNote.x, openNote.y);
	const isLeft = x + 20 + card.offsetWidth > part.right;
	const left = isLeft ? x - 20 - card.offsetWidth : x + 20;
	card.style.left = Math.min(Math.max(left, part.left + 4), Math.max(part.right - card.offsetWidth - 4, 4)) + "px";
	card.style.top = Math.min(Math.max(y - 30, part.top + 4), Math.max(part.bottom - card.offsetHeight - 4, 4)) + "px";
}

function setAdding(isOn) {
	isAdding = isOn;
	const button = byId("add-note");
	button.setAttribute("aria-pressed", String(isOn));
	button.textContent = isOn ? "Stop adding notes" : "Add a note";
	byId("adding").textContent = isOn ? press + " a spot on the map for each note." : "";
	byId("adding").hidden = !isOn;
	canvas.classList.toggle("is-for-notes", isOn);
}

async function copyNotes() {
	const text = notesText(notebook.notes, byId("when").textContent, data.grid, data.places);
	try {
		await navigator.clipboard.writeText(text);
		byId("notes-said").textContent = "Copied " + countWords(notebook.notes.length, "note", "notes") + ". Paste into the chat with the builder.";
	} catch (error) {
		byId("copy").hidden = false;
		const box = byId("copy-text");
		box.value = text;
		box.focus();
		box.select();
	}
}

// --- Things to check ---

function listChecks() {
	const { wrong, accepted, notes, passed, later } = data.checks;
	const holder = byId("checks");
	const total = (groups) => groups.reduce((sum, group) => sum + group.entries.length, 0);
	const make = (tag, text) => {
		const element = document.createElement(tag);
		if (text !== undefined) element.textContent = text;
		return element;
	};
	const listOf = (entries) => {
		const list = make("ul");
		for (const entry of entries) {
			const item = make("li", entry.text);
			if (entry.reason) item.append(make("p", "Left as it is because: " + entry.reason));
			if (entry.at) {
				const button = make("button", "Show on the map");
				button.type = "button";
				button.addEventListener("click", () => show(...entry.at));
				item.append(document.createElement("br"), button);
			}
			list.append(item);
		}
		return list;
	};
	const fold = (title, content, isOpen) => {
		const details = make("details");
		details.open = isOpen;
		details.append(make("summary", title), content);
		return details;
	};
	const addGroups = (groups) => {
		for (const group of groups) holder.append(fold(group.title + ": " + countWords(group.entries.length, "problem", "problems"), listOf(group.entries), group.entries.length < 4));
	};

	const looked = wrong.length + passed.length + accepted.filter((group) => !wrong.some((other) => other.title === group.title)).length;
	if (looked === 0) {
		byId("checks-sum").textContent = "The map was not checked for this drawing.";
	} else if (wrong.length === 0) {
		byId("checks-sum").textContent = "Nothing is wrong that the builder's " + looked + " checks can find.";
	} else {
		byId("checks-sum").textContent = "The builder's checks found " + countWords(total(wrong), "problem", "problems") + ". Each line says what should be true of the map.";
	}
	addGroups(wrong);
	if (accepted.length) {
		holder.append(make("h3", "Known, and left as they are"));
		addGroups(accepted);
	}
	if (notes.length) {
		holder.append(make("h3", "Worth knowing, not wrong"));
		holder.append(fold(countWords(notes.length, "remark", "remarks"), listOf(notes), notes.length < 4));
	}
	if (passed.length) holder.append(fold("What was checked and is right (" + passed.length + ")", listOf(passed.map((text) => ({ text }))), false));
	if (later.length) holder.append(fold("Not checked until a later round (" + later.length + ")", listOf(later.map((text) => ({ text }))), false));
}

// --- Panel and layers ---

function foldPanel(isFolded) {
	byId("panel").classList.toggle("is-open", !isFolded);
	byId("panel-body").hidden = isFolded;
	const button = byId("panel-fold");
	button.setAttribute("aria-expanded", String(!isFolded));
	button.textContent = isFolded ? "Notes, checks and legend" : "Hide the panel";
	if (size.width) fitWindow();
}

function readLayers() {
	for (const box of document.querySelectorAll("#layers input")) layers[box.id.replace("layer-", "")] = box.checked;
	redraw();
}

// Leaves out of the legend what is not on this map.
function trimLegend() {
	const there = new Set(data.areas.map((area) => area.level));
	for (const road of data.roads) {
		there.add(road.kind);
		for (const span of road.spans) there.add(span.kind);
	}
	if (links.length) there.add("incline");
	if (contours.length) there.add("contours");
	for (const place of data.places) {
		if (place.is_stop) there.add(place.is_by_road ? "stop" : "stranded");
		else if (!spanNames.has(place.name)) there.add("landmark");
	}
	for (const item of document.querySelectorAll("#legend li[data-kind]")) item.hidden = !there.has(item.dataset.kind);
}

// --- Mouse, touch and keys ---

const pointers = new Map();    // those that are down: id -> [x, y]
let pressed = null;    // the press that may turn out to be a click

canvas.addEventListener("pointerdown", (event) => {
	if (event.button !== 0) return;
	canvas.setPointerCapture(event.pointerId);
	canvas.focus({ preventScroll: true });
	pointers.set(event.pointerId, [event.clientX, event.clientY]);
	if (pointers.size === 1) pressed = { x: event.clientX, y: event.clientY, isShift: event.shiftKey, isClick: true };
	else if (pressed) pressed.isClick = false;
});

// A browser moves the focus to the canvas after the press, and so out of the note a tap has just opened.
canvas.addEventListener("mousedown", (event) => event.preventDefault());

canvas.addEventListener("pointermove", (event) => {
	const before = pointers.get(event.pointerId);
	if (!before) return;
	const now = [event.clientX, event.clientY];
	if (pointers.size === 1) {
		if (pressed.isClick && Math.hypot(now[0] - pressed.x, now[1] - pressed.y) < DRAG_FROM) return;
		pressed.isClick = false;
		canvas.classList.add("is-dragged");
		view.x -= (now[0] - before[0]) / view.scale;
		view.y -= (now[1] - before[1]) / view.scale;
		holdView();
	} else {
		const other = [...pointers].find(([id]) => id !== event.pointerId)[1];
		const gap = (a) => Math.max(Math.hypot(a[0] - other[0], a[1] - other[1]), 10);
		view.x -= (now[0] - before[0]) / 2 / view.scale;
		view.y -= (now[1] - before[1]) / 2 / view.scale;
		zoomAt((now[0] + other[0]) / 2, (now[1] + other[1]) / 2, gap(now) / gap(before));
	}
	pointers.set(event.pointerId, now);
	redraw();
});

function release(event) {
	if (!pointers.delete(event.pointerId)) return;
	canvas.classList.remove("is-dragged");
	if (pointers.size === 0 && pressed) {
		if (pressed.isClick && event.type === "pointerup") click(pressed.x, pressed.y, pressed.isShift);
		pressed = null;
	}
}
canvas.addEventListener("pointerup", release);
canvas.addEventListener("pointercancel", release);

function click(x, y, isShift) {
	shown = null;
	const [wx, wy] = toWorld(x, y);
	const reach = isTouch ? 22 : 14;
	const hit = layers.notes && !isShift && notebook.notes.findLast((note) => {
		const [nx, ny] = toScreen(note.x, note.y);
		return Math.hypot(nx - x, ny - y) <= reach;
	});
	if (hit) {
		editNote(hit);
	} else if (isShift || isAdding) {
		addNote(wx, wy);
	} else {
		editNote(null);
		pickStop(wx, wy);
	}
	redraw();
}

canvas.addEventListener("wheel", (event) => {
	event.preventDefault();
	const lines = event.deltaMode === 1 ? 33 : event.deltaMode === 2 ? 400 : 1;
	const turn = Math.min(Math.max(event.deltaY * lines, -240), 240);
	zoomAt(event.clientX, event.clientY, Math.exp(-turn * (event.ctrlKey ? 0.008 : 0.0018)));
}, { passive: false });

canvas.addEventListener("keydown", (event) => {
	const move = { ArrowLeft: [-1, 0], ArrowRight: [1, 0], ArrowUp: [0, -1], ArrowDown: [0, 1] }[event.key];
	if (event.ctrlKey || event.metaKey || event.altKey) return;
	if (move) {
		view.x += (move[0] * 90) / view.scale;
		view.y += (move[1] * 90) / view.scale;
		holdView();
		redraw();
	} else if (event.key === "+" || event.key === "=") zoomMiddle(1.4);
	else if (event.key === "-") zoomMiddle(1 / 1.4);
	else if (event.key === "0") showAll();
	else return;
	event.preventDefault();
});

document.addEventListener("keydown", (event) => {
	if (event.key !== "Escape") return;
	if (!byId("copy").hidden) byId("copy").hidden = true;
	else if (openNote) editNote(null);
	else if (isAdding) setAdding(false);
	else clearTrip();
});

byId("zoom-in").addEventListener("click", () => zoomMiddle(1.6));
byId("zoom-out").addEventListener("click", () => zoomMiddle(1 / 1.6));
byId("zoom-all").addEventListener("click", showAll);
byId("add-note").addEventListener("click", () => setAdding(!isAdding));
byId("drive-clear").addEventListener("click", clearTrip);
byId("note-text").addEventListener("input", (event) => {
	if (!openNote) return;
	openNote.text = event.target.value;
	keepNotes();
	listNotes();
});
byId("note-done").addEventListener("click", () => editNote(null));
byId("note-delete").addEventListener("click", () => deleteNote(openNote));
byId("notes-copy").addEventListener("click", copyNotes);
byId("copy-close").addEventListener("click", () => { byId("copy").hidden = true; });
byId("panel-fold").addEventListener("click", () => foldPanel(byId("panel").classList.contains("is-open")));
byId("layers").addEventListener("change", readLayers);
window.addEventListener("resize", fitWindow);

// --- Start ---

if (isTouch) byId("how").textContent = "Tap two places to see the drive between them. Use Add a note, then tap a spot, to say what is wrong there.";
trimLegend();
listChecks();
listNotes();
readLayers();
clearTrip();
foldPanel(window.innerWidth <= 760);
fitWindow();
if (isNarrow()) centerOn(0, 0, wholeScale() * 2.2);    // the city, from the Point: the whole map is small on a phone
else showAll();
