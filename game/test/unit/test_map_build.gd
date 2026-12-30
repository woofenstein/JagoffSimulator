extends GutTest
## The one function that builds a map from its files.

const SMALL := "res://test/fixtures/map_small"
const COPY := "user://map_build_test"

var _map: BuiltMap

func before_all() -> void:
	_map = MapBuild.build(SMALL)

func after_all() -> void:
	_remove(COPY)

func _remove(dir: String) -> void:
	if not DirAccess.dir_exists_absolute(dir):
		return
	for sub in DirAccess.get_directories_at(dir):
		_remove(dir + "/" + sub)
	for file in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir + "/" + file)
	DirAccess.remove_absolute(dir)

func test_build_of_the_small_map_has_every_anchor_area_and_river() -> void:
	assert_eq(_map.data.errors, PackedStringArray())
	assert_eq(_map.anchors_game.size(), 9)
	for id: StringName in _map.data.anchors:
		assert_eq(_map.anchors_game[id], _map.warp.to_game(_map.data.real_of(id)), str(id))
	assert_eq(_map.areas_game.keys(), [&"downtown", &"the_hill", &"highland_park", &"southview"])
	var rings: Array[PackedVector2Array] = _map.areas_game[&"the_hill"]
	assert_eq(rings.size(), 2, "one ring for each member")
	assert_eq(rings[1], _map.warp.line_to_game(_map.ref.line_real(&"nb:Upper Hill")))
	var drawn: Array[PackedVector2Array] = _map.areas_game[&"southview"]
	assert_eq(drawn.size(), 1, "the outline drawn by hand")
	assert_eq(drawn[0][0], drawn[0][drawn[0].size() - 1], "a closed ring")
	assert_true(MapGeo.point_in_polygon(_map.anchors_game[&"southview_centre"], drawn[0]))
	assert_eq(_map.banks_game, _map.warp.banks_game())
	assert_eq(_map.banks_game.size(), 1)
	assert_eq(_map.islands_game.size(), 1)
	assert_gt(_map.roads.line(&"main_st").size(), 2)
	assert_lt(_map.roads.drive_time(&"downtown_centre", &"highland_park_entrance"), 300.0)

func test_build_of_the_small_map_has_every_ground_and_landmark() -> void:
	assert_eq(_map.grounds_game.keys(), [&"highland_park", &"hilltop_reservoir", &"zoo", &"hill_cemetery"])
	assert_eq(_map.grounds_game[&"highland_park"], _map.warp.line_to_game(_map.ref.line_real(&"lm:highland-park")), "from the reference")
	var drawn: PackedVector2Array = _map.grounds_game[&"hill_cemetery"]
	assert_eq(drawn, _map.warp.line_to_game(_map.data.grounds[3]["outline_real"]), "drawn by hand")
	assert_eq(drawn[0], drawn[drawn.size() - 1], "a closed ring")
	assert_eq(_map.landmarks_game, {&"bank_tower": _map.warp.to_game(MapGeo.to_real(40.003, -79.989, 40.0, -80.0)),
		&"zoo": _map.warp.to_game(MapGeo.to_real(40.0305, -79.9512, 40.0, -80.0))})

# --- The cover of a park ---

## Ground worked out in the test.
class Ground extends MapHeights:
	var rule: Callable

	func height_at(game: Vector2) -> float:
		return rule.call(game)

## Ten squares of 20 m by ten, as a drawing: "." is flat and "#" is steep, its east side 10 m above its west.
func _ground_of(drawing: PackedStringArray) -> Ground:
	var ground := Ground.new()
	ground.rule = func(at: Vector2) -> float:
		if not is_equal_approx(fposmod(at.y, 20.0), 10.0):
			return 0.0    # on the north and south sides of a square
		var row := drawing[clampi(floori(at.y / 20.0), 0, 9)]
		return 10.0 * row.left(clampi(floori(at.x / 20.0), 0, 10)).count("#")
	return ground

const SQUARE_PARK: PackedVector2Array = [Vector2.ZERO, Vector2(200.0, 0.0), Vector2(200.0, 200.0), Vector2(0.0, 200.0), Vector2.ZERO]

func _signed_area(ring: PackedVector2Array) -> float:
	var twice := 0.0
	for i in range(1, ring.size()):
		twice += ring[i - 1].cross(ring[i])
	return twice / 2.0

