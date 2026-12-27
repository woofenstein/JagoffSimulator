class_name MapWarp
extends RefCounted
## Real metres from the origin to game metres from it (x east, y south), in three steps:
## 1. Bands. The bearing is kept and the distance shrunk, least in the centre, by the city's
##    factor out to the city's edge, and past it by the factor of that direction.
## 2. The river floor. Where the water is then narrower than the floor, its two banks are moved
##    apart, and the land beside each goes with it by an amount that fades out.
## 3. Hand moves. An anchor with a move lands that far from where steps 1 and 2 put it.

const RIVER_FLOOR_M := 150.0
## What a narrow channel is widened to: a little over the floor, so that rounding never leaves it under.
const FLOOR_AIM_M := RIVER_FLOOR_M + 0.5
## The land beside a bank goes with it by an amount that is nothing this far from the bank.
const FADE_M := 400.0
## A moved anchor pulls the ground no farther than this.
const MOVE_REACH_M := 600.0

## The shore is sampled at least this often, in game metres after the bands.
const SAMPLE_M := 10.0
## Water wider than this after the bands is open water: its shore is not looked at.
const WIDEST_M := 300.0
## Two places on the shore face each other across a channel only if this much shore, in real
## metres, lies between them. Less, and the water between them is an inlet, a creek mouth, the
## inside of a corner or the end of the table.
const SHORE_BETWEEN_M := 1000.0
## What is in front of a sample is the nearest shore within 45 degrees of the way it faces (the
## cosine). That shore is a far bank only if it faces back to within 60 degrees.
const FRONT := 0.7
const FACING := 0.5
## A bank is pushed no farther than this share of the land behind it, so thin land is never crushed.
const LAND_SHARE := 0.1
const LAND_REACH_M := 500.0
## Which way a bank faces is taken from the shore within this far of it either way, so that a
## jog or a slip in a bank faces the river as the bank does, and a bend does not pinch the land inside it.
const SMOOTH_M := 80.0
## The pushes of two banks next to each other along the shore differ sideways by no more than
## SLOPE times the distance between them, and bring them no nearer each other than CLOSE times
## it, so that the ground between is sheared and squeezed but never folded. Halfway between two
## banks the push changes four times as fast as it does on average, which is why CLOSE is under
## a quarter.
const SLOPE := 0.5
const CLOSE := 0.2
## The pushes are measured through the warp and corrected until none changes by more than
## SETTLED_M, or this many times.
const ROUNDS := 24
const SETTLED_M := 0.02
## A sample is a cross-section of its channel where the nearest place on the far bank has its own
## nearest place within this far of the sample: the line across is then square to both banks.
const SQUARE_M := 20.0

enum { RIDES, HOLDS, PUSHED }    # what a shore sample does: goes with its neighbours, stays, or is moved back

const SEARCH_CELL_M := 100.0
## The push at a point is the average of the bank samples near it, weighted by nearness, out to
## this many times the distance to the nearest. Far from the bank the samples are taken in
## groups, so that the cost does not grow with the distance.
const SUPPORT := 1.5
## A bank does not move what lies beyond the bank across from it: past the middle of its channel
## it counts for less, and beyond the far bank only this much, as a weight that moves nothing.
const BEYOND := 0.05
const LEVEL_GROUP: Array[int] = [1, 4, 16]
const LEVEL_CELL_M: Array[float] = [64.0, 128.0, 400.0]
const LEVEL_PAD_M: Array[float] = [16.0, 60.0, 240.0]
const LEVEL_UP_FROM_M: Array[float] = [60.0, 220.0]
const LEVEL_UP_TO_M: Array[float] = [100.0, 300.0]
## A grid of rough distances to the bank picks the level and skips points far from any bank.
const GRID_M := 50.0
const GRID_EXACT_M := 110.0
const GRID_SLACK_M := 40.0
const GRID_FAR_M := 480.0

var _centre_radius := 0.0
var _centre_factor := 1.0
var _city_factor := 1.0
var _least_factor := 1.0
var _sector_bearing := PackedFloat64Array()
var _sector_edge := PackedFloat64Array()
var _sector_outer := PackedFloat64Array()

var _banks_real: Array[PackedVector2Array] = []
var _islands_real: Array[PackedVector2Array] = []
var _extent := Rect2()
var _has_extent := false

