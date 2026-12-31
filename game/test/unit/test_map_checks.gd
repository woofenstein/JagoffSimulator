extends GutTest
## The checks of the map, each on a copy of the small map changed in one way.

const MapCli := preload("res://src/tools/map_cli.gd")
const SMALL := "res://test/fixtures/map_small"
const LIVE: Array[StringName] = [&"well_formed", &"places_present", &"links_present", &"reachable", &"slopes", &"targets", &"reach",
	&"river_floor", &"bearings", &"touching", &"no_folds", &"room", &"crossings", &"build_time", &"dry", &"landmarks_dry"]
## Live from round 3, and the last three from round 4.
const LATER: Array[StringName] = [&"local_streets", &"roads_apart", &"bends", &"landmarks_each", &"side_streets"]

var _small: BuiltMap    # as it is, with heights
var _files: Dictionary    # the map file, to be changed
var _tables: Dictionary    # the reference table, likewise

func before_all() -> void:
	_small = MapBuild.build(SMALL)

func before_each() -> void:
	_files = {}
	for file in MapData.FILES + MapData.OPTIONAL_FILES:
		_files[file] = JSON.parse_string(FileAccess.get_file_as_string("%s/%s.json" % [SMALL, file]))
	_tables = {}
	for file: String in MapReference.FILES + (["heights"] as Array[String]):
		_tables[file] = JSON.parse_string(FileAccess.get_file_as_string("%s/reference/%s.json" % [SMALL, file]))

func _build(with_heights: bool = false) -> BuiltMap:
	var ref := MapReference.from_tables(_tables, FileAccess.get_file_as_bytes(SMALL + "/reference/heights.bin"))
	return MapBuild.build_from(MapData.from_tables(_files, ref), ref, with_heights)

func _built(with_heights: bool = false) -> BuiltMap:
	var built := _build(with_heights)
	assert_eq(built.data.errors, PackedStringArray())
	return built

func _result(built: BuiltMap, check: StringName, round_number: int = 1) -> Dictionary:
	for result in MapChecks.run(built, round_number):
		if result["id"] == check:
			return result
	fail_test("there is no result for %s" % check)
	return {}

## The changed map's result for one check.
func _check(check: StringName, with_heights: bool = false) -> Dictionary:
	return _result(_built(with_heights), check)

## Asserts that a check fails on just these entries, in this order, each given as [key, words it must have ...].
func _assert_fails(result: Dictionary, entries: Array) -> void:
	assert_eq(result["state"], "fail", str(result))
	_assert_entries(result, entries)

func _assert_entries(result: Dictionary, entries: Array) -> void:
	assert_eq(result["entries"].size(), entries.size(), str(result["entries"]))
	for i in mini(result["entries"].size(), entries.size()):
		assert_string_starts_with(result["entries"][i], entries[i][0] + ": ")
		for words: String in entries[i].slice(1):
			assert_string_contains(result["entries"][i], words)

func _assert_passes(result: Dictionary) -> void:
	assert_eq(result["state"], "pass", str(result))
	assert_eq(result["entries"], PackedStringArray())

func _of(list: Array, id: String) -> Dictionary:
	for entry: Dictionary in list:
		if entry["id"] == id:
			return entry
	fail_test("the small map has no %s" % id)
	return {}

func _road(id: String) -> Dictionary:
	return _of(_files["roads"], id)

func _area(id: String) -> Dictionary:
	return _of(_files["areas"], id)

func _anchor(id: String) -> Dictionary:
	return _of(_files["map"]["anchors"], id)

func _row(table: String, id: String) -> Dictionary:
	return _of(_tables[table]["items"], id)

## [latitude, longitude] of a place given in real metres from the origin.
func _ll(real: Vector2) -> Array:
	return [40.0 - rad_to_deg(real.y / MapGeo.EARTH_RADIUS_M), -80.0 + rad_to_deg(real.x / (MapGeo.EARTH_RADIUS_M * cos(deg_to_rad(40.0))))]

func _add_anchor(id: String, real: Vector2, move: Vector2 = Vector2.ZERO) -> void:
	var anchor := {"id": id, "name": id.capitalize(), "kind": "landmark", "ref": "hand", "real": _ll(real), "height_real_m": 200.0,
		"source": "hand: made up for the test"}
	if move != Vector2.ZERO:
		anchor["move"] = {"dx": move.x, "dz": move.y, "reason": "made up for the test"}
	_files["map"]["anchors"].append(anchor)

func _add_road(id: String, kind: String, points: Array, joined_to: Array = []) -> void:
	_files["roads"].append({"id": id, "name": id.capitalize(), "kind": kind, "source": "hand: made up for the test", "lanes_each_way": 1,
		"points_real": points, "joins": joined_to.map(func(other: String) -> Dictionary: return {"with": other})})

func _except(check: String, entry: String, reason: String = "made up for the test", limit: Variant = null) -> void:
	var exception := {"check": check, "entry": entry, "reason": reason}
	if limit != null:
		exception["limit"] = limit
	_files["map"]["exceptions"].append(exception)

# --- The whole ---

func test_the_small_map_passes_every_live_check() -> void:
	var results := MapChecks.run(_small, 1)
	assert_eq(results.map(func(r: Dictionary) -> StringName: return r["id"]), LIVE + LATER)
	for result in results:
		assert_eq(result["state"], "later" if LATER.has(result["id"]) else "pass", str(result))
		assert_eq(result["entries"], PackedStringArray(), str(result["id"]))
		assert_eq(result["notes"], PackedStringArray(), str(result["id"]))
		assert_ne(result["message"], "")
	assert_eq(_small.data.exceptions.size(), 0)

func test_rounds_1_and_2_report_local_streets_as_later() -> void:
	for round_number: int in [1, 2]:
		var result := _result(_small, &"local_streets", round_number)
		assert_eq(result["state"], "later")
		assert_string_ends_with(result["message"], "from round 3")

func test_the_rounds_before_4_report_its_four_checks_as_later() -> void:
	for round_number: int in [1, 2, 3]:
		for check: StringName in [&"roads_apart", &"bends", &"landmarks_each", &"side_streets"]:
			var result := _result(_small, check, round_number)
			assert_eq(result["state"], "later")
			assert_string_ends_with(result["message"], "from round 4")
	_assert_passes(_result(_small, &"roads_apart", 4))
	# The small map is older than the rule, and its one parkway has two corners.
	_assert_fails(_result(_small, &"bends", 4), [["north_parkway, downtown_centre", "radius of 68.4 m"], ["north_parkway, highland_park_entrance", "radius of 47.8 m"]])

func test_an_exception_for_a_check_of_a_later_round_is_not_blamed_before_it() -> void:
	var built := _built()
	built.data.exceptions = [{"check": &"bends", "entry": "main_st, downtown_centre", "reason": "made up for the test", "limit": 70.0}]
	assert_eq(_result(built, &"well_formed", 3)["entries"], PackedStringArray())
	_assert_fails(_result(built, &"well_formed", 4), [["exception bends / main_st, downtown_centre", "it matches nothing that is wrong now"]])

func test_a_map_with_areas_and_no_roads_yet_can_be_checked() -> void:
	_files["roads"] = []
	_files["map"]["links"] = []
	var results := MapChecks.run(_built(true), 1)
	assert_eq(results.size(), LIVE.size() + LATER.size())
	for result in results:
		match result["id"]:
			&"room":
				_assert_fails(result, [["downtown", "no such road"], ["the_hill"], ["highland_park"], ["southview"]])
			&"reachable":
				_assert_fails(result, [["downtown_centre", "no road is within 150 m"]])
			&"targets":
				_assert_fails(result, [[HIGHLAND, "no such road is within 150 m"]])
			&"local_streets", &"roads_apart", &"bends", &"landmarks_each", &"side_streets":
				assert_eq(result["state"], "later")
			_:
				_assert_passes(result)

func test_every_entry_has_a_key_of_its_own() -> void:
	for road: Dictionary in _files["roads"]:
		road.erase("joins")
		road.erase("passes")
		road.erase("spans")
	_road("main_st")["points_real"][5] = [40.4, -79.5]    # far away, across much of the map
	for area: Dictionary in _files["areas"]:
		area["main_street"] = "no_road"
		area.erase("outline_real")
		area["members"] = ["nb:Downtown"]
	var faults := 0
	for result in MapChecks.run(_built(true), 1):
		var keys := {}
		for entry: String in result["entries"]:
			assert_string_contains(entry, ": ")
			keys[entry.get_slice(": ", 0)] = true
		assert_eq(keys.size(), result["entries"].size(), str(result["entries"]))
		faults += int(result["state"] == "fail")
	assert_gt(faults, 6)

# --- well_formed and exceptions ---

func test_a_map_file_that_does_not_load_fails_every_live_check() -> void:
	_road("bridge_st")["kind"] = "canal"
	var built := _build()
	for result in MapChecks.run(built, 1):
		if result["id"] == &"well_formed":
			assert_eq(result["state"], "fail")
			assert_eq(result["entries"], built.data.errors)
			assert_string_contains(result["entries"][0], "bridge_st")
		elif LATER.has(result["id"]):
			assert_eq(result["state"], "later")
		else:
			_assert_fails(result, [["map file", "did not load"]])

func test_a_fault_in_the_reference_table_is_a_fault_of_the_map() -> void:
	_row("neighborhoods", "nb:Downtown")["touches"] = ["nb:Nowhere"]
	var result := _result(_build(), &"well_formed")
	assert_eq(result["state"], "fail")
	assert_eq(result["entries"].size(), 1)
	assert_string_contains(result["entries"][0], "nb:Nowhere")

func test_nothing_can_be_excepted_on_a_map_that_does_not_load() -> void:
	_road("bridge_st")["kind"] = "canal"
	_except("dry", "map file")
	var built := _build()
	assert_eq(_result(built, &"dry")["state"], "fail")
	assert_eq(_result(built, &"well_formed")["entries"], built.data.errors, "nor is an exception blamed for matching nothing")

func test_an_exception_turns_a_failure_into_excepted_and_is_listed() -> void:
	_road("bridge_st").erase("passes")
	_except("crossings", "main_st x bridge_st", "the bridge is drawn next week")
	var built := _built()
	var result := _result(built, &"crossings")
	assert_eq(result["state"], "excepted")
	_assert_entries(result, [["main_st x bridge_st", "Main Street and Bridge Street meet", "exception: the bridge is drawn next week"]])
	_assert_passes(_result(built, &"well_formed"))

func test_a_failure_without_an_exception_still_fails_beside_one_that_has_one() -> void:
	_area("the_hill")["main_street"] = "no_road"
	_area("southview")["main_street"] = "no_road"
	_except("room", "the_hill", "not drawn yet")
	var result := _check(&"room")
	_assert_fails(result, [["the_hill", "exception: not drawn yet"], ["southview"]])
	assert_false(result["entries"][1].contains("exception"))
	assert_string_contains(result["message"], "1 wrong, 1 listed as an exception")

func test_an_exception_that_matches_nothing_fails() -> void:
	_except("room", "the_hill")
	_except("reach", "the_hill")
	_except("rooom", "the_hill")
	_area("the_hill")["main_street"] = "no_road"
	var built := _built()
	assert_eq(_result(built, &"room")["state"], "excepted")
	_assert_fails(_result(built, &"well_formed"), [["exception reach / the_hill", "matches nothing"],
		["exception rooom / the_hill", "no check called rooom"]])

func test_an_exception_must_have_the_whole_key() -> void:
	_road("bridge_st").erase("passes")
	_except("crossings", "main_st")
	var built := _built()
	assert_eq(_result(built, &"crossings")["state"], "fail")
	_assert_fails(_result(built, &"well_formed"), [["exception crossings / main_st"]])

# --- How far an exception holds ---

## Lists one exception on a map already built, and gives the check's entry with that key.
func _entry_under(built: BuiltMap, check: StringName, key: String, limit: float, reason: String) -> String:
	var exception := {"check": check, "entry": key, "reason": reason}
	if not is_nan(limit):
		exception["limit"] = limit
	built.data.exceptions = [exception]
	var results := MapChecks.run(built, 1)
	assert_eq(results[0]["entries"], PackedStringArray(), "the exception is matched, so the file is not at fault")
	for result in results:
		for entry: String in result["entries"] if result["id"] == check else PackedStringArray():
			if entry.begins_with(key + ": "):
				var others: int = result["entries"].size() - 1
				if others == 0:
					assert_eq(result["state"], "excepted" if entry.contains("Listed as an exception") else "fail")
				return entry
	fail_test("%s has no entry %s" % [check, key])
	return ""

## Asserts that an exception for this holds just short of the figure, stops just past it, and without a limit is
## not taken but told the limit to write, which then holds. `worse` is 1 where more is worse, and -1 where less is.
func _assert_holds_to(built: BuiltMap, check: StringName, key: String, figure: float, unit: String, worse: int, within: float = 0.02,
		reason: String = "made up") -> void:
	var about := "%s %s, really %s" % [check, key, figure]
	assert_string_contains(_entry_under(built, check, key, figure + within * worse, reason), "Listed as an exception: " + reason)
	var past := _entry_under(built, check, key, figure - within * worse, reason)
	assert_false(past.contains("Listed as an exception"), about)
	assert_string_contains(past, "The exception listed for it holds to %s" % String.num(figure - within * worse).trim_suffix(".0"))
	assert_string_contains(past, " %s, and this is " % unit)
	var bare := _entry_under(built, check, key, NAN, reason)
	assert_false(bare.contains("Listed as an exception"), about)
	var found := RegEx.create_from_string("has no limit: write \"limit\": ([0-9.]+), in (.+), to accept this and nothing worse$").search(bare)
	assert_not_null(found, bare)
	if found != null:
		assert_almost_eq(float(found.get_string(1)), figure, 0.11, about)
		assert_eq(found.get_string(2), unit)
		assert_string_contains(_entry_under(built, check, key, float(found.get_string(1)), reason), "Listed as an exception")

