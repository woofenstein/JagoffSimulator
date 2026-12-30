extends GutTest
## Road lines, junctions, crossings and routes.
## The made-up maps are worked out in game metres: their warp halves everything, everywhere, so a place
## is written into the file at twice its distance from the origin.

const SMALL := "res://test/fixtures/map_small"
const REAL := "res://data/map/reference"
const LAT := 40.0
const LON := -80.0
const REAL_LAT := 40.441559    # the tip of the Point
const REAL_LON := -80.013367
const HALF: Dictionary = {"centre_radius_real_m": 100000.0, "centre_factor": 0.5, "city_factor": 0.5,
	"sectors": [{"bearing_deg": 0.0, "city_radius_real_m": 100000.0, "outer_factor": 0.5}]}
## The file holds millionths of a degree, which is a tenth of a metre, and half that in the game.
const NEAR := 0.1

var _small: MapRoads
var _small_data: MapData
var _small_warp: MapWarp

func before_all() -> void:
	var ref := MapReference.load_from(SMALL + "/reference")
	_small_data = MapData.load_from(SMALL, ref)
	assert_eq(_small_data.errors, PackedStringArray())
	_small_warp = MapWarp.make(_small_data, ref)
	_small = MapRoads.make(_small_data, _small_warp, null)

# --- Building a map in the test ---

func _ll(game: Vector2) -> Array:
	var p := game * 2.0
	return [snappedf(LAT - rad_to_deg(p.y / MapGeo.EARTH_RADIUS_M), 0.000001),
		snappedf(LON + rad_to_deg(p.x / (MapGeo.EARTH_RADIUS_M * cos(deg_to_rad(LAT)))), 0.000001)]

## `points` are x, y, x, y in game metres. `more` holds joins, passes and spans.
func _road(id: String, kind: String, points: Array, more: Dictionary = {}) -> Dictionary:
	var line := []
	for i in range(0, points.size(), 2):
		line.append(_ll(Vector2(points[i], points[i + 1])))
	return {"id": id, "name": id, "kind": kind, "source": "hand: made up for the test", "lanes_each_way": 1,
		"points_real": line}.merged(more)

func _join(with: String, interchange: bool = false) -> Dictionary:
	return {"joins": [{"with": with, "interchange": interchange}]}

func _passing(with: String) -> Dictionary:
	return {"passes": [{"with": with, "how": "over"}]}

func _span(from: int, to: int, kind: String = "bridge") -> Dictionary:
	return {"spans": [{"kind": kind, "from": from, "to": to, "link": "link"}]}

## `places` maps an anchor's id to where it is in the game.
func _roads(roads: Array, places: Dictionary = {}) -> MapRoads:
	var anchors := []
	for id: String in places:
		anchors.append({"id": id, "name": id, "kind": "landmark", "ref": "hand", "real": _ll(places[id]),
			"height_real_m": 200.0, "source": "hand: made up for the test", "routable": true})
	var ref := MapReference.from_tables({})
	var data := MapData.from_tables({"map": {
		"origin": {"lat": LAT, "lon": LON, "source": "made up for the test"},
		"river_level_real_m": 200.0, "condense": HALF.duplicate(true), "anchors": anchors, "required_places": [], "targets": [],
		"links": [{"id": "link", "name": "Link", "kind": "bridge", "road": roads[0]["id"]}], "exceptions": []},
		"roads": roads}, ref)
	assert_eq(data.errors, PackedStringArray())
	return MapRoads.make(data, MapWarp.make(data, ref), null)

## The places listed for one pair.
func _pair_places(roads: MapRoads, a: StringName, b: StringName) -> Array:
	return roads.unjoined_crossings().filter(func(e: Dictionary) -> bool: return e["a"] == a and e["b"] == b) \
		.map(func(e: Dictionary) -> Variant: return e["at"])

## Asserts that the listed crossings are these places, in this order.
func _assert_listed(roads: MapRoads, places: Array[Vector2], within: float = NEAR) -> void:
	var listed := roads.unjoined_crossings()
	assert_eq(listed.size(), places.size(), str(listed))
	for i in mini(listed.size(), places.size()):
		assert_not_null(listed[i]["at"])
		if listed[i]["at"] != null:
			assert_lt(places[i].distance_to(listed[i]["at"]), within, str(listed[i]))

# --- Lines ---

func test_a_line_is_the_road_in_the_game_and_knows_where_its_own_points_fall() -> void:
	var roads := _roads([_road("a", "main", [0, 0, 100, 0, 100, 40, 160, 40], _span(1, 2))])
	var line := roads.line(&"a")
	assert_lt(line[0].distance_to(Vector2.ZERO), NEAR)
	assert_lt(line[line.size() - 1].distance_to(Vector2(160.0, 40.0)), NEAR)
	assert_almost_eq(MapGeo.polyline_length(line), 200.0, NEAR * 2.0)
	var road := roads.roads[0]
	assert_eq(road.vertex_m.size(), 4)
	var expected: Array[float] = [0.0, 100.0, 140.0, 200.0]
	for i in 4:
		assert_almost_eq(road.vertex_m[i], expected[i], NEAR * 2.0)
	assert_eq(road.spans.size(), 1)
	assert_eq(road.spans[0], PackedFloat64Array([road.vertex_m[1], road.vertex_m[2]]))

func test_a_line_is_the_warps_own() -> void:
	for road in _small_data.roads:
		assert_eq(_small.line(road["id"]), _small_warp.line_to_game(road["points_real"]), str(road["id"]))
	for road in _small.roads:
		var real: PackedVector2Array = _small_data.roads[_small.roads.find(road)]["points_real"]
		for i in real.size():
			assert_lt(road.at(road.vertex_m[i]).distance_to(_small_warp.to_game(real[i])), 0.001)

func test_length_by_kind_adds_up_to_the_total() -> void:
	var total := 0.0
	var mains := 0.0
	for road in _small_data.roads:
		var length := MapGeo.polyline_length(_small.line(road["id"]))
		total += length
		if road["kind"] == &"main":
			mains += length
	var by_kind := _small.length_by_kind()
	assert_eq(by_kind.size(), MapData.ROAD_KINDS.size(), "every kind is there")
	assert_almost_eq(by_kind[&"main"], mains, 0.01)
	assert_eq(by_kind[&"steep"], 0.0)
	var sum := 0.0
	for kind: StringName in by_kind:
		sum += by_kind[kind]
	assert_almost_eq(sum, total, 0.01)

func test_speeds_and_caps_are_those_of_the_plan() -> void:
	assert_eq(MapRoads.SPEED, {&"parkway": 26.8, &"ramp": 26.8, &"boulevard": 17.9, &"main": 13.0, &"local": 11.2, &"steep": 11.2,
		&"trail": 9.0})
	assert_eq(MapRoads.CAP_PCT, {&"parkway": 8.0, &"ramp": 8.0, &"boulevard": 10.0, &"main": 15.0, &"local": 25.0, &"steep": 35.0,
		&"trail": 10.0})
	assert_eq(MapRoads.TOP_SPEED, 58.34)

# --- The tightest bend ---

func _arc(radius: float, degrees: float, step_deg: float) -> Array:
	var out := []
	for i in roundi(degrees / step_deg) + 1:
		var p := Vector2.from_angle(deg_to_rad(i * step_deg)) * radius
		out.append_array([p.x, p.y])
	return out

func test_tightest_radius_of_a_quarter_circle_of_radius_80_is_80() -> void:
	assert_almost_eq(_roads([_road("a", "main", _arc(80.0, 90.0, 5.0))]).tightest_radius(&"a"), 80.0, 4.0)

func test_the_place_of_the_tightest_bend_is_given() -> void:
	# A corner of 20 degrees at x 200, and a right angle at x 600.
	var curve := _roads([_road("a", "main", [0, 0, 200, 0, 600, 145, 455, 545])]).tightest_curve(&"a")
	assert_almost_eq(curve["at"].distance_to(Vector2(600.0, 145.0)), 0.0, 25.0)
	assert_eq(curve["radius_m"], _roads([_road("a", "main", [0, 0, 200, 0, 600, 145, 455, 545])]).tightest_radius(&"a"))

func test_a_short_last_stretch_does_not_make_a_bend_tighter() -> void:
	# Arcs of 52 to 77 m: two or three whole steps, and from 2 to 23 m left over.
	for degrees: float in [37.0, 40.0, 45.0, 52.0, 55.0]:
		assert_almost_eq(_roads([_road("a", "main", _arc(80.0, degrees, 0.5))]).tightest_radius(&"a"), 80.0, 4.0, str(degrees))

## One corner of 30 degrees, 40 m along: the row of points that tightest_curve() looks at has it between two of them,
## and reads it as a bend of about 90 m. Measured from every start it is one of 48 m, as wide as a corner reads when a
## point falls on it: 25 / (2 sin 15).
func test_a_corner_between_two_points_is_as_tight_from_every_start_as_one_on_a_point() -> void:
	var turn := deg_to_rad(30.0)
	var corner := func(at_m: float) -> MapRoads:
		return _roads([_road("a", "parkway", [0, 0, at_m, 0, at_m + 300.0 * cos(turn), 300.0 * sin(turn)])])
	var on_a_point: MapRoads = corner.call(50.0)
	var between: MapRoads = corner.call(40.0)
	assert_almost_eq(on_a_point.tightest_radius(&"a"), 25.0 / (2.0 * sin(turn / 2.0)), 1.0)
	assert_gt(between.tightest_radius(&"a"), 75.0, "the corner falls between two points")
	for roads: MapRoads in [on_a_point, between]:
		assert_almost_eq(roads.tightest_bend(&"a")["radius_m"], 25.0 / (2.0 * sin(turn / 2.0)), 1.0)
		var bends := roads.bends(&"a", 80.0)
		assert_eq(bends.size(), 1, "one corner is one bend")
	assert_lt(between.bends(&"a", 80.0)[0]["at"].distance_to(Vector2(40, 0)), 2.0, "where the corner is")

