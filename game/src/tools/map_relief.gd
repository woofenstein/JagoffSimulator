class_name MapRelief
extends RefCounted
## The ground as it is drawn: a shaded picture of the heights, and contour lines. Heights come as MapHeights
## gives them, node (row, col) at `row * cols + col`.

## The land's colour at these heights in metres, and between them a mixture.
const TINT_M: Array[float] = [0.0, 25.0, 60.0, 110.0]
const TINTS: Array[Color] = [Color("dde6d3"), Color("ecedda"), Color("ebe2c9"), Color("dccbac")]
## Slopes are shaded as if they were this many times steeper, as the hills are low for their width.
const STEEPER := 1.8
## Light from the north-west and above, as on any printed map.
const LIGHT := Vector3(-0.5, 0.7, -0.5)
## How far the shading darkens and lightens a slope.
const DARKEST := 0.72
const LIGHTEST := 1.08

## The heights with the land beside the water filled in from the land behind it. MapHeights holds the ground at
## 0 up to a cell inland, which would be drawn as a cliff along every bank. The river covers what is filled in
## past the shore.
static func ground_to_draw(heights: PackedFloat32Array, cols: int, rows: int) -> PackedFloat32Array:
	var out := heights.duplicate()
	for turn in 2:    # a node on land is never more than two from one that is not at 0 for the water
		var before := out.duplicate()
		for row in rows:
			for col in cols:
				if before[row * cols + col] != 0.0:
					continue
				var sum := 0.0
				var count := 0
				for r in range(maxi(row - 1, 0), mini(row + 2, rows)):
					for c in range(maxi(col - 1, 0), mini(col + 2, cols)):
						var height := before[r * cols + c]
						if height != 0.0:
							sum += height
							count += 1
				if count > 0:
					out[row * cols + col] = sum / count
	return out

## One pixel for each node.
static func shade(ground: PackedFloat32Array, cols: int, rows: int, cell: float) -> Image:
	var light := LIGHT.normalized()
	var flat := light.y    # how bright level ground is
	var bytes := PackedByteArray()
	bytes.resize(cols * rows * 3)
	for row in rows:
		var up := maxi(row - 1, 0) * cols
		var down := mini(row + 1, rows - 1) * cols
		var steps_down := maxf((down - up) / float(cols), 1.0) * cell
		for col in cols:
			var left := maxi(col - 1, 0)
			var right := mini(col + 1, cols - 1)
			var here := row * cols
			var east := (ground[here + right] - ground[here + left]) / (maxf(right - left, 1.0) * cell) * STEEPER
			var south := (ground[down + col] - ground[up + col]) / steps_down * STEEPER
			var bright := (flat - east * light.x - south * light.z) / sqrt(1.0 + east * east + south * south)
			var tint := _tint(ground[here + col])
			var by := clampf(1.0 + (bright - flat) * 0.9, DARKEST, LIGHTEST) * 255.0
			var at := (here + col) * 3
			bytes[at] = mini(int(tint.r * by), 255)
			bytes[at + 1] = mini(int(tint.g * by), 255)
			bytes[at + 2] = mini(int(tint.b * by), 255)
	return Image.create_from_data(cols, rows, false, Image.FORMAT_RGB8, bytes)

static func _tint(height: float) -> Color:
	for i in range(1, TINT_M.size()):
		if height < TINT_M[i]:
			return TINTS[i - 1].lerp(TINTS[i], maxf(height - TINT_M[i - 1], 0.0) / (TINT_M[i] - TINT_M[i - 1]))
	return TINTS[TINTS.size() - 1]

## The lines of equal height, every `step` metres from `step` up: height -> Array[PackedVector2Array], lowest
## first, with the north-west node at `corner`. A line that does not leave the grid is closed, its first point
## repeated last.
static func contours(ground: PackedFloat32Array, cols: int, rows: int, step: float, corner: Vector2, cell: float = 20.0) -> Dictionary:
	# Each cell links the edges a line goes in and out by, with the high ground on one side of it always. So every
	# edge leads to one other, and the links make chains. An edge is twice the index of its first node, and one
	# more for an edge that runs south.
	var ways_on := {}    # level -> {edge: the next edge}
	for row in rows - 1:
		for col in cols - 1:
			var i := row * cols + col
			var a := ground[i]
			var b := ground[i + 1]
			var c := ground[i + cols + 1]
			var d := ground[i + cols]
			var low := minf(minf(a, b), minf(c, d))
			var high := maxf(maxf(a, b), maxf(c, d))
			if floori(high / step) == floori(low / step):
				continue
			for level in range(maxi(floori(low / step), 1), floori(high / step) + 1):
				if low < level * step:
					_link(ways_on.get_or_add(level, {}), [a, b, c, d], [2 * i, 2 * (i + 1) + 1, 2 * (i + cols), 2 * i + 1], level * step)
	var levels := ways_on.keys()
	levels.sort()
	var out := {}
	for level: int in levels:
		var lines: Array[PackedVector2Array] = []
		for chain in _chains(ways_on[level]):
			var line := PackedVector2Array()
			for edge in chain:
				line.append(corner + _crossing(ground, cols, edge, level * step) * cell)
			lines.append(line)
		out[level * step] = lines
	return out

## Links the edges of one cell. Its corners and its edges are both given clockwise from the north-west, so edge k
## runs from corner k to the next one.
static func _link(ways_on: Dictionary, corners: Array[float], edges: Array[int], height: float) -> void:
	var goes_down: Array[int] = []    # the edges on which the ground falls below the height, going clockwise
	var goes_up: Array[int] = []
	for k in 4:
		var is_high := corners[k] >= height
		if is_high != (corners[(k + 1) % 4] >= height):
			(goes_down if is_high else goes_up).append(k)
	# On a saddle the four take turns. Its middle says whether the low corners are cut off or the high ones.
	var is_middle_high := corners[0] + corners[1] + corners[2] + corners[3] >= 4.0 * height
	for k in goes_down:
		var other := goes_up[0]
		if goes_up.size() == 2:
			other = (k + (1 if is_middle_high else 3)) % 4
		ways_on[edges[k]] = edges[other]

static func _chains(ways_on: Dictionary) -> Array[PackedInt32Array]:
	var is_led_to := {}
	for edge: int in ways_on:
		is_led_to[ways_on[edge]] = true
	var starts := ways_on.keys().filter(func(edge: int) -> bool: return not is_led_to.has(edge))
	starts.append_array(ways_on.keys())    # those left after that are on closed lines
	var out: Array[PackedInt32Array] = []
	for start: int in starts:
		if not ways_on.has(start):
			continue
		var chain := PackedInt32Array([start])
		var edge := start
		while ways_on.has(edge):
			var next: int = ways_on[edge]
			ways_on.erase(edge)
			chain.append(next)
			edge = next
		out.append(chain)
	return out

## Where the height is met on an edge, in cells from the north-west node.
static func _crossing(ground: PackedFloat32Array, cols: int, edge: int, height: float) -> Vector2:
	var i := edge >> 1
	var is_south := edge & 1 == 1
	var from := ground[i]
	var to := ground[i + cols if is_south else i + 1]
	var along := (height - from) / (to - from)
	return Vector2(i % cols, i / cols) + (Vector2(0.0, along) if is_south else Vector2(along, 0.0))