func test_an_exception_for_a_slope_a_cut_or_a_step_holds_to_its_limit() -> void:
	_road("main_st")["y_overrides"] = {"1": 0.0, "2": 90.0}
	var built := _built(true)
	_assert_holds_to(built, &"slopes", "main_st", built.roads.steepest_pct(&"main_st"), "%", 1)
	_assert_holds_to(built, &"slopes", "main_st cut", built.roads.deepest_cut(&"main_st")["depth_m"], "m", 1)
	_road("highland_ave")["y_overrides"] = {"0": 32.0}
	_road("main_st")["y_overrides"] = {"4": 30.0}
	_assert_holds_to(_built(true), &"slopes", "main_st x highland_ave", 2.0, "m", 1)

func test_an_exception_for_a_drive_holds_to_its_limit_on_the_side_it_misses() -> void:
	var takes := func(built: BuiltMap) -> float: return built.roads.drive_time(&"downtown_centre", &"highland_park_entrance", [&"main"])
	for case: Array in [[{"max_s": 100.0}, 1], [{"min_s": 1000.0}, -1], [{"about_s": 100.0}, 1], [{"about_s": 1000.0}, -1],
			[{"about_s": 1000.0, "max_s": 2000.0}, -1], [{"about_s": 100.0, "max_s": 1000.0}, 1]]:
		var target: Dictionary = {"from": "downtown_centre", "to": "highland_park_entrance", "kinds": ["main"]}
		target.merge(case[0])
		_files["map"]["targets"] = [target]
		var built := _built()
		_assert_holds_to(built, &"targets", HIGHLAND, takes.call(built), "s", case[1], 0.02, "it needs the room")

func test_an_exception_for_a_slow_drive_does_not_cover_one_that_is_too_quick() -> void:
	_files["map"]["targets"][0] = {"from": "downtown_centre", "to": "highland_park_entrance", "kinds": ["main"], "min_s": 300.0, "max_s": 400.0}
	_except("targets", HIGHLAND, "slow", 420.0)
	_assert_fails(_check(&"targets"), [[HIGHLAND, "holds to 420 s, and this is "]])

func test_an_exception_for_reach_holds_to_its_limit() -> void:
	_add_anchor("far_off", Vector2(0.0, -30000.0))
	var built := _built()
	_assert_holds_to(built, &"reach", "anchor far_off", built.anchors_game[&"far_off"].length(), "m", 1)

func test_an_exception_for_a_narrow_river_holds_down_to_its_limit() -> void:
	_add_anchor("south_shore", Vector2(3400.0, 1570.0), Vector2(0.0, 60.0))
	var built := _built()
	_assert_holds_to(built, &"river_floor", "south_shore", _least_width(built), "m", -1)
	_files["map"]["anchors"].pop_back()
	_anchor("the_point")["move"] = {"dx": 2.0, "dz": 0.0, "reason": "made up for the test"}
	built = _built()
	_assert_holds_to(built, &"river_floor", "the Point", built.warp.to_game(Vector2.ZERO).length(), "m", 1)

func test_an_exception_for_a_bearing_holds_to_its_limit() -> void:
	_add_anchor("swung", Vector2(0.0, -1600.0), Vector2(-290.0, 0.0))
	var built := _built()
	_assert_holds_to(built, &"bearings", "swung", 360.0 - MapGeo.bearing_deg(built.anchors_game[&"swung"]), "degrees", 1)

func test_an_exception_for_places_apart_holds_to_its_limit() -> void:
	var built := _built()
	_part(built, &"highland_park", &"the_hill", 8.0)
	_assert_holds_to(built, &"touching", "the_hill x highland_park", 8.0, "m", 1, 0.06)

func test_an_exception_for_folds_holds_to_their_number() -> void:
	_add_anchor("pushed", Vector2(3000.0, -4500.0), Vector2(300.0, 0.0))
	_add_anchor("held", Vector2(3300.0, -4500.0))
	var built := _built()
	var words := MapFindings.new(built)
	var by_pushed := built.warp.folds(100.0).filter(func(real: Vector2) -> bool: return words.nearest_anchor(built.warp.to_game(real)) == &"pushed").size()
	assert_gt(by_pushed, 2)
	_assert_holds_to(built, &"no_folds", "pushed", by_pushed, "places", 1, 1.0)

func test_an_exception_for_a_short_street_or_a_shallow_downtown_holds_down_to_its_limit() -> void:
	_files["roads"].append({"id": "short_st", "name": "Short Street", "kind": "main", "source": "hand: made up for the test", "lanes_each_way": 1,
		"points_real": [_ll(Vector2(300.0, -100.0)), _ll(Vector2(900.0, -100.0))]})
	_area("downtown")["main_street"] = "short_st"
	var built := _built()
	_assert_holds_to(built, &"room", "downtown", built.roads.roads[6].length(), "m", -1)
	_area("downtown")["main_street"] = "main_st"
	_area("downtown").erase("members")
	_area("downtown")["outline_real"] = [_ll(Vector2(0.0, 0.0)), _ll(Vector2(900.0, -300.0)), _ll(Vector2(900.0, 0.0))]
	built = _built()
	_assert_holds_to(built, &"room", "downtown depth", 474.3, "m", -1, 0.1)

func test_an_exception_for_a_slow_build_holds_to_its_limit() -> void:
	var built := _built()
	built.build_seconds = 121.0
	_assert_holds_to(built, &"build_time", "build", 121.0, "s", 1)

func test_an_exception_for_a_wet_road_holds_to_the_worst_place() -> void:
	var built := _built()
	var road := built.roads.roads[0]
	var shores: Array[PackedVector2Array] = []
	for i: int in [5, 9]:
		var middle := (road.line[i - 1] + road.line[i]) / 2.0
		var on := (road.line[i] - road.line[i - 1]).normalized()
		var off := on.orthogonal() * 50.0
		var half := on * (2.0 if i == 5 else 3.0)
		shores.append(PackedVector2Array([middle - half - off, middle + half - off, middle + half + off, middle - half + off, middle - half - off]))
	built.banks_game = shores
	built.islands_game = []
	_assert_holds_to(built, &"dry", "main_st", 3.0, "m", 1)

func test_a_limit_where_there_is_no_figure_is_a_fault_of_the_file() -> void:
	_files["map"]["required_places"].append({"name": "Oakland", "level": "full"})
	_road("bridge_st").erase("passes")
	_road("tunnel_rd").erase("joins")
	_road("tunnel_rd").erase("spans")
	_area("the_hill")["main_street"] = "no_road"
	for case: Array in [["places_present", "Oakland"], ["links_present", "southview_tunnel"], ["reachable", "southview"], ["crossings", "main_st x bridge_st"],
			["room", "the_hill"]]:
		_files["map"]["exceptions"] = []
		_except(case[0], case[1], "made up", 5.0)
		var built := _built()
		_assert_fails(_result(built, &"well_formed"), [["exception %s / %s" % case, "it has a limit", "no figure"]])
		var result := _result(built, StringName(case[0]))
		assert_eq(result["state"], "fail", str(case))
		_files["map"]["exceptions"][0].erase("limit")
		built = _built()
		_assert_passes(_result(built, &"well_formed"))
		var texts := _result(built, StringName(case[0]))["entries"] as PackedStringArray
		assert_true(Array(texts).any(func(entry: String) -> bool: return entry.begins_with(case[1] + ": ") and entry.contains("Listed as an exception")), str(case))

func test_a_limit_does_not_blame_the_file_where_no_exception_is_taken() -> void:
	_road("highland_ave").erase("joins")
	_road("north_parkway").erase("joins")
	_except("targets", HIGHLAND, "room", 230.0)
	var built := _built()
	assert_eq(_result(built, &"targets")["state"], "fail")
	_assert_passes(_result(built, &"well_formed"))

# --- A check that stops, and how much was looked at ---

func test_a_check_that_stops_on_a_script_error_does_not_pass() -> void:
	var built := _built()
	assert_true(built.areas_game.erase(&"southview"))    # `room` and `reach` look for its outline
	var results := MapChecks.run(built, 1)
	for id: StringName in [&"room", &"reach"]:
		var result: Dictionary = results[LIVE.find(id)]
		assert_eq(result["id"], id)
		_assert_fails(result, [["check", "did not finish", "southview"]])
	assert_eq(results[LIVE.find(&"bearings")]["state"], "pass")
	assert_engine_error("southview")
	assert_engine_error("southview")

func test_no_exception_covers_a_check_that_stopped_nor_is_one_blamed() -> void:
	_except("room", "check")
	_except("room", "the_hill")
	var built := _built()
	built.areas_game.erase(&"southview")
	var results := MapChecks.run(built, 1)
	assert_eq(results[LIVE.find(&"room")]["state"], "fail")
	_assert_passes(results[0])
	for i in 2:    # `room`, and `reach`
		assert_engine_error("southview")

func test_the_lists_say_how_much_was_looked_at() -> void:
	for case: Array in [[&"places_present", "(4 places, 4 neighborhoods)"], [&"links_present", "(2 on the list)"], [&"reachable", "(4 areas)"],
			[&"targets", "(1 drive)"], [&"landmarks_dry", "(2 landmarks, 4 grounds)"]]:
		assert_string_ends_with(_result(_small, case[0])["message"], case[1])
	_files["map"]["required_places"] = []
	_files["map"]["targets"] = []
	_files["map"]["links"] = []
	_road("bridge_st").erase("spans")
	_road("tunnel_rd").erase("spans")
	var built := _built()
	for case: Array in [[&"places_present", "(0 places, 4 neighborhoods)"], [&"links_present", "(0 on the list)"], [&"targets", "(0 drives)"]]:
		_assert_passes(_result(built, case[0]))
		assert_string_ends_with(_result(built, case[0])["message"], case[1])
	_files["areas"] = []
	assert_string_contains(_check(&"places_present")["message"], "(0 places, 4 neighborhoods): 4 wrong")
	assert_string_ends_with(_check(&"reachable")["message"], "(0 areas)")

# --- places_present ---

func test_a_place_that_is_missing_or_at_another_level_is_named() -> void:
	_files["map"]["required_places"].append({"name": "Oakland", "level": "full"})
	_area("southview")["level"] = "recognizable"
	_assert_fails(_check(&"places_present"), [["Southview", "marked recognizable", "must be suburb"], ["Oakland", "no area", "full"]])

func test_a_neighborhood_in_no_area_or_in_two_is_named() -> void:
	_area("the_hill")["members"] = ["nb:Lower Hill", "nb:Downtown"]
	_assert_fails(_check(&"places_present"), [["nb:Downtown", "2 times", "Downtown and The Hill"], ["nb:Upper Hill", "in no area"]])

# --- links_present ---

func test_a_link_that_no_span_carries_is_named() -> void:
	_road("bridge_st").erase("spans")
	_assert_fails(_check(&"links_present"), [["south_bridge", "South Bridge", "no bridge or tunnel on Bridge Street"]])

func test_a_link_whose_span_is_of_another_kind_is_named() -> void:
	_road("tunnel_rd")["spans"][0]["kind"] = "bridge"
	_assert_fails(_check(&"links_present"), [["southview_tunnel", "it is a tunnel", "Tunnel Road as a bridge"]])

func test_a_link_must_lead_somewhere_at_both_ends() -> void:
	_road("bridge_st")["spans"][0]["to"] = 3    # the road's end, where Tunnel Road is joined
	_assert_passes(_check(&"links_present"))
	_road("tunnel_rd").erase("joins")
	_assert_fails(_check(&"links_present"), [["south_bridge", "leads nowhere at its end at (", "Bridge Street stops there"]])
	_road("bridge_st")["spans"][0]["from"] = 0    # where North Parkway is joined
	_assert_fails(_check(&"links_present"), [["south_bridge", "leads nowhere at its end at ("]])
	_road("bridge_st").erase("joins")
	_assert_fails(_check(&"links_present"), [["south_bridge", "leads nowhere at either end"]])

func test_a_bridge_that_leads_to_a_trail_alone_leads_nowhere_for_a_car() -> void:
	_road("tunnel_rd").erase("joins")
	_road("bridge_st")["spans"][0]["to"] = 3    # the road's end
	_add_road("trail", "trail", [[39.984, -79.981], [39.984, -79.985]], ["bridge_st"])
	_assert_fails(_check(&"links_present"), [["south_bridge", "leads nowhere at its end at ("]])
	_road("trail")["kind"] = "local"
	_assert_passes(_check(&"links_present"))
	# A bridge for bikes may lead to a trail.
	_road("trail")["kind"] = "trail"
	_road("bridge_st")["kind"] = "trail"
	_assert_passes(_check(&"links_present"))

func test_a_link_between_two_anchors_needs_both() -> void:
	_files["map"]["links"].append({"id": "incline", "name": "The Incline", "kind": "incline", "anchors": ["the_point", "the_overlook"]})
	_assert_passes(_check(&"links_present"))
	_files["map"]["links"][2]["anchors"] = ["the_point"]
	_assert_fails(_check(&"links_present"), [["incline", "1 of its two ends"]])

# --- reachable ---

func test_an_area_with_no_way_from_downtown_is_named_and_why() -> void:
	_road("tunnel_rd").erase("joins")
	_assert_fails(_check(&"reachable"), [["southview", "not joined to each other"]])
	_anchor("southview_centre")["routable"] = false
	_area("the_hill")["centre"] = "the_overlook"
	_assert_fails(_check(&"reachable"), [["the_hill", "no road is within 150 m of the anchor the_overlook (The Overlook)"],
		["southview", "southview_centre (Southview) is not marked routable"]])