func test_the_bends_of_a_road_are_listed_in_order_each_once_and_only_those_under_the_radius() -> void:
	# 200 m straight, a quarter circle of 60 m, 300 m straight, and a quarter circle of 100 m the other way.
	var at := Vector2.ZERO
	var heading := 0.0
	var points := [0.0, 0.0]
	for part: Array in [[200.0, 0.0], [60.0, 90.0], [300.0, 0.0], [100.0, -90.0], [200.0, 0.0]]:
		for i in 1 if part[1] == 0.0 else 18:
			if part[1] == 0.0:
				at += Vector2.from_angle(heading) * part[0]
			else:
				var turn := deg_to_rad(5.0) * signf(part[1])
				at += Vector2.from_angle(heading + turn / 2.0) * 2.0 * part[0] * sin(deg_to_rad(2.5))
				heading += turn
			points.append_array([at.x, at.y])
	var roads := _roads([_road("a", "parkway", points)])
	var tight := roads.bends(&"a", 80.0)
	assert_eq(tight.size(), 1, str(tight))
	if tight.size() == 1:
		assert_almost_eq(tight[0]["radius_m"], 60.0, 4.0)
		assert_between(tight[0]["metres"], 200.0, 200.0 + 60.0 * PI / 2.0)
		assert_lt(MapGeo.distance_to_polyline(tight[0]["at"], roads.line(&"a")), 0.01)
	var both := roads.bends(&"a", 110.0)
	assert_eq(both.size(), 2, str(both))
	if both.size() == 2:
		assert_lt(both[0]["metres"], both[1]["metres"])
		assert_almost_eq(both[1]["radius_m"], 100.0, 5.0)
	assert_eq(roads.bends(&"a", 50.0), [] as Array[Dictionary])
	assert_almost_eq(roads.tightest_bend(&"a")["radius_m"], 60.0, 4.0)
	assert_eq(_roads([_road("b", "main", [-300, 40, 900, 700])]).tightest_bend(&"b")["radius_m"], INF, "a straight road")
	assert_eq(_roads([_road("b", "main", [0, 0, 15, 0, 15, 15])]).tightest_bend(&"b")["radius_m"], INF, "one too short to measure")

func test_the_places_where_two_roads_meet_are_their_joins_and_their_declared_passes() -> void:
	var roads := _roads([_road("a", "main", [0, 0, 400, 0]), _road("b", "main", [100, -100, 100, 100], _join("a")),
		_road("c", "main", [300, -100, 300, 100], _passing("a")), _road("d", "main", [0, 300, 400, 300])])
	for case: Array in [[&"a", &"b", 100.0], [&"b", &"a", 100.0], [&"a", &"c", 300.0], [&"c", &"a", 100.0]]:
		var places := roads.meetings(case[0], case[1])
		assert_eq(places.size(), 1, str(case))
		if places.size() == 1:
			assert_almost_eq(places[0], case[2], 0.1, str(case))
	assert_eq(roads.meetings(&"a", &"d"), PackedFloat64Array())
	assert_eq(roads.meetings(&"b", &"c"), PackedFloat64Array())

func test_a_straight_road_and_one_too_short_to_measure_have_no_tightest_radius() -> void:
	assert_eq(_roads([_road("a", "main", [-300, 40, 900, 700])]).tightest_radius(&"a"), INF)
	assert_eq(_roads([_road("a", "main", [0, 0, 15, 0, 15, 15])]).tightest_radius(&"a"), INF)
	assert_lt(_roads([_road("a", "main", [0, 0, 25.1, 0, 25.1, 25.1])]).tightest_radius(&"a"), 20.0, "just long enough")

func test_a_road_that_turns_back_on_itself_reads_as_the_tightest_there_is() -> void:
	# A circle through points 25 m apart is never less than 12.5 m in radius unless a bend falls between them.
	assert_lt(_roads([_road("a", "main", [0, 0, 100, 0, 0, 4])]).tightest_radius(&"a"), 13.0)
	assert_lt(_roads([_road("a", "main", [0, 0, 100, 0, 0, 0])]).tightest_radius(&"a"), 13.0)
	assert_lt(_roads([_road("a", "main", [0, 0, 110, 0, 0, 0])]).tightest_radius(&"a"), 13.0)

func test_a_corner_of_a_simplified_line_does_not_read_as_a_hairpin() -> void:
	# A 20 degree corner between two long straights.
	var end := Vector2(200.0, 0.0) + Vector2.from_angle(deg_to_rad(20.0)) * 200.0
	assert_gt(_roads([_road("a", "main", [0, 0, 200, 0, end.x, end.y])]).tightest_radius(&"a"), 60.0)

# --- Crossings ---

func test_two_roads_that_cross_with_nothing_declared_are_listed() -> void:
	var roads := _roads([_road("a", "main", [-100, 0, 100, 0]), _road("b", "main", [30, -100, 30, 100])],
		{"west": Vector2(-100, 0), "south": Vector2(30, 100)})
	_assert_listed(roads, [Vector2(30, 0)])
	assert_eq(roads.unjoined_crossings()[0]["a"], &"a")
	assert_eq(roads.unjoined_crossings()[0]["b"], &"b")
	assert_eq(roads.drive_time(&"west", &"south"), INF)

func test_a_declared_join_makes_a_junction_at_the_crossing() -> void:
	for interchange: bool in [false, true]:
		var roads := _roads([_road("a", "main", [-100, 0, 100, 0]), _road("b", "parkway", [30, -100, 30, 100], _join("a", interchange))],
			{"west": Vector2(-100, 0), "south": Vector2(30, 100)})
		_assert_listed(roads, [])
		assert_almost_eq(roads.drive_time(&"west", &"south"), 130.0 / 13.0 + 100.0 / 26.8, 0.02)
		assert_almost_eq(roads.route_length(&"west", &"south"), 230.0, 0.2)
		assert_almost_eq(roads.drive_time(&"south", &"west"), roads.drive_time(&"west", &"south"), 0.0001)
		assert_eq(roads.junctions.size(), 1)
		assert_eq(roads.junctions[0].interchange, interchange)
		assert_eq(roads.junctions[0].a, roads.roads[0])
		assert_eq(roads.junctions[0].b, roads.roads[1])
		assert_almost_eq(roads.junctions[0].a_m, 130.0, NEAR)
		assert_almost_eq(roads.junctions[0].b_m, 100.0, NEAR)

func test_a_declared_pass_is_neither_a_junction_nor_listed() -> void:
	var roads := _roads([_road("a", "main", [-100, 0, 100, 0]), _road("b", "main", [30, -100, 30, 100], _passing("a"))])
	_assert_listed(roads, [])
	assert_eq(roads.junctions.size(), 0)

func test_a_route_cannot_turn_at_a_pass() -> void:
	var roads := _roads([_road("a", "main", [-100, 0, 100, 0]), _road("b", "main", [30, -100, 30, 100], _passing("a"))],
		{"west": Vector2(-100, 0), "east": Vector2(100, 0), "south": Vector2(30, 100)})
	assert_eq(roads.drive_time(&"west", &"south"), INF)
	assert_eq(roads.route(&"west", &"south"), PackedVector2Array())
	assert_almost_eq(roads.route_length(&"west", &"east"), 200.0, 0.2, "straight on is open")

func test_a_join_wins_over_a_pass() -> void:
	var roads := _roads([_road("a", "main", [-100, 0, 100, 0]), _road("b", "main", [30, -100, 30, 100], _passing("a").merged(_join("a")))],
		{"west": Vector2(-100, 0), "south": Vector2(30, 100)})
	assert_almost_eq(roads.route_length(&"west", &"south"), 230.0, 0.2)

## Where the one pass of these roads is, or null when they never come near each other there.
func _pass_at(roads: Array) -> Variant:
	var passes: Array[Dictionary] = _roads(roads).passes()
	assert_eq(passes.size(), 1)
	return passes[0]["at"]

func test_a_pass_is_where_the_two_cross_touch_or_come_near_and_else_nowhere() -> void:
	var a := _road("a", "main", [-100, 0, 100, 0])
	assert_almost_eq(_pass_at([a, _road("b", "main", [30, -100, 30, 100], _passing("a"))]), Vector2(30, 0), Vector2(NEAR, NEAR))
	# On a bridge as well, which is where most roads pass.
	assert_almost_eq(_pass_at([a, _road("b", "main", [30, -100, 30, -20, 30, 20, 30, 100], _span(1, 2).merged(_passing("a")))]),
		Vector2(30, 0), Vector2(NEAR, NEAR))
	# An end that stops short, also under a bridge, and two that run side by side, by the reach of a join.
	assert_almost_eq(_pass_at([a, _road("b", "main", [30, 14, 30, 100], _passing("a"))]), Vector2(30, 0), Vector2(15, 15))
	assert_not_null(_pass_at([_road("a", "main", [-100, 0, -50, 0, 50, 0, 100, 0], _span(1, 2)), _road("b", "main", [30, 14, 30, 100], _passing("a"))]))
	assert_not_null(_pass_at([a, _road("b", "main", [-200, 14, 200, 14], _passing("a"))]))
	for far: Array in [[30, 16, 30, 100], [-200, 16, 200, 16], [500, 0, 600, 0]]:
		assert_null(_pass_at([a, _road("b", "main", far, _passing("a"))]), str(far))

func test_a_pair_that_is_joined_too_has_no_pass() -> void:
	var roads := _roads([_road("a", "main", [-100, 0, 100, 0]), _road("b", "main", [30, -100, 30, 100], _passing("a").merged(_join("a")))])
	assert_eq(roads.passes(), [] as Array[Dictionary])

func test_a_bridge_over_a_road_is_not_listed() -> void:
	# On either road. When the pair is joined it is the join that is listed, as one that makes no junction:
	# nobody turns off half way over a bridge.
	var places := {"west": Vector2(-100, 0), "south": Vector2(30, 100)}
	var unmet: Array[Dictionary] = [{"a": &"a", "b": &"b", "at": null}]
	for joined: bool in [false, true]:
		var more := _join("a") if joined else {}
		for roads: MapRoads in [
				_roads([_road("a", "main", [-100, 0, 100, 0]), _road("b", "main", [30, -100, 30, -20, 30, 20, 30, 100], _span(1, 2).merged(more))], places),
				_roads([_road("a", "main", [-100, 0, 0, 0, 60, 0, 100, 0], _span(1, 2, "tunnel")), _road("b", "main", [30, -100, 30, 100], more)], places)]:
			assert_eq(roads.unjoined_crossings(), unmet if joined else [] as Array[Dictionary])
			assert_eq(roads.junctions.size(), 0)
			assert_eq(roads.drive_time(&"west", &"south"), INF)

func test_a_joined_pair_that_also_crosses_off_the_bridge_is_not_listed() -> void:
	var roads := _roads([_road("a", "main", [-100, 0, 500, 0]),
		_road("b", "main", [30, -100, 30, -20, 30, 20, 30, 100, 300, 100, 300, -100], _span(1, 2).merged(_join("a")))])
	_assert_listed(roads, [])
	assert_eq(roads.junctions.size(), 1)

