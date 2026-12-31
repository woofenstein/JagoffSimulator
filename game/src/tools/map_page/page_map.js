// Draws the map. MapPageData says what `data` holds. The files after this in the page hold the picture that is
// kept of it (page_picture.js), the drive that is drawn here as `trip` (page_drives.js), and the notes
// (page_notes.js).

const byId = (id) => document.getElementById(id);
const data = JSON.parse(byId("map-data").textContent);
const canvas = byId("map");
const windowCtx = canvas.getContext("2d");
let ctx = windowCtx;    // what is drawn on: the window, or the picture that is kept of the map
const styles = getComputedStyle(document.documentElement);
const color = (name) => styles.getPropertyValue("--" + name).trim();
const isTouch = matchMedia("(pointer: coarse)").matches;
const press = isTouch ? "Tap" : "Click";

const LETTERS = color("letters");
const HALO = "rgba(251, 252, 250, 0.88)";    // round names and signs, so that they show on any ground
const WATER_LETTERS = "Cambria, Georgia, 'Times New Roman', serif";
const RULER = { left: 30, top: 24 };
const [LEFT, TOP, RIGHT, BOTTOM] = data.box;
const CLOSEST = 4;    // pixels to a metre, at most
const PIECE_POINTS = 64;    // of a contour, so that only the pieces in view need drawing
const FAR = { scale: 0.1, shade: 0.65 };    // how strong the hills are shaded, at this scale and farther off
const NEAR_SCALE = 0.2;    // from here in, the shading is at its full strength
const ZOOM_STEP = 1.6;    // of the buttons + and -
const FAINT = 0.6;    // how strong the side streets, steps and paths are on the whole map
const STREET_NAMES_FROM = 0.19;    // pixels to a metre, for the names of side streets, and for landmarks' signs and names
const FULL_LANDMARKS_FROM = STREET_NAMES_FROM / ZOOM_STEP;    // and for those of landmarks in a neighborhood built in full
const DRAG_FROM = isTouch ? 10 : 4;    // pixels a press may stray and still be a click

// How wide a road is drawn: never under `least` or over `most` pixels, and `metres` wide between.
const KINDS = {
	steep: { least: 1, metres: 9, most: 8, fill: "main", edge: "steep-edge" },
	local: { least: 0.8, metres: 9, most: 8, fill: "main", edge: "local-edge" },
	main: { least: 1.7, metres: 15, most: 11, fill: "main", edge: "main-edge" },
	ramp: { least: 1.4, metres: 9, most: 8, fill: "parkway", edge: "parkway-edge" },
	boulevard: { least: 2.6, metres: 19, most: 14, fill: "boulevard", edge: "boulevard-edge" },
	parkway: { least: 3.6, metres: 26, most: 20, fill: "parkway", edge: "parkway-edge" },
	// These are drawn apart from the roads.
	trail: { least: 2, metres: 5, most: 4, fill: "trail", edge: "trail-edge" },
	street: { least: 1, metres: 7, most: 6, fill: "street", edge: "street-edge" },
	steps: { least: 4, metres: 6, most: 9, fill: "steps" },
	path: { least: 1, metres: 3, most: 2, fill: "path" },
};
const GROUNDS = {
	park: { fill: "park", edge: "park-edge", border: 1, ink: "park-ink" },
	zoo: { fill: "zoo", edge: "zoo-edge", border: 2, ink: "park-ink" },
	cemetery: { fill: "cemetery", edge: "cemetery-edge", border: 1, ink: "cemetery-ink" },
	basin: { fill: "water", edge: "shore", border: 1.2, ink: "water-ink" },
};
const LEAST_FOOTPRINT = 6;    // pixels, either way across a landmark that stands up
const MARK = { least: 14, most: 22 };    // pixels, of the sign of such a landmark: as wide as the landmark is, between these
const MARK_ASIDE = 0.8;    // widths of the sign that it may stand off its place, where that is no larger
const NAMED_FROM = 8;    // pixels long that the drawing of a landmark is, for it to be named while its sign is not shown
const SIDE_BY_SIDE = 20;    // metres between two things of one name that share it, at most
const NAME_GAPS = [4, 9, 16, 25, 35];    // pixels between a landmark and its name
const SOUGHT_GAPS = [4, 7, 9, 12, 16, 20, 25, 30, 35, 42, 50, 60, 75];    // it may stand farther off what people look for, or a ground
const ENOUGH_SPOTS = { first: 120, ground: 40, other: 8 };    // to choose from, so that none farther off is looked for
const LEADER_FROM = 16;    // of those, from where a line leads from the name to the landmark, once side streets are named
// What makes a place for the name of a landmark worse, in pixels of that gap: that it stands toward a corner, each side street
// it lies over, that it is as near to another landmark, each way to write it that comes before, each pixel that its letters are
// smaller, and that a road lies between. The length of its line counts times itself, over the last figure, as a short one does no
// harm and a long one does. What is named first pays `side` for a place across a road, far more than the rest comes to, so that it
// keeps to its own side where it can. It pays that for its smallest letters too: a place on its own side that has room for no
// others is not worth more than one across the road, and would only take the room of the small things by it.
const WORSE = { corner: 10, street: 9, other: 30, writing: 4, smaller: 12, across: 10, side: 1000, line: 50 };
const LONGEST_LEADER = { sought: 2 * Math.max(...SOUGHT_GAPS), other: 70 };    // pixels, of a line to what people look for and to all else
const LINE_ENDS_APART = 3;    // pixels between the end of such a line and any other landmark
// The places on a ground where its name may stand: so many pixels apart at least, and so many along its longer side at most.
const GROUND_NET = { least: 12, most: 40 };
const ONE_OVER = 1e6;    // more pixels than any map has, so that a street less under a name comes before how far off it is
const NAMES_APART = 8;    // pixels between the names of two landmarks, or they would read as one
const SIGN = { least: 11, metres: 24, most: 18 };    // of the P at a trailhead: pixels, and metres between, as for a road
// Where a P may go from its trailhead, in widths of the P, the nearest first.
const SIGN_SPOTS = [[0, 0], ...[0.25, 0.5, 0.75, 1, 1.25, 1.5, 1.75, 2, 2.25, 2.5].flatMap((far) =>
	Array.from({ length: 24 }, (_, i) => [far * Math.sin((i * Math.PI) / 12), -far * Math.cos((i * Math.PI) / 12)]))];
const LEVELS = {
	full: { weight: 700, ink: "ink", border: 2.2, dash: [] },
	recognizable: { weight: 600, ink: "ink", border: 1.1, dash: [] },
	suburb: { weight: 400, ink: "quiet", border: 1.1, dash: [6, 4] },
};
// How the names that have to be there may be laid: the size of a full neighborhood's and of every other name, in
// pixels, and by what share of its width a full neighborhood's may stand to one side of its place. The first of
// these is used that has room for them all. A name far from its place would make the place look wrong, so
// somewhat smaller letters come before standing far to one side.
const LAYOUTS = [
	{ full: 15, other: 13, aside: 0.25 },
	{ full: 14, other: 12, aside: 0.25 },
	{ full: 13, other: 11, aside: 0.25 },
	{ full: 13, other: 11, aside: 0.5 },
	{ full: 12, other: 10, aside: 0.5 },
	{ full: 11, other: 10, aside: 0.5 },
];
const LEAST_LETTERS = 10;    // pixels, of the smallest name
const MOST_TRIES = 400;    // to find that room, for each of them, or for what is named first
const END_DOT = { radius: 8, line: 4 };    // pixels, of the dot at an end of the drive that is shown
const END_DOT_ACROSS = 2 * END_DOT.radius + END_DOT.line;
const SAME_NAME_APART = 700;    // pixels between two places that show one name, or two names along one road
const PARTS_APART = 90;    // and between the name of a road and that of the side street it goes on as
const LEAST_NAMED_TRAIL = 100;    // pixels long, for a name beside it
const COVER_SQUARE = 20;    // metres along a side of the squares that open ground is made of, as MapCover.CELL_M has it

const colors = {};
for (const name of ["table", "land", "water", "shore", "water-ink", "parkway", "parkway-edge", "boulevard", "boulevard-edge", "main",
	"main-edge", "local-edge", "steep-edge", "bridge", "bridge-edge", "incline", "route", "full", "recognizable", "border", "contour",
	"street", "street-edge", "steps", "path", "park", "park-edge", "park-ink", "woods", "zoo", "zoo-edge", "cemetery", "cemetery-edge",
	"cemetery-ink", "landmark", "landmark-ink", "court", "court-line", "court-net", "sand", "sand-edge", "pool", "pool-lane", "pool-edge",
	"pen", "fence", "track", "track-grass", "track-edge", "play", "play-edge", "walk", "bed", "bed-edge", "flowers", "asphalt", "asphalt-edge",
	"trail", "trail-edge", "parking", "ink", "quiet", "paper"]) {
	colors[name] = color(name);
}

// --- What there is to draw ---

function addLine(path, line, isClosed) {
	path.moveTo(line[0], line[1]);
	for (let i = 2; i < line.length; i += 2) path.lineTo(line[i], line[i + 1]);
	if (isClosed) path.closePath();
}

// The same as a smooth curve, for contours, as their points are as far apart as the height grid's. It comes in
// pieces that run on from each other, each with the box it lies in.
function curvePieces(line) {
	const last = line.length - 2;
	const pieces = [];
	let piece = null;
	const start = (x, y) => {
		piece = { path: new Path2D(), box: [x, y, x, y] };
		piece.path.moveTo(x, y);
		pieces.push(piece);
	};
	start(line[0], line[1]);
	for (let i = 2; i < last; i += 2) {
		const isNextLast = i + 2 === last;
		const x = isNextLast ? line[last] : (line[i] + line[i + 2]) / 2;
		const y = isNextLast ? line[last + 1] : (line[i + 1] + line[i + 3]) / 2;
		piece.path.quadraticCurveTo(line[i], line[i + 1], x, y);
		growBox(piece.box, line[i], line[i + 1]);
		growBox(piece.box, x, y);
		if (i % (2 * PIECE_POINTS) === 0 && !isNextLast) start(x, y);
	}
	if (last === 2) {
		piece.path.lineTo(line[2], line[3]);
		growBox(piece.box, line[2], line[3]);
	}
	return pieces;
}

