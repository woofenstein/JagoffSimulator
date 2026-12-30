extends RefCounted
## The way a car drives over the roads of a built map and its side streets together. MapRoads.drive_time() knows only
## the roads of the map file: this is for the tests that ask whether a street leads where the owner said it does.

## A place is on the road or street nearest to it, no farther from it than this.
const REACH_M := 15.0
## A line on which no more than this is driven is only touched on the way over a junction of three lines.
const TOUCHED_M := 0.1

## The shortest way in metres from one place of the game to another, as the ids of the roads and streets it takes, in
## order. It goes from line to line only at their joins, on roads for cars and streets of kind local: steps, paths and
## trails are no way for a car. Empty when there is none, or when a place is near no road or street.
static func street_way(built: BuiltMap, from: Vector2, to: Vector2) -> PackedStringArray:
	return Streets.new(built).way(from, to)

## The roads and streets of a built map as one network. Made once, it can be asked for many ways.
class Streets:
	var _lines: Array[MapRoads.Road] = []
	var _graph: MapGraph

	func _init(built: BuiltMap) -> void:
		var line_of_road := {}      # the id of a road -> its line
		var line_of_street := {}    # the index of a street -> its line
		for road in built.roads.roads:
			if MapRoads.CAR_KINDS.has(road.kind):
				line_of_road[road.id] = _line(_lines, road.id, road.line)
		for i in built.streets.streets.size():
			if built.streets.streets[i].kind == &"local":
				line_of_street[i] = _line(_lines, built.streets.streets[i].id, built.streets.streets[i].line)
		var joins: Array[MapRoads.Junction] = []
		for junction in built.roads.junctions:
			if line_of_road.has(junction.a.id) and line_of_road.has(junction.b.id):
				_join(joins, line_of_road[junction.a.id], junction.a_m, line_of_road[junction.b.id], junction.b_m)
		for join in built.streets.joins:
			var other: MapRoads.Road = line_of_road.get(join.with_road) if join.with_road != &"" else line_of_street.get(join.with_street)
			if line_of_street.has(join.street) and other != null:
				_join(joins, line_of_street[join.street], join.street_m, other, join.with_m)
		_graph = MapGraph.make(_lines, joins)

	## What street_way() gives.
	func way(from: Vector2, to: Vector2) -> PackedStringArray:
		var start := _place(_lines, from)
		var end := _place(_lines, to)
		var out := PackedStringArray()
		if start == null or end == null:
			return out
		for leg in _graph.legs(start, end):
			if absf(leg.to_m - leg.from_m) > TOUCHED_M:
				out.append(String(leg.road.id))
		return out

	## The metres of that way, or INF when there is none.
	func metres(from: Vector2, to: Vector2) -> float:
		var start := _place(_lines, from)
		var end := _place(_lines, to)
		return INF if start == null or end == null else _graph.time(start, end) * MapRoads.SPEED[&"local"]

	## Every line is given one kind, so that the quickest way over them is the shortest.
	static func _line(lines: Array[MapRoads.Road], id: StringName, points: PackedVector2Array) -> MapRoads.Road:
		var line := MapRoads.Road.new()
		line.index = lines.size()
		line.id = id
		line.kind = &"local"
		line.line = points
		line.along = PackedFloat64Array([0.0])
		for i in range(1, points.size()):
			line.along.append(line.along[i - 1] + points[i - 1].distance_to(points[i]))
		lines.append(line)
		return line

	static func _join(joins: Array[MapRoads.Junction], a: MapRoads.Road, a_m: float, b: MapRoads.Road, b_m: float) -> void:
		var join := MapRoads.Junction.new()
		join.a = a
		join.a_m = a_m
		join.b = b
		join.b_m = b_m
		joins.append(join)

	static func _place(lines: Array[MapRoads.Road], at: Vector2) -> MapGraph.Place:
		var best: MapRoads.Road = null
		var least := REACH_M
		for line in lines:
			var apart := MapGeo.distance_to_polyline(at, line.line)
			if apart <= least:
				least = apart
				best = line
		if best == null:
			return null
		var place := MapGraph.Place.new()
		place.road = best
		place.m = MapStreets.metres_on(best.line, at)
		place.kinds = MapGraph.kind_bits([&"local"])
		return place
