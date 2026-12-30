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
## The links A5 says must exist, by the names the page shows, and the roads it names in the same breath.
const A5_LINKS: Dictionary = {"Fort Pitt Tunnel": &"tunnel", "Liberty Tunnel": &"tunnel",
	"Duquesne Incline": &"incline", "Monongahela Incline": &"incline",
	"Sixth Street Bridge": &"bridge", "Seventh Street Bridge": &"bridge", "Ninth Street Bridge": &"bridge",
	"Smithfield Street Bridge": &"bridge", "Birmingham Bridge": &"bridge", "Hot Metal Bridge": &"bridge",
	"Highland Park Bridge": &"bridge"}
## The bridges that round 2 added to the list: the owner's round 1 note 5, and two known gaps.
const ROUND_2_LINKS: Dictionary = {"31st Street Bridge": &"bridge", "West End Bridge": &"bridge", "10th Street Bridge": &"bridge"}
## The bridge that round 4 added, for the owner's message with the round 3 notes: "Add the Panther Hollow bridge."
const ROUND_4_LINKS: Dictionary = {"Panther Hollow Bridge": &"bridge"}
## The bridges that carry the Great Allegheny Passage and no road, for the owner's round 1 note 7. They are spans of
## a trail, and no part of the owner's list of links.
const TRAIL_LINKS: Dictionary = {"Hot Metal Bridge (trail)": &"bridge", "Riverton Bridge": &"bridge"}
const A5_ROADS: Array[String] = ["Parkway East", "Route 28", "Bigelow Boulevard", "Fifth Avenue", "Forbes Avenue",
	"Penn Avenue", "Butler Street", "Carson Street"]
const CITY: Array[StringName] = [&"downtown_centre", &"highland_park_entrance"]
const APART_M := 60.0
const LINK_ENDS: Array[StringName] = [&"crossing", &"station"]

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
## their own below, and so are the ends of bridges, tunnels and inclines.
func test_an_anchor_off_its_centroid_says_where_it_stands_and_stands_there() -> void:
	if not _is_loaded():
		return
	var statement := RegEx.create_from_string("^(?<row>[^,]+), (?<off>\\d+) m from (?<road>it|road:[a-z0-9-]+) and (?<far>\\d+) m from the centroid of (?<of>(nb|mu|lm):.+?) on a bearing of (?<bearing>\\d+\\.\\d\\d) degrees: \\S")
	var held: Array[StringName] = []
	for id: StringName in _built.data.anchors:
		var anchor: Dictionary = _built.data.anchors[id]
		var source: String = anchor["source"]
		if source == "%s centroid" % anchor["ref"] or id in [&"the_point", &"highland_park_entrance"] or anchor["kind"] in LINK_ENDS:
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
	# 28 until round 4: the owner's round 3 note 3 carried Route 28 on to an end of its own.
	assert_eq(held.size(), 29, "26 centres, the airport, the north end of McKnight Road and Route 28's: %s" % [held])
	assert_has(held, &"route_28_north_end")
	assert_has(held, &"airport")
	assert_has(held, &"mcknight_road_north_end")
	assert_has(held, &"station_square_centre")
	assert_has(held, &"highland_park_centre")
	assert_has(held, &"lawrenceville_centre")
	assert_has(held, &"oakland_centre")
	assert_has(held, &"shadyside_centre")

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
		# Nothing was past 7 km until the owner's round 3 note 3 took Route 28 on to Tarentum, which is listed.
		assert_eq(states.get(id), "excepted" if id == &"reach" else "pass", "%s: %s" % [id, ", ".join(entries.get(id, PackedStringArray()).slice(0, 4))])

