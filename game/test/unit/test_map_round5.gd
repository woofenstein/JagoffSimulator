extends "res://test/helpers/real_map_test.gd"
## The owner's notes on the round 4 drawing (docs/stage2a-markup.md), as the real map answers them, its side streets
## among it. What holds for every landmark, these among them, is in test_map_round4.gd.

## The statues that stand in pairs, one on each side of a road: the pair's name, how tall they are, and the roads that a
## car takes between them, in order.
const PAIRS: Dictionary = {
	[&"welcome_statue_west", &"welcome_statue_east"]: ["The welcome statues", 17.0, [&"north_highland_ave"]],
	[&"horse_tamer_west", &"horse_tamer_east"]: ["The horse tamers", 8.0, [&"stanton_ave", &"lake_dr"]]}
## The line from one statue of a pair to the other crosses the road at 90 degrees, give or take this.
const LEVEL_DEG := 15.0
## A statue of a pair is no farther than this from the edge of the road.
const FROM_EDGE_M := 12.0
## How far along a road its way is taken over, to either side of a place.
const HEADING_M := 5.0
## What stood in for the five landmarks that the owner gave the corners of.
const STOOD_IN: Array[StringName] = [&"deutschtown_corner_church", &"brookline_fire_hall", &"mt_oliver_borough_fire_hall", &"hazelwood_corner_church",
	&"friendship_school"]
## Beside a road means no farther from its middle than this.
const BESIDE_ROAD_M := 12.0
## The corners of the triangle that the cannon stands on: Brookline Boulevard with Queensboro Avenue and with Chelton
## Avenue, and those two with each other.
const TRIANGLE: Array[Array] = [[40.391809, -80.016710], [40.392116, -80.017738], [40.391560, -80.017052]]
## The corners of the strip between the two sides of Friendship Avenue: two on South Millvale Avenue, two on South
## Mathilda Street.
const STRIP: Array[Array] = [[40.462687, -79.945581], [40.462354, -79.945629], [40.462456, -79.946846], [40.462787, -79.946827]]

func before_all() -> void:
	_build_both({}, true)

func _real(place: Array) -> Vector2:
	return MapGeo.to_real(place[0], place[1], _built.data.origin_lat, _built.data.origin_lon)

func _landmark(id: StringName) -> Dictionary:
	return _entry(_built.data.landmarks, id, "landmark")

func _is_a_landmark(id: StringName) -> bool:
	return _built.data.landmarks.any(func(landmark: Dictionary) -> bool: return landmark["id"] == id)

## The line of roads that lead on into each other, from the first's far end.
func _way_over(roads: Array) -> PackedVector2Array:
	var out := _built.roads.line(roads[0]).duplicate()
	for id: StringName in roads.slice(1):
		var next := _built.roads.line(id).duplicate()
		if minf(out[0].distance_to(next[0]), out[0].distance_to(next[next.size() - 1])) < 0.1:
			out.reverse()
		if out[out.size() - 1].distance_to(next[next.size() - 1]) < 0.1:
			next.reverse()
		assert_lt(out[out.size() - 1].distance_to(next[0]), 0.1, "metres from the end of %s to the start of %s" % [roads[0], id])
		out += next.slice(1)
	return out

func test_note_1_the_cabin_by_the_lake_is_gone() -> void:
	if not _is_loaded():
		return
	for landmark in _built.data.landmarks:
		assert_false(String(landmark["name"]).to_lower().contains("cabin"), "%s is on the map" % landmark["id"])

