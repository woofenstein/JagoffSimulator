extends GutTest
## The real map, as far as round 1 has put it into res://data/map: the ground (Task 10). The lists of places
## are written out here from the parent design's A5, and are not read from the file under test.

const DIR := "res://data/map"
const NAMES := "res://data/names.json"

const FULL: Array[String] = ["Downtown", "Strip District", "Lawrenceville", "Oakland", "Shadyside", "Squirrel Hill",
	"Bloomfield", "East Liberty", "North Shore", "Mexican War Streets", "Deutschtown", "Mount Washington",
	"South Side Flats", "Highland Park"]
## The recognizable neighborhoods A5 names; "and the rest" is held by the official list of the reference table.
const RECOGNIZABLE: Array[String] = ["The Hill District", "Uptown", "Polish Hill", "Garfield", "Friendship", "Troy Hill",
	"Greenfield", "Hazelwood", "Beechview", "Station Square"]
## McKnight Road is a corridor and not a municipality, so its area is Ross Township's and says both.
const SUBURBS: Array[String] = ["Dormont", "Mt. Lebanon", "Green Tree", "Robinson", "Monroeville", "Homestead",
	"West Mifflin", "McKnight Road (Ross Township)", "Millvale", "Sharpsburg", "Aspinwall"]
## The official neighborhoods behind the full neighborhoods that A5 calls by another name, or by one name for several.
const MEMBERS_OF: Dictionary = {
	"Downtown": ["nb:Central Business District"],
	"Lawrenceville": ["nb:Lower Lawrenceville", "nb:Central Lawrenceville", "nb:Upper Lawrenceville"],
	"Oakland": ["nb:North Oakland", "nb:Central Oakland", "nb:South Oakland", "nb:West Oakland"],
	"Squirrel Hill": ["nb:Squirrel Hill North", "nb:Squirrel Hill South"],
	"Mexican War Streets": ["nb:Central Northside"],
	"Deutschtown": ["nb:East Allegheny"],
	"Uptown": ["nb:Bluff"],
	"Station Square": ["nb:South Shore"],
	"McKnight Road (Ross Township)": ["mu:Ross"],
}
const GROUND_CHECKS: Array[StringName] = [&"well_formed", &"places_present", &"touching", &"no_folds", &"reach",
	&"river_floor", &"bearings", &"build_time"]
const LEVELS: Array[StringName] = [&"full", &"recognizable", &"suburb"]
const APART_M := 60.0

var _built: BuiltMap

func before_all() -> void:
	_built = MapBuild.build(DIR)

## False, with the test failed, when the map did not load: nothing else can then be looked at.
func _is_loaded() -> bool:
	if _built.data.errors.is_empty() and _built.warp != null:
		return true
	fail_test("the map file did not load: %s" % ", ".join(_built.data.errors.slice(0, 5)))
	return false

func _area_named(name: String) -> Dictionary:
	for area in _built.data.areas:
		if area["name"] == name:
			return area
	return {}

func test_the_map_file_loads_with_no_errors() -> void:
	assert_eq(_built.data.errors, PackedStringArray())
	assert_eq(_built.ref.errors, PackedStringArray())
	assert_gt(_built.data.areas.size(), 40, "areas")
	assert_eq(_built.data.rivers.size(), 3, "rivers")

func test_every_anchor_names_a_reference_row_or_a_reason() -> void:
	if not _is_loaded():
		return
	assert_gt(_built.data.anchors.size(), 40)
	for id: StringName in _built.data.anchors:
		var anchor: Dictionary = _built.data.anchors[id]
		var source: String = anchor["source"]
		if anchor["ref"] == &"hand":
			assert_true(source.begins_with("hand: ") and source.length() > 30, "%s is placed by hand and must say why: %s" % [id, source])
		else:
			assert_true(_built.ref.has(anchor["ref"]), "%s: %s is not in the reference" % [id, anchor["ref"]])
			assert_true(source.begins_with(str(anchor["ref"])), "%s: its source must begin with its reference row: %s" % [id, source])

func test_an_anchor_said_to_be_at_a_centroid_or_a_crossing_is_there() -> void:
	if not _is_loaded():
		return
	var looked_at := 0
	for id: StringName in _built.data.anchors:
		var anchor: Dictionary = _built.data.anchors[id]
		var source: String = anchor["source"]
		if source == "%s centroid" % anchor["ref"] or source == str(anchor["ref"]):
			looked_at += 1
			assert_lt(_built.data.real_of(id).distance_to(_built.ref.real(anchor["ref"])), 0.5, "%s is not at %s" % [id, anchor["ref"]])
	assert_gt(looked_at, 40)