function pathOf(packedLines, isClosed) {
	const path = new Path2D();
	for (const packed of packedLines) addLine(path, unpack(packed, data.unit), isClosed);
	return path;
}

const water = pathOf(data.banks.concat(data.islands), true);

const contours = data.contours.map((contour) => ({
	isMain: contour.height % 50 === 0,
	pieces: contour.lines.flatMap((packed) => curvePieces(unpack(packed, data.unit))),
}));

const areas = data.areas.map((area) => {
	const boxOfRings = (rings) => boxOf(rings.flatMap((ring) => Array.from(unpack(ring, data.unit))));
	const main = boxOfRings(area.rings.slice(0, area.mains));
	return { name: area.name, level: area.level, at: area.at, box: boxOfRings(area.rings), width: main[2] - main[0], fill: pathOf(area.rings, true),
		outer: pathOf(area.outer, false), inner: pathOf(area.inner, false) };
});

const roads = data.roads.map((packed) => {
	const road = { name: packed.name, kind: packed.kind, line: unpack(packed.line, data.unit), along: unpackSteps(packed.steps, data.unit) };
	road.length = road.along[road.along.length - 1];
	road.box = boxOf(road.line);
	road.spans = packed.spans.map((span) => {
		const from = span.from * data.unit;
		const to = span.to * data.unit;
		const line = piece(road, from, to);
		const path = new Path2D();
		addLine(path, line, false);
		return { kind: span.kind, name: span.name, from, to, length: to - from, path, line, middle: pointAt(road, (from + to) / 2) };
	});
	// The road but for its tunnels, which are drawn another way.
	road.open = new Path2D();
	let from = 0;
	for (const span of road.spans.filter((s) => s.kind === "tunnel").sort((a, b) => a.from - b.from)) {
		if (span.from > from) addLine(road.open, piece(road, from, span.from), false);
		from = Math.max(from, span.to);
	}
	if (from < road.length) addLine(road.open, piece(road, from, road.length), false);
	return road;
});
const isTrail = (road) => road.kind === "trail";
const trails = roads.filter(isTrail);
const carRoads = roads.filter((road) => !isTrail(road));
const roadsByKind = Object.keys(KINDS).flatMap((kind) => carRoads.filter((road) => road.kind === kind));

// These roads, streets or bridges in their order, but that those of one name change places with each other for the longest
// to come first. Where only one of them can have the name, it is the one that people know by it.
function longestFirst(some) {
	const byName = new Map();
	for (const one of [...some].sort((a, b) => b.length - a.length)) byName.set(one.name, [...(byName.get(one.name) || []), one]);
	return some.map(({ name }) => byName.get(name).shift());
}

// Half the length and half the width of a landmark's footprint, in metres, and the turn from due east to its length.
const halfSizes = (landmark) => landmark.footprint.map((metres) => metres / 2);
const turnOf = (landmark) => ((landmark.bearing - 90) * Math.PI) / 180;

// The corners of a landmark that is so many metres to each side of its middle, along it and across.
function cornersOf(landmark, [length, width]) {
	const [cos, sin] = [Math.cos(turnOf(landmark)), Math.sin(turnOf(landmark))];
	return [[-1, -1], [1, -1], [1, 1], [-1, 1], [-1, -1]].flatMap(([a, b]) =>
		[landmark.at[0] + a * length * cos - b * width * sin, landmark.at[1] + a * length * sin + b * width * cos]);
}

const waterRings = data.banks.concat(data.islands).map((packed) => unpack(packed, data.unit));

// The open ground of a park with woods, as rings. It is given in squares, and drawn as the edge of a wood would run. What
// that adds to it here and there is woods of the same park, and never a part of what is `inTheWay`.
function openRings(ground, outline) {
	const open = ground.open.map((packed) => unpack(packed, data.unit));
	const others = data.grounds.filter((other) => other !== ground).map((other) => unpack(other.rings[0], data.unit));
	const inTheWay = [...others, ...data.landmarks.map((landmark) => cornersOf(landmark, halfSizes(landmark)))];
	const isFree = (box) => {
		const middle = [(box[0] + box[2]) / 2, (box[1] + box[3]) / 2];
		if (isWithinRings(open, ...middle)) return true;
		return isWithin(outline, ...middle) && !isWithinRings(waterRings, ...middle) && !inTheWay.some((ring) => isWithin(ring, ...middle))
			&& ![outline, ...waterRings, ...inTheWay].some((ring) => lineMeetsBox(ring, box));
	};
	return open.map((ring) => roundedRing(ring, COVER_SQUARE, isFree));
}

// Parks, cemeteries, zoos and reservoirs, the largest first.
const grounds = data.grounds.map((ground) => {
	const line = unpack(ground.rings[0], data.unit);
	const box = boxOf(line);
	const outline = pathOf(ground.rings, true);
	// Filled "evenodd", as a patch of open ground may have woods inside it. The woods are all that the patches leave.
	const [open, woods] = ground.has_woods ? [new Path2D(), pathOf(ground.rings, true)] : [outline, null];
	if (woods) {
		for (const ring of openRings(ground, line)) {
			addLine(open, ring, true);
			addLine(woods, ring, true);
		}
	}
	return { name: ground.name, kind: ground.kind, isFirst: ground.named_first, at: ground.at, line, box, width: box[2] - box[0], outline, open, woods };
});
const isStadium = (landmark) => landmark.kind === "stadium";
const isTrailhead = (landmark) => landmark.kind === "trailhead";
const isFlat = (landmark) => landmark.kind in GROUND_LOOKS;
const trailheads = data.landmarks.filter(isTrailhead);    // they go with the trails
// The stadiums come first, as names are given room in this order.
const landmarks = [...data.landmarks.filter(isStadium), ...data.landmarks.filter((landmark) => !isStadium(landmark) && !isTrailhead(landmark))];
const standing = landmarks.filter((landmark) => !isFlat(landmark));

// What lies flat, with the pieces it is drawn in as paths in metres.
const flatThings = landmarks.filter(isFlat).map((landmark) => {
	const [cos, sin] = [Math.cos(turnOf(landmark)), Math.sin(turnOf(landmark))];
	const placed = (line) => {
		const out = [];
		for (let i = 0; i < line.length; i += 2) out.push(landmark.at[0] + line[i] * cos - line[i + 1] * sin, landmark.at[1] + line[i] * sin + line[i + 1] * cos);
		return out;
	};
	const pieces = GROUND_LOOKS[landmark.kind](...halfSizes(landmark)).map((piece) => {
		const path = new Path2D();
		for (const line of piece.rings || piece.lines) addLine(path, placed(line), Boolean(piece.rings));
		return { ...piece, path };
	});
	return { at: landmark.at, reach: Math.hypot(...halfSizes(landmark)), narrow: Math.min(...landmark.footprint), pieces };
});

// Landmarks of one name that lie side by side share it: { name, members, isStadium, isFirst, from, long }, `from` in pixels to a
// metre, and `long` the metres that they are drawn along. What `isFirst` is named before what lies round it.
const landmarkGroups = [];
for (const landmark of landmarks) {
	const outline = cornersOf(landmark, halfSizes(landmark));
	const isBeside = (other) => {
		const line = cornersOf(other, halfSizes(other));
		return [0, 2, 4, 6].some((i) => Math.min(gapToLine(line, outline[i], outline[i + 1]), gapToLine(outline, line[i], line[i + 1])) <= SIDE_BY_SIDE);
	};
	const group = landmarkGroups.find(({ name, members }) => name === landmark.name && members.some(isBeside));
	if (group) group.members.push(landmark);
	else landmarkGroups.push({ name: landmark.name, members: [landmark], isStadium: isStadium(landmark), isFirst: landmark.named_first });
}
const fullRings = data.areas.filter((area) => area.level === "full").flatMap((area) => area.rings.map((ring) => unpack(ring, data.unit)));
const isInFull = ([x, y]) => fullRings.some((ring) => isWithin(ring, x, y));
const isInPark = ([x, y]) => grounds.some(({ kind, line }) => kind === "park" && isWithin(line, x, y));
// The small things of a park wait for the side streets, wherever it is.
for (const landmark of landmarks) landmark.from = isInFull(landmark.at) && (isStadium(landmark) || !isInPark(landmark.at)) ? FULL_LANDMARKS_FROM : STREET_NAMES_FROM;
for (const group of landmarkGroups) {
	const { members } = group;
	group.from = Math.min(...members.map(({ from }) => from));
	group.long = Math.max(...members.flatMap((a) => members.map((b) => Math.hypot(a.at[0] - b.at[0], a.at[1] - b.at[1]) + Math.max(...a.footprint))));
}

// The side streets, city steps and park paths. No drive takes them, and a click never picks one.
const streets = data.streets.map((packed) => {
	const line = unpack(packed.line, data.unit);
	const path = new Path2D();
	addLine(path, line, false);
	const along = alongOf(line);
	return { name: packed.name || "", kind: packed.kind === "local" ? "street" : packed.kind, line, along, length: along[along.length - 1], box: boxOf(line), path };
});
const isSideStreet = (street) => street.kind === "street";
const sideStreets = streets.filter(isSideStreet);
const footWays = streets.filter((street) => !isSideStreet(street));

const links = data.links.map((link) => ({ name: link.name, line: unpack(link.line, data.unit), path: pathOf([link.line], false) }));
data.places.forEach((place, i) => { place.number = i; });

// The lines that the name of a landmark or a park keeps off, each with its layer and the kind of road it is.
const linesInTheWay = new LineGrid();
for (const { kind, line } of carRoads) linesInTheWay.add(line, { layer: "roads", kind });
for (const { kind, line } of trails) linesInTheWay.add(line, { layer: "trails", kind, isMinor: true });
for (const { kind, line } of streets) if (kind !== "path") linesInTheWay.add(line, { layer: kind === "street" ? "streets" : "foot_ways", kind, isMinor: true });
// And the outlines, of which it also keeps out: the lakes, and all that is built.
const outlinesInTheWay = [...grounds.filter(({ kind }) => kind === "basin").map((ground) => ({ ground, line: ground.line })),
	...landmarks.map((landmark) => ({ line: cornersOf(landmark, halfSizes(landmark)) }))].map((outline) => ({ ...outline, box: boxOf(outline.line) }));
