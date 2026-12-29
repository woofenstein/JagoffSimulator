extends GutTest
## The owner's notes on the round 2 drawing (docs/stage2a-markup.md), as the real map file answers them. One test or
## more for each note, named for it.

const DIR := "res://data/map"
## Places for these tests to drive between, as [latitude, longitude]. Each is on the road it is named for.
const PROBES: Dictionary = {
	"stanton_ave_east_end": [40.475216, -79.910809],
	"north_negley_ave_north_end": [40.479663, -79.922263],
	"on_north_negley_ave": [40.4785, -79.92297],
	"bunkerhill_st_east_end": [40.478487, -79.916162],
}
## The streets of notes 1 and 2.
const NEW_STREETS: Array[StringName] = [&"lake_dr_west", &"bunkerhill_st"]
const LOCAL: Array[StringName] = [&"local"]
## Lake Drive's link keeps at least this far from the zoo, in metres of the game.
const ZOO_CLEAR_M := 8.0
## It is inside Highland Park, or no farther out of it than this, in real metres.
const PARK_SLACK_M := 30.0
## Along a line, places are looked at no farther apart than this.
const STEP_M := 5.0

var _built: BuiltMap
var _probed: BuiltMap    # the same map with PROBES among its anchors, and no heights

func before_all() -> void:
	_built = MapBuild.build(DIR)
	var tables := _tables()
	for id: String in PROBES:
		tables["map"]["anchors"].append({"id": id, "name": id, "kind": "landmark", "ref": "hand", "real": PROBES[id], "height_real_m": 0.0,
			"source": "hand: a place for a test to drive to", "routable": true})
	_probed = MapBuild.build_from(MapData.from_tables(tables, _built.ref), _built.ref, false)

func _tables() -> Dictionary:
	var tables := {}
	for file: String in MapData.FILES + MapData.OPTIONAL_FILES:
		if FileAccess.file_exists("%s/%s.json" % [DIR, file]):
			tables[file] = JSON.parse_string(FileAccess.get_file_as_string("%s/%s.json" % [DIR, file]))
	return tables

## False, with the test failed, when the map did not load or a street of notes 1 and 2 is missing.
func _has_new_streets() -> bool:
	if not (_built.data.errors.is_empty() and _probed.data.errors.is_empty() and _built.warp != null):
		fail_test("the map file did not load: %s" % ", ".join((_built.data.errors + _probed.data.errors).slice(0, 5)))
		return false
	for id in NEW_STREETS:
		if _road(id).is_empty():
			fail_test("there is no road %s" % id)
			return false
	return true

func _road(id: StringName) -> Dictionary:
	for road in _built.data.roads:
		if road["id"] == id:
			return road
	return {}

func _length_of(id: StringName) -> float:
	return MapGeo.polyline_length(_built.roads.line(id))

## The legs a car drives, without those of no length: where three roads share a place, one may stand between two others.
func _legs(from: StringName, to: StringName, kinds: Array[StringName] = []) -> Array[MapGraph.Leg]:
	return _probed.roads.legs(from, to, kinds).filter(func(leg: MapGraph.Leg) -> bool: return absf(leg.to_m - leg.from_m) > 0.01)

func _ids_of(legs: Array[MapGraph.Leg]) -> Array:
	return legs.map(func(leg: MapGraph.Leg) -> StringName: return leg.road.id)

## Where two roads join, as metres along the first and along the second.
func _joins_of(a: StringName, b: StringName) -> PackedVector2Array:
	var out := PackedVector2Array()
	for junction in _built.roads.junctions:
		if junction.a.id == a and junction.b.id == b:
			out.append(Vector2(junction.a_m, junction.b_m))
		elif junction.a.id == b and junction.b.id == a:
			out.append(Vector2(junction.b_m, junction.a_m))
	return out

func test_the_map_file_loads_with_no_errors() -> void:
	assert_eq(_built.data.errors, PackedStringArray())
	assert_eq(_probed.data.errors, PackedStringArray())

# --- Note 1: Lake Drive connects with North Negley Avenue ---