## An anchor that is not at its row's centroid says where it stands in words that can be measured:
## "<its row>, D m from <a road row, or 'it'> and M m from the centroid of <a row> on a bearing of B degrees: why".
## That fixes the place to a couple of metres, so a slip in its latitude or longitude is caught, and
## an anchor that says nothing of the kind fails. The Point and the park entrance are held by tests of
## their own below.
func test_an_anchor_off_its_centroid_says_where_it_stands_and_stands_there() -> void:
	if not _is_loaded():
		return
	var statement := RegEx.create_from_string("^(?<row>[^,]+), (?<off>\\d+) m from (?<road>it|road:[a-z0-9-]+) and (?<far>\\d+) m from the centroid of (?<of>(nb|mu|lm):.+?) on a bearing of (?<bearing>\\d+\\.\\d\\d) degrees: \\S")
	var held: Array[StringName] = []
	for id: StringName in _built.data.anchors:
		var anchor: Dictionary = _built.data.anchors[id]
		var source: String = anchor["source"]
		if source == "%s centroid" % anchor["ref"] or id in [&"the_point", &"highland_park_entrance"]:
			continue
		var found := statement.search(source)
		assert_not_null(found, "%s is not at a centroid and does not say where it stands: %s" % [id, source])
		if found == null:
			continue
		var road := StringName(found.get_string("row") if found.get_string("road") == "it" else found.get_string("road"))
		var of := StringName(found.get_string("of"))
		assert_eq(found.get_string("row"), str(anchor["ref"]), "%s: the row it begins with is its ref" % id)
		assert_true(str(road).begins_with("road:") and _built.ref.has(road), "%s: %s is not a road of the reference" % [id, road])
		assert_true(_built.ref.has(of), "%s: %s is not in the reference" % [id, of])
		if not (_built.ref.has(road) and _built.ref.has(of)):
			continue
		var real := _built.data.real_of(id)
		var bearing := deg_to_rad(found.get_string("bearing").to_float())
		var said := _built.ref.real(of) + Vector2(sin(bearing), -cos(bearing)) * found.get_string("far").to_float()
		assert_lt(real.distance_to(said), 2.0, "%s is %.1f m from where its source says it stands" % [id, real.distance_to(said)])
		var off := MapGeo.distance_to_polyline(real, _built.ref.line_real(road))
		assert_almost_eq(off, found.get_string("off").to_float(), 1.0, "%s: metres from %s" % [id, road])
		if anchor["kind"] == &"centre":
			var area: Dictionary = {}
			for each in _built.data.areas:
				if each["centre"] == id:
					area = each
			assert_false(area.is_empty(), "%s is the centre of an area" % id)
			if area.is_empty():
				continue
			assert_eq(str(road), "road:" + str(area["main_street"]).replace("_", "-"), "%s stands by its area's main street" % id)
			assert_true(of in area["members"], "%s: %s is not a member of its area" % [id, of])
			# Near enough the main street for a drive to start there whatever the city factor is fitted to.
			assert_lt(off, 400.0, "%s: metres from its main street" % id)
		held.append(id)
	assert_eq(held.size(), 24, "23 centres and the airport: %s" % [held])
	assert_has(held, &"airport")
	assert_has(held, &"station_square_centre")
	assert_has(held, &"highland_park_centre")

func test_station_square_and_highland_park_have_their_centres_where_a_local_means() -> void:
	if not _is_loaded():
		return
	# Station Square is by the south end of the Smithfield Street Bridge, on Carson St.
	var bridge := _built.ref.line_real(&"road:smithfield-street-bridge")
	var south_end := bridge[0] if bridge[0].y > bridge[bridge.size() - 1].y else bridge[bridge.size() - 1]
	var square := _built.data.real_of(&"station_square_centre")
	assert_lt(square.distance_to(south_end), 30.0, "metres from the south end of the bridge")
	assert_lt(MapGeo.distance_to_polyline(square, _built.ref.line_real(&"road:carson-st")), 1.0, "metres from Carson St")
	assert_string_contains(_built.data.anchors[&"station_square_centre"]["source"], "Smithfield Street Bridge")
	# Highland Park's is on the avenue, 450 m short of the entrance, so that the two stand apart.
	var park := _built.data.real_of(&"highland_park_centre")
	assert_almost_eq(park.distance_to(_built.data.real_of(&"highland_park_entrance")), 450.0, 2.0)
	assert_lt(MapGeo.distance_to_polyline(park, _built.ref.line_real(&"road:north-highland-ave")), 1.0, "metres from North Highland Avenue")
	assert_string_contains(_built.data.anchors[&"highland_park_centre"]["source"], "450 m south of the park entrance")

