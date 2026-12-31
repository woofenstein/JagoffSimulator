extends GutTest
## The page the owner marks up, read back as text. No browser runs here.

const SMALL := "res://test/fixtures/map_small"
const DIR := "user://map_drawing_test"
const LAYERS: Array[String] = ["heights", "contours", "rivers", "roads", "areas", "places", "parks", "trails", "streets", "foot_ways", "grid", "notes"]
const HOSTILE := "</script><b>\"x\"</b><!-- '&amp;' {{data}} \u2028 end"
const DATE := "December 28, 2026"
const LIMIT_WORDS := MapChecks.LIMIT_FOR_NOTHING

var _small: BuiltMap
var _page: String    # of the small map, as it is
var _data: Dictionary
var _files: Dictionary    # the small map's file, to be changed
var _tables: Dictionary

func before_all() -> void:
	_small = MapBuild.build(SMALL)
	_page = _write(_small, MapChecks.run(_small, 7), "small.html", 7)
	_data = _data_of(_page)

func after_all() -> void:
	for dir in [DIR + "/deep/er", DIR + "/deep", DIR]:
		if DirAccess.dir_exists_absolute(dir):
			for file in DirAccess.get_files_at(dir):
				DirAccess.remove_absolute(dir + "/" + file)
			DirAccess.remove_absolute(dir)

func before_each() -> void:
	_files = {}
	for file in MapData.FILES + MapData.OPTIONAL_FILES:
		_files[file] = JSON.parse_string(FileAccess.get_file_as_string("%s/%s.json" % [SMALL, file]))
	_tables = {}
	for file: String in MapReference.FILES + (["heights"] as Array[String]):
		_tables[file] = JSON.parse_string(FileAccess.get_file_as_string("%s/reference/%s.json" % [SMALL, file]))

## The changed map, without heights unless they are asked for.
func _built(has_heights: bool = false) -> BuiltMap:
	var ref := MapReference.from_tables(_tables, FileAccess.get_file_as_bytes(SMALL + "/reference/heights.bin"))
	var built := MapBuild.build_from(MapData.from_tables(_files, ref), ref, has_heights)
	assert_eq(built.data.errors, PackedStringArray())
	return built

func _write(built: BuiltMap, checks: Array[Dictionary], file: String, round_number: int = 1) -> String:
	assert_eq(MapDrawing.write_html(built, checks, DIR + "/" + file, round_number, DATE), OK)
	return FileAccess.get_file_as_string(DIR + "/" + file)

func _data_of(page: String) -> Dictionary:
	var parsed: Variant = JSON.parse_string(_data_text(page))
	assert_true(parsed is Dictionary, "the page's data can be read")
	return parsed if parsed is Dictionary else {}

func _data_text(page: String) -> String:
	return page.get_slice("<script type=\"application/json\" id=\"map-data\">", 1).get_slice("</script>", 0)

func _result(id: StringName, state: String, entries: Array, notes: Array = []) -> Dictionary:
	return {"id": id, "state": state, "entries": PackedStringArray(entries), "notes": PackedStringArray(notes), "message": "a message"}

func _named(list: Array, name: String) -> Dictionary:
	for entry: Dictionary in list:
		if entry["name"] == name:
			return entry
	fail_test("the page has no %s" % name)
	return {}

