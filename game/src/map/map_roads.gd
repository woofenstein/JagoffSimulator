class_name MapRoads
extends RefCounted
## The roads of the game: their lines, where they join, how high they run (MapGrades), and the quickest way
## between two places.
##
## Two roads meet where their lines cross, touch, or run together for a stretch. A meeting is a
## junction when the pair is declared joined in the map file; is nothing when they are declared to
## pass, or when it is on a bridge or in a tunnel; and is otherwise listed by unjoined_crossings().
## An end that stops short of the other road by no more than JOIN_REACH_M counts as a meeting too.
## A trail may meet any road but a parkway or a ramp with nothing declared. That is a level crossing: it is not
## listed, and there is no way from the one to the other there. level_crossings() tells how high each runs there.
## A road is a single line with no way across from one part of it to another, so one that crosses or
## touches itself is listed as well: it has to be split in two in the map file, and the two joined. An
## end that only comes near its own line is not, as the legs of any hairpin do that.
##
## A place on a road is given as metres in the game along its line from the line's first point.

## The kinds that a car may use: every kind but the trail, which is for bikes and people on foot. A drive goes by
## these unless it says otherwise.
const CAR_KINDS: Array[StringName] = [&"parkway", &"ramp", &"boulevard", &"main", &"local", &"steep"]
## The kinds that a bike may use, and someone on foot: every kind but parkways and ramps. A route by these takes each road
## at its cruising speed all the same, so its time on a street is a car's.
const BIKE_KINDS: Array[StringName] = [&"boulevard", &"main", &"local", &"steep", &"trail"]
## A trail that crosses one of these has to go over or under it. Any other it may cross on the level.
const NO_LEVEL_CROSSING: Array[StringName] = [&"parkway", &"ramp"]

## Cruising speed in metres per second. A trail's is the bike's own top speed on the flat, as measured in Stage 1
## (docs/stage1-metrics.md).
const SPEED: Dictionary = {&"parkway": 26.8, &"ramp": 26.8, &"boulevard": 17.9, &"main": 13.0, &"local": 11.2, &"steep": 11.2,
	&"trail": 9.0}
## The steepest slope allowed. A trail's is from the design's calls for round 2 (section 11a).
const CAP_PCT: Dictionary = {&"parkway": 8.0, &"ramp": 8.0, &"boulevard": 10.0, &"main": 15.0, &"local": 25.0, &"steep": 35.0,
	&"trail": 10.0}
## The deepest that a road is meant to be cut into the ground, or filled over it, in metres. No road is held
## to it: deepest_cut() tells how deep one is. A trail's is that of every kind but parkways and ramps (the design,
## section 11a).
const CUT_LIMIT_M: Dictionary = {&"parkway": 10.0, &"ramp": 10.0, &"boulevard": 6.0, &"main": 6.0, &"local": 6.0, &"steep": 6.0,
	&"trail": 6.0}
## The car's own top speed: no route takes less time than its length at this.
const TOP_SPEED := 58.34

