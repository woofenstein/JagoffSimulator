extends "res://test/helpers/real_map_test.gd"
## The owner's notes on the round 3 drawing (docs/stage2a-markup.md), as the real map answers them, its side streets
## among it. One test or more for each note, named for it.

const Ways := preload("res://test/helpers/street_ways.gd")
const JACKSON := &"pin:highland-park-jackson-street"
const HEBERTON := &"pin:highland-park-heberton-street"
## The roads drawn for notes 1 and 2. Bunkerhill Street, which goes on for note 2, was there before.
const PARK_ROADS: Array[StringName] = [&"jackson_st", &"connecting_rd", &"heberton_st"]
## The roads that meet in the park, where Jackson Street comes to Connecting Road.
const MEET_IN_PARK: Array[StringName] = [&"jackson_st", &"connecting_rd", &"heberton_st", &"bunkerhill_st"]
## A street that is kept beside another line comes no nearer to it than this.
const KEPT_LEAST_M := 15.0
## The metres of paths that each park had at the end of round 3, Highland Park since the roads of notes 1 and 2 lie in
## it, and the share of them that it keeps.
const PATHS_M: Dictionary = {&"riverview_park": 2746.0, &"frick_park": 4523.0, &"schenley_park": 1895.0, &"highland_park": 2064.0}
const PATHS_KEPT := 0.9
## Highland Park gives ground to its courts, its pools and its lake, where no path is laid: it keeps this much.
const HIGHLAND_PARK_PATHS_M := 1000.0
## Where Route 28 ended before note 3, 700 m past Aspinwall, as [latitude, longitude].
const OLD_END: Array[float] = [40.492217, -79.895294]
## Each exit that note 3 gives the longer road: the street that a car leaves it by, and the round it then drives, in
## order, each road leading on into the next. The last leads into the first again, and there the car goes back the way
## it came: down Route 28 to Downtown, or up to Route 28.
const EXITS: Dictionary = {
	"in Springdale township": {"at": [40.556731, -79.807707], "by": &"pillow_ave", "round": [&"pillow_ave", &"pittsburgh_st", &"low_grade_rd"]},
	"at the end": {"at": [40.597196, -79.76978], "by": &"west_ninth_ave", "round": [&"route_28", &"west_ninth_ave", &"east_st", &"west_eighth_ave"]}}
## A parkway of round 4 bends no tighter than this: the car's tires hold 73 m at the parkway's speed.
const PARKWAY_BEND_M := 80.0

func before_all() -> void:
	_build_both({}, true)

func _game(lat: float, lon: float) -> Vector2:
	return _built.warp.to_game(MapGeo.to_real(lat, lon, _built.data.origin_lat, _built.data.origin_lon))

## The streets of a pin: one, unless something was taken out of its middle.
func _streets_of(pin: StringName) -> Array[MapStreets.Street]:
	var out: Array[MapStreets.Street] = []
	for street in _built.streets.streets:
		if street.id == pin or String(street.id).begins_with(String(pin) + ":"):
			out.append(street)
	return out

## The one street of a pin, or null with the test failed.
func _street_of(pin: StringName) -> MapStreets.Street:
	var streets := _streets_of(pin)
	assert_eq(streets.size(), 1, "streets that %s is laid as" % pin)
	return streets[0] if streets.size() == 1 else null

func _pin_line(pin: StringName) -> PackedVector2Array:
	for entry in _built.ref.pins():
		if entry["id"] == pin:
			return _built.warp.line_to_game(entry["line"])
	fail_test("the reference has no %s" % pin)
	return PackedVector2Array()

## The place on a road or a street where it is nearest to another.
func _where_they_meet(line: PackedVector2Array, other: PackedVector2Array) -> Vector2:
	var best := line[0]
	for p in MapGeo.resample(line, 1.0):
		if MapGeo.distance_to_polyline(p, other) < MapGeo.distance_to_polyline(best, other):
			best = p
	return best

func test_the_map_file_loads_with_no_errors() -> void:
	assert_eq(_built.data.errors, PackedStringArray())

# --- Note 1: "Jackson street bends here and runs parallel behind Stanton Avenue to the park" ---

func test_note_1_jackson_street_is_one_street_from_its_west_end_round_the_bend_to_the_park() -> void:
	if not _is_loaded():
		return
	var street := _street_of(JACKSON)
	var row := _pin_line(JACKSON)
	if street == null or row.is_empty():
		return
	assert_eq(street.name, "Jackson Street")
	assert_gte(MapGeo.polyline_length(street.line), 0.95 * MapGeo.polyline_length(row), "metres laid, of the %.0f that its line has" % MapGeo.polyline_length(row))
	assert_lt(street.line[0].distance_to(row[0]), MapStreets.PIN_SHORT_M, "metres from its line's west end to where it starts")
	var park: PackedVector2Array = _built.grounds_game[&"highland_park"]
	assert_lt(MapGeo.distance_to_polyline(street.line[street.line.size() - 1], park), 2.0, "metres from the park's edge to where it ends")
	assert_true(street.line[street.line.size() - 1].is_equal_approx(_built.roads.line(&"jackson_st")[0]), "it ends where the road of its name begins")

## Behind Stanton Avenue: it runs up the hill's side of the avenue, all the way from the bend to the park, nearer than
## the 30 m that every other street keeps, and never nearer than a street that is kept there may.
func test_note_1_jackson_street_runs_behind_stanton_avenue_from_its_bend_to_the_park() -> void:
	if not _is_loaded():
		return
	var street := _street_of(JACKSON)
	if street == null:
		return
	var stanton := _built.roads.line(&"stanton_ave")
	var bend := MapStreets.metres_on(street.line, _game(40.470442, -79.912711))
	var behind := MapStreets.piece_of(street.line, bend, INF)
	assert_gt(MapGeo.polyline_length(behind), 120.0, "metres from the bend to the park")
	for p in MapGeo.resample(behind, 5.0):
		var apart := MapGeo.distance_to_polyline(p, stanton)
		assert_between(apart, KEPT_LEAST_M, MapStreets.PIN_APART_M, "metres from Stanton Avenue at %s" % p.round())
		assert_lt(p.x, MapStreets.place_on(stanton, MapStreets.metres_on(stanton, p)).x, "it is west of the avenue at %s" % p.round())

func test_note_1_a_car_drives_jackson_street_from_beyond_negley_avenue_into_the_park() -> void:
	if not _is_loaded():
		return
	var street := _street_of(JACKSON)
	if street == null:
		return
	var park_road := _built_road_of(_built, &"jackson_st")
	var west := MapStreets.place_on(street.line, 5.0)
	assert_lt(west.x, _where_they_meet(street.line, _built.roads.line(&"north_negley_ave")).x - 40.0, "its west end is beyond Negley Avenue")
	# By way of its bend: the shortest way of all cuts that corner by the streets behind it.
	var bend := _game(40.470013, -79.913186)
	assert_eq(Ways.street_way(_built, west, bend), PackedStringArray([JACKSON]))
	assert_eq(Ways.street_way(_built, bend, park_road.at(30.0)), PackedStringArray([JACKSON, "jackson_st"]))
	assert_eq(Ways.street_way(_built, park_road.at(30.0), bend), PackedStringArray(["jackson_st", JACKSON]), "and back")
	assert_eq(Ways.street_way(_built, bend, west), PackedStringArray([JACKSON]), "and back")

func test_note_1_jackson_street_goes_on_through_the_park_and_by_connecting_road_to_lake_drive() -> void:
	if not _is_loaded():
		return
	var street := _street_of(JACKSON)
	if street == null:
		return
	assert_eq(_road(&"jackson_st")["name"], "Jackson Street", "it keeps its name in the park")
	assert_eq(_road(&"connecting_rd")["name"], "Connecting Road")
	# As the real way goes: from the end of the pin's line past the place where the drives meet, and by the line that
	# the Census has for Connecting Rd.
	var through := [[&"jackson_st", 40.475145, -79.911947], [&"jackson_st", 40.4771, -79.9136], [&"connecting_rd", 40.477492, -79.913339], [&"connecting_rd", 40.47863, -79.91165]]
	for place: Array in through:
		assert_lt(MapGeo.distance_to_polyline(_game(place[1], place[2]), _built.roads.line(place[0])), 0.5, "metres from %s to [%s, %s]" % place)
	for id in PARK_ROADS:
		assert_eq(_road(id)["kind"], &"local", str(id))
		assert_string_starts_with(_road(id)["source"], "hand: the owner's round 3 note ")
	var lake := _built_road_of(_built, &"lake_dr")
	var meets := MapStreets.metres_on(lake.line, _game(40.47863, -79.91165))
	for beyond: float in [-40.0, 40.0]:
		assert_eq(Ways.street_way(_built, MapStreets.place_on(street.line, MapGeo.polyline_length(street.line) - 5.0), lake.at(meets + beyond)),
			PackedStringArray([JACKSON, "jackson_st", "connecting_rd", "lake_dr"]), "to %.0f m along Lake Drive from where they meet" % beyond)

func test_note_1_what_is_said_of_jackson_street_is_that_it_is_kept_near_the_avenue_by_hand() -> void:
	if not _is_loaded():
		return
	var said := PackedStringArray()
	for entry in _built.streets.changed:
		if entry["id"] == JACKSON:
			said.append(entry["what"])
	assert_eq(said.size(), 1, "entries for it")
	var all := ", ".join(said)
	assert_string_contains(all, "kept by hand beside Stanton Avenue")
	assert_false(all.contains("cut off"), "nothing is cut off it: %s" % all)
	assert_false(all.contains("keeps 30 m from Stanton Avenue"), "it is nearer than that: %s" % all)

## keep_beside names a street of the reference that lies in the area, and says why.
func test_note_1_a_street_to_keep_beside_another_that_is_unknown_or_gives_no_reason_is_an_error() -> void:
	if not _is_loaded():
		return
	var faults := {
		"pin:highland-park-sheridan-avenue": ["The owner asked for it.", "is no street of the reference in this area"],    # it is in the reference no more
		"pin:highland-park-no-such-street": ["The owner asked for it.", "is no street of the reference in this area"],
		"pin:troy-hill-basin-street-steps": ["The owner asked for it.", "is no street of the reference in this area"],
		"pin:highland-park-heberton-street": ["", "needs a reason"],
		"pin:highland-park-hampton-street": ["  ", "needs a reason"],
		String(JACKSON): [7, "needs a reason"],
	}
	for pin: String in faults:
		var tables := _tables()
		for area: Dictionary in tables["areas"]:
			if area["id"] == "highland_park":
				area["streets"] = {"keep_beside": {pin: faults[pin][0]}}
		var errors := MapData.from_tables(tables, _built.ref).errors
		assert_eq(errors.size(), 1, "errors for %s: %s" % [pin, ", ".join(errors)])
		if errors.size() == 1:
			assert_string_contains(errors[0], "areas.json: area highland_park: streets: keep_beside")
			assert_string_contains(errors[0], pin)
			assert_string_contains(errors[0], faults[pin][1])
	var other := _tables()
	for area: Dictionary in other["areas"]:
		if area["id"] == "esplen":
			area["streets"] = {"keep_beside": {String(JACKSON): "The owner asked for it."}}
	assert_eq(MapData.from_tables(other, _built.ref).errors.size(), 1, "a street of another area")

# --- Note 2: "Use Heberton instead of Sheridan as this road going into the park. Note it has a large steep grade" ---

func test_note_2_there_is_a_heberton_street_and_no_sheridan_avenue() -> void:
	if not _is_loaded():
		return
	var street := _street_of(HEBERTON)
	if street != null:
		assert_eq(street.name, "Heberton Street")
	assert_eq(_road(&"heberton_st")["name"], "Heberton Street", "its last part, in the park")
	for entry in _built.ref.pins():
		assert_false(String(entry["name"]).contains("Sheridan"), "%s is in the reference" % entry["id"])
	for other in _built.streets.streets:
		assert_false(other.name.contains("Sheridan"), "%s is laid" % other.id)

## The climb is what the condensed ground gives it: nothing makes it steeper by hand.
func test_note_2_heberton_street_climbs_steeply_from_stanton_avenue() -> void:
	if not _is_loaded():
		return
	var street := _street_of(HEBERTON)
	if street == null:
		return
	var heights := PackedFloat32Array()
	for metres in ceili(MapGeo.polyline_length(street.line)):
		heights.append(MapFootWays.height_on(street, metres))
	assert_lt(MapGeo.distance_to_polyline(street.line[0], _built.roads.line(&"stanton_ave")), 0.1, "metres from Stanton Avenue to its south end")
	var top := heights[0]
	for height in heights:
		top = maxf(top, height)
	assert_gte(top - heights[0], 20.0, "metres it climbs from Stanton Avenue to its top")
	var steepest := 0.0
	for metres in heights.size() - 40:
		steepest = maxf(steepest, absf(heights[metres + 40] - heights[metres]) / 40.0 * 100.0)
	assert_gte(steepest, 14.0, "percent, over its steepest 40 m")
	assert_lt(steepest, 25.0, "percent, over its steepest 40 m")

func test_note_2_a_car_drives_from_stanton_avenue_by_heberton_and_bunkerhill_street_to_north_highland_avenue() -> void:
	if not _is_loaded():
		return
	var street := _street_of(HEBERTON)
	if street == null:
		return
	var stanton := _built_road_of(_built, &"stanton_ave")
	var highland := _built_road_of(_built, &"north_highland_ave")
	var from := stanton.at(MapStreets.metres_on(stanton.line, street.line[0]) + 40.0)
	var to := highland.at(highland.length() - 4.0)
	# By way of a place near Heberton Street's top: from its foot, North Highland Avenue itself is 13 m shorter.
	var top := _built_road_of(_built, &"heberton_st").at(10.0)
	assert_eq(Ways.street_way(_built, from, top), PackedStringArray(["stanton_ave", HEBERTON, "heberton_st"]))
	assert_eq(Ways.street_way(_built, top, to), PackedStringArray(["heberton_st", "bunkerhill_st", "north_highland_ave"]))
	assert_eq(Ways.street_way(_built, to, top), PackedStringArray(["north_highland_ave", "bunkerhill_st", "heberton_st"]), "and back")
	assert_eq(Ways.street_way(_built, top, from), PackedStringArray(["heberton_st", HEBERTON, "stanton_ave"]), "and back")

