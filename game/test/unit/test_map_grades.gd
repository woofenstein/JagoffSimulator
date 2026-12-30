extends GutTest
## Road heights: graded to the cap of their kind with as little cut and fill as can be.
## The made-up maps are worked out in game metres, as in test_map_roads.gd: their warp halves everything,
## so a place is written into the file at twice its distance from the origin. Their ground is a function of
## the place in the game, so that depths can be worked out by hand.

const SMALL := "res://test/fixtures/map_small"
const REAL := "res://data/map/reference"
const LAT := 40.0
const LON := -80.0
const REAL_LAT := 40.441559    # the tip of the Point
const REAL_LON := -80.013367
const HALF: Dictionary = {"centre_radius_real_m": 100000.0, "centre_factor": 0.5, "city_factor": 0.5,
	"sectors": [{"bearing_deg": 0.0, "city_radius_real_m": 100000.0, "outer_factor": 0.5}]}
## The file holds millionths of a degree, a twentieth of a metre in the game, so a height on made-up
## ground is this near what it should be.
const NEAR := 0.05
## The kinds of tools/mapref/road_list.json, which are a first guess. The rest are main streets.
const REAL_PARKWAYS: Array[String] = ["i-376", "route-28", "i-279", "i-579"]
const REAL_BOULEVARDS: Array[String] = ["bigelow-blvd", "mcknight-rd", "blvd-of-the-allies", "saw-mill-run-blvd", "liberty-tunnel", "liberty-bridge", "highland-park-bridge"]

## Ground worked out in the test.
class Ground extends MapHeights:
	var rule: Callable
	var wet: Callable    # whether a place is by the water. Without it none is.

	func height_at(game: Vector2) -> float:
		return rule.call(game)

	func is_by_water(game: Vector2) -> bool:
		return wet.is_valid() and wet.call(game)

var _data: MapData    # of the map made last
var _real: MapRoads
var _real_field: MapHeights

func before_all() -> void:
	var ref := MapReference.load_from(REAL)
	var list := []
	for item: Dictionary in JSON.parse_string(FileAccess.get_file_as_string(REAL + "/roads.json"))["items"]:
		var slug: String = item["id"].trim_prefix("road:")
		list.append({"id": item["id"], "name": item["name"], "source": item["id"], "lanes_each_way": 1, "points_real": item["line"],
			"kind": "parkway" if slug in REAL_PARKWAYS else "boulevard" if slug in REAL_BOULEVARDS else "main"})
	var data := _tables(list, ref, REAL_LAT, REAL_LON, {"centre_radius_real_m": 2000.0, "centre_factor": 0.5, "city_factor": 0.2,
		"sectors": [{"bearing_deg": 0.0, "city_radius_real_m": 9000.0, "outer_factor": 0.2}]}, 216.0)
	var warp := MapWarp.make(data, ref)
	_real_field = MapHeights.make(data, ref, warp, Rect2(-7000.0, -7000.0, 14000.0, 14000.0))
	var flat := Time.get_ticks_usec()
	MapRoads.make(data, warp, null)
	var started := Time.get_ticks_usec()
	_real = MapRoads.make(data, warp, _real_field)
	var graded := Time.get_ticks_usec()
	MapGrades.make(_real.roads, _real.junctions, data, _real_field)
	gut.p("Real roads: made in %.0f ms (without heights %.0f ms), of which grading %.0f ms" % [
		(graded - started) / 1000.0, (started - flat) / 1000.0, (Time.get_ticks_usec() - graded) / 1000.0])
	assert_lt((graded - started) / 1000000.0, 10.0, "seconds")

# --- Building a map in the test ---

func _ll(game: Vector2) -> Array:
	var p := game * 2.0
	return [snappedf(LAT - rad_to_deg(p.y / MapGeo.EARTH_RADIUS_M), 0.000001),
		snappedf(LON + rad_to_deg(p.x / (MapGeo.EARTH_RADIUS_M * cos(deg_to_rad(LAT)))), 0.000001)]

## `points` are x, y, x, y in game metres. `more` holds joins, passes, spans and y_overrides.
func _road(id: String, kind: String, points: Array, more: Dictionary = {}) -> Dictionary:
	var line := []
	for i in range(0, points.size(), 2):
		line.append(_ll(Vector2(points[i], points[i + 1])))
	return {"id": id, "name": id, "kind": kind, "source": "hand: made up for the test", "lanes_each_way": 1,
		"points_real": line}.merged(more)

## A road along y = 0 with its points at these x.
func _street(kind: String, xs: Array, more: Dictionary = {}) -> Dictionary:
	var points := []
	for x: float in xs:
		points.append_array([x, 0.0])
	return _road("a", kind, points, more)

func _join(with: String, interchange: bool = false) -> Dictionary:
	return {"joins": [{"with": with, "interchange": interchange}]}

func _span(from: int, to: int, kind: String = "bridge") -> Dictionary:
	return {"spans": [{"kind": kind, "from": from, "to": to, "link": "link"}]}

func _tables(roads: Array, ref: MapReference, lat: float, lon: float, condense: Dictionary, river_level: float) -> MapData:
	var data := MapData.from_tables({"map": {
		"origin": {"lat": lat, "lon": lon, "source": "made up for the test"},
		"river_level_real_m": river_level, "condense": condense, "anchors": [], "required_places": [], "targets": [],
		"links": [{"id": "link", "name": "Link", "kind": "bridge", "road": roads[0]["id"]}], "exceptions": []},
		"roads": roads}, ref)
	assert_eq(data.errors, PackedStringArray())
	return data

## `rule` gives the height of the ground at a place in the game, and `wet` whether that is by the water. Without
## a rule there are no heights. `shores` and `islands` are the corners of the water itself, and of land in it.
func _roads(roads: Array, rule: Callable = Callable(), wet: Callable = Callable(), shores: Array = [], islands: Array = []) -> MapRoads:
	var ref := MapReference.from_tables({} if shores.is_empty() else {"water": {"source": "test", "items": [
		{"id": "river:a", "name": "A", "polygons": shores.map(_ring), "islands": islands.map(_ring)}]}})
	_data = _tables(roads, ref, LAT, LON, HALF.duplicate(true), 200.0)
	return MapRoads.make(_data, MapWarp.make(_data, ref), _ground(rule, wet))

func _ring(corners: PackedVector2Array) -> Array:
	return (Array(corners) + [corners[0]]).map(_ll)

func _ground(rule: Callable, wet: Callable) -> MapHeights:
	if not rule.is_valid():
		return null
	var ground := Ground.new()
	ground.rule = rule
	ground.wet = wet
	return ground

## The heights of the roads made last, at any place on them.
func _grades(roads: MapRoads, rule: Callable = Callable(), wet: Callable = Callable()) -> MapGrades:
	return MapGrades.make(roads.roads, roads.junctions, _data, _ground(rule, wet))

func _level(_p: Vector2) -> float:
	return 0.0

## 0 to the west and 12 m to the east, by a bank from x = -10 to 10.
func _bank(p: Vector2) -> float:
	return clampf(6.0 + p.x * 0.6, 0.0, 12.0)

# --- Passes ---

func test_a_pass_gives_the_height_of_each_road_where_there_is_least_room() -> void:
	# b crosses a twice, 8 m over it to the west and 3 m over it to the east.
	var a := _street("main", [-300, -100, 100, 300], {"y_overrides": {"1": 2.0, "2": 2.0}})
	var heights := {"1": 10.0, "4": 5.0}
	# declared on b as over or under -> the roads that puts over and under, where the least room is, and the heights there
	var cases := {"over": [&"b", &"a", Vector2(100, 0), 5.0, 2.0], "under": [&"a", &"b", Vector2(-100, 0), 2.0, 10.0]}
	for how: String in cases:
		var b := _road("b", "main", [-100, -200, -100, 0, -100, 200, 100, 200, 100, 0, 100, -200],
			{"y_overrides": heights, "passes": [{"with": "a", "how": how}]})
		for list: Array in [[a, b], [b, a]]:
			var passes := _roads(list, _level).passes()
			assert_eq(passes.size(), 1)
			var found: Dictionary = passes[0]
			assert_eq([found["over"], found["under"], found["places"], found["is_touching"]], [cases[how][0], cases[how][1], 2, true])
			assert_almost_eq(found["at"], cases[how][2], Vector2(0.1, 0.1), how)
			assert_almost_eq(found["over_m"], cases[how][3], 0.05, how)
			assert_almost_eq(found["under_m"], cases[how][4], 0.05, how)

