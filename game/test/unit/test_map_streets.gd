extends GutTest
## Side streets: which way they run at a place, and how they are laid into a piece of ground. The ground is made up
## in the test, about an origin at 40 N, 80 W where the warp changes nothing.

const Rules := preload("res://test/helpers/street_rules.gd")
const SMALL := "res://test/fixtures/map_small"
const LAT := 40.0
const LON := -80.0
const RIVER_LEVEL := 216.0
const FULL := Vector2(100.0, 70.0)

# --- Making up ground ---

## A closed ring round a box.
func _box(middle: Vector2, size: Vector2) -> PackedVector2Array:
	var half := size / 2.0
	return PackedVector2Array([middle - half, middle + Vector2(half.x, -half.y), middle + half, middle + Vector2(-half.x, half.y), middle - half])

## A unit arrow on a compass bearing: x east, y south.
func _way(bearing_deg: float) -> Vector2:
	return Vector2(sin(deg_to_rad(bearing_deg)), -cos(deg_to_rad(bearing_deg)))

## A straight line through `through` on a bearing, `length` long.
func _straight(through: Vector2, bearing_deg: float, length: float = 3000.0) -> PackedVector2Array:
	return PackedVector2Array([through - _way(bearing_deg) * length / 2.0, through + _way(bearing_deg) * length / 2.0])

## Level ground where the streets run on one bearing all over, with these roads.
func _field(bearing_deg: float, share: float, roads: Array[PackedVector2Array]) -> MapStreetField:
	var field := MapStreetField.new()
	field.add_place(_box(Vector2.ZERO, Vector2(6000.0, 6000.0)), bearing_deg, share)
	for road in roads:
		field.add_road(road)
	return field

func _ground(outlines: Array[PackedVector2Array], seeds: Array[PackedVector2Array], field: MapStreetField, block: Vector2 = FULL) -> MapStreets.Ground:
	var ground := MapStreets.Ground.new()
	ground.outlines = outlines
	ground.seeds = seeds
	ground.field = field
	ground.block = block
	ground.most_pct = 25.0
	return ground

## Ground that rises towards a compass bearing all over, by `pct` metres in a hundred of the game.
func _hillside(pct: float, up_bearing_deg: float) -> MapHeights:
	var up := _way(up_bearing_deg)
	# The game's ground is half as high as the real one, and the table holds whole metres.
	var heights := _heights(func(p: Vector2) -> float: return RIVER_LEVEL + 800.0 + 2.0 * pct / 100.0 * p.dot(up))
	assert_almost_eq((heights.height_at(up * 100.0) - heights.height_at(up * -100.0)) / 2.0, pct, 0.5, "the hillside is as steep as asked")
	return heights

## Ground whose real height at each real place is what `real` gives.
func _heights(real: Callable) -> MapHeights:
	var step := 3
	var half := roundi(0.02 * 3600.0 / step)
	var side := 2 * half + 1
	var bytes := PackedByteArray()
	bytes.resize(side * side * 2)
	for row in side:
		for col in side:
			bytes.encode_s16((row * side + col) * 2, roundi(real.call(
				MapGeo.to_real(LAT + (half - row) * step / 3600.0, LON + (col - half) * step / 3600.0, LAT, LON))))
	var edge := half * step / 3600.0
	var ref := MapReference.from_tables({"heights": {"north": LAT + edge, "south": LAT - edge, "west": LON - edge, "east": LON + edge,
		"step_arcsec": step, "cols": side, "rows": side}}, bytes)
	var data := MapData.from_tables({"map": {
		"origin": {"lat": LAT, "lon": LON, "source": "made up for the test"}, "river_level_real_m": RIVER_LEVEL,
		"condense": {"centre_radius_real_m": 2000.0, "centre_factor": 1.0, "city_factor": 1.0,
			"sectors": [{"bearing_deg": 0.0, "city_radius_real_m": 9000.0, "outer_factor": 1.0}]},
		"anchors": [], "required_places": [], "targets": [], "links": [], "exceptions": []}}, ref)
	assert_eq(data.errors, PackedStringArray())
	var warp := MapWarp.make(data, ref)
	assert_almost_eq(warp.to_game(Vector2(300.0, -200.0)), Vector2(300.0, -200.0), Vector2(0.001, 0.001), "the warp changes nothing here")
	return MapHeights.make(data, ref, warp, Rect2(-800.0, -800.0, 1600.0, 1600.0))

# --- Measuring ---

## How far a direction is from a compass bearing or from across it, in degrees: 0 to 45.
func _off(way: Vector2, bearing_deg: float) -> float:
	var apart := fposmod(rad_to_deg(way.angle_to(_way(bearing_deg))), 90.0)
	return minf(apart, 90.0 - apart)

## How far a direction is from a line on a compass bearing, either way along it, in degrees: 0 to 90.
func _off_line(way: Vector2, bearing_deg: float) -> float:
	var apart := fposmod(rad_to_deg(way.angle_to(_way(bearing_deg))), 180.0)
	return minf(apart, 180.0 - apart)

func _length(lines: Array[PackedVector2Array]) -> float:
	var total := 0.0
	for line in lines:
		total += MapGeo.polyline_length(line)
	return total

## The metres of street that a ground of this size holds when it is laid out in whole blocks.
func _whole(square_metres: float, block: Vector2) -> float:
	return square_metres * (1.0 / block.x + 1.0 / block.y)

## The most that any stretch of any of the lines is off a bearing, or off across it.
func _most_off(lines: Array[PackedVector2Array], bearing_deg: float) -> float:
	var most := 0.0
	for line in lines:
		for i in range(1, line.size()):
			if line[i].distance_to(line[i - 1]) >= 1.0:
				most = maxf(most, _off(line[i] - line[i - 1], bearing_deg))
	return most

func _assert_no_faults(streets: Array[PackedVector2Array], seeds: Array[PackedVector2Array], what: String, keep_out: Array[PackedVector2Array] = []) -> Rules:
	var rules := Rules.new(streets, seeds, keep_out)
	var faults := rules.faults()
	assert_eq(faults.size(), 0, "%s: %s" % [what, ", ".join(faults.slice(0, 6))])
	return rules

## Whether every place of every line is in one of the outlines, or no farther out than a street may go to end on a
## line straight ahead of it: SHORT_OF_M and SPARE_M, 27 m.
func _assert_inside(streets: Array[PackedVector2Array], outlines: Array[PackedVector2Array], what: String) -> void:
	var outside := 0
	for line in streets:
		for p in MapGeo.resample(line, 5.0):
			if not outlines.any(func(ring: PackedVector2Array) -> bool: return MapGeo.point_in_polygon(p, ring)) \
					and outlines.all(func(ring: PackedVector2Array) -> bool: return MapGeo.distance_to_polyline(p, ring) > MapStreetLaying.SHORT_OF_M + MapStreetLaying.SPARE_M + 0.01):
				outside += 1
	assert_eq(outside, 0, "%s: places outside the ground" % what)

# --- Which way streets run ---

func test_streets_run_on_the_bearing_of_their_neighborhood_or_across_it() -> void:
	var field := MapStreetField.new()
	field.add_place(_box(Vector2.ZERO, Vector2(400.0, 400.0)), 30.0, 0.8)
	field.add_place(_box(Vector2(400.0, 0.0), Vector2(400.0, 400.0)), 75.0, 0.4)
	assert_almost_eq(_off(field.direction(Vector2(50.0, -120.0)), 30.0), 0.0, 0.01)
	assert_almost_eq(_off(field.direction(Vector2(350.0, 120.0)), 75.0), 0.0, 0.01)
	assert_almost_eq(field.direction(Vector2(50.0, -120.0)).length(), 1.0, 0.0001)
	assert_eq(field.direction(Vector2(50.0, 900.0)), Vector2.ZERO, "nothing pulls outside every neighborhood, on level ground far from a road")

func test_a_road_pulls_streets_into_line_with_it_with_weight_2_at_its_line_and_none_from_80_m() -> void:
	# The neighborhood runs north and east with weight 1, the road on a bearing of 30 degrees through the origin.
	var field := _field(0.0, 1.0, [_straight(Vector2.ZERO, 30.0)])
	var across := _way(120.0)
	# Arrows at four times the angle: 1 at 0 degrees and 2 at 120 give one at 90, a quarter of which is 22.5.
	assert_almost_eq(_off(field.direction(Vector2.ZERO), 22.5), 0.0, 0.05)
	# Halfway out the road has weight 1: 1 at 0 and 1 at 120 give 60, a quarter of which is 15.
	assert_almost_eq(_off(field.direction(across * 40.0), 15.0), 0.0, 0.05)
	assert_almost_eq(_off(field.direction(across * -40.0), 15.0), 0.0, 0.05)
	assert_almost_eq(_off(field.direction(across * 80.0), 0.0), 0.0, 0.05)
	assert_almost_eq(_off(field.direction(across * 300.0), 0.0), 0.0, 0.05)
	field.road_weight = 0.5
	assert_almost_eq(_off(field.direction(Vector2.ZERO), 7.5), 0.0, 0.05, "the weight can be set: 1 at 0 and 0.5 at 120 give 30")