for (const outline of outlinesInTheWay) linesInTheWay.add(outline.line, { layer: "parks", ground: outline.ground });

// What a note can be near.
const namedThings = [
	...data.places.map(({ name, at }) => ({ name, line: at })),
	...trails.map(({ name, line }) => ({ name, line, isTrail: true })),
	...grounds.map(({ name, line }) => ({ name, line, isGround: true })),
	...data.landmarks.map(({ name, at }) => ({ name, line: at })),
];
// The side streets and steps that have a name, while their switch is on. A note can be near these too.
const namedStreets = () => [...(layers.streets ? sideStreets : []), ...(layers.foot_ways ? footWays : [])].filter((street) => street.name);

const stops = data.places.filter((place) => place.is_stop);
stops.forEach((place, i) => { place.index = i; });

const shade = data.shade ? new Image() : null;
if (shade) {
	shade.onload = redraw;
	shade.src = data.shade.image;
}

// --- The view ---

// `x` and `y` are the place at the window's top left corner, and `scale` is pixels to a metre.
const view = { x: LEFT, y: TOP, scale: 0.05 };
const size = { width: 0, height: 0, dots: 1 };
const isNarrow = () => size.width <= 760;
const layers = {};

const toWorld = (x, y) => [view.x + x / view.scale, view.y + y / view.scale];
const toScreen = (x, y) => [(x - view.x) * view.scale, (y - view.y) * view.scale];

// The part of the window that nothing covers. The strip of a wide window that the panel stands in is left out of it when the
// panel is folded too, as its head still lies over the corner of the map.
function openPart() {
	const panel = byId("panel");
	const isBelow = isNarrow() && !panel.classList.contains("is-open");
	return {
		left: RULER.left,
		top: RULER.top,
		right: size.width - (isNarrow() ? 0 : panel.offsetWidth),
		bottom: size.height - (isBelow ? byId("panel-head").offsetHeight : 0),
	};
}

function wholeScale() {
	const part = openPart();
	return Math.max(0.01, Math.min((part.right - part.left - 16) / (RIGHT - LEFT), (part.bottom - part.top - 16) / (BOTTOM - TOP)));
}

function centerOn(x, y, scale, part = openPart()) {
	view.scale = scale;
	view.x = x - (part.left + part.right) / 2 / scale;
	view.y = y - (part.top + part.bottom) / 2 / scale;
	redraw();
}

function showAll() {
	centerOn((LEFT + RIGHT) / 2, (TOP + BOTTOM) / 2, wholeScale());
}

// Keeps some of the map in the middle of the window.
function holdView() {
	const part = openPart();
	const half = [(part.left + part.right) / 2 / view.scale, (part.top + part.bottom) / 2 / view.scale];
	view.x = Math.min(Math.max(view.x, LEFT - half[0]), RIGHT - half[0]);
	view.y = Math.min(Math.max(view.y, TOP - half[1]), BOTTOM - half[1]);
}

function zoomAt(x, y, factor) {
	const [wx, wy] = toWorld(x, y);
	view.scale = Math.min(Math.max(view.scale * factor, wholeScale() * 0.7), CLOSEST);
	view.x = wx - x / view.scale;
	view.y = wy - y / view.scale;
	holdView();
	redraw();
}

function zoomMiddle(factor) {
	const part = openPart();
	zoomAt((part.left + part.right) / 2, (part.top + part.bottom) / 2, factor);
}

function fitWindow() {
	const isFirst = size.width === 0;
	const wasNarrow = isNarrow();
	const middle = toWorld(size.width / 2, size.height / 2);
	size.width = window.innerWidth;
	size.height = window.innerHeight;
	size.dots = Math.min(window.devicePixelRatio || 1, 3);
	canvas.width = Math.round(size.width * size.dots);
	canvas.height = Math.round(size.height * size.dots);
	document.documentElement.style.setProperty("--panel-height", byId("panel-head").offsetHeight + "px");
	if (!isFirst) {
		view.x = middle[0] - size.width / 2 / view.scale;
		view.y = middle[1] - size.height / 2 / view.scale;
		holdView();
		if (isNarrow() && !wasNarrow) foldPanel(true);    // open, it would cover most of the map
	}
	redraw();
}

// --- Drawing ---

let isAsked = false;
function redraw() {
	if (isAsked) return;
	isAsked = true;
	requestAnimationFrame(() => {
		isAsked = false;
		draw();
	});
}

const roadWidth = (kind) => Math.min(Math.max(KINDS[kind].least, KINDS[kind].metres * view.scale), KINDS[kind].most);

// The part of the map being painted, as a box in metres. What lies outside it is passed over.
let painted = [0, 0, 0, 0];
function isSeen(box, pixels) {
	const more = pixels / view.scale;
	return box[0] - more < painted[2] && painted[0] < box[2] + more && box[1] - more < painted[3] && painted[1] < box[3] + more;
}

// Strokes a path given in metres, `width` pixels wide.
function stroke(path, name, width, dash = []) {
	ctx.strokeStyle = colors[name] || name;
	ctx.lineWidth = width / view.scale;
	ctx.setLineDash(dash.map((d) => d / view.scale));
	ctx.stroke(path);
}

function useMetres() {
	const s = view.scale * size.dots;
	ctx.setTransform(s, 0, 0, s, -view.x * s, -view.y * s);
}

function usePixels() {
	ctx.setTransform(size.dots, 0, 0, size.dots, 0, 0);
	ctx.setLineDash([]);
}

function draw() {
	drawMap();
	usePixels();
	ctx.lineJoin = "round";
	if (layers.notes) drawNotes();
	drawShown();
	if (layers.grid) drawRulers();
	drawScaleBar();
	placeNoteCard();
}

// All that moves along with the map and does not change with a note. drawMap() keeps a picture of it.
function drawEverythingFixed() {
	usePixels();
	ctx.fillStyle = colors.table;
	ctx.fillRect(0, 0, size.width, size.height);
	ctx.save();
	useMetres();
	ctx.beginPath();
	ctx.rect(LEFT, TOP, RIGHT - LEFT, BOTTOM - TOP);
	ctx.clip();
	ctx.lineJoin = "round";
	ctx.lineCap = "round";
	drawGround();
	if (layers.grid) drawGridLines();
	if (layers.streets) drawSideStreets();
	if (layers.foot_ways) drawFootWays();
	if (layers.roads) drawRoads();
	if (layers.trails) drawTrails();
	if (layers.parks) drawFootprints(standing, "landmark", "landmark-ink", 1);
	if (layers.trails) drawFootprints(trailheads.filter(isGroundShown), "parking", "paper", 1.3);
	if (trip.line) drawTrip();
	usePixels();
	if (layers.parks) drawMarks();
	if (layers.trails) drawSigns();
	if (layers.places) drawPlaces();
	drawTripEnds();
	ctx.restore();

	useMetres();
	ctx.strokeStyle = colors.ink;
	ctx.lineWidth = 1.5 / view.scale;
	ctx.strokeRect(LEFT, TOP, RIGHT - LEFT, BOTTOM - TOP);
	usePixels();
	drawLabels();
}

// The hills are fainter from far off, where they would crowd the colors and names of the neighborhoods.
function shadeStrength() {
	const t = Math.log(view.scale / FAR.scale) / Math.log(NEAR_SCALE / FAR.scale);
	return FAR.shade + (1 - FAR.shade) * Math.min(Math.max(t, 0), 1);
}

function drawGround() {
	ctx.fillStyle = colors.land;
	ctx.fillRect(LEFT, TOP, RIGHT - LEFT, BOTTOM - TOP);
	if (layers.heights && shade && shade.complete) {
		ctx.imageSmoothingEnabled = true;
		ctx.imageSmoothingQuality = "high";
		ctx.globalAlpha = shadeStrength();
		ctx.drawImage(shade, data.shade.x, data.shade.y, data.shade.width, data.shade.height);
		ctx.globalAlpha = 1;
	}
	const seenAreas = areas.filter((area) => isSeen(area.box, 4));
	if (layers.areas) {
		ctx.globalAlpha = 0.5;    // so that the hills show through
		for (const area of seenAreas) {
			if (area.level === "suburb") continue;
			ctx.fillStyle = colors[area.level];
			ctx.fill(area.fill, "nonzero");
		}
		ctx.globalAlpha = 1;
	}
	if (layers.contours) {
		ctx.globalAlpha = 0.7;
		for (const contour of contours) {
			// All of them together would hide the map from far off.
			if (view.scale <= (contour.isMain ? 0.09 : 0.19)) continue;
			// Together, so that where one piece runs on into the next is not drawn twice.
			const path = new Path2D();
			for (const piece of contour.pieces) {
				if (isSeen(piece.box, 2)) path.addPath(piece.path);
			}
			stroke(path, "contour", contour.isMain ? 1.4 : 0.7);
		}
		ctx.globalAlpha = 1;
	}
	if (layers.areas) {
		for (const area of seenAreas) {
			ctx.globalAlpha = 0.3;
			stroke(area.inner, "border", 0.8, [2, 3]);
			ctx.globalAlpha = 0.85;
			stroke(area.outer, "border", LEVELS[area.level].border, LEVELS[area.level].dash);
		}
		ctx.globalAlpha = 1;
	}
	if (layers.parks) drawGrounds();
	// The river goes over the outlines, as those of the city run down the middle of it.
	if (layers.rivers) {
		ctx.fillStyle = colors.water;
		ctx.fill(water, "evenodd");
		stroke(water, "shore", 1.2);
	}
	if (layers.parks) drawFlatThings();
}

function drawGrounds() {
	for (const ground of grounds) {
		if (!isSeen(ground.box, 4)) continue;
		const { fill, edge, border } = GROUNDS[ground.kind];
		ctx.globalAlpha = ground.kind === "basin" ? 1 : 0.7;    // so that the hills show through
		if (ground.woods) {
			ctx.fillStyle = colors.woods;
			ctx.fill(ground.woods, "evenodd");
		}
		ctx.fillStyle = colors[fill];
		ctx.fill(ground.open, "evenodd");
		ctx.globalAlpha = 1;
		stroke(ground.outline, edge, border);
	}
}