# --- Level crossings ---

func test_a_level_crossing_gives_the_height_of_the_trail_and_of_the_road_it_crosses() -> void:
	# The trail crosses a twice with nothing declared, 3 m over it to the west and level with it to the east.
	var a := _street("main", [-300, -100, 100, 300], {"y_overrides": {"1": 2.0, "2": 2.0}})
	var t := _road("t", "trail", [-100, -200, -100, 0, -100, 200, 100, 200, 100, 0, 100, -200], {"y_overrides": {"1": 5.0, "4": 2.0}})
	for list: Array in [[a, t], [t, a]]:
		var found := _roads(list, _level).level_crossings()
		assert_eq(found.size(), 2)
		if found.size() != 2:
			continue
		found.sort_custom(func(one: Dictionary, two: Dictionary) -> bool: return one["at"].x < two["at"].x)
		for i in 2:
			assert_eq([found[i]["trail"], found[i]["road"]], [&"t", &"a"])
			assert_almost_eq(found[i]["at"], [Vector2(-100, 0), Vector2(100, 0)][i], Vector2(0.1, 0.1))
			assert_almost_eq(found[i]["trail_m"], [5.0, 2.0][i], 0.05)
			assert_almost_eq(found[i]["road_m"], 2.0, 0.05)

# --- Following the ground ---

func test_a_road_up_a_10_percent_slope_reports_10_percent() -> void:
	var roads := _roads([_street("main", [0, 400])], func(p: Vector2) -> float: return 0.1 * p.x)
	assert_almost_eq(roads.steepest_pct(&"a"), 10.0, 0.5)
	assert_almost_eq(roads.deepest_cut(&"a")["depth_m"], 0.0, NEAR)

func test_ground_within_the_cap_is_followed() -> void:
	# Rolling ground, 14 % at its steepest, under a main street with a bend.
	var rolling := func(p: Vector2) -> float: return 20.0 + 5.6 * sin(p.x / 40.0)
	var roads := _roads([_road("a", "main", [0, 0, 210, 0, 300, 90, 700, 90])], rolling)
	var profile := roads.profile(&"a")
	assert_lt(roads.deepest_cut(&"a")["depth_m"], NEAR)
	for i in profile.size() - 1:
		assert_almost_eq(profile[i], rolling.call(roads.roads[0].at(25.0 * i)), NEAR + 0.05, str(i))
	assert_between(roads.steepest_pct(&"a"), 12.0, 14.0)

func test_a_profile_has_a_height_every_25_m_and_one_at_the_end() -> void:
	var slope := func(p: Vector2) -> float: return 0.1 * p.x
	for set: Array in [[110.0, 6], [130.0, 7], [10.0, 2]]:
		var roads := _roads([_street("main", [0, set[0]])], slope)
		var profile := roads.profile(&"a")
		assert_eq(profile.size(), set[1], str(set))
		for i in profile.size() - 1:
			assert_almost_eq(profile[i], 2.5 * i, NEAR)
		assert_almost_eq(profile[profile.size() - 1], 0.1 * set[0], NEAR)
		assert_almost_eq(roads.steepest_pct(&"a"), 10.0, 0.2, "also over the short last piece")

func test_a_road_a_whole_number_of_steps_long_has_no_extra_height() -> void:
	# The road is set to 100 m exactly, which the file cannot give.
	for length: float in [100.0, 100.0000001, 99.9999999]:
		var road := MapRoads.Road.new()
		road.kind = &"main"
		road.line = PackedVector2Array([Vector2.ZERO, Vector2(100.0, 0.0)])
		road.along = PackedFloat64Array([0.0, length])
		road.vertex_m = road.along
		var data := MapData.new()
		data.roads = [{"y_overrides": {}}]
		assert_eq(MapGrades.make([road], [], data, null).profile(road).size(), 5, str(length))

func test_a_short_last_piece_is_measured_over_25_m() -> void:
	# Level for 100 m, then 24 % for the last 10: 2.4 m in 25 is 9.6 %.
	var roads := _roads([_street("local", [0, 100, 110])], func(p: Vector2) -> float: return maxf(0.0, p.x - 100.0) * 0.24)
	assert_almost_eq(roads.steepest_pct(&"a"), 9.6, 0.3)
	# A road of 10 m is measured from end to end.
	assert_almost_eq(_roads([_street("local", [100, 110])], func(p: Vector2) -> float: return maxf(0.0, p.x - 100.0) * 0.24).steepest_pct(&"a"), 24.0, 0.6)

# --- Cut and fill ---

func test_a_main_street_over_a_12_m_bank_is_graded_with_the_least_cut_and_fill() -> void:
	# The bank rises 12 m in 20 m, where 15 % allows 3. The other 9 m are shared: 4.5 m of fill at its
	# foot and 4.5 m of cut at its top. No line within the cap does better, as it is at most 3 m higher
	# at the top than at the foot. Past the foot the lowest line that is nowhere under the ground comes down
	# from 9 m at 15 %, the highest that is nowhere over it is at 0, and the road is half way between: at
	# 7.5 %, it is back on the ground in 60 m. Past the top it is the same upside down.
	var roads := _roads([_street("main", [-200, -10, 10, 200])], _bank)
	assert_almost_eq(roads.deepest_cut(&"a")["depth_m"], 4.5, NEAR)
	var grades := _grades(roads, _bank)
	for place: Array in [[-90.0, 0.0], [-70.0, 0.0], [-40.0, 2.25], [-10.0, 4.5], [0.0, 6.0], [10.0, 7.5], [40.0, 9.75], [70.0, 12.0], [90.0, 12.0]]:
		assert_almost_eq(grades.height_at(roads.roads[0], 200.0 + place[0]), place[1], NEAR, str(place))
	# On the bank itself it climbs at 15 %, but no 25 m of the profile lie wholly on that: (6 - 3.375) / 25.
	assert_almost_eq(roads.steepest_pct(&"a"), 10.5, 0.1)
	# On a bank 60 m long that rises 1 in 2, some do.
	var long := _roads([_street("main", [-200, -30, 30, 200])], func(p: Vector2) -> float: return clampf(15.0 + p.x * 0.5, 0.0, 30.0))
	assert_almost_eq(long.steepest_pct(&"a"), 15.0, 0.01)
	assert_almost_eq(long.deepest_cut(&"a")["depth_m"], (30.0 - 9.0) / 2.0, NEAR)

func test_a_parkway_over_the_same_bank_is_cut_deeper() -> void:
	# (12 - 0.08 * 20) / 2.
	assert_almost_eq(_roads([_street("parkway", [-200, -10, 10, 200])], _bank).deepest_cut(&"a")["depth_m"], 5.2, NEAR)
	assert_almost_eq(_roads([_street("steep", [-200, -10, 10, 200])], _bank).deepest_cut(&"a")["depth_m"], 2.5, NEAR)

