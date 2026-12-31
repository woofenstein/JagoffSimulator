extends "res://test/helpers/real_map_test.gd"
## Side streets: which way they run at a place, and how they are laid into a piece of ground. The ground is made up
## in the test, about an origin at 40 N, 80 W where the warp changes nothing. Then the layer of the real map, which
## is built once for the script: `_built` has it, and `_probed` is the same map without it.

const MapCli := preload("res://src/tools/map_cli.gd")
const Rules := preload("res://test/helpers/street_rules.gd")
const SMALL := "res://test/fixtures/map_small"
const LAT := 40.0
const LON := -80.0
const RIVER_LEVEL := 216.0
const FULL := Vector2(100.0, 70.0)

func before_all() -> void:
	_built = MapBuild.build(DIR, true, true)
	_probed = MapBuild.build(DIR)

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

func _laid_on(outlines: Array[PackedVector2Array], seeds: Array[PackedVector2Array], field: MapStreetField, block: Vector2 = FULL) -> MapStreets.Ground:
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

func _assert_no_faults(streets: Array[PackedVector2Array], seeds: Array[PackedVector2Array], what: String, keep_out: Array[PackedVector2Array] = [],
		clear_of: PackedFloat32Array = PackedFloat32Array(), kept: Dictionary = {}) -> Rules:
	var rules := Rules.new(streets, seeds, keep_out, clear_of)
	rules.kept = kept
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
		var streets := MapStreets.lay(_laid_on([outline], [main], field))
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
	var by_hand := MapStreetField.make(_small(func(files: Dictionary) -> void: files["areas"][1]["streets"] = {"bearing_deg": 48.0, "why": "It is tried here."}))
	var map := _small(func(files: Dictionary) -> void: files["areas"][3]["streets"] = {"bearing_deg": 48.0, "why": "It is tried here."})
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
	var same := MapStreetField.make(_small(func(files: Dictionary) -> void: files["areas"][1]["streets"] = {"bearing_deg": 70.0, "why": "It is tried here."}))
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
	var map := _small(func(files: Dictionary) -> void: files["areas"][1]["streets"] = {"block_m": [130.0, 90.0], "why": "It is tried here."})
	assert_eq(MapStreets.block_of(map.data.areas[0]), Vector2(100.0, 70.0), "full")
	assert_eq(MapStreets.block_of(map.data.areas[2]), Vector2(120.0, 80.0), "recognizable")
	assert_eq(MapStreets.block_of(map.data.areas[3]), Vector2(140.0, 100.0), "suburb")
	assert_eq(MapStreets.block_of(map.data.areas[1]), Vector2(130.0, 90.0), "given by hand")

# --- Laying ---

## The streets of a level box of 800 by 600 m with one straight main street through its middle on the bearing.
func _laid_on_the_level(bearing_deg: float, block: Vector2) -> Dictionary:
	var main := _straight(Vector2.ZERO, bearing_deg)
	var outline := _box(Vector2.ZERO, Vector2(800.0, 600.0))
	var streets := MapStreets.lay(_laid_on([outline], [main], _field(bearing_deg, 1.0, [main]), block))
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
		var streets := MapStreets.lay(_laid_on([outline], [main], field))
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
	var streets := MapStreets.lay(_laid_on([_box(Vector2.ZERO, Vector2(800.0, 600.0))], [main], field))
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
			var streets := MapStreets.lay(_laid_on([outline], [main], _field(bearing, 0.8, [main])))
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
		var streets := MapStreets.lay(_laid_on([outline], [main], _field(90.0, 0.8, [main])))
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
		var streets := MapStreets.lay(_laid_on([outline], seeds, _field(90.0, 0.8, seeds)))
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
			var streets := MapStreets.lay(_laid_on(outlines, seeds, made["field"]))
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
				var west := MapStreets.lay(_laid_on([made["west"]], seeds, made["field"]))
				# The second ground is laid knowing the streets of the first, as it knows the roads.
				var east := MapStreets.lay(_laid_on([made["east"]], seeds + west, made["field"]))
				_assert_no_faults(west + east, seeds, what)
				_assert_inside(west, [made["west"]], what + ", the western ground")
				_assert_inside(east, [made["east"]], what + ", the eastern ground")
				assert_gt(_length(west), 0.6 * _whole(500.0 * 700.0, FULL), "%s: the western ground is filled" % what)
				assert_gt(_length(east), 0.5 * _whole(500.0 * 700.0, FULL), "%s: the eastern ground is filled" % what)

func test_a_street_that_ends_at_the_edge_is_carried_on_in_the_ground_laid_next() -> void:
	var seeds := _mains(1)
	var made := _two_fields(0.0, 0.0, seeds)
	var west := MapStreets.lay(_laid_on([made["west"]], seeds, made["field"]))
	var east := MapStreets.lay(_laid_on([made["east"]], seeds + west, made["field"]))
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
		var ground := _laid_on([_box(Vector2(0.0, -100.0), Vector2(800.0, 600.0))], seeds, _field(90.0, 1.0, seeds))
		ground.keep_out.assign(cases[what][0])
		var streets := MapStreets.lay(ground)
		var found := Rules.new(streets, seeds, ground.keep_out).kept_out()
		assert_eq(found.size(), 0, "%s: %s" % [what, ", ".join(found.slice(0, 3))])
		assert_gt(_length(streets), 2000.0, "%s: streets are laid all the same" % what)

func test_a_street_that_comes_slantwise_to_a_line_to_keep_out_of_ends_clear_of_it() -> void:
	# A road with the ground north of it, and through the ground a parkway that the cross streets come to at
	# six degrees: 8 m short of it along their way they would be under a metre from it.
	var main := _line([Vector2(0, 0), Vector2(600, 0)])
	var parkway := _line([Vector2(-50, -65), Vector2(650, -135)])
	var ground := _laid_on([_line([Vector2(0, -300), Vector2(600, -300), Vector2(600, 10), Vector2(0, 10), Vector2(0, -300)])], [main], _field(90.0, 1.0, [main]))
	ground.keep_out = [parkway]
	var streets := MapStreets.lay(ground)
	assert_gt(streets.size(), 3, "streets are laid")
	_assert_no_faults(streets, [main], "by a slanting parkway", ground.keep_out)
	var least := INF
	for line in streets:
		for p in MapGeo.resample(line, 2.0):
			least = minf(least, MapGeo.distance_to_polyline(p, parkway))
		least = minf(least, MapGeo.distance_to_polyline(line[line.size() - 1], parkway))
	assert_gt(least, MapStreetLaying.KEEP_CLEAR_M / 2.0 - 0.1, "no street comes nearer the parkway than half of what it keeps clear along its way")

func test_streets_keep_out_of_what_they_must_keep_out_of() -> void:
	var main := _straight(Vector2.ZERO, 90.0)
	var park := _box(Vector2(150.0, -180.0), Vector2(260.0, 170.0))
	var parkway := PackedVector2Array([Vector2(-420.0, 330.0), Vector2(-100.0, 120.0), Vector2(420.0, 160.0)])
	var ground := _laid_on([_box(Vector2.ZERO, Vector2(800.0, 600.0))], [main], _field(90.0, 1.0, [main]))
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
	var laying := MapStreetLaying.new(_laid_on([_box(Vector2.ZERO, Vector2(800.0, 600.0))], seeds, _field(90.0, 1.0, seeds)))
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
		var streets := MapStreets.lay(_laid_on([_box(Vector2.ZERO, Vector2(800.0, 600.0))], seeds, _field(90.0, 1.0, seeds)))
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
	var laying := MapStreetLaying.new(_laid_on([_box(Vector2.ZERO, Vector2(800.0, 600.0))], seeds, _field(90.0, 1.0, seeds)))
	assert_eq(laying.free[3] & 2, 0, "the short road's east end is no free end")
	var on_third := false
	for at in laying.join_at[2]:
		on_third = on_third or at.distance_to(Vector2(20.0, -100.0)) < 0.01
	assert_true(on_third, "the third road has a junction where the short road ends beside it")
	# And an end just past the road it did cross is a free end still.
	seeds = [main, PackedVector2Array([Vector2(0.0, 200.0), Vector2(0.0, -12.0)])]
	laying = MapStreetLaying.new(_laid_on([_box(Vector2.ZERO, Vector2(800.0, 600.0))], seeds, _field(90.0, 1.0, seeds)))
	assert_eq(laying.free[1] & 2, 2, "an end 12 m past the road it crossed meets nothing more")
	assert_eq(laying.join_m[0].size(), 1, "and the main road has the one junction")

func test_no_street_is_bent_to_a_junction_of_roads_that_has_another_just_past_it() -> void:
	# A road leaves the main road southward, and a third leaves that one 11 m on, as Second Avenue and Route 885 meet
	# Hazelwood Avenue. The streets that come south from a road above are bent to no junction of the main road's there:
	# the road southward would have a street's junction 11 m from the next.
	for shift: float in [0.0, 15.0, 30.0, 45.0, 60.0, 75.0]:
		var main := _straight(Vector2.ZERO, 90.0)
		var south := PackedVector2Array([Vector2.ZERO, Vector2(0.0, 290.0)])
		var third := PackedVector2Array([Vector2(0.0, 11.0), Vector2(390.0, 200.0)])
		var above := PackedVector2Array([Vector2(-390.0 + shift, -160.0), Vector2(390.0, -160.0)])
		var seeds: Array[PackedVector2Array] = [main, south, third, above]
		var streets := MapStreets.lay(_laid_on([_box(Vector2.ZERO, Vector2(800.0, 600.0))], seeds, _field(90.0, 1.0, seeds)))
		_assert_no_faults(streets, seeds, "the road above starts %s m on" % shift)
		assert_gt(streets.size(), 4, "and streets are laid")

func test_no_path_that_comes_beside_a_road_ends_on_a_junction_of_it_that_has_another_just_past_it() -> void:
	# Two roads meet the main road 11 m apart, one from each side, and each ends there. A path that comes beside a road
	# may end on it a little ahead, but on neither of these junctions, nor on the end of a road that is one.
	var main := PackedVector2Array([Vector2(-600.0, 0.0), Vector2(600.0, 0.0)])
	var north := PackedVector2Array([Vector2(0.0, -290.0), Vector2.ZERO])
	var south := PackedVector2Array([Vector2(11.0, 0.0), Vector2(200.0, 290.0)])
	var seeds: Array[PackedVector2Array] = [main, north, south]
	var ground := _laid_on([_box(Vector2.ZERO, Vector2(800.0, 600.0))], seeds, _field(20.0, 1.0, seeds), Vector2(60.0, 60.0))
	ground.most_pct = 15.0
	ground.slants = true
	var paths := MapStreets.lay(ground)
	assert_gt(paths.size(), 4, "and paths are laid")
	assert_eq(", ".join(Rules.new(paths, seeds).close_junctions()), "")

func test_a_half_that_came_to_nothing_does_not_stop_the_half_that_grows_the_other_way() -> void:
	var main := _straight(Vector2.ZERO, 90.0)
	var seeds: Array[PackedVector2Array] = [main]
	var laying := MapStreetLaying.new(_laid_on([_box(Vector2.ZERO, Vector2(800.0, 600.0))], seeds, _field(90.0, 1.0, seeds)))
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
		var ground := _laid_on([_box(Vector2.ZERO, Vector2(800.0, 600.0))], seeds, _field(90.0, 1.0, seeds))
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
		var streets := MapStreets.lay(_laid_on([_box(Vector2.ZERO, Vector2(900.0, 800.0))], seeds, field))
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

func test_the_rules_let_a_kept_street_run_beside_a_line_down_to_the_distance_it_has() -> void:
	var road := _one([Vector2(0, 0), Vector2(500, 0)])
	for case: Array in [[20.0, {}, 1], [20.0, {0: road}, 0], [12.0, {0: road}, 1]]:
		var rules := Rules.new(_one([Vector2(50, case[0]), Vector2(450, case[0])]), road)
		rules.kept = case[1]
		assert_eq(rules.beside().size(), case[2], "%.0f m from the road, kept %s" % [case[0], case[1]])
	# From the line it is kept beside and from no other: a street 20 m to its other side is found, from both.
	var pair: Array[PackedVector2Array] = [PackedVector2Array([Vector2(50, 20), Vector2(450, 20)]), PackedVector2Array([Vector2(50, 40), Vector2(450, 40)])]
	var rules := Rules.new(pair, road)
	rules.kept = {0: road}
	assert_eq(rules.beside().size(), 2, "the street that comes near a kept one: %s" % ", ".join(rules.beside()))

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

func test_the_rules_find_a_street_that_comes_nearer_a_line_than_it_must_keep_from_it() -> void:
	var road := _straight(Vector2.ZERO, 90.0)
	var parkway: Array[PackedVector2Array] = [_straight(Vector2(0.0, -105.0), 90.0, 200.0)]
	var street := _one([Vector2(0.0, 0.0), Vector2(0.0, -100.0)])
	assert_eq(Rules.new(street, [road], parkway).kept_out().size(), 0, "5 m short of a line that it must only keep out of")
	var found := Rules.new(street, [road], parkway, PackedFloat32Array([12.0])).kept_out()
	assert_eq(found.size(), 1, ", ".join(found))
	assert_string_contains(found[0] if found.size() == 1 else "", "street 0 is 5.0 m from line 0, and must keep 12 m from it")
	assert_eq(Rules.new(_one([Vector2(0.0, 0.0), Vector2(0.0, -93.0)]), [road], parkway, PackedFloat32Array([12.0])).kept_out().size(), 0, "12 m short of it")
	# One that runs along it, and comes too near in its middle alone.
	var along := _one([Vector2(-80.0, 0.0), Vector2(-80.0, -90.0), Vector2(0.0, -97.0), Vector2(80.0, -90.0), Vector2(80.0, 0.0)])
	found = Rules.new(along, [road], parkway, PackedFloat32Array([12.0])).kept_out()
	assert_eq(found.size(), 1, ", ".join(found))
	assert_eq(Rules.new(along, [road], parkway, PackedFloat32Array([7.0])).kept_out().size(), 0, "it keeps 8 m")

func test_the_rules_find_a_street_that_goes_through_a_ring_however_thin_and_none_in_a_road_along_its_edge() -> void:
	var road := _straight(Vector2.ZERO, 90.0)
	var street := _one([Vector2(0.0, 0.0), Vector2(0.0, -100.0)])
	# A ground 8 m deep across the street: no place in it is more than 4 m from its edge.
	var strip: Array[PackedVector2Array] = [_box(Vector2(0.0, -50.0), Vector2(200.0, 8.0))]
	var found := Rules.new(street, [road], strip).kept_out()
	assert_eq(found.size(), 1, ", ".join(found))
	assert_string_contains(found[0] if found.size() == 1 else "", "street 0 goes through ring 0 that it must keep out of, 8.0 m of it")
	# A street that ends in it, on the road along its edge, goes in and does not come out.
	assert_eq(Rules.new(_one([Vector2(0.0, 0.0), Vector2(0.0, -49.0)]), [road], strip).kept_out().size(), 0, "it ends 3 m inside")
	# One that lies along the edge, 3 m inside it, comes out by the edge it went in by, and one across a corner by the next.
	var park: Array[PackedVector2Array] = [_box(Vector2(0.0, -150.0), Vector2(200.0, 200.0))]
	assert_eq(Rules.new(_one([Vector2(-150.0, 0.0), Vector2(-50.0, -53.0), Vector2(50.0, -53.0), Vector2(150.0, 0.0)]), [road], park).kept_out().size(), 0, "along the edge")
	assert_eq(Rules.new(_one([Vector2(-140.0, -102.0), Vector2(-56.0, -4.0)]), [road], park).kept_out().size(), 0, "across the corner, 2 m in")

func test_the_rules_find_a_hook_a_fold_and_a_hairpin_and_take_a_jog_and_a_turn_at_a_junction_for_none() -> void:
	var road := _straight(Vector2.ZERO, 90.0)
	var cases := {
		# what: [the street, how many hooks]
		"a straight street": [[Vector2(0, 0), Vector2(0, -200)], 0],
		"a corner of 90 degrees": [[Vector2(0, 0), Vector2(0, -100), Vector2(100, -100)], 0],
		"a corner of 120 degrees": [[Vector2(0, 0), Vector2(0, -100), Vector2(87, -50)], 1],
		"a hook 12 m from its end": [[Vector2(0, 0), Vector2(0, -100), Vector2(10, -94)], 1],
		"a fold": [[Vector2(0, 0), Vector2(0, -100), Vector2(0, -90), Vector2(40, -90)], 1],
		"a hairpin of two turns of 70 degrees 8 m apart": [[Vector2(0, 0), Vector2(0, -100), Vector2(7.5, -102.7), Vector2(34, -30)], 1],
		"the same turns 12 m apart": [[Vector2(0, 0), Vector2(0, -100), Vector2(11.3, -104.1), Vector2(38, -31)], 0],
		"a jog of 8 m, its turns 104 and 117 degrees": [[Vector2(0, 0), Vector2(0, -100), Vector2(7.8, -98.1), Vector2(5.8, -198)], 0],
		"a jog of 12 m": [[Vector2(0, 0), Vector2(0, -100), Vector2(12, -98), Vector2(12, -200)], 0],
		"a kink of 1.5 m, too small for a jog": [[Vector2(0, 0), Vector2(0, -100), Vector2(1.5, -99.6), Vector2(1.5, -200)], 1],
		"a notch that does not come back to its direction": [[Vector2(0, 0), Vector2(0, -100), Vector2(8, -98), Vector2(60, -160)], 1],
		"a kink of 1.7 m in a line with a point every 7 m": [[Vector2(0, 0), Vector2(0, -93), Vector2(0, -100), Vector2(1.7, -99.7), Vector2(1.7, -107), Vector2(1.7, -114), Vector2(1.7, -200)], 1],
		"a jog of 8 m in a line with a point every 7 m": [[Vector2(0, 0), Vector2(0, -93), Vector2(0, -100), Vector2(7.8, -98.1), Vector2(7.6, -105), Vector2(7.4, -112), Vector2(5.8, -198)], 0],
		"a fold: back 8 m and on again": [[Vector2(0, 0), Vector2(0, -93), Vector2(0, -100), Vector2(1, -92), Vector2(2, -100), Vector2(2, -107), Vector2(2, -200)], 2],
		"turns of 103, 69 and 180 degrees, which come back to the direction": [[Vector2(0, 0), Vector2(0, -100), Vector2(4.6, -98.9), Vector2(4.1, -93.0), Vector2(4.6, -98.9), Vector2(4.6, -200)], 2],
	}
	for what: String in cases:
		var found := Rules.new(_one(cases[what][0]), [road]).hooks()
		assert_eq(found.size(), cases[what][1], "%s: %s" % [what, ", ".join(found)])
	var hooks := Rules.new(_one(cases["a corner of 120 degrees"][0]), [road]).hooks()
	assert_string_contains(hooks[0] if hooks.size() == 1 else "", "street 0 turns 120 degrees in 0.0 m, 100 m along")
	# A sharp turn where another line meets the street is a corner of two streets.
	var cross := _straight(Vector2(0.0, -100.0), 90.0, 300.0)
	assert_eq(Rules.new(_one(cases["a corner of 120 degrees"][0]), [road, cross]).hooks().size(), 0, "at a junction")
	assert_eq(Rules.new(_one(cases["a hook 12 m from its end"][0]), [road, _straight(Vector2(0.0, -50.0), 90.0, 300.0)]).hooks().size(), 1, "50 m from a junction")

func test_the_rules_find_a_street_that_comes_to_the_line_it_meets_by_a_stretch_across() -> void:
	var road := _straight(Vector2.ZERO, 90.0)
	var cases := {
		"straight from the road": [[Vector2(0, 0), Vector2(0, -200)], 0],
		"5 m from the road and then square to that": [[Vector2(0, 0), Vector2(3, -4), Vector2(-157, -124)], 1],
		"21 m at 68 degrees to the rest": [[Vector2(0, 0), Vector2(19.5, -7.9), Vector2(19.5, -200)], 1],
		"a turn of 59 degrees": [[Vector2(0, 0), Vector2(0, -20), Vector2(100, -80)], 0],
		"a corner 30 m from the road": [[Vector2(0, 0), Vector2(0, -30), Vector2(100, -30)], 0],
		"an end that meets nothing": [[Vector2(0, -100), Vector2(5, -100), Vector2(5, -300)], 0],
	}
	for what: String in cases:
		var found := Rules.new(_one(cases[what][0]), [road]).stubs_of(0)
		assert_eq(found.size(), cases[what][1], "%s: %s" % [what, ", ".join(found)])
	var stub := Rules.new(_one(cases["5 m from the road and then square to that"][0]), [road]).stubs_of(0)
	assert_string_contains(stub[0] if stub.size() == 1 else "", "street 0 comes to its start by a stretch of 5.0 m across: it turns 90 degrees there")
	# With another line where it turns, it is a corner of two streets.
	var cross := _straight(Vector2(0.0, -12.0), 90.0, 300.0)
	assert_eq(Rules.new(_one([Vector2(0, 0), Vector2(0, -12), Vector2(100, -12)]), [road, cross]).stubs_of(0).size(), 0, "a corner at a junction")
	assert_eq(Rules.new(_one([Vector2(0, 0), Vector2(0, -20), Vector2(100, -20)]), [road, cross]).stubs_of(0).size(), 0, "a junction between the turn and the end")
	# At the far end of the same line.
	var turned := Rules.new(_one([Vector2(-157, -124), Vector2(3, -4), Vector2(0, 0)]), [road]).stubs_of(0)
	assert_string_contains(turned[0] if turned.size() == 1 else "", "comes to its end by a stretch of 5.0 m across")

func test_the_rules_find_two_points_of_a_street_that_are_under_half_a_metre_apart() -> void:
	var road := _straight(Vector2.ZERO, 90.0)
	var found := Rules.new(_one([Vector2(0, 0), Vector2(0, -100), Vector2(0, -100.4), Vector2(0, -200), Vector2(0.2, -200)]), [road]).crumbs()
	assert_eq(found.size(), 1, ", ".join(found))
	assert_string_contains(found[0] if found.size() == 1 else "", "street 0 has 2 points under 0.5 m from the one before, the first 0.40 m")
	assert_eq(Rules.new(_one([Vector2(0, 0), Vector2(0, -100), Vector2(0, -100.5), Vector2(0, -200)]), [road]).crumbs().size(), 0, "half a metre is enough")
	assert_eq(Rules.new(_one([Vector2(0, 0), Vector2(0, -100), Vector2(0, -100.4)]), [road]).faults().size(), 0, "crumbs and hooks are asked for by themselves")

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
		var ground := _laid_on([outline], seeds, _field(90.0, 1.0, seeds))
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

func test_ground_may_be_filled_only_near_some_lines() -> void:
	# A suburb: streets only within 250 m of its main road, though its outline goes much farther.
	var main := _straight(Vector2.ZERO, 90.0)
	var seeds: Array[PackedVector2Array] = [main]
	var ground := _laid_on([_box(Vector2.ZERO, Vector2(1200.0, 1600.0))], seeds, _field(90.0, 1.0, seeds), Vector2(140.0, 100.0))
	ground.within_of = [main]
	ground.within_m = 250.0
	var streets := MapStreets.lay(ground)
	_assert_no_faults(streets, seeds, "near the main road only")
	assert_gt(_length(streets), 0.5 * _whole(1200.0 * 500.0, Vector2(140.0, 100.0)), "the ground near the road is filled")
	var farthest := 0.0
	for line in streets:
		for p in line:
			farthest = maxf(farthest, absf(p.y))
	assert_lte(farthest, 250.0, "metres from the main road to the farthest place of a street")
	assert_gt(farthest, 150.0, "and the streets go most of that way")

func test_a_street_has_a_point_wherever_it_meets_another_and_ends_on_what_it_meets() -> void:
	var seeds: Array[PackedVector2Array] = [_bent(30.0)]
	var streets := MapStreets.lay(_laid_on([_box(Vector2.ZERO, Vector2(900.0, 800.0))], seeds, _field(70.0, 0.8, seeds)))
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
	var streets := MapStreets.lay(_laid_on([outline], [main], _field(90.0, 1.0, [main])))
	var rules := _assert_no_faults(streets, [main], "a road 6 m outside")
	assert_gt(rules.junctions[0].size(), 5, "cross streets start on the road")
	assert_gt(_length(streets), 0.8 * _whole(800.0 * 600.0, FULL))
	_assert_inside(streets, [outline], "a road 6 m outside")

func test_a_street_that_ends_on_a_road_just_past_the_grounds_corner_does_not_keep_the_ground_from_its_own_street_there() -> void:
	# A road with the ground north of it. A street of the neighbor to the south, laid before, ends on the road
	# 25 m west of the ground's corner: the street opposite it would run outside the ground. And 140 m east of
	# it a road crosses: too little for a street halfway. The ground has its own street 27 m from the neighbor's.
	# So too when the neighbor's street comes to the road at a slant: it lies beyond the road, not beside.
	for from_x: float in [0.0, 75.0]:
		var main := _line([Vector2(-300, 0), Vector2(600, 0)])
		var theirs := _line([Vector2(from_x, 300), Vector2(0, 0)])
		var cross := _line([Vector2(140, -400), Vector2(140, 300)])
		var seeds: Array[PackedVector2Array] = [main, theirs, cross]
		var outline := _line([Vector2(25, -300), Vector2(140, -300), Vector2(140, 10), Vector2(25, 10), Vector2(25, -300)])
		var streets := MapStreets.lay(_laid_on([outline], seeds, _field(90.0, 1.0, seeds)))
		_assert_no_faults(streets, seeds, "by the corner, from %.0f" % from_x)
		var from_road := 0
		for line in streets:
			for end: Vector2 in [line[0], line[line.size() - 1]]:
				if absf(end.y) < 0.05 and end.x > 1.0 and end.x < 139.0:
					from_road += 1
					assert_between(end.x, MapStreetLaying.JUNCTION_M, 60.0, "as near the neighbor's street as junctions may be")
		assert_eq(from_road, 1, "one street of the ground starts on the road between the two, from %.0f" % from_x)

func test_ground_with_no_seed_in_reach_gets_no_streets() -> void:
	var far := _straight(Vector2(0.0, -2000.0), 90.0)
	assert_eq(MapStreets.lay(_laid_on([_box(Vector2.ZERO, Vector2(800.0, 600.0))], [far], _field(90.0, 1.0, [far]))).size(), 0)
	assert_eq(MapStreets.lay(_laid_on([_box(Vector2.ZERO, Vector2(800.0, 600.0))], [], _field(90.0, 1.0, []))).size(), 0)