## The end of a bridge, the mouth of a tunnel and the station of an incline say where they stand:
## "<its row>, D m from it: the <which> end|mouth|station, <how it was found on a road row>".
## The end of a trail's own span, which no road row carries: "<its row>, D m from it: the <which> end of the trail's
## span, <how it was found on the river bank>".
func test_the_ends_of_bridges_tunnels_and_inclines_say_where_they_stand_and_stand_there() -> void:
	if not _is_loaded():
		return
	var statement := RegEx.create_from_string("^(?<row>wd:Q\\d+), (?<off>\\d+) m from it: the [a-z]+ (?<what>end|mouth|station), (?<how>.*?(?<road>road:[a-z0-9-]+).*)$")
	var level := RegEx.create_from_string("at (the )?(?<m>\\d+) m")
	var of_a_trail := RegEx.create_from_string("^(?<row>wd:Q\\d+), (?<off>\\d+) m from it: the [a-z]+ end of the trail's span, (?<how>.+)$")
	var held := 0
	for id: StringName in _built.data.anchors:
		var anchor: Dictionary = _built.data.anchors[id]
		if not anchor["kind"] in LINK_ENDS:
			continue
		assert_false(anchor["routable"], "%s is no place to drive to" % id)
		var on_a_trail := of_a_trail.search(anchor["source"])
		if on_a_trail != null:
			_assert_is_an_end_of_a_trail_s_span(id, on_a_trail)
			held += 1
			continue
		var found := statement.search(anchor["source"])
		assert_not_null(found, "%s does not say where it stands: %s" % [id, anchor["source"]])
		if found == null:
			continue
		var road := StringName(found.get_string("road"))
		assert_eq(found.get_string("row"), str(anchor["ref"]), "%s: the row it begins with is its ref" % id)
		assert_true(_built.ref.has(road), "%s: %s is not a road of the reference" % [id, road])
		if not (_built.ref.has(road) and _built.ref.has(anchor["ref"])):
			continue
		var real := _built.data.real_of(id)
		var point := _built.ref.real(anchor["ref"])
		var line := _built.ref.line_real(road)
		assert_almost_eq(real.distance_to(point), found.get_string("off").to_float(), 1.0, "%s: metres from %s" % [id, anchor["ref"]])
		assert_lt(MapGeo.distance_to_polyline(real, line), 1.0, "%s: metres from %s" % [id, road])
		var how := found.get_string("how")
		if how.contains("meets the river bank"):
			var from_shore := INF
			for shore: PackedVector2Array in _built.banks_game:
				from_shore = minf(from_shore, MapGeo.distance_to_polyline(_built.anchors_game[id], shore))
			assert_lt(from_shore, 1.0, "%s: metres from the shore" % id)
		elif how.contains("nearest the row's point"):
			assert_almost_eq(real.distance_to(point), MapGeo.distance_to_polyline(point, line), 1.0, "%s is the nearest place on %s" % [id, road])
		else:
			var said := level.search(how)
			assert_not_null(said, "%s: how it was found: %s" % [id, how])
			if said != null:
				assert_almost_eq(float(anchor["height_real_m"]), said.get_string("m").to_float(), 1.0, "%s: the height its source gives" % id)
				for other: StringName in _built.data.anchors:
					if other != id and _built.data.anchors[other]["name"] == anchor["name"]:
						assert_almost_eq(float(_built.data.anchors[other]["height_real_m"]), float(anchor["height_real_m"]), 1.0, "%s and %s stand level" % [id, other])
		held += 1
	assert_eq(held, 56, "two ends of 24 bridges and tunnels, of 2 inclines and of 2 spans of a trail")

## Such an end is the row's point as far off as its source says, stands on the river bank, and is an end of a span
## of a trail.
func _assert_is_an_end_of_a_trail_s_span(id: StringName, said: RegExMatch) -> void:
	var anchor: Dictionary = _built.data.anchors[id]
	assert_eq(said.get_string("row"), str(anchor["ref"]), "%s: the row it begins with is its ref" % id)
	if not _built.ref.has(anchor["ref"]):
		fail_test("%s: %s is not in the reference" % [id, anchor["ref"]])
		return
	var real := _built.data.real_of(id)
	assert_almost_eq(real.distance_to(_built.ref.real(anchor["ref"])), said.get_string("off").to_float(), 1.0, "%s: metres from %s" % [id, anchor["ref"]])
	var from_shore := INF
	for shore: PackedVector2Array in _built.banks_game:
		from_shore = minf(from_shore, MapGeo.distance_to_polyline(_built.anchors_game[id], shore))
	assert_lt(from_shore, 1.0, "%s: metres from the shore" % id)
	var is_an_end := false
	for road in _built.data.roads:
		for span: Dictionary in road["spans"]:
			for end: int in [span["from"], span["to"]]:
				is_an_end = is_an_end or (road["kind"] == &"trail" and real.distance_to(road["points_real"][end]) < 0.5)
	assert_true(is_an_end, "%s is an end of a span of a trail" % id)

## A bridge or a tunnel is a stretch of its road between the two anchors that bear its name.
func test_every_bridge_and_tunnel_runs_between_its_two_ends() -> void:
	if not _is_loaded():
		return
	assert_eq(_built.data.links.size(), 28, "24 bridges and tunnels, 2 inclines and 2 spans of a trail")
	for link in _built.data.links:
		var ends: Array = _built.data.anchors.keys().filter(func(id: StringName) -> bool:
			return _built.data.anchors[id]["name"] == link["name"] and _built.data.anchors[id]["kind"] in LINK_ENDS)
		assert_eq(ends.size(), 2, "%s has two ends" % link["name"])
		if ends.size() != 2:
			continue
		if link["kind"] == &"incline":
			assert_eq(link["road"], &"", "%s is no road" % link["name"])
			assert_eq(link["anchors"], ends as Array[StringName], link["name"])
			var climb: float = absf(_built.data.anchors[ends[0]]["height_real_m"] - _built.data.anchors[ends[1]]["height_real_m"])
			assert_gt(climb, 80.0, "%s climbs the hill" % link["name"])
			continue
		var roads := _built.data.roads.filter(func(road: Dictionary) -> bool: return road["id"] == link["road"])
		assert_eq(roads.size(), 1, "%s is on a road" % link["name"])
		if roads.size() != 1:
			continue
		var spans: Array = roads[0]["spans"].filter(func(span: Dictionary) -> bool: return span["link"] == link["id"])
		assert_eq(spans.size(), 1, "%s is one stretch of %s" % [link["name"], link["road"]])
		if spans.size() != 1:
			continue
		assert_eq(spans[0]["kind"], link["kind"], link["name"])
		var line: PackedVector2Array = roads[0]["points_real"]
		for at: Vector2 in [line[spans[0]["from"]], line[spans[0]["to"]]]:
			var nearest: float = minf(at.distance_to(_built.data.real_of(ends[0])), at.distance_to(_built.data.real_of(ends[1])))
			assert_lt(nearest, 1.0, "%s: metres from an end of the stretch to its anchor" % link["name"])

