class_name MapRiverside
extends RefCounted
## Which side streets of a built map are by the water, and how low one may lie there: no lower than the lowest road by
## the water. By the water the ground of the map is not the true one, since the heights are 0 for the rivers, and a
## street that followed it would dip under the roads beside it.
##
## A side street is by the water when it has a place within BY_BANK_M of a bank, or one that is nearer to a bank than
## any road is that lies within REACH_M of the place. The lowest road by the water for a street is the lowest height
## of a road within REACH_M of it; where a place of it has none so near, the nearest roads on the same bank count
## for that place. A road here is a road of the map file that a car may use, where it is on the ground: a bridge is
## above the water and a tunnel is under the hill, and a trail may lie on the bank itself.
##
## The water is one: the banks of the map are a single line round all three rivers, so "the same river" is the water
## that is within reach.

const BY_BANK_M := 60.0
const REACH_M := 400.0
## A street is looked at this often along it for where it lies, and this often for the roads near it. For which of
## the two is nearer to the shore, a road is looked at this often.
const PLACE_STEP_M := 10.0
const HEIGHT_STEP_M := 5.0
const APART_M := 20.0
## What a street may be lower by and still count as no lower: what is lost in the reckoning.
const SPARE_M := 0.01
## Where no road is within REACH_M, they are looked for this many times as far off at the most.
const FARTHEST := 8
## A road that stays nearer to the shore than a street for this far along the street will do: no better is looked for.
const ENOUGH_M := 20.0
const CELL_M := 100.0

var _shore := MapStreetHeights.Net.new()    # the banks and the islands
var _is_bank := PackedByteArray()           # of each of its lines, whether it is a bank
var _near_shore: Dictionary = {}            # the cells that have a place within REACH_M of the shore
var _found: Array[Vector3] = []             # while the roads are taken: height, x, y of each place looked at
var _found_apart: Dictionary = {}           # which of those are APART_M from each other along a road
var _at := PackedVector2Array()             # the places looked at on the roads, the lowest first
var _height := PackedFloat32Array()
var _bank_m := PackedFloat32Array()         # how far each is from the shore; -1 until it is asked for
var _cells: Dictionary = {}                 # cell -> the places in it, the lowest first
var _apart: Dictionary = {}                 # cell -> those of them that are APART_M from each other along a road

static var _last_map: WeakRef
static var _last: MapRiverside

## That of a built map. The one made last is kept, so that asking again for the same map costs nothing.
static func of(map: BuiltMap) -> MapRiverside:
	if _last_map == null or _last_map.get_ref() != map:
		_last = MapRiverside.new(map)
		_last_map = weakref(map)
	return _last

## With no map it is empty: give it shores and roads, then call settle().
func _init(map: BuiltMap = null) -> void:
	if map == null:
		return
	for loop in map.banks_game:
		add_shore(loop, true)
	for loop in map.islands_game:
		add_shore(loop, false)
	for road in map.roads.roads:
		if road.kind == &"trail":
			continue
		# Where its height is set, and the ends of each piece: between those it has one slope, so it is nowhere lower.
		var places := map.roads.height_places(road.id)
		for piece in road.on_ground():
			var along := PackedFloat64Array([piece[0]])
			along.append_array(places.slice(places.bsearch(piece[0], false), places.bsearch(piece[1])))
			along.append(piece[1])
			var at := PackedVector2Array()
			var heights := PackedFloat32Array()
			for metres in along:
				at.append(road.at(metres))
				heights.append(map.roads.height_at(road.id, metres))
			add_road(at, heights)
	settle()

## Takes a bank, or the shore of an island, as a closed line.
func add_shore(loop: PackedVector2Array, is_bank: bool) -> void:
	var ring := loop.duplicate()
	if ring.size() > 1 and ring[0] != ring[ring.size() - 1]:
		ring.append(ring[0])
	_shore.add(ring)
	_is_bank.append(int(is_bank))