## A road that ends this near another meets it.
const JOIN_REACH_M := 15.0
## A place where two roads cross or touch covers an end of either within this of it along the end's road: a junction
## by reach is for a road that stops short of the other, not for one that already crosses it.
const CROSSING_COVERS_M := 2.0 * JOIN_REACH_M
## An anchor joins the nearest road within this.
const ANCHOR_REACH_M := 150.0
## Lines this near each other touch. The same real line, given its points at other places, comes out
## of the warp less than this far off at 99 points of 100. Two roads are as near a place as each other
## when this is all there is between them.
const TOUCH_M := 0.1
## Two roads that touch, and touch again without parting by more than a lane's width, run together between.
const TOGETHER_M := 3.0
## Two places less than this apart are one: of two junctions, on both of the roads.
const SAME_PLACE_M := 1.0
## Two places nearer than this along one road are no meeting of the road with itself when they touch: the
## legs of a very sharp bend touch just beside it. So a loop shorter than this is not found either.
const SHARP_BEND_M := 15.0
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

	## Metres to each point of the line that lies between two places on it.
	func points_between(from_m: float, to_m: float) -> PackedFloat64Array:
		var first := along.bsearch(minf(from_m, to_m), false)
		return along.slice(first, maxi(first, along.bsearch(maxf(from_m, to_m))))

	## Metres to the place nearest `p` of those between two places on the line.
	func nearest_m(p: Vector2, from_m: float, to_m: float) -> float:
		var points := piece(minf(from_m, to_m), maxf(from_m, to_m))
		var walked := minf(from_m, to_m)
		var best := INF
		var best_m := walked
		for i in range(1, points.size()):
			var near := Geometry2D.get_closest_point_to_segment(p, points[i - 1], points[i])
			if p.distance_to(near) < best:
				best = p.distance_to(near)
				best_m = walked + points[i - 1].distance_to(near)
			walked += points[i - 1].distance_to(points[i])
		return best_m

	## The stretches of the road that are on the ground, on no bridge and in no tunnel, in their order along it: each
	## as [metres to its start, metres to its end]. One that is no longer than `least_m` is left out.
	func on_ground(least_m: float = 0.0) -> Array[PackedFloat64Array]:
		var ends := spans.duplicate()
		ends.sort_custom(func(a: PackedFloat64Array, b: PackedFloat64Array) -> bool: return a[0] < b[0])
		ends.append(PackedFloat64Array([length(), length()]))
		var out: Array[PackedFloat64Array] = []
		var from := 0.0
		for span in ends:
			if span[0] > from + least_m:
				out.append(PackedFloat64Array([from, span[0]]))
			from = maxf(from, span[1])
		return out

	## Whether a place is on a bridge or in a tunnel, more than `spare` metres from both its ends.
	func in_span(metres: float, spare: float = 0.0) -> bool:
		for span in spans:
			if metres > span[0] + spare and metres < span[1] - spare:
				return true
		return false

## A place where a route can go from one road to another. Two roads that run together have one at
## every point of either line on the stretch, off bridges and tunnels.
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
var _passes: Array[Dictionary] = []    # {over, under: Road, places: metres along each, count, is_touching}
var _level: Array[Dictionary] = []    # {a, b: Road, places: metres along each}, for each meeting of a level crossing
var _anchor_at: Dictionary = {}    # id of each routable anchor -> Vector2
var _places: Dictionary = {}    # kinds, as bits -> {anchor id: MapGraph.Place, or null when no road is near}
var _graph: MapGraph
var _grades: MapGrades
var _warp: MapWarp

## `data` must have loaded without errors, and `warp` be made from it. Without heights the ground is level, at 0.
static func make(data: MapData, warp: MapWarp, heights: MapHeights) -> MapRoads:
	var out := MapRoads.new()
	out._warp = warp
	for entry in data.roads:
		out._add_road(entry, warp)
	for road in out.roads:
		for i in range(1, road.line.size()):
			for cell in _cells_over(road.line[i - 1], road.line[i]):
				out._cells.get_or_add(cell, []).append(Vector2i(road.index, i))
	out._meet(data.roads)
	out._graph = MapGraph.make(out.roads, out.junctions)
	out._grades = MapGrades.make(out.roads, out.junctions, data, heights)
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

## The road's height at a place along its line.
func height_at(road_id: StringName, metres: float) -> float:
	var road := _road(road_id, "height_at")
	return 0.0 if road == null else _grades.height_at(road, metres)

## How far along the road each place lies at which its height is set: from one to the next it has one slope. They
## are the road's own: do not change them.
func height_places(road_id: StringName) -> PackedFloat64Array:
	var road := _road(road_id, "height_places")
	return PackedFloat64Array() if road == null else _grades.places(road)

## The road's height at 0, 25, 50 ... metres along its line, and at its end.
func profile(road_id: StringName) -> PackedFloat32Array:
	var road := _road(road_id, "profile")
	return PackedFloat32Array() if road == null else _grades.profile(road)

## The steepest slope between neighbouring heights of the profile, in percent. A last piece shorter than
## 25 m is measured over the road's last 25 m, and a road shorter than that from end to end. A slope over the
## cap counts however short it is.
func steepest_pct(road_id: StringName) -> float:
	var road := _road(road_id, "steepest_pct")
	return INF if road == null else _grades.steepest(road)["pct"]

