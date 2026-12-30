extends GutTest
## The reference table's loader, on the made-up city, on water built in the test, and on the real table.

const SMALL := "res://test/fixtures/map_small/reference"
const REAL := "res://data/map/reference"

func _small() -> MapReference:
	var ref := MapReference.load_from(SMALL)
	ref.project(40.0, -80.0)
	return ref

## A place on the small map, in thousandths of a degree east and north of the origin.
func _at(east: float, north: float) -> Vector2:
	return MapGeo.to_real(40.0 + north / 1000.0, -80.0 + east / 1000.0, 40.0, -80.0)

## A closed ring from corners in thousandths of a degree (east, north), as the table writes one.
func _ring(corners: Array[Vector2i]) -> Array:
	var ring := []
	for c: Vector2i in corners + ([corners[0]] as Array[Vector2i]):
		ring.append([40.0 + c.y / 1000.0, -80.0 + c.x / 1000.0])
	return ring

func _water(polygons: Array, islands: Array = []) -> MapReference:
	var ref := MapReference.from_tables({"water": {"source": "test", "items": [
		{"id": "river:a", "name": "A", "polygons": polygons, "islands": islands}]}})
	ref.project(40.0, -80.0)
	return ref

func _square(west: int, south: int, size: int = 10) -> Array:
	return _ring([Vector2i(west, south), Vector2i(west + size, south),
		Vector2i(west + size, south + size), Vector2i(west, south + size)])

func _has_error(errors: PackedStringArray, parts: Array[String]) -> bool:
	for e in errors:
		if parts.all(func(p: String) -> bool: return e.contains(p)):
			return true
	return false

func test_the_small_reference_loads_with_no_errors() -> void:
	var ref := _small()
	assert_eq(ref.errors, PackedStringArray())
	for id: StringName in [&"nb:Downtown", &"mu:Southview", &"lm:highland-park", &"wd:Q1", &"road:main-st", &"river:north"]:
		assert_true(ref.has(id), id)
	assert_false(ref.has(&"nb:Nowhere"))

func test_positions_and_lines_are_in_real_metres() -> void:
	var ref := _small()
	assert_almost_eq(ref.real(&"nb:Downtown"), _at(10, 2), Vector2(0.01, 0.01))
	assert_almost_eq(ref.real(&"wd:Q1"), Vector2(1703.61, 1111.95), Vector2(0.01, 0.01))
	var road := ref.line_real(&"road:southview-rd")
	assert_eq(road.size(), 3)
	assert_almost_eq(road[0], _at(11, -36), Vector2(0.01, 0.01))
	var outline := ref.line_real(&"nb:Downtown")
	assert_eq(outline.size(), 4)
	assert_eq(outline[0], outline[3])

func test_touches_lists_the_neighbours() -> void:
	var ref := _small()
	assert_eq(ref.touches(&"nb:Lower Hill"), [&"nb:Downtown", &"nb:Upper Hill"] as Array[StringName])
	assert_eq(ref.touches(&"wd:Q1"), [] as Array[StringName])

func test_height_is_exact_at_a_node_and_bilinear_between() -> void:
	var ref := _small()
	assert_almost_eq(ref.height_real(39.975, -79.98), 320.0, 0.001)
	# Between nodes 220 and 230 m along the row, and between that row and one of 320 m.
	assert_almost_eq(ref.height_real(39.97, -79.9775), 225.0, 0.001)
	assert_almost_eq(ref.height_real(39.9725, -79.9775), 272.5, 0.001)
	assert_almost_eq(ref.height_at(_at(22.5, -27.5)), 272.5, 0.05)

func test_height_past_the_edge_of_the_grid_is_the_edge() -> void:
	assert_almost_eq(_small().height_real(41.0, -79.0), 260.0, 0.001)

