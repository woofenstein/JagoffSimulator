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

const canClick = (page, i) => page.run(`nearestOf(stops, ...stops[${i}].at) === stops[${i}]`);

// Two stops that can be clicked, whose drive is there or not, as [i, j], or null when the map has none such.
function pairOf(page, hasWay, isFitting = () => true) {
	const count = page.run("stops.length");
	for (let i = 0; i < count; i++) {
		for (let j = i + 1; j < count; j++) {
			if (Boolean(page.data.drives[page.run(`driveIndex(${i}, ${j}, ${count})`)]) === hasWay && canClick(page, i) && canClick(page, j) && isFitting(i, j)) return [i, j];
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
// for the ends of the drive that is shown, which stand out by themselves. A park may have the name of its neighborhood:
// `isGround` tells its label from that one.
function labelsOf(page) {
	return page.run(`labelsNow().map((label) => ({ name: label.lines.join(" "), size: label.size,
		isGround: Object.values(GROUNDS).some(({ ink }) => ink === label.ink),
		level: areas.find((area) => area.name === label.lines.join(" ") && LEVELS[area.level].ink === label.ink)?.level,
		boxes: textBoxes(...toScreen(label.x, label.y), label.width, label.lines.length * label.size * 1.12, label.angle) }))`);
}

const isNamed = (labels, name) => labels.some((label) => label.name === name && !label.isGround);

const meet = (a, b) => a[0] < b[2] && b[0] < a[2] && a[1] < b[3] && b[1] < a[3];

const WINDOWS = [[1280, 720], [1366, 768], [1500, 1000], [1920, 1080]];

// What showing the drive on the map takes from its names, against the same view without it: the needed names that are
// gone, and by how many of the sizes in LAYOUTS a name shrinks.
function lossesToDrive(page) {
	const shown = labelsOf(page);
	page.press("drive-clear");
	const sizeBefore = new Map(labelsOf(page).map(({ name, size }) => [name, size]));
	const sizes = page.run("[...new Set(LAYOUTS.flatMap(({ full, other }) => [full, other]))].sort((a, b) => b - a)");
	const lost = shown.filter(({ name }) => sizeBefore.has(name)).map(({ name, size }) => sizes.indexOf(size) - sizes.indexOf(sizeBefore.get(name)));
	return {
		names: neededNames(page).filter((name) => sizeBefore.has(name) && !isNamed(shown, name)),
		sizes: Math.max(0, ...lost),
	};
}

// What is wrong with the names of the two ends of the drive on the map, or "": each is there, on the map, and next to
// its own dot but not on it, and they are apart. On a phone the map may be too small for a name to keep off the other
// end's dot as well.
function faultOfEnds(page) {
	const labels = page.run(`labelsNow().filter((label) => label.ink === "route").map((label) => textBoxes(...toScreen(label.x, label.y),
		label.width, label.lines.length * label.size * 1.12, 0)[0])`);
	const dots = page.run("[trip.start, trip.end].map((place) => toScreen(...place.at))");
	const half = page.run("END_DOT_ACROSS") / 2;
	const [left, top, right, bottom] = page.run("[...toScreen(LEFT, TOP), ...toScreen(RIGHT, BOTTOM)]");
	if (labels.length !== 2) return `${labels.length} of the two are named`;
	if (meet(...labels)) return "their names meet";
	const isOn = (box, [x, y]) => meet(box, [x - half, y - half, x + half, y + half]);
	if (!page.run("isTouch") && (isOn(labels[0], dots[1]) || isOn(labels[1], dots[0]))) return "a name is on the other end's dot";
	if (labels.some((box) => box[0] < left || box[1] < top || box[2] > right || box[3] > bottom)) return "a name leaves the map";
	const gaps = labels.map((box, i) => Math.hypot(Math.max(box[0] - dots[i][0], 0, dots[i][0] - box[2]), Math.max(box[1] - dots[i][1], 0, dots[i][1] - box[3])));
	return gaps.every((gap) => gap >= 10 && gap <= 16) ? "" : `the names are ${gaps.map(Math.round).join(" and ")} pixels from their dots`;
}

// Puts one of every ground, a landmark and a trail with a bridge on the map, round its first place, whatever the map
// has of its own. One more trail is nowhere straight enough for its name to run along it. Two of the parks and two of
// the streets have one name and lie side by side, and the reservoir and the zoo are in the park.
const NEW_NAMES = { park: "Try <b>Park</b> & Co", basin: "Try Reservoir", zoo: "The Try Zoo", cemetery: "Try Cemetery", twins: "Try Commons",
	landmark: "Try <i>Tower</i>", trail: "Try Trail", bridge: "Try Trail Bridge", winding: "Try Winding Trail", lanes: "Try Lanes" };
function addOneOfEach(data) {
	const [cx, cy] = data.places.find((place) => place.is_stop).at;
	const pack = (points) => {
		const units = points.map(([x, y]) => [Math.round((cx + x) / data.unit), Math.round((cy + y) / data.unit)]);
		return units.flatMap(([x, y], i) => (i ? [x - units[i - 1][0], y - units[i - 1][1]] : [x, y]));
	};
	const ground = (kind, name, left, top, right, bottom) => ({ kind, name, at: [cx + (left + right) / 2, cy + (top + bottom) / 2],
		rings: [pack([[left, top], [right, top], [right, bottom], [left, bottom], [left, top]])] });
	const road = (kind, name, points, spans = []) => {
		const along = points.map((_, i) => points.slice(1, i + 1).reduce((sum, [x, y], k) => sum + Math.hypot(x - points[k][0], y - points[k][1]), 0));
		const steps = along.map((metres, i) => Math.round((metres - (i ? along[i - 1] : 0)) / data.unit));
		return { kind, name, line: pack(points), steps, spans };
	};
	data.grounds.push(ground("park", NEW_NAMES.park, 100, 50, 900, 650), ground("cemetery", NEW_NAMES.cemetery, -700, 50, -100, 450),
		ground("park", NEW_NAMES.twins, -400, -300, -200, -100), ground("park", NEW_NAMES.twins, -190, -300, -20, -100),
		ground("basin", NEW_NAMES.basin, 400, 100, 600, 200), ground("zoo", NEW_NAMES.zoo, 650, 450, 800, 600));
	data.landmarks.push({ name: NEW_NAMES.landmark, at: [cx + 300, cy - 200], footprint: [40, 20] });
	data.roads.push(road("trail", NEW_NAMES.trail, [[-900, 700], [0, 720], [300, 720], [1200, 700]], [{ kind: "bridge", name: NEW_NAMES.bridge, from: 9000, to: 12000 }]),
		road("trail", NEW_NAMES.winding, Array.from({ length: 26 }, (_, i) => [-600 + 60 * i, 900 + 50 * (i % 2)])),
		road("local", NEW_NAMES.lanes, [[-650, 300], [-150, 300]]), road("local", NEW_NAMES.lanes, [[-650, 360], [-150, 360]]));
}

// The middle of that map's first place, moved by so many metres.
const besideFirst = (page, x, y) => page.run("stops[0].at").map((figure, i) => figure + [x, y][i]);

// Leaves a note at each spot, given in metres from the first place, and holds what each says it is near.
function assertNotesSayWhere(page, wanted) {
	wanted.forEach(([at, words], i) => {
		const [x, y] = besideFirst(page, ...at);
		page.look(x, y, 0.5);
		page.click(...page.run(`toScreen(${x}, ${y})`), { shiftKey: true });
		page.press("note-done");
		const where = page.elements["notes-list"].children[i].children[0].children[2].textContent;
		assert(where.endsWith(", near " + words), `${where}, not ${words}`);
	});
}

function setLayers(page, names, isOn) {
	for (const name of names) page.elements["layer-" + name].checked = isOn;
	page.fire("layers", "change");
	page.draw();
}

// All that is drawn in the window now: {box, words}, as `counts.list` in the stand-in has it.
function drawnNow(page) {
	page.counts.list = [];
	page.run("paint(0, 0, canvas.width, canvas.height)");
	const list = page.counts.list;
	page.counts.list = null;
	return list;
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
		const has = { parks: page.data.grounds.length + page.data.landmarks.length > 0, trails: page.data.roads.some((road) => road.kind === "trail") };
		for (const box of Object.values(page.elements).filter((element) => element.id.startsWith("layer-"))) {
			if (has[box.id.replace("layer-", "")] === false) continue;    // the next check tries it
			const before = drawn();
			box.checked = false;
			assert.notEqual(drawn(), before, box.id);
			box.checked = true;
		}
	},
	"parks, landmarks and trails are drawn each in its own way, and go with their own switches": () => {
		const page = openPage(file, { change: addOneOfEach });
		const has = (words) => drawnNow(page).some((piece) => piece.words.startsWith(words));
		const inkOf = (name) => page.run(`colors["${name}"]`);
		const ofParks = ["park", "zoo", "cemetery", "landmark"].map((name) => "fill " + inkOf(name));
		const ofTrails = ["dashed " + inkOf("trail")];
		assert.equal(new Set([...ofParks, ...ofTrails, "fill " + inkOf("water"), "dashed " + inkOf("parkway"), "dashed " + inkOf("border")]).size, 8);
		const newLabels = (of) => labelsOf(page).filter(({ name }) => of.map((key) => NEW_NAMES[key]).includes(name)).length;
		const parkNames = ["park", "basin", "zoo", "cemetery", "twins", "landmark"];
		for (const times of [1, 2, 4]) {
			page.look(...besideFirst(page, 0, 300), page.run("wholeScale()") * times);
			assert.deepEqual([...ofParks, ...ofTrails].filter((words) => !has(words)), [], `${times} times the whole map`);
			setLayers(page, ["rivers"], false);
			assert(has("fill " + inkOf("water")), "the reservoir is water, and goes with the parks");
			setLayers(page, ["parks"], false);
			assert.deepEqual([...ofParks, "fill " + inkOf("water")].filter(has), []);
			assert.equal(newLabels(parkNames), 0);
			assert(ofTrails.every(has));
			setLayers(page, ["parks", "rivers"], true);
			setLayers(page, ["trails"], false);
			assert.deepEqual(ofTrails.filter(has), []);
			assert.equal(newLabels(["trail", "bridge"]), 0);
			assert(ofParks.every(has));
			setLayers(page, ["trails"], true);
		}
		assert(newLabels(parkNames) > 0 && newLabels(["trail", "bridge"]) > 0);
		setLayers(page, ["roads"], false);
		assert(ofTrails.every(has), "a trail does not go with the roads");
	},
	"a landmark is as large as its footprint, and never under 6 pixels": () => {
		for (const dots of [1, 2]) {
			const page = openPage(file, { change: addOneOfEach, dots });
			const ink = page.run("colors.landmark");
			for (const scale of [page.run("wholeScale() * 0.7"), 0.2, 1, 4]) {
				page.look(...besideFirst(page, 300, -200), scale);
				const sizes = drawnNow(page).filter(({ words }) => words.startsWith("fill " + ink)).map(({ box }) => [box[2] - box[0], box[3] - box[1]].map((figure) => figure / dots));
				assert(sizes.some(([wide, tall]) => Math.abs(wide - Math.max(40 * scale, 6)) < 1e-6 && Math.abs(tall - Math.max(20 * scale, 6)) < 1e-6), `${sizes} at ${scale}`);
			}
		}
	},
	"what lies within a park is drawn over it": () => {
		const page = openPage(file, { change: addOneOfEach });
		page.look(...besideFirst(page, 400, 300), 0.5);
		setLayers(page, ["rivers"], false);
		const words = drawnNow(page).map((piece) => piece.words);
		const last = (name) => words.findLastIndex((text) => text.startsWith("fill " + page.run(`colors["${name}"]`)));
		assert(last("park") < last("zoo") && last("park") < last("water"));
	},
	"the names of parks, landmarks and trails show as they were typed, a ground's within it": () => {
		const page = openPage(file, { change: addOneOfEach });
		const seen = new Set();
		for (const at of [[500, 300], [-400, 250], [-300, -200], [300, -200], [150, 700], [150, 925]]) {
			for (const scale of [0.15, 0.3, 0.6, 1.2]) {
				page.look(...besideFirst(page, ...at), scale);
				labelsOf(page).forEach(({ name }) => seen.add(name));
				for (const label of page.run("labelsNow().map(({ lines, x, y }) => ({ name: lines.join(' '), x, y }))")) {
					const grounds = page.run("grounds").filter(({ name }) => name === label.name && !page.data.places.some((place) => place.name === name));
					assert(!grounds.length || grounds.some(({ line }) => page.run("isWithin")(line, label.x, label.y)), `${label.name} at ${scale}`);
				}
			}
		}
		assert.deepEqual(Object.values(NEW_NAMES).filter((name) => !seen.has(name)), []);
	},
	"a name that several have is shown once, or far apart": () => {
		const page = openPage(file, { change: addOneOfEach });
		const shown = new Set();
		for (let scale = page.run("wholeScale()"); scale < 4; scale *= 1.07) {
			page.run(`view.scale = ${scale}`);
			for (const name of [NEW_NAMES.twins, NEW_NAMES.lanes]) {
				const spots = page.run("labelsNow()").filter(({ lines }) => lines.join(" ") === name);
				if (spots.length) shown.add(name);
				spots.forEach((a, i) => spots.slice(i + 1).forEach((b) => assert(Math.hypot(a.x - b.x, a.y - b.y) * scale >= 700, `${name} at ${scale}`)));
			}
		}
		assert.equal(shown.size, 2);
	},
	"two roads of one name are both named when a small window cannot show both": () => {
		// 500 m apart, which at one pixel a metre is more than a phone is wide and less than SAME_NAME_APART.
		const twins = (data) => {
			const [cx, cy] = data.places.find((place) => place.is_stop).at;
			const line = (y) => [[cx - 650, cy + y], [cx - 150, cy + y]].map(([px, py]) => [Math.round(px / data.unit), Math.round(py / data.unit)]);
			for (const y of [1200, 1700]) {
				const [from, to] = line(y);
				data.roads.push({ kind: "local", name: "Try Far Lanes", line: [...from, to[0] - from[0], to[1] - from[1]], steps: [0, to[0] - from[0]], spans: [] });
			}
		};
		const namedOn = (page) => {
			page.look(...besideFirst(page, -400, 1700), 1);
			return labelsOf(page).filter(({ name }) => name === "Try Far Lanes").length;
		};
		const phone = openPage(file, { width: 375, height: 812, isTouch: true, change: twins });
		assert.equal(namedOn(phone), 2, "on a phone");
		const desk = openPage(file, { width: 1366, height: 768, change: twins });
		assert.equal(namedOn(desk), 1, "at a desk");
		desk.resize(500);
		assert.equal(namedOn(desk), 2, "once the window is made narrow");
	},
	"the name of a landmark at the edge of the map stays on the map": () => {
		const page = openPage(file, { change: (data) => {
			const [left, top, right, bottom] = data.box;
			data.landmarks.push(...[[left, top], [right, top], [left, bottom], [right, bottom]].map((at, i) => ({ name: "Try Corner Number " + i, at, footprint: [10, 10] })));
			for (const { at } of data.landmarks.slice(-4)) [0, 1].forEach((k) => { at[k] += at[k] === data.box[k] ? 20 : -20; });
		} });
		let shown = 0;
		for (const scale of [page.run("wholeScale()"), 0.3, 1, 3]) {
			page.run(`view.scale = ${scale}`);
			const [left, top, right, bottom] = page.run("[...toScreen(LEFT, TOP), ...toScreen(RIGHT, BOTTOM)]");
			for (const { name, boxes: [box] } of labelsOf(page).filter((label) => label.name.startsWith("Try Corner"))) {
				shown += 1;
				assert(box[0] >= left && box[1] >= top && box[2] <= right && box[3] <= bottom, `${name} at ${scale}`);
			}
		}
		assert(shown > 0);
	},
	"parks, landmarks and trails take no name from the map, and move none": () => {
		const lost = new Set();
		for (const change of [null, addOneOfEach]) {
			for (const [width, height, isTouch] of [...WINDOWS, [375, 812, true]]) {
				for (const isFolded of [false, true]) {
					const page = openPage(file, { width, height, isTouch: Boolean(isTouch), change });
					if (isFolded !== page.elements["panel-body"].hidden) page.press("panel-fold");
					const names = () => page.run("labelsNow().map(({ lines, font, x, y, angle }) => JSON.stringify([lines, font, x, y, angle]))");
					for (const drive of [null, ...page.elements["targets-list"].children]) {
						if (drive) drive.children[0].fire("click");
						page.press("zoom-all");
						for (const times of drive ? [1] : [0.7, 1, 1.3, 1.8, 2.5, 4, 8, 20, 50]) {
							page.run(`view.scale = Math.min(wholeScale() * ${times}, CLOSEST)`);
							const shown = new Set(names());
							page.run("layers.parks = layers.trails = false");
							for (const name of names()) if (!shown.has(name)) lost.add(`${width} by ${height}, ${say(page)}, ${times} times: ${name}`);
							page.run("layers.parks = layers.trails = true");
						}
					}
				}
			}
		}
		assert.deepEqual([...lost].slice(0, 10), []);
	},
	"a click on a park, a landmark or a trail starts a drive at the nearest place, as anywhere": () => {
		for (const at of [[500, 150], [-400, 250], [300, -200], [-500, 709], [150, 720]]) {
			const page = openPage(file, { change: addOneOfEach });
			const [x, y] = besideFirst(page, ...at);
			page.look(x, y, 0.5);
			page.click(...page.run(`toScreen(${x}, ${y})`));
			assert.equal(say(page), "From " + page.run(`nearestOf(stops, ${x}, ${y}).name`));
			assert(!Object.values(NEW_NAMES).some((name) => say(page).includes(name)));
		}
	},
	"a note on or beside a park, a landmark or a trail says so": () => {
		const page = openPage(file, { change: (data) => {
			data.places = data.places.filter((place) => place.is_stop).slice(0, 1);    // so that no other place is nearer
			data.targets = [];
			data.roads = data.roads.filter((road) => road.kind !== "trail");
			data.grounds = [];
			data.landmarks = [];
			addOneOfEach(data);
		} });
		const first = page.data.places[0].name;
		const wanted = [[[500, 150], "the Try Reservoir"], [[500, 215], "the Try Reservoir"], [[500, 231], "the Try Reservoir"], [[500, 265], NEW_NAMES.park],
			[[250, 400], NEW_NAMES.park], [[700, 500], "The Try Zoo"],
			[[-400, 250], "Try Cemetery"], [[300, -200], NEW_NAMES.landmark], [[330, -230], NEW_NAMES.landmark], [[-500, 730], "the Try Trail"], [[4, 3], first]];
		assertNotesSayWhere(page, wanted);
	},
	"a trail stands for a note only within 60 m of it": () => {
		const page = openPage(file, { change: (data) => {
			data.places = data.places.filter((place) => place.is_stop).slice(0, 1);
			data.targets = [];
			data.roads = data.roads.filter((road) => road.kind !== "trail");
			addOneOfEach(data);
			data.grounds = [];
			data.landmarks = [];
		} });
		const first = page.data.places[0].name;
		// The Try Trail is at 711 m there. The other trail is over 200 m off, the one place over 900 m, and there is
		// nothing else that a note can be near.
		const wanted = [[[700, 611], first], [[700, 681], "the Try Trail"], [[700, 646], first], [[700, 656], "the Try Trail"]];
		assertNotesSayWhere(page, wanted);
	},
	"a note on a reservoir in a park says so, unless a place is within 25 m": () => {
		const entrance = "Try Entrance";
		const page = openPage(file, { change: (data) => {
			data.places = data.places.filter((place) => place.is_stop).slice(0, 1);
			data.targets = [];
			data.grounds = [];
			data.landmarks = [];
			addOneOfEach(data);
			const [cx, cy] = data.places[0].at;
			data.places.push({ ...data.places[0], name: entrance, at: [cx + 500, cy + 215] });    // 15 m south of the reservoir
		} });
		const wanted = [[[500, 185], "the Try Reservoir"], [[500, 191], entrance], [[500, 160], "the Try Reservoir"], [[500, 260], entrance],
			[[500, 280], NEW_NAMES.park], [[700, 500], "The Try Zoo"]];
		assertNotesSayWhere(page, wanted);
	},
	"the legend explains the marks that are on the map, and no others": () => {
		const kinds = ["park", "zoo", "cemetery", "basin", "footprint", "trail"];
		const shownIn = (page) => page.legend.filter((item) => kinds.includes(item.dataset.kind) && !item.hidden).map((item) => item.dataset.kind).sort();
		assert.deepEqual(shownIn(openPage(file, { change: addOneOfEach })), [...kinds].sort());
		const none = openPage(file, { change: (data) => Object.assign(data, { grounds: [], landmarks: [] }) });
		assert.deepEqual(shownIn(none), none.data.roads.some((road) => road.kind === "trail") ? ["trail"] : []);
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
				const page = openPage(file, { width, height, dots, change: addOneOfEach });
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
				assert.deepEqual(wanted.filter((name) => !isNamed(labels, name)), [], at);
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
	"a listed drive shown on the whole map takes no needed name, and shrinks none by more than a size": () => {
		const faults = [];
		for (const [width, height] of WINDOWS) {
			for (const isFolded of [false, true]) {
				const where = `${width} by ${height}, the panel ${isFolded ? "folded" : "open"}`;
				const page = openPage(file, { width, height });
				if (isFolded) page.press("panel-fold");
				page.elements["targets-list"].children.forEach((item) => {
					page.press("zoom-all");
					item.children[0].fire("click");
					page.draw();
					const drive = say(page);
					const fault = faultOfEnds(page);
					if (fault) faults.push(`${where}, ${drive}: ${fault}`);
					const { names, sizes } = lossesToDrive(page);
					if (names.length || sizes > 1) faults.push(`${where}, ${drive}: ${sizes} sizes smaller, without ${names.join(", ") || "none"}`);
				});
			}
		}
		assert.deepEqual(faults, []);
	},
	"both ends of a drive are named, each beside its own dot, however close they are and at the edge of the map": () => {
		const first = openPage(file);
		const stops = first.run("stops.map(({ name, at }) => ({ name, at }))");
		const far = (i, j) => Math.hypot(stops[i].at[0] - stops[j].at[0], stops[i].at[1] - stops[j].at[1]);
		const [left, top, right, bottom] = first.data.box;
		const toEdge = ([x, y]) => Math.min(x - left, y - top, right - x, bottom - y);
		const free = stops.map((_, i) => i).filter((i) => canClick(first, i));
		const byEdge = [...free].sort((i, j) => toEdge(stops[i].at) - toEdge(stops[j].at));
		const pairs = free.flatMap((i) => free.filter((j) => j > i).map((j) => [i, j]));
		const close = pairs.sort((a, b) => far(...a) - far(...b)).slice(0, 6);
		const edge = byEdge.slice(0, 4).flatMap((i) => [[i, byEdge[byEdge.length - 1]], [byEdge.find((j) => j !== i), i]]);
		const faults = [];
		for (const [width, height, isTouch] of [...WINDOWS, [375, 812, true]]) {
			const page = openPage(file, { width, height, isTouch: Boolean(isTouch) });
			for (const [i, j] of [...close, ...edge]) {
				if (i === j) continue;
				page.press("drive-clear");
				clickStop(page, i);
				clickStop(page, j);
				for (const times of [1, 1.6, 4]) {
					page.run(`view.scale = wholeScale() * ${times}`);
					const fault = faultOfEnds(page);
					if (fault) faults.push(`${width} by ${height}, ${times} times the whole map, ${stops[i].name} to ${stops[j].name}: ${fault}`);
				}
			}
		}
		assert.deepEqual(faults, []);
	},
	"on a phone every place a listed drive runs to has its name": () => {
		for (const [width, height] of [[375, 812], [390, 844]]) {
			const page = openPage(file, { width, height, isTouch: true });
			const full = page.run("areas.filter((area) => area.level === 'full').map((area) => area.name)");
			const labels = labelsOf(page);
			assert.deepEqual(neededNames(page).filter((name) => !full.includes(name) && !isNamed(labels, name)), [], `at ${width} by ${height}`);
		}
	},
	"from any distance no name runs into another, none is too small, and full neighborhoods stand out": () => {
		const drive = pairOf(openPage(file), true);
		for (const hasDrive of [false, true]) {
			const page = openPage(file, { change: addOneOfEach });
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
				if (scale >= whole) assert.deepEqual(wanted.filter((name) => !isNamed(labels, name)), [], "at " + scale);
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
