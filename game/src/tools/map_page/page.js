// What the reader does with the map: the panel, and the mouse, touch and keys. The notes are in page_notes.js and the
// drives in page_drives.js.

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
	const before = [layers.streets, layers.foot_ways];
	for (const box of document.querySelectorAll("#layers input")) layers[box.id.replace("layer-", "")] = box.checked;
	if (before[0] !== layers.streets || before[1] !== layers.foot_ways) {
		trimLegend();
		listNotes();    // a note may be near a side street
	}
	redraw();
}

// Nothing is said of side streets, steps and paths on a map that has none.
function trimStreets() {
	byId("switch-streets").hidden = byId("drive-streets").hidden = sideStreets.length === 0;
	byId("switch-foot_ways").hidden = footWays.length === 0;
}

// Draws the landmarks of the legend as the map does.
function drawLegend() {
	for (const item of document.querySelectorAll("#legend li[data-kind]")) {
		const { kind } = item.dataset;
		if (!(kind in SIGNS || kind in GROUND_LOOKS)) continue;
		const drawing = item.querySelector("svg");
		for (const attributes of lookAsPaths(kind)) {
			const path = document.createElementNS(drawing.namespaceURI, "path");
			for (const [name, value] of Object.entries(attributes)) path.setAttribute(name, value);
			drawing.append(path);
		}
	}
}

// Leaves out of the legend what is not on this map, and the side streets, steps and paths while they are switched off.
function trimLegend() {
	const there = new Set(data.areas.map((area) => area.level));
	for (const road of data.roads) {
		there.add(road.kind);
		for (const span of road.spans) there.add(span.kind);
	}
	for (const ground of data.grounds) {
		if (ground.has_woods) there.add("woods");
		if (!ground.has_woods || ground.open.length) there.add(ground.kind);
	}
	for (const landmark of data.landmarks) there.add(landmark.kind);
	if (layers.streets && sideStreets.length) there.add("street");
	if (layers.foot_ways) footWays.forEach(({ kind }) => there.add(kind));
	if (links.length) there.add("incline");
	if (contours.length) there.add("contours");
	for (const place of data.places) {
		if (place.is_stop) there.add(place.is_by_road ? "stop" : "stranded");
		else if (!spanNames.has(place.name)) there.add("landmark");
	}
	for (const item of document.querySelectorAll("#legend li[data-kind]")) item.hidden = !there.has(item.dataset.kind);
}

// --- Mouse, touch and keys ---

// A press on the map puts the keys there too, and that needs no frame round it. The keys bring it back.
document.addEventListener("keydown", (event) => {
	if (!["Shift", "Control", "Alt", "Meta"].includes(event.key)) canvas.classList.remove("is-pressed");
}, true);

const pointers = new Map();    // those that are down: id -> [x, y]
let pressed = null;    // the press that may turn out to be a click

canvas.addEventListener("pointerdown", (event) => {
	if (event.button !== 0) return;
	canvas.setPointerCapture(event.pointerId);
	canvas.classList.add("is-pressed");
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
	const hit = layers.notes && !isShift && notesNow().findLast((note) => {
		const [nx, ny] = toScreen(note.x, note.y);
		return Math.hypot(nx - x, ny - y) <= reach;
	});
	if (hit) {
		editNote(hit);
	} else if (isShift || isAdding) {
		addNote(wx, wy);
	} else if (openNote) {
		editNote(null);
	} else {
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

byId("zoom-in").addEventListener("click", () => zoomMiddle(ZOOM_STEP));
byId("zoom-out").addEventListener("click", () => zoomMiddle(1 / ZOOM_STEP));
byId("zoom-all").addEventListener("click", showAll);
byId("add-note").addEventListener("click", () => setAdding(!isAdding));
byId("drive-clear").addEventListener("click", clearTrip);
byId("note-text").addEventListener("input", (event) => {
	if (!openNote) return;
	writeNote(openNote, { text: event.target.value });
});
byId("note-done").addEventListener("click", () => editNote(null));
byId("note-delete").addEventListener("click", () => deleteNote(openNote));
byId("notes-undo-do").addEventListener("click", undoDelete);
byId("notes-copy").addEventListener("click", copyNotes);
byId("copy-close").addEventListener("click", () => { byId("copy").hidden = true; });
byId("panel-fold").addEventListener("click", () => foldPanel(byId("panel").classList.contains("is-open")));
byId("layers").addEventListener("change", readLayers);
window.addEventListener("resize", fitWindow);
window.addEventListener("storage", (event) => {
	if (event.key === KEPT_AS || event.key === null) shareNotes();
});
// A browser may let a tab in the background sleep, and not tell it all it missed.
window.addEventListener("focus", shareNotes);
document.addEventListener("visibilitychange", shareNotes);

// --- Start ---

if (isTouch) byId("how").textContent = "Tap two places to see the drive between them. Use Add a note, then tap a spot, to say what is wrong there.";
drawLegend();
trimStreets();
listTargets();
listChecks();
readLayers();
shareNotes();
clearTrip();
foldPanel(window.innerWidth <= 760);
fitWindow();
if (isNarrow()) centerOn(0, 0, wholeScale() * 2.2);    // the city, from the Point: the whole map is small on a phone
else showAll();