func test_a_hillside_pulls_streets_along_it_from_13_percent_and_with_weight_2_from_25() -> void:
	# The ground rises to the north, so the hillside's line runs east and west. The neighborhood is 20 degrees off it.
	for case: Array in [[8.0, 20.0], [12.5, 20.0], [19.0, 10.0], [25.0, 20.0 / 3.0], [40.0, 20.0 / 3.0]]:
		var field := _field(70.0, 1.0, [])
		field.heights = _hillside(case[0], 0.0)
		# At 19 % the hillside has weight 1: arrows of 1 at 0 and 1 at 80 degrees give 40, a quarter of which is 10
		# off the hillside's line. From 25 % it has 2, which gives 26.4: 6.6 off.
		assert_almost_eq(_off(field.direction(Vector2(40.0, 30.0)), 90.0), case[1], 1.5, "%s %%" % case[0])
		assert_almost_eq(field.rise(Vector2(40.0, 30.0)).y, -case[0] / 100.0, 0.01, "it rises to the north")
	var park := MapStreetField.new()
	park.heights = _hillside(17.5, 0.0)
	park.hill_weight = 3.0
	assert_almost_eq(_off(park.direction(Vector2(40.0, 30.0)), 90.0), 0.0, 1.5, "with no neighborhood the hillside alone decides")
	assert_almost_eq(park.height_at(Vector2(0.0, -100.0)) - park.height_at(Vector2.ZERO), 17.5, 0.5)

func test_no_hillside_pulls_where_the_bearing_is_given_by_hand() -> void:
	# The owner's word on how a grid runs holds on a slope too. Roads still pull there.
	var main := _straight(Vector2.ZERO, 40.0)
	var field := MapStreetField.new()
	field.add_place(_box(Vector2.ZERO, Vector2(6000.0, 6000.0)), 70.0, 1.0, true)
	field.add_road(main)
	field.heights = _hillside(25.0, 0.0)
	assert_true(field.is_by_hand(Vector2(300.0, 300.0)))
	assert_almost_eq(_off(field.direction(Vector2(300.0, 300.0)), 70.0), 0.0, 0.05, "on a hillside of 25 % the bearing alone decides")
	assert_almost_eq(_off(field.direction(Vector2.ZERO), 40.0), 7.5, 0.5, "at the road the road pulls with 2 against 1: arrows of 2 at 160 and 1 at 280 degrees give 190")
	var measured := _field(70.0, 1.0, [])
	measured.heights = _hillside(25.0, 0.0)
	assert_false(measured.is_by_hand(Vector2(300.0, 300.0)))
	assert_gt(_off(measured.direction(Vector2(300.0, 300.0)), 70.0), 10.0, "a measured bearing gives way to the hillside")

func test_streets_run_straight_on_a_bearing_given_by_hand_over_a_hillside_and_the_slope_cap_still_stops_them() -> void:
	# The ground rises to the north by 18 %, and the owner says the grid runs 30 degrees off the hillside's line.
	for pct: float in [18.0, 32.0]:
		var what := "a hillside of %s %%" % pct
		# On the steep one the main street runs across the bearing, so that the streets set out from it run along it.
		var main := _straight(Vector2.ZERO, 60.0 if pct < 25.0 else 150.0)
		var field := MapStreetField.new()
		field.add_place(_box(Vector2.ZERO, Vector2(6000.0, 6000.0)), 60.0, 1.0, true)
		field.add_road(main)
		field.heights = _hillside(pct, 0.0)
		var outline := _box(Vector2.ZERO, Vector2(800.0, 600.0))
		var streets := MapStreets.lay(_ground([outline], [main], field))
		_assert_no_faults(streets, [main], what)
		assert_lt(_most_off(streets, 60.0), 2.0, "%s: every street keeps to the bearing" % what)
		var steepest := 0.0
		for line in streets:
			for i in range(1, line.size()):
				if line[i].distance_to(line[i - 1]) > 5.0:
					steepest = maxf(steepest, absf(field.height_at(line[i]) - field.height_at(line[i - 1])) / line[i].distance_to(line[i - 1]) * 100.0)
		if pct < 25.0:
			assert_gt(_length(streets), 0.8 * _whole(800.0 * 600.0, FULL), "%s: the ground is filled" % what)
		else:
			# Across the bearing a street would climb 32 % x cos 30 = 27.7 %, along it 16 %: only streets along are laid.
			assert_lt(steepest, 26.0, "%s: no street climbs more than the 25 %% the ground allows" % what)
			assert_gt(_length(streets), 0.8 * 800.0 * 600.0 / FULL.x, "%s: streets along the bearing are laid, a block's length apart" % what)

## The small map with the streets of its places measured, changed by `change`, which gets the map file's tables.
func _small(change: Callable) -> BuiltMap:
	var files := {}
	for file in MapData.FILES + MapData.OPTIONAL_FILES:
		files[file] = JSON.parse_string(FileAccess.get_file_as_string("%s/%s.json" % [SMALL, file]))
	var tables := {}
	for file: String in MapReference.FILES + (["heights"] as Array[String]):
		tables[file] = JSON.parse_string(FileAccess.get_file_as_string("%s/reference/%s.json" % [SMALL, file]))
	tables["patterns"] = {"source": "made up for the test", "items": [
		{"id": "pt:Lower Hill", "of": "nb:Lower Hill", "bearing_deg": 70.0, "share": 0.5, "km": 9.0},
		{"id": "pt:Upper Hill", "of": "nb:Upper Hill", "bearing_deg": 55.0, "share": 0.5, "km": 12.0}]}
	change.call(files)
	var ref := MapReference.from_tables(tables, FileAccess.get_file_as_bytes(SMALL + "/reference/heights.bin"))
	var map := MapBuild.build_from(MapData.from_tables(files, ref), ref, false)
	assert_eq(map.data.errors, PackedStringArray())
	return map

## The direction in the game of a compass bearing on the real ground at a real place.
func _turned(map: BuiltMap, real: Vector2, bearing_deg: float) -> Vector2:
	return map.warp.to_game(real + _way(bearing_deg) * 10.0) - map.warp.to_game(real - _way(bearing_deg) * 10.0)

func _apart(a: Vector2, b: Vector2) -> float:
	var apart := fposmod(rad_to_deg(a.angle_to(b)), 90.0)
	return minf(apart, 90.0 - apart)

func test_the_field_of_a_map_takes_each_members_measured_bearing_and_turns_it_as_the_warp_does() -> void:
	var map := _small(func(_files: Dictionary) -> void: pass)
	var field := MapStreetField.make(map)
	# Both are members of one area, The Hill, and far from every road.
	var lower := MapGeo.to_real(39.997, -79.98, LAT, LON) - Vector2(250.0, 0.0)
	var upper := MapGeo.to_real(39.995, -79.9675, LAT, LON)
	assert_almost_eq(_apart(field.direction(map.warp.to_game(lower)), _turned(map, lower, 70.0)), 0.0, 0.5)
	assert_almost_eq(_apart(field.direction(map.warp.to_game(upper)), _turned(map, upper, 55.0)), 0.0, 0.5)
	assert_gt(_apart(_turned(map, upper, 55.0), _way(55.0)), 3.0, "the warp does turn a bearing here, or the test would show nothing")
	var downtown := MapGeo.to_real(40.003, -79.988, LAT, LON)
	assert_eq(field.direction(map.warp.to_game(downtown + Vector2(0.0, 250.0))), Vector2.ZERO, "a place with no measured streets pulls nowhere")