func test_a_crossing_at_the_end_of_a_span_is_an_ordinary_crossing() -> void:
	var places := {"west": Vector2(-100, 0), "south": Vector2(30, 100)}
	var bridge := [30, -100, 30, 0, 30, 60, 30, 100]
	_assert_listed(_roads([_road("a", "main", [-100, 0, 100, 0]), _road("b", "main", bridge, _span(1, 2))]), [Vector2(30, 0)])
	var joined := _roads([_road("a", "main", [-100, 0, 100, 0]), _road("b", "main", bridge, _span(1, 2).merged(_join("a")))], places)
	assert_almost_eq(joined.route_length(&"west", &"south"), 230.0, 0.2, "and the route runs over the bridge")

func test_roads_that_cross_at_a_vertex_of_both_are_found_once() -> void:
	var a := [-100, 0, 30, 0, 100, 10]
	var b := [20, -100, 30, 0, 30, 100]
	_assert_listed(_roads([_road("a", "main", a), _road("b", "main", b)]), [Vector2(30, 0)])
	var joined := _roads([_road("a", "main", a), _road("b", "main", b, _join("a"))], {"west": Vector2(-100, 0), "south": Vector2(30, 100)})
	assert_eq(joined.junctions.size(), 1)
	assert_almost_eq(joined.route_length(&"west", &"south"), 230.0, 0.2)

func test_roads_that_touch_at_a_vertex_and_do_not_cross_are_found_once() -> void:
	# Two bends that touch; an end on an end; and an end on the middle of a straight stretch.
	_assert_listed(_roads([_road("a", "main", [-100, -80, 30, 0, 100, -80]), _road("b", "main", [-100, 80, 30, 0, 100, 80])]), [Vector2(30, 0)])
	_assert_listed(_roads([_road("a", "main", [-100, 0, 30, 0]), _road("b", "main", [30, 0, 60, 80])]), [Vector2(30, 0)])
	_assert_listed(_roads([_road("a", "main", [-100, 0, 100, 0]), _road("b", "main", [30, 0, 30, 100])]), [Vector2(30, 0)])

func test_a_crossing_at_a_vertex_of_one_road_is_found_once() -> void:
	_assert_listed(_roads([_road("a", "main", [-100, 0, 100, 0]), _road("b", "main", [20, -100, 30, 0, 20, 100])]), [Vector2(30, 0)])
	_assert_listed(_roads([_road("b", "main", [20, -100, 30, 0, 50, 100]), _road("a", "main", [-100, 0, 100, 0])]), [Vector2(30, 0)])

func test_a_pair_that_crosses_twice_is_listed_twice_and_joined_at_both() -> void:
	# b leaves the slow road a at x = 0 and is back on it at x = 400.
	var a := _road("a", "local", [-100, 0, 500, 0])
	var b := [-20, -20, 20, 20, 380, 20, 420, -20]
	_assert_listed(_roads([a, _road("b", "parkway", b)]), [Vector2(0, 0), Vector2(400, 0)])
	var joined := _roads([a, _road("b", "parkway", b, _join("a"))], {"west": Vector2(-100, 0), "east": Vector2(500, 0)})
	assert_eq(joined.junctions.size(), 2)
	assert_almost_eq(joined.drive_time(&"west", &"east"), 200.0 / 11.2 + (360.0 + 2.0 * sqrt(800.0)) / 26.8, 0.05)

# --- Roads that run together ---

func test_a_shared_stretch_is_listed_once_at_its_start() -> void:
	# They run together from (0, 0) by (90, 30) to (200, 0). b has a point of its own on the way.
	var a := _road("a", "main", [-100, 50, 0, 0, 90, 30, 200, 0, 300, 50])
	var ways: Array[Array] = [[-100, -50, 0, 0, 90, 30, 200, 0, 300, -50], [-100, -50, 0, 0, 30, 10, 90, 30, 200, 0, 300, 90]]
	for b: Array in ways:
		var back := []
		for i in range(b.size() - 2, -1, -2):
			back.append_array([b[i], b[i + 1]])
		_assert_listed(_roads([a, _road("b", "main", b)]), [Vector2(0, 0)])
		_assert_listed(_roads([a, _road("b", "main", back)]), [Vector2(0, 0)])

func test_roads_that_weave_about_each_other_a_stride_apart_are_one_stretch() -> void:
	# The same street simplified twice: never 3 m apart until they part, and across each other four times.
	_assert_listed(_roads([_road("a", "main", [-100, 60, 0, 0, 400, 0, 500, 60]),
		_road("b", "main", [-100, -60, 0, 0, 60, 2, 140, -2, 220, 2, 300, -2, 400, 0, 500, -60])]), [Vector2(0, 0)])

func test_a_shared_stretch_and_a_crossing_further_on_are_two() -> void:
	_assert_listed(_roads([_road("a", "main", [-100, 50, 0, 0, 200, 0, 300, 50, 500, 50]),
		_road("b", "main", [-100, -50, 0, 0, 200, 0, 300, -50, 400, 100])]), [Vector2(0, 0), Vector2(366.7, 50)])

func test_two_roads_that_run_side_by_side_do_not_meet() -> void:
	_assert_listed(_roads([_road("a", "main", [0, 0, 300, 0]), _road("b", "main", [-50, 80, 0, 2, 300, 2, 350, 80])]), [Vector2(0, 0), Vector2(300, 0)])
	_assert_listed(_roads([_road("a", "main", [-50, -80, 0, 0, 300, 0, 350, -80]), _road("b", "main", [-50, 80, 0, 2, 300, 2, 350, 80])]), [])

func test_a_joined_stretch_lets_a_route_change_at_both_ends() -> void:
	for turned: bool in [false, true]:
		var b := [-100, -50, 0, 0, 200, 0, 300, -50]
		if turned:
			b = [300, -50, 200, 0, 0, 0, -100, -50]
		var roads := _roads([_road("a", "main", [-100, 50, 0, 0, 200, 0, 300, 50]), _road("b", "main", b, _join("a"))],
			{"a_west": Vector2(-100, 50), "a_east": Vector2(300, 50), "b_west": Vector2(-100, -50), "b_east": Vector2(300, -50)})
		_assert_listed(roads, [])
		var arm := Vector2(100, 50).length()
		assert_almost_eq(roads.route_length(&"a_west", &"b_west"), 2.0 * arm, 0.5)
		assert_almost_eq(roads.route_length(&"a_east", &"b_east"), 2.0 * arm, 0.5)
		assert_almost_eq(roads.route_length(&"a_west", &"b_east"), 2.0 * arm + 200.0, 0.5)
		assert_almost_eq(roads.route_length(&"b_west", &"a_east"), 2.0 * arm + 200.0, 0.5)

func test_a_third_road_in_the_middle_of_a_joined_stretch_is_reached_from_both_without_a_detour() -> void:
	# c is joined to b only, half way along a kilometre that a and b share.
	var roads := _roads([_road("a", "main", [-100, 50, 0, 0, 1000, 0]), _road("b", "main", [-100, -50, 0, 0, 1000, 0], _join("a")),
		_road("c", "main", [500, 0, 500, 100], {"joins": [{"with": "b"}], "passes": [{"with": "a", "how": "over"}]})],
		{"a_west": Vector2(-100, 50), "c_end": Vector2(500, 100)})
	assert_almost_eq(roads.route_length(&"a_west", &"c_end"), Vector2(100, 50).length() + 600.0, 0.5)

func test_a_joined_stretch_a_stride_apart_can_be_left_all_along_it() -> void:
	# b runs 1 m beside a for 280 m, and c leaves b half way. Both ways round, in the file and on the ground.
	var a := _road("a", "main", [-100, 50, 0, 0, 300, 0, 400, 50])
	var c := _road("c", "main", [150, 1, 150, 101], {"joins": [{"with": "b"}], "passes": [{"with": "a", "how": "over"}]})
	for b: Array in [[-100, -50, 0, 0, 10, 1, 290, 1, 300, 0, 400, -50], [400, -50, 300, 0, 290, 1, 10, 1, 0, 0, -100, -50]]:
		for a_first: bool in [true, false]:
			var other := _road("b", "main", b, _join("a"))
			var roads := _roads([a, other, c] if a_first else [other, a, c],
				{"on_a": Vector2(150, -20), "a_west": Vector2(-100, 50), "c_end": Vector2(150, 101)})
			_assert_listed(roads, [])
			# From on_a it drives to the next junction, and at the worst back again.
			assert_between(roads.route_length(&"on_a", &"c_end"), 99.0, 113.0)
			assert_almost_eq(roads.route_length(&"a_west", &"c_end"), Vector2(100, 50).length() + 250.0, 1.0)

func test_a_joined_stretch_has_no_junction_on_a_bridge() -> void:
	var b := _road("b", "main", [-100, -50, 0, 0, 10, 1, 100, 1, 200, 1, 290, 1, 300, 0, 400, -50], _span(3, 4).merged(_join("a")))
	var roads := _roads([_road("a", "main", [-100, 50, 0, 0, 300, 0, 400, 50]), b])
	var off := 0
	for junction in roads.junctions:
		off += int(not roads.roads[1].in_span(junction.b_m, 0.1))
	assert_eq(off, roads.junctions.size())
	assert_gt(off, 20)

func test_crossings_close_on_one_road_and_not_on_the_other_are_all_joined() -> void:
	# b goes 2.5 m over a and back in a narrow spike: the crossings are 0.1 m apart on a and 5 m on b.
	for b_first: bool in [false, true]:
		var a := _road("a", "main", [-100, 0, 100, 0])
		var b := _road("b", "main", [-2, -100, 0, 2.5, 2, -100], _join("a"))
		var roads := _roads([b, a] if b_first else [a, b])
		for crossing: float in [100.0, 105.0]:
			assert_true(roads.junctions.any(func(j: MapRoads.Junction) -> bool: return absf((j.a_m if b_first else j.b_m) - crossing) < 0.3), str(crossing))

func test_roads_that_part_between_two_touches_are_not_one_stretch() -> void:
	# One is straight for the 2.5 m between the touches, and the other goes 50 m out and back.
	var straight := _road("s", "main", [-100, 0, 100, 0])
	var out_and_back := _road("t", "main", [0, -50, 0, 50, 2.5, 50, 2.5, -50])
	_assert_listed(_roads([straight, out_and_back]), [Vector2(0, 0), Vector2(2.5, 0)])
	_assert_listed(_roads([out_and_back, straight]), [Vector2(0, 0), Vector2(2.5, 0)])

func test_a_shared_stretch_over_a_bridge_is_one_stretch() -> void:
	# Both ends of the bridge are on the stretch, and what is on the bridge is not looked at.
	var b := _road("b", "main", [-100, -50, 0, 0, 80, 0, 120, 0, 200, 0, 300, -50], _span(2, 3))
	_assert_listed(_roads([_road("a", "main", [-100, 50, 0, 0, 200, 0, 300, 50]), b]), [Vector2(0, 0)])

