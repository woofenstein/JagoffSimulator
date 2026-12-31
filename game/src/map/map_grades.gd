class_name MapGrades
extends RefCounted
## The height of every road along its length, for MapRoads.
##
## A road follows the ground as long as that is within the cap of its kind. Where it is not, the road is
## cut into a rise and filled over a dip so as to keep to the cap, with the deepest cut or fill as shallow
## as it can be. Roads that are joined have one height at their junction and are graded together; at an
## interchange, a pass or a crossing left open they are not. On a bridge or in a tunnel the ground does
## not count, and the road runs straight from end to end. A height given in the map file is kept exactly.
## Nor does the ground count where it was flattened for the water. There a road goes by the ground it comes
## from and goes to, and a bridge is as high as its approaches; with nothing to go by it is at 0.
##
## All this is worked out at places along each road, and between two of them the road is straight. How far
## apart two places are is given as the height the caps allow between them, by the way that allows the least.

## A profile has a height every this many metres.
const PROFILE_STEP_M := 25.0
## No two places next to each other are farther apart, but for the ends of a bridge or tunnel. The ground
## between two is not looked at. On the real roads it is at most 1.4 m farther from the road than at a place.
const PLACE_STEP_M := 5.0
## A junction this near one of the road's own points along the road is at that point.
const SAME_PLACE_M := 0.01
## A place this near the end of a road is the end.
const END_M := 0.001
## Of a cut and a fill as deep as each other, the first along the road is the deepest. Rounding is less than this.
const SAME_DEPTH_M := 0.001
## Heights given in the map file that are over the cap by less than this are within it.
const SLACK_M := 0.000001
## Slopes no farther apart than this, in percent, are the same slope.
const SAME_SLOPE_PCT := 0.01
## Two roads farther apart in height than this at a junction are not level there.
const UNEVEN_M := 0.05
const NONE := -1

## A place is known by a number. Those of one road follow one another.
var _first := PackedInt32Array([0])    # of each road, its first place; and last, how many places there are
var _along: Array[PackedFloat64Array] = []    # for each road, metres along it to each of its places
var _road_of := PackedInt32Array()     # of each place, the index of its road
var _allowed := PackedFloat64Array()   # of each place, the height the cap allows from the one before it on its road
var _ground := PackedFloat64Array()
var _counts := PackedByteArray()       # 1 where the ground does, 0 by the water
var _has_heights: bool
var _height := PackedFloat64Array()    # the road's own
var _is_set := PackedByteArray()       # 1 where that is given in the map file, or follows from what is
var _joined: Dictionary = {}           # place -> Array[int], the places on other roads that are one with it
var _joined_on: Array[PackedInt32Array] = []    # for each road, its places that are in `_joined`
var _came_from := PackedInt32Array()   # in the last search, the place each was reached from

## `roads` are those of `data`, in its order. Without heights the ground is level, at 0.
static func make(roads: Array[MapRoads.Road], junctions: Array[MapRoads.Junction], data: MapData, heights: MapHeights) -> MapGrades:
	var out := MapGrades.new()
	out._has_heights = heights != null
	var stops: Array[PackedFloat64Array] = []    # for each road, metres to its junctions
	stops.resize(roads.size())
	for junction in junctions:
		if not junction.interchange:
			stops[junction.a.index].append(junction.a_m)
			stops[junction.b.index].append(junction.b_m)
	for road in roads:
		out._add_places(road, stops[road.index], data.roads[road.index]["y_overrides"], heights)
	for junction in junctions:
		if not junction.interchange:
			var a := out._place_at(junction.a, junction.a_m)
			var b := out._place_at(junction.b, junction.b_m)
			out._join(a, b)
			out._join(b, a)
	out._came_from.resize(out._ground.size())
	out._set_given_heights(roads, data)
	out._straighten_between_set()
	out._grade()
	return out

## How far along the road each place lies at which its height is set. From one to the next it has one slope.
func places(road: MapRoads.Road) -> PackedFloat64Array:
	return _along[road.index]

## The road's height at any place on it.
func height_at(road: MapRoads.Road, metres: float) -> float:
	var along := _along[road.index]
	var i := clampi(along.bsearch(metres), 1, along.size() - 1)
	var from := _first[road.index] + i - 1
	var step := along[i] - along[i - 1]
	return lerpf(_height[from], _height[from + 1], clampf((metres - along[i - 1]) / step, 0.0, 1.0)) if step > 0.0 else _height[from]