func test_the_small_water_is_one_loop_with_no_seam_in_it() -> void:
	var ref := _small()
	var banks := ref.banks_real()
	assert_eq(banks.size(), 1)
	assert_eq(banks[0].size(), 20, "19 bank vertices and the first again")
	assert_eq(banks[0][0], banks[0][19])
	assert_eq(ref.water_rings_real(&"river:north").size(), 3)
	assert_true(ref.is_water(_at(38.5, 33.0)), "on the seam between the two rings of the north river")
	assert_true(ref.is_water(_at(-20, 1)), "on the line between the two labels")
	assert_true(ref.is_water(_at(-2, 0)), "just off the Point")
	assert_false(ref.is_water(_at(2, 0)), "just inside the Point")

func test_an_island_is_land_and_the_channel_filed_inside_its_ring_is_water() -> void:
	var ref := _small()
	assert_eq(ref.islands_real().size(), 1)
	var shore := ref.islands_real()[0]
	assert_eq(shore.size(), 7)
	assert_eq(shore[0], shore[6])
	for corner: Vector2 in [Vector2(-40, 2.1), Vector2(-38, 2.6), Vector2(-32, 2.6), Vector2(-30, 2.1),
			Vector2(-32, 1.6), Vector2(-38, 1.6)]:
		assert_lt(MapGeo.distance_to_polyline(_at(corner.x, corner.y), shore), 0.01, "trimmed to its shore at %s" % corner)
	assert_false(ref.is_water(_at(-35, 2.1)))
	assert_true(ref.is_water(_at(-35, 2.8)), "the back channel")
	assert_true(ref.is_water(_at(-35, 0)), "the main channel")

func test_rings_that_touch_at_one_corner_stay_one_loop_through_it() -> void:
	var a := _square(0, 0)
	var b := _square(10, 10)
	for reversed_too: bool in [false, true]:
		if reversed_too:
			b.reverse()
		var ref := _water([a, b])
		assert_eq(ref.errors, PackedStringArray())
		var banks := ref.banks_real()
		assert_eq(banks.size(), 1)
		assert_eq(banks[0].size(), 9, "every edge of both squares, once")
		assert_eq(banks[0].count(_at(10, 10)), 2)
		assert_true(ref.is_water(_at(5, 5)))
		assert_true(ref.is_water(_at(15, 15)))
		assert_false(ref.is_water(_at(15, 5)))
		assert_false(ref.is_water(_at(5, 15)))

func test_rings_drawn_opposite_ways_round_still_lose_their_seam() -> void:
	var b := _square(10, 0)
	b.reverse()
	var banks := _water([_square(0, 0), b]).banks_real()
	assert_eq(banks.size(), 1)
	assert_eq(banks[0].size(), 7)

func test_islands_come_out_the_same_whichever_way_round_they_are_filed() -> void:
	# A 10 by 10 island in a 30 by 30 lake, its east half filed again as water.
	for i in 8:
		var lake := _square(0, 0, 30)
		var channel := _ring([Vector2i(20, 10), Vector2i(20, 20), Vector2i(15, 20), Vector2i(15, 10)])
		# The island's own corners at the channel's ends, so that the edges they share are the same.
		var island := _ring([Vector2i(10, 10), Vector2i(15, 10), Vector2i(20, 10), Vector2i(20, 20), Vector2i(15, 20), Vector2i(10, 20)])
		if i & 1:
			lake.reverse()
		if i & 2:
			island.reverse()
		if i & 4:
			channel.reverse()
		var ref := _water([lake, channel], [island])
		assert_eq(ref.errors, PackedStringArray())
		assert_eq(ref.banks_real().size(), 1)
		assert_eq(ref.islands_real().size(), 1)
		assert_true(ref.is_water(_at(17, 15)), "the channel")
		assert_false(ref.is_water(_at(12, 15)), "the island")
		assert_true(ref.is_water(_at(5, 15)), "the lake")

func test_an_island_that_touches_the_bank_at_one_point_stays_an_island() -> void:
	var lake := _ring([Vector2i(0, 0), Vector2i(10, 0), Vector2i(30, 0), Vector2i(30, 30), Vector2i(0, 30)])
	var island := _ring([Vector2i(10, 0), Vector2i(15, 10), Vector2i(5, 10)])
	var ref := _water([lake], [island])
	assert_eq(ref.errors, PackedStringArray())
	assert_eq(ref.banks_real().size(), 1)
	assert_eq(ref.banks_real()[0].size(), 6)
	assert_eq(ref.islands_real().size(), 1)
	assert_false(ref.is_water(_at(10, 7)))
	assert_true(ref.is_water(_at(2, 5)))