## The same, with the middle of that stretch: {pct: float, at: Vector2, is_short: bool}. `is_short` says that the
## slope is over the cap for less than 25 m, between two heights given in the map file too near each other.
func steepest(road_id: StringName) -> Dictionary:
	var road := _road(road_id, "steepest")
	return {"pct": INF, "at": Vector2.ZERO, "is_short": false} if road == null else _grades.steepest(road)

## Where the road is farthest above or below the ground, bridges, tunnels and places by the water left out:
## {depth_m: float, at: Vector2, is_fill: bool}. `depth_m` is never negative, and 0 without heights.
func deepest_cut(road_id: StringName) -> Dictionary:
	var road := _road(road_id, "deepest_cut")
	return {"depth_m": INF, "at": Vector2.ZERO, "is_fill": false} if road == null else _grades.deepest_cut(road)

## The same for the places that deepest_cut() leaves out for being by the water, against the ground as it is
## drawn there. Bridges, tunnels and places over the water itself are left out. 0 for a road with no such place.
func deepest_by_water(road_id: StringName) -> Dictionary:
	var road := _road(road_id, "deepest_by_water")
	return {"depth_m": INF, "at": Vector2.ZERO, "is_fill": false} if road == null \
		else _grades.deepest_by_water(road, _warp.banks_game(), _warp.islands_game())

## The junctions, interchanges left out, where the two roads are not level with each other, as
## {a, b, at, step_m}: the map file gives them different heights there.
func uneven_junctions() -> Array[Dictionary]:
	return _grades.uneven_junctions(junctions)

func _road(road_id: StringName, asked: String) -> Road:
	if not _index.has(road_id):
		push_error("MapRoads.%s: no road %s" % [asked, road_id])
		return null
	return roads[_index[road_id]]

## The radius of the road's sharpest bend: the least circle through three points in a row, of points
## BEND_STEP_M apart along it. INF for a straight road, and for one with fewer than three points.
func tightest_radius(road_id: StringName) -> float:
	return tightest_curve(road_id)["radius_m"]

## The same, with the middle of the three points: {radius_m: float, at: Vector2}.
func tightest_curve(road_id: StringName) -> Dictionary:
	var points := MapGeo.resample(line(road_id), BEND_STEP_M)
	# A step left over at the end is a short one, on which the same bend would read as tighter than it is.
	if points.size() > 2 and points.size() > floori(roads[_index[road_id]].length() / BEND_STEP_M + 0.001) + 1:
		points.remove_at(points.size() - 1)
	var least := INF
	var at := Vector2.ZERO
	for i in range(2, points.size()):
		var radius := radius_through(points[i - 2], points[i - 1], points[i])
		if radius < least:
			least = radius
			at = points[i - 1]
	return {"radius_m": least, "at": at}

## The road's bends that are tighter than `under_m`, in order along it, as {radius_m: float, at: Vector2, metres:
## float}: of each bend, the place where it is tightest. tightest_curve() looks at one row of points, counted from the
## road's start, and a corner that falls between two of them reads as wider than it is: so a road reads otherwise when
## a point is moved far before the bend. Here the bend is measured from every start a metre apart, as far as
## BEND_STEP_M, and the least counts. Places less than two steps apart are one bend.
func bends(road_id: StringName, under_m: float) -> Array[Dictionary]:
	var road := roads[_index[road_id]]
	var tight: Array[Dictionary] = []
	for start in ceili(BEND_STEP_M):
		if road.length() - start < 2.0 * BEND_STEP_M:
			break
		var points := MapGeo.resample(road.piece(float(start), road.length()), BEND_STEP_M)
		# As in tightest_curve(): the step left over at the end is a short one.
		if points.size() > floori((road.length() - start) / BEND_STEP_M + 0.001) + 1:
			points.remove_at(points.size() - 1)
		for i in range(2, points.size()):
			var radius := radius_through(points[i - 2], points[i - 1], points[i])
			if radius < under_m:
				tight.append({"radius_m": radius, "at": points[i - 1], "metres": start + (i - 1) * BEND_STEP_M})
	tight.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["metres"] < b["metres"])
	var out: Array[Dictionary] = []
	var last_m := -INF
	for found in tight:
		if found["metres"] - last_m >= 2.0 * BEND_STEP_M:
			out.append(found)
		elif found["radius_m"] < out[out.size() - 1]["radius_m"]:
			out[out.size() - 1] = found
		last_m = found["metres"]
	return out