# The shore, sample by sample. `at` is the place after the bands.
var _s_real := PackedVector2Array()
var _s_at := PackedVector2Array()
var _s_next := PackedInt32Array()
var _s_prev := PackedInt32Array()
var _s_loop := PackedInt32Array()
var _s_shore := PackedFloat32Array()    # real metres of shore from the loop's start
var _s_span := PackedFloat32Array()     # game metres of bank the sample stands for
var _s_across := PackedVector2Array()   # into the water square to the shore at the sample, as long as its span
var _s_normal := PackedVector2Array()   # the way the shore about it faces: into the water
var _s_out := PackedVector2Array()      # the way it is pushed: into the land, as the banks about it face
var _s_kind := PackedByteArray()
var _s_width := PackedFloat32Array()    # of the water in front of it, after the bands
var _s_partner := PackedInt32Array()    # the first sample of the nearest stretch of the bank across the water, or -1
var _s_cap := PackedFloat32Array()
var _s_push := PackedFloat32Array()
var _s_base := PackedFloat32Array()     # the push it began with: half of what its own channel lacked, or what it was allowed of that
var _s_free := PackedByteArray()        # 1 where the push could be greater: neither the land behind nor a neighbour limits it
var _s_after := PackedInt32Array()      # the next sample along the shore that does not ride
var _loop_shore := PackedFloat32Array()
var _loop_turn := PackedFloat32Array()  # 1 where the water is on the right of the way the loop runs, else -1

var _lv_source := PackedInt32Array()    # the sample behind each entry of the finest level; -1 is the origin
var _lv_member: Array[PackedInt32Array] = []
var _lv_at: Array[PackedVector2Array] = []
var _lv_weight: Array[PackedFloat32Array] = []
var _lv_facing: Array[PackedVector2Array] = []
var _lv_width: Array[PackedFloat32Array] = []
var _lv_push: Array[PackedVector2Array] = []
var _lv_cells: Array[Dictionary] = []
var _near_d2 := PackedFloat32Array()
var _near_j := PackedInt32Array()
var _grid := PackedFloat32Array()
var _grid_from := Vector2.ZERO
var _grid_wide := 0
var _grid_high := 0

var _anchor_at := PackedVector2Array()
var _anchor_move := PackedVector2Array()
var _moved := PackedInt32Array()

var _banks_game: Array[PackedVector2Array] = []
var _islands_game: Array[PackedVector2Array] = []
var _outlines_done := false
var _channel_widths: Array[Dictionary] = []
var _widths_done := false

## `data` must have loaded without errors, which also projects `ref` about its origin.
static func make(data: MapData, ref: MapReference) -> MapWarp:
	var warp := MapWarp.new()
	warp._take_bands(data.condense)
	warp._banks_real = ref.banks_real()
	warp._islands_real = ref.islands_real()
	for loop: PackedVector2Array in warp._banks_real + warp._islands_real:
		for p in loop:
			warp._stretch_extent(p)
	warp._build_river()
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
	var edge := _sector_edge[0]
	var outer := _sector_outer[0]
	var count := _sector_bearing.size()
	if count > 1:
		var bearing := fposmod(bearing_deg, 360.0)
		var next := 0
		while next < count and _sector_bearing[next] <= bearing:
			next += 1
		var last := (next + count - 1) % count
		next %= count
		var along := fposmod(bearing - _sector_bearing[last], 360.0) / fposmod(_sector_bearing[next] - _sector_bearing[last], 360.0)
		edge = lerpf(_sector_edge[last], _sector_edge[next], along)
		outer = lerpf(_sector_outer[last], _sector_outer[next], along)
	edge = maxf(edge, _centre_radius)
	if d_real <= _centre_radius:
		return _centre_factor * d_real
	if d_real <= edge:
		return _centre_factor * _centre_radius + _city_factor * (d_real - _centre_radius)
	return _centre_factor * _centre_radius + _city_factor * (edge - _centre_radius) + outer * (d_real - edge)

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
## wider than WIDEST_M after the bands, and shore that is not the bank of a channel (an inlet,
## the end of the table), have no entry.
func channel_widths() -> Array[Dictionary]:
	if _widths_done:
		return _channel_widths
	_widths_done = true
	var game := PackedVector2Array()
	for real in _s_real:
		game.append(to_game(real))
	for i in _s_real.size():
		if _s_partner[i] < 0 or not _is_square(i):
			continue
		var across := _gap_across(i, _s_real)
		var first := int(across.y)
		var middle := (_s_real[i] + _s_real[first].lerp(_s_real[_s_next[first]], across.z)) / 2.0
		_channel_widths.append({"at_real": middle, "at_game": to_game(middle), "width_real": across.x,
			"width_step1": _gap_across(i, _s_at).x, "width_game": _gap_across(i, game).x})
	return _channel_widths

