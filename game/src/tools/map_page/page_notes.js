// The reader's notes: the card they are written in, the list in the panel, and keeping them in the browser. How the
// notebooks of two tabs are made one is in page_notebook.js.

const KEPT_AS = "jagoff-simulator-map-notes-round-" + data.round;
const UNREAD_AS = KEPT_AS + "-unread";
const TAB = newId();
const WILL_NOT_KEEP = "This browser will not keep your notes. Copy them before you close the page.";
let notebook = { next: 1, notes: [] };
let openNote = null;
let deleted = null;    // the id of the last note deleted, while it can be brought back
let isAdding = false;
let isKept = true;    // whether the browser has all the notes
let hasUnread = false;    // whether it has some that could not be read

const notesNow = () => notebook.notes.filter((note) => !note.isGone);

// --- Keeping them ---

// Takes in what other tabs have kept, and keeps what they have not. A browser may refuse to keep anything for a page
// opened from a file. The notes then last as long as the page.
function shareNotes() {
	const before = notebookText(notebook);
	try {
		const store = window.localStorage;
		const text = store.getItem(KEPT_AS);
		const kept = readNotebook(text);
		hasUnread = kept.isDamaged || store.getItem(UNREAD_AS) !== null;
		notebook = joinNotebooks(notebook, kept);
		if (kept.isDamaged) putAside(store, text);
		if (notebook.notes.length && notebookText(notebook) !== text) store.setItem(KEPT_AS, notebookText(notebook));
		isKept = true;
	} catch (error) {
		isKept = false;
	}
	sayHowKept();
	if (notebookText(notebook) !== before) showNotes();
}

// Under a key of its own, so that the next write does not go over it.
function putAside(store, text) {
	for (let i = 1; ; i++) {
		const key = i === 1 ? UNREAD_AS : UNREAD_AS + "-" + i;
		const there = store.getItem(key);
		if (there === text) return;
		if (there !== null) continue;
		store.setItem(key, text);
		return;
	}
}

function sayHowKept() {
	const lines = [];
	if (!isKept) lines.push(WILL_NOT_KEEP);
	if (hasUnread) lines.push("Older notes in this browser could not be read. They were not deleted: ask the builder to look at them.");
	const line = byId("notes-warning");
	if (line.textContent !== lines.join(" ")) line.textContent = lines.join(" ");
	line.hidden = lines.length === 0;
	// On the card too, as the panel may be folded.
	const onCard = byId("note-warning");
	if (onCard.hidden === isKept) return;
	onCard.hidden = isKept;
	onCard.textContent = isKept ? "" : WILL_NOT_KEEP;
	if (openNote && isNarrow()) moveOutOfCard(openNote);    // the card has grown
	redraw();
}

// --- Changing them ---

function writeNote(note, change) {
	const changed = changedNote(note, change, TAB);
	notebook = { ...notebook, notes: notebook.notes.map((other) => (other.id === note.id ? changed : other)) };
	if (openNote && openNote.id === note.id) openNote = changed;
	showNotes();
	shareNotes();
}

function addNote(x, y) {
	if (x < LEFT || x > RIGHT || y < TOP || y > BOTTOM) return;
	shareNotes();    // so that its number is one that no other tab has given
	const note = { id: newId(), number: notebook.next, x: Math.round(x), y: Math.round(y), text: "", isGone: false, turns: { [TAB]: 1 } };
	notebook = { next: notebook.next + 1, notes: [...notebook.notes, note] };
	byId("layer-notes").checked = true;
	readLayers();
	showNotes();
	editNote(note);
	shareNotes();
}

function deleteNote({ id }) {
	shareNotes();
	const note = notebook.notes.find((other) => other.id === id);
	if (note.isGone) return;
	editNote(null);
	offerUndo(note, "");
	writeNote(note, { isGone: true });
}

function offerUndo(note, where) {
	deleted = note.text.trim() === "" ? null : note.id;
	byId("notes-undo").hidden = !deleted;
	byId("notes-undo-say").textContent = deleted ? "Note " + note.number + " was deleted" + where + "." : "";
}

function endUndo() {
	deleted = null;
	byId("notes-undo").hidden = true;
}

function undoDelete() {
	const wanted = deleted;
	shareNotes();
	if (!wanted || deleted !== wanted) return;    // another tab has brought it back, or has deleted another since
	writeNote(notebook.notes.find((note) => note.id === wanted), { isGone: false });
}

// --- Showing them ---

// Brings the list, the map and the open card in line with the notebook.
function showNotes() {
	if (openNote) {
		const now = notebook.notes.find((note) => note.id === openNote.id);
		if (now.isGone) {
			offerUndo(now, " in another tab");
			editNote(null);
		} else {
			openNote = now;
			fillCard();
		}
	}
	if (deleted && notesNow().some((note) => note.id === deleted)) endUndo();
	listNotes();
	redraw();
}

function listNotes() {
	const notes = notesNow();
	byId("notes-list").replaceChildren(...notes.map((note) => {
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
		where.textContent = capital(noteWhere(note, data.grid, namedThings, namedStreets()));
		button.append(number, words, where);
		button.addEventListener("click", () => {
			if (isNarrow()) foldPanel(true);
			byId("layer-notes").checked = true;
			readLayers();
			centerOn(note.x, note.y, Math.max(view.scale, 0.2));
			editNote(note);
		});
		const item = document.createElement("li");
		item.append(button);
		return item;
	}));
	byId("notes-none").hidden = notes.length > 0;
	byId("notes-copy").disabled = notes.length === 0;
	byId("notes-said").textContent = "";
}

function editNote(note) {
	openNote = note;
	byId("note").hidden = !note;
	if (note) {
		fillCard();
		placeNoteCard();
		if (isNarrow()) moveOutOfCard(note);
		const box = byId("note-text");
		box.focus({ preventScroll: true });
		box.setSelectionRange(box.value.length, box.value.length);
	}
	redraw();
}

// Keeps the cursor where it is, as the note may be open and being typed in.
function fillCard() {
	byId("note-title").textContent = "Note " + openNote.number;
	const box = byId("note-text");
	if (box.value === openNote.text) return;
	const cursor = [box.selectionStart, box.selectionEnd];
	box.value = openNote.text;
	box.setSelectionRange(...cursor);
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

// On a phone the card is across the top, and the keys come up over the lower half. The note's place goes
// between the two, unless it is there already.
function moveOutOfCard(note) {
	const card = byId("note");
	const top = card.offsetTop + card.offsetHeight + 30;
	const [x, y] = toScreen(note.x, note.y);
	if (y < top || y > Math.max(size.height / 2, top + 30)) view.y = note.y - (top + 10) / view.scale;
	if (x < RULER.left + 14 || x > size.width - 14) view.x = note.x - size.width / 2 / view.scale;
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
	const text = notesText(notesNow(), byId("when").textContent, data.grid, namedThings, namedStreets());
	try {
		await navigator.clipboard.writeText(text);
		byId("notes-said").textContent = "Copied " + countWords(notesNow().length, "note", "notes") + ". Paste into the chat with the builder.";
	} catch (error) {
		byId("notes-said").textContent = "";
		byId("copy").hidden = false;
		const box = byId("copy-text");
		box.value = text;
		box.focus();
		box.select();
	}
}