func test_a_bearing_given_by_hand_wins_over_the_measured_one_with_weight_1() -> void:
	var by_hand := MapStreetField.make(_small(func(files: Dictionary) -> void: files["areas"][1]["streets"] = {"bearing_deg": 48.0}))
	var map := _small(func(files: Dictionary) -> void: files["areas"][3]["streets"] = {"bearing_deg": 48.0})
	var upper := MapGeo.to_real(39.995, -79.9675, LAT, LON)
	assert_almost_eq(_apart(by_hand.direction(map.warp.to_game(upper)), _turned(map, upper, 48.0)), 0.0, 0.5, "in every member of the area")
	var lower := MapGeo.to_real(39.997, -79.98, LAT, LON) - Vector2(250.0, 0.0)
	assert_almost_eq(_apart(by_hand.direction(map.warp.to_game(lower)), _turned(map, lower, 48.0)), 0.0, 0.5)
	# An area drawn by hand has no measured streets: what the file gives is all there is.
	var southview := MapGeo.to_real(39.968, -79.986, LAT, LON)
	assert_almost_eq(_apart(MapStreetField.make(map).direction(map.warp.to_game(southview)), _turned(map, southview, 48.0)), 0.0, 0.5)
	# Bridge Street runs north and south through Lower Hill. Beside it, a bearing by hand holds its own better
	# against the road than the same bearing measured with a share of a half.
	var measured := MapStreetField.make(_small(func(_files: Dictionary) -> void: pass))
	var same := MapStreetField.make(_small(func(files: Dictionary) -> void: files["areas"][1]["streets"] = {"bearing_deg": 70.0}))
	var beside := map.warp.to_game(MapGeo.to_real(39.997, -79.98, LAT, LON) + Vector2(25.0, 0.0))
	var real_beside := MapGeo.to_real(39.997, -79.98, LAT, LON) + Vector2(25.0, 0.0)
	assert_gt(_apart(measured.direction(beside), _turned(map, real_beside, 70.0)), _apart(same.direction(beside), _turned(map, real_beside, 70.0)) + 1.0)

func test_no_street_lines_up_with_a_parkway() -> void:
	var map := _small(func(_files: Dictionary) -> void: pass)
	var field := MapStreetField.make(map)
	# On the north parkway in Upper Hill, more than 80 m from every other road.
	var on_parkway := MapGeo.to_real(40.019, -79.97, LAT, LON)
	assert_lt(MapGeo.distance_to_polyline(map.warp.to_game(on_parkway), map.roads.line(&"north_parkway")), 5.0)
	assert_almost_eq(_apart(field.direction(map.warp.to_game(on_parkway)), _turned(map, on_parkway, 55.0)), 0.0, 0.5)

func test_a_block_is_as_big_as_the_level_of_its_area_says_unless_the_file_gives_its_size() -> void:
	var map := _small(func(files: Dictionary) -> void: files["areas"][1]["streets"] = {"block_m": [130.0, 90.0]})
	assert_eq(MapStreets.block_of(map.data.areas[0]), Vector2(100.0, 70.0), "full")
	assert_eq(MapStreets.block_of(map.data.areas[2]), Vector2(120.0, 80.0), "recognizable")
	assert_eq(MapStreets.block_of(map.data.areas[3]), Vector2(140.0, 100.0), "suburb")
	assert_eq(MapStreets.block_of(map.data.areas[1]), Vector2(130.0, 90.0), "given by hand")

# --- Laying ---

## The streets of a level box of 800 by 600 m with one straight main street through its middle on the bearing.
func _laid_on_the_level(bearing_deg: float, block: Vector2) -> Dictionary:
	var main := _straight(Vector2.ZERO, bearing_deg)
	var outline := _box(Vector2.ZERO, Vector2(800.0, 600.0))
	var streets := MapStreets.lay(_ground([outline], [main], _field(bearing_deg, 1.0, [main]), block))
	return {"streets": streets, "seeds": [main] as Array[PackedVector2Array], "outline": outline}

func _assert_blocks(bearing_deg: float, block: Vector2) -> void:
	var what := "bearing %s, blocks of %s" % [bearing_deg, block]
	var laid := _laid_on_the_level(bearing_deg, block)
	var streets: Array[PackedVector2Array] = laid["streets"]
	assert_gt(_length(streets), 0.8 * _whole(800.0 * 600.0, block), "%s: the ground is filled" % what)
	assert_lt(_most_off(streets, bearing_deg), 2.0, "%s: every street keeps to the bearing" % what)
	var rules := _assert_no_faults(streets, laid["seeds"], what)
	_assert_inside(streets, [laid["outline"]], what)
	# Along the main street and the streets beside it, a cross street every block's length; along a cross street, a
	# street every block's depth.
	var wrong := PackedStringArray()
	var counted := 0
	for gap in rules.junctions[0].size() - 1:
		counted += 1
		if absf(rules.junctions[0][gap + 1] - rules.junctions[0][gap] - block.x) > 0.15 * block.x:
			wrong.append("the main street: %.1f" % (rules.junctions[0][gap + 1] - rules.junctions[0][gap]))
	for i in streets.size():
		var is_along := _off_line(streets[i][streets[i].size() - 1] - streets[i][0], bearing_deg) < 45.0
		for gap in rules.gaps(i):
			counted += 1
			if absf(gap - (block.x if is_along else block.y)) > 0.15 * (block.x if is_along else block.y):
				wrong.append("street %d, %s: %.1f" % [i, "along" if is_along else "across", gap])
	assert_gt(counted, 60, what)
	assert_eq(wrong.size(), 0, "%s: blocks that are not within 15 %% of their size: %s" % [what, ", ".join(wrong.slice(0, 8))])

func test_on_level_ground_streets_keep_to_the_bearing_and_blocks_to_their_size() -> void:
	for bearing: float in [90.0, 0.0, 30.0, 65.0]:
		_assert_blocks(bearing, FULL)

func test_a_block_size_given_by_hand_is_the_size_of_the_blocks() -> void:
	_assert_blocks(48.0, Vector2(130.0, 90.0))
	_assert_blocks(90.0, Vector2(80.0, 50.0))

func test_on_a_hillside_the_long_streets_keep_to_the_hillsides_line() -> void:
	# The ground rises to the north by 20 %: the hillside's line runs east and west. The neighborhood's streets
	# would run 30 degrees off it. The main street runs along the hillside, or straight up it.
	var heights := _hillside(20.0, 0.0)
	for main_bearing: float in [90.0, 0.0]:
		var what := "main street on a bearing of %s" % main_bearing
		var main := _straight(Vector2.ZERO, main_bearing)
		var field := _field(60.0, 0.6, [main])
		field.heights = heights
		var outline := _box(Vector2.ZERO, Vector2(800.0, 600.0))
		var streets := MapStreets.lay(_ground([outline], [main], field))
		_assert_no_faults(streets, [main], what)
		_assert_inside(streets, [outline], what)
		assert_gt(_length(streets), 0.6 * _whole(800.0 * 600.0, FULL), "%s: the ground is filled" % what)
		var long_m := 0.0
		var most := 0.0
		for line in streets:
			if MapGeo.polyline_length(line) > 200.0:
				long_m += MapGeo.polyline_length(line)
				for i in range(1, line.size()):
					if line[i].distance_to(line[i - 1]) >= 1.0:
						most = maxf(most, _off_line(line[i] - line[i - 1], 90.0))
		assert_lt(most, 20.0, "%s: no street over 200 m leaves the hillside's line by 20 degrees" % what)
		assert_gt(long_m, 0.5 * _length(streets), "%s: most of the streets' length is in long streets" % what)
		assert_lt(long_m, 0.9 * _length(streets), "%s: short streets climb from one long street to the next" % what)

func test_no_street_climbs_more_steeply_than_the_ground_allows() -> void:
	# The main street goes straight up a hillside of 30 %. Streets along the hillside are set out from it, and
	# none from them, as they would climb like the main street.
	var heights := _hillside(30.0, 0.0)
	var main := _straight(Vector2.ZERO, 0.0)
	var field := _field(90.0, 1.0, [main])
	field.heights = heights
	var streets := MapStreets.lay(_ground([_box(Vector2.ZERO, Vector2(800.0, 600.0))], [main], field))
	var steepest := 0.0
	for line in streets:
		var places := MapGeo.resample(line, 10.0)
		for i in range(1, places.size()):
			if places[i].distance_to(places[i - 1]) > 5.0:
				steepest = maxf(steepest, absf(heights.height_at(places[i]) - heights.height_at(places[i - 1])) / places[i].distance_to(places[i - 1]) * 100.0)
	assert_lt(steepest, 26.0, "the ground allows 25 %, and straight up the hill it is 30")
	assert_gt(_length(streets), 0.8 * 800.0 * 600.0 / FULL.y, "streets along the hillside are laid all the same, a block's depth apart")

## A main street that comes from the west, bends at the origin by `bend_deg` to its right, and goes on.
func _bent(bend_deg: float) -> PackedVector2Array:
	return PackedVector2Array([Vector2(-1200.0, 0.0), Vector2.ZERO, _way(90.0 + bend_deg) * 1200.0])