## Real places where the warp turns the map over, found on a grid of `sample_step_real` over the
## shores, the islands and the anchors and a margin round them. Empty when the map is sound.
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

# --- Step 2: the river floor ---
# All of it works on places as the bands leave them. The shore is sampled every SAMPLE_M. A
# sample is a bank if the nearest shore in front of it is a far bank: one that faces back at it
# with a long way round by the shore between the two. The distance to that bank is the channel's
# width there. Where it is under the floor the bank is moved back into its land by half the
# shortfall, and the bank across likewise, so the two are pushed apart about the middle. Shore
# that is not a bank (the sides and the end of an inlet, the line where the table ends) is not
# moved for its own sake: it goes with the banks near it.
# A bank is held back where the land behind it is thin, where it touches the origin, and where
# the banks beside it along the shore cannot keep up with it. So the pushes are measured through
# the warp and corrected, and a bank takes more where the one across cannot move.
# Every other place is moved by the banks near it on its own side of the water, by less the
# farther it is from them.

func _floor(at: Vector2) -> Vector2:
	if _grid.is_empty():
		return at
	return at + _push_at(at)

func _build_river() -> void:
	_sample_shore()
	var count := _s_at.size()
	if count == 0:
		return
	var cells := _bucket(_s_at, SEARCH_CELL_M)
	_s_width.resize(count)
	_s_partner.resize(count)
	_s_cap.resize(count)
	_s_push.resize(count)
	_s_free.resize(count)
	_s_after.resize(count)
	for i in count:
		_find_partner(i, cells)
	for i in count:
		_s_out[i] = -_lie(i, true)    # the sides of an inlet ride, so they do not pull its mouth open
		_s_after[i] = _s_next[i]
		while _s_kind[_s_after[i]] == RIDES and _s_after[i] != i:
			_s_after[i] = _s_next[_s_after[i]]
	var want := PackedFloat32Array()
	want.resize(count)
	var pushed := false
	for i in count:
		if _s_kind[i] == PUSHED:
			_s_cap[i] = LAND_SHARE * _land_behind(i, cells)
			want[i] = (FLOOR_AIM_M - _s_width[i]) / 2.0
			pushed = true
	if not pushed:
		return
	_build_levels()
	_build_grid()
	_give(want)
	_s_base = _s_push.duplicate()
	for _again in ROUNDS:
		_set_pushes()
		if _settle() < SETTLED_M:
			break
	_set_pushes()

## Samples along each loop of shore, its corners among them, with which way the water lies.
func _sample_shore() -> void:
	for ring in _banks_real:
		var first := _s_real.size()
		var shore := 0.0
		var twice_area := 0.0
		for k in ring.size() - 1:
			var a := ring[k]
			var b := ring[k + 1]
			twice_area += a.x * b.y - b.x * a.y
			var pieces := maxi(1, ceili(_bands(a).distance_to(_bands(b)) / SAMPLE_M))
			for j in pieces:
				var real := a.lerp(b, float(j) / pieces)
				_s_real.append(real)
				_s_at.append(_bands(real))
				_s_shore.append(shore + a.distance_to(b) * j / pieces)
			shore += a.distance_to(b)
		var added := _s_real.size() - first
		for i in added:
			_s_next.append(first + (i + 1) % added)
			_s_prev.append(first + (i + added - 1) % added)
			_s_loop.append(_loop_shore.size())
		_loop_shore.append(shore)
		_loop_turn.append(1.0 if twice_area > 0.0 else -1.0)
	var count := _s_at.size()
	_s_kind.resize(count)
	_s_out.resize(count)
	for i in count:
		var run := _s_at[_s_next[i]] - _s_at[_s_prev[i]]
		_s_span.append((_s_at[i].distance_to(_s_at[_s_prev[i]]) + _s_at[i].distance_to(_s_at[_s_next[i]])) / 2.0)
		_s_across.append(Vector2(-run.y, run.x).normalized() * (_loop_turn[_s_loop[i]] * _s_span[i]))
	for i in count:
		_s_normal.append(_lie(i, false))