func test_note_2_heberton_street_meets_the_way_jackson_street_takes_through_the_park() -> void:
	if not _is_loaded():
		return
	var heberton := _built_road_of(_built, &"heberton_st")
	var lake := _built_road_of(_built, &"lake_dr")
	assert_eq(Ways.street_way(_built, heberton.at(10.0), lake.at(MapStreets.metres_on(lake.line, _game(40.47863, -79.91165)) - 40.0)),
		PackedStringArray(["heberton_st", "connecting_rd", "lake_dr"]))

# --- The junction in the park, where the roads of notes 1 and 2 meet ---

## The way a line runs over the `over` metres before a place on it, or after it.
func _heading(line: PackedVector2Array, from_m: float, to_m: float) -> Vector2:
	return (MapStreets.place_on(line, to_m) - MapStreets.place_on(line, from_m)).normalized()

func test_the_four_roads_that_meet_in_the_park_never_double_back() -> void:
	if not _is_loaded():
		return
	for id in MEET_IN_PARK:
		var line := _built.roads.line(id)
		var length := MapGeo.polyline_length(line)
		var most := 0.0
		for i in range(1, line.size() - 1):
			most = maxf(most, rad_to_deg(absf((line[i] - line[i - 1]).angle_to(line[i + 1] - line[i]))))
		# And over 10 m to either side, so that a turn made in short steps counts as the one it is.
		for metres in range(10, floori(length) - 9):
			most = maxf(most, rad_to_deg(absf(_heading(line, metres - 10.0, metres).angle_to(_heading(line, metres, metres + 10.0)))))
		assert_lte(most, 100.0, "degrees that %s turns, at the most" % id)

## They meet in one place, the end or the start of each, and only there does one come within two lanes' width of another.
func test_the_four_roads_meet_in_one_place_and_are_6_m_apart_everywhere_else() -> void:
	if not _is_loaded():
		return
	var at := _built.roads.line(&"connecting_rd")[0]
	var near := PackedStringArray()
	for id in MEET_IN_PARK:
		var line := _built.roads.line(id)
		assert_lt(minf(line[0].distance_to(at), line[line.size() - 1].distance_to(at)), 0.1, "metres from an end of %s to where they meet" % id)
		var places := MapGeo.resample(line, 1.0)
		for i in places.size():
			if places[i].distance_to(at) < 10.0:    # lines that part at 45 degrees are 6 m apart from 8 m on
				continue
			for other in MEET_IN_PARK:
				if other != id and MapGeo.distance_to_polyline(places[i], _built.roads.line(other)) < 6.0:
					near.append("%s by %s at %s" % [id, other, places[i].round()])
			for k in range(i + 15, places.size()):
				if places[i].distance_to(places[k]) < 6.0:
					near.append("%s by itself at %s" % [id, places[i].round()])
	assert_eq(near.size(), 0, "places too near: %s" % ", ".join(near.slice(0, 6)))
	for id in MEET_IN_PARK:
		assert_true(_road(id).get("passes", []).all(func(entry: Dictionary) -> bool: return not entry["with"] in MEET_IN_PARK), "%s passes none of the others" % id)

## The ways that the notes ask for, over the junction: into the park by Jackson Street and on to Lake Drive, and by
## Heberton Street on to Bunkerhill Street or to Lake Drive.
func test_a_car_turns_no_more_than_100_degrees_on_the_ways_of_the_notes_over_the_junction() -> void:
	if not _is_loaded():
		return
	var ways := [[&"jackson_st", &"connecting_rd"], [&"heberton_st", &"bunkerhill_st"], [&"heberton_st", &"connecting_rd"]]
	var at := _built.roads.line(&"connecting_rd")[0]
	for way: Array in ways:
		var legs: Array[PackedVector2Array] = []
		for id: StringName in way:
			var line := _built.roads.line(id)
			if line[0].distance_to(at) > line[line.size() - 1].distance_to(at):
				line.reverse()
			legs.append(line)    # each away from the junction
		var turn := rad_to_deg(absf((-_heading(legs[0], 0.0, 8.0)).angle_to(_heading(legs[1], 0.0, 8.0))))
		assert_lte(turn, 100.0, "degrees from %s onto %s" % way)

# --- street_way() itself ---

## Two roads 100 m apart, with a third line between them: a road or a street of this kind.
func _two_roads_and(kind: StringName, is_road: bool) -> BuiltMap:
	var built := BuiltMap.new()
	built.roads = MapRoads.new()
	built.streets = MapStreets.new()
	var lines := {&"north": [Vector2(0, 0), Vector2(200, 0)], &"south": [Vector2(0, 100), Vector2(200, 100)]}
	if is_road:
		lines[&"between"] = [Vector2(100, 0), Vector2(100, 100)]
	for id: StringName in lines:
		var road := MapRoads.Road.new()
		road.index = built.roads.roads.size()
		road.id = id
		road.kind = kind if id == &"between" else &"main"
		road.line = PackedVector2Array(lines[id])
		built.roads.roads.append(road)
	if is_road:
		for i in 2:
			var junction := MapRoads.Junction.new()
			junction.a = built.roads.roads[i]
			junction.a_m = 100.0
			junction.b = built.roads.roads[2]
			junction.b_m = 100.0 * i
			built.roads.junctions.append(junction)
		return built
	var street := MapStreets.Street.new()
	street.id = &"between"
	street.kind = kind
	street.line = PackedVector2Array([Vector2(100, 0), Vector2(100, 100)])
	built.streets.streets.append(street)
	for i in 2:
		var join := MapStreets.Join.new()
		join.street = 0
		join.street_m = 100.0 * i
		join.with_road = built.roads.roads[i].id
		join.with_m = 100.0
		built.streets.joins.append(join)
	return built

func test_street_way_goes_by_roads_and_streets_for_cars_and_by_no_steps_path_or_trail() -> void:
	var from := Vector2(20, 0)
	var to := Vector2(180, 100)
	for is_road: bool in [true, false]:
		assert_eq(Ways.street_way(_two_roads_and(&"local", is_road), from, to), PackedStringArray(["north", "between", "south"]), "a road %s" % is_road)
	assert_eq(Ways.street_way(_two_roads_and(&"trail", true), from, to), PackedStringArray(), "a trail is no way")
	for kind: StringName in [&"steps", &"path"]:
		assert_eq(Ways.street_way(_two_roads_and(kind, false), from, to), PackedStringArray(), "%s: no way" % kind)

func test_street_way_is_empty_when_there_is_no_way_or_a_place_is_by_no_road() -> void:
	var built := _two_roads_and(&"local", false)
	assert_eq(Ways.street_way(built, Vector2(20, 0), Vector2(180, 50)), PackedStringArray(), "50 m from every road and 80 m from the street")
	built.streets.joins.pop_back()
	assert_eq(Ways.street_way(built, Vector2(20, 0), Vector2(180, 100)), PackedStringArray(), "the street does not reach the second road")

# --- Note 3: "Let's extend 28 further so the highway can be driven for longer drives" ---

## The road makes the map's box larger, and the ground under all the rest must not move for it.
func test_note_3_a_larger_box_leaves_every_node_of_the_ground_as_it_was() -> void:
	if not _is_loaded():
		return
	var old := _built.heights
	assert_eq((old.corner() - MapHeights.GRID_CORNER).posmod(old.cell), Vector2.ZERO, "the grid hangs from the fixed corner")
	for more: Vector2i in [Vector2i(3, 17), Vector2i(0, 18)]:    # cells to the west and the north, in rows odd and even
		var grown := Vector2(more) * old.cell
		var larger := MapHeights.make(_built.data, _built.ref, _built.warp, Rect2(_built.extent.position - grown, _built.extent.size + grown + Vector2(0.0, 90.0)))
		assert_eq(larger.corner(), old.corner() - grown)
		assert_gt(larger.rows, old.rows + more.y, "and it goes on to the south")
		var differ := 0
		for row in old.rows:
			for col in old.cols:
				differ += int(old.grid()[row * old.cols + col] != larger.grid()[(row + more.y) * larger.cols + col + more.x])
		assert_eq(differ, 0, "nodes of %d with another height, %s cells added" % [old.rows * old.cols, more])

func test_note_3_route_28_runs_unbroken_from_downtown_to_its_north_end() -> void:
	if not _is_loaded():
		return
	assert_true(_built.data.anchors.has(&"route_28_north_end"), "the anchor is there")
	if not _built.data.anchors.has(&"route_28_north_end"):
		return
	var road := _built_road_of(_built, &"route_28")
	assert_eq(_built.data.anchors[&"route_28_north_end"]["name"], "Tarentum, Route 28's end")
	assert_lt(road.at(road.length()).distance_to(_built.anchors_game[&"route_28_north_end"]), 0.5, "metres from where the road ends to the anchor")
	assert_gt(road.length() - MapStreets.metres_on(road.line, _game(OLD_END[0], OLD_END[1])), 4000.0, "metres it goes on past its old end")
	# On its way out it is one line: a drive leaves Downtown, comes onto it, and stays on it to the end.
	var legs := _built.roads.legs(&"downtown_centre", &"route_28_north_end")
	assert_gt(legs.size(), 0, "there is a way")
	if legs.is_empty():
		return
	var on_it := legs.map(func(leg: MapGraph.Leg) -> StringName: return leg.road.id)
	assert_eq(on_it.count(&"route_28"), 1, "the drive goes onto it once: %s" % [on_it])
	assert_eq(on_it[on_it.size() - 1], &"route_28", "and never leaves it")
	assert_almost_eq(legs[legs.size() - 1].to_m, road.length(), 1.0, "metres along it where the drive ends")

func test_note_3_the_drive_to_its_north_end_is_the_last_of_the_list_and_takes_4_to_6_minutes() -> void:
	if not _is_loaded():
		return
	assert_eq(_built.data.targets.size(), 13, "listed drives")
	var last := _built.data.targets[_built.data.targets.size() - 1]
	assert_eq([last["from"], last["to"], last["kinds"], last["min_s"], last["max_s"]], [&"downtown_centre", &"route_28_north_end", [] as Array[StringName], 240.0, 360.0])
	assert_between(_built.roads.drive_time(&"downtown_centre", &"route_28_north_end"), 240.0, 360.0, "seconds")

## Where two roads of the map meet, as metres along the first: every place.
func _meetings_of(a: StringName, b: StringName) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for junction in _built.roads.junctions:
		if junction.a.id == a and junction.b.id == b:
			out.append({"m": junction.a_m, "at": junction.a.at(junction.a_m), "interchange": junction.interchange})
		elif junction.b.id == a and junction.a.id == b:
			out.append({"m": junction.b_m, "at": junction.b.at(junction.b_m), "interchange": junction.interchange})
	return out

## A car that leaves the road goes round and comes back to it, and nowhere has to turn in its own length.
func test_note_3_in_springdale_township_and_at_the_end_a_street_leads_round_and_back() -> void:
	if not _is_loaded():
		return
	for exit: String in EXITS:
		var by: StringName = EXITS[exit]["by"]
		var off := _meetings_of(&"route_28", by)
		assert_eq(off.size(), 1, "%s: places where %s meets Route 28" % [exit, by])
		if off.size() != 1:
			continue
		assert_true(off[0]["interchange"], "%s: an interchange" % exit)
		assert_lt(_game(EXITS[exit]["at"][0], EXITS[exit]["at"][1]).distance_to(off[0]["at"]), 1.0, "%s: metres from where it should be" % exit)
		var ring: Array = EXITS[exit]["round"]
		for i in ring.size():
			var road := _built_road_of(_built, ring[i])
			var before := _meetings_of(ring[i], ring[i - 1])
			var after := _meetings_of(ring[i], ring[(i + 1) % ring.size()])
			assert_eq([before.size(), after.size()], [1, 1], "%s: %s meets the one before and the one after" % [exit, ring[i]])
			if road == null or before.size() != 1 or after.size() != 1:
				continue
			assert_gt(absf(after[0]["m"] - before[0]["m"]), 15.0, "%s: metres of %s on the way round" % [exit, ring[i]])
			# From this road into the next, over the 8 m to either side of where they meet.
			var next := _built_road_of(_built, ring[(i + 1) % ring.size()])
			var on := _meetings_of(next.id, ring[i])[0]["m"] as float
			var out := _meetings_of(next.id, ring[(i + 2) % ring.size()])
			if out.is_empty():
				continue
			var into := after[0]["at"] as Vector2 - road.at(after[0]["m"] - 8.0 * signf(after[0]["m"] - before[0]["m"]))
			var goes := -1.0 if i == ring.size() - 1 else signf(out[0]["m"] - on)    # both first roads begin at the end that the car goes back to
			var onward := next.at(on + 8.0 * goes) - next.at(on)
			assert_lte(rad_to_deg(absf(into.angle_to(onward))), 105.0, "%s: degrees from %s into %s" % [exit, ring[i], next.id])

## The turns at the exit in Springdale township, over the 8 m to either side of where the two meet. The turn off Route 28
## and the turn back onto it the way the car came are one corner, driven the two ways: so there is one for each end.
func test_note_3_a_car_turns_off_route_28_onto_pillow_avenue_and_back_onto_it() -> void:
	if not _is_loaded():
		return
	var highway := _built_road_of(_built, &"route_28")
	var street := _built_road_of(_built, &"pillow_ave")
	var off := _meetings_of(&"route_28", &"pillow_ave")
	assert_eq(off.size(), 1, "places where they meet")
	if off.size() != 1:
		return
	var on_highway: float = off[0]["m"]
	var on_street: float = _meetings_of(&"pillow_ave", &"route_28")[0]["m"]
	assert_lt(on_street, 1.0, "metres along Pillow Avenue to where they meet")
	var down := street.at(on_street + 8.0) - street.at(on_street)
	for from: Array in [["Downtown", -8.0], ["Tarentum", 8.0]]:
		var into := highway.at(on_highway) - highway.at(on_highway + from[1])
		assert_lte(rad_to_deg(absf(into.angle_to(down))), 105.0, "degrees between Route 28, on the side of %s, and Pillow Avenue" % from[0])