# --- Ends that stop short ---

func test_a_road_ending_12_m_from_another_joins_it_when_declared() -> void:
	var places := {"west": Vector2(-100, 0), "south": Vector2(30, 112)}
	var a := _road("a", "main", [-100, 0, 100, 0])
	var b := [30, 12, 30, 112]
	for roads: MapRoads in [_roads([a, _road("b", "main", b, _join("a"))], places), _roads([_road("a", "main", [-100, 0, 100, 0], _join("b")), _road("b", "main", b)], places)]:
		_assert_listed(roads, [])
		assert_eq(roads.junctions.size(), 1)
		assert_almost_eq(roads.drive_time(&"west", &"south"), 230.0 / 13.0, 0.02, "the gap costs no time")
		assert_almost_eq(roads.route_length(&"west", &"south"), 230.0, 0.2, "and no length")
	var undeclared := _roads([a, _road("b", "main", b)], places)
	_assert_listed(undeclared, [Vector2(30, 12)])
	assert_eq(undeclared.drive_time(&"west", &"south"), INF)

func test_an_undeclared_end_near_another_road_is_listed_at_that_end() -> void:
	var a := _road("a", "main", [-100, 0, 100, 0])
	_assert_listed(_roads([a, _road("b", "main", [30, 14.5, 30, 112])]), [Vector2(30, 14.5)])
	_assert_listed(_roads([a, _road("b", "main", [30, 112, 30, 14.5])]), [Vector2(30, 14.5)])
	_assert_listed(_roads([_road("b", "main", [30, 14.5, 30, 112]), a]), [Vector2(30, 14.5)])
	_assert_listed(_roads([a, _road("b", "main", [30, 15.5, 30, 112])]), [])
	_assert_listed(_roads([a, _road("b", "main", [30, 12, 30, 112], _passing("a"))]), [])

func test_two_undeclared_ends_near_each_other_are_listed_once() -> void:
	_assert_listed(_roads([_road("a", "main", [-100, 0, 0, 0]), _road("b", "main", [8, 6, 8, 106])]), [Vector2(0, 0)])

func test_an_undeclared_road_that_ends_just_past_a_crossing_is_listed_once() -> void:
	_assert_listed(_roads([_road("a", "main", [-100, 0, 100, 0]), _road("b", "main", [30, -6, 30, 100])]), [Vector2(30, 0)])
	# An end that touches, and one just past the end of a shared stretch.
	_assert_listed(_roads([_road("a", "main", [-100, 0, 100, 0]), _road("b", "main", [30, 0, 30, 100])]), [Vector2(30, 0)])
	_assert_listed(_roads([_road("a", "main", [-100, 0, 300, 0]), _road("b", "main", [0, 100, 0, 0, 200, 0, 205, 8])]), [Vector2(0, 0)])

func test_an_end_of_the_first_road_just_past_a_crossing_is_listed_once() -> void:
	var a := _road("a", "main", [30, -6, 30, 100])
	_assert_listed(_roads([a, _road("b", "main", [-100, 0, 100, 0])]), [Vector2(30, 0)])
	assert_eq(_roads([a, _road("b", "main", [-100, 0, 100, 0], _join("a"))]).junctions.size(), 1)

func test_an_end_far_along_its_own_road_from_a_crossing_counts_though_the_other_road_is_near_there() -> void:
	# The road crosses at (0, 0), goes round, and ends 10 m from the other 12 m from the crossing.
	var round := [100, -100, 0, 0, -60, 60, -60, 120, 60, 120, 60, 10, 12, 10]
	var straight := [-200, 0, 200, 0]
	for list: Array in [[_road("a", "main", round), _road("b", "main", straight)], [_road("a", "main", straight), _road("b", "main", round)]]:
		_assert_listed(_roads(list), [Vector2(0, 0), Vector2(12, 10)])

func test_a_loop_that_starts_and_ends_at_one_place_beside_another_road_is_listed_once_with_it() -> void:
	for gap: float in [0.0, 8.0]:
		var ring := [30, gap, 80, gap + 60, 30, gap + 120, -20, gap + 60, 30, gap]
		var list: Array = [_road("a", "main", [-100, 0, 100, 0]), _road("b", "main", ring)]
		assert_eq(_pair_places(_roads(list), &"a", &"b").size(), 1, str(gap))
		list[1].merge(_join("a"))
		var joined := _roads(list)
		assert_eq(_pair_places(joined, &"a", &"b").size(), 0)
		assert_eq(joined.junctions.size(), 2, "a route can take the ring either way")

func test_a_near_miss_and_a_crossing_elsewhere_are_two() -> void:
	_assert_listed(_roads([_road("a", "main", [-100, 0, 500, 0]), _road("b", "main", [0, -100, 0, 80, 300, 80, 300, 10])]),
		[Vector2(0, 0), Vector2(300, 10)])

func test_an_undeclared_end_beside_a_bridge_is_listed_only_near_the_end_of_the_bridge() -> void:
	var a := _road("a", "main", [-100, 0, 0, 0, 100, 0, 200, 0], _span(1, 2))
	_assert_listed(_roads([a, _road("b", "main", [50, 8, 50, 100])]), [])
	_assert_listed(_roads([a, _road("b", "main", [5, 8, 5, 100])]), [Vector2(5, 8)])

func test_two_ends_that_stop_short_of_each_other_make_one_junction() -> void:
	var roads := _roads([_road("a", "main", [-100, 0, 0, 0]), _road("b", "main", [8, 6, 8, 106], _join("a"))],
		{"west": Vector2(-100, 0), "south": Vector2(8, 106)})
	assert_eq(roads.junctions.size(), 1)
	assert_almost_eq(roads.route_length(&"west", &"south"), 200.0, 0.2)

func test_a_road_that_overshoots_the_other_a_little_makes_one_junction() -> void:
	var roads := _roads([_road("a", "main", [-100, 0, 100, 0]), _road("b", "main", [30, -6, 30, 100], _join("a"))])
	assert_eq(roads.junctions.size(), 1)
	assert_almost_eq(roads.junctions[0].b_m, 6.0, NEAR)

## A junction by reach is for a road that stops short of the other, not for one that has just crossed it at a slant
## and is still beside it. A real crossing covers an end up to twice the reach along the road.
func test_a_road_that_ends_18_m_past_a_crossing_and_beside_the_other_makes_one_junction() -> void:
	var a := _road("a", "main", [-100, 0, 100, 0])
	# It crosses at (0, 0) and ends 18 m on, 14.9 m from the other road.
	var just_past := _roads([a, _road("b", "main", [10.1, 14.9, -56.11, -82.78], _join("a"))])
	_assert_listed(just_past, [])
	assert_eq(just_past.junctions.size(), 1, "an end 18 m past the crossing")
	if just_past.junctions.size() == 1:
		assert_almost_eq(just_past.junctions[0].b_m, 18.0, 0.2, "the junction is at the crossing")
	# It ends 31 m on, 14 m from the other road: that end is a meeting of its own.
	var well_past := _roads([a, _road("b", "main", [27.66, 14, -89.2, -45.16], _join("a"))])
	assert_eq(well_past.junctions.size(), 2, "an end 31 m past the crossing")
	assert_eq(_roads([a, _road("b", "main", [30, 14.9, 30, 112], _join("a"))]).junctions.size(), 1, "a road that only stops short still joins")

func test_a_road_that_crosses_another_and_comes_back_to_end_beside_it_joins_it_twice() -> void:
	var roads := _roads([_road("a", "main", [-100, 0, 500, 0]), _road("b", "main", [0, -100, 0, 80, 300, 80, 300, 10], _join("a"))])
	assert_eq(roads.junctions.size(), 2)

func test_an_end_beside_a_bridge_joins_the_road_at_the_end_of_the_bridge_or_not_at_all() -> void:
	var a := _road("a", "main", [-100, 0, 0, 0, 100, 0, 200, 0], _span(1, 2))
	var near_end := _roads([a, _road("b", "main", [5, 8, 5, 100], _join("a"))])
	assert_eq(near_end.junctions.size(), 1)
	if near_end.junctions.size() == 1:
		assert_almost_eq(near_end.junctions[0].a_m, 100.0, NEAR)
	var half_way := _roads([a, _road("b", "main", [50, 8, 50, 100], _join("a"))])
	assert_eq(half_way.junctions.size(), 0)
	assert_eq(half_way.unjoined_crossings(), [{"a": &"a", "b": &"b", "at": null}] as Array[Dictionary])

func test_a_bridge_and_a_tunnel_that_stop_short_of_each_other_join_end_to_end() -> void:
	# Both roads are nothing but a span, so their ends are the only places on them to join.
	var roads := _roads([_road("a", "main", [-100, 0, 0, 0], _span(0, 1)), _road("b", "main", [4, 3, 104, 3], _span(0, 1, "tunnel").merged(_join("a")))],
		{"west": Vector2(-110, 0), "east": Vector2(110, 3), "beside": Vector2(-30, 20)})
	_assert_listed(roads, [])
	assert_eq(roads.junctions.size(), 1)
	assert_almost_eq(roads.route_length(&"west", &"east"), 200.0, 0.2)
	assert_almost_eq(roads.route_length(&"beside", &"west"), 100.0, 0.2, "from the end of the bridge that is nearer")
	# A bridge of 10 m, which is a single step of its line.
	for b: Array in [[14, 3, 114, 3], [-4, 3, -104, 3]]:
		var short := _roads([_road("a", "main", [0, 0, 10, 0], _span(0, 1)), _road("b", "main", b, _join("a"))])
		assert_eq(short.junctions.size(), 1)
		if short.junctions.size() == 1:
			assert_almost_eq(short.junctions[0].a_m, 10.0 if b[0] > 0 else 0.0, NEAR)

func test_a_declared_join_that_never_meets_is_listed() -> void:
	for gap: float in [16.0, 400.0]:
		var roads := _roads([_road("a", "main", [-100, 0, 100, 0]), _road("b", "main", [30, gap, 30, gap + 100.0], _join("a"))],
			{"west": Vector2(-100, 0), "south": Vector2(30, gap + 100.0)})
		assert_eq(roads.unjoined_crossings(), [{"a": &"a", "b": &"b", "at": null}] as Array[Dictionary])
		assert_eq(roads.drive_time(&"west", &"south"), INF)