func test_an_area_that_only_a_trail_reaches_cannot_be_reached() -> void:
	_road("tunnel_rd")["kind"] = "trail"
	_assert_fails(_check(&"reachable"), [["southview", "not joined to each other"]])
	_road("southview_rd")["kind"] = "trail"
	_assert_fails(_check(&"reachable"), [["southview", "no road is within 150 m of the anchor southview_centre (Southview)"]])

func test_when_no_drive_can_start_downtown_that_is_said_once() -> void:
	_anchor("downtown_centre")["routable"] = false
	_assert_fails(_check(&"reachable"), [["downtown_centre", "not marked routable"]])
	_anchor("downtown_centre")["id"] = "town"
	_area("downtown")["centre"] = "town"
	_files["map"]["targets"] = []
	_assert_fails(_check(&"reachable"), [["downtown_centre", "no anchor downtown_centre"]])

# --- slopes ---

func test_a_road_over_its_cap_is_named_with_the_place() -> void:
	_road("main_st")["y_overrides"] = {"1": 0.0, "2": 90.0}
	var result := _check(&"slopes", true)
	assert_eq(result["state"], "fail")
	assert_string_starts_with(result["entries"][0], "main_st: Main Street climbs at ")
	assert_string_contains(result["entries"][0], "% at (")
	assert_string_contains(result["entries"][0], "may climb at 15 %")
	_except("slopes", "main_st", "the slope alone", 1000.0)
	assert_eq(_check(&"slopes", true)["state"], "fail", "how deep it is filled has a key of its own")
	_except("slopes", "main_st cut", "and the fill", 1000.0)
	assert_eq(_check(&"slopes", true)["state"], "excepted")

func test_a_steep_piece_too_short_for_the_profile_is_said_to_be_one() -> void:
	# Two heights a metre and a half apart along the road, which a profile every 25 m passes over.
	var points: Array = _road("southview_rd")["points_real"]
	points.insert(1, _ll(MapGeo.to_real(points[0][0], points[0][1], 40.0, -80.0) + Vector2(100.0, 0.0)))
	points.insert(2, _ll(MapGeo.to_real(points[0][0], points[0][1], 40.0, -80.0) + Vector2(104.0, 0.0)))
	_road("southview_rd")["y_overrides"] = {"1": 5.0, "2": 6.0}
	_assert_fails(_check(&"slopes", true), [["southview_rd", "Southview Road climbs at ", "two heights given too near each other"]])

func test_a_road_cut_or_filled_past_its_limit_is_named_with_the_place() -> void:
	_road("southview_rd")["y_overrides"] = {"1": 25.0}
	_road("southview_rd").erase("joins")
	_assert_fails(_check(&"slopes", true), [["southview_rd cut", "Southview Road", "above the ground at (", "near Southview", "may be 6 m"]])

func test_a_junction_that_is_not_level_is_named_with_the_step() -> void:
	_road("highland_ave")["y_overrides"] = {"0": 32.0}
	_road("main_st")["y_overrides"] = {"4": 30.0}
	_assert_fails(_check(&"slopes", true), [["main_st x highland_ave", "Main Street and Highland Avenue join at (", "2.0 m higher"]])

func test_a_road_high_over_the_bank_of_a_river_is_a_note_and_no_failure() -> void:
	_road("main_st")["y_overrides"] = {"0": 10.2}
	var result := _check(&"slopes", true)
	_assert_passes(result)
	assert_eq(result["notes"].size(), 1, str(result["notes"]))
	if result["notes"].size() == 1:
		assert_string_starts_with(result["notes"][0], "main_st: Main Street stands on a bank by the river, 10.1 m above the ground at (")
		assert_string_contains(result["notes"][0], "near The Point")
		assert_string_contains(result["notes"][0], "shaped in the next stage")

func test_without_heights_the_slopes_fail_and_say_why() -> void:
	_except("slopes", "main_st")
	var built := _built(false)
	_assert_fails(_result(built, &"slopes"), [["heights", "without heights"]])
	_assert_passes(_result(built, &"well_formed"))

# --- targets ---

func test_what_a_drive_may_take() -> void:
	var about := {"about_s": 180.0, "max_s": 240.0}
	var window := {"min_s": 60.0, "max_s": 240.0}
	var any := MapFindings.Takes.ANY
	var room := MapFindings.Takes.ROOM
	var none := MapFindings.Takes.NONE
	for case: Array in [
		[about, 143.9, any], [about, 144.0, null], [about, 180.0, null], [about, 216.0, null], [about, 216.1, room],
		[about, 240.0, room], [about, 240.1, none], [about, INF, none],
		[window, 59.9, any], [window, 60.0, null], [window, 240.0, null], [window, 240.1, any], [window, INF, none],
		[{"about_s": 100.0}, 79.9, any], [{"about_s": 100.0}, 120.0, null], [{"about_s": 100.0}, 120.1, any],
		[{"about_s": 100.0, "min_s": 90.0}, 85.0, any], [{"about_s": 100.0, "max_s": 110.0}, 110.0, null],
		[{"about_s": 100.0, "max_s": 110.0}, 115.0, none],
		[{"min_s": 60.0}, 59.0, any], [{"min_s": 60.0}, 6000.0, null], [{"min_s": 60.0}, INF, none],
		[{"max_s": 60.0}, 1.0, null], [{"max_s": 60.0}, 61.0, any], [{"max_s": 60.0}, INF, none],
		[{"about_s": 100.0}, INF, none]]:
		var verdict := MapRoadChecks.judge_time(case[1], case[0])
		assert_eq(verdict.get("takes"), case[2], str(case))

func test_a_target_with_no_route_fails_and_names_both_places() -> void:
	_files["map"]["targets"].append({"from": "downtown_centre", "to": "the_overlook", "max_s": 100.0})
	_road("highland_ave").erase("joins")
	_road("north_parkway").erase("joins")
	_assert_fails(_check(&"targets"), [
		["downtown_centre > highland_park_entrance", "Downtown to Highland Park entrance by main streets only has no way by road", "not joined"],
		["downtown_centre > the_overlook", "Downtown to The Overlook has no way by road", "no road is within 150 m"]])

func test_no_exception_covers_a_target_that_has_lost_its_route() -> void:
	_files["map"]["targets"] = [{"from": "downtown_centre", "to": "highland_park_entrance", "kinds": ["main"], "min_s": 60.0, "max_s": 170.0}]
	_except("targets", HIGHLAND, "14 s slow; it keeps its place", 190.0)
	assert_eq(_check(&"targets")["state"], "excepted")
	_road("highland_ave").erase("joins")
	_road("highland_ave")["passes"] = [{"with": "main_st", "how": "over"}]
	var built := _built()
	_assert_fails(_result(built, &"targets"), [[HIGHLAND, "Downtown to Highland Park entrance by main streets only has no way by road"]])
	_assert_passes(_result(built, &"reachable"))
	_assert_passes(_result(built, &"well_formed"))

func test_two_targets_with_the_same_ends_have_keys_of_their_own() -> void:
	_files["map"]["targets"].append({"from": "downtown_centre", "to": "highland_park_entrance", "max_s": 10.0})
	_files["map"]["targets"][0]["about_s"] = 100.0
	_assert_fails(_check(&"targets"), [["downtown_centre > highland_park_entrance by main", "about 100 s (80 to 120 s)"],
		["downtown_centre > highland_park_entrance by any", "10 s or less"]])

const HIGHLAND := "downtown_centre > highland_park_entrance"

## The small map with a city so large that the drive to Highland Park takes about this long.
func _take(city_factor: float, seconds: float) -> void:
	_files["map"]["condense"]["city_factor"] = city_factor
	assert_almost_eq(_built().roads.drive_time(&"downtown_centre", &"highland_park_entrance", [&"main"]), seconds, 2.0)

func test_highland_park_at_230_s_passes_only_with_a_room_exception() -> void:
	_take(0.561, 230.0)
	_assert_fails(_check(&"targets"), [[HIGHLAND, "Downtown to Highland Park entrance", "about 180 s (144 to 216 s)", "up to 240 s"]])
	_except("targets", HIGHLAND, "the mushroom farm", 235.0)
	var built := _built()
	assert_eq(_result(built, &"targets")["state"], "fail", "a reason that is not room")
	assert_false(_result(built, &"targets")["entries"][0].contains("mushroom"))
	_assert_passes(_result(built, &"well_formed"))
	_files["map"]["exceptions"][0]["reason"] = "Room: Bloomfield needs its four blocks"
	var result := _check(&"targets")
	assert_eq(result["state"], "excepted")
	_assert_entries(result, [[HIGHLAND, "exception: Room: Bloomfield needs its four blocks"]])

func test_highland_park_at_250_s_fails_even_with_one() -> void:
	_take(0.631, 250.0)
	_except("targets", HIGHLAND, "room", 300.0)
	var built := _built()
	_assert_fails(_result(built, &"targets"), [[HIGHLAND, "never take more than 240 s"]])
	_assert_passes(_result(built, &"well_formed"))

func test_a_range_that_is_missed_takes_any_exception() -> void:
	_files["map"]["targets"] = [{"from": "downtown_centre", "to": "southview_centre", "min_s": 1000.0, "max_s": 2000.0}]
	_assert_fails(_check(&"targets"), [["downtown_centre > southview_centre", "1000 to 2000 s"]])
	_except("targets", "downtown_centre > southview_centre", "it keeps its place", 1.0)
	assert_eq(_check(&"targets")["state"], "excepted")

# --- reach ---

func test_an_anchor_a_road_and_an_outline_past_7000_m_are_named() -> void:
	_add_anchor("far_off", Vector2(0.0, -30000.0))
	_road("main_st")["points_real"][5] = [40.011, -79.6]
	_area("southview")["outline_real"][2] = _ll(Vector2(0.0, 30000.0))
	_assert_fails(_check(&"reach"), [["anchor far_off", "Far Off is ", "7000 m"], ["area southview", "outline of Southview", "points are past"],
		["road main_st", "Main Street is ", "points are past"]])

func test_a_place_just_within_7000_m_is_near_enough() -> void:
	var warp := _built().warp
	var real := 7000.0
	while warp.to_game(Vector2(0.0, -real)).length() < 6999.0:
		real += 1.0
	_add_anchor("near_enough", Vector2(0.0, -real))
	_assert_passes(_check(&"reach"))
	_files["map"]["anchors"].back()["real"] = _ll(Vector2(0.0, -real - 10.0))
	_assert_fails(_check(&"reach"), [["anchor near_enough"]])

# --- reach, of grounds and landmarks ---

func test_a_ground_and_a_landmark_past_7000_m_are_named() -> void:
	_of(_files["landmarks"], "bank_tower")["real"] = _ll(Vector2(40000.0, 0.0))
	_of(_files["grounds"], "hill_cemetery")["outline_real"] = [_ll(Vector2(40000.0, 0.0)), _ll(Vector2(41000.0, 0.0)), _ll(Vector2(41000.0, 900.0))]
	_assert_fails(_check(&"reach"), [["ground hill_cemetery", "the outline of Hill Cemetery"], ["landmark bank_tower", "Bony Melon"]])

# --- river_floor ---

func test_a_river_that_a_hand_move_narrows_is_named_by_the_nearest_anchor() -> void:
	_add_anchor("south_shore", Vector2(3400.0, 1570.0), Vector2(0.0, 60.0))
	var result := _check(&"river_floor")
	_assert_fails(result, [["south_shore", "m wide at (", "near South Shore", "must be 150 m", "the worst of "]])
	assert_string_contains(result["entries"][0], "%.1f m wide" % _least_width(_built()))

func _least_width(built: BuiltMap) -> float:
	var least := INF
	for width in built.warp.channel_widths():
		least = minf(least, width["width_game"])
	return least

func test_a_river_may_be_measured_2_m_under_the_floor_and_no_more() -> void:
	_add_anchor("south_shore", Vector2(3400.0, 1570.0), Vector2(0.0, 1.0))
	for case: Array in [[148.2, "pass"], [147.8, "fail"]]:
		var low := 1.0    # a longer move leaves less of the river
		var high := 60.0
		for i in 10:
			_files["map"]["anchors"].back()["move"]["dz"] = (low + high) / 2.0
			if _least_width(_built()) > case[0]:
				low = (low + high) / 2.0
			else:
				high = (low + high) / 2.0
		var built := _built()
		assert_almost_eq(_least_width(built), case[0], 0.1)
		assert_eq(_result(built, &"river_floor")["state"], case[1])

func test_a_narrow_river_past_the_edge_of_the_city_does_not_count() -> void:
	for sector: Dictionary in _files["map"]["condense"]["sectors"]:
		sector["city_radius_real_m"] = 3000.0
	_files["map"]["condense"]["sectors"].reverse()    # their order in the file makes no difference
	_add_anchor("bend", Vector2(4259.0, 2030.0), Vector2(0.0, 60.0))
	var built := _built()
	assert_true(built.warp.channel_widths().any(func(w: Dictionary) -> bool: return w["width_game"] < 140.0))
	_assert_passes(_result(built, &"river_floor"))
	for sector: Dictionary in _files["map"]["condense"]["sectors"]:
		sector["city_radius_real_m"] = 7000.0
	assert_eq(_check(&"river_floor")["state"], "fail")

func test_a_move_that_carries_the_point_off_is_named() -> void:
	_anchor("the_point")["move"] = {"dx": 0.4, "dz": 0.0, "reason": "made up for the test"}
	_assert_passes(_check(&"river_floor"))
	_anchor("the_point")["move"]["dx"] = 2.0
	_assert_fails(_check(&"river_floor"), [["the Point", "2.0 m", "0.5 m"]])

