class_name MapRiverFloor
extends RefCounted
## Step 2 of the warp: the river floor. Where the water is narrower than the floor after the
## bands, its two banks are moved apart about the middle of the channel, and the land beside
## each goes with it by an amount that fades out. All the water is one shore; islands are not
## looked at, and an island moves with the channel it sits in.
##
## All of it works on places as the bands leave them. The shore is sampled every SAMPLE_M. A
## sample is a bank if the nearest shore in front of it is a far bank: one that faces back at it
## with a long way round by the shore between the two. The distance to that bank is the channel's
## width there. Where it is under the floor the bank is moved back into its land by half the
## shortfall, and the bank across likewise, so the two are pushed apart about the middle. Shore
## that is not a bank (the sides and the end of an inlet, the line where the table ends) is not
## moved for its own sake: it goes with the banks near it.
## A bank is held back where the land behind it is thin, where it touches the origin, and where
## the banks beside it along the shore, or close by round a corner of it, cannot keep up with it.
## So the pushes are measured through the warp and corrected, and a bank takes more where the one
## across cannot move.
## Every other place is moved by the banks near it on its own side of the water, by less the
## farther it is from them.
##
## What is promised: inside the city radius on each bearing every channel comes out RIVER_FLOOR_M
## wide or more at the samples of its shore, and never less than 148 m wide anywhere, the water off
## the origin (the tip of the Point) included. Beyond the city the floor is best effort: where it
## and the guards against folding pull against each other, the guards win and a channel may stay
## narrower.
## That was found by measuring, not proved: it holds on the real shore at the settings swept in
## test_map_warp.gd, and how it goes at others does not follow evenly from those. When the map's
## settings change, the widths and the folds are to be checked again.
## The map uses a centre factor of 0.5 or more: under that the bands leave too little water off the
## origin, which is pinned, for the far bank alone to make up.

# --- The tuned numbers. Each says what it guards and what goes wrong either side of it. ---