func test_every_link_of_a5_is_listed() -> void:
	if not _is_loaded():
		return
	var kinds := {}
	for link in _built.data.links:
		kinds[link["name"]] = link["kind"]
		assert_eq(link["kind"] == &"incline", str(link["name"]).ends_with("Incline"), "only an incline is a link of that kind: %s" % link["name"])
	for name: String in A5_LINKS:
		assert_eq(kinds.get(name), A5_LINKS[name], name)
	for name: String in ROUND_2_LINKS:
		assert_eq(kinds.get(name), ROUND_2_LINKS[name], name)
	for name: String in ROUND_4_LINKS:
		assert_eq(kinds.get(name), ROUND_4_LINKS[name], name)
	for name: String in TRAIL_LINKS:
		assert_eq(kinds.get(name), TRAIL_LINKS[name], name)
	assert_eq(kinds.size(), 28, "links, each with a name of its own")
	var roads := _built.data.roads.map(func(road: Dictionary) -> String: return road["name"])
	for name in A5_ROADS:
		assert_has(roads, name)
	assert_true(_built.data.anchors.has(&"the_point"), "the Point")

## The roads that are drawn by hand, each by a ruling, where the reference has no line. Every other road is on rows
## of the reference.
const HAND_ROADS: Array[StringName] = [&"squirrel_hill_ramp"]
## The streets that are drawn by hand for a note of the owner's, where the reference has no line that joins the two
## places: each with the words its source begins with, and the most real metres it may be long. Three are the ways
## that Jackson Street and Heberton Street take through Highland Park. The last two close the rounds by which a car
## turns at Route 28's exits, for the owner's round 3 note 3: the Census has them, too short to be rows.
const HAND_STREETS: Dictionary = {&"lake_dr_west": ["hand: the owner's round 2 note 1", 603.0],
	&"jackson_st": ["hand: the owner's round 3 note 1", 351.0], &"connecting_rd": ["hand: the owner's round 3 note 1", 192.5],
	&"heberton_st": ["hand: the owner's round 3 note 2", 312.0],
	&"pittsburgh_st": ["hand: the owner's round 3 note 3", 290.0], &"east_st": ["hand: the owner's round 3 note 3", 94.0]}
## The trails that are drawn by hand along a river bank, where the reference has no line: the owner's round 1 notes 6
## and 7. Each with the words its source begins with, and the roads that run so near that bank that the trail cannot
## keep its distance from it: beside one of those it runs between the bank and the road.
const HAND_TRAILS: Dictionary = {
	&"strip_trail": ["hand: the owner's round 1 note 6, along the bank of river:allegheny", []],
	&"great_allegheny_passage": ["hand: the owner's round 1 note 7, along the bank of river:monongahela", [&"parkway_east", &"second_ave"]]}
## Such a trail runs this far back from the bank, in real metres, give or take the second figure, and its points are
## no nearer each other than the third.
const BANK_OFF_M := 15.0
const BANK_SLACK_M := 4.5
const TRAIL_STEP_M := 25.0
## A road within this of a point of the trail is beside it, and the trail then keeps at least the second figure from
## the bank.
const BESIDE_M := 30.0
const BANK_LEAST_M := 4.0

## A path from a trail to a street has an id that ends so. It is drawn by hand, its source begins with these words, and
## it is no longer than this in the game.
const ACCESS_END := "_access"
const ACCESS_SOURCE := "hand: the owner's round 2 message, a way onto"
## The paths added since, each with how its source begins.
const ACCESS_SOURCE_OF: Dictionary = {&"carson_st_access": "hand: approved by the owner on 2026-12-30, a way onto"}
const ACCESS_MOST_M := 150.0
## How high the trails lie all along the banks, as the grading has them without the paths.
const TRAIL_LEVEL_M := 3.468