func test_the_deepest_cut_is_named_with_its_place_and_its_sign() -> void:
	# A hill or a dip 12 m high and 20 m to either side, on a street held to 0 at both its feet: 15 % allows
	# 3 m at the middle, and the other 9 m are cut or fill.
	for up: float in [1.0, -1.0]:
		var roads := _roads([_street("main", [0, 200, 220, 240, 500], {"y_overrides": {"1": 0.0, "3": 0.0}})],
			func(p: Vector2) -> float: return up * maxf(0.0, 12.0 - 0.6 * absf(p.x - 220.0)))
		var deepest := roads.deepest_cut(&"a")
		assert_almost_eq(deepest["depth_m"], 9.0, NEAR)
		assert_lt(deepest["at"].distance_to(Vector2(220.0, 0.0)), 0.1)
		assert_eq(deepest["is_fill"], up < 0.0)

func test_of_a_cut_and_a_fill_as_deep_the_first_along_the_road_is_named() -> void:
	for set: Array in [[[-200, -10, 10, 200], Vector2(-10.0, 0.0), true], [[200, 10, -10, -200], Vector2(10.0, 0.0), false]]:
		var deepest := _roads([_street("main", set[0])], _bank).deepest_cut(&"a")
		assert_lt(deepest["at"].distance_to(set[1]), 0.1)
		assert_eq(deepest["is_fill"], set[2])

func test_limits_are_those_of_the_plan() -> void:
	assert_eq(MapRoads.CUT_LIMIT_M, {&"parkway": 10.0, &"ramp": 10.0, &"boulevard": 6.0, &"main": 6.0, &"local": 6.0, &"steep": 6.0,
		&"trail": 6.0})

func test_a_profile_is_not_held_to_the_limit() -> void:
	# 60 m in 20: (60 - 3) / 2.
	var roads := _roads([_street("main", [-400, -10, 10, 400])], func(p: Vector2) -> float: return _bank(p) * 5.0)
	assert_almost_eq(roads.deepest_cut(&"a")["depth_m"], 28.5, 0.2)
	assert_lt(roads.steepest_pct(&"a"), 15.01)

# --- Joins ---

## A main street along the foot of a bank 12 m high, and another from it up the bank.
func _at_the_foot(more: Dictionary) -> MapRoads:
	return _roads([_road("a", "main", [-200, 0, 0, 0, 200, 0]), _road("b", "main", [0, 0, 0, 20, 0, 200], more)], _rise)

func _rise(p: Vector2) -> float:
	return clampf(p.y * 0.6, 0.0, 12.0)

func test_two_joined_roads_have_one_height_at_their_junction() -> void:
	# Alone, a stays at 0, and b starts at (12 - 3) / 2 = 4.5.
	var joined := _at_the_foot(_join("a"))
	assert_almost_eq(joined.profile(&"b")[0], 4.5, NEAR)
	assert_almost_eq(joined.profile(&"a")[8], 4.5, NEAR, "a is raised with it")
	assert_almost_eq(joined.profile(&"a")[7], 4.5 - 25.0 * 0.075, NEAR, "and comes down on either side")
	assert_almost_eq(joined.profile(&"a")[9], 4.5 - 25.0 * 0.075, NEAR)
	var grades := _grades(joined, _rise)
	assert_almost_eq(grades.height_at(joined.roads[0], joined.junctions[0].a_m), grades.height_at(joined.roads[1], joined.junctions[0].b_m), 0.001)

func test_roads_that_meet_at_an_interchange_or_a_pass_or_undeclared_are_graded_apart() -> void:
	for more: Dictionary in [_join("a", true), {"passes": [{"with": "a", "how": "over"}]}, {}]:
		var roads := _at_the_foot(more)
		assert_almost_eq(roads.profile(&"b")[0], 4.5, NEAR, str(more))
		assert_almost_eq(roads.profile(&"a")[8], 0.0, NEAR, str(more))
		assert_almost_eq(roads.deepest_cut(&"a")["depth_m"], 0.0, NEAR, str(more))

func test_a_road_that_stops_short_of_the_one_it_joins_is_level_with_it() -> void:
	# b starts 12 m up the bank from a, on ground 7.2 m higher, and is one place with it.
	var roads := _roads([_road("a", "main", [-200, 0, 200, 0]), _road("b", "main", [0, 12, 0, 20, 0, 200], _join("a"))], _rise)
	assert_almost_eq(roads.profile(&"a")[8], roads.profile(&"b")[0], NEAR)
	# The top of the bank is 8 m from there: (12 - 0.15 * 8) / 2 of fill at a.
	assert_almost_eq(roads.deepest_cut(&"a")["depth_m"], 5.4, NEAR)

func test_a_shared_stretch_is_level_across_all_along() -> void:
	# b runs 1 m beside a. The ground is 1.5 m higher on its side.
	var side := func(p: Vector2) -> float: return _bank(p - Vector2(150.0, 0.0)) + 1.5 * clampf(p.y, 0.0, 1.0)
	var roads := _roads([_road("a", "main", [-100, 50, 0, 0, 300, 0, 400, 50]),
		_road("b", "boulevard", [-100, -50, 0, 0, 10, 1, 290, 1, 300, 0, 400, -50], _join("a"))], side)
	var grades := _grades(roads, side)
	assert_gt(roads.junctions.size(), 20)
	for junction in roads.junctions:
		assert_almost_eq(grades.height_at(junction.a, junction.a_m), grades.height_at(junction.b, junction.b_m), 0.001)
	assert_lt(roads.steepest_pct(&"b"), 10.01)
	assert_lt(roads.steepest_pct(&"a"), 15.01)

# --- Bridges and tunnels ---

func test_a_bridge_span_is_straight_between_its_ends() -> void:
	# Over a valley 30 m deep, from a side at 30 m to one at 36.
	var valley := func(p: Vector2) -> float:
		return 0.0 if absf(p.x) < 90.0 else 30.0 if p.x < 0.0 else 36.0
	var roads := _roads([_street("main", [-200, -100, 0, 100, 200], _span(1, 3))], valley)
	var profile := roads.profile(&"a")
	assert_almost_eq(profile[4], 30.0, 0.001)
	assert_almost_eq(profile[12], 36.0, 0.001)
	for i in range(4, 13):
		assert_almost_eq(profile[i], lerpf(30.0, 36.0, (i - 4) / 8.0), 0.1)
	assert_almost_eq(roads.deepest_cut(&"a")["depth_m"], 0.0, 0.001, "the valley is no fill")
	assert_almost_eq(roads.steepest_pct(&"a"), 3.0, 0.01)

func test_the_slope_of_a_span_counts_and_keeps_to_the_cap() -> void:
	# 20 m of difference in 100 m, where 15 % allows 15: 2.5 m at either end.
	var roads := _roads([_street("main", [-200, -50, 50, 200], _span(1, 2))], func(p: Vector2) -> float: return 0.0 if p.x < 0.0 else 20.0)
	assert_almost_eq(roads.steepest_pct(&"a"), 15.0, 0.01)
	assert_almost_eq(roads.deepest_cut(&"a")["depth_m"], 2.5, NEAR)
	assert_almost_eq(roads.profile(&"a")[6], 2.5, NEAR)

func test_a_tunnel_under_a_hill_does_not_pull_its_road_up() -> void:
	var hill := func(p: Vector2) -> float: return 0.0 if absf(p.x) > 99.0 else 80.0
	var through := _roads([_street("main", [-300, -100, 100, 300], _span(1, 2, "tunnel"))], hill)
	for height in through.profile(&"a"):
		assert_eq(height, 0.0)
	assert_eq(through.deepest_cut(&"a")["depth_m"], 0.0)
	assert_gt(_roads([_street("main", [-300, -100, 100, 300])], hill).deepest_cut(&"a")["depth_m"], 30.0, "without the tunnel")

func test_two_spans_that_share_an_end_touch_the_ground_there() -> void:
	var spans: Dictionary = {"spans": [{"kind": "bridge", "from": 1, "to": 2, "link": "link"}, {"kind": "bridge", "from": 2, "to": 3, "link": "link"}]}
	var roads := _roads([_street("main", [-200, -100, 0, 100, 200], spans)], func(p: Vector2) -> float: return 6.0 if absf(p.x) < 5.0 else 0.0)
	assert_almost_eq(roads.profile(&"a")[8], 6.0, NEAR)
	assert_almost_eq(roads.profile(&"a")[6], 3.0, NEAR)

