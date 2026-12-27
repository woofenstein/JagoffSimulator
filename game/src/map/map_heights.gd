class_name MapHeights
extends RefCounted
## The ground of the game: a grid of heights in metres above the river, over a box of game positions.
## A node is half as far above the river as the real ground at the place the warp brings there, with
## the map file's height edits made on it. Between nodes the height is worked out from the four around.
## The river is at 0 from bank to bank: so is every corner of any cell the water touches, and with
## them up to a cell of the shore and any island too thin to hold a cell.

const HEIGHT_FACTOR := 0.5
## Water this near a cell touches it. Positions are held to about half a millimetre at 7 km.
const TOUCH_M := 0.01
## A real place is near enough when the warp puts it this many game metres from the node.
const CLOSE_M := 0.05
## The slope of the warp is measured over this many real metres.
const PROBE_M := 2.0
const MOST_STEPS := 30
const MOST_HALVINGS := 8

## Game metres from one node to the next.
var cell: float = 20.0
var cols: int = 0
var rows: int = 0

var _corner := Vector2.ZERO
var _heights := PackedFloat32Array()
var _water := PackedByteArray()    # 1 for each node that is at 0 for the water, as _water_nodes() gives them

# The last node whose real place was found, and how the real place changes with the game's there.
var _last_game := Vector2.ZERO
var _last_real := Vector2.ZERO
var _real_per_east := Vector2.ZERO
var _real_per_south := Vector2.ZERO

## The nodes start at the north-west corner of `extent` and reach its other edges, or up to a cell
## past them. `data` must have loaded without errors, with `ref`, and `warp` be made from both.
static func make(data: MapData, ref: MapReference, warp: MapWarp, extent: Rect2) -> MapHeights:
	var field := MapHeights.new()
	field._corner = extent.position
	field.cols = maxi(ceili(extent.size.x / field.cell), 1) + 1
	field.rows = maxi(ceili(extent.size.y / field.cell), 1) + 1
	field._heights.resize(field.cols * field.rows)
	field._water = field._water_nodes(warp)
	field._raise_land(data, ref, warp, field._water)
	return field

## Metres above the river. Past the edge of the grid it is the height at the edge.
func height_at(game: Vector2) -> float:
	var across := clampf((game.x - _corner.x) / cell, 0.0, cols - 1.0)
	var down := clampf((game.y - _corner.y) / cell, 0.0, rows - 1.0)
	var col := mini(int(across), cols - 2)
	var row := mini(int(down), rows - 2)
	var i := row * cols + col
	return lerpf(
		lerpf(_heights[i], _heights[i + 1], across - col),
		lerpf(_heights[i + cols], _heights[i + cols + 1], across - col),
		down - row)

## Whether the height at a place is not the true one because the water is near: a corner of its cell is at 0
## for the water. Past the edge of the grid it is so when it is for the nearest cell.
func is_by_water(game: Vector2) -> bool:
	var col := clampi(floori((game.x - _corner.x) / cell), 0, cols - 2)
	var row := clampi(floori((game.y - _corner.y) / cell), 0, rows - 2)
	var i := row * cols + col
	return _water[i] == 1 or _water[i + 1] == 1 or _water[i + cols] == 1 or _water[i + cols + 1] == 1

## Every node's height, row by row from the north-west corner: node (row, col) is at
## row * cols + col, and stands at the corner of the extent plus (col, row) * cell.
## It is the field's own array, which height_at reads: do not change it.
func grid() -> PackedFloat32Array:
	return _heights

# --- Land ---

func _raise_land(data: MapData, ref: MapReference, warp: MapWarp, water: PackedByteArray) -> void:
	_start_search(warp)
	for row in rows:
		for k in cols:
			# Every other row runs back west, so that the last node found is always near the next.
			var col := k if row % 2 == 0 else cols - 1 - k
			var i := row * cols + col
			if water[i] == 1:
				continue    # and stays at 0
			var real := _real_behind(_corner + Vector2(col, row) * cell, warp)
			var height := maxf(0.0, HEIGHT_FACTOR * (ref.height_at(real) - data.river_level_real))
			for edit in data.height_edits:
				height = _edited(height, edit, real)
			_heights[i] = maxf(0.0, height)

static func _edited(height: float, edit: Dictionary, real: Vector2) -> float:
	var radius: float = edit["radius_real_m"]
	var from_centre := real.distance_to(edit["centre_real"])
	if from_centre >= 1.5 * radius:
		return height
	match edit["kind"]:
		&"lower":
			return height - edit["by_m"] * (1.0 - smoothstep(0.0, radius, from_centre))
		&"raise":
			return height + edit["by_m"] * (1.0 - smoothstep(0.0, radius, from_centre))
		_:    # flatten: all of it to the radius, then back to the ground as it was
			return lerpf(edit["to_m"], height, smoothstep(radius, 1.5 * radius, from_centre))

