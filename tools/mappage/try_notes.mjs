// The notes: that none is ever lost without a word. Run by try_page.mjs.

import assert from "assert/strict";
import { Store, openPage } from "./stand_in.mjs";

const WILL_NOT_KEEP = "This browser will not keep your notes. Copy them before you close the page.";

// The notes as the panel lists them: "1 the words".
const listed = (page) => page.elements["notes-list"].children.map((item) => item.children[0].children.slice(0, 2).map((part) => part.textContent).join(" "));
const warning = (page) => (page.elements["notes-warning"]?.hidden === false ? page.elements["notes-warning"].textContent : "");
const undoLine = (page) => (page.elements["notes-undo"]?.hidden === false ? page.elements["notes-undo-say"].textContent : "");
const isOpen = (page) => !page.elements.note.hidden;
const title = (page) => page.elements["note-title"].textContent;
const keyOf = (page) => page.run("KEPT_AS");

// A place on the map, another for each `n`, clear of the panel and the cards.
let made = 0;
const spot = (n) => [400 + 45 * (n % 5), 250 + 45 * Math.floor(n / 5)];

function add(page, text) {
	page.click(...spot(made), { shiftKey: true });
	made = (made + 1) % 25;
	if (text) page.type("note-text", text);
}

function openFromList(page, i) {
	page.elements["notes-list"].children[i].children[0].fire("click");
	page.draw();
}

function deleteFromList(page, i) {
	openFromList(page, i);
	page.press("note-delete");
}