func test_a_road_that_is_nothing_but_a_bridge_is_joined_at_its_ends() -> void:
	var sides := func(p: Vector2) -> float: return 4.0 if p.x < -99.0 else 8.0 if p.x > 99.0 else 0.0
	var roads := _roads([_road("a", "main", [-100, 0, 100, 0], _span(0, 1)), _road("b", "main", [-100, -200, -100, 200], _join("a", false))], sides)
	assert_eq(roads.profile(&"a")[0], roads.profile(&"b")[8])
	assert_almost_eq(roads.profile(&"a")[4], 6.0, NEAR)
	assert_almost_eq(roads.deepest_cut(&"a")["depth_m"], 0.0, NEAR)

func test_spans_that_overlap_are_one() -> void:
	var spans: Dictionary = {"spans": [{"kind": "bridge", "from": 1, "to": 3, "link": "link"}, {"kind": "bridge", "from": 2, "to": 4, "link": "link"}]}
	var roads := _roads([_street("main", [-200, -100, -50, 50, 100, 200], spans)], func(p: Vector2) -> float: return 0.0 if absf(p.x) > 99.0 else 40.0)
	for height in roads.profile(&"a"):
		assert_eq(height, 0.0)
	assert_eq(roads.deepest_cut(&"a")["depth_m"], 0.0)

func test_a_point_given_twice_and_a_road_of_no_length_do_no_harm() -> void:
	var roads := _roads([_road("a", "main", [0, 0, 100, 0, 100, 0, 200, 0]), _road("b", "main", [50, 0, 50, 0], _join("a")),
		_road("c", "main", [100, 0, 100, 0], {"y_overrides": {"1": 3.0}})], func(p: Vector2) -> float: return 0.1 * p.x)
	assert_almost_eq(roads.steepest_pct(&"a"), 10.0, 0.1)
	assert_almost_eq(roads.profile(&"b")[0], 5.0, NEAR)
	assert_eq(roads.steepest_pct(&"b"), 0.0)
	assert_eq(roads.profile(&"b").size(), 1)
	assert_true(is_finite(roads.profile(&"c")[0]))

func test_a_junction_a_little_way_onto_a_bridge_is_at_the_end_of_it() -> void:
	# The ground drops away just past the end, and the road does not go down to it.
	var gorge := func(p: Vector2) -> float: return -20.0 if absf(p.x) < 99.99 else 0.0
	var roads := _roads([_road("a", "main", [-200.05, 0, -100.05, 0, 100.05, 0, 200, 0], _span(1, 2)), _road("b", "main", [-100.05, 0, -100.05, 200], _join("a"))], gorge)
	assert_eq(roads.junctions.size(), 1)
	roads.junctions[0].a_m = roads.roads[0].spans[0][0] + 0.09
	var grades := _grades(roads, gorge)
	for i in 17:
		assert_eq(grades.height_at(roads.roads[0], i * 25.0), 0.0, str(i))
	assert_eq(grades.height_at(roads.roads[1], 0.0), 0.0)

# --- By the water ---

## A river 120 m across, with the strip that is flattened for it: 0 there, and these heights west and east of it.
func _river_between(west: float, east: float) -> Callable:
	return func(p: Vector2) -> float: return 0.0 if absf(p.x) < 60.0 else west if p.x < 0.0 else east

func _near_river(p: Vector2) -> bool:
	return absf(p.x) < 60.0

func test_a_bridge_takes_its_height_from_its_approaches() -> void:
	# From a bluff at 30 m to a bank at 20, from low bank to low bank, and from 30 m to 2: that is 28 m in the
	# 120 m from ground to ground, where 15 % allows 18, so the other 10 m are cut and filled half and half.
	for set: Array in [[30.0, 20.0, 30.0, 20.0, 0.0], [2.0, 2.0, 2.0, 2.0, 0.0], [30.0, 2.0, 23.5, 8.5, 5.0]]:
		var roads := _roads([_street("main", [-300, -60.1, -50, 50, 60.1, 300], _span(2, 3))], _river_between(set[0], set[1]), _near_river)
		var profile := roads.profile(&"a")
		assert_almost_eq(profile[10], set[2], NEAR, str(set))
		assert_almost_eq(profile[14], set[3], NEAR, str(set))
		assert_almost_eq(profile[12], (set[2] + set[3]) / 2.0, NEAR, "straight between")
		assert_almost_eq(roads.deepest_cut(&"a")["depth_m"], set[4], NEAR, "the strip by the water is no fill")
		assert_lt(roads.steepest_pct(&"a"), 15.01)

func test_a_riverside_road_runs_smoothly_between_the_ground_at_either_end() -> void:
	for set: Array in [[10.0, 10.0], [10.0, 16.0], [16.0, 10.0]]:
		var roads := _roads([_street("main", [-300, 300])], _river_between(set[0], set[1]), _near_river)
		var profile := roads.profile(&"a")
		var way := signf(set[1] - set[0])
		for i in range(1, profile.size()):
			assert_gte((profile[i] - profile[i - 1]) * way, -0.001, "never back")
			assert_between(profile[i], minf(set[0], set[1]) - NEAR, maxf(set[0], set[1]) + NEAR)
		assert_almost_eq(profile[9], set[0], NEAR)
		assert_almost_eq(profile[15], set[1], NEAR)
		assert_almost_eq(roads.deepest_cut(&"a")["depth_m"], 0.0, NEAR)
		assert_lt(roads.steepest_pct(&"a"), 15.01)

func test_a_road_all_by_the_water_is_at_0_or_at_the_height_it_is_given() -> void:
	var wet := func(_p: Vector2) -> bool: return true
	var hill := func(_p: Vector2) -> float: return 40.0    # which does not count
	var roads := _roads([_street("main", [-200, 0, 200])], hill, wet)
	for height in roads.profile(&"a"):
		assert_eq(height, 0.0)
	assert_eq(roads.deepest_cut(&"a"), {"depth_m": 0.0, "at": roads.line(&"a")[0], "is_fill": false})
	roads = _roads([_street("main", [-200, 0, 200], {"y_overrides": {"1": 9.0}})], hill, wet)
	for height in roads.profile(&"a"):
		assert_almost_eq(height, 9.0, 0.001, "nothing brings it down again")
	roads = _roads([_street("main", [-200, 0, 200], {"y_overrides": {"0": 0.0, "2": 6.0}})], hill, wet)
	assert_almost_eq(roads.profile(&"a")[0], 0.0, 0.001)
	assert_almost_eq(roads.profile(&"a")[8], 3.0, NEAR)
	assert_almost_eq(roads.profile(&"a")[16], 6.0, NEAR)

func test_a_road_by_the_water_takes_its_height_from_the_road_it_joins() -> void:
	# a is all in the strip. b comes down to it from ground at 20 m.
	var roads := _roads([_road("a", "main", [0, -200, 0, 0, 0, 200]), _road("b", "main", [0, 0, 300, 0], _join("a"))], _river_between(20.0, 20.0), _near_river)
	for height in roads.profile(&"a"):
		assert_almost_eq(height, 20.0, NEAR)

func test_a_y_override_by_the_water_wins_and_is_no_fill() -> void:
	var roads := _roads([_street("main", [-300, -50, 50, 300], _span(1, 2).merged({"y_overrides": {"1": 12.0}}))], _river_between(12.0, 12.0), _near_river)
	assert_almost_eq(roads.deepest_cut(&"a")["depth_m"], 0.0, NEAR)
	roads = _roads([_street("main", [-300, -50, 50, 300], _span(1, 2).merged({"y_overrides": {"1": 18.0}}))], _river_between(12.0, 12.0), _near_river)
	assert_almost_eq(roads.profile(&"a")[10], 18.0, NEAR)
	assert_almost_eq(roads.deepest_cut(&"a")["depth_m"], 18.0 - 10.0 * 0.15 - 12.0, 5.0 * 0.15 + NEAR, "where the ground begins again, or a place farther on")