## The least width of a river channel in the game (the brief's number).
const RIVER_FLOOR_M := 150.0
## What a narrow channel is widened to. Lower, and rounding leaves channels a hair under the floor; higher, and every river is wider than asked.
const FLOOR_AIM_M := RIVER_FLOOR_M + 0.5
## The land beside a bank goes with it by an amount that is nothing this far off (the brief's number). Lower squeezes the land by the bank harder; higher moves more of the map.
const FADE_M := 400.0
## The shore is sampled at least this often, after the bands. Higher misses teeth and jogs in a bank and measures widths coarsely; lower makes `make` slower.
const SAMPLE_M := 10.0
## Water wider than this after the bands is open water, and its shore is not looked at. Under the floor it would miss channels; higher only costs time.
const WIDEST_M := 300.0
## Real metres of shore that must lie between two places for them to be the two banks of a channel. Lower, and inlets and creek mouths are blown up to the floor (the real ones have up to 575 m); higher, and true channels are missed (the real ones have 1,550 m or more) and more of a river is left alone before it leaves the table.
const SHORE_BETWEEN_M := 1000.0
## Cosine of the cone in front of a sample in which its far bank is looked for (45 degrees). Higher loses the far bank on a bend; lower takes a jog in the sample's own bank for the far bank.
const FRONT := 0.7
## Cosine of how nearly two banks must face each other, and of the cone behind a bank in which land is measured (60 degrees). Higher loses far banks on bends; lower pairs shores that do not face each other.
const FACING := 0.5
## A bank goes into the land behind it no farther than that land's thickness squared over this: a fortieth of 90 m, an eighth of 450 m, since across thick land the push has faded by the middle. Lower squeezes a strip of land between two rivers harder (where it gives most, to 0.35 of what it was at 3,500 and 0.20 at 2,800); higher, and channels beside thin land stay narrow (142 m at 4,500 with a city factor of 0.18).
const LAND_SQUARE_M := 3500.0
## Land thicker than this does not limit a bank. Lower, and a hard push into land just over it folds it (it does at 300); higher holds back banks that need not be, so more channels beyond the city stay narrow (it does at 700), and costs time.
const LAND_REACH_M := 500.0
## Which way the shore faces, and so whether it is a bank, is taken from the shore within this far either way. Lower, and the walls of a jog are not banks and leave the channel beside them narrow (at 100 with a city factor of 0.18); higher takes the corners of a creek mouth for banks and pulls the mouth open (at 130).
const SMOOTH_M := 115.0
## Which way a bank is pushed is taken from the banks within this far either way. Lower, and the two sides of a jog go different ways and hold each other back, so the channel stays narrow (at 130 with a city factor of 0.18); higher rounds real corners off more and pinches the inside of a bend (at 180).
const PUSH_SMOOTH_M := 155.0
## The pushes of two banks next to each other along the shore differ sideways by no more than this times the distance between them. Higher shears the ground beside the bank more; lower, and a bank cannot catch up where a river narrows quickly, so the channel stays under the floor there.
const SLOPE := 0.5
## Two banks next to each other along the shore come no nearer each other than this share of the distance between them. Near a third or more folds the ground between (half way between two samples the push changes three times as fast as on average, which goes with FALL_OFF); lower holds back the banks round a corner.
const CLOSE := 0.2
## Two banks of one shore this near each other keep to SLOPE and CLOSE even when others lie between them along it. Lower, and the ground in a jog is squeezed to nothing (three times harder at 25); higher takes longer and holds back banks that are clear of each other.
const BEND_REACH_M := 40.0
## They are only compared where the straight line between them is shorter than this share of the way by the shore. Higher compares banks along a straight shore, whose neighbours' limits already add up; lower misses a blunt corner.
const BENT := 0.95
## The pushes are measured through the warp and corrected this many times at most. Lower leaves channels short where one bank must make up for the other; higher only costs time when it does not settle.
const ROUNDS := 24
## The correcting stops when no push changes by more than this. Higher leaves channels short of FLOOR_AIM_M by about that much; lower costs time for nothing (on the real shore the changes stop falling at 0.02).
const SETTLED_M := 0.05
## A sample is a cross-section of its channel if the nearest place on the far bank has its own nearest place within this far of the sample. Higher lists slanted lines, which grow where a river flares; lower lists too few.
const SQUARE_M := 20.0
## The far bank is measured this many samples either side of where it was found. Fewer, and a channel whose banks have moved past each other is measured on the slant and left narrow (at 8 with a city factor of 0.18); more is slower.
const FAR_BANK := 12
## The push at a place is the average of the bank samples out to this many times the distance to the nearest. Lower makes the push jump from one bank's to another's between them (thin land folds sooner); higher is slower.
const SUPPORT := 1.5
## How sharply a bank sample's say in that average falls off: about as the distance to the power of twice this. Higher makes the push step from one sample to the next, which squeezes the ground beside a jog (four times harder at 2); lower lets far banks in and folds the land beside a thin strip (at 1).
const FALL_OFF := 1.5
## Beyond the bank across from it a bank moves nothing but still counts for this much weight. Higher weakens a bank's hold on its own land where the channel is thin; at nothing, a place with only far banks near it would have no answer.
const BEYOND := 0.05
## Bank samples are read singly near the bank and in runs of this many farther off. Longer runs blur a bank's own pushes; shorter are slower.
const LEVEL_GROUP: Array[int] = [1, 4, 16]
## Added to the reach at each level so that a run's neighbours along the bank are always in it. Lower makes the push step from run to run; higher is slower and lets the far bank in sooner.
const LEVEL_PAD_M: Array[float] = [16.0, 60.0, 240.0]
## Between these distances from the bank the push passes from one level to the next. Nearer, and the coarse runs blur the bank; farther is slower.
const LEVEL_UP_FROM_M: Array[float] = [60.0, 220.0]
const LEVEL_UP_TO_M: Array[float] = [100.0, 300.0]
## Spacing of the grid of rough distances to the bank, which picks the level. Coarser needs more GRID_SLACK_M; finer costs memory and `make` time.
const GRID_M := 50.0
## The grid is exact this near a bank; it must pass LEVEL_UP_TO_M[0]. Lower picks the wrong level near the bank; higher slows `make`.
const GRID_EXACT_M := 110.0
## How far out the grid's distance may be, added to every reach. Lower misses the nearest sample and the push jumps; higher is slower.
const GRID_SLACK_M := 40.0
## Places this far from any bank by the grid are not moved; it must pass FADE_M + GRID_SLACK_M. Lower cuts the fade off with a step; higher is slower.
const GRID_FAR_M := 480.0
## Sizes of the lookup cells. They change the speed only.
const SEARCH_CELL_M := 100.0
const LEVEL_CELL_M: Array[float] = [64.0, 128.0, 400.0]