func test_an_island_out_of_the_water_is_reported() -> void:
	var errors := _water([_square(0, 0)], [_square(20, 0)]).errors
	assert_eq(errors.size(), 1, str(errors))
	assert_true(_has_error(errors, ["water.json", "island", "no water"]), str(errors))

func test_water_inside_an_island_that_shares_no_edge_with_it_is_reported() -> void:
	# "In a bank and in no island" would read this pond as land, so it must not pass in silence.
	var errors := _water([_square(0, 0, 40), _square(15, 15)], [_square(10, 10, 20)]).errors
	assert_eq(errors.size(), 1, str(errors))
	assert_true(_has_error(errors, ["water.json", "bank", "inside"]), str(errors))

func test_land_ringed_by_water_is_an_island() -> void:
	# Two C shapes closed on each other round a 10 by 10 block of land.
	var west := _ring([Vector2i(0, 0), Vector2i(15, 0), Vector2i(15, 10), Vector2i(10, 10),
		Vector2i(10, 20), Vector2i(15, 20), Vector2i(15, 30), Vector2i(0, 30)])
	var east := _ring([Vector2i(15, 0), Vector2i(30, 0), Vector2i(30, 30), Vector2i(15, 30),
		Vector2i(15, 20), Vector2i(20, 20), Vector2i(20, 10), Vector2i(15, 10)])
	var ref := _water([west, east])
	assert_eq(ref.errors, PackedStringArray())
	assert_eq(ref.banks_real().size(), 1)
	assert_eq(ref.islands_real().size(), 1)
	assert_false(ref.is_water(_at(15.5, 15)))
	assert_true(ref.is_water(_at(5, 15)))
	assert_true(ref.is_water(_at(25, 15)))

func test_a_ring_that_is_not_closed_is_reported() -> void:
	var open := _square(0, 0)
	open.pop_back()
	var ref := _water([open, _square(20, 0)])
	assert_eq(ref.errors.size(), 1)
	assert_true(_has_error(ref.errors, ["water.json", "river:a", "not closed"]), str(ref.errors))
	assert_eq(ref.banks_real().size(), 1, "the good ring is still there")

func test_water_filed_twice_is_reported() -> void:
	assert_true(_has_error(_water([_square(0, 0), _square(0, 0)]).errors, ["water.json", "bank"]))

func test_a_missing_directory_reports_every_file() -> void:
	var ref := MapReference.load_from("res://test/fixtures/no_such_place")
	for file: String in ["neighborhoods", "municipalities", "water", "roads", "points", "landmarks", "heights"]:
		assert_true(_has_error(ref.errors, [file + ".json"]), file)

func test_a_bad_entry_is_reported_and_the_rest_still_loads() -> void:
	var ref := MapReference.from_tables({"points": {"items": [
		{"id": "wd:A", "at": [40.0]}, {"at": [40.0, -80.0]}, {"id": "wd:B", "at": [40.0, -80.0]},
		{"id": "wd:B", "at": [40.0, -80.0]}]}})
	assert_eq(ref.errors.size(), 3, str(ref.errors))
	assert_true(_has_error(ref.errors, ["points.json", "wd:A", "at"]))
	assert_true(_has_error(ref.errors, ["points.json", "entry 2", "id"]))
	assert_true(_has_error(ref.errors, ["points.json", "wd:B", "twice"]))
	assert_true(ref.has(&"wd:B"))

func test_a_place_of_a_landmark_has_its_position_and_no_name() -> void:
	var ref := MapReference.from_tables({"places": {"items": [{"id": "wd:Q7", "at": [40.0, -79.99]}, {"id": "wd:Q8", "at": 40.0}]}})
	assert_eq(ref.errors.size(), 1, str(ref.errors))
	assert_true(_has_error(ref.errors, ["places.json", "wd:Q8", "at"]))
	ref.project(40.0, -80.0)
	assert_true(ref.has(&"wd:Q7"))
	assert_almost_eq(ref.real(&"wd:Q7"), MapGeo.to_real(40.0, -79.99, 40.0, -80.0), Vector2(0.01, 0.01))