export function noteChecks(file) {
	const twoTabs = (store = new Store()) => {
		made = 0;
		return [openPage(file, { store }), openPage(file, { store }), store];
	};
	return {
		"notes are listed, kept over a reload, and their numbers never given twice": () => {
			const [a, , store] = twoTabs();
			add(a, "too far <b>north</b>\n\"second\" line");
			add(a, "two");
			add(a, "three");
			deleteFromList(a, 1);
			assert.deepEqual(listed(a), ["1 too far <b>north</b>\n\"second\" line", "3 three"]);
			const again = openPage(file, { store });
			assert.deepEqual(listed(again), listed(a));
			add(again, "four");
			assert.equal(listed(again)[2], "4 four");
			assert.equal(warning(again), "");
		},
		"two tabs that add, change and delete in turn show the same notes": () => {
			const [a, b, store] = twoTabs();
			add(a, "one");
			add(a, "two");
			add(b, "three");
			assert.deepEqual(listed(a), ["1 one", "2 two", "3 three"]);
			assert.deepEqual(listed(b), listed(a));
			openFromList(b, 0);
			b.type("note-text", "one, changed");
			deleteFromList(a, 1);
			add(a, "four");
			for (const page of [a, b, openPage(file, { store })]) assert.deepEqual(listed(page), ["1 one, changed", "3 three", "4 four"]);
		},
		"the text being typed stays when another tab writes": () => {
			const [a, b] = twoTabs();
			add(a, "half a sen");
			a.elements["note-text"].setSelectionRange(4, 4);
			add(b, "other");
			assert(isOpen(a));
			assert.equal(a.elements["note-text"].value, "half a sen");
			assert.equal(a.elements["note-text"].selectionStart, 4);
			assert.deepEqual(listed(a), ["1 half a sen", "2 other"]);
		},
		"an opened note has the cursor at the end of its words": () => {
			const [a, , store] = twoTabs();
			add(a, "a long first note");
			add(a, "second");
			const cursor = (page) => [page.elements["note-text"].selectionStart, page.elements["note-text"].selectionEnd];
			a.elements["note-text"].setSelectionRange(2, 2);
			openFromList(a, 0);
			assert.deepEqual(cursor(a), [17, 17]);
			a.elements["note-text"].setSelectionRange(2, 5);
			a.press("note-done");
			openFromList(a, 0);
			assert.deepEqual(cursor(a), [17, 17], "also when the box had its words already");
			const again = openPage(file, { store });
			openFromList(again, 1);
			assert.deepEqual(cursor(again), [6, 6]);
			again.elements["note-text"].setSelectionRange(3, 3);
			openFromList(a, 1);
			a.type("note-text", "second, longer");
			assert.equal(again.elements["note-text"].value, "second, longer");
			assert.deepEqual(cursor(again), [3, 3], "it stays while the same note is open");
		},
		"a note open in both tabs shows what was typed in the other": () => {
			const [a, b, store] = twoTabs();
			add(a, "first");
			openFromList(b, 0);
			a.type("note-text", "first and more");
			assert.equal(b.elements["note-text"].value, "first and more");
			b.type("note-text", b.elements["note-text"].value + " again");
			for (const page of [a, b, openPage(file, { store })]) assert.deepEqual(listed(page), ["1 first and more again"]);
		},
		"a note deleted in one tab while it is open in the other stays deleted, and says so": () => {
			const [a, b, store] = twoTabs();
			add(b, "typed here");
			deleteFromList(a, 0);
			assert(!isOpen(b));
			assert.deepEqual(listed(b), []);
			assert.equal(undoLine(b), "Note 1 was deleted in another tab.");
			add(b, "next");
			assert.deepEqual(listed(openPage(file, { store })), ["2 next"]);
			b.press("notes-undo-do");
			for (const page of [a, b]) assert.deepEqual(listed(page), ["1 typed here", "2 next"]);
		},
		"bringing a note back is no longer offered once another tab has done it": () => {
			for (const hasHeard of [true, false]) {
				const [a, b, store] = twoTabs();
				add(b, "first");
				deleteFromList(a, 0);
				assert.equal(undoLine(b), "Note 1 was deleted in another tab.");
				b.tab.isAsleep = !hasHeard;
				a.press("notes-undo-do");
				openFromList(a, 0);
				a.type("note-text", "reworded");
				if (!hasHeard) b.press("notes-undo-do");
				assert.equal(undoLine(b), "");
				for (const page of [a, b, openPage(file, { store })]) assert.deepEqual(listed(page), ["1 reworded"]);
			}
		},
		"a note brought back in one tab has the words that only the other had": () => {
			for (const isBackInA of [true, false]) {
				const [a, b, store] = twoTabs();
				add(b, "typed");
				openFromList(a, 0);
				b.tab.isAsleep = true;
				if (isBackInA) {
					deleteFromList(a, 0);
					b.type("note-text", "typed on");
				} else {
					a.type("note-text", "typed on");
					deleteFromList(a, 0);
					b.fire("window", "focus");
				}
				(isBackInA ? a : b).press("notes-undo-do");
				b.fire("window", "focus");
				for (const page of [a, b, openPage(file, { store })]) {
					assert.deepEqual(listed(page), ["1 typed on"]);
					assert.equal(undoLine(page), "");
				}
			}
		},
		"a note deleted elsewhere does not come back when a tab that has not heard types in it": () => {
			const [a, b, store] = twoTabs();
			add(b, "typed");
			b.tab.isAsleep = true;
			deleteFromList(a, 0);
			b.type("note-text", "typed on");
			assert(!isOpen(b));
			for (const page of [a, b, openPage(file, { store })]) assert.deepEqual(listed(page), []);
			b.press("notes-undo-do");
			assert.deepEqual(listed(a), ["1 typed on"], "and no word of it is lost");
		},
		"both tabs adding at the same moment keep both notes, under two numbers": () => {
			for (const isSwapped of [false, true]) {
				const [a, b, store] = twoTabs();
				add(a, "before");
				store.isLate = true;
				for (const page of isSwapped ? [b, a] : [a, b]) add(page, page === a ? "from a" : "from b");
				store.deliver();
				assert.equal(listed(a).length, 3, String(listed(a)));
				assert.deepEqual(listed(a).map((line) => line[0]), ["1", "2", "3"]);
				assert.deepEqual(listed(a).map((line) => line.slice(2)).sort(), ["before", "from a", "from b"]);
				assert.deepEqual(listed(b), listed(a));
				assert.deepEqual(listed(openPage(file, { store })), listed(a));
				for (const page of [a, b]) {
					assert.equal(page.elements["note-text"].value, page === a ? "from a" : "from b", "each still has its own open");
					assert.equal(title(page), "Note " + listed(page).find((line) => line.endsWith(page === a ? "from a" : "from b"))[0]);
				}
			}
		},
		"both tabs typing in one note at the same moment lose neither text": () => {
			const [a, b, store] = twoTabs();
			add(a, "");
			openFromList(b, 0);
			store.isLate = true;
			a.type("note-text", "from a");
			b.type("note-text", "from b");
			store.deliver();
			assert.match(listed(a)[0], /from a/);
			assert.match(listed(a)[0], /from b/);
			assert.deepEqual(listed(b), listed(a));
		},
		"a tab left in the background cannot write an old list over a newer one": () => {
			const [a, b, store] = twoTabs();
			add(a, "one");
			add(a, "two");
			b.tab.isAsleep = true;
			add(a, "three");
			deleteFromList(a, 0);
			openFromList(a, 0);
			a.type("note-text", "two, changed");
			b.tab.isAsleep = false;
			add(b, "four");
			for (const page of [a, b, openPage(file, { store })]) assert.deepEqual(listed(page), ["2 two, changed", "3 three", "4 four"]);
		},
		"a tab that is looked at again shows what it has not heard of": () => {
			const [a, b] = twoTabs();
			b.tab.isAsleep = true;
			add(a, "one");
			assert.deepEqual(listed(b), []);
			b.fire("window", "focus");
			assert.deepEqual(listed(b), ["1 one"]);
		},
		"three tabs that write at random, late or not at all, agree in the end and lose no words": () => {
			for (let seed = 1; seed <= 4; seed++) {
				let state = seed * 7919;
				const random = (below) => (state = (state * 16807) % 2147483647) % below;
				const store = new Store();
				const tabs = [0, 1, 2].map(() => openPage(file, { store }));
				const noteOf = {};    // each word typed -> the id of its note
				store.isLate = true;
				for (let step = 0; step < 40; step++) {
					const page = tabs[random(3)];
					const word = `w${step}.`;
					const act = random(8);
					page.tab.isAsleep = act === 0;
					if (act === 1) store.deliver();
					else if (act === 2) store.failures = random(3);
					else if (act < 5) {
						page.run("showAll()");
						add(page, word);
						noteOf[word] = page.run("openNote.id");
					} else if (listed(page).length) {
						openFromList(page, random(listed(page).length));
						if (act === 5) page.press("note-delete");
						else {
							const id = page.run("openNote.id");
							page.type("note-text", page.elements["note-text"].value + " " + word);
							noteOf[word] = id;
						}
					}
				}
				store.failures = 0;
				for (let turn = 0; turn < 3; turn++) {
					for (const page of tabs) {
						page.tab.isAsleep = false;
						page.fire("window", "focus");
						store.deliver();
					}
				}
				for (const page of [...tabs, openPage(file, { store })]) assert.deepEqual(listed(page), listed(tabs[0]), "seed " + seed);
				const numbers = listed(tabs[0]).map((line) => line.split(" ")[0]);
				assert.equal(new Set(numbers).size, numbers.length);
				const deletedIds = tabs[0].run("notebook.notes.filter((note) => note.isGone).map((note) => note.id)");
				const lost = Object.keys(noteOf).filter((word) => !listed(tabs[0]).join(" ").includes(word) && !deletedIds.includes(noteOf[word]));
				assert.deepEqual(lost, [], "seed " + seed);
			}
		},
		"where storage is refused, a line says so, and the notes can still be made": () => {
			const store = new Store();
			store.isRefused = true;
			const page = openPage(file, { store });
			assert.equal(warning(page), WILL_NOT_KEEP);
			add(page, "one");
			add(page, "two");
			assert.deepEqual(listed(page), ["1 one", "2 two"]);
			assert.equal(warning(page), WILL_NOT_KEEP);
			assert.equal(warning(openPage(file)), "", "and nothing where it is not");
		},
		"that notes are not kept is said on the note's card too, clear of its place on a phone": () => {
			const cardLine = (page) => (page.elements["note-warning"]?.hidden === false ? page.elements["note-warning"].textContent : "");
			for (const options of [{}, { width: 390, height: 844, isTouch: true }]) {
				made = 0;
				const store = new Store();
				const page = openPage(file, { store, ...options });
				page.run("centerOn((LEFT + RIGHT) / 2, (TOP + BOTTOM) / 2, 1000 / (BOTTOM - TOP))");
				page.press("add-note");
				page.click(200 + (options.width ? 0 : 300), 250);
				assert(isOpen(page));
				assert.equal(cardLine(page), "");
				store.failures = 1;
				page.type("note-text", "one");
				assert.equal(cardLine(page), WILL_NOT_KEEP);
				if (options.width) {
					const card = page.elements.note;
					assert(page.run("toScreen(openNote.x, openNote.y)")[1] > card.offsetTop + card.offsetHeight + 12);
				}
				page.type("note-text", "one more");
				assert.equal(cardLine(page), "");
				const refused = new Store();
				refused.isRefused = true;
				const other = openPage(file, { store: refused, ...options });
				other.run("centerOn((LEFT + RIGHT) / 2, (TOP + BOTTOM) / 2, 1000 / (BOTTOM - TOP))");
				other.press("add-note");
				other.click(200 + (options.width ? 0 : 300), 250);
				assert.equal(cardLine(other), WILL_NOT_KEEP);
			}
		},
		"a write that fails once shows the line, and the next one keeps every note": () => {
			const [a, b, store] = twoTabs();
			add(a, "one");
			store.failures = 1;
			a.type("note-text", "one, more");
			assert.equal(warning(a), WILL_NOT_KEEP);
			assert.deepEqual(listed(b), ["1 one"]);
			a.type("note-text", "one, more yet");
			assert.equal(warning(a), "");
			for (const page of [b, openPage(file, { store })]) assert.deepEqual(listed(page), ["1 one, more yet"]);
		},
		"text that could not be written is not lost to a change from another tab": () => {
			const [a, b, store] = twoTabs();
			add(a, "one");
			openFromList(b, 0);
			store.failures = 2;
			a.type("note-text", "one from a");
			a.type("note-text", "one from a, longer");
			b.type("note-text", "one from b");
			assert.match(listed(a)[0], /one from a, longer/);
			assert.match(listed(a)[0], /one from b/);
			assert.deepEqual(listed(b), listed(a));
		},
		"notes that cannot be read are put aside before anything is written over them": () => {
			const whole = '{"number":7,"x":1,"y":2,"text":"ok"}';
			for (const bad of ["{", "", "null", "[]", '{"notes":5}', `{"notes":[null,${whole}]}`, `{"notes":[{"number":"x"},${whole}]}`]) {
				const key = keyOf(openPage(file));
				const store = new Store({ [key]: bad });
				const page = openPage(file, { store });
				assert.match(warning(page), /^Older notes .* could not be read\./, bad);
				const before = listed(page);
				assert.deepEqual(before, bad.includes("ok") ? ["7 ok"] : []);
				add(page, "new");
				assert.equal(store.get(key + "-unread"), bad, "the old text is as it was");
				assert.match(warning(openPage(file, { store })), /^Older notes /, "said for as long as it is there");
				assert.deepEqual(listed(openPage(file, { store })), [...before, before.length ? "8 new" : "1 new"]);
				store.tabs[0].values.set(key, "{again");
				const later = openPage(file, { store: new Store(Object.fromEntries(store.tabs[0].values)) });
				assert.equal(later.store.get(key + "-unread"), bad, "nor does a second one take its place");
				assert.equal(later.store.get(key + "-unread-2"), "{again");
			}
		},
		"notes that can be neither read nor put aside are not written over": () => {
			const key = keyOf(openPage(file));
			const store = new Store({ [key]: "{" });
			store.failures = 100;
			const page = openPage(file, { store });
			add(page, "new");
			assert.equal(store.get(key), "{");
			assert(warning(page).includes(WILL_NOT_KEEP));
			store.failures = 0;
			page.type("note-text", "new one");
			assert.equal(store.get(key + "-unread"), "{");
			assert.deepEqual(listed(openPage(file, { store })), ["1 new one"]);
		},
		"the notes of the page as it was before are read": () => {
			const key = keyOf(openPage(file));
			const store = new Store({ [key]: '{"next":9,"notes":[{"number":2,"x":10,"y":20,"text":"old"},{"number":5,"x":1,"y":2,"text":""}]}' });
			const [a, b] = twoTabs(store);
			assert.deepEqual(listed(a), ["2 old", "5 Nothing written yet"]);
			assert.equal(warning(a), "");
			deleteFromList(b, 0);
			add(a, "new");
			for (const page of [a, b]) assert.deepEqual(listed(page), ["5 Nothing written yet", "9 new"]);
		},
		"a deleted note can be brought back until the next is deleted": () => {
			const [a, b, store] = twoTabs();
			add(a, "one");
			add(a, "two");
			add(a, "");
			assert.equal(undoLine(a), "");
			deleteFromList(a, 0);
			assert.equal(undoLine(a), "Note 1 was deleted.");
			a.press("notes-undo-do");
			assert.equal(undoLine(a), "");
			for (const page of [a, b, openPage(file, { store })]) assert.deepEqual(listed(page), ["1 one", "2 two", "3 Nothing written yet"]);
			deleteFromList(a, 0);
			deleteFromList(a, 0);
			a.press("notes-undo-do");
			for (const page of [a, b]) assert.deepEqual(listed(page), ["2 two", "3 Nothing written yet"]);
			deleteFromList(a, 1);
			assert.equal(undoLine(a), "", "nothing to bring back of a note without words");
		},
		"a late press on Undo brings back no other note than the one it was offered for": () => {
			const [a, b, store] = twoTabs();
			add(a, "one");
			add(a, "two");
			deleteFromList(b, 0);
			assert.equal(undoLine(b), "Note 1 was deleted.");
			openFromList(b, 0);
			b.tab.isAsleep = true;
			deleteFromList(a, 0);
			b.press("notes-undo-do");
			for (const page of [a, b, openPage(file, { store })]) assert.deepEqual(listed(page), []);
			assert.equal(undoLine(b), "Note 2 was deleted in another tab.", "and it says what a second press would do");
			b.press("notes-undo-do");
			for (const page of [a, b]) assert.deepEqual(listed(page), ["2 two"]);
		},
		"a click that closes an open note does only that": () => {
			const [a] = twoTabs();
			add(a, "one");
			const before = a.elements["drive-say"].textContent;
			a.click(...spot(8));
			assert(!isOpen(a));
			assert.equal(a.elements["drive-say"].textContent, before);
			a.click(...spot(8));
			assert.notEqual(a.elements["drive-say"].textContent, before);
		},
		"while notes are being added, a click drops the next one": () => {
			const [a] = twoTabs();
			a.press("add-note");
			a.click(...spot(0));
			a.type("note-text", "one");
			a.click(...spot(1));
			a.type("note-text", "two");
			a.press("add-note");
			assert.deepEqual(listed(a), ["1 one", "2 two"]);
		},
		"copying, and the box with the text where the clipboard is refused": async () => {
			const [a] = twoTabs();
			add(a, "one\ntwo");
			await a.press("notes-copy");
			assert.match(a.copied[0], /^Notes on the map of Pittsburgh\. .*\n1\. Square [A-Z]+\d+.*: one\n   two\n$/);
			assert.match(a.elements["notes-said"].textContent, /^Copied 1 note\./);
			a.canCopy = false;
			await a.press("notes-copy");
			assert.equal(a.elements["notes-said"].textContent, "");
			assert(!a.elements.copy.hidden);
			assert.equal(a.elements["copy-text"].value, a.copied[0]);
			a.fire("document", "keydown", { key: "Escape" });
			assert(a.elements.copy.hidden);
		},
		"on a phone the place of an open note is clear of its card": () => {
			const page = openPage(file, { width: 390, height: 844, isTouch: true });
			const isClear = () => {
				const [x, y] = page.run("toScreen(openNote.x, openNote.y)");
				const card = page.elements.note;
				assert(x > 30 && x < 390 && y > card.offsetTop + card.offsetHeight + 12 && y < 690, `${x}, ${y}`);
			};
			for (const y of [60, 250, 380, 660]) {
				page.run("centerOn((LEFT + RIGHT) / 2, (TOP + BOTTOM) / 2, 1000 / (BOTTOM - TOP))");
				page.press("add-note");
				page.click(200, y);
				isClear();
				page.press("add-note");
			}
			page.run("view.x = -99999");
			for (let i = 0; i < 4; i++) {
				openFromList(page, i);
				isClear();
			}
		},
	};
}