## The corners of a closed ring in their order, from the northernmost, and of those the westernmost.
func _corners(ring: PackedVector2Array) -> Array:
	assert_eq(ring[0], ring[ring.size() - 1], "a closed ring")
	var out := Array(ring.slice(1))
	var first: Vector2 = out[0]
	for p: Vector2 in out:
		if p.y < first.y or p.y == first.y and p.x < first.x:
			first = p
	while out[0] != first:
		out.append(out.pop_front())
	return out

func test_a_mixed_park_is_open_on_the_flattest_two_fifths_of_it_and_a_small_patch_is_woods() -> void:
	# 40 flat squares of 100: a block of 28 round 2 steep ones, a block of 8 that only touches its corner, 3 and 1.
	var heights := _ground_of(["......##..", "......###.", "..##..####", "......####", "......####",
		"######..##", "######..##", "######..##", "######..##", ".#########"])
	var rings := MapCover.make({"cover": &"mixed"}, SQUARE_PARK, heights)
	assert_eq(rings.size(), 3, "the two blocks, and the woods in the first")
	if rings.size() != 3:
		return
	var corners := rings.map(_corners)
	assert_has(corners, [Vector2(0, 0), Vector2(120, 0), Vector2(120, 100), Vector2(0, 100)])
	assert_has(corners, [Vector2(120, 100), Vector2(160, 100), Vector2(160, 180), Vector2(120, 180)])
	assert_has(corners, [Vector2(40, 40), Vector2(40, 60), Vector2(80, 60), Vector2(80, 40)], "the woods, the other way round")
	for ring in rings:
		assert_eq(Geometry2D.is_polygon_clockwise(ring), _corners(ring)[0] == Vector2(40, 40), str(ring))
	assert_almost_eq(rings.reduce(func(sum: float, ring: PackedVector2Array) -> float: return sum + _signed_area(ring), 0.0), 36.0 * 400.0, 0.01, "square metres open")

func test_a_bent_patch_has_a_corner_wherever_its_edge_turns_and_nowhere_else() -> void:
	var heights := _ground_of(["....######", "..########", "..########", "..########", "..........",
		"........##", "....######", "....######", "....######", "##########"])
	var rings := MapCover.make({"cover": &"mixed"}, SQUARE_PARK, heights)
	assert_eq(rings.size(), 1)
	assert_eq(_corners(rings[0]), [Vector2(0, 0), Vector2(80, 0), Vector2(80, 20), Vector2(40, 20), Vector2(40, 80), Vector2(200, 80), Vector2(200, 100),
		Vector2(160, 100), Vector2(160, 120), Vector2(80, 120), Vector2(80, 180), Vector2(0, 180)])

func test_a_wooded_park_is_open_on_the_flattest_8_in_100_and_an_open_one_all_over() -> void:
	var heights := _ground_of(["....######", "....######", "##########", "##########", "##########",
		"##########", "##########", "##########", "##########", "##########"])
	var woods := MapCover.make({"cover": &"woods"}, SQUARE_PARK, heights)
	assert_eq(woods.map(_corners), [[Vector2(0, 0), Vector2(80, 0), Vector2(80, 40), Vector2(0, 40)]])
	assert_eq(MapCover.make({"cover": &"open"}, SQUARE_PARK, heights), [SQUARE_PARK] as Array[PackedVector2Array])

func test_a_square_that_is_not_all_inside_the_park_is_woods() -> void:
	var heights := Ground.new()
	heights.rule = func(_at: Vector2) -> float: return 5.0
	var park := PackedVector2Array([Vector2(1, 0), Vector2(100, 0), Vector2(100, 100), Vector2(1, 100), Vector2(1, 0)])
	var rings := MapCover.make({"cover": &"mixed"}, park, heights)
	assert_eq(rings.size(), 1)
	for ring in rings:
		for p in ring:
			assert_gte(p.x, 20.0, "the first column of squares reaches out of the park")

## All the ground within some rings, in square metres, where a ring the other way round is a hole.
func _open_area(rings: Array[PackedVector2Array]) -> float:
	return rings.reduce(func(sum: float, ring: PackedVector2Array) -> float: return sum + _signed_area(ring), 0.0)

func _box_ring(from: Vector2, to: Vector2) -> PackedVector2Array:
	return PackedVector2Array([from, Vector2(to.x, from.y), to, Vector2(from.x, to.y), from])

