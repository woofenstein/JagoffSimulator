extends GutTest
## The map file's loader. Each error test spoils one thing in the small map and expects that one error.

const SMALL := "res://test/fixtures/map_small"

var _ref: MapReference
var _files: Dictionary

func before_all() -> void:
	_ref = MapReference.load_from(SMALL + "/reference")

func before_each() -> void:
	_files = {}
	for file: String in MapData.FILES + MapData.OPTIONAL_FILES:
		_files[file] = JSON.parse_string(FileAccess.get_file_as_string("%s/%s.json" % [SMALL, file]))

func _entry(list: Array, id: String) -> Dictionary:
	for e: Dictionary in list:
		if e["id"] == id:
			return e
	fail_test("no entry " + id)
	return {}

func _road(id: String) -> Dictionary:
	return _entry(_files["roads"], id)

func _anchor(id: String) -> Dictionary:
	return _entry(_files["map"]["anchors"], id)

func _area(id: String) -> Dictionary:
	return _entry(_files["areas"], id)

func _ground(id: String) -> Dictionary:
	return _entry(_files["grounds"], id)

func _landmark(id: String) -> Dictionary:
	return _entry(_files["landmarks"], id)

## The spoiled map gives exactly one error, and it holds every one of `parts`.
func _assert_one_error(parts: Array[String]) -> void:
	var errors := MapData.from_tables(_files, _ref).errors
	assert_eq(errors.size(), 1, str(errors))
	for part in parts:
		assert_string_contains(" ".join(errors), part)

func test_the_small_map_loads_with_no_errors() -> void:
	var data := MapData.load_from(SMALL, _ref)
	assert_eq(data.errors, PackedStringArray())
	assert_eq(data.origin_lat, 40.0)
	assert_eq(data.origin_lon, -80.0)
	assert_eq(data.river_level_real, 200.0)
	assert_eq(data.condense["sectors"].size(), 3)
	assert_eq(data.anchors.size(), 9)
	assert_eq(data.areas.size(), 4)
	assert_eq(data.roads.size(), 6)
	assert_eq(data.rivers.size(), 2)
	assert_eq(data.height_edits.size(), 1)
	assert_eq(data.targets.size(), 1)
	assert_eq(data.links.size(), 2)
	assert_eq(data.exceptions.size(), 0)
	assert_eq(data.required_places.size(), 4)
	assert_eq(data.grounds.size(), 4)
	assert_eq(data.landmarks.size(), 2)

func test_what_is_loaded_is_typed_and_has_its_defaults() -> void:
	var data := MapData.load_from(SMALL, _ref)
	var bridge: Dictionary = data.roads[3]
	assert_eq(bridge["id"], &"bridge_st")
	assert_eq(bridge["kind"], &"boulevard")
	assert_typeof(bridge["lanes_each_way"], TYPE_INT)
	assert_eq(bridge["points_real"].size(), 4)
	assert_typeof(bridge["points_real"], TYPE_PACKED_VECTOR2_ARRAY)
	assert_eq(bridge["joins"], [{"with": &"north_parkway", "interchange": true}] as Array[Dictionary])
	assert_eq(bridge["passes"], [{"with": &"main_st", "how": &"under"}] as Array[Dictionary])
	assert_eq(bridge["spans"], [{"kind": &"bridge", "from": 1, "to": 2, "link": &"south_bridge"}] as Array[Dictionary])
	assert_typeof(bridge["spans"][0]["from"], TYPE_INT)
	assert_eq(bridge["y_overrides"], {})
	assert_eq(data.roads[5]["y_overrides"], {0: 5.0})
	assert_eq(data.roads[1]["joins"][0]["interchange"], false)
	assert_eq(data.anchors[&"the_point"]["routable"], false)
	assert_eq(data.anchors[&"the_point"]["move"], {})
	assert_eq(data.anchors[&"the_overlook"]["move"]["dx"], 40.0)
	assert_eq(data.areas[1]["members"], [&"nb:Lower Hill", &"nb:Upper Hill"] as Array[StringName])
	assert_eq(data.areas[1]["outline_real"].size(), 0)
	assert_eq(data.areas[3]["members"].size(), 0)
	assert_eq(data.areas[3]["outline_real"].size(), 5)

func test_the_real_position_of_an_anchor_matches_the_projection() -> void:
	var data := MapData.load_from(SMALL, _ref)
	assert_almost_eq(data.real_of(&"south_bridge"), MapGeo.to_real(39.99, -79.98, 40.0, -80.0), Vector2(0.001, 0.001))
	assert_eq(data.anchors[&"south_bridge"]["real"], data.real_of(&"south_bridge"))
	assert_eq(data.anchors[&"south_bridge"]["lat"], 39.99)
	assert_eq(data.anchors[&"south_bridge"]["lon"], -79.98)

func test_loading_projects_the_reference_about_the_map_s_origin() -> void:
	var ref := MapReference.load_from(SMALL + "/reference")
	_files["map"]["origin"]["lon"] = -80.01
	var data := MapData.from_tables(_files, ref)
	assert_almost_eq(ref.real(&"nb:Downtown"), data.real_of(&"downtown_centre"), Vector2(0.001, 0.001))
	assert_almost_eq(ref.real(&"nb:Downtown").x, 1703.6, 0.1)

func test_a_misspelled_field_is_reported_with_its_entry() -> void:
	_road("main_st")["kindd"] = _road("main_st")["kind"]
	_road("main_st").erase("kind")
	_assert_one_error(["roads.json", "main_st", "kindd"])