func test_what_a_park_is_laid_out_by_has_an_outline_touches_nothing_and_is_no_water() -> void:
	var square := [[40.0, -79.99], [40.0, -79.98], [40.01, -79.98], [40.01, -79.99], [40.0, -79.99]]
	var ref := MapReference.from_tables({"outlines": {"items": [
		{"id": "water:a-lake", "name": "A Lake", "centroid": [40.005, -79.985], "outline": square},
		{"id": "city:a-court", "name": "tennis court", "centroid": [40.005, -79.985]}]}})
	assert_eq(ref.errors.size(), 1, str(ref.errors))
	assert_true(_has_error(ref.errors, ["outlines.json", "city:a-court", "outline"]))
	ref.project(40.0, -80.0)
	assert_true(ref.has(&"water:a-lake"))
	assert_eq(ref.line_real(&"water:a-lake").size(), 5)
	assert_almost_eq(ref.real(&"water:a-lake"), MapGeo.to_real(40.005, -79.985, 40.0, -80.0), Vector2(0.01, 0.01))
	# A lake of this file is land to the map: its rivers are those of water.json alone.
	assert_eq(ref.banks_real().size(), 0)
	assert_false(ref.is_water(ref.real(&"water:a-lake")))
	assert_true(MapReference.OPTIONAL_FILES.has("outlines"), "a table may do without it")
	assert_gt(MapReference.load_from("res://data/map/reference").ids("city:").size(), 10)
	assert_eq(MapReference.load_from("res://data/map/reference").ids("water:"), [&"water:carnegie-lake"] as Array[StringName])

func test_a_table_may_do_without_the_places_of_landmarks() -> void:
	assert_eq(MapReference.load_from("res://test/fixtures/map_small/reference").errors, PackedStringArray())
	assert_gt(MapReference.load_from("res://data/map/reference").ids("wd:Q").size(), 60, "the crossings and the places")

func _neighborhood(id: String, more: Dictionary) -> Dictionary:
	return {"id": id, "centroid": [40.005, -79.995], "outline": _square(0, 0)}.merged(more)

func test_touches_must_list_ids_of_the_table() -> void:
	var good := _neighborhood("nb:A", {"touches": ["nb:B"]})
	for bad: Dictionary in [{}, {"touches": "nb:A"}, {"touches": ["nb:A", "nb:Nowhere"]}, {"touches": [7.0]}]:
		var ref := MapReference.from_tables({"neighborhoods": {"items": [good, _neighborhood("nb:B", bad)]}})
		assert_eq(ref.errors.size(), 1, str(ref.errors))
		assert_true(_has_error(ref.errors, ["neighborhoods.json", "nb:B", "touches"]), str(ref.errors))
	assert_eq(MapReference.from_tables({"neighborhoods": {"items": [good, _neighborhood("nb:B", {"touches": []})]}}).errors,
		PackedStringArray(), "a later entry may be named, and an empty list is allowed")

func test_the_further_pieces_of_an_outline_are_handed_out_in_real_metres() -> void:
	var ref := MapReference.from_tables({"neighborhoods": {"items": [
		_neighborhood("nb:A", {"touches": [], "more": [_square(20, 0), _square(40, 0, 5)]}), _neighborhood("nb:B", {"touches": []})]}})
	assert_eq(ref.errors, PackedStringArray())
	ref.project(40.0, -80.0)
	var more := ref.more_real(&"nb:A")
	assert_eq(more.size(), 2)
	assert_eq(more[0].size(), 5)
	assert_eq(more[0][0], more[0][4])
	assert_almost_eq(more[0][0], _at(20, 0), Vector2(0.01, 0.01))
	assert_almost_eq(more[1][2], _at(45, 5), Vector2(0.01, 0.01))
	assert_eq(ref.line_real(&"nb:A").size(), 5, "the outline is the largest piece alone")
	assert_eq(ref.more_real(&"nb:B"), [] as Array[PackedVector2Array])