func test_the_same_ground_laid_twice_gives_the_same_streets() -> void:
	var heights := _hillside(14.0, 20.0)
	var laid: Array = []
	for time in 2:
		var seeds: Array[PackedVector2Array] = [_bent(30.0), _straight(Vector2(200.0, 0.0), 10.0)]
		var made := _two_fields(40.0, 0.0, seeds)
		made["field"].heights = heights
		laid.append(MapStreets.lay(_laid_on([made["west"], made["east"]], seeds, made["field"])))
	assert_gt(laid[0].size(), 20)
	assert_eq(laid[0], laid[1])

func test_a_square_kilometre_is_laid_in_a_few_seconds() -> void:
	var seeds: Array[PackedVector2Array] = [_bent(20.0), _straight(Vector2(100.0, 0.0), 5.0)]
	var field := _field(80.0, 0.7, seeds)
	field.heights = _hillside(6.0, 40.0)
	var started := Time.get_ticks_msec()
	var streets := MapStreets.lay(_laid_on([_box(Vector2.ZERO, Vector2(1000.0, 1000.0))], seeds, field))
	var seconds := (Time.get_ticks_msec() - started) / 1000.0
	gut.p("a square kilometre: %d streets, %.0f m, %.2f s" % [streets.size(), _length(streets), seconds])
	assert_gt(_length(streets), 0.6 * _whole(1000.0 * 1000.0, FULL))
	assert_lt(seconds, 6.0, "the city is 16 of these, and the whole map may take 120 s")

# --- A pinned street among made-up roads ---

## Roads to lay a pin among, each [line, name]. No map: the ground is level and nothing is kept out of.
func _among(roads: Array) -> MapStreetMaking:
	var making := MapStreetMaking.new(null, MapStreets.new())
	for road: Array in roads:
		making.take_line(road[0], road[1])
	return making

func _line(points: Array) -> PackedVector2Array:
	return PackedVector2Array(points)

func _least_gap(a: PackedVector2Array, b: PackedVector2Array) -> float:
	var least := INF
	for p in MapGeo.resample(a, 2.0):
		least = minf(least, MapGeo.distance_to_polyline(p, b))
	return least

func test_a_pin_that_cannot_keep_40_m_from_the_roads_beside_it_is_laid_where_it_keeps_30() -> void:
	var north := _line([Vector2(-200, 0), Vector2(900, 0)])
	var south := _line([Vector2(-200, 70), Vector2(900, 70)])
	var making := _among([[north, "North Road"], [south, "South Road"],
		[_line([Vector2(100, -200), Vector2(100, 300)]), "West Cross"], [_line([Vector2(600, -200), Vector2(600, 300)]), "East Cross"]])
	var notes := PackedStringArray()
	var laid := making.fit(_line([Vector2(100, 35), Vector2(600, 35)]), "Middle Street", notes)
	assert_eq(laid.size() >= 2, true, "it is laid: %s" % ", ".join(notes))
	if laid.size() < 2:
		return
	assert_almost_eq(MapGeo.polyline_length(laid), 500.0, 1.0, "whole")
	assert_almost_eq(_least_gap(laid, north), 35.0, 0.5, "and not moved: no move of 15 m gives it 40 m from both")
	assert_string_contains(", ".join(notes), "it keeps 30 m from ")
	assert_true(", ".join(notes).contains("30 m from North Road") or ", ".join(notes).contains("30 m from South Road"), "and names a road it is near: %s" % ", ".join(notes))
	# One that cannot keep 30 m either, all its length, is not laid.
	notes.clear()
	assert_eq(_among([[north, "North Road"], [_line([Vector2(-200, 50), Vector2(900, 50)]), "South Road"],
		[_line([Vector2(100, -200), Vector2(100, 300)]), "West Cross"], [_line([Vector2(600, -200), Vector2(600, 300)]), "East Cross"]]) \
		.fit(_line([Vector2(100, 25), Vector2(600, 25)]), "Middle Street", notes).size(), 0, "25 m from both is too near")
	assert_gt(notes.size(), 0, "and it says why")

## As the map file's `keep_beside` has it, for a street that the owner asked for.
func test_a_pin_that_is_kept_beside_a_road_is_laid_whole_where_it_is_down_to_15_m_from_it() -> void:
	var north := _line([Vector2(-200, 0), Vector2(900, 0)])
	var roads := [[north, "North Road"], [_line([Vector2(100, -200), Vector2(100, 300)]), "West Cross"], [_line([Vector2(600, -200), Vector2(600, 300)]), "East Cross"]]
	# With both ends free: at a cross road it would be bent to the junction there, as every street is within 25 m of one.
	for apart: float in [28.0, 18.0]:
		var notes := PackedStringArray()
		var line := _line([Vector2(100, apart), Vector2(600, apart)])
		var making := _among([roads[0]])
		var laid := making.fit(line, "Kept Street", notes, &"", true)
		assert_eq(laid, line, "%.0f m from the road, not moved and not cut: %s" % [apart, ", ".join(notes)])
		assert_false(making.is_last_in_part)
		# The next pin is measured against it like any other line, and is not kept because this one was.
		notes.clear()
		var beside := making.fit(_line([Vector2(100, apart + 20.0), Vector2(600, apart + 20.0)]), "Next Street", notes)
		assert_true(beside.is_empty() or MapGeo.distance_to_polyline(beside[0].lerp(beside[beside.size() - 1], 0.5), laid) >= MapStreets.PIN_NEAR_M, "the next one keeps its distance: %s" % ", ".join(notes))
	var notes := PackedStringArray()
	assert_eq(_among(roads).fit(_line([Vector2(100, 13), Vector2(600, 13)]), "Kept Street", notes, &"", true).size(), 0, "13 m is too near for a kept one too")
	assert_string_contains(notes[notes.size() - 1] if notes.size() > 0 else "", "runs beside North Road")
	notes.clear()
	assert_ne(_among(roads).fit(_line([Vector2(100, 28), Vector2(600, 28)]), "Other Street", notes), _line([Vector2(100, 28), Vector2(600, 28)]), "and one that is not kept is moved")

## Pins that are laid as one street go by the id of the first: what the map file says of another of them holds for it.
func test_a_street_of_several_pins_is_kept_when_the_map_file_names_any_of_them() -> void:
	if not _has_layer():
		return
	var tried := 0
	for entry in _built.streets.changed:
		if not entry.has("street") or tried > 0:
			continue
		tried += 1
		var tables := _tables()
		for area: Dictionary in tables["areas"]:
			if StringName(area["id"]) == entry["area"]:
				area["streets"] = {"keep_beside": {String(entry["id"]): "The owner asked for it."}}
		var map := BuiltMap.new()
		map.ref = _built.ref
		map.data = MapData.from_tables(tables, _built.ref)
		assert_eq(map.data.errors, PackedStringArray())
		var making := MapStreetMaking.new(null, MapStreets.new())
		making.map = map
		making._pins_as_one()
		assert_true(making.kept_beside.has(entry["street"]), "%s, of which %s is a part, is kept" % [entry["street"], entry["id"]])
	assert_eq(tried, 1, "pins that are laid as one street with another")

func test_the_part_of_a_pin_that_runs_beside_a_road_is_cut_off_and_the_rest_is_laid() -> void:
	var road := _line([Vector2(-200, 0), Vector2(900, 0)])
	var cross := _line([Vector2(700, -200), Vector2(700, 500)])
	var making := _among([[road, "Long Road"], [cross, "Cross Road"]])
	var notes := PackedStringArray()
	# 300 m beside the road, 10 m from it, and then away from it to the cross road.
	var laid := making.fit(_line([Vector2(0, 10), Vector2(300, 10), Vector2(700, 300)]), "Slant Street", notes)
	assert_gt(laid.size(), 1, "the rest is laid: %s" % ", ".join(notes))
	if laid.size() < 2:
		return
	assert_between(MapGeo.polyline_length(laid), 380.0, 470.0, "all of it that is 30 m from the road")
	assert_gt(_least_gap(laid, road), 29.0, "none of it is beside the road")
	assert_almost_eq(MapGeo.distance_to_polyline(laid[laid.size() - 1], cross), 0.0, 0.05, "its far end is on the cross road as before")
	assert_true(making.is_last_in_part, "it is told that the pin is laid in part")
	assert_string_contains(", ".join(notes), "cut off where it runs beside Long Road")
	assert_false(", ".join(notes).contains("it keeps 30 m"), "what is laid keeps 40 m, and no note says otherwise: %s" % ", ".join(notes))
	# A pin of which less than 100 m is left is not laid.
	notes.clear()
	var short := _among([[road, "Long Road"], [_line([Vector2(380, -200), Vector2(380, 500)]), "Cross Road"]])
	assert_eq(short.fit(_line([Vector2(0, 10), Vector2(300, 10), Vector2(380, 68)]), "Slant Street", notes).size(), 0, "under 100 m are left")
	assert_string_contains(notes[notes.size() - 1], "100 m")

## The earlier pin is near the later one's end and at no other place of it, so there is no stretch to cut off: the end is
## drawn back until the earlier pin runs beside it no more.
func test_a_pin_whose_very_end_an_earlier_pin_runs_beside_is_laid_a_step_shorter() -> void:
	var making := MapStreetMaking.new(null, MapStreets.new())
	var way := Vector2.from_angle(deg_to_rad(44.0))
	var start := Vector2(100, 22)
	for side: float in [1.0, -1.0]:    # it cannot be moved aside
		making.keep_out_line(_line([start + way * 100.0 + way.orthogonal() * side * 3.0, start + way * 100.0 + way.orthogonal() * side * 17.0]))
	var notes := PackedStringArray()
	assert_eq(making.fit(_line([Vector2(0, 0), Vector2(300, 0)]), "First Street", notes).size(), 2)
	notes.clear()
	var laid := making.fit(_line([start, start + way * 220.0]), "Second Street", notes)
	assert_gt(laid.size(), 1, "it is laid: %s" % ", ".join(notes))
	if laid.size() < 2:
		return
	assert_between(MapGeo.polyline_length(laid), 210.0, 219.0, "metres of its 220")
	assert_true(making.is_last_in_part)
	assert_string_contains(", ".join(notes), "cut off where it runs beside First Street")

## The pin above, when a road lies across its start. Each step that draws the end back is undone, because the end is
## carried on to that road again, so the pin never gets shorter: the steps are counted, and one that gains nothing ends
## the work at once. Before that was so, this never came to an end.
func test_a_pin_whose_end_is_carried_on_to_a_road_again_after_each_step_is_not_laid_and_the_work_ends() -> void:
	var making := MapStreetMaking.new(null, MapStreets.new())
	var way := Vector2.from_angle(deg_to_rad(44.0))
	var start := Vector2(60, 22)
	for side: float in [1.0, -1.0]:    # it cannot be moved aside
		making.keep_out_line(_line([start + way * 100.0 + way.orthogonal() * side * 3.0, start + way * 100.0 + way.orthogonal() * side * 17.0]))
	making.take_line(_line([start - way.orthogonal() * 10.0, start + way.orthogonal() * 10.0]), "Cross Road")
	var notes := PackedStringArray()
	assert_eq(making.fit(_line([Vector2(0, 0), Vector2(300, 0)]), "First Street", notes).size(), 2)
	notes.clear()
	var laid := making.fit(_line([start, start + way * 220.0]), "Second Street", notes)
	assert_eq(laid.size(), 0, "it is not laid")
	assert_string_contains(", ".join(notes), "its end runs beside First Street, and drawn back a step it is carried on to the same place again")

## A making in which a pin's end is found to have an earlier pin beside it for as long as the pin is longer than
## `clear_at_m`, whatever its place gives. On the real map that comes of the end being fitted to the lines about it again
## after every step, which the shape of one earlier line alone does not bring about.
class EndBeside extends MapStreetMaking:
	var clear_at_m := INF

	func _beside(line: PackedVector2Array, apart: float, for_m: float, skip: int = NONE) -> Dictionary:
		var found := super(line, apart, for_m, skip)
		if apart == own_near_m and for_m == MapStreets.PIN_NEAR_FOR_M and found["runs"].is_empty() and MapGeo.polyline_length(line) > clear_at_m + 0.01:
			found["runs"].append(Vector2.ZERO)
			found["name"] = "First Street"
		return found

## The pin of the test above, 220 m long, when its end is clear only after so many steps, and its notes.
func _drawn_back(steps: int, notes: PackedStringArray) -> PackedVector2Array:
	var making := EndBeside.new(null, MapStreets.new())
	var way := Vector2.from_angle(deg_to_rad(44.0))
	var start := Vector2(100, 22)
	for side: float in [1.0, -1.0]:    # it cannot be moved aside
		making.keep_out_line(_line([start + way * 100.0 + way.orthogonal() * side * 3.0, start + way * 100.0 + way.orthogonal() * side * 17.0]))
	making.fit(_line([Vector2(0, 0), Vector2(300, 0)]), "First Street", notes)
	notes.clear()
	making.clear_at_m = 220.0 - steps * MapStreets.PIN_STEP_M
	return making.fit(_line([start, start + way * 220.0]), "Second Street", notes)

## The steps are not counted among the stretches that may be cut out of a pin, MapStreets.PIN_CUTS of them. All that is
## drawn back is told as one figure, which is what the pin is shorter by.
func test_a_pin_whose_end_must_be_drawn_back_more_than_four_steps_is_laid_and_told_as_one_cut() -> void:
	var notes := PackedStringArray()
	var steps := MapStreets.PIN_CUTS + 2
	var laid := _drawn_back(steps, notes)
	assert_gt(laid.size(), 1, "it is laid: %s" % ", ".join(notes))
	if laid.size() < 2:
		return
	assert_almost_eq(MapGeo.polyline_length(laid), 220.0 - steps * MapStreets.PIN_STEP_M, 0.01, "metres of its 220, after %d steps" % steps)
	assert_eq(notes, PackedStringArray([MapStreetMaking.CUT_BESIDE % [steps * MapStreets.PIN_STEP_M, "First Street"]]), "one note, with the metres it is shorter by")

func test_a_pin_whose_end_is_not_clear_when_drawn_back_20_m_is_not_laid() -> void:
	var notes := PackedStringArray()
	var most := roundi(MapStreets.PIN_DRAWN_BACK_M / MapStreets.PIN_STEP_M)
	assert_gt(_drawn_back(most, notes).size(), 1, "it is laid when the last step that it may take clears it: %s" % ", ".join(notes))
	assert_eq(_drawn_back(most + 1, notes).size(), 0, "it is not laid when it would take one step more")
	assert_eq(notes[notes.size() - 1], "it runs beside First Street however it is cut")

func test_an_end_of_a_path_drawn_by_hand_is_set_on_the_line_it_comes_to_within_2_m() -> void:
	var ways := MapFootWays.new(null, MapStreets.new())
	ways._add(_line([Vector2(0, 0), Vector2(100, 0)]), MapStreetMaking.ROAD, &"")
	ways._add(_line([Vector2(50, 30), Vector2(50, 90)]), MapStreetMaking.LAID, &"a_park")
	assert_eq(ways._set_on_a_line(Vector2(20, 1.5)), Vector2(20, 0), "onto the road")
	assert_eq(ways._set_on_a_line(Vector2(48.5, 60)), Vector2(50, 60), "onto a path that is there already")
	assert_eq(ways._set_on_a_line(Vector2(20, 2.5)), Vector2(20, 2.5), "and it stays where no line is that near")

## Whether a path's free end is by another line does not hang on how the metres of its own last stop are rounded.
func test_the_free_end_of_a_path_is_never_by_the_path_itself_and_is_by_a_line_20_m_away() -> void:
	for i in 50:
		var end := Vector2(100.0 + 1.37 * i, 60.0 + 0.73 * i)
		var ways := MapFootWays.new(null, MapStreets.new())
		var line := _line([Vector2.ZERO, Vector2(40.3, 11.7), end])
		ways._add(line, MapStreetMaking.LAID, &"a_park")
		ways.node_at = _line([line[0], end])
		ways.block_line = PackedInt32Array([0])
		ways.block_from = PackedInt32Array([0])
		ways.block_to = PackedInt32Array([1])
		ways.stop_m = [PackedFloat32Array([0.0, MapGeo.polyline_length(line)])]
		ways.alive = [PackedByteArray([1])]
		assert_false(ways._is_by_a_line(1, 0), "a path of %.6f m, alone" % MapGeo.polyline_length(line))
		ways._add(_line([end + Vector2(20, -50), end + Vector2(20, 50)]), MapStreetMaking.ROAD, &"")
		assert_true(ways._is_by_a_line(1, 0), "and with a street 20 m from its end")

func test_a_pin_that_cannot_be_bent_to_the_junction_it_passes_ends_short_of_the_road_there() -> void:
	var road := _line([Vector2(-300, 0), Vector2(300, 0)])
	var making := _among([[road, "Main Road"], [_line([Vector2(0, 0), Vector2(-200, -200)]), "Its Side Road"],
		[_line([Vector2(-300, -200), Vector2(300, -200)]), "North Row"], [_line([Vector2(-300, 200), Vector2(300, 200)]), "South Row"]])
	# A fence stands where the bend to the junction would go, on both sides of the road.
	making.keep_out_line(_line([Vector2(6, -45), Vector2(6, -3)]))
	making.keep_out_line(_line([Vector2(6, 3), Vector2(6, 45)]))
	var notes := PackedStringArray()
	var laid := making.fit(_line([Vector2(12, -300), Vector2(12, 300)]), "Near Street", notes)
	assert_gt(laid.size(), 1, "a part is laid: %s" % ", ".join(notes))
	if laid.size() < 2:
		return
	assert_gt(_least_gap(laid, road), MapStreetLaying.SHORT_OF_M, "it does not meet the road 12 m from the junction, nor stop just short of it")
	assert_gt(MapGeo.polyline_length(laid), 200.0, "the longer part: from its end past one row to short of the road")
	assert_true(making.is_last_in_part)

func test_a_pin_that_crosses_itself_is_cut_to_its_longest_part_that_does_not() -> void:
	var making := _among([[_line([Vector2(-100, -150), Vector2(400, -150)]), "Far Row"]])
	var notes := PackedStringArray()
	var laid := making.fit(_line([Vector2(0, 0), Vector2(300, 0), Vector2(300, 100), Vector2(150, 100), Vector2(150, -300)]), "Loop Street", notes)
	assert_gt(laid.size(), 1, "a part is laid: %s" % ", ".join(notes))
	if laid.size() < 2:
		return
	var rules := Rules.new([laid] as Array[PackedVector2Array], [] as Array[PackedVector2Array])
	assert_eq(rules.itself().size(), 0, "it does not cross itself")
	assert_gt(MapGeo.polyline_length(laid), 100.0)

func test_a_pin_with_a_hook_at_its_end_is_laid_up_to_where_it_comes_back_to_itself() -> void:
	var making := _among([[_line([Vector2(-100, -150), Vector2(400, -150)]), "Far Row"]])
	var notes := PackedStringArray()
	# 300 m east, round a block, and back across itself 200 m from its start: 650 m in all.
	var laid := making.fit(_line([Vector2(0, 0), Vector2(300, 0), Vector2(300, 100), Vector2(200, 100), Vector2(200, -50)]), "Hook Street", notes)
	assert_gt(laid.size(), 1, "a part is laid: %s" % ", ".join(notes))
	if laid.size() < 2:
		return
	var rules := Rules.new([laid] as Array[PackedVector2Array], [] as Array[PackedVector2Array])
	assert_eq(rules.itself().size(), 0, "it does not cross itself")
	assert_gt(MapGeo.polyline_length(laid), 500.0, "all of it but the end that comes back, not only what lies before the crossing")
	assert_eq(laid[0], Vector2(0, 0))

func test_a_pin_with_a_short_jog_near_a_pin_it_crosses_does_not_run_beside_that_pin() -> void:
	var making := _among([[_line([Vector2(-300, -250), Vector2(300, -250)]), "North Row"], [_line([Vector2(-300, 250), Vector2(300, 250)]), "South Row"],
		[_line([Vector2(-300, -250), Vector2(-300, 250)]), "West Road"], [_line([Vector2(300, -250), Vector2(300, 250)]), "East Road"]])
	var notes := PackedStringArray()
	assert_gt(making.fit(_line([Vector2(0, -250), Vector2(0, 250)]), "Mill Street", notes).size(), 1, "the first pin is laid: %s" % ", ".join(notes))
	# The second crosses the first at a right angle and, 25 m beyond, jogs 7 m the first one's way.
	notes.clear()
	var laid := making.fit(_line([Vector2(-300, 0), Vector2(25, 0), Vector2(25, 7), Vector2(300, 7)]), "Friend Street", notes)
	assert_gt(laid.size(), 1, "it is laid: %s" % ", ".join(notes))
	if laid.size() < 2:
		return
	assert_almost_eq(MapGeo.polyline_length(laid), 607.0, 1.0, "whole: %s" % ", ".join(notes))
	assert_false(making.is_last_in_part)
	assert_eq(", ".join(notes), "", "and where the table has it: nothing was done to it")

## The hooks the rules find in one line that meets nothing, and its sharpest turn at one point, in degrees.
func _hooks_in(line: PackedVector2Array) -> PackedStringArray:
	return Rules.new([line] as Array[PackedVector2Array], [_straight(Vector2(0.0, 9000.0), 90.0)]).hooks()

func _sharpest(line: PackedVector2Array) -> float:
	var most := 0.0
	for k in range(1, line.size() - 1):
		most = maxf(most, absf(rad_to_deg((line[k] - line[k - 1]).angle_to(line[k + 1] - line[k]))))
	return most

## A line with a point every 7 m or so, as a pin has them.
func _dense(points: Array) -> PackedVector2Array:
	var out := PackedVector2Array([points[0]])
	for k in range(1, points.size()):
		var parts := maxi(roundi(points[k - 1].distance_to(points[k]) / 7.0), 1)
		for part in range(1, parts + 1):
			out.append(points[k - 1].lerp(points[k], float(part) / parts))
	return out

## A street that turns 90 degrees 5 m from its start.
func _far_stub() -> PackedVector2Array:
	return _line([Vector2(0, 0)]) + _dense([Vector2(5, 0), Vector2(5, -300)])

## A line tidied with its two ends fixed, and with the points at `joins` fixed too: the line alone.
func _tidied(line: PackedVector2Array, has_stubs: bool = false, joins: Array = []) -> PackedVector2Array:
	return _tidied_with(line, Vector2i(MapStreets.DRAWN, MapStreets.DRAWN) if has_stubs else Vector2i.ZERO, joins)

func _tidied_with(line: PackedVector2Array, stubs: Vector2i, joins: Array = []) -> PackedVector2Array:
	var fixed := PackedByteArray()
	fixed.resize(line.size())
	fixed[0] = 1
	fixed[line.size() - 1] = 1
	for k: int in joins:
		fixed[k] = 1
	var tidy := MapStreets.without_hooks(line, fixed, stubs)
	assert_eq(tidy[0].size(), tidy[1].size())
	var kept := PackedVector2Array()
	for k in tidy[0].size():
		if tidy[1][k] == 1:
			kept.append(tidy[0][k])
	var were := PackedVector2Array()
	for k in line.size():
		if fixed[k] == 1:
			were.append(line[k])
	if stubs.x != MapStreets.CUT and stubs.y != MapStreets.CUT:
		assert_eq(kept, were, "the fixed points are where they were, in their order")
	assert_eq(kept.size(), were.size(), "as many points are fixed as were")
	return tidy[0]

func _farthest(line: PackedVector2Array, from: PackedVector2Array) -> float:
	var off := 0.0
	for p in MapGeo.resample(line, 1.0):
		off = maxf(off, MapGeo.distance_to_polyline(p, from))
	return off

func test_a_street_has_its_folds_and_kinks_taken_out_and_runs_straight_on() -> void:
	var cases := {
		# what a moved pin has where the pin has a jog narrower than the move: turns of 103, 69 and 180 degrees
		"a fold": _dense([Vector2(0, 0), Vector2(0, -100)]) + _line([Vector2(4.6, -98.9), Vector2(4.1, -93.0), Vector2(4.6, -98.9)]) + _dense([Vector2(4.6, -106), Vector2(4.6, -200)]),
		# what two pins of one street have where they meet side by side
		"a kink of 1.7 m": _dense([Vector2(0, 0), Vector2(0, -100)]) + _dense([Vector2(1.7, -99.7), Vector2(1.7, -200)]),
		"a line that goes back 8 m and on again": _dense([Vector2(0, 0), Vector2(0, -100)]) + _line([Vector2(1, -92)]) + _dense([Vector2(2, -100), Vector2(2, -200)]),
	}
	for what: String in cases:
		var line: PackedVector2Array = cases[what]
		assert_gt(_hooks_in(line).size(), 0, "%s is a hook" % what)
		var tidy := _tidied(line)
		assert_eq(_hooks_in(tidy).size(), 0, "%s: %s" % [what, ", ".join(_hooks_in(tidy))])
		assert_lt(_sharpest(tidy), 45.0, "%s: its sharpest turn" % what)
		assert_lt(_farthest(tidy, line), 5.0, "%s: it lies where it lay" % what)
		assert_eq(Rules.new([tidy] as Array[PackedVector2Array], [] as Array[PackedVector2Array]).itself().size(), 0, "%s: it does not cross itself" % what)

func test_a_bend_too_sharp_for_a_street_is_opened_out_and_a_jog_a_corner_and_a_bend_at_a_join_are_left() -> void:
	for degrees: float in [104.0, 117.0, 136.0]:
		var corner := _dense([Vector2(0, 0), Vector2(0, -200), Vector2(0, -200) + Vector2(0, -200).rotated(deg_to_rad(degrees))])
		assert_eq(_hooks_in(corner).size(), 1, "a corner of %.0f degrees is a hook" % degrees)
		var opened := _tidied(corner)
		assert_eq(_hooks_in(opened).size(), 0, "opened, a corner of %.0f degrees: %s" % [degrees, ", ".join(_hooks_in(opened))])
		assert_between(_farthest(opened, corner), 1.0, MapStreets.PIN_MOVE_M, "a corner of %.0f degrees is moved no farther than a pin may be" % degrees)
		assert_eq(Rules.new([opened] as Array[PackedVector2Array], [] as Array[PackedVector2Array]).crumbs().size(), 0)
	# A hairpin of two turns of 60 degrees 6 m apart.
	var hairpin := _dense([Vector2(0, 0), Vector2(0, -200)]) + _dense([Vector2(5.2, -203), Vector2(5.2, -203) + Vector2(0, -200).rotated(deg_to_rad(120.0))])
	assert_eq(_hooks_in(hairpin).size(), 1)
	assert_eq(_hooks_in(_tidied(hairpin)).size(), 0, ", ".join(_hooks_in(_tidied(hairpin))))
	# What is no hook stays as it is, point for point.
	var jog := _dense([Vector2(0, 0), Vector2(0, -100)]) + _dense([Vector2(7.8, -98.2), Vector2(7.8, -200)])
	assert_eq(_tidied(jog), jog, "a jog")
	var square := _dense([Vector2(0, 0), Vector2(0, -100), Vector2(100, -100)])
	assert_eq(_tidied(square), square, "a corner of 90 degrees")
	# A corner where another street meets it is a corner of two streets.
	var corner := _dense([Vector2(0, 0), Vector2(0, -200), Vector2(0, -200) + Vector2(0, -200).rotated(deg_to_rad(117.0))])
	var at := corner.find(Vector2(0, -200))
	assert_eq(_tidied(corner, false, [at]), corner, "a corner at a join")
	# With a join where the curve would lie, it cannot be opened, and is left for the owner to see.
	assert_eq(_tidied(corner, false, [at + 1]), corner, "a join 7 m after the corner")
	# A street that doubles back cannot be opened within what a pin may be moved.
	var back := _dense([Vector2(0, 0), Vector2(0, -200), Vector2(0, -200) + Vector2(0, -200).rotated(deg_to_rad(165.0))])
	assert_eq(_tidied(back), back, "a turn of 165 degrees")