func test_a_missing_field_is_reported_with_its_entry() -> void:
	_road("main_st").erase("lanes_each_way")
	_assert_one_error(["roads.json", "main_st", "lanes_each_way"])

func test_a_misspelled_top_level_field_is_reported() -> void:
	_files["map"]["target"] = []
	_assert_one_error(["map.json", "\"target\""])

func test_an_unknown_road_kind_is_reported() -> void:
	_road("main_st")["kind"] = "alley"
	_assert_one_error(["roads.json", "main_st", "alley"])

func test_an_unknown_kind_of_anchor_or_link_is_reported() -> void:
	_anchor("the_hill_centre")["kind"] = "center"
	_assert_one_error(["map.json: anchor the_hill_centre: kind", "center is not one of", "centre"])
	_anchor("the_hill_centre")["kind"] = "centre"
	_files["map"]["links"][0]["kind"] = "brige"
	_assert_one_error(["map.json: link south_bridge: kind", "brige is not one of", "bridge"])

func test_an_unknown_area_level_is_reported() -> void:
	_area("downtown")["level"] = "half"
	_assert_one_error(["areas.json", "downtown", "half"])

func test_an_anchor_whose_ref_is_not_in_the_reference_is_reported() -> void:
	_anchor("the_hill_centre")["ref"] = "nb:Nowhere"
	_assert_one_error(["map.json", "the_hill_centre", "nb:Nowhere"])

func test_an_anchor_with_ref_hand_needs_a_reason_in_source() -> void:
	for source: String in ["", "hand", "hand: "]:
		_anchor("the_overlook")["source"] = source
		_assert_one_error(["map.json", "the_overlook", "source"])

func test_a_road_drawn_by_hand_needs_a_reason_in_source() -> void:
	for source: String in ["hand", "hand:", "hand: ", "hand drawn"]:
		_road("main_st")["source"] = source
		_assert_one_error(["roads.json", "main_st", "source"])
	_road("main_st")["source"] = "hand: the owner drew it"
	assert_eq(MapData.from_tables(_files, _ref).errors, PackedStringArray())

func test_a_road_s_source_may_be_a_lane_of_the_reference() -> void:
	var ref := MapReference.from_tables({"lanes": {"items": [{"id": "lane:far", "line": [[40.0, -80.0], [40.01, -80.0]]}]}})
	var road := {"id": "far_lane", "name": "Lanes", "kind": "local", "source": "lane:far", "lanes_each_way": 1,
		"points_real": [[40.0, -80.0], [40.01, -80.0]]}
	_files["roads"] = [road]
	assert_false(_names_a_source_fault(ref))
	road["source"] = "lane:near"
	assert_true(_names_a_source_fault(ref))

func _names_a_source_fault(ref: MapReference) -> bool:
	return "\n".join(MapData.from_tables(_files, ref).errors).contains("road far_lane: source must begin with")

func test_a_road_whose_source_names_no_reference_row_is_reported() -> void:
	# The third begins with the letters of a real id, road:main-st, and is another word.
	for source: String in ["road:typo", "from memory", "road:main-street", "see road:main-st"]:
		_road("main_st")["source"] = source
		_assert_one_error(["roads.json", "main_st", "source", source])
	for source: String in ["road:main-st, straightened at the Point", "nb:Lower Hill outline"]:
		_road("main_st")["source"] = source
		assert_eq(MapData.from_tables(_files, _ref).errors, PackedStringArray())

func test_a_span_index_past_the_end_of_its_road_is_reported() -> void:
	_road("bridge_st")["spans"][0]["to"] = 4
	_assert_one_error(["roads.json", "bridge_st", "span", "4"])

func test_a_span_that_runs_backwards_is_reported() -> void:
	_road("bridge_st")["spans"][0]["to"] = 1
	_assert_one_error(["roads.json", "bridge_st", "span"])

func test_a_span_with_an_unknown_link_is_reported() -> void:
	_road("bridge_st")["spans"][0]["link"] = "no_bridge"
	_assert_one_error(["roads.json", "bridge_st", "no_bridge"])

func test_a_height_override_past_the_end_of_its_road_is_reported() -> void:
	_road("southview_rd")["y_overrides"] = {"3": 5.0}
	_assert_one_error(["roads.json", "southview_rd", "y_overrides", "3"])

func test_a_move_without_a_reason_is_reported() -> void:
	_anchor("the_overlook")["move"].erase("reason")
	_assert_one_error(["map.json", "the_overlook", "reason"])

func test_a_move_longer_than_300_m_is_reported() -> void:
	_anchor("the_overlook")["move"].merge({"dx": 180.0, "dz": 240.0}, true)
	assert_eq(MapData.from_tables(_files, _ref).errors, PackedStringArray(), "300 m is allowed")
	_anchor("the_overlook")["move"]["dz"] = 241.0
	_assert_one_error(["map.json", "the_overlook", "300"])

func test_a_join_with_an_unknown_road_is_reported() -> void:
	_road("highland_ave")["joins"][0]["with"] = "no_road"
	_assert_one_error(["roads.json", "highland_ave", "no_road"])

func test_a_join_with_itself_is_reported() -> void:
	_road("highland_ave")["joins"][0]["with"] = "highland_ave"
	_assert_one_error(["roads.json", "highland_ave", "itself"])

func test_a_join_declared_on_both_roads_is_reported() -> void:
	_road("main_st")["joins"] = [{"with": "highland_ave"}]
	_assert_one_error(["roads.json", "main_st", "highland_ave", "join"])

