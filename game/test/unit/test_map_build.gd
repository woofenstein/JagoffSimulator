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
	assert_eq(_map.heights.cols, ceili(_map.extent.size.x / 20.0) + 1)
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