func test_every_height_is_the_reference_height_at_its_anchor() -> void:
	if not _is_loaded():
		return
	for id: StringName in _built.data.anchors:
		var anchor: Dictionary = _built.data.anchors[id]
		assert_almost_eq(float(anchor["height_real_m"]), _built.ref.height_at(_built.data.real_of(id)), 0.6, str(id))

func test_the_fourteen_full_neighborhoods_are_full_areas() -> void:
	if not _is_loaded():
		return
	assert_eq(FULL.size(), 14)
	var full: Array[String] = []
	for area in _built.data.areas:
		if area["level"] == &"full":
			full.append(area["name"])
	var wanted := FULL.duplicate()
	wanted.sort()
	full.sort()
	assert_eq(full, wanted)

func test_every_recognizable_neighborhood_a5_names_is_an_area_of_its_own() -> void:
	if not _is_loaded():
		return
	for name in RECOGNIZABLE:
		assert_eq(_area_named(name).get("level"), &"recognizable", name)

func test_every_suburb_of_a5_is_an_area() -> void:
	if not _is_loaded():
		return
	for name in SUBURBS:
		var area := _area_named(name)
		assert_eq(area.get("level"), &"suburb", name)
		for member: StringName in area.get("members", []):
			assert_true(str(member).begins_with("mu:"), "%s: %s is not a municipality" % [name, member])
	for area in _built.data.areas:
		if area["level"] == &"suburb":
			assert_false(area["members"].is_empty(), "%s takes its outline from the table" % area["name"])

func test_an_area_a5_calls_by_another_name_holds_the_official_places() -> void:
	if not _is_loaded():
		return
	for name: String in MEMBERS_OF:
		var members: Array = _area_named(name).get("members", []).map(func(id: StringName) -> String: return str(id))
		members.sort()
		var wanted: Array = MEMBERS_OF[name].duplicate()
		wanted.sort()
		assert_eq(members, wanted, name)

func test_the_required_places_are_those_of_a5() -> void:
	if not _is_loaded():
		return
	var wanted: Array[String] = []
	for name in FULL:
		wanted.append("%s: full" % name)
	for name in RECOGNIZABLE:
		wanted.append("%s: recognizable" % name)
	for name in SUBURBS:
		wanted.append("%s: suburb" % name)
	var listed: Array[String] = []
	for place in _built.data.required_places:
		listed.append("%s: %s" % [place["name"], place["level"]])
	assert_eq(listed, wanted)

func test_every_official_neighborhood_is_in_exactly_one_area() -> void:
	if not _is_loaded():
		return
	var times := {}
	for area in _built.data.areas:
		for member: StringName in area["members"]:
			times[member] = times.get(member, 0) + 1
	var official := _built.ref.ids("nb:")
	assert_eq(official.size(), 90)
	for id in official:
		assert_eq(times.get(id, 0), 1, "%s is in this many areas" % id)
	for area in _built.data.areas:
		var is_suburb: bool = area["level"] == &"suburb"
		for member: StringName in area["members"]:
			assert_eq(str(member).begins_with("mu:"), is_suburb, "%s in %s" % [member, area["name"]])

func test_a_grouped_area_holds_only_neighborhoods_that_touch() -> void:
	if not _is_loaded():
		return
	var groups := 0
	for area in _built.data.areas:
		var members: Array[StringName] = area["members"]
		if members.size() < 2:
			continue
		groups += 1
		# Every member can be reached from the first through members that touch.
		var reached: Array[StringName] = [members[0]]
		var next := 0
		while next < reached.size():
			for other in _built.ref.touches(reached[next]):
				if members.has(other) and not reached.has(other):
					reached.append(other)
			next += 1
		assert_eq(reached.size(), members.size(), "%s: some of %s touch none of the others" % [area["name"], members])
	assert_gt(groups, 3)