enum { RIDES, HOLDS, PUSHED }    # what a shore sample does: goes with its neighbours, stays, or is moved back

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
var _s_cap := PackedFloat32Array()      # the most it may be pushed, for the land behind it
var _s_push := PackedFloat32Array()
var _s_base := PackedFloat32Array()     # the push it began with: half of what its own channel lacked, or what it was allowed of that
var _s_free := PackedByteArray()        # 1 where the push could be greater: neither the land behind nor a neighbour limits it
var _s_after := PackedInt32Array()      # the next sample along the shore that does not ride
var _bent := PackedInt32Array()         # pairs of samples close to each other round a corner of the shore, one pair after another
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

## `banks_real` is the shore: closed loops in real metres from the origin. `to_bands` takes a
## real place to where the bands put it; the origin must stay the origin.
static func make(banks_real: Array[PackedVector2Array], to_bands: Callable) -> MapRiverFloor:
	var river := MapRiverFloor.new()
	river._build(banks_real, to_bands)
	return river

## How far the river floor moves a place the bands have put at `at`.
func push_at(at: Vector2) -> Vector2:
	if _grid.is_empty():
		return Vector2.ZERO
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

## The cross-sections of the channels, as MapWarp.channel_widths() describes them. `to_game`
## takes a real place through all three steps of the warp.
func channel_widths(to_game: Callable) -> Array[Dictionary]:
	var widths: Array[Dictionary] = []
	var game := PackedVector2Array()
	for real in _s_real:
		game.append(to_game.call(real))
	for i in _s_partner.size():
		if _s_partner[i] < 0 or not _is_square(i):
			continue
		var across := _gap_across(i, _s_real)
		var first := int(across.y)
		var middle := (_s_real[i] + _s_real[first].lerp(_s_real[_s_next[first]], across.z)) / 2.0
		widths.append({"at_real": middle, "at_game": to_game.call(middle), "width_real": across.x,
			"width_step1": _gap_across(i, _s_at).x, "width_game": _gap_across(i, game).x})
	return widths

func _build(banks_real: Array[PackedVector2Array], to_bands: Callable) -> void:
	_sample_shore(banks_real, to_bands)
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
		_s_out[i] = -_lie(i, PUSH_SMOOTH_M, true)    # the sides of an inlet ride, so they do not pull its mouth open
		_s_after[i] = _s_next[i]
		while _s_kind[_s_after[i]] == RIDES and _s_after[i] != i:
			_s_after[i] = _s_next[_s_after[i]]
	var want := PackedFloat32Array()
	want.resize(count)
	var pushed := false
	for i in count:
		if _s_kind[i] == PUSHED:
			_s_cap[i] = _land_behind(i, cells) ** 2 / LAND_SQUARE_M
			want[i] = (FLOOR_AIM_M - _s_width[i]) / 2.0
			pushed = true
	if not pushed:
		return
	_find_bent()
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
func _sample_shore(banks_real: Array[PackedVector2Array], to_bands: Callable) -> void:
	for ring in banks_real:
		var first := _s_real.size()
		var shore := 0.0
		var twice_area := 0.0
		for k in ring.size() - 1:
			var a := ring[k]
			var b := ring[k + 1]
			twice_area += a.x * b.y - b.x * a.y
			var pieces := maxi(1, ceili(to_bands.call(a).distance_to(to_bands.call(b)) / SAMPLE_M))
			for j in pieces:
				var real := a.lerp(b, float(j) / pieces)
				_s_real.append(real)
				_s_at.append(to_bands.call(real))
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
		_s_normal.append(_lie(i, SMOOTH_M, false))

## The way the shore within `reach` of sample `i` faces, the nearer shore counting for more so that
## the way turns evenly along it. With `banks_only`, shore that rides is left out.
func _lie(i: int, reach: float, banks_only: bool) -> Vector2:
	var sum := _s_across[i]
	for links: PackedInt32Array in [_s_prev, _s_next]:
		var j := i
		var gone := 0.0
		while links[j] != i:
			gone += _s_at[j].distance_to(_s_at[links[j]])
			if gone >= reach:
				break
			j = links[j]
			if not banks_only or _s_kind[j] != RIDES:
				sum += _s_across[j] * (1.0 - gone / reach)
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

