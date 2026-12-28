class_name MapWarp
extends RefCounted
## Real metres from the origin to game metres from it (x east, y south), in three steps:
## 1. Bands. The bearing is kept and the distance shrunk, least in the centre, by the city's
##    factor out to the city's edge, and past it by the factor of that direction.
## 2. The river floor (MapRiverFloor). Where the water is then narrower than the floor, its two
##    banks are moved apart, and the land beside each goes with it by an amount that fades out.
## 3. Hand moves. An anchor with a move lands that far from where steps 1 and 2 put it.

## The least width of a river channel in the game, inside the city. Kept by MapRiverFloor.
const RIVER_FLOOR_M := MapRiverFloor.RIVER_FLOOR_M
## The land beside a bank is moved by an amount that is nothing this far from it. Kept by MapRiverFloor.
const FADE_M := MapRiverFloor.FADE_M
## A moved anchor pulls the ground no farther than this (the brief's number). Lower, and the ground beside a moved anchor is torn; higher, and one move drags more of the map with it.
const MOVE_REACH_M := 600.0

var _centre_radius := 0.0
var _centre_factor := 1.0
var _city_factor := 1.0
var _least_factor := 1.0
var _sector_bearing := PackedFloat64Array()
var _sector_edge := PackedFloat64Array()
var _sector_outer := PackedFloat64Array()

var _river: MapRiverFloor
var _banks_real: Array[PackedVector2Array] = []
var _islands_real: Array[PackedVector2Array] = []
var _extent := Rect2()
var _has_extent := false

var _anchor_at := PackedVector2Array()
var _anchor_move := PackedVector2Array()
var _moved := PackedInt32Array()

var _banks_game: Array[PackedVector2Array] = []
var _islands_game: Array[PackedVector2Array] = []
var _outlines_done := false
var _channel_widths: Array[Dictionary] = []
var _widths_done := false

## `data` must have loaded without errors, which also projects `ref` about its origin.
## An anchor's move is made last, after the river floor. So a move can narrow a river within
## MOVE_REACH_M of its anchor to less than the floor, and can shift the Point (the origin) unless an
## anchor without a move stands there: the map file must hold one. channel_widths() measures after
## the moves, so a check on it sees a river that a move has narrowed.
static func make(data: MapData, ref: MapReference) -> MapWarp:
	var warp := MapWarp.new()
	warp._take_bands(data.condense)
	warp._banks_real = ref.banks_real()
	warp._islands_real = ref.islands_real()
	for loop: PackedVector2Array in warp._banks_real + warp._islands_real:
		for p in loop:
			warp._stretch_extent(p)
	warp._river = MapRiverFloor.make(warp._banks_real, warp._bands)
	for id: StringName in data.anchors:
		var real := data.real_of(id)
		var move: Dictionary = data.anchors[id]["move"]
		warp._stretch_extent(real)
		warp._anchor_at.append(warp._floor(warp._bands(real)))
		warp._anchor_move.append(Vector2.ZERO if move.is_empty() else Vector2(move["dx"], move["dz"]))
		if not move.is_empty():
			warp._moved.append(warp._anchor_at.size() - 1)
	return warp

## Game metres from the origin for a place `d_real` metres from it on a compass bearing.
## Along any bearing it is continuous and strictly increasing.
func radial(d_real: float, bearing_deg: float) -> float:
	if d_real <= _centre_radius:
		return _centre_factor * d_real
	# This runs for every point of the map, so with a single sector nothing is called.
	var is_one := _sector_bearing.size() == 1
	var edge := maxf(_sector_edge[0] if is_one else _by_bearing(_sector_edge, bearing_deg), _centre_radius)
	if d_real <= edge:
		return _centre_factor * _centre_radius + _city_factor * (d_real - _centre_radius)
	var outer := _sector_outer[0] if is_one else _by_bearing(_sector_outer, bearing_deg)
	return _centre_factor * _centre_radius + _city_factor * (edge - _centre_radius) + outer * (d_real - edge)

## Real metres from the origin to the edge of the city on a compass bearing. The river floor holds up to there.
func city_radius(bearing_deg: float) -> float:
	return maxf(_by_bearing(_sector_edge, bearing_deg), _centre_radius)

## A figure of the sectors on a bearing: between two of them it goes evenly from the one's to the other's.
func _by_bearing(of_sectors: PackedFloat64Array, bearing_deg: float) -> float:
	var count := _sector_bearing.size()
	if count == 1:
		return of_sectors[0]
	var bearing := fposmod(bearing_deg, 360.0)
	var next := 0
	while next < count and _sector_bearing[next] <= bearing:
		next += 1
	var last := (next + count - 1) % count
	next %= count
	var along := fposmod(bearing - _sector_bearing[last], 360.0) / fposmod(_sector_bearing[next] - _sector_bearing[last], 360.0)
	return lerpf(of_sectors[last], of_sectors[next], along)

## Where a real place is in the game.
func to_game(real: Vector2) -> Vector2:
	return _hand(_floor(_bands(real)))

## A line or closed outline in the game. It is first given points no more than `max_step_real`
## apart, because a straight real stretch is not straight where the warp bends.
func line_to_game(real_line: PackedVector2Array, max_step_real: float = 25.0) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in real_line.size():
		if i > 0:
			var from := real_line[i - 1]
			var pieces := ceili(from.distance_to(real_line[i]) / max_step_real)
			for j in range(1, pieces):
				out.append(to_game(from.lerp(real_line[i], float(j) / pieces)))
		out.append(to_game(real_line[i]))
	return out