## The way the shore within SMOOTH_M of sample `i` faces, the nearer shore counting for more so
## that the way turns evenly along it. With `banks_only`, shore that rides is left out.
func _lie(i: int, banks_only: bool) -> Vector2:
	var sum := _s_across[i]
	for links: PackedInt32Array in [_s_prev, _s_next]:
		var j := i
		var gone := 0.0
		while links[j] != i:
			gone += _s_at[j].distance_to(_s_at[links[j]])
			if gone >= SMOOTH_M:
				break
			j = links[j]
			if not banks_only or _s_kind[j] != RIDES:
				sum += _s_across[j] * (1.0 - gone / SMOOTH_M)
	return sum.normalized()

static func _bucket(points: PackedVector2Array, cell: float) -> Dictionary:
	var cells := {}
	for i in points.size():
		var key := Vector2i((points[i] / cell).floor())
		if not cells.has(key):
			cells[key] = PackedInt32Array()
		cells[key].append(i)
	return cells

## Finds the bank that faces sample `i` across the water, and so whether the sample is a bank itself.
func _find_partner(i: int, cells: Dictionary) -> void:
	_s_partner[i] = -1
	var p := _s_at[i]
	if p.length() < SAMPLE_M:
		_s_kind[i] = HOLDS    # the origin never moves, so neither does shore that touches it
		_s_width[i] = WIDEST_M
		return
	_s_kind[i] = RIDES
	var normal := _s_normal[i]
	var loop := _s_loop[i]
	var best := WIDEST_M * WIDEST_M
	var found := -1
	var cell := Vector2i((p / SEARCH_CELL_M).floor())
	var reach := ceili(WIDEST_M / SEARCH_CELL_M)
	for cx in range(cell.x - reach, cell.x + reach + 1):
		for cy in range(cell.y - reach, cell.y + reach + 1):
			var list: Variant = cells.get(Vector2i(cx, cy))
			if list == null:
				continue
			for j: int in list:
				var to := _s_at[j] - p
				var far := to.length()
				if far * far < best and to.dot(normal) > FRONT * far and _s_loop[j] == loop:
					best = far * far
					found = j
	if found < 0 or _shore_between(i, found) < SHORE_BETWEEN_M \
			or (_s_at[found] - p).dot(_s_normal[found]) > -FACING * sqrt(best):
		return    # open water in front of it, or an inlet, or the end of one: what is in front is not a far bank
	var gap := _gap(i, _s_at, _s_prev[found], 2)
	_s_width[i] = gap.x
	_s_partner[i] = int(gap.y)
	_s_kind[i] = PUSHED if gap.x < FLOOR_AIM_M else HOLDS

func _shore_between(i: int, j: int) -> float:
	var along := absf(_s_shore[i] - _s_shore[j])
	return minf(along, _loop_shore[_s_loop[i]] - along)

## The distance from sample `i` to the nearest place on `count` stretches of shore from sample
## `from` on, with the first sample of the stretch that place is on, and how far along the stretch
## it is, from 0 to 1. Places are taken from `points`, which holds one for each sample.
func _gap(i: int, points: PackedVector2Array, from: int, count: int) -> Vector3:
	var p := points[i]
	var best := Vector3(INF, from, 0.0)
	for k in count:
		var a := points[from]
		var run := points[_s_next[from]] - a
		var along := clampf((p - a).dot(run) / maxf(run.length_squared(), 0.000001), 0.0, 1.0)
		var gap := p.distance_to(a + run * along)
		if gap < best.x:
			best = Vector3(gap, from, along)
		from = _s_next[from]
	return best

## Whether the line across the water from sample `i` is square to both banks, after the bands.
func _is_square(i: int) -> bool:
	var across := _gap_across(i, _s_at)
	var other := int(across.y) if across.z < 0.5 else _s_next[int(across.y)]
	if _s_partner[other] < 0:
		return false
	var back := _gap_across(other, _s_at)
	return _s_at[i].distance_to(_s_at[int(back.y)].lerp(_s_at[_s_next[int(back.y)]], back.z)) <= SQUARE_M