func test_a_pass_declared_on_both_roads_is_reported() -> void:
	_road("main_st")["passes"] = [{"with": "bridge_st", "how": "over"}]
	_assert_one_error(["roads.json", "main_st", "bridge_st", "pass"])

func test_a_spoiled_road_does_not_spoil_the_roads_that_join_it() -> void:
	_road("main_st")["lanes_each_way"] = 0
	_assert_one_error(["roads.json", "main_st", "lanes_each_way"])

func test_a_sector_factor_of_zero_is_reported() -> void:
	_files["map"]["condense"]["sectors"][1]["outer_factor"] = 0.0
	_assert_one_error(["map.json", "sector 2", "outer_factor"])

func test_a_map_with_no_sector_is_reported() -> void:
	_files["map"]["condense"]["sectors"] = []
	_assert_one_error(["map.json", "sector"])

func test_two_sectors_on_one_bearing_are_reported() -> void:
	_files["map"]["condense"]["sectors"][1]["bearing_deg"] = 90.0
	_assert_one_error(["map.json", "sector 2", "90"])

func test_a_target_to_an_unknown_place_is_reported() -> void:
	_files["map"]["targets"][0]["to"] = "nowhere"
	_assert_one_error(["map.json", "target 1", "nowhere"])

func test_a_target_that_asks_for_no_time_is_reported() -> void:
	_files["map"]["targets"][0].erase("about_s")
	_files["map"]["targets"][0].erase("max_s")
	_assert_one_error(["map.json", "target 1", "about_s"])

func test_a_target_whose_least_time_is_above_its_greatest_is_reported() -> void:
	var target: Dictionary = _files["map"]["targets"][0]
	target.erase("about_s")
	target.merge({"min_s": 240.0, "max_s": 240.0}, true)
	assert_eq(MapData.from_tables(_files, _ref).errors, PackedStringArray())
	target["min_s"] = 300.0
	_assert_one_error(["map.json: target 1", "min_s", "300", "max_s", "240"])

func test_a_target_given_twice_is_reported() -> void:
	var targets: Array = _files["map"]["targets"]
	var first: Dictionary = targets[0]
	targets.append({"from": first["to"], "to": first["from"], "kinds": ["main"], "max_s": 10.0})
	targets.append({"from": first["from"], "to": first["to"], "max_s": 10.0})
	targets.append({"from": first["from"], "to": first["to"], "kinds": ["main", "local"], "max_s": 10.0})
	assert_eq(MapData.from_tables(_files, _ref).errors, PackedStringArray(), "the other way, and other kinds")
	targets.append({"from": first["from"], "to": first["to"], "kinds": ["main"], "max_s": 10.0})
	_assert_one_error(["map.json: target 5", "target 1"])
	targets[4]["kinds"] = ["local", "main"]
	_assert_one_error(["map.json: target 5", "target 4"])
	targets[4].erase("kinds")
	_assert_one_error(["map.json: target 5", "target 3"])

func test_an_exception_may_have_a_limit_that_is_a_number() -> void:
	var exception := {"check": "dry", "entry": "main_st", "reason": "made up"}
	_files["map"]["exceptions"] = [exception]
	assert_false(MapData.from_tables(_files, _ref).exceptions[0].has("limit"))
	for limit: float in [12.5, 0.0, 3.0]:
		exception["limit"] = limit
		var data := MapData.from_tables(_files, _ref)
		assert_eq(data.errors, PackedStringArray())
		assert_eq(data.exceptions[0]["limit"], limit)
	for limit: Variant in ["12", null, true, INF, NAN, [1.0]]:
		exception["limit"] = limit
		_assert_one_error(["map.json", "exception 1", "limit", "a number"])

func test_a_target_with_an_unknown_kind_is_reported() -> void:
	_files["map"]["targets"][0]["kinds"] = ["alley"]
	_assert_one_error(["map.json", "target 1", "alley"])

func test_a_target_by_trail_is_reported_as_targets_are_for_cars() -> void:
	_files["map"]["targets"][0]["kinds"] = ["main", "trail"]
	_assert_one_error(["map.json", "target 1", "trail is not one of", "steep"])

func test_a_link_needs_a_road_or_anchors_that_exist() -> void:
	_files["map"]["links"][0]["road"] = "no_road"
	_assert_one_error(["map.json", "south_bridge", "no_road"])
	_files["map"]["links"][0].erase("road")
	_assert_one_error(["map.json", "south_bridge", "road"])
	_files["map"]["links"][0]["anchors"] = ["the_point", "nowhere"]
	_assert_one_error(["map.json", "south_bridge", "nowhere"])

func test_an_area_has_members_or_an_outline_and_not_both() -> void:
	_area("southview")["members"] = ["mu:Southview"]
	_assert_one_error(["areas.json", "southview", "members", "outline_real"])
	_area("southview").erase("members")
	_area("southview").erase("outline_real")
	_assert_one_error(["areas.json", "southview", "members", "outline_real"])

func test_an_area_with_an_unknown_member_or_centre_is_reported() -> void:
	_area("downtown")["members"] = ["nb:Nowhere"]
	_assert_one_error(["areas.json", "downtown", "nb:Nowhere"])
	_area("downtown")["members"] = ["nb:Downtown"]
	_area("downtown")["centre"] = "nowhere"
	_assert_one_error(["areas.json", "downtown", "nowhere"])

func test_a_main_street_not_drawn_yet_is_not_an_error_of_the_file() -> void:
	# The ground is authored before the roads are; the "room" check looks for the street.
	_area("downtown")["main_street"] = "later_st"
	assert_eq(MapData.from_tables(_files, _ref).errors, PackedStringArray())