## Takes a piece of road that is on the ground: the places along it at which its height is set, with their heights.
func add_road(at: PackedVector2Array, heights: PackedFloat32Array) -> void:
	var walked := 0.0
	var last := -INF
	for k in at.size():
		walked += at[k].distance_to(at[k - 1]) if k > 0 else 0.0
		_found.append(Vector3(heights[k], at[k].x, at[k].y))
		if k == 0 or k == at.size() - 1 or walked >= last + APART_M:
			last = walked
			_found_apart[Vector2(at[k].x, at[k].y)] = true

## To be called when every shore and road is given.
func settle() -> void:
	var reach := ceili(REACH_M / CELL_M)
	var with_shore := {}
	for cell: Vector2i in _shore.cells:
		var wide := Vector2i((Vector2(cell) * MapStreetHeights.Net.CELL_M / CELL_M).floor())
		if with_shore.has(wide):
			continue
		with_shore[wide] = true
		for x in range(-reach, reach + 1):
			for y in range(-reach, reach + 1):
				_near_shore[wide + Vector2i(x, y)] = true
	_found.sort()
	for one in _found:
		var p := Vector2(one.y, one.z)
		var cell := Vector2i((p / CELL_M).floor())
		_cells.get_or_add(cell, PackedInt32Array()).append(_at.size())
		if _found_apart.has(p) and _near_shore.has(cell):
			_apart.get_or_add(cell, PackedInt32Array()).append(_at.size())
		_at.append(p)
		_height.append(one.x)
		_bank_m.append(-1.0)
	_found.clear()
	_found_apart.clear()

## Whether a line is by the water. With `spare`, whether it would be if it lay that many metres from where it does.
func is_by_water(line: PackedVector2Array, spare: float = 0.0) -> bool:
	return _is_by_bank(line, BY_BANK_M + spare) or _is_nearer_than_roads(line, spare)

## The lowest height of a road by the water at a place, or -INF where there is no road to go by. `reach` is how far
## from the place a road counts.
func lowest_road(p: Vector2, reach: float = REACH_M) -> float:
	var found := _lowest_within(p, reach, false)
	var times := 2
	while found < 0 and times <= FARTHEST:
		found = _lowest_within(p, reach * times, true)
		times *= 2
	return -INF if found < 0 else _height[found]

## The lowest road by the water for a line: the lowest that any place of it has.
func lowest_road_by(line: PackedVector2Array, reach: float = REACH_M) -> float:
	var lowest := INF
	for i in range(1, line.size()):
		var steps := maxi(ceili(line[i - 1].distance_to(line[i]) / HEIGHT_STEP_M), 1)
		for k in range(0 if i == 1 else 1, steps + 1):
			lowest = minf(lowest, lowest_road(line[i - 1].lerp(line[i], float(k) / steps), reach))
	return lowest

## How far a street lies below the lowest road by the water where it is lowest, as {m, at, road_m}: `at` the place,
## `road_m` the height of that road. `m` is 0 when it lies nowhere below it, or is not by the water.
func below(line: PackedVector2Array, heights: PackedFloat32Array) -> Dictionary:
	var worst := {"m": 0.0, "at": Vector2.ZERO, "road_m": 0.0}
	if not is_by_water(line):
		return worst
	var lowest := lowest_road_by(line)
	for k in heights.size():
		if lowest - heights[k] > worst["m"]:
			worst = {"m": lowest - heights[k], "at": line[k], "road_m": lowest}
	return worst

## How far a place is from the shore, or INF when that is farther than `reach`.
func bank_m(p: Vector2, reach: float = REACH_M) -> float:
	var cell := MapStreetHeights.Net.CELL_M
	var middle := Vector2i((p / cell).floor())
	var best := INF
	for ring in ceili(reach / cell) + 2:
		# The cells on the edge of a square that is `ring` cells from the middle each way.
		for x in range(-ring, ring + 1):
			for y in range(-ring, ring + 1, 1 if absi(x) == ring else maxi(2 * ring, 1)):
				for stretch: int in _shore.cells.get(middle + Vector2i(x, y), PackedInt32Array()):
					best = minf(best, p.distance_to(Geometry2D.get_closest_point_to_segment(p, _shore.from[stretch], _shore.to[stretch])))
		if best <= ring * cell:
			break
	return best if best <= reach else INF