func test_note_3_the_exits_are_streets_and_no_highway() -> void:
	if not _is_loaded():
		return
	for exit: String in EXITS:
		for id: StringName in EXITS[exit]["round"]:
			if id != &"route_28":
				assert_eq(_road(id)["kind"], &"local", str(id))
				assert_string_contains(_road(id)["source"], "the owner's round 3 note 3")

func test_note_3_no_bend_of_the_new_part_is_tighter_than_80_m() -> void:
	if not _is_loaded():
		return
	var road := _built_road_of(_built, &"route_28")
	var from := MapStreets.metres_on(road.line, _game(OLD_END[0], OLD_END[1]))
	# From 25 places a metre apart, so that no bend hides between two of the steps it is measured by.
	for shift in 25:
		var points := MapGeo.resample(road.piece(from - shift, road.length()), MapRoads.BEND_STEP_M)
		var least := INF
		var at := Vector2.ZERO
		for i in range(2, points.size() - 1):
			var into := points[i - 1] - points[i - 2]
			var out := points[i] - points[i - 1]
			var radius := into.length() * out.length() * points[i].distance_to(points[i - 2]) / maxf(2.0 * absf(into.cross(out)), 0.001)
			if radius < least:
				least = radius
				at = points[i - 1]
		assert_gte(least, PARKWAY_BEND_M, "metres of the tightest bend, at %s" % at.round())

## 7,000 m from the Point is as far as the map may go. What note 3 takes past it is listed, each thing with its own
## distance and no more, and the rule itself stays.
func test_note_3_what_lies_past_7_km_is_listed_and_the_rule_stays() -> void:
	if not _is_loaded():
		return
	assert_eq(MapPlaceChecks.FARTHEST_M, 7000.0)
	var past := {}
	for thing in MapPlaceChecks.farthest(_built):
		if thing["past"] > 0:
			past[thing["key"]] = thing["far_m"]
	var keys := past.keys()
	keys.sort()
	assert_eq(keys, ["anchor route_28_north_end", "road east_st", "road route_28", "road west_eighth_ave", "road west_ninth_ave"])
	var listed := {}
	for entry in _built.data.exceptions:
		if entry["check"] == &"reach":
			listed[entry["entry"]] = entry["limit"]
			assert_gt(str(entry["reason"]).length(), 60, "%s says why" % entry["entry"])
	assert_eq(listed.size(), past.size(), "exceptions for distance")
	for key: String in past:
		assert_true(listed.has(key), "%s is listed" % key)
		assert_almost_eq(float(listed.get(key, 0.0)), past[key], 0.1, "%s: its limit is its own distance" % key)

# --- "Add the Panther Hollow bridge." ---

const BRIDGE := &"panther_hollow_bridge"
const SCHENLEY_DRIVE := "pin:schenley-park-schenley-drive"
const PANTHER_HOLLOW_ROAD := "pin:schenley-park-panther-hollow-road"
## Where the bridge's road comes to the Boulevard of the Allies: the one of its points where it turns back.
const AT_BOULEVARD: Array[float] = [40.435104, -79.947264]
## The deck is this far above the lowest ground under it, at the least, and climbs no more than this in a hundred.
const DECK_LEAST_M := 10.0
const DECK_PCT := 8.0
## A walker needs this much room under the deck.
const HEADROOM_M := 3.0

func test_the_panther_hollow_bridge_is_the_whole_of_its_row_with_one_bridge_between_the_edges_of_the_hollow() -> void:
	if not _is_loaded():
		return
	var entry := _road(BRIDGE)
	if entry.is_empty():
		return
	assert_eq([entry["name"], entry["kind"]], ["Panther Hollow Bridge", &"local"])
	assert_string_starts_with(entry["source"], "road:wilmot-rd")
	var row := _built.ref.line_real(&"road:wilmot-rd")
	var points: PackedVector2Array = entry["points_real"]
	assert_almost_eq(MapGeo.polyline_length(points), MapGeo.polyline_length(row), 1.0, "metres of it, and of its row")
	for p in row:
		assert_lt(MapGeo.distance_to_polyline(p, points), 1.0, "metres from a point of the row to it")
	assert_eq(entry["spans"].size(), 1, "bridges on it")
	var link := _entry(_built.data.links, BRIDGE, "link")
	assert_eq([link.get("name"), link.get("kind"), link.get("road")], ["Panther Hollow Bridge", &"bridge", BRIDGE])

## The hollow lies under it, and the deck does not follow the ground down into it.
func test_the_deck_of_the_panther_hollow_bridge_stands_10_m_over_the_hollow_and_is_nearly_level() -> void:
	if not _is_loaded():
		return
	var road := _built_road_of(_built, BRIDGE)
	if road == null or road.spans.size() != 1:
		return
	var span := road.spans[0]
	var lowest := INF
	var lowest_m := 0.0
	var steepest := 0.0
	for metres in range(ceili(span[0]), floori(span[1]) + 1):
		var ground := _built.heights.height_at(road.at(metres))
		if ground < lowest:
			lowest = ground
			lowest_m = metres
		if metres > ceili(span[0]):
			steepest = maxf(steepest, 100.0 * absf(_built.roads.height_at(BRIDGE, metres) - _built.roads.height_at(BRIDGE, metres - 1.0)))
	gut.p("The deck is at %.1f m over ground of %.1f m, %.0f m along a road of %.0f; its steepest is %.1f %%" % [
		_built.roads.height_at(BRIDGE, lowest_m), lowest, lowest_m, road.length(), steepest])
	assert_gte(_built.roads.height_at(BRIDGE, lowest_m) - lowest, DECK_LEAST_M, "metres from the lowest ground under the deck up to it")
	assert_lte(steepest, DECK_PCT, "percent, at the steepest of the deck")
	for end in 2:    # each end is within 2 m of the ground it lands on
		assert_almost_eq(_built.roads.height_at(BRIDGE, span[end]), _built.heights.height_at(road.at(span[end])), 2.0, "metres over the river, of an end of the bridge and of the ground there")

func test_a_car_drives_from_forbes_avenue_by_schenley_drive_over_the_bridge_to_the_boulevard_and_to_panther_hollow_road() -> void:
	if not _is_loaded():
		return
	var road := _built_road_of(_built, BRIDGE)
	if road == null or road.spans.size() != 1:
		return
	var on_deck := road.at((road.spans[0][0] + road.spans[0][1]) / 2.0)
	var forbes := _built.roads.line(&"forbes_ave")
	var from := MapStreets.place_on(forbes, MapStreets.metres_on(forbes, road.at(road.length())))    # the place on Forbes Avenue nearest the park's end of the road
	var into_park := Ways.street_way(_built, from, on_deck)
	assert_gt(into_park.size(), 2, "there is a way: %s" % [into_park])
	if into_park.size() > 2:
		assert_eq(into_park[0], "forbes_ave")
		assert_eq(into_park.slice(into_park.size() - 2), PackedStringArray([SCHENLEY_DRIVE, String(BRIDGE)]))
	var boulevard := _built_road_of(_built, &"blvd_of_the_allies")
	var on_boulevard := boulevard.at(MapStreets.metres_on(boulevard.line, _game(AT_BOULEVARD[0], AT_BOULEVARD[1])) + 60.0)
	assert_eq(Ways.street_way(_built, on_deck, on_boulevard), PackedStringArray([String(BRIDGE), "blvd_of_the_allies"]))
	assert_eq(Ways.street_way(_built, on_boulevard, on_deck), PackedStringArray(["blvd_of_the_allies", String(BRIDGE)]), "and back")
	var drive := _entry_of_drive(PANTHER_HOLLOW_ROAD)
	if drive == null:
		return
	var in_hollow_road := MapStreets.place_on(drive.line, 60.0)
	assert_eq(Ways.street_way(_built, on_boulevard, in_hollow_road), PackedStringArray(["blvd_of_the_allies", String(BRIDGE), PANTHER_HOLLOW_ROAD]))
	assert_eq(Ways.street_way(_built, in_hollow_road, on_boulevard), PackedStringArray([PANTHER_HOLLOW_ROAD, String(BRIDGE), "blvd_of_the_allies"]), "and back")

func _entry_of_drive(id: String) -> MapStreets.Street:
	for street in _built.streets.streets:
		if street.id == StringName(id):
			return street
	fail_test("there is no drive %s" % id)
	return null

## Its road turns back at the Boulevard, as the real one does. The ways that a car takes there turn gently.
func test_a_car_turns_no_more_than_100_degrees_between_the_boulevard_and_either_leg_of_the_bridges_road() -> void:
	if not _is_loaded():
		return
	var road := _built_road_of(_built, BRIDGE)
	var meetings := _meetings_of(BRIDGE, &"blvd_of_the_allies")
	assert_eq(meetings.size(), 1, "places where it meets the Boulevard of the Allies")
	if road == null or meetings.size() != 1:
		return
	var at: float = meetings[0]["m"]
	assert_false(meetings[0]["interchange"], "a plain junction")
	assert_lt(road.at(at).distance_to(_game(AT_BOULEVARD[0], AT_BOULEVARD[1])), 1.0, "metres from where they should meet")
	var boulevard := _built_road_of(_built, &"blvd_of_the_allies")
	var on: float = _meetings_of(&"blvd_of_the_allies", BRIDGE)[0]["m"]
	assert_lt(on, 1.0, "metres along the Boulevard: they meet at its end")
	var out := boulevard.at(on + 8.0) - boulevard.at(on)
	for leg: float in [-8.0, 8.0]:
		assert_lte(rad_to_deg(absf((-out).angle_to(road.at(at + leg) - road.at(at)))), 100.0, "degrees from the Boulevard onto the leg %s" % ("to Panther Hollow Road" if leg < 0.0 else "to the bridge"))

## A walker goes under the deck and has no way up onto it.
func test_a_path_of_schenley_park_passes_under_the_panther_hollow_bridge_and_does_not_join_it() -> void:
	if not _is_loaded():
		return
	var road := _built_road_of(_built, BRIDGE)
	if road == null or road.spans.size() != 1:
		return
	var under := PackedStringArray()
	for i in _built.streets.streets.size():
		var street := _built.streets.streets[i]
		for k in range(1, street.line.size()):
			for j in range(1, road.line.size()):
				var at: Variant = MapGeo.segment_crossing(street.line[k - 1], street.line[k], road.line[j - 1], road.line[j])
				if at == null or not road.in_span(MapStreets.metres_on(road.line, at)):
					continue
				var room := _built.roads.height_at(BRIDGE, MapStreets.metres_on(road.line, at)) - MapFootWays.height_on(street, MapStreets.metres_on(street.line, at))
				assert_eq([street.kind, street.ground], [&"path", &"schenley_park"], "%s goes under the bridge" % street.id)
				assert_gte(room, HEADROOM_M, "metres from %s up to the deck" % street.id)
				under.append(String(street.id))
	gut.p("under the bridge: %s" % ", ".join(under))
	assert_gt(under.size(), 0, "paths under the bridge")
	for join in _built.streets.joins:
		if join.with_road == BRIDGE:
			assert_false(road.in_span(join.with_m, MapRoads.TOUCH_M), "%s joins the road on its bridge" % _built.streets.streets[join.street].id)

func test_no_listed_drive_changes_when_the_panther_hollow_bridge_is_taken_out() -> void:
	if not _is_loaded():
		return
	var tables := _tables()
	var roads: Array = tables["roads"].filter(func(road: Dictionary) -> bool: return StringName(road["id"]) != BRIDGE)
	assert_eq(roads.size(), tables["roads"].size() - 1, "roads without it")
	tables["roads"] = roads
	tables["map"]["links"] = tables["map"]["links"].filter(func(link: Dictionary) -> bool: return StringName(link["id"]) != BRIDGE)
	_assert_drives_are_those_of(tables)

# --- What the two notes leave as it was ---

func test_no_listed_drive_changes_when_the_roads_of_notes_1_and_2_are_taken_out() -> void:
	if not _is_loaded():
		return
	var tables := _tables()
	tables["roads"] = tables["roads"].filter(func(road: Dictionary) -> bool: return not StringName(road["id"]) in PARK_ROADS)
	for road: Dictionary in tables["roads"]:
		if road["id"] == "bunkerhill_st":    # up to North Highland Avenue, as it was before note 2
			road["points_real"] = road["points_real"].slice(0, 3)
		for field: String in ["joins", "passes"]:
			road[field] = road.get(field, []).filter(func(entry: Dictionary) -> bool: return not StringName(entry["with"]) in PARK_ROADS)
	assert_eq(tables["roads"].size(), _built.roads.roads.size() - PARK_ROADS.size(), "roads without the three")
	_assert_drives_are_those_of(tables)

## The listed drives take as long on the map as on one built from these tables.
func _assert_drives_are_those_of(tables: Dictionary) -> void:
	var without := MapBuild.build_from(MapData.from_tables(tables, _built.ref), _built.ref, false)
	assert_eq(without.data.errors, PackedStringArray())
	if not without.data.errors.is_empty():
		return
	assert_eq(_built.data.targets.size(), 13, "listed drives: 12 until note 3")
	for target in _built.data.targets:
		assert_almost_eq(_built.roads.drive_time(target["from"], target["to"], target["kinds"]),
			without.roads.drive_time(target["from"], target["to"], target["kinds"]), 0.001, "%s > %s" % [target["from"], target["to"]])

