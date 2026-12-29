class_name MapCover
extends RefCounted
## Which of a park's ground is open, and which is woods. The ground is looked at in squares of CELL_M, and the
## flattest of them are open. A square that is not all inside the park is woods, so trees run along its edge.

const CELL_M := 20.0
## How much of a park's whole ground is open, by its `cover`. The rest of the covers in MapData is `open`, all over.
const OPEN_SHARE: Dictionary = {&"mixed": 0.40, &"woods": 0.08}
## An open patch smaller than this, in square metres, is left as woods.
const LEAST_PATCH_M2 := 1500.0

# The ways an edge may run: east, south, west and north, each a turn to the right from the one before.
const WAYS: Array[Vector2i] = [Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(0, -1)]
# The corner of a square that the edge along its north, east, south and west side starts at.
const CORNERS: Array[Vector2i] = [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1)]

## The open ground of a park as closed rings in metres of the game. `ground` is its entry in the map file and
## `outline` its closed ring. Woods inside an open patch are a ring too, which runs the other way round: as with
## Geometry2D, is_polygon_clockwise() is true of that one and not of the patch's own. Without heights nothing is
## known to be flat, and only a park that is open all over has open ground.
static func make(ground: Dictionary, outline: PackedVector2Array, heights: MapHeights) -> Array[PackedVector2Array]:
	var out: Array[PackedVector2Array] = []
	if ground["cover"] == &"open":
		out.append(outline)
	elif heights != null:
		for patch in _patches(_flattest(outline, heights, OPEN_SHARE[ground["cover"]])):
			if patch.size() * CELL_M * CELL_M >= LEAST_PATCH_M2:
				out.append_array(_rings_round(patch))
	return out

## The flattest squares inside the outline, as many as make up `share` of all its ground: {column and row: true}.
static func _flattest(outline: PackedVector2Array, heights: MapHeights, share: float) -> Dictionary:
	var box := Rect2(outline[0], Vector2.ZERO)
	var twice_area := 0.0
	for i in range(1, outline.size()):
		box = box.expand(outline[i])
		twice_area += (outline[i - 1] - outline[0]).cross(outline[i] - outline[0])
	var squares: Array[Vector2i] = []
	var steepness := {}
	for row in range(floori(box.position.y / CELL_M), ceili(box.end.y / CELL_M)):
		for col in range(floori(box.position.x / CELL_M), ceili(box.end.x / CELL_M)):
			var square := Vector2i(col, row)
			if _is_inside(square, outline):
				squares.append(square)
				steepness[square] = _slope(heights, (Vector2(square) + Vector2(0.5, 0.5)) * CELL_M)
	# Of two as steep, the northern or western one first, so that the same map always gives the same patches.
	squares.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		if steepness[a] != steepness[b]:
			return steepness[a] < steepness[b]
		return a.x < b.x if a.y == b.y else a.y < b.y)
	var out := {}
	for square in squares.slice(0, roundi(share * absf(twice_area) / 2.0 / (CELL_M * CELL_M))):
		out[square] = true
	return out

static func _is_inside(square: Vector2i, outline: PackedVector2Array) -> bool:
	var ring := PackedVector2Array()
	for corner in CORNERS:
		ring.append(Vector2(square + corner) * CELL_M)
	return Geometry2D.clip_polygons(ring, outline).is_empty()

## How steep the ground is across a square, as metres up for each metre along.
static func _slope(heights: MapHeights, middle: Vector2) -> float:
	var half := CELL_M / 2.0
	return Vector2(
		heights.height_at(middle + Vector2(half, 0.0)) - heights.height_at(middle - Vector2(half, 0.0)),
		heights.height_at(middle + Vector2(0.0, half)) - heights.height_at(middle - Vector2(0.0, half))).length() / CELL_M

## The squares in groups that hang together by their sides. Two that touch at a corner alone do not.
static func _patches(squares: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var left := squares.duplicate()
	while not left.is_empty():
		var first: Vector2i = left.keys()[0]
		var patch := {first: true}
		var open: Array[Vector2i] = [first]
		left.erase(first)
		while not open.is_empty():
			var square: Vector2i = open.pop_back()
			for way in WAYS:
				if left.erase(square + way):
					patch[square + way] = true
					open.append(square + way)
		out.append(patch)
	return out

## The edges of a patch, joined into closed rings with a point at each corner.
static func _rings_round(patch: Dictionary) -> Array[PackedVector2Array]:
	# Each edge between a square of the patch and one that is not, as (column and row it starts at, its way). The
	# patch is on its right.
	var edges := {}
	for square: Vector2i in patch:
		for way in WAYS.size():
			if not patch.has(square + WAYS[(way + 3) % 4]):
				var start := square + CORNERS[way]
				edges[Vector3i(start.x, start.y, way)] = true
	var out: Array[PackedVector2Array] = []
	while not edges.is_empty():
		var first: Vector3i = edges.keys()[0]
		var edge := first
		var ring := PackedVector2Array()
		while edges.erase(edge):
			var corner := Vector2i(edge.x, edge.y) + WAYS[edge.z]
			# Right before straight on before left, so that where two squares touch at a corner it keeps to its own.
			for turn: int in [1, 0, 3]:
				var next := Vector3i(corner.x, corner.y, (edge.z + turn) % 4)
				if edges.has(next) or next == first:
					if turn != 0:
						ring.append(Vector2(corner) * CELL_M)
					edge = next
					break
		ring.append(ring[0])
		out.append(ring)
	return out