func test_every_declared_join_makes_a_junction_or_is_listed() -> void:
	# Lines and spans at random, each pair joined.
	var random := RandomNumberGenerator.new()
	random.seed = 7
	var silent := 0
	var made := 0
	for round in 60:
		var list := []
		for i in 2:
			var points := []
			for k in 8:
				points.append(random.randi_range(-60, 60))
			list.append(_road("ab"[i], "main", points, _span(0, 1 + random.randi_range(0, 2)) if random.randf() < 0.6 else {}))
		list[1].merge(_join("a"))
		var roads := _roads(list)
		made += int(roads.junctions.size() > 0)
		silent += int((roads.junctions.size() > 0) == (_pair_places(roads, &"a", &"b").size() > 0))
	assert_eq(silent, 0)
	assert_between(made, 10, 50, "some make one and some do not")

# --- A road that meets itself ---

## The places a road alone on its map is listed at.
func _own_places(points: Array, more: Dictionary = {}) -> Array:
	var roads := _roads([_road("a", "main", points, more)])
	for entry in roads.unjoined_crossings():
		assert_eq(entry["a"], &"a")
		assert_eq(entry["b"], &"a")
	return _pair_places(roads, &"a", &"a")

func _back(points: Array) -> Array:
	var out := []
	for i in range(points.size() - 2, -1, -2):
		out.append_array([points[i], points[i + 1]])
	return out

func test_a_road_that_meets_itself_is_listed_once_at_the_place() -> void:
	var cases := {
		"a ring": [[0, 0, 200, 0, 200, 200, 0, 200, 0, 0], Vector2(0, 0)],
		"a round ring": [_arc(127.0, 360.0, 5.0), Vector2(127, 0)],
		"a small ring": [_arc(12.0, 360.0, 30.0), Vector2(12, 0)],
		"a ring that overshoots": [[0, 0, 200, 0, 200, 200, 0, 200, 0, -6], Vector2(0, 0)],
		"a figure of eight": [[-100, -100, 100, 100, 100, -100, -100, 100], Vector2(0, 0)],
		"a small loop": [[-100, 0, 10, 0, 10, 10, 0, 10, 0, -100], Vector2(0, 0)],
		"a loop 20 m round": [[-100, 0, 5, 0, 5, 5, 0, 5, 0, -100], Vector2(0, 0)],
		"a loop back to its own middle": [[-200, 0, 100, 0, 100, 100, 0, 100, 0, 0], Vector2(0, 0)],
		"two bends that touch": [[-100, 100, 0, 0, 100, 100, 200, 0, 100, -100, 0, 0, -100, -100], Vector2(0, 0)],
		"a street driven twice": [[-100, 0, 0, 0, 200, 0, 200, 100, 0, 100, 0, 0, 200, 0, 300, -100], Vector2(0, 0)],
		"out and back on one line": [[0, 0, 200, 0, 0, 0], null],
	}
	for name: String in cases:
		for points: Array in [cases[name][0], _back(cases[name][0])]:
			var places := _own_places(points)
			assert_eq(places.size(), 1, "%s: %s" % [name, places])
			if places.size() == 1 and cases[name][1] != null and name != "a street driven twice":
				assert_lt(cases[name][1].distance_to(places[0]), NEAR, name)

func test_an_end_that_comes_near_its_own_line_and_does_not_touch_it_is_not_listed() -> void:
	for gap: float in [0.5, 4.0, 10.0, 14.0]:
		var cases := {
			"a ring not quite closed": [0, 0, 200, 0, 200, 200, 0, 200, 0, gap],
			"a loop that stops short of its own middle": [-200, 0, 100, 0, 100, 100, 0, 100, 0, gap],
			"a narrow block": [0, 0, 300, 0, 300, 20, 0, 20, 0, gap],
			"two ends that run past each other": [-20, gap, 100, gap, 100, 150, -100, 150, -100, 0, 20, 0],
		}
		for name: String in cases:
			for points: Array in [cases[name], _back(cases[name])]:
				assert_eq(_own_places(points), [], "%s, %s m" % [name, gap])

func test_a_hairpin_with_legs_of_different_lengths_does_not_meet_itself() -> void:
	for gap: float in [0.5, 6.0, 10.0, 14.0]:
		var cases := {
			"one leg winds": [0, 0, 200, 0, 200, gap, 180, gap, 160, gap + 12, 140, gap, 120, gap + 12, 100, gap, 80, gap + 12, 60, gap, 0, gap],
			"one leg bows": [0, 0, 200, 0, 200, gap, 130, gap, 100, gap + 12, 70, gap, 0, gap],
			"one leg bows far out": [0, 0, 200, 0, 200, gap, 130, gap, 100, gap + 60, 70, gap, 0, gap],
			"one leg jogs": [0, 0, 200, 0, 200, gap, 120, gap, 120, gap + 15, 80, gap + 15, 80, gap, 0, gap],
			"the legs widen": [0, 0, 200, 0, 200, gap + 14, 0, gap],
		}
		for degrees: float in [120.0, 180.0, 270.0]:
			cases["legs that follow a curve of %s degrees" % degrees] = _arc(100.0, degrees, 5.0) + _back(_arc(100.0 + gap, degrees, 5.0))
		for name: String in cases:
			for points: Array in [cases[name], _back(cases[name])]:
				assert_eq(_own_places(points), [], "%s, %s m apart" % [name, gap])

func test_bends_hairpins_and_short_roads_do_not_meet_themselves() -> void:
	var spiral := []
	for i in 73:
		var p := Vector2.from_angle(deg_to_rad(i * 15.0)) * (10.0 + i / 3.0)    # three turns, 8 m apart
		spiral.append_array([p.x, p.y])
	var cases := {
		"a corner just before the end": [0, 0, 100, 0, 100, 10],
		"a sharp corner just before the end": [0, 0, 100, 0, 92, 6],
		"a hairpin that ends beside its other leg": [0, 0, 100, 0, 103, 4, 100, 8, 20, 8],
		"a hairpin with a bulb": [0, 0, 100, 0, 112, -3, 120, 4, 112, 11, 100, 8, 30, 8],
		"short legs and a wide bulb": [0, 0, 8, 0, 16, -7, 26, -3, 26, 9, 16, 13, 8, 6, 0, 6],
		"a very sharp hairpin": [0, 0, 100, 0, 0, 2],
		"a very sharp hairpin whose legs touch 5 m from its tip": [0, 0, 95, 0, 100, 0, 95, 0.05, 0, 2],
		"a hairpin 14 m wide": [0, 0, 100, 0, 100, 14, 0, 14],
		"three legs of a hillside road": [0, 0, 100, 0, 100, 7, 0, 7, 0, 14, 50, 14],
		"four legs": [0, 0, 100, 0, 100, 5, 0, 5, 0, 10, 100, 10, 100, 15, 40, 15],
		"a spiral": spiral,
		"steps": [0, 0, 8, 0, 8, 8, 16, 8, 16, 16, 24, 16, 24, 24],
		"wiggles": [0, 0, 5, 4, 10, 0, 15, 4, 20, 0, 25, 4],
		"5 m": [0, 0, 5, 0],
		"5 m with a corner": [0, 0, 3, 0, 3, 2],
		"a short hairpin": [0, 0, 12, 0, 12, 4, 0, 4],
		"no length at the start": [0, 0, 0, 0, 40, 0],
		"a wide bend": _arc(40.0, 200.0, 5.0),
	}
	for name: String in cases:
		for points: Array in [cases[name], _back(cases[name])]:
			assert_eq(_own_places(points), [], name)

func test_a_road_that_goes_over_itself_on_a_bridge_is_not_listed() -> void:
	assert_eq(_own_places([-100, 0, -20, 0, 20, 0, 100, 0, 100, 100, 0, 100, 0, -100], _span(1, 2)), [])

# --- Routes ---

func test_a_390_m_main_street_takes_30_s() -> void:
	var roads := _roads([_road("a", "main", [-190, 0, 200, 0])], {"west": Vector2(-190, 0), "east": Vector2(200, 0)})
	assert_almost_eq(roads.drive_time(&"west", &"east"), 30.0, 0.1)

func test_no_route_is_infinite_and_does_not_crash() -> void:
	var roads := _roads([_road("a", "main", [-100, 0, 100, 0])], {"west": Vector2(-100, 0), "far": Vector2(0, 500)})
	for ends: Array in [[&"west", &"far"], [&"far", &"west"], [&"far", &"far"], [&"west", &"nowhere"]]:
		assert_eq(roads.drive_time(ends[0], ends[1]), INF, str(ends))
		assert_eq(roads.route_length(ends[0], ends[1]), INF, str(ends))
		assert_eq(roads.route(ends[0], ends[1]), PackedVector2Array(), str(ends))

func test_a_place_that_is_not_routable_has_no_route() -> void:
	assert_eq(_small.drive_time(&"downtown_centre", &"south_bridge"), INF)

func test_an_anchor_joins_a_road_within_150_m() -> void:
	var roads := _roads([_road("a", "main", [-100, 0, 100, 0])],
		{"west": Vector2(-100, 0), "near": Vector2(20, 149), "off": Vector2(20, -151)})
	assert_almost_eq(roads.route_length(&"west", &"near"), 120.0, 0.2, "the way to the road is not counted")
	assert_eq(roads.drive_time(&"west", &"off"), INF)

func test_of_two_roads_equally_near_a_place_joins_the_first_in_the_file() -> void:
	# Two roads at a right angle and a place half way between, turned to many angles, so that rounding
	# would decide which is nearer.
	var wrong := 0
	for turn in 24:
		var way := Vector2.from_angle(turn * 0.27)
		var corner := Vector2(310.0, 170.0)
		var one := corner + way * 100.0
		var two := corner + way.orthogonal() * 100.0
		var here := corner + (way + way.orthogonal()) * 20.0
		for swapped: bool in [false, true]:
			var first := two if swapped else one
			var second := one if swapped else two
			var roads := _roads([_road("a", "main", [corner.x, corner.y, first.x, first.y]), _road("b", "main", [second.x, second.y, corner.x, corner.y])],
				{"here": here, "end": first})
			wrong += int(roads.drive_time(&"here", &"end") == INF)
	assert_eq(wrong, 0)
	# A tie is a tenth of a metre at the most.
	var near := _roads([_road("a", "main", [0, 10, 100, 10]), _road("b", "main", [0, -9.7, 100, -9.7])], {"here": Vector2(50, 0), "end": Vector2(100, -12)})
	assert_almost_eq(near.route_length(&"here", &"end"), 50.0, 0.2)