# --- bearings ---

func test_an_anchor_swung_more_than_15_degrees_is_named() -> void:
	_add_anchor("swung", Vector2(0.0, -1600.0), Vector2(290.0, 0.0))
	_assert_fails(_check(&"bearings"), [["swung", "Swung", "20 degrees", "really at 0 degrees", "15 is the limit"]])
	_files["map"]["anchors"].back()["move"]["dx"] = -290.0
	_assert_fails(_check(&"bearings"), [["swung", "340 degrees"]])
	_files["map"]["anchors"].back()["move"]["dx"] = -219.0
	_assert_fails(_check(&"bearings"), [["swung", "15.3 degrees off"]])
	_files["map"]["anchors"].back()["move"]["dx"] = -210.0
	_assert_passes(_check(&"bearings"))

func test_an_anchor_800_m_from_the_point_is_not_held_to_the_bearing_limit() -> void:
	_add_anchor("near_by", Vector2(0.0, -800.0), Vector2(290.0, 0.0))
	var built := _built()
	assert_gt(MapGeo.bearing_deg(built.anchors_game[&"near_by"]), 30.0)
	_assert_passes(_result(built, &"bearings"))

# --- touching ---

func _shift_area(built: BuiltMap, area: StringName, by: Vector2) -> void:
	var moved: Array[PackedVector2Array] = []
	for ring: PackedVector2Array in built.areas_game[area]:
		moved.append(Transform2D(0.0, by) * ring)
	built.areas_game[area] = moved

## Moves an area east until it is this far from another.
func _part(built: BuiltMap, area: StringName, from: StringName, metres: float) -> void:
	for i in 20:
		_shift_area(built, area, Vector2(metres - MapOutlines.gap(built.areas_game[area], built.areas_game[from]), 0.0))
	assert_almost_eq(MapOutlines.gap(built.areas_game[area], built.areas_game[from]), metres, 0.05)

func test_areas_that_touch_in_the_table_must_come_within_5_m() -> void:
	var built := _built()
	_part(built, &"highland_park", &"the_hill", 4.8)
	_assert_passes(_result(built, &"touching"))
	_part(built, &"highland_park", &"the_hill", 5.2)
	_assert_fails(_result(built, &"touching"), [["the_hill x highland_park", "The Hill and Highland Park touch in reality", "m apart", "5 m is the limit"]])

func test_the_members_of_one_area_need_not_touch_on_the_map() -> void:
	var built := _built()
	var rings: Array[PackedVector2Array] = built.areas_game[&"the_hill"]
	assert_eq(rings.size(), 2)
	# Lower Hill still touches Downtown, and Upper Hill Highland Park, with 20 m between the two of them.
	rings[0] = Transform2D(0.0, Vector2(-20.0, 0.0)) * rings[0]
	_assert_passes(_result(built, &"touching"))

func test_a_further_piece_of_a_place_does_not_make_it_touch() -> void:
	# The table has what touches from the largest piece alone.
	_row("neighborhoods", "nb:Highland Park")["more"] = [_row("neighborhoods", "nb:Upper Hill")["outline"]]
	var built := _built()
	_assert_passes(_result(built, &"touching"))
	var rings: Array[PackedVector2Array] = built.areas_game[&"highland_park"]
	assert_eq(rings.size(), 2)
	rings[0] = Transform2D(0.0, Vector2(400.0, 0.0)) * rings[0]
	_assert_fails(_result(built, &"touching"), [["the_hill x highland_park", "m apart"]])

func test_a_neighborhood_in_no_area_touches_nothing() -> void:
	_files["areas"].remove_at(2)    # Highland Park
	_assert_passes(_check(&"touching"))

## Southview as a suburb of the table, moved to `gap` real metres east of Downtown.
func _put_southview_by_downtown(gap: float) -> void:
	var downtown: Array = _row("neighborhoods", "nb:Downtown")["outline"]
	var east := -INF
	for p: Array in downtown:
		east = maxf(east, MapGeo.to_real(p[0], p[1], 40.0, -80.0).x)
	_row("neighborhoods", "nb:Lower Hill")["touches"] = []
	_row("neighborhoods", "nb:Downtown")["touches"] = []
	_row("neighborhoods", "nb:Upper Hill")["touches"] = []
	var x := east + gap
	_row("municipalities", "mu:Southview")["outline"] = [_ll(Vector2(x, -400.0)), _ll(Vector2(x + 500.0, -400.0)), _ll(Vector2(x + 500.0, 300.0)),
		_ll(Vector2(x, 300.0)), _ll(Vector2(x, -400.0))]
	_area("southview").erase("outline_real")
	_area("southview")["members"] = ["mu:Southview"]
	_files["areas"].remove_at(1)    # The Hill, on whose ground Southview now is

func test_a_suburb_that_borders_the_city_must_come_within_12_m() -> void:
	_put_southview_by_downtown(20.0)
	var built := _built()
	_part(built, &"southview", &"downtown", 11.8)
	_assert_passes(_result(built, &"touching"))
	_part(built, &"southview", &"downtown", 12.2)
	_assert_fails(_result(built, &"touching"), [["downtown x southview", "Downtown and Southview touch in reality", "12 m is the limit"]])

func test_a_suburb_more_than_30_m_from_the_city_does_not_border_it() -> void:
	_put_southview_by_downtown(35.0)
	var built := _built()
	_shift_area(built, &"southview", Vector2(30.0, 0.0))
	_assert_passes(_result(built, &"touching"))

# --- no_folds ---

func test_ground_that_a_hand_move_folds_is_named_by_the_nearest_anchor() -> void:
	_add_anchor("pushed", Vector2(3000.0, -4500.0), Vector2(300.0, 0.0))
	_add_anchor("held", Vector2(3300.0, -4500.0))
	var built := _built()
	assert_gt(built.warp.folds(100.0).size(), 0)
	var result := _result(built, &"no_folds")
	assert_eq(result["state"], "fail")
	for entry: String in result["entries"]:
		assert_string_contains(entry, "folded over at (")
		assert_true(entry.begins_with("pushed: ") or entry.begins_with("held: "), entry)

# --- room ---

func test_a_full_neighborhood_needs_400_m_of_its_main_street() -> void:
	_area("downtown")["main_street"] = "highland_ave"
	_area("highland_park")["level"] = "full"
	_assert_fails(_check(&"room"), [["downtown", "Highland Avenue runs 0 m inside Downtown or along its edge", "must run 400 m"]])

func test_a_main_street_just_under_400_m_is_too_short() -> void:
	_files["roads"].append({"id": "short_st", "name": "Short Street", "kind": "main", "source": "hand: made up for the test", "lanes_each_way": 1})
	_area("downtown")["main_street"] = "short_st"
	for case: Array in [[790.0, "fail"], [810.0, "pass"]]:    # the centre is drawn at half its size
		_files["roads"].back()["points_real"] = [_ll(Vector2(300.0, -100.0)), _ll(Vector2(300.0 + case[0], -100.0))]
		assert_eq(_check(&"room")["state"], case[1], str(case))

func test_the_main_street_of_any_area_must_be_a_road() -> void:
	_area("southview")["main_street"] = "south_st"
	_assert_fails(_check(&"room"), [["southview", "Southview", "south_st", "no such road"]])

func test_the_main_street_of_an_area_may_not_be_a_trail() -> void:
	_add_road("trail", "trail", [[40.0005, -79.997], [40.0025, -79.987]])
	_area("downtown")["main_street"] = "trail"
	_assert_fails(_check(&"room"), [["downtown", "the main street of Downtown is given as Trail", "a trail"]])
	_area("downtown")["main_street"] = "main_st"
	_area("the_hill")["main_street"] = "trail"
	_assert_fails(_check(&"room"), [["the_hill", "a trail"]])

func test_a_recognizable_area_may_have_a_short_main_street() -> void:
	_area("the_hill")["main_street"] = "southview_rd"
	_assert_passes(_check(&"room"))

func test_downtown_must_go_500_m_inland() -> void:
	_area("downtown").erase("members")
	_area("downtown")["outline_real"] = [_ll(Vector2(0.0, 0.0)), _ll(Vector2(900.0, -300.0)), _ll(Vector2(900.0, 0.0))]
	_assert_fails(_check(&"room"), [["downtown depth", "Downtown goes 474 m inland", "must go 500 m"]])
	_area("downtown")["outline_real"][1] = _ll(Vector2(950.0, -300.0))
	_assert_fails(_check(&"room"), [["downtown depth", "goes 498 m inland"]])
	_area("downtown")["outline_real"][1] = _ll(Vector2(960.0, -300.0))
	_assert_passes(_check(&"room"))
	_area("downtown")["id"] = "town"
	_assert_fails(_check(&"room"), [["downtown depth", "there is no area with the id downtown"]])

## What `room` finds wrong with a main street of this line, in a Downtown of these rings: its text, or "".
func _room_of(street: Array[Vector2], rings: Array[PackedVector2Array]) -> String:
	var built := _built()
	built.areas_game[&"downtown"] = rings
	built.roads.roads[0].line = PackedVector2Array(street)
	assert_eq(built.roads.roads[0].id, &"main_st")
	var found := MapFindings.new(built)
	MapPlaceChecks.room(found)
	assert_lte(found.list.size(), 1, str(found.list))
	return "" if found.list.is_empty() else "%s: %s" % [found.list[0]["key"], found.list[0]["text"]]

## Asserts how much of a street counts for a Downtown of these rings, which must be under 400 m to be told.
func _assert_counts(street: Array[Vector2], metres: float, rings: Array[PackedVector2Array] = [_box(0.0, 1000.0)]) -> void:
	assert_eq(_room_of(street, rings), "downtown: Main Street runs %.0f m inside Downtown or along its edge, and must run 400 m" % metres, str(street))

## From one x to another, and from y 0 to 1000.
func _box(west: float, east: float) -> PackedVector2Array:
	return PackedVector2Array([Vector2(west, 0.0), Vector2(east, 0.0), Vector2(east, 1000.0), Vector2(west, 1000.0), Vector2(west, 0.0)])

func test_a_main_street_on_the_edge_counts_whole_and_once() -> void:
	_assert_counts([Vector2(100.0, 0.0), Vector2(400.0, 0.0)], 300.0)
	_assert_counts([Vector2(100.0, 0.0), Vector2(495.0, 0.0)], 395.0)
	assert_eq(_room_of([Vector2(100.0, 0.0), Vector2(505.0, 0.0)], [_box(0.0, 1000.0)]), "")
	var wobbly: Array[Vector2] = []
	for i in 11:
		wobbly.append(Vector2(100.0 + 30.0 * i, 6.0 if i % 2 == 0 else -6.0))
	_assert_counts(wobbly, MapGeo.polyline_length(PackedVector2Array(wobbly)))

func test_a_main_street_beside_the_edge_counts_up_to_20_m_off() -> void:
	for off: float in [15.0, 19.8]:
		_assert_counts([Vector2(100.0, -off), Vector2(400.0, -off)], 300.0)
	for off: float in [20.2, 25.0]:
		_assert_counts([Vector2(100.0, -off), Vector2(400.0, -off)], 0.0)

func test_a_main_street_that_crosses_the_edge_gains_nothing_by_it() -> void:
	_assert_counts([Vector2(500.0, -300.0), Vector2(500.0, 200.0)], 200.0)
	# Through a corner of the area: 100 m inside, and near two edges for less than 100 m at a time.
	_assert_counts([Vector2(100.0, -300.0), Vector2(100.0, 100.0), Vector2(-300.0, 100.0)], 200.0)

func test_a_stretch_along_the_edge_counts_from_100_m() -> void:
	# In from far off, along the edge at 15 m, and out again: 5 m of each leg are within 20 m of it too.
	for case: Array in [[88.0, 0.0], [92.0, 102.0]]:
		var far: float = 100.0 + case[0]
		_assert_counts([Vector2(100.0, -300.0), Vector2(100.0, -15.0), Vector2(far, -15.0), Vector2(far, -300.0)], case[1])
	# Two stretches of 80 m with a way round between them are not one of 160 m.
	_assert_counts([Vector2(100.0, -10.0), Vector2(180.0, -10.0), Vector2(180.0, -40.0), Vector2(190.0, -40.0), Vector2(190.0, -10.0),
		Vector2(270.0, -10.0)], 0.0)

func test_a_main_street_partly_inside_and_partly_along_the_edge_counts_no_metre_twice() -> void:
	# 100 m inside, of which the last 20 are near the edge already, then 10 m out and 150 m beside it.
	_assert_counts([Vector2(300.0, 100.0), Vector2(300.0, -10.0), Vector2(450.0, -10.0)], 260.0)

func test_a_main_street_between_two_members_of_its_area_counts_once() -> void:
	var street: Array[Vector2] = [Vector2(500.0, 300.0), Vector2(500.0, 600.0)]
	for apart: float in [8.0, 0.0, -8.0]:    # their borders leave a strip between them, are the same, or overlap
		_assert_counts(street, 300.0, [_box(0.0, 500.0 - apart / 2.0), _box(500.0 + apart / 2.0, 1000.0)])
	var wobbly: Array[Vector2] = []
	for i in 11:
		wobbly.append(Vector2(507.0 if i % 2 == 0 else 493.0, 300.0 + 30.0 * i))
	_assert_counts(wobbly, MapGeo.polyline_length(PackedVector2Array(wobbly)), [_box(0.0, 496.0), _box(504.0, 1000.0)])