func test_a_bent_main_street_makes_no_slivers() -> void:
	for bend: float in [30.0, 15.0, 45.0, 60.0, -30.0, -75.0]:
		for bearing: float in [90.0, 70.0]:
			var what := "a bend of %s degrees, the neighborhood on a bearing of %s" % [bend, bearing]
			var main := _bent(bend)
			var outline := _box(Vector2.ZERO, Vector2(900.0, 800.0))
			var streets := MapStreets.lay(_ground([outline], [main], _field(bearing, 0.8, [main])))
			_assert_no_faults(streets, [main], what)
			_assert_inside(streets, [outline], what)
			assert_gt(_length(streets), 0.6 * _whole(900.0 * 800.0, FULL), "%s: the ground is filled" % what)

## How far a line turns in all, to the left and to the right added up, and how far it has turned at its end, in degrees.
func _turns(line: PackedVector2Array) -> Vector2:
	var all := 0.0
	var net := 0.0
	var last := Vector2.ZERO
	for i in range(1, line.size()):
		if line[i].distance_to(line[i - 1]) < 1.0:
			continue
		if last != Vector2.ZERO:
			all += absf(rad_to_deg(last.angle_to(line[i] - line[i - 1])))
			net += rad_to_deg(last.angle_to(line[i] - line[i - 1]))
		last = line[i] - line[i - 1]
	return Vector2(all, absf(net))

func test_a_main_street_off_the_bearing_gets_straight_blocks_all_the_same() -> void:
	# The main street is no street of the neighborhood's grid. No street wanders between the main street's
	# direction and the grid's: each is straight, or turns from the one to the other and no further, once on each
	# side of the main street if it crosses it.
	for off: float in [20.0, 45.0, 33.0, -10.0]:
		var what := "a main street %s degrees off the neighborhood's bearing" % off
		var main := _straight(Vector2.ZERO, 90.0 + off)
		var outline := _box(Vector2.ZERO, Vector2(900.0, 800.0))
		var streets := MapStreets.lay(_ground([outline], [main], _field(90.0, 0.8, [main])))
		_assert_no_faults(streets, [main], what)
		_assert_inside(streets, [outline], what)
		assert_gt(_length(streets), 0.7 * _whole(900.0 * 800.0, FULL), "%s: the ground is filled" % what)
		var wander := PackedStringArray()
		for i in streets.size():
			var turns := _turns(streets[i])
			if turns.x > 2.0 * absf(off) + 3.0 or turns.y > absf(off) + 3.0:
				wander.append("street %d turns %.1f degrees in all and %.1f from end to end" % [i, turns.x, turns.y])
		assert_eq(wander.size(), 0, "%s: %s" % [what, ", ".join(wander.slice(0, 5))])

func test_two_main_streets_that_meet_at_a_sharp_angle_make_no_slivers() -> void:
	for angle: float in [25.0, 40.0, 70.0]:
		var what := "main streets %s degrees apart" % angle
		var seeds: Array[PackedVector2Array] = [_straight(Vector2.ZERO, 90.0), _straight(Vector2.ZERO, 90.0 + angle)]
		var outline := _box(Vector2.ZERO, Vector2(900.0, 800.0))
		var streets := MapStreets.lay(_ground([outline], seeds, _field(90.0, 0.8, seeds)))
		_assert_no_faults(streets, seeds, what)
		assert_gt(_length(streets), 0.5 * _whole(900.0 * 800.0, FULL), "%s: the ground is filled" % what)

## Two neighborhoods side by side, the western one on a bearing of 90 degrees and the eastern one `apart_deg` off it.
## Their outlines share the edge at x = 0, or leave `gap_m` between them there, or overlap by it when it is below 0.
func _two_fields(apart_deg: float, gap_m: float, roads: Array[PackedVector2Array]) -> Dictionary:
	var west := _box(Vector2(-250.0 - gap_m / 2.0, 0.0), Vector2(500.0, 700.0))
	var east := _box(Vector2(250.0 + gap_m / 2.0, 0.0), Vector2(500.0, 700.0))
	var field := MapStreetField.new()
	field.add_place(west, 90.0, 0.8)
	field.add_place(east, 90.0 + apart_deg, 0.8)
	for road in roads:
		field.add_road(road)
	return {"west": west, "east": east, "field": field}

## Main streets for two neighborhoods side by side: one through both, one in each, or one along their shared edge.
func _mains(which: int) -> Array[PackedVector2Array]:
	match which:
		0:
			return [_straight(Vector2(0.0, 30.0), 90.0)]
		1:
			return [_straight(Vector2(-260.0, 0.0), 0.0), _straight(Vector2(240.0, 0.0), 20.0)]
		_:
			return [_straight(Vector2.ZERO, 0.0)]

func test_two_neighborhoods_in_one_ground_that_share_an_edge_make_no_slivers() -> void:
	for apart: float in [40.0, 20.0, 45.0]:
		for which in 3:
			var what := "bearings %s degrees apart, main streets %d" % [apart, which]
			var seeds := _mains(which)
			var made := _two_fields(apart, 0.0, seeds)
			var outlines: Array[PackedVector2Array] = [made["west"], made["east"]]
			var streets := MapStreets.lay(_ground(outlines, seeds, made["field"]))
			_assert_no_faults(streets, seeds, what)
			_assert_inside(streets, outlines, what)
			assert_gt(_length(streets), 0.6 * _whole(1000.0 * 700.0, FULL), "%s: the ground is filled" % what)

func test_two_grounds_laid_in_turn_that_share_an_edge_make_no_slivers_across_it() -> void:
	for apart: float in [40.0, 20.0]:
		for gap: float in [0.0, 4.0, -4.0]:
			for which in 3:
				var what := "bearings %s degrees apart, %s m between the outlines, main streets %d" % [apart, gap, which]
				var seeds := _mains(which)
				var made := _two_fields(apart, gap, seeds)
				var west := MapStreets.lay(_ground([made["west"]], seeds, made["field"]))
				# The second ground is laid knowing the streets of the first, as it knows the roads.
				var east := MapStreets.lay(_ground([made["east"]], seeds + west, made["field"]))
				_assert_no_faults(west + east, seeds, what)
				_assert_inside(west, [made["west"]], what + ", the western ground")
				_assert_inside(east, [made["east"]], what + ", the eastern ground")
				assert_gt(_length(west), 0.6 * _whole(500.0 * 700.0, FULL), "%s: the western ground is filled" % what)
				assert_gt(_length(east), 0.5 * _whole(500.0 * 700.0, FULL), "%s: the eastern ground is filled" % what)

func test_a_street_that_ends_at_the_edge_is_carried_on_in_the_ground_laid_next() -> void:
	var seeds := _mains(1)
	var made := _two_fields(0.0, 0.0, seeds)
	var west := MapStreets.lay(_ground([made["west"]], seeds, made["field"]))
	var east := MapStreets.lay(_ground([made["east"]], seeds + west, made["field"]))
	var rules := Rules.new(west + east, seeds)
	var carried := 0
	var ended := 0
	for i in west.size():
		for at_start: bool in [true, false]:
			var end := west[i][0] if at_start else west[i][west[i].size() - 1]
			if absf(end.x) < 1.0:
				ended += 1
				carried += 0 if rules.is_free(i, at_start) else 1
	assert_gt(ended, 5, "streets of the western ground end at the shared edge")
	assert_eq(carried, ended, "and each of them is met there by a street of the eastern ground")

func test_no_street_is_carried_on_or_set_out_over_a_line_to_keep_out_of() -> void:
	# A parkway from west to east at y = -150, and roads that end on it, at a point of it, at its very end with
	# another 0.1 m beyond, 0.3 m short of it, or run through it squarely or at a slant.
	var whole := PackedVector2Array([Vector2(-500.0, -150.0), Vector2(0.0, -150.0), Vector2(500.0, -150.0)])
	var cases := {
		"a road that ends on the line": [[whole], [Vector2(40.0, 0.0), Vector2(40.0, -150.0)]],
		"a road that ends on a point of the line": [[whole], [Vector2(0.0, 0.0), Vector2(0.0, -150.0)]],
		"a road that ends where one line ends, 0.1 m before another": [
			[PackedVector2Array([Vector2(-500.0, -150.0), Vector2(0.0, -150.0)]), PackedVector2Array([Vector2(-200.0, -150.2), Vector2(500.0, -150.05)])],
			[Vector2(0.0, 0.0), Vector2(0.0, -150.0)]],
		"a road that ends 0.3 m before the line": [[whole], [Vector2(40.0, 0.0), Vector2(40.0, -149.7)]],
		"a road that ends 0.3 m beyond the line": [[whole], [Vector2(40.0, 0.0), Vector2(40.0, -150.3)]],
		"a road through the line": [[whole], [Vector2(40.0, 0.0), Vector2(40.0, -350.0)]],
		"a road from beyond that ends on the line": [[whole], [Vector2(40.0, -380.0), Vector2(40.0, -150.05)]],
		"a road from beyond at a slant that ends on the line": [[whole], [Vector2(-160.0, -380.0), Vector2(15.0, -150.05)]],
		"a road through the line at a slant": [[whole], [Vector2(-200.0, 0.0), Vector2(150.0, -350.0)]],
		"a road along the line, 0.3 m from it": [[whole], [Vector2(-300.0, 0.0), Vector2(-300.0, -149.7), Vector2(300.0, -149.7), Vector2(300.0, 0.0)]],
	}
	for what: String in cases:
		var main := _straight(Vector2.ZERO, 90.0)
		var seeds: Array[PackedVector2Array] = [main, PackedVector2Array(cases[what][1])]
		var ground := _ground([_box(Vector2(0.0, -100.0), Vector2(800.0, 600.0))], seeds, _field(90.0, 1.0, seeds))
		ground.keep_out.assign(cases[what][0])
		var streets := MapStreets.lay(ground)
		var found := Rules.new(streets, seeds, ground.keep_out).kept_out()
		assert_eq(found.size(), 0, "%s: %s" % [what, ", ".join(found.slice(0, 3))])
		assert_gt(_length(streets), 2000.0, "%s: streets are laid all the same" % what)