func test_two_places_on_one_road_between_junctions() -> void:
	var roads := _roads([_road("a", "main", [-100, 0, 300, 0]), _road("b", "main", [0, 0, 0, 100], _join("a")), _road("c", "main", [200, 0, 200, 100], _join("a"))],
		{"p": Vector2(50, 5), "q": Vector2(120, -5)})
	assert_almost_eq(roads.drive_time(&"p", &"q"), 70.0 / 13.0, 0.02)
	assert_almost_eq(roads.route_length(&"q", &"p"), 70.0, 0.2)
	var back := roads.route(&"q", &"p")
	assert_lt(back[0].distance_to(Vector2(120, 0)), NEAR)
	assert_lt(back[back.size() - 1].distance_to(Vector2(50, 0)), NEAR)
	assert_eq(roads.drive_time(&"p", &"p"), 0.0)
	assert_eq(roads.route_length(&"p", &"p"), 0.0)
	assert_eq(roads.route(&"p", &"p").size(), 1)

func test_a_place_joins_the_nearest_road_of_the_kinds_asked_for() -> void:
	var roads := _roads([_road("fast", "parkway", [0, 0, 300, 0]), _road("slow", "main", [0, 60, 300, 60])],
		{"west": Vector2(0, 10), "east": Vector2(300, 10)})
	assert_almost_eq(roads.drive_time(&"west", &"east"), 300.0 / 26.8, 0.02)
	assert_almost_eq(roads.drive_time(&"west", &"east", [&"main"]), 300.0 / 13.0, 0.02)
	assert_almost_eq(roads.drive_time(&"west", &"east", [&"main", &"local"]), 300.0 / 13.0, 0.02)
	assert_almost_eq(roads.drive_time(&"west", &"east", [&"local", &"parkway"]), 300.0 / 26.8, 0.02)
	assert_eq(roads.drive_time(&"west", &"east", [&"local"]), INF)
	assert_lt(roads.route(&"west", &"east", [&"main"])[0].distance_to(Vector2(0, 60)), NEAR)

func test_a_place_does_not_join_a_road_on_a_bridge() -> void:
	var a := _road("a", "main", [-200, 0, 0, 0, 100, 0, 300, 0], _span(1, 2))
	var roads := _roads([a], {"beside": Vector2(30, 20), "east": Vector2(300, 0)})
	assert_almost_eq(roads.route_length(&"beside", &"east"), 300.0, 0.2, "it joins at the end of the bridge")
	var other := _roads([a, _road("b", "main", [30, 40, 30, 400])], {"beside": Vector2(30, 20), "south": Vector2(30, 400)})
	assert_almost_eq(other.route_length(&"beside", &"south"), 360.0, 0.2, "or another road, if that is nearer")

func test_a_route_is_the_line_driven_with_its_bends() -> void:
	var roads := _roads([_road("a", "main", [-100, 0, -50, 30, 0, 0, 100, 0]), _road("b", "main", [60, 100, 40, 50, 0, 0], _join("a"))],
		{"from": Vector2(-50, 40), "to": Vector2(60, 100)})
	var route := roads.route(&"from", &"to")
	var corners: Array[Vector2] = [Vector2(-50, 30), Vector2(0, 0), Vector2(40, 50), Vector2(60, 100)]
	assert_lt(route[route.size() - 1].distance_to(corners[3]), NEAR)
	assert_lt(route[0].distance_to(Vector2(-50, 40)), 10.1, "from the nearest place on the road")
	var longest := 0.0
	for i in range(1, route.size()):
		longest = maxf(longest, route[i].distance_to(route[i - 1]))
		assert_gt(route[i].distance_to(route[i - 1]), 0.0, "no point twice in a row")
	assert_lt(longest, 13.0, "it holds the points of the roads' own lines")
	for corner: Vector2 in corners.slice(1):
		assert_lt(MapGeo.distance_to_polyline(corner, route), NEAR, str(corner))
	assert_almost_eq(MapGeo.polyline_length(route), roads.route_length(&"from", &"to"), 0.05)
	var back := roads.route(&"to", &"from")
	back.reverse()
	assert_eq(back.size(), route.size())

func test_every_drive_time_agrees_with_a_plain_search_of_a_street_grid() -> void:
	# Seven streets each way of mixed kinds, 100 m apart, with every fifth crossing a pass.
	var kinds: Array[String] = ["local", "main", "boulevard", "parkway", "steep", "main", "local"]
	var list := []
	for i in 7:
		list.append(_road("we%d" % i, kinds[i], [0, i * 100, 600, i * 100]))
	for i in 7:
		var joins := []
		var passes := []
		for j in 7:
			if (i + j * 3) % 5 == 0:
				passes.append({"with": "we%d" % j, "how": "over"})
			else:
				joins.append({"with": "we%d" % j})
		list.append(_road("ns%d" % i, kinds[6 - i], [i * 100, 0, i * 100, 600], {"joins": joins, "passes": passes}))
	var places := {}
	for i in 7:
		places["w%d" % i] = Vector2(50, i * 100)
		places["n%d" % i] = Vector2(i * 100, 250)
	var roads := _roads(list, places)
	# Floyd's method over (street, crossing) pairs: 2 * 49 nodes.
	var time: Array[PackedFloat64Array] = []
	for n in 98:
		var row := PackedFloat64Array()
		row.resize(98)
		row.fill(INF)
		row[n] = 0.0
		time.append(row)
	for i in 7:
		for j in 7:
			var on_we := j * 7 + i    # street we_j at x = i
			var on_ns := 49 + i * 7 + j    # street ns_i at y = j
			if (i + j * 3) % 5 != 0:
				time[on_we][on_ns] = 0.0
				time[on_ns][on_we] = 0.0
			if i < 6:
				time[on_we][on_we + 1] = 100.0 / MapRoads.SPEED[StringName(kinds[j])]
				time[on_we + 1][on_we] = time[on_we][on_we + 1]
			if j < 6:
				time[on_ns][on_ns + 1] = 100.0 / MapRoads.SPEED[StringName(kinds[6 - i])]
				time[on_ns + 1][on_ns] = time[on_ns][on_ns + 1]
	for k in 98:
		for a in 98:
			for b in 98:
				time[a][b] = minf(time[a][b], time[a][k] + time[k][b])
	var wrong := 0
	for w in 7:
		for n in 7:
			var expected := INF
			for i: int in [0, 1]:
				for j: int in [2, 3]:
					expected = minf(expected, 50.0 / MapRoads.SPEED[StringName(kinds[w])] + time[w * 7 + i][49 + n * 7 + j]
						+ 50.0 / MapRoads.SPEED[StringName(kinds[6 - n])])
			var from := StringName("w%d" % w)
			var to := StringName("n%d" % n)
			wrong += int(absf(roads.drive_time(from, to) - expected) > 0.1 or absf(roads.drive_time(to, from) - expected) > 0.1)
	assert_eq(wrong, 0)

# --- The small map ---

## Metres in the game along real places, given in (E, N) thousandths of a degree, walked in short steps.
func _walk(places: Array[Vector2]) -> float:
	var total := 0.0
	for i in range(1, places.size()):
		var from := MapGeo.to_real(LAT + places[i - 1].y / 1000.0, LON + places[i - 1].x / 1000.0, LAT, LON)
		var to := MapGeo.to_real(LAT + places[i].y / 1000.0, LON + places[i].x / 1000.0, LAT, LON)
		var last := _small_warp.to_game(from)
		for j in range(1, 1001):
			var next := _small_warp.to_game(from.lerp(to, j / 1000.0))
			total += last.distance_to(next)
			last = next
	return total

# --- Trails ---

## The small map with two more places, one on each side of the way that Main Street and Bridge Street take round
## by North Parkway, and with these roads added.
func _small_with(added: Array) -> MapRoads:
	var files := {}
	for file in MapData.FILES:
		files[file] = JSON.parse_string(FileAccess.get_file_as_string("%s/%s.json" % [SMALL, file]))
	for place: Array in [["on_the_hill", [40.0045, -79.9755]], ["by_the_bridge", [40.0005, -79.9795]]]:
		files["map"]["anchors"].append({"id": place[0], "name": place[0], "kind": "landmark", "ref": "hand", "real": place[1],
			"height_real_m": 200.0, "source": "hand: made up for the test", "routable": true})
	files["roads"].append_array(added)
	var ref := MapReference.load_from(SMALL + "/reference")
	var data := MapData.from_tables(files, ref)
	assert_eq(data.errors, PackedStringArray())
	return MapRoads.make(data, MapWarp.make(data, ref), null)

## Straight from Main Street to Bridge Street, over both places and joined to both streets.
func _short_cut(kind: String) -> Dictionary:
	return {"id": "short_cut", "name": "Short Cut", "kind": kind, "source": "hand: made up for the test", "lanes_each_way": 1,
		"points_real": [[40.005, -79.975], [40.0, -79.98]], "joins": [{"with": "main_st"}, {"with": "bridge_st"}]}

func test_a_trail_changes_no_drive() -> void:
	var without := _small_with([])
	var with_trail := _small_with([_short_cut("trail")])
	assert_eq(with_trail.unjoined_crossings(), [] as Array[Dictionary])
	var from := &"on_the_hill"
	var to := &"by_the_bridge"
	var by_street := _small_with([_short_cut("local")])
	assert_lt(by_street.drive_time(from, to), without.drive_time(from, to) / 2.0, "a street there would halve the drive")
	var every_kind := MapData.ROAD_KINDS.duplicate()
	assert_lt(with_trail.drive_time(from, to, every_kind), without.drive_time(from, to) / 2.0, "and so would the trail")
	var stops: Array[StringName] = [from, to, &"downtown_centre", &"the_hill_centre", &"highland_park_centre", &"highland_park_entrance",
		&"southview_centre"]
	var mains: Array[StringName] = [&"main"]
	for start in stops:
		for end in stops:
			var drive := "%s to %s" % [start, end]
			for kinds: Array[StringName] in [[] as Array[StringName], mains]:
				# The trail's junctions cut the streets into more stretches, and adding those up rounds another way.
				assert_almost_eq(with_trail.drive_time(start, end, kinds), without.drive_time(start, end, kinds), 0.000001, drive)
				assert_almost_eq(with_trail.route_length(start, end, kinds), without.route_length(start, end, kinds), 0.00001, drive)
				assert_eq(with_trail.route(start, end, kinds), without.route(start, end, kinds), drive)
				assert_eq(with_trail.legs(start, end, kinds).map(func(leg: MapGraph.Leg) -> StringName: return leg.road.id),
					without.legs(start, end, kinds).map(func(leg: MapGraph.Leg) -> StringName: return leg.road.id), drive)

func test_a_trail_is_ridden_when_it_is_asked_for() -> void:
	var roads := _small_with([_short_cut("trail")])
	var trail: Array[StringName] = [&"trail"]
	var length := roads.route_length(&"on_the_hill", &"by_the_bridge", trail)
	assert_almost_eq(length, 0.8 * MapGeo.polyline_length(roads.line(&"short_cut")), 2.0, "both places are on it, a tenth of the way in from its ends")
	assert_almost_eq(roads.drive_time(&"on_the_hill", &"by_the_bridge", trail), length / 9.0, 0.0001)
	assert_eq(roads.drive_time(&"on_the_hill", &"highland_park_centre", trail), INF, "no trail comes near the second")

