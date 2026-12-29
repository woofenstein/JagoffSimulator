extends "res://test/helpers/real_map_test.gd"
## The owner's notes on the round 2 drawing (docs/stage2a-markup.md), as the real map file answers them. One test or
## more for each note, named for it.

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

func before_all() -> void:
	_build_both(PROBES)

## False, with the test failed, when the map did not load or a street of notes 1 and 2 is missing.
func _has_new_streets() -> bool:
	if not _is_loaded():
		return false
	for id in NEW_STREETS:
		if _road(id).is_empty():
			return false
	return true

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

# --- Notes 3 and 4: the parks are green ground, one of woods and fields and one of woods ---

## The square metres inside a closed ring.
func _size_of(ring: PackedVector2Array) -> float:
	var twice := 0.0
	for i in range(1, ring.size()):
		twice += (ring[i - 1] - ring[0]).cross(ring[i] - ring[0])
	return absf(twice) / 2.0

## A park's open patches, without the rings of the woods inside them.
func _patches_of(id: StringName) -> Array:
	return _built.open_ground[id].filter(func(ring: PackedVector2Array) -> bool: return not Geometry2D.is_polygon_clockwise(ring))

## The square metres of a ring that lie within an outline.
func _shared(ring: PackedVector2Array, outline: PackedVector2Array) -> float:
	var size := 0.0
	for piece in Geometry2D.intersect_polygons(ring, outline):
		piece.append(piece[0])
		size += _size_of(piece) * (-1.0 if Geometry2D.is_polygon_clockwise(piece) else 1.0)
	return size

## How much of a park's ground is open, from 0 to 1, without the other grounds inside it.
func _open_share(id: StringName) -> float:
	var open := 0.0
	for ring: PackedVector2Array in _built.open_ground[id]:
		open += _size_of(ring) * (-1.0 if Geometry2D.is_polygon_clockwise(ring) else 1.0)
	var ground := _size_of(_built.grounds_game[id])
	for other: StringName in _built.grounds_game:
		if other != id:
			ground -= _shared(_built.grounds_game[id], _built.grounds_game[other])
	return open / ground

## A park is a ground with its whole outline from the reference, on land, and is no mark of a place any more. Its
## open patches lie inside it, none under 0.15 ha, and the ground there is flatter than in its woods. One of woods may
## have none.
func _assert_is_a_park(id: StringName, name: String, row: StringName, cover: StringName) -> void:
	var ground := _ground(id)
	if ground.is_empty():
		return
	assert_eq(ground["name"], name)
	assert_eq(ground["kind"], &"park")
	assert_eq(ground["ref"], row)
	assert_eq(ground["cover"], cover)
	assert_string_starts_with(ground["source"], str(row))
	var outline: PackedVector2Array = _built.grounds_game[id]
	var wet := 0
	for p in _along(outline):
		wet += int(MapRoadChecks.out_from_shore(_built, p) > MapRoadChecks.DRY_SLACK_M)
	assert_eq(wet, 0, "places on the outline of %s that are in a river" % name)
	for anchor: Dictionary in _built.data.anchors.values():
		assert_ne(anchor["name"], name, "a place that is marked as well")
	for patch: PackedVector2Array in _patches_of(id):
		assert_gte(_size_of(patch), 1500.0, "square metres of a patch of %s" % name)
		var outside := 0
		for p in _along(patch):
			outside += int(not MapGeo.point_in_polygon(p, outline) and MapGeo.distance_to_polyline(p, outline) > 0.01)
		assert_eq(outside, 0, "places on the edge of a patch of %s that are outside the park" % name)
	var steepness := {true: [], false: []}    # of the open ground, and of the woods
	var box := Rect2(outline[0], Vector2.ZERO)
	for p in outline:
		box = box.expand(p)
	for x in range(floori(box.position.x / 20.0), ceili(box.end.x / 20.0)):
		for y in range(floori(box.position.y / 20.0), ceili(box.end.y / 20.0)):
			var at := Vector2(x, y) * 20.0 + Vector2(10.0, 10.0)
			if MapGeo.point_in_polygon(at, outline):
				var is_open: bool = _built.open_ground[id].filter(func(ring: PackedVector2Array) -> bool: return MapGeo.point_in_polygon(at, ring)).size() % 2 == 1
				steepness[is_open].append(Vector2(_built.heights.height_at(at + Vector2(5, 0)) - _built.heights.height_at(at - Vector2(5, 0)),
					_built.heights.height_at(at + Vector2(0, 5)) - _built.heights.height_at(at - Vector2(0, 5))).length() / 10.0)
	var mean := func(of: Array) -> float: return of.reduce(func(sum: float, one: float) -> float: return sum + one, 0.0) / of.size()
	if cover == &"woods" and steepness[true].is_empty():
		return
	assert_gt(steepness[true].size(), 0, "%s: open places" % name)
	assert_gt(steepness[false].size(), steepness[true].size(), "%s: wooded places, and more of them than open ones" % name)
	assert_lt(mean.call(steepness[true]), mean.call(steepness[false]) * 0.75, "%s: how steep it is in the open, beside the woods" % name)