## The same to the bank across the water from sample `i`: its partner stretch and eight either side.
func _gap_across(i: int, points: PackedVector2Array) -> Vector3:
	var from := _s_partner[i]
	for k in 8:
		from = _s_prev[from]
	return _gap(i, points, from, 17)

## Game metres of land behind sample `i`: how far it is to the nearest bank that faces the other
## way, within 60 degrees of straight back from the shore at the sample. Shore that rides does
## not count, since it moves with the land it is in: a creek or a slip behind the bank is carried
## back with it. INF when there is none within LAND_REACH_M.
func _land_behind(i: int, cells: Dictionary) -> float:
	var p := _s_at[i]
	var back := -_s_across[i].normalized()
	var best := LAND_REACH_M * LAND_REACH_M
	var found := false
	var cell := Vector2i((p / SEARCH_CELL_M).floor())
	var reach := ceili(LAND_REACH_M / SEARCH_CELL_M)
	for cx in range(cell.x - reach, cell.x + reach + 1):
		for cy in range(cell.y - reach, cell.y + reach + 1):
			var list: Variant = cells.get(Vector2i(cx, cy))
			if list == null:
				continue
			for j: int in list:
				var to := _s_at[j] - p
				var far := to.length_squared()
				if far < best and _s_kind[j] != RIDES and _s_across[j].dot(back) > FACING * _s_span[j] \
						and to.dot(back) > FACING * sqrt(far):
					best = far
					found = true
	return sqrt(best) if found else INF

## The banks as the field reads them: every sample that holds or is pushed, and the origin, which
## never moves. Coarser levels stand for runs of neighbouring samples.
func _build_levels() -> void:
	for i in _s_at.size():
		if _s_kind[i] != RIDES:
			_lv_source.append(i)
	_lv_source.append(-1)
	for group in LEVEL_GROUP:
		var at := PackedVector2Array()
		var weight := PackedFloat32Array()
		var facing := PackedVector2Array()
		var width := PackedFloat32Array()
		var member := PackedInt32Array()
		var last_run := -2
		for sample in _lv_source:
			@warning_ignore("integer_division")
			var run := -1 if sample < 0 else sample / group
			if run != last_run:
				at.append(Vector2.ZERO)
				weight.append(0.0)
				facing.append(Vector2.ZERO)
				width.append(0.0)
				last_run = run
			var entry := at.size() - 1
			var span := SAMPLE_M if sample < 0 else _s_span[sample]
			weight[entry] += span
			member.append(entry)
			if sample >= 0:
				at[entry] += _s_at[sample] * span
				facing[entry] += _s_normal[sample] * span
				width[entry] += _s_width[sample] * span
		for entry in at.size():
			at[entry] /= weight[entry]
			facing[entry] = facing[entry].normalized()
			width[entry] = maxf(width[entry] / weight[entry], 1.0)
		_lv_at.append(at)
		_lv_weight.append(weight)
		_lv_facing.append(facing)
		_lv_width.append(width)
		_lv_member.append(member)
		_lv_push.append(PackedVector2Array())
		_lv_cells.append(_bucket(at, LEVEL_CELL_M[_lv_at.size() - 1]))
	_near_d2.resize(_lv_source.size())
	_near_j.resize(_lv_source.size())

## Puts the samples' pushes into every level.
func _set_pushes() -> void:
	for level in _lv_at.size():
		var push := PackedVector2Array()
		push.resize(_lv_at[level].size())
		for entry in _lv_source.size():
			var sample := _lv_source[entry]
			if sample >= 0 and _s_kind[sample] == PUSHED:
				push[_lv_member[level][entry]] += _s_out[sample] * (_s_push[sample] * _s_span[sample])
		for entry in push.size():
			push[entry] /= _lv_weight[level][entry]
		_lv_push[level] = push