func test_another_ground_in_a_park_is_not_open_and_the_share_is_of_the_rest() -> void:
	# The north-east quarter is flat, and so are 30 squares on the west: two fifths of the 75 outside that quarter.
	var heights := _ground_of(["...##.....", "...##.....", "...##.....", "...##.....", "...##.....",
		"...#######", "...#######", "...#######", "...#######", "...#######"])
	# The second fills no square on its edge, and touches the same ones.
	for taken: PackedVector2Array in [_box_ring(Vector2(100, 0), Vector2(200, 100)), _box_ring(Vector2(105, 5), Vector2(195, 95))]:
		var rings := MapCover.make({"cover": &"mixed"}, SQUARE_PARK, heights, [taken])
		assert_eq(rings.map(_corners), [[Vector2(0, 0), Vector2(60, 0), Vector2(60, 200), Vector2(0, 200)]], str(taken))

func test_another_ground_in_a_park_that_is_open_all_over_is_left_out_of_it() -> void:
	var inside := _box_ring(Vector2(100, 40), Vector2(140, 80))
	var rings := MapCover.make({"cover": &"open"}, SQUARE_PARK, null, [inside])
	assert_eq(rings.size(), 2, "the park, and the hole in it")
	assert_eq(rings.filter(func(ring: PackedVector2Array) -> bool: return Geometry2D.is_polygon_clockwise(ring)).size(), 1, "holes")
	for ring in rings:
		assert_eq(ring[0], ring[ring.size() - 1], "a closed ring")
	assert_almost_eq(_open_area(rings), 40000.0 - 1600.0, 0.1)
	# One over the park's edge, and one that overlaps the first by a quarter.
	assert_almost_eq(_open_area(MapCover.make({"cover": &"open"}, SQUARE_PARK, null, [_box_ring(Vector2(150, -20), Vector2(250, 60))])), 40000.0 - 3000.0, 0.1)
	for pair: Array in [[inside, _box_ring(Vector2(120, 60), Vector2(160, 100))], [_box_ring(Vector2(120, 60), Vector2(160, 100)), inside]]:
		assert_almost_eq(_open_area(MapCover.make({"cover": &"open"}, SQUARE_PARK, null,
			Array(pair, TYPE_PACKED_VECTOR2_ARRAY, "", null))), 40000.0 - 2800.0, 0.1)

func test_without_heights_only_an_open_park_has_open_ground() -> void:
	for case: Array in [[&"woods", 0], [&"mixed", 0], [&"open", 1]]:
		assert_eq(MapCover.make({"cover": case[0]}, SQUARE_PARK, null).size(), case[1], str(case[0]))

func test_the_map_holds_the_open_ground_of_its_parks_and_of_no_other_ground() -> void:
	assert_eq(_map.open_ground.keys(), [&"highland_park"])
	var park := absf(_signed_area(_map.grounds_game[&"highland_park"]))
	var taken: Array[PackedVector2Array] = [_map.grounds_game[&"hilltop_reservoir"], _map.grounds_game[&"zoo"]]
	assert_almost_eq(_open_area(_map.open_ground[&"highland_park"]), park - absf(_signed_area(taken[0])) - absf(_signed_area(taken[1])), 1.0,
		"open all over, as it gives no cover, but for the reservoir and the zoo")
	var mixed := _changed(func(files: Dictionary, _tables: Dictionary) -> void: files["grounds"][0]["cover"] = "mixed", true)
	assert_eq(mixed.open_ground.keys(), [&"highland_park"])
	assert_eq(mixed.open_ground[&"highland_park"], MapCover.make(mixed.data.grounds[0], mixed.grounds_game[&"highland_park"], mixed.heights, taken))
	assert_gt(mixed.open_ground[&"highland_park"].size(), 0)

## The small map from its files, changed by `change`, which gets the map file's tables and the reference table's.
func _changed(change: Callable, with_heights: bool = false) -> BuiltMap:
	var files := {}
	for file in MapData.FILES + MapData.OPTIONAL_FILES:
		files[file] = JSON.parse_string(FileAccess.get_file_as_string("%s/%s.json" % [SMALL, file]))
	var tables := {}
	for file: String in MapReference.FILES + (["heights"] as Array[String]):
		tables[file] = JSON.parse_string(FileAccess.get_file_as_string("%s/reference/%s.json" % [SMALL, file]))
	change.call(files, tables)
	var ref := MapReference.from_tables(tables, FileAccess.get_file_as_bytes(SMALL + "/reference/heights.bin"))
	var map := MapBuild.build_from(MapData.from_tables(files, ref), ref, with_heights)
	assert_eq(map.data.errors, PackedStringArray())
	return map