func test_streets_keep_out_of_what_they_must_keep_out_of() -> void:
	var main := _straight(Vector2.ZERO, 90.0)
	var park := _box(Vector2(150.0, -180.0), Vector2(260.0, 170.0))
	var parkway := PackedVector2Array([Vector2(-420.0, 330.0), Vector2(-100.0, 120.0), Vector2(420.0, 160.0)])
	var ground := _ground([_box(Vector2.ZERO, Vector2(800.0, 600.0))], [main], _field(90.0, 1.0, [main]))
	ground.keep_out = [park, parkway]
	var streets := MapStreets.lay(ground)
	var in_park := 0
	var crossings := 0
	for line in streets:
		for p in MapGeo.resample(line, 5.0):
			in_park += 1 if MapGeo.point_in_polygon(p, park) else 0
		for i in range(1, line.size()):
			for k in range(1, parkway.size()):
				crossings += 1 if Geometry2D.segment_intersects_segment(line[i - 1], line[i], parkway[k - 1], parkway[k]) != null else 0
			for k in range(1, park.size()):
				crossings += 1 if Geometry2D.segment_intersects_segment(line[i - 1], line[i], park[k - 1], park[k]) != null else 0
	assert_eq(in_park, 0, "no street in the closed ring")
	assert_eq(crossings, 0, "no street over the open line or the ring's edge")
	_assert_no_faults(streets, [main], "with a park and a parkway", ground.keep_out)
	assert_gt(_length(streets), 0.5 * _whole(800.0 * 600.0 - 260.0 * 170.0, FULL), "the rest of the ground is filled")

## A made-up ground of 900 by 800 m from the numbers of `rng`: a bent main road, often a second road through and
## a dead-end road, two neighborhoods on bearings of their own, and half the time a park.
func _random_ground(rng: RandomNumberGenerator) -> MapStreets.Ground:
	var seeds: Array[PackedVector2Array] = []
	var bend := rng.randf_range(-70.0, 70.0)
	seeds.append(PackedVector2Array([Vector2(-1200.0, rng.randf_range(-200.0, 200.0)), Vector2(rng.randf_range(-200.0, 200.0), rng.randf_range(-100.0, 100.0)), Vector2.from_angle(deg_to_rad(bend)) * 1200.0]))
	if rng.randf() < 0.7:
		var through := Vector2(rng.randf_range(-300.0, 300.0), rng.randf_range(-300.0, 300.0))
		var way := Vector2.from_angle(rng.randf_range(0.0, PI))
		seeds.append(PackedVector2Array([through - way * rng.randf_range(100.0, 1500.0), through + way * rng.randf_range(100.0, 1500.0)]))
	if rng.randf() < 0.5:
		var from := Vector2(rng.randf_range(-350.0, 350.0), rng.randf_range(-300.0, 300.0))
		seeds.append(PackedVector2Array([from, from + Vector2.from_angle(rng.randf_range(0.0, TAU)) * rng.randf_range(60.0, 400.0)]))
	var field := MapStreetField.new()
	field.add_place(_box(Vector2(-1500.0, 0.0), Vector2(3000.0, 6000.0)), rng.randf_range(0.0, 90.0), rng.randf_range(0.3, 1.0))
	field.add_place(_box(Vector2(1500.0, 0.0), Vector2(3000.0, 6000.0)), rng.randf_range(0.0, 90.0), rng.randf_range(0.3, 1.0))
	for seed in seeds:
		field.add_road(seed)
	var ground := MapStreets.Ground.new()
	ground.outlines = [_box(Vector2.ZERO, Vector2(900.0, 800.0))]
	ground.seeds = seeds
	ground.field = field
	if rng.randf() < 0.5:
		ground.keep_out = [_box(Vector2(rng.randf_range(-300.0, 300.0), rng.randf_range(-300.0, 300.0)), Vector2(rng.randf_range(80.0, 300.0), rng.randf_range(80.0, 300.0)))]
	return ground

func test_a_street_never_loses_its_whole_length_or_its_tail_to_a_street_that_was_not_laid() -> void:
	# A dead-end road, and the street that carries it on: its one junction is where it starts.
	var road := PackedVector2Array([Vector2(-600.0, 0.0), Vector2(-100.0, 0.0)])
	var seeds: Array[PackedVector2Array] = [road]
	var laying := MapStreetLaying.new(_ground([_box(Vector2.ZERO, Vector2(800.0, 600.0))], seeds, _field(90.0, 1.0, seeds)))
	laying._carry_on(0, 2)
	assert_eq(laying.lines.size(), 2, "the road is carried on")
	var before := MapGeo.polyline_length(laying.lines[1])
	assert_gt(before, 100.0)
	assert_false(laying._can_drop(1, 2), "its tail cannot be dropped: nothing would be left")
	laying._drop_tail(1, 2)
	assert_eq(MapGeo.polyline_length(laying.lines[1]), before, "and is not")
	assert_eq(laying.free[1], 2, "it keeps its free end")
	# A half that comes to nothing takes no tail with it.
	var half := MapStreetLaying.Half.new()
	half.add(Vector2(100.0, -200.0), 0.0)
	half.add(Vector2(100.0, -150.0), 50.0)
	half.drops.append({"line": 1, "which": 2, "own_m": 40.0})
	assert_eq(laying._cut_back(half).end, MapStreetLaying.EMPTY)
	assert_eq(half.drops.size(), 0, "a half that was not laid drops no tail")

func test_a_road_that_ends_just_past_the_road_it_crosses_makes_one_junction_there() -> void:
	# A road crosses the main road at a slant and stops a little beyond it. Its end lies near the main road, 17 m
	# or so along from the crossing: that is no second junction, and no street ends on it.
	for case: Array in [[30.0, 20.0], [25.0, 24.0], [40.0, 15.0], [150.0, 20.0], [60.0, 12.0]]:
		var what := "a road %s degrees off the main road that ends %s m past it" % case
		var main := _straight(Vector2.ZERO, 90.0)
		var way := _way(90.0 + case[0])
		var slant := PackedVector2Array([Vector2(60.0, 0.0) - way * 330.0, Vector2(60.0, 0.0) + way * case[1]])
		var seeds: Array[PackedVector2Array] = [main, slant]
		var streets := MapStreets.lay(_ground([_box(Vector2.ZERO, Vector2(800.0, 600.0))], seeds, _field(90.0, 1.0, seeds)))
		_assert_no_faults(streets, seeds, what)
		assert_gt(_length(streets), 0.5 * _whole(800.0 * 600.0, FULL), "%s: the ground is filled" % what)

func test_a_road_that_ends_beside_one_road_just_past_its_junction_with_another_joins_the_road_it_ends_beside() -> void:
	# The main road, a road that crosses it at right angles and goes on north, and a short road that leaves that one
	# 20 m before a third road and stops 8 m short of it. Its end is near the third road, which it never crossed:
	# the two join there, though the short road has a junction 12 m back.
	var main := _straight(Vector2.ZERO, 90.0)
	var north := PackedVector2Array([Vector2(0.0, 200.0), Vector2(0.0, -250.0)])
	var third := PackedVector2Array([Vector2(20.0, -250.0), Vector2(20.0, 250.0)])
	var short := PackedVector2Array([Vector2(-200.0, -100.0), Vector2(0.0, -100.0), Vector2(12.0, -100.0)])
	var seeds: Array[PackedVector2Array] = [main, north, third, short]
	var laying := MapStreetLaying.new(_ground([_box(Vector2.ZERO, Vector2(800.0, 600.0))], seeds, _field(90.0, 1.0, seeds)))
	assert_eq(laying.free[3] & 2, 0, "the short road's east end is no free end")
	var on_third := false
	for at in laying.join_at[2]:
		on_third = on_third or at.distance_to(Vector2(20.0, -100.0)) < 0.01
	assert_true(on_third, "the third road has a junction where the short road ends beside it")
	# And an end just past the road it did cross is a free end still.
	seeds = [main, PackedVector2Array([Vector2(0.0, 200.0), Vector2(0.0, -12.0)])]
	laying = MapStreetLaying.new(_ground([_box(Vector2.ZERO, Vector2(800.0, 600.0))], seeds, _field(90.0, 1.0, seeds)))
	assert_eq(laying.free[1] & 2, 2, "an end 12 m past the road it crossed meets nothing more")
	assert_eq(laying.join_m[0].size(), 1, "and the main road has the one junction")