## Rough distances to the nearest bank sample on a grid: exact near the bank, and from the
## coarsest level farther off.
func _build_grid() -> void:
	var fine := _lv_at[0]
	var box := Rect2(fine[0], Vector2.ZERO)
	for p in fine:
		box = box.expand(p)
	box = box.grow(GRID_FAR_M + GRID_M)
	_grid_from = box.position
	_grid_wide = ceili(box.size.x / GRID_M) + 1
	_grid_high = ceili(box.size.y / GRID_M) + 1
	_grid.resize(_grid_wide * _grid_high)
	_grid.fill(1000000.0)
	for cover: Array in [[fine, GRID_EXACT_M], [_lv_at[_lv_at.size() - 1], GRID_FAR_M + GRID_M]]:
		var reach: float = cover[1]
		for p: Vector2 in cover[0]:
			var low := ((p - _grid_from - Vector2(reach, reach)) / GRID_M).ceil()
			var high := ((p - _grid_from + Vector2(reach, reach)) / GRID_M).floor()
			for gy in range(maxi(int(low.y), 0), mini(int(high.y), _grid_high - 1) + 1):
				for gx in range(maxi(int(low.x), 0), mini(int(high.x), _grid_wide - 1) + 1):
					var d := p.distance_to(_grid_from + Vector2(gx, gy) * GRID_M)
					if d < _grid[gy * _grid_wide + gx]:
						_grid[gy * _grid_wide + gx] = d

## Measures each pushed bank's channel as the pushes now leave it, and corrects its push. A bank
## takes half of what is missing where the bank across can take the other half, and all of it
## where that one cannot move. It never gives up the half it began with: two banks that each
## backed off for the other would leave one of them doing all the moving. Returns the greatest
## change made to a push.
func _settle() -> float:
	var count := _s_at.size()
	var now := PackedVector2Array()
	now.resize(count)
	for i in count:
		match _s_kind[i]:
			PUSHED: now[i] = _s_at[i] + _s_out[i] * _s_push[i]
			HOLDS: now[i] = _s_at[i]
			_: now[i] = _floor(_s_at[i])
	var want := _s_push.duplicate()
	for i in count:
		if _s_kind[i] != PUSHED:
			continue
		var across := _gap_across(i, now)
		var first := int(across.y)
		var other := first if across.z < 0.5 else _s_next[first]
		# Shore that rides goes with banks that are pushed, so it counts as taking its half.
		var shares := _s_kind[other] == RIDES or (_s_kind[other] == PUSHED and _s_free[other] == 1)
		# A push that is not straight away from the far bank widens the channel by less than its length.
		var away := (now[i] - now[first].lerp(now[_s_next[first]], across.z)).normalized().dot(_s_out[i])
		want[i] = maxf(_s_push[i] + (FLOOR_AIM_M - across.x) * (0.5 if shares else 1.0) / maxf(away, 0.5), _s_base[i])
	return _give(want)

## Makes each bank's push what is wanted of it, or as much of that as the land behind it and the
## banks beside it allow. Returns the greatest change made to a push.
func _give(want: PackedFloat32Array) -> float:
	var count := _s_at.size()
	var push := want.duplicate()
	for i in count:
		push[i] = minf(push[i], _s_cap[i]) if _s_kind[i] == PUSHED else 0.0
	# A bank that must go farther than those beside it takes them some of the way with it, there
	# and back along the shore, so that it is not held to their pace.
	for _twice in 2:
		for i in count:
			_lift(i, _s_after[i], push)
		for i in range(count - 1, -1, -1):
			_lift(_s_after[i], i, push)
	for _twice in 2:
		for i in count:
			if _s_kind[i] != RIDES:
				_ease(i, _s_after[i], push)
		for i in range(count - 1, -1, -1):
			if _s_kind[i] != RIDES:
				_ease(i, _s_after[i], push)
	var changed := 0.0
	for i in count:
		changed = maxf(changed, absf(push[i] - _s_push[i]))
		_s_free[i] = 1 if push[i] > want[i] - 0.01 else 0
	_s_push = push
	return changed

## Raises the push of bank `b` to within CLOSE of that of bank `a` beside it, if its land allows.
func _lift(a: int, b: int, push: PackedFloat32Array) -> void:
	if _s_kind[b] == PUSHED:
		push[b] = maxf(push[b], minf(push[a] - CLOSE * _s_at[a].distance_to(_s_at[b]), _s_cap[b]))