func test_no_kinds_means_every_kind_but_the_trail() -> void:
	assert_eq(MapRoads.CAR_KINDS, MapData.ROAD_KINDS.filter(func(kind: StringName) -> bool: return kind != &"trail"))
	assert_true(MapData.ROAD_KINDS.has(&"trail"))
	assert_eq(MapGraph.kind_bits([]), MapGraph.kind_bits(MapRoads.CAR_KINDS))
	assert_eq(MapGraph.kind_bits([]) & MapGraph.kind_bits([&"trail"]), 0)

func test_a_place_on_a_trail_drives_from_the_nearest_street() -> void:
	var places := {"west": Vector2(0, 0), "east": Vector2(400, 0)}
	var trail := _road("t", "trail", [-50, 0, 450, 0])
	var roads := _roads([trail, _road("a", "local", [0, 60, 400, 60])], places)
	assert_almost_eq(roads.drive_time(&"west", &"east"), 400.0 / 11.2, 0.02)
	assert_almost_eq(roads.route(&"west", &"east")[0], Vector2(0, 60), Vector2(NEAR, NEAR))
	assert_eq(_roads([trail], places).drive_time(&"west", &"east"), INF, "with a trail alone there is no drive")

func test_a_trail_may_cross_all_but_parkways_and_ramps_with_nothing_declared() -> void:
	for kind in MapData.ROAD_KINDS:
		var is_due := kind in [&"parkway", &"ramp"]
		var road := _road("a", str(kind), [-100, 0, 100, 0])
		for ways: Array in [[30, -100, 30, 100], [30, 12, 30, 100]]:    # across it, and stopping 12 m short of it
			var trail := _road("t", "trail", ways)
			var at := Vector2(ways[0], maxf(ways[1], 0.0))
			for pair: Array in [[road, trail], [trail, road]]:
				var listed: Array[Vector2] = []
				if is_due:
					listed.append(at)
				_assert_listed(_roads(pair), listed)
			_assert_listed(_roads([road, trail.merged(_passing("a"))]), [])
			_assert_listed(_roads([road, trail.merged(_join("a"))]), [])

func test_a_level_crossing_is_a_trail_and_a_road_that_cross_with_nothing_declared() -> void:
	var street := _road("a", "main", [-100, 0, 100, 0])
	var trail := _road("t", "trail", [30, -100, 30, 100])
	for pair: Array in [[street, trail], [trail, street]]:
		var found := _roads(pair).level_crossings()
		assert_eq(found.size(), 1)
		if found.size() == 1:
			assert_eq([found[0]["trail"], found[0]["road"]], [&"t", &"a"])
			assert_lt(Vector2(30, 0).distance_to(found[0]["at"]), NEAR)
			assert_eq([found[0]["trail_m"], found[0]["road_m"]], [0.0, 0.0], "without heights")
	var none: Array[Dictionary] = []
	assert_eq(_roads([street, trail.merged(_join("a"))]).level_crossings(), none, "joined")
	assert_eq(_roads([street, trail.merged(_passing("a"))]).level_crossings(), none, "declared to pass")
	assert_eq(_roads([_road("a", "parkway", [-100, 0, 100, 0]), trail]).level_crossings(), none, "a parkway: that is listed as left open")
	assert_eq(_roads([_road("a", "main", [-100, 0, 0, 0, 60, 0, 100, 0], _span(1, 2)), trail]).level_crossings(), none, "under a bridge")
	assert_eq(_roads([street, _road("t", "trail", [30, 12, 30, 100])]).level_crossings(), none, "a trail that stops short of the street")
	assert_eq(_roads([street, _road("b", "local", [30, -100, 30, 100], _join("a"))]).level_crossings(), none, "two streets")

func test_a_trail_joins_a_street_only_where_it_says_so() -> void:
	var places := {"west": Vector2(-100, 0), "south": Vector2(30, 100)}
	var street := _road("a", "main", [-100, 0, 100, 0])
	var ways := [30, -100, 30, 100]
	var both: Array[StringName] = [&"main", &"trail"]
	var level := _roads([street, _road("t", "trail", ways)], places)
	assert_eq(level.junctions.size(), 0)
	assert_eq(level.drive_time(&"west", &"south", both), INF)
	var joined := _roads([street, _road("t", "trail", ways, _join("a"))], places)
	assert_almost_eq(joined.drive_time(&"west", &"south", both), 130.0 / 13.0 + 100.0 / 9.0, 0.03)
	assert_almost_eq(joined.route_length(&"west", &"south"), 130.0, 0.2, "and a car stops on the street, at the place nearest")

func test_a_trail_that_meets_itself_is_listed_like_any_road() -> void:
	_assert_listed(_roads([_road("t", "trail", [0, 0, 200, 0, 200, 100, 100, 100, 100, -100])]), [Vector2(100, 0)])

# --- Loops ---

func test_a_loop_of_two_halves_is_gone_round_the_shorter_way() -> void:
	var short_half := _road("short", "local", [0, 0, 50, 50, 0, 100]).merged({"name": "Loop Drive"}, true)
	var long_half := _road("long", "local", [0, 0, -150, 50, 0, 100]).merged({"name": "Loop Drive"}, true)
	var street := _road("street", "local", [0, -100, 0, 0], {"joins": [{"with": "short"}, {"with": "long"}]})
	var way := 100.0 + 2.0 * Vector2(50, 50).length()
	for halves: Array in [[short_half, long_half.merged(_join("short"))], [long_half, short_half.merged(_join("long"))]]:
		var roads := _roads(halves + [street], {"south": Vector2(0, -100), "north": Vector2(0, 100), "west": Vector2(-150, 50)})
		_assert_listed(roads, [])
		assert_almost_eq(roads.route_length(&"south", &"north"), way, 0.3)
		assert_almost_eq(roads.route_length(&"north", &"south"), way, 0.3)
		assert_almost_eq(roads.drive_time(&"south", &"north"), way / 11.2, 0.03)
		assert_almost_eq(roads.route_length(&"south", &"west"), 100.0 + Vector2(150, 50).length(), 0.3, "and the longer half can be driven too")

func test_the_quickest_route_takes_the_parkway_and_the_main_street_only_route_does_not() -> void:
	var quick := _small.drive_time(&"downtown_centre", &"highland_park_entrance")
	var slow := _small.drive_time(&"downtown_centre", &"highland_park_entrance", [&"main"])
	assert_lt(quick, slow)
	# By main streets: along Main Street to its corner with Highland Avenue, and up that.
	assert_almost_eq(slow, _walk([Vector2(10, 2), Vector2(50, 10), Vector2(50, 28)]) / 13.0, 0.5)
	# By the parkway: back along Main Street to where the parkway starts, and all the way on it.
	assert_almost_eq(quick, _walk([Vector2(10, 2), Vector2(8, 1.6)]) / 13.0
		+ _walk([Vector2(8, 1.6), Vector2(12, 7), Vector2(20, 12), Vector2(40, 26), Vector2(50, 28)]) / 26.8, 0.5)
	for p in _small.route(&"downtown_centre", &"highland_park_entrance", [&"main"]):
		assert_lt(minf(MapGeo.distance_to_polyline(p, _small.line(&"main_st")), MapGeo.distance_to_polyline(p, _small.line(&"highland_ave"))), 0.01)

func test_the_small_map_has_no_crossing_left_open_and_a_way_over_the_bridge() -> void:
	assert_eq(_small.unjoined_crossings(), [] as Array[Dictionary])
	assert_lt(_small.drive_time(&"downtown_centre", &"southview_centre"), 400.0)
	assert_eq(_small.drive_time(&"downtown_centre", &"the_overlook"), INF)

# --- The real roads ---

## Every road of the table at settings the map may use, with nothing declared but what `more` holds for
## a road's id, and with these roads and routable places added, whose points are in real metres.
func _real_roads(centre: float, radius: float, city: float, more: Dictionary = {}, added: Array = [], places: Dictionary = {}) -> Array:
	var ref := MapReference.load_from(REAL)
	var list := []
	for item: Dictionary in JSON.parse_string(FileAccess.get_file_as_string(REAL + "/roads.json"))["items"]:
		list.append({"id": item["id"], "name": item["name"], "kind": "main", "source": item["id"], "lanes_each_way": 1,
			"points_real": item["line"]}.merged(more.get(item["id"], {})))
	for road: Dictionary in added:
		road["points_real"] = road["points_real"].map(_real_ll)
		list.append(road)
	var anchors := []
	for id: String in places:
		anchors.append({"id": id, "name": id, "kind": "landmark", "ref": "hand", "real": _real_ll(places[id]), "height_real_m": 220.0,
			"source": "hand: made up for the test", "routable": true})
	var data := MapData.from_tables({"map": {
		"origin": {"lat": REAL_LAT, "lon": REAL_LON, "source": "made up for the test"}, "river_level_real_m": 216.0,
		"condense": {"centre_radius_real_m": radius, "centre_factor": centre, "city_factor": city,
			"sectors": [{"bearing_deg": 0.0, "city_radius_real_m": 9000.0, "outer_factor": 0.2}]},
		"anchors": anchors, "required_places": [], "targets": [], "links": [], "exceptions": []}, "roads": list}, ref)
	assert_eq(data.errors, PackedStringArray())
	var warp := MapWarp.make(data, ref)
	var started := Time.get_ticks_msec()
	var roads := MapRoads.make(data, warp, null)
	assert_lt((Time.get_ticks_msec() - started) / 1000.0, 10.0, "seconds")
	return [roads, data, warp]

func _real_ll(p: Vector2) -> Array:
	return [REAL_LAT - rad_to_deg(p.y / MapGeo.EARTH_RADIUS_M), REAL_LON + rad_to_deg(p.x / (MapGeo.EARTH_RADIUS_M * cos(deg_to_rad(REAL_LAT))))]

