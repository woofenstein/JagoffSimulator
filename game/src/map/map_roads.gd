class_name MapRoads
extends RefCounted
## The roads of the game: their lines, where they join, and the quickest way between two places.
##
## Two roads meet where their lines cross, touch, or run together for a stretch. A meeting is a
## junction when the pair is declared joined in the map file; is nothing when they are declared to
## pass, or when it is on a bridge or in a tunnel; and is otherwise listed by unjoined_crossings().
## An end that stops short of the other road by no more than JOIN_REACH_M counts as a meeting too.
##
## A place on a road is given as metres in the game along its line from the line's first point.

## Cruising speed in metres per second.
const SPEED: Dictionary = {&"parkway": 26.8, &"ramp": 26.8, &"boulevard": 17.9, &"main": 13.0, &"local": 11.2, &"steep": 11.2}
## The steepest slope allowed.
const CAP_PCT: Dictionary = {&"parkway": 8.0, &"ramp": 8.0, &"boulevard": 10.0, &"main": 15.0, &"local": 25.0, &"steep": 35.0}
## The car's own top speed: no route takes less time than its length at this.
const TOP_SPEED := 58.34

## A road that ends this near another meets it.
const JOIN_REACH_M := 15.0
## An anchor joins the nearest road within this.
const ANCHOR_REACH_M := 150.0
## Lines this near each other touch. The same real line, given its points at other places, comes out
## of the warp less than this far off at 99 points of 100.
const TOUCH_M := 0.1
## Two roads that touch, and touch again without parting by more than a lane's width, run together between.
const TOGETHER_M := 3.0
## Along a shared stretch, junctions are no nearer each other than this.
const SAME_PLACE_M := 1.0
## Bends are measured on points this far apart. A circle wider than STRAIGHT_M is no bend.
const BEND_STEP_M := 25.0
const STRAIGHT_M := 10000.0
const CELL_M := 30.0

## One road in the game.
class Road:
	var index: int    # in `roads`
	var id: StringName
	var kind: StringName
	var line: PackedVector2Array
	var along: PackedFloat64Array       # metres to each point of `line`
	var vertex_m: PackedFloat64Array    # metres to each of the road's points_real
	var spans: Array[PackedFloat64Array] = []    # for each of the road's spans, metres to its two ends

	func length() -> float:
		return along[along.size() - 1]

	func at(metres: float) -> Vector2:
		var i := clampi(along.bsearch(metres), 1, line.size() - 1)
		var step := along[i] - along[i - 1]
		return line[i - 1].lerp(line[i], clampf((metres - along[i - 1]) / step, 0.0, 1.0)) if step > 0.0 else line[i]

	## The line from one place on it to another, either way.
	func piece(from_m: float, to_m: float) -> PackedVector2Array:
		var last := maxf(from_m, to_m)
		var out := PackedVector2Array([at(minf(from_m, to_m))])
		var i := along.bsearch(minf(from_m, to_m), false)
		while i < along.size() and along[i] < last:
			out.append(line[i])
			i += 1
		out.append(at(last))
		if from_m > to_m:
			out.reverse()
		return out

	## Whether a place is on a bridge or in a tunnel, more than `spare` metres from both its ends.
	func in_span(metres: float, spare: float = 0.0) -> bool:
		for span in spans:
			if metres > span[0] + spare and metres < span[1] - spare:
				return true
		return false

## A place where a route can go from one road to another. Two roads that run together have one at
## every point of their lines on the stretch; every other junction stands alone.
class Junction:
	var a: Road    # the earlier of the two in `roads`
	var b: Road
	var a_m: float    # where it is on each. The two places are up to JOIN_REACH_M apart.
	var b_m: float
	var interchange: bool

## In the order of the map file, as are the pairs of `junctions`.
var roads: Array[Road] = []
var junctions: Array[Junction] = []

var _index: Dictionary = {}    # road id -> index
var _cells: Dictionary = {}    # Vector2i -> Array[Vector2i] of (road index, i) for the stretch from point i - 1 to point i
var _unjoined: Array[Dictionary] = []
var _anchor_at: Dictionary = {}    # id of each routable anchor -> Vector2
var _places: Dictionary = {}    # kinds, as bits -> {anchor id: MapGraph.Place, or null when no road is near}
var _graph: MapGraph