func test_asking_for_the_further_pieces_of_a_place_with_no_outline_is_an_error() -> void:
	var ref := MapReference.from_tables({"neighborhoods": {"items": [_neighborhood("nb:A", {"touches": [], "more": [_square(20, 0)]})]}})
	assert_eq(ref.more_real(&"nb:A"), [] as Array[PackedVector2Array])
	assert_push_error("more_real: no outline for nb:A (unknown, or project() not called)")
	ref.project(40.0, -80.0)
	assert_eq(ref.more_real(&"nb:A").size(), 1)
	assert_eq(ref.more_real(&"nb:Nowhere"), [] as Array[PackedVector2Array])
	assert_push_error("more_real: no outline for nb:Nowhere")

func test_a_further_piece_that_is_no_closed_ring_is_reported() -> void:
	var open := _square(20, 0)
	open.pop_back()
	for bad: Variant in ["a ring", [open]]:
		var errors := MapReference.from_tables({"municipalities": {"items": [_neighborhood("mu:A", {"touches": [], "more": bad})]}}).errors
		assert_eq(errors.size(), 1, str(errors))
		assert_true(_has_error(errors, ["municipalities.json", "mu:A", "more"]), str(errors))

func test_a_lane_serves_like_a_road_s_line() -> void:
	var ref := MapReference.from_tables({"lanes": {"items": [{"id": "lane:a", "line": [[40.0, -80.0], [40.01, -80.0]]}]}})
	assert_eq(ref.errors, PackedStringArray())
	ref.project(40.0, -80.0)
	assert_true(ref.has(&"lane:a"))
	assert_eq(ref.ids("lane:"), [&"lane:a"] as Array[StringName])
	assert_almost_eq(ref.line_real(&"lane:a")[1], _at(0, 10), Vector2(0.01, 0.01))
	assert_true(_has_error(MapReference.from_tables({"lanes": {"items": [{"id": "lane:a", "line": [[40.0, -80.0]]}]}}).errors,
		["lanes.json", "lane:a", "line"]))

func test_a_table_without_lanes_is_no_fault() -> void:
	assert_false(FileAccess.file_exists(SMALL + "/lanes.json"))
	assert_eq(_small().errors, PackedStringArray())
	assert_eq(_small().ids("lane:"), [] as Array[StringName])
	assert_false(_has_error(MapReference.load_from("res://test/fixtures/no_such_place").errors, ["lanes.json"]))

## A table of two neighborhoods with these patterns and pins.
func _side_streets(patterns: Array, pins: Array) -> MapReference:
	return MapReference.from_tables({
		"neighborhoods": {"items": [_neighborhood("nb:A", {"touches": []}), _neighborhood("nb:B", {"touches": []})]},
		"patterns": {"items": patterns}, "pins": {"items": pins}})

func _pattern(more: Dictionary) -> Dictionary:
	return {"id": "pt:A", "of": "nb:A", "bearing_deg": 75, "share": 0.93, "km": 16.2}.merged(more, true)

func _pin(more: Dictionary) -> Dictionary:
	return {"id": "pin:a-main-street", "of": "nb:A", "name": "Main Street", "kind": "street",
		"line": [[40.0, -80.0], [40.01, -80.0]]}.merged(more, true)

func test_a_place_hands_out_which_way_its_streets_run() -> void:
	var ref := _side_streets([_pattern({})], [])
	assert_eq(ref.errors, PackedStringArray())
	assert_eq(ref.pattern(&"nb:A"), {"bearing_deg": 75.0, "share": 0.93, "km": 16.2})
	assert_eq(ref.pattern(&"nb:B"), {}, "a place without one")