func test_a_river_that_is_not_in_the_reference_is_reported() -> void:
	_files["rivers"][0]["ref"] = "nb:Downtown"
	_assert_one_error(["rivers.json", "north_river", "nb:Downtown"])

func test_a_height_edit_needs_the_figure_its_kind_uses() -> void:
	_files["heights"][0]["kind"] = "flatten"
	_assert_one_error(["heights.json", "edit 1", "to_m"])
	_files["heights"][0].erase("by_m")
	_files["heights"][0]["to_m"] = 20.0
	assert_eq(MapData.from_tables(_files, _ref).errors, PackedStringArray())

# --- Grounds and landmarks ---

func test_grounds_and_landmarks_are_loaded_with_the_name_to_show() -> void:
	var data := MapData.load_from(SMALL, _ref)
	assert_eq(data.grounds.map(func(ground: Dictionary) -> String: return ground["name"]),
		["Highland Park", "Hilltop Reservoir", "Kennywouldn't", "Hill Cemetery"])
	assert_eq(data.grounds.map(func(ground: Dictionary) -> StringName: return ground["kind"]), [&"park", &"basin", &"zoo", &"cemetery"])
	assert_eq(data.grounds[0]["ref"], &"lm:highland-park")
	var outline: PackedVector2Array = data.grounds[1]["outline_real"]
	assert_eq(outline.size(), 5, "an outline left open is closed")
	assert_eq(outline[0], outline[4])
	assert_almost_eq(outline[0], MapGeo.to_real(40.0296, -79.9506, 40.0, -80.0), Vector2(0.001, 0.001))
	assert_eq(data.landmarks.map(func(landmark: Dictionary) -> String: return landmark["name"]), ["Bony Melon", "The Old Gate"])
	assert_almost_eq(data.landmarks[0]["real"], MapGeo.to_real(40.003, -79.989, 40.0, -80.0), Vector2(0.001, 0.001))
	assert_eq(data.landmarks[0]["footprint_m"], Vector2(40.0, 30.0))
	assert_eq(data.landmarks[1]["height_m"], 5.0)

func test_a_map_may_do_without_grounds_and_landmarks() -> void:
	for empty: bool in [false, true]:
		for file in MapData.OPTIONAL_FILES:
			_files.erase(file)
			if empty:
				_files[file] = []
		var data := MapData.from_tables(_files, _ref)
		assert_eq(data.errors, PackedStringArray())
		assert_eq(data.grounds, [] as Array[Dictionary])
		assert_eq(data.landmarks, [] as Array[Dictionary])
	_files["grounds"] = {}
	_assert_one_error(["grounds.json", "a list"])

func test_an_unknown_kind_of_ground_or_landmark_is_reported() -> void:
	_ground("highland_park")["kind"] = "lake"
	_assert_one_error(["grounds.json: ground highland_park: kind", "lake is not one of park, cemetery, zoo, basin"])
	_ground("highland_park")["kind"] = "park"
	_landmark("bank_tower")["kind"] = "castle"
	_assert_one_error(["landmarks.json: landmark bank_tower: kind",
		"castle is not one of building, monument, stadium, trailhead, tower, church, hall, works, overlook, mall, court, pool, dog_park, track, playground, garden, statue, car_park"])

func test_a_road_a_ground_or_a_landmark_has_a_name_or_a_parody_and_not_both() -> void:
	for case: Array in [[_road("main_st"), "roads.json: road main_st"], [_ground("highland_park"), "grounds.json: ground highland_park"],
			[_landmark("bank_tower"), "landmarks.json: landmark bank_tower"]]:
		var entry: Dictionary = case[0]
		var good := entry.duplicate()
		entry.merge({"name": "A Name", "parody": "bank_tower"}, true)
		_assert_one_error([case[1], "name or parody, and not both"])
		entry.erase("name")
		entry.erase("parody")
		_assert_one_error([case[1], "name or parody, and not both"])
		entry.merge(good, true)

func test_a_parody_that_is_not_in_the_names_file_is_reported() -> void:
	_ground("zoo")["parody"] = "aquarium"
	_assert_one_error(["grounds.json: ground zoo: parody", "aquarium", "names.json"])
	_ground("zoo")["parody"] = "amusement_park"
	_landmark("bank_tower")["parody"] = "town_hall"
	_assert_one_error(["landmarks.json: landmark bank_tower: parody", "town_hall", "names.json"])
	_landmark("bank_tower")["parody"] = "bank_tower"
	_road("main_st").erase("name")
	_road("main_st")["parody"] = "town_hall"
	_assert_one_error(["roads.json: road main_st: parody", "town_hall", "names.json"])

func test_a_road_with_a_parody_shows_the_name_in_the_names_file() -> void:
	_road("main_st").erase("name")
	_road("main_st")["parody"] = "zoo"
	var data := MapData.from_tables(_files, _ref)
	assert_eq(data.errors, PackedStringArray())
	assert_eq(data.roads[0]["name"], "The Yinzoo")
	assert_eq(data.roads[1]["name"], "Highland Avenue")

func test_a_park_has_its_cover_and_is_open_ground_unless_it_says_so() -> void:
	assert_eq(MapData.from_tables(_files, _ref).grounds[0]["cover"], &"open")
	for cover: String in ["woods", "mixed", "open"]:
		_ground("highland_park")["cover"] = cover
		var data := MapData.from_tables(_files, _ref)
		assert_eq(data.errors, PackedStringArray())
		assert_eq(data.grounds[0]["cover"], StringName(cover))
	_ground("highland_park")["cover"] = "swamp"
	_assert_one_error(["grounds.json: ground highland_park: cover", "swamp is not one of woods, mixed, open"])