func test_a_half_that_came_to_nothing_does_not_stop_the_half_that_grows_the_other_way() -> void:
	var main := _straight(Vector2.ZERO, 90.0)
	var seeds: Array[PackedVector2Array] = [main]
	var laying := MapStreetLaying.new(_ground([_box(Vector2.ZERO, Vector2(800.0, 600.0))], seeds, _field(90.0, 1.0, seeds)))
	var twin := MapStreetLaying.Half.new()
	twin.add(Vector2(0.0, 0.0), 0.0)
	twin.add(Vector2(100.0, 100.0), 141.0)
	var half := MapStreetLaying.Half.new()
	half.add(Vector2(0.0, 0.0), 0.0)
	half.add(Vector2(0.0, 40.0), 40.0)
	# The next step of the half would cross the twin's line.
	twin.end = MapStreetLaying.FREE
	assert_true(laying._meets_itself(half, twin, Vector2(0.0, 40.0), Vector2(100.0, 40.0), Vector2.RIGHT, 40.0), "a twin that is laid stops it")
	twin.end = MapStreetLaying.EMPTY
	assert_false(laying._meets_itself(half, twin, Vector2(0.0, 40.0), Vector2(100.0, 40.0), Vector2.RIGHT, 40.0), "a twin that came to nothing does not")
	# Its own earlier pieces still do, though its own end is not known while it grows.
	half.add(Vector2(60.0, 40.0), 100.0)
	half.add(Vector2(60.0, -40.0), 180.0)
	assert_true(laying._meets_itself(half, twin, Vector2(60.0, -40.0), Vector2(-20.0, 20.0), Vector2(-0.8, 0.6), 180.0), "the half still may not cross itself")

func test_a_street_may_be_bent_to_end_on_a_road_along_the_edge_of_a_ground_and_never_over_a_fence() -> void:
	# A road drawn along the north edge of a park, 0.3 m inside it, with a junction where another road ends on it.
	# A street that comes to the road 15 m beside that junction is bent to end on it: the park's edge under the
	# road is no bar. A fence across the way is.
	var main := _straight(Vector2.ZERO, 90.0)
	var edge_road := PackedVector2Array([Vector2(-400.0, 200.3), Vector2(400.0, 200.3)])
	var seeds: Array[PackedVector2Array] = [main, edge_road]
	for fenced: bool in [false, true]:
		var ground := _ground([_box(Vector2.ZERO, Vector2(800.0, 600.0))], seeds, _field(90.0, 1.0, seeds))
		ground.keep_out = [_box(Vector2(0.0, 300.0), Vector2(900.0, 200.0))]
		if fenced:
			ground.keep_out.append(PackedVector2Array([Vector2(-50.0, 180.0), Vector2(50.0, 180.0)]))
		var laying := MapStreetLaying.new(ground)
		laying._add_join(1, 400.0, Vector2(0.0, 200.3), 3)
		var half := MapStreetLaying.Half.new()
		half.add(Vector2(15.0, 0.0), 0.0)
		for step in range(1, 21):
			half.add(Vector2(15.0, step * 10.0), step * 10.0)
		var met := {"how": MapStreetLaying.ENDS, "line": 1, "m": 400.0, "at": Vector2(0.0, 200.3), "own_m": 200.3}
		assert_eq(laying._bend(half, met, 200.3, 0.0, Vector2.DOWN), not fenced, "whether it is bent to the junction, with a fence across: %s" % fenced)

func test_a_street_around_a_round_hill_neither_crosses_itself_nor_runs_beside_itself() -> void:
	# A cone that falls by 18 % all round, where streets follow the hillside in rings, and one road that comes up it
	# from the east and stops short of the top. A street set out from the road goes round the hill both ways.
	for pct: float in [18.0, 15.0, 22.0]:
		var what := "a cone of %s %%" % pct
		var road := PackedVector2Array([Vector2(700.0, 0.0), Vector2(90.0, 0.0)])
		var seeds: Array[PackedVector2Array] = [road]
		var field := MapStreetField.new()
		field.hill_weight = 3.0
		field.add_road(road)
		field.heights = _heights(func(p: Vector2) -> float: return RIVER_LEVEL + 800.0 - 2.0 * pct / 100.0 * p.length())
		assert_almost_eq(field.height_at(Vector2(100.0, 0.0)) - field.height_at(Vector2(200.0, 0.0)), pct, 1.0, "the cone is as steep as asked")
		var streets := MapStreets.lay(_ground([_box(Vector2.ZERO, Vector2(900.0, 800.0))], seeds, field))
		var rules := Rules.new(streets, seeds)
		assert_eq(rules.itself().size(), 0, "%s: %s" % [what, ", ".join(rules.itself().slice(0, 4))])
		assert_eq(rules.faults().size(), 0, "%s: %s" % [what, ", ".join(rules.faults().slice(0, 4))])
		var longest := 0.0
		for line in streets:
			longest = maxf(longest, MapGeo.polyline_length(line))
		assert_gt(longest, 400.0, "%s: a street goes a long way round the hill" % what)

func test_thirty_random_grounds_keep_every_rule() -> void:
	# The same thirty every time, about 5 s. The scratch run for the report goes on to four hundred.
	var rng := RandomNumberGenerator.new()
	rng.seed = 6
	var laid := 0
	for n in 30:
		var ground := _random_ground(rng)
		var streets := MapStreets.lay(ground)
		laid += streets.size()
		var found := Rules.new(streets, ground.seeds, ground.keep_out).faults()
		assert_eq(found.size(), 0, "ground %d: %s" % [n, ", ".join(found.slice(0, 4))])
	assert_gt(laid, 900, "the grounds are filled")

func test_no_street_code_asks_the_engine_whether_a_point_is_in_a_ring() -> void:
	# The engine's own test gives wrong answers on the long rings of the real map; MapGeo's is the one to use.
	var name := "Geometry2D." + "is_point_in_polygon"
	for path: String in ["res://src/map/map_streets.gd", "res://src/map/map_street_laying.gd", "res://src/map/map_street_field.gd",
			"res://test/helpers/street_rules.gd", "res://test/unit/test_map_streets.gd"]:
		assert_false(FileAccess.get_file_as_string(path).contains(name), "%s uses %s" % [path, name])

func test_the_rules_find_a_free_end_that_stops_just_short_of_a_line_ahead() -> void:
	var road := _straight(Vector2.ZERO, 90.0)
	var other := _straight(Vector2(0.0, -200.0), 90.0)
	var short: Array[PackedVector2Array] = [PackedVector2Array([Vector2(50.0, -200.0), Vector2(50.0, -9.0)])]
	var faults := Rules.new(short, [road, other]).stopped_short()
	assert_eq(faults.size(), 1, "9 m short of the road")
	assert_string_contains(faults[0] if faults.size() == 1 else "", "stops 9.0 m short of seed 0")
	var far: Array[PackedVector2Array] = [PackedVector2Array([Vector2(50.0, -200.0), Vector2(50.0, -26.0)])]
	assert_eq(Rules.new(far, [road, other]).stopped_short().size(), 0, "26 m short is a free end like any other")
	var fence: Array[PackedVector2Array] = [_straight(Vector2(0.0, -4.0), 90.0)]
	assert_eq(Rules.new(short, [road, other], fence).stopped_short().size(), 0, "what must be kept out of lies between")
	var park: Array[PackedVector2Array] = [_box(Vector2(0.0, 53.0), Vector2(400.0, 100.0))]
	assert_eq(Rules.new(short, [road, other], park).stopped_short().size(), 1, "a ground beyond the road is no reason to stop short of it")
	park = [_box(Vector2(0.0, 48.0), Vector2(400.0, 100.0))]
	assert_eq(Rules.new(short, [road, other], park).stopped_short().size(), 1, "nor is a ground whose edge lies 2 m before the road")
	park = [_box(Vector2(0.0, 44.0), Vector2(400.0, 100.0))]
	assert_eq(Rules.new(short, [road, other], park).stopped_short().size(), 0, "a road 6 m inside a ground is out of reach")

