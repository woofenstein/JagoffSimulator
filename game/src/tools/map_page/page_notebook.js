// The notes as they are kept, and how two sets of them are made one. The page may be open in several tabs, and
// each writes the whole notebook, so each takes in what the others wrote before it writes. Nothing here touches
// the document or the store.
//
// A notebook is {next, notes}. A note is {id, number, x, y, text, isGone, turns}. `turns` says how many changes of
// each tab are in it, so that of two copies it is known whether one follows from the other or both were changed
// apart. A deleted note stays in the notebook as one that `isGone`, so that no other tab brings it back by itself,
// and with its words, so that whichever tab is asked to bring it back has them all.

function newId() {
	// In the order they were made, as far as a clock can say.
	return Date.now().toString(36).padStart(9, "0") + "-" + Math.random().toString(36).slice(2, 8);
}

// What a kept text holds. `isDamaged` says that some of it, or all, could not be made sense of.
function readNotebook(text) {
	const empty = { next: 1, notes: [], isDamaged: text !== null };
	let read = null;
	try {
		read = JSON.parse(text);
	} catch (error) {
		return empty;
	}
	if (!read || !Array.isArray(read.notes)) return empty;
	const whole = read.notes.filter((note) => note && Number.isInteger(note.number) && Number.isFinite(note.x)
		&& Number.isFinite(note.y) && typeof note.text === "string");
	const notes = whole.map((note) => ({
		// An earlier page kept its notes without an id and turns.
		id: typeof note.id === "string" ? note.id : `0-${note.number}-${note.x}-${note.y}`,
		number: note.number, x: note.x, y: note.y, text: note.text, isGone: note.isGone === true,
		turns: Object.fromEntries(Object.entries(note.turns || {}).filter(([, count]) => Number.isInteger(count))),
	}));
	return { ...numbered(Number.isInteger(read.next) ? read.next : 1, notes), isDamaged: whole.length < read.notes.length };
}

// The same text for the same notebook in every tab, or they would go on writing over each other.
function notebookText({ next, notes }) {
	const inOrder = (turns) => Object.fromEntries(Object.entries(turns).sort(([a], [b]) => (a < b ? -1 : 1)));
	return JSON.stringify({ next, notes: notes.map(({ id, number, x, y, text, isGone, turns }) => ({ id, number, x, y, text, isGone, turns: inOrder(turns) })) });
}

function changedNote(note, change, tab) {
	return { ...note, ...change, turns: { ...note.turns, [tab]: (note.turns[tab] || 0) + 1 } };
}

// Two notebooks in one, the same whichever of them is given first.
function joinNotebooks(one, other) {
	const all = new Map(one.notes.map((note) => [note.id, note]));
	for (const note of other.notes) all.set(note.id, all.has(note.id) ? joinNotes(all.get(note.id), note) : note);
	return numbered(Math.max(one.next, other.next), [...all.values()]);
}

function joinNotes(one, other) {
	const isAhead = (a, b) => Object.keys(a.turns).some((tab) => a.turns[tab] > (b.turns[tab] || 0));
	const turns = { ...one.turns };
	for (const tab of Object.keys(other.turns)) turns[tab] = Math.max(turns[tab] || 0, other.turns[tab]);
	const number = Math.max(one.number, other.number);
	if (isAhead(one, other) !== isAhead(other, one)) return { ...(isAhead(one, other) ? one : other), number, turns };
	// Changed apart. No words are dropped, but a deleted note stays deleted.
	return { ...one, number, turns, isGone: one.isGone || other.isGone, text: joinTexts(one.text, other.text) };
}

function joinTexts(one, other) {
	const [first, second] = [one, other].sort();
	if (first.includes(second)) return first;
	if (second.includes(first)) return second;
	return first + "\n" + second;
}

// The notes in order. When two were given one number, by two tabs at once, the later gets a new one.
function numbered(next, notes) {
	const byAge = [...notes].sort((a, b) => (a.id < b.id ? -1 : 1));
	let free = Math.max(1, next, ...notes.map((note) => note.number + 1));
	const taken = new Set();
	const out = byAge.map((note) => {
		const isTaken = taken.has(note.number);
		taken.add(note.number);
		if (!isTaken || note.isGone) return note;
		free += 1;
		return { ...note, number: free - 1 };
	});
	return { next: free, notes: out.sort((a, b) => a.number - b.number || (a.id < b.id ? -1 : 1)) };
}