func test_note_1_lake_drive_goes_on_by_hand_to_the_north_end_of_north_negley_avenue() -> void:
	if not _has_new_streets():
		return
	var link := _road(&"lake_dr_west")
	assert_eq(link["name"], "Lake Drive")
	assert_eq(link["kind"], &"local")
	assert_string_starts_with(link["source"], "hand: the owner's round 2 note 1")
	assert_string_contains(link["source"], "Hill St")
	var points: PackedVector2Array = link["points_real"]
	var drive := _built.ref.line_real(&"road:lake-dr")
	var avenue := _built.ref.line_real(&"road:north-negley-ave")
	assert_lt(points[0].distance_to(drive[0]), 0.5, "metres from Lake Drive's north end to where it starts")
	assert_lt(points[points.size() - 1].distance_to(avenue[avenue.size() - 1]), 0.5, "metres from the avenue's north end to where it ends")

## The quickest way from Stanton Avenue to North Negley Avenue is not this one, so the drive is held to local streets
## from where Stanton Avenue ends.
func test_note_1_a_car_drives_from_stanton_avenue_by_lake_drive_to_north_negley_avenue_without_turning_back() -> void:
	if not _has_new_streets():
		return
	for ends: Array in [[&"stanton_ave_east_end", &"north_negley_ave_north_end", [&"lake_dr", &"lake_dr_west"]],
			[&"north_negley_ave_north_end", &"stanton_ave_east_end", [&"lake_dr_west", &"lake_dr"]]]:
		var legs := _legs(ends[0], ends[1], LOCAL)
		assert_eq(_ids_of(legs), ends[2], "from %s to %s" % [ends[0], ends[1]])
		for leg in legs:
			assert_almost_eq(absf(leg.to_m - leg.from_m), leg.road.length(), 0.5, "%s is driven from end to end" % leg.road.id)
	# On past both ends: the four roads lead on, each from the end of the one before.
	var stanton := _built.roads.line(&"stanton_ave")
	var drive := _built.roads.line(&"lake_dr")
	drive.reverse()
	var link := _built.roads.line(&"lake_dr_west")
	var negley := _built.roads.line(&"north_negley_ave")
	negley.reverse()
	var lines: Array[PackedVector2Array] = [stanton, drive, link, negley]
	for i in range(1, lines.size()):
		var before := lines[i - 1]
		var after := lines[i]
		assert_lt(before[before.size() - 1].distance_to(after[0]), 1.0, "metres between road %d of the way and the next" % i)
		var coming := before[before.size() - 1] - before[before.size() - 2]
		var going := after[1] - after[0]
		assert_lt(rad_to_deg(absf(coming.angle_to(going))), 90.0, "degrees a car turns from road %d of the way onto the next" % i)
	assert_eq(_joins_of(&"stanton_ave", &"lake_dr").size(), 1, "places where Stanton Avenue joins Lake Drive")
	assert_eq(_joins_of(&"lake_dr_west", &"north_negley_ave").size(), 1, "places where Lake Drive joins North Negley Avenue")

func test_note_1_the_link_keeps_clear_of_the_zoo_and_to_highland_park() -> void:
	if not _has_new_streets():
		return
	var zoo: PackedVector2Array = _built.grounds_game[&"zoo"]
	var least := INF
	var inside := 0
	for p in MapGeo.resample(_built.roads.line(&"lake_dr_west"), 1.0):
		least = minf(least, MapGeo.distance_to_polyline(p, zoo))
		inside += int(MapGeo.point_in_polygon(p, zoo))
	assert_eq(inside, 0, "places on the link that are inside the zoo")
	assert_gte(least, ZOO_CLEAR_M, "metres in the game from the link to the zoo, at the least")
	var park := _built.ref.line_real(&"lm:highland-park")
	var farthest := 0.0
	for p in MapGeo.resample(_road(&"lake_dr_west")["points_real"], STEP_M):
		if not MapGeo.point_in_polygon(p, park):
			farthest = maxf(farthest, MapGeo.distance_to_polyline(p, park))
	assert_lte(farthest, PARK_SLACK_M, "real metres that the link goes out of Highland Park, at the most")

# --- Note 2: Bunkerhill Street connects North Negley Avenue to the end of Highland Avenue by the park ---