## A trail drawn by hand names the owner's note and the river, and every point of it is on land BANK_OFF_M from the
## bank, but for the ends of its span, which stand on the bank, and the points beside a road it names.
func _assert_is_a_trail_along_the_bank(road: Dictionary) -> void:
	var id: StringName = road["id"]
	var points: PackedVector2Array = road["points_real"]
	assert_eq(road["kind"], &"trail", "%s: its kind" % id)
	assert_string_starts_with(road["source"], HAND_TRAILS[id][0])
	var span_ends: Array[int] = []
	for span: Dictionary in road["spans"]:
		assert_eq(span["to"], span["from"] + 1, "%s: a span runs straight from bank to bank" % id)
		span_ends.append_array([span["from"], span["to"]])
	var beside := 0
	for i in points.size():
		if i > 0:
			assert_gte(points[i].distance_to(points[i - 1]), TRAIL_STEP_M - 0.1, "%s: metres from point %d to point %d" % [id, i - 1, i])
		var from_bank := INF
		for bank in _built.ref.banks_real():
			from_bank = minf(from_bank, MapGeo.distance_to_polyline(points[i], bank))
		if i in span_ends:
			assert_lt(from_bank, 1.0, "%s: metres from the bank to the end of its span at point %d" % [id, i])
			continue
		assert_false(_built.ref.is_water(points[i]), "%s: point %d is on land" % [id, i])
		if absf(from_bank - BANK_OFF_M) <= BANK_SLACK_M:
			continue
		var from_road := INF
		for other in _built.data.roads:
			if other["id"] in HAND_TRAILS[id][1]:
				from_road = minf(from_road, MapGeo.distance_to_polyline(points[i], other["points_real"]))
		assert_lt(from_road, BESIDE_M, "%s: point %d is %.1f m from the bank, and metres from a road it may run beside" % [id, i, from_bank])
		assert_between(from_bank, BANK_LEAST_M, BANK_OFF_M, "%s: metres from the bank to point %d, beside a road" % [id, i])
		beside += 1
	assert_eq(beside > 0, not HAND_TRAILS[id][1].is_empty(), "%s: whether it runs beside a road it names" % id)

## A path to a trail starts on a trail and ends on a street that a car may use.
func _assert_is_a_path_from_a_trail_to_a_street(road: Dictionary) -> void:
	var id: StringName = road["id"]
	var points: PackedVector2Array = road["points_real"]
	assert_eq(road["kind"], &"trail", "%s: its kind" % id)
	assert_string_starts_with(road["source"], ACCESS_SOURCE_OF.get(id, ACCESS_SOURCE))
	assert_lte(MapGeo.polyline_length(_built.roads.line(id)), ACCESS_MOST_M, "%s: metres long in the game" % id)
	var to_trail := INF
	var to_street := INF
	for other in _built.data.roads:
		if other["kind"] == &"trail" and not str(other["id"]).ends_with(ACCESS_END):
			to_trail = minf(to_trail, MapGeo.distance_to_polyline(points[0], other["points_real"]))
		elif other["kind"] in [&"main", &"local", &"steep"]:
			to_street = minf(to_street, MapGeo.distance_to_polyline(points[points.size() - 1], other["points_real"]))
	assert_lt(to_trail, 1.0, "%s: metres from a trail to its first point" % id)
	assert_lt(to_street, 1.0, "%s: metres from a street to its last point" % id)

## A road drawn by hand is a ramp under 60 m (real) that runs from a road's row of the reference to a parkway's line,
## and its source gives its length.
func _assert_is_a_short_ramp_drawn_by_hand(road: Dictionary) -> void:
	var id: StringName = road["id"]
	var source: String = road["source"]
	var points: PackedVector2Array = road["points_real"]
	var length := MapGeo.polyline_length(points)
	assert_eq(road["kind"], &"ramp", "%s: its kind" % id)
	assert_true(source.begins_with("hand:"), "%s: its source says it is drawn by hand: %s" % [id, source])
	assert_lt(length, 60.0, "%s: metres of a ramp drawn by hand" % id)
	var said := RegEx.create_from_string("(\\d+) m\\b").search(source)
	assert_not_null(said, "%s: its source gives its length: %s" % [id, source])
	if said != null:
		assert_almost_eq(said.get_string(1).to_float(), length, 1.5, "%s: the metres its source gives" % id)
	var on_a_row := false
	for row in _built.ref.ids("road:"):
		on_a_row = on_a_row or MapGeo.distance_to_polyline(points[0], _built.ref.line_real(row)) < 1.0
	assert_true(on_a_row, "%s: its first point is on a road's row of the reference" % id)
	var on_a_parkway := false
	for other in _built.data.roads:
		on_a_parkway = on_a_parkway or (other["kind"] == &"parkway" and MapGeo.distance_to_polyline(points[points.size() - 1], other["points_real"]) < 1.0)
	assert_true(on_a_parkway, "%s: its last point is on a parkway's line" % id)

