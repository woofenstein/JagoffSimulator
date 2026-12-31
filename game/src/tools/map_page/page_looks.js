// How each kind of landmark looks. What stands up has a sign, and what lies flat on the ground is drawn as ground, to its
// outline. MapDrawing writes no page of a kind that has no line in the legend, and tools/mappage/try_page.mjs holds that each
// of those has a look here.

// The signs, as closed rings in a square of 16 by 16 about (0, 0). One ring inside another is a hole in it.
const ringOf = (count, at) => Array.from({ length: count }, (_, i) => at((2 * Math.PI * i) / count, i)).flat();
const oval = (x, y, across, up = across) => ringOf(24, (turn) => [x + across * Math.sin(turn), y - up * Math.cos(turn)]);
const block = (left, top, right, bottom) => [left, top, right, top, right, bottom, left, bottom];
const SIGNS = {
	// A roof with a door and windows.
	building: [[-6.5, 8, -6.5, -4.4, -7.8, -4.4, -7.8, -6.8, 7.8, -6.8, 7.8, -4.4, 6.5, -4.4, 6.5, 8, 1.5, 8, 1.5, 4.2, -1.5, 4.2, -1.5, 8],
		...[-4.6, -1.2, 2.2].map((left) => block(left, -2.4, left + 2.4, 0.4))],
	tower: [[-0.8, -8, 0.8, -8, 0.8, -5.4, 2.6, -5.4, 2.6, -2.4, 4.4, -2.4, 4.4, 8, -4.4, 8, -4.4, -2.4, -2.6, -2.4, -2.6, -5.4, -0.8, -5.4],
		...[0, 3.4].map((top) => block(-2.4, top, 2.4, top + 1.6))],
	church: [[-1, -8, 1, -8, 1, -6.6, 2.8, -6.6, 2.8, -4.8, 1, -4.8, 1, -2.8, 6.8, 2, 6.8, 8, 1.6, 8, 1.6, 4, -1.6, 4, -1.6, 8, -6.8, 8, -6.8, 2,
		-1, -2.8, -1, -4.8, -2.8, -4.8, -2.8, -6.6, -1, -6.6]],
	// The front of a temple.
	hall: [[0, -8, 8, -3.6, 8, -1.8, -8, -1.8, -8, -3.6], ...[-6.8, -1.3, 4.2].map((left) => block(left, -0.8, left + 2.6, 5)), block(-8, 6, 8, 8)],
	// A chimney and a saw-tooth roof.
	works: [[-8, 8, -8, -8, -4.8, -8, -4.8, 1.8, -0.5, -2, -0.5, 1.8, 3.8, -2, 3.8, 1.8, 8, -2, 8, 8]],
	// What spreads out before one who stands there.
	overlook: [oval(0, 5.6, 2.2), ...[-66, -33, 0, 33, 66].map((degrees) => {
		const [sin, cos] = [Math.sin((degrees * Math.PI) / 180), Math.cos((degrees * Math.PI) / 180)];
		return [[4, 0.7], [11.5, 1.5], [11.5, -1.5], [4, -0.7]].flatMap(([far, aside]) => [far * 0.76 * sin + aside * cos, 5.6 - far * cos + aside * sin]);
	})],
	monument: [ringOf(10, (turn, i) => (i % 2 ? [3.6 * Math.sin(turn), 0.6 - 3.6 * Math.cos(turn)] : [8.6 * Math.sin(turn), 0.6 - 8.6 * Math.cos(turn)]))],
	// Someone on a block of stone.
	statue: [oval(0, -5.9, 2.1), [-3, -3.2, 3, -3.2, 1.9, 2.4, -1.9, 2.4], block(-5, 3.6, 5, 8)],
	// A shopping bag.
	mall: [[-6.6, -2.6, -4.2, -2.6, -3.7, -5.6, -2, -7.6, 0, -8, 2, -7.6, 3.7, -5.6, 4.2, -2.6, 6.6, -2.6, 7.6, 8, -7.6, 8],
		[-2.3, -2.6, -1.9, -4.8, -0.9, -5.9, 0.9, -5.9, 1.9, -4.8, 2.3, -2.6]],
	// Its stands, round the field.
	stadium: [oval(0, 0, 8, 6), oval(0, 0, 4.8, 2.9)],
};

