// A stand-in for a browser: just enough of one to run the script of a map page and to see what it does. It
// knows the page's elements by their ids, sends them events, and keeps count of what is drawn. It lays nothing
// out and shows nothing, so how the page looks still has to be seen in a real browser.
//
// The checks that use it are run with
//     node tools/mappage/try_page.mjs artifacts/map_small.html
// It needs Node 18 or later and nothing else. The project's own tests do not depend on it.

import fs from "fs";
import vm from "vm";

// --- What a browser keeps for its tabs ---

// What the tabs of one browser keep between them. Each tab sees what the others write, and hears of it.
export class Store {
	constructor(values = {}) {
		this.start = Object.entries(values);
		this.tabs = [];
		this.writes = [];    // made, and not yet known to the other tabs
		this.isRefused = false;
		this.failures = 0;    // so many of the next writes fail
		this.isLate = false;    // whether writes wait for deliver(), as between tabs that write at the same moment
	}

	get(key) {
		return this.tabs[0].values.get(key) ?? null;
	}

	newTab(hear) {
		const values = new Map(this.tabs.length ? this.tabs[0].values : this.start);
		const tab = { values, hear, isAsleep: false };
		this.tabs.push(tab);
		return {
			tab,
			storage: {
				getItem: (key) => values.get(key) ?? null,
				setItem: (key, value) => {
					if (this.failures > 0) {
						this.failures -= 1;
						throw new Error("full");
					}
					values.set(key, String(value));
					this.writes.push({ tab, key, value: String(value) });
					if (!this.isLate) this.deliver();
				},
			},
		};
	}

	// Lets every tab know of what the others have written, in the order it was written. The last write stands.
	deliver() {
		for (let turn = 0; this.writes.length; turn++) {
			if (turn > 1000) throw new Error("the tabs never stop writing over each other");
			const { tab, key, value } = this.writes.shift();
			for (const other of this.tabs) {
				if (other === tab) continue;
				if (!this.writes.some((write) => write.tab === other && write.key === key)) other.values.set(key, value);
				if (!other.isAsleep) other.hear({ key, newValue: value });
			}
		}
	}
}

// --- The page ---

class Element {
	constructor(tag, id = "") {
		Object.assign(this, { tagName: tag, id, className: "", children: [], listeners: {}, attributes: {}, dataset: {}, hidden: false,
			checked: true, disabled: false, selectionStart: 0, selectionEnd: 0, words: "", written: "", style: { setProperty() {} } });
		const names = new Set();
		this.classList = {
			add: (name) => names.add(name),
			remove: (name) => names.delete(name),
			contains: (name) => names.has(name),
			toggle: (name, isOn = !names.has(name)) => (isOn ? names.add(name) : names.delete(name)),
		};
	}

	get textContent() {
		return [this.words, ...this.children.map((child) => child.textContent)].filter((text) => text !== "").join(" ");
	}
	set textContent(text) {
		this.words = String(text);
		this.children = [];
	}
	// As in a browser, new words in a box put the cursor at their end.
	get value() {
		return this.written;
	}
	set value(text) {
		if (text === this.written) return;
		this.written = text;
		this.setSelectionRange(text.length, text.length);
	}
	append(...added) {
		this.children.push(...added.map((child) => (typeof child === "string" ? Object.assign(new Element("#text"), { words: child }) : child)));
	}
	replaceChildren(...children) {
		this.words = "";
		this.children = [];
		this.append(...children);
	}
	addEventListener(type, listener) {
		(this.listeners[type] ??= []).push(listener);
	}
	fire(type, more = {}) {
		const event = { type, target: this, preventDefault() {}, ...more };
		return Promise.all((this.listeners[type] ?? []).map((listener) => listener(event)));
	}
	setAttribute(name, value) {
		this.attributes[name] = value;
	}
	getAttribute(name) {
		return this.attributes[name] ?? null;
	}
	setPointerCapture() {}
	select() {}
	setSelectionRange(start, end) {
		this.selectionStart = start;
		this.selectionEnd = end;
	}
}