// Courts, pools, gardens and the like, as large as they are.
function drawFlatThings() {
	ctx.lineCap = "butt";
	for (const { at, reach, narrow, pieces } of flatThings) {
		if (!isSeen([at[0] - reach, at[1] - reach, at[0] + reach, at[1] + reach], 4)) continue;
		for (const { path, rings, ink, metres, least, dash, isFine } of pieces) {
			if (isFine && narrow * view.scale < FINE_FROM) continue;
			if (rings) {
				ctx.fillStyle = colors[ink];
				ctx.fill(path);
			} else stroke(path, ink, Math.max(metres * view.scale, least), (dash || []).map((length) => length * view.scale));
		}
	}
	ctx.lineCap = "round";
}

// The same in pixels, as a landmark is drawn: a small one that stands up is larger than it is.
const drawnHalfSizes = (landmark) => halfSizes(landmark).map((half) => Math.max(half * view.scale, isFlat(landmark) ? 0 : LEAST_FOOTPRINT / 2));

function drawFootprints(some, fill, edge, border) {
	for (const landmark of some) {
		if (!isSeen([...landmark.at, ...landmark.at], Math.hypot(...drawnHalfSizes(landmark)) + 4)) continue;
		// From farther out than its sign, a landmark is no more than a pale spot on the map.
		for (const [more, ink] of [[border, view.scale < landmark.from ? HALO : colors[edge]], [0, colors[fill]]]) {
			const path = new Path2D();
			addLine(path, cornersOf(landmark, drawnHalfSizes(landmark).map((half) => (half + more) / view.scale)), true);
			ctx.fillStyle = ink;
			ctx.fill(path);
		}
	}
}

const markSize = (landmark) => Math.min(Math.max(MARK.least, Math.min(...landmark.footprint) * view.scale), MARK.most);

// The sign of each landmark that stands up, where labelsNow() has found room for it.
function drawMarks() {
	labelsNow();
	for (const [landmark, at] of laid.marks) {
		const wide = markSize(landmark);
		if (!isSeen([...at, ...at], wide)) continue;
		const [x, y] = toScreen(...at);
		const path = new Path2D();
		for (const ring of SIGNS[landmark.kind]) addLine(path, ring.map((figure, i) => (i % 2 ? y : x) + (figure * wide) / 16), true);
		ctx.strokeStyle = HALO;
		ctx.lineWidth = 3;
		ctx.stroke(path);
		ctx.fillStyle = colors["landmark-ink"];
		ctx.fill(path, "evenodd");
	}
}

const signSize = () => Math.min(Math.max(SIGN.least, SIGN.metres * view.scale), SIGN.most);
// The ground of a trailhead is drawn from where it is twice as long as its P. Farther out the P stands for it.
const isGroundShown = (trailhead) => trailhead.footprint[0] * view.scale > 2 * signSize();

// The P of each trailhead with parking, where labelsNow() has found room for it.
function drawSigns() {
	const wide = signSize();
	ctx.textAlign = "center";
	ctx.textBaseline = "middle";
	ctx.font = "700 " + Math.round(wide * 0.8) + "px " + LETTERS;
	for (const at of signsNow().values()) {
		if (!isSeen([...at, ...at], wide)) continue;
		const [x, y] = toScreen(...at);
		for (const [more, ink] of [[1.3, "#ffffff"], [0, colors.parking]]) {
			ctx.fillStyle = ink;
			ctx.fillRect(x - wide / 2 - more, y - wide / 2 - more, wide + 2 * more, wide + 2 * more);
		}
		ctx.fillStyle = "#ffffff";
		ctx.fillText("P", x, y + wide * 0.05);
	}
}

function drawGridLines() {
	const { from, step, count } = data.grid;
	const path = new Path2D();
	for (let i = 0; i <= count; i++) {
		const at = from + i * step;
		addLine(path, [at, TOP, at, BOTTOM], false);
		addLine(path, [LEFT, at, RIGHT, at], false);
	}
	ctx.globalAlpha = 0.28;
	stroke(path, "ink", 0.8);
	ctx.globalAlpha = 1;
}

// Side streets, steps and paths are faint on the whole map, where they would crowd it, and at full strength from two
// presses of the + button in.
function streetStrength() {
	const t = Math.log(view.scale / wholeScale()) / Math.log(ZOOM_STEP ** 2);
	return FAINT + (1 - FAINT) * Math.min(Math.max(t, 0), 1);
}

// Those of `some` that are in the part being painted, as one path: many short lines are drawn faster so, and where two of
// them meet neither shows through the other.
function seenTogether(some) {
	const path = new Path2D();
	for (const street of some) {
		if (isSeen(street.box, 10)) path.addPath(street.path);
	}
	return path;
}

function drawSideStreets() {
	const path = seenTogether(sideStreets);
	const width = roadWidth("street");
	ctx.globalAlpha = streetStrength();
	stroke(path, KINDS.street.edge, width + 1.2);
	stroke(path, KINDS.street.fill, width);
	ctx.globalAlpha = 1;
}

// Steps are a row of short lines across the way, and paths a row of dots.
function drawFootWays() {
	ctx.globalAlpha = streetStrength();
	const dot = roadWidth("path");
	stroke(seenTogether(footWays.filter(({ kind }) => kind === "path")), KINDS.path.fill, dot, [0, dot * 2.2]);
	ctx.lineCap = "butt";
	stroke(seenTogether(footWays.filter(({ kind }) => kind === "steps")), KINDS.steps.fill, roadWidth("steps"), [1.5, 2]);
	ctx.lineCap = "round";
	ctx.globalAlpha = 1;
}

function drawRoads() {
	const seen = roadsByKind.filter((road) => isSeen(road.box, 20));
	drawTunnels(seen);
	for (const road of seen) stroke(road.open, KINDS[road.kind].edge, roadWidth(road.kind) + 1.8);
	for (const road of seen) {
		const width = roadWidth(road.kind);
		stroke(road.open, KINDS[road.kind].fill, width);
		if (road.kind === "parkway" && width > 5) stroke(road.open, "#ffffff", 1);
	}
	drawBridges(seen);
	ctx.lineCap = "butt";
	for (const link of links) {
		stroke(link.path, "incline", 8, [1.5, 5]);
		stroke(link.path, "incline", 2);
	}
	ctx.lineCap = "round";
}

// Over the roads, as a trail beside a parkway would be hidden by it from far off. The white under the dashes tells them
// from those of a tunnel and of a border.
function drawTrails() {
	const seen = trails.filter((trail) => isSeen(trail.box, 20));
	const width = roadWidth("trail");
	drawTunnels(seen);
	drawBridges(seen);
	ctx.lineCap = "butt";
	for (const trail of seen) stroke(trail.open, KINDS.trail.edge, width + 2.4);
	for (const trail of seen) stroke(trail.open, KINDS.trail.fill, width, [8, 4]);
	ctx.lineCap = "round";
}

function drawBridges(seen) {
	ctx.lineCap = "butt";
	for (const road of seen) {
		for (const span of road.spans) {
			if (span.kind !== "bridge") continue;
			const width = Math.max(roadWidth(road.kind), 3);
			stroke(span.path, "bridge-edge", width + 5);
			stroke(span.path, "bridge", width + 1.5);
		}
	}
	ctx.lineCap = "round";
}

function drawTunnels(seen) {
	for (const road of seen) {
		for (const span of road.spans) {
			if (span.kind === "tunnel") drawTunnel(road, span);
		}
	}
}

function drawTunnel(road, span) {
	const width = Math.max(roadWidth(road.kind) - 1, 2);
	const line = span.line;
	const last = line.length - 2;
	const portals = new Path2D();
	for (const [i, j] of [[0, 2], [last, last - 2]]) {
		const length = Math.hypot(line[j] - line[i], line[j + 1] - line[i + 1]) || 1;
		const reach = (width / 2 + 4) / view.scale / length;
		const across = [-(line[j + 1] - line[i + 1]) * reach, (line[j] - line[i]) * reach];
		addLine(portals, [line[i] - across[0], line[i + 1] - across[1], line[i] + across[0], line[i + 1] + across[1]], false);
	}
	ctx.lineCap = "butt";
	stroke(span.path, KINDS[road.kind].fill === "main" ? KINDS[road.kind].edge : KINDS[road.kind].fill, width, [7, 5]);
	stroke(portals, "ink", 2.5);
	ctx.lineCap = "round";
}

function drawTrip() {
	const width = Math.max(5, roadWidth("main"));
	stroke(trip.line, "#ffffff", width + 4);
	stroke(trip.line, "route", width);
	stroke(trip.ends, "route", 2, [2, 4]);
}

const dotSize = () => Math.min(Math.max(1.9, view.scale * 16), 5);
// From far off only the places a drive can start at have a mark. One named after a bridge or an incline never has.
const isMarked = (place) => place.is_stop || (view.scale >= 0.12 && !spanNames.has(place.name));

function drawPlaces() {
	const radius = dotSize();
	for (const place of data.places) {
		if (!isMarked(place) || !isSeen([...place.at, ...place.at], 20)) continue;
		const [x, y] = toScreen(...place.at);
		if (!place.is_stop) {
			const r = radius + 1;
			ctx.beginPath();
			ctx.moveTo(x, y - r);
			ctx.lineTo(x + r, y);
			ctx.lineTo(x, y + r);
			ctx.lineTo(x - r, y);
			ctx.closePath();
		} else {
			ctx.beginPath();
			ctx.arc(x, y, radius, 0, 2 * Math.PI);
		}
		const isDark = place.is_stop && place.is_by_road;
		ctx.fillStyle = isDark ? colors.ink : "#ffffff";
		ctx.strokeStyle = isDark ? "#ffffff" : place.is_stop ? colors.quiet : colors.ink;
		ctx.lineWidth = 1.3;
		ctx.fill();
		ctx.stroke();
	}
}

function drawTripEnds() {
	for (const place of [trip.start, trip.end]) {
		if (!place) continue;
		const [x, y] = toScreen(...place.at);
		ctx.beginPath();
		ctx.arc(x, y, END_DOT.radius, 0, 2 * Math.PI);
		ctx.fillStyle = place === trip.start ? "#ffffff" : colors.route;
		ctx.strokeStyle = colors.route;
		ctx.lineWidth = END_DOT.line;
		ctx.fill();
		ctx.stroke();
	}
}

// --- Names ---