// What lies flat, as the pieces it is drawn in, one over the other. Each has its `rings`, or its `lines` with how wide they are
// in metres and at the `least` in pixels. The places are metres from the middle, along it and across, and `a` and `b` are half
// its length and half its width. What is `fine` shows from where it can be told apart.
const rectangle = (left, top, right, bottom) => [left, top, right, top, right, bottom, left, bottom, left, top];
const wholeOf = (a, b) => rectangle(-a, -b, a, b);
// Lines across it, so many metres apart at the least and evenly from end to end.
const evenly = (length, apart, line) => Array.from({ length: Math.max(Math.floor(length / apart) - 1, 0) }, (_, i) => line(-length / 2 + ((i + 1) * length) / Math.floor(length / apart)));
// A straight at each side and half a circle at each end, `inside` its edge by so much.
function trackLine(a, b, inside) {
	const end = Math.max(a - b, 0);
	const round = Array.from({ length: 25 }, (_, i) => (Math.PI * i) / 24).map((turn) => [end + (b - inside) * Math.sin(turn), -(b - inside) * Math.cos(turn)]);
	return [...round, ...round.map(([x, y]) => [-x, -y]), round[0]].flat();
}
const GROUND_LOOKS = {
	// The lines of a doubles court, whose own edge is the outline.
	court: (a, b) => {
		const [long, wide] = [a / 11.89, b / 5.49];
		const line = (...at) => at.map((figure, i) => figure * (i % 2 ? wide : long));
		return [{ rings: [wholeOf(a, b)], ink: "court" }, { lines: [wholeOf(a, b)], ink: "court-line", metres: 0.3, least: 1 },
			{ lines: [line(-11.89, -4.1, 11.89, -4.1), line(-11.89, 4.1, 11.89, 4.1), line(-6.4, -4.1, -6.4, 4.1), line(6.4, -4.1, 6.4, 4.1), line(-6.4, 0, 6.4, 0)],
				ink: "court-line", metres: 0.2, least: 0.7, isFine: true },
			{ lines: [line(0, -5.49, 0, 5.49)], ink: "court-net", metres: 0.3, least: 1.2, isFine: true }];
	},
	// The same kind of landmark, on sand.
	sand_court: (a, b) => [{ rings: [wholeOf(a, b)], ink: "sand" }, { lines: [wholeOf(a, b)], ink: "sand-edge", metres: 0.2, least: 1 },
		{ lines: [wholeOf(a * 0.84, b * 0.72)], ink: "court-line", metres: 0.15, least: 1, isFine: true },
		{ lines: [[0, -b * 0.95, 0, b * 0.95]], ink: "court-net", metres: 0.2, least: 1.2, isFine: true }],
	// Water in a white edge, with lanes where it is long enough to swim in.
	pool: (a, b) => [{ rings: [wholeOf(a, b)], ink: "pool" },
		{ lines: a > 8 ? evenly(2 * b, 2.4, (across) => [-a, across, a, across]) : [], ink: "pool-lane", metres: 0.15, least: 0.7, isFine: true },
		{ lines: [wholeOf(a, b)], ink: "pool-edge", metres: 0.8, least: 2.6 }, { lines: [wholeOf(a, b)], ink: "court-line", metres: 0.6, least: 1.4 }],
	// A pen of worn grass in a fence with posts.
	dog_park: (a, b) => {
		const [columns, rows] = [Math.max(Math.round((2 * a) / 3), 1), Math.max(Math.round((2 * b) / 3), 1)];
		const posts = [...Array.from({ length: columns + 1 }, (_, i) => -a + (2 * a * i) / columns).flatMap((x) => [[x, -b], [x, b]]),
			...Array.from({ length: rows - 1 }, (_, i) => -b + (2 * b * (i + 1)) / rows).flatMap((y) => [[-a, y], [a, y]])];
		return [{ rings: [wholeOf(a, b)], ink: "pen" }, { lines: [wholeOf(a, b)], ink: "fence", metres: 0.25, least: 1.2 },
			{ rings: posts.map(([x, y]) => rectangle(x - 0.4, y - 0.4, x + 0.4, y + 0.4)), ink: "fence", isFine: true }];
	},
	// The oval to ride on, round its grass.
	track: (a, b) => {
		const wide = Math.min(b * 0.5, 6);
		return [{ rings: [trackLine(a, b, 0)], ink: "track" }, { rings: [trackLine(a, b, wide)], ink: "track-grass" },
			{ lines: [trackLine(a, b, 0), trackLine(a, b, wide)], ink: "track-edge", metres: 0.2, least: 0.9 },
			{ lines: [trackLine(a, b, wide / 2)], ink: "court-line", metres: 0.25, least: 0.9, dash: [2.5, 2.5], isFine: true }];
	},
	playground: (a, b) => {
		const far = Math.min(a, b);
		return [{ rings: [wholeOf(a, b)], ink: "play" }, { lines: [wholeOf(a, b)], ink: "play-edge", metres: 0.2, least: 1 },
			{ rings: [oval(-a * 0.5, -b * 0.2, far * 0.4), rectangle(a * 0.12, -b * 0.65, a * 0.75, -b * 0.3), rectangle(a * 0.3, b * 0.1, a * 0.55, b * 0.7)], ink: "play-edge", isFine: true },
			{ rings: [oval(-a * 0.5, -b * 0.2, far * 0.22)], ink: "play", isFine: true }];
	},
	// Four beds round a round one, and the walks between them.
	garden: (a, b) => {
		const [walk, middle] = [Math.min(a, b) * 0.12, Math.min(a, b) * 0.32];
		const beds = [[-1, -1], [1, -1], [1, 1], [-1, 1]].map(([x, y]) => rectangle(x * walk, y * walk, x * (a - walk), y * (b - walk)));
		return [{ rings: [wholeOf(a, b)], ink: "walk" }, { rings: beds, ink: "bed" }, { rings: [oval(0, 0, middle + walk)], ink: "walk", isFine: true },
			{ rings: [oval(0, 0, middle)], ink: "flowers", isFine: true }, { lines: [wholeOf(a, b)], ink: "bed-edge", metres: 0.2, least: 1 }];
	},
	// Asphalt, with the places to park in marked off along both sides.
	car_park: (a, b) => [{ rings: [wholeOf(a, b)], ink: "asphalt" },
		{ lines: evenly(2 * a, 2.6, (along) => [along, -b, along, -b * 0.3]).concat(evenly(2 * a, 2.6, (along) => [along, b * 0.3, along, b])), ink: "court-line", metres: 0.2, least: 0.8, isFine: true },
		{ lines: [wholeOf(a, b)], ink: "asphalt-edge", metres: 0.2, least: 1 }],
};
const FINE_FROM = 9;    // pixels across the narrower way of a thing, for what is fine in it