func test_a_basin_changes_neither_the_ground_nor_the_rivers() -> void:
	var without := _changed(func(files: Dictionary, _tables: Dictionary) -> void: files.erase("grounds"), true)
	assert_eq(without.grounds_game, {})
	assert_eq(_map.data.grounds[1]["kind"], &"basin")
	assert_eq(_map.extent, without.extent)
	assert_eq(_map.heights.grid(), without.heights.grid())
	assert_eq(_map.banks_game, without.banks_game)
	assert_eq(_map.islands_game, without.islands_game)
	assert_eq(_map.anchors_game, without.anchors_game)
	var middle := Vector2.ZERO
	var basin: PackedVector2Array = _map.grounds_game[&"hilltop_reservoir"].slice(1)
	for p in basin:
		middle += p / basin.size()
	for at: Vector2 in Array(basin) + [middle]:
		assert_false(_map.heights.is_by_water(at), str(at))
		assert_gt(_map.heights.height_at(at), 10.0, "metres above the river")
		assert_eq(_map.heights.height_at(at), without.heights.height_at(at))

func test_the_further_pieces_of_a_member_follow_the_outlines_of_all_members() -> void:
	var piece := [[40.036, -79.93], [40.036, -79.926], [40.04, -79.926], [40.04, -79.93], [40.036, -79.93]]
	var map := _changed(func(_files: Dictionary, tables: Dictionary) -> void:
		for row: Dictionary in tables["neighborhoods"]["items"]:
			if row["id"] == "nb:Lower Hill":
				row["more"] = [piece])
	for area in map.data.areas:
		var before: Array[PackedVector2Array] = _map.areas_game[area["id"]]
		var now: Array[PackedVector2Array] = map.areas_game[area["id"]]
		assert_eq(now.slice(0, before.size()), before, "%s keeps its outlines, in their places" % area["id"])
		assert_eq(now.size(), before.size() + int(area["id"] == &"the_hill"), str(area["id"]))
		assert_eq(map.main_rings(area), before, str(area["id"]))
	var further: PackedVector2Array = map.areas_game[&"the_hill"][2]
	assert_eq(further, map.warp.line_to_game(map.ref.more_real(&"nb:Lower Hill")[0]))
	assert_gt(map.extent.end.x, _map.extent.end.x, "and the map reaches round it")

## Whether a closed ring goes round the way another does, and nowhere across itself.
func _assert_keeps_its_shape(real: PackedVector2Array, game: PackedVector2Array, what: String) -> void:
	assert_eq(game[0], game[game.size() - 1], what)
	assert_eq(Geometry2D.is_polygon_clockwise(game), Geometry2D.is_polygon_clockwise(real), "%s is not turned inside out" % what)
	var crossings := 0
	for i in range(1, game.size()):
		for j in range(i + 1, game.size()):
			crossings += int(MapGeo.segment_crossing(game[i - 1], game[i], game[j - 1], game[j]) != null)
	assert_eq(crossings, 0, "%s does not cross itself" % what)

## Every ground of the map file, from the reference or drawn by hand, and one more on a bank.
func test_the_grounds_of_the_real_map_keep_their_shape() -> void:
	var ref := MapReference.load_from("res://data/map/reference")
	var data := MapData.load_from("res://data/map", ref)
	assert_eq(data.errors, PackedStringArray())
	assert_gt(data.grounds.size(), 0, "grounds of the map file")
	var bank_park := _park_where_the_river_is_pushed_widest(data, ref)
	if bank_park.is_empty():
		return
	data.grounds.append({"id": &"bank_park", "name": "Bank Park", "kind": &"park", "ref": &"", "outline_real": bank_park, "cover": &"open"})
	var map := MapBuild.build_from(data, ref, false)
	assert_eq(map.grounds_game.size(), data.grounds.size())
	for ground in data.grounds:
		_assert_keeps_its_shape(ref.line_real(ground["ref"]) if ground["ref"] != &"" else ground["outline_real"],
			map.grounds_game[ground["id"]], ground["name"])
	var found := MapFindings.new(map)
	MapGroundChecks.landmarks_dry(found)
	assert_eq(found.list, [] as Array[Dictionary])