## The height every PROFILE_STEP_M along the road, and at its end.
func profile(road: MapRoads.Road) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for metres in _profile_places(road):
		out.append(height_at(road, metres))
	return out

## The greatest slope between neighbouring places of the profile, in percent, and the middle of that stretch, as
## {pct: float, at: Vector2, is_short: bool}. What is left over at the end is measured with the road before it,
## over a whole step if the road has one. Where given heights clash, the road can be over its cap for less than a
## step, which the profile may not show: the slope there counts too, and `is_short` says that it is the one.
func steepest(road: MapRoads.Road) -> Dictionary:
	var places := _profile_places(road)
	var pct := 0.0
	var at_m := 0.0
	for i in range(1, places.size()):
		var from := maxf(0.0, minf(places[i - 1], places[i] - PROFILE_STEP_M))
		if places[i] > from:
			var slope := absf(height_at(road, places[i]) - height_at(road, from)) / (places[i] - from) * 100.0
			if slope > pct:
				pct = slope
				at_m = (from + places[i]) / 2.0
	var along := _along[road.index]
	var short_pct := 0.0
	var short_at_m := 0.0
	for i in range(1, along.size()):
		var place := _first[road.index] + i
		var climb := absf(_height[place] - _height[place - 1])
		if climb > _allowed[place] + SLACK_M and along[i] > along[i - 1]:
			var slope := climb / (along[i] - along[i - 1]) * 100.0
			if slope > short_pct:
				short_pct = slope
				short_at_m = (along[i] + along[i - 1]) / 2.0
	var is_short := short_pct > pct + SAME_SLOPE_PCT
	return {"pct": maxf(pct, short_pct), "at": road.at(short_at_m if is_short else at_m), "is_short": is_short}

## Where the road is farthest from the ground, of its places where that counts.
func deepest_cut(road: MapRoads.Road) -> Dictionary:
	return _farthest_from_ground(road, func(place: int, _at: Vector2) -> bool: return _counts[place] == 1)

## Where the road is farthest from the ground as it is drawn, of its places by the water where that does not
## count, but for those over the water itself.
func deepest_by_water(road: MapRoads.Road, banks: Array[PackedVector2Array], islands: Array[PackedVector2Array]) -> Dictionary:
	return _farthest_from_ground(road, func(place: int, at: Vector2) -> bool:
		return _counts[place] == 0 and (not _is_in_any(at, banks) or _is_in_any(at, islands)))

## Of the places off bridges and tunnels that `allowed` lets through, given each one's number and where it is.
func _farthest_from_ground(road: MapRoads.Road, allowed: Callable) -> Dictionary:
	var along := _along[road.index]
	var deepest := 0.0
	var at_m := 0.0
	for i in along.size() if _has_heights else 0:
		var place := _first[road.index] + i
		var over := _height[place] - _ground[place]
		if absf(over) > absf(deepest) + SAME_DEPTH_M and not road.in_span(along[i]) and allowed.call(place, road.at(along[i])):
			deepest = over
			at_m = along[i]
	return {"depth_m": absf(deepest), "at": road.at(at_m), "is_fill": deepest > 0.0}

static func _is_in_any(p: Vector2, loops: Array[PackedVector2Array]) -> bool:
	return loops.any(func(loop: PackedVector2Array) -> bool: return MapGeo.point_in_polygon(p, loop))

## Those of `junctions` where the two roads have different heights, interchanges left out.
func uneven_junctions(junctions: Array[MapRoads.Junction]) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for junction in junctions:
		var step := absf(_height[_place_at(junction.a, junction.a_m)] - _height[_place_at(junction.b, junction.b_m)])
		if not junction.interchange and step > UNEVEN_M:
			out.append({"a": junction.a.id, "b": junction.b.id, "at": junction.a.at(junction.a_m), "step_m": step})
	return out

func _profile_places(road: MapRoads.Road) -> PackedFloat64Array:
	var out := PackedFloat64Array()
	while out.size() * PROFILE_STEP_M < road.length() - END_M:
		out.append(out.size() * PROFILE_STEP_M)
	out.append(road.length())
	return out

# --- Places ---