// For the legend, in a drawing of 44 by 18: half the length and half the width, in metres, that a thing is shown with there.
const LEGEND_SIZES = { court: [11.9, 5.5], sand_court: [8, 4], pool: [12.5, 6], dog_park: [9, 6], track: [38, 12], playground: [10, 7], garden: [10, 7], car_park: [12, 6] };
// The same look as the paths of such a drawing, each as its attributes.
function lookAsPaths(kind) {
	const pathOf = (lines, end) => lines.map((line) => "M" + line.map((figure) => figure.toFixed(2)).join(" ") + end).join("");
	if (kind in SIGNS) return [{ d: pathOf(SIGNS[kind], "Z"), transform: "translate(22 9)", style: "fill: var(--landmark-ink); fill-rule: evenodd" }];
	const [a, b] = LEGEND_SIZES[kind];
	const scale = Math.min(20.5 / a, 8 / b);
	return GROUND_LOOKS[kind](a, b).map(({ rings, lines, ink, metres, least, dash }) => ({ d: pathOf(rings || lines, rings ? "Z" : ""), transform: `translate(22 9) scale(${scale.toFixed(3)})`,
		style: rings ? `fill: var(--${ink}); fill-rule: evenodd` : `stroke: var(--${ink}); stroke-width: ${Math.max(metres, least / scale).toFixed(2)}; stroke-dasharray: ${dash ? dash.join(" ") : "none"}` }));
}