func test_note_3_schenley_park_is_green_with_woods_and_open_fields() -> void:
	if not _is_loaded() or _ground(&"schenley_park").is_empty():
		return
	_assert_is_a_park(&"schenley_park", "Schenley Park", &"lm:schenley-park", &"mixed")
	assert_string_contains(_ground(&"schenley_park")["source"], "the owner's round 2 note 3")
	assert_between(_open_share(&"schenley_park"), 0.30, 0.45, "how much of it is open")
	assert_gte(_patches_of(&"schenley_park").size(), 2, "open patches")

## The note's words name Schenley Park, but it was put down at Frick Park.
func test_note_4_frick_park_is_green_and_wooded() -> void:
	if not _is_loaded() or _ground(&"frick_park").is_empty():
		return
	_assert_is_a_park(&"frick_park", "Frick Park", &"lm:frick-park", &"woods")
	assert_string_contains(_ground(&"frick_park")["source"], "the owner's round 2 note 4")
	assert_lte(_open_share(&"frick_park"), 0.08, "how much of it is open")

func test_the_other_two_big_parks_have_their_cover_too() -> void:
	if not _is_loaded() or _ground(&"riverview_park").is_empty() or _ground(&"highland_park").is_empty():
		return
	_assert_is_a_park(&"riverview_park", "Riverview Park", &"lm:riverview-park", &"woods")
	assert_lte(_open_share(&"riverview_park"), 0.08, "how much of Riverview Park is open")
	assert_eq(_ground(&"highland_park")["cover"], &"mixed")
	assert_between(_open_share(&"highland_park"), 0.30, 0.45, "how much of Highland Park is open")
	assert_eq(_built.open_ground.keys().size(), _built.data.grounds.filter(func(ground: Dictionary) -> bool: return ground["kind"] == &"park").size(), "parks")

func test_no_open_patch_of_a_park_lies_on_another_ground() -> void:
	if not _is_loaded():
		return
	assert_gt(_built.open_ground.size(), 0, "parks")
	for id: StringName in _built.open_ground:
		for other: StringName in _built.grounds_game:
			if other == id:
				continue
			var on_it := 0.0
			for ring: PackedVector2Array in _built.open_ground[id]:
				on_it += _shared(ring, _built.grounds_game[other]) * (-1.0 if Geometry2D.is_polygon_clockwise(ring) else 1.0)
			assert_almost_eq(on_it, 0.0, 0.1, "square metres of %s that are open on %s" % [id, other])

# --- Notes 5 and 6: the ballpark and the football stadium ---

## Squares of the drawing, by the name the owner's notes use.
const SQUARES: Dictionary = {"P16": Rect2(-500.0, -500.0, 500.0, 500.0), "Q16": Rect2(0.0, -500.0, 500.0, 500.0)}
## A stadium's middle is in the square its note names, or no farther from it than this.
const SQUARE_REACH_M := 60.0

func _landmark(id: StringName) -> Dictionary:
	return _entry(_built.data.landmarks, id, "landmark")

func _footprint_of(landmark: Dictionary) -> PackedVector2Array:
	return MapGroundChecks.footprint(_built.landmarks_game[landmark["id"]], landmark["footprint_m"], landmark["bearing_deg"])

## Whether all of a footprint is on the right of someone who goes straight from one place to another, given as
## [latitude, longitude].
func _is_right_of(footprint: PackedVector2Array, from: Array, to: Array) -> bool:
	var ends := [from, to].map(func(at: Array) -> Vector2:
		return _built.warp.to_game(MapGeo.to_real(at[0], at[1], _built.data.origin_lat, _built.data.origin_lon)))
	return Array(footprint).all(func(corner: Vector2) -> bool: return (ends[1] - ends[0]).cross(corner - ends[0]) > 0.0)

## A stadium shows its made-up name, stands by its note's square, off the water, and clear of every road and trail.
func _assert_is_a_stadium(landmark: Dictionary, note: int, square: String, footprint_m: Vector2, height_m: float) -> void:
	var id: String = landmark["id"]
	assert_eq(landmark["kind"], &"stadium", id)
	assert_eq(landmark["parody"], landmark["id"])
	assert_eq(landmark["name"], _name_of(id).get("name"), "the name shown is the one in names.json")
	assert_string_starts_with(landmark["source"], "hand: the owner's round 2 note %d" % note)
	assert_string_contains(landmark["source"], "Its footprint and its height are placeholders")
	assert_eq(landmark["footprint_m"], footprint_m, id)
	assert_eq(landmark["height_m"], height_m, id)
	var at: Vector2 = _built.landmarks_game[landmark["id"]]
	assert_eq(MapPageData.square(SQUARES[square].get_center()), square, "the square is the one the drawing calls by that name")
	assert_true(SQUARES[square].grow(SQUARE_REACH_M).has_point(at), "%s is at %s, in square %s or by it" % [id, at, square])
	var footprint := _footprint_of(landmark)
	for p in _along(footprint):
		assert_eq(MapRoadChecks.out_from_shore(_built, p), 0.0, "%s at %s: metres out in a river" % [id, p])
	for road in _built.roads.roads:
		assert_gte(_gap(footprint, road.line), 6.0, "metres from %s to %s" % [id, road.id])
		assert_false(MapGeo.point_in_polygon(road.line[0], footprint), "%s starts in %s" % [road.id, id])