## A place at each of the road's own points and junctions, and more between them. On a bridge or in a
## tunnel there is one only where a height is given.
func _add_places(road: MapRoads.Road, junctions_m: PackedFloat64Array, given: Dictionary, heights: MapHeights) -> void:
	var own := PackedFloat64Array()
	for i in road.vertex_m.size():
		if given.has(i) or not road.in_span(road.vertex_m[i]):
			own.append(road.vertex_m[i])
	var stops := own.duplicate()
	for metres in junctions_m:
		var off := _off_spans(road, metres)
		if absf(own[_nearest(own, off)] - off) > SAME_PLACE_M:
			stops.append(off)
	stops.sort()
	var along := PackedFloat64Array([stops[0]])
	for i in range(1, stops.size()):
		var from := stops[i - 1]
		var steps := 1 if road.in_span((from + stops[i]) / 2.0) else ceili((stops[i] - from) / PLACE_STEP_M)
		for step in steps:    # none when the two are the same
			along.append(lerpf(from, stops[i], (step + 1.0) / steps))
	if along.size() == 1:
		along.append(along[0])    # a road of no length still has two ends
	for i in along.size():
		_road_of.append(road.index)
		_allowed.append((along[i] - along[maxi(i - 1, 0)]) * MapRoads.CAP_PCT[road.kind] / 100.0)
		_ground.append(0.0 if heights == null else heights.height_at(road.at(along[i])))
		_counts.append(int(heights == null or not heights.is_by_water(road.at(along[i]))))
	_along.append(along)
	_first.append(_ground.size())
	_joined_on.append(PackedInt32Array())

## A junction can be a touch's width inside a bridge or tunnel, and is then at the end of it.
static func _off_spans(road: MapRoads.Road, metres: float) -> float:
	if not road.in_span(metres):
		return metres
	var best := INF
	for span in road.spans:
		for end in span:
			if not road.in_span(end) and absf(end - metres) < absf(best - metres):
				best = end
	return best

## Which of these is nearest. They are in order.
static func _nearest(sorted: PackedFloat64Array, metres: float) -> int:
	var i := clampi(sorted.bsearch(metres), 1, maxi(sorted.size() - 1, 1))
	return i - 1 if i == sorted.size() or metres - sorted[i - 1] < sorted[i] - metres else i

func _place_at(road: MapRoads.Road, metres: float) -> int:
	return _first[road.index] + _nearest(_along[road.index], _off_spans(road, metres))

func _join(place: int, other: int) -> void:
	if not _joined.has(place):
		_joined[place] = []
		_joined_on[_road_of[place]].append(place)
	_joined[place].append(other)

# --- Heights that are given ---

func _set_given_heights(roads: Array[MapRoads.Road], data: MapData) -> void:
	_height.resize(_ground.size())
	_is_set.resize(_ground.size())
	var given := PackedInt32Array()
	for road in roads:
		var overrides: Dictionary = data.roads[road.index]["y_overrides"]
		for i: int in overrides:
			var place := _first[road.index] + _nearest(_along[road.index], road.vertex_m[i])
			_is_set[place] = 1
			_height[place] = overrides[i]
			given.append(place)
	# Two roads can each be given a height at the junction of the two. If these differ, each keeps its own.
	for place in given:
		for other: int in _joined.get(place, []):
			_set_height(other, _height[place])

## Sets the height of a place and of all that are one with it, but for those that have one.
func _set_height(place: int, height: float) -> void:
	var waiting: Array[int] = [place]
	while not waiting.is_empty():
		var next: int = waiting.pop_back()
		if _is_set[next] == 0:
			_is_set[next] = 1
			_height[next] = height
			waiting.append_array(_joined.get(next, []))

## Where two set heights are too far apart for the caps, the roads between them climb evenly, each by the
## same share of its cap. The steepest such way is set first, and the rest looked at again with it in place.
## The other way about, a road could get steeper than it has to be.
## Many heights that clash are slow: 80 given at random on the real roads take 1 s, and 234 take 21.
func _straighten_between_set() -> void:
	if not _is_set.has(1):
		return
	var searching := true
	while searching:
		var most := _search(_set_heights(1.0), _every_road())
		var steepest := 1.0
		var way := {}    # place -> its height
		for high in _height.size():
			if _is_set[high] == 0 or _beside(most, high)[0] >= _height[high] - SLACK_M:
				continue
			var found := _steepest_way_down(high, steepest)
			if not found.is_empty():
				steepest = found["steepness"]
				way = found["way"]
		for place: int in way:
			_set_height(place, way[place])
		searching = not way.is_empty()