func _is_by_bank(line: PackedVector2Array, within: float) -> bool:
	for i in range(1, line.size()):
		var p := line[i - 1]
		var q := line[i]
		for stretch in _shore.near(Rect2(p, Vector2.ZERO).expand(q).grow(within)):
			var a := _shore.from[stretch]
			var b := _shore.to[stretch]
			if Geometry2D.segment_intersects_segment(p, q, a, b) != null:
				return true
			if minf(minf(a.distance_to(Geometry2D.get_closest_point_to_segment(a, p, q)), b.distance_to(Geometry2D.get_closest_point_to_segment(b, p, q))),
					minf(p.distance_to(Geometry2D.get_closest_point_to_segment(p, a, b)), q.distance_to(Geometry2D.get_closest_point_to_segment(q, a, b)))) <= within:
				return true
	return false

## Whether a line has a place that is nearer to the shore than any road within REACH_M of the place.
func _is_nearer_than_roads(line: PackedVector2Array, spare: float) -> bool:
	# A road that is nearer to the shore than one place, and within reach of it, is so for the places after it too
	# as far as `good_for` metres along the line.
	var good_for := 0.0
	for i in range(1, line.size()):
		var length := line[i - 1].distance_to(line[i])
		var steps := maxi(ceili(length / PLACE_STEP_M), 1)
		for k in range(0 if i == 1 else 1, steps + 1):
			good_for -= length / steps if k > 0 else 0.0
			if good_for > 0.0:
				continue
			var p := line[i - 1].lerp(line[i], float(k) / steps)
			if not _near_shore.has(Vector2i((p / CELL_M).floor())):
				continue
			var off := bank_m(p)
			if off == INF:
				continue
			good_for = _road_nearer(p, off - spare)
			if good_for <= 0.0:
				return true
	return false

## For how many metres round a place a road stays both within REACH_M of it and nearer to the shore than `off`, the
## place's own distance from it: ENOUGH_M or more, or the most of any road. 0 when no road within REACH_M is nearer
## to the shore.
func _road_nearer(p: Vector2, off: float) -> float:
	var middle := Vector2i((p / CELL_M).floor())
	var best := 0.0
	for ring in ceili(REACH_M / CELL_M) + 1:
		# The cells on the edge of a square that is `ring` cells from the middle each way: the near roads first.
		for x in range(-ring, ring + 1):
			for y in range(-ring, ring + 1, 1 if absi(x) == ring else maxi(2 * ring, 1)):
				for k: int in _apart.get(middle + Vector2i(x, y), PackedInt32Array()):
					var away := _at[k].distance_to(p)
					if REACH_M - away <= best:
						continue
					if _bank_m[k] < 0.0:
						_bank_m[k] = bank_m(_at[k])
					best = maxf(best, minf(REACH_M - away, off - _bank_m[k]))
		if best >= ENOUGH_M:
			break
	return best

## The lowest place looked at on a road within `reach` of `p`, or -1. With `is_on_same_bank`, of those that the
## straight way to crosses no bank.
func _lowest_within(p: Vector2, reach: float, is_on_same_bank: bool) -> int:
	var middle := Vector2i((p / CELL_M).floor())
	var cells := ceili(reach / CELL_M)
	var best := -1
	for x in range(-cells, cells + 1):
		for y in range(-cells, cells + 1):
			for k: int in _cells.get(middle + Vector2i(x, y), PackedInt32Array()):
				if best >= 0 and k >= best:
					break
				if _at[k].distance_squared_to(p) <= reach * reach and (not is_on_same_bank or not _crosses_a_bank(p, _at[k])):
					best = k
					break
	return best

func _crosses_a_bank(p: Vector2, q: Vector2) -> bool:
	for stretch in _shore.near(Rect2(p, Vector2.ZERO).expand(q)):
		if _is_bank[_shore.line_of[stretch]] == 1 and Geometry2D.segment_intersects_segment(p, q, _shore.from[stretch], _shore.to[stretch]) != null:
			return true
	return false