func test_a_pinned_street_comes_to_its_end_at_a_slant_and_not_by_a_stub_across() -> void:
	var cases := {
		# what: [the line, the most it turns at one point afterwards]
		"moved 5 m to one side, it goes back to the end of the road it continues": [_line([Vector2(0, 0)]) + _dense([Vector2(5, 0), Vector2(5, -300)]), 30.0],
		"its end 21 m to one side of the free end of another pin": [_line([Vector2(0, 0)]) + _dense([Vector2(20, -8), Vector2(20, -300)]), 30.0],
		"a hook that comes back beside the street": [_dense([Vector2(0, 0), Vector2(1, -20)]) + _dense([Vector2(6, -14), Vector2(6, 300)]), 40.0],
	}
	for what: String in cases:
		var line: PackedVector2Array = cases[what][0]
		for is_turned: bool in [false, true]:
			if is_turned:
				line = line.duplicate()
				line.reverse()
			assert_eq(_tidied(line), line, "%s: a street that is of no pin keeps it" % what)
			var tidy := _tidied(line, true)
			assert_lt(_sharpest(tidy), cases[what][1], "%s: its sharpest turn" % what)
			assert_eq(_hooks_in(tidy).size(), 0, what)
			assert_eq(Rules.new([tidy] as Array[PackedVector2Array], [] as Array[PackedVector2Array]).crumbs().size(), 0, what)
			var far := tidy[tidy.size() - 1] if not is_turned else tidy[0]
			assert_eq(far, line[line.size() - 1] if not is_turned else line[0])
			assert_almost_eq(MapGeo.distance_to_polyline(MapStreets.place_on(tidy, MapGeo.polyline_length(tidy) / 2.0), line), 0.0, 0.01, "%s: half way along it lies where it lay" % what)
	# A stub may be cut off instead, at an end that meets nothing: what is left is the line it was, point for point.
	var hook := _dense([Vector2(0, 0), Vector2(1, -20)]) + _dense([Vector2(6, -14), Vector2(6, 300)])
	assert_eq(_tidied_with(_far_stub(), Vector2i(MapStreets.CUT, MapStreets.DRAWN)), _far_stub(), "a turn of 90 degrees at an end that meets nothing is the street's own")
	var cut := _tidied_with(hook, Vector2i(MapStreets.CUT, MapStreets.DRAWN))
	assert_eq(cut, hook.slice(hook.find(Vector2(1, -20))), "the hook is cut off where it has turned")
	var fixed := PackedByteArray()
	fixed.resize(hook.size())
	fixed[0] = 1
	fixed[hook.size() - 1] = 1
	var whole := MapStreets.without_hooks(hook, fixed, Vector2i(MapStreets.CUT, MapStreets.NO_STUB))
	assert_eq(whole[1][0], 1, "its new end is fixed")
	assert_eq(whole[2][0], hook.find(Vector2(1, -20)), "and is the point of the line that it was")
	assert_eq(whole[2][whole[2].size() - 1], hook.size() - 1)
	hook.reverse()
	assert_eq(_tidied_with(hook, Vector2i(MapStreets.DRAWN, MapStreets.CUT)).size(), cut.size(), "at either end")
	# Not when that would leave it less than 40 m to its next join: a free end is no shorter.
	hook.reverse()
	assert_eq(_tidied_with(hook, Vector2i(MapStreets.CUT, MapStreets.DRAWN), [hook.find(Vector2(6, -14)) + 4]), hook)
	# A corner of 60 degrees more than 25 m from the end is a corner.
	var far_corner := _dense([Vector2(0, 0), Vector2(0, -28)]) + _dense([Vector2(6, -32), Vector2(260, -180)])
	assert_eq(_tidied(far_corner, true), far_corner)
	# With a join 12 m after the stub there is no room to draw it over, and it stays.
	var stub: PackedVector2Array = cases["its end 21 m to one side of the free end of another pin"][0]
	assert_eq(_tidied(stub, true, [3]), stub, "a join 14 m after the stub")
	# With one 70 m after it, the join stays where it is and the street is drawn to its end before it.
	var with_join := _tidied(stub, true, [11])
	assert_true(with_join.has(stub[11]))
	assert_lt(_sharpest(with_join), 30.0)
	# What a curve is made of are points the line did not have.
	var corner := _dense([Vector2(0, 0), Vector2(0, -200), Vector2(200, -100)])
	fixed.resize(corner.size())
	fixed.fill(0)
	var curved := MapStreets.without_hooks(corner, fixed, Vector2i.ZERO)
	assert_true(curved[2].has(MapStreets.NO_POINT))
	for k in curved[0].size():
		if curved[2][k] != MapStreets.NO_POINT:
			assert_eq(curved[0][k], corner[curved[2][k]])

func test_a_pin_that_runs_beside_a_bike_trail_is_moved_25_m_from_it_or_as_far_as_a_pin_may_be() -> void:
	var trail := _line([Vector2(-200, 0), Vector2(900, 0)])
	var roads := [[_line([Vector2(0, -300), Vector2(0, 300)]), "West Cross"], [_line([Vector2(600, -300), Vector2(600, 300)]), "East Cross"]]
	# 12 m from the trail: moved 15 m it is 27 m from it.
	var making := _among(roads)
	making.keep_from_trail(trail, "River Trail")
	var notes := PackedStringArray()
	var laid := making.fit(_dense([Vector2(0, -12), Vector2(600, -12)]), "Water Street", notes)
	assert_gt(laid.size(), 1, "it is laid: %s" % ", ".join(notes))
	if laid.size() > 1:
		assert_gt(_least_gap(laid.slice(1, laid.size() - 1), trail), 25.0, "it keeps 25 m from the trail")
		assert_almost_eq(MapGeo.polyline_length(laid), 600.0, 1.0, "all of it")
		assert_eq(", ".join(notes), "moved 15 m to the north, away from River Trail")
	# 22 m from it: moved 5 m, and no farther than it must be.
	making = _among(roads)
	making.keep_from_trail(trail, "River Trail")
	notes.clear()
	laid = making.fit(_dense([Vector2(0, -22), Vector2(600, -22)]), "Water Street", notes)
	assert_eq(", ".join(notes), "moved 5 m to the north, away from River Trail")
	# 6 m from it: moved as far as a pin may be, it is laid 21 m from the trail and says so.
	making = _among(roads)
	making.keep_from_trail(trail, "River Trail")
	notes.clear()
	laid = making.fit(_dense([Vector2(0, -6), Vector2(600, -6)]), "Water Street", notes)
	assert_gt(laid.size(), 1, "it is laid, not lost: %s" % ", ".join(notes))
	if laid.size() > 1:
		assert_almost_eq(_least_gap(laid.slice(1, laid.size() - 1), trail), 21.0, 0.5)
		assert_eq(", ".join(notes), "moved 15 m to the north, away from River Trail, for 600 m it keeps 21 m from River Trail, not 25 m")
	# One that only comes to the trail, one 30 m from it, and one that is near it for 37 m, are left where they are.
	for line: PackedVector2Array in [_dense([Vector2(0, -200), Vector2(300, -200), Vector2(300, -8)]), _dense([Vector2(0, -30), Vector2(600, -30)]),
			_dense([Vector2(0, -200), Vector2(300, -200), Vector2(300, -12), Vector2(600, -200)])]:
		making = _among(roads)
		making.keep_from_trail(trail, "River Trail")
		notes.clear()
		laid = making.fit(line, "Water Street", notes)
		assert_false(", ".join(notes).contains("River Trail"), ", ".join(notes))

func test_pins_of_one_name_whose_ends_meet_overlap_or_lie_within_60_m_are_one_line() -> void:
	var first := _line([Vector2(0, 0), Vector2(500, 0)])
	var gap := MapStreets.as_one(first, _line([Vector2(540, 0), Vector2(900, 0)]), 60.0)
	assert_eq(gap, _line([Vector2(0, 0), Vector2(500, 0), Vector2(540, 0), Vector2(900, 0)]), "a gap of 40 m")
	var turned := MapStreets.as_one(first, _line([Vector2(900, 0), Vector2(540, 0)]), 60.0)
	assert_eq(turned[turned.size() - 1], Vector2(900, 0), "whichever way the second was drawn")
	var before := MapStreets.as_one(first, _line([Vector2(-400, 0), Vector2(-30, 0)]), 60.0)
	assert_eq(before[0], Vector2(-400, 0), "and at either end of the first")
	assert_almost_eq(MapGeo.polyline_length(before), 900.0, 0.1)
	var over := MapStreets.as_one(first, _line([Vector2(400, 5), Vector2(900, 5)]), 60.0)
	assert_eq(over[0], Vector2(0, 0), "an overlap of 100 m")
	assert_eq(over[over.size() - 1], Vector2(900, 5))
	assert_between(MapGeo.polyline_length(over), 899.0, 906.0, "is laid once")
	assert_eq(MapStreets.as_one(first, _line([Vector2(600, 0), Vector2(900, 0)]), 60.0).size(), 0, "100 m apart they are two streets")
	assert_eq(MapStreets.as_one(first, _line([Vector2(100, 3), Vector2(300, 3)]), 60.0), first, "one that lies all along the other adds nothing")

func test_a_pin_starts_at_the_end_of_the_road_of_its_name_and_does_not_fail_for_running_beside_it() -> void:
	var road := _line([Vector2(0, 0), Vector2(300, 0)])
	var making := _among([[road, "Elm Street"], [_line([Vector2(800, -200), Vector2(800, 200)]), "Cross Road"]])
	var notes := PackedStringArray()
	var laid := making.fit(_line([Vector2(150, 8), Vector2(800, 8)]), "Elm Street", notes)
	assert_gt(laid.size(), 1, "it is laid: %s" % ", ".join(notes))
	if laid.size() < 2:
		return
	assert_eq(laid[0], Vector2(300, 0), "from the road's end")
	assert_almost_eq(laid[laid.size() - 1].x, 800.0, 0.05, "to its own far end")
	assert_between(MapGeo.polyline_length(laid), 499.0, 510.0, "with none of it along the road")
	# Beside a road of another name it would have lost that part.
	notes.clear()
	var other := _among([[road, "Oak Street"], [_line([Vector2(800, -200), Vector2(800, 200)]), "Cross Road"]])
	var beside := other.fit(_line([Vector2(150, 8), Vector2(800, 8)]), "Elm Street", notes)
	assert_lt(MapGeo.polyline_length(beside), 480.0, "the 150 m beside the road are gone")
	assert_gt(_least_gap(MapStreets.piece_of(beside, 5.0, MapGeo.polyline_length(beside)), road), 4.0, "it may start at the road's end, and leads away from it")

# --- The heights of a block over made-up ground ---

## The ground under a block every 5 m, as `height` gives it for the metres along the block.
func test_what_is_laid_nearer_a_parkway_than_a_street_may_be_is_cut_out_and_the_rest_stays_as_it_was() -> void:
	var making := _among([])
	making.keep_clear_of(_line([Vector2(-200, 0), Vector2(200, 0)]), 12.0, "the parkway")
	# A street that comes to it squarely and ends 2 m from it.
	var cut := {}
	var pieces := making._clear_pieces(_line([Vector2(0, -100), Vector2(0, -50), Vector2(0, -2)]), cut)
	assert_eq(pieces.size(), 1)
	assert_eq(pieces[0].slice(0, 2), _line([Vector2(0, -100), Vector2(0, -50)]), "the points of the rest are those it had")
	assert_almost_eq(pieces[0][pieces[0].size() - 1], Vector2(0, -12.1), Vector2(0.02, 0.02), "it ends 12 m from the centre line, and a little more")
	assert_almost_eq(float(cut[0]), 10.0, 1.0, "the metres cut, and for which parkway")
	# One that runs along it and is too near in its middle: two pieces, each a street of its own.
	cut = {}
	pieces = making._clear_pieces(_line([Vector2(-150, -40), Vector2(-50, -8), Vector2(50, -8), Vector2(150, -40)]), cut)
	assert_eq(pieces.size(), 2)
	for piece in pieces:
		assert_gt(_least_gap(piece, making.parkways.lines[0]), 12.0)
		var ends := [MapGeo.distance_to_polyline(piece[0], making.parkways.lines[0]), MapGeo.distance_to_polyline(piece[piece.size() - 1], making.parkways.lines[0])]
		assert_almost_eq(float(ends.max()), 40.0, 0.001, "its own end stays")
		assert_between(float(ends.min()), 12.0, 12.1, "and the other is where it comes within 12 m")
	# One that keeps its distance is the line it was, and nothing is cut.
	cut = {}
	var clear := _line([Vector2(-150, -40), Vector2(0, -12.5), Vector2(150, -40)])
	pieces = making._clear_pieces(clear, cut)
	assert_eq(pieces, [clear] as Array[PackedVector2Array])
	assert_true(cut.is_empty())
	# And one that lies all along it is gone.
	assert_eq(making._clear_pieces(_line([Vector2(-150, -5), Vector2(150, -5)]), cut).size(), 0)

func _under(length: float, height: Callable) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	var steps := ceili(length / 5.0)
	for step in steps + 1:
		out.append(height.call(length * step / steps))
	return out

## How far a profile is from the ground at its worst, and its steepest slope in metres to the hundred.
func _worst_of(profile: PackedVector2Array, length: float, height: Callable) -> Vector2:
	var worst := Vector2.ZERO
	for i in range(1, profile.size()):
		worst.y = maxf(worst.y, absf(profile[i].y - profile[i - 1].y) / (profile[i].x - profile[i - 1].x) * 100.0)
		var metres := profile[i - 1].x
		while metres <= profile[i].x:
			var h := lerpf(profile[i - 1].y, profile[i].y, (metres - profile[i - 1].x) / (profile[i].x - profile[i - 1].x))
			worst.x = maxf(worst.x, absf(h - height.call(metres)))
			metres += 1.0
	assert_eq(profile[0].x, 0.0)
	assert_eq(profile[profile.size() - 1].x, length)
	return worst

func test_a_block_that_keeps_its_limits_at_one_slope_has_one_slope() -> void:
	var hill := func(m: float) -> float: return 10.0 + 0.1 * m + 3.0 * sin(m / 30.0)
	var profile := MapStreets.profile_over(_under(200.0, hill), 200.0, 10.0, 30.0, 25.0)
	assert_eq(profile, PackedVector2Array([Vector2(0.0, 10.0), Vector2(200.0, 30.0)]))

func test_a_block_over_a_ridge_changes_slope_at_places_40_m_apart_and_keeps_6_m_and_its_cap() -> void:
	# 15 m up in the middle of 200 m, and level ends: at one slope it would be 15 m under the ridge.
	var ridge := func(m: float) -> float: return 15.0 * (1.0 - absf(m - 100.0) / 100.0)
	var profile := MapStreets.profile_over(_under(200.0, ridge), 200.0, 0.0, 0.0, 25.0)
	assert_gt(profile.size(), 2, "it changes slope")
	if profile.size() < 3:
		return
	var worst := _worst_of(profile, 200.0, ridge)
	assert_lt(worst.x, MapStreets.CUT_M, "no farther from the ground than it may be")
	assert_lt(worst.y, 25.01, "no steeper than it may be")
	for i in range(1, profile.size()):
		assert_gt(profile[i].x - profile[i - 1].x, MapStreets.KNOT_APART_M - 0.01, "the places are 40 m from each other and from the joins")
	# A valley with one end high: the same, with a pin's cap.
	var valley := func(m: float) -> float: return 40.0 - 0.3 * m if m < 150.0 else -5.0 + 0.25 * (m - 150.0)
	profile = MapStreets.profile_over(_under(300.0, valley), 300.0, 40.0, 32.5, 35.0)
	assert_gt(profile.size(), 2)
	if profile.size() > 2:
		worst = _worst_of(profile, 300.0, valley)
		assert_lt(worst.x, MapStreets.CUT_M)
		assert_lt(worst.y, 35.01)

func test_a_block_that_no_change_of_slope_brings_within_its_limits_has_no_profile() -> void:
	# A drop of 30 m in 20 m: nothing under 25 in a hundred stays within 6 m of that.
	var cliff := func(m: float) -> float: return 30.0 if m < 90.0 else 30.0 - 1.5 * (m - 90.0) if m < 110.0 else 0.0
	assert_eq(MapStreets.profile_over(_under(200.0, cliff), 200.0, 30.0, 0.0, 25.0).size(), 0)
	# And a block too short to have a place 40 m from both its joins has one slope or none.
	var bump := func(m: float) -> float: return 12.0 if m > 20.0 and m < 50.0 else 0.0
	assert_eq(MapStreets.profile_over(_under(70.0, bump), 70.0, 0.0, 0.0, 25.0).size(), 0)

func test_a_block_is_nowhere_lower_than_it_may_be_and_bends_to_be_so() -> void:
	# Level ground at 1 m, and a block from 5 m at one end to 1 m at the other, which may not be lower than 4 m.
	var flat := func(_m: float) -> float: return 1.0
	var one_slope := PackedVector2Array([Vector2(0.0, 5.0), Vector2(200.0, 1.0)])
	assert_eq(MapStreets.beyond_of(one_slope, _under(200.0, flat), 25.0), 0.0, "it keeps its slope and the ground")
	assert_almost_eq(MapStreets.beyond_of(one_slope, _under(200.0, flat), 25.0, 4.0), 3.0, 0.001, "and is 3 m lower than it may be at its end")
	assert_eq(MapStreets.profile_over(_under(200.0, flat), 200.0, 5.0, 1.0, 25.0, 4.0).size(), 0, "an end that is too low stays too low")
	assert_eq(MapStreets.profile_over(_under(200.0, flat), 200.0, 5.0, 4.0, 25.0, 4.0), PackedVector2Array([Vector2(0.0, 5.0), Vector2(200.0, 4.0)]))
	# A dip in the ground between two ends that are high enough: at one slope the block is high enough too, but too
	# far above the dip, which is 8 m deep. It bends down into it, and no lower than it may be.
	var dip := func(m: float) -> float: return 6.0 - 8.0 * maxf(0.0, 1.0 - absf(m - 150.0) / 60.0)
	var profile := MapStreets.profile_over(_under(300.0, dip), 300.0, 6.0, 6.0, 25.0, 1.5)
	assert_gt(profile.size(), 2, "it changes slope")
	var lowest := INF
	for knot in profile:
		lowest = minf(lowest, knot.y)
	assert_between(lowest, 1.5, 6.0 - 8.0 + MapStreets.CUT_M, "it goes down, to where it may be")
	# And where it may not go down far enough, there is no such block: 5 m is 7 m above the bottom of the dip.
	assert_eq(MapStreets.profile_over(_under(300.0, dip), 300.0, 6.0, 6.0, 25.0, 5.0).size(), 0)

# --- By the water ---

## Water from y = -200 to y = 0, with a bank on each side, and roads along it: each [y, height] from x = -1000 to 1000.
func _riverside(roads: Array) -> MapRiverside:
	var river := MapRiverside.new()
	river.add_shore(PackedVector2Array([Vector2(-2000, -200), Vector2(2000, -200), Vector2(2000, 0), Vector2(-2000, 0)]), true)
	for road: Array in roads:
		var at := PackedVector2Array()
		var heights := PackedFloat32Array()
		for x in range(-1000, 1001, 5):
			at.append(Vector2(x, road[0]))
			heights.append(road[1])
		river.add_road(at, heights)
	river.settle()
	return river

func _across(y: float) -> PackedVector2Array:
	return PackedVector2Array([Vector2(-100, y), Vector2(0, y), Vector2(100, y)])

func test_a_street_is_by_the_water_within_60_m_of_the_bank_or_where_no_road_is_nearer_to_it() -> void:
	var river := _riverside([[150.0, 5.0]])
	assert_true(river.is_by_water(_across(60.0)), "60 m from the bank")
	assert_true(river.is_by_water(PackedVector2Array([Vector2(0, 300), Vector2(0, 59)])), "one end of it is")
	assert_true(river.is_by_water(_across(100.0)), "the road is 150 m from the bank, and this is nearer")
	assert_false(river.is_by_water(_across(200.0)), "behind the road")
	assert_false(river.is_by_water(PackedVector2Array([Vector2(0, 900), Vector2(0, 160)])))
	assert_true(river.is_by_water(PackedVector2Array([Vector2(0, 900), Vector2(0, 140)])), "its end is nearer than the road")
	# A road that is nearer to the bank counts only within 400 m of the place.
	assert_true(river.is_by_water(PackedVector2Array([Vector2(1450, 200), Vector2(1700, 200)])), "the road ends 450 m from it")
	assert_false(river.is_by_water(PackedVector2Array([Vector2(1250, 200), Vector2(1350, 200)])), "and 350 m from this one")
	# Farther than 400 m from the bank nothing is by the water, road or no road.
	assert_false(_riverside([]).is_by_water(_across(401.0)))
	assert_true(_riverside([]).is_by_water(_across(399.0)))
	# With some metres to spare, a street counts as if it lay that much nearer.
	assert_false(river.is_by_water(_across(152.0)))
	assert_true(river.is_by_water(_across(152.0), 5.0))
	assert_false(_riverside([[20.0, 5.0]]).is_by_water(_across(64.0)))
	assert_true(_riverside([[20.0, 5.0]]).is_by_water(_across(64.0), 5.0))

func test_the_lowest_road_by_the_water_is_the_lowest_within_400_m_of_the_street() -> void:
	var river := _riverside([[100.0, 5.0], [450.0, 2.0]])
	assert_eq(river.lowest_road_by(_across(49.0)), 5.0, "the low road is 401 m off")
	assert_eq(river.lowest_road_by(_across(51.0)), 2.0, "and here 399 m")
	assert_eq(river.lowest_road_by(PackedVector2Array([Vector2(0, 20), Vector2(0, 51)])), 2.0, "any place of the street will do")
	assert_eq(river.lowest_road_by(_across(51.0), 390.0), 5.0, "with a shorter reach")
	# Across the water is the same river.
	assert_eq(_riverside([[100.0, 5.0], [-300.0, 3.0]]).lowest_road_by(_across(50.0)), 3.0)

func test_where_no_road_is_within_400_m_the_nearest_on_the_same_bank_count() -> void:
	# One 700 m off on this bank, and a lower one 530 m off across the water.
	var river := _riverside([[730.0, 7.0], [-500.0, 1.0]])
	assert_eq(river.lowest_road_by(_across(30.0)), 7.0)
	assert_eq(_riverside([[-500.0, 1.0]]).lowest_road_by(_across(30.0)), -INF, "none on this bank at all")
	assert_eq(_riverside([[3500.0, 7.0]]).lowest_road_by(_across(30.0)), -INF, "nor is one that is eight times as far and more")

func test_how_far_a_street_lies_below_the_lowest_road_by_the_water() -> void:
	var river := _riverside([[100.0, 5.0]])
	var under: Dictionary = river.below(_across(50.0), PackedFloat32Array([6.0, 3.5, 4.0]))
	assert_eq([under["m"], under["at"], under["road_m"]], [1.5, Vector2(0, 50), 5.0])
	assert_eq(river.below(_across(50.0), PackedFloat32Array([6.0, 5.0, 5.5]))["m"], 0.0, "as high as the road is high enough")
	assert_eq(river.below(_across(200.0), PackedFloat32Array([0.0, 0.0, 0.0]))["m"], 0.0, "it is not by the water")
	assert_eq(_riverside([]).below(_across(50.0), PackedFloat32Array([0.0, 0.0, 0.0]))["m"], 0.0, "there is no road to be below")

# --- Paths, which climb slantwise ---

## A hillside of 40 in a hundred, between a road at its foot and one along its top.
func _steep_park(slants: bool) -> MapStreets.Ground:
	var roads: Array[PackedVector2Array] = [PackedVector2Array([Vector2(-600.0, 0.0), Vector2(600.0, 0.0)]), PackedVector2Array([Vector2(-600.0, -200.0), Vector2(600.0, -200.0)])]
	var field := MapStreetField.new()
	field.heights = _hillside(40.0, 0.0)
	field.hill_weight = 3.0
	for road in roads:
		field.add_road(road)
	var ground := _laid_on([_box(Vector2(0.0, -100.0), Vector2(800.0, 200.0))], roads, field, Vector2(60.0, 60.0))
	ground.most_pct = 15.0
	ground.slants = slants
	return ground

func test_on_ground_that_slants_paths_climb_a_hillside_too_steep_for_them_and_join_its_roads() -> void:
	var ground := _steep_park(true)
	var paths := MapStreets.lay(ground)
	assert_gt(_length(paths), 800.0, "metres of paths")
	var joined := 0
	for path in paths:
		for i in range(1, path.size()):
			var step := path[i].distance_to(path[i - 1])
			if step > 5.0:
				assert_lt(absf(ground.field.height_at(path[i]) - ground.field.height_at(path[i - 1])) / step * 100.0, 15.5, "a path climbs gently")
		for road in ground.seeds:
			joined += int(MapGeo.distance_to_polyline(path[0], road) <= 0.05) + int(MapGeo.distance_to_polyline(path[path.size() - 1], road) <= 0.05)
	assert_gt(joined, 3, "ends on the two roads")

func test_on_ground_that_does_not_slant_a_street_as_flat_as_that_is_not_laid_up_the_hillside() -> void:
	var ground := _steep_park(false)
	assert_false(MapStreets.Ground.new().slants, "no ground slants unless it is told to")
	for street in MapStreets.lay(ground):
		var up := absf(street[0].y - street[street.size() - 1].y)
		assert_lt(up, 40.0, "metres that a street goes up the hillside")

