"use strict";
// The sums and the words of the page. Nothing here touches the document, so it can be tried by itself.
// A line is a flat list: x, y, x, y ... in metres, x to the east and y to the south.

// Undoes MapPageData's packing: the first point, then steps.
function unpack(packed, unit) {
	const line = new Float64Array(packed.length);
	let x = 0;
	let y = 0;
	for (let i = 0; i < packed.length; i += 2) {
		x += packed[i];
		y += packed[i + 1];
		line[i] = x * unit;
		line[i + 1] = y * unit;
	}
	return line;
}

function unpackSteps(steps, unit) {
	let walked = 0;
	return Float64Array.from(steps, (step) => (walked += step) * unit);
}

// The metres along a line to each of its points.
function alongOf(line) {
	const along = new Float64Array(line.length / 2);
	for (let i = 1; i < along.length; i++) along[i] = along[i - 1] + Math.hypot(line[2 * i] - line[2 * i - 2], line[2 * i + 1] - line[2 * i - 1]);
	return along;
}

// The place `metres` along a road, as [x, y]. `road.along` has the metres to each point of `road.line`.
function pointAt(road, metres) {
	const along = road.along;
	let i = 1;
	while (i < along.length - 1 && along[i] < metres) i++;
	const step = along[i] - along[i - 1];
	const t = step > 0 ? Math.min(Math.max((metres - along[i - 1]) / step, 0), 1) : 1;
	const k = 2 * i;
	return [
		road.line[k - 2] + (road.line[k] - road.line[k - 2]) * t,
		road.line[k - 1] + (road.line[k + 1] - road.line[k - 1]) * t,
	];
}

// The line of a road from one place on it to another, either way.
function piece(road, from, to) {
	const first = Math.min(from, to);
	const last = Math.max(from, to);
	const points = [pointAt(road, first)];
	road.along.forEach((metres, i) => {
		if (metres > first && metres < last) points.push([road.line[2 * i], road.line[2 * i + 1]]);
	});
	points.push(pointAt(road, last));
	if (from > to) points.reverse();
	return points.flat();
}

// Where the drive between two stops is in the list, which holds each pair once.
function driveIndex(i, j, count) {
	const low = Math.min(i, j);
	return low * count - (low * (low + 1)) / 2 + Math.max(i, j) - low - 1;
}

// The line of a drive: [seconds, least seconds, piece, piece ...]. Piece k is [road, from, to] in `pieces`, and
// -1 - k is the same driven from its other end.
function driveLine(drive, pieces, roads, unit) {
	const line = [];
	for (const k of drive.slice(2)) {
		const [road, from, to] = pieces[k < 0 ? -1 - k : k];
		line.push(...(k < 0 ? piece(roads[road], to * unit, from * unit) : piece(roads[road], from * unit, to * unit)));
	}
	return line;
}

function nearestOf(places, x, y) {
	let best = null;
	let least = Infinity;
	for (const place of places) {
		const gap = Math.hypot(place.at[0] - x, place.at[1] - y);
		if (gap < least) {
			least = gap;
			best = place;
		}
	}
	return best;
}

function columnName(col) {
	return (col < 26 ? "" : String.fromCharCode(64 + Math.floor(col / 26))) + String.fromCharCode(65 + (col % 26));
}

// The grid square of a place, "C4", or "" past the edge of the grid.
function squareName(grid, x, y) {
	const col = Math.floor((x - grid.from) / grid.step);
	const row = Math.floor((y - grid.from) / grid.step);
	if (col < 0 || row < 0 || col >= grid.count || row >= grid.count) return "";
	return columnName(col) + (row + 1);
}

function timeWords(seconds) {
	const whole = Math.round(seconds);
	if (whole < 60) return whole + " s";
	return Math.floor(whole / 60) + " min" + (whole % 60 ? " " + (whole % 60) + " s" : "");
}

function capital(words) {
	return words.slice(0, 1).toUpperCase() + words.slice(1);
}

function countWords(count, one, many) {
	return count + " " + (count === 1 ? one : many);
}

