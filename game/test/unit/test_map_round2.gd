extends GutTest
## The owner's notes on the round 1 drawing (docs/stage2a-markup.md), as the real map file answers them. One test or
## more for each note, named for it.

const DIR := "res://data/map"
const NAMES := "res://data/names.json"
## Places for these tests to drive between, as [latitude, longitude]. Each is on the road it is named for.
const PROBES: Dictionary = {
	"on_bates_st_below_the_boulevard": [40.433403, -79.958319],
	"on_beechwood_blvd_east_of_the_ramp": [40.428168, -79.929762],
	"on_stanton_ave": [40.469869, -79.921578],
	"stanton_ave_east_end": [40.475216, -79.910809],
	"lake_dr_far_end": [40.48463, -79.920069],
	"reservoir_dr_far_side": [40.484539, -79.915252],
	"reservoir_dr_west_side": [40.481455, -79.916912],
	"reservoir_dr_east_side": [40.480761, -79.912464],
	"on_butler_st_north_of_the_gate": [40.4755, -79.957671],
	"on_penn_ave_east_of_the_gate": [40.465201, -79.9445],
	"cemetery_east_end": [40.473045, -79.941354],
	"on_south_commons": [40.450217, -80.005514],
	"on_east_commons": [40.452421, -80.003532],
	"on_north_commons": [40.454013, -80.00542],
	"on_west_commons": [40.451869, -80.007487],
	"on_penn_ave_west_of_thirty_first_st": [40.458881, -79.972675],
	"on_carson_st_by_the_west_end_bridge": [40.445165, -80.029656],
	"on_north_ave_west_of_allegheny_ave": [40.453144, -80.020696],
	"ohio_river_blvd_far_end": [40.483094, -80.04884],
	"on_carson_st_west_of_tenth_st": [40.428657, -79.9909],
	"on_second_ave_east_of_tenth_st": [40.434559, -79.9871],
	"on_the_strip_trail_at_thirty_first_st": [40.462507, -79.974743],
	"on_the_trails_at_the_point": [40.441578, -80.013162],
	"on_the_passage_by_homestead": [40.411487, -79.915241],
	"the_last_point_of_the_passage": [40.297225, -79.80754],
}
## The cemetery's lanes, each with the row of the reference table it is.
const LANES: Dictionary = {&"cemetery_through": &"lane:cemetery-through", &"cemetery_north": &"lane:cemetery-north",
	&"cemetery_middle": &"lane:cemetery-middle", &"cemetery_east_out": &"lane:cemetery-east-out", &"cemetery_east_back": &"lane:cemetery-east-back"}
## The sides of the Commons in order round the square, each with its name and the row of the reference table it is on.
const SIDES: Dictionary = {&"south_commons": ["South Commons", "road:commons"], &"east_commons": ["East Commons", "road:commons"],
	&"north_commons": ["North Commons", "road:commons"], &"west_commons": ["West Commons", "road:west-commons"]}
## The bridges that round 2 adds, each with the name the page shows and the road that carries it.
const BRIDGES: Dictionary = {&"thirty_first_street_bridge": ["31st Street Bridge", &"thirty_first_st"],
	&"west_end_bridge": ["West End Bridge", &"west_end_bridge"], &"tenth_street_bridge": ["10th Street Bridge", &"south_tenth_st"],
	&"hot_metal_trail_bridge": ["Hot Metal Bridge (trail)", &"great_allegheny_passage"],
	&"riverton_bridge": ["Riverton Bridge", &"great_allegheny_passage_south"]}
## The trails of the owner's notes 6 and 7, in the order a bike rides them from the Strip. The Passage is two entries.
const TRAILS: Array[StringName] = [&"strip_trail", &"great_allegheny_passage", &"great_allegheny_passage_south"]
const BY_TRAIL: Array[StringName] = [&"trail"]
## The row of the Passage in the reference, and the last of its points that the map keeps.
const PASSAGE_ROW := &"road:great-allegheny-passage"
const PASSAGE_LAST := 31
## The trail's own span keeps at least this far from the line of the road bridge beside it, in metres of the game.
const SPAN_APART_M := 6.0
## A trail and a road that cross on the level are no further apart in height than this.
const LEDGE_M := 0.5
## The streets that round 2 adds from the list of known gaps: the name shown, the kind, the row of the reference table
## each is the whole of, and the roads it joins.
const GAP_STREETS: Dictionary = {
	&"baum_blvd": ["Baum Boulevard", &"main", &"road:baum-blvd", [&"bigelow_blvd", &"liberty_ave", &"south_aiken_ave", &"south_negley_ave", &"south_highland_ave"]],
	&"north_negley_ave": ["North Negley Avenue", &"main", &"road:north-negley-ave", [&"penn_ave", &"stanton_ave", &"south_negley_ave"]],
	&"south_negley_ave": ["South Negley Avenue", &"main", &"road:south-negley-ave", [&"penn_ave", &"baum_blvd", &"centre_ave", &"walnut_st", &"fifth_ave"]],
	&"bates_st": ["Bates Street", &"main", &"road:bates-st", [&"parkway_east", &"blvd_of_the_allies", &"second_ave"]],
	&"beechwood_blvd": ["Beechwood Boulevard", &"main", &"road:beechwood-blvd", [&"fifth_ave", &"forbes_ave", &"murray_ave", &"browns_hill_rd", &"hazelwood_ave"]],
}
## A lane may leave the cemetery's outline this near a gate, in real metres: the gates stand on the streets.
const GATE_M := 20.0
## The zoo keeps this far from every road a car may use, in metres of the game.
const ZOO_CLEAR_M := 15.0
## Along an outline, places are looked at no farther apart than this.
const STEP_M := 5.0

var _built: BuiltMap
var _probed: BuiltMap    # the same map with PROBES among its anchors, and no heights

func before_all() -> void:
	_built = MapBuild.build(DIR)
	var tables := {}
	for file: String in MapData.FILES + MapData.OPTIONAL_FILES:
		if FileAccess.file_exists("%s/%s.json" % [DIR, file]):
			tables[file] = JSON.parse_string(FileAccess.get_file_as_string("%s/%s.json" % [DIR, file]))
	for id: String in PROBES:
		tables["map"]["anchors"].append({"id": id, "name": id, "kind": "landmark", "ref": "hand", "real": PROBES[id], "height_real_m": 0.0,
			"source": "hand: a place for a test to drive to", "routable": true})
	_probed = MapBuild.build_from(MapData.from_tables(tables, _built.ref), _built.ref, false)

## False, with the test failed, when the map did not load: nothing else can then be looked at.
func _is_loaded() -> bool:
	if _built.data.errors.is_empty() and _probed.data.errors.is_empty() and _built.warp != null:
		return true
	fail_test("the map file did not load: %s" % ", ".join((_built.data.errors + _probed.data.errors).slice(0, 5)))
	return false

## The entry with this id, or one with nothing in it and the test failed.
func _entry(list: Array[Dictionary], id: StringName, what: String) -> Dictionary:
	for entry in list:
		if entry["id"] == id:
			return entry
	fail_test("there is no %s %s" % [what, id])
	return {}

func _road(id: StringName) -> Dictionary:
	return _entry(_built.data.roads, id, "road")

func _ground(id: StringName) -> Dictionary:
	return _entry(_built.data.grounds, id, "ground")

## The roads a car takes from one probe or anchor to another, in order.
func _way(from: StringName, to: StringName) -> Array[StringName]:
	var ids: Array[StringName] = []
	for leg in _probed.roads.legs(from, to):
		ids.append(leg.road.id)
	return ids