func test_a_line_is_measured_inside_several_rings_and_only_once() -> void:
	var square := func(x: float, wide: float) -> PackedVector2Array:
		return PackedVector2Array([Vector2(x, -10.0), Vector2(x + wide, -10.0), Vector2(x + wide, 10.0), Vector2(x, 10.0), Vector2(x, -10.0)])
	var line := PackedVector2Array([Vector2(-50.0, 0.0), Vector2(30.0, 0.0), Vector2(200.0, 0.0), Vector2(200.0, 50.0)])
	for case: Array in [[[], 0.0], [[[0.0, 20.0]], 20.0], [[[0.0, 20.0], [40.0, 60.0]], 80.0], [[[0.0, 20.0], [10.0, 20.0]], 30.0],
		[[[0.0, 20.0], [20.0, 20.0]], 40.0], [[[190.0, 20.0]], 20.0], [[[-100.0, 400.0]], 260.0], [[[500.0, 20.0]], 0.0]]:
		var rings: Array[PackedVector2Array] = []
		for ring: Array in case[0]:
			rings.append(square.call(ring[0], ring[1]))
		assert_almost_eq(MapOutlines.length_served(line, rings, 20.0, INF), case[1], 0.01, str(case))

func test_how_far_two_lines_are_apart() -> void:
	var a: Array[PackedVector2Array] = [PackedVector2Array([Vector2(0.0, 0.0), Vector2(100.0, 0.0)])]
	for case: Array in [[Vector2(50.0, 7.0), Vector2(50.0, 90.0), 7.0], [Vector2(50.0, -20.0), Vector2(50.0, 20.0), 0.0],
		[Vector2(103.0, 4.0), Vector2(200.0, 4.0), 5.0], [Vector2(-50.0, 30.0), Vector2(150.0, 30.0), 30.0]]:
		var b: Array[PackedVector2Array] = [PackedVector2Array([case[0], case[1]])]
		assert_almost_eq(MapOutlines.gap(a, b), case[2], 0.001, str(case))
		assert_true(MapOutlines.any_within(a, b, case[2] + 0.01), str(case))
		if case[2] > 0.0:
			assert_false(MapOutlines.any_within(a, b, case[2] - 0.01), str(case))

# --- crossings ---

func test_an_undeclared_crossing_is_named_with_the_place() -> void:
	_road("bridge_st").erase("passes")
	_assert_fails(_check(&"crossings"), [["main_st x bridge_st", "Main Street and Bridge Street meet at (", "declare a join or a pass"]])

func test_a_join_that_makes_no_junction_is_named() -> void:
	_road("southview_rd")["joins"].append({"with": "main_st"})
	_assert_fails(_check(&"crossings"), [["main_st x southview_rd", "declared joined, and never meet"]])

func test_a_pass_between_roads_that_never_come_near_each_other_is_named() -> void:
	_road("southview_rd")["passes"] = [{"with": "main_st", "how": "over"}]
	_assert_fails(_check(&"crossings"), [["main_st x southview_rd", "Main Street and Southview Road are declared to pass", "never come within 15 m"]])

func test_the_report_says_of_each_pass_which_road_is_over_and_how_much_room_there_is() -> void:
	var words := MapFindings.new(_small)
	var found := {"over": &"main_st", "under": &"bridge_st", "at": Vector2(10.2, -20.4), "over_m": 12.34, "under_m": 6.21, "places": 1, "is_touching": true}
	assert_eq(MapCli.pass_line(found, words), "Main Street at 12.3 m over Bridge Street at 6.2 m: 6.1 m of room at (10, -20)")
	found["over_m"] = 10.2
	assert_eq(MapCli.pass_line(found, words), "Main Street at 10.2 m over Bridge Street at 6.2 m: 4.0 m of room at (10, -20) <- LESS THAN 5 m")
	found["over_m"] = 6.2
	assert_string_ends_with(MapCli.pass_line(found, words), ": 0.0 m of room at (10, -20) <- LESS THAN 5 m", "level, and not the wrong way up")
	found.merge({"over_m": 5.0, "places": 3}, true)
	assert_string_ends_with(MapCli.pass_line(found, words), ": -1.2 m of room at (10, -20) (the least of 3 such places) <- THE WRONG WAY UP")
	found.merge({"over_m": 20.0, "places": 1, "is_touching": false}, true)
	assert_string_ends_with(MapCli.pass_line(found, words), ": 13.8 m of room at (10, -20), where they are nearest, as they never cross")
	found["at"] = null
	assert_eq(MapCli.pass_line(found, words), "Main Street over Bridge Street: they never come near each other")

func test_the_report_says_of_each_level_crossing_how_high_the_two_are_and_marks_a_step_over_half_a_metre() -> void:
	var words := MapFindings.new(_small)
	var found := {"trail": &"main_st", "road": &"bridge_st", "at": Vector2(10.2, -20.4), "trail_m": 12.34, "road_m": 6.21}
	assert_eq(MapCli.level_line(found, words), "Main Street at 12.3 m and Bridge Street at 6.2 m: a step of 6.1 m at (10, -20) <- MORE THAN 0.5 m")
	found["trail_m"] = 5.6
	assert_eq(MapCli.level_line(found, words), "Main Street at 5.6 m and Bridge Street at 6.2 m: a step of 0.6 m at (10, -20) <- MORE THAN 0.5 m")
	found["trail_m"] = 5.72
	assert_eq(MapCli.level_line(found, words), "Main Street at 5.7 m and Bridge Street at 6.2 m: a step of 0.5 m at (10, -20)")
	found["trail_m"] = 6.21
	assert_eq(MapCli.level_line(found, words), "Main Street at 6.2 m and Bridge Street at 6.2 m: a step of 0.0 m at (10, -20)")

func test_a_road_that_meets_itself_is_named() -> void:
	_road("southview_rd")["points_real"].append_array([[39.960, -79.976], [39.960, -79.985], [39.970, -79.985]])
	_assert_fails(_check(&"crossings"), [["southview_rd x southview_rd", "Southview Road meets itself at (", "split it in two"]])

func test_two_roads_that_meet_twice_make_one_entry_with_the_count() -> void:
	_road("southview_rd")["points_real"].append_array([[39.960, -79.976], [39.972, -79.99]])
	_road("tunnel_rd").erase("spans")
	_road("southview_rd").erase("joins")
	_assert_fails(_check(&"crossings"), [["tunnel_rd x southview_rd", "one of 2 such places"], ["southview_rd x southview_rd"]])

# --- build_time ---

func test_a_build_of_more_than_120_s_fails() -> void:
	var built := _built()
	built.build_seconds = 120.0
	_assert_passes(_result(built, &"build_time"))
	built.build_seconds = 121.0
	_assert_fails(_result(built, &"build_time"), [["build", "121 s", "120 s"]])

# --- dry ---

func test_a_road_through_the_river_without_a_bridge_is_named() -> void:
	_road("bridge_st").erase("spans")
	_assert_fails(_check(&"dry"), [["bridge_st", "Bridge Street is in the river at (", "near South Bridge", "m from the shore"]])

func test_a_bridge_must_reach_the_shore() -> void:
	_road("bridge_st")["points_real"][1] = [39.9905, -79.98]    # out over the water
	_assert_fails(_check(&"dry"), [["bridge_st", "Bridge Street is in the river"]])

func test_a_road_may_stray_a_metre_over_the_shore_and_no_more() -> void:
	var built := _built()
	var road := built.roads.roads[0]
	var at := road.at(300.0)
	var on := (road.at(301.0) - at).normalized()
	var off := on.orthogonal()
	for case: Array in [[0.8, "pass"], [1.3, "fail"]]:
		# Water along 80 m of the road, whose shore is this far past it.
		var over: float = case[0]
		var shore := PackedVector2Array([at - on * 40.0 + off * over, at + on * 40.0 + off * over, at + on * 40.0 - off * 100.0,
			at - on * 40.0 - off * 100.0, at - on * 40.0 + off * over])
		built.banks_game = [shore]
		built.islands_game = []
		assert_eq(_result(built, &"dry")["state"], case[1], str(case))
	built.islands_game = [built.banks_game[0]]
	_assert_passes(_result(built, &"dry"))

func test_water_between_two_points_of_a_road_is_found_and_each_stretch_counted() -> void:
	var built := _built()
	var road := built.roads.roads[0]
	var shores: Array[PackedVector2Array] = []
	for i: int in [5, 9]:
		assert_gt(road.along[i] - road.along[i - 1], MapRoadChecks.DRY_STEP_M)
		var middle := (road.line[i - 1] + road.line[i]) / 2.0
		var on := (road.line[i] - road.line[i - 1]).normalized()
		var off := on.orthogonal() * 50.0
		var half := on * (2.0 if i == 5 else 3.0)
		shores.append(PackedVector2Array([middle - half - off, middle + half - off, middle + half + off, middle - half + off, middle - half - off]))
	built.banks_game = shores
	built.islands_game = []
	_assert_fails(_result(built, &"dry"), [["main_st", "3 m from the shore", "the worst of 2 such places"]])

func test_a_trail_by_a_river_must_be_dry_like_any_road() -> void:
	_add_road("trail", "trail", [[39.993, -79.985], [39.987, -79.985]])    # straight across the South River
	_assert_fails(_check(&"dry"), [["trail", "Trail is in the river at ("]])

# --- landmarks_dry ---

func test_a_landmark_in_the_river_is_named() -> void:
	_of(_files["landmarks"], "bank_tower")["real"] = [39.9895, -79.98]
	_assert_fails(_check(&"landmarks_dry"), [["landmark bank_tower", "Bony Melon is in the river at (", "near South Bridge", "m from the shore"]])

func test_a_ground_that_runs_into_the_river_is_named() -> void:
	_of(_files["grounds"], "hill_cemetery")["outline_real"] = [[39.996, -79.98], [39.988, -79.98], [39.988, -79.975], [39.996, -79.975]]
	_assert_fails(_check(&"landmarks_dry"), [["ground hill_cemetery", "the outline of Hill Cemetery is in the river at (", "m from the shore"]])

## The small map without heights, whose only water is a square 200 m wide. Its west shore is this far east of the
## east side of one thing.
func _with_water_beside(thing: Rect2, gap: float) -> BuiltMap:
	var built := _built()
	built.banks_game = [_ring(Rect2(thing.end.x + gap, thing.get_center().y - 100.0, 200.0, 200.0))]
	built.islands_game = []
	return built

func _ring(box: Rect2) -> PackedVector2Array:
	return PackedVector2Array([box.position, Vector2(box.end.x, box.position.y), box.end, Vector2(box.position.x, box.end.y), box.position])

func test_a_landmark_s_whole_footprint_must_be_dry() -> void:
	# 40 m from west to east and 30 m from north to south.
	var at: Vector2 = _small.landmarks_game[&"bank_tower"]
	var tower := Rect2(at - Vector2(20.0, 15.0), Vector2(40.0, 30.0))
	_assert_passes(_result(_with_water_beside(tower, 0.1), &"landmarks_dry"))
	_assert_fails(_result(_with_water_beside(tower, -0.5), &"landmarks_dry"), [["landmark bank_tower", "0.5 m from the shore"]])

func test_a_footprint_lies_along_its_bearing() -> void:
	var middle := Vector2(100.0, 50.0)
	var corners := {90.0: [Vector2(-20, -15), Vector2(20, -15), Vector2(20, 15), Vector2(-20, 15)],
		0.0: [Vector2(-15, 20), Vector2(-15, -20), Vector2(15, -20), Vector2(15, 20)]}
	for bearing: float in corners:
		var ring := MapGeo.footprint(middle, Vector2(40.0, 30.0), bearing)
		assert_eq(ring.size(), 5)
		assert_eq(ring[0], ring[4], "a closed ring")
		for i in 4:
			assert_almost_eq(ring[i] - middle, corners[bearing][i], Vector2(0.01, 0.01), "bearing %s, corner %d" % [bearing, i])
	# From the south-west to the north-east.
	var aslant := MapGeo.footprint(middle, Vector2(40.0, 30.0), 45.0)
	assert_almost_eq((aslant[1] - aslant[0]).normalized(), Vector2(1.0, -1.0).normalized(), Vector2(0.001, 0.001))
	assert_almost_eq(aslant[0].distance_to(aslant[1]), 40.0, 0.01)

## The bank tower made a stadium of 60 by 40 m that lies along Main Street, its near side `gap` metres north of the
## street's line.
func _stadium_by_main_street(gap: float) -> void:
	var line := _small.roads.line(&"main_st")
	var at := line[line.size() / 2]
	var way := (line[line.size() / 2 + 1] - at).normalized()
	var north := Vector2(way.y, -way.x)
	var tower := _of(_files["landmarks"], "bank_tower")
	tower.merge({"kind": "stadium", "footprint_m": [60.0, 40.0], "bearing_deg": MapGeo.bearing_deg(way)}, true)
	# The small map's warp is undone by trying: the place that lands where it should.
	var wanted := at + north * (20.0 + gap)
	var real := wanted
	for i in 30:
		real += wanted - _small.warp.to_game(real)
	tower["real"] = _ll(real)

func test_a_stadium_keeps_6_m_clear_of_every_road() -> void:
	_stadium_by_main_street(6.5)
	_assert_passes(_check(&"landmarks_dry"))
	_stadium_by_main_street(5.0)
	_assert_fails(_check(&"landmarks_dry"), [["landmark bank_tower roads", "Bony Melon stands 5.0 m from Main Street at (", "must be 6 m"]])
	_road("main_st")["kind"] = "trail"
	_assert_fails(_check(&"landmarks_dry"), [["landmark bank_tower roads", "Main Street"]])

func test_a_road_through_a_stadium_is_0_m_from_it() -> void:
	_stadium_by_main_street(-20.0)
	_assert_fails(_check(&"landmarks_dry"), [["landmark bank_tower roads", "Bony Melon stands 0.0 m from Main Street"]])