// The place on a line that is nearest to (x, y), as [x, y].
function nearestOn(line, x, y) {
	let best = [line[0], line[1]];
	for (let i = 2; i < line.length; i += 2) {
		const [stepX, stepY] = [line[i] - line[i - 2], line[i + 1] - line[i - 1]];
		const length = stepX * stepX + stepY * stepY;
		const t = length > 0 ? Math.min(Math.max(((x - line[i - 2]) * stepX + (y - line[i - 1]) * stepY) / length, 0), 1) : 0;
		const spot = [line[i - 2] + t * stepX, line[i - 1] + t * stepY];
		if (Math.hypot(spot[0] - x, spot[1] - y) < Math.hypot(best[0] - x, best[1] - y)) best = spot;
	}
	return best;
}

// How far a place is from a line, or from its one point.
function gapToLine(line, x, y) {
	const [nearX, nearY] = nearestOn(line, x, y);
	return Math.hypot(nearX - x, nearY - y);
}

// Whether a place is inside a closed line.
function isWithin(ring, x, y) {
	let isIn = false;
	for (let i = 2; i < ring.length; i += 2) {
		const [x1, y1, x2, y2] = [ring[i - 2], ring[i - 1], ring[i], ring[i + 1]];
		if (y1 > y !== y2 > y && x < x1 + ((y - y1) / (y2 - y1)) * (x2 - x1)) isIn = !isIn;
	}
	return isIn;
}

// Whether a place is within these rings, of which one inside another is a hole in it.
function isWithinRings(rings, x, y) {
	return rings.filter((ring) => isWithin(ring, x, y)).length % 2 === 1;
}

// Whether a line goes through a box.
function lineMeetsBox(line, box) {
	for (let i = 2; i < line.length; i += 2) {
		let [from, to] = [0, 1];    // the share of this stretch that is in the box
		for (const k of [0, 1]) {
			const start = line[i - 2 + k];
			const step = line[i + k] - start;
			if (step === 0) {
				if (start <= box[k] || start >= box[k + 2]) to = -1;
				continue;
			}
			const shares = [(box[k] - start) / step, (box[k + 2] - start) / step];
			from = Math.max(from, Math.min(...shares));
			to = Math.min(to, Math.max(...shares));
		}
		if (from < to) return true;
	}
	return false;
}

// Whether two straight lines cross, each given by its ends.
function linesCross([x1, y1, x2, y2], [x3, y3, x4, y4]) {
	const sideOf = (x, y) => (x2 - x1) * (y - y1) - (y2 - y1) * (x - x1);
	const otherSideOf = (x, y) => (x4 - x3) * (y - y3) - (y4 - y3) * (x - x3);
	return sideOf(x3, y3) * sideOf(x4, y4) < 0 && otherSideOf(x1, y1) * otherSideOf(x2, y2) < 0;
}

// A closed ring that runs round squares `side` long, as a line that bends round their corners: half way along each side
// of a square it is where the ring is, and between two of those it cuts across the corner, never by more than half a side.
// A corner is kept as it is when `isFree` says no of the box between it and the middle of its square, as [left, top,
// right, bottom].
function roundedRing(ring, side, isFree) {
	const middles = [];
	const count = ring.length / 2 - 1;
	const corner = (i) => [ring[2 * (i % count)], ring[2 * (i % count) + 1]];
	for (let i = 0; i < count; i++) {
		const [[x1, y1], [x2, y2], [x3, y3]] = [corner(i), corner(i + 1), corner(i + 2)];
		const parts = Math.max(1, Math.round(Math.hypot(x2 - x1, y2 - y1) / side));
		for (let k = 0; k < parts; k++) middles.push([x1 + ((x2 - x1) * (k + 0.5)) / parts, y1 + ((y2 - y1) * (k + 0.5)) / parts, false]);
		const [inX, inY, outX, outY] = [Math.sign(x1 - x2), Math.sign(y1 - y2), Math.sign(x3 - x2), Math.sign(y3 - y2)];
		const [farX, farY] = [x2 + ((inX + outX) * side) / 2, y2 + ((inY + outY) * side) / 2];
		if (!isFree([Math.min(x2, farX), Math.min(y2, farY), Math.max(x2, farX), Math.max(y2, farY)])) middles.push([x2, y2, true]);
	}
	const line = [];
	middles.forEach(([x, y, isKept], i) => {
		if (isKept) {
			line.push(x, y);
			return;
		}
		const [before, after] = [middles[(i + middles.length - 1) % middles.length], middles[(i + 1) % middles.length]];
		for (const t of [0, 0.25, 0.5, 0.75]) {
			const [a, b, c] = [((1 - t) * (1 - t)) / 2, 0.5 + t - t * t, (t * t) / 2];
			line.push(a * before[0] + b * x + c * after[0], a * before[1] + b * y + c * after[1]);
		}
	});
	return line;
}