## The tightest of them: {radius_m: float, at: Vector2}, as tightest_curve() gives it.
func tightest_bend(road_id: StringName) -> Dictionary:
	var tightest := {"radius_m": INF, "at": Vector2.ZERO}
	for bend in bends(road_id, STRAIGHT_M):
		if bend["radius_m"] < tightest["radius_m"]:
			tightest = {"radius_m": bend["radius_m"], "at": bend["at"]}
	return tightest

## The radius of the circle through three points in a row, each a step from the last. INF where they lie straight
## enough: on a circle wider than STRAIGHT_M.
static func radius_through(before: Vector2, at: Vector2, after: Vector2) -> float:
	var into := at - before
	var out := after - at
	var turn := absf(into.cross(out))
	var product := into.length() * out.length() * after.distance_to(before)
	if product < 2.0 * turn * STRAIGHT_M:
		return product / (2.0 * turn)
	if into.dot(out) < 0.0:
		return into.length() / 2.0    # straight back: the tightest circle through such steps
	return INF

## The places where two roads meet, by a join or by a pass that the map file declares, as metres along the first.
## A pass that is within a metre of a place already found, along the first road, is that place.
func meetings(road_id: StringName, other_id: StringName) -> PackedFloat64Array:
	var found := _met(road_id, other_id, func(had_m: float, _had_other_m: float, at: Vector2) -> bool: return absf(had_m - at.x) < 1.0)
	var out := PackedFloat64Array()
	for i in range(0, found.size(), 2):
		out.append(found[i])
	return out

## The same places, each as (metres along the first, metres along the other). Here a pass is a place already found
## when the two are within a metre of each other.
func meetings_of_both(road_id: StringName, other_id: StringName) -> PackedVector2Array:
	var found := _met(road_id, other_id, func(had_m: float, had_other_m: float, at: Vector2) -> bool:
		return Vector2(had_m, had_other_m).distance_to(at) < 1.0)
	var out := PackedVector2Array()
	for i in range(0, found.size(), 2):
		out.append(Vector2(found[i], found[i + 1]))
	return out

## The one walk over the junctions and the declared passes of two roads. Each place where they meet is two figures of
## what it gives: the metres along the first road, then those along the other. `is_same` is asked of each pass, with a
## place found before it, whether the two are one.
func _met(road_id: StringName, other_id: StringName, is_same: Callable) -> PackedFloat64Array:
	var road := roads[_index[road_id]]
	var other := roads[_index[other_id]]
	var out := PackedFloat64Array()
	for junction in junctions:
		if junction.a == road and junction.b == other:
			out.append_array([junction.a_m, junction.b_m])
		elif junction.b == road and junction.a == other:
			out.append_array([junction.b_m, junction.a_m])
	for declared in _passes:
		for place: Vector2 in declared["places"]:
			var at := Vector2(-1.0, -1.0)
			if declared["over"] == road and declared["under"] == other:
				at = place
			elif declared["under"] == road and declared["over"] == other:
				at = Vector2(place.y, place.x)
			# One crossing is found once for each piece of line that ends in it.
			var is_new := at.x >= 0.0
			for i in range(0, out.size() if is_new else 0, 2):
				is_new = is_new and not is_same.call(out[i], out[i + 1], at)
			if is_new:
				out.append_array([at.x, at.y])
	return out

## Metres of road of every kind. A stretch that two roads share counts for both.
func length_by_kind() -> Dictionary:
	var out := {}
	for kind: StringName in SPEED:
		out[kind] = 0.0
	for road in roads:
		out[road.kind] += road.length()
	return out

