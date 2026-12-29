extends GutTest
## The owner's notes on the round 1 drawing (docs/stage2a-markup.md), as the real map file answers them. One test or
## more for each note, named for it.

const DIR := "res://data/map"
const NAMES := "res://data/names.json"
## Places for these tests to drive between, as [latitude, longitude]. Each is on the road it is named for.
const PROBES: Dictionary = {
	"on_stanton_ave": [40.469869, -79.921578],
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
}
## The cemetery's lanes, each with the row of the reference table it is.
const LANES: Dictionary = {&"cemetery_through": &"lane:cemetery-through", &"cemetery_north": &"lane:cemetery-north",
	&"cemetery_middle": &"lane:cemetery-middle", &"cemetery_east_out": &"lane:cemetery-east-out", &"cemetery_east_back": &"lane:cemetery-east-back"}
## The sides of the Commons in order round the square, each with its name and the row of the reference table it is on.
const SIDES: Dictionary = {&"south_commons": ["South Commons", "road:commons"], &"east_commons": ["East Commons", "road:commons"],
	&"north_commons": ["North Commons", "road:commons"], &"west_commons": ["West Commons", "road:west-commons"]}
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
	assert_string_contains(road["source"], "stops beside the zoo")
	assert_false(str(road["source"]).contains("behind"), "the reference does not show it running behind the zoo")
	var row := _built.ref.line_real(&"road:lake-dr")
	var points: PackedVector2Array = road["points_real"]
	assert_lt(points[0].distance_to(row[0]), 0.5, "metres from the row's north end")
	assert_lt(points[points.size() - 1].distance_to(row[row.size() - 1]), 0.5, "metres from the row's south end")
	assert_almost_eq(MapGeo.polyline_length(points), MapGeo.polyline_length(row), 1.0, "metres long")

func test_note_1_a_car_can_drive_from_stanton_avenue_onto_lake_drive_to_its_far_end() -> void:
	if not _is_loaded() or _road(&"lake_dr").is_empty():
		return
	assert_eq(_way(&"on_stanton_ave", &"lake_dr_far_end"), [&"stanton_ave", &"lake_dr"] as Array[StringName])
	assert_eq(_way(&"lake_dr_far_end", &"on_stanton_ave"), [&"lake_dr", &"stanton_ave"] as Array[StringName])
	var legs := _probed.roads.legs(&"on_stanton_ave", &"lake_dr_far_end")
	if legs.size() != 2:
		return
	assert_almost_eq(legs[0].to_m, legs[0].road.length(), 0.5, "it leaves Stanton Avenue where that ends")
	var far_end := _probed.warp.to_game(_probed.data.real_of(&"lake_dr_far_end"))
	assert_lt(legs[1].road.at(legs[1].to_m).distance_to(far_end), 1.0, "metres from Lake Drive's far end, where the drive stops")
	assert_almost_eq(absf(legs[1].to_m - legs[1].from_m), legs[1].road.length(), 0.5, "the whole of Lake Drive is driven")

func test_note_1_lake_drive_ends_within_150_m_of_the_zoo() -> void:
	if not _is_loaded() or _road(&"lake_dr").is_empty() or _ground(&"zoo").is_empty():
		return
	var far_end: Vector2 = _road(&"lake_dr")["points_real"][0]
	var zoo: PackedVector2Array = _ground(&"zoo")["outline_real"]
	assert_lt(MapGeo.distance_to_polyline(far_end, zoo), 150.0, "real metres from Lake Drive's far end to the zoo")
	assert_false(MapGeo.point_in_polygon(far_end, zoo), "Lake Drive stops beside the zoo, not inside it")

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
	assert_eq(_way(&"on_north_commons", &"highland_park_centre").slice(0, 2), [&"north_commons", &"east_commons"] as Array[StringName],
		"the way out to the east is round the corner of the square")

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
	for id: StringName in [&"reachable", &"slopes", &"crossings", &"dry", &"landmarks_dry"]:
		assert_eq(states.get(id), "pass", str(id))