const spanNames = new Set(roads.flatMap((road) => road.spans.map((span) => span.name)).concat(links.map((link) => link.name)));
const roadNames = new Set(carRoads.map((road) => road.name));
const widths = new Map();

function textWidth(text, font) {
	const key = font + "|" + text;
	if (!widths.has(key)) {
		ctx.font = font;
		widths.set(key, ctx.measureText(text).width);
	}
	return widths.get(key);
}

// Names in the order they are given room, most important first. One that would run into another is left out
// until there is room for it closer in.
let laid = { key: "", labels: [], signs: new Map(), marks: new Map() };
function labelsNow() {
	// Two roads of one name are as far apart as the window is wide or tall, where that is less: the one in the window
	// would else go without, for a name that is out of sight.
	const roadsApart = Math.min(SAME_NAME_APART, size.width, size.height);
	const key = [view.scale, layers.areas, layers.roads, layers.rivers, layers.places, layers.parks, layers.trails, layers.streets, layers.foot_ways,
		trip.start?.number, trip.end?.number, roadsApart].join();
	if (laid.key === key) return laid.labels;
	const labels = [];
	const signs = new Map();    // where the P of each trailhead is, by trailhead
	const marks = new Map();    // and the sign of each other landmark
	const room = new Room();
	const spotsByName = new Map();    // the middles of the labels with this name, in pixels
	let layout = LAYOUTS[0];
	const isCentre = new Set(areas.map((area) => area.name));
	const driveEnds = new Set(data.places.filter((place) => place.ends_drive && place.is_centre).map((place) => place.name));

	const tallOf = (label) => label.lines.length * label.size * 1.12;
	const boxesOf = (label, x, y, angle) => textBoxes(x, y, label.width + 6, tallOf(label) + 2, angle);
	const tryAt = (label, x, y, angle) => {
		const boxes = boxesOf(label, x, y, angle);
		if (!room.isFree(boxes)) return false;
		room.take(boxes);
		labels.push({ ...label, x: x / view.scale, y: y / view.scale, angle });
		const name = label.lines.join(" ");
		spotsByName.set(name, [...(spotsByName.get(name) || []), [x, y]]);
		return true;
	};
	const make = (lines, font, size, ink, extra = {}) => {
		const full = font.replace("SIZE", size + "px");
		return { lines, font: full, size, ink, width: Math.max(...lines.map((line) => textWidth(line, full))), ...extra };
	};
	// The middles of a label on the four sides of a mark: over it, under it, and to its right and left.
	const sidesOf = (label, at, gap) => {
		const [x, y] = [at[0] * view.scale, at[1] * view.scale];
		const up = tallOf(label) / 2 + gap;
		const over = label.width / 2 + gap + 2;
		return [[x, y - up], [x, y + up], [x + over, y], [x - over, y]];
	};
	// Beside a mark, on the first side that is free.
	const putBeside = (label, at, gap, isSideFirst = false) => {
		const spots = sidesOf(label, at, gap);
		if (isSideFirst) spots.reverse();
		return spots.some((spot) => tryAt(label, ...spot, 0));
	};
	const [left, top, right, bottom] = data.box.map((edge) => edge * view.scale);
	// Every place for one of these labels by a mark, the nearest first: over it, under it, and beside it when half
	// the label's width to one side is not too far. None is where the label would run off the edge of the map.
	const spotsBy = (choices, at, gapOf, most) => {
		const [x, y] = [at[0] * view.scale, at[1] * view.scale];
		const spots = choices.flatMap((label) => {
			const gap = gapOf(label);
			const up = tallOf(label) / 2 + gap;
			const over = label.width / 2 + gap + 2;
			const aside = [0, 0.25, -0.25, 0.5, -0.5].filter((share) => Math.abs(share) <= most).map((share) => share * label.width);
			const beside = most < 0.5 ? [] : [[over, 0], [-over, 0]];
			return [...aside.flatMap((by) => [[by, -up], [by, up]]), ...beside].map((off) => {
				const [box] = boxesOf(label, x + off[0], y + off[1], 0);
				return { label, x: x + off[0], y: y + off[1], box, far: Math.hypot(...off) };
			});
		});
		return spots.filter(({ box }) => box[0] > left && box[1] > top && box[2] < right && box[3] < bottom).sort((a, b) => a.far - b.far);
	};
	const tripEnds = [trip.start, trip.end].filter(Boolean);
	const isTripEnd = (at) => tripEnds.some((place) => place.at[0] === at[0] && place.at[1] === at[1]);
	const dotBox = (at, size) => textBoxes(at[0] * view.scale, at[1] * view.scale, size, size, 0)[0];
	// Where the label of a drive's end may stand: on a side of its own dot, over it first. With `isHeld` it is moved
	// along where the map ends, but never onto that dot.
	const endSpots = (place, isHeld) => {
		const label = make(inLines(place.name), "700 SIZE " + LETTERS, 15, "route");
		const [halfWidth, halfHeight] = [label.width / 2 + 4, tallOf(label) / 2 + 2];
		return sidesOf(label, place.at, 12).map(([sideX, sideY]) => {
			const x = isHeld ? Math.min(Math.max(sideX, left + halfWidth), right - halfWidth) : sideX;
			const y = isHeld ? Math.min(Math.max(sideY, top + halfHeight), bottom - halfHeight) : sideY;
			return { label, x, y, box: boxesOf(label, x, y, 0)[0] };
		}).filter(({ box }) => !boxesMeet([box], [dotBox(place.at, END_DOT_ACROSS)]));
	};
	// The ways to lay the labels of both ends. If need be one may hide the other end's dot, and on a map that is too
	// small for that, run off its edge.
	const waysOfEnds = () => {
		const held = tripEnds.map((place) => endSpots(place, true));
		const endDots = tripEnds.map((place) => dotBox(place.at, END_DOT_ACROSS));
		const plain = held.map((spots) => spots.filter(({ box }) => !boxesMeet([box], endDots)));
		return [plain, held, tripEnds.map((place) => endSpots(place, false))].map(clearChoices).find((ways) => ways.length);
	};
	const named = new Set();
	const areaLabel = (area, lines, sizes) => {
		const { weight, ink } = LEVELS[area.level];
		return make(lines, weight + " SIZE " + LETTERS, area.level === "full" ? sizes.full : sizes.other, ink);
	};
	const areaGap = (label) => (layers.places ? dotSize() + 2 : -label.size / 2);
	const putArea = (area) => {
		if (isTripEnd(area.at) || named.has(area.name)) return;
		const label = areaLabel(area, inLines(area.name), layout);
		// A name much wider than its area would seem to belong to the next one.
		if (label.width > area.width * view.scale * 1.5 + 14) return;
		if (putBeside(label, area.at, areaGap(label))) named.add(area.name);
	};
	const placeLabel = (lines, sizes) => make(lines, "400 SIZE " + LETTERS, sizes.other, "ink");
	const isForPlace = (place) => !isTripEnd(place.at) && !spanNames.has(place.name) && !(layers.areas && place.is_centre && isCentre.has(place.name));
	const putPlace = (place) => {
		if (!isForPlace(place) || named.has(place.name)) return;
		if (putBeside(placeLabel(inLines(place.name), layout), place.at, dotSize() + 3)) named.add(place.name);
	};
	// Where a name is on the map already, in pixels. Two parks, or two parts of a street, may have one name.
	const spotsNamed = (name) => spotsByName.get(name) || [];
	const isFarFrom = (spots, x, y, apart = SAME_NAME_APART) => spots.every((spot) => Math.hypot(spot[0] - x, spot[1] - y) >= apart);
	// A bridge or an incline has its name to its side, not on it.
	const putAcross = (name, line, middle, ink = "bridge-edge") => {
		if (!isFarFrom(spotsNamed(name), middle[0] * view.scale, middle[1] * view.scale)) return false;
		const label = make(inLines(name), "600 SIZE " + LETTERS, layout.other, ink);
		const isUpright = Math.abs(line[line.length - 1] - line[1]) > Math.abs(line[line.length - 2] - line[0]);
		return putBeside(label, middle, 9, isUpright);
	};
	const putRoad = (road, size, weight, ink) => {
		if (spanNames.has(road.name)) return;
		const elsewhere = spotsNamed(road.name);
		const apart = isSideStreet(road) && roadNames.has(road.name) ? PARTS_APART : roadsApart;
		const label = make([road.name], weight + " SIZE " + LETTERS, size, ink);
		const length = road.length * view.scale;
		if (label.width * 1.25 > length) return;
		const off = roadWidth(road.kind) / 2 + size * 0.62 + 1;
		const half = label.width / 2 / view.scale;
		const put = [];
		for (const share of [0.5, 0.3, 0.7, 0.15, 0.85, 0.4, 0.6, 0.22, 0.78, 0.08, 0.92]) {
			const middle = road.length * share;
			if (middle < half || middle > road.length - half || put.some((m) => Math.abs(m - middle) * view.scale < SAME_NAME_APART)) continue;
			const [a, b, c] = [middle - half, middle, middle + half].map((m) => pointAt(road, m));
			const chord = Math.hypot(c[0] - a[0], c[1] - a[1]);
			const bend = Math.abs((c[0] - a[0]) * (b[1] - a[1]) - (c[1] - a[1]) * (b[0] - a[0])) / (chord || 1);
			if (chord < half * 1.9 || bend * view.scale > size * 0.5) continue;
			let angle = Math.atan2(c[1] - a[1], c[0] - a[0]);
			if (Math.abs(angle) > Math.PI / 2) angle -= Math.sign(angle) * Math.PI;
			const x = ((a[0] + c[0]) / 2) * view.scale + off * Math.sin(angle);
			const y = ((a[1] + c[1]) / 2) * view.scale - off * Math.cos(angle);
			if (isFarFrom(elsewhere, x, y, apart) && tryAt(label, x, y, angle || 0.001)) put.push(middle);
		}
	};

	// What a name or a sign within `around` has to keep off: a function that says of a box how many side streets, steps and
	// trails are under it, or Infinity for a road, a lake or the outline of a landmark. All is in pixels. The name of a lake,
	// `own`, may lie over its own shore, and a sign keeps off roads only.
	// The side streets, steps and trails count while they are switched off too, so that a switch moves no name.
	const reaches = Object.fromEntries(Object.keys(KINDS).map((kind) => [kind, roadWidth(kind) / 2 / view.scale]));
	const linesBy = (around, own = null, isForSign = false) => {
		const inMetres = around.map((figure) => figure / view.scale);
		// The roads come first, as one of them settles it.
		const [major, minor] = [[], []];
		for (const line of linesInTheWay.near(inMetres)) {
			const { layer, isMinor, ground } = line.of;
			if ((isMinor || layers[layer]) && !(own && ground === own) && !(isForSign && (isMinor || layer === "parks"))) (isMinor ? minor : major).push(line);
		}
		const outlines = layers.parks && !isForSign ? outlinesInTheWay.filter((outline) => !(own && outline.ground === own) && boxesMeet([outline.box], [inMetres])) : [];
		return (box) => {
			const [left, top, right, bottom] = box.map((figure) => figure / view.scale);
			if (outlines.some((outline) => isWithin(outline.line, (left + right) / 2, (top + bottom) / 2))) return Infinity;
			const isUnder = ({ part, box: [x1, y1, x2, y2], of }) => {
				const reach = reaches[of.kind] || 0;
				return x2 + reach > left && x1 - reach < right && y2 + reach > top && y1 - reach < bottom && lineMeetsBox(part, [left - reach, top - reach, right + reach, bottom + reach]);
			};
			return major.some(isUnder) ? Infinity : minor.reduce((sum, line) => sum + isUnder(line), 0);
		};
	};
	// The name of a ground in each way to write it, the usual one first.
	const groundLabels = ({ name, kind }, smaller = 0) => waysToWrite(name).map((lines) => make(lines, "italic 600 SIZE " + LETTERS, Math.max(layout.other - smaller, LEAST_LETTERS), GROUNDS[kind].ink));
	// Whether a ground is wide enough for a name to stand on it, and no more than a little off it.
	const hasWidthFor = (ground, label) => label.width <= ground.width * view.scale * 1.5 + 14;
	// What a corner or the middle of a box comes into.
	const pointsOf = ([left, top, right, bottom]) => [[(left + right) / 2, (top + bottom) / 2], [left, top], [right, top], [left, bottom], [right, bottom]].map((point) => point.map((figure) => figure / view.scale));
	// On the ground it names, wherever that has a place over no road, lake or landmark. The best one is over the fewest side
	// streets, steps and trails, with no corner off that ground or on another that lies within it, and the nearest to its middle.
	// It says whether the name is there.
	const putGround = (ground) => {
		const labels = groundLabels(ground).filter((label) => hasWidthFor(ground, label));
		if (!ground.at || !labels.length) return false;
		const elsewhere = spotsNamed(ground.name);
		const [[x, y], box] = [ground.at, ground.box].map((figures) => figures.map((figure) => figure * view.scale));
		const step = Math.max(GROUND_NET.least, Math.max(box[2] - box[0], box[3] - box[1]) / GROUND_NET.most);
		const spots = [];
		for (let right = Math.ceil((box[0] - x) / step); x + right * step < box[2]; right++) {
			for (let down = Math.ceil((box[1] - y) / step); y + down * step < box[3]; down++) spots.push([x + right * step, y + down * step, Math.hypot(right, down) * step]);
		}
		const linesUnder = linesBy([box[0] - labels[0].width, box[1] - labels[0].width, box[2] + labels[0].width, box[3] + labels[0].width], ground);
		const within = grounds.filter((other) => other !== ground && isWithin(ground.line, other.line[0], other.line[1]));
		let [best, least] = [null, Infinity];
		for (const [spotX, spotY, far] of spots.sort((a, b) => a[2] - b[2])) {
			if (far > least) break;    // nothing farther off is better
			if (!isWithin(ground.line, spotX / view.scale, spotY / view.scale) || !isFarFrom(elsewhere, spotX, spotY)) continue;
			labels.forEach((label, writing) => {
				const boxes = boxesOf(label, spotX, spotY, 0);
				const isOff = ([px, py]) => !isWithin(ground.line, px, py) || within.some((other) => isWithin(other.line, px, py));
				const [isMiddleOff, ...corners] = pointsOf(boxes[0]).map(isOff);
				if (isMiddleOff) return;
				const worse = far + WORSE.writing * writing + ONE_OVER * corners.filter(Boolean).length;
				if (worse >= least || !room.isFree(boxes)) return;
				const all = worse + ONE_OVER * linesUnder(boxes[0]);
				if (all < least) [best, least] = [[label, spotX, spotY], all];
			});
		}
		return Boolean(best) && tryAt(...best, 0);
	};
	const lengthOf = ([x1, y1, x2, y2]) => Math.hypot(x2 - x1, y2 - y1);
	// The lines from the edge of a name to its outlines, the shortest first: to the nearest place on each, or with `isToCorners`
	// to every corner and the middle of every side.
	const waysTo = ([left, top, right, bottom], outlines, isToCorners = false) => {
		const hold = ([x, y]) => [Math.min(Math.max(x, left), right), Math.min(Math.max(y, top), bottom)];
		const cornersAndMiddles = (outline) => Array.from({ length: outline.length - 2 }, (_, i) => [0, 1].map((k) => (outline[2 * (i >> 1) + k] + outline[2 * ((i + 1) >> 1) + k]) / 2));
		const ways = isToCorners ? outlines.flatMap(cornersAndMiddles).map((end) => [...hold(end), ...end]) : outlines.map((outline) => {
			const from = hold(nearestOn(outline, (left + right) / 2, (top + bottom) / 2));
			return [...from, ...nearestOn(outline, ...from)];
		});
		return ways.sort((a, b) => lengthOf(a) - lengthOf(b));
	};
	// The boxes that such a line takes all along, but for its end at the outline.
	const boxesAlong = (line) => {
		const [x1, y1, x2, y2] = line;
		const share = Math.max(1 - 5 / lengthOf(line), 0);
		const count = Math.ceil((lengthOf(line) * share) / 3) || 1;
		return Array.from({ length: count }, (_, i) => ((i + 0.5) / count) * share).map((at) => [x1 + at * (x2 - x1) - 1.5, y1 + at * (y2 - y1) - 1.5, x1 + at * (x2 - x1) + 1.5, y1 + at * (y2 - y1) + 1.5]);
	};
	// The first of these spots by a landmark, in widths of its sign, that has room for it, in metres. It is taken.
	const roomFor = (landmark, wide, spots, isLiked = () => true) => {
		const [x, y] = landmark.at.map((figure) => figure * view.scale);
		const boxAt = ([right, down]) => textBoxes(x + right * wide, y + down * wide, wide + 3, wide + 3, 0);
		const free = spots.filter((spot) => room.isFree(boxAt(spot)));
		const best = free.find((spot) => isLiked(boxAt(spot)[0])) || free[0];
		if (!best) return null;
		room.take(boxAt(best));
		return [x + best[0] * wide, y + best[1] * wide].map((figure) => figure / view.scale);
	};
	const landmarkLabel = (lines, smaller = 0) => make(lines, "600 SIZE " + LETTERS, Math.max(layout.other - smaller, LEAST_LETTERS), "landmark-ink");
	// The sign of a landmark goes on it, or a little off its middle where that is taken or on a road, or nowhere.
	const putMark = (landmark) => {
		if (view.scale < landmark.from) return;
		const wide = markSize(landmark);
		const [[x, y], far] = [landmark.at.map((figure) => figure * view.scale), 3 * wide];
		const off = Math.max(MARK_ASIDE * wide, Math.min(...drawnHalfSizes(landmark)));
		const spots = SIGN_SPOTS.filter((spot) => Math.hypot(...spot) * wide <= off);
		const at = roomFor(landmark, wide, spots, ((linesUnder) => (box) => linesUnder(box) === 0)(linesBy([x - far, y - far, x + far, y + far], null, true)));
		if (at) marks.set(landmark, at);
	};
	// The outlines that a landmark is drawn in, its sign's among them, in pixels. There are none where it does not show.
	const signOf = (landmark) => marks.get(landmark) || signs.get(landmark);
	const outlinesOf = (landmark) => {
		const isDrawn = isTrailhead(landmark) ? layers.trails && isGroundShown(landmark) : layers.parks;
		const outlines = isDrawn ? [cornersOf(landmark, drawnHalfSizes(landmark).map((half) => half / view.scale)).map((figure) => figure * view.scale)] : [];
		if (signOf(landmark)) {
			const [[x, y], half] = [signOf(landmark).map((figure) => figure * view.scale), (isTrailhead(landmark) ? signSize() : markSize(landmark)) / 2 + 1];
			outlines.push([x - half, y - half, x + half, y - half, x + half, y + half, x - half, y + half, x - half, y - half]);
		}
		return outlines;
	};
	const widened = (boxes, reach) => boxes.map(([left, top, right, bottom]) => [left - reach, top - reach, right + reach, bottom + reach]);
	const besideThings = [];    // the boxes of the names that stand beside landmarks, trailheads and grounds
	// The names go beside them, each at the best place where it lies over no road, lake or other landmark. One that has none
	// waits for a closer look, and so does one with nothing there to belong to: neither its sign nor a drawing that is long
	// enough. A trailhead shows by its P alone. The one with the least choice goes first, but for the stadiums, and after
	// them what the map says is named first. These are what people look for: their names may stand farther off as well, in
	// letters a little smaller. A group may be a ground too, which it has for its members. A line leads to its thing from
	// a name that stands far off, or across a road from it.
	const putLandmarkNames = (groups) => {
		const inMetres = (pixels) => pixels.map((figure) => figure / view.scale);
		const isThere = ({ members, long }) => members.some(signOf) || long * view.scale >= NAMED_FROM;
		const shown = groups.filter((group) => view.scale >= group.from && isThere(group)).map((group) => {
			const outlines = group.ground ? [Array.from(group.ground.line, (figure) => figure * view.scale)] : group.members.flatMap(outlinesOf);
			return { ...group, outlines, box: boxOf(outlines.flat()) };
		});
		// What is too small for a name is there to be mistaken all the same.
		const drawn = [...landmarks, ...trailheads].map((landmark) => ({ landmark, outlines: outlinesOf(landmark) })).filter(({ outlines }) => outlines.length).map((thing) => ({ ...thing, box: boxOf(thing.outlines.flat()) }));
		const waiting = shown.map((group) => {
			const { name, box, outlines, ground } = group;
			const isSought = group.isStadium || group.isFirst;
			const gaps = (isSought || ground ? SOUGHT_GAPS : NAME_GAPS).filter((gap) => gap < LEADER_FROM || view.scale >= STREET_NAMES_FROM);
			const most = Math.max(...gaps) + 8;
			const ways = waysToWrite(name);
			const labels = (ground ? [0, 2] : isSought ? [0, 1, 2, 3] : [0]).flatMap((smaller) => (ground ? groundLabels(ground, smaller) : ways.map((lines) => landmarkLabel(lines, smaller))));
			const [wide, tall] = [Math.max(...labels.map((label) => label.width)) + most, Math.max(...labels.map(tallOf)) + most];
			const around = [box[0] - wide, box[1] - tall, box[2] + wide, box[3] + tall];
			const linesUnder = linesBy(around);
			const others = drawn.filter((other) => !group.members.includes(other.landmark) && boxesMeet([other.box], [around]));
			const otherBoxes = [...others, ...shown.filter((other) => other !== group && other.ground?.kind === "basin")].map((other) => other.box);
			// Whether a line ends on another landmark, or so near one that it seems to lead there.
			const isByOther = ([, , x, y]) => others.some((other) => other.outlines.some((outline) => isWithin(outline, x, y) || gapToLine(outline, x, y) < LINE_ENDS_APART));
			const roadsNear = layers.roads ? linesInTheWay.near(inMetres(around)).filter(({ of }) => of.layer === "roads") : [];
			const isAcrossRoad = (line) => ((way) => roadsNear.some(({ part }) => linesCross(part, way)))(inMetres(line));
			// On another ground the name of this one would be taken for that one's.
			const strangers = ground ? grounds.filter((other) => other !== ground && boxesMeet([other.box], [inMetres(around)]) && !isWithin(other.line, ground.line[0], ground.line[1])) : [];
			const spots = [];
			for (const gap of gaps) {
				if (spots.length >= (group.isFirst ? ENOUGH_SPOTS.first : ground ? ENOUGH_SPOTS.ground : ENOUGH_SPOTS.other)) break;
				labels.forEach((label, writing) => {
					for (const { x, y, aside } of spotsRound(box, label.width + 4, tallOf(label) + 2, gap, isSought || ground ? 6 : 3)) {
						const own = boxesOf(label, x, y, 0);
						if (!room.isFree(own)) continue;
						const over = linesUnder(own[0]);
						if (over === Infinity) continue;
						if (strangers.some(({ line }) => pointsOf(own[0]).some((point) => isWithin(line, ...point)))) continue;
						const isNearOther = (reach) => boxesMeet(widened(own, reach), otherBoxes);
						const spot = { label, x, y, own, worse: gap + WORSE.corner * aside + WORSE.street * over + WORSE.other * isNearOther(gap) + WORSE.writing * (writing % ways.length) + WORSE.smaller * (layout.other - label.size) };
						const [nearest] = waysTo(own[0], outlines);
						if (gap >= LEADER_FROM || lengthOf(nearest) >= LEADER_FROM || isAcrossRoad(nearest)) {
							// Where another is twice as near, it would be taken for that one's name.
							if (!isSought && !ground && isNearOther(gap / 2)) continue;
							// Where the nearest place is by another thing, a corner may do.
							const line = isByOther(nearest) ? waysTo(own[0], outlines, true).find((way) => !isByOther(way)) : nearest;
							if (!line || lengthOf(line) > (isSought ? LONGEST_LEADER.sought : LONGEST_LEADER.other)) continue;
							spot.leader = { line, boxes: boxesAlong(line) };
							if (!room.isFree(spot.leader.boxes)) continue;
							spot.isAcross = isAcrossRoad(line);
							spot.worse += lengthOf(line) ** 2 / WORSE.line + WORSE.across * spot.isAcross;
						}
						if (group.isFirst && (spot.isAcross || label.size < layout.other - 2)) spot.worse += WORSE.side;
						spots.push(spot);
					}
				});
			}
			return { ground, isStadium: group.isStadium, isFirst: group.isFirst, name, spots: spots.sort((a, b) => a.worse - b.worse) };
		});
		const isFreeFor = ({ name, ground }) => ({ x, y, own, leader }) => room.isFree(own) && !boxesMeet(widened(own, NAMES_APART), besideThings) && !(leader && !room.isFree(leader.boxes)) && (!ground || isFarFrom(spotsNamed(name), x, y));
		const put = (some) => some.forEach((group) => {
			const spot = group.spots.find(isFreeFor(group));
			if (!spot) return;
			const { label, x, y, own, leader } = spot;
			tryAt(leader ? { ...label, leader: leader.line.map((figure) => figure / view.scale) } : label, x, y, 0);
			if (leader) room.take(leader.boxes);
			besideThings.push(...own);
		});
		waiting.sort((a, b) => Boolean(b.ground) - Boolean(a.ground) || a.spots.length - b.spots.length);
		put(waiting.filter(({ isStadium }) => isStadium));
		// What is named first is laid together in what the stadiums leave, so that none of it takes the only room of another.
		const first = waiting.filter(({ isStadium, isFirst }) => isFirst && !isStadium);
		for (const group of first) group.spots = group.spots.filter(isFreeFor(group));
		const areClear = (a, b) => !boxesMeet(widened(a.own, NAMES_APART), b.own) && !boxesMeet(a.leader?.boxes || [], [...b.own, ...(b.leader?.boxes || [])]) && !boxesMeet(b.leader?.boxes || [], a.own);
		bestTogether(first.map(({ spots }) => spots), areClear, MOST_TRIES * first.length).forEach((spot, i) => { first[i].spots = spot ? [spot] : []; });
		put(first);
		put(waiting.filter(({ isStadium, isFirst }) => !isStadium && !isFirst));
	};
	// The P of a trailhead goes on it, or a little off it where that is taken, or nowhere.
	const putSign = (trailhead) => {
		const at = roomFor(trailhead, signSize(), SIGN_SPOTS);
		if (at) signs.set(trailhead, at);
	};

	// The full neighborhoods and the places that a drive of the list runs to are named before anything else, and
	// laid together, so that each has its name on the whole map: a centre by its area's name, any other place by
	// its own. One named after an area, as a park's entrance is, stands in it and takes what room is left.
	const ends = data.places.filter((place) => place.ends_drive);
	const first = [];
	if (layers.areas) {
		const isFull = (area) => area.level === "full";
		for (const area of [...areas.filter(isFull), ...areas.filter((other) => !isFull(other) && driveEnds.has(other.name))]) {
			if (!isTripEnd(area.at)) first.push({ name: area.name, at: area.at, isFull: isFull(area), gap: areaGap, label: (lines, sizes) => areaLabel(area, lines, sizes) });
		}
	}
	if (layers.places) {
		for (const place of ends) {
			if (!isForPlace(place) || first.some(({ name }) => name === place.name)) continue;
			if (areas.some((area) => place.name.startsWith(area.name + " "))) continue;
			first.push({ name: place.name, at: place.at, gap: () => dotSize() + 3, label: placeLabel });
		}
	}
	const dots = layers.places ? first.map(({ at }) => dotBox(at, 2 * dotSize() + 1)) : [];
	// For each layout, the spots of each of these names that are clear of the dots.
	const spotsPerLayout = LAYOUTS.map((sizes) => first.map(({ name, at, isFull, gap, label }) => {
		const lines = inLines(name);
		const choices = (lines.length > 1 ? [lines, [name]] : [lines]).map((choice) => label(choice, sizes));
		return spotsBy(choices, at, gap, isFull ? sizes.aside : 0.5).filter(({ box }) => !boxesMeet([box], dots));
	}));
	const every = first.map((_, k) => k);
	const layoutNumbers = LAYOUTS.map((_, i) => i);
	const clearOf = (endLabels, spots) => spots.filter(({ box }) => !boxesMeet([box], endLabels.map((end) => end.box)));
	// The first of these ways to lay the drive's end labels, and of these layouts, that has room for all these names.
	const findRoom = (endWays, layoutsToTry, names) => {
		for (const endLabels of endWays) {
			for (const i of layoutsToTry) {
				const spots = names.map((k) => clearOf(endLabels, spotsPerLayout[i][k]));
				const found = fitTogether(spots, MOST_TRIES);
				if (found) return { endLabels, i, names, found };
			}
		}
		return null;
	};
	// How to lay these names and the drive's end labels: { endLabels, i, names, found }, of which `i` is the layout,
	// `names` are those of `first` to lay now, and `found` is a spot for each, or null when there is not room for all.
	// A drive may make the letters one size smaller. Its end labels go where that is enough for every name, over
	// their dots if they can. Failing that the letters may be smaller still, and at last a name that the end labels
	// leave none of its spots waits until the rest are laid.
	const chooseRoom = () => {
		const endWays = waysOfEnds();
		const tooFarOut = { endLabels: endWays[0], i: LAYOUTS.length - 1, names: every, found: null };
		const withoutEnds = findRoom([[]], layoutNumbers, every);
		if (!withoutEnds) return tooFarOut;
		if (!tripEnds.length) return withoutEnds;
		const isNear = (i) => LAYOUTS[i].full >= LAYOUTS[withoutEnds.i].full - 1;
		const smaller = layoutNumbers.slice(withoutEnds.i);
		const hasSpot = (k) => spotsPerLayout.some((perName) => clearOf(endWays[0], perName[k]).length > 0);
		return findRoom(endWays, smaller.filter(isNear), every) || findRoom(endWays, smaller.filter((i) => !isNear(i)), every)
			|| findRoom(endWays.slice(0, 1), layoutNumbers, every.filter(hasSpot)) || tooFarOut;
	};
	const { endLabels, i: layoutNumber, names, found } = chooseRoom();
	layout = LAYOUTS[layoutNumber];
	const tryOne = (spots) => spots.some(({ label, x, y }) => tryAt(label, x, y, 0));
	endLabels.forEach((spot) => tryOne([spot]));
	// Too far out for all of them, each has the first spot that those before it leave.
	names.forEach((k, n) => {
		if (tryOne(found ? [found[n]] : spotsPerLayout[layoutNumber][k])) named.add(first[k].name);
	});
	const isWaiting = (area) => every.some((k) => first[k].name === area.name && !names.includes(k));
	if (layers.places) ends.forEach(putPlace);
	if (layers.rivers) {
		for (const river of data.rivers) {
			const label = make([river.name], "italic 600 SIZE " + WATER_LETTERS, view.scale < 0.09 ? layout.full : 18, "water-ink", { halo: colors.water });
			const put = [];
			for (const [x, y, angle] of river.labels) {
				if (put.some((other) => Math.hypot(other[0] - x, other[1] - y) * view.scale < 220)) continue;
				if (tryAt(label, x * view.scale, y * view.scale, (angle || 0.05) * Math.PI / 180)) put.push([x, y]);
			}
		}
	}
	if (layers.roads) longestFirst(carRoads.filter((road) => road.kind === "parkway")).forEach((road) => putRoad(road, layout.other, 600, "parkway-edge"));
	if (layers.areas) {
		areas.filter((area) => area.level === "full" && isWaiting(area)).forEach(putArea);
		areas.filter((area) => area.level === "recognizable").forEach(putArea);
		areas.filter((area) => area.level === "suburb").forEach(putArea);
	}
	if (layers.roads && view.scale > 0.11) {
		for (const span of longestFirst(carRoads.flatMap(({ spans }) => spans))) putAcross(span.name, span.line, span.middle);
		for (const link of links) putAcross(link.name, link.line, pointAt({ line: link.line, along: [0, 1] }, 0.5));
	}
	if (layers.roads && view.scale > 0.09) {
		const others = longestFirst(roadsByKind.filter((road) => road.kind !== "parkway").reverse());
		others.forEach((road) => putRoad(road, layout.other, 400, "ink"));
	}
	if (layers.places && view.scale > 0.15) data.places.forEach(putPlace);
	// Parks, landmarks and trails are named last of all, so that they take no other name's room. Their names keep off the
	// marks on the map too, and off all that is past its edge.
	const past = 1e6;
	room.take([[-past, -past, left, past], [right, -past, past, past], [-past, -past, past, top], [-past, bottom, past, past]]);
	if (layers.places) room.take(data.places.filter(isMarked).map(({ at }) => dotBox(at, 2 * dotSize() + 1)));
	room.take(tripEnds.map(({ at }) => dotBox(at, END_DOT_ACROSS)));
	const takeFootprints = (some) => room.take(some.flatMap((landmark) => {
		const [length, width] = drawnHalfSizes(landmark).map((half) => 2 * half + 3);
		return textBoxes(landmark.at[0] * view.scale, landmark.at[1] * view.scale, length, width, turnOf(landmark));
	}));
	if (layers.trails) {
		trailheads.forEach(putSign);
		takeFootprints(trailheads.filter(isGroundShown));
	}
	if (layers.parks) {
		standing.forEach(putMark);
		takeFootprints(landmarks);
		// A ground that has no place for its name has it beside it, as a landmark has.
		const unnamed = grounds.filter((ground) => ground.name && !putGround(ground)).map((ground) => ({ ground, name: ground.name, members: [], isStadium: false, isFirst: ground.isFirst,
			from: groundLabels(ground).some((label) => hasWidthFor(ground, label)) ? FULL_LANDMARKS_FROM : STREET_NAMES_FROM, long: Math.max(ground.box[2] - ground.box[0], ground.box[3] - ground.box[1]) }));
		putLandmarkNames([...landmarkGroups, ...unnamed]);
	}
	if (layers.trails) {
		const inOrder = longestFirst(trails);
		inOrder.forEach((trail) => putRoad(trail, layout.other, 600, "trail"));
		// One that winds too much for its name to run along it has the name beside it.
		for (const trail of inOrder.filter(({ name, length }) => !spanNames.has(name) && length * view.scale > LEAST_NAMED_TRAIL)) {
			if (spotsNamed(trail.name).length) continue;
			[0.5, 0.3, 0.7, 0.15, 0.85].some((share) => putAcross(trail.name, trail.line, pointAt(trail, trail.length * share), "trail"));
		}
		if (view.scale > 0.11) {
			for (const span of longestFirst(trails.flatMap(({ spans }) => spans))) putAcross(span.name, span.line, span.middle);
		}
		putLandmarkNames(trailheads.map((trailhead) => ({ name: trailhead.name, members: [trailhead], isStadium: false, isFirst: false, from: FULL_LANDMARKS_FROM, long: 0 })));
	}
	// The names of side streets and steps come after every other, and take the room of none.
	if (view.scale > STREET_NAMES_FROM) longestFirst(namedStreets()).forEach((street) => putRoad(street, layout.other - 1, 400, "quiet"));
	laid = { key, labels, signs, marks };
	return labels;
}