## What the map file leaves open, as {a, b, at}, with `a` before `b` in the file. Where two roads meet with
## neither a join nor a pass declared, and may not cross on the level, `at` is the place, or the first along `a`
## of a stretch they share, or the end that stops short of the other road. Where a join is declared and makes no
## junction, because the two never meet or do so only on a bridge or in a tunnel, `at` is null. Where a road
## crosses or touches itself, `a` and `b` are both that road, and `at` is the place, or an end of a stretch it
## goes over twice. An end that comes near its own road is not listed unless it is within TOUCH_M. No pair is
## listed twice at one place.
func unjoined_crossings() -> Array[Dictionary]:
	return _unjoined

## The passes that the map file declares, in its order, as {over, under: StringName, at: Vector2, over_m, under_m:
## float, places: int, is_touching: bool}. `over` is the road that the file means to go over the other, and `over_m`
## and `under_m` are how high the two run where that leaves least room, or is wrong by most. `at` is that place, of
## as many as `places`. A bridge or a tunnel counts like the rest of the road. Two that never touch are taken where
## they are nearest, and `is_touching` is false; `at` is null when that is more than JOIN_REACH_M. A pair that is
## declared joined as well is left out: there the join holds.
func passes() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for declared in _passes:
		var over: Road = declared["over"]
		var under: Road = declared["under"]
		var found := {"over": over.id, "under": under.id, "at": null, "over_m": 0.0, "under_m": 0.0, "places": declared["count"],
			"is_touching": declared["is_touching"]}
		var least := INF
		for place: Vector2 in declared["places"]:
			var over_m := _grades.height_at(over, place.x)
			var under_m := _grades.height_at(under, place.y)
			if over_m - under_m < least:
				least = over_m - under_m
				found.merge({"at": over.at(place.x), "over_m": over_m, "under_m": under_m}, true)
		out.append(found)
	return out

## The level crossings: the places where a trail and a road meet off bridges and tunnels with neither a join nor a pass
## declared, in the order of unjoined_crossings(), as {trail, road: StringName, at: Vector2, trail_m, road_m: float}.
## `trail_m` and `road_m` are how high the two run there, which nothing holds to one height. Of a stretch that the two
## share it is the place where they differ most. Of two trails, `trail` is the earlier in the map file.
func level_crossings() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for meeting in _level:
		var a: Road = meeting["a"]
		var b: Road = meeting["b"]
		var found := {}
		var most := -1.0
		for place: Vector2 in meeting["places"]:
			var a_m := _grades.height_at(a, place.x)
			var b_m := _grades.height_at(b, place.y)
			if absf(a_m - b_m) > most:
				most = absf(a_m - b_m)
				found = {"trail": a.id, "road": b.id, "at": a.at(place.x), "trail_m": a_m, "road_m": b_m}
				if a.kind != &"trail":
					found.merge({"trail": b.id, "road": a.id, "trail_m": b_m, "road_m": a_m}, true)
		out.append(found)
	return out

## Seconds by the quickest route on roads of these kinds, or of CAR_KINDS when none is given. INF when
## there is none: also when a place is not a routable anchor, or has no such road within ANCHOR_REACH_M.
func drive_time(from: StringName, to: StringName, kinds: Array[StringName] = []) -> float:
	var start := _place(from, kinds)
	var end := _place(to, kinds)
	return INF if start == null or end == null else _graph.time(start, end)

## The line driven on that route, between the places on the roads nearest the two anchors. Empty when
## there is no route. Where a road stops short of the one it joins, the line steps across the gap.
func route(from: StringName, to: StringName, kinds: Array[StringName] = []) -> PackedVector2Array:
	var out := PackedVector2Array()
	for leg in legs(from, to, kinds):
		for p in leg.road.piece(leg.from_m, leg.to_m):
			if out.is_empty() or out[out.size() - 1].distance_to(p) > 0.01:
				out.append(p)
	return out

## Metres of road on that route, gaps not counted. INF when there is no route.
func route_length(from: StringName, to: StringName, kinds: Array[StringName] = []) -> float:
	var driven := legs(from, to, kinds)
	var total := 0.0
	for leg in driven:
		total += absf(leg.to_m - leg.from_m)
	return INF if driven.is_empty() else total