func test_the_rules_take_a_jog_in_a_road_for_no_line_to_run_beside() -> void:
	# A road drawn by hand, west to east, with a jog of 8 m to the north in it. A street that leaves it northwards
	# 12 m east of the jog goes the jog's way for 60 m, and runs beside nothing.
	var road := PackedVector2Array([Vector2(-300.0, 0.0), Vector2(0.0, 0.0), Vector2(0.0, -8.0), Vector2(300.0, -8.0)])
	var north: Array[PackedVector2Array] = [PackedVector2Array([Vector2(12.0, -8.0), Vector2(12.0, -68.0)])]
	assert_eq(Rules.new(north, [road]).beside().size(), 0, ", ".join(Rules.new(north, [road]).beside()))
	# A street that goes the road's own way 20 m from it for 60 m does run beside it, jog or none.
	var along: Array[PackedVector2Array] = [PackedVector2Array([Vector2(100.0, -8.0), Vector2(100.0, -28.0), Vector2(160.0, -28.0)])]
	assert_eq(Rules.new(along, [road]).beside().size(), 1, ", ".join(Rules.new(along, [road]).beside()))
	# Between two streets the direction is taken as it is: a street beside a short piece of another is found.
	var first := PackedVector2Array([Vector2(50.0, -8.0), Vector2(50.0, -100.0), Vector2(110.0, -100.0), Vector2(110.0, -200.0)])
	var second := PackedVector2Array([Vector2(50.0, -80.0), Vector2(110.0, -80.0)])
	var pair: Array[PackedVector2Array] = [first, second]
	assert_eq(Rules.new(pair, [road]).beside().size(), 2, "each of the two is found beside the other")

func _one(points: Array) -> Array[PackedVector2Array]:
	return [PackedVector2Array(points)]

func test_the_rules_find_junctions_too_near_each_other_short_free_ends_and_loose_streets() -> void:
	var road := _straight(Vector2.ZERO, 90.0)
	var near: Array[PackedVector2Array] = [
		PackedVector2Array([Vector2(0.0, 0.0), Vector2(0.0, -100.0)]),
		PackedVector2Array([Vector2(20.0, 0.0), Vector2(20.0, 100.0)]),
	]
	var found := Rules.new(near, [road]).close_junctions()
	assert_eq(found.size(), 1, ", ".join(found))
	assert_string_contains(found[0] if found.size() == 1 else "", "seed 0 has junctions 20.0 m apart")
	near[1] = PackedVector2Array([Vector2(26.0, 0.0), Vector2(26.0, 100.0)])
	assert_eq(Rules.new(near, [road]).close_junctions().size(), 0, "26 m apart is far enough")
	# A street that crosses the road and stops 30 m beyond it.
	found = Rules.new(_one([Vector2(0.0, -100.0), Vector2(0.0, 30.0)]), [road]).short_ends()
	assert_eq(found.size(), 1, ", ".join(found))
	assert_string_contains(found[0] if found.size() == 1 else "", "street 0 has a free end 30.0 m from its last junction")
	assert_eq(Rules.new(_one([Vector2(0.0, -100.0), Vector2(0.0, 41.0)]), [road]).short_ends().size(), 0, "41 m is long enough")
	# A street that touches nothing, and one that hangs on it.
	var apart: Array[PackedVector2Array] = [
		PackedVector2Array([Vector2(0.0, -200.0), Vector2(200.0, -200.0)]),
		PackedVector2Array([Vector2(100.0, -200.0), Vector2(100.0, -300.0)]),
		PackedVector2Array([Vector2(-100.0, 0.0), Vector2(-100.0, -100.0)]),
	]
	found = Rules.new(apart, [road]).loose()
	assert_eq(found.size(), 2, ", ".join(found))
	assert_string_contains(found[0] if found.size() == 2 else "", "street 0 cannot be reached from a seed")

func test_the_rules_find_a_street_that_crosses_or_enters_what_it_must_keep_out_of() -> void:
	var road := _straight(Vector2.ZERO, 90.0)
	var street := _one([Vector2(0.0, 0.0), Vector2(0.0, -100.0)])
	var fence: Array[PackedVector2Array] = [_straight(Vector2(0.0, -50.0), 90.0, 200.0)]
	var found := Rules.new(street, [road], fence).kept_out()
	assert_eq(found.size(), 1, ", ".join(found))
	assert_string_contains(found[0] if found.size() == 1 else "", "street 0 crosses line 0 that it must keep out of")
	assert_string_contains(", ".join(Rules.new(street, [road], fence).faults()), "crosses line 0")
	fence = [_straight(Vector2(0.0, -110.0), 90.0, 200.0)]
	assert_eq(Rules.new(street, [road], fence).kept_out().size(), 0, "the line lies beyond the street's end")
	# A closed ring: 4 m in is the road along its edge, 5 m in is not.
	var park: Array[PackedVector2Array] = [_box(Vector2(0.0, -196.0), Vector2(200.0, 200.0))]
	assert_eq(Rules.new(street, [road], park).kept_out().size(), 0, "4 m inside the ring's edge")
	park = [_box(Vector2(0.0, -195.0), Vector2(200.0, 200.0))]
	found = Rules.new(street, [road], park).kept_out()
	assert_eq(found.size(), 1, ", ".join(found))
	assert_string_contains(found[0] if found.size() == 1 else "", "street 0 is 5.0 m inside ring 0")

func test_the_rules_find_a_street_that_crosses_itself_runs_beside_itself_or_is_no_line() -> void:
	var road := _straight(Vector2.ZERO, 90.0)
	var loop := _one([Vector2(0.0, 0.0), Vector2(0.0, -200.0), Vector2(100.0, -200.0), Vector2(100.0, -100.0), Vector2(-100.0, -100.0)])
	var found := Rules.new(loop, [road]).itself()
	assert_eq(found.size(), 1, ", ".join(found))
	assert_string_contains(found[0] if found.size() == 1 else "", "street 0 crosses itself at 100 and 500 m")
	assert_string_contains(", ".join(Rules.new(loop, [road]).faults()), "crosses itself")
	# A hairpin: out for 150 m and back 20 m beside itself.
	var hairpin := _one([Vector2(0.0, 0.0), Vector2(0.0, -150.0), Vector2(20.0, -150.0), Vector2(20.0, -40.0)])
	found = Rules.new(hairpin, [road]).itself()
	assert_eq(found.size(), 1, ", ".join(found))
	assert_string_contains(found[0] if found.size() == 1 else "", "street 0 runs beside itself")
	# A corner of 90 degrees, and a wide turn back 60 m away, are neither.
	assert_eq(Rules.new(_one([Vector2(0.0, 0.0), Vector2(0.0, -150.0), Vector2(150.0, -150.0)]), [road]).itself().size(), 0)
	assert_eq(Rules.new(_one([Vector2(0.0, 0.0), Vector2(0.0, -150.0), Vector2(60.0, -150.0), Vector2(60.0, -40.0)]), [road]).itself().size(), 0)
	# A street of one point, of none, and of two points at one place.
	var broken: Array[PackedVector2Array] = [PackedVector2Array([Vector2(5.0, 5.0)]), PackedVector2Array(), PackedVector2Array([Vector2(9.0, 0.0), Vector2(9.0, 0.0)])]
	found = Rules.new(broken, [road]).faults()
	assert_eq(found.size(), 3, ", ".join(found))
	assert_string_contains(found[0] if found.size() == 3 else "", "street 0 is no line: 1 points")

func test_the_rules_measure_a_run_beside_lines_that_continue_each_other_as_one() -> void:
	# A road in two entries that meet end to end at x = 0. A street 20 m beside it, 30 m along each: 60 m in all.
	var west := PackedVector2Array([Vector2(-300.0, 0.0), Vector2(0.0, 0.0)])
	var east := PackedVector2Array([Vector2(0.0, 0.0), Vector2(300.0, 0.0)])
	var cross := PackedVector2Array([Vector2(-22.0, -200.0), Vector2(-22.0, 200.0)])
	var street := _one([Vector2(-22.0, -25.0), Vector2(38.0, -25.0)])
	var found := Rules.new(street, [west, east, cross]).beside()
	assert_eq(found.size(), 1, ", ".join(found))
	assert_string_contains(found[0] if found.size() == 1 else "", "street 0 runs beside seed 0 for")
	# Two roads that do not meet end to end are two lines: under 40 m beside each is no fault.
	east = PackedVector2Array([Vector2(0.0, 10.0), Vector2(300.0, 10.0)])
	found = Rules.new(street, [west, east, cross]).beside()
	assert_eq(found.size(), 0, ", ".join(found))
	# Nor are two that meet end to end at a right angle.
	east = PackedVector2Array([Vector2(0.0, 0.0), Vector2(0.0, 300.0)])
	found = Rules.new(street, [west, east, cross]).beside()
	assert_eq(found.size(), 0, ", ".join(found))