// Where the P of each trailhead is that has room for one, by trailhead.
function signsNow() {
	labelsNow();
	return laid.signs;
}

function drawLabels() {
	ctx.textAlign = "center";
	ctx.textBaseline = "middle";
	ctx.lineJoin = "round";
	for (const label of labelsNow()) {
		if (!isSeen([label.x, label.y, label.x, label.y], (label.width + label.lines.length * label.size * 1.12) / 2 + (label.leader ? LONGEST_LEADER.sought : 6))) continue;
		const [x, y] = toScreen(label.x, label.y);
		if (label.leader) {
			for (const [width, ink] of [[3.5, HALO], [1.2, colors[label.ink]]]) {
				ctx.beginPath();
				ctx.moveTo(...toScreen(label.leader[0], label.leader[1]));
				ctx.lineTo(...toScreen(label.leader[2], label.leader[3]));
				ctx.strokeStyle = ink;
				ctx.lineWidth = width;
				ctx.stroke();
			}
		}
		ctx.save();
		ctx.translate(x, y);
		ctx.rotate(Math.abs(label.angle) < 0.002 ? 0 : label.angle);
		ctx.font = label.font;
		label.lines.forEach((line, i) => {
			const down = (i - (label.lines.length - 1) / 2) * label.size * 1.12;
			ctx.strokeStyle = label.halo || HALO;
			ctx.lineWidth = 3.5;
			ctx.strokeText(line, 0, down);
			ctx.fillStyle = colors[label.ink];
			ctx.fillText(line, 0, down);
		});
		ctx.restore();
	}
}

