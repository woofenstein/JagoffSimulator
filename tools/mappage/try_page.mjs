// Tries out a map page without a browser, in the stand-in of stand_in.mjs:
//     node tools/mappage/try_page.mjs artifacts/map_small.html
// It says what fails, and exits 1 when anything does. Any page that `bash tools/map.sh draw` wrote will do. Give
// words after the file to run only the checks that have them in their names.

import assert from "assert/strict";
import fs from "fs";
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

// The first place of the map a drive can start at, and lines round it, given in metres from there and packed as the page has them.
function aroundFirst(data) {
	const at = data.places.find((place) => place.is_stop).at;
	const pack = (points) => {
		const units = points.map((point) => point.map((figure, i) => Math.round((at[i] + figure) / data.unit)));
		return units.flatMap(([x, y], i) => (i ? [x - units[i - 1][0], y - units[i - 1][1]] : [x, y]));
	};
	const road = (kind, name, points, spans = []) => {
		const along = points.map((_, i) => points.slice(1, i + 1).reduce((sum, [x, y], k) => sum + Math.hypot(x - points[k][0], y - points[k][1]), 0));
		const steps = along.map((metres, i) => Math.round((metres - (i ? along[i - 1] : 0)) / data.unit));
		return { kind, name, line: pack(points), steps, spans };
	};
	return { at, pack, road, rectangle: (left, top, right, bottom) => pack([[left, top], [right, top], [right, bottom], [left, bottom], [left, top]]) };
}

// Puts one of every ground, a landmark and a trail with a bridge on the map, round its first place, whatever the map
// has of its own. One more trail is nowhere straight enough for its name to run along it. Two of the parks and two of
// the streets have one name and lie side by side, and the reservoir and the zoo are in the park.
const NEW_NAMES = { park: "Try <b>Park</b> & Co", basin: "Try Reservoir", zoo: "The Try Zoo", cemetery: "Try Cemetery", twins: "Try Commons",
	landmark: "Try <i>Tower</i>", trail: "Try Trail", bridge: "Try Trail Bridge", winding: "Try Winding Trail", lanes: "Try Lanes" };
function addOneOfEach(data) {
	const { at: [cx, cy], road, rectangle } = aroundFirst(data);
	const ground = (kind, name, left, top, right, bottom) => ({ kind, name, at: [cx + (left + right) / 2, cy + (top + bottom) / 2],
		rings: [rectangle(left, top, right, bottom)], open: kind === "park" ? [rectangle(left, top, right, bottom)] : [], has_woods: false });
	data.grounds.push(ground("park", NEW_NAMES.park, 100, 50, 900, 650), ground("cemetery", NEW_NAMES.cemetery, -700, 50, -100, 450),
		ground("park", NEW_NAMES.twins, -400, -300, -200, -100), ground("park", NEW_NAMES.twins, -190, -300, -20, -100),
		ground("basin", NEW_NAMES.basin, 400, 100, 600, 200), ground("zoo", NEW_NAMES.zoo, 650, 450, 800, 600));
	data.landmarks.push({ name: NEW_NAMES.landmark, kind: "building", at: [cx + 300, cy - 200], footprint: [40, 20], bearing: 90 });
	data.roads.push(road("trail", NEW_NAMES.trail, [[-900, 700], [0, 720], [300, 720], [1200, 700]], [{ kind: "bridge", name: NEW_NAMES.bridge, from: 9000, to: 12000 }]),
		road("trail", NEW_NAMES.winding, Array.from({ length: 26 }, (_, i) => [-600 + 60 * i, 900 + 50 * (i % 2)])),
		road("local", NEW_NAMES.lanes, [[-650, 300], [-150, 300]]), road("local", NEW_NAMES.lanes, [[-650, 360], [-150, 360]]));
}

// Puts a side street with a name close beside a main street with one, another without a name, a flight of steps, a park
// path, a stadium that lies aslant, a trailhead, and a park of woods on the map, clear of what addOneOfEach() puts there.
// The woods have a patch of open ground with woods inside it, which run the other way round.
const STREET_NAMES = { street: "Try Side Street", steps: "Try Steps Way", stadium: "Try Stadium", trailhead: "Try trailhead", woods: "Try Woods" };
function addStreets(data) {
	const { at: [cx, cy], pack, road, rectangle } = aroundFirst(data);
	data.roads.push(road("main", "Try Main Street", [[-650, -430], [-150, -430]]));
	data.streets.push({ kind: "local", name: STREET_NAMES.street, line: pack([[-650, -450], [-150, -450]]) }, { kind: "local", line: pack([[-400, -450], [-400, -600]]) },
		{ kind: "steps", name: STREET_NAMES.steps, line: pack([[-150, -450], [-150, -340]]) }, { kind: "path", line: pack([[-100, -500], [0, -560], [120, -520]]) });
	data.landmarks.push({ name: STREET_NAMES.stadium, kind: "stadium", at: [cx + 500, cy - 500], footprint: [110, 85], bearing: 30 },
		{ name: STREET_NAMES.trailhead, kind: "trailhead", at: [cx + 250, cy - 450], footprint: [30, 20], bearing: 37 });
	data.grounds.push({ kind: "park", name: STREET_NAMES.woods, at: [cx + 900, cy - 380], rings: [rectangle(700, -700, 1100, -350)], has_woods: true,
		open: [rectangle(800, -650, 1000, -450), pack([[880, -570], [880, -530], [920, -530], [920, -570], [880, -570]])] });
}
// One landmark of each kind that a map may have, in three rows, and the kinds that lie flat on the ground.
const FLAT_KINDS = ["court", "sand_court", "pool", "dog_park", "track", "playground", "garden", "car_park"];
const LANDMARK_KINDS = ["building", "tower", "church", "hall", "works", "mall", "stadium", "monument", "statue", "overlook", "trailhead", ...FLAT_KINDS];
const kindAt = (i) => [100 + 100 * (i % 7), 100 + 100 * Math.floor(i / 7)];
function addEveryKind(data) {
	const [cx, cy] = aroundFirst(data).at;
	LANDMARK_KINDS.forEach((kind, i) => data.landmarks.push({ name: "Try " + kind, kind, at: [cx + kindAt(i)[0], cy + kindAt(i)[1]], footprint: [24, 14], bearing: 60 }));
}
// Leaves nothing on the map but its first place, so that a check has it to itself.
function clearMap(data) {
	data.places = data.places.filter((place) => place.is_stop).slice(0, 1);
	Object.assign(data, { targets: [], roads: [], grounds: [], landmarks: [], streets: [], areas: [], links: [], rivers: [] });
}

const addAll = (data) => { addOneOfEach(data); addStreets(data); };
const withoutStreets = (data) => Object.assign(data, { streets: [] });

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

// All that is drawn in the window now, as `counts.list` in the stand-in has it: {box, words, alpha}, and for a fill its
// `path` and `rule` too.
function drawnNow(page) {
	page.counts.list = [];
	page.run("paint(0, 0, canvas.width, canvas.height)");
	const list = page.counts.list;
	page.counts.list = null;
	return list;
}

// Whether a fill covers a place of the map, given in the metres its path is in.
function covers({ path, rule }, x, y) {
	let crossed = 0;
	let turns = 0;
	let first = null;
	let last = null;
	const edge = ([x1, y1], [x2, y2]) => {
		if (y1 > y === y2 > y || x >= x1 + ((y - y1) / (y2 - y1)) * (x2 - x1)) return;
		crossed += 1;
		turns += y2 > y1 ? 1 : -1;
	};
	for (const [kind, ...at] of path.steps) {
		if (kind === "move") first = at;
		else edge(last, kind === "close" ? first : at);
		last = kind === "close" ? first : at;
	}
	return rule === "evenodd" ? crossed % 2 === 1 : turns !== 0;
}