## A street drawn by hand for a note names the note and its length, is a local one, and runs from the end of one road's
## row of the reference to the end of another's, or to or from a road's own line, a pin's, or another such street's end.
func _assert_is_a_street_drawn_by_hand_for_a_note(road: Dictionary) -> void:
	var id: StringName = road["id"]
	var points: PackedVector2Array = road["points_real"]
	var length := MapGeo.polyline_length(points)
	assert_eq(road["kind"], &"local", "%s: its kind" % id)
	assert_string_starts_with(road["source"], HAND_STREETS[id][0])
	assert_lte(length, HAND_STREETS[id][1], "%s: metres drawn by hand" % id)
	var said := RegEx.create_from_string("(\\d+) m by hand").search(road["source"])
	assert_not_null(said, "%s: its source gives its length: %s" % [id, road["source"]])
	if said != null:
		assert_almost_eq(said.get_string(1).to_float(), length, 1.5, "%s: the metres its source gives" % id)
	for end: Vector2 in [points[0], points[points.size() - 1]]:
		var least := INF
		for row in _built.ref.ids("road:"):
			var line := _built.ref.line_real(row)
			least = minf(least, minf(end.distance_to(line[0]), end.distance_to(line[line.size() - 1])))
		for pin in _built.ref.pins():    # for the owner's round 3 notes: they carry on two streets of the reference's pins
			if pin["kind"] == &"street":
				least = minf(least, MapGeo.distance_to_polyline(end, pin["line"]))
		for other in _built.data.roads:
			if other["id"] != id and other["id"] in HAND_STREETS:
				var line: PackedVector2Array = other["points_real"]
				least = minf(least, minf(end.distance_to(line[0]), end.distance_to(line[line.size() - 1])))
			elif other["id"] == &"lake_dr":    # which Connecting Road comes to in its middle
				least = minf(least, MapGeo.distance_to_polyline(end, other["points_real"]))
		assert_lt(least, 1.0, "%s: metres from what it may run to, to its end at (%.0f, %.0f)" % [id, end.x, end.y])

## A road whose source begins with a row is drawn by hand for no more than this, in real metres, whatever its source says.
const BY_HAND_MOST_M := 100.0
## But for these, each with the most metres it may have by hand, and why the rows do not hold them.
const BY_HAND_OVER: Dictionary = {
	&"highland_park_bridge": 340.0,    # on to its ramps at Route 28, and ramps have no rows
	&"homestead_bridge": 130.0,    # on to E 8th Avenue by West Street, which has no row
	&"mount_pleasant_rd": 724.0,    # by Williams Road, in a township whose roads the reference does not hold
	&"great_allegheny_passage_south": 7076.0,    # by the Youghiogheny, before the trail's row begins: the owner's round 1 note 7
	&"bunkerhill_st": 320.0,    # from the end of North Negley Avenue to where its row begins, 219 m: the owner's round 2 note 2; and 101 m on to where Heberton Street ends in the park: round 3's
	&"beechwood_blvd": 110.0,    # down Ronald St of the Census to Greenfield Avenue, so that it does not end in the air short of the Greenfield Bridge, which is left for 2b: round 4
	&"second_ave": 1637.0,    # moved off the Boulevard of the Allies and off the Parkway East, which it lay on: round 4's rule that roads keep apart
	&"ohio_river_blvd": 916.0,    # three points moved off California Avenue, which cannot give way without Riverview Park losing its paths: round 4
	&"parkway_east": 2587.0,    # moved off Second Avenue where the avenue has the river in its way, 490 m, and six bends eased, 2096 m: round 4
	&"route_28": 837.0,    # its bend in O'Hara, up to 13 m off its row, and a corner in Harmar and one in Springdale township, so that a car can hold them: the owner's round 3 note 3; and four bends eased in round 4, 388 m
	&"parkway_west": 1780.0,    # six bends eased so that a car can hold them at the parkway's speed: round 4
	&"parkway_north": 835.0,    # 50 m on to the Fort Pitt Bridge, and eight bends eased in round 4
	&"crosstown_blvd": 200.0,    # 28 m to the Parkway North, and three bends eased in round 4
}

## The roads whose line is a pinned street's of the reference and no road's row, each with why it has no row.
const ON_PINS: Dictionary = {
	# The Census has a second line of this name east of Shady Avenue, 33 m off the first one's end, and every box that
	# a road's row is cut out by holds both, so no row can be made of the one.
	&"aylesboro_ave": "two lines of its name that do not join",
}