## The way from a set height to a lower one that is over the caps the most, if by more than `steepness`.
func _steepest_way_down(high: int, steepness: float) -> Dictionary:
	var lows := range(_height.size()).filter(func(place: int) -> bool: return _is_set[place] == 1 and _height[place] < _height[high] - SLACK_M)
	var most_drop := 0.0
	for low: int in lows:
		most_drop = maxf(most_drop, _height[high] - _height[low])
	# A place farther than that is of no use.
	var from := PackedFloat64Array()
	from.resize(_height.size())
	from.fill(most_drop)
	from[high] = 0.0
	var far := _search(from, [_road_of[high]])
	var best := NONE
	for low: int in lows:
		var there: float = _beside(far, low)[0]
		if _height[high] - _height[low] > steepness * there:
			steepness = (_height[high] - _height[low]) / there
			best = low
	if best == NONE:
		return {}
	var way := {}
	var place: int = _beside(far, best)[1]
	while place != high:
		way[place] = _height[high] - far[place] * steepness
		place = _came_from[place]
	return {"steepness": steepness, "way": way}

## The least that a search gives a set place by way of the places next to it that are not set, as
## [height, the place it comes by].
func _beside(found: PackedFloat64Array, place: int) -> Array:
	var best := INF
	var by := NONE
	var road := _road_of[place]
	if place > _first[road] and _is_set[place - 1] == 0:
		best = found[place - 1] + _allowed[place]
		by = place - 1
	if place + 1 < _first[road + 1] and _is_set[place + 1] == 0 and found[place + 1] + _allowed[place + 1] < best:
		best = found[place + 1] + _allowed[place + 1]
		by = place + 1
	return [best, by]

# --- Grading ---

## The highest line within the caps that is nowhere above the ground, and the lowest that is nowhere below
## it: half way between them lies the one with the shallowest cut and fill. The heights that are set bound it.
## Away from its deepest, a cut or a fill comes back to the ground at half the cap, and so runs about twice as
## long as it must. That is accepted, for the sake of a plain rule.
func _grade() -> void:
	var up := PackedFloat64Array()
	var down := PackedFloat64Array()
	for place in _ground.size():
		var is_source := _counts[place] == 1 and _is_set[place] == 0
		up.append(_ground[place] if is_source else INF)
		down.append(-_ground[place] if is_source else INF)
	var under := _search(up, _every_road())
	var over := _search(down, _every_road())    # upside down
	var most := _search(_set_heights(1.0), _every_road())
	var least := _search(_set_heights(-1.0), _every_road())    # upside down
	for place in _ground.size():
		if _is_set[place] == 1:
			continue
		if under[place] < INF:
			_height[place] = clampf((under[place] - over[place]) / 2.0, -least[place], most[place])
		elif most[place] < INF:    # no ground to go by, so half way between what the set heights allow
			_height[place] = (most[place] - least[place]) / 2.0

## What a search for the bounds of the set heights starts from.
func _set_heights(times: float) -> PackedFloat64Array:
	var out := PackedFloat64Array()
	for place in _height.size():
		out.append(times * _height[place] if _is_set[place] == 1 else INF)
	return out

func _every_road() -> Array:
	return range(_along.size())

## For every place, the least of `from` at any place and what the caps allow from there to it. A place that
## is set keeps what it has in `from`, and no way leads past it. `waiting` holds the roads to start on.
## A road is gone along forward and back, which settles it, and again whenever a road joined to it brings
## one of its places lower.
func _search(from: PackedFloat64Array, waiting: Array) -> PackedFloat64Array:
	var out := from.duplicate()
	while not waiting.is_empty():
		var again := {}
		for road: int in waiting:
			var first := _first[road]
			var last := _first[road + 1] - 1
			for place in range(first + 1, last + 1):
				if out[place - 1] + _allowed[place] < out[place] and _is_set[place] == 0:
					out[place] = out[place - 1] + _allowed[place]
					_came_from[place] = place - 1
			for place in range(last - 1, first - 1, -1):
				if out[place + 1] + _allowed[place + 1] < out[place] and _is_set[place] == 0:
					out[place] = out[place + 1] + _allowed[place + 1]
					_came_from[place] = place + 1
			for place in _joined_on[road]:
				for other: int in _joined[place]:
					if out[place] < out[other] and _is_set[other] == 0:
						out[other] = out[place]
						_came_from[other] = place
						again[_road_of[other]] = true
		waiting = again.keys()
	return out