## `data` must have loaded without errors, and `warp` be made from it.
static func make(data: MapData, warp: MapWarp) -> MapRoads:
	var out := MapRoads.new()
	for entry in data.roads:
		out._add_road(entry, warp)
	for road in out.roads:
		for i in range(1, road.line.size()):
			for cell in _cells_over(road.line[i - 1], road.line[i]):
				out._cells.get_or_add(cell, []).append(Vector2i(road.index, i))
	out._meet(data.roads)
	out._graph = MapGraph.make(out.roads, out.junctions)
	for id: StringName in data.anchors:
		if data.anchors[id]["routable"]:
			out._anchor_at[id] = warp.to_game(data.real_of(id))
	return out

## The road's line in the game.
func line(road_id: StringName) -> PackedVector2Array:
	if not _index.has(road_id):
		push_error("MapRoads.line: no road %s" % road_id)
		return PackedVector2Array()
	return roads[_index[road_id]].line

## The radius of the road's sharpest bend: the least circle through three points in a row, of points
## BEND_STEP_M apart along it. INF for a straight road, and for one with fewer than three points.
func tightest_radius(road_id: StringName) -> float:
	var points := MapGeo.resample(line(road_id), BEND_STEP_M)
	# A step left over at the end is a short one, on which the same bend would read as tighter than it is.
	if points.size() > 2 and points.size() > floori(roads[_index[road_id]].length() / BEND_STEP_M + 0.001) + 1:
		points.remove_at(points.size() - 1)
	var least := INF
	for i in range(2, points.size()):
		var into := points[i - 1] - points[i - 2]
		var out := points[i] - points[i - 1]
		var turn := absf(into.cross(out))
		var product := into.length() * out.length() * points[i].distance_to(points[i - 2])
		if product < 2.0 * turn * STRAIGHT_M:
			least = minf(least, product / (2.0 * turn))
		elif into.dot(out) < 0.0:
			least = minf(least, into.length() / 2.0)    # straight back: the tightest circle through such steps
	return least

## Metres of road of every kind. A stretch that two roads share counts for both.
func length_by_kind() -> Dictionary:
	var out := {}
	for kind: StringName in SPEED:
		out[kind] = 0.0
	for road in roads:
		out[road.kind] += road.length()
	return out

## What the map file leaves open, as {a, b, at}, with `a` before `b` in the file. Where two roads meet
## with neither a join nor a pass declared, `at` is the place, or the first along `a` of a stretch they
## share, or the end that stops short of the other road. Where a join is declared and makes no junction,
## because the two never meet or do so only on a bridge or in a tunnel, `at` is null.
func unjoined_crossings() -> Array[Dictionary]:
	return _unjoined

## Seconds by the quickest route on roads of these kinds, or of any kind when none is given. INF when
## there is none: also when a place is not a routable anchor, or has no such road within ANCHOR_REACH_M.
func drive_time(from: StringName, to: StringName, kinds: Array[StringName] = []) -> float:
	var start := _place(from, kinds)
	var end := _place(to, kinds)
	return INF if start == null or end == null else _graph.time(start, end)

## The line driven on that route, between the places on the roads nearest the two anchors. Empty when
## there is no route. Where a road stops short of the one it joins, the line steps across the gap.
func route(from: StringName, to: StringName, kinds: Array[StringName] = []) -> PackedVector2Array:
	var out := PackedVector2Array()
	for leg in _legs(from, to, kinds):
		for p in leg.road.piece(leg.from_m, leg.to_m):
			if out.is_empty() or out[out.size() - 1].distance_to(p) > 0.01:
				out.append(p)
	return out

## Metres of road on that route, gaps not counted. INF when there is no route.
func route_length(from: StringName, to: StringName, kinds: Array[StringName] = []) -> float:
	var legs := _legs(from, to, kinds)
	var total := 0.0
	for leg in legs:
		total += absf(leg.to_m - leg.from_m)
	return INF if legs.is_empty() else total