func test_a_group_outside_a5_shows_every_member_in_its_name() -> void:
	if not _is_loaded():
		return
	for area in _built.data.areas:
		var name: String = area["name"]
		if area["members"].size() < 2 or FULL.has(name) or RECOGNIZABLE.has(name):
			continue
		for member: StringName in area["members"]:
			var official := str(member).trim_prefix("nb:")
			# "Homewood" shows Homewood North, South and West; "Point Breeze" shows Point Breeze North.
			var shown := name.contains(official) or official.begins_with(name + " ")
			assert_true(shown, "%s does not show %s" % [name, official])

func test_areas_are_listed_by_level_with_downtown_at_the_head() -> void:
	if not _is_loaded():
		return
	assert_eq(_built.data.areas[0]["id"], &"downtown")
	assert_eq(_built.data.areas[0]["name"], "Downtown")
	var last := 0
	for area in _built.data.areas:
		var level := LEVELS.find(area["level"])
		assert_gte(level, last, "%s is %s, and comes after an area of a later level" % [area["name"], area["level"]])
		last = level

func test_every_area_has_a_routable_centre_anchor_with_its_name() -> void:
	if not _is_loaded():
		return
	for area in _built.data.areas:
		var id := StringName("%s_centre" % area["id"])
		assert_eq(area["centre"], id)
		var anchor: Dictionary = _built.data.anchors.get(id, {})
		assert_eq(anchor.get("name"), area["name"], str(id))
		assert_eq(anchor.get("routable"), true, str(id))
		assert_eq(anchor.get("kind"), &"centre", str(id))

func test_a_centre_anchor_stands_in_its_own_area_and_on_dry_land() -> void:
	if not _is_loaded():
		return
	for area in _built.data.areas:
		var real := _built.data.real_of(area["centre"])
		assert_false(_built.ref.is_water(real), "%s is in a river" % area["centre"])
		var inside := false
		for member: StringName in area["members"]:
			inside = inside or MapGeo.point_in_polygon(real, _built.ref.line_real(member))
		assert_true(inside, "%s is outside %s" % [area["centre"], area["name"]])

func test_every_main_street_is_a_road_of_the_reference_table() -> void:
	if not _is_loaded():
		return
	for area in _built.data.areas:
		var row := StringName("road:" + str(area["main_street"]).replace("_", "-"))
		assert_true(_built.ref.has(row), "%s: its main street %s has no row %s" % [area["name"], area["main_street"], row])

func test_the_origin_is_on_a_river_bank() -> void:
	if not _is_loaded():
		return
	var nearest := INF
	for bank in _built.ref.banks_real():
		nearest = minf(nearest, MapGeo.distance_to_polyline(Vector2.ZERO, bank))
	assert_lt(nearest, 30.0, "metres from the origin to the nearest river bank")
	assert_almost_eq(_built.data.river_level_real, _built.ref.height_at(Vector2.ZERO), 0.6, "the river level is the reference height at the origin")

func test_an_anchor_without_a_move_stands_at_the_point() -> void:
	if not _is_loaded():
		return
	var anchor: Dictionary = _built.data.anchors.get(&"the_point", {})
	assert_eq(anchor.get("name"), "The Point")
	assert_eq(anchor.get("move"), {})
	assert_lt(_built.data.real_of(&"the_point").length(), 0.5)
	assert_lt(_built.anchors_game[&"the_point"].length(), 0.5)

func test_no_anchor_is_moved_by_hand() -> void:
	if not _is_loaded():
		return
	for id: StringName in _built.data.anchors:
		assert_eq(_built.data.anchors[id]["move"], {}, str(id))

func test_the_park_entrance_and_the_airport_are_anchors() -> void:
	if not _is_loaded():
		return
	var entrance: Dictionary = _built.data.anchors.get(&"highland_park_entrance", {})
	assert_eq(entrance.get("routable"), true)
	# Where the park meets its street: on the park's outline, and at the end of North Highland Avenue.
	var real := _built.data.real_of(&"highland_park_entrance")
	assert_lt(MapGeo.distance_to_polyline(real, _built.ref.line_real(&"lm:highland-park")), 60.0, "metres from the park's outline")
	var avenue := _built.ref.line_real(&"road:north-highland-ave")
	assert_lt(minf(real.distance_to(avenue[0]), real.distance_to(avenue[avenue.size() - 1])), 0.5, "metres from an end of North Highland Avenue")
	var airport: Dictionary = _built.data.anchors.get(&"airport", {})
	assert_eq(airport.get("ref"), &"lm:pittsburgh-international")
	assert_eq(airport.get("routable"), true)
	var field := _built.data.real_of(&"airport")
	assert_lt(MapGeo.distance_to_polyline(field, _built.ref.line_real(&"road:i-376")), 1.0, "the airport stands on the parkway, metres from it")
	assert_lt(MapGeo.distance_to_polyline(field, _built.ref.line_real(&"lm:pittsburgh-international")), 100.0, "metres from the airport's outline")