## A river from x = -100 to 100, running north and south.
const RIVER: PackedVector2Array = [Vector2(-100.0, -800.0), Vector2(100.0, -800.0), Vector2(100.0, 800.0), Vector2(-100.0, 800.0)]

## Whether a place is within 40 m of that river, where the ground is flattened for it.
func _within_40_m(p: Vector2) -> bool:
	return absf(p.x) < 140.0

## Ground at 30 m, `strip` where it is flattened beside the river, and `river` in it.
func _banks(strip: float, river: float) -> Callable:
	return func(p: Vector2) -> float: return river if absf(p.x) < 100.0 else strip if absf(p.x) < 140.0 else 30.0

func test_a_road_on_land_by_the_water_is_measured_against_the_ground_as_drawn() -> void:
	# The road is level at 30 m from bank to bank: 20 m over a strip at 10, or 8 under one at 38. Over the river
	# itself it is 35 m up, which does not count. The first place of the strip is within 5 m of its edge.
	for set: Array in [[10.0, 20.0, true], [38.0, 8.0, false]]:
		var roads := _roads([_street("main", [-400, 400])], _banks(set[0], -5.0), _within_40_m, [RIVER])
		var deepest := roads.deepest_by_water(&"a")
		assert_almost_eq(deepest["depth_m"], set[1], NEAR, str(set))
		assert_eq(deepest["is_fill"], set[2])
		assert_between(deepest["at"].x, -140.0, -134.9)
		assert_almost_eq(roads.deepest_cut(&"a")["depth_m"], 0.0, NEAR, "which does not count the strip")

func test_only_ground_by_the_water_is_measured_there() -> void:
	# A 12 m bank far from the river: 4.5 m of fill and of cut, and none of it by the water.
	var ground := func(p: Vector2) -> float: return _bank(p - Vector2(-600.0, 0.0))
	var roads := _roads([_street("main", [-800, -610, -590, 400])], ground, _within_40_m, [RIVER])
	assert_almost_eq(roads.deepest_cut(&"a")["depth_m"], 4.5, NEAR)
	assert_almost_eq(roads.deepest_by_water(&"a")["depth_m"], 0.0, NEAR)
	# And a road with no such ground at all.
	roads = _roads([_street("main", [-800, -610, -590, -400])], ground, _within_40_m, [RIVER])
	assert_eq(roads.deepest_by_water(&"a"), {"depth_m": 0.0, "at": roads.line(&"a")[0], "is_fill": false})

func test_a_road_over_the_water_alone_has_no_depth_there() -> void:
	var roads := _roads([_street("main", [-90, 90], {"y_overrides": {"0": 25.0}})], _banks(10.0, 0.0), _within_40_m, [RIVER])
	assert_almost_eq(roads.profile(&"a")[0], 25.0, 0.001)
	assert_eq(roads.deepest_by_water(&"a")["depth_m"], 0.0)

func test_a_span_has_no_depth_by_the_water() -> void:
	# The strip falls from 24 m to 0 at x = -120. A bridge that starts before that leaves 6 m, and one that starts
	# at the river 30.
	var ground := func(p: Vector2) -> float: return 30.0 if absf(p.x) >= 140.0 else 24.0 if absf(p.x) > 120.0 else 0.0
	for set: Array in [[-130.0, 6.0], [-101.0, 30.0]]:
		for kind: String in ["bridge", "tunnel"]:
			var roads := _roads([_street("main", [-400, set[0], -set[0], 400], _span(1, 2, kind))], ground, _within_40_m, [RIVER])
			assert_almost_eq(roads.deepest_by_water(&"a")["depth_m"], set[1], NEAR, str(set))
			assert_almost_eq(roads.deepest_cut(&"a")["depth_m"], 0.0, NEAR)

func test_an_island_is_land_by_the_water() -> void:
	# The strips are at the height of the road, and the island 18 m under it.
	var island: PackedVector2Array = [Vector2(-40.0, -300.0), Vector2(40.0, -300.0), Vector2(40.0, 300.0), Vector2(-40.0, 300.0)]
	var ground := func(p: Vector2) -> float: return 12.0 if absf(p.x) < 40.0 else -5.0 if absf(p.x) < 100.0 else 30.0
	var roads := _roads([_street("main", [-400, 400])], ground, _within_40_m, [RIVER], [island])
	assert_almost_eq(roads.deepest_by_water(&"a")["depth_m"], 18.0, NEAR)
	assert_between(roads.deepest_by_water(&"a")["at"].x, -40.1, -34.9)

# --- Heights that are given ---

func test_a_y_override_is_honoured_at_its_point() -> void:
	# On level ground: 9 m up, and back on the ground in 9 / 0.15 = 60 m either way.
	var roads := _roads([_street("main", [-200, 0, 200], {"y_overrides": {"1": 9.0}})], _level)
	assert_almost_eq(roads.profile(&"a")[8], 9.0, NEAR)
	assert_almost_eq(_grades(roads, _level).height_at(roads.roads[0], roads.roads[0].vertex_m[1]), 9.0, 0.0001)
	for step: Array in [[7, 5.25], [6, 1.5], [5, 0.0], [9, 5.25], [10, 1.5], [11, 0.0]]:
		assert_almost_eq(roads.profile(&"a")[step[0]], step[1], NEAR, str(step))
	assert_almost_eq(roads.steepest_pct(&"a"), 15.0, 0.01)
	assert_almost_eq(roads.deepest_cut(&"a")["depth_m"], 9.0, NEAR)
	assert_true(roads.deepest_cut(&"a")["is_fill"])

func test_the_ground_at_a_y_override_does_not_count() -> void:
	# A post of ground 40 m high, or a pit as deep, at that one point.
	for post: float in [40.0, -40.0]:
		var roads := _roads([_street("main", [-200, 0, 200], {"y_overrides": {"1": 0.0}})], func(p: Vector2) -> float: return post if absf(p.x) < 1.0 else 0.0)
		for height in roads.profile(&"a"):
			assert_almost_eq(height, 0.0, 0.001)

func test_the_ground_beyond_a_y_override_does_not_reach_past_it() -> void:
	# The bank is just past the point that is held to 0, so all of it is cut, and the street before it stays put.
	var roads := _roads([_street("main", [-200, -10, 10, 200], {"y_overrides": {"1": 0.0}})], _bank)
	for i in 8:
		assert_almost_eq(roads.profile(&"a")[i], 0.0, NEAR)
	assert_almost_eq(roads.deepest_cut(&"a")["depth_m"], 9.0, NEAR)

func test_a_y_override_holds_for_every_road_that_joins_there() -> void:
	var roads := _roads([_road("a", "main", [-200, 0, 0, 0, 200, 0], {"y_overrides": {"1": 9.0}}),
		_road("b", "local", [0, -200, 0, 0, 0, 200], _join("a"))], _level)
	assert_almost_eq(roads.profile(&"b")[8], 9.0, NEAR)
	assert_almost_eq(roads.profile(&"b")[7], 9.0 - 25.0 * 0.25, NEAR)
	assert_almost_eq(roads.profile(&"a")[7], 9.0 - 25.0 * 0.15, NEAR)

func test_two_y_overrides_too_far_apart_are_both_honoured() -> void:
	# 40 m in 100: a straight 40 %, and within the cap outside them.
	var roads := _roads([_street("main", [-400, 0, 50, 100, 500], {"y_overrides": {"1": 0.0, "3": 40.0}})], _level)
	var profile := roads.profile(&"a")
	for step: Array in [[15, 0.0], [16, 0.0], [17, 10.0], [18, 20.0], [19, 30.0], [20, 40.0], [21, 36.25], [22, 32.5]]:
		assert_almost_eq(profile[step[0]], step[1], 0.1, str(step))
	assert_almost_eq(roads.steepest_pct(&"a"), 40.0, 0.2)