## A line of the page, back in metres.
func _line(packed: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	var at := Vector2.ZERO
	for i in range(0, packed.size(), 2):
		at += Vector2(packed[i], packed[i + 1])
		out.append(at * 0.1)
	return out

func _farthest_off(points: PackedVector2Array, line: PackedVector2Array) -> float:
	var most := 0.0
	for p in points:
		most = maxf(most, MapGeo.distance_to_polyline(p, line))
	return most

## What the page holds of the drive between two places, by their names: [seconds, least, piece, piece ...], or null.
func _drive(data: Dictionary, from: String, to: String) -> Variant:
	var stops: Array = data["places"].filter(func(place: Dictionary) -> bool: return place["is_stop"])
	var i := stops.find(_named(stops, from))
	var j := stops.find(_named(stops, to))
	var low := mini(i, j)
	assert_eq(data["drives"].size(), stops.size() * (stops.size() - 1) / 2)
	return data["drives"][low * stops.size() - low * (low + 1) / 2 + maxi(i, j) - low - 1]

## The line the page draws for a drive.
func _drawn_route(data: Dictionary, drive: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for k: int in drive.slice(2):
		var piece: Array = data["pieces"][-1 - k if k < 0 else k]
		var road := MapRoads.Road.new()
		var entry: Dictionary = data["roads"][piece[0]]
		road.line = _line(entry["line"])
		var walked := 0.0
		for step: float in entry["steps"]:
			walked += step * 0.1
			road.along.append(walked)
		out.append_array(road.piece(piece[2 if k < 0 else 1] * 0.1, piece[1 if k < 0 else 2] * 0.1))
	return out

# --- The file ---

func test_the_page_loads_nothing_from_outside() -> void:
	var loads := RegEx.create_from_string("(?i)(src|href|action|data)\\s*=\\s*[\"']?\\s*(https?:|//)")
	assert_null(loads.search(_page))
	for word: String in ["fetch(", "XMLHttpRequest", "WebSocket", "sendBeacon", "import(", "@import", "url(", "http://", "https://"]:
		assert_false(_page.contains(word), word)
	assert_string_contains(_page, "default-src 'none'")

func test_nothing_is_left_of_the_template() -> void:
	assert_false(_page.contains("{{"))
	assert_true(_page.begins_with("<!DOCTYPE html>"))
	assert_true(_page.strip_edges().ends_with("</html>"))
	assert_eq(_page.count("</script>"), 2, "the data and the script")

func test_writing_twice_gives_the_same_bytes() -> void:
	_write(_small, MapChecks.run(_small, 7), "again.html", 7)
	assert_eq(FileAccess.get_file_as_bytes(DIR + "/again.html"), FileAccess.get_file_as_bytes(DIR + "/small.html"))

func test_the_folder_is_made_when_there_is_none() -> void:
	assert_ne(_write(_small, [], "deep/er/map.html"), "")

func test_a_map_that_did_not_load_gives_an_error_and_no_page() -> void:
	_files["roads"][0]["kind"] = "canal"
	var ref := MapReference.from_tables(_tables)
	var built := MapBuild.build_from(MapData.from_tables(_files, ref), ref, false)
	assert_eq(MapDrawing.write_html(built, [], DIR + "/none.html", 1, DATE), ERR_INVALID_DATA)
	assert_false(FileAccess.file_exists(DIR + "/none.html"))

func test_the_page_knows_every_kind_of_landmark_and_of_ground_that_a_map_may_have() -> void:
	for kind in MapData.LANDMARK_KINDS:
		_files["landmarks"][0].merge({"kind": String(kind), "bearing_deg": 30.0}, true)
		assert_eq(MapDrawing.fault_of(_built()), "", kind)
	for kind in MapData.GROUND_KINDS:
		_files["grounds"][2]["kind"] = String(kind)
		assert_eq(MapDrawing.fault_of(_built()), "", kind)
	for surface in MapData.SURFACES:
		_files["landmarks"][0].merge({"kind": "court", "surface": String(surface)}, true)
		assert_eq(MapDrawing.fault_of(_built()), "", surface)

func test_every_kind_of_landmark_in_the_legend_has_a_look() -> void:
	var looks := FileAccess.get_file_as_string("res://src/tools/map_page/page_looks.js")
	for kind: StringName in MapData.LANDMARK_KINDS + ([&"sand_court"] as Array[StringName]):
		if kind != &"trailhead":    # that has its P
			assert_true(looks.contains("\n\t%s: " % kind), kind)

func test_a_kind_that_the_page_does_not_know_gives_a_plain_error_and_no_page() -> void:
	for wanted: Array in [["landmarks", "windmill, the kind of Bony Melon"], ["grounds", "swamp, the kind of Highland Park"]]:
		var built := _built()
		built.data.get(wanted[0])[0]["kind"] = StringName(wanted[1].get_slice(",", 0))
		assert_string_contains(MapDrawing.fault_of(built), "The page has no look for %s." % wanted[1])
		assert_eq(MapDrawing.write_html(built, [], DIR + "/none.html", 1, DATE), ERR_INVALID_DATA)
		assert_false(FileAccess.file_exists(DIR + "/none.html"))

func test_a_court_of_sand_is_a_kind_of_its_own_on_the_page() -> void:
	_files["landmarks"][0].merge({"kind": "court", "bearing_deg": 30.0}, true)
	assert_eq(_data_of(_write(_built(), [], "court.html"))["landmarks"][0]["kind"], "court")
	_files["landmarks"][0]["surface"] = "sand"
	assert_eq(_data_of(_write(_built(), [], "court.html"))["landmarks"][0]["kind"], "sand_court")

func test_a_place_that_cannot_be_written_to_gives_an_error() -> void:
	assert_ne(MapDrawing.write_html(_small, [], DIR + "/small.html/map.html", 1, DATE), OK)

func test_a_map_without_heights_can_be_drawn() -> void:
	var data := _data_of(_write(_built(), [], "flat.html"))
	assert_null(data["shade"])
	assert_eq(data["contours"], [])

# --- What is on it ---

func test_every_layer_has_a_switch() -> void:
	for layer in LAYERS:
		assert_eq(_page.count("id=\"layer-%s\"" % layer), 1, layer)

func test_the_round_and_date_are_shown() -> void:
	assert_string_contains(_page, "Round 7, " + DATE)
	assert_eq(int(_data["round"]), 7)

func test_every_area_and_road_name_is_in_the_page() -> void:
	assert_eq(_data["areas"].map(func(a: Dictionary) -> String: return a["name"]), _small.data.areas.map(func(a: Dictionary) -> String: return a["name"]))
	assert_eq(_data["roads"].map(func(r: Dictionary) -> String: return r["name"]), _small.data.roads.map(func(r: Dictionary) -> String: return r["name"]))
	assert_eq(_data["places"].map(func(p: Dictionary) -> String: return p["name"]),
		_small.data.anchors.values().map(func(a: Dictionary) -> String: return a["name"]))
	assert_eq(_data["rivers"].map(func(r: Dictionary) -> String: return r["name"]), ["North River", "South River"])

func test_nothing_from_the_reference_table_is_in_the_page() -> void:
	for id: String in ["nb:", "mu:", "wd:", "lm:", "road:", "river:"]:
		assert_false(_page.contains(id), id)
	for name: String in ["North Riv\"", "South Riv\"", "Lower Hill", "Upper Hill"]:
		assert_false(_page.contains(name), name)

func test_the_shore_is_the_banks_and_islands_of_the_map() -> void:
	assert_eq(_data["banks"].size(), 1)
	assert_eq(_data["islands"].size(), 1)
	assert_lt(_farthest_off(_small.banks_game[0], _line(_data["banks"][0])), 1.0)
	assert_lt(_farthest_off(_small.islands_game[0], _line(_data["islands"][0])), 1.0)

func test_a_river_is_named_in_its_own_water_and_on_the_map() -> void:
	for i in _data["rivers"].size():
		var river: Dictionary = _data["rivers"][i]
		assert_gt(river["labels"].size(), 0, river["name"])
		var rings: Array[PackedVector2Array] = _small.ref.water_rings_real(_small.data.rivers[i]["ref"])
		for label: Array in river["labels"]:
			var at := Vector2(label[0], label[1])
			assert_true(_small.extent.has_point(at), "%s at %s" % [river["name"], at])
			assert_true(rings.any(func(ring: PackedVector2Array) -> bool:
				return MapGeo.point_in_polygon(at, _small.warp.line_to_game(ring))), "%s at %s" % [river["name"], at])
			assert_between(float(label[2]), -90.0, 90.0)

func test_an_area_of_two_members_is_drawn_as_one() -> void:
	var hill := _named(_data["areas"], "The Hill")
	assert_eq(hill["level"], "recognizable")
	assert_eq(hill["rings"].size(), 2)
	assert_eq(Vector2(hill["at"][0], hill["at"][1]), _small.anchors_game[&"the_hill_centre"].round())
	# The border the two share is inside the area, and every other edge is on the outside.
	var rings: Array[PackedVector2Array] = _small.areas_game[&"the_hill"]
	assert_gt(hill["inner"].size(), 0)
	for packed: Array in hill["inner"]:
		for p in _line(packed):
			assert_lt(maxf(MapGeo.distance_to_polyline(p, rings[0]), MapGeo.distance_to_polyline(p, rings[1])), 30.0, str(p))
	var outer := 0.0
	var inner := 0.0
	for packed: Array in hill["outer"]:
		outer += MapGeo.polyline_length(_line(packed))
	for packed: Array in hill["inner"]:
		inner += MapGeo.polyline_length(_line(packed))
	assert_almost_eq(outer + inner, MapGeo.polyline_length(rings[0]) + MapGeo.polyline_length(rings[1]), 5.0)
	assert_gt(outer, inner)
	assert_eq(_named(_data["areas"], "Downtown")["inner"], [], "an area of one member has no border inside it")

func test_the_page_is_told_which_outlines_of_an_area_are_its_main_ones() -> void:
	# The room for its name is measured on those.
	_tables["neighborhoods"]["items"][1]["more"] = [[[40.036, -79.93], [40.036, -79.926], [40.04, -79.926], [40.04, -79.93], [40.036, -79.93]]]
	var areas: Array = _data_of(_write(_built(), [], "pieces.html"))["areas"]
	for wanted: Array in [["Downtown", 1, 1], ["The Hill", 3, 2], ["Southview", 1, 1]]:
		var area := _named(areas, wanted[0])
		assert_eq([area["rings"].size(), int(area["mains"])], [wanted[1], wanted[2]], wanted[0])

func test_the_two_members_of_an_area_run_the_same_way_round() -> void:
	# So that the page can fill them in one go, also where they overlap.
	for area: Dictionary in _data["areas"]:
		for packed: Array in area["rings"]:
			assert_true(Geometry2D.is_polygon_clockwise(_line(packed)), area["name"])

func test_bridges_and_tunnels_are_marked_with_their_names() -> void:
	for wanted: Array in [["Bridge Street", "bridge", "South Bridge", &"bridge_st"], ["Tunnel Road", "tunnel", "Southview Tunnel", &"tunnel_rd"]]:
		var spans: Array = _named(_data["roads"], wanted[0])["spans"]
		assert_eq(spans.size(), 1)
		assert_eq([spans[0]["kind"], spans[0]["name"]], [wanted[1], wanted[2]])
		var road: MapRoads.Road = _small.roads.roads.filter(func(r: MapRoads.Road) -> bool: return r.id == wanted[3])[0]
		assert_almost_eq(spans[0]["from"] * 0.1, road.spans[0][0], 0.1)
		assert_almost_eq(spans[0]["to"] * 0.1, road.spans[0][1], 0.1)

func test_an_incline_is_drawn_between_its_two_ends_and_nothing_else_is_drawn_as_one() -> void:
	for kind: String in ["bridge", "tunnel"]:
		_files["map"]["links"].append({"id": "old_" + kind, "name": "Old " + kind, "kind": kind, "anchors": ["downtown_centre", "the_overlook"]})
	_files["map"]["links"].append({"id": "old_incline", "name": "Old Incline", "kind": "incline", "anchors": ["southview_centre", "the_overlook"]})
	var built := _built()
	var data := _data_of(_write(built, [], "incline.html"))
	assert_eq(data["links"].size(), 1)
	assert_eq(data["links"][0]["name"], "Old Incline")
	var line := _line(data["links"][0]["line"])
	assert_almost_eq(line[0], built.anchors_game[&"southview_centre"], Vector2(0.1, 0.1))
	assert_almost_eq(line[1], built.anchors_game[&"the_overlook"], Vector2(0.1, 0.1))

## A bike trail over the small map's south river, on a bridge of its own.
func _add_trail(name: String = "River Trail") -> void:
	_files["map"]["links"].append({"id": "trail_bridge", "name": "Trail Bridge", "kind": "bridge", "anchors": ["south_bridge"], "road": "river_trail"})
	_files["roads"].append({"id": "river_trail", "name": name, "kind": "trail", "source": "hand: made up", "lanes_each_way": 1,
		"points_real": [[40.0, -79.978], [39.993, -79.978], [39.987, -79.978], [39.98, -79.976]],
		"spans": [{"kind": "bridge", "from": 1, "to": 2, "link": "trail_bridge"}]})

func test_the_page_holds_each_park_cemetery_zoo_and_reservoir_with_its_outline() -> void:
	assert_eq(_data["grounds"].size(), 4)
	for wanted: Array in [["Highland Park", "park", &"highland_park"], ["Hilltop Reservoir", "basin", &"hilltop_reservoir"],
			["Kennywouldn't", "zoo", &"zoo"], ["Hill Cemetery", "cemetery", &"hill_cemetery"]]:
		var ground := _named(_data["grounds"], wanted[0])
		assert_eq(ground["kind"], wanted[1])
		assert_eq(ground["rings"].size(), 1)
		var outline: PackedVector2Array = _small.grounds_game[wanted[2]]
		assert_lt(_farthest_off(outline, _line(ground["rings"][0])), 1.0, wanted[0])
		assert_lt(_farthest_off(_line(ground["rings"][0]), outline), 1.0, wanted[0])

func test_a_ground_within_another_comes_after_it_so_that_it_is_drawn_over_it() -> void:
	# In the file the zoo and the basin may stand before the park they are in.
	_files["grounds"].reverse()
	var names: Array = _data_of(_write(_built(), [], "order.html"))["grounds"].map(func(ground: Dictionary) -> String: return ground["name"])
	assert_lt(names.find("Highland Park"), names.find("Hilltop Reservoir"))
	assert_lt(names.find("Highland Park"), names.find("Kennywouldn't"))

func test_the_larger_of_two_grounds_is_the_one_with_more_ground_not_the_one_that_reaches_farther() -> void:
	# The page shows a name that two parks share on the first of them that has room.
	_files["grounds"][3]["outline_real"] = [[40.02, -79.97], [40.02, -79.958], [40.0197, -79.958], [40.0197, -79.9697], [40.008, -79.9697], [40.008, -79.97]]
	var names: Array = _data_of(_write(_built(), [], "larger.html"))["grounds"].map(func(ground: Dictionary) -> String: return ground["name"])
	assert_lt(names.find("Highland Park"), names.find("Hill Cemetery"))

func test_the_place_for_the_name_of_a_ground_is_well_inside_it_whatever_its_shape() -> void:
	# An L, whose centroid lies outside it.
	_files["grounds"][3]["outline_real"] = [[40.02, -79.97], [40.02, -79.94], [40.018, -79.94], [40.018, -79.968], [40.0, -79.968], [40.0, -79.97]]
	var built := _built()
	var bent: PackedVector2Array = built.grounds_game[&"hill_cemetery"]
	var middle := Vector2.ZERO
	for i in bent.size() - 1:
		middle += bent[i] / (bent.size() - 1)
	assert_false(MapGeo.point_in_polygon(middle, bent), "the test's shape is bent enough")
	var grounds: Array = _data_of(_write(built, [], "bent.html"))["grounds"]
	for wanted: Array in [["Highland Park", &"highland_park"], ["Hilltop Reservoir", &"hilltop_reservoir"], ["Kennywouldn't", &"zoo"], ["Hill Cemetery", &"hill_cemetery"]]:
		var at: Array = _named(grounds, wanted[0])["at"]
		var ring: PackedVector2Array = built.grounds_game[wanted[1]]
		assert_true(MapGeo.point_in_polygon(Vector2(at[0], at[1]), ring), wanted[0])
		assert_gt(MapGeo.distance_to_polyline(Vector2(at[0], at[1]), ring), 10.0, wanted[0])

func test_the_page_holds_each_landmark_with_its_place_and_footprint() -> void:
	assert_eq(_data["landmarks"].size(), 2)
	for wanted: Array in [["Bony Melon", &"bank_tower", [40.0, 30.0]], ["The Old Gate", &"zoo", [8.0, 6.0]]]:
		var landmark := _named(_data["landmarks"], wanted[0])
		assert_almost_eq(Vector2(landmark["at"][0], landmark["at"][1]), _small.landmarks_game[wanted[1]], Vector2(0.1, 0.1))
		assert_eq(landmark["footprint"], wanted[2])

func test_a_trail_is_on_the_page_and_no_drive_takes_it() -> void:
	_add_trail()
	var built := _built()
	var data := _data_of(_write(built, [], "trail.html"))
	var trail := _named(data["roads"], "River Trail")
	assert_eq(trail["kind"], "trail")
	assert_eq([trail["spans"][0]["kind"], trail["spans"][0]["name"]], ["bridge", "Trail Bridge"])
	assert_lt(_farthest_off(built.roads.roads[6].line, _line(trail["line"])), 1.0)
	assert_false(data["pieces"].any(func(piece: Array) -> bool: return data["roads"][piece[0]]["kind"] == "trail"))

func test_a_landmark_is_given_as_it_is_built_with_its_length_its_width_and_its_bearing() -> void:
	for bearing: float in [77.0, 166.0, 340.0]:
		_files["landmarks"][0].merge({"kind": "stadium", "footprint_m": [40.0, 30.0], "bearing_deg": bearing}, true)
		var landmark: Dictionary = _data_of(_write(_built(), [], "aslant.html"))["landmarks"][0]
		assert_eq([landmark["kind"], landmark["footprint"], landmark["bearing"]], ["stadium", [40.0, 30.0], bearing])
	assert_eq(_named(_data["landmarks"], "The Old Gate")["bearing"], 90.0, "one that gives no bearing has its length from west to east")

func test_the_page_is_told_what_is_named_first() -> void:
	_files["landmarks"][0]["named_first"] = true
	_files["grounds"][0]["named_first"] = true
	var data := _data_of(_write(_built(), [], "first.html"))
	for list: String in ["landmarks", "grounds"]:
		assert_eq(data[list].filter(func(thing: Dictionary) -> bool: return thing["named_first"]).map(func(thing: Dictionary) -> String: return thing["name"]),
			["Bony Melon" if list == "landmarks" else "Highland Park"])

func test_the_page_holds_no_more_of_a_ground_or_a_landmark_than_it_shows() -> void:
	for ground: Dictionary in _data["grounds"]:
		assert_eq(ground.keys(), ["at", "has_woods", "kind", "name", "named_first", "open", "rings"])
	for landmark: Dictionary in _data["landmarks"]:
		assert_eq(landmark.keys(), ["at", "bearing", "footprint", "kind", "name", "named_first"])
	for word: String in ["amusement_park", "bank_tower", "hill_cemetery", "hilltop_reservoir", "made up", "made-up"]:
		assert_false(_page.contains(word), word)

## The open ground of a park of the page, whose rings may be holes in one another.
func _is_open(ground: Dictionary, at: Vector2) -> bool:
	return ground["open"].filter(func(ring: Array) -> bool: return MapGeo.point_in_polygon(at, _line(ring))).size() % 2 == 1

func test_the_page_rounds_open_ground_by_the_squares_the_map_makes_it_of() -> void:
	assert_true(_page.contains("const COVER_SQUARE = %d;" % int(MapCover.CELL_M)))

func test_the_page_holds_the_open_ground_of_a_park_as_the_map_has_it_with_the_woods_inside_it() -> void:
	_files["grounds"][0]["cover"] = "mixed"
	var built := _built(true)
	var outline := _small.grounds_game[&"highland_park"] as PackedVector2Array
	var middle := outline[0].lerp(outline[2], 0.5).snapped(Vector2(20.0, 20.0))
	var patch := PackedVector2Array()
	var hole := PackedVector2Array()
	for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1), Vector2(-1, -1)]:
		patch.append(middle + corner * 60.0)
		hole.append(middle + corner * 20.0)
	hole.reverse()
	built.open_ground[&"highland_park"].assign([patch, hole])
	var grounds: Array = _data_of(_write(built, [], "cover.html"))["grounds"]
	var park := _named(grounds, "Highland Park")
	assert_true(park["has_woods"])
	assert_eq(park["open"].map(_line), [patch, hole], "and neither is turned round")
	assert_true(_is_open(park, middle + Vector2(40.0, 0.0)))
	assert_false(_is_open(park, middle), "woods in an open patch")
	for ground: Dictionary in grounds:
		if ground["kind"] != "park":
			assert_eq([ground["has_woods"], ground["open"]], [false, []], ground["name"])