func test_routable_anchors_stand_apart() -> void:
	if not _is_loaded():
		return
	var ids: Array = _built.data.anchors.keys().filter(func(id: StringName) -> bool: return _built.data.anchors[id]["routable"])
	for i in ids.size():
		for j in range(i + 1, ids.size()):
			var apart: float = _built.anchors_game[ids[i]].distance_to(_built.anchors_game[ids[j]])
			assert_gte(apart, APART_M, "%s and %s are %.0f m apart" % [ids[i], ids[j], apart])

func test_the_three_rivers_are_named_by_their_reference_rows() -> void:
	if not _is_loaded():
		return
	var rivers := {}
	for river in _built.data.rivers:
		rivers[river["ref"]] = river["name"]
	assert_eq(rivers, {&"river:allegheny": "Allegheny River", &"river:monongahela": "Monongahela River", &"river:ohio": "Ohio River"})

func test_all_that_is_drawn_lies_inside_the_elevation_table() -> void:
	if not _is_loaded():
		return
	var about: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DIR + "/reference/heights.json"))
	var data := _built.data
	var north_west := MapGeo.to_real(about["north"], about["west"], data.origin_lat, data.origin_lon)
	var south_east := MapGeo.to_real(about["south"], about["east"], data.origin_lat, data.origin_lon)
	var table := Rect2(north_west, south_east - north_west)
	for id: StringName in data.anchors:
		assert_true(table.has_point(data.real_of(id)), "%s lies outside the elevation table" % id)
	for area in data.areas:
		var outside := 0
		for member: StringName in area["members"]:
			for p in _built.ref.line_real(member):
				outside += int(not table.has_point(p))
		assert_eq(outside, 0, "points of %s outside the elevation table" % area["name"])

func test_the_ground_checks_pass() -> void:
	if not _is_loaded():
		return
	var states := {}
	var entries := {}
	for result in MapChecks.run(_built, 1):
		states[result["id"]] = result["state"]
		entries[result["id"]] = result["entries"]
	for id in GROUND_CHECKS:
		assert_eq(states.get(id), "pass", "%s: %s" % [id, ", ".join(entries.get(id, PackedStringArray()).slice(0, 4))])

func test_nothing_is_excepted_or_asked_of_the_roads_yet() -> void:
	if not _is_loaded():
		return
	assert_eq(_built.data.exceptions, [] as Array[Dictionary])
	assert_eq(_built.data.height_edits, [] as Array[Dictionary])
	assert_eq(_built.data.roads, [] as Array[Dictionary])

func test_names_file_holds_the_two_owner_names() -> void:
	var names: Variant = JSON.parse_string(FileAccess.get_file_as_string(NAMES))
	assert_true(names is Array, "names.json is a list")
	if not names is Array:
		return
	var owner := {}
	var ids := {}
	for entry: Variant in names:
		assert_true(entry is Dictionary and entry.keys().size() == 4 and entry.has_all(["id", "real_kind", "name", "status"]), str(entry))
		if not (entry is Dictionary and entry.has_all(["id", "real_kind", "name", "status"])):
			continue
		assert_false(ids.has(entry["id"]), "the id %s is used twice" % entry["id"])
		ids[entry["id"]] = true
		assert_true(entry["status"] in ["owner", "candidate"], "%s: status %s" % [entry["id"], entry["status"]])
		for field: String in ["id", "real_kind", "name"]:
			assert_true(entry[field] is String and not entry[field].strip_edges().is_empty(), "%s: %s" % [entry["id"], field])
		if entry["status"] == "owner":
			owner[entry["name"]] = true
	assert_eq(owner, {"University of Picksburg": true, "Bony Melon": true})
	assert_gte(names.size(), 17, "A7 lists seventeen names")