# --- The real place behind a node ---

func _start_search(warp: MapWarp) -> void:
	_last_game = warp.to_game(Vector2.ZERO)
	_last_real = Vector2.ZERO
	_real_per_east = Vector2.RIGHT
	_real_per_south = Vector2.DOWN

## The real place that the warp puts at `game`. Where the map is folded there may be several, and
## this is one of them; if none is found, it is the nearest that was tried.
func _real_behind(game: Vector2, warp: MapWarp) -> Vector2:
	var way := game - _last_game
	var real := _search(game, _last_real + _real_per_east * way.x + _real_per_south * way.y, warp)
	_last_game = game
	_last_real = real
	return real

## Newton's method from `at`. A step that brings the place no nearer is halved until it does.
func _search(game: Vector2, at: Vector2, warp: MapWarp) -> Vector2:
	var there := warp.to_game(at)
	var miss := game - there
	for step in MOST_STEPS:
		if miss.length_squared() < CLOSE_M * CLOSE_M:
			break
		var east := (warp.to_game(at + Vector2(PROBE_M, 0.0)) - there) / PROBE_M
		var south := (warp.to_game(at + Vector2(0.0, PROBE_M)) - there) / PROBE_M
		var area := east.cross(south)
		if absf(area) < 0.0001:
			break
		_real_per_east = Vector2(south.y, -east.y) / area
		_real_per_south = Vector2(-south.x, east.x) / area
		var move := _real_per_east * miss.x + _real_per_south * miss.y
		var nearer := false
		for halving in MOST_HALVINGS:
			there = warp.to_game(at + move)
			if (game - there).length_squared() < miss.length_squared():
				nearer = true
				break
			move *= 0.5
		if not nearer:
			break
		at += move
		miss = game - there
	return at

# --- Water ---

## 1 for each node at the corner of a cell the water touches, 0 for the rest.
func _water_nodes(warp: MapWarp) -> PackedByteArray:
	var water := PackedByteArray()
	water.resize(cols * rows)
	for loop in warp.banks_game():
		_fill(water, loop, 1)
	for loop in warp.islands_game():
		_fill(water, loop, 0)
	# A cell no shore runs through is all water or all land, and its corners are right already.
	for loop in warp.banks_game() + warp.islands_game():
		for i in range(1, loop.size()):
			_mark_cells(water, loop[i - 1], loop[i])
	return water

## Sets every node inside a closed loop to `value`.
func _fill(water: PackedByteArray, loop: PackedVector2Array, value: int) -> void:
	var crossings: Array[PackedFloat32Array] = []    # for each row, where the loop crosses it, in cells
	crossings.resize(rows)
	for i in range(1, loop.size()):
		var a := (loop[i - 1] - _corner) / cell
		var b := (loop[i] - _corner) / cell
		for row in range(maxi(ceili(minf(a.y, b.y)), 0), mini(ceili(maxf(a.y, b.y)), rows)):
			crossings[row].append(a.x + (b.x - a.x) * (row - a.y) / (b.y - a.y))
	for row in rows:
		var along := crossings[row]
		along.sort()
		for i in range(0, along.size(), 2):
			for col in range(maxi(ceili(along[i]), 0), mini(floori(along[i + 1]) + 1, cols)):
				water[row * cols + col] = value

## Sets the four corners of every cell that the line from `from` to `to` touches to 1.
func _mark_cells(water: PackedByteArray, from: Vector2, to: Vector2) -> void:
	var spare := TOUCH_M / cell
	var a := (from - _corner) / cell
	var b := (to - _corner) / cell
	if a.y > b.y:
		var c := a
		a = b
		b = c
	for row in range(maxi(floori(a.y - spare), 0), mini(floori(b.y + spare), rows - 2) + 1):
		# The stretch of the line that lies in this row of cells.
		var x1 := a.x
		var x2 := b.x
		if b.y > a.y:
			x1 = lerpf(a.x, b.x, clampf((row - spare - a.y) / (b.y - a.y), 0.0, 1.0))
			x2 = lerpf(a.x, b.x, clampf((row + 1 + spare - a.y) / (b.y - a.y), 0.0, 1.0))
		for col in range(maxi(floori(minf(x1, x2) - spare), 0), mini(floori(maxf(x1, x2) + spare), cols - 2) + 1):
			var i := row * cols + col
			water[i] = 1
			water[i + 1] = 1
			water[i + cols] = 1
			water[i + cols + 1] = 1