func test_the_stretch_that_carson_street_and_route_837_share_can_be_left_all_along_it() -> void:
	# A side street leaves Route 837 where Carson Street runs a metre beside it for hundreds of metres.
	var corner := Vector2(2156.0, 1429.0)
	for set: Array in [[0.5, 2000.0, 0.2], [0.6, 1500.0, 0.28], [0.5, 1500.0, 0.18]]:
		var side := {"id": "side", "name": "Side", "kind": "main", "source": "hand: made up for the test", "lanes_each_way": 1,
			"points_real": [corner, corner + Vector2(0.0, 300.0)], "joins": [{"with": "road:route-837"}], "passes": [{"with": "road:carson-st", "how": "over"}]}
		var roads: MapRoads = _real_roads(set[0], set[1], set[2], {"road:carson-st": {"joins": [{"with": "road:route-837"}]}}, [side],
			{"on_carson": corner - Vector2(0.0, 30.0), "side_end": corner + Vector2(0.0, 300.0)})[0]
		assert_eq(_pair_places(roads, &"road:carson-st", &"road:route-837"), [])
		var own := MapGeo.polyline_length(roads.line(&"side"))
		assert_between(roads.route_length(&"on_carson", &"side_end"), own - 1.0, own + 15.0, str(set))
		var stretch := roads.junctions.filter(func(j: MapRoads.Junction) -> bool: return j.a.id == &"road:carson-st" and j.b.id == &"road:route-837")
		assert_gt(stretch.size(), 100)
		var most := 0.0
		for i in range(1, stretch.size()):
			var from: MapRoads.Junction = stretch[i - 1]
			var to: MapRoads.Junction = stretch[i]
			var parted := false    # past the end of the stretch they part, and cross once more
			for p in from.b.piece(from.b_m, to.b_m):
				parted = parted or MapGeo.distance_to_polyline(p, from.a.line) > 2.9
			if not parted:
				most = maxf(most, maxf(absf(to.a_m - from.a_m), absf(to.b_m - from.b_m)))
		gut.p("Carson Street and Route 837 at %s: %d junctions, the largest gap %.1f m" % [set, stretch.size(), most])
		assert_between(most, 1.0, 20.0)

## Where two real lines meet, as metres along `a`: every segment of one against every segment of the
## other, by which side of each line the other's ends lie on, and every corner both of them have.
## Places between which the two are never 8 real metres apart are one, and the first of them counts.
## Python run on the table by itself finds the same 36 places, and the stretch that Carson Street and
## Route 837 share.
func _plain_meetings(a: PackedVector2Array, b: PackedVector2Array) -> Array[float]:
	var found: Array[float] = []
	var walked := 0.0
	for i in a.size():
		if b.has(a[i]):
			found.append(walked)
		if i == a.size() - 1:
			break
		for j in range(1, b.size()):
			var from_b := _side(b[j - 1], b[j], a[i])
			var to_b := _side(b[j - 1], b[j], a[i + 1])
			var from_a := _side(a[i], a[i + 1], b[j - 1])
			var to_a := _side(a[i], a[i + 1], b[j])
			if from_b * to_b < 0.0 and from_a * to_a < 0.0:
				found.append(walked + a[i].distance_to(a[i + 1]) * from_b / (from_b - to_b))
		walked += a[i].distance_to(a[i + 1])
	found.sort()
	var out: Array[float] = []
	for i in found.size():
		var apart := i == 0
		if i > 0:
			for k in 201:
				apart = apart or MapGeo.distance_to_polyline(_along(a, lerpf(found[i - 1], found[i], k / 200.0)), b) > 8.0
		if apart:
			out.append(found[i])
	return out

## The ends of two lines in the game that are within 15 m of the other line, and more than 30 m along their
## own line from every place where the two meet: a road that has just crossed the other is not one that stops
## short of it. Of an end of each that are within 15 m of each other, only the first counts.
func _plain_near_misses(a: PackedVector2Array, b: PackedVector2Array, met: PackedVector2Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	var ends_taken := PackedVector2Array()
	# The end nearest the other road first, as the roads take them: where an end of each stops short of
	# the other at one place, as Second Avenue and Route 885 do at the Glenwood Bridge, that is the one listed.
	var ends: Array[Vector3] = []    # the end, and how far it is from the other road
	var past_a_meeting := {}    # the end -> metres along its own line to the nearest place where the two meet
	for lines: Array in [[a, b], [b, a]]:
		for end: Vector2 in [lines[0][0], lines[0][lines[0].size() - 1]]:
			ends.append(Vector3(end.x, end.y, MapGeo.distance_to_polyline(end, lines[1])))
			var least := INF
			for place in met:
				least = minf(least, absf(_metres_to(lines[0], end) - _metres_to(lines[0], place)))
			past_a_meeting[end] = minf(least, past_a_meeting.get(end, INF))
	ends.sort_custom(func(e: Vector3, f: Vector3) -> bool: return e.z < f.z)
	for found in ends:
		var end := Vector2(found.x, found.y)
		if found.z <= 15.0 and past_a_meeting[end] > 30.0 and _least_gap(end, ends_taken) > 15.0:
			out.append(end)
			ends_taken.append(end)
	return out

## How far along a line the place on it nearest `p` is.
func _metres_to(line: PackedVector2Array, p: Vector2) -> float:
	var best := 0.0
	var least := INF
	var so_far := 0.0
	for i in range(1, line.size()):
		var on := Geometry2D.get_closest_point_to_segment(p, line[i - 1], line[i])
		if on.distance_to(p) < least:
			least = on.distance_to(p)
			best = so_far + line[i - 1].distance_to(on)
		so_far += line[i - 1].distance_to(line[i])
	return best

func _least_gap(p: Vector2, places: PackedVector2Array) -> float:
	var least := INF
	for place in places:
		least = minf(least, p.distance_to(place))
	return least

func _side(from: Vector2, to: Vector2, p: Vector2) -> float:
	return (to.x - from.x) * (p.y - from.y) - (to.y - from.y) * (p.x - from.x)

func _along(line: PackedVector2Array, metres: float) -> Vector2:
	for i in range(1, line.size()):
		var step := line[i - 1].distance_to(line[i])
		if metres <= step:
			return line[i - 1].lerp(line[i], metres / step)
		metres -= step
	return line[line.size() - 1]

func test_the_real_roads_meet_where_a_plain_search_of_the_real_lines_finds_them() -> void:
	for set: Array in [[0.5, 2000.0, 0.2], [0.6, 1500.0, 0.28], [0.5, 1500.0, 0.18]]:
		var built := _real_roads(set[0], set[1], set[2])
		var roads: MapRoads = built[0]
		var data: MapData = built[1]
		var warp: MapWarp = built[2]
		var listed := {}    # the two ids -> places
		for entry in roads.unjoined_crossings():
			listed.get_or_add([entry["a"], entry["b"]], []).append(entry["at"])
		var total := 0
		var near_misses := 0
		for road in data.roads:
			var line: PackedVector2Array = road["points_real"]
			var itself := _pair_places(roads, road["id"], road["id"])
			if road["id"] == &"road:reservoir-dr":
				# The table's one closed line. The map file has to split it, and this is how it is told so.
				assert_eq(itself.size(), 1)
				assert_lt(warp.to_game(line[0]).distance_to(itself[0]), 0.11, "where it closes")
			else:
				assert_eq(itself, [], "no other road of the table meets itself: %s" % road["id"])
		for i in data.roads.size():
			for j in range(i + 1, data.roads.size()):
				var pair := [data.roads[i]["id"], data.roads[j]["id"]]
				var line: PackedVector2Array = data.roads[i]["points_real"]
				var other: PackedVector2Array = data.roads[j]["points_real"]
				var expected := _plain_meetings(line, other)
				var places: Array = listed.get(pair, [])
				var where := "%s %s %s" % [set, pair, places]
				var met := PackedVector2Array()
				for metres in expected:
					met.append(warp.to_game(_along(line, metres)))
				# The near misses come after the places where the two meet.
				var near := _plain_near_misses(warp.line_to_game(line), warp.line_to_game(other), met)
				near_misses += near.size()
				assert_gte(places.size(), near.size(), where)
				for k in mini(near.size(), places.size()):
					# To within a touch: an end nearer than that is listed at the place it touches.
					assert_lt(_least_gap(places[places.size() - 1 - k], near), 0.11, where)
				places = places.slice(0, maxi(places.size() - near.size(), 0))
				if pair == [&"road:carson-st", &"road:route-837"]:
					# They share 9 km. Where it ends the two part by 9 real metres and cross once more, 130 m
					# on, which is one stretch or two according to how small the warp makes those 9 metres.
					assert_between(places.size(), 1, 2, where)
					assert_lt(warp.to_game(_along(line, expected[0])).distance_to(places[0]), 0.01, where)
					assert_lt(warp.to_game(line[line.size() - 1]).distance_to(places[places.size() - 1]), 100.0 if places.size() == 2 else INF, where)
					continue
				total += expected.size()
				assert_eq(places.size(), expected.size(), where)
				for k in mini(places.size(), expected.size()):
					# At a narrow angle, a little sideways is a lot along.
					assert_lt(warp.to_game(_along(line, expected[k])).distance_to(places[k]), 5.0, where)
		# 36 among the 32 roads the table held at first, 37 more with the 36 main streets added for the areas,
		# and 61 more with the 23 streets added for round 1's roads and the five bridges that now run on
		# down their streets. 32 more with the 16 rows of round 2; Python finds these too.
		# One more where Bunkerhill Street, round 3's row, crosses North Highland Avenue, and one where Low Grade
		# Road leaves Pillow Avenue by Route 28's exit in Springdale township, for the owner's round 3 note 3. And one
		# where the way over the Panther Hollow Bridge touches the end of the Boulevard of the Allies. Three more with
		# South Bouquet Street, round 4's row: where Bates Street ends on it, and where it crosses Forbes and Fifth Avenue.
		assert_eq(total, 172)
		assert_gt(near_misses, 5)

func test_penn_avenue_is_as_long_as_the_condensing_makes_it() -> void:
	var built := _real_roads(0.5, 2000.0, 0.2)
	var roads: MapRoads = built[0]
	var data: MapData = built[1]
	var real := PackedVector2Array()
	for road in data.roads:
		if road["id"] == &"road:penn-ave":
			real = road["points_real"]
	assert_almost_eq(MapGeo.polyline_length(real), 14076.0, 5.0)
	# The bands worked out by hand, in 5 m steps: half the distance from the Point to 2 km, and a fifth past it.
	var expected := 0.0
	var fine := MapGeo.resample(real, 5.0)
	for i in range(1, fine.size()):
		expected += _by_hand(fine[i - 1]).distance_to(_by_hand(fine[i]))
	var length := MapGeo.polyline_length(roads.line(&"road:penn-ave"))
	assert_between(length, 14076.0 * 0.2, 14076.0 * 0.5)
	assert_between(length / expected, 0.95, 1.1, "the river floor moves it a little: %s for %s" % [length, expected])

func _by_hand(p: Vector2) -> Vector2:
	var d := p.length()
	return p.normalized() * (0.5 * d if d < 2000.0 else 1000.0 + 0.2 * (d - 2000.0))