func test_notes_2_and_3_the_statues_stand_in_pairs_one_on_each_side_of_the_road_and_level() -> void:
	if not _is_loaded():
		return
	for pair: Array in PAIRS:
		if not pair.all(_is_a_landmark):
			fail_test("the pair %s is not on the map" % [pair])
			continue
		var wanted: Array = PAIRS[pair]
		var way := _way_over(wanted[2])
		var at: Array = pair.map(func(id: StringName) -> Vector2: return _built.landmarks_game[id])
		assert_lt(at[0].x, at[1].x, "%s is west of %s" % pair)
		for id: StringName in pair:
			var statue := _landmark(id)
			assert_eq([statue["kind"], statue["name"], statue["footprint_m"], statue["height_m"]], [&"statue", wanted[0], Vector2(3.0, 3.0), wanted[1]], str(id))
			assert_true(statue["named_first"], "%s is named first: the name of the pair must show at zoom 1.0" % id)
			var road := _road(wanted[2][0])
			var from_edge: float = _gap(MapStreets.footprint_of(_built, statue), way) - road["lanes_each_way"] * MapStreets.LANE_M
			assert_between(from_edge, 0.0, FROM_EDGE_M, "metres from the edge of the road to %s" % id)
		var crossings := []
		for i in range(1, way.size()):
			var crossing: Variant = MapGeo.segment_crossing(at[0], at[1], way[i - 1], way[i])
			if crossing != null:
				crossings.append(crossing)
		assert_gt(crossings.size(), 0, "the road runs between %s and %s" % pair)
		if crossings.is_empty():
			continue
		var metres := MapStreets.metres_on(way, crossings[0])
		var ahead := MapStreets.place_on(way, metres + HEADING_M) - MapStreets.place_on(way, metres - HEADING_M)
		var turned := rad_to_deg(absf(ahead.angle_to(at[1] - at[0])))
		assert_between(turned, 90.0 - LEVEL_DEG, 90.0 + LEVEL_DEG, "degrees from the road to the line from %s to %s" % pair)

func test_the_five_that_the_owner_gave_the_corners_of_have_no_stand_in() -> void:
	if not _is_loaded():
		return
	for id in STOOD_IN:
		assert_false(_is_a_landmark(id), "%s is on the map" % id)
	for landmark in _built.data.landmarks:
		for word: String in ["priory", "cannon", "clock tower", "mill", "Friendship Park"]:
			assert_false(landmark["source"].contains("stands in for") and landmark["source"].contains(word), "%s stands in for the %s" % [landmark["id"], word])

func test_the_old_priory_stands_at_its_corner() -> void:
	if not _is_loaded() or not _is_a_landmark(&"old_priory"):
		fail_test("there is no priory")
		return
	assert_lt(_landmark(&"old_priory")["real"].distance_to(_real([40.452264, -79.997730])), 1.0, "real metres from the crossing of its two streets: nothing of the map is in its way")

func test_the_cannon_stands_beside_the_boulevard_on_the_side_of_its_triangle() -> void:
	if not _is_loaded() or not _is_a_landmark(&"boulevard_cannon"):
		fail_test("there is no cannon")
		return
	var boulevard := _built.roads.line(&"brookline_blvd")
	var cannon := _landmark(&"boulevard_cannon")
	for corner in TRIANGLE.slice(0, 2):
		assert_lt(MapGeo.distance_to_polyline(_real(corner), _built.ref.line_real(&"road:brookline-blvd")), 5.0, "real metres from the corner %s to the boulevard" % [corner])
	for corner in TRIANGLE:
		assert_string_contains(cannon["source"], "[%.6f, %.6f]" % corner)
	assert_lte(_gap(MapStreets.footprint_of(_built, cannon), boulevard), BESIDE_ROAD_M)
	# The third corner is the one off the boulevard: the cannon is on its side.
	var side_of := func(p: Vector2) -> bool:
		var metres := MapStreets.metres_on(boulevard, p)
		return (MapStreets.place_on(boulevard, metres + 1.0) - MapStreets.place_on(boulevard, metres - 1.0)).cross(p - MapStreets.place_on(boulevard, metres)) > 0.0
	assert_eq(side_of.call(_built.landmarks_game[&"boulevard_cannon"]), side_of.call(_built.warp.to_game(_real(TRIANGLE[2]))), "it is on the side of the triangle")