# --- The layer of the real map ---

## The most a street may be outside its area, to end on a line there, and inside the edge of a ground or a
## footprint, on a road drawn along it.
const OUTSIDE_M := MapStreetLaying.SHORT_OF_M + MapStreetLaying.SPARE_M
const ALONG_M := MapStreetLaying.ALONG_M
## Heights at a join agree to within this.
const JOIN_LEVEL_M := 0.1

## Set by _take_layer(): the hand-drawn roads as a street meets them. `_on_ground` has the parts of the roads that a
## street may join, each with its road in `_on_ground_road`.
## `_barred` has what no street may meet: the bridges, and the parkways, ramps and trails where they are in no tunnel.
## `_barred_clear` has for each how far a street keeps from it: MapStreets.clear_of() for a parkway or a ramp where it
## is on the ground, and 0 for the rest, which a street only keeps out of.
var _on_ground: Array[PackedVector2Array] = []
var _on_ground_road: Array[StringName] = []
var _barred: Array[PackedVector2Array] = []
var _barred_name := PackedStringArray()
var _barred_kind: Array[StringName] = []
var _barred_clear := PackedFloat32Array()
## What no street enters: the water, the grounds, and the footprints of the landmarks, a trailhead's lot among them.
var _no_go: Array[PackedVector2Array] = []
var _no_go_name := PackedStringArray()
var _joins_of: Array[Array] = []    # for each street its joins, as [metres along it, the join]

## The side streets alone, with the joins they have among themselves and with the roads, and what is told of them: the
## layer without its drives, paths and steps, which come after them. Those have tests of their own, below.
var _side: MapStreets
var _all_joins_of: Array[Array] = []    # as _joins_of, for every street of the layer and all its joins

## False, with the test failed, when there is no layer to look at.
func _has_layer() -> bool:
	if not _is_loaded():
		return false
	if _built.streets == null:
		fail_test("the map has no side streets: %s" % _built.streets_fault)
		return false
	if _joins_of.is_empty():
		_take_layer()
	return true

func _take_layer() -> void:
	# The roads and what is kept out of are taken as the check of the layer takes them.
	var bars := MapStreetChecks.Bars.new(_built)
	_on_ground = bars.on_ground
	_on_ground_road = bars.on_ground_road
	_barred = bars.barred
	_barred_name = bars.barred_name
	_barred_kind = bars.barred_kind
	_barred_clear = bars.clear
	for bar in MapStreets.kept_out_of(_built, false):
		_no_go.append(bar["ring"])
		_no_go_name.append(bar["name"])
	_side = MapStreets.new()
	var areas := {}
	for area in _built.data.areas:
		areas[area["id"]] = true
	for street in _built.streets.streets:
		if street.kind != &"local" or street.area == &"":
			break    # the side streets are first
		_side.streets.append(street)
	for join in _built.streets.joins:
		if join.street < _side.streets.size() and join.with_street < _side.streets.size():
			_side.joins.append(join)
	_side.changed = _built.streets.changed.filter(func(entry: Dictionary) -> bool: return areas.has(entry["area"]))
	_side.left_out = _built.streets.left_out.filter(func(entry: Dictionary) -> bool: return entry["what"] == &"pin" or entry["what"] == &"block")
	_joins_of = _by_street(_side)
	_all_joins_of = _by_street(_built.streets)

func _by_street(layer: MapStreets) -> Array[Array]:
	var out: Array[Array] = []
	out.resize(layer.streets.size())
	for join in layer.joins:
		out[join.street].append([join.street_m, join])
		if join.with_street >= 0:
			out[join.with_street].append([join.with_m, join])
	return out

func _lines_of(streets: Array[MapStreets.Street]) -> Array[PackedVector2Array]:
	var out: Array[PackedVector2Array] = []
	for street in streets:
		out.append(street.line)
	return out

func _box_of(line: PackedVector2Array) -> Rect2:
	var box := Rect2(line[0], Vector2.ZERO)
	for p in line:
		box = box.expand(p)
	return box

## The height of a street at a place along it.
func _height_on(street: MapStreets.Street, metres: float) -> float:
	var walked := 0.0
	for i in range(1, street.line.size()):
		var step := street.line[i - 1].distance_to(street.line[i])
		if walked + step >= metres and step > 0.0:
			return lerpf(street.heights[i - 1], street.heights[i], clampf((metres - walked) / step, 0.0, 1.0))
		walked += step
	return street.heights[street.heights.size() - 1]