func test_the_rules_find_a_street_that_comes_back_beside_the_street_it_carries_on() -> void:
	# Street 0 leaves the road northwards for 150 m. Street 1 carries it on for 30 m, turns, and comes back south
	# 20 m beside it for 100 m.
	var road := _straight(Vector2.ZERO, 90.0)
	var pair: Array[PackedVector2Array] = [
		PackedVector2Array([Vector2(0.0, 0.0), Vector2(0.0, -150.0)]),
		PackedVector2Array([Vector2(0.0, -150.0), Vector2(0.0, -180.0), Vector2(20.0, -180.0), Vector2(20.0, -80.0)]),
	]
	var found := Rules.new(pair, [road]).beside()
	assert_gt(found.size(), 0, "the two run beside each other")
	assert_string_contains(", ".join(found), "street 1 runs beside street 0")
	# Carried straight on, with a cross street where the two meet, neither runs beside the other.
	pair[1] = PackedVector2Array([Vector2(0.0, -150.0), Vector2(0.0, -300.0)])
	found = Rules.new(pair, [road]).beside()
	assert_eq(found.size(), 0, ", ".join(found))

func test_the_rules_find_two_free_ends_a_few_metres_apart() -> void:
	var road := _straight(Vector2.ZERO, 90.0)
	var other := _straight(Vector2(0.0, -200.0), 90.0)
	# Two dead ends side by side, 10 m apart, neither ahead of the other.
	var pair: Array[PackedVector2Array] = [
		PackedVector2Array([Vector2(50.0, -200.0), Vector2(50.0, -110.0)]),
		PackedVector2Array([Vector2(60.0, 0.0), Vector2(60.0, -108.0)]),
	]
	var faults := Rules.new(pair, [road, other]).stopped_short()
	assert_eq(faults.size(), 1, ", ".join(faults))
	assert_string_contains(faults[0] if faults.size() == 1 else "", "street 0 stops 10.2 m from the free end of street 1")
	var fence: Array[PackedVector2Array] = [PackedVector2Array([Vector2(55.0, -150.0), Vector2(55.0, -50.0)])]
	assert_eq(Rules.new(pair, [road, other], fence).stopped_short().size(), 0, "what must be kept out of lies between")
	pair[1] = PackedVector2Array([Vector2(60.0, 0.0), Vector2(60.0, -80.0)])
	assert_eq(Rules.new(pair, [road, other]).stopped_short().size(), 0, "30 m apart they are two dead ends")

func test_a_street_ends_on_a_road_that_has_a_ground_right_behind_it() -> void:
	# A park lies along the far side of the southern road, 3 m from its line. Streets keep 8 m from the park, and
	# still end on the road and not 5 m short of it. A fence 6 m before the northern road does stop them.
	# A park whose edge is drawn up to 4 m on the near side of the road is the same: the road runs along its edge.
	for behind: float in [3.0, 1.0, 7.0, -0.8, -3.5]:
		var what := "a park %s m behind the road" % behind
		var main := _straight(Vector2.ZERO, 90.0)
		var south := _straight(Vector2(0.0, 215.0), 90.0)
		var north := _straight(Vector2(0.0, -215.0), 90.0)
		var park := _box(Vector2(0.0, 215.0 + behind + 100.0), Vector2(1200.0, 200.0))
		var fence := _straight(Vector2(0.0, -209.0), 90.0, 1200.0)
		var seeds: Array[PackedVector2Array] = [main, south, north]
		var outline := _box(Vector2.ZERO, Vector2(800.0, 600.0))
		var ground := _ground([outline], seeds, _field(90.0, 1.0, seeds))
		ground.keep_out = [park, fence]
		var streets := MapStreets.lay(ground)
		var rules := Rules.new(streets, seeds, ground.keep_out)
		assert_eq(rules.faults().size(), 0, "%s: %s" % [what, ", ".join(rules.faults().slice(0, 5))])
		assert_gt(rules.junctions[1].size(), 6, "%s: the cross streets end on the southern road" % what)
		var through := 0
		var stopped := 0
		for line in streets:
			for i in range(1, line.size()):
				if Geometry2D.segment_intersects_segment(line[i - 1], line[i], fence[0], fence[1]) != null:
					through += 1
			if absf(line[0].y + 201.0) < 1.0 or absf(line[line.size() - 1].y + 201.0) < 1.0:
				stopped += 1
		assert_eq(through, 0, "%s: none goes through the fence to the northern road" % what)
		assert_gt(stopped, 6, "%s: the cross streets stop 8 m before the fence, as free ends" % what)

func test_a_street_has_a_point_wherever_it_meets_another_and_ends_on_what_it_meets() -> void:
	var seeds: Array[PackedVector2Array] = [_bent(30.0)]
	var streets := MapStreets.lay(_ground([_box(Vector2.ZERO, Vector2(900.0, 800.0))], seeds, _field(70.0, 0.8, seeds)))
	var rules := Rules.new(streets, seeds)
	var without := 0
	var junctions := 0
	for i in streets.size():
		var along := PackedFloat32Array([0.0])
		for k in range(1, streets[i].size()):
			along.append(along[k - 1] + streets[i][k - 1].distance_to(streets[i][k]))
		for metres in rules.junctions[seeds.size() + i]:
			junctions += 1
			var nearest := INF
			for at in along:
				nearest = minf(nearest, absf(at - metres))
			without += 1 if nearest > 0.01 else 0
	assert_gt(junctions, 100)
	assert_eq(without, 0, "junctions of a street that are not at one of its points")

func test_a_road_just_outside_the_ground_still_has_streets_set_out_from_it() -> void:
	# The outline's northern edge is 6 m south of the road, as where two outlines do not quite meet on a road.
	var main := _straight(Vector2(0.0, -306.0), 90.0)
	var outline := _box(Vector2.ZERO, Vector2(800.0, 600.0))
	var streets := MapStreets.lay(_ground([outline], [main], _field(90.0, 1.0, [main])))
	var rules := _assert_no_faults(streets, [main], "a road 6 m outside")
	assert_gt(rules.junctions[0].size(), 5, "cross streets start on the road")
	assert_gt(_length(streets), 0.8 * _whole(800.0 * 600.0, FULL))
	_assert_inside(streets, [outline], "a road 6 m outside")

func test_ground_with_no_seed_in_reach_gets_no_streets() -> void:
	var far := _straight(Vector2(0.0, -2000.0), 90.0)
	assert_eq(MapStreets.lay(_ground([_box(Vector2.ZERO, Vector2(800.0, 600.0))], [far], _field(90.0, 1.0, [far]))).size(), 0)
	assert_eq(MapStreets.lay(_ground([_box(Vector2.ZERO, Vector2(800.0, 600.0))], [], _field(90.0, 1.0, []))).size(), 0)

func test_the_same_ground_laid_twice_gives_the_same_streets() -> void:
	var heights := _hillside(14.0, 20.0)
	var laid: Array = []
	for time in 2:
		var seeds: Array[PackedVector2Array] = [_bent(30.0), _straight(Vector2(200.0, 0.0), 10.0)]
		var made := _two_fields(40.0, 0.0, seeds)
		made["field"].heights = heights
		laid.append(MapStreets.lay(_ground([made["west"], made["east"]], seeds, made["field"])))
	assert_gt(laid[0].size(), 20)
	assert_eq(laid[0], laid[1])

func test_a_square_kilometre_is_laid_in_a_few_seconds() -> void:
	var seeds: Array[PackedVector2Array] = [_bent(20.0), _straight(Vector2(100.0, 0.0), 5.0)]
	var field := _field(80.0, 0.7, seeds)
	field.heights = _hillside(6.0, 40.0)
	var started := Time.get_ticks_msec()
	var streets := MapStreets.lay(_ground([_box(Vector2.ZERO, Vector2(1000.0, 1000.0))], seeds, field))
	var seconds := (Time.get_ticks_msec() - started) / 1000.0
	gut.p("a square kilometre: %d streets, %.0f m, %.2f s" % [streets.size(), _length(streets), seconds])
	assert_gt(_length(streets), 0.6 * _whole(1000.0 * 1000.0, FULL))
	assert_lt(seconds, 6.0, "the city is 16 of these, and the whole map may take 120 s")