## A park on the bank where the warp makes the river wider by most, as a closed ring in real metres. With the map's
## settings changed the river may be pushed 100 m apart nowhere: the test then fails and says so, and the ring is empty.
func _park_where_the_river_is_pushed_widest(data: MapData, ref: MapReference) -> PackedVector2Array:
	var widest := {"width_game": 0.0, "width_step1": 0.0}
	for width in MapWarp.make(data, ref).channel_widths():
		if width["width_game"] - width["width_step1"] > widest["width_game"] - widest["width_step1"]:
			widest = width
	if widest["width_game"] - widest["width_step1"] <= 100.0:
		fail_test("with the map's settings of today the warp pushes the river apart by %.0f m at most, and this test wants a bank where it is over 100 m: no ground is at fault" % [
			widest["width_game"] - widest["width_step1"]])
		return PackedVector2Array()
	return _park_on_the_bank(ref.banks_real()[0], widest["at_real"])

## A park 150 m deep on the 300 m or so of a bank either side of its point nearest `off_shore`, as a closed ring. The
## bank's last point is its first, so the park may run through the end of the list.
func _park_on_the_bank(bank: PackedVector2Array, off_shore: Vector2) -> PackedVector2Array:
	var count := bank.size() - 1    # its different points
	var nearest := 0
	for i in count:
		if bank[i].distance_to(off_shore) < bank[nearest].distance_to(off_shore):
			nearest = i
	var inland: Vector2 = (bank[nearest] - off_shore).normalized() * 150.0
	var back := 0
	var on := 0
	while back < count / 2 and bank[posmod(nearest - back, count)].distance_to(bank[nearest]) < 300.0:
		back += 1
	while on < count / 2 and bank[posmod(nearest + on, count)].distance_to(bank[nearest]) < 300.0:
		on += 1
	var ring := PackedVector2Array()
	for k in range(-back, on + 1):
		ring.append(bank[posmod(nearest + k, count)])
	for k in range(on, -back - 1, -1):
		ring.append(bank[posmod(nearest + k, count)] + inland)
	ring.append(ring[0])
	return ring

## A bank is a closed ring, and the place may be by the start of its list, as it can be after a refit.
func test_a_park_on_the_bank_runs_past_the_end_of_the_bank_s_list() -> void:
	var bank := PackedVector2Array()    # a square of 1000 m, a point every 100 m, from its north-west corner eastward
	for side: Array in [[Vector2.ZERO, Vector2.RIGHT], [Vector2(1000.0, 0.0), Vector2.DOWN], [Vector2(1000.0, 1000.0), Vector2.LEFT], [Vector2(0.0, 1000.0), Vector2.UP]]:
		for k in 10:
			bank.append(side[0] + side[1] * 100.0 * k)
	bank.append(bank[0])
	var ring := _park_on_the_bank(bank, Vector2(-100.0, 0.0))
	var along_the_bank: Array = [Vector2(0.0, 300.0), Vector2(0.0, 200.0), Vector2(0.0, 100.0), Vector2.ZERO, Vector2(100.0, 0.0), Vector2(200.0, 0.0), Vector2(300.0, 0.0)]
	assert_eq(Array(ring.slice(0, 7)), along_the_bank, "300 m of the bank either way, through the end of its list")
	var inland: Array = along_the_bank.map(func(p: Vector2) -> Vector2: return p + Vector2(150.0, 0.0))
	inland.reverse()
	assert_eq(Array(ring.slice(7, 14)), inland, "and back 150 m inland of it")
	assert_eq(ring.size(), 15)
	assert_eq(ring[14], ring[0], "it is closed")

func test_the_extent_covers_the_anchors_areas_and_roads_with_200_m_to_spare() -> void:
	var points := PackedVector2Array(_map.anchors_game.values())
	for rings: Array[PackedVector2Array] in _map.areas_game.values():
		for ring in rings:
			points.append_array(ring)
	for road in _map.data.roads:
		points.append_array(_map.roads.line(road["id"]))
	var box := Rect2(points[0], Vector2.ZERO)
	for p in points:
		box = box.expand(p)
	assert_almost_eq(_map.extent.position, box.position - Vector2(200.0, 200.0), Vector2(0.01, 0.01))
	assert_almost_eq(_map.extent.end, box.end + Vector2(200.0, 200.0), Vector2(0.01, 0.01))

