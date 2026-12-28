// Tries out a map page without a browser, in the stand-in of stand_in.mjs:
//     node tools/mappage/try_page.mjs artifacts/map_small.html
// It says what fails, and exits 1 when anything does. Any page that `bash tools/map.sh draw` wrote will do. Give
// words after the file to run only the checks that have them in their names.

import assert from "assert/strict";
import { openPage } from "./stand_in.mjs";
import { noteChecks } from "./try_notes.mjs";

const [file, ...only] = process.argv.slice(2);
if (!file) {
	console.error("usage: node tools/mappage/try_page.mjs <page file> [words of a check's name]");
	process.exit(2);
}

const say = (page) => page.elements["drive-say"].textContent;
const why = (page) => page.elements["drive-why"].textContent;

// Clicks the place in the page's list of stops, close enough in that no other is nearer.
function clickStop(page, i) {
	const [x, y] = page.run(`stops[${i}].at`);
	page.look(x, y, 0.5);
	page.click(...page.run(`toScreen(${x}, ${y})`));
}

// Two stops that can be clicked, whose drive is there or not, as [i, j], or null when the map has none such.
function pairOf(page, hasWay, isFitting = () => true) {
	const count = page.run("stops.length");
	const canClick = (i) => page.run(`nearestOf(stops, ...stops[${i}].at) === stops[${i}]`);
	for (let i = 0; i < count; i++) {
		for (let j = i + 1; j < count; j++) {
			if (Boolean(page.data.drives[page.run(`driveIndex(${i}, ${j}, ${count})`)]) === hasWay && canClick(i) && canClick(j) && isFitting(i, j)) return [i, j];
		}
	}
	return null;
}

// The names that the whole map has to have: the full neighborhoods, and where the listed drives run to. A place
// named after an area, as a park's entrance is, stands in it and may go without.
function neededNames(page) {
	const areas = page.run("areas.map(({ name, level }) => ({ name, level }))");
	const ends = page.data.places.filter((place) => place.ends_drive && !areas.some((area) => place.name.startsWith(area.name + " ")));
	return [...new Set([...areas.filter((area) => area.level === "full"), ...ends].map(({ name }) => name))];
}

// The names on the map as it is now, each with the boxes it takes in the window. Those of an area have its level, but
// for the ends of the drive that is shown, which stand out by themselves.
function labelsOf(page) {
	return page.run(`labelsNow().map((label) => ({ name: label.lines.join(" "), size: label.size,
		level: label.ink === "route" ? "" : areas.find((area) => area.name === label.lines.join(" "))?.level,
		boxes: textBoxes(...toScreen(label.x, label.y), label.width, label.lines.length * label.size * 1.12, label.angle) }))`);
}

const meet = (a, b) => a[0] < b[2] && b[0] < a[2] && a[1] < b[3] && b[1] < a[3];

const WINDOWS = [[1280, 720], [1366, 768], [1500, 1000], [1920, 1080]];

// Showing a drive may take no needed name that has room, and may make letters one size smaller. In these windows the
// stand-in's letters, wider than a browser's, leave no room for that about Downtown, so there it may take as much as
// is given here. In a browser, on round 1's map, no such name goes in any of them, and the letters are at most one
// size smaller, or two at 1280 by 720 with the panel open.
const MOST_LOST = { names: 0, sizes: 1 };
const MOST_LOST_WHERE_TIGHT = {
	"1280 by 720, the panel open": { names: 2, sizes: 2 },
	"1280 by 720, the panel folded": { names: 0, sizes: 2 },
	"1366 by 768, the panel open": { names: 2, sizes: 2 },
};

// What showing the drive on the map takes from its names, against the same view without it: the needed names that are
// gone though no end label of the drive covers their place, and by how many of the sizes in LAYOUTS a name shrinks.
function lossesToDrive(page) {
	const shown = labelsOf(page);
	const endBoxes = page.run("labelsNow().map((label) => label.ink)").flatMap((ink, i) => (ink === "route" ? shown[i].boxes : []));
	const isCovered = (name) => {
		const [x, y] = page.run(`toScreen(...[...areas, ...data.places].find((one) => one.name === ${JSON.stringify(name)}).at)`);
		return endBoxes.some((box) => x > box[0] && x < box[2] && y > box[1] && y < box[3]);
	};
	page.press("drive-clear");
	const sizeBefore = new Map(labelsOf(page).map(({ name, size }) => [name, size]));
	const sizes = page.run("[...new Set(LAYOUTS.flatMap(({ full, other }) => [full, other]))].sort((a, b) => b - a)");
	const lost = shown.filter(({ name }) => sizeBefore.has(name)).map(({ name, size }) => sizes.indexOf(size) - sizes.indexOf(sizeBefore.get(name)));
	return {
		names: neededNames(page).filter((name) => sizeBefore.has(name) && !shown.some((label) => label.name === name) && !isCovered(name)),
		sizes: Math.max(0, ...lost),
	};
}