## The same route as the pieces of road it goes along, in order. Empty when there is no route.
func legs(from: StringName, to: StringName, kinds: Array[StringName] = []) -> Array[MapGraph.Leg]:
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
	for entry in entries:
		for other: Dictionary in entry["passes"]:
			var road := roads[_index[entry["id"]]]
			var with := roads[_index[other["with"]]]
			var pair := _pair(road.index, with.index)
			if not joins.has(pair):
				_passes.append(_pass(road, with, other["how"] == &"over", touches.get(pair, PackedVector2Array())))
	var pairs := {}
	pairs.merge(touches)
	pairs.merge(joins)
	pairs.merge(_pairs_near_ends())
	var in_order := pairs.keys()
	in_order.sort()
	for pair: Vector2i in in_order:
		if pair.x == pair.y:
			continue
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
		elif not passes.has(pair) and _may_cross_level(a.kind, b.kind):
			for meeting in meetings:
				_level.append({"a": a, "b": b, "places": meeting})
		elif not passes.has(pair):
			for meeting in meetings:
				_list(a, b, a.at(meeting[0].x))
			for end in _near_ends(a, b, open):
				_list(a, b, end["at"])
	for road in roads:
		var open := PackedVector2Array()
		for touch: Vector2 in touches.get(Vector2i(road.index, road.index), PackedVector2Array()):
			if touch.y - touch.x > SHARP_BEND_M and not road.in_span(touch.x, TOUCH_M) and not road.in_span(touch.y, TOUCH_M):
				open.append(touch)
		for meeting in _meetings(road, road, open):
			_list(road, road, road.at(meeting[0].x))

## Whether two roads of these kinds may meet with nothing declared, as a trail and a street do.
static func _may_cross_level(a: StringName, b: StringName) -> bool:
	return (a == &"trail" or b == &"trail") and not NO_LEVEL_CROSSING.has(a) and not NO_LEVEL_CROSSING.has(b)

## A declared pass, as `_passes` holds it. `touches` are metres along the earlier of the two roads, and the later.
static func _pass(road: Road, with: Road, is_over: bool, touches: PackedVector2Array) -> Dictionary:
	var a := road if road.index < with.index else with
	var b := with if a == road else road
	var places := touches
	var count := _meetings(a, b, touches.duplicate()).size()
	if touches.is_empty():
		places = _nearest_places(a, b)
		count = places.size()
	var over := road if is_over else with
	if over == b:
		places = PackedVector2Array(Array(places).map(func(place: Vector2) -> Vector2: return Vector2(place.y, place.x)))
	return {"over": over, "under": b if over == a else a, "places": places, "count": count, "is_touching": not touches.is_empty()}

## Where two roads that do not touch are nearest each other, as metres along each: one place, or none when that is
## more than JOIN_REACH_M. Two lines that do not cross are nearest at a point of one of them.
static func _nearest_places(a: Road, b: Road) -> PackedVector2Array:
	var least := JOIN_REACH_M
	var out := PackedVector2Array()
	for road: Road in [a, b]:
		var other := b if road == a else a
		for i in road.line.size():
			var gap := MapGeo.distance_to_polyline(road.line[i], other.line)
			if gap <= least:
				least = gap
				var there := other.nearest_m(road.line[i], 0.0, other.length())
				out = PackedVector2Array([Vector2(road.along[i], there) if road == a else Vector2(there, road.along[i])])
	return out

## Lists a place that is left open, unless the pair is listed there already.
func _list(a: Road, b: Road, at: Vector2) -> void:
	for i in range(_unjoined.size() - 1, -1, -1):
		var entry := _unjoined[i]
		if entry["a"] != a.id or entry["b"] != b.id:
			break
		if at.distance_to(entry["at"]) < SAME_PLACE_M:
			return
	_unjoined.append({"a": a.id, "b": b.id, "at": at})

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
## same place may come several times. Keyed by the two roads' indices, the lower first, or twice the
## same for a road and itself.
func _touches() -> Dictionary:
	var out := {}    # Vector2i -> PackedVector2Array
	for cell: Vector2i in _cells:
		var here: Array = _cells[cell]
		for i in here.size():
			for j in range(i + 1, here.size()):
				# A cell holds its stretches in the order of the roads, and of each road in order along it.
				var one: Vector2i = here[i]
				var two: Vector2i = here[j]
				if one.x == two.x and two.y <= one.y + 1:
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