func test_two_y_overrides_that_clash_between_two_heights_of_the_profile_show_in_the_steepest_slope() -> void:
	# 3 m apart in height, and 4 or 8 along the road: 75 % and 37.5 %. The profile has heights at 0 and 25 m from
	# the middle, where the road is back at 0 or nearly.
	for apart: float in [4.0, 8.0]:
		var roads := _roads([_street("main", [-200, 1, 1.0 + apart, 200], {"y_overrides": {"1": 0.0, "2": 3.0}})], _level)
		var own := roads.roads[0].vertex_m
		assert_almost_eq(roads.steepest_pct(&"a"), 300.0 / (own[2] - own[1]), 0.001)
		assert_almost_eq(roads.steepest_pct(&"a"), 300.0 / apart, 2.0, "as near as the file holds places")

func test_the_steepest_place_is_given() -> void:
	# 40 m up between x 0 and 100, and level or within the cap elsewhere.
	var steepest := _roads([_street("main", [-400, 0, 50, 100, 500], {"y_overrides": {"1": 0.0, "3": 40.0}})], _level).steepest(&"a")
	assert_almost_eq(steepest["pct"], 40.0, 0.2)
	assert_between(steepest["at"].x, 0.0, 100.0)
	assert_false(steepest["is_short"])
	# Too short for the profile: 3 m in 4.
	steepest = _roads([_street("main", [-200, 1, 5, 200], {"y_overrides": {"1": 0.0, "2": 3.0}})], _level).steepest(&"a")
	assert_almost_eq(steepest["pct"], 75.0, 1.0)
	assert_almost_eq(steepest["at"].x, 3.0, 0.1)
	assert_true(steepest["is_short"])
	# In what is left over at the end, which is measured over the last 25 m: from x 85 to 110.
	steepest = _roads([_street("local", [0, 110])], func(p: Vector2) -> float: return maxf(0.0, p.x - 85.0) * 0.2).steepest(&"a")
	assert_almost_eq(steepest["at"].x, 97.5, 0.1)
	assert_false(steepest["is_short"])

func test_a_steep_place_within_the_cap_does_not_show_in_the_steepest_slope() -> void:
	# 0.5 m in 4 is 12.5 %, and a main street may have 15. Over 25 m it is 0.5 and what comes off again.
	var roads := _roads([_street("main", [-200, 1, 5, 200], {"y_overrides": {"1": 0.0, "2": 0.5}})], _level)
	assert_lt(roads.steepest_pct(&"a"), 2.1)

func test_two_y_overrides_only_just_too_far_apart_get_an_even_climb() -> void:
	# 15 % of 100 m is 15, and this is 2 cm more. If that passed for within the cap, the 2 cm would be a step
	# beside one of the two.
	var roads := _roads([_street("main", [-200, 0, 100, 300], {"y_overrides": {"1": 0.0, "2": 15.02}})], _level)
	var grades := _grades(roads, _level)
	var own := roads.roads[0].vertex_m
	var slope := 15.02 / (own[2] - own[1])
	assert_gt(slope, 0.15001)
	for i in 101:
		var m := lerpf(own[1], own[2], i / 100.0)
		assert_almost_eq(grades.height_at(roads.roads[0], m), slope * (m - own[1]), 0.0001)
	assert_almost_eq(roads.steepest_pct(&"a"), slope * 100.0, 0.0001)

func test_a_side_street_between_two_y_overrides_too_far_apart_keeps_to_its_cap() -> void:
	# It leaves half way, at 20 m. A way round that is too short as well is over the cap with them.
	var roads := _roads([_street("main", [-400, 0, 50, 100, 500], {"y_overrides": {"1": 0.0, "3": 40.0}}),
		_road("side", "main", [50, 0, 50, 400], _join("a")),
		_road("round", "main", [0, 0, 0, -20, 100, -20, 100, 0], _join("a"))], _level)
	assert_almost_eq(roads.profile(&"side")[0], 20.0, 0.1)
	assert_almost_eq(roads.steepest_pct(&"side"), 15.0, 0.01)
	assert_almost_eq(roads.steepest_pct(&"a"), 40.0, 0.2)
	assert_almost_eq(roads.steepest_pct(&"round"), 40.0 / 1.4, 0.2)
	assert_almost_eq(_grades(roads, _level).height_at(roads.roads[2], 140.0), 40.0, NEAR)

func test_y_overrides_too_far_apart_over_two_roads_share_the_slope_by_their_caps() -> void:
	# 0 m on a main street and 80 m on a steep one, 100 m each side of their corner: 15 m and 35 m allowed.
	var roads := _roads([_road("a", "main", [-300, 0, -100, 0, 0, 0], {"y_overrides": {"1": 0.0}}),
		_road("b", "steep", [0, 0, 0, 100, 0, 500], _join("a").merged({"y_overrides": {"1": 80.0}}))], _level)
	assert_almost_eq(roads.profile(&"b")[0], 80.0 * 0.3, 0.1)
	assert_almost_eq(roads.steepest_pct(&"a"), 24.0, 0.1)
	assert_almost_eq(roads.steepest_pct(&"b"), 56.0, 0.2)

func test_of_several_y_overrides_too_far_apart_the_steepest_way_between_two_decides() -> void:
	# Three arms of 100 m, held at their ends to 0, 60 and 40 m. The way from 0 to 60 puts the middle at 30.
	# The one from 0 to 40 would put it at 20, and make the arm to 60 steeper than it has to be.
	for swapped: bool in [false, true]:
		var a := _road("a", "main", [-100, 0, 0, 0, 100, 0], {"y_overrides": {"0": 0.0, "2": 60.0}})
		var b := _road("b", "main", [0, 0, 0, 100], {"y_overrides": {"1": 40.0}})
		a.merge(_join("b"))
		var roads := _roads([b, a] if swapped else [a, b], _level)
		assert_almost_eq(roads.profile(&"a")[4], 30.0, 0.1)
		assert_almost_eq(roads.steepest_pct(&"a"), 30.0, 0.1)
		assert_lt(roads.steepest_pct(&"b"), 15.01)

func test_a_y_override_inside_a_span() -> void:
	# A bridge 200 m long with its middle at 12 m.
	var roads := _roads([_street("main", [-300, -100, 0, 100, 300], _span(1, 3).merged({"y_overrides": {"2": 12.0}}))], _level)
	var profile := roads.profile(&"a")
	for i in range(4, 21):
		var expected := maxf(0.0, 12.0 - 0.12 * absf(i * 25.0 - 300.0))
		assert_almost_eq(profile[i], expected, NEAR, str(i))
	assert_almost_eq(roads.deepest_cut(&"a")["depth_m"], 0.0, NEAR, "the deck is no fill")