## A road's source begins with the row its line is taken from, a road's or a cemetery lane's (or a pinned street's, for the
## roads of ON_PINS), and its line is that
## row's, or another row's that the source names. What was drawn by hand is said in metres, no more than that is off
## the rows, and it is no more than BY_HAND_MOST_M but for the roads of BY_HAND_OVER.
func test_every_road_names_its_reference_line() -> void:
	if not _is_loaded():
		return
	assert_gt(_built.data.roads.size(), 60, "roads")
	var row := RegEx.create_from_string("(road|lane|pin):[a-z0-9-]+")
	var on_pins := 0
	var by_hand := RegEx.create_from_string("(\\d+) m [a-z ]*?by hand")
	var by_hand_roads := 0
	var by_hand_streets := 0
	var by_hand_trails := 0
	var by_hand_over := 0
	var paths := 0
	for road in _built.data.roads:
		var source: String = road["source"]
		var lines: Array[PackedVector2Array] = []
		for found in row.search_all(source):
			assert_true(_built.ref.has(StringName(found.get_string())), "%s: %s is not in the reference" % [road["id"], found.get_string()])
			if _built.ref.has(StringName(found.get_string())):
				lines.append(_built.ref.line_real(StringName(found.get_string())))
		var points: PackedVector2Array = road["points_real"]
		if road["id"] in HAND_ROADS:
			by_hand_roads += 1
			_assert_is_a_short_ramp_drawn_by_hand(road)
			continue
		if road["id"] in HAND_STREETS:
			by_hand_streets += 1
			_assert_is_a_street_drawn_by_hand_for_a_note(road)
			continue
		if road["id"] in HAND_TRAILS:
			by_hand_trails += 1
			_assert_is_a_trail_along_the_bank(road)
			continue
		if str(road["id"]).ends_with(ACCESS_END):
			paths += 1
			_assert_is_a_path_from_a_trail_to_a_street(road)
			continue
		on_pins += int(road["id"] in ON_PINS)
		assert_true((source.begins_with("road:") or source.begins_with("lane:") or (road["id"] in ON_PINS and source.begins_with("pin:"))) and not lines.is_empty(),
			"%s: its source begins with a road or a lane of the reference, or a pinned street for a road of ON_PINS: %s" % [road["id"], source])
		var allowed := 0.0
		for found in by_hand.search_all(source):
			allowed += found.get_string(1).to_float()
		var off := 0.0
		for i in points.size() - 1:
			var is_on := false
			for line in lines:
				is_on = is_on or (MapGeo.distance_to_polyline(points[i], line) < 1.0 and MapGeo.distance_to_polyline(points[i + 1], line) < 1.0
					and MapGeo.distance_to_polyline((points[i] + points[i + 1]) / 2.0, line) < 1.0)
			if not is_on:
				off += points[i].distance_to(points[i + 1])
		assert_almost_eq(off, allowed, 1.5, "%s: metres of its line that are not on the rows it names: %s" % [road["id"], source])
		by_hand_over += int(BY_HAND_OVER.has(road["id"]))
		assert_lte(off, BY_HAND_OVER.get(road["id"], BY_HAND_MOST_M) + 1.5, "%s: metres drawn by hand, and the most it may have" % road["id"])
	assert_eq(by_hand_roads, HAND_ROADS.size(), "roads of the list of those drawn by hand that are in the map")
	assert_eq(by_hand_streets, HAND_STREETS.size(), "streets of the list of those drawn by hand for a note that are in the map")
	assert_eq(by_hand_trails, HAND_TRAILS.size(), "trails of the list of those drawn by hand along a bank that are in the map")
	assert_eq(paths, 9, "paths from a trail to a street: four to a trailhead, four more, and round 4's from Carson Street")
	assert_eq(by_hand_over, BY_HAND_OVER.size(), "roads of the list of those with more by hand than others that are in the map")
	assert_eq(on_pins, ON_PINS.size(), "roads of the list of those on a pinned street's line that are in the map")

func test_every_live_check_passes_or_is_a_listed_exception() -> void:
	if not _is_loaded():
		return
	var states := {}
	for result in MapChecks.run(_built, 1):
		states[result["id"]] = result["state"]
		assert_ne(result["state"], "fail", "%s: %s" % [result["id"], ", ".join(result["entries"].slice(0, 4))])
	for id: StringName in [&"links_present", &"reachable", &"slopes", &"crossings", &"dry"]:
		assert_eq(states.get(id), "pass", str(id))

func test_highland_park_by_main_streets_is_within_its_target() -> void:
	if not _is_loaded():
		return
	var main: Array[StringName] = [&"main"]
	var drive := _built.roads.drive_time(CITY[0], CITY[1], main)
	assert_true(is_finite(drive), "there is a way by main streets")
	assert_between(drive, 144.0, 240.0, "seconds from Downtown to the park entrance by main streets")
	assert_false(_built.data.targets.is_empty(), "the drive is asked for")
	if not _built.data.targets.is_empty():
		assert_eq(_built.data.targets[0]["to"], CITY[1], "it is the first drive on the page")
		assert_eq(_built.data.targets[0]["kinds"], main)