func test_the_heights_cover_the_extent() -> void:
	assert_not_null(_map.heights)
	var corner := _map.heights.corner()
	var last := corner + Vector2(_map.heights.cols - 1, _map.heights.rows - 1) * 20.0
	for axis in 2:
		assert_between(_map.extent.position[axis] - corner[axis], 0.0, 20.0, "metres from the first node to the map's edge")
		assert_between(last[axis] - _map.extent.end[axis], 0.0, 20.0, "metres from the map's edge to the last node")
	assert_almost_eq(_map.heights.height_at(_map.anchors_game[&"southview_tunnel"]), 60.0, 3.0)

func test_build_without_heights_has_all_the_rest() -> void:
	var bare := MapBuild.build(SMALL, false)
	assert_null(bare.heights)
	assert_eq(bare.data.errors, PackedStringArray())
	assert_eq(bare.extent, _map.extent)
	assert_eq(bare.anchors_game, _map.anchors_game)
	assert_eq(bare.roads.drive_time(&"downtown_centre", &"southview_centre"), _map.roads.drive_time(&"downtown_centre", &"southview_centre"))
	assert_gt(bare.build_seconds, 0.0)
	assert_gt(_map.build_seconds, 0.0)

func test_build_from_a_loaded_map_takes_a_change_made_after_it_was_read() -> void:
	var ref := MapReference.load_from(SMALL + "/reference")
	var data := MapData.load_from(SMALL, ref)
	var same := MapBuild.build_from(data, ref)
	assert_eq(same.anchors_game, _map.anchors_game)
	assert_eq(same.heights.grid(), _map.heights.grid())
	assert_eq(same.roads.line(&"main_st"), _map.roads.line(&"main_st"))
	assert_gt(same.build_seconds, 0.0)
	data.condense["city_factor"] = 0.5
	var larger := MapBuild.build_from(data, ref, false)
	assert_null(larger.heights)
	# Past the centre's 2000 m the city is a quarter larger than at 0.4.
	var real := data.real_of(&"highland_park_centre").length()
	assert_almost_eq(larger.anchors_game[&"highland_park_centre"].length(), 1000.0 + 0.5 * (real - 2000.0), 1.0)

## The small map copied to a folder of its own, with one bit of one file changed.
func _changed_copy(file: String, from: String, to: String) -> String:
	_remove(COPY)
	for sub: String in ["", "/reference"]:
		DirAccess.make_dir_recursive_absolute(COPY + sub)
		for name in DirAccess.get_files_at(SMALL + sub):
			var bytes := FileAccess.get_file_as_bytes(SMALL + sub + "/" + name)
			if sub == "" and name == file:
				var text := bytes.get_string_from_utf8()
				assert_true(text.contains(from))
				bytes = text.replace(from, to).to_utf8_buffer()
			var out := FileAccess.open(COPY + sub + "/" + name, FileAccess.WRITE)
			out.store_buffer(bytes)
			out.close()
	return COPY

func test_build_stops_at_a_bad_file_and_keeps_the_errors() -> void:
	var map := MapBuild.build(_changed_copy("roads.json", "\"kind\": \"boulevard\"", "\"kind\": \"canal\""))
	assert_eq(map.data.errors.size(), 1)
	assert_string_contains(map.data.errors[0], "bridge_st")
	assert_not_null(map.ref)
	assert_null(map.warp)
	assert_null(map.heights)
	assert_null(map.roads)
	assert_eq(map.anchors_game, {})
	assert_eq(map.extent, Rect2())
	assert_gt(map.build_seconds, 0.0)

func test_build_of_a_folder_with_nothing_in_it_keeps_the_errors() -> void:
	var map := MapBuild.build("res://test/fixtures/no_such_map")
	assert_gt(map.data.errors.size(), 0)
	assert_null(map.roads)

func test_the_extent_never_reaches_past_8000_m() -> void:
	# Main Street, made to end 60 km to the east.
	var map := MapBuild.build(_changed_copy("roads.json", "[40.011, -79.945]]", "[40.011, -79.945], [40.011, -79.3]]"), false)
	assert_eq(map.data.errors, PackedStringArray())
	assert_eq(map.extent.end.x, 8000.0)
	assert_almost_eq(map.extent.position, _map.extent.position, Vector2(0.01, 0.01))
	assert_almost_eq(map.extent.end.y, _map.extent.end.y, 0.01)