func test_every_park_keeps_nine_tenths_of_its_paths() -> void:
	if not _is_loaded():
		return
	for park: StringName in PATHS_M:
		var metres := 0.0
		for street in _built.streets.streets:
			if street.ground == park and street.kind == &"path":
				metres += MapGeo.polyline_length(street.line)
		assert_gte(metres, HIGHLAND_PARK_PATHS_M if park == &"highland_park" else PATHS_KEPT * PATHS_M[park], "metres of paths in %s" % park)

# --- Task 4: the main roads go on ---

## An end of a road is no dead end when another road for cars meets the road within this of it, along the road.
const END_MEETS_WITHIN_M := 30.0
## The ends of main roads and boulevards where no road for cars meets them, by "id:first" or "id:last". At each of these
## the street of that name in the Census ends too, which the test measures: it is a real end of the street, and what
## carries on from it, if anything does, is a street of another name that the map does not hold as a road.
const ENDS_OF_THEIR_STREETS: Array[String] = [
	"steubenville_pike:last",
	"cochran_rd:first",
	"sixty_second_st:first",
	"grant_ave:last",
	"banksville_rd:last",
	"mount_pleasant_rd:first",
	"blvd_of_the_allies:last",
	"saw_mill_run_blvd:first",
	"saw_mill_run_blvd:last",
	"penn_ave:first",
	"forbes_ave:last",
	"carson_st:first",
	"murray_ave:first",
	"liberty_ave:first",
	"centre_ave:last",
	"walnut_st:last",
	"north_shore_dr:last",
	"grandview_ave:first",
	"grandview_ave:last",
	"broadway_ave:first",
	"perrysville_ave:last",
	"california_ave:last",
	"lowrie_st:first",
	"lowrie_st:last",
	"brownsville_rd:last",
	"brookline_blvd:last",
	"noblestown_rd:first",
	"chartiers_ave:last",
	"warrington_ave:last",
	"arlington_ave:last",
	"frankstown_ave:first",
	"frankstown_ave:last",
	"lincoln_ave:last",
	"mifflin_rd:first",
	"main_st_sharpsburg:first",
	"freeport_rd:first",
	"johnston_ave:last",
	"lebanon_church_rd:first",
	"lebanon_church_rd:last",
	"allegheny_ave:last",
	"hazelwood_ave:first",
	"south_main_st:last",
]
## And the ends that stop short of the end of their street's line, each with why.
const ENDS_SHORT_OF_THEIR_STREETS: Dictionary = {
	"mcknight_rd:first": "a stub 300 m past the north edge of Ross Township: the road goes on out of the map there",
	"william_penn_hwy:first": "a stub 600 m east of where the parkway's row crosses it a second time in Monroeville: the highway goes on out of the map there",
	"william_penn_hwy:last": "a stub 600 m west of where the parkway ends on it in Monroeville: the map holds the highway only there",
	"washington_rd:last": "a stub 800 m past the centre of Mt. Lebanon: the road goes on out of the map there",
	"route_837:first": "the east end of the stretch through Homestead and Munhall: the route goes on up the river out of the map",
	"ohio_river_blvd:first": "200 m short of the edge of the city, where the ground falls 45 m and a boulevard would stand on a bank 9 m high: the boulevard goes on out of the map there",
}

## The ends of main roads and boulevards that no other road for cars meets: "id:first" or "id:last" -> the end, in
## real metres.
func _dead_ends() -> Dictionary:
	var out := {}
	for k in _built.roads.roads.size():
		var road := _built.roads.roads[k]
		if not road.kind in [&"main", &"boulevard"]:
			continue
		var points: PackedVector2Array = _built.data.roads[k]["points_real"]
		for is_last: bool in [false, true]:
			var end_m := road.length() if is_last else 0.0
			var is_met := false
			for junction in _built.roads.junctions:
				if junction.a != road and junction.b != road:
					continue
				var other := junction.b if junction.a == road else junction.a
				var at_m := junction.a_m if junction.a == road else junction.b_m
				is_met = is_met or (MapRoads.CAR_KINDS.has(other.kind) and absf(at_m - end_m) <= END_MEETS_WITHIN_M)
			if not is_met:
				out["%s:%s" % [road.id, "last" if is_last else "first"]] = points[points.size() - 1] if is_last else points[0]
	return out

## How far along a road another one meets it, or -1 when it does not.
func _metres_where(road: MapRoads.Road, other: StringName) -> float:
	for junction in _built.roads.junctions:
		if junction.a == road and junction.b.id == other:
			return junction.a_m
		if junction.b == road and junction.a.id == other:
			return junction.b_m
	return -1.0

func test_no_main_road_or_boulevard_ends_nowhere_but_those_listed_with_a_reason() -> void:
	if not _is_loaded():
		return
	var dead := _dead_ends()
	var row := RegEx.create_from_string("^road:[a-z0-9-]+")
	for end: String in dead:
		assert_true(end in ENDS_OF_THEIR_STREETS or ENDS_SHORT_OF_THEIR_STREETS.has(end), "%s is a dead end, and is not listed with a reason" % end)
	for end: String in ENDS_OF_THEIR_STREETS:
		assert_true(dead.has(end), "%s is listed as a dead end, and is none" % end)
		if not dead.has(end):
			continue
		var found := row.search(_road(StringName(end.get_slice(":", 0)))["source"])
		assert_not_null(found, "%s: its source begins with its row" % end)
		if found != null:
			var line := _built.ref.line_real(StringName(found.get_string()))
			assert_lt(minf(dead[end].distance_to(line[0]), dead[end].distance_to(line[line.size() - 1])), 1.0,
				"%s: metres from the end of its street's line in the Census" % end)
	for end: String in ENDS_SHORT_OF_THEIR_STREETS:
		assert_true(dead.has(end), "%s is listed as a dead end, and is none" % end)
		assert_gt(str(ENDS_SHORT_OF_THEIR_STREETS[end]).length(), 40, "%s: its reason" % end)

## The three ends that the owner's eye fell on go on to the next road of the map, each by a street of the Census under
## its own name.
func test_south_negley_bates_and_beechwood_go_on_to_the_next_road() -> void:
	if not _is_loaded():
		return
	var dead := _dead_ends()
	for end: String in ["south_negley_ave:last", "bates_st:last", "beechwood_blvd:last", "blvd_of_the_allies:first",
			"south_bouquet_st:first", "south_bouquet_st:last", "aylesboro_ave:first", "aylesboro_ave:last"]:
		assert_false(dead.has(end), "%s is a dead end" % end)
	assert_eq(_road(&"aylesboro_ave")["name"], "Aylesboro Avenue")
	assert_eq(_road(&"south_bouquet_st")["name"], "South Bouquet Street")
	for way: Array in [[&"south_negley_ave", &"aylesboro_ave", &"murray_ave"], [&"bates_st", &"south_bouquet_st", &"forbes_ave"],
			[&"beechwood_blvd", &"greenfield_ave"]]:
		var first := _built_road_of(_built, way[0])
		var last := _built_road_of(_built, way[way.size() - 1])
		var meets := _metres_where(last, way[way.size() - 2])
		assert_gte(meets, 0.0, "%s meets %s" % [last.id, way[way.size() - 2]])
		if meets < 0.0:
			continue
		var from := first.at(first.length() - 60.0)
		var to := last.at(meets + 40.0)
		assert_eq(Ways.street_way(_built, from, to), PackedStringArray(way), "the way from the end of %s on" % first.id)
		way.reverse()
		assert_eq(Ways.street_way(_built, to, from), PackedStringArray(way), "and back")
	# South Bouquet Street is a road now, and no pin beside it; Aylesboro Avenue's pin is still laid, up to the road
	for street in _built.streets.streets:
		assert_false(String(street.id).contains("south-bouquet"), "%s is laid as a pin" % street.id)
	# Aylesboro Avenue is as long as it was when all of it was the pin: the pin from its west end up to the road, and
	# the road on to Shady Avenue. A pin is laid in one piece, so a road to Murray Avenue alone would leave a hole.
	var pin := _street_of(&"pin:squirrel-hill-north-aylesboro-avenue")
	var road := _built_road_of(_built, &"aylesboro_ave")
	if pin != null:
		assert_almost_eq(pin.line[0].distance_to(Vector2(2413.9, 103.7)), 0.0, 1.0, "metres from where the pin began before to where it begins")
		assert_lt(pin.line[pin.line.size() - 1].distance_to(road.line[0]), 0.5, "metres from the pin's east end to the road's west end")
		assert_almost_eq(road.line[road.line.size() - 1].distance_to(Vector2(2672.8, 59.1)), 0.0, 1.0, "metres from where the pin ended before to where the road ends")
		assert_almost_eq(MapGeo.polyline_length(pin.line) + road.length(), 264.0, 3.0, "metres of Aylesboro Avenue, which were 264")

# --- Task 4: one more way onto the trail ---

## Until round 4 the trail had no way in between the South Side's and Homestead's for 2,233 m, 1,500 m of it beside
## Carson Street. The path is laid where the street is level with the trail, so that it pulls neither to the other.
func test_carson_street_has_a_way_onto_the_trail_where_the_two_are_level() -> void:
	if not _is_loaded():
		return
	var path := _road(&"carson_st_access")
	if path.is_empty():
		return
	assert_string_starts_with(path["source"], "hand: approved by the owner on 2026-12-30")
	var trail := _built_road_of(_built, &"great_allegheny_passage")
	var carson := _built_road_of(_built, &"carson_st")
	var ways_in := {}
	for id: StringName in [&"south_side_access", &"carson_st_access", &"homestead_access"]:
		ways_in[id] = _metres_where(trail, id)
		assert_gte(ways_in[id], 0.0, "%s meets the trail" % id)
	assert_gt(ways_in[&"homestead_access"] - ways_in[&"south_side_access"], 2000.0, "metres of trail from the South Side's way in to Homestead's")
	assert_lt(ways_in[&"carson_st_access"] - ways_in[&"south_side_access"], 1400.0, "metres of trail from the South Side's way in to Carson Street's")
	assert_lt(ways_in[&"homestead_access"] - ways_in[&"carson_st_access"], 1400.0, "metres of trail from Carson Street's way in to Homestead's")
	var at_street := _metres_where(carson, &"carson_st_access")
	assert_gte(at_street, 0.0, "the path meets Carson Street")
	assert_almost_eq(_built.roads.height_at(&"carson_st", at_street), _built.roads.height_at(&"great_allegheny_passage", ways_in[&"carson_st_access"]), 0.5,
		"how high Carson Street runs where the path meets it, against the trail")
	assert_lt(_built.roads.steepest_pct(&"carson_st_access"), MapRoads.CAP_PCT[&"trail"], "the path's steepest slope")
	for landmark in _built.data.landmarks:
		assert_false(String(landmark["id"]).begins_with("carson_st"), "%s: the path has no trailhead and no parking" % landmark["id"])

# --- Task 4: roads keep apart ---

## The pairs of roads that lay on each other at the end of round 3 and were moved apart, each as [the road that was
## moved, the other]. Second Avenue has the river in its way for 107 m, and there the parkway was moved. Wherever
## California Avenue is moved, the side streets of Brighton Heights are laid anew and Riverview Park loses its paths,
## so the boulevard was moved. Forbes Avenue gives way to no road, and the Boulevard of the Allies has Fifth Avenue on
## its other side there, 25 m from Forbes: that pair is the one listed exception.
const MOVED_APART: Array[Array] = [
	[&"second_ave", &"blvd_of_the_allies"], [&"second_ave", &"parkway_east"], [&"parkway_east", &"second_ave"],
	[&"ohio_river_blvd", &"california_ave"]]
const NO_ROOM: Array[String] = ["blvd_of_the_allies x forbes_ave"]
## A road moved by hand lies this near the row it names at most, in metres of the map.
const MOVED_MOST_M := 40.0

var _round_4: Array[Dictionary] = []

func _check_of_round_4(id: StringName) -> Dictionary:
	if _round_4.is_empty():
		_round_4 = MapChecks.run(_built, 4)
	for result in _round_4:
		if result["id"] == id:
			return result
	fail_test("there is no check %s" % id)
	return {}

func test_no_two_roads_lie_on_each_other_but_the_one_pair_that_has_no_room() -> void:
	if not _is_loaded():
		return
	var check := _check_of_round_4(&"roads_apart")
	if check.is_empty():
		return
	assert_eq(check["state"], "excepted", ", ".join(check["entries"].slice(0, 4)))
	var listed: Array[String] = []
	for entry in _built.data.exceptions:
		if entry["check"] == &"roads_apart":
			listed.append(entry["entry"])
			assert_gt(str(entry["reason"]).length(), 60, "%s says why" % entry["entry"])
			# Between its two crossings of Forbes Avenue, 100 m apart, all of it counts: 98 m.
			assert_lte(float(entry["limit"]), 99.0, "%s: metres that it may run beside the other" % entry["entry"])
	assert_eq(listed, NO_ROOM)

func test_a_road_moved_off_another_stays_within_40_m_of_its_row_and_out_of_the_river() -> void:
	if not _is_loaded():
		return
	var moved := {}
	for pair: Array in MOVED_APART:
		moved[pair[0]] = true
	for id: StringName in moved:
		var entry := _road(id)
		var road := _built_road_of(_built, id)
		if entry.is_empty() or road == null:
			continue
		assert_string_contains(entry["source"], "by hand: round 4 moved it")
		var row := _built.warp.line_to_game(_built.ref.line_real(StringName(String(entry["source"]).get_slice(",", 0).get_slice(".", 0))))
		var farthest := 0.0
		var wettest := 0.0
		for at in MapGeo.resample(road.line, 5.0):
			farthest = maxf(farthest, MapGeo.distance_to_polyline(at, row))
			if not road.in_span(MapStreets.metres_on(road.line, at)):
				wettest = maxf(wettest, MapRoadChecks.out_from_shore(_built, at))
		# The least of them is Ohio River Boulevard, three of whose points were moved, by 7 m at most.
		assert_gt(farthest, 3.0, "%s: metres that it was moved off its row" % id)
		assert_lte(farthest, MOVED_MOST_M, "%s: metres that it lies off its row at most" % id)
		assert_eq(wettest, 0.0, "%s: metres that it lies out in a river" % id)