## The places where two lines cross.
func _crossings_of(a: PackedVector2Array, b: PackedVector2Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in range(1, a.size()):
		for k in range(1, b.size()):
			var at: Variant = Geometry2D.segment_intersects_segment(a[i - 1], a[i], b[k - 1], b[k])
			if at != null:
				out.append(at)
	return out

## Whether a street has a join at a place, to within twice SAME_JOIN_M: with this street, or with a road. Where
## two roads meet, the join names one of them.
func _has_join(street: int, at: Vector2, with_street: int) -> bool:
	var line := _built.streets.streets[street].line
	for entry: Array in _all_joins_of[street]:
		var join: MapStreets.Join = entry[1]
		var is_it := join.with_road != &"" if with_street < 0 else \
			(join.with_street == with_street and join.street == street) or (join.street == with_street and join.with_street == street)
		if is_it and MapStreets.place_on(line, entry[0]).distance_to(at) <= 2.0 * MapStreets.SAME_JOIN_M:
			return true
	return false

func test_a_map_has_side_streets_only_when_they_are_asked_for() -> void:
	if not _has_layer():
		return
	assert_null(_probed.streets, "built as before, a map has no layer of side streets")
	assert_gt(_side.streets.size(), 800, "the city has its side streets")
	var ids := {}
	for street in _side.streets:
		ids[street.id] = true
		assert_eq(street.kind, &"local", "%s is a street for cars" % street.id)
		assert_eq(street.heights.size(), street.line.size(), "%s has a height at each of its points" % street.id)
		assert_true(_built.data.areas.any(func(area: Dictionary) -> bool: return area["id"] == street.area), "%s is in an area of the map" % street.id)
	assert_eq(ids.size(), _side.streets.size(), "no two streets have one id")

## The side streets as they came out when they were last meant to change. They are fixed for what is laid after them and
## for the owner's notes, so whatever moves one by accident fails here. A task that means to move them renews these
## figures from the test's own output, and says so.
const SIDE_STREETS := 1351
const SIDE_METRES := 268312.3
const SIDE_JOINS := 2784
## Renewed for the owner's round 3 note 3: one street of Lincoln-Lemington-Belmar ends 9 m sooner, short of where Route 28 goes on.
## Renewed for round 4's Panther Hollow Bridge: the Boulevard of the Allies ends at a junction with its road and no longer
## free, so Oakland's first street off it starts 1 m farther along, and the next, of 256 m, no longer has room beside it.
## Renewed for round 4's dead ends: South Bouquet Street and Aylesboro Avenue from South Negley to Shady Avenue are
## roads, and Beechwood Boulevard goes on 109 m to Greenfield Avenue, so the streets of Oakland, Squirrel Hill and
## Greenfield are laid around them, and those of the areas laid after them (the Hill District, Hazelwood, Glen Hazel) follow.
## Renewed for round 4's roads that lay on each other: Second Avenue, the Parkway East beside it and Ohio River Boulevard
## were moved up to 14 m, and the streets that start from them in Downtown, Uptown, Oakland, Hazelwood, Manchester and
## Marshall-Shadeland start from where they are now (22 streets of 1,319; none of those areas loses 1 % of its metres).
## Renewed for round 4's bends: the five parkways were moved where a car could not hold a bend, mostly by 1 or 2 m, and
## the streets that lie along them start and end where they are now (29 streets of 1,319; no area loses 1 % of its
## metres). West General Robinson Street lies 10 m farther from the Parkway North.
## Renewed after the review of round 4's roads: the Parkway East ends where it first comes to William Penn Highway,
## 520 m of its row left out, and Monroeville's streets are laid without that part: 17 > 16 of them, 4,575 > 3,605 m,
## 0.85 of its ground still filled. No other area changes.
## Renewed for round 4's landmarks: the streets keep 6 m from 67 new ones and out of ten new parks and cemeteries, Canton
## Avenue is laid, and Beechview, Knoxville, Banksville and Mt. Oliver have blocks of their own. No area but Allegheny
## Center loses 5 % of its metres, and of the streets with a name only the last
## 6 m of Schenley Drive move, which no path joins now.
## Renewed after the review of those landmarks: the Georgia Avenue Bridge stands at its row, 44 m from where it was, and
## Knoxville's streets by it are laid anew: 11 > 12 of them, 1,702 > 1,709 m. No other line moves. Grimes Avenue keeps
## its own, but one of them meets it elsewhere, and its heights change by up to 5 m.
## Renewed for round 4's streets by the water: none lies lower than the lowest road by the water now. The 79 that did
## are higher, by up to 5.6 m, but for one that went, and five that join them are up to 0.5 m higher at that end. Two
## blocks of Marshall-Shadeland, 157 m together, could not be raised and went: 19 > 18 streets, 4,450 > 4,293 m, 0.77
## of its ground still filled. No other line moves.
## Renewed for the ids that no count makes: 1,333 streets, paths and flights that have no pin are named by the middle of
## their lines ("st:shadyside:1840_-312"), as are the 62 blocks left out. No line, height or join changes.
## Renewed for round 5's landmarks at their real spots: the stand-ins they take the place of are gone, and streets are
## laid where those stood. Mt. Oliver 4 > 8 streets, 476 > 1,126 m; Hazelwood 16 > 20, 2,639 > 3,020 m; Brookline
## 36 > 37, 7,862 > 7,873 m; one flight of steps in Arlington lies elsewhere. No street with a name moves,
## but the last 11 of the 28 heights of Otillia Street in Mt. Oliver are lower, by up to 3.0 m at its end.
const SIDE_HASH := "46c22322f19d822b108be24351776d2377fc2b6b51b0b919a613a7c750aa1167"

func test_the_side_streets_their_heights_and_their_joins_are_those_that_were_last_meant() -> void:
	if not _has_layer():
		return
	var all := []
	for street in _side.streets:
		all.append([String(street.id), street.name, String(street.area), street.line, street.heights])
	for join in _side.joins:
		all.append([join.street, join.street_m, String(join.with_road), join.with_street, join.with_m])
	var hashed := HashingContext.new()
	hashed.start(HashingContext.HASH_SHA256)
	hashed.update(var_to_bytes(all))
	assert_eq(_side.streets.size(), SIDE_STREETS, "streets")
	assert_almost_eq(_length(_lines_of(_side.streets)), SIDE_METRES, 0.1, "metres")
	assert_eq(_side.joins.size(), SIDE_JOINS, "joins")
	assert_eq(hashed.finish().hex_encode(), SIDE_HASH, "every line, height and join")

func test_the_roads_and_the_drive_times_are_built_from_files_that_never_name_the_side_streets() -> void:
	for file: String in ["map_roads", "map_graph", "map_grades"]:
		var source := FileAccess.get_file_as_string("res://src/map/%s.gd" % file)
		assert_ne(source, "", "%s.gd can be read" % file)
		assert_false(source.contains("MapStreet"), "%s.gd names no class of the side streets" % file)
		assert_false(source.contains(".streets"), "%s.gd asks no map for its side streets" % file)

func test_every_listed_drive_takes_the_same_time_with_the_side_streets_as_without() -> void:
	if not _has_layer():
		return
	assert_eq(_built.data.targets.size(), 13, "the list has its drives: twelve until the owner's round 3 note 3")
	for target in _built.data.targets:
		var kinds: Array[StringName] = []
		kinds.assign(target.get("kinds", []))
		var with := _built.roads.drive_time(target["from"], target["to"], kinds)
		assert_true(is_finite(with), "%s to %s can be driven" % [target["from"], target["to"]])
		assert_almost_eq(with, _probed.roads.drive_time(target["from"], target["to"], kinds), 0.001, "%s to %s" % [target["from"], target["to"]])

func test_every_drive_between_two_stops_of_the_page_takes_the_same_time_with_the_side_streets_as_without() -> void:
	if not _has_layer():
		return
	var stops: Array[StringName] = []
	for id: StringName in _built.data.anchors:
		if _built.data.anchors[id]["routable"]:
			stops.append(id)
	assert_gt(stops.size(), 20, "the page has its stops")
	var differ := PackedStringArray()
	var driven := 0
	for i in stops.size():
		for j in range(i + 1, stops.size()):
			var with := _built.roads.drive_time(stops[i], stops[j])
			var without := _probed.roads.drive_time(stops[i], stops[j])
			driven += 1 if is_finite(with) else 0
			if is_finite(with) != is_finite(without) or (is_finite(with) and absf(with - without) > 0.001):
				differ.append("%s to %s: %.3f s and %.3f s" % [stops[i], stops[j], with, without])
	assert_gt(driven, 200, "the stops can be driven between")
	assert_eq(differ.size(), 0, "drives that differ: %s" % ", ".join(differ.slice(0, 5)))

func test_no_place_of_the_map_is_put_on_a_side_street() -> void:
	if not _has_layer():
		return
	assert_eq(_built.roads.roads.size(), _probed.roads.roads.size(), "the layer adds no road")
	var names := {}
	for road in _built.roads.roads:
		names[road.id] = true
	for street in _side.streets:
		assert_false(names.has(street.id), "%s is no road of the map" % street.id)
	for id: StringName in _built.data.anchors:
		# A place is by a road when it can be driven from to itself: the layer changes that for none.
		assert_eq(is_finite(_built.roads.drive_time(id, id)), is_finite(_probed.roads.drive_time(id, id)), "%s is by a road as before" % id)
		for kinds: Array[StringName] in [[&"main"] as Array[StringName], [&"local"] as Array[StringName]]:
			assert_almost_eq(_built.roads.route_length(id, id, kinds), _probed.roads.route_length(id, id, kinds), 0.001, "%s is put where it was" % id)

## The streets that are kept beside a road, nearer to it than the rest may be, each with the names of those roads: Jackson
## Street, for the owner's round 3 note 1.
const KEPT_BESIDE: Dictionary = {"pin:highland-park-jackson-street": ["Stanton Avenue"]}

## The same as the rules take it: the place of each among `streets` -> the lines of those roads.
func _kept_among(streets: Array[MapStreets.Street]) -> Dictionary:
	var out := {}
	for i in streets.size():
		var names: Array = KEPT_BESIDE.get(String(_pin_id(streets[i].id)), [])
		if names.is_empty():
			continue
		out[i] = []
		for k in _on_ground.size():
			if _road(_on_ground_road[k])["name"] in names:
				out[i].append(_on_ground[k])
	return out

func _is_kept(id: StringName) -> bool:
	return _built.data.areas.any(func(area: Dictionary) -> bool: return area["streets"].get("keep_beside", {}).has(_pin_id(id)))

func test_the_side_streets_of_the_whole_city_keep_the_rules_of_the_laying_among_themselves_and_with_the_roads() -> void:
	if not _has_layer():
		return
	_assert_no_faults(_lines_of(_side.streets), _on_ground, "the city as one", _barred + _no_go, _barred_clear, _kept_among(_side.streets))

func test_the_side_streets_of_each_area_keep_the_rules_of_the_laying_with_all_that_is_round_them() -> void:
	if not _has_layer():
		return
	var boxes: Array[Rect2] = []
	for street in _side.streets:
		boxes.append(_box_of(street.line))
	var road_boxes: Array[Rect2] = []
	for line in _on_ground:
		road_boxes.append(_box_of(line))
	var bars := _barred + _no_go
	var with_streets := 0
	for area in _built.data.areas:
		var own: Array[PackedVector2Array] = []
		var own_streets: Array[MapStreets.Street] = []
		var reach := Rect2()
		for i in boxes.size():
			if _side.streets[i].area == area["id"]:
				own.append(_side.streets[i].line)
				own_streets.append(_side.streets[i])
				reach = boxes[i] if reach == Rect2() else reach.merge(boxes[i])
		if own.is_empty():
			continue
		with_streets += 1
		reach = reach.grow(MapStreetLaying.KNOWN_M)
		var round_it: Array[PackedVector2Array] = []
		for i in _on_ground.size():
			if road_boxes[i].intersects(reach):
				round_it.append(_on_ground[i])
		for i in boxes.size():
			if _side.streets[i].area != area["id"] and boxes[i].intersects(reach):
				round_it.append(_side.streets[i].line)
		var near_bars: Array[PackedVector2Array] = []
		var near_clear := PackedFloat32Array()
		for k in bars.size():
			if _box_of(bars[k]).intersects(reach):
				near_bars.append(bars[k])
				near_clear.append(_barred_clear[k] if k < _barred_clear.size() else 0.0)
		# A street of another area may hang by a road that lies beyond the reach: whether it is loose is asked of the city as one.
		var rules := Rules.new(own, round_it, near_bars, near_clear)
		rules.kept = _kept_among(own_streets)
		var faults := rules.beside() + rules.close_junctions() + rules.short_ends() + rules.stopped_short() + rules.kept_out() + rules.itself()
		assert_eq(faults.size(), 0, "%s: %s" % [area["id"], ", ".join(faults.slice(0, 4))])
	assert_gt(with_streets, 60, "most areas have side streets")

func test_every_side_street_lies_inside_its_area_or_ends_just_outside_it() -> void:
	if not _has_layer():
		return
	var outside := PackedStringArray()
	for street in _side.streets:
		if street.name != "":
			continue    # a pin lies where the reference table has it: the next test
		var rings: Array[PackedVector2Array] = _built.areas_game[street.area]
		for p in MapGeo.resample(street.line, 5.0):
			if not rings.any(func(ring: PackedVector2Array) -> bool: return MapGeo.point_in_polygon(p, ring)) \
					and rings.all(func(ring: PackedVector2Array) -> bool: return MapGeo.distance_to_polyline(p, ring) > OUTSIDE_M + 0.01):
				outside.append("%s at %s" % [street.id, p.round()])
				break
	assert_eq(outside.size(), 0, "streets outside their areas: %s" % ", ".join(outside.slice(0, 5)))

## An end of a pin may leave its line for this far: it is carried on to a line ahead or to another free end
## (27 m), or bent to a junction that it would pass too near.
const END_M := 45.0

## Where a pin's street is not where the table has its pin, as words: or "" when it is. `joins` are the metres
## along it of its joins, `lines` its pin's line in the table and those of the pins laid as one with it.
## It may be moved MapStreets.PIN_MOVE_M to one side, all of it. More only in two places. In the last END_M of
## an end, which may be carried on: to the end of the road of its name, MapStreets.PIN_SAME_M off, at most.
## And within BEND_BACK_M of a join that it is bent to: JUNCTION_M more, and only when it is back within
## PIN_MOVE_M of its line BEND_BACK_M from that join on the same side, or ends before.
func _off_its_pin(street: PackedVector2Array, joins: PackedFloat32Array, lines: Array) -> String:
	var length := MapGeo.polyline_length(street)
	var places := MapGeo.resample(street, 5.0)
	var walked := PackedFloat32Array()
	var least := PackedFloat32Array()
	for n in places.size():
		walked.append(0.0 if n == 0 else walked[n - 1] + places[n].distance_to(places[n - 1]))
		var gap := INF
		for line: PackedVector2Array in lines:
			gap = minf(gap, MapGeo.distance_to_polyline(places[n], line))
		least.append(gap)
	var held := 0
	for n in places.size():
		var may := MapStreets.PIN_MOVE_M + 0.5
		if minf(walked[n], length - walked[n]) <= END_M:
			may = MapStreets.PIN_SAME_M + 0.5
		elif least[n] > may:
			for join in joins:
				var side := signf(walked[n] - join)
				if absf(walked[n] - join) > MapStreetLaying.BEND_BACK_M or side == 0.0:
					continue
				# Back on its line where the bend is over.
				for m in places.size():
					var from_join := (walked[m] - join) * side
					if from_join >= MapStreetLaying.BEND_BACK_M and from_join <= MapStreetLaying.BEND_BACK_M + 10.0 and least[m] <= MapStreets.PIN_MOVE_M + 0.5:
						may = MapStreets.PIN_MOVE_M + MapStreetLaying.JUNCTION_M + MapStreetLaying.SPARE_M + 0.5
		held += 1 if may <= MapStreets.PIN_MOVE_M + 0.5 else 0
		if least[n] > may:
			return "is %.1f m from its pin's line at %.0f m of %.0f, where it may be %.1f m" % [least[n], walked[n], length, may]
	return ""

func test_a_pinned_street_lies_where_the_reference_table_has_it_or_as_far_to_one_side_as_a_pin_may_be_moved() -> void:
	if not _has_layer():
		return
	var pins := {}    # the id of a pin -> its line, and the lines of the pins that are laid as one street with it
	var name_of := {}
	for pin in _built.ref.pins():
		name_of[pin["id"]] = pin["name"]
		pins[pin["id"]] = [_built.warp.line_to_game(pin["line"])]
	for entry in _side.changed:
		if entry.has("street"):
			pins[entry["street"]].append(pins[entry["id"]][0])
	var laid := 0
	var long := 0
	var off := PackedStringArray()
	var loose := PackedStringArray()
	for i in _side.streets.size():
		var street := _side.streets[i]
		if street.name == "":
			continue
		laid += 1
		var id := StringName(String(street.id).get_slice(":", 0) + ":" + String(street.id).get_slice(":", 1))
		assert_true(name_of.has(id), "%s is of a pin of the table" % street.id)
		assert_eq(name_of.get(id, ""), street.name, "%s has its pin's name" % street.id)
		if not pins.has(id):
			continue
		var joins := PackedFloat32Array()
		for entry: Array in _joins_of[i]:
			joins.append(entry[0])
		var fault := _off_its_pin(street.line, joins, pins[id])
		if fault != "":
			off.append("%s (%s) %s" % [street.id, street.name, fault])
		# The measure is tight: the same street 25 m to one side of where it lies, the side away from its
		# pin's line, is not where the table has it. To one side of the way it runs over the 50 m about its
		# middle: Fairland Street has a stretch of 20 m across there, and along that it would be moved up its own line.
		var length := MapGeo.polyline_length(street.line)
		if length >= 100.0:
			long += 1
			var mid := MapStreets.place_on(street.line, length / 2.0)
			var side := ((MapStreets.place_on(street.line, length / 2.0 + 25.0) - MapStreets.place_on(street.line, length / 2.0 - 25.0)).normalized()).orthogonal() * 25.0
			var nearer := INF
			var farther := INF
			for line: PackedVector2Array in pins[id]:
				nearer = minf(nearer, MapGeo.distance_to_polyline(mid + side, line))
				farther = minf(farther, MapGeo.distance_to_polyline(mid - side, line))
			var moved := PackedVector2Array()
			for p in street.line:
				moved.append(p + (side if nearer >= farther else -side))
			if _off_its_pin(moved, joins, pins[id]) == "":
				loose.append("%s (%s)" % [street.id, street.name])
	assert_eq(off.size(), 0, "pins not where the table has them: %s" % ", ".join(off.slice(0, 5)))
	assert_eq(loose.size(), 0, "pin streets of 100 m or more that pass when moved 25 m aside, of %d: %s" % [long, ", ".join(loose.slice(0, 8))])
	assert_gt(long, 100, "most pin streets are that long")
	assert_gt(laid, 100, "pins are laid")

func test_a_pinned_street_keeps_40_m_from_every_road_and_pin_of_another_name_that_it_runs_beside_for_more_than_40_m_or_30_m_where_its_note_says_so() -> void:
	if not _has_layer():
		return
	var streets := _side.streets
	var others: Array[PackedVector2Array] = []
	var other_pin := PackedStringArray()
	var other_name := PackedStringArray()
	# What is in a tunnel is not there for a street, and a trail is no road to run beside.
	for i in _on_ground.size():
		others.append(_on_ground[i])
		other_pin.append("")
		other_name.append(String(_road(_on_ground_road[i])["name"]))
	for i in _barred.size():
		if _barred_kind[i] != &"trail":
			others.append(_barred[i])
			other_pin.append("")
			# By its road's name, as the notes have it: or by its id when it has none.
			var of_road := _road(StringName(_barred_name[i].trim_prefix("the bridge of ")))
			other_name.append(String(of_road["name"]) if String(of_road["name"]) != "" else String(of_road["id"]))
	for street in streets:
		if street.name != "":
			others.append(street.line)
			other_pin.append(String(street.id).get_slice(":", 0) + ":" + String(street.id).get_slice(":", 1))
			other_name.append(street.name)
	var boxes: Array[Rect2] = []
	for line in others:
		boxes.append(_box_of(line).grow(MapStreets.PIN_APART_M))
	# The pins whose note says that they keep 30 m from a line, and what the note names.
	var tight := {}
	for entry in _side.changed:
		var at := String(entry["what"]).find("it keeps 30 m from ")
		if at >= 0:
			tight[String(entry["id"])] = String(entry["what"]).substr(at + 19).get_slice(", not 40 m", 0).split(" and ")
	assert_gt(tight.size(), 3, "some pins keep 30 m")
	# And those that the map file keeps nearer to a line than that, for a note of the owner's, with the lines.
	var kept := {}
	for entry in _side.changed:
		var at := String(entry["what"]).find("it is kept by hand beside ")
		if at >= 0:
			assert_true(_is_kept(entry["id"]), "%s is kept by the map file" % entry["id"])
			kept[String(entry["id"])] = String(entry["what"]).substr(at + 26).get_slice(", nearer than 30 m", 0).split(" and ")
	assert_eq(kept.keys(), KEPT_BESIDE.keys(), "the streets that say so")
	for id: String in kept:
		assert_eq(Array(kept[id]), KEPT_BESIDE[id], "what %s says that it is kept beside" % id)
	var kept_beside := 0
	var is_near_named := {}
	var same_way := cos(deg_to_rad(MapStreets.PIN_BESIDE_DEG))
	var beside := PackedStringArray()
	var too_near := PackedStringArray()
	for street in streets:
		if street.name == "":
			continue
		var pin := String(street.id).get_slice(":", 0) + ":" + String(street.id).get_slice(":", 1)
		var places := MapGeo.resample(street.line, 5.0)
		var box := _box_of(street.line)
		for k in others.size():
			if other_pin[k] == pin or other_name[k] == street.name or not boxes[k].intersects(box):
				continue
			var other := others[k]
			var run := Vector3.ZERO    # x within 30 m, y within 40 m, z within 40 m and the room the making measures with
			var longest := Vector3.ZERO
			var span := Vector2(INF, -INF)    # from where to where along the other the places are that it is within 40 m of
			var is_jog := false
			for i in range(1, places.size()):
				var least := INF
				var least_at_all := INF    # as the making measures for its note: an end of the other counts too
				var least_m := 0.0
				var along := 0.0
				var way := (places[i] - places[i - 1]).normalized()
				for n in range(1, other.size()):
					var nearest := Geometry2D.get_closest_point_to_segment(places[i], other[n - 1], other[n])
					if absf(way.dot((other[n] - other[n - 1]).normalized())) > same_way:
						least_at_all = minf(least_at_all, places[i].distance_to(nearest))
					# A line whose own end is the nearest place lies ahead or behind: the pin carries it on.
					if absf(way.dot((other[n] - other[n - 1]).normalized())) > same_way and nearest != other[0] and nearest != other[other.size() - 1] \
							and places[i].distance_to(nearest) < least:
						least = places[i].distance_to(nearest)
						least_m = along + other[n - 1].distance_to(nearest)
					along += other[n - 1].distance_to(other[n])
				var step := places[i].distance_to(places[i - 1])
				span = Vector2(minf(span.x, least_m), maxf(span.y, least_m)) if least < MapStreets.PIN_APART_M else Vector2(INF, -INF)
				if least < MapStreets.PIN_APART_M and run.y + step >= longest.y:
					is_jog = span.y - span.x < 10.0
				run = Vector3(run.x + step if least < MapStreetLaying.NEAR_M else 0.0, run.y + step if least < MapStreets.PIN_APART_M else 0.0,
					run.z + step if least_at_all < MapStreets.PIN_APART_M + MapStreetLaying.SPARE_M else 0.0)
				longest = longest.max(run)
			if kept.get(pin, PackedStringArray()).has(other_name[k]) or kept.get(other_pin[k], PackedStringArray()).has(street.name):
				kept_beside += 1
				assert_gt(longest.x, MapStreets.PIN_BESIDE_FOR_M, "%s says that it is kept beside %s, and is" % [street.id, other_name[k]])
				continue    # how near it may be is asked with the other rules of the laying
			if longest.x > MapStreets.PIN_BESIDE_FOR_M:
				beside.append("%s (%s) beside %s for %.0f m" % [street.id, street.name, other_name[k], longest.x])
			# The room for measuring is here and not in the note: the making gives the note for more than 40 m as
			# it measures, and a run is measured 5 m at a time, from other places than these.
			if longest.y > MapStreets.PIN_BESIDE_FOR_M + 5.0:
				# 40 m, unless one of the two says that it keeps 30 m from the other.
				# Nor is it beside a jog of a few metres in a line that crosses it: 40 m is kept from what goes its way.
				if not tight.get(pin, PackedStringArray()).has(other_name[k]) and not tight.get(other_pin[k], PackedStringArray()).has(street.name) and not is_jog:
					too_near.append("%s (%s) within 40 m of %s for %.0f m" % [street.id, street.name, other_name[k], longest.y])
			# A note is true when the pin is near the line it names, or that line, a pin, is near this one, as the
			# making measures it.
			if longest.z > MapStreets.PIN_BESIDE_FOR_M - 5.0:
				is_near_named["%s|%s" % [pin, other_name[k]]] = true
				is_near_named["%s|%s" % [other_pin[k], street.name]] = true
	assert_eq(kept_beside, 1, "a street that is kept beside another line")
	assert_eq(beside.size(), 0, "pins that run beside: %s" % ", ".join(beside.slice(0, 6)))
	assert_eq(too_near.size(), 0, "pins that keep 30 m and do not say so: %s" % ", ".join(too_near.slice(0, 6)))
	var untrue := PackedStringArray()
	for pin: String in tight:
		for named: String in tight[pin]:
			if not is_near_named.has("%s|%s" % [pin, named]):
				untrue.append("%s from %s" % [pin, named])
	assert_eq(untrue.size(), 0, "pins that say they keep 30 m from a line and are not within 40 m of it: %s" % ", ".join(untrue.slice(0, 6)))

func test_no_side_street_is_in_the_water() -> void:
	if not _has_layer():
		return
	var wet := PackedStringArray()
	var water := MapStreetChecks.water_of(_built)
	for street in _built.streets.streets:
		var in_it := MapStreetChecks.in_the_water(_built, street, water)
		if not in_it.is_empty():
			wet.append("%s at %s" % [street.id, in_it["at"].round()])
	assert_eq(wet.size(), 0, "streets in the water: %s" % ", ".join(wet.slice(0, 5)))

func test_no_side_street_enters_a_ground_a_landmark_or_a_trailheads_lot() -> void:
	if not _has_layer():
		return
	assert_eq(_built.data.landmarks.filter(func(landmark: Dictionary) -> bool: return landmark["kind"] == &"trailhead").size(), 4, "the lots are among the landmarks")
	var inside := PackedStringArray()
	# A street of an area keeps out of every ground; a drive or a path of a park out of all but the parks with paths.
	for in_a_park: bool in [false, true]:
		var rings := MapStreetChecks.grounds_kept_out_of(_built, in_a_park)
		var boxes: Array[Rect2] = []
		for bar in rings:
			boxes.append(_box_of(bar["ring"]))
		for street in _built.streets.streets:
			if (street.ground != &"") != in_a_park:
				continue
			# It may run on a road drawn along the edge, no deeper in than that.
			var within := MapStreetChecks.inside(street, rings, boxes)
			if not within.is_empty():
				inside.append("%s in %s at %s" % [street.id, within["name"], within["at"].round()])
	assert_eq(inside.size(), 0, "streets inside: %s" % ", ".join(inside.slice(0, 5)))
	# No street is in a footprint, and none without a name in the ground kept clear round a landmark. One street
	# with a name passes nearer than that to a trailhead's lot, which the check lets through by the laying's rule.
	var standing := MapStreetChecks.Standing.new(_built)
	var near := PackedStringArray()
	var nearest := INF
	for street in _built.streets.streets:
		var by := MapStreetChecks.by_a_landmark(street, standing)
		if not by.is_empty():
			near.append("%s is %.1f m from %s" % [street.id, by["m"], by["name"]])
		for k in standing.footprint.size():
			if standing.box[k].intersects(_box_of(street.line)):
				nearest = minf(nearest, MapStreetChecks.gap_to(street.line, standing.footprint[k]))
	assert_eq(near.size(), 0, "streets too near a landmark: %s" % ", ".join(near.slice(0, 5)))
	assert_between(nearest, 0.5, MapStreets.LANDMARK_CLEAR_M - 1.0, "a street with a name is nearer to a lot than 6 m, and in none")

## The latitude and longitude of the real place that comes to `at` in the game.
func _real_place(map: BuiltMap, at: Vector2) -> Array:
	var real := at
	for again in 60:
		real += at - map.warp.to_game(real)
	assert_almost_eq(map.warp.to_game(real), at, Vector2.ONE * 0.05)
	return [LAT - rad_to_deg(real.y / MapGeo.EARTH_RADIUS_M), LON + rad_to_deg(real.x / (MapGeo.EARTH_RADIUS_M * cos(deg_to_rad(LAT))))]

func test_no_side_street_comes_within_6_m_of_a_landmark_but_a_trailheads_lot_has_nothing_round_it() -> void:
	# A church is put 3 m from the middle of a side street, and then a trailhead's lot in its place.
	var bare := _small(func(_files: Dictionary) -> void: pass)
	var street := PackedVector2Array()
	for s in MapStreets.make(bare).streets:
		if s.kind == &"local" and s.name == "" and MapGeo.polyline_length(s.line) > MapGeo.polyline_length(street):
			street = s.line
	var middle := MapStreets.place_on(street, MapGeo.polyline_length(street) * 0.5)
	var on := (MapStreets.place_on(street, MapGeo.polyline_length(street) * 0.5 + 5.0) - middle).normalized()
	var bearing := fposmod(rad_to_deg(on.angle()) + 90.0, 180.0)
	var at := _real_place(bare, middle + on.orthogonal() * 8.0)
	for kind: String in ["church", "trailhead"]:
		var map := _small(func(files: Dictionary) -> void:
			files["landmarks"].append({"id": "corner", "name": "The corner", "kind": kind, "real": at, "footprint_m": [16, 10], "bearing_deg": bearing, "height_m": 9, "source": "hand: made up"}))
		var footprint := MapGeo.footprint(map.landmarks_game[&"corner"], Vector2(16.0, 10.0), bearing)
		assert_almost_eq(_least_gap(street, footprint), 3.0, 0.3, "the street lay 3 m from where the %s is put" % kind)
		var nearest := INF
		for s in MapStreets.make(map).streets:
			nearest = minf(nearest, _least_gap(s.line, footprint))
		if kind == "church":
			assert_gt(nearest, MapGroundChecks.LANDMARK_CLEAR_M, "no street, path or flight of steps comes nearer to it")
			assert_lt(nearest, 80.0, "there are streets round it")
		else:
			assert_almost_eq(nearest, 3.0, 0.3, "the street stays where it was")

func test_no_side_street_meets_a_parkway_a_ramp_a_trail_or_a_bridge_and_one_may_pass_over_a_tunnel() -> void:
	if not _has_layer():
		return
	var met := PackedStringArray()
	for i in _side.streets.size():
		var street := _side.streets[i]
		var box := _box_of(street.line).grow(1.0)
		for k in _barred.size():
			if not _box_of(_barred[k]).intersects(box):
				continue
			if not _crossings_of(street.line, _barred[k]).is_empty():
				met.append("%s crosses %s" % [street.id, _barred_name[k]])
			for end: Vector2 in [street.line[0], street.line[street.line.size() - 1]]:
				if MapGeo.distance_to_polyline(end, _barred[k]) < 1.0:
					met.append("%s ends on %s" % [street.id, _barred_name[k]])
	assert_eq(met.size(), 0, "streets that meet what they may not: %s" % ", ".join(met.slice(0, 5)))
	var roads := {}
	for road in _built.roads.roads:
		roads[road.id] = road
	for join in _side.joins:
		if join.with_road != &"":
			var road: MapRoads.Road = roads[join.with_road]
			assert_false(MapStreetField.NOT_FOLLOWED.has(road.kind), "%s joins %s, a %s" % [_side.streets[join.street].id, road.id, road.kind])
			assert_false(road.in_span(join.with_m), "%s joins %s on its bridge or in its tunnel" % [_side.streets[join.street].id, road.id])

func test_a_street_keeps_12_m_from_the_centre_line_of_a_parkway_of_two_lanes_each_way_and_9_m_from_a_ramp_of_one() -> void:
	assert_eq(MapStreets.clear_of(2), 12.0, "two lanes of 3 m, half the street's own two, and 3 m of verge")
	assert_eq(MapStreets.clear_of(1), 9.0)
	assert_eq(MapStreets.clear_of(3), 15.0)

func test_every_street_drive_path_and_flight_keeps_clear_of_each_parkway_and_ramp_where_it_is_on_the_ground() -> void:
	if not _has_layer():
		return
	assert_eq(Array(_barred_clear).filter(func(clear: float) -> bool: return clear > 0.0).size(), 11, "the pieces of the parkways and the ramp that are on the ground")
	var near := PackedStringArray()
	var bars := MapStreetChecks.Bars.new(_built)
	for street in _built.streets.streets:
		var worst := MapStreetChecks.by_a_parkway(street, bars)
		if not worst.is_empty():
			near.append("%s is %.1f m from %s at %s" % [street.id, worst["m"], worst["name"], worst["at"].round()])
	assert_eq(near.size(), 0, "%d streets nearer a parkway than they may be: %s" % [near.size(), ", ".join(near.slice(0, 6))])

func test_no_street_drive_or_path_has_a_hook_a_fold_or_a_hairpin_and_nothing_has_crumbs() -> void:
	if not _has_layer():
		return
	var rules := Rules.new(_lines_of(_built.streets.streets), _on_ground)
	var crumbs := rules.crumbs()
	assert_eq(crumbs.size(), 0, "%d with crumbs: %s" % [crumbs.size(), ", ".join(crumbs.slice(0, 4))])
	var hooks := PackedStringArray()
	for i in _built.streets.streets.size():
		var street := _built.streets.streets[i]
		if street.kind == &"steps":
			continue    # a flight may turn as sharply as it likes
		for hook in rules.hooks_of(i):
			hooks.append("%s (%s): %s" % [street.id, street.name, hook])
	assert_eq(hooks.size(), 0, "%d hooks: %s" % [hooks.size(), "; ".join(hooks)])
	# A pinned street or a drive comes to the line it meets at a slant, not by a stretch across.
	var stubs := PackedStringArray()
	for i in _built.streets.streets.size():
		var street := _built.streets.streets[i]
		if street.name != "" and street.kind != &"steps":
			for stub in rules.stubs_of(i):
				stubs.append("%s (%s): %s" % [street.id, street.name, stub])
	assert_eq(stubs.size(), 0, "%d stubs: %s" % [stubs.size(), "; ".join(stubs)])

## The side streets that run beside a bike trail nearer than 25 m for more than 40 m, and for how many metres each
## does. One: Fort Duquesne Boulevard lay 6.3 m from the Strip Bike Trail at its nearest and within 25 m of it for
## 236 m. Moved the 15 m that a pin may be moved, it keeps 21.5 m from the trail, and 85 m of it are nearer than
## 25 m. That is the most it can have and be there.
const BESIDE_A_TRAIL := {"pin:central-business-district-fort-duquesne-boulevard": 85.0}

func test_a_pin_that_runs_beside_a_road_for_all_its_length_says_so_and_gives_no_piece_of_no_metres() -> void:
	var making := _among([[_line([Vector2(-100, 0), Vector2(700, 0)]), "Main Street"]])
	var notes := PackedStringArray()
	var laid := making.fit(_dense([Vector2(0, -20), Vector2(600, -20)]), "Water Street", notes)
	assert_eq(laid.size(), 0)
	assert_eq(notes[notes.size() - 1] if notes.size() > 0 else "", "all of it runs beside Main Street")

func test_what_is_said_of_a_pin_and_of_a_flight_left_out_reads_true() -> void:
	if not _has_layer():
		return
	var metres_said := RegEx.create_from_string("(\\d+) m of its (\\d+) m laid")
	var texts := PackedStringArray()
	for entry in _built.streets.changed:
		texts.append("%s: %s" % [entry["id"], entry["what"]])
	for entry in _built.streets.left_out:
		texts.append("%s: %s" % [entry["id"], entry["why"]])
	assert_gt(texts.size(), 150)
	for text in texts:
		assert_false(text.contains("the longest has 0 m"), "a piece of no metres is no piece: %s" % text)
		assert_false(text.contains("carried on to the street its end stops short of, it runs"), "no sentence: %s" % text)
		var found := metres_said.search(text)
		assert_true(found == null or int(found.get_string(1)) < int(found.get_string(2)), "none of it is missing: %s" % text)
	# No two flights left out stand in the list as the same.
	var seen := {}
	for line in MapCli.steps_lines(_built.streets, _built.data):
		if line.begins_with("    "):
			assert_false(seen.has(line.get_slice(": ", 0)), "two flights stand as%s" % line.get_slice(": ", 0))
			seen[line.get_slice(": ", 0)] = true
	assert_eq(seen.size(), 16)
	for entry in _built.streets.left_out:
		if entry["what"] == &"steps" and [&"pin:troy-hill-basin-street-steps", &"pin:perry-south-hawkins-street-steps"].has(entry["id"]):
			assert_true(entry.has("by"), "%s says what it lies by" % entry["id"])

func test_no_side_street_runs_beside_a_bike_trail_nearer_than_25_m_for_more_than_40_m() -> void:
	if not _has_layer():
		return
	var trails: Array[PackedVector2Array] = []
	for road in _built.roads.roads:
		if [&"strip_trail", &"great_allegheny_passage", &"great_allegheny_passage_south"].has(road.id):
			trails.append(road.line)
	assert_eq(trails.size(), 3, "the three bike trails; the eight ways to them are not counted")
	var found := {}
	var seen := 0
	for street in _side.streets:
		var longest := 0.0
		var nearest := INF
		for trail in trails:
			if not _box_of(trail).grow(25.0).intersects(_box_of(street.line)):
				continue
			seen += 1
			var run := 0.0
			var places := MapGeo.resample(street.line, 1.0)
			for k in range(1, places.size()):
				var gap := MapGeo.distance_to_polyline(places[k], trail)
				run = run + places[k].distance_to(places[k - 1]) if gap < 25.0 else 0.0
				longest = maxf(longest, run)
				nearest = minf(nearest, gap)
		if longest > 40.0:
			found[String(street.id)] = "%s (%s) runs within 25 m of a bike trail for %.0f m, and comes within %.1f m of it" % [street.id, street.name, longest, nearest]
			assert_true(BESIDE_A_TRAIL.has(String(street.id)), found[String(street.id)])
			assert_almost_eq(longest, float(BESIDE_A_TRAIL.get(String(street.id), 0.0)), 1.0, found[String(street.id)])
			assert_gt(nearest, 21.0, found[String(street.id)])
	assert_eq(found.size(), BESIDE_A_TRAIL.size(), "each street that is excepted still runs beside one")
	assert_gt(seen, 20, "streets near the trails were looked at")
	var boulevard := 0.0
	for street in _side.streets:
		boulevard += MapGeo.polyline_length(street.line) if street.name == "Fort Duquesne Boulevard" else 0.0
	assert_gt(boulevard, 550.0, "Fort Duquesne Boulevard is moved, not lost")

func test_every_street_drive_path_and_flight_can_be_reached_from_a_hand_drawn_road_by_way_of_joins() -> void:
	if not _has_layer():
		return
	var streets := _built.streets.streets
	assert_gt(_built.streets.joins.filter(func(join: MapStreets.Join) -> bool: return join.with_road != &"").size(), 300, "streets join the roads")
	var cut_off := PackedStringArray()
	for i in MapStreetChecks.cut_off(_built.streets):
		cut_off.append(String(streets[i].id))
	assert_eq(cut_off.size(), 0, "streets no road leads to: %s" % ", ".join(cut_off.slice(0, 8)))

func test_no_street_by_the_water_lies_lower_than_the_lowest_road_there() -> void:
	if not _has_layer():
		return
	var river := MapRiverside.of(_built)
	var by_water := 0
	for street in _built.streets.streets:
		if not river.is_by_water(street.line):
			continue
		by_water += 1
		var under: Dictionary = river.below(street.line, street.heights)
		assert_lte(under["m"], MapRiverside.SPARE_M, "metres that %s lies below the lowest road by the water, which is at %.2f m" % [street.id, under["road_m"]])
	assert_gt(by_water, 100, "streets, paths and flights by the water")
	# What could not be raised went, and is told: no street with a name, and nothing that a flight was made of.
	var went: Array[StringName] = []
	for entry in _built.streets.left_out:
		if String(entry["why"]).begins_with(MapStreetHeights.HELD_UP):
			went.append(entry["area"])
			assert_eq([entry["name"], entry["pin"], entry.has("pct"), entry.has("steps")], ["", &"", false, false], "%s: %s" % [entry["id"], entry["why"]])
	assert_eq(went, [&"marshall_shadeland", &"marshall_shadeland"] as Array[StringName], "blocks left out for it")

func test_between_two_joins_a_side_street_changes_slope_only_40_m_from_them_is_no_steeper_than_it_may_be_and_keeps_near_the_ground() -> void:
	if not _has_layer():
		return
	var every: Array[int] = []
	every.assign(range(_side.streets.size()))
	var found := _slopes(every, _joins_of, MapStreetChecks.slope_limit)
	assert_gt(found["steepest"], 5.0, "the city has hills")
	assert_gt(found["with_changes"], 20, "blocks over uneven ground change slope between their joins")
	assert_lt(found["with_changes"], found["blocks"] / 3, "and most blocks have one slope")
	gut.p("%d blocks, %d of them change slope between their joins; the steepest stretch rises %.1f in a hundred; the farthest is %.2f m from the ground" % [
		found["blocks"], found["with_changes"], found["steepest"], found["farthest"]])

## Asserts of these streets of the layer that they keep their slope from one join to the next, or change it only 40 m
## from a join and from each other, that they are no steeper than `most` gives for each, and that they keep near the
## ground. How steep a street is and how far from the ground are measured by the check of the layer, with
## MapStreetChecks.steepest() and off_the_ground(): the blocks are walked here only for where they change slope.
## Gives what there is, as {blocks, with_changes, steepest, farthest}.
func _slopes(which: Array[int], joins_of: Array[Array], most_of: Callable) -> Dictionary:
	var steep := PackedStringArray()
	var near := PackedStringArray()
	var far := PackedStringArray()
	var steepest := 0.0
	var farthest := 0.0
	var blocks := 0
	var with_changes := 0
	for i in which:
		var street := _built.streets.streets[i]
		var most: float = most_of.call(street)
		var its_steepest := MapStreetChecks.steepest(street)
		steepest = maxf(steepest, its_steepest["pct"])
		if its_steepest["pct"] > most + MapStreetChecks.PCT_SLACK:
			steep.append("%s from %.0f m: %.1f in a hundred" % [street.id, its_steepest["at_m"], its_steepest["pct"]])
		var off_it := MapStreetChecks.off_the_ground(_built, street)
		farthest = maxf(farthest, off_it["m"])
		if off_it["m"] > MapStreets.CUT_M:
			far.append("%s at %s: %.2f m" % [street.id, off_it["at"].round(), off_it["m"]])
		var along := PackedFloat32Array([0.0])
		for k in range(1, street.line.size()):
			along.append(along[k - 1] + street.line[k - 1].distance_to(street.line[k]))
		var stops := PackedFloat32Array([0.0, along[along.size() - 1]])
		for entry: Array in joins_of[i]:
			stops.append(entry[0])
		stops.sort()
		for k in range(1, stops.size()):
			var length := stops[k] - stops[k - 1]
			if length <= MapStreets.SAME_JOIN_M:
				continue
			blocks += 1
			# The places where the block changes slope: a point of the street after which it leaves the straight
			# line it was on. Every height it has is at a point.
			var places := PackedVector2Array([Vector2(stops[k - 1], _height_on(street, stops[k - 1]))])
			for n in range(1, along.size() - 1):
				if along[n] <= stops[k - 1] + 0.01 or along[n] >= stops[k] - 0.01:
					continue
				var here := Vector2(along[n], street.heights[n])
				var next := Vector2(minf(along[n + 1], stops[k]), _height_on(street, minf(along[n + 1], stops[k])))
				var slope := (here.y - places[places.size() - 1].y) / (here.x - places[places.size() - 1].x)
				if absf(next.y - (here.y + slope * (next.x - here.x))) > 0.03:
					places.append(here)
			places.append(Vector2(stops[k], _height_on(street, stops[k])))
			with_changes += 1 if places.size() > 2 else 0
			for n in range(1, places.size()):
				if places.size() > 2 and places[n].x - places[n - 1].x < MapStreets.KNOT_APART_M - 0.5:
					near.append("%s at %.0f m and %.0f m" % [street.id, places[n - 1].x, places[n].x])
	assert_eq(steep.size(), 0, "stretches too steep: %s" % ", ".join(steep.slice(0, 5)))
	assert_eq(near.size(), 0, "changes of slope under 40 m from each other or from a join: %s" % ", ".join(near.slice(0, 5)))
	assert_eq(far.size(), 0, "blocks too far above or below the ground: %s" % ", ".join(far.slice(0, 5)))
	return {"blocks": blocks, "with_changes": with_changes, "steepest": steepest, "farthest": farthest}

func test_at_a_join_a_street_a_drive_a_path_or_steps_are_as_high_as_what_they_meet() -> void:
	if not _has_layer():
		return
	var streets := _built.streets.streets
	var uneven := PackedStringArray()
	var apart := PackedStringArray()
	for join in _built.streets.joins:
		var here := _height_on(streets[join.street], join.street_m)
		var at := MapStreets.place_on(streets[join.street].line, join.street_m)
		if join.with_road != &"":
			assert_eq(join.with_street, -1, "a join is with a road or with a street")
			if absf(here - _built.roads.height_at(join.with_road, join.with_m)) > JOIN_LEVEL_M:
				uneven.append("%s and %s: %.2f m" % [streets[join.street].id, join.with_road, here - _built.roads.height_at(join.with_road, join.with_m)])
			if at.distance_to(_built_road_of(_built, join.with_road).at(join.with_m)) > MapStreets.SAME_JOIN_M:
				apart.append("%s and %s" % [streets[join.street].id, join.with_road])
		else:
			assert_lt(join.street, join.with_street, "the earlier street is named first")
			if absf(here - _height_on(streets[join.with_street], join.with_m)) > JOIN_LEVEL_M:
				uneven.append("%s and %s" % [streets[join.street].id, streets[join.with_street].id])
			if at.distance_to(MapStreets.place_on(streets[join.with_street].line, join.with_m)) > MapStreets.SAME_JOIN_M:
				apart.append("%s and %s" % [streets[join.street].id, streets[join.with_street].id])
	assert_eq(uneven.size(), 0, "joins that are not level: %s" % ", ".join(uneven.slice(0, 5)))
	assert_eq(apart.size(), 0, "joins whose two places are not one: %s" % ", ".join(apart.slice(0, 5)))

func test_no_side_street_crosses_or_touches_a_road_or_another_street_without_a_join() -> void:
	if not _has_layer():
		return
	assert_gt(_meetings_have_joins(0, _side.streets.size()), 2000, "the streets meet")

## Asserts that the streets of the layer from one index up to another have a join wherever one crosses or touches a
## road or a street before that other. Gives how many such places there are.
func _meetings_have_joins(from: int, to: int) -> int:
	var streets := _built.streets.streets.slice(0, to)
	var boxes: Array[Rect2] = []
	for street in streets:
		boxes.append(_box_of(street.line).grow(0.1))
	var road_boxes: Array[Rect2] = []
	for line in _on_ground:
		road_boxes.append(_box_of(line))
	var bare := PackedStringArray()
	var crossings := 0
	for i in streets.size():
		var ends := PackedVector2Array([streets[i].line[0], streets[i].line[streets[i].line.size() - 1]])
		for k in _on_ground.size() if i >= from else 0:
			if not road_boxes[k].intersects(boxes[i]):
				continue
			var places := _crossings_of(streets[i].line, _on_ground[k])
			for end in ends:
				if MapGeo.distance_to_polyline(end, _on_ground[k]) <= MapStreets.TOUCH_M:
					places.append(end)
			for at in places:
				crossings += 1
				if not _has_join(i, at, -1):
					bare.append("%s and %s at %s" % [streets[i].id, _on_ground_road[k], at.round()])
		for k in range(maxi(i + 1, from), streets.size()):
			if not boxes[k].intersects(boxes[i]):
				continue
			var places := _crossings_of(streets[i].line, streets[k].line)
			for end in ends:
				if MapGeo.distance_to_polyline(end, streets[k].line) <= MapStreets.TOUCH_M:
					places.append(end)
			for end: Vector2 in [streets[k].line[0], streets[k].line[streets[k].line.size() - 1]]:
				if MapGeo.distance_to_polyline(end, streets[i].line) <= MapStreets.TOUCH_M:
					places.append(end)
			for at in places:
				crossings += 1
				if not _has_join(i, at, k):
					bare.append("%s and %s at %s" % [streets[i].id, streets[k].id, at.round()])
	assert_eq(bare.size(), 0, "meetings without a join: %s" % ", ".join(bare.slice(0, 5)))
	return crossings

func test_a_suburb_has_side_streets_only_near_its_roads() -> void:
	if not _has_layer():
		return
	var far := PackedStringArray()
	var looked_at := 0
	for area in _built.data.areas:
		if area["level"] != &"suburb":
			continue
		for street in _side.streets:
			if street.area != area["id"] or street.name != "":
				continue
			looked_at += 1
			for p in MapGeo.resample(street.line, 10.0):
				var least := INF
				for line in _on_ground:
					least = minf(least, MapGeo.distance_to_polyline(p, line))
				# The laying lets a street go EDGE_REACH_M beyond its ground to end on a line just outside: so far
				# its last metres may be farther, and no more of it.
				var to_end := minf(p.distance_to(street.line[0]), p.distance_to(street.line[street.line.size() - 1]))
				var reach := MapStreets.SUBURB_REACH_M + (MapStreetLaying.EDGE_REACH_M if to_end < MapStreetLaying.EDGE_REACH_M else 0.0)
				if least > reach + 0.5:
					far.append("%s at %s: %.0f m" % [street.id, p.round(), least])
					break
	assert_gt(looked_at, 20, "the suburbs have side streets")
	assert_eq(far.size(), 0, "streets far from a suburb's roads: %s" % ", ".join(far.slice(0, 5)))

func test_every_pinned_street_is_found_by_its_id_as_laid_whole_as_changed_or_as_left_out_and_in_one_of_them_alone() -> void:
	if not _has_layer():
		return
	var layer := _side
	var laid := {}    # the id of a pin -> how many streets it is
	var laid_m := {}
	for street in layer.streets:
		if street.name != "":
			var id := String(street.id).get_slice(":", 0) + ":" + String(street.id).get_slice(":", 1)
			laid[id] = laid.get(id, 0) + 1
			laid_m[id] = float(laid_m.get(id, 0.0)) + MapGeo.polyline_length(street.line)
	var out := {}
	var lost := {}    # the id of a pin -> the metres of its blocks that were left out
	for entry in layer.left_out:
		for key: String in ["id", "name", "area", "why", "what"]:
			assert_true(entry.has(key), "what is left out has its %s" % key)
		assert_ne(entry["why"], "", "%s says why" % entry["id"])
		assert_false(String(entry["why"]).contains("only 0 m"), "%s says that nothing is left: %s" % [entry["id"], entry["why"]])
		assert_true(_built.data.areas.any(func(area: Dictionary) -> bool: return area["id"] == entry["area"]), "%s is of an area" % entry["id"])
		if entry["what"] == &"pin":
			out[String(entry["id"])] = out.get(String(entry["id"]), 0) + 1
		else:
			assert_true(entry.has("pin"), "the block %s says whose it is" % entry["id"])
			assert_eq(entry.get("pin", &"") != &"", entry["name"] != "", "the block %s has a pin's id when it has a pin's name, and then alone" % entry["id"])
			if entry.get("pin", &"") != &"":
				lost[String(entry["pin"])] = lost.get(String(entry["pin"]), 0.0) + entry["length_m"]
	var changed := {}
	var carried_by := {}
	for entry in layer.changed:
		for key: String in ["id", "name", "area", "what", "is_part"]:
			assert_true(entry.has(key), "what is changed has its %s" % key)
		assert_ne(entry["what"], "", "%s says what was done" % entry["id"])
		changed[String(entry["id"])] = changed.get(String(entry["id"]), 0) + 1
		if entry.has("street"):
			carried_by[String(entry["id"])] = String(entry["street"])
		# In part: a stretch of it was cut off, or a block of it was left out.
		if lost.has(String(entry["id"])):
			assert_true(entry["is_part"], "%s lost a block and is laid in part" % entry["id"])
	# What the table has of each pin. One that carries another is not measured here: the two lines are made one.
	var table_m := {}
	for pin in _built.ref.pins():
		table_m[String(pin["id"])] = MapGeo.polyline_length(_built.warp.line_to_game(pin["line"]))
	for id: String in carried_by:
		table_m[carried_by[id]] = 0.0
	var in_part := {}
	var said := PackedStringArray()
	var no_reason := PackedStringArray()
	var metres_said := RegEx.create_from_string("(\\d+) m of its (\\d+) m laid")
	for entry in layer.changed:
		if not entry["is_part"]:
			assert_null(metres_said.search(entry["what"]), "%s is not in part and does not say how much of it is laid" % entry["id"])
			continue
		in_part[String(entry["id"])] = true
		if entry.has("street"):
			continue
		# A pin in part says how many metres of it are laid, and they are, but never more than it has: a bend at an
		# end may make it a little longer. And it says why the rest is not laid.
		var found := metres_said.search(entry["what"])
		var id := String(entry["id"])
		if found == null and roundi(laid_m.get(id, 0.0)) >= roundi(table_m[id]) and table_m[id] > 0.0:
			pass    # none of it is missing: it says nothing of metres
		elif found == null or absf(float(found.get_string(1)) - minf(laid_m.get(id, 0.0), float(found.get_string(2)))) > 0.6 or (table_m[id] > 0.0 and absf(float(found.get_string(2)) - table_m[id]) > 0.6):
			said.append("%s: %.0f m of %.0f are laid, and it says: %s" % [id, laid_m.get(id, 0.0), table_m[id], entry["what"]])
		var what := String(entry["what"])
		if not (what.contains("cut ") or what.contains("left out") or what.contains("are not laid") or what.contains("stops at that line")):
			no_reason.append("%s: %s" % [id, entry["what"]])
	assert_eq(said.size(), 0, "pins in part whose metres laid are not as they say: %s" % "; ".join(said.slice(0, 5)))
	assert_eq(no_reason.size(), 0, "pins in part that do not say why: %s" % "; ".join(no_reason.slice(0, 5)))
	var short := PackedStringArray()
	for id: String in laid_m:
		if not in_part.has(id) and laid_m[id] < table_m[id] - MapStreets.PIN_SHORT_M - 0.5:
			short.append("%s: %.0f m of %.0f" % [id, laid_m[id], table_m[id]])
	assert_eq(short.size(), 0, "pins that are not said to be laid in part, and are more than 30 m short: %s" % ", ".join(short))
	var pins := 0
	var whole := 0
	var members := {}
	for area in _built.data.areas:
		for member: StringName in area["members"]:
			members[member] = true
	for pin in _built.ref.pins():
		var id := String(pin["id"])
		if pin["kind"] != &"street":
			assert_false(laid.has(id) or out.has(id) or changed.has(id), "%s is no street, and no side street is laid of it" % id)
			continue
		if not members.has(pin["of"]):
			continue
		pins += 1
		var is_whole: bool = laid.has(id) and not changed.has(id) and not out.has(id)
		whole += 1 if is_whole else 0
		assert_eq((1 if is_whole else 0) + changed.get(id, 0) + out.get(id, 0), 1,
			"%s (%s) is laid whole, or once in `changed`, or once in `left_out`: laid %d, changed %d, left out %d" % [id, pin["name"], laid.get(id, 0), changed.get(id, 0), out.get(id, 0)])
		if out.has(id):
			assert_false(laid.has(id), "%s is left out and has no street" % id)
		elif carried_by.has(id):
			assert_false(laid.has(id), "%s is laid as one with another and has no street of its own" % id)
			assert_true(laid.has(carried_by[id]), "%s is carried by a street that is there: %s" % [id, carried_by[id]])
		else:
			assert_true(laid.has(id), "%s is not left out and has a street" % id)
		if is_whole:
			assert_eq(laid[id], 1, "%s is whole and one street" % id)
			assert_false(lost.has(id), "%s is whole and lost no block" % id)
	for id: String in lost:
		assert_true(changed.has(id) or out.has(id), "%s lost a block and is in a list" % id)
	assert_gt(pins, 150, "the table has its pinned streets")
	assert_gt(pins - out.size(), pins * 3 / 4, "three pins in four are laid")
	assert_gt(whole, pins / 4, "and many just as the table has them")
	gut.p("%d pinned streets: %d whole, %d changed, %d left out" % [pins, whole, changed.size(), out.size()])

func test_a_block_left_out_is_kept_with_its_line() -> void:
	if not _has_layer():
		return
	var blocks := 0
	var too_steep := 0
	for entry in _side.left_out:
		if entry["what"] != &"block":
			continue
		blocks += 1
		var line: PackedVector2Array = entry["line"]
		assert_gt(line.size(), 1, "%s has its line" % entry["id"])
		assert_almost_eq(float(entry["length_m"]), MapGeo.polyline_length(line), 0.5, "%s has its length" % entry["id"])
		assert_true(entry.has("is_joined"), "%s says whether both its ends are joined" % entry["id"])
		if entry.has("pct"):
			too_steep += 1
			assert_gt(float(entry["pct"]), MapStreets.STREET_PCT, "%s was left out for its slope" % entry["id"])
		for street in _side.streets:
			if street.area == entry["area"] and street.line.size() == line.size() and street.line == line:
				fail_test("%s is laid and left out" % entry["id"])
	assert_gt(blocks, 20, "the hills leave blocks out")
	assert_gt(too_steep, 0, "some of them for their slope")

# --- The drives, the paths and the city steps of the real map ---

const PARKS: Array[StringName] = [&"highland_park", &"schenley_park", &"frick_park", &"riverview_park"]
## A path may go this far beyond its park, to a street at the edge.
const PATH_OUT_M := 40.0

## The streets of the layer of one kind that come after the side streets, by their places in it. The drives are &"local".
func _later(kind: StringName) -> Array[int]:
	var out: Array[int] = []
	for i in range(_side.streets.size(), _built.streets.streets.size()):
		if _built.streets.streets[i].kind == kind:
			out.append(i)
	return out

func _pins_of(kind: StringName) -> Dictionary:
	var out := {}
	for pin in _built.ref.pins():
		if pin["kind"] == kind:
			out[pin["id"]] = pin
	return out

## What a drive or a path must keep out of: all that a street must, but for the parks that have paths.
func _bars_in_a_park() -> Array[PackedVector2Array]:
	var parks := {}
	for ground in _built.data.grounds:
		if PARKS.has(ground["id"]):
			parks[ground["name"]] = true
	var out := _barred.duplicate()
	for k in _no_go.size():
		if not parks.has(_no_go_name[k]):
			out.append(_no_go[k])
	return out

func test_what_comes_after_the_side_streets_is_a_drive_of_a_park_a_path_of_a_park_or_steps_of_an_area() -> void:
	if not _has_layer():
		return
	assert_gt(_side.streets.size(), 1000, "the side streets come first")
	var drives := _pins_of(&"drive")
	var flights := _pins_of(&"steps")
	var ids := {}
	for i in range(_side.streets.size(), _built.streets.streets.size()):
		var street := _built.streets.streets[i]
		assert_false(ids.has(street.id), "%s is there once" % street.id)
		ids[street.id] = true
		assert_eq(street.heights.size(), street.line.size(), "%s has a height at each of its points" % street.id)
		match street.kind:
			&"local":
				var pin := StringName(":".join(String(street.id).split(":").slice(0, 2)))
				assert_true(drives.has(pin), "%s is for cars, and is a drive of the table" % street.id)
				assert_eq(street.name, drives.get(pin, {"name": ""})["name"], "%s has its name" % street.id)
				assert_eq(street.ground, &"schenley_park", "%s is of its park" % street.id)
			&"path":
				assert_true(PARKS.has(street.ground), "%s is of a park with paths" % street.id)
				assert_string_starts_with(String(street.id), "path:%s:" % street.ground)
			&"steps":
				assert_true(_built.data.areas.any(func(area: Dictionary) -> bool: return area["id"] == street.area), "%s is in an area" % street.id)
				assert_true(flights.has(street.id) or String(street.id).begins_with("steps:%s:" % street.area), "%s is of the table or made" % street.id)
			_:
				fail_test("%s is of no kind: %s" % [street.id, street.kind])
	for kind: StringName in [&"local", &"path", &"steps"]:
		assert_gt(_later(kind).size(), 4, "there are some of kind %s" % kind)

func test_a_street_has_an_area_or_a_park_and_never_both_and_so_has_what_is_said_of_one() -> void:
	if not _has_layer():
		return
	var areas := {}
	for area in _built.data.areas:
		areas[area["id"]] = true
	assert_true(areas.has(&"highland_park"), "one id is an area's and a park's, and the id alone does not tell which is meant")
	var counts := {&"local": [0, 0], &"path": [0, 0], &"steps": [0, 0]}    # of each kind, how many have an area and how many a park
	for street in _built.streets.streets:
		var in_area: bool = street.area != &""
		var in_park: bool = street.ground != &""
		assert_true(in_area != in_park, "%s has an area or a park, and not both: '%s', '%s'" % [street.id, street.area, street.ground])
		assert_true(not in_area or areas.has(street.area), "%s: %s is an area of the map" % [street.id, street.area])
		assert_true(not in_park or PARKS.has(street.ground), "%s: %s is a park with paths" % [street.id, street.ground])
		assert_true(in_park == (street.kind == &"path" or _pins_of(&"drive").has(_pin_id(street.id))), "%s: a path or a drive is of a park, and nothing else is" % street.id)
		counts[street.kind][1 if in_park else 0] += 1
	assert_eq(counts[&"path"][0] + counts[&"steps"][1], 0)
	assert_gt(counts[&"local"][1], 5, "the drives")
	assert_gt(counts[&"path"][1], 50)
	var told := 0
	for entry: Dictionary in _built.streets.changed + _built.streets.left_out:
		var in_park: bool = entry.get("ground", &"") != &""
		assert_true((entry["area"] != &"") != in_park, "%s is said to be of an area or of a park: %s" % [entry["id"], entry])
		assert_true(entry["area"] == &"" or areas.has(entry["area"]), "%s: %s is an area" % [entry["id"], entry["area"]])
		assert_true(in_park == _pins_of(&"drive").has(entry["id"]), "%s: what is said of a drive is of its park, and nothing else is" % entry["id"])
		told += 1 if in_park else 0
	assert_gt(told, 0, "something is said of a drive")

func _pin_id(id: StringName) -> StringName:
	return StringName(":".join(String(id).split(":").slice(0, 2)))

func test_every_drive_and_every_flight_of_the_table_is_laid_or_left_out_with_a_reason() -> void:
	if not _has_layer():
		return
	var laid_m := {}
	for i in _later(&"local") + _later(&"steps"):
		var street := _built.streets.streets[i]
		var pin := StringName(":".join(String(street.id).split(":").slice(0, 2)))
		laid_m[pin] = laid_m.get(pin, 0.0) + MapGeo.polyline_length(street.line)
	var out := {}
	for entry in _built.streets.left_out:
		if entry["what"] == &"steps" or entry["what"] == &"drive":
			assert_false(out.has(entry["id"]), "%s is left out once" % entry["id"])
			assert_ne(entry["why"], "", "%s says why" % entry["id"])
			out[entry["id"]] = entry["what"]
	var changed := {}
	for entry in _built.streets.changed:
		changed[entry["id"]] = entry
	for kind: StringName in [&"steps", &"drive"]:
		var pins := _pins_of(kind)
		assert_eq(pins.size(), 24 if kind == &"steps" else 6, "the table has its pins of kind %s" % kind)
		for id: StringName in pins:
			assert_ne(laid_m.has(id), out.has(id), "%s is laid or left out" % id)
			assert_true(not out.has(id) or out[id] == kind, "%s is left out as what it is" % id)
	for id: StringName in _pins_of(&"drive"):
		var table := MapGeo.polyline_length(_built.warp.line_to_game(_pins_of(&"drive")[id]["line"]))
		if laid_m.has(id) and laid_m[id] < table - MapStreets.PIN_SHORT_M:
			assert_true(changed.has(id) and changed[id]["is_part"], "%s has %.0f of %.0f m and says it is in part" % [id, laid_m[id], table])
			var what := String(changed.get(id, {"what": ""})["what"])
			assert_true(what.contains("cut ") or what.contains("left out") or what.contains("stops at that line"), "%s says why the rest is not laid: %s" % [id, what])
			assert_string_contains(what, "%.0f m of its %.0f m laid" % [laid_m[id], table])
	assert_eq(_later(&"local").size(), 6, "all six drives are laid")
	# A drive that lost a stretch is laid in part, though carrying its ends on may make up for the metres.
	var in_part := PackedStringArray()
	for id: StringName in changed:
		if laid_m.has(id):
			var what := String(changed[id]["what"])
			assert_false(what.contains("st:"), "%s names no street by its id: %s" % [id, what])
			if changed[id]["is_part"]:
				in_part.append(changed[id]["name"])
			else:
				assert_false(what.contains("cut "), "%s is not laid in part, and nothing is cut off: %s" % [id, what])
	in_part.sort()
	assert_eq(in_part, PackedStringArray(["East Circuit Road", "Greenfield Road", "Overlook Drive", "West Circuit Road"]))

func test_the_drives_keep_the_rules_of_the_streets_with_all_that_is_round_them() -> void:
	if not _has_layer():
		return
	var drives: Array[MapStreets.Street] = []
	for i in _later(&"local"):
		drives.append(_built.streets.streets[i])
		var pin: Dictionary = _pins_of(&"drive")[StringName(":".join(String(drives[-1].id).split(":").slice(0, 2)))]
		var joins := PackedFloat32Array()
		for entry: Array in _all_joins_of[i]:
			joins.append(entry[0])
		assert_eq(_off_its_pin(drives[-1].line, joins, [_built.warp.line_to_game(pin["line"])]), "", "%s is where the table has it" % drives[-1].id)
	_assert_no_faults(_lines_of(drives), _on_ground + _lines_of(_side.streets), "the drives", _bars_in_a_park(), _barred_clear)
	# A drive has its heights from the joins it has with roads, streets and drives. The paths come later and take theirs
	# from it, wherever along its slope they meet it.
	var joins_of := _all_joins_of.duplicate()
	for i in _later(&"local"):
		joins_of[i] = _all_joins_of[i].filter(func(entry: Array) -> bool:
			return entry[1].with_street < 0 or _built.streets.streets[entry[1].with_street].kind == &"local")
	_slopes(_later(&"local"), joins_of, MapStreetChecks.slope_limit)

func test_a_path_climbs_no_more_than_15_in_a_hundred_and_keeps_near_the_ground() -> void:
	if not _has_layer():
		return
	assert_eq(MapStreetChecks.slope_limit(_built.streets.streets[_later(&"path")[0]]), 15.0)
	var found := _slopes(_later(&"path"), _all_joins_of, MapStreetChecks.slope_limit)
	assert_gt(found["steepest"], 10.0, "the parks are hilly")
	gut.p("the steepest path rises %.1f in a hundred, the farthest is %.2f m from the ground" % [found["steepest"], found["farthest"]])

func test_a_path_lies_in_its_park_or_goes_just_beyond_it_to_a_street() -> void:
	if not _has_layer():
		return
	for i in _later(&"path"):
		var street := _built.streets.streets[i]
		var ring: PackedVector2Array = _built.grounds_game[street.ground]
		var outside := 0.0
		var most := 0.0
		for p in MapGeo.resample(street.line, 1.0):
			outside = 0.0 if MapGeo.point_in_polygon(p, ring) else outside + 1.0
			most = maxf(most, outside)
		assert_lte(most, PATH_OUT_M + STEP_M, "metres on end that %s is outside its park" % street.id)

func test_a_path_enters_no_water_no_other_ground_and_no_landmark_and_meets_no_parkway_trail_or_bridge_but_a_high_one() -> void:
	if not _has_layer():
		return
	var under: Array[StringName] = []
	var bars := _bars_in_a_park()
	for i in _later(&"path") + _later(&"steps"):
		var street := _built.streets.streets[i]
		var is_path := street.kind == &"path"
		var box := _box_of(street.line).grow(1.0)
		var not_here := bars if is_path else _barred + _no_go
		for k in not_here.size():
			var bar := not_here[k]
			if not _box_of(bar).intersects(box):
				continue
			if is_path and k < _barred.size() and _barred_name[k].begins_with("the bridge of ") and not MapStreetField.NOT_FOLLOWED.has(_barred_kind[k]):
				# Since round 4's Panther Hollow Bridge a path may pass under the bridge of a street, where the deck is high.
				var road := _built_road_of(_built, StringName(_barred_name[k].trim_prefix("the bridge of ")))
				for at in _crossings_of(street.line, bar):
					var room := _built.roads.height_at(road.id, MapStreets.metres_on(road.line, at)) - _built.heights.height_at(at)
					assert_gte(room, MapFootWays.HIGH_DECK_M - 0.5, "metres from the ground up to %s where %s passes under it" % [_barred_name[k], street.id])
					under.append(road.id)
				continue
			if bar[0] != bar[bar.size() - 1]:
				assert_eq(_crossings_of(street.line, bar).size(), 0, "%s crosses nothing it may not, near %s" % [street.id, box.get_center().round()])
				continue
			for p in MapGeo.resample(street.line, 2.0):
				if MapGeo.point_in_polygon(p, bar) and MapGeo.distance_to_polyline(p, bar) > ALONG_M + 0.01:
					fail_test("%s is in what it may not enter, at %s" % [street.id, p.round()])
					break
	assert_eq(under.filter(func(id: StringName) -> bool: return id != &"panther_hollow_bridge"), [] as Array[StringName], "bridges that a path passes under, but the Panther Hollow Bridge")
	assert_gt(under.size(), 0, "paths under that one")

func test_the_ground_is_open_to_paths_under_the_high_part_of_a_bridge_alone() -> void:
	if not _has_layer():
		return
	var road := _built_road_of(_built, &"panther_hollow_bridge")
	if road == null:
		return
	var span := road.spans[0]
	var low := MapFootWays.new(_built, MapStreets.new())._low_parts(road, span[0], span[1])
	assert_eq(low.size(), 2, "it is low by its two ends: %s" % [low])
	if low.size() != 2:
		return
	assert_almost_eq(low[0].x, float(span[0]), 0.01)
	assert_almost_eq(low[1].y, float(span[1]), 0.01)
	assert_gt(low[1].x - low[0].y, 40.0, "metres of open ground between them")
	for metres in range(ceili(span[0]), floori(span[1]) + 1):
		var room := _built.roads.height_at(road.id, metres) - _built.heights.height_at(road.at(metres))
		if room < MapFootWays.HIGH_DECK_M:
			assert_true(low.any(func(part: Vector2) -> bool: return metres >= part.x and metres <= part.y), "%d m along, %.1f m up, is kept out of" % [metres, room])

func test_drives_paths_and_steps_cross_a_road_a_street_or_each_other_only_at_a_join() -> void:
	if not _has_layer():
		return
	assert_gt(_meetings_have_joins(_side.streets.size(), _built.streets.streets.size()), 100, "they meet")

func test_a_path_ends_free_only_25_m_from_every_line_a_walker_could_step_to_and_twice_in_a_park_at_the_most() -> void:
	if not _has_layer():
		return
	var trails: Array[PackedVector2Array] = []
	for k in _barred.size():
		if _barred_kind[k] == &"trail":
			trails.append(_barred[k])
	assert_gt(trails.size(), 0, "there are trails")
	var free := {}
	for i in _later(&"path"):
		var street := _built.streets.streets[i]
		var length := MapGeo.polyline_length(street.line)
		for metres: float in [0.0, length]:
			if _all_joins_of[i].any(func(entry: Array) -> bool: return absf(entry[0] - metres) <= MapStreets.SAME_JOIN_M):
				continue
			free[street.ground] = free.get(street.ground, 0) + 1
			var tip := MapStreets.place_on(street.line, metres)
			for line in _on_ground + trails:    # a parkway is no line to step to, and does not count
				assert_gte(MapGeo.distance_to_polyline(tip, line), 24.9, "%s ends free, clear of the roads and the trails" % street.id)
			for k in _built.streets.streets.size():
				if k != i and _box_of(_built.streets.streets[k].line).grow(25.0).has_point(tip):
					assert_gte(MapGeo.distance_to_polyline(tip, _built.streets.streets[k].line), 24.9, "%s ends free, clear of %s" % [street.id, _built.streets.streets[k].id])
	for park: StringName in free:
		assert_lte(free[park], 2, "free ends in %s" % park)

func test_a_free_end_by_a_trail_is_by_a_line_and_one_by_a_parkway_is_not() -> void:
	var ways := MapFootWays.new(null, MapStreets.new())
	var roads: Array[MapRoads.Road] = []
	var data := MapData.new()
	for kind: StringName in [&"parkway", &"trail"]:
		var road := MapRoads.Road.new()
		road.kind = kind
		road.line = PackedVector2Array([Vector2(0.0, 200.0 * roads.size()), Vector2(100.0, 200.0 * roads.size())])
		road.along = PackedFloat64Array([0.0, 100.0])
		roads.append(road)
		data.roads.append({"id": kind, "name": "", "spans": [], "lanes_each_way": 2})
	ways.map = BuiltMap.new()
	ways.map.roads = MapRoads.new()
	ways.map.roads.roads = roads
	ways.map.data = data
	ways._take_roads()
	for south: float in [20.0, 220.0, 230.0]:
		ways.node_at.append(Vector2(50.0, south))
	assert_false(ways._is_by_a_line(0, 0), "20 m from a parkway")
	assert_true(ways._is_by_a_line(1, 0), "20 m from a trail")
	assert_false(ways._is_by_a_line(2, 0), "30 m from a trail")

func test_a_path_that_leaves_a_line_and_comes_back_to_it_goes_20_m_from_it() -> void:
	if not _has_layer():
		return
	var back := 0
	for i in _later(&"path"):
		var line := _built.streets.streets[i].line
		# What it meets that was there before it, road or street, by the metres along it.
		var stops: Array[Array] = []
		for entry: Array in _all_joins_of[i]:
			var join: MapStreets.Join = entry[1]
			var other := join.with_street if join.street == i else join.street
			stops.append([entry[0], join.with_road if join.with_road != &"" else _built.streets.streets[other].id, other])
		stops.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
		for k in range(1, stops.size()):
			if stops[k][1] != stops[k - 1][1] or (stops[k][2] >= 0 and _built.streets.streets[stops[k][2]].kind != &"local"):
				continue
			var its := PackedVector2Array()
			if stops[k][2] >= 0:
				its = _built.streets.streets[stops[k][2]].line
			else:
				for road in _built.roads.roads:
					its = road.line if road.id == stops[k][1] else its
			var farthest := 0.0
			for p in MapGeo.resample(MapStreets.piece_of(line, stops[k - 1][0], stops[k][0]), 1.0):
				farthest = maxf(farthest, MapGeo.distance_to_polyline(p, its))
			assert_gte(farthest, 20.0, "metres that %s goes from %s before it comes back to it" % [_built.streets.streets[i].id, stops[k][1]])
			back += 1
	assert_gt(back, 0, "some paths come back to the line that they left")

## The pieces that the paths of a park are in, each as its paths, by the joins they have with each other alone.
func _pieces(park: StringName) -> Array[Dictionary]:
	var left := {}
	for i in _later(&"path"):
		if _built.streets.streets[i].ground == park:
			left[i] = true
	var out: Array[Dictionary] = []
	while not left.is_empty():
		var piece := {}
		var next: Array[int] = [left.keys()[0]]
		while not next.is_empty():
			var path: int = next.pop_back()
			if not left.erase(path):
				continue
			piece[path] = true
			for entry: Array in _all_joins_of[path]:
				var join: MapStreets.Join = entry[1]
				next.append(join.with_street if join.street == path else join.street)
		out.append(piece)
	return out

func test_frick_park_has_many_paths_in_one_piece_with_ways_in_and_every_park_has_some() -> void:
	if not _has_layer():
		return
	for park in PARKS:
		var metres := 0.0
		var ways_in := PackedVector2Array()
		var free := 0
		var pieces := _pieces(park)
		for piece in pieces:
			for i: int in piece:
				var line := _built.streets.streets[i].line
				metres += MapGeo.polyline_length(line)
				var ends := [false, false]
				for entry: Array in _all_joins_of[i]:
					ends[0] = ends[0] or entry[0] <= MapStreets.SAME_JOIN_M
					ends[1] = ends[1] or entry[0] >= MapGeo.polyline_length(line) - MapStreets.SAME_JOIN_M
					var join: MapStreets.Join = entry[1]
					var other := join.with_street if join.street == i else join.street
					var at := MapStreets.place_on(line, entry[0])
					if (join.with_road != &"" or _built.streets.streets[other].kind == &"local") and not Array(ways_in).any(func(p: Vector2) -> bool: return p.distance_to(at) <= 2.0):
						ways_in.append(at)
				free += ends.count(false)
		gut.p("%s: %.0f m of paths in %d pieces, %d ways in, %d free ends" % [park, metres, pieces.size(), ways_in.size(), free])
		assert_gte(metres, 1500.0 if park == &"frick_park" else 500.0, "metres of paths in %s" % park)
		assert_gte(ways_in.size(), 3, "ways into %s" % park)
		if park == &"frick_park":
			assert_eq(pieces.size(), 1, "Frick Park's paths are one piece")
		var said := MapFootWays.of_park(_built, park)
		assert_almost_eq(float(said["paths_m"]), metres, 0.5, "the report's metres for %s" % park)
		assert_eq([said["pieces"], said["meetings"], said["free_ends"]], [pieces.size(), ways_in.size(), free], "and its pieces, meetings and free ends")

func test_a_flight_of_steps_has_a_street_or_a_road_at_both_ends_climbs_and_lies_on_the_ground() -> void:
	if not _has_layer():
		return
	var from_a_block := {}    # the ids of the flights that a block left out for its slope was made into
	for entry in _built.streets.left_out:
		if entry.has("steps"):
			from_a_block[entry["steps"]] = true
	var made_to_save_way := 0
	for i in _later(&"steps"):
		var steps := _built.streets.streets[i]
		var length := MapGeo.polyline_length(steps.line)
		for metres: float in [0.0, length]:
			assert_true(_all_joins_of[i].any(func(entry: Array) -> bool:
				var join: MapStreets.Join = entry[1]
				var other := join.with_street if join.street == i else join.street
				return absf(entry[0] - metres) <= MapStreets.SAME_JOIN_M and (join.with_road != &"" or _built.streets.streets[other].kind == &"local")), \
				"%s has a street or a road at %.0f m of %.0f" % [steps.id, metres, length])
		var pct := absf(steps.heights[0] - steps.heights[steps.heights.size() - 1]) / length * 100.0
		assert_between(pct, 10.0 if String(steps.id).begins_with("pin:") else 25.0, 100.0, "what %s rises in a hundred" % steps.id)
		var walked := 0.0
		for k in steps.line.size():
			walked += steps.line[k].distance_to(steps.line[k - 1]) if k > 0 else 0.0
			if walked >= 15.0 and walked <= length - 15.0:
				assert_almost_eq(steps.heights[k], _built.heights.height_at(steps.line[k]), 0.01, "%s lies on the ground at %.0f m" % [steps.id, walked])
		# A flight that was made to save way climbs from its foot to its head, tread by tread.
		if String(steps.id).begins_with("pin:") or from_a_block.has(steps.id):
			continue
		made_to_save_way += 1
		for k in range(1, steps.line.size()):
			var rise := steps.heights[k] - steps.heights[k - 1]
			var tread := steps.line[k].distance_to(steps.line[k - 1])
			assert_gte(rise, -MapCitySteps.FALL_M - 0.001, "metres that %s rises on its tread %d: it falls half a metre at the most" % [steps.id, k])
			assert_lte(rise, MapCitySteps.MADE_PCT.y / 100.0 * tread + 0.001, "metres that %s rises on its tread %d of %.1f m: no more than 100 in a hundred" % [steps.id, k, tread])
	assert_gt(made_to_save_way, 50, "the flights made to save way")

func test_steps_lie_within_12_m_of_a_street_or_a_road_for_no_more_than_20_m() -> void:
	if not _has_layer():
		return
	for i in _later(&"steps"):
		var steps := _built.streets.streets[i]
		var others: Array[PackedVector2Array] = []
		var box := _box_of(steps.line).grow(12.0)
		for line in _on_ground + _lines_of(_built.streets.streets.slice(0, i)) + _lines_of(_built.streets.streets.slice(i + 1)):
			if _box_of(line).intersects(box):
				others.append(line)
		for line in others:
			var run := 0.0
			var most := 0.0
			for p in MapGeo.resample(steps.line, 1.0):
				run = run + 1.0 if MapGeo.distance_to_polyline(p, line) < 12.0 else 0.0
				most = maxf(most, run)
			assert_lte(most, 22.0, "metres on end that %s is beside a line" % steps.id)

func test_a_flight_left_out_says_when_both_its_ends_come_to_one_street_and_when_none_is_near() -> void:
	if not _has_layer():
		return
	var why := {}
	for entry in _built.streets.left_out:
		if entry["what"] == &"steps":
			why[entry["id"]] = entry["why"]
	var near := _on_ground + _lines_of(_side.streets) + _lines_of(_built.streets.streets.filter(func(street: MapStreets.Street) -> bool: return street.kind == &"local"))
	var pins := _pins_of(&"steps")
	var none_near := 0
	for id: StringName in why:
		var line := _built.warp.line_to_game(pins[id]["line"])
		var least := [INF, INF]
		for other in near:
			least[0] = minf(least[0], MapGeo.distance_to_polyline(line[0], other))
			least[1] = minf(least[1], MapGeo.distance_to_polyline(line[line.size() - 1], other))
		assert_eq(String(why[id]).begins_with("no street or road is within 40 m"), maxf(least[0], least[1]) > 40.0, "%s: its ends are %.0f m and %.0f m from the nearest line, and it says: %s" % [id, least[0], least[1], why[id]])
		none_near += int(maxf(least[0], least[1]) > 40.0)
	assert_gt(none_near, 0)
	assert_eq(why.size(), WHY_NO_STEPS.size(), "flights left out")
	for id: StringName in WHY_NO_STEPS:
		assert_eq(why.get(id, ""), WHY_NO_STEPS[id], id)

## Why each flight of the table that is not laid is not. Each was looked at line by line: all that is within 40 m of its
## ends, and what a straight way there meets. When the side streets move, look again before a reason is changed.
const WHY_NO_STEPS: Dictionary = {
	&"pin:garfield-north-winebiddle-street-steps": BESIDE_A_STREET,
	&"pin:marshall-shadeland-dickson-street-steps": BESIDE_A_STREET,
	&"pin:perry-south-hawkins-street-steps": BESIDE_A_STREET,
	&"pin:carrick-highnote-way-steps": BESIDE_A_STREET,
	# The church in the Run stands at its north end since round 4, across every straight way from there to a street.
	&"pin:greenfield-anthony-street-steps": "no street or road that a straight way leads to and crosses nothing is within 40 m of its north end",
	&"pin:stanton-heights-57th-street-steps": "no street or road is within 40 m of its north-west end",
	&"pin:upper-lawrenceville-56th-street-steps": "no street or road is within 40 m of its north-west end",
	&"pin:bloomfield-ella-street-steps": "no street or road is within 40 m of its north end",
	&"pin:homewood-north-sterrett-street-steps": "no street or road is within 40 m of its south end",
	&"pin:troy-hill-basin-street-steps": "both its ends come to Troy Hill Road, and no other street or road is within 40 m of either",
	&"pin:polish-hill-jewel-street-steps": "both its ends come to Herron Avenue, and no other street or road is within 40 m of either",
	&"pin:perry-south-hawkins-street-steps-2": "both its ends come to Perrysville Avenue, and any other street or road within 40 m of either is nearest where it meets that one",
	&"pin:troy-hill-basin-street-steps-2": "on this map it rises 5 in a hundred from end to end, which is no flight of steps",
	&"pin:banksville-anise-street-steps": BESIDE_A_STREET,
	&"pin:spring-hill-city-view-lappe-lane-steps": "on this map it rises 7 in a hundred from end to end, which is no flight of steps",
	&"pin:california-kirkbride-hyena-way-steps": "on this map it rises 8 in a hundred from end to end, which is no flight of steps",
}
const BESIDE_A_STREET := "it would lie within 12 m of a side street for more than 20 m"

func test_a_link_of_a_flight_may_come_back_beside_the_flight_but_not_across_it() -> void:
	# From its last point a flight is joined to a line that lies beside its first stretch, 20 m from it, or beyond it.
	var flight := PackedVector2Array([Vector2(0, 0), Vector2(80, 0), Vector2(80, 20), Vector2(40, 20)])
	assert_false(MapCitySteps._crosses_itself(flight))
	assert_false(MapCitySteps._crosses_itself(flight + PackedVector2Array([Vector2(5, 20)])), "beside it")
	assert_true(MapCitySteps._crosses_itself(flight + PackedVector2Array([Vector2(40, -20)])), "across it")
	var ways := MapCitySteps.new(null, MapStreets.new())
	ways._add_way(PackedVector2Array([Vector2(5, 10), Vector2(5, 60)]), 0, MapCitySteps.NONE, 0.0)
	assert_eq(ways._with_end(flight, false), flight + PackedVector2Array([Vector2(5, 20)]))

func test_where_both_ends_of_a_flight_come_to_one_line_the_end_with_the_shorter_way_to_another_goes_there() -> void:
	var main := PackedVector2Array([Vector2(0, -100), Vector2(0, 100)])
	var flight := PackedVector2Array([Vector2(12, -20), Vector2(12, 20)])
	# The line past the flight's start is 30 m from it. For each place of the line past its end: the flight as joined.
	var first_moves := PackedVector2Array([Vector2(12, -50), Vector2(12, -20), Vector2(12, 20), Vector2(0, 20)])
	var last_moves := PackedVector2Array([Vector2(0, -20), Vector2(12, -20), Vector2(12, 20), Vector2(12, 45)])
	for one: Array in [[45.0, last_moves, "25 m and 30 m"], [58.0, first_moves, "38 m and 30 m"], [50.0, first_moves, "30 m at both"]]:
		var ways := MapCitySteps.new(null, MapStreets.new())
		for line in [main, PackedVector2Array([Vector2(5, -50), Vector2(100, -50)]), PackedVector2Array([Vector2(5, one[0]), Vector2(100, one[0])])]:
			ways._add_way(line, 0, MapCitySteps.NONE, 0.0)
		var joined := PackedVector2Array(Array(ways._reaching(flight)).map(func(p: Vector2) -> Vector2: return p.snappedf(0.01)))
		assert_eq(joined, one[1], one[2])
	var alone := MapCitySteps.new(null, MapStreets.new())
	alone.pin_name = PackedStringArray(["Main Street"])
	alone._add_way(main, 0, MapCitySteps.NONE, 0.0)
	assert_eq(alone._reaching(flight), PackedVector2Array(), "with no other line it is not laid")
	assert_string_starts_with(alone.why, "both its ends come to Main Street, and no other")

func test_a_flight_of_the_table_joins_two_lines_and_its_end_with_the_shorter_way_to_another_goes_there() -> void:
	if not _has_layer():
		return
	var laid := {}
	for i in _later(&"steps"):
		var steps := _built.streets.streets[i]
		if not String(steps.id).begins_with("pin:"):
			continue
		laid[steps.id] = steps
		var length := MapGeo.polyline_length(steps.line)
		var joined := [{}, {}]    # for each end, the roads and streets it joins
		for entry: Array in _all_joins_of[i]:
			var join: MapStreets.Join = entry[1]
			var other: Variant = join.with_road if join.with_road != &"" else _built.streets.streets[join.with_street if join.street == i else join.street].id
			joined[0 if entry[0] < length / 2.0 else 1][other] = true
		for other: Variant in joined[0]:
			assert_false(joined[1].has(other), "%s leaves %s and comes back to it" % [steps.id, other])
	assert_eq(laid.size(), 8, "flights of the table that are laid")
	assert_true(laid.has(&"pin:spring-hill-city-view-steine-street-steps"), "Steine Street, which comes to one side street at both its ends, is laid")
	# Mary Street comes to Josephine Street at both its ends.
	var mary := &"pin:south-side-slopes-mary-street-steps"
	assert_true(laid.has(mary), "Mary Street is laid")
	if not laid.has(mary):
		return
	var line := _built.warp.line_to_game(_pins_of(&"steps")[mary]["line"])
	var to_josephine := [INF, INF]
	var to_another := [INF, INF]
	for k in 2:
		var tip := line[0] if k == 0 else line[line.size() - 1]
		for road in _on_ground:
			to_another[k] = minf(to_another[k], MapGeo.distance_to_polyline(tip, road))
		for street in _side.streets:
			var apart := MapGeo.distance_to_polyline(tip, street.line)
			if street.name == "Josephine Street":
				to_josephine[k] = minf(to_josephine[k], apart)
			else:
				to_another[k] = minf(to_another[k], apart)
		assert_lt(to_josephine[k], to_another[k], "Josephine Street is nearest to end %d" % k)
	var moves := 0 if to_another[0] < to_another[1] else 1
	gut.p("Mary Street: %s m to Josephine Street, %s m to another line" % [to_josephine, to_another])
	assert_almost_eq(MapGeo.polyline_length(laid[mary].line), MapGeo.polyline_length(line) + to_josephine[1 - moves] + to_another[moves], 0.5, "the end with the shorter way to another line goes there")

func test_of_more_blocks_than_an_area_asks_for_the_steepest_are_made_into_steps() -> void:
	var layer := MapStreets.new()
	# Two streets 50 m apart: the one level, the other rises from 10 m above it to 40 m, which is 20 to 80 in a hundred.
	for one: Array in [[0.0, 0.0, 0.0], [50.0, 10.0, 40.0]]:
		var street := MapStreets.Street.new()
		street.kind = &"local"
		street.line = PackedVector2Array([Vector2(0, one[0]), Vector2(600, one[0])])
		street.heights = PackedFloat32Array([one[1], one[2]])
		layer.streets.append(street)
	# Blocks from the one to the other, where they rise 30, 60, 20, 40, 70 and 50 in a hundred; and one in each of two
	# other areas. The hill has a flight of the reference already, and the vale asks for none.
	for one: Array in [[100.0, &"hill"], [400.0, &"hill"], [0.0, &"hill"], [200.0, &"hill"], [500.0, &"hill"], [300.0, &"hill"], [150.0, &"flats"], [350.0, &"vale"]]:
		layer.left_out.append({"id": StringName("out:%.0f" % one[0]), "name": "", "area": one[1], "what": &"block", "why": "", "pct": 30.0, "is_joined": true,
			"length_m": 50.0, "line": PackedVector2Array([Vector2(one[0], 0), Vector2(one[0], 50)])})
	var ways := MapCitySteps.new(null, layer)
	ways.map = BuiltMap.new()
	ways.map.heights = _hillside(0.0, 0.0)
	ways.map.data = MapData.new()
	ways.map.data.areas = [{"id": &"hill", "streets": {"steps": 4}}, {"id": &"flats", "streets": {"steps": 2}}, {"id": &"vale", "streets": {}}]
	var real := MapStreets.Street.new()
	real.kind = &"steps"
	real.area = &"hill"
	layer.streets.append(real)
	for i in 2:
		ways._add_way(layer.streets[i].line, MapCitySteps.NONE, i, 0.0)
	ways._make_steps()
	var made := {}
	for entry in layer.left_out:
		if entry.has("steps"):
			made[entry["id"]] = entry["steps"]
	assert_eq(made, {&"out:500": &"steps:hill:500_25", &"out:400": &"steps:hill:400_25", &"out:300": &"steps:hill:300_25", &"out:150": &"steps:flats:150_25"})
	assert_eq(layer.streets.slice(3).map(func(street: MapStreets.Street) -> StringName: return street.id),
		[&"steps:hill:500_25", &"steps:hill:400_25", &"steps:hill:300_25", &"steps:flats:150_25"])

func test_a_block_left_out_for_its_slope_that_became_steps_tells_of_them() -> void:
	if not _has_layer():
		return
	var by_id := {}
	for i in _later(&"steps"):
		var steps := _built.streets.streets[i]
		by_id[steps.id] = steps
	var told := 0
	for entry in _built.streets.left_out:
		if not entry.has("steps"):
			continue
		told += 1
		assert_eq(entry["what"], &"block")
		assert_true(by_id.has(entry["steps"]), "%s became steps that are there" % entry["id"])
		assert_between(float(entry["length_m"]), 30.0, 100.0, "the metres of %s" % entry["id"])
		assert_true(entry["is_joined"], "%s has a join at both ends" % entry["id"])
		var line: PackedVector2Array = entry["line"]
		var steps: MapStreets.Street = by_id[entry["steps"]]
		assert_almost_eq(MapGeo.polyline_length(steps.line), float(entry["length_m"]), 0.5, "the steps are as long as %s" % entry["id"])
		for p in line:
			assert_lt(MapGeo.distance_to_polyline(p, steps.line), 0.05, "the steps lie on %s" % entry["id"])
	assert_gt(told, 4, "there are such blocks")

## Two streets of 600 m, one 60 m up the hill from the other, that meet only by a third at their west ends. The area
## round them asks for so many flights.
func _two_streets_on_a_hill(asked: int) -> MapCitySteps:
	var ways := MapCitySteps.new(null, MapStreets.new())
	ways.map = BuiltMap.new()
	ways.map.heights = _hillside(50.0, 180.0)
	ways.map.roads = MapRoads.new()
	ways.map.data = MapData.new()
	ways.map.data.areas = [{"id": &"hill", "streets": {"steps": asked}}]
	ways.map.areas_game = {&"hill": [PackedVector2Array([Vector2(-50, -50), Vector2(650, -50), Vector2(650, 110), Vector2(-50, 110), Vector2(-50, -50)])]}
	for line: PackedVector2Array in [PackedVector2Array([Vector2(0, 0), Vector2(600, 0)]), PackedVector2Array([Vector2(0, 60), Vector2(600, 60)]), PackedVector2Array([Vector2(0, 0), Vector2(0, 60)])]:
		var street := MapStreets.Street.new()
		street.kind = &"local"
		street.line = line
		for p in line:
			street.heights.append(ways.map.heights.height_at(p))
		ways.out.streets.append(street)
		ways._add_way(line, MapCitySteps.NONE, ways.out.streets.size() - 1, 0.0)
	for i in 2:
		ways._join(i, 0.0, &"", 2, 60.0 * i)
	return ways

func test_of_the_flights_that_could_be_made_the_one_that_saves_the_most_way_comes_first_and_the_next_not_beside_it() -> void:
	var ways := _two_streets_on_a_hill(2)
	ways._make_steps_that_save_way()
	var made := ways.out.streets.slice(3)
	assert_eq(made.map(func(steps: MapStreets.Street) -> StringName: return steps.id), [&"steps:hill:600_30", &"steps:hill:300_30"])
	if made.size() != 2:
		return
	# At the far ends, where the way round is 1,260 m; and then in the middle, where it is 660 m by either end.
	for one: Array in [[0, 600.0], [1, 300.0]]:
		var line: PackedVector2Array = made[one[0]].line
		assert_eq([line[0], line[line.size() - 1]], [Vector2(one[1], 0), Vector2(one[1], 60)], "from its foot to its head")
	assert_eq(ways.out.joins.size(), 2 + 4, "each joins both streets")

func test_a_flight_is_of_the_area_its_head_lies_in_or_if_that_lacks_none_of_the_one_its_foot_lies_in() -> void:
	# The hillside rises to the south: the street at 0 m is the foot of every flight and lies in the flats, and the
	# street at 60 m is the head and lies on the hill.
	for case: Array in [[1, 1, [&"hill", &"flats"]], [0, 2, [&"flats", &"flats"]], [2, 0, [&"hill", &"hill"]], [1, 0, [&"hill"]]]:
		var ways := _two_streets_on_a_hill(0)
		ways.map.data.areas = [{"id": &"flats", "streets": {"steps": case[1]}}, {"id": &"hill", "streets": {"steps": case[0]}}]
		ways.map.areas_game = {
			&"flats": [PackedVector2Array([Vector2(-50, -50), Vector2(650, -50), Vector2(650, 30), Vector2(-50, 30), Vector2(-50, -50)])],
			&"hill": [PackedVector2Array([Vector2(-50, 30), Vector2(650, 30), Vector2(650, 110), Vector2(-50, 110), Vector2(-50, 30)])]}
		ways._make_steps_that_save_way()
		var made := ways.out.streets.slice(3)
		assert_eq(made.map(func(steps: MapStreets.Street) -> StringName: return steps.area), case[2],
			"the hill asks for %d and the flats for %d" % [case[0], case[1]])
		for steps: MapStreets.Street in made:
			assert_eq([steps.line[0].y, steps.line[steps.line.size() - 1].y], [0.0, 60.0], "from the flats up to the hill")

func test_no_flight_is_made_that_saves_too_little_however_many_are_asked_for() -> void:
	var ways := _two_streets_on_a_hill(50)
	ways._make_steps_that_save_way()
	var made := ways.out.streets.slice(3)
	# One at 600 m, one at 300 m, two between those and the west end, and four between them all: the next would be 75 m
	# from two others at the most, with a way round of 135 m to its 60.
	assert_eq(made.size(), 8)
	for i in made.size():
		for k in i:
			assert_gte(absf(made[i].line[0].x - made[k].line[0].x), 60.0, "metres between two flights")

func test_no_flight_is_made_where_none_is_asked_for_or_the_hill_is_too_gentle() -> void:
	var ways := _two_streets_on_a_hill(2)
	ways.map.data.areas[0]["streets"] = {}
	ways._make_steps_that_save_way()
	assert_eq(ways.out.streets.size(), 3, "none is asked for")
	ways.map.data.areas[0]["streets"] = {"steps": 2}
	for k in 2:
		ways.out.streets[1].heights[k] = ways.out.streets[0].heights[k] + 14.0
	ways._make_steps_that_save_way()
	assert_eq(ways.out.streets.size(), 3, "14 m in 60 is 23 in a hundred")

func test_the_way_round_goes_by_the_flights_that_are_there_and_ends_at_its_limit() -> void:
	var ways := _two_streets_on_a_hill(1)
	var walk := MapCitySteps.Walk.new(ways.map.roads, ways.out)
	var round_from := func(metres: float) -> float: return walk.round_m(Vector2(0, metres), [Vector2(1, metres)])[0]
	assert_almost_eq(round_from.call(450.0), 960.0, 0.01, "450 m to the west end, 60 m up and 450 m back")
	assert_almost_eq(round_from.call(0.0), 60.0, 0.01, "at the west end itself")
	ways._make_steps_that_save_way()
	assert_eq(ways.out.streets.size(), 4, "a flight at the east end")
	assert_almost_eq(round_from.call(450.0), 960.0, 0.01, "it is not yet taken")
	walk.take_new()
	assert_almost_eq(round_from.call(450.0), 360.0, 0.01, "150 m to the flight, 60 m up it and 150 m back")
	assert_almost_eq(round_from.call(200.0), 460.0, 0.01, "by the west end as before")
	# A street that nothing joins.
	var alone := MapStreets.Street.new()
	alone.kind = &"local"
	alone.line = PackedVector2Array([Vector2(0, 120), Vector2(600, 120)])
	ways.out.streets.append(alone)
	walk.take_new()
	assert_eq(walk.round_m(Vector2(0, 0.0), [Vector2(4, 0.0), Vector2(1, 0.0)]), PackedFloat32Array([MapCitySteps.ROUND_MOST_M, 60.0]))

func test_a_made_flight_climbs_all_the_way() -> void:
	var ways := _two_streets_on_a_hill(2)
	var line := PackedVector2Array([Vector2(300, 0), Vector2(300, 60)])
	assert_true(ways._climbs(line))
	# The lower street on a wall 10 m high: from it the flight would go down first.
	for k in 2:
		ways.out.streets[0].heights[k] += 10.0
	assert_false(ways._climbs(line))
	# And in a cut 10 m deep: the first metres would be steeper than steps may be.
	for k in 2:
		ways.out.streets[0].heights[k] -= 20.0
	assert_false(ways._climbs(line))

func test_the_drives_paths_and_steps_come_out_the_same_again_and_in_a_bounded_time() -> void:
	if not _has_layer():
		return
	var again := MapStreets.new()
	again.streets.assign(_side.streets)
	again.joins.assign(_side.joins)
	for entry in _side.left_out:
		var copy := entry.duplicate()
		copy.erase("steps")
		again.left_out.append(copy)
	var started := Time.get_ticks_msec()
	MapFootWays.new(_built, again).run()
	MapCitySteps.new(_built, again).run()
	var seconds := (Time.get_ticks_msec() - started) / 1000.0
	gut.p("the drives, paths and steps take %.1f s" % seconds)
	# They take some 9 s. The limit is there to stop a runaway, and leaves room for a busy PC.
	assert_lt(seconds, 30.0, "seconds")
	assert_eq(again.streets.size(), _built.streets.streets.size())
	for i in range(_side.streets.size(), mini(again.streets.size(), _built.streets.streets.size())):
		assert_eq(again.streets[i].id, _built.streets.streets[i].id)
		assert_eq(again.streets[i].line, _built.streets.streets[i].line, "the line of %s" % again.streets[i].id)
		assert_eq(again.streets[i].heights, _built.streets.streets[i].heights, "the heights of %s" % again.streets[i].id)
	assert_eq(again.joins.size(), _built.streets.joins.size())

func test_every_check_of_round_3_passes_on_the_real_map_or_is_a_listed_exception() -> void:
	if not _has_layer():
		return
	var states := {}
	for result in MapChecks.run(_built, 3):
		states[result["id"]] = result["state"]
		assert_ne(result["state"], "fail", "%s: %s" % [result["id"], ", ".join(result["entries"].slice(0, 4))])
	assert_has(states, &"local_streets")
	var later := states.keys().filter(func(id: StringName) -> bool: return states[id] == "later")
	assert_eq(later, [&"roads_apart", &"bends", &"landmarks_each", &"side_streets"], "round 3 leaves no check for later but the four that round 4 brought")

## What the check of the layer's own rules finds on the real map, as [key, text] each.
func _found_in_the_layer() -> Array:
	var found := MapFindings.new(_built)
	MapStreetChecks.side_streets(found)
	return found.list.map(func(entry: Dictionary) -> Array: return [entry["key"], entry["text"]])

## What the check finds when a street of the real layer has another line and other heights for a while: the keys
## that name that street, each with its text. The layer is as it was afterwards.
func _found_with(street: MapStreets.Street, line: PackedVector2Array, heights: PackedFloat32Array) -> Dictionary:
	var was := [street.line, street.heights]
	street.line = line
	street.heights = heights
	var out := {}
	for entry: Array in _found_in_the_layer():
		assert_string_contains(entry[0], String(street.id), "nothing is found but of the street that was changed")
		assert_false(out.has(entry[0]), "%s is the key of one finding" % entry[0])
		out[entry[0]] = entry[1]
	street.line = was[0]
	street.heights = was[1]
	return out

## The heights of the ground under a line, a little off it by `up`.
func _on_the_ground(line: PackedVector2Array, up: float = 0.0) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for p in line:
		out.append(_built.heights.height_at(p) + up)
	return out

## A street of the pattern, with no name, that is some 100 m long and far from every parkway and all water.
func _a_plain_street() -> MapStreets.Street:
	var river := MapRiverside.of(_built)
	var bars := MapStreetChecks.Bars.new(_built)
	for street in _side.streets:
		if street.name == "" and MapGeo.polyline_length(street.line) > 100.0 and not river.is_by_water(street.line) \
				and not Array(bars.barred).any(func(bar: PackedVector2Array) -> bool: return MapGeo.distance_to_polyline(street.line[0], bar) < 200.0):
			return street
	return null

func test_the_check_of_the_layer_finds_nothing_on_the_real_map_and_is_made_from_round_4() -> void:
	if not _has_layer():
		return
	assert_eq(_found_in_the_layer(), [])
	for result in MapChecks.run(_built, 4):
		if result["id"] == &"side_streets":
			assert_eq(result["state"], "pass")
			assert_string_ends_with(result["message"], "(%d streets and %d joins)" % [_built.streets.streets.size(), _built.streets.joins.size()])
	assert_eq(MapChecks.first_round(&"side_streets"), 4)

func test_the_check_of_the_layer_finds_a_street_that_is_too_steep_or_far_from_the_ground() -> void:
	if not _has_layer():
		return
	var street := _a_plain_street()
	assert_not_null(street)
	if street == null:
		return
	# It rises 60 in a hundred from its first point, where a street of the pattern may rise 25.
	var heights := PackedFloat32Array([street.heights[0]])
	for k in range(1, street.line.size()):
		heights.append(heights[k - 1] + 0.6 * street.line[k - 1].distance_to(street.line[k]))
	var found := _found_with(street, street.line, heights)
	assert_string_contains(found.get("%s steep" % street.id, ""), "rises 60.0 in a hundred from 0 m along it, and may rise 25")
	assert_has(found, "%s ground" % street.id, "and it leaves the ground")
	# All of it 10 m above the ground: nothing is steep, and it is not on the ground.
	found = _found_with(street, street.line, _on_the_ground(street.line, 10.0))
	assert_does_not_have(found, "%s steep" % street.id)
	assert_string_contains(found.get("%s ground" % street.id, ""), "above or below the ground")
	assert_string_contains(found.get("%s ground" % street.id, ""), ", and may be 6 m")
	# Its joins are not level then, and each has a key of its own, though two may be with one street.
	assert_gt(found.keys().filter(func(key: String) -> bool: return key.contains(" + ")).size(), 1)
	assert_eq(MapStreetChecks.slope_limit(street), 25.0)

## The heights of a line that rises by `slope` all the way from `first`.
func _rising(line: PackedVector2Array, first: float, slope: float) -> PackedFloat32Array:
	var out := PackedFloat32Array([first])
	for k in range(1, line.size()):
		out.append(out[k - 1] + slope * line[k - 1].distance_to(line[k]))
	return out

func test_the_check_of_the_layer_holds_each_kind_to_its_own_slope() -> void:
	if not _has_layer():
		return
	# A drive of a park, which has a name, may rise 35; a path 15; a flight of steps 100 from its foot to its head.
	# Each is made a little steeper than a kind that may rise more could be, and then steeper than it may be itself.
	var streets := _built.streets.streets
	var flight: MapStreets.Street = streets.filter(func(street: MapStreets.Street) -> bool: return street.kind == &"steps")[0]
	for case: Array in [[streets[_later(&"local")[0]], 0.30, 0.50, 35], [streets[_later(&"path")[0]], 0.12, 0.30, 15], [flight, 0.90, 1.20, 100]]:
		var street: MapStreets.Street = case[0]
		assert_eq(MapStreetChecks.slope_limit(street), float(case[3]), String(street.id))
		assert_does_not_have(_found_with(street, street.line, _rising(street.line, street.heights[0], case[1])), "%s steep" % street.id)
		var found := _found_with(street, street.line, _rising(street.line, street.heights[0], case[2]))
		assert_string_contains(found.get("%s steep" % street.id, ""), "rises %.1f in a hundred from 0 m along it, and may rise %d" % [case[2] * 100.0, case[3]])
	# A flight is judged from its foot to its head: one with a landing and a steeper run is no steeper for it.
	if flight.line.size() > 2:
		var uneven := _rising(flight.line, flight.heights[0], 0.9)
		var head := uneven[uneven.size() - 1]
		uneven[1] = uneven[0]
		assert_does_not_have(_found_with(flight, flight.line, uneven), "%s steep" % flight.id, "the head is at %.1f m still" % head)
	assert_eq(_found_in_the_layer(), [], "the layer is as it was")

func test_the_check_of_the_layer_finds_a_street_by_a_parkway_in_the_water_or_in_a_ground() -> void:
	if not _has_layer():
		return
	var street := _a_plain_street()
	assert_not_null(street)
	if street == null:
		return
	# Beside a parkway on the ground, 3 m from its middle.
	var bars := MapStreetChecks.Bars.new(_built)
	var parkway := Array(bars.clear).find_custom(func(clear: float) -> bool: return clear > 0.0)
	var beside := PackedVector2Array()
	var along := MapStreets.piece_of(bars.barred[parkway], 20.0, 80.0)
	for p in along:
		beside.append(p + (along[along.size() - 1] - along[0]).normalized().orthogonal() * 3.0)
	var found := _found_with(street, beside, _on_the_ground(beside))
	assert_string_contains(found.get("%s parkway" % street.id, ""), ", and keeps %.0f m from it" % bars.clear[parkway])
	# In a river, where a bridge crosses it.
	var wet := PackedVector2Array()
	for k in bars.barred.size():
		var middle := MapStreets.place_on(bars.barred[k], MapGeo.polyline_length(bars.barred[k]) * 0.5)
		if bars.barred_name[k].begins_with("the bridge of ") and wet.is_empty() and MapRoadChecks.out_from_shore(_built, middle) > 20.0:
			wet = PackedVector2Array([middle + Vector2(5.0, 5.0), middle + Vector2(12.0, 5.0)])
	assert_eq(wet.size(), 2, "a bridge over water")
	found = _found_with(street, wet, PackedFloat32Array([0.0, 0.0]))
	assert_string_contains(found.get("%s water" % street.id, ""), "is in the water")
	# In a cemetery, which no street enters.
	var ring: PackedVector2Array = _built.grounds_game[&"allegheny_cemetery"]
	var box := _box_of(ring)
	var deep := PackedVector2Array()
	for step in 400:
		var at := box.position + box.size * Vector2((step % 20 + 0.5) / 20.0, (step / 20 + 0.5) / 20.0)
		if deep.is_empty() and MapGeo.point_in_polygon(at, ring) and MapGeo.distance_to_polyline(at, ring) > 40.0:
			deep = PackedVector2Array([at, at + Vector2(10.0, 0.0)])
	assert_eq(deep.size(), 2, "a place deep in the cemetery")
	found = _found_with(street, deep, _on_the_ground(deep))
	assert_string_contains(found.get("%s in" % street.id, ""), "is inside Allegheny Cemetery")
	# A drive of a park may be in its park, and not in the cemetery.
	var drive := _built.streets.streets[_later(&"local")[0]]
	assert_has(_found_with(drive, deep, _on_the_ground(deep)), "%s in" % drive.id)
	assert_eq(_found_in_the_layer(), [], "the layer is as it was")

## The place in the map's landmarks of one that `fits` and has no other within 40 m of it, or -1.
func _a_landmark_alone(fits: Callable) -> int:
	var landmarks := _built.data.landmarks
	for i in landmarks.size():
		var at: Vector2 = _built.landmarks_game[landmarks[i]["id"]]
		var reach: float = landmarks[i]["footprint_m"].length() * 0.5 + 40.0
		if fits.call(landmarks[i]) and not range(landmarks.size()).any(func(k: int) -> bool:
				return k != i and _built.landmarks_game[landmarks[k]["id"]].distance_to(at) < reach + landmarks[k]["footprint_m"].length() * 0.5):
			return i
	return -1

## A straight line by a landmark: beside its first long side, `gap` from it and as long as the side, or with `through`
## across the landmark from 15 m before it to 15 m beyond. A gap below zero is inside it.
func _line_by(landmark: Dictionary, gap: float, through: bool = false) -> PackedVector2Array:
	var ring := MapStreets.footprint_of(_built, landmark)
	var middle := (ring[0] + ring[2]) * 0.5
	var along := (ring[1] - ring[0]) * 0.5
	var across := (ring[2] - ring[1]) * 0.5
	if through:
		return PackedVector2Array([middle - across - across.normalized() * 15.0, middle + across + across.normalized() * 15.0])
	var off := across + across.normalized() * gap
	return PackedVector2Array([middle + off - along * (0.5 if gap < 0.0 else 1.0), middle + off + along * (0.5 if gap < 0.0 else 1.0)])

func test_the_check_of_the_layer_finds_a_street_in_or_too_near_a_landmark_however_small() -> void:
	if not _has_layer():
		return
	var landmarks := _built.data.landmarks
	var not_a_lot := func(landmark: Dictionary) -> bool: return landmark["kind"] != &"trailhead"
	var small := _a_landmark_alone(func(landmark: Dictionary) -> bool:
		return not_a_lot.call(landmark) and maxf(landmark["footprint_m"].x, landmark["footprint_m"].y) <= 6.0)
	var large := _a_landmark_alone(func(landmark: Dictionary) -> bool:
		return not_a_lot.call(landmark) and minf(landmark["footprint_m"].x, landmark["footprint_m"].y) >= 30.0)
	var lot := _a_landmark_alone(func(landmark: Dictionary) -> bool: return landmark["kind"] == &"trailhead")
	assert_true(small >= 0 and large >= 0 and lot >= 0, "a landmark 6 m across or less, one 30 m or more, and a trailhead's lot, each alone")
	if small < 0 or large < 0 or lot < 0:
		return
	var street := _a_plain_street()
	var drive := _built.streets.streets[_later(&"local")[0]]
	var path := _built.streets.streets[_later(&"path")[0]]
	var flight: MapStreets.Street = _built.streets.streets.filter(func(one: MapStreets.Street) -> bool: return one.kind == &"steps")[0]
	assert_true(street.name == "" and drive.name != "")
	var clear := MapStreets.LANDMARK_CLEAR_M + MapStreets.LANDMARK_SPARE_M
	var standing := MapStreetChecks.Standing.new(_built)
	# [the street, the landmark, the line, how far it is found from the footprint or -1 when it is let be, what it keeps]
	for case: Array in [
			[street, small, _line_by(landmarks[small], 0.0, true), 0.0, "keeps 6 m from it"],      # straight through one 6 m across
			[street, small, _line_by(landmarks[small], 2.0), 2.0, "keeps 6 m from it"],             # 2 m beside it
			[path, small, _line_by(landmarks[small], 2.0), 2.0, "keeps 6 m from it"],
			[flight, small, _line_by(landmarks[small], 5.9), 5.9, "keeps 6 m from it"],
			[street, large, _line_by(landmarks[large], -4.0), 0.0, "keeps 6 m from it"],            # 4 m inside a large one
			[street, large, _line_by(landmarks[large], 2.0), 2.0, "keeps 6 m from it"],
			[street, small, _line_by(landmarks[small], clear), -1.0, ""],                           # at the clearance
			[street, large, _line_by(landmarks[large], clear), -1.0, ""],
			# A street with a name keeps out of the footprint alone, and so does every street at a trailhead's lot.
			[drive, small, _line_by(landmarks[small], 2.0), -1.0, ""],
			[drive, small, _line_by(landmarks[small], 0.0, true), 0.0, "keeps out of it"],
			[drive, large, _line_by(landmarks[large], -4.0), 0.0, "keeps out of it"],
			[street, lot, _line_by(landmarks[lot], 2.0), -1.0, ""],
			[street, lot, _line_by(landmarks[lot], 0.0, true), 0.0, "keeps out of it"]]:
		var moved: MapStreets.Street = case[0]
		var what := "%s by %s, to be %.1f m from it" % [moved.id, landmarks[case[1]]["id"], case[3]]
		var was := moved.line
		moved.line = case[2]
		var by := MapStreetChecks.by_a_landmark(moved, standing)
		moved.line = was
		if case[3] < 0.0:
			assert_eq(by, {}, what)
			continue
		assert_eq(by.get("name", ""), landmarks[case[1]]["name"], what)
		assert_almost_eq(by.get("m", -1.0), case[3], 0.01, what)
		assert_eq(by.get("clear"), case[4] == "keeps 6 m from it", what)
		# The first, and the first of a street with a name, as the whole check says them.
		if case[2] == _line_by(landmarks[small], 0.0, true):
			var said: String = _found_with(moved, case[2], _on_the_ground(case[2])).get("%s landmark" % moved.id, "")
			assert_string_contains(said, "is 0.0 m from %s " % landmarks[case[1]]["name"])
			assert_string_ends_with(said, case[4], what)
	assert_eq(_found_in_the_layer(), [], "the layer is as it was")

func test_the_check_of_the_layer_finds_a_street_that_no_road_leads_to() -> void:
	if not _has_layer():
		return
	# The last flight of steps, with its joins taken away.
	var last := _built.streets.streets.size() - 1
	var joins := _built.streets.joins
	_built.streets.joins = joins.filter(func(join: MapStreets.Join) -> bool: return join.street != last and join.with_street != last)
	assert_lt(_built.streets.joins.size(), joins.size())
	var found := _found_in_the_layer()
	_built.streets.joins = joins
	assert_eq(found, [["%s reach" % _built.streets.streets[last].id, "%s cannot be reached from a road by way of the joins" % _built.streets.streets[last].id]])

func test_the_check_of_the_layer_finds_a_street_under_the_roads_by_the_water_an_uneven_join_and_an_id_that_two_have() -> void:
	if not _has_layer():
		return
	# Each of these is done to the layer as a fault of the laying could leave it, and undone.
	var river := MapRiverside.of(_built)
	var by_water: MapStreets.Street = null
	for street in _side.streets:
		if street.kind == &"local" and river.is_by_water(street.line) and by_water == null:
			by_water = street
	assert_not_null(by_water, "a street by the water")
	if by_water == null:
		return
	var lowest: float = river.lowest_road_by(by_water.line)
	var low := PackedFloat32Array()
	low.resize(by_water.heights.size())
	low.fill(lowest - 2.0)
	var under := _found_with(by_water, by_water.line, low)
	assert_string_contains(under.get("%s low" % by_water.id, ""), "lies 2.00 m lower than the lowest road by the water there, which is at %.2f m" % lowest)
	# One end of a street a metre up: its join there is not level.
	var join: MapStreets.Join = _side.joins.filter(func(one: MapStreets.Join) -> bool: return one.street_m < 0.01)[0]
	var street := _side.streets[join.street]
	street.heights[0] += 1.0
	var found := _found_in_the_layer()
	street.heights[0] -= 1.0
	assert_gt(found.size(), 0)
	for entry: Array in found:
		assert_string_contains(entry[0], String(street.id))
		assert_string_contains(entry[0], " m", "the metres along the street that the join names first")
		assert_string_contains(entry[1], "where they join")
	# Two streets with one id.
	var id := _side.streets[1].id
	_side.streets[1].id = _side.streets[0].id
	found = _found_in_the_layer()
	_side.streets[1].id = id
	assert_eq(found.filter(func(entry: Array) -> bool: return String(entry[1]).ends_with("is the id of more than one street")).size(), 1)
	# A join with a road that the map does not have, and one at a place beyond the end of its street.
	var road := join.with_road
	var with_street := join.with_street
	join.with_road = &"no_such_road"
	join.with_street = -1
	found = _found_in_the_layer()
	join.with_road = road
	join.with_street = with_street
	assert_eq(found.size(), 1)
	assert_string_contains(found[0][1] if found.size() == 1 else "", "a join is of a street or a road that the map does not have")
	var at := join.street_m
	join.street_m = MapGeo.polyline_length(street.line) + 50.0
	found = _found_in_the_layer()
	join.street_m = at
	assert_eq(found.size(), 1)
	assert_string_contains(found[0][1] if found.size() == 1 else "", "at a place that is not on both")
	assert_eq(_found_in_the_layer(), [], "the layer is as it was")

func test_two_joins_of_one_street_with_one_other_have_keys_of_their_own() -> void:
	var layer := MapStreets.new()
	for south: float in [0.0, 100.0]:
		var street := MapStreets.Street.new()
		street.id = StringName("st:flats:50_%d" % south)
		street.kind = &"local"
		street.area = &"flats"
		# The second comes to the first at both its ends, and is 3 m up all the way.
		street.line = PackedVector2Array([Vector2(0, 0), Vector2(100, 0)]) if south == 0.0 else PackedVector2Array([Vector2(20, 0), Vector2(50, 30), Vector2(80, 0)])
		street.heights.resize(street.line.size())
		street.heights.fill(0.0 if south == 0.0 else 3.0)
		layer.streets.append(street)
	for metres: Array in [[20.0, 0.0], [80.0, MapGeo.polyline_length(layer.streets[1].line)]]:
		var join := MapStreets.Join.new()
		join.street = 0
		join.street_m = metres[0]
		join.with_street = 1
		join.with_m = metres[1]
		layer.joins.append(join)
	var built := BuiltMap.new()
	built.streets = layer
	built.roads = MapRoads.new()
	built.data = MapData.new()
	var found := MapFindings.new(built)
	MapStreetChecks.side_streets(found)
	var keys := found.list.map(func(entry: Dictionary) -> String: return entry["key"]).filter(func(key: String) -> bool: return key.contains(" + "))
	assert_eq(keys, ["st:flats:50_0 + st:flats:50_100 at 20 m", "st:flats:50_0 + st:flats:50_100 at 80 m"])

func test_the_check_of_the_layer_says_why_the_map_has_no_side_streets() -> void:
	var without := BuiltMap.new()
	without.streets_fault = MapStreetFile.OUT_OF_DATE
	for check: Callable in [MapStreetChecks.side_streets, MapStreetChecks.local_streets]:
		var found := MapFindings.new(without)
		check.call(found)
		assert_false(found.was_made)
		assert_eq(found.list.map(func(entry: Dictionary) -> String: return entry["text"]), ["the side streets are out of date: run tools/map.sh lay"])

# How long the layer takes to lay is tested where it is laid: test_map_street_file.gd. Here it is read from its file.

func test_the_same_map_gets_the_same_side_streets() -> void:
	var first := MapBuild.build(SMALL, true, true, true)
	var second := MapBuild.build(SMALL, true, true, true)
	assert_eq(first.data.errors.size(), 0, "the small map loads")
	if first.streets == null or second.streets == null:
		fail_test("the small map got no layer")
		return
	assert_eq(first.streets.streets.size(), second.streets.streets.size())
	for i in mini(first.streets.streets.size(), second.streets.streets.size()):
		assert_eq(first.streets.streets[i].line, second.streets.streets[i].line, "street %d" % i)
		assert_eq(first.streets.streets[i].heights, second.streets.streets[i].heights, "the heights of street %d" % i)
	assert_eq(first.streets.joins.size(), second.streets.joins.size())
	gut.p("the small map has %d side streets" % first.streets.streets.size())

func test_an_id_is_made_of_what_the_line_is_its_area_and_the_middle_of_it_and_of_no_count() -> void:
	var layer := MapStreets.new()
	# 400 m long: its middle is the corner, which rounds to 300 m east and 40 m north.
	var line := PackedVector2Array([Vector2(100.0, -40.4), Vector2(300.0, -40.4), Vector2(300.0, 159.6)])
	assert_eq(layer.id_at("st:the_hill", line), &"st:the_hill:300_-40")
	assert_eq(layer.id_at("steps:the_hill", line), &"steps:the_hill:300_-40", "a flight of steps there is another thing")
	assert_eq(layer.id_at("st:downtown", PackedVector2Array([Vector2(-0.2, 0.0), Vector2(0.6, 0.0)])), &"st:downtown:0_0")
	assert_eq(layer.id_at("pin:the-hill-long-street", PackedVector2Array([Vector2(0, 0), Vector2(0, 99)])), &"pin:the-hill-long-street:0_50",
		"a later piece of a pin begins with the pin's id")
	# Whatever was named before it, a line gets the id that its place gives it. Only one with the same middle is told apart.
	line.reverse()
	assert_eq(layer.id_at("st:the_hill", line), &"st:the_hill:300_-40:2")
	assert_eq(MapStreets.new().id_at("st:the_hill", line), &"st:the_hill:300_-40")

## The id of everything in a layer that lies somewhere, by its line: streets, paths, steps and the blocks left out.
func _ids_by_line(layer: MapStreets) -> Dictionary:
	var out := {}
	for street in layer.streets:
		out[var_to_str(street.line)] = street.id
	for entry in layer.left_out:
		if entry["what"] == &"block":
			out["out " + var_to_str(entry["line"])] = entry["id"]
	return out

func test_laying_after_a_change_to_one_area_leaves_the_ids_of_what_lies_as_it_lay() -> void:
	var before := MapStreets.make(_small(func(_files: Dictionary) -> void: pass))
	# The Hill gets other blocks, so its streets are other streets, more or fewer than before.
	var after := MapStreets.make(_small(func(files: Dictionary) -> void: files["areas"][1]["streets"] = {"block_m": [130.0, 90.0], "why": "It is tried here."}))
	var was := _ids_by_line(before)
	var now := _ids_by_line(after)
	var kept := {}    # an area -> how many of its streets lie as they lay
	var all := {}
	for street in after.streets:
		all[street.id] = all.get(street.id, 0) + 1
		if was.has(var_to_str(street.line)):
			assert_eq(street.id, was[var_to_str(street.line)], "a street of %s that lies as it lay" % street.area)
			kept[street.area] = kept.get(street.area, 0) + 1
	for line: String in now:
		if line.begins_with("out ") and was.has(line):
			assert_eq(now[line], was[line], "a block left out that lies as it lay")
	assert_eq(all.values().max(), 1, "no two streets have one id")
	var hill_before := before.streets.filter(func(street: MapStreets.Street) -> bool: return street.area == &"the_hill").size()
	var hill_after := after.streets.filter(func(street: MapStreets.Street) -> bool: return street.area == &"the_hill").size()
	gut.p("the Hill had %d streets and has %d; streets that lie as they lay: %s" % [hill_before, hill_after, kept])
	assert_ne(hill_before, hill_after, "the Hill has another number of streets, so a count would have gone on differently")
	# Highland Park is laid after the Hill and from its streets: none of its lines is as it was. The other two are
	# not touched, but that one street of Downtown has a point fewer, where a street of the Hill joined it and none
	# does now. Its ends and its length are the same, so its middle is, and it has the id it had.
	for area: StringName in [&"downtown", &"southview"]:
		var ids_before := before.streets.filter(func(street: MapStreets.Street) -> bool: return street.area == area).map(
			func(street: MapStreets.Street) -> StringName: return street.id)
		var ids_after := after.streets.filter(func(street: MapStreets.Street) -> bool: return street.area == area).map(
			func(street: MapStreets.Street) -> StringName: return street.id)
		assert_gt(ids_before.size(), 8, "%s has streets" % area)
		assert_gte(kept.get(area, 0), ids_before.size() - 1, "the streets of %s lie as they lay" % area)
		assert_eq(ids_after, ids_before, "and every street of %s has the id it had" % area)

func test_every_id_of_the_real_map_is_a_pins_or_says_where_its_line_lies_and_no_two_are_the_same() -> void:
	if not _has_layer():
		return
	var seen := {}
	var wrong := PackedStringArray()
	var places := RegEx.create_from_string("^(st|path|steps|out|pin):[a-z0-9_-]+:(-?[0-9]+)_(-?[0-9]+)$")
	var lines: Array = _side.streets.map(func(street: MapStreets.Street) -> Array: return [street.id, street.line])
	for entry in _side.left_out:
		if entry["what"] == &"block":
			lines.append([entry["id"], entry["line"]])
	for one: Array in lines:
		var id := String(one[0])
		if seen.has(id):
			wrong.append("%s is there twice" % id)
		seen[id] = true
		if id.begins_with("pin:") and id.count(":") == 1:
			continue
		var found := places.search(id)
		var middle := MapStreets.place_on(one[1], MapGeo.polyline_length(one[1]) * 0.5).round()
		if found == null or Vector2(int(found.get_string(2)), int(found.get_string(3))) != middle:
			wrong.append("%s, whose middle is at %s" % [id, middle])
	assert_eq(wrong, PackedStringArray())