func _legs(from: StringName, to: StringName, kinds: Array[StringName]) -> Array[MapGraph.Leg]:
	var start := _place(from, kinds)
	var end := _place(to, kinds)
	if start == null or end == null:
		return []
	return _graph.legs(start, end)

# --- Lines ---

func _add_road(entry: Dictionary, warp: MapWarp) -> void:
	var road := Road.new()
	road.index = roads.size()
	road.id = entry["id"]
	road.kind = entry["kind"]
	var real: PackedVector2Array = entry["points_real"]
	# One stretch at a time, so as to know where the road's own points land.
	road.line = warp.line_to_game(real.slice(0, 1))
	road.along = PackedFloat64Array([0.0])
	road.vertex_m = PackedFloat64Array([0.0])
	for i in range(1, real.size()):
		for p in warp.line_to_game(real.slice(i - 1, i + 1)).slice(1):
			road.along.append(road.length() + road.line[road.line.size() - 1].distance_to(p))
			road.line.append(p)
		road.vertex_m.append(road.length())
	for span: Dictionary in entry["spans"]:
		road.spans.append(PackedFloat64Array([road.vertex_m[span["from"]], road.vertex_m[span["to"]]]))
	_index[road.id] = road.index
	roads.append(road)

## The cells of the grid that a box round two places reaches, with TOUCH_M to spare.
static func _cells_over(p: Vector2, q: Vector2) -> Array[Vector2i]:
	var low := Vector2i(((p.min(q) - Vector2(TOUCH_M, TOUCH_M)) / CELL_M).floor())
	var high := Vector2i(((p.max(q) + Vector2(TOUCH_M, TOUCH_M)) / CELL_M).floor())
	var out: Array[Vector2i] = []
	for x in range(low.x, high.x + 1):
		for y in range(low.y, high.y + 1):
			out.append(Vector2i(x, y))
	return out

# --- Meetings ---

func _meet(entries: Array[Dictionary]) -> void:
	var joins := {}    # the indices of two roads, the lower first -> whether it is an interchange
	var passes := {}
	for entry in entries:
		for join: Dictionary in entry["joins"]:
			joins[_pair(_index[entry["id"]], _index[join["with"]])] = join["interchange"]
		for other: Dictionary in entry["passes"]:
			passes[_pair(_index[entry["id"]], _index[other["with"]])] = true
	var touches := _touches()
	var pairs := {}
	pairs.merge(touches)
	pairs.merge(joins)
	pairs.merge(_pairs_near_ends())
	var in_order := pairs.keys()
	in_order.sort()
	for pair: Vector2i in in_order:
		var a := roads[pair.x]
		var b := roads[pair.y]
		var open := PackedVector2Array()    # the touches not on a bridge or in a tunnel
		for touch: Vector2 in touches.get(pair, PackedVector2Array()):
			if not a.in_span(touch.x, TOUCH_M) and not b.in_span(touch.y, TOUCH_M):
				open.append(touch)
		var meetings := _meetings(a, b, open)
		if joins.has(pair):
			var before := junctions.size()
			for meeting in meetings:
				_join_along(a, b, meeting, joins[pair])
			for end in _near_ends(a, b, open):
				_add_junction(a, b, end["a_m"], end["b_m"], joins[pair])
			if junctions.size() == before:
				_unjoined.append({"a": a.id, "b": b.id, "at": null})
		elif not passes.has(pair):
			for meeting in meetings:
				_unjoined.append({"a": a.id, "b": b.id, "at": a.at(meeting[0].x)})
			for end in _near_ends(a, b, open):
				_unjoined.append({"a": a.id, "b": b.id, "at": end["at"]})

## The pairs that _near_ends() need look at, keyed like _touches(): those with a stretch of one road in
## a cell that is near an end of the other.
func _pairs_near_ends() -> Dictionary:
	var out := {}
	var reach := Vector2(JOIN_REACH_M, JOIN_REACH_M)
	for road in roads:
		for end: Vector2 in [road.line[0], road.line[road.line.size() - 1]]:
			for cell in _cells_over(end - reach, end + reach):
				for stretch: Vector2i in _cells.get(cell, []):
					if stretch.x != road.index:
						out[_pair(stretch.x, road.index)] = true
	return out