// What a note is near, as { thing, gap }: the closest of `things`, each { name, line, isGround, isTrail }. Within a park or another
// ground, what is closer than WITHIN_GROUND stands for the note better than the ground does, and the last of the
// grounds it is in better than those before it, as they come the largest first. A smaller ground within that one, as a
// reservoir in its park, is a place of its own: only what is closer than WITHIN_SMALLER stands for a note on it better.
// A trail goes by so much of the city that it stands for a note no farther off than WITHIN_TRAIL.
const WITHIN_GROUND = 60;
const WITHIN_SMALLER = 25;
const WITHIN_TRAIL = 60;
function nearestThing(things, x, y) {
	let best = null;
	let least = Infinity;
	let isInGround = false;
	for (const thing of things) {
		const isIn = Boolean(thing.isGround) && isWithin(thing.line, x, y);
		const gap = isIn ? (isInGround ? WITHIN_SMALLER : WITHIN_GROUND) : gapToLine(thing.line, x, y);
		isInGround = isInGround || isIn;
		if (thing.isTrail && gap > WITHIN_TRAIL) continue;
		if (gap <= least) {
			least = gap;
			best = thing;
		}
	}
	return { thing: best, gap: least };
}

// "the Highland Park Reservoir", but "Highland Park". A name takes "the" when it says what kind of thing it is.
function withThe(name) {
	return /\b(apartments|museum|passage|reservoir|trail|zoo)\b/i.test(name) && !/^the /i.test(name) ? "the " + name : name;
}

// The square of a note and what it is near. One of `streets`, the side streets that have a name, is named after that when
// it is within WITHIN_STREET of the note and nearer than what the note is near.
const WITHIN_STREET = 25;
function noteWhere(note, grid, things, streets) {
	const { thing, gap } = nearestThing(things, note.x, note.y);
	const street = nearestThing(streets, note.x, note.y);
	const near = thing ? [withThe(thing.name)] : [];
	if (street.thing && street.gap <= WITHIN_STREET && street.gap < gap) near.push(street.thing.name);
	return ["square " + squareName(grid, note.x, note.y), ...near.map((name) => "near " + name)].join(", ");
}

// All notes as plain text, for a message to the builder.
function notesText(notes, when, grid, things, streets) {
	const lines = ["Notes on the map of Pittsburgh. " + when];
	for (const note of notes) {
		const words = note.text.trim() === "" ? "(nothing written)" : note.text.trim().replace(/\r?\n/g, "\n   ");
		lines.push(note.number + ". " + capital(noteWhere(note, grid, things, streets)) + ": " + words);
	}
	return lines.join("\n") + "\n";
}

// A name in two lines when it is long, split where the two come out most alike.
function inLines(name) {
	const words = name.split(" ");
	if (name.length < 13 || words.length < 2) return [name];
	let best = null;
	for (let i = 1; i < words.length; i++) {
		const lines = [words.slice(0, i).join(" "), words.slice(i).join(" ")];
		const longest = Math.max(lines[0].length, lines[1].length);
		if (!best || longest < best.longest) best = { lines, longest };
	}
	return best.lines;
}

// The ways to write a name: as inLines() has it, and then in as many lines as it takes to stand where there is little room.
function waysToWrite(name) {
	const words = name.split(" ");
	const inParts = (count, from = 0) => (count === 1 ? [[words.slice(from).join(" ")]]
		: Array.from({ length: words.length - from - count + 1 }, (_, i) => from + i + 1).flatMap((to) => inParts(count - 1, to).map((rest) => [words.slice(from, to).join(" "), ...rest])));
	const longest = (lines) => Math.max(...lines.map((line) => line.length));
	const usual = inLines(name);
	const others = [1, 2, 3].filter((count) => count !== usual.length && count <= words.length && (count < 3 || name.length >= 20))
		.map((count) => inParts(count).reduce((best, lines) => (longest(lines) < longest(best) ? lines : best)));
	return [usual, ...others];
}