func test_a_park_that_is_open_all_over_has_no_woods() -> void:
	var park := _named(_data["grounds"], "Highland Park")
	assert_false(park["has_woods"])
	assert_gt(park["open"].size(), 0)

## The small map with a side street of each kind, made up.
func _with_streets() -> BuiltMap:
	var built := _built()
	built.streets = MapStreets.new()
	for wanted: Array in [[&"st:the_hill:1", &"local", "", [Vector2(100, 100), Vector2(150, 100.2), Vector2(200, 100)]], [&"pin:Try St", &"local", "Try Street", [Vector2(100, 140), Vector2(180, 190)]],
			[&"steps:the_hill:1", &"steps", "", [Vector2(100, 100), Vector2(100, 140)]], [&"path:highland_park:1", &"path", "", [Vector2(10, 10), Vector2(20, 60), Vector2(70, 80)]]]:
		var street := MapStreets.Street.new()
		street.id = wanted[0]
		street.kind = wanted[1]
		street.name = wanted[2]
		street.area = &"the_hill"
		street.line = PackedVector2Array(wanted[3])
		street.heights.resize(street.line.size())
		built.streets.streets.append(street)
	built.streets.left_out.append({"id": &"pin:Lost St", "name": "Lost Street", "area": &"the_hill", "why": "no room", "what": &"pin"})
	built.streets.changed.append({"id": &"pin:Try St", "name": "Try Street", "area": &"the_hill", "what": "cut short", "is_part": true})
	return built