func test_the_quicker_way_round_to_highland_park_exists() -> void:
	if not _is_loaded():
		return
	var main: Array[StringName] = [&"main"]
	var quickest := _built.roads.drive_time(CITY[0], CITY[1])
	assert_true(is_finite(quickest), "there is a way by any road")
	assert_lte(quickest, _built.roads.drive_time(CITY[0], CITY[1], main))

## But for what the owner's round 3 note 3 takes farther, Route 28's end and the streets there: each is listed as an
## exception, with its own distance as the most it may have.
func test_nothing_is_farther_than_7_km_but_what_is_listed() -> void:
	if not _is_loaded():
		return
	var listed := {}
	for entry in _built.data.exceptions:
		if entry["check"] == &"reach":
			listed[entry["entry"]] = float(entry["limit"]) + 0.1
	assert_eq(listed.size(), 5, "things listed as farther")
	var point: Vector2 = _built.anchors_game[&"the_point"]
	for id: StringName in _built.anchors_game:
		assert_lte(_built.anchors_game[id].distance_to(point), listed.get("anchor %s" % id, 7000.0), str(id))
	for id: StringName in _built.areas_game:
		for outline: PackedVector2Array in _built.areas_game[id]:
			for at in outline:
				if at.distance_to(point) > 7000.0:
					fail_test("the outline of %s is %.0f m from the Point" % [id, at.distance_to(point)])
					break
	for road in _built.roads.roads:
		for at in road.line:
			if at.distance_to(point) > listed.get("road %s" % road.id, 7000.0):
				fail_test("%s is %.0f m from the Point" % [road.id, at.distance_to(point)])
				break

## Every drive the page shows ends at a place by a road, in the order the owner reads them: the park,
## the near suburbs, the far ones, and last the end of Route 28, which the owner's round 3 note 3 asks for.
func test_the_drives_are_the_park_then_the_near_suburbs_then_the_far() -> void:
	if not _is_loaded():
		return
	var ends: Array = _built.data.targets.map(func(target: Dictionary) -> StringName: return target["to"])
	assert_eq(ends, [&"highland_park_entrance", &"dormont_centre", &"mt_lebanon_centre", &"green_tree_centre", &"homestead_centre",
		&"millvale_centre", &"sharpsburg_centre", &"aspinwall_centre", &"monroeville_centre", &"mcknight_road_north_end",
		&"west_mifflin_centre", &"airport", &"route_28_north_end"])
	for target in _built.data.targets:
		assert_eq(target["from"], &"downtown_centre")
		assert_true(is_finite(_built.roads.drive_time(target["from"], target["to"], target["kinds"])), "there is a way to %s" % target["to"])
		if target["to"] != &"highland_park_entrance":
			var is_far: bool = target["to"] in [&"monroeville_centre", &"mcknight_road_north_end", &"west_mifflin_centre", &"airport", &"route_28_north_end"]
			assert_eq([target["min_s"], target["max_s"]], [240.0, 360.0] if is_far else [60.0, 240.0], str(target["to"]))

## No drive of the list runs a stretch one way and comes back beside it, as a drive does when two roads
## lie on one line and join only at its far end: two places on its way that are more than 100 m apart
## along it are never within 15 m of each other.
func test_no_listed_drive_doubles_back() -> void:
	if not _is_loaded():
		return
	assert_eq(_built.data.targets.size(), 13, "drives: 12 until the owner's round 3 note 3")
	for target in _built.data.targets:
		var way := _built.roads.route(target["from"], target["to"], target["kinds"])
		var places := PackedVector2Array()    # every 10 m along it
		var left := 0.0
		for i in way.size() - 1:
			var step := way[i].distance_to(way[i + 1])
			while left <= step:
				places.append(way[i].lerp(way[i + 1], left / maxf(step, 0.001)))
				left += 10.0
			left -= step
		var nearest := INF
		var where := Vector2.ZERO
		for i in places.size():
			for j in range(i + 11, places.size()):
				var apart := places[i].distance_squared_to(places[j])
				if apart < nearest:
					nearest = apart
					where = places[j]
		assert_gt(sqrt(nearest), 15.0, "Downtown to %s comes back beside its own way at (%.0f, %.0f), metres apart" % [target["to"], where.x, where.y])

## Where McKnight Road leaves Ross Township on the north: on the road's line and on the township's outline.
func test_the_north_end_of_mcknight_road_is_where_the_road_leaves_ross_township() -> void:
	if not _is_loaded():
		return
	assert_true(_built.data.anchors.has(&"mcknight_road_north_end"), "the anchor is there")
	if not _built.data.anchors.has(&"mcknight_road_north_end"):
		return
	var end := _built.data.real_of(&"mcknight_road_north_end")
	assert_eq(_built.data.anchors[&"mcknight_road_north_end"]["routable"], true)
	assert_lt(MapGeo.distance_to_polyline(end, _built.ref.line_real(&"road:mcknight-rd")), 1.0, "metres from McKnight Road")
	assert_lt(MapGeo.distance_to_polyline(end, _built.ref.line_real(&"mu:Ross")), 1.0, "metres from the outline of Ross Township")
	assert_lt(end.y, _built.ref.real(&"mu:Ross").y - 2000.0, "it is the north side")