const checks = {
	"a drive is shown both ways, with its times": () => {
		const page = openPage(file);
		const [i, j] = pairOf(page, true);
		const [a, b] = [i, j].map((k) => page.run(`stops[${k}].name`));
		const start = say(page);
		clickStop(page, i);
		assert.equal(say(page), "From " + a);
		clickStop(page, i);
		assert.match(why(page), /again/);
		clickStop(page, j);
		assert.equal(say(page), `${a} to ${b}`);
		assert(!page.elements["drive-times"].hidden);
		const times = ["drive-normal", "drive-least"].map((id) => page.elements[id].textContent);
		page.press("drive-clear");
		assert.equal(say(page), start);
		clickStop(page, j);
		clickStop(page, i);
		assert.equal(say(page), `${b} to ${a}`);
		assert.deepEqual(["drive-normal", "drive-least"].map((id) => page.elements[id].textContent), times);
	},
	"two places with no way between them": () => {
		const page = openPage(file);
		const pair = pairOf(page, false);
		if (!pair) return "every two places of this map have a drive";
		pair.forEach((i) => clickStop(page, i));
		assert.match(say(page), /^No way by road from /);
		assert(page.elements["drive-times"].hidden);
	},
	"the drives aimed for are listed, and a press shows each clear of the card": () => {
		for (const options of [{}, { width: 390, height: 844, isTouch: true }]) {
			const page = openPage(file, options);
			const items = page.elements["targets-list"].children;
			assert.equal(items.length, page.data.targets.length);
			items.forEach((item, i) => {
				const target = page.data.targets[i];
				page.run("view.scale = 2");
				item.children[0].fire("click");
				page.draw();
				assert(item.textContent.includes(target.asked));
				assert.equal(page.elements["drive-times"].hidden, !target.drive);
				if (target.drive) assert(item.textContent.includes(page.elements["drive-normal"].textContent));
				const card = page.elements.drive;
				for (const end of [target.from, target.to]) {
					const [x, y] = page.run(`toScreen(...data.places[${end}].at)`);
					const part = page.run("openPart()");
					assert(x > part.left && x < part.right && y > part.top && y < part.bottom, "in view");
					assert(x > card.offsetLeft + card.offsetWidth || y > card.offsetTop + card.offsetHeight, "not under the card");
				}
			});
		}
	},
	"clicking the ends of a limited drive shows its time under the quickest": () => {
		const page = openPage(file);
		const numbers = (i, j) => [i, j].map((k) => page.run(`stops[${k}].number`));
		const limited = (i, j) => page.data.targets.filter((target) => target.by && numbers(i, j).includes(target.from) && numbers(i, j).includes(target.to));
		const pair = pairOf(page, true, (i, j) => limited(i, j).length > 0);
		if (!pair) return "no drive of this map is limited to some roads";
		pair.forEach((i) => clickStop(page, i));
		const [target] = limited(...pair);
		assert(!page.elements["drive-limited"].hidden);
		assert.equal(page.elements["drive-limited"].children[0].children[0].textContent.toLowerCase(), target.by);
		clickStop(page, pair[0]);
		assert(page.elements["drive-limited"].hidden);
	},
	"a drag moves the map and starts no drive": () => {
		const page = openPage(file);
		const before = [say(page), page.run("view.x")];
		page.pointer("pointerdown", 400, 300);
		page.pointer("pointermove", 430, 310);
		page.pointer("pointermove", 450, 310);
		page.pointer("pointerup", 450, 310);
		assert.equal(say(page), before[0]);
		assert(Math.abs((before[1] - page.run("view.x")) * page.run("view.scale") - 50) < 1e-6);
	},
	"zooming holds the place under the mouse, and under two fingers": () => {
		const page = openPage(file);
		const place = page.run("toWorld(500, 300)");
		page.pointer("wheel", 500, 300, { deltaY: -100, deltaMode: 0 });
		page.run("toWorld(500, 300)").forEach((figure, i) => assert(Math.abs(figure - place[i]) < 1e-6));
		const phone = openPage(file, { width: 390, height: 844, isTouch: true });
		const scale = phone.run("view.scale");
		phone.pointer("pointerdown", 150, 300, { pointerId: 1 });
		phone.pointer("pointerdown", 250, 300, { pointerId: 2 });
		phone.pointer("pointermove", 100, 300, { pointerId: 1 });
		phone.pointer("pointermove", 300, 300, { pointerId: 2 });
		assert(Math.abs(phone.run("view.scale") / scale - 2) < 1e-6);
	},
	"every switch changes what is drawn": () => {
		const page = openPage(file);
		page.look(0, 0, 0.4);
		page.click(700, 400, { shiftKey: true });
		const drawn = () => {
			page.counts.points = page.counts.marks = 0;
			page.fire("layers", "change");
			page.run('picture.key = ""');
			page.draw();
			return page.counts.points + " " + page.counts.marks;
		};
		for (const box of Object.values(page.elements).filter((element) => element.id.startsWith("layer-"))) {
			const before = drawn();
			box.checked = false;
			assert.notEqual(drawn(), before, box.id);
			box.checked = true;
		}
	},
	"the panel folds on the way to a narrow window, and not again": () => {
		const page = openPage(file);
		const isOpen = () => !page.elements["panel-body"].hidden;
		assert(isOpen());
		page.resize(700);
		assert(!isOpen());
		page.press("panel-fold");
		page.resize(600);
		assert(isOpen());
		page.resize(0);
	},
	"the mouse puts no frame round the map, and the keys do": () => {
		const page = openPage(file);
		const isPressed = () => page.elements.map.classList.contains("is-pressed");
		page.click(400, 300);
		page.fire("document", "keydown", { key: "Shift" });
		assert(isPressed());
		page.fire("document", "keydown", { key: "ArrowLeft" });
		assert(!isPressed());
	},
	"after any drag every dot shows its own place, and no strip lacks anything": () => {
		let seed = 7;
		const random = () => (seed = (seed * 16807) % 2147483647) / 2147483647;
		for (const [width, height, dots] of [[700, 420, 1], [700, 420, 1.5], [390, 600, 3]]) {
			for (const scale of [0.06, 0.13, 0.22, 0.9]) {
				const page = openPage(file, { width, height, dots });
				const isPlaced = (slack) => {
					const [x, y] = page.run("[view.x, view.y]").map((figure) => figure * scale * dots);
					const where = page.elements.map.getContext().where;
					for (let k = 0; k < where.length; k += 2) {
						if (!(Math.abs(where[k] + x) <= slack && Math.abs(where[k + 1] + y) <= slack)) return false;
					}
					return true;
				};
				page.look(0, 0, scale);
				let [x, y] = [300, 200];
				page.pointer("pointerdown", x, y);
				for (let step = 0; step < 9; step++) {
					const reach = step === 7 ? 500 : step % 3 ? 14 : 90;
					x += Math.round((random() - 0.5) * 2 * reach);
					y += Math.round((random() - 0.5) * 2 * reach);
					page.pointer("pointermove", x, y);
					page.draw();
					assert(isPlaced(0.5001), `${width} x ${height}, ${dots} dots, scale ${scale}, step ${step}`);
				}
				const [wide, tall] = page.run("[canvas.width, canvas.height]");
				for (const part of [[0, 0, 37, tall], [wide - 25, 0, 25, tall], [0, tall - 31, wide, 31]]) {
					const [left, top] = part;
					const drawn = () => {
						page.counts.list = [];
						page.run(`paint(${part})`);
						const seen = page.counts.list.filter(({ box }) => box[0] < left + part[2] && box[2] > left && box[1] < top + part[3] && box[3] > top);
						page.counts.list = null;
						return seen.map(({ words }) => words);
					};
					const got = new Set(drawn());
					page.run("globalThis.kept = isSeen; isSeen = () => true");
					assert.deepEqual(drawn().filter((words) => !got.has(words)), []);
					page.run("isSeen = kept");
				}
				page.pointer("pointerup", x, y);
				page.draw();
				page.wait();
				assert(isPlaced(1e-6), "drawn afresh once it stands still");
				assert.equal(page.timers.size, 0);
			}
		}
	},
	"every full neighborhood and every place a listed drive runs to has its name on the whole map, in full view": () => {
		for (const [width, height] of WINDOWS) {
			for (const isFolded of [false, true]) {
				const page = openPage(file, { width, height });
				if (isFolded) {
					page.press("panel-fold");
					page.press("zoom-all");
				}
				const at = `at ${width} by ${height}, the panel ${isFolded ? "folded" : "open"}`;
				const wanted = neededNames(page);
				const labels = labelsOf(page);
				assert.deepEqual(wanted.filter((name) => !labels.some((label) => label.name === name)), [], at);
				const part = page.run("openPart()");
				for (const { name, boxes } of labels.filter((label) => wanted.includes(label.name))) {
					for (const box of boxes) {
						assert(box[0] >= part.left && box[1] >= part.top && box[2] <= part.right && box[3] <= part.bottom, `${name} is cut off ${at}`);
						for (const id of ["panel", "drive", "tools"]) {
							const card = page.elements[id];
							const covered = [card.offsetLeft, card.offsetTop, card.offsetLeft + card.offsetWidth, card.offsetTop + card.offsetHeight];
							assert(!meet(box, covered), `${name} is under #${id} ${at}`);
						}
					}
				}
			}
		}
	},
	"a listed drive shown on the whole map takes no needed name that has room, and shrinks none by more than a size": () => {
		const faults = [];
		for (const [width, height] of WINDOWS) {
			for (const isFolded of [false, true]) {
				const where = `${width} by ${height}, the panel ${isFolded ? "folded" : "open"}`;
				const most = MOST_LOST_WHERE_TIGHT[where] ?? MOST_LOST;
				const page = openPage(file, { width, height });
				if (isFolded) page.press("panel-fold");
				page.elements["targets-list"].children.forEach((item) => {
					page.press("zoom-all");
					item.children[0].fire("click");
					page.draw();
					const drive = say(page);
					const { names, sizes } = lossesToDrive(page);
					if (names.length > most.names || sizes > most.sizes) faults.push(`${where}, ${drive}: ${sizes} sizes smaller, without ${names.join(", ") || "none"}`);
				});
			}
		}
		assert.deepEqual(faults, []);
	},
	"on a phone every place a listed drive runs to has its name": () => {
		for (const [width, height] of [[375, 812], [390, 844]]) {
			const page = openPage(file, { width, height, isTouch: true });
			const full = page.run("areas.filter((area) => area.level === 'full').map((area) => area.name)");
			const names = labelsOf(page).map((label) => label.name);
			assert.deepEqual(neededNames(page).filter((name) => !full.includes(name) && !names.includes(name)), [], `at ${width} by ${height}`);
		}
	},
	"from any distance no name runs into another, none is too small, and full neighborhoods stand out": () => {
		const drive = pairOf(openPage(file), true);
		for (const hasDrive of [false, true]) {
			const page = openPage(file);
			if (hasDrive) drive.forEach((i) => clickStop(page, i));
			const wanted = hasDrive ? [] : neededNames(page);
			const whole = page.run("wholeScale()");
			for (let scale = whole * 0.7; scale < page.run("CLOSEST"); scale *= 1.07) {
				page.run(`view.scale = ${scale}`);
				const labels = labelsOf(page);
				labels.forEach((one, i) => {
					assert(one.size >= 10, `${one.name} is ${one.size} pixels at ${scale}`);
					const other = labels.slice(i + 1).find((two) => one.boxes.some((a) => two.boxes.some((b) => meet(a, b))));
					assert(!other, `${one.name} and ${other?.name} at ${scale}`);
				});
				const full = labels.filter((label) => label.level === "full");
				const rest = labels.filter((label) => label.level === "recognizable" || label.level === "suburb");
				for (const { name, size } of full) assert(rest.every((label) => label.size < size), `${name} at ${scale}`);
				if (scale >= whole) assert.deepEqual(wanted.filter((name) => !labels.some((label) => label.name === name)), [], "at " + scale);
			}
		}
	},
	...noteChecks(file),
};

let failed = 0;
let run = 0;
for (const [name, check] of Object.entries(checks)) {
	if (!only.every((word) => name.includes(word))) continue;
	run += 1;
	try {
		const remark = await check();
		console.log("ok      " + name + (remark ? ` (not tried: ${remark})` : ""));
	} catch (error) {
		failed += 1;
		console.log("FAILED  " + name + "\n        " + String(error.stack).split("\n").slice(0, 8).join("\n        "));
	}
}
console.log(`${run - failed} of ${run} hold`);
process.exitCode = failed || !run ? 1 : 0;