func test_pins_come_in_the_order_of_the_table_with_their_lines_in_real_metres() -> void:
	var ref := _side_streets([], [_pin({}), _pin({"id": "pin:b-hill-street-steps", "of": "nb:B", "name": "Hill Street", "kind": "steps"})])
	assert_eq(ref.errors, PackedStringArray())
	ref.project(40.0, -80.0)
	var pins := ref.pins()
	assert_eq(pins.size(), 2)
	assert_eq(pins[0].keys(), ["id", "of", "name", "kind", "line"])
	assert_eq([pins[0]["id"], pins[0]["of"], pins[0]["name"], pins[0]["kind"]], [&"pin:a-main-street", &"nb:A", "Main Street", &"street"])
	assert_almost_eq(pins[0]["line"][1], _at(0, 10), Vector2(0.01, 0.01))
	assert_eq([pins[1]["id"], pins[1]["kind"]], [&"pin:b-hill-street-steps", &"steps"])
	assert_eq(ref.line_real(&"pin:a-main-street"), pins[0]["line"])

func test_a_bad_pattern_is_reported() -> void:
	for bad: Dictionary in [{"of": "nb:Nowhere"}, {"bearing_deg": 90}, {"bearing_deg": -5}, {"bearing_deg": "north"},
			{"share": 1.2}, {"share": 0}, {"km": 0}, {"km": null}]:
		var ref := _side_streets([_pattern(bad)], [])
		assert_eq(ref.errors.size(), 1, str(bad))
		assert_true(_has_error(ref.errors, ["patterns.json", "pt:A", bad.keys()[0]]), str(ref.errors))
		assert_eq(ref.pattern(&"nb:A"), {}, str(bad))
	var twice := _side_streets([_pattern({}), _pattern({"id": "pt:Again"})], [])
	assert_true(_has_error(twice.errors, ["patterns.json", "pt:Again", "nb:A"]), str(twice.errors))

func test_a_bad_pin_is_reported_and_left_out() -> void:
	for bad: Dictionary in [{"of": "nb:Nowhere"}, {"name": ""}, {"name": 7}, {"kind": "road"}, {"line": [[40.0, -80.0]]}]:
		var ref := _side_streets([], [_pin(bad), _pin({"id": "pin:good"})])
		assert_eq(ref.errors.size(), 1, str(bad))
		assert_true(_has_error(ref.errors, ["pins.json", "pin:a-main-street", bad.keys()[0]]), str(ref.errors))
		ref.project(40.0, -80.0)
		assert_eq(ref.pins().map(func(pin: Dictionary) -> StringName: return pin["id"]), [&"pin:good"])

func test_a_table_without_patterns_and_pins_is_no_fault() -> void:
	for file: String in ["patterns", "pins"]:
		assert_false(FileAccess.file_exists("%s/%s.json" % [SMALL, file]))
		assert_false(_has_error(MapReference.load_from("res://test/fixtures/no_such_place").errors, [file + ".json"]))
	assert_eq(_small().pattern(&"nb:Downtown"), {})
	assert_eq(_small().pins(), [] as Array[Dictionary])

func test_the_real_table_has_a_pattern_for_every_area_s_places_and_the_pins() -> void:
	var ref := MapReference.load_from(REAL)
	ref.project(40.441559, -80.013367)
	var areas: Array = JSON.parse_string(FileAccess.get_file_as_string("res://data/map/areas.json"))
	for area: Dictionary in areas:
		for member: String in area["members"]:
			assert_false(ref.pattern(StringName(member)).is_empty(), member)
	assert_between(ref.pattern(&"nb:Manchester")["bearing_deg"], 72.0, 80.0)
	assert_gt(ref.pattern(&"nb:Manchester")["share"], 0.9)
	var counts := {}
	for pin in ref.pins():
		counts[pin["kind"]] = counts.get(pin["kind"], 0) + 1
	assert_eq(counts, {&"street": 198, &"drive": 6, &"steps": 24}, "in round 4 South Bouquet Street became a road and left, and Canton Avenue came")
	assert_eq(ref.pins()[0]["name"], "Fort Duquesne Boulevard")
	assert_between(MapGeo.polyline_length(ref.line_real(&"pin:central-lawrenceville-44th-street")), 1230.0, 1260.0)