// Boxes are [left, top, right, bottom].
function boxOf(line) {
	const box = [line[0], line[1], line[0], line[1]];
	for (let i = 2; i < line.length; i += 2) growBox(box, line[i], line[i + 1]);
	return box;
}

function growBox(box, x, y) {
	box[0] = Math.min(box[0], x);
	box[1] = Math.min(box[1], y);
	box[2] = Math.max(box[2], x);
	box[3] = Math.max(box[3], y);
}

function boxesMeet(some, others) {
	return some.some((a) => others.some((b) => a[0] < b[2] && b[0] < a[2] && a[1] < b[3] && b[1] < a[3]));
}

// The room that names and marks have taken on the map, as boxes. Those near a place are found without going through the rest.
const ROOM_CELL = 64;    // pixels
const ROOM_MOST_CELLS = 400;    // that a box is filed under. One over more of them is looked at every time.
class Room {
	cells = new Map();
	large = [];

	cellsOf([left, top, right, bottom]) {
		const [x1, y1, x2, y2] = [left, top, right, bottom].map((figure) => Math.floor(figure / ROOM_CELL));
		if ((x2 - x1 + 1) * (y2 - y1 + 1) > ROOM_MOST_CELLS) return null;
		const keys = [];
		for (let x = x1; x <= x2; x++) {
			for (let y = y1; y <= y2; y++) keys.push(x * 1e6 + y);
		}
		return keys;
	}

	take(boxes) {
		for (const box of boxes) {
			const keys = this.cellsOf(box);
			if (!keys) this.large.push(box);
			else for (const key of keys) (this.cells.get(key) || this.cells.set(key, []).get(key)).push(box);
		}
	}

	isFree(boxes) {
		return !boxesMeet(boxes, this.large) && boxes.every((box) => this.cellsOf(box).every((key) => !boxesMeet([box], this.cells.get(key) || [])));
	}
}

// Lines that a name should keep off, filed by where they run, so that those near a place are found without going through
// the rest. All is in metres.
const LINE_CELL = 100;
class LineGrid {
	cells = new Map();
	asked = 0;    // how often near() was, so that it knows what it has found this time

	// `of` says whose line it is.
	add(line, of) {
		for (let i = 2; i < line.length; i += 2) {
			const [x, y, stepX, stepY] = [line[i - 2], line[i - 1], line[i] - line[i - 2], line[i + 1] - line[i - 1]];
			// In parts no longer than a cell, so that a long line at a slant is filed only where it runs.
			const parts = Math.max(1, Math.ceil(Math.max(Math.abs(stepX), Math.abs(stepY)) / LINE_CELL));
			for (let k = 0; k < parts; k++) {
				const part = [x + (stepX * k) / parts, y + (stepY * k) / parts, x + (stepX * (k + 1)) / parts, y + (stepY * (k + 1)) / parts];
				const entry = { part, box: boxOf(part), of, asked: 0 };
				this.eachCell(entry.box, (key) => (this.cells.get(key) || this.cells.set(key, []).get(key)).push(entry));
			}
		}
	}

	eachCell(box, does) {
		const [x1, y1, x2, y2] = box.map((figure) => Math.floor(figure / LINE_CELL));
		for (let x = x1; x <= x2; x++) {
			for (let y = y1; y <= y2; y++) does(x * 1e6 + y);
		}
	}

	// The parts of lines that may come into a box, each once, as { part, box, of }.
	near(box) {
		const found = [];
		this.asked += 1;
		this.eachCell(box, (key) => {
			for (const entry of this.cells.get(key) || []) {
				if (entry.asked !== this.asked) found.push(entry);
				entry.asked = this.asked;
			}
		});
		return found;
	}
}

// The middles of a label `width` by `height` that stands clear of a box by `gap`, all the way round it, as { x, y, aside },
// `aside` from 0 at the middle of a side to 1 at a corner, in so many steps. Over it comes before under it, and that before beside it.
function spotsRound([left, top, right, bottom], width, height, gap, steps) {
	const [x, y] = [(left + right) / 2, (top + bottom) / 2];
	const [across, up] = [(right - left + width) / 2 + gap, (bottom - top + height) / 2 + gap];
	return Array.from({ length: steps + 1 }, (_, i) => i / steps).flatMap((aside) => (aside ? [aside, -aside] : [0]).flatMap((share) => [[x + share * across, y - up], [x + share * across, y + up],
		...(aside < 1 ? [[x + across, y + share * up], [x - across, y + share * up]] : [])]).map((spot) => ({ x: spot[0], y: spot[1], aside })));
}