func test_the_page_holds_each_side_street_with_its_kind_its_line_and_the_name_it_has() -> void:
	var built := _with_streets()
	var page := _write(built, [], "streets.html")
	var streets: Array = _data_of(page)["streets"]
	assert_eq(streets.map(func(street: Dictionary) -> String: return street["kind"]), ["local", "local", "steps", "path"])
	assert_eq(streets.map(func(street: Dictionary) -> Array: return street.keys()), [["kind", "line"], ["kind", "line", "name"], ["kind", "line"], ["kind", "line"]])
	assert_eq(streets[1]["name"], "Try Street")
	for i in streets.size():
		assert_lt(_farthest_off(built.streets.streets[i].line, _line(streets[i]["line"])), 1.0)
	assert_eq(_line(streets[0]["line"]).size(), 2, "a point that makes no difference to the eye is left out")
	for word: String in ["st:the_hill", "pin:", "steps:", "path:", "Lost Street", "no room", "cut short"]:
		assert_false(_data_text(page).contains(word), word)

func test_side_streets_are_no_roads_of_the_page_and_change_no_drive() -> void:
	var data := _data_of(_write(_with_streets(), [], "streets.html"))
	var without := _data_of(_write(_built(), [], "no_streets.html"))
	assert_eq(without["streets"], [], "a map built without them has none")
	for part: String in ["roads", "drives", "pieces", "places", "targets"]:
		assert_eq(data[part], without[part], part)

func test_a_road_is_no_more_than_a_metre_from_its_line() -> void:
	for i in _data["roads"].size():
		var road := _small.roads.roads[i]
		var line := _line(_data["roads"][i]["line"])
		assert_eq(_data["roads"][i]["kind"], str(road.kind))
		assert_lt(_farthest_off(road.line, line), 1.0, str(road.id))
		assert_lt(line.size(), road.line.size())
		assert_eq(line.size(), _data["roads"][i]["steps"].size())

# --- Heights ---

func test_the_shading_is_an_image_of_the_height_grid_with_a_node_at_the_middle_of_each_pixel() -> void:
	var shade: Dictionary = _data["shade"]
	assert_true(shade["image"].begins_with("data:image/png;base64,"))
	var image := Image.new()
	assert_eq(image.load_png_from_buffer(Marshalls.base64_to_raw(shade["image"].get_slice(",", 1))), OK)
	assert_eq(image.get_size(), Vector2i(_small.heights.cols, _small.heights.rows))
	assert_almost_eq(float(shade["x"]), _small.heights.corner().x - 10.0, 0.1)
	assert_almost_eq(float(shade["y"]), _small.heights.corner().y - 10.0, 0.1)
	assert_eq([shade["width"], shade["height"]], [image.get_width() * 20.0, image.get_height() * 20.0])

func test_contours_run_every_10_m_at_their_height() -> void:
	var levels: Array = _data["contours"].map(func(c: Dictionary) -> float: return c["height"])
	assert_gt(levels.size(), 3)
	for i in levels.size():
		assert_eq(levels[i], 10.0 * (i + 1))
	var looked_at := 0
	for contour: Dictionary in _data["contours"]:
		for packed: Array in contour["lines"]:
			for p in _line(packed):
				if _is_far_from_water(p):
					assert_almost_eq(_small.heights.height_at(p), float(contour["height"]), 0.5, str(p))
					looked_at += 1
	assert_gt(looked_at, 100)

## Whether no node within two cells is flattened for the water, so that the drawn ground is the true one.
func _is_far_from_water(p: Vector2) -> bool:
	for x: float in [-60.0, 0.0, 60.0]:
		for y: float in [-60.0, 0.0, 60.0]:
			if _small.heights.height_at(p + Vector2(x, y)) < 0.5:
				return false
	return true