func test_a_park_may_say_how_far_apart_its_paths_are() -> void:
	assert_false(MapData.from_tables(_files, _ref).grounds.any(func(ground: Dictionary) -> bool: return ground.has("paths_m")), "a ground that says nothing has no paths")
	for metres: float in [40.0, 90.0, 200.0]:
		_ground("highland_park")["paths_m"] = metres
		var data := MapData.from_tables(_files, _ref)
		assert_eq(data.errors, PackedStringArray())
		assert_eq(data.grounds[0]["paths_m"], metres)
	for metres: float in [39.0, 201.0]:
		_ground("highland_park")["paths_m"] = metres
		_assert_one_error(["grounds.json: ground highland_park: paths_m", "from 40 to 200"])

func test_a_statue_like_a_building_need_not_say_which_way_it_lies() -> void:
	_landmark("bank_tower")["kind"] = "statue"
	_landmark("bank_tower").erase("bearing_deg")
	var data := MapData.from_tables(_files, _ref)
	assert_eq(data.errors, PackedStringArray())
	assert_eq(data.landmarks[0]["kind"], &"statue")

func test_only_a_park_has_paths() -> void:
	_ground("zoo")["paths_m"] = 90
	_assert_one_error(["grounds.json: ground zoo: paths_m", "only a park"])

func test_a_park_with_paths_may_have_some_drawn_by_hand() -> void:
	assert_eq(MapData.from_tables(_files, _ref).grounds[0]["paths"], [] as Array[Dictionary], "a park that says nothing has none")
	var drawn := {"points_real": [[40.0301, -79.9502], [40.0305, -79.9502], [40.0309, -79.9499]], "source": "hand: round the pond"}
	_ground("highland_park").merge({"paths_m": 90, "paths": [drawn]})
	var data := MapData.from_tables(_files, _ref)
	assert_eq(data.errors, PackedStringArray())
	assert_eq(data.grounds[0]["paths"].size(), 1)
	assert_eq(data.grounds[0]["paths"][0]["source"], "hand: round the pond")
	var line: PackedVector2Array = data.grounds[0]["paths"][0]["points_real"]
	assert_eq(line.size(), 3)
	assert_almost_eq(line[0], MapGeo.to_real(40.0301, -79.9502, data.origin_lat, data.origin_lon), Vector2(0.01, 0.01))
	drawn["source"] = "round the pond"
	_assert_one_error(["grounds.json: ground highland_park: path 1", "source must begin with an id of the reference, or be hand:"])
	drawn["source"] = "hand: round the pond"
	drawn["points_real"] = [[40.0301, -79.9502]]
	_assert_one_error(["grounds.json: ground highland_park: path 1: points_real", "at least 2"])
	drawn["points_real"] = [[40.0301, -79.9502], [40.0305, 79.9502]]
	_assert_one_error(["grounds.json: ground highland_park: path 1: points_real", "km from the origin"])
	drawn["points_real"] = [[40.0301, -79.9502], [40.0305, -79.9502]]
	_ground("highland_park").erase("paths_m")
	_assert_one_error(["grounds.json: ground highland_park: paths", "only a park with paths_m"])

func test_a_ground_that_is_no_park_takes_no_cover() -> void:
	assert_eq(MapData.from_tables(_files, _ref).grounds.slice(1).map(func(ground: Dictionary) -> StringName: return ground["cover"]), [&"", &"", &""])
	_ground("zoo")["cover"] = "woods"
	_assert_one_error(["grounds.json: ground zoo: cover", "only a park"])

func test_every_landmark_but_a_building_and_a_monument_says_which_way_it_lies() -> void:
	for kind: String in ["stadium", "trailhead", "tower", "church", "hall", "works", "overlook", "mall", "court", "pool", "dog_park", "track", "playground", "garden", "car_park"]:
		_landmark("bank_tower").merge({"kind": kind, "bearing_deg": 66.5}, true)
		var data := MapData.from_tables(_files, _ref)
		assert_eq(data.errors, PackedStringArray())
		assert_eq(data.landmarks[0]["bearing_deg"], 66.5)
		for bad: float in [-1.0, 360.0]:
			_landmark("bank_tower")["bearing_deg"] = bad
			_assert_one_error(["landmarks.json: landmark bank_tower: bearing_deg", "from 0 up to 360", str(bad)])
		_landmark("bank_tower").erase("bearing_deg")
		_assert_one_error(["landmarks.json: landmark bank_tower", "a %s needs bearing_deg" % kind])

func test_a_building_without_a_bearing_lies_from_west_to_east() -> void:
	assert_eq(MapData.from_tables(_files, _ref).landmarks[0]["bearing_deg"], 90.0)

func test_a_ground_has_a_ref_or_an_outline_and_not_both() -> void:
	_ground("zoo")["ref"] = "lm:highland-park"
	_assert_one_error(["grounds.json: ground zoo", "ref or outline_real, and not both"])
	_ground("zoo").erase("ref")
	_ground("zoo").erase("outline_real")
	_assert_one_error(["grounds.json: ground zoo", "ref or outline_real, and not both"])

func test_a_ground_s_ref_must_be_a_row_with_an_outline() -> void:
	# The last three are in the table: a road's line, a crossing's place and a river.
	for ref: String in ["lm:nowhere", "road:main-st", "wd:Q1", "river:north"]:
		_ground("highland_park")["ref"] = ref
		_assert_one_error(["grounds.json: ground highland_park: ref", ref, "outline"])
	_ground("highland_park")["ref"] = "nb:Downtown"
	assert_eq(MapData.from_tables(_files, _ref).errors, PackedStringArray())