## The same to the bank across the water from sample `i`: its partner stretch and FAR_BANK either
## side, but no nearer to the sample round by the shore than a far bank may be. Past that is the end
## of the river and then the sample's own bank.
func _gap_across(i: int, points: PackedVector2Array) -> Vector3:
	var first := _s_partner[i]
	var last := _s_next[first]
	var count := 1
	for k in FAR_BANK:
		if _shore_between(i, _s_prev[first]) < SHORE_BETWEEN_M:
			break
		first = _s_prev[first]
		count += 1
	for k in FAR_BANK:
		if _shore_between(i, _s_next[last]) < SHORE_BETWEEN_M:
			break
		last = _s_next[last]
		count += 1
	return _gap(i, points, first, count)

## Game metres of land behind sample `i`: how far it is to the nearest bank that faces the other
## way, within 60 degrees of the way the sample is pushed. Shore that rides does not count,
## since it moves with the land it is in: a creek or a slip behind the bank is carried back with
## it. INF when there is none within LAND_REACH_M.
func _land_behind(i: int, cells: Dictionary) -> float:
	var p := _s_at[i]
	var back := _s_out[i]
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
		var last_loop := -1
		for sample in _lv_source:
			@warning_ignore("integer_division")
			var run := -1 if sample < 0 else sample / group
			var loop := -1 if sample < 0 else _s_loop[sample]
			if run != last_run or loop != last_loop:    # a run is of one shore only
				at.append(Vector2.ZERO)
				weight.append(0.0)
				facing.append(Vector2.ZERO)
				width.append(0.0)
				last_run = run
				last_loop = loop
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
			_: now[i] = _s_at[i] + push_at(_s_at[i])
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
		for k in range(0, _bent.size(), 2):
			_ease(_bent[k], _bent[k + 1], push)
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

## Finds the banks that face each other closely across land with others between them along the
## shore, as round a jog. The limits between neighbours add up along a straight shore but not round
## a corner, and shore that rides leaves a gap in it that only the two at its ends are held across.
func _find_bent() -> void:
	for i in _s_at.size():
		if _s_kind[i] == RIDES:
			continue
		var j := _s_after[i]
		var gone := _s_at[i].distance_to(_s_at[j])
		while _s_after[j] != i and gone <= 2.0 * BEND_REACH_M:
			gone += _s_at[j].distance_to(_s_at[_s_after[j]])
			j = _s_after[j]
			var between := _s_at[j] - _s_at[i]
			# The two sides of a narrow river's end part when they are pushed, and are left to.
			if between.length() <= BEND_REACH_M and between.length() < BENT * gone \
					and (_s_out[i] - _s_out[j]).dot(between) > 0.0:
				_bent.append(i)
				_bent.append(j)

## Raises the push of bank `b` so that bank `a` beside it can go as far as it must without
## closing on it, if b's land allows.
func _lift(a: int, b: int, push: PackedFloat32Array) -> void:
	if _s_kind[b] != PUSHED:
		return
	var between := _s_at[b] - _s_at[a]
	var gap := between.length()
	var need := push[a] - CLOSE * gap
	if gap > 0.001:
		# Where a's push takes it towards b and b's takes it away, b must go far enough to keep clear.
		var a_comes := _s_out[a].dot(between) / gap
		var b_goes := _s_out[b].dot(between) / gap
		if a_comes > 0.0 and b_goes > FACING:
			need = maxf(need, minf((a_comes * push[a] - CLOSE * gap) / b_goes, push[a]))
	push[b] = maxf(push[b], minf(need, _s_cap[b]))

## Lowers the pushes of two banks close to each other until they differ by no more than SLOPE and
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
			w = pow(w, FALL_OFF) * weights[j]
			var over := (at - places[j]).dot(facing[j]) / widths[j]    # how far across its channel, as a share
			var share := 1.0 if over < 0.5 else 1.0 - smoothstep(0.5, 1.0, over)
			sum += pushes[j] * (w * share)
			total += w * lerpf(BEYOND, 1.0, share)
	return sum / total * (1.0 - smoothstep(0.0, FADE_M, sqrt(least)))