// --- Over the map ---

// The letters and numbers of the grid, along the edges of the window wherever the map is moved to.
function drawRulers() {
	const { from, step, count } = data.grid;
	const wide = step * view.scale;
	ctx.fillStyle = colors.paper;
	ctx.fillRect(0, 0, size.width, RULER.top);
	ctx.fillRect(0, 0, RULER.left, size.height);
	ctx.strokeStyle = colors["main-edge"];
	ctx.lineWidth = 1;
	ctx.beginPath();
	ctx.moveTo(RULER.left, size.height);
	ctx.lineTo(RULER.left, RULER.top);
	ctx.lineTo(size.width, RULER.top);
	ctx.stroke();
	ctx.fillStyle = colors.ink;
	ctx.font = "600 13px " + LETTERS;
	ctx.textAlign = "center";
	ctx.textBaseline = "middle";
	const every = Math.max(1, Math.ceil(22 / wide));
	const left = toScreen(LEFT, TOP);
	const right = toScreen(RIGHT, BOTTOM);
	for (let i = 0; i < count; i += 1) {
		if (i % every) continue;
		const [x, y] = toScreen(from + i * step, from + i * step);
		const middleX = (Math.max(x, left[0]) + Math.min(x + wide, right[0])) / 2;
		const middleY = (Math.max(y, left[1]) + Math.min(y + wide, right[1])) / 2;
		if (x + wide > left[0] && x < right[0] && middleX > RULER.left + 6) ctx.fillText(columnName(i), middleX, RULER.top / 2 + 1);
		if (y + wide > left[1] && y < right[1] && middleY > RULER.top + 6) ctx.fillText(String(i + 1), RULER.left / 2, middleY);
	}
	ctx.fillStyle = colors.paper;
	ctx.fillRect(0, 0, RULER.left, RULER.top);
}