func test_contours_of_a_cone_are_closed_rings_and_of_a_saddle_do_not_cross() -> void:
	var cone := PackedFloat32Array()
	for row in 21:
		for col in 21:
			cone.append(35.0 - 4.0 * Vector2(col - 10, row - 10).length())
	var contours := MapRelief.contours(cone, 21, 21, 10.0, Vector2(100.0, 200.0))
	assert_eq(contours.keys(), [10.0, 20.0, 30.0])
	for height: float in contours:
		assert_eq(contours[height].size(), 1)
		var ring: PackedVector2Array = contours[height][0]
		assert_eq(ring[0], ring[ring.size() - 1])
		for p in ring:
			assert_almost_eq(p.distance_to(Vector2(300.0, 400.0)), (35.0 - height) * 5.0, 2.0)
	# Two high corners across from each other. With a high middle the lines cut off the low corners, and with a
	# low middle the high ones.
	for case: Array in [[19.0, Vector2(20.0, 0.0)], [15.0, Vector2.ZERO]]:
		var saddle := MapRelief.contours(PackedFloat32Array([case[0], 4.0, 4.0, case[0]]), 2, 2, 10.0, Vector2.ZERO)
		assert_eq(saddle.keys(), [10.0])
		assert_eq(saddle[10.0].size(), 2)
		var cut_off: Array = saddle[10.0].map(func(line: PackedVector2Array) -> bool:
			return maxf(line[0].distance_to(case[1]), line[1].distance_to(case[1])) < 20.0)
		assert_eq(cut_off.count(true), 1, str(saddle))

func test_the_drawn_ground_runs_on_to_the_shore() -> void:
	# The height field reads 0 up to a cell inland, which would draw a cliff along every bank.
	var ground := MapRelief.ground_to_draw(PackedFloat32Array([30.0, 30.0, 0.0, 0.0, 0.0, 0.0]), 6, 1)
	assert_eq(ground, PackedFloat32Array([30.0, 30.0, 30.0, 30.0, 0.0, 0.0]))

# --- Drives ---

func test_the_embedded_time_between_two_places_equals_the_road_graph_s() -> void:
	for pair: Array in [["downtown_centre", "highland_park_entrance"], ["southview_centre", "downtown_centre"], ["the_hill_centre", "southview_centre"]]:
		var names := pair.map(func(id: String) -> String: return _small.data.anchors[StringName(id)]["name"])
		var drive: Array = _drive(_data, names[0], names[1])
		assert_almost_eq(float(drive[0]), _small.roads.drive_time(pair[0], pair[1]), 0.1)
		assert_almost_eq(float(drive[1]), _small.roads.route_length(pair[0], pair[1]) / 58.34, 0.1)

func test_a_drive_takes_as_long_either_way() -> void:
	# The page holds each pair once.
	var stops := _small.data.anchors.keys().filter(func(id: StringName) -> bool: return _small.data.anchors[id]["routable"])
	for a: StringName in stops:
		for b: StringName in stops:
			var there := _small.roads.drive_time(a, b)
			assert_true(there == _small.roads.drive_time(b, a) or absf(there - _small.roads.drive_time(b, a)) < 0.01, "%s %s" % [a, b])

func test_the_drawn_route_is_the_road_graph_s() -> void:
	for pair: Array in [["downtown_centre", "highland_park_entrance"], ["downtown_centre", "southview_centre"], ["the_hill_centre", "southview_centre"]]:
		var names := pair.map(func(id: String) -> String: return _small.data.anchors[StringName(id)]["name"])
		var drawn := _drawn_route(_data, _drive(_data, names[0], names[1]))
		var route := _small.roads.route(pair[0], pair[1])
		assert_lt(_farthest_off(route, drawn), 1.1)
		assert_lt(_farthest_off(drawn, route), 1.1)
		assert_almost_eq(drawn[0], route[0], Vector2(1.1, 1.1))
		assert_almost_eq(drawn[drawn.size() - 1], route[route.size() - 1], Vector2(1.1, 1.1))

func test_a_pair_with_no_route_is_embedded_as_no_route() -> void:
	assert_null(_drive(_data, "Downtown", "The Overlook"))
	assert_false(_named(_data["places"], "The Overlook")["is_by_road"], "no road is near it")
	assert_true(_named(_data["places"], "Downtown")["is_by_road"])

# --- The drives with a time to hit ---

## The small map with a target of every sort: by some roads and by any, met and not, and one with no way.
func _with_targets() -> BuiltMap:
	_files["map"]["targets"] = [
		{"from": "downtown_centre", "to": "highland_park_entrance", "kinds": ["main"], "about_s": 180.0, "max_s": 240.0},
		{"from": "southview_centre", "to": "downtown_centre", "min_s": 240.0, "max_s": 360.0},
		{"from": "downtown_centre", "to": "southview_centre", "kinds": ["main", "boulevard"], "max_s": 90.0},
		{"from": "the_hill_centre", "to": "highland_park_centre", "min_s": 60.0},
	]
	return _built()

func test_a_target_is_embedded_with_its_own_way_and_time() -> void:
	var built := _with_targets()
	var data := _data_of(_write(built, [], "targets.html"))
	assert_eq(data["targets"].size(), 4)
	for i in [0, 1, 3]:
		var asked := built.data.targets[i]
		var target: Dictionary = data["targets"][i]
		assert_eq(data["places"][target["from"]]["name"], built.data.anchors[asked["from"]]["name"])
		assert_eq(data["places"][target["to"]]["name"], built.data.anchors[asked["to"]]["name"])
		assert_almost_eq(float(target["drive"][0]), built.roads.drive_time(asked["from"], asked["to"], asked["kinds"]), 0.1)
		assert_almost_eq(float(target["drive"][1]), built.roads.route_length(asked["from"], asked["to"], asked["kinds"]) / 58.34, 0.1)
		var drawn := _drawn_route(data, target["drive"])
		var route := built.roads.route(asked["from"], asked["to"], asked["kinds"])
		assert_lt(_farthest_off(route, drawn), 1.1)
		assert_lt(_farthest_off(drawn, route), 1.1)
		assert_almost_eq(drawn[0], route[0], Vector2(1.1, 1.1), "it starts where the drive does")
	var quickest: Array = _drive(data, "Downtown", "Highland Park entrance")
	assert_gt(data["targets"][0]["drive"][0], quickest[0] + 60.0, "main streets only is the slower way")

## A place that a drive of the list runs from or to is marked, and the page names every such place
## however far out the map is zoomed: the airport is a dot without a name otherwise.
func test_a_place_a_target_runs_between_is_marked_and_named_at_every_zoom() -> void:
	var built := _with_targets()
	var data := _data_of(_write(built, [], "targets.html"))
	var ids := built.data.anchors.keys()
	var marked := 0
	for i in ids.size():
		var is_end: bool = built.data.targets.any(func(t: Dictionary) -> bool: return ids[i] in [t["from"], t["to"]])
		assert_eq(data["places"][i].get("ends_drive"), is_end, str(ids[i]))
		marked += int(is_end)
	assert_eq(marked, 5)
	# They are laid together with the full neighborhoods and before every other name, at any zoom; the rest of
	# the places only close in. tools/mappage/try_page.mjs looks at what is laid.
	var first := _page.find("const ends = data.places.filter((place) => place.ends_drive);")
	assert_gt(first, 0, "the page picks them out")
	assert_between(_page.find("names.forEach((k, n) => {"), first, _page.find("if (layers.rivers) {", first), "and names them before the rest")