// The names that switching these layers on takes from the map or moves, in every window, with the panel open and folded,
// from any distance and with each listed drive. Those of `off` are off all the while.
function namesLostTo(toggled, change, off = []) {
	const lost = new Set();
	const set = (names, isOn) => names.map((name) => `layers.${name} = ${isOn};`).join(" ");
	for (const [width, height, isTouch] of [...WINDOWS, [375, 812, true]]) {
		for (const isFolded of [false, true]) {
			const page = openPage(file, { width, height, isTouch: Boolean(isTouch), change });
			if (isFolded !== page.elements["panel-body"].hidden) page.press("panel-fold");
			const names = () => page.run("labelsNow().map(({ lines, font, x, y, angle }) => JSON.stringify([lines, font, x, y, angle]))");
			page.run(set(off, false));
			for (const drive of [null, ...page.elements["targets-list"].children]) {
				if (drive) drive.children[0].fire("click");
				page.press("zoom-all");
				for (const times of drive ? [1, 4] : [0.7, 1, 1.3, 1.8, 2.5, 4, 8, 20, 50]) {
					page.run(`view.scale = Math.min(wholeScale() * ${times}, CLOSEST)`);
					const shown = new Set(names());
					page.run(set(toggled, false));
					for (const name of names()) if (!shown.has(name)) lost.add(`${width} by ${height}, ${say(page)}, ${times} times: ${name}`);
					page.run(set(toggled, true));
				}
			}
		}
	}
	return [...lost].slice(0, 10);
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
		const has = { parks: page.data.grounds.length + page.data.landmarks.length > 0, trails: page.data.roads.some((road) => road.kind === "trail"),
			streets: page.data.streets.some(({ kind }) => kind === "local"), foot_ways: page.data.streets.some(({ kind }) => kind !== "local") };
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
	"each kind of landmark is drawn in a way of its own, what lies flat as ground and the rest with a sign": () => {
		const page = openPage(file, { change: (data) => { clearMap(data); addEveryKind(data); } });
		const looks = new Map();
		LANDMARK_KINDS.forEach((kind, i) => {
			const at = besideFirst(page, ...kindAt(i));
			page.look(...at, 3);
			const [x, y] = page.run(`toScreen(${at})`);
			const pieces = drawnNow(page).filter(({ box }) => box[0] >= x - 80 && box[2] <= x + 80 && box[1] >= y - 80 && box[3] <= y + 80);
			const isBuilt = pieces.some(({ words }) => words.startsWith("fill " + page.run("colors.landmark") + " "));
			assert.equal(isBuilt, !FLAT_KINDS.includes(kind) && kind !== "trailhead", `${kind} is drawn as a building, or not as one`);
			// Its look without where it is: the colors, and the corners of each piece as seen from its first.
			const shapeOf = ({ steps }) => steps.map(([kind, ...spot]) => kind + spot.map((figure, k) => Math.round(figure - steps[0][k + 1]))).join(" ");
			const look = pieces.filter(({ words }) => !words.startsWith("words Try")).map(({ words, path }) => words.split(" ").slice(0, 2).join(" ") + " " + (path ? shapeOf(path) : "")).join(", ");
			assert(look !== "", kind);
			assert(!looks.has(look), `${kind} looks as ${looks.get(look)} does`);
			looks.set(look, kind);
			assert(isNamed(labelsOf(page), "Try " + kind), `${kind} has no name`);
		});
	},
	"no name of a landmark, a park or a lake lies over a road, another lake or another landmark, or so near another name that the two read as one": () => {
		const faults = [];
		let named = 0;
		// Two pools of one name with it, which stand too far apart to share it and so near that the name of one could lie on the other.
		const page = openPage(file, { change: (data) => {
			addAll(data);
			const [cx, cy] = aroundFirst(data).at;
			for (const y of [100, 142]) data.landmarks.push({ name: "Try Twin Pool", kind: "pool", at: [cx + 1000, cy + y], footprint: [20, 20], bearing: 90 });
		} });
		const names = new Set([...page.data.landmarks, ...page.data.grounds].map(({ name }) => name));
		const roads = page.run("carRoads.map(({ kind, line }) => ({ kind, line: Array.from(line) }))");
		const outlines = page.run("landmarks.map((landmark) => ({ name: landmark.name, line: cornersOf(landmark, halfSizes(landmark)) })).concat(grounds.filter(({ kind }) => kind === 'basin').map(({ name, line }) => ({ name, line: Array.from(line), isLake: true })))");
		// Places all along a line, 3 m apart.
		const along = (line) => {
			const out = [];
			for (let k = 2; k < line.length; k += 2) {
				const steps = Math.ceil(Math.hypot(line[k] - line[k - 2], line[k + 1] - line[k - 1]) / 3);
				for (let i = 0; i <= steps; i++) out.push([0, 1].map((j) => line[k - 2 + j] + (i / (steps || 1)) * (line[k + j] - line[k - 2 + j])));
			}
			return out;
		};
		const roadPlaces = roads.map(({ kind, line }) => ({ kind, places: along(line) }));
		const outlinePlaces = outlines.map(({ name, line, isLake }) => ({ name, isLake, places: along(line) }));
		const inks = ["landmark-ink", ...page.run("Object.values(GROUNDS).map(({ ink }) => ink)")];
		for (const scale of [0.12, 0.2, 0.22, 0.31, 0.45, 0.6, 0.8, 1, 1.3, 1.8, 2.2, 4]) {
			page.run(`view.scale = ${scale}`);
			const labels = page.run("labelsNow().map(({ lines, x, y, width, size, ink }) => ({ ink, name: lines.join(' '), x, y, across: width / 2 / view.scale, up: (lines.length * size * 1.12) / 2 / view.scale }))").filter(({ ink }) => inks.includes(ink));
			for (const { name, ink, x, y, across, up } of labels.filter((label) => names.has(label.name))) {
				named += 1;
				const isOn = ([px, py], reach) => Math.abs(px - x) < across + reach && Math.abs(py - y) < up + reach;
				if (roadPlaces.some(({ kind, places }) => places.some((place) => isOn(place, page.run(`roadWidth("${kind}")`) / 2 / scale)))) faults.push(`${name} is on a road at ${scale}`);
				// The name of a lake may lie on that lake, but on no other thing that is called so. That of a landmark stands beside it.
				const farTo = ({ places }) => Math.min(...places.map(([px, py]) => Math.hypot(px - x, py - y)));
				const [own] = ink === "landmark-ink" ? [] : outlinePlaces.filter((outline) => outline.isLake && outline.name === name).sort((a, b) => farTo(a) - farTo(b));
				const on = outlinePlaces.find((outline) => outline !== own && outline.places.some((place) => isOn(place, 0)));
				if (on) faults.push(`${name} is on ${on.name} at ${scale}`);
			}
			const written = labels.filter(({ ink }) => ink === "landmark-ink");
			written.forEach((a, i) => written.slice(i + 1).forEach((b) => {
				const apart = Math.max(Math.abs(a.x - b.x) - a.across - b.across, Math.abs(a.y - b.y) - a.up - b.up) * scale;
				if (apart < 7) faults.push(`${a.name} and ${b.name} are ${apart.toFixed(1)} pixels apart at ${scale}`);
			}));
		}
		assert(named > 0);
		assert.deepEqual(faults.slice(0, 12), []);
	},
	"the name of a landmark takes the one side that is free, and waits where none is": () => {
		// A shed with a main street close by on every side, each wide of it by so many metres.
		const between = ([left, top, right, bottom]) => openPage(file, { change: (data) => {
			clearMap(data);
			const { at: [cx, cy], road } = aroundFirst(data);
			data.landmarks.push({ name: "Try Shed", kind: "building", at: [cx + 500, cy + 500], footprint: [10, 10], bearing: 90 });
			const [x1, y1, x2, y2] = [500 - left, 500 - top, 500 + right, 500 + bottom];
			data.roads.push(...[[[x1, y1], [x2, y1]], [[x2, y1], [x2, y2]], [[x2, y2], [x1, y2]], [[x1, y2], [x1, y1]], [[x1 - 60, y1 - 25], [x2 + 60, y1 - 25]], [[x1 - 60, y2 + 25], [x2 + 60, y2 + 25]],
				[[x1 - 25, y1 - 60], [x1 - 25, y2 + 60]], [[x2 + 25, y1 - 60], [x2 + 25, y2 + 60]]].map((points) => road("main", "", points)));
		} });
		const spot = (page) => {
			page.look(...besideFirst(page, 500, 500), 1);
			const label = page.run("labelsNow()").find(({ lines }) => lines.join(" ") === "Try Shed");
			return label && besideFirst(page, 0, 0).map((figure, i) => [label.x, label.y][i] - figure - 500);
		};
		assert.equal(spot(between([22, 22, 22, 22])), undefined, "shut in");
		for (const [sides, isThere] of [[[22, 22, 130, 22], ([x]) => x > 20], [[130, 22, 22, 22], ([x]) => x < -20], [[60, 60, 60, 22], ([, y]) => y < 0], [[60, 22, 60, 60], ([, y]) => y > 0]]) {
			const page = between(sides);
			const at = spot(page);
			assert(at && isThere(at), `${sides}: ${at}`);
		}
		const shut = between([22, 22, 22, 22]);
		shut.look(...besideFirst(shut, 500, 500), 4);
		assert(isNamed(labelsOf(shut), "Try Shed"), "from closer in there is room");
	},
	"a landmark is named only where its sign shows or its drawing is 8 pixels long": () => {
		// The dot of the first place takes the room of the shed's sign.
		const addShed = (data) => data.landmarks.push({ name: "Try Shed", kind: "building", at: aroundFirst(data).at, footprint: [10, 10], bearing: 90 });
		const seen = {};
		for (const change of [addAll, clearMap]) {
			const page = openPage(file, { change: (data) => { change(data); addShed(data); } });
			for (const scale of [0.12, 0.2, 0.31, 0.5, 0.7, 0.9, 1.3, 2.2, 4]) {
				page.run(`view.scale = ${scale}`);
				const names = labelsOf(page).map(({ name }) => name);
				const known = page.run("(labelsNow(), landmarks.map((landmark) => ({ name: landmark.name, at: landmark.at, long: Math.max(...landmark.footprint) * view.scale, hasSign: laid.marks.has(landmark) })))");
				for (const name of new Set(names)) {
					const mine = known.filter((landmark) => landmark.name === name);
					// Several side by side are one drawing.
					const areBeside = (a, b) => Math.hypot(a.at[0] - b.at[0], a.at[1] - b.at[1]) < 50;
					const isLong = mine.some((a) => a.long + Math.max(...mine.filter((b) => areBeside(a, b)).map((b) => Math.hypot(a.at[0] - b.at[0], a.at[1] - b.at[1]) * scale)) >= 8);
					assert(!mine.length || isLong || mine.some(({ hasSign }) => hasSign), `${name} at ${scale}`);
				}
				const shed = known.find(({ name }) => name === "Try Shed");
				seen[scale] = [shed.hasSign, names.includes("Try Shed")];
			}
		}
		assert.deepEqual([seen[0.5], seen[0.7]], [[false, false], [false, false]]);
		assert.deepEqual([seen[0.9], seen[1.3]], [[false, true], [false, true]]);
	},
	"what the map says is named first takes the one free place": () => {
		for (const first of ["Try North Shed", "Try South Shed"]) {
			const page = openPage(file, { change: (data) => {
				clearMap(data);
				const { at: [cx, cy], road } = aroundFirst(data);
				// Shut in by main streets but for one place to the right.
				for (const [name, y] of [["Try North Shed", 494], ["Try South Shed", 506]]) data.landmarks.push({ name, kind: "pool", at: [cx + 500, cy + y], footprint: [10, 10], bearing: 90, named_first: name === first });
				const [x1, y1, x2, y2] = [484, 480, 640, 520];
				data.roads.push(...[[[x1, y1], [x2, y1]], [[x2, y1], [x2, y2]], [[x2, y2], [x1, y2]], [[x1, y2], [x1, y1]], ...[25, 50].flatMap((off) => [[[x1 - 60, y1 - off], [x2 + 60, y1 - off]], [[x1 - 60, y2 + off], [x2 + 60, y2 + off]]]),
					...[25, 50, 75].map((off) => [[x1 - off, y1 - 60], [x1 - off, y2 + 60]])].map((points) => road("main", "", points)));
			} });
			page.look(...besideFirst(page, 500, 500), 1);
			assert.deepEqual(Array.from(labelsOf(page), ({ name }) => name).filter((name) => name.endsWith("Shed")), [first]);
		}
	},
	"all that the map says is named first is named at a pixel to a metre": () => {
		const page = openPage(file, { width: 1500, height: 1000 });
		const first = new Set([...page.data.landmarks, ...page.data.grounds].filter((thing) => thing.named_first).map(({ name }) => name));
		if (!first.size) return "nothing is named first on this map";
		page.run("view.scale = 1");
		const names = Array.from(labelsOf(page), ({ name }) => name);
		assert.deepEqual([...first].filter((name) => !names.includes(name)), []);
	},
	"no two names of a landmark and a trailhead side by side read as one": () => {
		for (let apart = 60; apart <= 130; apart += 5) {
			const page = openPage(file, { change: (data) => {
				clearMap(data);
				const [cx, cy] = aroundFirst(data).at;
				for (const [name, kind, x] of [["Try Shed", "building", 400], ["Try trailhead", "trailhead", 400 + apart]]) data.landmarks.push({ name, kind, at: [cx + x, cy + 400], footprint: [10, 10], bearing: 90 });
			} });
			page.look(...besideFirst(page, 400, 400), 1);
			const [a, b] = ["Try Shed", "Try trailhead"].map((name) => labelsOf(page).find((label) => label.name === name).boxes[0]);
			assert(Math.max(a[0] - b[2], b[0] - a[2]) >= 13 || Math.max(a[1] - b[3], b[1] - a[3]) >= 9, `${apart} m apart`);
		}
	},
	"what is named first has its name on its own side of the road where there is a place, and across it where there is none": () => {
		// A pool with main streets close by on its right, over it and under it. On its left are side streets, which its name may lie over, or main
		// streets, which it may not.
		const spotBy = (kindOnLeft) => {
			const page = openPage(file, { change: (data) => {
				clearMap(data);
				const { at: [cx, cy], pack, road } = aroundFirst(data);
				data.landmarks.push({ name: "Try Pool", kind: "pool", at: [cx + 500, cy + 500], footprint: [10, 10], bearing: 90, named_first: true });
				data.roads.push(...[[[512, 290], [512, 720]], [[300, 482], [700, 482]], [[300, 518], [700, 518]]].map((points) => road("main", "", points)));
				for (let x = 360; x < 495; x += 4) {
					const line = [[x, 290], [x, 720]];
					if (kindOnLeft === "main") data.roads.push(road("main", "", line));
					else data.streets.push({ kind: "local", line: pack(line) });
				}
			} });
			page.look(...besideFirst(page, 500, 500), 1);
			return page.run("labelsNow()").find(({ lines }) => lines.join(" ") === "Try Pool").x - besideFirst(page, 500, 0)[0];
		};
		const [own, across] = ["street", "main"].map(spotBy);
		assert(own < 0 && across > 0, `${own} and ${across}`);
	},
	"a stadium takes no place from what is named first while that has another": () => {
		// The one place of the stadium's name is under it, which is the nearest one to the pool below too.
		const page = openPage(file, { change: (data) => {
			clearMap(data);
			const { at: [cx, cy], road } = aroundFirst(data);
			data.landmarks.push({ name: "Try Pool", kind: "pool", at: [cx + 500, cy + 500], footprint: [10, 10], bearing: 90, named_first: true }, { name: "Try Bowl", kind: "stadium", at: [cx + 500, cy + 455], footprint: [20, 20], bearing: 90 });
			data.roads.push(road("main", "", [[300, 437], [700, 437]]));
		} });
		page.look(...besideFirst(page, 500, 500), 1);
		assert.deepEqual(["Try Bowl", "Try Pool"].filter((name) => !isNamed(labelsOf(page), name)), []);
	},
	"a line from a name does not end by another thing": () => {
		// A pool with a court against its right side, and a street close over it, to the left of it and under it.
		const page = openPage(file, { change: (data) => {
			clearMap(data);
			const { at: [cx, cy], road } = aroundFirst(data);
			for (const [name, kind, x, footprint] of [["Try Pool", "pool", 500, [4, 10]], ["Try Court", "court", 512.5, [20, 10]]]) data.landmarks.push({ name, kind, at: [cx + x, cy + 500], footprint, bearing: 90 });
			data.roads.push(...[[[485, 487.5], [700, 487.5]], [[490.5, 489], [490.5, 511]], ...[16, 28, 40, 52, 64].map((down) => [[300, 500 + down], [700, 500 + down]])].map((points) => road("main", "", points)));
		} });
		page.look(...besideFirst(page, 500, 500), 1);
		const label = page.run("labelsNow()").find(({ lines }) => lines.join(" ") === "Try Pool");
		assert(label && label.leader, "it stands across the street from its pool");
		const [x, y] = besideFirst(page, 0, 0).map((figure, i) => label.leader[2 + i] - figure);
		assert(Math.hypot(Math.max(502.5 - x, 0), Math.max(495 - y, 0, y - 505)) >= 3, `it ends at ${x}, ${y}`);
	},
	"a line from a name ends on what it names and by nothing else, crosses no name, and is there wherever a road lies between": () => {
		const page = openPage(file, { change: addAll });
		const roads = page.run("carRoads.map(({ line }) => Array.from(line))").flatMap((line) => Array.from({ length: line.length / 2 - 1 }, (_, i) => line.slice(2 * i, 2 * i + 4)));
		const sideOf = ([x1, y1, x2, y2], x, y) => Math.sign((x2 - x1) * (y - y1) - (y2 - y1) * (x - x1));
		const cross = (a, b) => sideOf(a, b[0], b[1]) * sideOf(a, b[2], b[3]) < 0 && sideOf(b, a[0], a[1]) * sideOf(b, a[2], a[3]) < 0;
		const [faults, gapToLine] = [[], page.run("gapToLine")];
		let lines = 0;
		for (const scale of [0.12, 0.2, 0.25, 0.31, 0.4, 0.5, 0.65, 0.8, 1, 1.3, 1.8, 2.2, 3, 4]) {
			page.run(`view.scale = ${scale}`);
			// All in metres: the outline of each thing as it is drawn, and of its sign.
			const things = page.run(`(() => {
				const names = labelsNow();
				const drawn = [...landmarks, ...trailheads].flatMap((landmark) => {
					const sign = laid.marks.get(landmark) || laid.signs.get(landmark);
					const half = sign && ((isTrailhead(landmark) ? signSize() : markSize(landmark)) / 2 + 1) / view.scale;
					const outlines = isTrailhead(landmark) && !isGroundShown(landmark) ? [] : [cornersOf(landmark, drawnHalfSizes(landmark).map((figure) => figure / view.scale))];
					if (sign) outlines.push([[-1, -1], [1, -1], [1, 1], [-1, 1], [-1, -1]].flatMap(([x, y]) => [sign[0] + x * half, sign[1] + y * half]));
					return outlines.map((line) => ({ name: landmark.name, line: Array.from(line), landmark }));
				});
				return [...drawn, ...grounds.map(({ name, line }) => ({ name, line: Array.from(line), isGround: true }))];
			})()`);
			const labels = page.run("labelsNow().map((label) => ({ ...label, name: label.lines.join(' '), boxes: textBoxes(label.x, label.y, label.width / view.scale, (label.lines.length * label.size * 1.12) / view.scale, label.angle) }))");
			const inks = page.run("Object.values(GROUNDS).map(({ ink }) => ink)");
			for (const label of labels.filter(({ ink, name }) => ink === "landmark-ink" || (inks.includes(ink) && things.some((thing) => thing.isGround && thing.name === name)))) {
				const isGround = inks.includes(label.ink);
				const own = things.filter((thing) => thing.name === label.name && Boolean(thing.isGround) === isGround);
				if (label.leader) {
					lines += 1;
					const [x1, y1, x2, y2] = label.leader;
					if (!own.some(({ line }) => gapToLine(line, x2, y2) * scale < 0.6)) faults.push(`the line of ${label.name} ends on nothing of it at ${scale}`);
					const other = things.find((thing) => !thing.isGround && thing.name !== label.name && (page.run("isWithin")(thing.line, x2, y2) || gapToLine(thing.line, x2, y2) * scale < 2.9));
					if (other) faults.push(`the line of ${label.name} ends by ${other.name} at ${scale}`);
					const long = Math.hypot(x2 - x1, y2 - y1) * scale;
					for (let at = 1; at < long - 5; at++) {
						const [x, y] = [x1 + (at / long) * (x2 - x1), y1 + (at / long) * (y2 - y1)];
						const over = labels.find((one) => one !== label && one.boxes.some((box) => meet(box, [x, y, x, y])));
						if (!over) continue;
						faults.push(`the line of ${label.name} crosses ${over.name} at ${scale}`);
						break;
					}
				} else if (!(isGround && own.some(({ line }) => page.run("isWithin")(line, label.x, label.y)))) {
					// The shortest way from the name to what it names.
					const [left, top, right, bottom] = label.boxes[0];
					let [way, least] = [null, Infinity];
					for (const { line } of own) {
						for (let k = 2; k < line.length; k += 2) {
							const steps = Math.ceil((Math.hypot(line[k] - line[k - 2], line[k + 1] - line[k - 1]) * scale) / 2) || 1;
							for (let i = 0; i <= steps; i++) {
								const [x, y] = [0, 1].map((j) => line[k - 2 + j] + (i / steps) * (line[k + j] - line[k - 2 + j]));
								const from = [Math.min(Math.max(x, left), right), Math.min(Math.max(y, top), bottom)];
								const far = Math.hypot(x - from[0], y - from[1]);
								if (far < least) [way, least] = [[...from, x, y], far];
							}
						}
					}
					if (!way) faults.push(`${label.name} is there at ${scale} with nothing to name`);
					else if (roads.some((road) => cross(road, way))) faults.push(`a road lies between ${label.name} and its thing at ${scale}, and no line`);
				}
			}
		}
		assert(lines > 0);
		assert.deepEqual(faults.slice(0, 15), []);
	},
	"the name of a park finds the clear place within it, over side streets if need be, and stands beside it where there is none": () => {
		// A park with streets across all of it but for a corner, which is too narrow for the name in one line.
		const spotIn = (isShut, minor = false) => {
			const page = openPage(file, { change: (data) => {
				clearMap(data);
				const { at: [cx, cy], pack, road, rectangle } = aroundFirst(data);
				data.grounds.push({ kind: "park", name: "Try Meadow Park", at: [cx + 500, cy + 500], rings: [rectangle(300, 300, 700, 700)], open: [], has_woods: false, named_first: false });
				for (let y = 310; y < 700; y += 12) data.roads.push(road("main", "", [[300, y], [isShut || y < 610 ? 700 : 605, y]]));
				if (minor) data.streets.push({ kind: "local", line: pack([[650, 600], [650, 700]]) });
			} });
			page.look(...besideFirst(page, 500, 500), 1);
			const label = page.run("labelsNow()").find(({ lines }) => lines.join(" ") === "Try Meadow Park");
			return label && besideFirst(page, 0, 0).map((figure, i) => [label.x, label.y][i] - figure);
		};
		for (const minor of [false, true]) {
			const [x, y] = spotIn(false, minor) || [];
			assert(x > 605 && x < 700 && y > 610 && y < 700, `${x}, ${y}`);
		}
		const [x, y] = spotIn(true) || [];
		assert(x < 300 || x > 700 || y < 300 || y > 700, `${x}, ${y}`);
	},
	"a lake or a park that its name does not fit on has it beside it": () => {
		const page = openPage(file, { change: (data) => {
			clearMap(data);
			const { at: [cx, cy], rectangle } = aroundFirst(data);
			for (const [name, left, right] of [["Try Narrow Pond", 300, 320], ["Try Wide Pond", 700, 900]]) {
				data.grounds.push({ kind: name.includes("Narrow") ? "park" : "basin", name, at: [cx + (left + right) / 2, cy + 340], rings: [rectangle(left, 310, right, 370)], open: [], has_woods: false, named_first: false });
			}
		} });
		for (const scale of [0.3, 0.6, 1]) {
			page.run(`view.scale = ${scale}`);
			const spot = (name) => page.run("labelsNow()").find(({ lines }) => lines.join(" ") === name);
			const [narrow, wide] = ["Try Narrow Pond", "Try Wide Pond"].map(spot);
			const [left, right] = [300, 320].map((x) => besideFirst(page, x, 0)[0]);
			assert(narrow, `at ${scale}`);
			assert(narrow.x + narrow.width / 2 / scale <= left || narrow.x - narrow.width / 2 / scale >= right || Math.abs(narrow.y - besideFirst(page, 0, 340)[1]) > 30, `at ${scale}`);
			const [x, y] = besideFirst(page, 800, 340);
			assert(Math.abs(wide.x - x) < 100 && Math.abs(wide.y - y) < 30, `at ${scale}`);
		}
	},
	"the small things of a park wait for the zoom that side streets are named from": () => {
		const page = openPage(file, { change: (data) => {
			clearMap(data);
			const { at: [cx, cy], rectangle } = aroundFirst(data);
			data.areas.push({ name: "Try Full", level: "full", at: [cx - 900, cy], rings: [rectangle(-1500, -1500, 1500, 1500)], mains: 1, outer: [], inner: [] });
			data.grounds.push({ kind: "park", name: "Try Park", at: [cx + 600, cy + 600], rings: [rectangle(400, 400, 800, 800)], open: [], has_woods: false, named_first: false });
			for (const [name, kind, x] of [["Try In Shed", "building", 600], ["Try Out Shed", "building", -600], ["Try In Bowl", "stadium", 480]]) data.landmarks.push({ name, kind, at: [cx + x, cy + 700], footprint: [30, 30], bearing: 90, named_first: false });
		} });
		const shown = (scale) => {
			page.run(`view.scale = ${scale}`);
			return Array.from(page.run("(labelsNow(), landmarks.filter((landmark) => laid.marks.has(landmark)).map(({ name }) => name))")).sort();
		};
		assert.deepEqual([shown(0.13), shown(0.2)], [["Try In Bowl", "Try Out Shed"], ["Try In Bowl", "Try In Shed", "Try Out Shed"]]);
	},
	"things of one name side by side share it, and those far apart have one each": () => {
		const page = openPage(file, { change: (data) => {
			clearMap(data);
			const [cx, cy] = aroundFirst(data).at;
			for (const [x, y] of [[300, 300], [300, 330], [300, 360], [900, 900]]) data.landmarks.push({ name: "Try Courts", kind: "court", at: [cx + x, cy + y], footprint: [24, 11], bearing: 90 });
		} });
		for (const scale of [0.5, 1, 2, 4]) {
			page.run(`view.scale = ${scale}`);
			const spots = page.run("labelsNow()").filter(({ lines }) => lines.join(" ") === "Try Courts").map(({ x, y }) => besideFirst(page, 0, 0).map((figure, i) => [x, y][i] - figure));
			assert.equal(spots.length, 2, `at ${scale}`);
			assert.equal(spots.filter(([x]) => x > 600).length, 1, `at ${scale}`);
		}
	},
	"a side street that goes on as a road has its name on both, and a side street beside another of its name does not": () => {
		const page = openPage(file, { change: (data) => {
			clearMap(data);
			const { pack, road } = aroundFirst(data);
			data.roads.push(road("local", "Try Heber Street", [[200, 400], [500, 400]]));
			data.streets.push({ kind: "local", name: "Try Heber Street", line: pack([[500, 400], [800, 400]]) });
			for (const y of [700, 760]) data.streets.push({ kind: "local", name: "Try Twin Lanes", line: pack([[200, y], [500, y]]) });
		} });
		for (const scale of [0.6, 1]) {
			page.look(...besideFirst(page, 500, 400), scale);
			const count = (name) => labelsOf(page).filter((label) => label.name === name).length;
			assert.deepEqual([count("Try Heber Street"), count("Try Twin Lanes")], [2, 1], `at ${scale}`);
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
	"the names of parks, landmarks and trails show as they were typed, a ground's within it or beside it": () => {
		const page = openPage(file, { change: addOneOfEach });
		const seen = new Set();
		for (const at of [[500, 300], [-400, 250], [-300, -200], [300, -200], [150, 700], [150, 925]]) {
			for (const scale of [0.15, 0.3, 0.6, 1.2, 2.4]) {
				page.look(...besideFirst(page, ...at), scale);
				labelsOf(page).forEach(({ name }) => seen.add(name));
				for (const label of page.run("labelsNow().map(({ lines, x, y }) => ({ name: lines.join(' '), x, y }))")) {
					const grounds = page.run("grounds").filter(({ name }) => name === label.name && !page.data.places.some((place) => place.name === name));
					const isAt = ({ line }) => page.run("isWithin")(line, label.x, label.y) || page.run("gapToLine")(line, label.x, label.y) * scale < 150;
					assert(!grounds.length || grounds.some(isAt), `${label.name} at ${scale}`);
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
	"of two roads of one name, and of two bridges, the longer has it": () => {
		// The short one lies in line with the long one, nearer than two places of one name may be. Either may come first in the file.
		const [long, short] = [[[200, 400], [700, 400]], [[750, 400], [950, 400]]];
		for (const [name, kind, isBridge] of [["Try Shore Drive", "local", false], ["Try Shore Trail", "trail", false], ["Try Twin Bridge", "local", true]]) {
			for (const both of [[long, short], [short, long]]) {
				const page = openPage(file, { change: (data) => {
					clearMap(data);
					const { road } = aroundFirst(data);
					data.roads.push(...both.map((points) => road(kind, isBridge ? "" : name, points, isBridge ? [{ kind: "bridge", name, from: 0, to: (points[1][0] - points[0][0]) / data.unit }] : [])));
				} });
				page.run("view.scale = 1");
				const spots = page.run("labelsNow()").filter(({ lines }) => lines.join(" ") === name).map(({ x }) => Math.round(x - besideFirst(page, 0, 0)[0]));
				assert(spots.length === 1 && spots[0] > 200 && spots[0] < 700, `${name}, the ${both[0] === long ? "long" : "short"} one first: ${spots}`);
			}
		}
	},
	"Lake Drive has its name on the long road past the lake, the pool and the dog park, not on the short way by the zoo": () => {
		const page = openPage(file, { width: 1500, height: 1000 });
		const drives = page.run("carRoads.filter(({ name }) => name === 'Lake Drive').map(({ length, line }) => ({ length, line: Array.from(line) }))").sort((a, b) => b.length - a.length);
		if (drives.length < 2) return "there are no two roads of that name on this map";
		for (const scale of [0.65, 1, 1.6]) {
			page.run(`view.scale = ${scale}`);
			const gaps = page.run("labelsNow()").filter(({ lines }) => lines.join(" ") === "Lake Drive").map(({ x, y }) => page.run("gapToLine")(drives[0].line, x, y) * scale);
			assert(gaps.some((gap) => gap < 20), `at ${scale}: ${gaps.length ? gaps.map((gap) => Math.round(gap)).join(" and ") + " pixels off" : "no name"}`);
		}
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
			data.landmarks.push(...[[left, top], [right, top], [left, bottom], [right, bottom]].map((at, i) => ({ name: "Try Corner Number " + i, kind: "building", at, footprint: [10, 10], bearing: 90 })));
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
		// Those of side streets come after them, and may take what room they leave.
		for (const change of [null, addAll]) assert.deepEqual(namesLostTo(["parks", "trails"], change, ["streets", "foot_ways"]), []);
	},
	"side streets, steps and paths take no name from the map, and move none": () => {
		for (const change of [null, addAll]) assert.deepEqual(namesLostTo(["streets", "foot_ways"], change), []);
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
			withoutStreets(data);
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
			withoutStreets(data);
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
			withoutStreets(data);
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
		const kinds = ["park", "woods", "zoo", "cemetery", "basin", "trail", ...LANDMARK_KINDS];
		const shownIn = (page) => page.legend.filter((item) => kinds.includes(item.dataset.kind) && !item.hidden).map((item) => item.dataset.kind).sort();
		const all = openPage(file, { change: (data) => { addAll(data); addEveryKind(data); } });
		assert.deepEqual(shownIn(all), [...kinds].sort());
		for (const { dataset, drawing } of all.legend.filter((item) => LANDMARK_KINDS.includes(item.dataset.kind) && item.dataset.kind !== "trailhead")) {
			assert(drawing.children.length > 0, `${dataset.kind} has no picture`);
		}
		const none = openPage(file, { change: (data) => Object.assign(data, { grounds: [], landmarks: [] }) });
		assert.deepEqual(shownIn(none), none.data.roads.some((road) => road.kind === "trail") ? ["trail"] : []);
	},
	"side streets lie under every road, faint on the whole map and at full strength two presses in": () => {
		for (const [width, height, isTouch] of [...WINDOWS, [375, 812, true]]) {
			const page = openPage(file, { width, height, isTouch: Boolean(isTouch), change: addAll });
			const [edge, ...ofRoads] = page.run('["street", ...new Set(carRoads.map(({ kind }) => kind))].map((kind) => colors[KINDS[kind].edge])');
			const strengths = () => [...new Set(drawnNow(page).filter(({ words }) => words.startsWith("stroke " + edge)).map(({ alpha }) => alpha))];
			for (const isFolded of [false, true]) {
				if (isFolded !== page.elements["panel-body"].hidden) page.press("panel-fold");
				page.press("zoom-all");
				const at = `at ${width} by ${height}, the panel ${isFolded ? "folded" : "open"}`;
				assert.deepEqual(strengths(), [page.run("FAINT")], at);
				const words = drawnNow(page).map((piece) => piece.words);
				const firstRoad = words.findIndex((text) => ofRoads.some((ink) => text.startsWith("stroke " + ink)));
				assert(words.findLastIndex((text) => text.startsWith("stroke " + edge)) < firstRoad, "under the roads " + at);
				// Folding the panel can make the whole map larger, and so what is faint: one press in, the picture is drawn anew.
				const now = () => page.run("[wholeScale(), pictureKey()]");
				page.press("zoom-in");
				const [whole, key] = now();
				page.press("panel-fold");
				assert.equal(now()[1] !== key, now()[0] !== whole, "drawn anew " + at);
				page.press("panel-fold");
				page.press("zoom-all");
				page.run("centerOn(...stops[0].at, view.scale)");
				page.press("zoom-in");
				const [once] = strengths();
				assert(once > page.run("FAINT") && once < 1, `${once} ${at}`);
				page.press("zoom-in");
				strengths().forEach((alpha) => assert(alpha > 0.999, `${alpha} ${at}`));
			}
		}
	},
	"no side street, steps or path outside the window is drawn": () => {
		const page = openPage(file, { change: addAll });
		const inks = page.run("[colors[KINDS.street.edge], colors.steps, colors.path]");
		for (const scale of [0.2, 0.6, 2]) {
			page.look(...besideFirst(page, -300, -450), scale);
			const drawn = drawnNow(page).filter(({ words }) => inks.some((ink) => words.split(" ")[1] === ink)).length;
			const [[left, top], [right, bottom]] = page.run("[toWorld(-12, -12), toWorld(size.width + 12, size.height + 12)]");
			const near = page.run("streets").filter(({ line }) => {
				const [xs, ys] = [0, 1].map((k) => Array.from(line).filter((_, i) => i % 2 === k));
				return Math.min(...xs) < right && Math.max(...xs) > left && Math.min(...ys) < bottom && Math.max(...ys) > top;
			});
			assert(drawn > 0 && drawn <= near.reduce((sum, { line }) => sum + line.length / 2 - 1, 0), `${drawn} at ${scale}`);
		}
	},
	"side streets, steps and paths go with their own switches, and so do their names and their lines in the legend": () => {
		const page = openPage(file, { change: (data) => { clearMap(data); addAll(data); } });
		page.look(...besideFirst(page, -300, -450), 1.2);
		const inks = page.run('({ street: "stroke " + colors[KINDS.street.edge], steps: "dashed " + colors.steps, path: "dashed " + colors.path })');
		const drawn = () => Object.keys(inks).filter((kind) => drawnNow(page).some(({ words }) => words.startsWith(inks[kind])));
		const inLegend = () => page.legend.filter((item) => item.dataset.kind in inks && !item.hidden).map((item) => item.dataset.kind).sort();
		const named = () => ["street", "steps"].filter((kind) => isNamed(labelsOf(page), STREET_NAMES[kind]));
		const all = { drawn: drawn(), inLegend: inLegend(), named: named() };
		assert.deepEqual(all, { drawn: ["street", "steps", "path"], inLegend: ["path", "steps", "street"], named: ["street", "steps"] });
		setLayers(page, ["streets"], false);
		assert.deepEqual({ drawn: drawn(), inLegend: inLegend(), named: named() }, { drawn: ["steps", "path"], inLegend: ["path", "steps"], named: ["steps"] });
		setLayers(page, ["streets"], true);
		setLayers(page, ["foot_ways"], false);
		assert.deepEqual({ drawn: drawn(), inLegend: inLegend(), named: named() }, { drawn: ["street"], inLegend: ["street"], named: ["street"] });
		setLayers(page, ["foot_ways"], true);
		assert.deepEqual({ drawn: drawn(), inLegend: inLegend(), named: named() }, all);
	},
	"side streets are named only when zoomed in": () => {
		for (const [width, height] of WINDOWS) {
			const page = openPage(file, { width, height, change: addAll });
			const inks = () => page.run("labelsNow()").filter(({ lines }) => page.run("streets").some(({ name }) => name && name === lines.join(" "))).map(({ ink }) => ink);
			for (const scale of [page.run("wholeScale()"), 0.12, 0.19]) {
				if (scale > page.run("STREET_NAMES_FROM")) continue;    // the whole of a small map
				page.run(`view.scale = ${scale}`);
				assert(!inks().includes("quiet"), `${scale} at ${width} by ${height}`);
			}
			page.run("view.scale = 1.2");
			assert(inks().includes("quiet"), `at ${width} by ${height}`);
		}
	},
	"a map with no side streets says nothing of them, and has no switch for them": () => {
		const shownOf = (page) => ["switch-streets", "switch-foot_ways", "drive-streets"].filter((id) => !page.elements[id].hidden);
		const inLegend = (page) => page.legend.filter((item) => ["street", "steps", "path"].includes(item.dataset.kind) && !item.hidden).length;
		const without = openPage(file, { change: withoutStreets });
		assert.deepEqual([shownOf(without), inLegend(without)], [[], 0]);
		const withAll = openPage(file, { change: addAll });
		assert.deepEqual([shownOf(withAll), inLegend(withAll)], [["switch-streets", "switch-foot_ways", "drive-streets"], 3]);
		setLayers(withAll, ["streets"], false);
		assert(!withAll.elements["drive-streets"].hidden, "the times leave the side streets out, shown or not");
		const [i, j] = pairOf(withAll, true);
		clickStop(withAll, i);
		clickStop(withAll, j);
		assert(!withAll.elements["drive-streets"].hidden);
	},
	"a click on a side street, steps or a path starts a drive at the nearest place, as anywhere": () => {
		for (const at of [[-500, -450], [-400, -550], [-150, -400], [0, -560]]) {
			const page = openPage(file, { change: addStreets });
			const [x, y] = besideFirst(page, ...at);
			page.look(x, y, 0.5);
			page.click(...page.run(`toScreen(${x}, ${y})`));
			assert.equal(say(page), "From " + page.run(`nearestOf(stops, ${x}, ${y}).name`));
		}
	},
	"a note adds a side street that has a name, within 25 m and nearer than all else, while its switch is on": () => {
		const page = openPage(file, { change: (data) => {
			data.places = data.places.filter((place) => place.is_stop).slice(0, 1);
			Object.assign(data, { targets: [], roads: [], grounds: [], landmarks: [], streets: [] });
			addStreets(data);
			const { at: [cx, cy], pack } = aroundFirst(data);
			data.streets.push({ kind: "local", name: "Try Park Drive", line: pack([[720, -400], [1080, -400]]) });
			data.landmarks.push({ name: "Try Shed", kind: "building", at: [cx - 600, cy - 440], footprint: [10, 10], bearing: 90 });
		} });
		const first = page.data.places[0].name;
		const wanted = [[[-300, -426], `Try trailhead, near ${STREET_NAMES.street}`], [[-300, -424], first], [[-400, -580], first], [[-600, -444], "Try Shed"],
			[[-140, -350], `${first}, near ${STREET_NAMES.steps}`], [[0, -560], "Try trailhead"], [[900, -390], `${STREET_NAMES.woods}, near Try Park Drive`], [[900, -370], STREET_NAMES.woods]];
		// The one place, the shed, the trailhead and the stadium are all that a note can be near but for the woods and the streets.
		const near = ([x, y]) => page.run(`nearestThing(namedThings, ${besideFirst(page, x, y)}).thing.name`);
		wanted.forEach((entry) => { entry[1] = entry[1].replace(/^(Try trailhead|.*?)(?=, near |$)/, near(entry[0])); });
		assertNotesSayWhere(page, wanted);
		const places = () => page.elements["notes-list"].children.map((item) => item.children[0].children[2].textContent);
		const before = places();
		assert.equal(before.filter((where) => where.includes(", near Try Side Street") || where.includes(", near Try Steps Way") || where.includes(", near Try Park Drive")).length, 3);
		setLayers(page, ["streets"], false);
		assert.deepEqual(places(), before.map((where) => where.replace(/, near Try (Side Street|Park Drive)/, "")));
		setLayers(page, ["streets"], true);
		setLayers(page, ["foot_ways"], false);
		assert.deepEqual(places(), before.map((where) => where.replace(", near Try Steps Way", "")));
		setLayers(page, ["foot_ways"], true);
		assert.deepEqual(places(), before);
	},
	"woods are a deeper green than the open ground inside them, and woods inside that are woods": () => {
		const page = openPage(file, { change: addStreets });
		page.look(...besideFirst(page, 900, -525), 0.8);
		const [woods, open] = ["woods", "park"].map((name) => drawnNow(page).filter(({ words, path }) => path && words.startsWith("fill " + page.run(`colors["${name}"]`))));
		const at = (fills, x, y) => fills.some((fill) => covers(fill, ...besideFirst(page, x, y)));
		for (const [x, y, isOpen] of [[750, -400, false], [840, -600, true], [900, -550, false]]) {
			assert.deepEqual([at(woods, x, y), at(open, x, y)], [!isOpen, isOpen], `${x}, ${y}`);
		}
		const light = (name) => page.run(`colors["${name}"]`).slice(1).match(/../g).reduce((sum, part) => sum + parseInt(part, 16), 0);
		assert(light("woods") < light("park"));
	},
	"the edge between woods and open ground is rounded, and no open ground is added past the park or on what lies in it": () => {
		// Five patches of open ground, each with a corner that the woods fill, and in that corner something in the way:
		// the end of the park, a zoo, a reservoir, water and a building. One more patch is a square wide, and one has a
		// hole of a square.
		const lefts = [800, 900, 1000, 1100, 1200];
		const change = (data) => {
			const { at: [cx, cy], pack, rectangle } = aroundFirst(data);
			const bent = (x) => pack([[x, 0], [x + 40, 0], [x + 40, 20], [x + 60, 20], [x + 60, 60], [x, 60], [x, 0]]);
			const inCorner = (x) => rectangle(x + 43, 3, x + 57, 17);
			const ground = (kind, name, rings, open = []) => ({ kind, name, at: null, rings, open, has_woods: kind === "park" });
			Object.assign(data, { grounds: [], landmarks: [{ name: "Try Shed", kind: "building", at: [cx + 1150, cy + 10], footprint: [14, 14], bearing: 90 }] });
			data.banks.push(inCorner(1200));
			data.grounds.push(ground("park", "Try Long Woods", [rectangle(870, -50, 1500, 150)], [...lefts.slice(1).map(bent), rectangle(1300, 0, 1320, 80),
				rectangle(1360, 0, 1460, 100), pack([[1400, 40], [1400, 60], [1420, 60], [1420, 40], [1400, 40]])]),
			ground("park", "Try Bent Woods", [pack([[798, -2], [842, -2], [842, 18], [862, 18], [862, 62], [798, 62], [798, -2]])], [bent(800)]),
			ground("zoo", "Try Small Zoo", [inCorner(900)]), ground("basin", "Try Small Basin", [inCorner(1000)]));
		};
		const openAt = (page, at) => {
			page.look(...at, 0.5);
			const fills = drawnNow(page).filter(({ words, path }) => path && words.startsWith("fill " + page.run("colors.park")));
			return (x, y) => fills.some((fill) => covers(fill, x, y));
		};
		const made = openPage(file, { change });
		const isOpen = openAt(made, besideFirst(made, 1100, 30));
		const at = (x, y) => isOpen(...besideFirst(made, x, y));
		for (const x of lefts) assert.deepEqual([at(x + 2, 2), at(x + 41.5, 18.5), at(x + 20, 30)], [false, false, true], `the patch at ${x}`);
		assert(at(1310, 40) && at(1302, 40) && at(1318, 40) && at(1310, 4), "a square wide");
		assert.deepEqual([at(1410, 50), at(1402, 42), at(1390, 50)], [false, true, true], "the hole");
		const free = openPage(file, { change: (data) => {
			change(data);
			data.grounds = data.grounds.slice(0, 1);
			data.landmarks = [];
			data.banks.pop();
		} });
		const isOpenThere = openAt(free, besideFirst(free, 1100, 30));
		for (const x of lefts.slice(1)) assert(isOpenThere(...besideFirst(free, x + 41.5, 18.5)), `nothing in the way at ${x}`);

		for (const page of [made, openPage(file)]) {
			const unpacked = (ring) => page.run("unpack")(ring, page.data.unit);
			const inRings = (rings, x, y) => rings.filter((ring) => page.run("isWithin")(ring, x, y)).length % 2 === 1;
			const waters = page.data.banks.concat(page.data.islands).map(unpacked);
			for (const ground of page.data.grounds.filter((some) => some.has_woods)) {
				const [outline, open] = [unpacked(ground.rings[0]), ground.open.map(unpacked)];
				const others = page.data.grounds.filter((other) => other !== ground).map((other) => unpacked(other.rings[0]));
				const isBuilt = (x, y) => page.data.landmarks.some(({ at: [mx, my], footprint: [length, width], bearing }) => {
					const turn = ((bearing - 90) * Math.PI) / 180;
					return Math.abs((x - mx) * Math.cos(turn) + (y - my) * Math.sin(turn)) < length / 2 && Math.abs((y - my) * Math.cos(turn) - (x - mx) * Math.sin(turn)) < width / 2;
				});
				const isDrawn = openAt(page, [(Math.min(...outline.filter((_, i) => i % 2 === 0)) + Math.max(...outline.filter((_, i) => i % 2 === 0))) / 2,
					(Math.min(...outline.filter((_, i) => i % 2)) + Math.max(...outline.filter((_, i) => i % 2))) / 2]);
				for (const ring of open) {
					for (let i = 2; i < ring.length; i += 2) {
						for (let dx = -12.3; dx < 13; dx += 2.5) {
							for (let dy = -12.3; dy < 13; dy += 2.5) {
								const [x, y] = [ring[i] + dx, ring[i + 1] + dy];
								if (inRings(open, x, y) || !isDrawn(x, y)) continue;
								assert(inRings([outline], x, y) && !inRings(waters, x, y) && !others.some((other) => inRings([other], x, y)) && !isBuilt(x, y), `${ground.name} at ${x}, ${y}`);
							}
						}
					}
				}
			}
		}
	},
	"a park has no mark of a place besides": () => {
		const page = openPage(file);
		const names = page.data.grounds.map(({ name }) => name);
		assert.deepEqual(page.data.places.filter(({ name, is_stop }) => !is_stop && names.includes(name)), []);
	},
	"a stadium lies as it is built, and is named before any other landmark": () => {
		const page = openPage(file, { change: (data) => {
			addAll(data);
			const stadium = data.landmarks.find(({ name }) => name === STREET_NAMES.stadium);
			data.landmarks.unshift({ name: "Try Kiosk", kind: "building", at: [stadium.at[0] + 5, stadium.at[1]], footprint: [10, 10], bearing: 90 });
		} });
		page.look(...besideFirst(page, 500, -500), 1);
		const [mx, my] = page.run(`toScreen(${besideFirst(page, 500, -500)})`);
		// Its length runs 30 degrees east of north: 55 m each way along that, and 42.5 m across it.
		const [along, across] = [[Math.sin(Math.PI / 6), -Math.cos(Math.PI / 6)], [Math.cos(Math.PI / 6), Math.sin(Math.PI / 6)]];
		const corners = [[-1, -1], [1, -1], [1, 1], [-1, 1]].map(([a, b]) => [0, 1].map((k) => [mx, my][k] + a * 55 * along[k] + b * 42.5 * across[k]));
		const drawn = drawnNow(page).filter(({ words }) => words.startsWith("fill " + page.run("colors.landmark"))).map(({ words }) => words.split(" ")[2].split(",").map(Number));
		assert(drawn.some((figures) => corners.every(([x, y]) => figures.some((_, i) => i % 2 === 0 && Math.hypot(figures[i] - x, figures[i + 1] - y) < 0.2))), `${corners} in ${drawn}`);
		let alone = 0;
		for (let scale = page.run("wholeScale()"); scale < 4; scale *= 1.07) {
			page.run(`view.scale = ${scale}`);
			const labels = labelsOf(page);
			const [stadium, kiosk] = [STREET_NAMES.stadium, "Try Kiosk"].map((name) => isNamed(labels, name));
			assert(stadium || !kiosk, `at ${scale}`);
			alone += stadium && !kiosk;
		}
		assert(alone > 0);
	},
	"a stadium that is named keeps its name from there in, while all of it is in view": () => {
		const lost = [];
		for (const change of [null, addAll]) {
			for (const [width, height, isTouch] of [...WINDOWS, [375, 812, true]]) {
				for (const isFolded of [false, true]) {
					const page = openPage(file, { width, height, isTouch: Boolean(isTouch), change });
					if (isFolded !== page.elements["panel-body"].hidden) page.press("panel-fold");
					for (const { name, at, footprint: [length, wide] } of page.data.landmarks.filter(({ kind }) => kind === "stadium")) {
						const whole = page.run("wholeScale()");
						let isKnown = false;
						for (let scale = whole; ; scale = Math.min(scale * 1.6, page.run("CLOSEST"))) {
							page.look(...at, scale);
							const [x, y] = page.run(`toScreen(${at})`);
							const reach = (Math.hypot(length, wide) / 2) * scale;
							const box = [x - reach, y - reach, x + reach, y + reach];
							const part = page.run("openPart()");
							const cards = ["drive", "tools"].map((id) => page.elements[id]).map((card) => [card.offsetLeft, card.offsetTop, card.offsetLeft + card.offsetWidth, card.offsetTop + card.offsetHeight]);
							if (box[0] < part.left || box[1] < part.top || box[2] > part.right || box[3] > part.bottom || cards.some((card) => meet(box, card))) break;
							const isShown = isNamed(labelsOf(page), name);
							if (isKnown && !isShown) lost.push(`${name} at ${width} by ${height}, the panel ${isFolded ? "folded" : "open"}, ${scale}`);
							isKnown = isKnown || isShown;
							if (scale === page.run("CLOSEST")) break;
						}
						assert(isKnown, `${name} at ${width} by ${height}`);
					}
				}
			}
		}
		assert.deepEqual(lost, []);
	},
	"no P is under a name or a dot, each is by its trailhead, and all are there from two presses in": () => {
		const faults = [];
		for (const change of [null, addAll]) {
			for (const [width, height, isTouch] of [...WINDOWS, [375, 812, true]]) {
				for (const isFolded of [false, true]) {
					const page = openPage(file, { width, height, isTouch: Boolean(isTouch), change });
					if (isFolded !== page.elements["panel-body"].hidden) page.press("panel-fold");
					const trailheads = page.data.landmarks.filter(({ kind }) => kind === "trailhead");
					const whole = page.run("wholeScale()");
					for (const times of [0.7, 1, 1.25, 1.6, 2, 2.56, 3.2, 4.1, 6.55, 10.5, 16.8, 26.8]) {
						for (const { name, at } of trailheads) {
							page.look(...at, whole * times);
							const [x, y] = page.run(`toScreen(${at})`);
							const pieces = drawnNow(page);
							// The ground of a trailhead, which is not a square, is one of the marks a name may be on close in.
							const fills = pieces.filter(({ words, box }) => words.startsWith("fill " + page.run("colors.parking")) && Math.abs(box[2] - box[0] - box[3] + box[1]) < 0.01);
							const boxes = labelsOf(page).flatMap((label) => label.boxes);
							const dots = page.run("data.places.filter(isMarked).map(({ at }) => [...toScreen(...at), dotSize()])").map(([px, py, r]) => [px - r, py - r, px + r, py + r]);
							const where = `${name} at ${width} by ${height}, the panel ${isFolded ? "folded" : "open"}, ${times} times`;
							if (fills.some(({ box }) => boxes.concat(dots).some((other) => meet(box, other)))) faults.push("covered: " + where);
							const signs = pieces.filter(({ words }) => words.startsWith("words P ")).map(({ box }) => Math.hypot((box[0] + box[2]) / 2 - x, (box[1] + box[3]) / 2 - y));
							if (times >= 2.56 && !signs.some((gap) => gap < 45)) faults.push("missing: " + where);
							if (trailheads.length === 1 && signs.some((gap) => gap >= 45)) faults.push("astray: " + where);
						}
					}
				}
			}
		}
		assert.deepEqual(faults.slice(0, 12), []);
	},
	"each trailhead has a P, which goes with the trails and not with the landmarks": () => {
		const page = openPage(file, { change: addStreets });
		const count = page.data.landmarks.filter(({ kind }) => kind === "trailhead").length;
		const signs = () => drawnNow(page).filter(({ words }) => words.startsWith("words P ")).length;
		for (const scale of [page.run("wholeScale()") * 2.56, 2]) {
			page.look(...besideFirst(page, 250, -450), scale);
			assert(signs() >= 1 && signs() <= count);
			setLayers(page, ["parks"], false);
			assert(signs() >= 1);
			setLayers(page, ["parks", "trails"], true);
			setLayers(page, ["trails"], false);
			assert.equal(signs(), 0);
			assert(!isNamed(labelsOf(page), STREET_NAMES.trailhead));
			setLayers(page, ["trails"], true);
		}
		assert(isNamed(labelsOf(page), STREET_NAMES.trailhead));
	},
	"the page is 6 MB at the most": () => assert(fs.statSync(file).size <= 6e6),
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
				const page = openPage(file, { width, height, dots, change: addAll });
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
			const page = openPage(file, { change: addAll });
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