function drawScaleBar() {
	const bar = scaleBar(150 / view.scale);
	const width = bar.metres * view.scale;
	const x = RULER.left + 12;
	const y = openPart().bottom - 14;
	ctx.font = "600 13px " + LETTERS;
	const words = textWidth(bar.words, ctx.font);
	ctx.fillStyle = colors.paper;
	ctx.fillRect(x - 8, y - 26, Math.max(width, words) + 16, 34);
	ctx.strokeStyle = colors.ink;
	ctx.lineWidth = 2;
	ctx.lineCap = "butt";
	ctx.beginPath();
	ctx.moveTo(x, y - 6);
	ctx.lineTo(x, y);
	ctx.lineTo(x + width, y);
	ctx.lineTo(x + width, y - 6);
	ctx.stroke();
	ctx.fillStyle = colors.ink;
	ctx.textAlign = "left";
	ctx.textBaseline = "middle";
	ctx.fillText(bar.words, x, y - 15);
}

function drawNotes() {
	ctx.font = "600 13px " + LETTERS;
	ctx.textAlign = "center";
	ctx.textBaseline = "middle";
	for (const note of notesNow()) {
		const [x, y] = toScreen(note.x, note.y);
		ctx.beginPath();
		ctx.arc(x, y, 12, 0, 2 * Math.PI);
		ctx.fillStyle = openNote && note.id === openNote.id ? colors.route : colors.ink;
		ctx.strokeStyle = "#ffffff";
		ctx.lineWidth = 2;
		ctx.fill();
		ctx.stroke();
		ctx.fillStyle = "#ffffff";
		ctx.fillText(String(note.number), x, y + 1);
	}
}

// A ring round the place that a "Show" button pointed to.
let shown = null;
function drawShown() {
	if (!shown) return;
	const [x, y] = toScreen(...shown);
	for (const [width, ink] of [[7, "#ffffff"], [3, colors.route]]) {
		ctx.beginPath();
		ctx.arc(x, y, 22, 0, 2 * Math.PI);
		ctx.strokeStyle = ink;
		ctx.lineWidth = width;
		ctx.stroke();
	}
}

function show(x, y) {
	if (isNarrow()) foldPanel(true);
	shown = [x, y];
	centerOn(x, y, Math.max(view.scale, 0.35));
}