func test_a_target_with_no_way_is_embedded_as_no_way() -> void:
	assert_null(_data_of(_write(_with_targets(), [], "targets.html"))["targets"][2]["drive"])

func test_a_target_says_in_words_what_was_asked_and_by_which_roads() -> void:
	var targets: Array = _data_of(_write(_with_targets(), [], "targets.html"))["targets"]
	assert_eq(targets.map(func(t: Dictionary) -> String: return t["asked"]),
		["about 3 minutes, and never more than 4 minutes", "4 to 6 minutes", "1 min 30 s or less", "1 minute or more"])
	assert_eq(targets.map(func(t: Dictionary) -> String: return t["by"]), ["by main streets only", "", "by main streets and boulevards only", ""])

func test_the_target_drives_have_a_place_in_the_panel_above_the_checks() -> void:
	for id: String in ["targets", "targets-list", "drive-limited"]:
		assert_eq(_page.count("id=\"%s\"" % id), 1, id)
	assert_string_contains(_page, "Drives I aimed for")
	assert_lt(_page.find("id=\"targets\""), _page.find("id=\"checks-sum\""))

# --- Text from the map file ---

func test_text_from_the_map_file_cannot_end_the_script_or_become_markup() -> void:
	_files["areas"][0]["name"] = HOSTILE
	_files["roads"][0]["name"] = HOSTILE
	_files["rivers"][0]["name"] = HOSTILE
	_files["map"]["links"][0]["name"] = HOSTILE
	_files["map"]["anchors"][1]["name"] = HOSTILE
	_files["grounds"][0]["name"] = HOSTILE
	_files["landmarks"][1]["name"] = HOSTILE
	_add_trail(HOSTILE)
	var built := _with_streets()
	built.streets.streets[1].name = HOSTILE
	var checks: Array[Dictionary] = [_result(&"slopes", "fail", ["main_st: " + HOSTILE, "x: a. Listed as an exception: " + HOSTILE], ["main_st: " + HOSTILE])]
	var page := _write(built, checks, "hostile.html")
	assert_eq(page.count("</script>"), 2)
	for word: String in ["<b>", "</b>", "\u2028", "{{style}}"]:
		assert_false(page.contains(word), word)
	assert_eq(page.count("<!--"), 0)
	var text := _data_text(page)
	for sign: String in ["<", ">", "&"]:
		assert_false(text.contains(sign), sign)
	var data := _data_of(page)
	assert_eq(data["areas"][0]["name"], HOSTILE, "and it reads as it was written")
	assert_eq(data["roads"][0]["name"], HOSTILE)
	assert_eq(data["roads"][6]["name"], HOSTILE)
	assert_eq(_named(data["grounds"], HOSTILE)["kind"], "park")
	assert_eq(data["landmarks"][1]["name"], HOSTILE)
	assert_eq(data["streets"][1]["name"], HOSTILE)
	assert_eq(data["checks"]["wrong"][0]["entries"][0]["text"], HOSTILE)

func test_a_date_is_text_too() -> void:
	assert_eq(MapDrawing.write_html(_small, [], DIR + "/date.html", 1, "<b>today</b>"), OK)
	assert_false(FileAccess.get_file_as_string(DIR + "/date.html").contains("<b>"))

func test_notes_are_written_as_text_not_markup() -> void:
	for word: String in ["innerHTML", "outerHTML", "insertAdjacentHTML", "document.write", "createContextualFragment", "eval("]:
		assert_false(_page.contains(word), word)
	assert_string_contains(_page, "textContent = note.text")

# --- The checks, in words ---

func test_failed_checks_are_listed_in_words() -> void:
	var checks: Array[Dictionary] = [
		_result(&"slopes", "fail", ["bridge_st: Bridge Street climbs at 12.0 % at (1328, -1113), near Highland Park, and may climb at 10 %",
			"main_st cut: Main Street is 7.0 m below the ground at (10, 20), and may be 6 m. Listed as an exception: the hill is steep there"],
			["main_st: Main Street stands on a bank by the river, 9.0 m above the ground at (10, 20)"]),
		_result(&"targets", "excepted", ["a > b: Downtown to The Hill takes 230.0 s, and must take about 180 s. Listed as an exception: room"]),
		_result(&"dry", "pass", []),
		_result(&"local_streets", "later", []),
	]
	var said: Dictionary = _data_of(_write(_small, checks, "checks.html"))["checks"]
	assert_eq(said["wrong"].size(), 1)
	assert_eq(said["wrong"][0]["title"], MapChecks.TITLES[&"slopes"])
	assert_eq(said["wrong"][0]["entries"].size(), 1)
	var wrong: Dictionary = said["wrong"][0]["entries"][0]
	assert_eq(wrong["text"], "Bridge Street climbs at 12.0 % in square S14, near Highland Park, and may climb at most 10 %")
	assert_eq(wrong["at"], [1328.0, -1113.0])
	assert_eq(said["accepted"].size(), 2)
	assert_eq(said["accepted"][0]["entries"][0]["text"], "Main Street is 7.0 m (23 ft) below the ground in square Q17, and may be at most 6 m (20 ft)")
	assert_eq(said["accepted"][0]["entries"][0]["reason"], "the hill is steep there")
	assert_eq(said["accepted"][1]["entries"][0]["reason"], "room")
	assert_null(said["accepted"][1]["entries"][0]["at"])
	assert_eq(said["notes"].size(), 1)
	assert_string_starts_with(said["notes"][0]["text"], "Main Street stands on")
	assert_eq(said["passed"], [MapChecks.TITLES[&"dry"]])
	assert_eq(said["later"], [MapChecks.TITLES[&"local_streets"]])

func test_every_finding_of_a_real_run_is_on_the_page() -> void:
	_files["roads"][3]["spans"] = []
	_files["map"]["required_places"].append({"name": "Nowhere", "level": "full"})
	_files["areas"][1]["members"] = ["nb:Upper Hill"]
	_files["map"]["exceptions"].append({"check": "dry", "entry": "main_st", "reason": "made up"})
	var built := _built()
	var checks := MapChecks.run(built, 1)
	var page := _write(built, checks, "wrong.html")
	var said: Dictionary = _data_of(page)["checks"]
	var texts: Array = []
	for group: Dictionary in said["wrong"]:
		for entry: Dictionary in group["entries"]:
			texts.append(entry["text"])
	var expected := 0
	for check in checks:
		expected += check["entries"].size()
	assert_eq(texts.size(), expected)
	assert_has(texts, "Nowhere: there is no area of that name, and there must be one marked full")
	for text: String in texts:
		assert_eq(text.left(1), text.left(1).to_upper(), text)
		for word: String in [" at (", "nb:", "downtown_centre", "bridge_st"]:
			assert_false(text.contains(word), text)
	assert_false(page.contains("Lower Hill"), "a name of the reference table alone")
	assert_true(texts.any(func(text: String) -> bool: return text.begins_with("A city neighborhood is in no area")), str(texts))
	assert_true(texts.any(func(text: String) -> bool: return text.begins_with("An exception listed under \"" + MapChecks.TITLES[&"dry"])), str(texts))