// Every way to take one spot from each of `lists` so that no two of their boxes meet, first those that take the spots
// nearest the front of their lists.
function clearChoices(lists) {
	let choices = [{ taken: [], back: 0 }];
	for (const spots of lists) {
		choices = choices.flatMap(({ taken, back }) => spots.map((spot, i) => ({ taken: [...taken, spot], back: back + i }))
			.filter((_, i) => !boxesMeet([spots[i].box], taken.map(({ box }) => box))));
	}
	return choices.sort((a, b) => a.back - b.back).map(({ taken }) => taken);
}

// One of each list of `spots`, or null for one that is left out, so that as few as can be are left out and the rest are the
// least bad together. Each list has its best spot first, a spot says how bad it is as `worse`, and `areClear` whether two
// spots may be taken both. After `most` tries it is the best found by then.
function bestTogether(lists, areClear, most) {
	const LEFT_OUT = 1e4;
	let [best, least, tries] = [lists.map(() => null), Infinity, 0];
	const fit = (taken, worse) => {
		if (worse >= least) return;
		if (taken.length === lists.length) {
			[best, least] = [taken, worse];
			return;
		}
		for (const spot of lists[taken.length]) {
			if (tries++ > most || worse + spot.worse >= least) break;
			if (taken.every((other) => !other || areClear(other, spot))) fit([...taken, spot], worse + spot.worse);
		}
		fit([...taken, null], worse + LEFT_OUT);
	};
	fit([], 0);
	return best;
}

// One of each name's `spots`, so that no two of their boxes meet, or null when no way is found in `most` tries. The
// name with the fewest spots left goes first, and takes the first of them that leaves room for the rest.
function fitTogether(spots, most) {
	const taken = spots.map(() => null);
	let tries = 0;
	const fit = (left) => {
		let next = -1;
		left.forEach((free, i) => {
			if (!taken[i] && (next < 0 || free.length < left[next].length)) next = i;
		});
		if (next < 0) return true;
		for (const spot of left[next]) {
			if (++tries > most) break;
			taken[next] = spot;
			if (fit(left.map((free, i) => (taken[i] ? free : free.filter((other) => !boxesMeet([spot.box], [other.box])))))) return true;
		}
		taken[next] = null;
		return false;
	};
	return fit(spots) ? taken : null;
}

// Boxes that cover a line of text `width` by `height` about (x, y), turned by `angle`: one for each piece of it. The pieces
// are short, or the boxes of a line at a slant would take in much that is beside it.
function textBoxes(x, y, width, height, angle) {
	if (angle === 0) return [[x - width / 2, y - height / 2, x + width / 2, y + height / 2]];
	const count = Math.max(1, Math.ceil((3 * width) / height));
	const [along, down] = [Math.abs(Math.cos(angle)), Math.abs(Math.sin(angle))];
	const [halfWidth, halfHeight] = [((width / count) * along + height * down) / 2, ((width / count) * down + height * along) / 2];
	const boxes = [];
	for (let i = 0; i < count; i++) {
		const off = ((i + 0.5) / count - 0.5) * width;
		const [middleX, middleY] = [x + off * Math.cos(angle), y + off * Math.sin(angle)];
		boxes.push([middleX - halfWidth, middleY - halfHeight, middleX + halfWidth, middleY + halfHeight]);
	}
	return boxes;
}

// The longest round distance that is no longer than `most` metres, with its words.
function scaleBar(most) {
	const metres = [5000, 2000, 1000, 500, 200, 100, 50, 20, 10].find((m) => m <= most) || 10;
	const miles = metres / 1609.344;
	const real = miles >= 0.1 ? miles.toFixed(miles < 1 ? 2 : 1) + " mi" : Math.round(metres * 3.28084 / 10) * 10 + " ft";
	return { metres, words: (metres >= 1000 ? metres / 1000 + " km" : metres + " m") + " (" + real + ")" };
}