func test_the_real_table_has_the_cemetery_s_lanes_and_the_detached_pieces() -> void:
	var ref := MapReference.load_from(REAL)
	ref.project(40.441559, -80.013367)
	assert_eq(ref.ids("lane:").size(), 5)
	assert_between(MapGeo.polyline_length(ref.line_real(&"lane:cemetery-through")), 1650.0, 1750.0)
	var pieces := {}
	for id in ref.ids("nb:") + ref.ids("mu:"):
		if not ref.more_real(id).is_empty():
			pieces[id] = ref.more_real(id).size()
	assert_eq(pieces, {&"nb:Lincoln-Lemington-Belmar": 1, &"nb:Marshall-Shadeland": 1, &"nb:Troy Hill": 1, &"mu:O'Hara": 3})
	assert_false(ref.is_water(ref.real(&"lm:highland-park-reservoir")), "a reservoir is no river")

func test_a_height_grid_of_the_wrong_size_is_reported() -> void:
	var head := {"north": 40.01, "south": 40.0, "west": -80.01, "east": -80.0, "step_arcsec": 18, "cols": 3, "rows": 3}
	var bytes := PackedByteArray()
	bytes.resize(16)
	assert_true(_has_error(MapReference.from_tables({"heights": head}, bytes).errors, ["heights.bin", "18", "16"]))
	bytes.resize(18)
	assert_eq(MapReference.from_tables({"heights": head}, bytes).errors, PackedStringArray())
	head["cols"] = 1
	assert_true(_has_error(MapReference.from_tables({"heights": head}, bytes).errors, ["heights.json"]))

func test_the_real_reference_table_loads_and_reads_sensibly() -> void:
	var ref := MapReference.load_from(REAL)
	assert_eq(ref.errors, PackedStringArray())
	ref.project(40.441559, -80.013367)
	assert_true(ref.has(&"road:bigelow-blvd"))
	assert_true(ref.has(&"nb:Bloomfield"))
	assert_eq(ref.water_rings_real(&"river:allegheny").size(), 4)
	assert_eq(ref.islands_real().size(), 12)

	var banks := ref.banks_real()
	assert_eq(banks.size(), 1)
	var longest := 0
	var nearest := INF
	for loop in banks:
		assert_eq(loop[0], loop[loop.size() - 1])
		longest = maxi(longest, loop.size())
		nearest = minf(nearest, MapGeo.distance_to_polyline(Vector2.ZERO, loop))
	assert_gt(longest, 900)
	assert_lt(nearest, 0.01, "the tip of the Point is on a bank")

	assert_true(ref.is_water(Vector2(-150, 0)), "in mid-channel off the Point")
	assert_false(ref.is_water(Vector2(150, 0)), "in the park")
	assert_true(ref.is_water(MapGeo.to_real(40.494, -80.0705, 40.441559, -80.013367)),
		"the Ohio's back channel, which the table files inside its long island's ring")
	assert_false(ref.is_water(ref.real(&"nb:Bloomfield")))
	assert_between(ref.height_real(40.4443, -80.0093), 214.0, 220.0)    # the same bridge, by its coordinates
	assert_between(ref.height_at(ref.real(&"wd:Q5471105")), 214.0, 220.0)    # Fort Duquesne Bridge, 217.0
	assert_gt(ref.height_at(ref.real(&"wd:Q5471849")), 245.0)    # Fort Pitt Tunnel: the table gives 251.7

func test_a_real_road_whose_source_names_end_in_a_sentence_loads() -> void:
	var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(REAL + "/roads.json"))
	var with_a_note := &""
	for item: Dictionary in raw["items"]:
		if str(item["source_names"][-1]).begins_with("one line kept"):
			with_a_note = StringName(item["id"])
	assert_ne(with_a_note, &"")
	var ref := MapReference.load_from(REAL)
	ref.project(40.441559, -80.013367)
	assert_gt(MapGeo.polyline_length(ref.line_real(with_a_note)), 100.0)

func test_ids_lists_those_that_begin_with_a_prefix_in_the_order_of_the_table() -> void:
	var ref := MapReference.load_from(SMALL)
	assert_eq(ref.ids("nb:"), [&"nb:Downtown", &"nb:Lower Hill", &"nb:Upper Hill", &"nb:Highland Park"] as Array[StringName])
	assert_eq(ref.ids("mu:"), [&"mu:Southview"] as Array[StringName])
	assert_eq(ref.ids("no:"), [] as Array[StringName])