## Second Avenue keeps the river's side of the parkway east of where the two meet, and Ohio River Boulevard the
## river's side of California Avenue: a road moved aside is moved on its own side.
func test_a_road_moved_off_another_keeps_its_own_side_of_it() -> void:
	if not _is_loaded():
		return
	var sides := {
		"second_ave east of the parkway's ramp": [&"second_ave", &"parkway_east", 780.0, 1000.0, 1.0],
		"second_ave by the boulevard": [&"second_ave", &"blvd_of_the_allies", 60.0, 250.0, -1.0],
		"second_ave north of the Hot Metal Bridge": [&"second_ave", &"parkway_east", 1325.0, 1365.0, 1.0],
		"parkway_east east of where it meets the avenue, where the parkway was moved": [&"parkway_east", &"second_ave", 1180.0, 1280.0, -1.0],
		"ohio_river_blvd": [&"ohio_river_blvd", &"california_ave", 560.0, 760.0, -1.0]}
	for name: String in sides:
		var road := _built_road_of(_built, sides[name][0])
		var other := _built_road_of(_built, sides[name][1])
		if road == null or other == null:
			continue
		var along: float = sides[name][2]
		while along <= sides[name][3]:
			var at := road.at(along)
			var other_m := other.nearest_m(at, 0.0, other.length())
			var heading := other.at(minf(other_m + 1.0, other.length())) - other.at(maxf(other_m - 1.0, 0.0))
			assert_eq(signf(heading.cross(at - other.at(other_m))), sides[name][4], "%s at %.0f m: the side of the other road that it is on" % [name, along])
			# The rule allows two roads to run nearer than APART_M for 60 m: Ohio River Boulevard still runs 10 m from
			# California Avenue for 28 m, between two of the points that were moved.
			assert_gte(at.distance_to(other.at(other_m)), MapRoadChecks.APART_M - 2.5, "%s at %.0f m: metres from the other road" % [name, along])
			along += 20.0

# --- Task 4: a parkway's bends ---

## The roads of the parkway kind, which a car drives at 60 mph. Before round 4 they had 28 bends tighter than 80 m, as
## MapRoads.bends() counts them: Parkway West 6, Parkway East 7, Parkway North 8, Route 28 4, Crosstown Boulevard 3.
const PARKWAYS: Array[StringName] = [&"parkway_west", &"parkway_east", &"parkway_north", &"route_28", &"crosstown_blvd"]
## The one bend that moving the road 30 m does not ease to 80 m: the corner at Banksville, 40 m before.
const BEND_LEFT := "parkway_west, banksville_centre"
## A road's points are moved no farther than this to ease a bend, in metres of the map.
const EASED_MOST_M := 30.0

func test_every_bend_of_a_parkway_has_80_m_but_the_corner_at_banksville_which_is_listed_with_its_speed() -> void:
	if not _is_loaded():
		return
	var tight: Array[String] = []
	for id in PARKWAYS:
		assert_eq(_built_road_of(_built, id).kind, &"parkway", str(id))
		for bend in _built.roads.bends(id, MapRoadChecks.BEND_LEAST_M):
			tight.append("%s %.0f m at %s" % [id, bend["radius_m"], (bend["at"] as Vector2).round()])
			assert_eq(id, &"parkway_west", "the road of the bend left")
			assert_lt((bend["at"] as Vector2).distance_to(Vector2(-732.0, 1038.0)), 120.0, "metres from the corner at Banksville to the bend left")
			assert_gte(bend["radius_m"], 76.0, "metres of the bend left, which were 40")
			assert_gte(MapRoadChecks.holds_mph(bend["radius_m"]), 60.0, "the speed that a car holds it at")
	assert_between(tight.size(), 1, 2, "bends under 80 m, all of them of the one corner: %s" % ", ".join(tight))
	var check := _check_of_round_4(&"bends")
	if check.is_empty():
		return
	assert_eq(check["state"], "excepted", ", ".join(check["entries"].slice(0, 4)))
	var listed: Array[String] = []
	for entry in _built.data.exceptions:
		if entry["check"] == &"bends":
			listed.append(entry["entry"])
			assert_string_contains(entry["reason"], "mph")
			assert_gte(float(entry["limit"]), 76.0, "%s: the radius it may have at least" % entry["entry"])
	assert_eq(listed, [BEND_LEFT])

func test_a_parkway_whose_bends_were_eased_lies_within_30_m_of_its_row() -> void:
	if not _is_loaded():
		return
	for id in PARKWAYS:
		var entry := _road(id)
		var road := _built_road_of(_built, id)
		if entry.is_empty() or road == null:
			continue
		assert_string_contains(entry["source"], "by hand: round 4 eased")
		var row := _built.warp.line_to_game(_built.ref.line_real(StringName(String(entry["source"]).get_slice(",", 0).get_slice(".", 0))))
		var farthest := 0.0
		for at in MapGeo.resample(road.line, 5.0):
			farthest = maxf(farthest, MapGeo.distance_to_polyline(at, row))
		assert_lte(farthest, EASED_MOST_M, "%s: metres of the map that it lies off its row at most" % id)

## Until review the parkway ran on along William Penn Highway for 117 m after it first met it, and the two joined three
## times there. Now it ends where it first comes to the highway: one join, at its very end, and nothing of it beside
## the highway but the last metres before that.
func test_the_parkway_east_ends_where_it_first_comes_to_william_penn_highway() -> void:
	if not _is_loaded():
		return
	var parkway := _built_road_of(_built, &"parkway_east")
	var highway := _built_road_of(_built, &"william_penn_hwy")
	if parkway == null or highway == null:
		return
	var meetings := _built.roads.meetings(&"parkway_east", &"william_penn_hwy")
	assert_eq(meetings.size(), 1, "places where the two meet")
	if meetings.size() == 1:
		assert_almost_eq(meetings[0], parkway.length(), 0.5, "metres along the parkway to the join: its end")
	assert_lt(MapGeo.distance_to_polyline(parkway.line[parkway.line.size() - 1], highway.line), 0.5, "metres from the parkway's end to the highway's line")
	var near := 0.0
	for at in MapGeo.resample(parkway.line, 2.0):
		near += 2.0 * float(MapGeo.distance_to_polyline(at, highway.line) < MapRoadChecks.APART_M)
	assert_lt(near, 25.0, "metres of the parkway within 12 m of the highway, all of them before its end")
	for bend in _built.roads.bends(&"parkway_east", MapRoadChecks.BEND_LEAST_M):
		fail_test("a bend of %.1f m at %s" % [bend["radius_m"], bend["at"]])
	assert_false(_road(&"parkway_east")["joins"].any(func(join: Dictionary) -> bool: return join["with"] == &"william_penn_hwy" and join.get("interchange", false)),
		"the join is a plain one")
	var seconds := _built.roads.drive_time(&"downtown_centre", &"monroeville_centre")
	assert_almost_eq(seconds, 253.865, 3.0, "seconds from Downtown to Monroeville, which were 253.865 before Task 4")

# --- More city steps: "City steps use your judgment to create an engaging environment" ---

## The flights there were before, each with its foot or head, its other end and its metres. They keep their places.
## Only the first end of Belasco Avenue's is 11.6 m from where it was, since Canton Avenue is laid and the streets by it changed.
const FIRST_FLIGHTS: Dictionary = {
	&"pin:south-side-slopes-south-30th-street-steps": [Vector2(1537.2, 826.0), Vector2(1588.1, 799.0), 83.1],
	&"pin:elliott-elbon-street-steps": [Vector2(-1185.2, 37.7), Vector2(-1203.9, 74.8), 41.9],
	&"pin:mount-washington-halpin-street-steps": [Vector2(102.2, 670.8), Vector2(117.4, 703.7), 36.3],
	&"pin:beltzhoover-laverne-street-steps": [Vector2(265.2, 1198.6), Vector2(251.7, 1157.3), 43.5],
	&"pin:spring-hill-city-view-steine-street-steps": [Vector2(778.3, -1160.5), Vector2(797.3, -1149.9), 26.8],
	&"pin:beechview-belasco-avenue-steps": [Vector2(-459.7, 1515.1), Vector2(-463.3, 1540.9), 40.4],
	&"pin:south-side-slopes-lauer-way-steps": [Vector2(881.6, 830.8), Vector2(908.5, 768.5), 69.3],
	&"pin:south-side-slopes-mary-street-steps": [Vector2(1576.5, 869.8), Vector2(1635.5, 852.5), 74.5],
	&"steps:lincoln_lemington_belmar:2920_-1070": [Vector2(2891.8, -1066.0), Vector2(2947.5, -1074.8), 56.4],
	&"steps:mount_washington:-178_938": [Vector2(-153.6, 911.9), Vector2(-201.6, 964.5), 71.2],
	&"steps:overbrook:560_2151": [Vector2(578.7, 2142.4), Vector2(541.8, 2160.1), 40.9],
	&"steps:mount_washington:-118_805": [Vector2(-137.2, 794.3), Vector2(-100.3, 817.0), 43.5],
	&"steps:mount_washington:-65_1104": [Vector2(-32.4, 1094.1), Vector2(-96.4, 1114.2), 67.4],
	&"steps:perry_north:-335_-2001": [Vector2(-359.2, -1978.3), Vector2(-307.2, -2019.9), 67.1],
	&"steps:west_mifflin:2649_3071": [Vector2(2646.2, 3021.1), Vector2(2662.6, 3118.0), 100.0]}
## How many flights an area has at least.
const FLIGHTS_IN: Dictionary = {&"south_side_slopes": 8, &"troy_hill": 3, &"fineview": 3, &"polish_hill": 3, &"beechview": 3, &"mount_washington": 3, &"spring_hill": 3}
## A flight is worth taking when the way round by street is so many times as long, or there is none.
const WORTH := 3.0

func _flights() -> Array[MapStreets.Street]:
	return _built.streets.streets.filter(func(street: MapStreets.Street) -> bool: return street.kind == &"steps")

func test_there_are_40_flights_of_steps_or_more_and_the_hills_have_their_share() -> void:
	if not _is_loaded():
		return
	var flights := _flights()
	assert_gte(flights.size(), 40, "flights on the map")
	var in_area := {}
	for steps in flights:
		in_area[steps.area] = in_area.get(steps.area, 0) + 1
	for area: StringName in FLIGHTS_IN:
		assert_gte(in_area.get(area, 0), FLIGHTS_IN[area], "flights in %s" % area)
	# Each area has as many as the map file asks for, and where it asks for none only those of the reference are laid.
	for area in _built.data.areas:
		if area["streets"].has("steps"):
			assert_eq(in_area.get(area["id"], 0), area["streets"]["steps"], "flights in %s, of those asked for" % area["id"])
		else:
			assert_false(flights.any(func(steps: MapStreets.Street) -> bool: return steps.area == area["id"] and not String(steps.id).begins_with("pin:")),
				"%s asks for no flights, and none is made there" % area["id"])

func test_the_flights_that_were_there_before_keep_their_names_and_places() -> void:
	if not _is_loaded():
		return
	var by_id := {}
	for steps in _flights():
		by_id[steps.id] = steps
	for id: StringName in FIRST_FLIGHTS:
		assert_true(by_id.has(id), "%s is there" % id)
		if by_id.has(id):
			var line: PackedVector2Array = by_id[id].line
			assert_lt(line[0].distance_to(FIRST_FLIGHTS[id][0]), 0.2, "%s starts where it did" % id)
			assert_lt(line[line.size() - 1].distance_to(FIRST_FLIGHTS[id][1]), 0.2, "%s ends where it did" % id)
			assert_almost_eq(MapGeo.polyline_length(line), FIRST_FLIGHTS[id][2], 0.2, "metres of %s" % id)

func test_half_the_flights_or_more_and_every_new_one_save_a_way_round_three_times_their_length() -> void:
	if not _is_loaded():
		return
	var streets := Ways.Streets.new(_built)
	var worth := 0
	var flights := _flights()
	for steps in flights:
		var length := MapGeo.polyline_length(steps.line)
		var round_m := streets.metres(steps.line[0], steps.line[steps.line.size() - 1])
		var is_worth := round_m >= WORTH * length
		worth += int(is_worth)
		assert_true(is_worth or FIRST_FLIGHTS.has(steps.id), "%s, %.0f m, with a way round of %.0f m" % [steps.id, length, round_m])
	assert_gte(worth, ceili(flights.size() / 2.0), "flights worth taking, of %d" % flights.size())
	gut.p("%d of %d flights are worth taking" % [worth, flights.size()])

## The streets and roads for cars that a flight joins at one of its ends. Another flight may begin or end there too.
func _joined_at(steps: int, metres: float) -> Array:
	var out := []
	for join in _built.streets.joins:
		for here: Array in [[join.street, join.street_m, join.with_road if join.with_road != &"" else join.with_street], [join.with_street, join.with_m, join.street]]:
			if here[0] == steps and absf(here[1] - metres) <= MapStreets.SAME_JOIN_M:
				if here[2] is StringName or _built.streets.streets[here[2]].kind == &"local":
					out.append(here[2])
	return out

func test_a_flight_leads_from_one_street_or_road_to_another() -> void:
	if not _is_loaded():
		return
	for i in _built.streets.streets.size():
		var steps := _built.streets.streets[i]
		if steps.kind != &"steps":
			continue
		var first := _joined_at(i, 0.0)
		var last := _joined_at(i, MapGeo.polyline_length(steps.line))
		assert_false(first.is_empty(), "%s joins a street or a road at its first end" % steps.id)
		assert_false(last.is_empty(), "%s joins a street or a road at its last end" % steps.id)
		assert_false(first.any(func(way: Variant) -> bool: return last.has(way)), "%s does not come back to the street it leaves" % steps.id)