static func _pair(i: int, j: int) -> Vector2i:
	return Vector2i(mini(i, j), maxi(i, j))

## Every place where two roads cross, or a point of one lies on the other, as metres along each. The
## same place may come several times. Keyed by the two roads' indices, the lower first.
func _touches() -> Dictionary:
	var out := {}    # Vector2i -> PackedVector2Array
	for cell: Vector2i in _cells:
		var here: Array = _cells[cell]
		for i in here.size():
			for j in range(i + 1, here.size()):
				# A cell holds its stretches in the order of the roads.
				var one: Vector2i = here[i]
				var two: Vector2i = here[j]
				if one.x == two.x:
					continue
				var found := _touches_of(roads[one.x], one.y, roads[two.x], two.y)
				if not found.is_empty():
					var pair := Vector2i(one.x, two.x)
					var so_far: PackedVector2Array = out.get(pair, PackedVector2Array())
					so_far.append_array(found)
					out[pair] = so_far
	return out

static func _touches_of(a: Road, i: int, b: Road, j: int) -> PackedVector2Array:
	var a1 := a.line[i - 1]
	var a2 := a.line[i]
	var b1 := b.line[j - 1]
	var b2 := b.line[j]
	var out := PackedVector2Array()
	var crossing: Variant = MapGeo.segment_crossing(a1, a2, b1, b2)
	if crossing != null:
		out.append(Vector2(a.along[i - 1] + a1.distance_to(crossing), b.along[j - 1] + b1.distance_to(crossing)))
	for k: int in [i - 1, i]:
		var on_b := Geometry2D.get_closest_point_to_segment(a.line[k], b1, b2)
		if on_b.distance_to(a.line[k]) <= TOUCH_M:
			out.append(Vector2(a.along[k], b.along[j - 1] + b1.distance_to(on_b)))
	for k: int in [j - 1, j]:
		var on_a := Geometry2D.get_closest_point_to_segment(b.line[k], a1, a2)
		if on_a.distance_to(b.line[k]) <= TOUCH_M:
			out.append(Vector2(a.along[i - 1] + a1.distance_to(on_a), b.along[k]))
	return out

## Sorts the places where two roads touch into meetings, in the order they come on `a`. Places between
## which the two never part are one meeting: a crossing found by several stretches, or a shared stretch.
static func _meetings(a: Road, b: Road, touches: PackedVector2Array) -> Array[PackedVector2Array]:
	var out: Array[PackedVector2Array] = []
	touches.sort()
	for touch in touches:
		var known := false
		for k in range(out.size() - 1, -1, -1):
			if _run_together(a, b, out[k][out[k].size() - 1], touch):
				out[k].append(touch)
				known = true
				break
		if not known:
			out.append(PackedVector2Array([touch]))
	return out

## Whether two roads stay within TOGETHER_M of each other from one place where they touch to another.
static func _run_together(a: Road, b: Road, from: Vector2, to: Vector2) -> bool:
	var on_a := a.piece(from.x, to.x)
	var on_b := b.piece(from.y, to.y)
	for p in on_a:
		if MapGeo.distance_to_polyline(p, on_b) > TOGETHER_M:
			return false
	for p in on_b:
		if MapGeo.distance_to_polyline(p, on_a) > TOGETHER_M:
			return false
	return true

## A junction where the meeting begins, and one at each point after it on a shared stretch.
func _join_along(a: Road, b: Road, meeting: PackedVector2Array, interchange: bool) -> void:
	var last := -INF
	for touch in meeting:
		if touch.x - last >= SAME_PLACE_M:
			_add_junction(a, b, touch.x, touch.y, interchange)
			last = touch.x