func test_two_different_y_overrides_at_one_junction_are_each_honoured_on_their_own_road() -> void:
	var roads := _roads([_road("a", "main", [0, 0, 200, 0], {"y_overrides": {"0": 5.0}}),
		_road("b", "main", [0, 0, 0, 200], _join("a").merged({"y_overrides": {"0": 7.0}}))], _level)
	assert_eq(roads.profile(&"a")[0], 5.0)
	assert_eq(roads.profile(&"b")[0], 7.0)
	var uneven := roads.uneven_junctions()
	assert_eq(uneven.size(), 1)
	if uneven.size() == 1:
		assert_eq(uneven[0]["a"], &"a")
		assert_eq(uneven[0]["b"], &"b")
		assert_lt(uneven[0]["at"].distance_to(Vector2.ZERO), 0.1)
		assert_almost_eq(uneven[0]["step_m"], 2.0, 0.0001)
	# In the middle of both, neither takes on any of the other's, though a junction is a hair off the road's own point.
	roads = _roads([_road("a", "main", [-200, 0, 0, 0, 200, 0], {"y_overrides": {"1": 5.0}}),
		_road("b", "main", [0, -200, 0, 0, 0, 200], _join("a").merged({"y_overrides": {"1": 7.0}}))], _level)
	roads.junctions[0].a_m += 0.002
	roads.junctions[0].b_m -= 0.002
	var grades := _grades(roads, _level)
	for step: Array in [[175.0, 3.75], [200.0, 0.0], [225.0, 3.75]]:
		assert_almost_eq(grades.height_at(roads.roads[0], step[0]), 5.0 - step[1], NEAR)
		assert_almost_eq(grades.height_at(roads.roads[1], step[0]), 7.0 - step[1], NEAR)

func test_only_a_junction_with_a_step_over_5_cm_is_uneven() -> void:
	for set: Array in [[5.04, false, 0], [5.06, false, 1], [4.94, false, 1], [9.0, true, 0]]:
		var roads := _roads([_road("a", "main", [-200, 0, 0, 0, 200, 0], {"y_overrides": {"1": 5.0}}),
			_road("b", "main", [0, 0, 0, 200], _join("a", set[1]).merged({"y_overrides": {"0": set[0]}}))], _level)
		assert_eq(roads.uneven_junctions().size(), set[2], str(set))

func test_an_uneven_junction_with_a_gap_is_named_at_its_place_on_the_first_road() -> void:
	# b stops 12 m short of a.
	var a := _road("a", "main", [-200, 0, 0, 0, 200, 0], {"y_overrides": {"1": 5.0}})
	var b := _road("b", "main", [0, 12, 0, 200], _join("a").merged({"y_overrides": {"0": 7.0}}))
	for set: Array in [[[a, b], Vector2(0.0, 0.0)], [[b, a], Vector2(0.0, 12.0)]]:
		var uneven := _roads(set[0], _level).uneven_junctions()
		assert_eq(uneven.size(), 1)
		if uneven.size() == 1:
			assert_eq(uneven[0]["a"], StringName(set[0][0]["id"]))
			assert_lt(uneven[0]["at"].distance_to(set[1]), 0.1)

# --- Without heights ---

func test_without_heights_every_profile_is_flat_and_every_depth_is_0() -> void:
	var roads := _roads([_road("a", "main", [-200, 0, 200, 0]), _road("b", "parkway", [0, -100, 0, 100], _join("a"))])
	for id: StringName in [&"a", &"b"]:
		for height in roads.profile(id):
			assert_eq(height, 0.0)
		assert_eq(roads.steepest_pct(id), 0.0)
		assert_eq(roads.deepest_cut(id), {"depth_m": 0.0, "at": roads.line(id)[0], "is_fill": false})
	var given := _roads([_street("main", [-200, 0, 200], {"y_overrides": {"1": 9.0}})])
	assert_almost_eq(given.profile(&"a")[8], 9.0, NEAR)
	assert_almost_eq(given.profile(&"a")[0], 0.0, NEAR)
	assert_eq(given.deepest_cut(&"a"), {"depth_m": 0.0, "at": given.line(&"a")[0], "is_fill": false}, "there is no ground to differ from")
	assert_eq(given.deepest_by_water(&"a"), {"depth_m": 0.0, "at": given.line(&"a")[0], "is_fill": false})

# --- Against a slow calculation ---

## Points every 4.5 m from one place to another.
func _every_4_5_m(from: Vector2, to: Vector2) -> Array:
	var out := []
	var count := roundi(from.distance_to(to) / 4.5)
	for i in count + 1:
		var p := from.lerp(to, float(i) / count)
		out.append_array([p.x, p.y])
	return out

func test_heights_agree_with_a_slow_calculation_of_the_rule() -> void:
	# The roads' own points are nearer each other than the places have to be, so that those are the places. Off spans:
	# a has a tunnel and d a bridge. e stops 9 m short of b. c meets a at an interchange and passes d.
	var list := [
		_road("a", "main", _every_4_5_m(Vector2(0, 0), Vector2(180, 0)), _span(4, 12, "tunnel")),
		_road("b", "steep", _every_4_5_m(Vector2(90, -90), Vector2(90, 90)), _join("a")),
		_road("c", "parkway", _every_4_5_m(Vector2(153, -90), Vector2(153, 90)), _join("a", true).merged({"passes": [{"with": "d", "how": "over"}]})),
		_road("d", "boulevard", _every_4_5_m(Vector2(0, 54), Vector2(180, 54)), _join("b").merged(_span(24, 32))),
		_road("e", "local", _every_4_5_m(Vector2(99, -54), Vector2(180, -54)), {"joins": [{"with": "b"}, {"with": "c"}]})]
	var one_place: Array[Array] = [[0, 20, 1, 20], [3, 20, 1, 32], [4, 0, 1, 8], [4, 12, 2, 8]]    # road, point, road, point
	var spans: Array[Vector3i] = [Vector3i(0, 4, 12), Vector3i(3, 24, 32)]
	var shape := _roads(list)
	assert_eq(shape.junctions.size(), 5)
	# Floyd's method over the points.
	var first := PackedInt32Array([0])
	for road in shape.roads:
		first.append(first[first.size() - 1] + road.vertex_m.size())
	var count := first[first.size() - 1]
	var away: Array[PackedFloat64Array] = []
	for i in count:
		var row := PackedFloat64Array()
		row.resize(count)
		row.fill(INF)
		row[i] = 0.0
		away.append(row)
	for road in shape.roads:
		for k in range(1, road.vertex_m.size()):
			var i := first[road.index] + k
			away[i][i - 1] = (road.vertex_m[k] - road.vertex_m[k - 1]) * MapRoads.CAP_PCT[road.kind] / 100.0
			away[i - 1][i] = away[i][i - 1]
	for pair in one_place:
		var i: int = first[pair[0]] + pair[1]
		var j: int = first[pair[2]] + pair[3]
		away[i][j] = 0.0
		away[j][i] = 0.0
	for k in count:
		for i in count:
			if away[i][k] < INF:
				for j in count:
					away[i][j] = minf(away[i][j], away[i][k] + away[k][j])
	for turn in 6:
		var hills := func(p: Vector2) -> float:
			return 40.0 + 9.0 * sin(p.x / (7.0 + turn) + turn) + 8.0 * sin(p.y / (11.0 - turn) + 2.0 * turn) + 6.0 * sin((p.x + p.y) / 23.0)
		# On every other turn there is a strip by the water as well, across a, b and e.
		var wet := func(p: Vector2) -> bool: return turn % 2 == 1 and p.y < 10.0 and p.x > 60.0 and p.x < 120.0
		var grades := _grades(shape, hills, wet)
		var worst := 0.0
		var moved := 0.0
		for road in shape.roads:
			var expected := PackedFloat64Array()
			for k in road.vertex_m.size():
				var i := first[road.index] + k
				var low := -INF
				var high := INF
				for other in shape.roads:
					for n in other.vertex_m.size():
						if spans.any(func(s: Vector3i) -> bool: return s.x == other.index and n > s.y and n < s.z):
							continue
						if wet.call(other.at(other.vertex_m[n])):
							continue
						var ground: float = hills.call(other.at(other.vertex_m[n]))
						low = maxf(low, ground - away[i][first[other.index] + n])
						high = minf(high, ground + away[i][first[other.index] + n])
				expected.append((low + high) / 2.0)
			for span in spans:
				if span.x == road.index:
					for k in range(span.y + 1, span.z):
						expected[k] = remap(road.vertex_m[k], road.vertex_m[span.y], road.vertex_m[span.z], expected[span.y], expected[span.z])
			for k in expected.size():
				worst = maxf(worst, absf(grades.height_at(road, road.vertex_m[k]) - expected[k]))
				moved = maxf(moved, absf(expected[k] - hills.call(road.at(road.vertex_m[k]))))
		assert_lt(worst, 0.01, str(turn))
		assert_gt(moved, 3.0, "the ground is over the caps")