func test_times_and_lengths_are_in_the_units_of_the_card_and_of_the_owner() -> void:
	var said := {
		"A to B takes 210.0 s, and must take 240 to 360 s": "A to B takes 3 min 30 s, and must take 4 to 6 min",
		"must take about 180 s (144 to 216 s)": "Must take about 3 min (2 min 24 s to 3 min 36 s)",
		"takes 59.6 s, and must take 40 to 50 s": "Takes 1 min, and must take 40 to 50 s",
		"it is 22.9 m below the ground, and may be 10 m": "It is 22.9 m (75 ft) below the ground, and may be at most 10 m (33 ft)",
		"Fawn is 7233 m from the Point, and may be 7000 m": "Fawn is 7233 m (4.5 mi) from the Point, and may be at most 7000 m (4.3 mi)",
		"no road is within 999.9 m or 1000 m or 1.5 m": "No road is within 999.9 m (3281 ft) or 1000 m (0.6 mi) or 1.5 m (4.9 ft)",
		"it climbs at 12.0 %, over 3 main streets": "It climbs at 12.0 %, over 3 main streets",
		"a cut of 12 m (39 ft)": "A cut of 12 m (39 ft)",
		# Feet to the whole foot would say that they are the same.
		"it is 6.1 m below the ground, not 6 m": "It is 6.1 m (20.0 ft) below the ground, not 6 m (19.7 ft)",
	}
	for text: String in said:
		var checks: Array[Dictionary] = [_result(&"slopes", "fail", ["key: " + text, "key: x. Listed as an exception: " + text], ["key: " + text])]
		var words := MapPageChecks.in_words(checks)
		assert_eq(words["wrong"][0]["entries"][0]["text"], said[text])
		assert_eq(words["notes"][0]["text"], said[text])
		var reason: String = words["accepted"][0]["entries"][0]["reason"]
		assert_eq(reason.to_lower(), said[text].to_lower().replace("may be at most", "may be"), "and so in a reason, in its own words")

func test_the_legend_gives_feet_too() -> void:
	assert_string_contains(_page, "every 10 m (33 ft) of height")
	assert_string_contains(_page, "every 50 m (164 ft)")
	assert_string_contains(_page, "500 m (1640 ft)")

func test_the_legend_says_in_plain_words_what_the_new_marks_are() -> void:
	for wanted: Array in [["park", "Park: open ground"], ["woods", "Park: woods"], ["zoo", "Zoo"], ["cemetery", "Cemetery"], ["basin", "Lake or reservoir"],
			["church", "Church"], ["court", "Tennis court"], ["sand_court", "Sand volleyball court"], ["stadium", "Stadium or arena"], ["trail", "Bike trail. Cars cannot use it."],
			["trailhead", "Parking where a bike trail starts"], ["street", "Side street. The drive times do not use it."],
			["steps", "City steps, for walking"], ["path", "Park path, for walking and bikes"]]:
		var found := RegEx.create_from_string("<li data-kind=\"%s\">.*</svg>(.*)</li>" % wanted[0]).search_all(_page)
		assert_eq(found.size(), 1, wanted[0])
		if found.size() == 1:
			assert_eq(found[0].get_string(1), wanted[1])
	assert_string_contains(_page, "id=\"layer-parks\" checked> Parks and landmarks<")
	assert_string_contains(_page, "id=\"layer-trails\" checked> Bike trails and their parking<")
	assert_string_contains(_page, "id=\"layer-streets\" checked> Side streets<")
	assert_string_contains(_page, "id=\"layer-foot_ways\" checked> City steps and park paths<")

func test_the_legend_says_when_contours_show() -> void:
	assert_string_contains(_page, "every 50 m (164 ft). Zoom in to see them.</li>")

## What the page says of the first thing found by one check of this map.
func _first_said(built: BuiltMap, id: StringName) -> String:
	var checks: Array[Dictionary] = MapChecks.run(built, 1).filter(func(check: Dictionary) -> bool: return check["id"] == id)
	var said := MapPageChecks.in_words(checks, built.data)
	var groups: Array = said["wrong"] + said["accepted"]
	assert_false(groups.is_empty(), "%s finds something" % id)
	return "" if groups.is_empty() else groups[0]["entries"][0]["text"]

func test_a_drive_takes_as_long_in_the_checks_as_on_the_card() -> void:
	# A tenth of a second, as the checks round it, can tip a drive over to the next whole second.
	var built := _built()
	var seconds := built.roads.drive_time(&"downtown_centre", &"highland_park_entrance", [&"main"] as Array[StringName])
	built.data.targets.assign([{"from": &"downtown_centre", "to": &"highland_park_entrance", "kinds": [&"main"] as Array[StringName], "max_s": 60.0}])
	assert_string_contains(_first_said(built, &"targets"), "takes %s, and must take 1 min or less" % MapPageWords.time(seconds))
	var checks: Array[Dictionary] = [_result(&"targets", "fail", ["a > b: A to B takes 209.5 s, and must take 240 s or more"])]
	checks[0]["figures"] = [{"figure": 209.46, "unit": "s", "is_high": false}]
	assert_eq(MapPageChecks.in_words(checks)["wrong"][0]["entries"][0]["text"], "A to B takes 3 min 29 s, and must take 4 min or more")

func test_a_failure_never_seems_to_be_right_by_rounding() -> void:
	var said := {
		"takes 240.4 s, and must never take more than 240 s": [240.4, "s", true, "Takes just over 4 min, and must never take more than 4 min"],
		"takes 240.0 s, and must never take more than 240 s": [240.004, "s", true, "Takes just over 4 min, and must never take more than 4 min"],
		"takes 239.7 s, and must take 240 to 360 s": [239.7, "s", false, "Takes just under 4 min, and must take 4 to 6 min"],
		"takes 241.0 s, and must never take more than 240 s": [241.0, "s", true, "Takes 4 min 1 s, and must never take more than 4 min"],
		"X is 6.0 m below the ground at (0, 0), and may be 6 m": [6.02, "m", true, "X is just over 6.0 m (20 ft) below the ground in square Q17, and may be at most 6 m (20 ft)"],
		"X is 7000 m from the Point at (0, 0), and may be 7000 m": [7000.3, "m", true, "X is just over 7000 m (4.3 mi) from the Point in square Q17, and may be at most 7000 m (4.3 mi)"],
		"X runs 400 m inside Y or along its edge, and must run 400 m": [399.7, "m", false, "X runs just under 400 m (1312 ft) inside Y or along its edge, and must run at least 400 m (1312 ft)"],
		"X climbs at 10.0 %, and may climb at 10 %": [10.02, "%", true, "X climbs at just over 10.0 %, and may climb at most 10 %"],
		"X is 6.1 m below, and may be 6 m": [6.12, "m", true, "X is 6.1 m (20.0 ft) below, and may be at most 6 m (19.7 ft)"],
		"X runs 0 m inside Y": [0.0, "m", false, "X runs 0 m (0 ft) inside Y"],
		"X: 10.0 degrees off, where 10 is the limit": [10.03, "degrees", true, "X: just over 10.0 degrees off, and may be at most 10 degrees"],
		"X and Y are 41 m apart on the map, where 30 m is the limit": [41.0, "m", true, "X and Y are 41 m (135 ft) apart on the map, and may be at most 30 m (98 ft)"],
	}
	for text: String in said:
		var checks: Array[Dictionary] = [_result(&"slopes", "fail", ["key: " + text])]
		checks[0]["figures"] = [{"figure": said[text][0], "unit": said[text][1], "is_high": said[text][2]}]
		assert_eq(MapPageChecks.in_words(checks)["wrong"][0]["entries"][0]["text"], said[text][3])