## The ends of either road that come within JOIN_REACH_M of the other where the two do not already meet:
## `known` holds the places where they do, and one of them within JOIN_REACH_M of the end along its road
## covers it. The end nearest the other road goes first, and is then a known place itself. They are
## given in order along `a`, each with `at`, the end, and where the two roads are nearest there, as
## metres along each.
func _near_ends(a: Road, b: Road, known: PackedVector2Array) -> Array[Dictionary]:
	var ends: Array[Dictionary] = []
	for road: Road in [a, b]:
		for end: float in [0.0, road.length()]:
			var other := b if road == a else a
			var there := _nearest_on(other, road.at(end), JOIN_REACH_M)
			if there >= 0.0:
				ends.append({"order": ends.size(), "gap": road.at(end).distance_to(other.at(there)), "of_a": road == a,
					"at": road.at(end), "a_m": end if road == a else there, "b_m": there if road == a else end})
	ends.sort_custom(func(e: Dictionary, f: Dictionary) -> bool:
		return e["gap"] < f["gap"] or (e["gap"] == f["gap"] and e["order"] < f["order"]))
	var places := known.duplicate()
	var out: Array[Dictionary] = []
	for end in ends:
		var covered := false
		for place in places:
			var apart: float = place.x - end["a_m"] if end["of_a"] else place.y - end["b_m"]
			covered = covered or absf(apart) <= JOIN_REACH_M
		if not covered:
			out.append(end)
			places.append(Vector2(end["a_m"], end["b_m"]))
	out.sort_custom(func(e: Dictionary, f: Dictionary) -> bool: return e["a_m"] < f["a_m"])
	return out

func _add_junction(a: Road, b: Road, a_m: float, b_m: float, interchange: bool) -> void:
	var junction := Junction.new()
	junction.a = a
	junction.b = b
	junction.a_m = a_m
	junction.b_m = b_m
	junction.interchange = interchange
	junctions.append(junction)

## Metres along `road` to its nearest place to `p` that is not on a bridge or in a tunnel, or -1 when
## there is none within `reach`.
func _nearest_on(road: Road, p: Vector2, reach: float) -> float:
	var place := _nearest(p, reach, func(other: Road) -> bool: return other == road)
	return -1.0 if place == null else place.m

# --- Anchors ---

## Where an anchor joins the roads of these kinds, or null.
func _place(anchor: StringName, kinds: Array[StringName]) -> MapGraph.Place:
	if not _anchor_at.has(anchor):
		return null
	var bits := MapGraph.kind_bits(kinds)
	var known: Dictionary = _places.get_or_add(bits, {})
	if not known.has(anchor):
		var place := _nearest(_anchor_at[anchor], ANCHOR_REACH_M, func(road: Road) -> bool: return bits & MapGraph.kind_bits([road.kind]) != 0)
		if place != null:
			place.kinds = bits
		known[anchor] = place
	return known[anchor]

## The nearest place to `p` on the roads that `allowed` lets through, or null when there is none within
## `reach`. Of a bridge or a tunnel only the ends count. Of two as near, the one on the earlier road.
func _nearest(p: Vector2, reach: float, allowed: Callable) -> MapGraph.Place:
	var may := PackedByteArray()
	for road in roads:
		may.append(int(allowed.call(road)))
	var best := reach
	var on := Vector2i(-1, -1)
	var best_m := 0.0
	for cell in _cells_over(p - Vector2(reach, reach), p + Vector2(reach, reach)):
		for stretch: Vector2i in _cells.get(cell, []):
			if may[stretch.x] == 0:
				continue
			var road := roads[stretch.x]
			var from := road.line[stretch.y - 1]
			var near := Geometry2D.get_closest_point_to_segment(p, from, road.line[stretch.y])
			var near_m := road.along[stretch.y - 1] + from.distance_to(near)
			var gap := p.distance_to(near)
			if road.in_span((road.along[stretch.y - 1] + road.along[stretch.y]) / 2.0):
				gap = INF
				for i: int in [stretch.y - 1, stretch.y]:
					if not road.in_span(road.along[i]) and p.distance_to(road.line[i]) < gap:
						gap = p.distance_to(road.line[i])
						near_m = road.along[i]
			if gap < best or (gap == best and (on.x < 0 or stretch < on)):
				best = gap
				best_m = near_m
				on = stretch
	if on.x < 0:
		return null
	var place := MapGraph.Place.new()
	place.road = roads[on.x]
	place.m = best_m
	return place