func test_a_court_may_say_that_it_is_of_sand_and_nothing_else_may() -> void:
	_landmark("bank_tower").merge({"kind": "court", "bearing_deg": 10}, true)
	var data := MapData.from_tables(_files, _ref)
	assert_eq([data.errors, data.landmarks[0]["surface"]], [PackedStringArray(), &""])
	_landmark("bank_tower")["surface"] = "sand"
	data = MapData.from_tables(_files, _ref)
	assert_eq([data.errors, data.landmarks[0]["surface"]], [PackedStringArray(), &"sand"])
	_landmark("bank_tower")["surface"] = "clay"
	_assert_one_error(["landmarks.json: landmark bank_tower: surface", "clay", "sand"])
	_landmark("bank_tower").merge({"kind": "pool", "surface": "sand"}, true)
	_assert_one_error(["landmarks.json: landmark bank_tower: surface", "only a court", "pool"])

func test_a_ground_or_a_landmark_may_say_that_it_is_named_first() -> void:
	var data := MapData.from_tables(_files, _ref)
	assert_eq([data.grounds[0]["named_first"], data.landmarks[0]["named_first"]], [false, false])
	_ground("highland_park")["named_first"] = true
	_landmark("bank_tower")["named_first"] = true
	data = MapData.from_tables(_files, _ref)
	assert_eq([data.errors, data.grounds[0]["named_first"], data.landmarks[0]["named_first"]], [PackedStringArray(), true, true])
	_landmark("bank_tower")["named_first"] = "yes"
	_assert_one_error(["landmarks.json: landmark bank_tower: named_first", "true or false"])

func test_a_ground_or_a_landmark_says_what_it_was_placed_by() -> void:
	for source: String in ["from memory", "hand:"]:
		_ground("zoo")["source"] = source
		_assert_one_error(["grounds.json: ground zoo", "source", source])
	_ground("zoo")["source"] = "hand: the owner's note"
	_landmark("bank_tower")["source"] = "from memory"
	_assert_one_error(["landmarks.json: landmark bank_tower", "source", "from memory"])

func test_a_ground_or_a_landmark_far_from_the_origin_is_named() -> void:
	_ground("zoo")["outline_real"][1].reverse()
	_assert_one_error(["grounds.json: ground zoo: outline_real: point 1", "km from the origin", "[latitude, longitude]"])
	_ground("zoo")["outline_real"][1].reverse()
	_landmark("bank_tower")["real"].reverse()
	_assert_one_error(["landmarks.json: landmark bank_tower: real", "km from the origin", "[latitude, longitude]"])

func test_a_footprint_is_two_lengths_above_0() -> void:
	for bad: Variant in [[40.0], [40.0, 0.0], [40.0, -3.0], [40.0, 30.0, 5.0], ["40", 30.0], 40.0]:
		_landmark("bank_tower")["footprint_m"] = bad
		_assert_one_error(["landmarks.json: landmark bank_tower: footprint_m", "[length, width]"])

func test_an_area_may_say_which_way_its_streets_run_and_how_big_its_blocks_are() -> void:
	assert_eq(MapData.load_from(SMALL, _ref).areas[0]["streets"], {}, "none is given unless the file gives it")
	_area("downtown")["streets"] = {"bearing_deg": 28, "block_m": [90, 60.5], "why": "Measured, its grid ran across the river."}
	_area("the_hill")["streets"] = {"bearing_deg": 90.0, "why": "Its streets run with the hill."}
	_area("southview")["streets"] = {"block_m": [150.0, 120.0], "why": "With smaller blocks only 0.61 of it was near a street."}
	var data := MapData.from_tables(_files, _ref)
	assert_eq(data.errors, PackedStringArray())
	assert_eq(data.areas[0]["streets"], {"bearing_deg": 28.0, "block_m": Vector2(90.0, 60.5), "why": "Measured, its grid ran across the river."})
	assert_typeof(data.areas[0]["streets"]["bearing_deg"], TYPE_FLOAT)
	assert_eq(data.areas[1]["streets"], {"bearing_deg": 90.0, "why": "Its streets run with the hill."})
	assert_eq(data.areas[3]["streets"], {"block_m": Vector2(150.0, 120.0), "why": "With smaller blocks only 0.61 of it was near a street."})

func test_a_bearing_or_a_block_size_set_by_hand_says_why_in_one_plain_sentence() -> void:
	for streets: Dictionary in [{"bearing_deg": 28.0}, {"block_m": [90.0, 60.0]}, {"bearing_deg": 28.0, "block_m": [90.0, 60.0]}]:
		_area("downtown")["streets"] = streets
		_assert_one_error(["areas.json: area downtown: streets", "why", "one plain sentence"])
		for bad: Variant in ["", "  ", "because", "It fits. It looks right.", 7]:
			_area("downtown")["streets"] = streets.merged({"why": bad})
			_assert_one_error(["areas.json: area downtown: streets", "why"])
	_area("downtown")["streets"] = {"why": "Its streets run with the hill."}
	_assert_one_error(["areas.json: area downtown: streets", "why", "gives neither"])
	_area("downtown")["streets"] = {}
	assert_eq(MapData.from_tables(_files, _ref).errors, PackedStringArray())