function between(text, start, end) {
	const from = text.indexOf(start) + start.length;
	return text.slice(from, text.indexOf(end, from));
}

// Opens a page file in a tab of its own. `store` is what the browser keeps, so two pages with one store are two
// tabs. `canCopy` false stands for a browser that refuses the clipboard. `change` is given the page's data before its
// script runs, to put on the map what the file does not have.
export function openPage(file, { width = 1280, height = 720, isTouch = false, dots = 1, store = new Store(), canCopy = true, change = null } = {}) {
	const html = fs.readFileSync(file, "utf8");
	const markup = html.replace(/<script[\s\S]*?<\/script>/g, "");
	const listeners = { document: new Element("document"), window: new Element("window") };
	const copied = [];
	const frames = [];
	const timers = new Map();
	let lastTimer = 0;

	// No style sheet is read, so the few sizes the script asks for are given here.
	const isNarrow = () => window.innerWidth <= 760;
	const boxes = {
		panel: () => {
			if (isNarrow()) return [0, window.innerHeight - 150, window.innerWidth, 150];
			return [window.innerWidth - 340, 0, 340, elements.panel.classList.contains("is-open") ? window.innerHeight : 196];
		},
		"panel-head": () => [0, 0, window.innerWidth, 170],
		note: () => [8, 30, isNarrow() ? window.innerWidth - 16 : 300, elements["note-warning"]?.hidden === false ? 330 : 260],
		// As tall as a browser makes it with the line about side streets, and with a listed drive on it.
		drive: () => {
			const isShown = elements["drive-times"]?.hidden === false;
			return isNarrow() ? [34, 30, window.innerWidth - 42, isShown ? 220 : 63] : [40, 36, 300, isShown ? 283 : 88];
		},
		tools: () => [40, window.innerHeight - 98, 298, 36],
	};
	const document = {
		activeElement: null,
		visibilityState: "visible",
		documentElement: new Element("html"),
		createElement: (tag) => makeElement(tag),
		createElementNS: (space, tag) => makeElement(tag),
		getElementById: (id) => elements[id] ?? null,
		querySelectorAll: (selector) => (selector.startsWith("#layers") ? layers : legend),
		addEventListener: (...args) => listeners.document.addEventListener(...args),
	};
	const counts = newCounts();
	function makeElement(tag, id) {
		const element = new Element(tag, id);
		element.focus = () => { document.activeElement = element; };
		const box = () => (boxes[id] ? boxes[id]() : [0, 0, 0, 0]);
		["offsetLeft", "offsetTop", "offsetWidth", "offsetHeight"].forEach((name, i) => Object.defineProperty(element, name, { get: () => box()[i] }));
		if (tag === "canvas") {
			const context = makeContext(element, counts);
			element.getContext = () => context;
		}
		return element;
	}
	const elements = {};
	for (const [found, tag, id] of markup.matchAll(/<(\w+)[^>]*?\sid="([^"]+)"[^>]*>/g)) {
		elements[id] = makeElement(tag, id);
		elements[id].hidden = /\shidden[\s>]/.test(found);
	}
	elements["map-data"] = makeElement("script", "map-data");
	elements["map-data"].textContent = between(html, 'id="map-data">', "</script>");
	if (change) {
		const changed = JSON.parse(elements["map-data"].textContent);
		change(changed);
		elements["map-data"].textContent = JSON.stringify(changed);
	}
	elements.when.textContent = between(html, 'id="when">', "<");
	const layers = Object.values(elements).filter((element) => element.id.startsWith("layer-"));
	const legend = [...markup.matchAll(/<li data-kind="([^"]+)"/g)].map((found) => Object.assign(new Element("li"), { dataset: { kind: found[1] }, drawing: new Element("svg") }));
	for (const item of legend) item.querySelector = (selector) => (selector === "svg" ? item.drawing : null);

	const colors = Object.fromEntries([...between(html, ":root {", "}").matchAll(/--([\w-]+):\s*([^;]+);/g)].map((found) => [found[1], found[2]]));
	const { tab, storage } = store.newTab((event) => listeners.window.fire("storage", { ...event, storageArea: storage }));
	const window = { innerWidth: width, innerHeight: height, devicePixelRatio: dots, addEventListener: (...args) => listeners.window.addEventListener(...args) };
	Object.defineProperty(window, "localStorage", {
		get() {
			if (store.isRefused) throw new Error("refused");
			return storage;
		},
	});
	const clipboard = {
		writeText: async (text) => {
			if (!page.canCopy) throw new Error("refused");
			copied.push(text);
		},
	};
	const context = vm.createContext({
		window, document, console, Path2D,
		navigator: { clipboard },
		getComputedStyle: () => ({ getPropertyValue: (name) => colors[name.slice(2)] ?? "" }),
		matchMedia: () => ({ matches: isTouch }),
		requestAnimationFrame: (callback) => frames.push(callback),
		setTimeout: (callback) => {
			timers.set(++lastTimer, callback);
			return lastTimer;
		},
		clearTimeout: (id) => timers.delete(id),
		Image: class { complete = true; },
	});

	const page = {
		elements, legend, copied, store, tab, counts, timers, canCopy, document,
		data: JSON.parse(elements["map-data"].textContent),
		// The value of an expression inside the page's script.
		run: (code) => vm.runInContext(code, context),
		draw() {
			while (frames.length) frames.shift()();
		},
		// Lets the timers run out that wait for the map to stand still.
		wait() {
			for (const [id, callback] of [...timers]) {
				timers.delete(id);
				callback();
			}
			page.draw();
		},
		fire(where, type, more) {
			return (listeners[where] ?? elements[where]).fire(type, more);
		},
		pointer(type, x, y, more = {}) {
			elements.map.fire(type, { button: 0, pointerId: 1, clientX: x, clientY: y, shiftKey: false, ...more });
		},
		click(x, y, more) {
			page.pointer("pointerdown", x, y, more);
			page.pointer("pointerup", x, y, more);
			page.draw();
		},
		press(id) {
			const done = elements[id].fire("click");
			page.draw();
			return done;
		},
		type(id, text) {
			elements[id].value = text;
			elements[id].fire("input");
			page.draw();
		},
		resize(newWidth) {
			window.innerWidth = newWidth;
			listeners.window.fire("resize");
			page.draw();
		},
		// Puts a place of the map in the middle of the window.
		look(x, y, scale) {
			page.run(`view.scale = ${scale}; view.x = ${x} - size.width / 2 / ${scale}; view.y = ${y} - size.height / 2 / ${scale}; redraw()`);
			page.draw();
		},
	};
	vm.runInContext(between(html.slice(html.lastIndexOf("<script>")), "<script>", "</script>"), context, { filename: "page script" });
	page.draw();
	return page;
}