func test_note_2_bunkerhill_street_is_its_census_line_from_the_west_to_north_highland_avenue() -> void:
	if not _has_new_streets():
		return
	var street := _road(&"bunkerhill_st")
	assert_eq(street["name"], "Bunkerhill Street")
	assert_eq(street["kind"], &"local")
	assert_string_starts_with(street["source"], "road:bunkerhill-st")
	assert_string_contains(street["source"], "the owner's round 2 note 2")
	var points: PackedVector2Array = street["points_real"]
	var row := _built.ref.line_real(&"road:bunkerhill-st")
	assert_lt(points[1].distance_to(row[0]), 0.5, "metres from the row's west end to where the hand-drawn piece ends")
	for i in range(1, points.size()):
		assert_lt(MapGeo.distance_to_polyline(points[i], row), 0.5, "metres from its point %d to its row" % i)
	assert_lt(MapGeo.distance_to_polyline(points[points.size() - 1], _road(&"north_highland_ave")["points_real"]), 0.5, "metres from the avenue to where it ends")

func test_note_2_a_car_drives_from_north_negley_avenue_onto_north_highland_avenue_by_bunkerhill_street_alone() -> void:
	if not _has_new_streets():
		return
	var there := _legs(&"north_negley_ave_north_end", &"bunkerhill_st_east_end")
	assert_eq(_ids_of(there), [&"bunkerhill_st"])
	if there.size() == 1:
		assert_almost_eq(absf(there[0].to_m - there[0].from_m), there[0].road.length(), 0.5, "the whole of the street is driven")
	assert_eq(_ids_of(_legs(&"on_north_negley_ave", &"highland_park_entrance")), [&"north_negley_ave", &"bunkerhill_st", &"north_highland_ave"])
	assert_eq(_ids_of(_legs(&"highland_park_entrance", &"on_north_negley_ave")), [&"north_highland_ave", &"bunkerhill_st", &"north_negley_ave"])
	var joins := _joins_of(&"north_highland_ave", &"bunkerhill_st")
	assert_eq(joins.size(), 1, "places where the two join: the street does not lie along the avenue")
	if joins.size() == 1:
		assert_between(_length_of(&"north_highland_ave") - joins[0].x, 0.0, 15.0, "metres in the game from the join to the avenue's north end")
		assert_almost_eq(joins[0].y, _length_of(&"bunkerhill_st"), 0.5, "metres along the street to the join, which is its east end")

func test_notes_1_and_2_three_streets_share_the_north_end_of_north_negley_avenue() -> void:
	if not _has_new_streets():
		return
	var negley: PackedVector2Array = _road(&"north_negley_ave")["points_real"]
	var link: PackedVector2Array = _road(&"lake_dr_west")["points_real"]
	var bunkerhill: PackedVector2Array = _road(&"bunkerhill_st")["points_real"]
	assert_eq(link[link.size() - 1], negley[negley.size() - 1], "where Lake Drive ends")
	assert_eq(bunkerhill[0], negley[negley.size() - 1], "where Bunkerhill Street starts")
	for pair: Array in [[&"north_negley_ave", &"lake_dr_west"], [&"north_negley_ave", &"bunkerhill_st"], [&"bunkerhill_st", &"lake_dr_west"]]:
		assert_eq(_joins_of(pair[0], pair[1]).size(), 1, "places where %s joins %s" % pair)

func test_notes_1_and_2_no_listed_drive_changes_when_the_two_streets_are_taken_out() -> void:
	if not _has_new_streets():
		return
	var tables := _tables()
	tables["roads"] = tables["roads"].filter(func(road: Dictionary) -> bool: return not StringName(road["id"]) in NEW_STREETS)
	var without := MapBuild.build_from(MapData.from_tables(tables, _built.ref), _built.ref, false)
	assert_eq(without.data.errors, PackedStringArray())
	if not without.data.errors.is_empty():
		return
	assert_eq(without.roads.roads.size(), _built.roads.roads.size() - NEW_STREETS.size(), "roads without the two")
	assert_eq(_built.data.targets.size(), 12, "listed drives")
	for target in _built.data.targets:
		assert_almost_eq(_built.roads.drive_time(target["from"], target["to"], target["kinds"]),
			without.roads.drive_time(target["from"], target["to"], target["kinds"]), 0.001, "%s > %s" % [target["from"], target["to"]])
	assert_almost_eq(_built.roads.drive_time(&"downtown_centre", &"highland_park_entrance", [&"main"] as Array[StringName]), 231.541, 0.001,
		"seconds from Downtown to Highland Park by main streets")