func test_every_bearing_and_block_size_set_by_hand_on_the_real_map_says_why() -> void:
	var by_hand := 0
	for area: Dictionary in JSON.parse_string(FileAccess.get_file_as_string("res://data/map/areas.json")):
		var streets: Dictionary = area.get("streets", {})
		if not streets.has("bearing_deg") and not streets.has("block_m"):    # keep_beside gives a reason for each street
			continue
		by_hand += 1
		var why: String = area["streets"].get("why", "")
		assert_true(why.length() > 20 and why.ends_with(".") and not why.contains(". "), "%s says why in one sentence: '%s'" % [area["id"], why])
	assert_eq(by_hand, 14)

func test_the_streets_of_an_area_are_checked_like_every_other_field() -> void:
	_area("downtown")["streets"] = [28.0]
	_assert_one_error(["areas.json: area downtown: streets", "an object"])
	for bad: Variant in [-0.1, 90.1, "28", [28.0], null]:
		_area("downtown")["streets"] = {"bearing_deg": bad}
		_assert_one_error(["areas.json: area downtown: streets: bearing_deg", "from 0 to 90"])
	for bad: Variant in [[100.0], [100.0, 0.0], [-100.0, 70.0], [100.0, 70.0, 5.0], 100.0]:
		_area("downtown")["streets"] = {"block_m": bad}
		_assert_one_error(["areas.json: area downtown: streets: block_m", "[length, width]"])
	_area("downtown")["streets"] = {"bearing": 28.0}
	_assert_one_error(["areas.json: area downtown: streets", "unknown field \"bearing\""])

func test_an_area_may_say_how_many_flights_of_steps_it_has_and_needs_no_reason_for_it() -> void:
	_area("downtown")["streets"] = {"steps": 4}
	var data := MapData.from_tables(_files, _ref)
	assert_eq(data.errors, PackedStringArray())
	assert_eq(data.areas[0]["streets"], {"steps": 4})
	assert_typeof(data.areas[0]["streets"]["steps"], TYPE_INT)
	for bad: Variant in [0, -1, 2.5, "4", null]:
		_area("downtown")["streets"] = {"steps": bad}
		_assert_one_error(["areas.json: area downtown: streets: steps", "a whole number, 1 or more"])

func test_an_id_used_twice_is_reported() -> void:
	_files["rivers"][1]["id"] = "north_river"
	_assert_one_error(["rivers.json", "north_river", "twice"])
	_files["rivers"][1]["id"] = "south_river"
	_ground("hill_cemetery")["id"] = "zoo"
	_assert_one_error(["grounds.json: ground zoo", "twice"])
	_files["grounds"][3]["id"] = "hill_cemetery"
	_landmark("zoo")["id"] = "bank_tower"
	_assert_one_error(["landmarks.json: landmark bank_tower", "twice"])

func test_a_position_that_is_not_a_latitude_and_a_longitude_is_reported() -> void:
	_road("main_st")["points_real"][2] = [40.0]
	_assert_one_error(["roads.json", "main_st", "points_real"])
	_road("main_st")["points_real"][2] = [-79.98, 400.0]
	_assert_one_error(["roads.json", "main_st", "points_real"])

## Any real point may be the wrong way round, have lost its minus sign, or have a slip in its degrees. All are in
## range, and so far off that the checks of the built map would never end.
func test_a_position_far_from_the_origin_is_named() -> void:
	for wrong: Array in [[-79.98, 39.99], [39.99, 79.98], [39.99, -97.98], [3.99, -79.98]]:
		_anchor("south_bridge")["real"] = wrong
		_assert_one_error(["map.json: anchor south_bridge: real", str(wrong), "km from the origin", "[latitude, longitude]"])

func test_a_point_of_a_road_far_from_the_origin_is_named_by_its_number() -> void:
	var points: Array = _road("main_st")["points_real"]
	points[2].reverse()
	_assert_one_error(["roads.json: road main_st: points_real: point 2, %s is" % str(points[2]), "km from the origin", "[latitude, longitude]"])
	assert_false(MapData.from_tables(_files, _ref).errors[0].contains("such"), "there is one only")
	points[1].reverse()
	_assert_one_error(["main_st", "point 1", "the first of 2 such points"])

func test_a_drawn_outline_far_from_the_origin_is_named() -> void:
	for point: Array in _area("southview")["outline_real"]:
		point[1] = -point[1]
	_assert_one_error(["areas.json: area southview: outline_real: point 0", "km from the origin", "[latitude, longitude]", "the first of 5 such points"])

func test_a_height_edit_far_from_the_origin_is_named() -> void:
	_files["heights"][0]["centre_real"].reverse()
	_assert_one_error(["heights.json: edit 1: centre_real", "km from the origin", "[latitude, longitude]"])

func test_a_place_up_to_100_km_from_the_origin_is_let_be() -> void:
	_anchor("the_overlook")["real"] = [40.89, -80.0]
	assert_eq(MapData.from_tables(_files, _ref).errors, PackedStringArray())
	_anchor("the_overlook")["real"] = [40.91, -80.0]
	_assert_one_error(["the_overlook", "101 km"])

## With the origin wrong every place in the file is far from it. Only the origin is named.
func test_an_origin_far_from_the_reference_table_is_named_and_nothing_else_is() -> void:
	for wrong: Array in [[-80.0, 40.0], [40.0, 80.0], [40.0, -8.0]]:
		_files["map"]["origin"].merge({"lat": wrong[0], "lon": wrong[1]}, true)
		_assert_one_error(["map.json: origin", "lat %s" % wrong[0], "lon %s" % wrong[1], "km from", "reference", "latitude"])
	_files["map"]["origin"].erase("lat")
	_assert_one_error(["map.json: origin", "missing field \"lat\""])