## Junctions at every place where the two touch, and between those at every point of either line, with the
## nearest place on the other. The two may run side by side for hundreds of metres without touching.
func _join_along(a: Road, b: Road, meeting: PackedVector2Array, interchange: bool) -> void:
	var places := meeting.duplicate()
	for i in range(1, meeting.size()):
		var from := meeting[i - 1]
		var to := meeting[i]
		for m in a.points_between(from.x, to.x):
			places.append(Vector2(m, b.nearest_m(a.at(m), from.y, to.y)))
		for m in b.points_between(from.y, to.y):
			places.append(Vector2(a.nearest_m(b.at(m), from.x, to.x), m))
	places.sort()
	var made := PackedVector2Array()
	for place in places:
		if a.in_span(place.x, TOUCH_M) or b.in_span(place.y, TOUCH_M):
			continue
		var known := false
		for i in range(made.size() - 1, -1, -1):
			if place.x - made[i].x >= SAME_PLACE_M:
				break
			known = known or absf(place.y - made[i].y) < SAME_PLACE_M
		if not known:
			_add_junction(a, b, place.x, place.y, interchange)
			made.append(place)

## The ends of either road that come within JOIN_REACH_M of the other where the two do not already meet:
## `known` holds the places where they cross or touch, and one of them within CROSSING_COVERS_M of the end
## along its road covers it. The end nearest the other road goes first, and then covers another end within
## JOIN_REACH_M of it itself. They are given in order along `a`, each with `at`, the end, and where the two
## roads are nearest there, as metres along each.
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
		for i in places.size():
			var apart: float = places[i].x - end["a_m"] if end["of_a"] else places[i].y - end["b_m"]
			covered = covered or absf(apart) <= (CROSSING_COVERS_M if i < known.size() else JOIN_REACH_M)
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

# --- The nearest road ---

## Metres along `road` to its nearest place to `p` that is not on a bridge or in a tunnel, or -1 when
## there is none within `reach`.
func _nearest_on(road: Road, p: Vector2, reach: float) -> float:
	var place := _nearest(p, reach, func(other: Road) -> bool: return other == road)
	return -1.0 if place == null else place.m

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
## `reach`. Of roads as near as each other, to within TOUCH_M, it is on the first.
func _nearest(p: Vector2, reach: float, allowed: Callable) -> MapGraph.Place:
	var may := PackedByteArray()
	for road in roads:
		may.append(int(allowed.call(road)))
	var gaps := {}    # road index -> the least distance to it
	var places := {}    # road index -> metres along it to there
	var least := INF
	for cell in _cells_over(p - Vector2(reach, reach), p + Vector2(reach, reach)):
		for stretch: Vector2i in _cells.get(cell, []):
			if may[stretch.x] == 0:
				continue
			var m := _nearest_in(roads[stretch.x], stretch.y, p)
			if m < 0.0:
				continue
			var gap := p.distance_to(roads[stretch.x].at(m))
			var known: float = gaps.get(stretch.x, INF)
			if gap <= reach and (gap < known or (gap == known and m < places[stretch.x])):
				gaps[stretch.x] = gap
				places[stretch.x] = m
				least = minf(least, gap)
	for road in roads:
		if gaps.has(road.index) and gaps[road.index] <= least + TOUCH_M:
			var place := MapGraph.Place.new()
			place.road = road
			place.m = places[road.index]
			return place
	return null

## Metres along a road to the place nearest `p` on the stretch from its point i - 1 to its point i. Of a
## bridge or a tunnel only the ends count, and -1 is for a stretch with neither.
static func _nearest_in(road: Road, i: int, p: Vector2) -> float:
	var from := road.line[i - 1]
	if not road.in_span((road.along[i - 1] + road.along[i]) / 2.0):
		return road.along[i - 1] + from.distance_to(Geometry2D.get_closest_point_to_segment(p, from, road.line[i]))
	var best := INF
	var best_m := -1.0
	for k: int in [i - 1, i]:
		if not road.in_span(road.along[k]) and p.distance_to(road.line[k]) < best:
			best = p.distance_to(road.line[k])
			best_m = road.along[k]
	return best_m