## No suburb is drawn larger than the city: the rulings cap the outer factors, and put the two sectors
## that hold city neighborhoods out to their radius at the city's own factor.
func test_no_sector_is_drawn_larger_than_the_rulings_allow() -> void:
	if not _is_loaded():
		return
	var condense := _built.data.condense
	assert_between(float(condense["city_factor"]), 0.24, 0.28, "the city's factor")
	for sector: Dictionary in condense["sectors"]:
		assert_lte(float(sector["outer_factor"]), 0.36, "outer factor at %s degrees" % sector["bearing_deg"])
		if sector["bearing_deg"] in [135.0, 175.0]:
			assert_eq(sector["outer_factor"], condense["city_factor"], "at %s degrees" % sector["bearing_deg"])

## What is listed as an exception or changed in the ground is what the owner is told of, and no more.
func test_the_exceptions_and_height_edits_are_the_ones_the_report_gives() -> void:
	if not _is_loaded():
		return
	var listed: Array = _built.data.exceptions.map(func(e: Dictionary) -> String: return "%s: %s" % [e["check"], e["entry"]])
	# The five of distance are Route 28's, for the owner's round 3 note 3, and so is the third edit of the ground. The
	# last two are round 4's: the one pair of roads that lie on each other and have no room to be moved apart, and the
	# one bend of a parkway that 30 m do not ease to 80 m.
	assert_eq(listed, ["room: highland_park", "targets: downtown_centre > highland_park_entrance", "reach: road route_28",
		"reach: anchor route_28_north_end", "reach: road west_ninth_ave", "reach: road east_st", "reach: road west_eighth_ave",
		"roads_apart: blvd_of_the_allies x forbes_ave", "bends: parkway_west, banksville_centre"])
	for e in _built.data.exceptions:
		assert_not_null(e["limit"], "%s has its limit" % e["entry"])
		assert_gt(str(e["reason"]).length(), 60, "%s says why" % e["entry"])
		if e["check"] == &"targets":
			assert_string_contains(e["reason"], "room")
			assert_lte(float(e["limit"]), 240.0)
	assert_eq(_built.data.height_edits.size(), 3)
	for edit in _built.data.height_edits:
		assert_gt(str(edit["reason"]).length(), 60, "an edit says why")
		assert_lte(float(edit["by_m"]), 10.0, "metres the ground is changed by")
	# Only a path onto a trail has a height set by hand: at its start, on the trail, so that no street lifts the trail.
	for road in _built.data.roads:
		if str(road["id"]).ends_with(ACCESS_END):
			assert_eq(road["y_overrides"], {0: TRAIL_LEVEL_M}, "%s is held at the trail's level where it starts" % road["id"])
			assert_string_contains(road["source"], "held at the trail's own level, %.3f m" % TRAIL_LEVEL_M)
		else:
			assert_eq(road["y_overrides"], {}, "%s has no height set by hand" % road["id"])

func test_names_file_holds_the_names_the_owner_chose() -> void:
	var names: Variant = JSON.parse_string(FileAccess.get_file_as_string(NAMES))
	assert_true(names is Array, "names.json is a list")
	if not names is Array:
		return
	var owner := {}
	var ids := {}
	for entry: Variant in names:
		# One with a short name for the map may give its long one too.
		assert_true(entry is Dictionary and entry.keys().size() == 4 + int(entry.has("full_name")) and entry.has_all(["id", "real_kind", "name", "status"]), str(entry))
		if not (entry is Dictionary and entry.has_all(["id", "real_kind", "name", "status"])):
			continue
		assert_false(ids.has(entry["id"]), "the id %s is used twice" % entry["id"])
		ids[entry["id"]] = true
		assert_true(entry["status"] in ["owner", "candidate"], "%s: status %s" % [entry["id"], entry["status"]])
		for field: String in ["id", "real_kind", "name"] + (["full_name"] if entry.has("full_name") else []):
			assert_true(entry[field] is String and not entry[field].strip_edges().is_empty(), "%s: %s" % [entry["id"], field])
		if entry["status"] == "owner":
			owner[entry["name"]] = true
	assert_eq(owner, {"University of Picksburg": true, "Bony Melon": true, "Accursed Stadium": true, "GASP Trail": true, "Pay-N-See Park": true,
		"The Yinzoo": true, "The Li'l Jagoffs' Museum": true, "Carnegie Melon": true, "UPayMC": true, "Kennywouldn't": true, "Wet Paint Arena": true,
		"Lose Rivers Casino": true, "The Box Spring Factory": true, "Dinosaurs N'at Museum": true, "The Monroeville Maul": true})
	assert_gte(names.size(), 17, "A7 lists seventeen names")