func test_a_table_without_places_says_nothing_of_the_origin() -> void:
	var errors := MapData.from_tables({"map": _files["map"]}, MapReference.from_tables({})).errors
	for error in errors:
		assert_false(error.contains("km"), error)

func test_an_outline_left_open_is_closed() -> void:
	_area("southview")["outline_real"].pop_back()
	var outline: PackedVector2Array = MapData.from_tables(_files, _ref).areas[3]["outline_real"]
	assert_eq(outline.size(), 5)
	assert_eq(outline[0], outline[4])

func test_a_drawn_outline_needs_three_different_points() -> void:
	var zoo: Array = _ground("zoo")["outline_real"]
	_ground("zoo")["outline_real"] = [zoo[0], zoo[1], zoo[0], zoo[1]]
	_assert_one_error(["grounds.json: ground zoo: outline_real", "fewer than 3 different points"])
	_ground("zoo")["outline_real"] = zoo
	var southview: Array = _area("southview")["outline_real"]
	_area("southview")["outline_real"] = [southview[0], southview[1], southview[1], southview[0]]
	_assert_one_error(["areas.json: area southview: outline_real", "fewer than 3 different points"])

func test_a_drawn_outline_that_crosses_itself_is_reported() -> void:
	var zoo: Array = _ground("zoo")["outline_real"]
	_ground("zoo")["outline_real"] = [zoo[0], zoo[2], zoo[1], zoo[3]]
	_assert_one_error(["grounds.json: ground zoo: outline_real", "crosses itself", "from point 0 to point 1", "from point 2 to point 3"])
	_ground("zoo")["outline_real"] = zoo
	var southview: Array = _area("southview")["outline_real"]
	_area("southview")["outline_real"] = [southview[0], southview[2], southview[1], southview[3], southview[4]]
	_assert_one_error(["areas.json: area southview: outline_real", "crosses itself"])

## Out along a line and back along it: three different points, nothing that crosses, and no ground inside.
func test_a_drawn_outline_with_no_area_is_reported() -> void:
	var zoo: Array = _ground("zoo")["outline_real"]
	_ground("zoo")["outline_real"] = [zoo[0], zoo[1], zoo[2], zoo[1]]
	_assert_one_error(["grounds.json: ground zoo: outline_real", "has no area"])
	_ground("zoo")["outline_real"] = zoo
	var southview: Array = _area("southview")["outline_real"]
	_area("southview")["outline_real"] = [southview[0], southview[1], southview[2], southview[1], southview[0]]
	_assert_one_error(["areas.json: area southview: outline_real", "has no area"])

func test_a_default_can_be_changed_without_changing_the_next_map() -> void:
	MapData.from_tables(_files, _ref).anchors[&"the_point"]["move"]["dx"] = 5.0
	assert_eq(MapData.from_tables(_files, _ref).anchors[&"the_point"]["move"], {})

## Puts `bad` in place of each field in turn, at every depth, and calls `then` with the field's path.
func _spoil_each(node: Variant, path: String, bad: Variant, then: Callable) -> void:
	var keys: Array = node.keys() if node is Dictionary else range(node.size())
	for key: Variant in keys:
		var good: Variant = node[key]
		node[key] = bad
		then.call("%s/%s" % [path, key])
		node[key] = good
		if good is Dictionary or good is Array:
			_spoil_each(good, "%s/%s" % [path, key], bad, then)

func test_a_value_of_the_wrong_sort_is_an_error_wherever_it_is() -> void:
	var silent := PackedStringArray()
	for file: String in _files:
		_spoil_each(_files[file], file, null, func(path: String) -> void:
			var errors := MapData.from_tables(_files, _ref).errors
			if errors.is_empty() or not errors[0].contains(".json: "):
				silent.append(path))
	assert_eq(silent, PackedStringArray())
	# Of another sort, some are allowed (an empty list of targets); none may stop the loader.
	for bad: Variant in [{}, [], "", 7.5, true]:
		for file: String in _files:
			_spoil_each(_files[file], file, bad, func(_path: String) -> void: MapData.from_tables(_files, _ref))

func test_every_error_is_collected() -> void:
	_road("main_st")["kind"] = "alley"
	_road("bridge_st").erase("name")
	_area("downtown")["level"] = "half"
	_files["map"]["condense"]["city_factor"] = 0.0
	assert_eq(MapData.from_tables(_files, _ref).errors.size(), 4)

func test_a_missing_directory_reports_every_file_and_nothing_else() -> void:
	var errors := MapData.load_from("res://test/fixtures/no_such_place", _ref).errors
	assert_eq(errors.size(), 5, str(errors))

func test_a_file_that_is_not_json_is_reported_with_its_line() -> void:
	var dir := "user://map_not_json"
	DirAccess.make_dir_recursive_absolute(dir)
	for file: String in _files:
		var f := FileAccess.open("%s/%s.json" % [dir, file], FileAccess.WRITE)
		f.store_string("[\n\t{,\n]" if file == "roads" else JSON.stringify(_files[file]))
		f.close()
	var errors := MapData.load_from(dir, _ref).errors
	assert_eq(errors.size(), 1, str(errors))
	assert_string_contains(errors[0], "roads.json")
	assert_string_contains(errors[0], "line 2")
	for file: String in _files:
		DirAccess.remove_absolute("%s/%s.json" % [dir, file])
	assert_eq(DirAccess.remove_absolute(dir), OK)

func test_a_broken_reference_is_an_error_of_the_map() -> void:
	var broken := MapReference.load_from("res://test/fixtures/no_such_place")
	var errors := MapData.from_tables(_files, broken).errors
	assert_true(errors.has(broken.errors[0]), str(errors))