// --- The canvas ---

class Path2D {
	steps = [];
	moveTo(...at) { this.steps.push(["move", ...at]); }
	lineTo(...at) { this.steps.push(["line", ...at]); }
	quadraticCurveTo(...at) { this.steps.push(["curve", ...at]); }
	closePath() { this.steps.push(["close"]); }
	addPath(path) { for (const step of path.steps) this.steps.push(step); }
	arc(x, y, radius) {
		this.moveTo(x - radius, y - radius);
		this.lineTo(x + radius, y + radius);
	}
	rect(x, y, width, height) {
		this.moveTo(x, y);
		this.lineTo(x + width, y);
		this.lineTo(x + width, y + height);
		this.lineTo(x, y + height);
		this.closePath();
	}
}

// How wide a letter is for its height. No font is read, so this is a guess, and one on the wide side: a name that
// finds room here finds it in a browser too. Every name of the map comes out wider than in Bahnschrift, which the
// page asks for first, and than in bold Segoe UI, one of the widest that it may get in its place.
const letterWidth = (letter) => (/[ijl1I.,' ()-]/.test(letter) ? 0.36 : /[mwMW]/.test(letter) ? 0.95 : 0.65);

// `points` and `marks` are the points of lines, and the strokes, fills and words, handed to any canvas. While
// `list` is an array it takes each piece drawn, as {box, words, alpha}, the box in the canvas's own dots. The words of a
// line in dashes say so. A fill also has its `path` as it was given, and the `rule` it was filled by.
function newCounts() {
	return { points: 0, marks: 0, list: null };
}

function makeContext(canvas, counts) {
	let matrix = [1, 0, 0, 1, 0, 0];
	let path = new Path2D();
	let part = null;    // the box a picture of the map is being painted in, in dots
	let origin = [NaN, NaN];    // where the map's own (0, 0) falls, in dots
	let isDashed = false;
	const saved = [];
	const context = { canvas, globalAlpha: 1, lineWidth: 1, font: "", fillStyle: "", strokeStyle: "", where: new Float64Array(0) };
	canvas.width = 300;
	canvas.height = 150;

	const place = (x, y) => [matrix[0] * x + matrix[2] * y + matrix[4], matrix[1] * x + matrix[3] * y + matrix[5]];
	const scale = () => Math.hypot(matrix[0], matrix[1]);
	const check = (...figures) => {
		if (figures.some((figure) => typeof figure === "number" && !Number.isFinite(figure))) throw new Error("not a number on the canvas");
	};
	const letterSize = () => Number(context.font.match(/(\d+)px/)[1]);
	const list = (points, more, words, extra = {}) => {
		const xs = points.map((point) => point[0]);
		const ys = points.map((point) => point[1]);
		counts.list.push({ box: [Math.min(...xs) - more, Math.min(...ys) - more, Math.max(...xs) + more, Math.max(...ys) + more],
			words: words + " " + points.flat().map((figure) => figure.toFixed(1)).join(), alpha: context.globalAlpha, ...extra });
	};
	// A browser goes on with the last color when it is given a word that is none.
	const inkOf = (isStroke) => {
		const ink = isStroke ? context.strokeStyle : context.fillStyle;
		if (!/^(#|rgb)/.test(ink)) throw new Error(`drawn without a color: ${ink}`);
		return ink;
	};
	const mark = (drawn, isStroke, rule) => {
		const ink = inkOf(isStroke);
		counts.marks += 1;
		counts.points += drawn.steps.length;
		for (const step of drawn.steps) check(...step.slice(1));
		if (!counts.list) return;
		if (!isStroke) {
			const points = drawn.steps.filter((step) => step.length > 2).map((step) => place(...step.slice(-2)));
			if (points.length) list(points, 0, "fill " + ink, { path: drawn, rule });
			return;
		}
		let last = null;
		let first = null;
		for (const [kind, ...at] of drawn.steps) {
			const points = [];
			for (let i = 0; i < at.length; i += 2) points.push(place(at[i], at[i + 1]));
			if (kind === "close") points.push(first);
			if (kind === "move") first = points[0];
			else list([last, ...points], (context.lineWidth * scale()) / 2 + 1, (isDashed ? "dashed " : "stroke ") + ink);
			last = points[points.length - 1];
		}
	};
	const write = (text, x, y, isStroke) => {
		check(x, y);
		inkOf(isStroke);
		counts.marks += 1;
		if (!counts.list) return;
		const [wide, tall] = [context.measureText(text).width / 2, letterSize() * 0.7];
		list([place(x - wide, y - tall), place(x + wide, y - tall), place(x - wide, y + tall), place(x + wide, y + tall)], 2, "words " + text);
	};
	// `where` holds, for every dot, where the map's (0, 0) falls by what was painted there last.
	const whereNow = () => {
		if (context.where.length !== 2 * canvas.width * canvas.height) context.where = new Float64Array(2 * canvas.width * canvas.height).fill(NaN);
		return context.where;
	};

	return Object.assign(context, {
		whereNow,
		setTransform(...figures) {
			check(...figures);
			matrix = figures;
			if (figures[4] || figures[5]) origin = [figures[4], figures[5]];
		},
		save() { saved.push({ matrix: [...matrix], globalAlpha: context.globalAlpha, lineWidth: context.lineWidth, part }); },
		restore() {
			if (saved.length === 1 && part) {
				const where = whereNow();
				const [left, top, width, height] = part;
				for (let y = top; y < top + height; y++) {
					for (let x = left; x < left + width; x++) where.set(origin, 2 * (y * canvas.width + x));
				}
			}
			const { matrix: before, ...rest } = saved.pop();
			matrix = before;
			part = rest.part;
			context.globalAlpha = rest.globalAlpha;
			context.lineWidth = rest.lineWidth;
		},
		translate(x, y) {
			matrix = [...matrix.slice(0, 4), ...place(x, y)];
		},
		rotate(angle) {
			check(angle);
			const [cos, sin] = [Math.cos(angle), Math.sin(angle)];
			const [a, b, c, d, e, f] = matrix;
			matrix = [a * cos + c * sin, b * cos + d * sin, c * cos - a * sin, d * cos - b * sin, e, f];
		},
		beginPath() { path = new Path2D(); },
		moveTo: (...at) => path.moveTo(...at),
		lineTo: (...at) => path.lineTo(...at),
		closePath: () => path.closePath(),
		arc: (...at) => path.arc(...at),
		rect: (...at) => path.rect(...at),
		clip() {
			// The first clip on a picture, in its own dots, is the part of it that is painted.
			if (saved.length !== 1 || scale() !== 1 || canvas.id === "map") return;
			const [left, top, right, , , bottom] = [...path.steps[0].slice(1), ...path.steps[1].slice(1), ...path.steps[2].slice(1)];
			part = [left, top, right - left, bottom - top];
			if (part.some((figure) => !Number.isInteger(figure))) throw new Error("a part that ends between two dots");
		},
		fill: (drawn, rule = "nonzero") => mark(drawn instanceof Path2D ? drawn : path, false, rule),
		stroke: (drawn) => mark(drawn ?? path, true),
		fillRect(...box) {
			const drawn = new Path2D();
			drawn.rect(...box);
			mark(drawn, false);
		},
		strokeRect(...box) {
			const drawn = new Path2D();
			drawn.rect(...box);
			mark(drawn, true);
		},
		setLineDash: (dashes) => {
			check(...dashes);
			isDashed = dashes.length > 0;
		},
		measureText: (text) => ({ width: [...text].reduce((sum, letter) => sum + letterWidth(letter), 0) * letterSize() }),
		fillText: (text, x, y) => write(text, x, y, false),
		strokeText: (text, x, y) => write(text, x, y, true),
		drawImage(image, x, y) {
			check(x, y);
			counts.marks += 1;
			if (!image.getContext) return;    // the shading
			if (!image.width || !image.height) throw new Error("an empty canvas was drawn");
			if (!Number.isInteger(x) || !Number.isInteger(y) || scale() !== 1) throw new Error("a picture was moved by a part of a dot");
			const from = image.getContext().whereNow();
			const where = whereNow();
			for (let row = Math.max(y, 0); row < Math.min(canvas.height, canvas.height + y); row++) {
				for (let col = Math.max(x, 0); col < Math.min(canvas.width, canvas.width + x); col++) {
					const k = 2 * ((row - y) * canvas.width + col - x);
					where.set([from[k] + x, from[k + 1] + y], 2 * (row * canvas.width + col));
				}
			}
		},
	});
}