## Lowers the pushes of two banks next to each other until they differ by no more than SLOPE and
## CLOSE allow. Moving apart is not counted: that only stretches what lies between.
func _ease(a: int, b: int, push: PackedFloat32Array) -> void:
	var between := _s_at[b] - _s_at[a]
	var gap := between.length()
	if gap < 0.001:
		return
	var way := between / gap
	var a_comes := _s_out[a].dot(way)     # how far a goes towards b for each metre it is pushed
	var b_comes := -_s_out[b].dot(way)
	# Where the two face different ways, even equal pushes can only be so great.
	var turn := _s_out[b] - _s_out[a]
	var most := SLOPE * gap / maxf((turn - way * turn.dot(way)).length(), 0.000001)
	if a_comes + b_comes > 0.0:
		most = minf(most, CLOSE * gap / (a_comes + b_comes))
	push[a] = minf(push[a], most)
	push[b] = minf(push[b], most)
	# And unequal ones can only differ by so much.
	var apart := _s_out[b] * push[b] - _s_out[a] * push[a]
	var over := (apart - way * apart.dot(way)).length() - SLOPE * gap
	if over > 0.0:
		var more := a if push[a] > push[b] else b
		push[more] = maxf(push[more] - over, 0.0)
	var room := CLOSE * gap
	if a_comes * push[a] + b_comes * push[b] > room:
		if a_comes * push[a] > b_comes * push[b]:
			push[a] = (room - b_comes * push[b]) / a_comes
		else:
			push[b] = (room - a_comes * push[a]) / b_comes

## How far the river floor moves a place the bands have put at `at`.
func _push_at(at: Vector2) -> Vector2:
	var near := _bank_distance(at)
	if near >= GRID_FAR_M:
		return Vector2.ZERO
	var level := 0
	while level < LEVEL_UP_TO_M.size() and near >= LEVEL_UP_TO_M[level]:
		level += 1
	var push := _level_push(level, at, near)
	if level < LEVEL_UP_FROM_M.size() and near > LEVEL_UP_FROM_M[level]:
		push = push.lerp(_level_push(level + 1, at, near), smoothstep(LEVEL_UP_FROM_M[level], LEVEL_UP_TO_M[level], near))
	return push

func _bank_distance(at: Vector2) -> float:
	var x := (at.x - _grid_from.x) / GRID_M
	var y := (at.y - _grid_from.y) / GRID_M
	if x < 0.0 or y < 0.0 or x >= _grid_wide - 1 or y >= _grid_high - 1:
		return INF
	var k := int(y) * _grid_wide + int(x)
	return lerpf(lerpf(_grid[k], _grid[k + 1], x - int(x)),
		lerpf(_grid[k + _grid_wide], _grid[k + _grid_wide + 1], x - int(x)), y - int(y))

## The push at `at` from one level's samples: their average, each weighted by its length of bank
## and by nearness, falling to nothing SUPPORT times as far off as the nearest, and counting only
## on its own side of its channel; then faded by the distance to the nearest.
func _level_push(level: int, at: Vector2, near: float) -> Vector2:
	var places := _lv_at[level]
	var cells := _lv_cells[level]
	var cell := LEVEL_CELL_M[level]
	var reach := SUPPORT * (near + GRID_SLACK_M) + LEVEL_PAD_M[level]
	var found := 0
	var least := INF
	var nearest := -1
	for cx in range(floori((at.x - reach) / cell), floori((at.x + reach) / cell) + 1):
		for cy in range(floori((at.y - reach) / cell), floori((at.y + reach) / cell) + 1):
			var list: Variant = cells.get(Vector2i(cx, cy))
			if list == null:
				continue
			for j: int in list:
				var d2 := at.distance_squared_to(places[j])
				_near_d2[found] = d2
				_near_j[found] = j
				found += 1
				if d2 < least:
					least = d2
					nearest = j
	if found == 0 or least >= FADE_M * FADE_M:
		return Vector2.ZERO
	var pushes := _lv_push[level]
	if least < 0.000001:
		return pushes[nearest]
	var weights := _lv_weight[level]
	var facing := _lv_facing[level]
	var widths := _lv_width[level]
	var support := minf(SUPPORT * sqrt(least) + LEVEL_PAD_M[level], reach)
	var edge := 1.0 / (support * support)
	var sum := Vector2.ZERO
	var total := 0.0
	for k in found:
		if _near_d2[k] < support * support:
			var j := _near_j[k]
			var w := 1.0 / _near_d2[k] - edge
			w *= w * weights[j]
			var over := (at - places[j]).dot(facing[j]) / widths[j]    # how far across its channel, as a share
			var share := 1.0 if over < 0.5 else 1.0 - smoothstep(0.5, 1.0, over)
			sum += pushes[j] * (w * share)
			total += w * lerpf(BEYOND, 1.0, share)
	return sum / total * (1.0 - smoothstep(0.0, FADE_M, sqrt(least)))