func test_heights_given_at_random_are_all_honoured_and_the_rest_keeps_to_the_caps() -> void:
	# The ground and the given heights change at random on a grid of streets. Where the given ones can all be met within
	# the caps, no road is over its cap; and where they cannot, they are met all the same.
	seed(7)
	for turn in 20:
		var gentle := turn < 10
		var list := []
		for i in 4:
			var given := {}
			for k in 4:
				if randf() < 0.3:
					given[str(k)] = randf_range(0.0, 7.0) if gentle else randf_range(0.0, 60.0)
			list.append(_road("we%d" % i, "main", [0, i * 100, 100, i * 100, 200, i * 100, 300, i * 100], {"y_overrides": given}))
		for i in 4:
			var joins := []
			for j in 4:
				joins.append({"with": "we%d" % j})
			list.append(_road("ns%d" % i, "main" if i % 2 == 0 else "local", [i * 100, 0, i * 100, 100, i * 100, 200, i * 100, 300], {"joins": joins}))
		var phase := randf() * 6.0
		var hills := func(p: Vector2) -> float: return 30.0 + 15.0 * sin(p.x / 17.0 + phase) + 10.0 * sin(p.y / 13.0)
		var roads := _roads(list, hills)
		var grades := _grades(roads, hills)
		for i in 4:
			var road := roads.roads[i]
			for k: int in _data.roads[i]["y_overrides"]:
				var given: float = _data.roads[i]["y_overrides"][k]
				assert_almost_eq(grades.height_at(road, road.vertex_m[k]), given, 0.0001)
				assert_almost_eq(grades.height_at(roads.roads[4 + k], roads.roads[4 + k].vertex_m[i]), given, 0.001)
		assert_eq(roads.junctions.size(), 16)
		assert_eq(roads.uneven_junctions(), [] as Array[Dictionary])
		for junction in roads.junctions:
			assert_almost_eq(grades.height_at(junction.a, junction.a_m), grades.height_at(junction.b, junction.b_m), 0.001)
		for road in roads.roads:
			assert_true(is_finite(roads.steepest_pct(road.id)))
			if gentle:
				assert_lt(roads.steepest_pct(road.id), MapRoads.CAP_PCT[road.kind] + 0.01)

# --- The small map and the real roads ---

func test_the_small_map_has_finite_profiles_within_the_caps() -> void:
	var map := MapBuild.build(SMALL)
	assert_eq(map.data.errors, PackedStringArray())
	for road in map.roads.roads:
		var profile := map.roads.profile(road.id)
		assert_eq(profile.size(), ceili(road.length() / 25.0) + 1, str(road.id))
		for height in profile:
			assert_true(is_finite(height), str(road.id))
		assert_lt(map.roads.steepest_pct(road.id), MapRoads.CAP_PCT[road.kind] + 0.01, str(road.id))
	assert_almost_eq(map.roads.profile(&"southview_rd")[0], 5.0, 0.001, "its y_override")
	assert_gt(Array(map.roads.profile(&"tunnel_rd")).max(), 1.0, "the heights reach the roads")
	assert_eq(map.roads.uneven_junctions(), [] as Array[Dictionary])

func test_the_real_roads_are_within_their_caps_and_cut_about_as_deep_as_worked_out_before() -> void:
	gut.p("%-28s %-10s %8s %8s  %s" % ["road", "kind", "steepest", "deepest", "where"])
	var depths := {}
	for road in _real.roads:
		var deepest := _real.deepest_cut(road.id)
		depths[str(road.id).trim_prefix("road:")] = deepest["depth_m"]
		gut.p("%-28s %-10s %7.2f%% %6.2f m  %s at (%.0f, %.0f)%s" % [road.id, road.kind, _real.steepest_pct(road.id), deepest["depth_m"],
			"fill" if deepest["is_fill"] else "cut", deepest["at"].x, deepest["at"].y,
			"  PAST ITS LIMIT" if deepest["depth_m"] > MapRoads.CUT_LIMIT_M[road.kind] else ""])
		assert_lt(_real.steepest_pct(road.id), MapRoads.CAP_PCT[road.kind] + 0.1, str(road.id))
	assert_eq(depths.size(), 114, "every road of the table: 32 at first, 36 main streets added for the areas, 23 streets added for round 1's roads, 16 for round 2's, Bunkerhill Street for round 3's, four by Route 28's exits for its note 3, the way over the Panther Hollow Bridge, and South Bouquet Street for round 4's dead ends")
	assert_eq(_real.uneven_junctions(), [] as Array[Dictionary])
	# Worked out roughly by other means, which left out the water, the shore and the tunnels.
	for figure: Array in [["i-376", 22.0], ["route-28", 12.0], ["mcknight-rd", 10.0]]:
		assert_almost_eq(depths[figure[0]], figure[1], 4.0, figure[0])
	# The rest were 6 m or less, but for a tunnel that nothing marks as one here, and the Boulevard of the Allies,
	# which is 6.6 m by this rule.
	assert_almost_eq(depths["blvd-of-the-allies"], 6.6, 0.5)
	# Hazelwood Avenue, added for round 1, crosses a hollow on a bank of 6.4 m when it stands alone as here.
	assert_almost_eq(depths["hazelwood-ave"], 6.4, 0.5)
	# A bike trail, graded as a street here. It cuts 6.8 m into a hillside far to the south-east.
	assert_almost_eq(depths["great-allegheny-passage"], 6.8, 0.5)
	# Ohio River Boulevard stands alone here too, on a bank by a hollow. It was 6 m or less until round 4 moved this
	# test's grid, by less than a cell, to hang where the real map's does.
	assert_almost_eq(depths["ohio-river-blvd"], 7.4, 0.5)
	# Pillow Avenue, by Route 28's exit in Springdale township for the owner's round 3 note 3, goes down to the river on a slope.
	assert_almost_eq(depths["pillow-ave"], 6.1, 0.5)
	for slug: String in depths:
		if not slug in ["pillow-ave", "i-376", "route-28", "mcknight-rd", "liberty-tunnel", "blvd-of-the-allies", "hazelwood-ave", "great-allegheny-passage", "ohio-river-blvd"]:
			assert_lte(depths[slug], 6.0, slug)

func test_the_real_roads_stand_far_above_the_drawn_ground_by_the_rivers() -> void:
	# To within the 5 m between places, as found by a separate look every half metre: road, metres of fill. Two are what
	# the test gives since round 4 moved its grid, by less than a cell: I-376 had 29.9 and Route 837 18.9.
	var started := Time.get_ticks_usec()
	var found := {}
	for road in _real.roads:
		found[str(road.id).trim_prefix("road:")] = _real.deepest_by_water(road.id)
	gut.p("Worked out in %.0f ms" % ((Time.get_ticks_usec() - started) / 1000.0))
	for slug: String in found:
		var deepest: Dictionary = found[slug]
		gut.p("%-28s %6.2f m  %s at (%.0f, %.0f)" % [slug, deepest["depth_m"], "fill" if deepest["is_fill"] else "cut", deepest["at"].x, deepest["at"].y])
	for figure: Array in [["i-376", 34.2], ["route-28", 21.8], ["route-837", 14.5], ["blvd-of-the-allies", 13.0], ["butler-st", 11.4], ["carson-st", 8.3], ["browns-hill-rd", 30.2]]:
		assert_almost_eq(found[figure[0]]["depth_m"], figure[1], 1.0, figure[0])
		assert_true(found[figure[0]]["is_fill"], figure[0])
	assert_eq(found["mcknight-rd"]["depth_m"], 0.0, "far from any river")