func test_the_clock_tower_stands_beside_brownsville_road() -> void:
	if not _is_loaded() or not _is_a_landmark(&"mt_oliver_clock_tower"):
		fail_test("there is no clock tower")
		return
	assert_lte(_gap(MapStreets.footprint_of(_built, _landmark(&"mt_oliver_clock_tower")), _built.roads.line(&"brownsville_rd")), BESIDE_ROAD_M)

func test_the_long_mill_lies_between_second_avenue_and_the_river_as_it_does_and_is_the_longest_thing_in_hazelwood() -> void:
	if not _is_loaded() or not _is_a_landmark(&"long_mill"):
		fail_test("there is no mill")
		return
	var mill := _landmark(&"long_mill")
	var size: Vector2 = mill["footprint_m"]
	assert_between(size.x, 90.0, 120.0, "metres that it is long")
	for landmark in _built.data.landmarks:
		var at: Vector2 = _built.landmarks_game[landmark["id"]]
		if landmark["id"] != &"long_mill" and _built.areas_game[&"hazelwood"].any(func(ring: PackedVector2Array) -> bool: return MapGeo.point_in_polygon(at, ring)):
			assert_lt(maxf(landmark["footprint_m"].x, landmark["footprint_m"].y), size.x, str(landmark["id"]))
	# Its long side runs 17 degrees west of north on the real ground, and as the warp turns that on the map.
	var along := Vector2.UP.rotated(deg_to_rad(-17.0)) * 100.0
	var on_map := MapGeo.bearing_deg(_built.warp.to_game(mill["real"] + along) - _built.warp.to_game(mill["real"] - along))
	assert_almost_eq(mill["bearing_deg"], on_map, 1.0)
	var middle: Vector2 = _built.landmarks_game[&"long_mill"]
	var avenue := _built.roads.line(&"second_ave")
	assert_gt(MapStreets.place_on(avenue, MapStreets.metres_on(avenue, middle)).x, middle.x, "Second Avenue is east of it")
	var to_river := PackedVector2Array([middle, middle + Vector2(-250.0, 0.0)])
	assert_true(_built.banks_game.any(func(bank: PackedVector2Array) -> bool: return not Geometry2D.intersect_polyline_with_polygon(to_river, bank).is_empty()), "the river is west of it")

func test_friendship_park_is_the_strip_between_the_two_sides_of_friendship_avenue() -> void:
	if not _is_loaded():
		return
	var park := _ground(&"friendship_park")
	if park.is_empty():
		return
	assert_eq([park["kind"], park["name"], park["cover"]], [&"park", "Friendship Park", &"open"])
	var ring: PackedVector2Array = _built.grounds_game[&"friendship_park"]
	var corners := Array(park["outline_real"]).map(_built.warp.to_game)
	assert_between(corners[0].distance_to(corners[3]), 24.0, 30.0, "metres that it is long")
	assert_between(corners[0].distance_to(corners[1]), 8.0, 13.0, "metres that it is wide")
	var strip := PackedVector2Array(STRIP.map(_real))
	strip.append(strip[0])
	for p in MapGeo.resample(park["outline_real"], 2.0):
		assert_true(MapGeo.point_in_polygon(p, strip) or MapGeo.distance_to_polyline(p, strip) < 1.0, "it is in the strip at %s" % p.round())
	for corner in STRIP:
		assert_string_contains(park["source"], "[%.6f, %.6f]" % corner)
	for pin: StringName in [&"pin:bloomfield-friendship-avenue", &"pin:bloomfield-south-millvale-avenue"]:
		var nearest := INF
		for street in _built.streets.streets:
			if street.id == pin or String(street.id).begins_with(pin + ":"):
				nearest = minf(nearest, _gap(ring, street.line))
		assert_between(nearest, MapStreets.LANE_M - 0.1, 6.0, "metres from it to %s" % pin)