func test_street_ways_gives_the_metres_of_a_way() -> void:
	var built := _two_roads_and(&"local", false)
	assert_almost_eq(Ways.Streets.new(built).metres(Vector2(20, 0), Vector2(180, 100)), 260.0, 0.01, "80 m, 100 m and 80 m")
	built.streets.joins.pop_back()
	assert_eq(Ways.Streets.new(built).metres(Vector2(20, 0), Vector2(180, 100)), INF, "no way")

# --- A landmark for every neighborhood ---

## The landmarks of round 4, of the list the owner approved: the area each stands in, its kind and the name it shows. What
## is called a fire hall, a school, a water tank or a corner church stands in for one that no row of the table places.
## Four that had such a stand-in are at the spots that the owner gave with the notes on round 4: see test_map_round5.gd.
const NEW_LANDMARKS: Dictionary = {
	&"bank_tower": [&"downtown", &"tower", "Bony Melon"],
	&"hospital_tower": [&"downtown", &"tower", "UPayMC"],
	&"glass_castle": [&"downtown", &"tower", "The Glass Castle"],
	&"old_courthouse": [&"downtown", &"hall", "The old courthouse"],
	&"point_fountain": [&"downtown", &"monument", "The fountain at the Point"],
	&"produce_terminal": [&"strip_district", &"building", "The produce terminal"],
	&"brewery_clock": [&"south_side_flats", &"tower", "The old brewery clock"],
	&"university_tower": [&"oakland", &"tower", "University of Picksburg"],
	&"dinosaur_museum": [&"oakland", &"hall", "Dinosaurs N'at Museum"],
	&"soldier_statue": [&"lawrenceville", &"statue", "The soldier statue"],
	&"forbes_murray_clock": [&"squirrel_hill", &"monument", "The clock at Forbes and Murray"],
	&"tech_university": [&"squirrel_hill", &"hall", "Carnegie Melon"],
	&"stone_church_shadyside": [&"shadyside", &"church", "The stone church with the square tower"],
	&"hospital": [&"bloomfield", &"building", "The hospital"],
	&"great_stone_church": [&"east_liberty", &"church", "The great stone church"],
	&"grandview_overlook": [&"mount_washington", &"overlook", "The Grandview overlook"],
	&"box_spring_factory": [&"mexican_war_streets", &"building", "The Box Spring Factory"],
	&"jazz_theater": [&"hill_district", &"hall", "The old jazz theater"],
	&"hockey_arena": [&"hill_district", &"stadium", "Wet Paint Arena"],
	&"old_railroad_station": [&"station_square", &"hall", "The old railroad station"],
	&"green_domed_church": [&"polish_hill", &"church", "The green-domed church"],
	&"chapel_of_relics": [&"troy_hill", &"church", "The chapel of relics"],
	&"glassblowers_studio": [&"friendship", &"building", "The glassblowers' studio"],
	&"church_in_the_run": [&"greenfield", &"church", "The church in the Run"],
	&"canton_ave_sign": [&"beechview", &"monument", "Canton Avenue, the steepest street in the city"],
	&"industrialists_mansion": [&"point_breeze", &"hall", "The industrialist's mansion"],
	&"big_library": [&"homewood", &"hall", "The big library"],
	&"ridge_ave_mansions": [&"allegheny_west", &"hall", "The Ridge Avenue mansions"],
	&"casino": [&"manchester_chateau", &"hall", "Lose Rivers Casino"],
	&"church_on_the_slope": [&"south_side_slopes", &"church", "The church on the slope"],
	&"west_end_overlook": [&"elliott", &"overlook", "The West End overlook"],
	&"observatory": [&"perry_north", &"hall", "The observatory"],
	&"stone_church_mt_lebanon": [&"mt_lebanon", &"church", "The stone church on Washington Road"],
	&"mill_smokestacks": [&"homestead", &"works", "The row of mill smokestacks"],
	&"church_with_murals": [&"millvale", &"church", "The church with the murals"],
	&"riverside_church": [&"sharpsburg", &"church", "The riverside church"],
	&"waterworks": [&"aspinwall", &"works", "The waterworks"],
	&"suburban_mall": [&"monroeville", &"mall", "The Monroeville Maul"],
	&"mcknight_mall": [&"mcknight_road", &"mall", "The mall on McKnight Road"],
	&"robinson_mall": [&"robinson", &"mall", "The mall in Robinson"],
	&"old_stone_tavern": [&"west_end", &"building", "The old stone tavern"],
	&"meadow_st_bridge": [&"larimer", &"monument", "The Meadow Street Bridge"],
	&"fineview_overlook": [&"fineview", &"overlook", "The Fineview overlook"],
	&"yellow_church": [&"spring_hill", &"church", "The yellow church on East Street"],
	&"old_allegheny_rowhouses": [&"california_kirkbride", &"building", "The old Allegheny rowhouses"],
	&"georgia_ave_bridge": [&"knoxville", &"monument", "The Georgia Avenue Bridge"],
	&"old_borough_hall": [&"overbrook", &"hall", "The old borough hall"],
	&"seminary_on_the_hill": [&"westwood", &"hall", "The seminary on the hill"],
	&"ammunition_plant": [&"hays", &"works", "The old ammunition plant"],
	&"tv_tower": [&"summer_hill", &"tower", "The TV station's tower"],
	&"parkway_hotel": [&"green_tree", &"building", "The parkway hotel"],
	&"old_priory": [&"deutschtown", &"church", "The old priory"],
	&"boulevard_cannon": [&"brookline", &"monument", "The cannon on the Boulevard"],
	&"mt_oliver_clock_tower": [&"mt_oliver_borough", &"tower", "The clock tower"],
	&"long_mill": [&"hazelwood", &"works", "The long mill building"],
	&"dormont_pool": [&"dormont", &"pool", "The big swimming pool"],
	&"brighton_heights_school": [&"brighton_heights", &"building", "School"],
	&"stanton_heights_water_tank": [&"stanton_heights", &"tower", "Water tank"],
	&"crafton_heights_school": [&"crafton_heights", &"building", "School"],
	&"banksville_fire_hall": [&"banksville", &"hall", "Fire hall"],
	&"bon_air_corner_church": [&"bon_air", &"church", "Corner church"],
	&"east_hills_school": [&"east_hills", &"building", "School"],
	&"northview_heights_water_tank": [&"northview_heights", &"tower", "Water tank"],
	&"esplen_corner_church": [&"esplen", &"church", "Corner church"],
	&"windgap_fire_hall": [&"windgap", &"hall", "Fire hall"],
	&"glen_hazel_school": [&"glen_hazel", &"building", "School"]}
## The parks and cemeteries of that list. One that streets run through is drawn in part.
const NEW_GROUNDS: Dictionary = {
	&"grandview_park": [&"allentown", &"park", "Grandview Park"],
	&"mckinley_park": [&"beltzhoover", &"park", "McKinley Park"],
	&"sheraden_park": [&"sheraden", &"park", "Sheraden Park"],
	&"uniondale_cemetery": [&"perry_south", &"cemetery", "Uniondale Cemetery"],
	&"highwood_cemetery": [&"marshall_shadeland", &"cemetery", "Highwood Cemetery"],
	&"saint_peters_cemetery_arlington": [&"arlington", &"cemetery", "Saint Peter's Cemetery"],
	&"saint_peters_cemetery_lincoln": [&"lincoln_lemington_belmar", &"cemetery", "Saint Peter's Cemetery"],
	&"hilltop_cemetery": [&"carrick", &"cemetery", "The hilltop cemetery"],
	&"ball_field": [&"morningside", &"park", "The ball field"],
	&"friendship_park": [&"bloomfield", &"park", "Friendship Park"],    # Friendship's, though it lies in Bloomfield
	&"amusement_park": [&"west_mifflin", &"park", "Kennywouldn't"]}
const STAND_INS: Array[String] = ["Fire hall", "School", "Water tank", "Corner church"]
## A landmark whose real place lies on a road or a named street is moved off it, by no more than this in reality.
const MOVED_REAL_M := 60.0
## The landmarks that no row of the table places and a crossing or a street does: the place each was put from, and the
## lines of the reference that it lies on, where the reference has them.
const PLACED_BY_HAND: Dictionary = {
	&"forbes_murray_clock": [40.438056, -79.922984, [&"road:forbes-ave", &"road:murray-ave"]],
	&"grandview_overlook": [40.434875, -80.011892, [&"road:grandview-ave"]],
	&"canton_ave_sign": [40.409091, -80.030014, [&"pin:beechview-canton-avenue"]],
	&"old_priory": [40.452264, -79.997730, []],
	&"boulevard_cannon": [40.391828, -80.017167, []],
	&"mt_oliver_clock_tower": [40.414440, -79.987840, [&"road:brownsville-rd"]],
	&"long_mill": [40.415400, -79.948600, []]}
## How far a ground cut from an outline of the reference may reach out of that outline, in real metres.
const CUT_REAL_M := 5.0
const CLEAR_M := 6.0

func _in_area(at: Vector2, area: StringName) -> bool:
	return _built.areas_game[area].any(func(ring: PackedVector2Array) -> bool: return MapGeo.point_in_polygon(at, ring))

func _footprint_of(landmark: Dictionary) -> PackedVector2Array:
	return MapGeo.footprint(_built.landmarks_game[landmark["id"]], landmark["footprint_m"], landmark["bearing_deg"])

## The landmarks but the trailheads, whose lots lie beside the paths they are for.
func _standing() -> Array[Dictionary]:
	return _built.data.landmarks.filter(func(landmark: Dictionary) -> bool: return landmark["kind"] != &"trailhead")

func _box_round(line: PackedVector2Array) -> Rect2:
	var box := Rect2(line[0], Vector2.ZERO)
	for p in line:
		box = box.expand(p)
	return box

func test_every_area_has_a_landmark_a_ground_or_a_station() -> void:
	if not _is_loaded():
		return
	var check := _check_of_round_4(&"landmarks_each")
	assert_eq(check["state"], "pass", ", ".join(check["entries"].slice(0, 5)))
	assert_eq(_built.data.areas.filter(func(area: Dictionary) -> bool: return area["level"] == &"full").size(), 14, "full neighborhoods")

func test_the_landmarks_are_those_of_the_owner_s_list_each_in_its_neighborhood() -> void:
	if not _is_loaded():
		return
	var there := _built.data.landmarks.map(func(landmark: Dictionary) -> StringName: return landmark["id"])
	assert_eq(there.slice(8, 8 + NEW_LANDMARKS.size()), NEW_LANDMARKS.keys(), "after the eight of the rounds before")
	assert_eq(there.slice(8 + NEW_LANDMARKS.size()), PARK_THINGS.keys(), "and after them what Highland Park is laid out with")
	for landmark in _built.data.landmarks.slice(8, 8 + NEW_LANDMARKS.size()):
		var wanted: Array = NEW_LANDMARKS.get(landmark["id"], [&"", &"", ""])
		assert_eq([landmark["kind"], landmark["name"]], wanted.slice(1), str(landmark["id"]))
		assert_true(wanted[0] != &"" and _in_area(_built.landmarks_game[landmark["id"]], wanted[0]), "%s stands in %s" % [landmark["id"], wanted[0]])
		assert_string_contains(landmark["source"], "Its footprint and its height are placeholders")
	for id: StringName in NEW_GROUNDS:
		var ground := _ground(id)
		if ground.is_empty():
			continue
		assert_eq([ground["kind"], ground["name"]], NEW_GROUNDS[id].slice(1), str(id))
		assert_true(_in_area(MapGroundChecks._middle(_built.grounds_game[id]), NEW_GROUNDS[id][0]), "the middle of %s is in %s" % [id, NEW_GROUNDS[id][0]])

func test_a_made_up_name_on_the_map_is_one_the_owner_chose_and_no_real_name_stands_in_for_it() -> void:
	if not _is_loaded():
		return
	for thing: Dictionary in _built.data.landmarks + _built.data.grounds:
		if thing["parody"] != &"":
			assert_eq(_name_of(thing["parody"]).get("status"), "owner", "%s: %s" % [thing["id"], thing["name"]])
	for id: StringName in [&"bank_tower", &"hospital_tower", &"university_tower", &"dinosaur_museum", &"tech_university", &"box_spring_factory",
			&"hockey_arena", &"casino", &"suburban_mall"]:
		assert_ne(_entry(_built.data.landmarks, id, "landmark").get("parody"), &"", "%s goes by a name of names.json" % id)

func test_a_landmark_placed_by_a_row_of_the_table_stands_within_60_m_of_it() -> void:
	if not _is_loaded():
		return
	var rows := 0
	for landmark in _built.data.landmarks.slice(8, 8 + NEW_LANDMARKS.size()):
		var row := StringName(String(landmark["source"]).get_slice(": ", 0))
		if String(row).begins_with("wd:"):
			rows += 1
			assert_lte(landmark["real"].distance_to(_built.ref.real(row)), MOVED_REAL_M, "real metres from %s to %s" % [landmark["id"], row])
		else:
			assert_eq(row, &"hand", "%s: it says so when it is placed by hand" % landmark["id"])
			assert_true(STAND_INS.has(landmark["name"]) == landmark["source"].contains("stands in for"), "%s: a stand-in says what for" % landmark["id"])
	assert_gt(rows, 45, "landmarks placed by a row")

func test_a_landmark_placed_by_a_crossing_or_a_street_stands_within_60_m_of_it() -> void:
	if not _is_loaded():
		return
	for id: StringName in PLACED_BY_HAND:
		var landmark := _entry(_built.data.landmarks, id, "landmark")
		if landmark.is_empty():
			continue
		var by: Array = PLACED_BY_HAND[id]
		var place := MapGeo.to_real(by[0], by[1], _built.data.origin_lat, _built.data.origin_lon)
		assert_string_contains(landmark["source"], "[%.6f, %.6f]" % [by[0], by[1]])
		for line: StringName in by[2]:
			assert_lte(MapGeo.distance_to_polyline(place, _built.ref.line_real(line)), 5.0, "real metres from the place of %s to %s" % [id, line])
		assert_lte(landmark["real"].distance_to(place), MOVED_REAL_M, "real metres that %s is moved" % id)