func test_note_5_the_ballpark_is_on_the_north_shore_between_federal_street_and_the_river() -> void:
	if not _is_loaded():
		return
	var ballpark := _landmark(&"ballpark")
	if ballpark.is_empty():
		return
	_assert_is_a_stadium(ballpark, 5, "Q16", Vector2(90.0, 85.0), 30.0)
	var footprint := _footprint_of(ballpark)
	assert_true(_is_right_of(footprint, [40.447665, -80.007654], [40.448275, -80.004259]), "south of West General Robinson Street")
	assert_true(_is_right_of(footprint, [40.450312, -80.004898], [40.44706, -80.003872]), "west of Federal Street")
	assert_true(_is_right_of(footprint, [40.44664, -80.007333], [40.447665, -80.007654]), "east of North Shore Drive's east end")
	var bridge: Vector2 = _built.anchors_game[&"sixth_street_bridge_north"]
	assert_lt(_built.landmarks_game[&"ballpark"].distance_to(bridge), 120.0, "metres from the north end of the Sixth Street Bridge")

func test_note_6_the_football_stadium_is_between_allegheny_avenue_reedsdale_street_and_north_shore_drive() -> void:
	if not _is_loaded():
		return
	var stadium := _landmark(&"football_stadium")
	if stadium.is_empty():
		return
	_assert_is_a_stadium(stadium, 6, "P16", Vector2(110.0, 85.0), 40.0)
	var footprint := _footprint_of(stadium)
	assert_true(_is_right_of(footprint, [40.4468, -80.017463], [40.447952, -80.018289]), "east of Allegheny Avenue's south end")
	assert_true(_is_right_of(footprint, [40.44822, -80.016746], [40.448249, -80.010443]), "south of Reedsdale Street")
	assert_true(_is_right_of(footprint, [40.445063, -80.015218], [40.445115, -80.016264]), "north of North Shore Drive")
	assert_lt(stadium["real"].distance_to(MapGeo.to_real(40.4467, -80.0158, _built.data.origin_lat, _built.data.origin_lon)), 50.0,
		"real metres from the place the note was read as")

func test_note_6_the_football_stadium_has_the_name_the_owner_gave_it() -> void:
	assert_eq(_name_of("football_stadium").get("name"), "Accursed Stadium")
	assert_eq(_name_of("football_stadium").get("status"), "owner")

# --- The trail's name ---

func test_the_trail_has_the_name_the_owner_gave_it() -> void:
	if not _is_loaded():
		return
	var passage := _name_of("passage")
	assert_eq(passage.get("name"), "GASP Trail")
	assert_eq(passage.get("full_name"), "Great Allegheny Scenic Passage")
	assert_eq(passage.get("status"), "owner")
	for id: StringName in [&"great_allegheny_passage", &"great_allegheny_passage_south"]:
		assert_eq(_road(id).get("parody"), &"passage")
		assert_eq(_road(id).get("name"), "GASP Trail")

func test_no_name_the_map_shows_is_the_trail_s_real_one() -> void:
	if not _is_loaded():
		return
	var data := _built.data
	var shown := 0
	for list: Array in [data.anchors.values(), data.areas, data.roads, data.rivers, data.links, data.grounds, data.landmarks, data.required_places]:
		for entry: Dictionary in list:
			shown += 1
			assert_false(entry["name"].contains("Great Allegheny Passage"), entry["name"])
	assert_gt(shown, 300, "names looked at")
	var bridges := data.links.map(func(link: Dictionary) -> String: return link["name"])
	for bridge: String in ["Hot Metal Bridge (trail)", "Riverton Bridge"]:
		assert_has(bridges, bridge)

## The owner wants it to go no farther than round 2 had it.
func test_the_trail_ends_where_it_did() -> void:
	if not _is_loaded():
		return
	var points: PackedVector2Array = _road(&"great_allegheny_passage_south")["points_real"]
	var end := MapGeo.to_real(40.297225, -79.80754, _built.data.origin_lat, _built.data.origin_lon)
	assert_lt(points[points.size() - 1].distance_to(end), 0.5, "metres from its last point to where round 2 ended it")
	for road in _built.data.roads:
		if road["kind"] == &"trail" and road["id"] != &"great_allegheny_passage_south":
			for p: Vector2 in [road["points_real"][0], road["points_real"][road["points_real"].size() - 1]]:
				assert_gt(p.distance_to(end), 100.0, "%s does not take it on" % road["id"])