func test_a_road_that_lies_all_inside_a_stadium_is_0_m_from_it() -> void:
	_files["roads"] = []
	_files["map"]["links"] = []
	var at := MapGeo.to_real(40.003, -79.989, 40.0, -80.0)
	_add_road("back_lane", "local", [_ll(at), _ll(at + Vector2(10.0, 0.0))])
	_of(_files["landmarks"], "bank_tower").merge({"kind": "stadium", "footprint_m": [200.0, 200.0], "bearing_deg": 30.0}, true)
	_assert_fails(_check(&"landmarks_dry"), [["landmark bank_tower roads", "stands 0.0 m from Back Lane"]])

func test_a_building_may_stand_by_a_road() -> void:
	_stadium_by_main_street(2.0)
	_of(_files["landmarks"], "bank_tower")["kind"] = "building"
	_assert_passes(_check(&"landmarks_dry"))

func test_a_ground_may_stray_a_metre_over_the_shore_and_no_more() -> void:
	var box := Rect2(_small.grounds_game[&"hill_cemetery"][0], Vector2.ZERO)
	for p: Vector2 in _small.grounds_game[&"hill_cemetery"]:
		box = box.expand(p)
	var built := _with_water_beside(box, 0.0)
	built.grounds_game[&"hill_cemetery"] = _ring(box)
	_assert_passes(_result(built, &"landmarks_dry"))
	for case: Array in [[0.8, "pass"], [1.3, "fail"]]:
		built.banks_game = _with_water_beside(box, -case[0]).banks_game
		assert_eq(_result(built, &"landmarks_dry")["state"], case[1], str(case))

func test_a_basin_is_no_river() -> void:
	# Round a stretch of Highland Avenue, which has no bridge.
	_of(_files["grounds"], "hilltop_reservoir")["outline_real"] = [[40.019, -79.951], [40.019, -79.949], [40.021, -79.949], [40.021, -79.951]]
	var built := _built()
	assert_true(MapGeo.point_in_polygon(built.warp.to_game(MapGeo.to_real(40.02, -79.95, 40.0, -80.0)), built.grounds_game[&"hilltop_reservoir"]))
	_assert_passes(_result(built, &"dry"))
	_assert_passes(_result(built, &"landmarks_dry"))

# --- landmarks_each ---

## The small map has a tower in Downtown, a cemetery on The Hill and four things in Highland Park. Southview has nothing.
const SOUTHVIEW_HAS_NONE: Array = ["southview", "Southview has no landmark, no park or other ground and no station, in it or within 60 m of it"]

## Something in the south of the small map, at a place given as [latitude, longitude].
func _put(kind: String, at: Array) -> void:
	_files["landmarks"].append({"id": "corner_hall", "name": "Corner Hall", "kind": kind, "real": at, "footprint_m": [10.0, 10.0],
		"bearing_deg": 0.0, "height_m": 9.0, "source": "hand: made up for the test"})

func test_an_area_without_a_landmark_a_ground_or_a_station_is_named() -> void:
	var result := _result(_small, &"landmarks_each", 4)
	_assert_fails(result, [SOUTHVIEW_HAS_NONE])
	_put("hall", [39.965, -79.98])
	result = _result(_built(), &"landmarks_each", 4)
	_assert_passes(result)
	assert_string_ends_with(result["message"], "(4 areas)")

func test_a_trailhead_is_no_landmark_of_an_area() -> void:
	_put("trailhead", [39.965, -79.98])
	_assert_fails(_result(_built(), &"landmarks_each", 4), [SOUTHVIEW_HAS_NONE])

func test_a_ground_or_a_station_serves_an_area_as_a_landmark_does() -> void:
	_files["grounds"].append({"id": "field", "name": "The Field", "kind": "park", "source": "hand: made up for the test",
		"outline_real": [[39.966, -79.982], [39.966, -79.98], [39.964, -79.98], [39.964, -79.982]]})
	_assert_passes(_result(_built(), &"landmarks_each", 4))
	# One that lies all round the area serves it too, though its line is far from the area's.
	_files["grounds"].back()["outline_real"] = [[39.99, -80.0], [39.99, -79.96], [39.94, -79.96], [39.94, -80.0]]
	_assert_passes(_result(_built(), &"landmarks_each", 4))
	_files["grounds"].pop_back()
	_files["map"]["anchors"].append({"id": "south_station", "name": "South Station", "kind": "station", "ref": "hand", "real": [39.965, -79.98],
		"height_real_m": 200.0, "source": "hand: made up for the test"})
	_assert_passes(_result(_built(), &"landmarks_each", 4))

func test_what_stands_up_to_60_m_outside_an_area_serves_it_too() -> void:
	var built := _built()
	var east := -INF
	var ring: PackedVector2Array = built.areas_game[&"southview"][0]
	for p in ring:
		east = maxf(east, p.x)
	for p in ring:    # its east side, straightened, so that metres from it are plain
		if p.x > east - 20.0:
			ring[ring.find(p)] = Vector2(east, p.y)
	built.areas_game[&"southview"][0] = ring
	var middle := Rect2(ring[0], Vector2.ZERO)
	for p in ring:
		middle = middle.expand(p)
	_put("hall", [39.965, -79.96])
	var with_hall := _built()
	with_hall.areas_game[&"southview"] = built.areas_game[&"southview"]
	for case: Array in [[58.0, "pass"], [62.0, "fail"]]:
		with_hall.landmarks_game[&"corner_hall"] = Vector2(east + 5.0 + case[0], middle.get_center().y)
		assert_eq(_result(with_hall, &"landmarks_each", 4)["state"], case[1], "its near side %s m away" % case[0])

func test_a_full_neighborhood_needs_a_landmark_of_its_own() -> void:
	_put("hall", [39.965, -79.98])
	# Downtown's tower now stands just past its edge: near enough for any other area, but not Downtown's own.
	var built := _built()
	var ring: PackedVector2Array = built.areas_game[&"downtown"][0]
	var west := ring[0]
	for p in ring:
		west = p if p.x < west.x else west
	built.landmarks_game[&"bank_tower"] = west - Vector2(30.0, 0.0)
	_assert_fails(_result(built, &"landmarks_each", 4), [["downtown", "Downtown is a full neighborhood and has no landmark or ground of its own"]])
	built.data.areas[0]["level"] = &"recognizable"
	_assert_passes(_result(built, &"landmarks_each", 4))

# --- local_streets ---

## Ground that climbs to the east by `pct` metres in a hundred.
class Hillside extends MapHeights:
	var pct := 0.0

	func height_at(game: Vector2) -> float:
		return game.x * pct / 100.0

## Where the one area of _field() starts. Nothing else of the small map is near it.
const FIELD_AT := Vector2(6000.0, 6000.0)
## Its sides: 20 rows of 20 places that are looked at.
const FIELD_M := 400.0

## The small map with one area alone, a level square of FIELD_M a side, and a layer without a street.
func _field(level: StringName = &"recognizable") -> BuiltMap:
	var built := _built()
	var area := built.data.areas[1]
	assert_eq(area["id"], &"the_hill")
	area["level"] = level
	built.data.areas = [area]
	built.areas_game[&"the_hill"] = [_ring(Rect2(FIELD_AT, Vector2(FIELD_M, FIELD_M)))] as Array[PackedVector2Array]
	built.streets = MapStreets.new()
	return built

## A street from west to east all across the square and past it, `south_m` south of its north side.
func _put_street(built: BuiltMap, south_m: float, kind: StringName = &"local", area: StringName = &"the_hill") -> void:
	var street := MapStreets.Street.new()
	street.id = StringName("st:%s:%d" % [area, built.streets.streets.size() + 1])
	street.kind = kind
	street.area = area
	street.line = PackedVector2Array([FIELD_AT + Vector2(-100.0, south_m), FIELD_AT + Vector2(FIELD_M + 100.0, south_m)])
	built.streets.streets.append(street)

## The same as a road drawn by hand. `spans` holds [metres to its one end, metres to its other end].
func _put_road(built: BuiltMap, south_m: float, kind: StringName, spans: Array = []) -> void:
	var road := MapRoads.Road.new()
	road.index = built.roads.roads.size()
	road.id = &"put_road"
	road.kind = kind
	road.line = PackedVector2Array([FIELD_AT + Vector2(-100.0, south_m), FIELD_AT + Vector2(FIELD_M + 100.0, south_m)])
	road.along = PackedFloat64Array([0.0, FIELD_M + 200.0])
	for span: Array in spans:
		road.spans.append(PackedFloat64Array(span))
	built.roads.roads.append(road)

func _fill(built: BuiltMap) -> Dictionary:
	return MapStreets.Filling.new(built).fill_of(built.data.areas[0])

func test_the_fill_is_the_share_of_the_ground_within_60_m_of_a_street() -> void:
	var built := _field()
	assert_eq(_fill(built), {"share": 0.0, "places": 400})
	_put_street(built, 200.0)
	assert_almost_eq(_fill(built)["share"], 0.3, 0.0001, "6 of the 20 rows")
	_put_street(built, 215.0)
	assert_almost_eq(_fill(built)["share"], 0.35, 0.0001, "a place near two streets counts once")
	_put_street(built, -45.0, &"local", &"highland_park")
	assert_almost_eq(_fill(built)["share"], 0.4, 0.0001, "a street of the neighborhood next to it counts too")

func test_steps_and_paths_do_not_fill_an_area() -> void:
	var built := _field()
	_put_street(built, 100.0, &"steps")
	_put_street(built, 300.0, &"path")
	assert_eq(_fill(built)["share"], 0.0)

func test_only_a_road_that_a_car_can_turn_off_fills_an_area() -> void:
	for kind: StringName in [&"boulevard", &"main", &"local", &"steep", &"parkway", &"ramp", &"trail"]:
		var built := _field()
		_put_road(built, 200.0, kind)
		assert_almost_eq(_fill(built)["share"], 0.0 if kind in [&"parkway", &"ramp", &"trail"] else 0.3, 0.0001, kind)

func test_a_road_on_a_bridge_or_in_a_tunnel_does_not_fill_an_area() -> void:
	var built := _field()
	_put_road(built, 200.0, &"main", [[0.0, 600.0]])
	assert_eq(_fill(built)["share"], 0.0)
	built = _field()
	_put_road(built, 200.0, &"main", [[300.0, 600.0], [0.0, 100.0]])
	# On the ground from the west side to the middle, and 60 m round its end.
	var near := 0
	for row in 20:
		for col in 20:
			var from_road := absf(row * 20.0 + 10.0 - 200.0)
			var past := maxf(col * 20.0 + 10.0 - 200.0, 0.0)
			near += int(Vector2(from_road, past).length() <= 60.0)
	assert_almost_eq(_fill(built)["share"], near / 400.0, 0.0001)

func test_water_grounds_and_footprints_are_no_ground_to_fill_and_an_island_is() -> void:
	var built := _field()
	built.banks_game = [_ring(Rect2(FIELD_AT, Vector2(FIELD_M, 100.0)))]
	assert_eq(_fill(built)["places"], 300)
	built.islands_game = [_ring(Rect2(FIELD_AT, Vector2(100.0, 40.0)))]
	assert_eq(_fill(built)["places"], 310)
	built.grounds_game[&"hill_cemetery"] = _ring(Rect2(FIELD_AT + Vector2(0.0, 300.0), Vector2(FIELD_M, 100.0)))
	assert_eq(_fill(built)["places"], 210)
	built.landmarks_game[&"bank_tower"] = FIELD_AT + Vector2(200.0, 200.0)
	assert_eq(_fill(built)["places"], 206, "40 by 30 m, with 2 rows of 2 places in it")

func test_ground_steeper_than_25_in_a_hundred_is_not_to_be_filled() -> void:
	var built := _field()
	var hillside := Hillside.new()
	built.heights = hillside
	hillside.pct = 24.9
	assert_eq(_fill(built)["places"], 400)
	hillside.pct = 25.1
	assert_eq(_fill(built), {"share": 1.0, "places": 0}, "with nothing to fill it is full")

func test_a_suburb_is_to_be_filled_only_within_250_m_of_its_roads() -> void:
	var built := _field(&"suburb")
	_put_street(built, 0.0)
	assert_eq(_fill(built), {"share": 1.0, "places": 0}, "a side street is no road of a suburb")
	_put_road(built, 0.0, &"parkway")
	assert_eq(_fill(built)["places"], 0, "nor is a parkway")
	_put_road(built, -5.0, &"main")
	assert_eq(_fill(built)["places"], 240, "12 rows")
	assert_almost_eq(_fill(built)["share"], 0.25, 0.0001)

func test_an_area_without_streets_fails_and_is_named_with_its_figure() -> void:
	var built := _field()
	_put_street(built, 200.0)
	_assert_fails(_result(built, &"local_streets", 3), [["the_hill", "The Hill has 0.30 of its usable ground within 60 m of a road or a side street, and must have 0.75"]])

func test_a_full_neighborhood_needs_nine_tenths_and_any_other_three_quarters() -> void:
	for level: StringName in [&"recognizable", &"full"]:
		var built := _field(level)
		for south_m: float in [60.0, 180.0, 410.0]:    # 6, 6 and 3 rows
			_put_street(built, south_m)
		if level == &"recognizable":
			_assert_passes(_result(built, &"local_streets", 3))
			built.streets.streets.pop_back()
			_put_street(built, 430.0)    # 2 rows
			_assert_fails(_result(built, &"local_streets", 3), [["the_hill", "has 0.70 of", "must have 0.75"]])
		else:
			_assert_fails(_result(built, &"local_streets", 3), [["the_hill", "has 0.75 of", "must have 0.90"]])
			_put_street(built, 300.0)
			_assert_passes(_result(built, &"local_streets", 3))