func test_a_ground_cut_from_an_outline_of_the_reference_stays_within_it() -> void:
	if not _is_loaded():
		return
	var cut := 0
	for id: StringName in NEW_GROUNDS:
		var ground := _ground(id)
		if ground.is_empty() or not String(ground["source"]).begins_with("lm:"):
			continue
		cut += 1
		var row := StringName("lm:" + String(ground["source"]).get_slice(":", 1).get_slice(",", 0))
		var outline := _built.ref.line_real(row)
		var most := 0.0
		for p in MapGeo.resample(ground["outline_real"], 5.0):
			if not MapGeo.point_in_polygon(p, outline):
				most = maxf(most, MapGeo.distance_to_polyline(p, outline))
		assert_lte(most, CUT_REAL_M, "real metres that %s reaches out of %s" % [id, row])
	assert_eq(cut, 8, "grounds cut from an outline of the reference")

func test_a_landmark_is_dry_and_stands_clear_of_roads_streets_and_other_landmarks() -> void:
	if not _is_loaded():
		return
	assert_eq(_check_of_round_4(&"landmarks_dry")["state"], "pass")
	var ways: Array[Array] = []    # for each its name, its line and the box round it
	for road in _built.roads.roads:
		ways.append([road.id, road.line, _box_round(road.line)])
	for street in _built.streets.streets:
		ways.append([street.id, street.line, _box_round(street.line)])
	var standing := _standing()
	assert_eq(standing.size(), 4 + NEW_LANDMARKS.size() + PARK_THINGS.size())
	for i in standing.size():
		var footprint := _footprint_of(standing[i])
		var box := _box_round(footprint).grow(CLEAR_M)
		for way in ways:
			if box.intersects(way[2], true):
				assert_gte(_gap(footprint, way[1]), CLEAR_M, "metres from %s to %s" % [standing[i]["id"], way[0]])
				assert_false(MapGeo.point_in_polygon(way[1][0], footprint), "%s starts in %s" % [way[0], standing[i]["id"]])
		for k in range(i + 1, standing.size()):
			var other := _footprint_of(standing[k])
			# What Highland Park is laid out with stands as near to its like as it really does, and does not touch it.
			var apart := BESIDE_M if PARK_THINGS.has(standing[i]["id"]) and PARK_THINGS.has(standing[k]["id"]) else CLEAR_M
			assert_true(not box.intersects(_box_round(other)) or _gap(footprint, other) >= apart, "%s stands clear of %s" % [standing[i]["id"], standing[k]["id"]])
		# The observatory stands in its park, and Highland Park is laid out. No other landmark stands in a ground.
		for id: StringName in _built.grounds_game:
			var is_in := not Geometry2D.intersect_polygons(footprint, _built.grounds_game[id]).is_empty()
			var may_be: bool = standing[i]["id"] == &"observatory" and id == &"riverview_park" \
				or PARK_THINGS.has(standing[i]["id"]) and not AT_THE_ENTRANCE.has(standing[i]["id"]) and id == &"highland_park"
			assert_eq(is_in, may_be, "%s in %s" % [standing[i]["id"], id])

func test_canton_avenue_is_laid_with_its_sign_at_its_foot() -> void:
	if not _is_loaded():
		return
	var canton := _street_of(&"pin:beechview-canton-avenue")
	if canton == null:
		return
	assert_eq(canton.name, "Canton Avenue")
	assert_almost_eq(MapGeo.polyline_length(canton.line), 66.7, 7.0)
	var ends := [canton.line[0], canton.line[canton.line.size() - 1]]
	var low: Vector2 = ends[0] if _built.heights.height_at(ends[0]) < _built.heights.height_at(ends[1]) else ends[1]
	assert_lt(_built.landmarks_game[&"canton_ave_sign"].distance_to(low), 20.0, "metres from the sign to the lower end")

# --- Highland Park, laid out as it is ---
# The owner: "pay special attention to the layout of Highland Park. On Stanton just before Lake Drive, note the tennis
# courts. On Lake drive, note the position of Lake Carnegie, the swimming pool, and the dog park."

const LAKE := &"lake_carnegie"
## What the park is laid out with, in the order of the file: its kind, its name, what a car that drives north on
## Stanton Avenue and on along Lake Drive comes to it as (the tennis courts first), the side of the road it is on (1
## the right, -1 the left, 0 either), and the size that was asked for it, as [length, width], where one was.
const PARK_THINGS: Dictionary = {
	&"tennis_court_south": [&"court", "Tennis courts", 1, 1, [24.0, 11.0]],
	&"tennis_court_middle": [&"court", "Tennis courts", 1, 1, [24.0, 11.0]],
	&"tennis_court_north": [&"court", "Tennis courts", 1, 1, [24.0, 11.0]],
	&"tennis_shelter": [&"building", "Tennis shelter", 1, 1, []],
	&"horse_tamer_west": [&"statue", "The horse tamers", 2, -1, []],
	&"horse_tamer_east": [&"statue", "The horse tamers", 2, 1, []],
	&"bike_oval": [&"track", "The bike oval", 3, 1, [100.0, 20.0]],
	&"highland_park_pool": [&"pool", "Swimming pool", 5, -1, [25.0, 12.0]],
	&"childrens_pool": [&"pool", "Children's pool", 5, -1, [8.0, 8.0]],
	&"bath_house": [&"building", "Bath house", 5, -1, []],
	&"sand_court": [&"court", "Sand volleyball court", 6, -1, [16.0, 8.0]],
	&"pool_car_park": [&"car_park", "Pool parking", 6, -1, []],
	&"dog_park_south_pen": [&"dog_park", "Dog park", 7, 1, [14.5, 18.0]],
	&"dog_park_north_pen": [&"dog_park", "Dog park", 7, 1, [14.5, 18.0]],
	&"welcome_statue_west": [&"statue", "The welcome statues", 0, 0, []],
	&"welcome_statue_east": [&"statue", "The welcome statues", 0, 0, []],
	&"entry_garden": [&"garden", "Entry garden", 0, 0, []],
	&"playground": [&"playground", "Playground", 0, 0, []]}
## Lake Carnegie comes between the bike oval and the pool, on the left.
const LAKE_COMES := 4
## What is laid out along the drive is no farther from the road than this, and the bike oval from Washington Boulevard.
const BY_THE_ROAD_M := 25.0
## A thing may be smaller than was asked by a fifth, and no more.
const SHRUNK := 0.8
## What the park is laid out with may reach out of the park's outline by this much.
const OUT_OF_PARK_M := 10.0
## These two stand before the park's entrance, on the avenue that leads to it: outside the outline, and near it.
const AT_THE_ENTRANCE: Array[StringName] = [&"welcome_statue_west", &"welcome_statue_east"]
const ENTRANCE_M := 15.0
## Two things of the park stand this far apart or more: they do not touch.
const BESIDE_M := 1.0
## The lake is no narrower than this from 15 to 85 hundredths of its length. Its ends are round.
const LAKE_WIDE_M := 14.0
## The lake's shore is this far from the edge of a road or more.
const LAKE_FROM_ROAD_M := 1.0
## How far the lake's shore is from that of its row, in real metres: it is wider than the row, by the rule above, and
## moved west to lie clear of Lake Drive.
const LAKE_MOVED_REAL_M := 30.0
## A path that is drawn by hand is laid where it is drawn, to within this.
const DRAWN_PATH_M := 1.5
## The row that a thing of the park is placed by, where one has it, and how far from it the thing stands at the most,
## in real metres: as far as a landmark of the list may be moved. The courts stand for several each, and the first row
## that each names is the one it is held to. The children's pool is 2 m farther: the swimming pool, which Lake Drive of
## the map pushes west, lies on its row.
const PARK_ROW_REAL_M := 60.0
const CHILDRENS_POOL_ROW_REAL_M := 62.5
const PARK_ROWS: Dictionary = {
	&"tennis_court_south": &"city:highland-park-tennis-court-13", &"tennis_court_middle": &"city:highland-park-tennis-court-10",
	&"tennis_court_north": &"city:highland-park-tennis-court-8", &"tennis_shelter": &"city:highland-park-tennis-shelter",
	&"horse_tamer_west": &"wd:Q5905558", &"horse_tamer_east": &"wd:Q5905558", &"welcome_statue_west": &"wd:Q7980652",
	&"welcome_statue_east": &"wd:Q7980652", &"highland_park_pool": &"city:highland-park-pool", &"childrens_pool": &"city:highland-park-childrens-pool",
	&"bath_house": &"city:highland-park-pool-building", &"sand_court": &"city:highland-park-volleyball-court-2",
	&"entry_garden": &"wd:Q57382574"}
## The places that the brief names for what no row has, as [latitude, longitude], and how far from its place each
## stands at the most, in real metres: what it is as laid, rounded up to the next 10 m. The parking lies beside Lake
## Drive at its place. Lake Drive of the map bends west of the dog park's place, which is so on the pool's side of the
## road: the pens stand across the road from it, end to end along the road, and the north pen is the farther.
const PARK_PLACES: Dictionary = {
	&"pool_car_park": [40.4829, -79.9117, 20.0],
	&"dog_park_south_pen": [40.4836, -79.9110, 50.0],
	&"dog_park_north_pen": [40.4836, -79.9110, 100.0]}

func _park_thing(id: StringName) -> Dictionary:
	return _entry(_built.data.landmarks, id, "landmark")

## The way of a car that comes north on Stanton Avenue and drives on along Lake Drive.
func _the_drive() -> PackedVector2Array:
	var stanton := _built_road_of(_built, &"stanton_ave").line.duplicate()
	var lake_drive := _built_road_of(_built, &"lake_dr").line.duplicate()
	var best := INF
	var out := PackedVector2Array()
	for a_turned in [false, true]:
		for b_turned in [false, true]:
			var a := stanton.duplicate()
			var b := lake_drive.duplicate()
			if a_turned:
				a.reverse()
			if b_turned:
				b.reverse()
			if a[a.size() - 1].distance_to(b[0]) < best:
				best = a[a.size() - 1].distance_to(b[0])
				out = a + b
	assert_lt(best, 10.0, "metres from the end of Stanton Avenue to the start of Lake Drive")
	return out

## Where a way is nearest to a thing: the metres along the way of its place that is nearest to the thing's outline,
## the metres between the two there, and the side that the outline's middle is on (1 the right of one who goes along
## the way, -1 the left). With `by_middle` the place on the way is the one nearest to the outline's middle.
func _beside(way: PackedVector2Array, outline: PackedVector2Array, by_middle: bool = false) -> Array:
	var middle := MapGroundChecks._middle(outline)
	var spots := MapGeo.resample(way, 1.0)
	var best := 0
	var least := INF
	for i in spots.size():
		var apart := spots[i].distance_to(middle) if by_middle else MapGeo.distance_to_polyline(spots[i], outline)
		if apart < least:
			least = apart
			best = i
	var ahead := spots[mini(best + 1, spots.size() - 1)] - spots[maxi(best - 1, 0)]
	return [float(best), least, 1 if ahead.cross(middle - spots[best]) > 0.0 else -1]

func test_highland_park_is_laid_out_with_these_things() -> void:
	if not _is_loaded():
		return
	for id: StringName in PARK_THINGS:
		var thing := _park_thing(id)
		if thing.is_empty():
			continue
		var wanted: Array = PARK_THINGS[id]
		assert_eq([thing["kind"], thing["name"]], wanted.slice(0, 2), str(id))
		assert_true(_in_area(_built.landmarks_game[id], &"highland_park"), "%s is in the neighborhood" % id)
		if not wanted[4].is_empty():
			var size: Vector2 = thing["footprint_m"]
			for k in 2:
				assert_between(size[k], SHRUNK * wanted[4][k] - 0.001, wanted[4][k] + 0.001, "the %s of %s" % [["length", "width"][k], id])
	# Three tennis courts end to end, and the two pens of the dog park with a fence between them.
	for pair: Array in [[&"tennis_court_south", &"tennis_court_middle"], [&"tennis_court_middle", &"tennis_court_north"], [&"dog_park_south_pen", &"dog_park_north_pen"]]:
		var a := _park_thing(pair[0])
		var b := _park_thing(pair[1])
		if a.is_empty() or b.is_empty():
			continue
		assert_between(_gap(_footprint_of(a), _footprint_of(b)), BESIDE_M - 0.05, 2.0, "metres between %s and %s" % pair)
		assert_eq(a["bearing_deg"], b["bearing_deg"], "%s and %s lie one way" % pair)
		var along := Vector2.UP.rotated(deg_to_rad(a["bearing_deg"]))
		var between: Vector2 = _built.landmarks_game[pair[1]] - _built.landmarks_game[pair[0]]
		assert_almost_eq(absf(along.dot(between)), between.length(), 0.5, "%s and %s lie end to end" % pair)
	var pens := (_park_thing(&"dog_park_south_pen").get("footprint_m", Vector2.ZERO) as Vector2).x + (_park_thing(&"dog_park_north_pen").get("footprint_m", Vector2.ZERO) as Vector2).x
	assert_between(pens, SHRUNK * 30.0, 30.0, "the length of the dog park, both its pens")

func test_no_modern_person_s_name_is_on_what_the_park_is_laid_out_with() -> void:
	if not _is_loaded():
		return
	assert_eq(_park_thing(&"bike_oval").get("name"), "The bike oval")
	assert_eq(_ground(LAKE).get("name"), "Lake Carnegie", "the lake's name on the maps stays")
	if _park_thing(&"bike_oval").is_empty():
		return
	var words := {}
	for id: StringName in PARK_THINGS:
		for word in String(_park_thing(id).get("name", "")).to_lower().split(" "):
			words[word] = true
	assert_eq(words.keys().filter(func(word: String) -> bool: return not ["tennis", "courts", "shelter", "the", "horse", "tamers", "bike", "oval", "welcome", "statues",
		"swimming", "pool", "children's", "bath", "house", "sand", "volleyball", "court", "parking", "dog", "park", "entry", "garden", "playground"].has(word)), [], "words that are no plain word for a thing")