## The shore of all the water in the game: closed loops, worked out once and kept.
func banks_game() -> Array[PackedVector2Array]:
	_warp_outlines()
	return _banks_game

## The shores of the islands in the game, likewise.
func islands_game() -> Array[PackedVector2Array]:
	_warp_outlines()
	return _islands_game

## Every cross-section of a river channel that was measured, worked out once and kept: one for
## each sample of a bank from which the line to the nearest place on the bank across the water
## is square to both banks. A width is the length of that line; islands are ignored. `at_real`
## is half way across and `at_game` where that is in the game; `width_real` is measured on the
## real shore, `width_step1` after the bands alone, `width_game` after all three steps. Water
## wider than MapRiverFloor.WIDEST_M after the bands, and shore that is not the bank of a channel
## (an inlet, the end of the table), have no entry. Nor has the water straight off the origin.
## Inside the city radius every `width_game` is RIVER_FLOOR_M or more at the settings swept in
## test_map_warp.gd, unless a hand move narrows it; beyond it some are not. Between the samples, and
## off the origin, a channel in the city may be a little narrower, but never under 148 m (see
## MapRiverFloor, which also says why the map uses a centre factor of 0.5 or more).
func channel_widths() -> Array[Dictionary]:
	if not _widths_done:
		_widths_done = true
		_channel_widths = _river.channel_widths(to_game)
	return _channel_widths

## Real places where the warp turns the map over, found on a grid of `sample_step_real` over the
## shores, the islands and the anchors and a margin round them. Empty when the map is sound. It
## looks at the corners of each square of the grid only: it can report a square that is bent out of
## shape but not turned over, and it misses folds smaller than its step.
func folds(sample_step_real: float) -> Array[Vector2]:
	var found: Array[Vector2] = []
	if not _has_extent:
		return found
	var box := _extent.grow(MOVE_REACH_M / _least_factor)
	var across := ceili(box.size.x / sample_step_real) + 1
	var down := ceili(box.size.y / sample_step_real) + 1
	var above := PackedVector2Array()
	for row in down:
		var here := PackedVector2Array()
		here.resize(across)
		for col in across:
			here[col] = to_game(box.position + Vector2(col, row) * sample_step_real)
		for col in (across - 1 if row > 0 else 0):
			var a := above[col]
			var b := above[col + 1]
			var c := here[col + 1]
			var d := here[col]
			# Each corner of the square must still turn the way it did.
			if _turn(a, b, c) <= 0.0 or _turn(b, c, d) <= 0.0 or _turn(c, d, a) <= 0.0 or _turn(d, a, b) <= 0.0:
				found.append(box.position + Vector2(col + 0.5, row - 0.5) * sample_step_real)
		above = here
	return found

static func _turn(a: Vector2, b: Vector2, c: Vector2) -> float:
	return (b.x - a.x) * (c.y - a.y) - (b.y - a.y) * (c.x - a.x)

func _stretch_extent(p: Vector2) -> void:
	_extent = _extent.expand(p) if _has_extent else Rect2(p, Vector2.ZERO)
	_has_extent = true

func _warp_outlines() -> void:
	if _outlines_done:
		return
	_outlines_done = true
	for loop in _banks_real:
		_banks_game.append(line_to_game(loop))
	for loop in _islands_real:
		_islands_game.append(line_to_game(loop))

# --- Step 1: bands ---

func _take_bands(condense: Dictionary) -> void:
	_centre_radius = condense["centre_radius_real_m"]
	_centre_factor = condense["centre_factor"]
	_city_factor = condense["city_factor"]
	_least_factor = minf(_centre_factor, _city_factor)
	var sectors: Array = condense["sectors"].duplicate()
	sectors.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["bearing_deg"] < b["bearing_deg"])
	for sector: Dictionary in sectors:
		_sector_bearing.append(sector["bearing_deg"])
		_sector_edge.append(sector["city_radius_real_m"])
		_sector_outer.append(sector["outer_factor"])
		_least_factor = minf(_least_factor, sector["outer_factor"])

func _bands(real: Vector2) -> Vector2:
	var d := real.length()
	if d < 0.000001:
		return Vector2.ZERO
	return real * (radial(d, MapGeo.bearing_deg(real)) / d)

# --- Step 2: the river floor ---

func _floor(at: Vector2) -> Vector2:
	return at + _river.push_at(at)

# --- Step 3: hand moves ---

## Inverse-distance weighting over all the anchors. A moved anchor's weight is as great as any
## other's at any distance, but its move counts for less the farther off it is, and for nothing
## past MOVE_REACH_M.
func _hand(at: Vector2) -> Vector2:
	var near := false
	for k in _moved:
		if at.distance_squared_to(_anchor_at[k]) < MOVE_REACH_M * MOVE_REACH_M:
			near = true
			break
	if not near:
		return at
	var sum := Vector2.ZERO
	var total := 0.0
	for k in _anchor_at.size():
		var d2 := at.distance_squared_to(_anchor_at[k])
		if d2 < 0.00000001:
			return at + _anchor_move[k]
		total += 1.0 / d2
		sum += _anchor_move[k] * ((1.0 - smoothstep(0.0, MOVE_REACH_M, sqrt(d2))) / d2)
	return at + sum / total