func test_a_figure_just_under_the_line_does_not_read_as_if_it_were_on_it() -> void:
	assert_eq(MapFindings.rounded(0.7496, MapFindings.GROUND, MapFindings.Worse.LOWER), 0.74)
	assert_eq(MapFindings.rounded(0.683, MapFindings.GROUND, MapFindings.Worse.LOWER), 0.68)
	assert_eq(MapFindings.rounded(325.96, "m", MapFindings.Worse.LOWER), 325.9)
	assert_eq(MapFindings.rounded(231.52, "s", MapFindings.Worse.HIGHER), 231.6)

func test_a_figure_that_needs_no_rounding_stays_as_it_is() -> void:
	for hundredths in range(0, 101):
		for worse: MapFindings.Worse in [MapFindings.Worse.LOWER, MapFindings.Worse.HIGHER]:
			assert_eq(MapFindings.rounded(hundredths / 100.0, MapFindings.GROUND, worse), hundredths / 100.0)
	for tenths in range(0, 3000):
		for worse: MapFindings.Worse in [MapFindings.Worse.LOWER, MapFindings.Worse.HIGHER]:
			if MapFindings.rounded(tenths / 10.0, "m", worse) != tenths / 10.0:
				fail_test("%.1f m becomes %.1f m" % [tenths / 10.0, MapFindings.rounded(tenths / 10.0, "m", worse)])

func test_an_exception_for_a_thin_area_holds_down_to_its_limit() -> void:
	var built := _field()
	_put_street(built, 200.0)
	_put_street(built, 215.0)    # 0.35 together
	for case: Array in [[0.34, true], [0.35, true], [0.36, false]]:
		built.data.exceptions = [{"check": &"local_streets", "entry": "the_hill", "reason": "made up", "limit": case[0]}]
		var result := _result(built, &"local_streets", 3)
		assert_eq(result["state"], "excepted" if case[1] else "fail", str(case))
		assert_string_contains(result["entries"][0], "Listed as an exception: made up" if case[1] else \
			"The exception listed for it holds to 0.36 of its usable ground, and this is 0.35 of its usable ground")
		_assert_passes(_result(built, &"well_formed", 3))
	built.data.exceptions[0].erase("limit")
	assert_string_ends_with(_result(built, &"local_streets", 3)["entries"][0],
		"has no limit: write \"limit\": 0.35, as a share of its usable ground, to accept this and nothing worse")

func test_a_map_built_without_its_side_streets_fails_in_plain_words_and_blames_no_exception() -> void:
	_except("local_streets", "the_hill", "made up", 0.5)
	var built := _built()
	var results := MapChecks.run(built, 3)
	assert_eq(results[-5]["id"], &"local_streets")
	_assert_fails(results[-5], [["side streets", "the map was built without its side streets"]])
	_assert_passes(results[0])
	# The check of the layer itself says the same from round 4, or what is wrong with the layer's file.
	assert_eq(MapChecks.run(built, 4)[-1]["id"], &"side_streets")
	_assert_fails(MapChecks.run(built, 4)[-1], [["side streets", "the map was built without its side streets"]])
	built.streets_fault = MapStreetFile.OUT_OF_DATE
	_assert_fails(MapChecks.run(built, 4)[-1], [["side streets", "the side streets are out of date: run tools/map.sh lay"]])

func test_an_exception_for_thin_streets_is_not_blamed_before_round_3() -> void:
	_except("local_streets", "the_hill", "made up", 0.5)
	var built := _built()
	for round_number: int in [1, 2]:
		_assert_passes(_result(built, &"well_formed", round_number))
		assert_eq(_result(built, &"local_streets", round_number)["state"], "later")

func test_an_exception_for_an_area_that_is_filled_is_blamed_from_round_3() -> void:
	_except("local_streets", "the_hill", "made up", 0.5)
	var built := _field()
	for south_m: float in [60.0, 180.0, 300.0]:
		_put_street(built, south_m)
	_assert_passes(_result(built, &"local_streets", 3))
	_assert_fails(_result(built, &"well_formed", 3), [["exception local_streets / the_hill", "matches nothing"]])
	var said := MapPageChecks.in_words(MapChecks.run(built, 3), built.data)
	assert_string_contains(said["wrong"][0]["entries"][0]["text"], " for The Hill: ", "the page gives the area's name and not its id")

func test_the_map_needs_its_side_streets_from_round_3() -> void:
	assert_eq([1, 2, 3, 4].map(MapChecks.needs_streets), [false, false, true, true])

func test_the_report_gives_the_streets_the_metres_and_the_fill_of_an_area() -> void:
	var built := _field()
	assert_eq(MapCli.area_line(built.data.areas[0], built.streets, _fill(built)), "The Hill: 0 streets, 0 m, fill 0.00 <- UNDER 0.75")
	_put_street(built, 60.0)
	_put_street(built, 180.0)
	_put_street(built, 0.0, &"local", &"highland_park")
	_put_street(built, 0.0, &"steps")
	assert_eq(MapCli.area_line(built.data.areas[0], built.streets, _fill(built)), "The Hill: 2 streets, 1200 m, fill 0.60 <- UNDER 0.75")
	_put_street(built, 300.0)
	assert_eq(MapCli.area_line(built.data.areas[0], built.streets, _fill(built)), "The Hill: 3 streets, 1800 m, fill 0.90")
	assert_eq(MapCli.area_line(built.data.areas[0], built.streets, {"share": 1.0, "places": 0}),
		"The Hill: 3 streets, 1800 m, fill 1.00, as it has no usable ground")

func test_the_report_counts_the_landmarks_by_kind_and_names_the_stand_ins_and_the_grounds() -> void:
	for at: Array in [["school", "School", [39.965, -79.98]], ["fire_hall", "Fire hall", [39.95, -79.94]]]:
		_put("dog_park", at[2])
		_files["landmarks"].back().merge({"id": at[0], "name": at[1], "source": "hand: stands in for a landmark of its neighborhood. Made up for the test"}, true)
	var built := _built()
	built.grounds_game = {&"highland_park": _field_of(1000.0, 500.0), &"hilltop_reservoir": _field_of(100.0, 34.0), &"zoo": _field_of(200.0, 100.0), &"hill_cemetery": _field_of(200.0, 150.0)}
	assert_eq(MapCli.landmark_lines(built), PackedStringArray(["", "Landmarks: 4", "  by kind: dog park 2, building 1, monument 1",
		"  2 are plain stand-ins, each for a landmark of the area it stands in:", "    Southview: School", "    in no area: Fire hall",
		"", "Grounds with a name: 4", "  Highland Park: park, 50.0 ha", "  Hilltop Reservoir: basin, 0.3 ha", "  Kennywouldn't: zoo, 2.0 ha", "  Hill Cemetery: cemetery, 3.0 ha"]))
	_files["landmarks"].clear()
	_files["grounds"].clear()
	assert_eq(MapCli.landmark_lines(_built()), PackedStringArray(["", "Landmarks: 0", "", "Grounds with a name: 0"]))

## The outline of a field of so many metres of the game.
func _field_of(east: float, south: float) -> PackedVector2Array:
	return PackedVector2Array([Vector2(700.0, -300.0), Vector2(700.0 + east, -300.0), Vector2(700.0 + east, south - 300.0), Vector2(700.0, south - 300.0), Vector2(700.0, -300.0)])

func test_the_report_puts_the_pins_that_are_not_laid_whole_in_three_groups_by_name() -> void:
	var built := _built()
	var layer := MapStreets.new()
	var street := MapStreets.Street.new()
	street.id = &"pin:b"
	street.name = "Beech Street"
	street.area = &"highland_park"
	layer.streets = [street]
	layer.changed = [
		{"id": &"pin:c", "name": "Cedar Street", "area": &"the_hill", "what": "moved 5 m to the east, away from Main Street", "is_part": false},
		{"id": &"pin:b2", "name": "Beech Street", "area": &"the_hill", "what": "laid as one street with pin:b, its part in highland_park", "is_part": false, "street": &"pin:b"},
		{"id": &"pin:b3", "name": "Beech Street", "area": &"highland_park", "what": "laid as one street with pin:b, its part in highland_park", "is_part": false, "street": &"pin:b"},
		{"id": &"pin:a", "name": "Ash Street", "area": &"southview", "what": "90 m of its 200 m laid", "is_part": true},
	]
	layer.left_out = [
		{"id": &"out:the_hill:1", "name": "", "area": &"the_hill", "what": &"block", "why": "too steep"},
		{"id": &"pin:z", "name": "Yew Street", "area": &"downtown", "what": &"pin", "why": "it runs beside Main Street"},
		{"id": &"pin:d", "name": "Dogwood Street", "area": &"downtown", "what": &"pin", "why": "no road can be reached from it"},
	]
	var no_pins: Array[Dictionary] = []
	assert_eq(MapCli.pin_groups(layer, built.data, no_pins), [
		PackedStringArray(["Ash Street, Southview: in part: 90 m of its 200 m laid", "Cedar Street, The Hill: moved 5 m to the east, away from Main Street"]),
		PackedStringArray(["Beech Street, Highland Park: laid as one street with its other part there", "Beech Street, The Hill: laid as one street with its part in Highland Park"]),
		PackedStringArray(["Dogwood Street, Downtown: no road can be reached from it", "Yew Street, Downtown: it runs beside Main Street"]),
	])

func test_the_report_gives_the_city_steps_by_area_and_the_flights_left_out() -> void:
	var built := _field()
	for id: StringName in [&"pin:a", &"steps:the_hill:0", &"steps:the_hill:1"]:
		_put_street(built, 0.0, &"steps")
		built.streets.streets[built.streets.streets.size() - 1].id = id
	built.streets.left_out = [{"id": &"pin:b", "name": "Birch Street", "area": &"the_hill", "what": &"steps", "why": "it would cross a side street"}]
	assert_eq(MapCli.steps_lines(built.streets, built.data), PackedStringArray(["",
		"City steps: 1 flight of the reference table, and 2 made",
		"  The Hill: 1 of the table, 2 made",
		"  1 of the table left out:",
		"    Birch Street, The Hill: it would cross a side street"]))
	# What the map file asks for is told where the area has fewer.
	for asked: int in [3, 4]:
		built.data.areas[0]["streets"] = {"steps": asked}
		assert_eq(MapCli.steps_lines(built.streets, built.data)[2], "  The Hill: 1 of the table, 2 made%s" % (" <- 4 ASKED FOR" if asked == 4 else ""))

func test_the_report_tells_two_flights_of_one_name_in_one_area_apart_by_what_they_lie() -> void:
	var built := _field()
	built.streets.left_out = [
		{"id": &"pin:b", "name": "Birch Street", "area": &"the_hill", "what": &"steps", "why": "it would cross a side street", "by": "west of Main Street"},
		{"id": &"pin:b-2", "name": "Birch Street", "area": &"the_hill", "what": &"steps", "why": "it would cross a side street", "by": "east of Main Street"},
		{"id": &"pin:c", "name": "Cedar Street", "area": &"the_hill", "what": &"steps", "why": "it would cross a side street"}]
	assert_eq(MapCli.steps_lines(built.streets, built.data).slice(2), PackedStringArray([
		"  3 of the table left out:",
		"    Birch Street, The Hill (east of Main Street): it would cross a side street",
		"    Birch Street, The Hill (west of Main Street): it would cross a side street",
		"    Cedar Street, The Hill: it would cross a side street"]))

func test_the_report_gives_the_paths_and_drives_of_each_park_and_what_became_of_the_drives() -> void:
	var built := _field()
	var park := built.data.grounds[0]
	park["paths_m"] = 60.0
	built.data.grounds = [park, {"id": &"meadow", "name": "Meadow"}]
	built.ref._pins.append({"id": &"pin:loop", "of": park["ref"], "name": "Loop Drive", "kind": &"drive"})
	built.ref._lines_real[&"pin:loop"] = PackedVector2Array([Vector2.ZERO, Vector2(1.0, 0.0)])
	var layer := built.streets
	# A drive from west to east, two paths from it, a third that crosses one of those, and a fourth on its own.
	for one: Array in [["pin:loop", &"local", Vector2(0, 0), Vector2(300, 0)], ["path:park:1", &"path", Vector2(50, 0), Vector2(50, 100)],
			["path:park:2", &"path", Vector2(200, 0), Vector2(200, 80)], ["path:park:3", &"path", Vector2(50, 60), Vector2(200, 60)], ["path:park:4", &"path", Vector2(400, 0), Vector2(400, 40)]]:
		var street := MapStreets.Street.new()
		street.id = StringName(one[0])
		street.kind = one[1]
		street.ground = park["id"]
		street.line = PackedVector2Array([one[2], one[3]])
		layer.streets.append(street)
	for one: Array in [[0, 50.0, 1, 0.0], [0, 200.0, 2, 0.0], [1, 60.0, 3, 0.0], [2, 60.0, 3, 150.0]]:
		var join := MapStreets.Join.new()
		join.street = one[0]
		join.street_m = one[1]
		join.with_street = one[2]
		join.with_m = one[3]
		layer.joins.append(join)
	layer.changed = [
		{"id": &"pin:loop", "name": "Loop Drive", "area": &"", "ground": &"some_park", "what": "20 m cut off where it runs beside a side street, 300 m of its 320 m laid", "is_part": true},
		{"id": &"pin:hill", "name": "Hill Drive", "area": &"", "ground": &"some_park", "what": "moved 5 m to the east, away from Main Street", "is_part": false},
		{"id": &"pin:a", "name": "Ash Street", "area": &"the_hill", "what": "90 m of its 200 m laid", "is_part": true}]
	layer.left_out = [{"id": &"pin:lost", "name": "Lost Drive", "area": &"", "ground": &"some_park", "what": &"drive", "why": "it runs beside Loop Drive"},
		{"id": &"pin:b", "name": "Birch Street", "area": &"the_hill", "what": &"steps", "why": "it would cross a side street"}]
	assert_eq(MapCli.park_lines(built), PackedStringArray(["", "Paths and drives of the parks:",
		"  %s: 370 m of paths in 2 pieces, which meet roads, streets and drives in 2 places and end free 4 times; 300 m of drives" % park["name"],
		"    Loop Drive: in part: 20 m cut off where it runs beside a side street, 300 m of its 320 m laid",
		"    Hill Drive: moved 5 m to the east, away from Main Street",
		"    Lost Drive: left out: it runs beside Loop Drive"]))