## Places no more than STEP_M apart all along a line, its points among them.
func _along(line: PackedVector2Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in range(1, line.size()):
		var steps := maxi(ceili(line[i - 1].distance_to(line[i]) / STEP_M), 1)
		for k in steps:
			out.append(line[i - 1].lerp(line[i], float(k) / steps))
	out.append(line[line.size() - 1])
	return out

## The least distance between two lines that do not cross.
func _gap(a: PackedVector2Array, b: PackedVector2Array) -> float:
	var least := INF
	for p in _along(a):
		least = minf(least, MapGeo.distance_to_polyline(p, b))
	for p in _along(b):
		least = minf(least, MapGeo.distance_to_polyline(p, a))
	return least

func _name_of(parody: String) -> Dictionary:
	for entry: Dictionary in JSON.parse_string(FileAccess.get_file_as_string(NAMES)):
		if entry["id"] == parody:
			return entry
	fail_test("names.json has no %s" % parody)
	return {}

func test_the_map_file_loads_with_no_errors() -> void:
	assert_eq(_built.data.errors, PackedStringArray())
	assert_eq(_probed.data.errors, PackedStringArray())

# --- Note 1: Stanton Avenue continues onto Lake Drive, which loops round the back of the park and behind the zoo ---

func test_note_1_lake_drive_is_a_local_road_on_the_whole_of_its_census_line() -> void:
	if not _is_loaded():
		return
	var road := _road(&"lake_dr")
	if road.is_empty():
		return
	assert_eq(road["name"], "Lake Drive")
	assert_eq(road["kind"], &"local")
	assert_string_starts_with(road["source"], "road:lake-dr")
	assert_string_contains(road["source"], "carries on to North Negley Avenue")
	assert_false(str(road["source"]).contains("dead end"), "the owner's round 2 note 1 says where it comes out")
	assert_false(str(road["source"]).contains("behind"), "the reference does not show it running behind the zoo")
	var row := _built.ref.line_real(&"road:lake-dr")
	var points: PackedVector2Array = road["points_real"]
	assert_lt(points[0].distance_to(row[0]), 0.5, "metres from the row's north end")
	assert_lt(points[points.size() - 1].distance_to(row[row.size() - 1]), 0.5, "metres from the row's south end")
	assert_almost_eq(MapGeo.polyline_length(points), MapGeo.polyline_length(row), 1.0, "metres long")

## Since round 3 there is a quicker way to the far end, by North Negley Avenue. So the drive is taken in two: along
## Stanton Avenue by main streets to where it ends, and on from there by local ones.
func test_note_1_a_car_can_drive_from_stanton_avenue_onto_lake_drive_to_its_far_end() -> void:
	if not _is_loaded() or _road(&"lake_dr").is_empty():
		return
	for drive: Array in [[&"on_stanton_ave", &"stanton_ave_east_end", &"main", &"stanton_ave"],
			[&"stanton_ave_east_end", &"lake_dr_far_end", &"local", &"lake_dr"]]:
		var kinds: Array[StringName] = [drive[2]]
		for ends: Array in [[drive[0], drive[1]], [drive[1], drive[0]]]:
			var way: Array = _probed.roads.legs(ends[0], ends[1], kinds).map(func(leg: MapGraph.Leg) -> StringName: return leg.road.id)
			assert_eq(way, [drive[3]], "from %s to %s" % ends)
	var joins := _junctions_of(&"stanton_ave", &"lake_dr")
	assert_eq(joins.size(), 1, "places where the two join")
	if joins.size() == 1:
		assert_almost_eq(joins[0]["m"], _built_road(&"stanton_ave").length(), 0.5, "a car leaves Stanton Avenue where that ends")
	var legs := _probed.roads.legs(&"stanton_ave_east_end", &"lake_dr_far_end", [&"local"] as Array[StringName])
	if legs.size() != 1:
		return
	var far_end := _probed.warp.to_game(_probed.data.real_of(&"lake_dr_far_end"))
	assert_lt(legs[0].road.at(legs[0].to_m).distance_to(far_end), 1.0, "metres from Lake Drive's far end, where the drive stops")
	assert_almost_eq(absf(legs[0].to_m - legs[0].from_m), legs[0].road.length(), 0.5, "the whole of Lake Drive is driven")

func test_note_1_lake_drive_s_census_line_ends_within_150_m_of_the_zoo() -> void:
	if not _is_loaded() or _road(&"lake_dr").is_empty() or _ground(&"zoo").is_empty():
		return
	var far_end: Vector2 = _road(&"lake_dr")["points_real"][0]
	var zoo: PackedVector2Array = _ground(&"zoo")["outline_real"]
	assert_lt(MapGeo.distance_to_polyline(far_end, zoo), 150.0, "real metres from Lake Drive's far end to the zoo")
	assert_false(MapGeo.point_in_polygon(far_end, zoo), "its end is beside the zoo, not inside it")

# --- Note 2: Reservoir Drive is a small loop at the end of Highland Avenue, round the reservoir ---

func test_note_2_reservoir_drive_is_two_halves_that_share_both_ends() -> void:
	if not _is_loaded():
		return
	var west := _road(&"reservoir_dr_west")
	var east := _road(&"reservoir_dr_east")
	if west.is_empty() or east.is_empty():
		return
	var avenue := _built.ref.line_real(&"road:north-highland-ave")
	var avenue_end := avenue[avenue.size() - 1]
	var row := _built.ref.line_real(&"road:reservoir-dr")
	var far_side := avenue_end
	for p in row:
		if p.distance_to(avenue_end) > far_side.distance_to(avenue_end):
			far_side = p
	var total := 0.0
	for half: Dictionary in [west, east]:
		var points: PackedVector2Array = half["points_real"]
		assert_eq(half["name"], "Reservoir Drive", str(half["id"]))
		assert_eq(half["kind"], &"local", str(half["id"]))
		assert_string_starts_with(half["source"], "road:reservoir-dr")
		assert_lt(points[0].distance_to(avenue_end), 0.5, "%s: metres from the end of North Highland Avenue to its start" % half["id"])
		assert_lt(points[points.size() - 1].distance_to(far_side), 0.5, "%s: metres from the point opposite to its end" % half["id"])
		total += MapGeo.polyline_length(points)
	assert_almost_eq(total, MapGeo.polyline_length(row), 1.0, "metres round the loop")
	var west_line: PackedVector2Array = west["points_real"]
	var east_line: PackedVector2Array = east["points_real"]
	assert_lt(west_line[1].x, east_line[1].x, "the west half sets off to the west of the east half")

func test_note_2_north_highland_avenue_runs_on_to_both_halves() -> void:
	if not _is_loaded() or _road(&"reservoir_dr_west").is_empty() or _road(&"reservoir_dr_east").is_empty():
		return
	assert_eq(_way(&"highland_park_centre", &"reservoir_dr_west_side"), [&"north_highland_ave", &"reservoir_dr_west"] as Array[StringName])
	assert_eq(_way(&"highland_park_centre", &"reservoir_dr_east_side"), [&"north_highland_ave", &"reservoir_dr_east"] as Array[StringName])

## A loop is two roads, and a car goes round it by whichever side is shorter: no way between two places on it is
## longer than half the loop.
func test_note_2_a_car_goes_round_the_loop_by_the_shorter_side() -> void:
	if not _is_loaded() or _road(&"reservoir_dr_west").is_empty() or _road(&"reservoir_dr_east").is_empty():
		return
	var around := _probed.roads.line(&"reservoir_dr_west")
	var half := (MapGeo.polyline_length(around) + MapGeo.polyline_length(_probed.roads.line(&"reservoir_dr_east"))) / 2.0
	var places: Array[StringName] = [&"highland_park_entrance", &"reservoir_dr_west_side", &"reservoir_dr_far_side", &"reservoir_dr_east_side"]
	var local: Array[StringName] = [&"local"]
	for from in places:
		for to in places:
			if from == to:
				continue
			var length := _probed.roads.route_length(from, to, local)
			assert_true(is_finite(length), "there is a way from %s to %s" % [from, to])
			assert_lte(length, half + 1.0, "metres from %s to %s, and half the loop is %.0f" % [from, to, half])
	# From the west side to the east side it is past the avenue's end, which is nearer than the far side.
	assert_eq(_way(&"reservoir_dr_west_side", &"reservoir_dr_east_side"), [&"reservoir_dr_west", &"reservoir_dr_east"] as Array[StringName])
	var by_the_avenue := _probed.roads.legs(&"reservoir_dr_west_side", &"reservoir_dr_east_side")
	if by_the_avenue.size() == 2:
		assert_almost_eq(by_the_avenue[0].to_m, 0.0, 0.5, "metres along the west half where the car leaves it")

## It is water on a hill, and no river: with the grounds taken out, every height of the map is the same.
func test_note_2_the_reservoir_leaves_the_heights_alone() -> void:
	if not _is_loaded() or _ground(&"highland_park_reservoir").is_empty():
		return
	var tables := {}
	for file: String in MapData.FILES + MapData.OPTIONAL_FILES:
		if file != "grounds" and FileAccess.file_exists("%s/%s.json" % [DIR, file]):
			tables[file] = JSON.parse_string(FileAccess.get_file_as_string("%s/%s.json" % [DIR, file]))
	var without := MapBuild.build_from(MapData.from_tables(tables, _built.ref), _built.ref)
	assert_eq(without.data.errors, PackedStringArray())
	if not without.data.errors.is_empty():
		return
	assert_eq(without.grounds_game, {}, "grounds of the map without them")
	assert_true(_built.heights.grid() == without.heights.grid(), "the heights are the same with the grounds and without")
	var by_a_river := 0
	var lowest := INF
	for at in _built.grounds_game[&"highland_park_reservoir"]:
		by_a_river += int(_built.heights.is_by_water(at))
		lowest = minf(lowest, _built.heights.height_at(at))
	assert_eq(by_a_river, 0, "points of the reservoir's shore that are by a river")
	assert_gt(lowest, 10.0, "metres from the river's level up to the reservoir's shore, at the least")

func test_note_2_the_reservoir_is_a_basin_wholly_inside_the_loop() -> void:
	if not _is_loaded() or _road(&"reservoir_dr_west").is_empty() or _road(&"reservoir_dr_east").is_empty():
		return
	var ground := _ground(&"highland_park_reservoir")
	if ground.is_empty():
		return
	assert_eq(ground["name"], "Highland Park Reservoir")
	assert_eq(ground["kind"], &"basin")
	assert_eq(ground["ref"], &"lm:highland-park-reservoir")
	var loop := _built.roads.line(&"reservoir_dr_west")
	var back := _built.roads.line(&"reservoir_dr_east")
	back.reverse()
	loop.append_array(back)
	var outside := 0
	for p in _along(_built.grounds_game[&"highland_park_reservoir"]):
		outside += int(not MapGeo.point_in_polygon(p, loop))
	assert_eq(outside, 0, "places on the reservoir's outline that are outside Reservoir Drive")
	assert_gt(_gap(_built.grounds_game[&"highland_park_reservoir"], loop), 2.0, "metres in the game between the water and the drive")

func test_note_2_highland_park_is_a_park_with_its_census_outline() -> void:
	if not _is_loaded():
		return
	var ground := _ground(&"highland_park")
	if ground.is_empty():
		return
	assert_eq(ground["name"], "Highland Park")
	assert_eq(ground["kind"], &"park")
	assert_eq(ground["ref"], &"lm:highland-park")

# --- Note 3: the zoo is around square V13, near Morningside ---

func test_note_3_the_zoo_is_drawn_by_hand_and_shows_its_made_up_name() -> void:
	if not _is_loaded():
		return
	var zoo := _ground(&"zoo")
	if zoo.is_empty():
		return
	assert_eq(zoo["kind"], &"zoo")
	assert_eq(zoo["parody"], &"zoo")
	assert_eq(zoo["name"], _name_of("zoo").get("name"), "the name shown is the one in names.json")
	assert_eq(zoo["ref"], &"", "its outline is drawn by hand")
	assert_string_starts_with(zoo["source"], "hand: the owner's round 1 notes 1 and 3")

func test_note_3_the_zoo_is_in_the_north_west_of_highland_park_between_lake_drive_and_butler_street() -> void:
	if not _is_loaded() or _ground(&"zoo").is_empty() or _road(&"lake_dr").is_empty():
		return
	var zoo: PackedVector2Array = _ground(&"zoo")["outline_real"]
	var park := _built.ref.line_real(&"lm:highland-park")
	var outside := 0
	var wet := 0
	var middle := Vector2.ZERO
	for p in _along(zoo):
		outside += int(not MapGeo.point_in_polygon(p, park))
		wet += int(_built.ref.is_water(p))
		middle += p / _along(zoo).size()
	assert_eq(outside, 0, "places on the zoo's outline that are outside Highland Park")
	assert_eq(wet, 0, "places on the zoo's outline that are in the water")
	var park_middle := _built.ref.real(&"lm:highland-park")
	assert_lt(middle.x, park_middle.x - 300.0, "it is in the west of the park")
	assert_lt(middle.y, park_middle.y - 300.0, "it is in the north of the park")
	assert_lt(_gap(zoo, _road(&"lake_dr")["points_real"]), 150.0, "real metres to Lake Drive")
	assert_lt(_gap(zoo, _road(&"butler_st")["points_real"]), 150.0, "real metres to Butler Street")
	# The square of the owner's note, V13 on the page: 2500 to 3000 m east of the origin and 1500 to 2000 m north.
	var in_square := 0
	for p in _built.grounds_game[&"zoo"]:
		in_square += int(Rect2(2500.0, -2000.0, 500.0, 500.0).has_point(p))
	assert_gt(in_square, 0, "corners of the zoo in square V13")

func test_note_3_the_zoo_is_clear_of_every_road() -> void:
	if not _is_loaded() or _ground(&"zoo").is_empty():
		return
	var zoo: PackedVector2Array = _built.grounds_game[&"zoo"]
	for road in _built.roads.roads:
		if not MapRoads.CAR_KINDS.has(road.kind):
			continue
		var inside := 0
		for p in road.line:
			inside += int(MapGeo.point_in_polygon(p, zoo))
		assert_eq(inside, 0, "points of %s inside the zoo" % road.id)
		if inside == 0:
			assert_gt(_gap(zoo, road.line), ZOO_CLEAR_M, "metres in the game between the zoo and %s" % road.id)

func test_note_3_the_park_entrance_stays_the_end_of_the_drive() -> void:
	if not _is_loaded():
		return
	var avenue := _built.ref.line_real(&"road:north-highland-ave")
	assert_lt(_built.data.real_of(&"highland_park_entrance").distance_to(avenue[avenue.size() - 1]), 0.5, "metres from the avenue's north end")
	assert_eq(_built.data.targets[0]["to"], &"highland_park_entrance")
	var main: Array[StringName] = [&"main"]
	for kinds: Array[StringName] in [main, [] as Array[StringName]]:
		var legs := _built.roads.legs(&"downtown_centre", &"highland_park_entrance", kinds)
		assert_false(legs.is_empty(), "there is a way")
		if not legs.is_empty():
			assert_eq(legs[legs.size() - 1].road.id, &"north_highland_ave", "the drive ends on the avenue, not on a road of the park")
	assert_true(_built.data.roads.any(func(road: Dictionary) -> bool: return road["id"] == &"reservoir_dr_west"), "Reservoir Drive is there to choose")

func test_the_zoo_has_the_first_name_put_to_the_owner_until_the_owner_chooses() -> void:
	var zoo := _name_of("zoo")
	assert_eq(zoo.get("name"), "The Yinzoo")
	assert_eq(zoo.get("status"), "candidate")

# --- Note 4: Allegheny Cemetery, with lanes to drive on ---

func _has_lanes() -> bool:
	for id: StringName in LANES:
		if _road(id).is_empty():
			return false
	return true

func test_note_4_allegheny_cemetery_is_a_cemetery_with_its_census_outline() -> void:
	if not _is_loaded():
		return
	var ground := _ground(&"allegheny_cemetery")
	if ground.is_empty():
		return
	assert_eq(ground["name"], "Allegheny Cemetery")
	assert_eq(ground["kind"], &"cemetery")
	assert_eq(ground["ref"], &"lm:allegheny-cemetery")

func test_note_4_the_lanes_are_local_roads_each_on_the_whole_of_its_census_line() -> void:
	if not _is_loaded() or not _has_lanes():
		return
	for id: StringName in LANES:
		var lane := _road(id)
		var row := _built.ref.line_real(LANES[id])
		var points: PackedVector2Array = lane["points_real"]
		assert_eq(lane["name"], "Cemetery lanes", str(id))
		assert_eq(lane["kind"], &"local", str(id))
		assert_string_starts_with(lane["source"], str(LANES[id]))
		assert_lt(points[0].distance_to(row[0]), 0.5, "%s: metres from the start of its row" % id)
		assert_lt(points[points.size() - 1].distance_to(row[row.size() - 1]), 0.5, "%s: metres from the end of its row" % id)
		assert_almost_eq(MapGeo.polyline_length(points), MapGeo.polyline_length(row), 1.0, "%s: metres long" % id)

func test_note_4_every_lane_stays_inside_the_cemetery_but_for_its_last_20_m_at_a_gate() -> void:
	if not _is_loaded() or not _has_lanes():
		return
	var outline := _built.ref.line_real(&"lm:allegheny-cemetery")
	var through := _built.ref.line_real(&"lane:cemetery-through")
	var gates := PackedVector2Array([through[0], through[through.size() - 1]])
	assert_lt(MapGeo.distance_to_polyline(gates[0], _road(&"butler_st")["points_real"]), 5.0, "metres from the first gate to Butler Street")
	assert_lt(MapGeo.distance_to_polyline(gates[1], _road(&"penn_ave")["points_real"]), 5.0, "metres from the second gate to Penn Avenue")
	for id: StringName in LANES:
		var outside := 0
		for p in _along(_road(id)["points_real"]):
			outside += int(not MapGeo.point_in_polygon(p, outline) and p.distance_to(gates[0]) > GATE_M and p.distance_to(gates[1]) > GATE_M)
		assert_eq(outside, 0, "places on %s that are outside the cemetery and not at a gate" % id)

func test_note_4_a_car_can_go_in_at_one_gate_and_out_at_the_other() -> void:
	if not _is_loaded() or not _has_lanes():
		return
	assert_eq(_way(&"on_butler_st_north_of_the_gate", &"on_penn_ave_east_of_the_gate"), [&"butler_st", &"cemetery_through", &"penn_ave"] as Array[StringName])
	assert_eq(_way(&"on_penn_ave_east_of_the_gate", &"on_butler_st_north_of_the_gate"), [&"penn_ave", &"cemetery_through", &"butler_st"] as Array[StringName])
	var legs := _probed.roads.legs(&"on_butler_st_north_of_the_gate", &"on_penn_ave_east_of_the_gate")
	if legs.size() == 3:
		assert_almost_eq(absf(legs[1].to_m - legs[1].from_m), legs[1].road.length(), 0.5, "the way through is driven from gate to gate")

## The two loops off the way through: each lane leads on at both its ends, and a car reaches the far end of the
## east loop from either gate by lanes alone.
func test_note_4_the_lanes_join_into_two_loops_off_the_way_through() -> void:
	if not _is_loaded() or not _has_lanes():
		return
	for id: StringName in LANES:
		var at_start := 0
		var at_end := 0
		for junction in _built.roads.junctions:
			if junction.a.id != id and junction.b.id != id:
				continue
			var m := junction.a_m if junction.a.id == id else junction.b_m
			var length := (junction.a if junction.a.id == id else junction.b).length()
			at_start += int(m < 1.0)
			at_end += int(m > length - 1.0)
		assert_gt(at_start, 0, "roads that %s joins where it starts" % id)
		assert_gt(at_end, 0, "roads that %s joins where it ends" % id)
	for gate: StringName in [&"on_butler_st_north_of_the_gate", &"on_penn_ave_east_of_the_gate"]:
		var way := _way(gate, &"cemetery_east_end")
		assert_gt(way.size(), 2, "there is a way from %s to the east end" % gate)
		for id in way.slice(1):
			assert_true(LANES.has(id), "from %s to the east end by lanes alone, and not by %s" % [gate, id])

func test_note_4_the_quickest_listed_drives_do_not_cut_through_the_cemetery() -> void:
	if not _is_loaded() or not _has_lanes():
		return
	for target in _built.data.targets:
		for kinds: Array[StringName] in [target["kinds"], [] as Array[StringName]]:
			var legs := _built.roads.legs(target["from"], target["to"], kinds)
			assert_false(legs.is_empty(), "there is a way to %s" % target["to"])
			for leg in legs:
				assert_false(LANES.has(leg.road.id), "Downtown to %s goes by %s" % [target["to"], leg.road.id])

# --- Note 8: the Commons is four streets in a square, round an apartment block and the children's museum ---

func _has_sides() -> bool:
	for id: StringName in SIDES:
		if _road(id).is_empty():
			return false
	return true

## Where two roads join, as places in the game.
func _joins_of(a: StringName, b: StringName) -> PackedVector2Array:
	var out := PackedVector2Array()
	for junction in _built.roads.junctions:
		if (junction.a.id == a and junction.b.id == b) or (junction.a.id == b and junction.b.id == a):
			out.append(junction.a.at(junction.a_m))
	return out

## The square that the four sides make in the game, closed.
func _square() -> PackedVector2Array:
	var out := PackedVector2Array()
	for id: StringName in SIDES:
		out.append_array(_built.roads.line(id).slice(0 if out.is_empty() else 1))
	return out

func test_note_8_the_commons_is_four_named_sides() -> void:
	if not _is_loaded():
		return
	assert_false(_built.data.roads.any(func(road: Dictionary) -> bool: return road["id"] == &"commons"), "the one road called The Commons is gone")
	if not _has_sides():
		return
	for id: StringName in SIDES:
		var side := _road(id)
		assert_eq(side["name"], SIDES[id][0])
		assert_eq(side["kind"], &"main", str(id))
		assert_string_starts_with(side["source"], SIDES[id][1])

func test_note_8_the_four_sides_close_the_square() -> void:
	if not _is_loaded() or not _has_sides():
		return
	var ids: Array = SIDES.keys()
	var around := 0.0
	for i in ids.size():
		var side: StringName = ids[i]
		var next: StringName = ids[(i + 1) % ids.size()]
		var line := _built.roads.line(side)
		var next_line := _built.roads.line(next)
		around += MapGeo.polyline_length(line)
		var corners := _joins_of(side, next)
		assert_eq(corners.size(), 1, "places where %s and %s join" % [side, next])
		if corners.size() == 1:
			assert_lt(corners[0].distance_to(line[line.size() - 1]), 10.0, "metres from the end of %s to where it joins %s" % [side, next])
			assert_lt(corners[0].distance_to(next_line[0]), 10.0, "metres from the start of %s to where it joins %s" % [next, side])
	assert_eq(_joins_of(&"south_commons", &"north_commons").size(), 0, "opposite sides do not meet")
	assert_eq(_joins_of(&"east_commons", &"west_commons").size(), 0, "opposite sides do not meet")
	# A car goes round by whichever way is shorter: with a corner left open, it would have to go the long way.
	var main: Array[StringName] = [&"main"]
	var places: Array[StringName] = [&"on_south_commons", &"on_east_commons", &"on_north_commons", &"on_west_commons"]
	for from in places:
		for to in places:
			if from != to:
				var length := _probed.roads.route_length(from, to, main)
				assert_lte(length, around / 2.0 + 1.0, "metres from %s to %s, and half the way round is %.0f" % [from, to, around / 2.0])

func test_note_8_every_street_that_met_the_commons_meets_the_side_it_belongs_to() -> void:
	if not _is_loaded() or not _has_sides():
		return
	var belongs := {&"east_ohio_st": &"east_commons", &"federal_st": &"north_commons", &"federal_st_north_shore": &"south_commons",
		&"sandusky_st": &"east_commons"}
	for street: StringName in belongs:
		var line := _built.roads.line(street)
		var joins := _joins_of(street, belongs[street])
		assert_eq(joins.size(), 1, "places where %s joins %s" % [street, belongs[street]])
		if joins.size() == 1:
			var off := minf(joins[0].distance_to(line[0]), joins[0].distance_to(line[line.size() - 1]))
			assert_lt(off, MapRoads.JOIN_REACH_M, "metres from an end of %s to where it joins %s" % [street, belongs[street]])

func test_note_8_allegheny_commons_is_the_two_parks_of_the_census() -> void:
	if not _is_loaded():
		return
	for half: Array in [[&"allegheny_commons_west", &"lm:west-park"], [&"allegheny_commons_east", &"lm:east-park"]]:
		var ground := _ground(half[0])
		if ground.is_empty():
			continue
		assert_eq(ground["name"], "Allegheny Commons")
		assert_eq(ground["kind"], &"park")
		assert_eq(ground["ref"], half[1])

func test_note_8_the_apartments_and_the_museum_stand_inside_the_square() -> void:
	if not _is_loaded() or not _has_sides():
		return
	var apartments := _entry(_built.data.landmarks, &"allegheny_center_apartments", "landmark")
	var museum := _entry(_built.data.landmarks, &"childrens_museum", "landmark")
	if apartments.is_empty() or museum.is_empty():
		return
	assert_eq(apartments["name"], "Allegheny Center apartments")
	assert_eq(museum["parody"], &"childrens_museum")
	assert_eq(museum["name"], _name_of("childrens_museum").get("name"), "the name shown is the one in names.json")
	var square := _square()
	var boxes: Array[Rect2] = []
	for landmark: Dictionary in [apartments, museum]:
		assert_eq(landmark["kind"], &"building", str(landmark["id"]))
		assert_string_starts_with(landmark["source"], "hand: the owner's round 1 note 8")
		assert_string_contains(landmark["source"], "Its footprint and its height are placeholders")
		var footprint := MapGroundChecks.footprint(_built.landmarks_game[landmark["id"]], landmark["footprint_m"])
		for corner in footprint:
			assert_true(MapGeo.point_in_polygon(corner, square), "%s: its corner at (%.0f, %.0f) is inside the square" % [landmark["id"], corner.x, corner.y])
		assert_gt(_gap(footprint, square), 5.0, "%s: metres in the game from the streets of the square" % landmark["id"])
		boxes.append(Rect2(footprint[0], footprint[2] - footprint[0]))
	assert_false(boxes[0].grow(5.0).intersects(boxes[1]), "the two stand apart")
	# Children's Way comes into the square off West Commons, and the museum is by it.
	var at: Vector2 = _built.landmarks_game[&"childrens_museum"]
	assert_lt(MapGeo.distance_to_polyline(at, _built.roads.line(&"west_commons")), MapGeo.distance_to_polyline(at, _built.roads.line(&"east_commons")),
		"the museum is nearer West Commons than East Commons")

func test_the_museum_has_the_first_name_put_to_the_owner_until_the_owner_chooses() -> void:
	var museum := _name_of("childrens_museum")
	assert_eq(museum.get("name"), "Kids N'at Museum")
	assert_eq(museum.get("status"), "candidate")

# --- Note 5: the 31st Street Bridge crosses the river and joins Route 28; straight on, a street climbs to Troy Hill ---

## Where two roads join, as metres along the first, and whether each of those is an interchange.
func _junctions_of(a: StringName, b: StringName) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for junction in _built.roads.junctions:
		if junction.a.id == a and junction.b.id == b:
			out.append({"m": junction.a_m, "interchange": junction.interchange})
		elif junction.a.id == b and junction.b.id == a:
			out.append({"m": junction.b_m, "interchange": junction.interchange})
	return out

func _built_road(id: StringName) -> MapRoads.Road:
	for road in _built.roads.roads:
		if road.id == id:
			return road
	return null

## A bridge is on the list of links with the name the page shows, as one stretch of its road. Both its ends stand on
## the outer bank of the river, there is water between them, and the road runs on over land past either end.
func _assert_lands_on_both_banks(id: StringName) -> void:
	var shown: String = BRIDGES[id][0]
	var link := _entry(_built.data.links, id, "link")
	var entry := _road(BRIDGES[id][1])
	if link.is_empty() or entry.is_empty():
		return
	assert_eq(link["name"], shown)
	assert_eq(link["kind"], &"bridge", shown)
	assert_eq(link["road"], BRIDGES[id][1], shown)
	var spans: Array = entry["spans"].filter(func(span: Dictionary) -> bool: return span["link"] == id)
	assert_eq(spans.size(), 1, "stretches of %s that are the %s" % [entry["id"], shown])
	if spans.size() != 1:
		return
	var points: PackedVector2Array = entry["points_real"]
	var ends: Array[int] = [spans[0]["from"], spans[0]["to"]]
	assert_true(ends[0] > 0 and ends[1] < points.size() - 1, "%s: the road runs on past both its ends" % shown)
	if ends[0] == 0 or ends[1] == points.size() - 1:
		return
	for end in ends:
		var from_shore := INF
		for shore: PackedVector2Array in _built.banks_game:
			from_shore = minf(from_shore, MapGeo.distance_to_polyline(_built.warp.to_game(points[end]), shore))
		assert_lt(from_shore, 1.0, "%s: metres in the game from the river bank to its end at point %d" % [shown, end])
	var wet := 0
	for p in _along(points.slice(ends[0], ends[1] + 1)):
		wet += int(_built.ref.is_water(p))
	assert_gt(wet * STEP_M, 100.0, "%s: real metres of water under it" % shown)
	for beyond: Vector2 in [points[ends[0]].move_toward(points[ends[0] - 1], 3.0), points[ends[1]].move_toward(points[ends[1] + 1], 3.0)]:
		assert_false(_built.ref.is_water(beyond), "%s: 3 m past its end the road is on land" % shown)
	var named := 0
	for anchor: Dictionary in _built.data.anchors.values():
		named += int(anchor["name"] == shown and anchor["kind"] == &"crossing")
	assert_eq(named, 2, "ends of the %s among the anchors" % shown)

func test_note_5_thirty_first_street_runs_from_penn_avenue_to_the_foot_of_rialto_street() -> void:
	if not _is_loaded():
		return
	var road := _road(&"thirty_first_st")
	if road.is_empty():
		return
	assert_eq(road["name"], "31st Street")
	assert_eq(road["kind"], &"main")
	assert_string_starts_with(road["source"], "road:thirty-first-st")
	var points: PackedVector2Array = road["points_real"]
	assert_lt(MapGeo.distance_to_polyline(points[0], _road(&"penn_ave")["points_real"]), 1.0, "metres from Penn Avenue to where it starts")
	var bridge_row := _built.ref.line_real(&"road:thirty-first-street-bridge")
	assert_lt(points[points.size() - 1].distance_to(bridge_row[0]), 0.5, "metres from the north end of the bridge's row to where it ends")
	var at_penn := _junctions_of(&"thirty_first_st", &"penn_ave")
	assert_eq(at_penn.size(), 1, "places where it joins Penn Avenue")
	if at_penn.size() == 1:
		assert_lt(at_penn[0]["m"], 1.0, "metres along it where it joins Penn Avenue")

func test_note_5_the_31st_street_bridge_lands_on_both_banks() -> void:
	if not _is_loaded():
		return
	_assert_lands_on_both_banks(&"thirty_first_street_bridge")

func test_note_5_the_bridge_joins_route_28_on_the_north_bank() -> void:
	if not _is_loaded() or _road(&"thirty_first_st").is_empty():
		return
	var joins := _junctions_of(&"thirty_first_st", &"route_28")
	assert_eq(joins.size(), 1, "places where 31st Street joins Route 28")
	var road := _built_road(&"thirty_first_st")
	if joins.size() != 1 or road.spans.size() != 1:
		return
	assert_true(joins[0]["interchange"], "it is an interchange: Route 28 has no crossing at grade")
	assert_gt(joins[0]["m"], road.spans[0][1], "metres along 31st Street to Route 28, which is past the north end of the bridge")
	var legs := _probed.roads.legs(&"on_penn_ave_west_of_thirty_first_st", &"millvale_centre")
	var way: Array = legs.map(func(leg: MapGraph.Leg) -> StringName: return leg.road.id)
	assert_eq(way.slice(0, 3), [&"penn_ave", &"thirty_first_st", &"route_28"], "from Penn Avenue to Millvale it is over the bridge and up Route 28")

func test_note_5_rialto_street_goes_straight_on_up_to_lowrie_street() -> void:
	if not _is_loaded():
		return
	var road := _road(&"rialto_st")
	if road.is_empty() or _road(&"thirty_first_st").is_empty():
		return
	assert_eq(road["name"], "Rialto Street")
	assert_eq(road["kind"], &"steep")
	assert_string_starts_with(road["source"], "road:rialto-st")
	var points: PackedVector2Array = road["points_real"]
	var foot := points[0]
	var top := points[points.size() - 1]
	var bridge_road: PackedVector2Array = _road(&"thirty_first_st")["points_real"]
	assert_lt(foot.distance_to(bridge_road[bridge_road.size() - 1]), 0.5, "metres from the end of 31st Street to its foot")
	assert_lt(foot.distance_to(_built.ref.line_real(&"road:rialto-st")[0]), 0.5, "metres from the foot of its row to its foot")
	assert_lt(MapGeo.distance_to_polyline(top, _built.ref.line_real(&"road:rialto-st")), 1.0, "metres from its row to its top")
	assert_lt(MapGeo.distance_to_polyline(top, _road(&"lowrie_st")["points_real"]), 1.0, "metres from Lowrie Street to its top")
	assert_between(MapGeo.polyline_length(points), 140.0, 150.0, "real metres from Route 28 up to Lowrie Street")
	assert_gt(_built.ref.height_at(top) - _built.ref.height_at(foot), 30.0, "real metres that the ground climbs from its foot to its top")
	var built := _built_road(&"rialto_st")
	var at_foot := _junctions_of(&"rialto_st", &"thirty_first_st")
	var at_top := _junctions_of(&"rialto_st", &"lowrie_st")
	assert_eq(at_foot.size(), 1, "places where it joins 31st Street")
	assert_eq(at_top.size(), 1, "places where it joins Lowrie Street")
	if at_foot.size() == 1 and at_top.size() == 1:
		assert_lt(at_foot[0]["m"], 1.0, "metres along it where it joins 31st Street")
		assert_gt(at_top[0]["m"], built.length() - 1.0, "metres along it where it joins Lowrie Street, which is its top")

## One of the biggest hills in the city: steeper than any main street may be, and no steeper than a steep street may.
func test_note_5_rialto_street_is_the_steepest_road_on_the_map() -> void:
	if not _is_loaded() or _road(&"rialto_st").is_empty():
		return
	var steepest := _built.roads.steepest_pct(&"rialto_st")
	assert_gt(steepest, MapRoads.CAP_PCT[&"main"], "percent, and a main street may have 15")
	assert_lte(steepest, 35.0, "percent")
	for road in _built.roads.roads:
		if MapRoads.CAR_KINDS.has(road.kind):
			assert_lte(_built.roads.steepest_pct(road.id), steepest + 5.0, "percent that %s is at its steepest, and Rialto Street is at %.1f" % [road.id, steepest])
	assert_lte(_built.roads.deepest_cut(&"rialto_st")["depth_m"], 6.0, "metres it is cut into the hill or banked up at the most")
	var profile := _built.roads.profile(&"rialto_st")
	assert_gt(profile[profile.size() - 1] - profile[0], 12.0, "metres in the game that it climbs")

## Between the bridge and the hill the two streets meet at Route 28, where the join is an interchange, so a drive may
## count a few metres of Route 28 between them.
func test_note_5_a_car_from_penn_avenue_reaches_troy_hill_over_the_bridge() -> void:
	if not _is_loaded() or _road(&"rialto_st").is_empty() or _road(&"thirty_first_st").is_empty():
		return
	assert_true(is_finite(_probed.roads.drive_time(&"downtown_centre", &"on_penn_ave_west_of_thirty_first_st")), "there is a way from Downtown to Penn Avenue by 31st Street")
	var up: Array = _way(&"on_penn_ave_west_of_thirty_first_st", &"troy_hill_centre").filter(func(id: StringName) -> bool: return id != &"route_28")
	assert_eq(up, [&"penn_ave", &"thirty_first_st", &"rialto_st", &"lowrie_st"], "from Penn Avenue up to Troy Hill")
	var down: Array = _way(&"troy_hill_centre", &"on_penn_ave_west_of_thirty_first_st").filter(func(id: StringName) -> bool: return id != &"route_28")
	assert_eq(down, [&"lowrie_st", &"rialto_st", &"thirty_first_st", &"penn_ave"], "and back down")
	var on_route_28 := 0.0
	var over_the_bridge := false
	var bridge := _built_road(&"thirty_first_st")
	for leg in _probed.roads.legs(&"on_penn_ave_west_of_thirty_first_st", &"troy_hill_centre"):
		if leg.road.id == &"route_28":
			on_route_28 += absf(leg.to_m - leg.from_m)
		if leg.road.id == &"thirty_first_st" and bridge.spans.size() == 1:
			over_the_bridge = minf(leg.from_m, leg.to_m) <= bridge.spans[0][0] and maxf(leg.from_m, leg.to_m) >= bridge.spans[0][1]
	assert_true(over_the_bridge, "the whole of the bridge is driven")
	assert_lt(on_route_28, 20.0, "metres of Route 28 between the bridge and the hill")

# --- The known gaps in the main roads: two bridges, and five streets of the East End, Oakland and Squirrel Hill ---

func test_the_west_end_bridge_lands_on_both_banks_and_joins_a_street_on_each() -> void:
	if not _is_loaded():
		return
	_assert_lands_on_both_banks(&"west_end_bridge")
	if _road(&"west_end_bridge").is_empty() or _road(&"ohio_river_blvd").is_empty():
		return
	assert_eq(_road(&"west_end_bridge")["name"], "West End Bridge")
	assert_string_starts_with(_road(&"west_end_bridge")["source"], "road:west-end-bridge")
	assert_eq(_way(&"on_carson_st_by_the_west_end_bridge", &"on_north_ave_west_of_allegheny_ave"),
		[&"carson_st", &"west_end_bridge", &"ohio_river_blvd", &"north_ave"] as Array[StringName], "from Carson Street over to the North Side")
	assert_eq(_way(&"on_north_ave_west_of_allegheny_ave", &"on_carson_st_by_the_west_end_bridge"),
		[&"north_ave", &"ohio_river_blvd", &"west_end_bridge", &"carson_st"] as Array[StringName], "and back")

func test_the_10th_street_bridge_lands_on_both_banks_and_joins_a_street_on_each() -> void:
	if not _is_loaded():
		return
	_assert_lands_on_both_banks(&"tenth_street_bridge")
	if _road(&"south_tenth_st").is_empty():
		return
	assert_eq(_road(&"south_tenth_st")["name"], "South 10th Street")
	assert_eq(_road(&"south_tenth_st")["kind"], &"main")
	assert_string_starts_with(_road(&"south_tenth_st")["source"], "road:south-tenth-st")
	assert_string_contains(_road(&"south_tenth_st")["source"], "road:tenth-street-bridge")
	assert_eq(_way(&"on_carson_st_west_of_tenth_st", &"on_second_ave_east_of_tenth_st"),
		[&"carson_st", &"south_tenth_st", &"second_ave"] as Array[StringName], "from Carson Street over to Second Avenue")
	assert_eq(_way(&"on_second_ave_east_of_tenth_st", &"on_carson_st_west_of_tenth_st"),
		[&"second_ave", &"south_tenth_st", &"carson_st"] as Array[StringName], "and back")
	assert_eq(_junctions_of(&"south_tenth_st", &"parkway_east").size(), 0, "it goes over the Parkway East and does not join it")

func test_ohio_river_boulevard_runs_from_the_west_end_bridge_out_towards_the_edge_of_the_city() -> void:
	if not _is_loaded():
		return
	var road := _road(&"ohio_river_blvd")
	if road.is_empty() or _road(&"west_end_bridge").is_empty():
		return
	assert_eq(road["name"], "Ohio River Boulevard")
	assert_eq(road["kind"], &"boulevard")
	assert_string_starts_with(road["source"], "road:ohio-river-blvd")
	var row := _built.ref.line_real(&"road:ohio-river-blvd")
	var points: PackedVector2Array = road["points_real"]
	var bridge: PackedVector2Array = _road(&"west_end_bridge")["points_real"]
	assert_lt(points[points.size() - 1].distance_to(bridge[0]), 0.5, "metres from the north end of the West End Bridge to its end")
	assert_lt(MapGeo.distance_to_polyline(points[0], row), 1.0, "metres from its row to its far end")
	# The row ends at the edge of the city. Its last 200 m drop into a ravine, and are left out.
	assert_almost_eq(MapGeo.polyline_length(row) - MapGeo.polyline_length(points), 200.0, 2.0, "real metres of the row left out at the edge of the city")
	assert_almost_eq(points[0].distance_to(row[0]), 200.0, 2.0, "real metres from the row's far end to its far end")
	assert_true(is_finite(_probed.roads.drive_time(&"downtown_centre", &"ohio_river_blvd_far_end")), "a car reaches its far end from Downtown")
	assert_eq(_way(&"on_carson_st_by_the_west_end_bridge", &"ohio_river_blvd_far_end"),
		[&"carson_st", &"west_end_bridge", &"ohio_river_blvd"] as Array[StringName])

func test_the_streets_of_the_known_gaps_are_main_streets_each_on_the_whole_of_its_row() -> void:
	if not _is_loaded():
		return
	for id: StringName in GAP_STREETS:
		var road := _road(id)
		if road.is_empty():
			continue
		var row := _built.ref.line_real(GAP_STREETS[id][2])
		assert_eq(road["name"], GAP_STREETS[id][0])
		assert_eq(road["kind"], GAP_STREETS[id][1], str(id))
		assert_string_starts_with(road["source"], str(GAP_STREETS[id][2]))
		# Two are carried on by hand from the first point of their rows; the others begin there.
		var points: PackedVector2Array = road["points_real"]
		var first: int = {&"baum_blvd": 1, &"bates_st": 2}.get(id, 0)
		assert_lt(points[first].distance_to(row[0]), 0.5, "%s: metres from the start of its row" % id)
		assert_lt(points[points.size() - 1].distance_to(row[row.size() - 1]), 0.5, "%s: metres from the end of its row" % id)
		assert_almost_eq(MapGeo.polyline_length(points.slice(first)), MapGeo.polyline_length(row), 1.0, "%s: metres long" % id)
		for other: StringName in GAP_STREETS[id][3]:
			assert_gt(_junctions_of(id, other).size(), 0, "places where %s joins %s" % [id, other])

## Baum Boulevard's row stops short of Bigelow Boulevard, and Bates Street's short of the Parkway East and of Second
## Avenue beyond it. Each is carried straight on by hand to the line of the road it ends at, and says how far.
func test_baum_boulevard_is_carried_on_to_bigelow_boulevard_and_bates_street_to_second_avenue() -> void:
	if not _is_loaded() or _road(&"baum_blvd").is_empty() or _road(&"bates_st").is_empty():
		return
	# The road it is carried to, the metres, and how many of its points are drawn by hand.
	var carried := {&"baum_blvd": [&"bigelow_blvd", 84.0, 1], &"bates_st": [&"second_ave", 65.0, 2]}
	for id: StringName in carried:
		var points: PackedVector2Array = _road(id)["points_real"]
		var by_hand: int = carried[id][2]
		assert_lt(MapGeo.distance_to_polyline(points[0], _road(carried[id][0])["points_real"]), 1.0, "%s: metres from %s to where it starts" % [id, carried[id][0]])
		assert_almost_eq(MapGeo.polyline_length(points.slice(0, by_hand + 1)), carried[id][1], 1.0, "%s: metres it is carried on by hand" % id)
		assert_lt(MapGeo.distance_to_polyline(points[by_hand], _built.ref.line_real(GAP_STREETS[id][2])), 1.0, "%s: metres from its row to where the hand-drawn piece ends" % id)
		assert_string_contains(_road(id)["source"], "carried %d m on by hand" % carried[id][1])
		# Straight on: the hand-drawn piece keeps the way the row sets off.
		for i in by_hand:
			assert_gt((points[i + 1] - points[i]).normalized().dot((points[by_hand + 1] - points[by_hand]).normalized()), 0.999, "%s is carried straight on" % id)
		var joins := _junctions_of(id, carried[id][0])
		assert_eq(joins.size(), 1, "places where %s joins %s" % [id, carried[id][0]])
		if joins.size() == 1:
			assert_lt(joins[0]["m"], 1.0, "metres along %s where it joins %s" % [id, carried[id][0]])

## Bates Street crosses the parkway's line on its way down to Second Avenue, and the interchange is at that crossing:
## a car leaves the parkway there and drives the foot of the street to Second Avenue.
func test_the_drive_to_west_mifflin_goes_down_the_foot_of_bates_street() -> void:
	if not _is_loaded() or _road(&"bates_st").is_empty():
		return
	var on_the_parkway := _junctions_of(&"bates_st", &"parkway_east")
	assert_eq(on_the_parkway.size(), 1, "places where Bates Street joins the Parkway East")
	if on_the_parkway.size() == 1:
		assert_gt(on_the_parkway[0]["m"], 10.0, "metres from the foot of Bates Street up to the parkway")
	var on_bates_st := 0.0
	var roads: Array[StringName] = []
	for leg in _built.roads.legs(&"downtown_centre", &"west_mifflin_centre"):
		roads.append(leg.road.id)
		if leg.road.id == &"bates_st":
			on_bates_st += absf(leg.to_m - leg.from_m)
	var at := roads.find(&"bates_st")
	assert_true(at > 0 and at + 1 < roads.size() and roads[at - 1] == &"parkway_east" and roads[at + 1] == &"second_ave",
		"Downtown to West Mifflin leaves the parkway by Bates Street for Second Avenue: %s" % ", ".join(roads))
	if on_the_parkway.size() == 1:
		assert_almost_eq(on_bates_st, on_the_parkway[0]["m"], 0.5, "metres of Bates Street it drives, from the parkway to the street's foot")

## Where a listed drive is on a road for no length, three roads meet at one corner: the place where the car comes
## onto that road and the place where it leaves it are the same. Farther apart, the car would step across a gap
## where no road is drawn.
## The one known case: Downtown, Grant Street, Second Avenue and the Boulevard of the Allies, where the car steps no
## more than KNOWN_STEP_MOST_M: about 6 m as the map is fitted today, and room for another fit. Round 3 looks at it.
const KNOWN_STEP := [&"grant_st", &"second_ave", &"blvd_of_the_allies"]
const KNOWN_STEP_MOST_M := 10.0

func test_no_listed_drive_steps_across_a_gap_on_a_road_it_drives_no_length_of() -> void:
	if not _is_loaded():
		return
	assert_eq(_built.data.targets.size(), 12, "drives")
	for target in _built.data.targets:
		var legs := _built.roads.legs(target["from"], target["to"], target["kinds"])
		for i in range(1, legs.size() - 1):
			if absf(legs[i].to_m - legs[i].from_m) >= 0.1:
				continue
			var step := legs[i - 1].road.at(legs[i - 1].to_m).distance_to(legs[i + 1].road.at(legs[i + 1].from_m))
			var where := "%s: metres from %s to %s, by no length of %s" % [target["to"], legs[i - 1].road.id, legs[i + 1].road.id, legs[i].road.id]
			if [legs[i - 1].road.id, legs[i].road.id, legs[i + 1].road.id] == KNOWN_STEP:
				assert_lte(step, KNOWN_STEP_MOST_M, where)
			else:
				assert_lt(step, 1.0, where)

func test_bates_street_has_an_interchange_with_the_parkway_east_at_oakland() -> void:
	if not _is_loaded() or _road(&"bates_st").is_empty():
		return
	var joins := _junctions_of(&"bates_st", &"parkway_east")
	assert_eq(joins.size(), 1, "places where Bates Street joins the Parkway East")
	if joins.size() == 1:
		assert_true(joins[0]["interchange"], "it is an interchange")
	var way := _way(&"downtown_centre", &"on_bates_st_below_the_boulevard")
	assert_true(way.has(&"parkway_east") and way.has(&"bates_st") and way.find(&"bates_st") == way.find(&"parkway_east") + 1,
		"from Downtown up Bates Street it is off the parkway at its foot: %s" % ", ".join(way))

## Beechwood Boulevard's row crosses the parkway's once, 45 m above the road in the Squirrel Hill Tunnel, and comes
## no nearer than 50 m to the parkway in the open. So the two do not join where they cross.
func test_beechwood_boulevard_crosses_the_parkway_east_only_over_the_squirrel_hill_tunnel() -> void:
	if not _is_loaded() or _road(&"beechwood_blvd").is_empty():
		return
	var boulevard := _built_road(&"beechwood_blvd")
	var parkway := _built_road(&"parkway_east")
	var tunnel := parkway.spans[0]
	var crossings := 0
	for i in range(1, boulevard.line.size()):
		for j in range(1, parkway.line.size()):
			var at: Variant = MapGeo.segment_crossing(boulevard.line[i - 1], boulevard.line[i], parkway.line[j - 1], parkway.line[j])
			if at != null:
				crossings += 1
				var m := parkway.along[j - 1] + parkway.line[j - 1].distance_to(at)
				assert_between(m, tunnel[0], tunnel[1], "metres along the parkway where Beechwood Boulevard crosses, which is in the tunnel")
	assert_eq(crossings, 1, "places where Beechwood Boulevard crosses the Parkway East")
	assert_eq(_junctions_of(&"beechwood_blvd", &"parkway_east").size(), 0, "places where the two join")

## The interchange at Squirrel Hill is a short ramp drawn by hand, west of the tunnel's west mouth, where the boulevard
## runs beside the parkway: the reference has no line for it.
func test_a_ramp_joins_the_parkway_east_and_beechwood_boulevard_at_squirrel_hill() -> void:
	if not _is_loaded():
		return
	var ramp := _road(&"squirrel_hill_ramp")
	if ramp.is_empty():
		return
	assert_eq(ramp["kind"], &"ramp")
	assert_eq(ramp["name"], "Squirrel Hill ramp")
	assert_true(str(ramp["source"]).begins_with("hand:"), "it is drawn by hand: %s" % ramp["source"])
	var points: PackedVector2Array = ramp["points_real"]
	assert_eq(points.size(), 2, "it is one straight stretch")
	assert_lt(MapGeo.distance_to_polyline(points[0], _built.ref.line_real(&"road:beechwood-blvd")), 1.0, "metres from its foot to Beechwood Boulevard's row")
	var parkway_real: PackedVector2Array = _road(&"parkway_east")["points_real"]
	var to_parkway := MapGeo.distance_to_polyline(points[0], parkway_real)
	assert_lt(MapGeo.distance_to_polyline(points[1], parkway_real), 1.0, "metres from its head to the Parkway East's line")
	assert_almost_eq(points[0].distance_to(points[1]), to_parkway, 1.0, "it goes straight to the nearest point of the parkway's line")
	var on_boulevard := _junctions_of(&"squirrel_hill_ramp", &"beechwood_blvd")
	assert_eq(on_boulevard.size(), 1, "places where it joins Beechwood Boulevard")
	var on_parkway := _junctions_of(&"parkway_east", &"squirrel_hill_ramp")
	assert_eq(on_parkway.size(), 1, "places where it joins the Parkway East")
	if on_parkway.size() == 1:
		assert_true(on_parkway[0]["interchange"], "it is an interchange")
		var tunnel := _built_road(&"parkway_east").spans[0]
		assert_lt(on_parkway[0]["m"], tunnel[0], "metres along the parkway: west of the tunnel's west mouth")

func test_a_car_leaves_the_parkway_east_for_beechwood_boulevard_at_squirrel_hill_and_gets_back_on() -> void:
	if not _is_loaded() or _road(&"squirrel_hill_ramp").is_empty():
		return
	var off := _way(&"downtown_centre", &"on_beechwood_blvd_east_of_the_ramp")
	var at := off.find(&"squirrel_hill_ramp")
	assert_true(at > 0 and at + 2 == off.size() and off[at - 1] == &"parkway_east" and off[at + 1] == &"beechwood_blvd",
		"from Downtown it is off the parkway by the ramp onto Beechwood Boulevard: %s" % ", ".join(off))
	var on := _way(&"on_beechwood_blvd_east_of_the_ramp", &"downtown_centre")
	assert_eq(on.slice(0, 3), [&"beechwood_blvd", &"squirrel_hill_ramp", &"parkway_east"] as Array[StringName], "and back on: %s" % ", ".join(on))
	var east := _way(&"on_beechwood_blvd_east_of_the_ramp", &"monroeville_centre")
	assert_eq(east.slice(0, 3), [&"beechwood_blvd", &"squirrel_hill_ramp", &"parkway_east"] as Array[StringName], "and on eastward through the tunnel: %s" % ", ".join(east))

## Squirrel Hill's centre is on Murray Avenue, which Beechwood Boulevard crosses a little east of the ramp.
func test_downtown_reaches_squirrel_hill_by_the_ramp() -> void:
	if not _is_loaded() or _road(&"squirrel_hill_ramp").is_empty():
		return
	var way := _way(&"downtown_centre", &"squirrel_hill_centre")
	assert_true(way.has(&"squirrel_hill_ramp"), "from Downtown to Squirrel Hill: %s" % ", ".join(way))

# --- Outlines: a neighborhood in two pieces shows both ---

func test_the_three_detached_pieces_show_with_their_neighborhoods_and_no_other_area_has_one() -> void:
	if not _is_loaded():
		return
	var pieces := {&"troy_hill": &"nb:Troy Hill", &"lincoln_lemington_belmar": &"nb:Lincoln-Lemington-Belmar", &"marshall_shadeland": &"nb:Marshall-Shadeland"}
	for area in _built.data.areas:
		var rings: Array[PackedVector2Array] = _built.areas_game[area["id"]]
		var further := rings.size() - _built.main_rings(area).size()
		assert_eq(further, int(pieces.has(area["id"])), "further pieces of %s" % area["id"])
		if further == 1 and pieces.has(area["id"]):
			assert_eq(rings[rings.size() - 1], _built.warp.line_to_game(_built.ref.more_real(pieces[area["id"]])[0]), "%s: its further piece is the reference's" % area["id"])

# --- The centre of a place is somewhere a car would stop ---

## A neighborhood's centroid may fall in a cemetery, as Central Lawrenceville's does in Allegheny Cemetery. Its centre
## then stands by its main street, by hand.
func test_no_centre_a_drive_ends_at_lies_in_a_cemetery_a_zoo_or_a_basin() -> void:
	if not _is_loaded():
		return
	var centres := 0
	for id: StringName in _built.data.anchors:
		var anchor: Dictionary = _built.data.anchors[id]
		if anchor["kind"] != &"centre" or not anchor["routable"]:
			continue
		centres += 1
		for ground in _built.data.grounds:
			if ground["kind"] in [&"cemetery", &"zoo", &"basin"]:
				assert_false(MapGeo.point_in_polygon(_built.anchors_game[id], _built.grounds_game[ground["id"]]),
					"%s lies in %s, a %s" % [id, ground["id"], ground["kind"]])
	assert_gt(centres, 60, "centres a drive may end at")

func test_a_drive_to_lawrenceville_ends_on_butler_street() -> void:
	if not _is_loaded():
		return
	var legs := _built.roads.legs(&"downtown_centre", &"lawrenceville_centre")
	assert_false(legs.is_empty(), "there is a way from Downtown to Lawrenceville")
	if legs.is_empty():
		return
	assert_eq(legs[legs.size() - 1].road.id, &"butler_st")
	for leg in legs:
		assert_false(LANES.has(leg.road.id), "Downtown to Lawrenceville goes by %s" % leg.road.id)

## Oakland's and Shadyside's centroids are nearer another street than the one a local means by the place, as
## Lawrenceville's is. Each of the three centres stands on its area's main street, and a drive there ends on it.
func test_a_drive_to_oakland_shadyside_or_lawrenceville_ends_on_its_main_street() -> void:
	if not _is_loaded():
		return
	for id: StringName in [&"oakland", &"shadyside", &"lawrenceville"]:
		var area := _entry(_built.data.areas, id, "area")
		if area.is_empty():
			continue
		var legs := _built.roads.legs(&"downtown_centre", area["centre"])
		assert_false(legs.is_empty(), "there is a way from Downtown to %s" % area["name"])
		if not legs.is_empty():
			assert_eq(legs[legs.size() - 1].road.id, area["main_street"], "the street a drive to %s ends on" % area["name"])

# --- Notes 6 and 7: the trails ---

func _has_trails() -> bool:
	for id in TRAILS:
		if _road(id).is_empty():
			return false
	return true

## The trails a bike takes from one probe to another, in order.
func _ride(from: StringName, to: StringName) -> Array[StringName]:
	var ids: Array[StringName] = []
	for leg in _probed.roads.legs(from, to, BY_TRAIL):
		# Where two trails meet end to end, the place is on both: a leg of no length is no ride.
		if absf(leg.to_m - leg.from_m) > 0.01:
			ids.append(leg.road.id)
	return ids

func _length_of(id: StringName) -> float:
	return _probed.roads.roads.filter(func(road: MapRoads.Road) -> bool: return road.id == id)[0].length()

func test_note_6_the_strip_bike_trail_runs_from_thirty_first_street_down_the_allegheny_to_the_point() -> void:
	if not _is_loaded():
		return
	var trail := _road(&"strip_trail")
	if trail.is_empty():
		return
	assert_eq(trail["name"], "Strip Bike Trail")
	assert_eq(trail["kind"], &"trail")
	assert_string_starts_with(trail["source"], "hand: the owner's round 1 note 6, along the bank of river:allegheny")
	var points: PackedVector2Array = trail["points_real"]
	assert_lt(MapGeo.distance_to_polyline(points[0], _road(&"thirty_first_st")["points_real"]), 3.0, "metres from the line of 31st Street to where it starts")
	assert_lt(points[0].distance_to(_built.data.real_of(&"thirty_first_street_bridge_south")), 30.0, "metres from the south end of the bridge to where it starts")
	assert_lt(points[points.size() - 1].distance_to(_built.data.real_of(&"the_point")), 30.0, "metres from the tip of the Point to where it ends")
	assert_eq(trail["spans"].size(), 0, "it crosses no river")
	for i in points.size():
		assert_false(_built.ref.is_water(points[i]), "point %d is on land" % i)

func test_note_7_the_passage_is_two_entries_that_bear_its_name() -> void:
	if not _is_loaded() or not _has_trails():
		return
	var bank := _road(&"great_allegheny_passage")
	var far := _road(&"great_allegheny_passage_south")
	for entry: Dictionary in [bank, far]:
		assert_eq(entry["name"], "Great Allegheny Passage", str(entry["id"]))
		assert_eq(entry["kind"], &"trail", str(entry["id"]))
	assert_string_starts_with(bank["source"], "hand: the owner's round 1 note 7, along the bank of river:monongahela")
	assert_string_starts_with(far["source"], str(PASSAGE_ROW))
	assert_string_contains(far["source"], "the owner's round 1 note 7")
	var bank_points: PackedVector2Array = bank["points_real"]
	var far_points: PackedVector2Array = far["points_real"]
	assert_lt(bank_points[bank_points.size() - 1].distance_to(far_points[0]), 0.5, "metres from the end of the one to the start of the other")
	assert_eq(_junctions_of(&"great_allegheny_passage", &"great_allegheny_passage_south").size(), 1, "places where the two join")

func test_notes_6_and_7_the_two_trails_meet_at_the_point() -> void:
	if not _is_loaded() or not _has_trails():
		return
	var strip: PackedVector2Array = _road(&"strip_trail")["points_real"]
	var passage: PackedVector2Array = _road(&"great_allegheny_passage")["points_real"]
	assert_lt(strip[strip.size() - 1].distance_to(passage[0]), 0.5, "metres from the end of the Strip trail to the start of the Passage")
	assert_lt(passage[0].distance_to(_built.data.real_of(&"the_point")), 30.0, "metres from the tip of the Point to where the Passage starts")
	var joins := _junctions_of(&"strip_trail", &"great_allegheny_passage")
	assert_eq(joins.size(), 1, "places where the two join")
	if joins.size() == 1:
		assert_almost_eq(joins[0]["m"], _built_road(&"strip_trail").length(), 1.0, "metres along the Strip trail to the join")

func test_note_7_the_passage_crosses_the_monongahela_on_a_span_of_its_own_beside_the_hot_metal_bridge() -> void:
	if not _is_loaded() or not _has_trails():
		return
	_assert_lands_on_both_banks(&"hot_metal_trail_bridge")
	var trail := _built_road(&"great_allegheny_passage")
	var bridge := _built_road(&"hot_metal_bridge")
	assert_eq(trail.spans.size(), 1, "spans of the piece along the banks")
	if trail.spans.size() != 1:
		return
	var span := trail.piece(trail.spans[0][0], trail.spans[0][1])
	var road_span := bridge.piece(bridge.spans[0][0], bridge.spans[0][1])
	var apart := INF
	var farthest := 0.0
	for p in _along(span):
		apart = minf(apart, MapGeo.distance_to_polyline(p, bridge.line))
		farthest = maxf(farthest, MapGeo.distance_to_polyline(p, road_span))
	assert_gte(apart, SPAN_APART_M, "metres in the game from the trail's span to the line of the Hot Metal Bridge, at the least")
	assert_lt(farthest, 3.0 * SPAN_APART_M, "metres in the game from the trail's span to the bridge, at the most: it is beside it")
	assert_string_contains(_road(&"great_allegheny_passage")["source"], "upstream of the Hot Metal Bridge")
	assert_eq(_junctions_of(&"great_allegheny_passage", &"hot_metal_bridge").size(), 0, "the trail's span is no way onto the road bridge")

func test_note_7_the_passage_crosses_the_monongahela_again_on_the_riverton_bridge() -> void:
	if not _is_loaded() or not _has_trails():
		return
	_assert_lands_on_both_banks(&"riverton_bridge")
	var far := _road(&"great_allegheny_passage_south")
	var points: PackedVector2Array = far["points_real"]
	var row := _built.ref.real(&"wd:Q14629074")
	var span: Dictionary = far["spans"][0]
	assert_eq([span["from"], span["to"]], [1, 2], "the span is its second stretch")
	var nearest := Geometry2D.get_closest_point_to_segment(row, points[1], points[2])
	assert_lt(row.distance_to(nearest), 60.0, "metres from the bridge's place in the reference to the span")

func test_note_7_the_passage_goes_on_by_the_fifteenth_avenue_bridge_to_the_census_line_and_along_it() -> void:
	if not _is_loaded() or not _has_trails():
		return
	var far := _road(&"great_allegheny_passage_south")
	var points: PackedVector2Array = far["points_real"]
	var row := _built.ref.line_real(PASSAGE_ROW)
	var by_hand := points.size() - PASSAGE_LAST - 1
	assert_gt(by_hand, 4, "points by hand before the row's first %d: more than the bridge's two ends and the two places" % (PASSAGE_LAST + 1))
	for i in PASSAGE_LAST + 1:
		if points[by_hand + i].distance_to(row[i]) > 0.5:
			fail_test("point %d is not the row's point %d" % [by_hand + i, i])
			break
	# By hand it runs from the bridge over the Monongahela to the place of the bridge over the Youghiogheny and on
	# to the row.
	var at_bridge := -1
	for i in range(3, by_hand):
		if points[i].distance_to(_built.ref.real(&"wd:Q5447445")) < 0.5:
			at_bridge = i
		assert_gte(points[i].distance_to(points[i - 1]), 24.9, "metres from point %d to point %d" % [i - 1, i])
	assert_gt(at_bridge, 3, "the point that is the Fifteenth Avenue Bridge's place")
	for named: String in ["wd:Q5447445", "wd:Q14629074", "Fifteenth Avenue Bridge", "Riverton Bridge", "Youghiogheny"]:
		assert_string_contains(far["source"], named)

func test_note_7_the_passage_ends_at_the_last_point_of_its_row_within_7000_m_of_the_point() -> void:
	if not _is_loaded() or not _has_trails():
		return
	var row := _built.ref.line_real(PASSAGE_ROW)
	var line := _built_road(&"great_allegheny_passage_south").line
	assert_lt(line[line.size() - 1].distance_to(_built.warp.to_game(row[PASSAGE_LAST])), 0.5, "metres in the game from the row's point %d to its end" % PASSAGE_LAST)
	assert_lte(line[line.size() - 1].length(), MapPlaceChecks.FARTHEST_M, "metres in the game from the Point to its end")
	assert_gt(_built.warp.to_game(row[PASSAGE_LAST + 1]).length(), MapPlaceChecks.FARTHEST_M, "metres in the game from the Point to the row's next point")
	for p in line:
		if p.length() > MapPlaceChecks.FARTHEST_M:
			fail_test("the Passage is %.0f m from the Point at (%.0f, %.0f)" % [p.length(), p.x, p.y])
			break

func test_notes_6_and_7_each_trail_stays_on_land_but_for_its_span() -> void:
	if not _is_loaded() or not _has_trails():
		return
	var spans := 0
	for id in TRAILS:
		var trail := _built_road(id)
		spans += trail.spans.size()
		var deepest := 0.0
		var at := Vector2.ZERO
		var metres := 0.0
		while metres <= trail.length():
			if not trail.in_span(metres, -MapRoads.TOUCH_M):
				var depth := MapRoadChecks.out_from_shore(_built, trail.at(metres))
				if depth > deepest:
					deepest = depth
					at = trail.at(metres)
			metres += STEP_M
		assert_lt(deepest, MapRoadChecks.DRY_SLACK_M, "%s: metres out from the shore at (%.0f, %.0f), off its span" % [id, at.x, at.y])
	assert_eq(spans, 2, "the Passage crosses the Monongahela twice, and no trail crosses a river anywhere else")

func test_notes_6_and_7_a_bike_rides_from_the_strip_to_homestead() -> void:
	if not _is_loaded() or not _has_trails():
		return
	var from := &"on_the_strip_trail_at_thirty_first_st"
	var to := &"on_the_passage_by_homestead"
	assert_eq(_ride(from, to), [&"strip_trail", &"great_allegheny_passage"] as Array[StringName])
	var seconds := _probed.roads.drive_time(from, to, BY_TRAIL)
	assert_almost_eq(seconds, _probed.roads.route_length(from, to, BY_TRAIL) / MapRoads.SPEED[&"trail"], 0.01, "at a bike's speed")
	assert_gt(_probed.roads.route_length(from, to, BY_TRAIL), _length_of(&"strip_trail") - 1.0, "the whole of the Strip trail is ridden")
	# Homestead for a rider is where the trail passes the middle of the borough nearest.
	var stop: Vector2 = _probed.anchors_game[to]
	var centre: Vector2 = _probed.anchors_game[&"homestead_centre"]
	assert_lt(MapGeo.distance_to_polyline(stop, _built_road(&"great_allegheny_passage").line), 1.0, "metres from the Passage to the stop")
	assert_almost_eq(stop.distance_to(centre), MapGeo.distance_to_polyline(centre, _built_road(&"great_allegheny_passage").line), 5.0,
		"the stop is the place on the Passage nearest the middle of Homestead")
	assert_lt(stop.distance_to(centre), 250.0, "metres in the game from the middle of Homestead to the stop")
	var by_car := _way(from, to)
	assert_false(by_car.is_empty(), "there is a way there for a car")
	for id in by_car:
		assert_false(id in TRAILS, "a car there goes by the streets, and not by %s" % id)

func test_note_7_a_bike_rides_the_passage_unbroken_from_the_point_to_its_last_point() -> void:
	if not _is_loaded() or not _has_trails():
		return
	var from := &"on_the_trails_at_the_point"
	var to := &"the_last_point_of_the_passage"
	assert_eq(_ride(from, to), [&"great_allegheny_passage", &"great_allegheny_passage_south"] as Array[StringName])
	var whole := _length_of(&"great_allegheny_passage") + _length_of(&"great_allegheny_passage_south")
	assert_almost_eq(_probed.roads.route_length(from, to, BY_TRAIL), whole, 1.0, "metres ridden, and the length of the two pieces")
	assert_eq(_ride(&"on_the_strip_trail_at_thirty_first_st", to), TRAILS, "and from the Strip it is all three")

func test_notes_6_and_7_no_listed_drive_changes_when_the_trails_are_taken_out() -> void:
	if not _is_loaded() or not _has_trails():
		return
	var tables := {}
	for file: String in MapData.FILES + MapData.OPTIONAL_FILES:
		if FileAccess.file_exists("%s/%s.json" % [DIR, file]):
			tables[file] = JSON.parse_string(FileAccess.get_file_as_string("%s/%s.json" % [DIR, file]))
	tables["roads"] = tables["roads"].filter(func(road: Dictionary) -> bool: return road["kind"] != "trail")
	tables["map"]["links"] = tables["map"]["links"].filter(func(link: Dictionary) -> bool: return not StringName(link.get("road", "")) in TRAILS)
	var without := MapBuild.build_from(MapData.from_tables(tables, _built.ref), _built.ref)
	assert_eq(without.data.errors, PackedStringArray())
	if not without.data.errors.is_empty():
		return
	assert_eq(without.roads.roads.size(), _built.roads.roads.size() - TRAILS.size(), "roads without the trails")
	assert_eq(_built.data.targets.size(), 12, "listed drives")
	for target in _built.data.targets:
		var drive := "%s > %s" % [target["from"], target["to"]]
		assert_almost_eq(_built.roads.drive_time(target["from"], target["to"], target["kinds"]),
			without.roads.drive_time(target["from"], target["to"], target["kinds"]), 0.001, drive)
		assert_almost_eq(_built.roads.route_length(target["from"], target["to"], target["kinds"]),
			without.roads.route_length(target["from"], target["to"], target["kinds"]), 0.01, drive)
		assert_eq(_built.roads.legs(target["from"], target["to"], target["kinds"]).map(func(leg: MapGraph.Leg) -> StringName: return leg.road.id),
			without.roads.legs(target["from"], target["to"], target["kinds"]).map(func(leg: MapGraph.Leg) -> StringName: return leg.road.id), drive)

func test_notes_6_and_7_a_trail_crosses_a_parkway_only_where_a_pass_is_declared() -> void:
	if not _is_loaded() or not _has_trails():
		return
	var crossed := 0
	for id in TRAILS:
		var trail := _built_road(id)
		var declared: Array = _road(id)["passes"].map(func(other: Dictionary) -> StringName: return other["with"])
		for road in _built.roads.roads:
			if not road.kind in MapRoads.NO_LEVEL_CROSSING:
				continue
			var crosses := false
			for i in range(1, trail.line.size()):
				for j in range(1, road.line.size()):
					crosses = crosses or MapGeo.segment_crossing(trail.line[i - 1], trail.line[i], road.line[j - 1], road.line[j]) != null
			if crosses:
				crossed += 1
				assert_has(declared, road.id, "%s crosses %s" % [id, road.id])
			assert_eq(_junctions_of(id, road.id).size(), 0, "%s joins %s" % [id, road.id])
	assert_gt(crossed, 0, "the trails cross the parkways at the Point")
	for open in _built.roads.unjoined_crossings():
		assert_false(open["a"] in TRAILS or open["b"] in TRAILS, "left open: %s" % str(open))

## A trail goes under the bridges and beside the streets, and there is no way from it onto any of them. Where a rider
## gets on is for the owner to say.
func test_notes_6_and_7_a_trail_joins_no_street() -> void:
	if not _is_loaded() or not _has_trails():
		return
	var joins := 0
	for junction in _built.roads.junctions:
		var kinds: Array[StringName] = [junction.a.kind, junction.b.kind]
		if &"trail" in kinds:
			joins += 1
			assert_eq(kinds, [&"trail", &"trail"] as Array[StringName], "the kinds of %s and %s, which join" % [junction.a.id, junction.b.id])
	assert_eq(joins, 2, "places where a trail joins: the Strip trail and the Passage at the Point, and the Passage's two pieces")

func test_notes_6_and_7_a_rider_meets_no_ledge_where_a_trail_crosses_a_road_on_the_level() -> void:
	if not _is_loaded() or not _has_trails():
		return
	for crossing in _built.roads.level_crossings():
		assert_lte(absf(crossing["trail_m"] - crossing["road_m"]), LEDGE_M, "%s and %s at (%.0f, %.0f): metres between them in height" % [
			crossing["trail"], crossing["road"], crossing["at"].x, crossing["at"].y])
	for id in TRAILS:
		assert_lte(_built.roads.steepest_pct(id), MapRoads.CAP_PCT[&"trail"], "%s: its steepest slope" % id)
		assert_lte(_built.roads.deepest_cut(id)["depth_m"], MapRoads.CUT_LIMIT_M[&"trail"], "%s: its deepest cut or fill" % id)

# --- All the notes together ---

## The page's box is the map's extent, which takes no account of grounds or landmarks.
func test_every_ground_and_landmark_lies_inside_the_page_s_box() -> void:
	if not _is_loaded():
		return
	assert_gt(_built.data.grounds.size(), 0, "grounds")
	for ground in _built.data.grounds:
		for p in _built.grounds_game[ground["id"]]:
			if not _built.extent.has_point(p):
				fail_test("%s reaches outside the box at (%.0f, %.0f)" % [ground["id"], p.x, p.y])
				break
	for landmark in _built.data.landmarks:
		for p in MapGroundChecks.footprint(_built.landmarks_game[landmark["id"]], landmark["footprint_m"]):
			assert_true(_built.extent.has_point(p), "%s is inside the box" % landmark["id"])

func test_every_check_of_round_2_passes_or_is_a_listed_exception() -> void:
	if not _is_loaded():
		return
	var states := {}
	for result in MapChecks.run(_built, 2):
		states[result["id"]] = result["state"]
		assert_ne(result["state"], "fail", "%s: %s" % [result["id"], ", ".join(result["entries"].slice(0, 4))])
	for id: StringName in [&"links_present", &"reachable", &"slopes", &"crossings", &"dry", &"landmarks_dry"]:
		assert_eq(states.get(id), "pass", str(id))