func test_driving_north_on_stanton_avenue_and_lake_drive_the_things_come_in_their_order_each_on_its_side() -> void:
	if not _is_loaded():
		return
	var drive := _the_drive()
	var first := {}    # what it comes as -> the metres along the drive where the first of them is, and the last
	var last := {}
	var takes := func(comes: int, metres: float) -> void:
		first[comes] = minf(first.get(comes, INF), metres)
		last[comes] = maxf(last.get(comes, -INF), metres)
	for id: StringName in PARK_THINGS:
		var wanted: Array = PARK_THINGS[id]
		var thing := _park_thing(id)
		if wanted[2] == 0 or thing.is_empty():
			continue
		# The bike oval lies 30 m off the drive and is 100 m long, and the drive bends away from it: the place of the drive
		# nearest to it is the end of Stanton Avenue, where the statues are. It is taken where a car passes its middle.
		var beside := _beside(drive, _footprint_of(thing), id == &"bike_oval")
		takes.call(wanted[2], beside[0])
		if wanted[3] != 0:
			assert_eq(beside[2], wanted[3], "the side of the road that %s is on" % id)
		if id == &"bike_oval":
			assert_lte(_gap(_footprint_of(thing), _built_road_of(_built, &"washington_blvd").line), BY_THE_ROAD_M, "metres from the bike oval to Washington Boulevard")
			assert_lt(_built.heights.height_at(_built.landmarks_game[id]), _built.heights.height_at(MapGeo.resample(drive, 1.0)[int(beside[0])]) - 5.0, "the bike oval lies below the drive")
		else:
			assert_lte(beside[1], BY_THE_ROAD_M, "metres from %s to the road" % id)
	if not _ground(LAKE).is_empty():
		var beside := _beside(drive, _built.grounds_game[LAKE])
		takes.call(LAKE_COMES, beside[0])
		assert_eq(beside[2], -1, "Lake Carnegie is west of Lake Drive")
		assert_lte(beside[1], BY_THE_ROAD_M, "metres from Lake Carnegie to Lake Drive")
	assert_eq(first.keys().size(), 7, "the seven things of the owner's drive")
	for comes in range(1, 7):
		assert_lt(last.get(comes, INF), first.get(comes + 1, -INF), "metres along the drive: all of %d comes before any of %d" % [comes, comes + 1])
	# The tennis courts are on Stanton Avenue, right before Lake Drive, and all the rest is on Lake Drive.
	var stanton_m := MapGeo.polyline_length(_built_road_of(_built, &"stanton_ave").line)
	assert_between(last.get(1, 0.0), stanton_m - 120.0, stanton_m, "the last tennis court is right before Lake Drive")
	assert_gt(first.get(2, 0.0), stanton_m - 15.0, "the statues stand where Stanton Avenue ends and Lake Drive begins")
	assert_lt(first.get(2, INF), stanton_m + 30.0, "the statues stand where Stanton Avenue ends and Lake Drive begins")

func test_the_entry_garden_and_the_playground_are_by_reservoir_drive() -> void:
	if not _is_loaded():
		return
	var garden := _park_thing(&"entry_garden")
	var playground := _park_thing(&"playground")
	if garden.is_empty() or playground.is_empty():
		return
	assert_lte(_gap(_footprint_of(garden), _built_road_of(_built, &"reservoir_dr_east").line), BY_THE_ROAD_M)
	assert_lte(_gap(_footprint_of(playground), _built_road_of(_built, &"reservoir_dr_west").line), BY_THE_ROAD_M)
	assert_lt(_built.landmarks_game[&"playground"].x, MapGroundChecks._middle(_built.grounds_game[&"highland_park_reservoir"]).x, "the playground is on the west side of the reservoir")
	assert_lte(playground["real"].distance_to(MapGeo.to_real(40.48042, -79.91829, _built.data.origin_lat, _built.data.origin_lon)), 60.0, "real metres from the playground to its place")

func test_a_thing_of_the_park_stands_by_its_row() -> void:
	if not _is_loaded():
		return
	for id: StringName in PARK_THINGS:
		var thing := _park_thing(id)
		if thing.is_empty():
			continue
		# The first row that its source names, where it names several.
		var row := StringName(String(thing["source"]).get_slice(": ", 0).get_slice(",", 0).get_slice(" and ", 0))
		assert_eq(row, PARK_ROWS.get(id, &"hand"), "what %s is placed by" % id)
		if PARK_ROWS.has(id) and _built.ref.has(PARK_ROWS[id]):
			assert_lte(thing["real"].distance_to(_built.ref.real(PARK_ROWS[id])), CHILDRENS_POOL_ROW_REAL_M if id == &"childrens_pool" else PARK_ROW_REAL_M, "real metres from %s to %s" % [id, PARK_ROWS[id]])
	for id: StringName in PARK_PLACES:
		var thing := _park_thing(id)
		if thing.is_empty():
			continue
		var place: Array = PARK_PLACES[id]
		var apart: float = thing["real"].distance_to(MapGeo.to_real(place[0], place[1], _built.data.origin_lat, _built.data.origin_lon))
		assert_lte(apart, place[2], "real metres from %s to its place" % id)
		assert_string_contains(thing["source"], "[%.4f, %.4f]" % [place[0], place[1]])
		assert_string_contains(thing["source"], "%.0f m" % apart)

func test_what_the_park_is_laid_out_with_is_in_it_and_touches_nothing() -> void:
	if not _is_loaded():
		return
	var park: PackedVector2Array = _built.grounds_game[&"highland_park"]
	var lake: PackedVector2Array = _built.grounds_game.get(LAKE, PackedVector2Array())
	var outlines := {}
	for id: StringName in PARK_THINGS:
		if not _park_thing(id).is_empty():
			outlines[id] = _footprint_of(_park_thing(id))
	if not lake.is_empty():
		outlines[LAKE] = lake
	for id: StringName in outlines:
		var outline: PackedVector2Array = outlines[id]
		for p in outline:
			var out_m := ENTRANCE_M if AT_THE_ENTRANCE.has(id) else OUT_OF_PARK_M
			assert_true(MapGeo.point_in_polygon(p, park) or MapGeo.distance_to_polyline(p, park) <= out_m, "%s is in the park or within %.0f m of it" % [id, out_m])
		for other: StringName in [&"highland_park_reservoir", &"zoo"]:
			assert_true(Geometry2D.intersect_polygons(outline, _built.grounds_game[other]).is_empty(), "%s is not in the %s" % [id, other])
		for other: StringName in outlines:
			if other > id:
				assert_true(Geometry2D.intersect_polygons(outline, outlines[other]).is_empty(), "%s does not lie on %s" % [id, other])
				assert_gte(_gap(outline, outlines[other]), BESIDE_M - 0.05, "metres between %s and %s" % [id, other])
	if lake.is_empty():
		return
	# The lake lies on no road, street or path. The roads beside it keep their own width clear of it.
	var box := _box_round(lake).grow(CLEAR_M)
	for road in _built.roads.roads:
		if box.intersects(_box_round(road.line), true):
			assert_gte(_gap(lake, road.line), _road(road.id)["lanes_each_way"] * MapStreets.LANE_M + LAKE_FROM_ROAD_M, "metres from Lake Carnegie to the middle of %s" % road.id)
	for street in _built.streets.streets:
		if box.intersects(_box_round(street.line), true):
			assert_gte(_gap(lake, street.line), 2.0, "metres from Lake Carnegie to %s" % street.id)
			assert_false(MapGeo.point_in_polygon(street.line[0], lake), "%s starts in Lake Carnegie" % street.id)

func test_lake_carnegie_is_a_basin_of_its_census_outline_and_14_m_wide() -> void:
	if not _is_loaded():
		return
	var entry := _ground(LAKE)
	if entry.is_empty():
		return
	assert_eq([entry["kind"], entry["name"]], [&"basin", "Lake Carnegie"])
	assert_true(String(entry["source"]).begins_with("water:carnegie-lake:"), entry["source"])
	var row := _built.ref.line_real(&"water:carnegie-lake")
	var most := 0.0
	for p in MapGeo.resample(entry["outline_real"], 2.0):
		most = maxf(most, MapGeo.distance_to_polyline(p, row))
	assert_lte(most, LAKE_MOVED_REAL_M, "real metres from the lake's shore to that of its row")
	var lake: PackedVector2Array = _built.grounds_game[LAKE]
	var of_row := _built.warp.line_to_game(row)
	assert_almost_eq(_box_round(lake).size.y, _box_round(of_row).size.y, 2.0, "the lake is as long as its row, from south to north")
	# Its width, across the line from one end of it to the other.
	var ends := [lake[0], lake[0]]
	for p in lake:
		for q in lake:
			if p.distance_to(q) > (ends[0] as Vector2).distance_to(ends[1]):
				ends = [p, q]
	var across: Vector2 = (ends[1] - ends[0]).normalized().orthogonal()
	var narrowest := INF
	for twentieth in range(3, 18):
		var at: Vector2 = (ends[0] as Vector2).lerp(ends[1], twentieth / 20.0)
		var wide := 0.0
		for piece in Geometry2D.intersect_polyline_with_polygon(PackedVector2Array([at - across * 100.0, at + across * 100.0]), lake):
			wide += MapGeo.polyline_length(piece)
		narrowest = minf(narrowest, wide)
	assert_gte(narrowest, LAKE_WIDE_M, "metres across the lake where it is narrowest, its ends apart")

func test_a_foot_path_goes_round_lake_carnegie_and_one_from_the_pool_up_to_reservoir_drive() -> void:
	if not _is_loaded():
		return
	var drawn: Array = _ground(&"highland_park").get("paths", [])
	assert_eq(drawn.size(), 2, "paths of the park that are drawn by hand")
	var paths: Array[PackedVector2Array] = []
	for street in _built.streets.streets:
		if street.ground == &"highland_park" and street.kind == &"path":
			paths.append(street.line)
	var lines: Array[PackedVector2Array] = []
	for path: Dictionary in drawn:
		assert_true(String(path["source"]).begins_with("hand:"), path["source"])
		var line := _built.warp.line_to_game(path["points_real"])
		lines.append(line)
		# All of it is laid: the rules for paths take none of it away. An end is set where the lines meet, which moves it a little.
		for p in MapGeo.resample(line, 2.0):
			var least := INF
			for laid in paths:
				least = minf(least, MapGeo.distance_to_polyline(p, laid))
			assert_lt(least, DRAWN_PATH_M, "metres from %s of a drawn path to the nearest path that is laid" % p)
			if least >= DRAWN_PATH_M:
				break
	if lines.size() != 2 or _ground(LAKE).is_empty() or _park_thing(&"highland_park_pool").is_empty() or _park_thing(&"pool_car_park").is_empty():
		return
	var lake: PackedVector2Array = _built.grounds_game[LAKE]
	var lake_drive := _built_road_of(_built, &"lake_dr").line
	var reservoir_drive := _built_road_of(_built, &"reservoir_dr_east").line
	var by_lake := lines[1]
	var from_pool := lines[0]
	# Lake Drive is the lake's east shore. The path leaves it south of the lake, goes along the west shore and comes to
	# the path from the pool, which leads back down to Lake Drive north of the lake: so a walker goes round.
	assert_lt(MapGeo.distance_to_polyline(by_lake[0], lake_drive), 1.0, "the path round the lake starts on Lake Drive")
	assert_gt(by_lake[0].y, _box_round(lake).end.y, "and south of the lake")
	assert_lt(MapGeo.distance_to_polyline(by_lake[by_lake.size() - 1], from_pool), 0.5, "it ends on the path from the pool")
	var beside := 0.0
	for p in MapGeo.resample(by_lake, 1.0):
		if MapGeo.distance_to_polyline(p, lake) <= 10.0 and p.x < MapGroundChecks._middle(lake).x:
			beside += 1.0
	assert_gt(beside, 0.6 * _box_round(lake).size.y, "metres of it along the west shore, within 10 m of the water")
	assert_lt(MapGeo.distance_to_polyline(from_pool[0], lake_drive), 1.0, "the path from the pool starts on Lake Drive")
	assert_lt(from_pool[0].y, _box_round(lake).position.y, "and north of the lake")
	assert_lt(MapGeo.distance_to_polyline(from_pool[from_pool.size() - 1], reservoir_drive), 1.0, "it ends on Reservoir Drive")
	assert_lte(_gap(from_pool, _footprint_of(_park_thing(&"highland_park_pool"))), 30.0, "metres from it to the pool")
	assert_lte(_gap(from_pool, _footprint_of(_park_thing(&"pool_car_park"))), 15.0, "metres from it to the parking")
	# The parking is right beside Lake Drive, as a driver sees it.
	assert_between(_gap(_footprint_of(_park_thing(&"pool_car_park")), lake_drive), 6.0, 8.0, "metres from the edge of the parking to the middle of Lake Drive")
	assert_gt(_built.heights.height_at(from_pool[from_pool.size() - 1]), _built.heights.height_at(from_pool[0]) + 8.0, "it climbs to Reservoir Drive")

func test_dormont_has_its_big_swimming_pool_at_its_park() -> void:
	if not _is_loaded():
		return
	var pool := _park_thing(&"dormont_pool")
	if pool.is_empty():
		return
	assert_eq(_built.data.landmarks.filter(func(landmark: Dictionary) -> bool: return landmark["id"] == &"dormont_school").size(), 0, "the school that stood in for it is gone")
	assert_true(String(pool["source"]).begins_with("wd:Q49483841: "), pool["source"])
	assert_string_contains(pool["source"], "the park's")
	assert_lte(pool["real"].distance_to(_built.ref.real(&"wd:Q49483841")), MOVED_REAL_M, "real metres from the pool to the park's row")
	assert_almost_eq(pool["footprint_m"], Vector2(30.0, 20.0), Vector2(3.0, 2.0))