func test_the_checks_give_the_figure_behind_each_entry() -> void:
	_files["map"]["targets"] = [{"from": "downtown_centre", "to": "highland_park_entrance", "kinds": ["main"], "max_s": 60.0},
		{"from": "downtown_centre", "to": "the_overlook", "max_s": 60.0}]
	var built := _built()
	for check in MapChecks.run(built, 1):
		if check["id"] == &"targets":
			assert_eq(check["entries"].size(), 2)
			assert_eq(check["figures"].size(), 2)
			assert_eq(check["figures"][0]["figure"], built.roads.drive_time(&"downtown_centre", &"highland_park_entrance", [&"main"] as Array[StringName]))
			assert_eq([check["figures"][0]["unit"], check["figures"][0]["is_high"], check["figures"][1]], ["s", true, null])

func test_nothing_the_builder_is_told_to_do_reaches_the_owner() -> void:
	# From real runs, so that a change in the words of the checks does not go unseen.
	var target := {"from": "downtown_centre", "to": "highland_park_entrance", "kinds": ["main"], "about_s": 120.0, "max_s": 240.0}
	_files["map"]["targets"] = [target]
	_files["map"]["exceptions"] = [{"check": "crossings", "entry": "main_st x bridge_st", "reason": "made up"}]
	assert_string_ends_with(_first_said(_built(), &"targets"), "It may take up to 4 min where a place needs the room")
	assert_string_ends_with(_first_said(_built(), &"well_formed"), "for Main Street and Bridge Street: it matches nothing that is wrong now. The reason it gave: made up")
	var key := "downtown_centre > highland_park_entrance"
	_files["map"]["exceptions"] = [{"check": "targets", "entry": key, "reason": "room"}]
	assert_string_ends_with(_first_said(_built(), &"targets"), "where a place needs the room", "an exception without a limit")
	_files["map"]["exceptions"][0]["limit"] = 170.0
	assert_string_ends_with(_first_said(_built(), &"targets"), "It was let stand as far as 2 min 50 s, and is past that now")
	for text: String in [LIMIT_WORDS, "a hand move has carried the Point 3.0 m from where the map starts, and it may shift 0.5 m: put an anchor without a move there"]:
		var checks: Array[Dictionary] = [_result(&"river_floor", "fail", ["key: " + text])]
		var said: String = MapPageChecks.in_words(checks)["wrong"][0]["entries"][0]["text"]
		for word: String in ["take the", "correct", "put an"]:
			assert_false(said.contains(word), said)

## The keys of round 4's checks, in plain words: two roads, a road with the place its bend is near, and an area.
func test_an_exception_of_round_4_names_its_roads_and_the_place_of_a_bend() -> void:
	var data := _built().data
	assert_eq(MapPageChecks._thing(&"roads_apart", "main_st x bridge_st", data), "Main Street and Bridge Street")
	assert_eq(MapPageChecks._thing(&"bends", "main_st, southview_centre", data), "Main Street, where it bends near Southview")
	assert_eq(MapPageChecks._thing(&"landmarks_each", "the_hill", data), "The Hill")
	assert_eq(MapPageChecks._thing(&"bends", "main_stret, southview_centre", data), "\"main_stret\", where it bends near Southview")

func test_an_unused_exception_says_which_it_is() -> void:
	var expected := {
		["slopes", "main_st"]: "Main Street",
		["slopes", "main_st cut"]: "Main Street, how deep it is cut or filled",
		["targets", "downtown_centre > southview_centre by main"]: "Downtown to Southview by main streets only",
		["touching", "downtown x the_hill"]: "Downtown and The Hill",
		["links_present", "south_bridge"]: "South Bridge",
		["reach", "road main_st"]: "the road Main Street",
		["reach", "anchor southview_centre"]: "the place Southview",
		["reach", "ground hill_cemetery"]: "the outline of Hill Cemetery",
		["landmarks_dry", "ground zoo"]: "the outline of Kennywouldn't",
		["landmarks_dry", "landmark zoo"]: "the landmark The Old Gate",
		["landmarks_dry", "landmark zoo roads"]: "the landmark The Old Gate, how near it is to a road",
		["river_floor", "the Point"]: "the Point",
		["dry", "main_stret"]: "\"main_stret\"",
		["places_present", "nb:Upper Hill"]: "a city neighborhood in The Hill",
		["places_present", "nb:Nowhere at All"]: "a city neighborhood",
	}
	for key: Array in expected:
		_files["map"]["exceptions"].append({"check": key[0], "entry": key[1], "reason": "reason of " + key[1].get_slice(":", 0)})
	var built := _built(true)    # slopes are not looked at without heights
	var texts: Array = []
	for group: Dictionary in MapPageChecks.in_words(MapChecks.run(built, 1), built.data)["wrong"]:
		if group["title"] == MapChecks.TITLES[&"well_formed"]:
			texts = group["entries"].map(func(entry: Dictionary) -> String: return entry["text"])
	assert_eq(texts.size(), expected.size())
	for key: Array in expected:
		var start := "An exception listed under \"%s\" for %s: " % [MapChecks.TITLES[StringName(key[0])], expected[key]]
		assert_true(texts.any(func(text: String) -> bool: return text.begins_with(start)), "%s: %s" % [start, texts])

func test_crossings_say_what_is_wrong_on_the_map() -> void:
	# From a real run, so that a change in the words of the check does not go unseen.
	_files["roads"][1]["joins"] = []    # Highland Avenue meets Main Street
	_files["roads"][5]["joins"].append({"with": "main_st"})    # Southview Road is nowhere near it
	_files["roads"][5]["passes"] = [{"with": "highland_ave", "how": "over"}]    # nor near this one
	_files["roads"].append({"id": "loop", "name": "Loop Road", "kind": "main", "source": "hand: made up", "lanes_each_way": 1,
		"points_real": [[39.965, -79.970], [39.965, -79.960], [39.970, -79.960], [39.970, -79.965], [39.960, -79.965]]})
	var texts: Array = []
	for group: Dictionary in MapPageChecks.in_words(MapChecks.run(_built(), 1))["wrong"]:
		if group["title"] == MapChecks.TITLES[&"crossings"]:
			texts = group["entries"].map(func(entry: Dictionary) -> String: return entry["text"])
	assert_eq(texts.size(), 4, str(texts))
	for words: String in [" meet in square", "Highland Avenue and Southview Road should pass one over the other, but they never come within 15 m (49 ft)", "the map file does not say whether they join or one passes over the other",
			"Main Street and Southview Road should join, but", "Loop Road meets itself in square"]:
		assert_true(texts.any(func(text: String) -> bool: return text.contains(words)), "%s: %s" % [words, texts])
	for text: String in texts:
		for word: String in ["declare", "split", "a pass"]:
			assert_false(text.contains(word), text)

func test_grid_squares_are_lettered_across_and_numbered_down() -> void:
	assert_eq(MapPageData.square(Vector2(-8000.0, -8000.0)), "A1")
	assert_eq(MapPageData.square(Vector2(-7500.0, -7501.0)), "B1")
	assert_eq(MapPageData.square(Vector2(0.0, 0.0)), "Q17")
	assert_eq(MapPageData.square(Vector2(4999.0, 7999.0)), "Z32")
	assert_eq(MapPageData.square(Vector2(5000.0, 0.0)), "AA17")
	assert_eq(MapPageData.square(Vector2(7999.0, 0.0)), "AF17")
	assert_eq(MapPageData.square(Vector2(8000.0, 0.0)), "")
	assert_eq(MapPageData.square(Vector2(0.0, -8001.0)), "")
	assert_eq(_data["grid"], {"from": -8000.0, "step": 500.0, "count": 32.0})