func test_the_report_tells_two_pins_of_one_name_in_one_neighborhood_apart_by_the_part_they_lie_in() -> void:
	var built := _built()
	var layer := MapStreets.new()
	var street := MapStreets.Street.new()
	street.id = &"pin:u"
	street.name = "Elm Street"
	street.area = &"the_hill"
	layer.streets = [street]
	layer.changed = [
		{"id": &"pin:u", "name": "Elm Street", "area": &"the_hill", "what": "moved 5 m to the east, away from Main Street", "is_part": false},
		{"id": &"pin:l", "name": "Elm Street", "area": &"the_hill", "what": "laid as one street with pin:u, its part in the_hill", "is_part": false, "street": &"pin:u"},
		{"id": &"pin:o", "name": "Oak Street", "area": &"the_hill", "what": "moved 5 m to the east, away from Main Street", "is_part": false},
	]
	layer.left_out = [{"id": &"pin:d", "name": "Elm Street", "area": &"downtown", "what": &"pin", "why": "it runs beside Main Street"}]
	var pins: Array[Dictionary] = [
		{"id": &"pin:u", "name": "Elm Street", "of": &"nb:Upper Hill", "kind": &"street"},
		{"id": &"pin:l", "name": "Elm Street", "of": &"nb:Lower Hill", "kind": &"street"},
		{"id": &"pin:o", "name": "Oak Street", "of": &"nb:Upper Hill", "kind": &"street"},
		{"id": &"pin:s", "name": "Oak Street", "of": &"nb:Lower Hill", "kind": &"steps"},
		{"id": &"pin:d", "name": "Elm Street", "of": &"nb:Downtown", "kind": &"street"},
	]
	assert_eq(MapCli.pin_groups(layer, built.data, pins), [
		PackedStringArray(["Elm Street, The Hill (Upper Hill): moved 5 m to the east, away from Main Street", "Oak Street, The Hill: moved 5 m to the east, away from Main Street"]),
		PackedStringArray(["Elm Street, The Hill (Lower Hill): laid as one street with its other part there"]),
		PackedStringArray(["Elm Street, Downtown: it runs beside Main Street"]),
	])

# --- roads_apart and bends ---

## A road laid in the game as it stands, far from the rest of the small map. `points` are metres east and south of
## FIELD_AT, and `spans` holds [metres to its one end, metres to its other end].
func _lay(built: BuiltMap, id: StringName, kind: StringName, points: Array, spans: Array = []) -> MapRoads.Road:
	var road := MapRoads.Road.new()
	road.index = built.roads.roads.size()
	road.id = id
	road.kind = kind
	road.along = PackedFloat64Array([0.0])
	for i in points.size():
		road.line.append(FIELD_AT + points[i])
		if i > 0:
			road.along.append(road.along[i - 1] + points[i - 1].distance_to(points[i]))
	road.vertex_m = road.along.duplicate()
	for span: Array in spans:
		road.spans.append(PackedFloat64Array(span))
	built.roads.roads.append(road)
	built.roads._index[id] = road.index
	return road

func _join_at(built: BuiltMap, a: MapRoads.Road, b: MapRoads.Road, a_m: float, b_m: float) -> void:
	var junction := MapRoads.Junction.new()
	junction.a = a
	junction.b = b
	junction.a_m = a_m
	junction.b_m = b_m
	built.roads.junctions.append(junction)

## Points along a quarter of a circle, a step apart, that starts eastward at (0, 0) and turns south.
func _quarter(radius: float, step: float = 5.0) -> Array:
	var points := []
	for i in ceili(radius * PI / 2.0 / step) + 1:
		var angle := minf(i * step / radius, PI / 2.0)
		points.append(Vector2(radius * sin(angle), radius * (1.0 - cos(angle))))
	return points

## What `bends` finds on the roads laid for the test. The small map's own parkway has corners: it is older than the rule.
func _bends(built: BuiltMap) -> Dictionary:
	for road in built.roads.roads:
		if road.id == &"north_parkway":
			road.kind = &"boulevard"
	return _result(built, &"bends", 4)

func _apart(built: BuiltMap) -> Dictionary:
	return _result(built, &"roads_apart", 4)

func test_two_roads_side_by_side_for_more_than_60_m_are_named_with_how_long_and_how_near() -> void:
	var built := _built()
	_lay(built, &"low_rd", &"main", [Vector2(0, 0), Vector2(400, 0)])
	_lay(built, &"high_rd", &"parkway", [Vector2(100, 8), Vector2(300, 8), Vector2(300, 200)])
	var result := _apart(built)
	_assert_fails(result, [["low_rd x high_rd", "low_rd and high_rd run within 12 m of each other for 21", " m at (6200, 6000)", "come as near as 8.0 m",
		"allowed for 60 m at most"]])
	assert_almost_eq(result["figures"][0]["figure"], 217.0, 3.0, "200 m side by side, and 9 m more at each end where they are still within 12 m")
	assert_eq(result["figures"][0]["unit"], "m")
	assert_true(result["figures"][0]["is_high"])

func test_roads_13_m_apart_or_side_by_side_for_60_m_are_far_enough() -> void:
	for case: Array in [[13.0, 400.0, "pass"], [8.0, 136.0, "pass"], [8.0, 146.0, "fail"]]:
		var built := _built()
		_lay(built, &"low_rd", &"main", [Vector2(0, 0), Vector2(400, 0)])
		# It comes straight down to its line and leaves it straight, so that it is near only where it runs along.
		_lay(built, &"high_rd", &"main", [Vector2(100, 200), Vector2(100, case[0]), Vector2(case[1], case[0]), Vector2(case[1], 200)])
		assert_eq(_apart(built)["state"], case[2], str(case))

func test_only_roads_for_cars_are_held_apart() -> void:
	var built := _built()
	_lay(built, &"low_rd", &"main", [Vector2(0, 0), Vector2(400, 0)])
	_lay(built, &"bank_trail", &"trail", [Vector2(0, 8), Vector2(400, 8)])
	_assert_passes(_apart(built))

func test_a_road_on_a_bridge_or_in_a_tunnel_is_not_beside_the_one_under_it() -> void:
	for case: Array in [[[], "fail"], [[[50.0, 350.0]], "pass"], [[[50.0, 200.0]], "fail"], [[[50.0, 345.0]], "pass"]]:
		var built := _built()
		_lay(built, &"low_rd", &"main", [Vector2(0, 0), Vector2(400, 0)])
		_lay(built, &"high_rd", &"main", [Vector2(0, 8), Vector2(400, 8)], case[0])
		assert_eq(_apart(built)["state"], case[1], str(case))
	var under := _built()
	_lay(under, &"low_rd", &"main", [Vector2(0, 0), Vector2(400, 0)], [[20.0, 380.0]])
	_lay(under, &"high_rd", &"main", [Vector2(0, 8), Vector2(400, 8)])
	_assert_passes(_apart(under))

func test_where_two_roads_meet_the_15_m_on_either_side_do_not_count() -> void:
	# The second leaves the first at (200, 0) so gently that it is within 12 m of it for so many metres.
	for case: Array in [[false, 70.0, "fail"], [true, 70.0, "pass"], [true, 100.0, "fail"]]:
		var built := _built()
		var low := _lay(built, &"low_rd", &"main", [Vector2(0, 0), Vector2(200, 0)])
		var side := _lay(built, &"side_rd", &"main", [Vector2(200, 0), Vector2(200.0 - sqrt(case[1] * case[1] - 144.0), 12.0), Vector2(0, 150)])
		if case[0]:
			_join_at(built, low, side, 200.0, 0.0)
		var result := _apart(built)
		assert_eq(result["state"], case[2], str(case))
		if case == [true, 100.0, "fail"]:
			assert_almost_eq(result["figures"][0]["figure"], 100.0 - 15.0, 4.0, "the 15 m by the junction are left out")
		elif case[2] == "fail":
			assert_almost_eq(result["figures"][0]["figure"], 70.0, 4.0, "all of it counts where they do not join")

## One road ends on the line of another and runs along it for 200 m. However often the two are joined along that
## stretch, it is one meeting: only the 15 m at its two outer ends are left out, and what lies between counts.
func test_joins_along_one_shared_stretch_are_one_meeting_and_what_lies_between_them_counts() -> void:
	for joins: Array in [[100.0, 300.0], [100.0, 200.0, 300.0], [100.0, 150.0, 200.0, 250.0, 300.0]]:
		var built := _built()
		var low := _lay(built, &"low_rd", &"main", [Vector2(0, 0), Vector2(400, 0)])
		var on_it := _lay(built, &"on_it_rd", &"parkway", [Vector2(100, -150), Vector2(100, 0), Vector2(300, 0)])
		for at: float in joins:
			_join_at(built, low, on_it, at, 150.0 + at - 100.0)
		var result := _apart(built)
		assert_eq(result["state"], "fail", "joined %d times" % joins.size())
		if result["state"] == "fail":
			assert_almost_eq(result["figures"][0]["figure"], 197.0, 4.0, "metres between the first join and the last, in steps of 2 m, joined %d times" % joins.size())
	# Two roads that only cross twice, far apart, meet twice: each crossing has its own 15 m on either side.
	var built := _built()
	var low := _lay(built, &"low_rd", &"main", [Vector2(0, 0), Vector2(400, 0)])
	var across := _lay(built, &"across_rd", &"main", [Vector2(100, -100), Vector2(100, 100), Vector2(300, 100), Vector2(300, -100)])
	_join_at(built, low, across, 100.0, 100.0)
	_join_at(built, low, across, 300.0, 500.0)
	assert_eq(_apart(built)["state"], "pass", "two crossings 200 m apart")

func test_an_exception_for_roads_side_by_side_holds_to_its_metres() -> void:
	for case: Array in [[220.0, "excepted"], [150.0, "fail"]]:
		var built := _built()
		_lay(built, &"low_rd", &"main", [Vector2(0, 0), Vector2(400, 0)])
		_lay(built, &"high_rd", &"main", [Vector2(100, 8), Vector2(300, 8), Vector2(300, 200)])
		built.data.exceptions = [{"check": &"roads_apart", "entry": "low_rd x high_rd", "reason": "made up for the test", "limit": case[0]}]
		var result := _apart(built)
		assert_eq(result["state"], case[1], str(case))
		assert_eq(result["entries"][0].contains("Listed as an exception: made up for the test"), case[1] == "excepted")

func test_a_parkway_that_bends_tighter_than_80_m_is_named_with_the_speed_it_can_be_taken_at() -> void:
	var built := _built()
	_lay(built, &"fast_rd", &"parkway", [Vector2(-300, 0)] + _quarter(60.0) + [Vector2(60, 400)])
	var result := _bends(built)
	assert_eq(result["state"], "fail", str(result))
	assert_eq(result["entries"].size(), 1, str(result["entries"]))
	assert_string_starts_with(result["entries"][0], "fast_rd, %s: fast_rd bends with a radius of " % MapFindings.new(built).key_at(FIELD_AT))
	assert_string_contains(result["entries"][0], "where a parkway's bends must have 80 m: a car holds this one at 5")
	assert_string_contains(result["entries"][0], " mph, and a parkway is driven at 60")
	assert_almost_eq(result["figures"][0]["figure"], 60.0, 3.0)
	assert_false(result["figures"][0]["is_high"], "a tighter bend is a worse one")

func test_a_parkway_that_bends_at_90_m_and_a_street_that_bends_at_30_m_are_no_fault() -> void:
	var built := _built()
	_lay(built, &"fast_rd", &"parkway", [Vector2(-300, 0)] + _quarter(90.0) + [Vector2(90, 400)])
	_lay(built, &"slow_rd", &"main", ([Vector2(-300, 0)] + _quarter(30.0) + [Vector2(30, 400)]).map(func(p: Vector2) -> Vector2: return p + Vector2(0, 1000)))
	_lay(built, &"on_ramp", &"ramp", ([Vector2(-300, 0)] + _quarter(30.0) + [Vector2(30, 400)]).map(func(p: Vector2) -> Vector2: return p + Vector2(0, 2000)))
	_assert_passes(_bends(built))

func test_the_speed_a_bend_is_held_at_is_that_of_the_stage_1_car() -> void:
	var tunables: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/tunables.json"))
	var grip := NAN
	for group: String in tunables:
		if tunables[group] is Dictionary and tunables[group].has("tire_grip") and is_nan(grip):
			grip = tunables[group]["tire_grip"]["value"]
	assert_eq(MapRoadChecks.TIRE_GRIP, grip, "the grip of the first car in tunables.json")
	# 26.8 m/s is held on 73 m, and the limit leaves a tenth to spare.
	assert_almost_eq(MapRoadChecks.holds_mph(26.8 * 26.8 / 9.81), 26.8 * MapRoadChecks.MPH, 0.01)
	assert_almost_eq(MapRoadChecks.holds_mph(80.0), 62.6, 0.1)
	assert_gt(MapRoadChecks.BEND_LEAST_M, 1.09 * 26.8 * 26.8 / 9.81)
