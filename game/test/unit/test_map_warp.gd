extends GutTest
## The warp: bands by distance, the river floor, hand moves and the fold test.
## Rivers and anchors are built in the test, in real metres from an origin at 40 N, 80 W.

const SMALL := "res://test/fixtures/map_small"
const REAL := "res://data/map/reference"
const LAT := 40.0
const LON := -80.0
const ONE_SECTOR: Array = [{"bearing_deg": 0.0, "city_radius_real_m": 9000.0, "outer_factor": 0.2}]
const TWO_SECTORS: Array = [{"bearing_deg": 0.0, "city_radius_real_m": 6000.0, "outer_factor": 0.8},
	{"bearing_deg": 180.0, "city_radius_real_m": 9000.0, "outer_factor": 0.2}]
## A river 300 m wide along the bearing 90, from 2500 m to 8500 m out: all in the city band.
const NARROW_WEST := 2500.0
const NARROW_EAST := 8500.0
const NARROW_HALF := 150.0
const STRIP_M := 5.0    # see _strips()

var _narrow: MapWarp    # the river above and nothing else

func before_all() -> void:
	_narrow = _make([_rect(NARROW_WEST, -NARROW_HALF, NARROW_EAST, NARROW_HALF)])

# --- Building a map in the test ---

## A place given in real metres as the table writes it, to its millionth of a degree.
func _ll(p: Vector2) -> Array:
	return [snappedf(LAT - rad_to_deg(p.y / MapGeo.EARTH_RADIUS_M), 0.000001),
		snappedf(LON + rad_to_deg(p.x / (MapGeo.EARTH_RADIUS_M * cos(deg_to_rad(LAT)))), 0.000001)]

func _rect(west: float, north: float, east: float, south: float) -> PackedVector2Array:
	return PackedVector2Array([Vector2(west, north), Vector2(east, north), Vector2(east, south), Vector2(west, south)])

func _reference(shores: Array) -> MapReference:
	if shores.is_empty():
		return MapReference.from_tables({})
	var polygons := []
	for shore: PackedVector2Array in shores:
		var ring := []
		for p in shore:
			ring.append(_ll(p))
		ring.append(_ll(shore[0]))
		polygons.append(ring)
	return MapReference.from_tables({"water": {"source": "test", "items": [
		{"id": "river:a", "name": "A", "polygons": polygons, "islands": []}]}})

func _anchor(id: String, at: Vector2, move: Vector2 = Vector2.ZERO) -> Dictionary:
	var anchor := {"id": id, "name": id, "kind": "landmark", "ref": "hand", "real": _ll(at),
		"height_real_m": 200.0, "source": "hand: made up for the test"}
	if move != Vector2.ZERO:
		anchor["move"] = {"dx": move.x, "dz": move.y, "reason": "made up for the test"}
	return anchor

func _data(ref: MapReference, anchors: Array, sectors: Array, lat: float = LAT, lon: float = LON, city: float = 0.25,
		centre_radius: float = 2000.0, centre: float = 0.5) -> MapData:
	var data := MapData.from_tables({"map": {
		"origin": {"lat": lat, "lon": lon, "source": "made up for the test"},
		"river_level_real_m": 200.0,
		"condense": {"centre_radius_real_m": centre_radius, "centre_factor": centre, "city_factor": city, "sectors": sectors},
		"anchors": anchors, "required_places": [], "targets": [], "links": [], "exceptions": []}}, ref)
	assert_eq(data.errors, PackedStringArray())
	return data

## Shores are corners in real metres, without the first repeated.
func _make(shores: Array = [], anchors: Array = [], sectors: Array = ONE_SECTOR) -> MapWarp:
	var ref := _reference(shores)
	return MapWarp.make(_data(ref, anchors, sectors), ref)

# --- Measuring ---

## Where the bands alone put a real place: its bearing kept, its distance from radial().
func _bands(warp: MapWarp, p: Vector2) -> Vector2:
	if p == Vector2.ZERO:
		return p
	return p.normalized() * warp.radial(p.length(), MapGeo.bearing_deg(p))

func _along(from: Vector2, to: Vector2, step: float) -> PackedVector2Array:
	var line := PackedVector2Array()
	var pieces := ceili(from.distance_to(to) / step)
	for i in pieces + 1:
		line.append(from.lerp(to, float(i) / pieces))
	return line

## The least and the greatest distance from each of `points` to `line`, both put through `place`.
func _gaps(points: PackedVector2Array, line: PackedVector2Array, place: Callable) -> Vector2:
	var placed := PackedVector2Array()
	for p in line:
		placed.append(place.call(p))
	var gaps := Vector2(INF, 0.0)
	for p in points:
		var gap := MapGeo.distance_to_polyline(place.call(p), placed)
		gaps = Vector2(minf(gaps.x, gap), maxf(gaps.y, gap))
	return gaps

## How far apart two banks are before and after the river floor: [after the bands alone, in the game].
func _widths(warp: MapWarp, bank: PackedVector2Array, other: PackedVector2Array) -> Array[Vector2]:
	return [_gaps(bank, other, func(p: Vector2) -> Vector2: return _bands(warp, p)), _gaps(bank, other, warp.to_game)]

# --- Step 1: bands ---

func test_radial_bands_have_the_stated_values() -> void:
	var warp := _make()
	assert_almost_eq(warp.radial(1000.0, 77.0), 500.0, 0.01)
	assert_almost_eq(warp.radial(2000.0, 77.0), 1000.0, 0.01)
	assert_almost_eq(warp.radial(9000.0, 77.0), 2750.0, 0.01)
	assert_almost_eq(warp.radial(19000.0, 77.0), 4750.0, 0.01)

func test_sectors_are_interpolated_by_angle() -> void:
	var warp := _make([], [], TWO_SECTORS)
	assert_almost_eq(warp.radial(9500.0, 0.0), 4800.0, 0.01)
	assert_almost_eq(warp.radial(7500.0, 90.0), 2375.0, 0.01)
	assert_almost_eq(warp.radial(9500.0, 90.0), 3375.0, 0.01)
	assert_almost_eq(warp.radial(9500.0, 270.0), 3375.0, 0.01)

func test_the_edge_of_the_city_goes_evenly_from_sector_to_sector_and_is_never_inside_the_centre() -> void:
	var warp := _make([], [], [{"bearing_deg": 270.0, "city_radius_real_m": 1000.0, "outer_factor": 0.2},
		{"bearing_deg": 90.0, "city_radius_real_m": 5000.0, "outer_factor": 0.2}])
	for case: Array in [[90.0, 5000.0], [180.0, 3000.0], [0.0, 3000.0], [360.0, 3000.0], [45.0, 4000.0], [270.0, 2000.0], [-90.0, 2000.0]]:
		assert_almost_eq(warp.city_radius(case[0]), case[1], 0.001, str(case))
	assert_eq(_make().city_radius(123.0), 9000.0)

func test_sectors_may_be_listed_in_any_order_and_wrap_past_north() -> void:
	var warp := _make([], [], [{"bearing_deg": 350.0, "city_radius_real_m": 8000.0, "outer_factor": 0.4},
		{"bearing_deg": 30.0, "city_radius_real_m": 4000.0, "outer_factor": 0.2},
		{"bearing_deg": 190.0, "city_radius_real_m": 6000.0, "outer_factor": 0.3}])
	# Bearing 10 is half way from 350 to 30: the city ends at 6000 and the outer factor is 0.3.
	assert_almost_eq(warp.radial(7000.0, 10.0), 1000.0 + 0.25 * 4000.0 + 0.3 * 1000.0, 0.01)
	assert_almost_eq(warp.radial(7000.0, 370.0), warp.radial(7000.0, 10.0), 0.01)
	assert_almost_eq(warp.radial(9000.0, 350.0), 1000.0 + 0.25 * 6000.0 + 0.4 * 1000.0, 0.01)
	assert_almost_eq(warp.radial(9000.0, 190.0), 1000.0 + 0.25 * 4000.0 + 0.3 * 3000.0, 0.01)

func test_radial_is_strictly_increasing_to_40_km_on_every_tenth_degree() -> void:
	var warp := _make([], [], TWO_SECTORS)
	var falls := 0
	for tenth in 3600:
		var last := 0.0
		for d in range(250, 40001, 250):
			var at := warp.radial(d, tenth / 10.0)
			if at <= last:
				falls += 1
			last = at
	assert_eq(falls, 0)

func test_radial_is_continuous_where_the_bands_meet() -> void:
	var warp := _make([], [], TWO_SECTORS)
	for bearing: float in [0.0, 45.0, 90.0, 180.0, 300.0]:
		for d: float in [2000.0, 6000.0, 6750.0, 7500.0, 9000.0]:
			assert_almost_eq(warp.radial(d + 0.01, bearing) - warp.radial(d - 0.01, bearing), 0.0, 0.02)

func test_bands_keep_the_bearing() -> void:
	var warp := _make([], [], TWO_SECTORS)
	for i in 12:
		var real := Vector2.from_angle(i * TAU / 12.0 + 0.1) * (700.0 + 1700.0 * i)
		var game := warp.to_game(real)
		assert_almost_eq(MapGeo.bearing_deg(game), MapGeo.bearing_deg(real), 0.001)
		assert_almost_eq(game.length(), warp.radial(real.length(), MapGeo.bearing_deg(real)), 0.01)

func test_step_1_alone_is_not_the_same_across_and_along_a_bearing() -> void:
	# Expected of the bands, and here so that nobody "fixes" it: past the centre a stretch that
	# points at the origin is shrunk by the band's factor, and one that lies across by more or less.
	var warp := _make()
	var along := warp.to_game(Vector2(5150.0, 0.0)).distance_to(warp.to_game(Vector2(4850.0, 0.0)))
	var across := warp.to_game(Vector2(5000.0, 150.0)).distance_to(warp.to_game(Vector2(5000.0, -150.0)))
	assert_almost_eq(along, 75.0, 0.01, "300 m along the bearing")
	assert_almost_eq(across, 105.0, 0.1, "300 m across the bearing")

# --- Step 2: the river floor ---

func test_a_narrow_river_is_widened_to_the_floor() -> void:
	var north := _along(Vector2(3500.0, -NARROW_HALF), Vector2(7500.0, -NARROW_HALF), 100.0)
	var south := _along(Vector2(3000.0, NARROW_HALF), Vector2(8000.0, NARROW_HALF), 5.0)
	var widths := _widths(_narrow, north, south)
	assert_lt(widths[0].y, 150.0, "after the bands alone the river is under the floor")
	assert_gt(widths[0].x, 90.0)
	assert_gte(widths[1].x, 150.0)
	assert_lte(widths[1].y, 151.0)
	# And from the other bank.
	widths = _widths(_narrow, _along(Vector2(3500.0, NARROW_HALF), Vector2(7500.0, NARROW_HALF), 100.0),
		_along(Vector2(3000.0, -NARROW_HALF), Vector2(8000.0, -NARROW_HALF), 5.0))
	assert_gte(widths[1].x, 150.0)
	assert_lte(widths[1].y, 151.0)

func test_the_two_banks_are_pushed_the_same_distance_about_the_middle() -> void:
	for x: float in [4000.0, 5500.0, 7000.0]:
		var north := Vector2(x, -NARROW_HALF)
		var south := Vector2(x, NARROW_HALF)
		var north_push := _narrow.to_game(north) - _bands(_narrow, north)
		var south_push := _narrow.to_game(south) - _bands(_narrow, south)
		assert_gt(north_push.length(), 10.0)
		assert_lt(north_push.y, 0.0, "the north bank goes north")
		assert_almost_eq(north_push.length(), south_push.length(), 0.2)
		# Each bank is pushed square to itself, and after the bands the two are a degree off parallel:
		# the middle stays where it is across the river and slips well under a metre along it.
		var middle := _narrow.to_game(Vector2(x, 0.0)) - _bands(_narrow, Vector2(x, 0.0))
		assert_almost_eq(middle.y, 0.0, 0.01)
		assert_almost_eq(middle.x, 0.0, 0.5)

func test_a_wide_river_is_left_alone() -> void:
	# 320 m wide in the centre band: 160 m after the bands alone.
	var warp := _make([_rect(-1500.0, 400.0, 1500.0, 720.0)])
	var widths := _widths(warp, _along(Vector2(-1000.0, 400.0), Vector2(1000.0, 400.0), 100.0),
		_along(Vector2(-1500.0, 720.0), Vector2(1500.0, 720.0), 5.0))
	assert_almost_eq(widths[0].x, 160.0, 0.1)
	for p: Vector2 in [Vector2(0.0, 400.0), Vector2(700.0, 720.0), Vector2(-1500.0, 560.0), Vector2(300.0, 560.0),
			Vector2(0.0, 300.0), Vector2(-900.0, 800.0), Vector2(1600.0, 500.0), Vector2.ZERO]:
		assert_almost_eq(warp.to_game(p), _bands(warp, p), Vector2(0.01, 0.01), str(p))

func test_the_push_fades_out_by_400_m() -> void:
	var bank := _along(Vector2(3000.0, -NARROW_HALF), Vector2(8000.0, -NARROW_HALF), 5.0)
	var placed := PackedVector2Array()
	for p in bank:
		placed.append(_bands(_narrow, p))
	var pushes := {}    # metres from the bank after the bands alone, to the nearest 50 -> how far the point was pushed
	for north in range(0, 2001, 10):
		var p := Vector2(5500.0, -NARROW_HALF - north)
		var from_bank := MapGeo.distance_to_polyline(_bands(_narrow, p), placed)
		var pushed := _narrow.to_game(p).distance_to(_bands(_narrow, p))
		if from_bank >= 450.0:
			assert_almost_eq(pushed, 0.0, 0.01, "%d m from the bank" % from_bank)
		pushes[snappedi(roundi(from_bank), 50)] = pushed
	assert_gt(pushes[0], 15.0, "the bank itself is pushed")
	assert_gt(pushes[100], 5.0, "and so is the land beside it")
	assert_lt(pushes[100], pushes[0])
	assert_lt(pushes[300], pushes[100])
	assert_true(pushes.has(500), "the walk went far enough")

func test_two_rivers_meeting_at_the_origin_do_not_move_it_or_fold() -> void:
	var warp := _make([_two_rivers()])
	assert_almost_eq(warp.to_game(Vector2.ZERO), Vector2.ZERO, Vector2(0.01, 0.01))
	assert_eq(warp.folds(50.0), [] as Array[Vector2])
	# Both are under the floor after the bands alone, and at it in the game.
	for side: float in [-1.0, 1.0]:
		var up := Vector2.from_angle(side * PI / 6.0)
		var across := up.orthogonal() * -side * 260.0
		var widths := _widths(warp, _along(up * 600.0, up * 3500.0, 100.0), _along(across + up * 300.0, across + up * 4000.0, 5.0))
		assert_lt(widths[0].y, 150.0)
		assert_gte(widths[1].x, 150.0)
		assert_lte(widths[1].y, 152.0)

## Two rivers 260 m wide that come in from the north-east and the south-east, meet at the origin,
## which is the tip of the land between them, and run on west together.
func _two_rivers() -> PackedVector2Array:
	var north_east := Vector2.from_angle(-PI / 6.0)
	var south_east := Vector2.from_angle(PI / 6.0)
	var far_north := north_east.orthogonal() * 260.0
	var far_south := south_east.orthogonal() * -260.0
	return PackedVector2Array([Vector2.ZERO, north_east * 5000.0, far_north + north_east * 5000.0, far_north,
		Vector2(-3000.0, far_north.y), Vector2(-3000.0, far_south.y), far_south, far_south + south_east * 5000.0,
		south_east * 5000.0])

func test_a_river_bend_is_widened_and_does_not_fold() -> void:
	# A half ring 300 m wide about (5000, 1000), bending through the north.
	var centre := Vector2(5000.0, 1000.0)
	var shore := PackedVector2Array()
	var inner := PackedVector2Array()
	var outer := PackedVector2Array()
	for step in 181:
		var out := Vector2.from_angle(PI + deg_to_rad(step))
		inner.append(centre + out * 1500.0)
		outer.append(centre + out * 1800.0)
	shore.append_array(inner)
	outer.reverse()
	shore.append_array(outer)
	var warp := _make([shore])
	# Measured between the corners of the shore, well away from the ends of the river.
	var widths := _widths(warp, inner.slice(30, 151), outer)
	assert_lt(widths[0].y, 150.0)
	assert_gte(widths[1].x, 150.0)
	assert_lte(widths[1].y, 151.0)
	assert_eq(warp.folds(50.0), [] as Array[Vector2])

func test_an_inlet_is_not_widened() -> void:
	# The narrow river with a creek mouth 40 m wide running 300 m into its north bank.
	var warp := _make([PackedVector2Array([Vector2(NARROW_WEST, -NARROW_HALF), Vector2(5000.0, -NARROW_HALF),
		Vector2(5000.0, -450.0), Vector2(5040.0, -450.0), Vector2(5040.0, -NARROW_HALF),
		Vector2(NARROW_EAST, -NARROW_HALF), Vector2(NARROW_EAST, NARROW_HALF), Vector2(NARROW_WEST, NARROW_HALF)])])
	for north: float in [-160.0, -200.0, -300.0, -440.0]:
		var west := Vector2(5000.0, north)
		var east := Vector2(5040.0, north)
		var before := _bands(warp, west).distance_to(_bands(warp, east))
		var after := warp.to_game(west).distance_to(warp.to_game(east))
		assert_almost_eq(after, before, 2.0, "the creek at %d" % north)
	# The river beside it is still widened, and the creek goes with its bank.
	for x: float in [4500.0, 4900.0, 5140.0, 5500.0]:
		var widths := _widths(warp, PackedVector2Array([Vector2(x, -NARROW_HALF)]),
			_along(Vector2(3000.0, NARROW_HALF), Vector2(8000.0, NARROW_HALF), 5.0))
		assert_gte(widths[1].x, 150.0, "the river at %d" % x)
		assert_lte(widths[1].y, 151.0, "the river at %d" % x)
	assert_gt((warp.to_game(Vector2(5000.0, -200.0)) - _bands(warp, Vector2(5000.0, -200.0))).length(), 10.0)
	assert_eq(warp.folds(50.0), [] as Array[Vector2])

func test_a_jog_and_a_tooth_in_a_bank_do_not_stop_the_widening() -> void:
	# The narrow river, with its north bank stepping 40 m back at 5000 and a point of land 20 m
	# long sticking out of it at 6510: the small shapes a real shore is full of.
	var warp := _make([PackedVector2Array([Vector2(NARROW_WEST, -NARROW_HALF), Vector2(5000.0, -NARROW_HALF),
		Vector2(5000.0, -190.0), Vector2(6500.0, -190.0), Vector2(6510.0, -170.0), Vector2(6520.0, -190.0),
		Vector2(NARROW_EAST, -190.0), Vector2(NARROW_EAST, NARROW_HALF), Vector2(NARROW_WEST, NARROW_HALF)])])
	var south := _along(Vector2(3000.0, NARROW_HALF), Vector2(8000.0, NARROW_HALF), 5.0)
	for p: Vector2 in [Vector2(4500.0, -150.0), Vector2(4950.0, -150.0), Vector2(4995.0, -150.0), Vector2(5050.0, -190.0),
			Vector2(5500.0, -190.0), Vector2(6450.0, -190.0), Vector2(6510.0, -170.0), Vector2(6570.0, -190.0)]:
		var widths := _widths(warp, PackedVector2Array([p]), south)
		assert_lt(widths[0].x, 150.0, str(p))
		assert_gte(widths[1].x, 150.0, str(p))
		assert_lt(widths[1].x, 160.0, str(p))
	assert_eq(warp.folds(25.0), [] as Array[Vector2])

func test_a_very_narrow_river_is_widened_without_folding() -> void:
	# 100 m wide: under 35 m after the bands, so each bank goes back about 60 m.
	var warp := _make([_rect(3000.0, -50.0, 8000.0, 50.0)])
	var widths := _widths(warp, _along(Vector2(4000.0, -50.0), Vector2(7000.0, -50.0), 100.0),
		_along(Vector2(3500.0, 50.0), Vector2(7500.0, 50.0), 5.0))
	assert_lt(widths[0].y, 40.0)
	assert_gte(widths[1].x, 150.0)
	assert_lte(widths[1].y, 151.0)
	# The land behind a bank goes with its own bank, not with the one across the water.
	var bank := Vector2(5500.0, -50.0)
	var behind := Vector2(5500.0, -350.0)
	var bank_push := warp.to_game(bank) - _bands(warp, bank)
	var behind_push := warp.to_game(behind) - _bands(warp, behind)
	assert_lt(bank_push.y, -50.0)
	assert_lt(behind_push.y, 0.6 * bank_push.y, "about 85 m behind the bank in the game")
	assert_eq(warp.folds(25.0), [] as Array[Vector2])

func test_thin_land_between_two_rivers_is_not_crushed() -> void:
	# Two rivers 300 m wide with a strip of land 100 m wide between them: about 34 m after the bands.
	# Half of what each river lacks would take each side of the strip 24 m into it.
	var warp := _make([_rect(3000.0, -350.0, 8000.0, -50.0), _rect(3000.0, 50.0, 8000.0, 350.0)])
	var strip := _widths(warp, _along(Vector2(4000.0, -50.0), Vector2(7000.0, -50.0), 100.0),
		_along(Vector2(3500.0, 50.0), Vector2(7500.0, 50.0), 5.0))
	assert_lt(strip[0].y, 40.0)
	assert_gte(strip[1].x, 0.75 * strip[0].x, "the strip keeps its width, or nearly")
	# The banks across from the strip make up for it.
	for side: float in [-1.0, 1.0]:
		var widths := _widths(warp, _along(Vector2(4000.0, side * 50.0), Vector2(7000.0, side * 50.0), 100.0),
			_along(Vector2(3500.0, side * 350.0), Vector2(7500.0, side * 350.0), 5.0))
		assert_lt(widths[0].y, 150.0)
		assert_gte(widths[1].x, 150.0)
		assert_lte(widths[1].y, 152.0)
	assert_eq(warp.folds(25.0), [] as Array[Vector2])

func test_land_between_two_rivers_does_not_fold_however_thick() -> void:
	# About 120, 200 and 440 m after the bands. The banks on both sides of the strip are pushed into
	# it, and what each may take depends on how thick it is.
	for half: float in [175.0, 300.0, 650.0]:
		var warp := _make([_rect(3000.0, -half - 150.0, 8000.0, -half), _rect(3000.0, half, 8000.0, half + 150.0)])
		assert_eq(warp.folds(50.0), [] as Array[Vector2], "a strip of %d real metres" % (2.0 * half))
		for side: float in [-1.0, 1.0]:
			var widths := _widths(warp, _along(Vector2(4000.0, side * half), Vector2(7000.0, side * half), 100.0),
				_along(Vector2(3500.0, side * (half + 150.0)), Vector2(7500.0, side * (half + 150.0)), 5.0))
			assert_lt(widths[0].y, 60.0)
			assert_gte(widths[1].x, 150.0, "beside a strip of %d real metres" % (2.0 * half))

func test_two_separate_rivers_do_not_move_the_dry_land_between_them() -> void:
	# Each shore starts half way along a bank, so the last bank sample of the one and the first of
	# the other come next to each other in the list. They must not be taken for one stretch of bank.
	var shores := []
	for side: float in [-1.0, 1.0]:
		shores.append(PackedVector2Array([Vector2(5530.0, side * 5000.0), Vector2(8000.0, side * 5000.0),
			Vector2(8000.0, side * 5300.0), Vector2(3000.0, side * 5300.0), Vector2(3000.0, side * 5000.0)]))
	var warp := _make(shores)
	assert_gt(warp.channel_widths().size(), 100)
	var most := 0.0
	var most_at := Vector2.ZERO
	for x in range(2000, 9001, 100):
		for y in range(-2500, 2501, 100):    # 2500 real metres or more from either river, 600 in the game
			var p := Vector2(x, y)
			var moved := warp.to_game(p).distance_to(_bands(warp, p))
			if moved > most:
				most = moved
				most_at = p
	assert_almost_eq(most, 0.0, 0.01, "dry land far from any water moved, at %s" % most_at)

func test_a_strip_of_30_m_between_two_very_narrow_rivers_does_not_fold_the_land_beside_them() -> void:
	# The strip is too thin to give way, so each outer bank goes back over 100 m. The land behind it
	# must not feel the strip's own banks, which hardly move.
	var warp := _make([_rect(3000.0, -145.0, 8000.0, -45.0), _rect(3000.0, 45.0, 8000.0, 145.0)])
	assert_eq(warp.folds(25.0), [] as Array[Vector2])
	assert_gt(_bands(warp, Vector2(5500.0, -145.0)).y - warp.to_game(Vector2(5500.0, -145.0)).y, 100.0)

func test_a_bank_is_not_measured_against_itself_round_the_end_of_a_river() -> void:
	# Two very narrow rivers with land between them thick enough to give way only in part, so that
	# the outer banks go far back. Near a river's end the outer bank itself is then nearer than the
	# far one, and taking it for the far one would push it without end.
	var ref := _reference([_rect(3000.0, -1070.0, 8000.0, -970.0), _rect(3000.0, 970.0, 8000.0, 1070.0)])
	var warp := MapWarp.make(_data(ref, [], ONE_SECTOR, LAT, LON, 0.2), ref)
	assert_eq(warp.folds(50.0), [] as Array[Vector2])
	for x: float in [4000.0, 5500.0, 7000.0]:
		var bank := Vector2(x, 1070.0)
		assert_between((warp.to_game(bank) - _bands(warp, bank)).length(), 40.0, 90.0, str(bank))

func test_the_end_of_a_river_is_not_a_bank() -> void:
	# The line that closes the river's east end is pushed neither up the river nor down it.
	for north: float in [-NARROW_HALF, -75.0, 0.0, 75.0, NARROW_HALF]:
		var p := Vector2(NARROW_EAST, north)
		assert_almost_eq(_narrow.to_game(p).x, _bands(_narrow, p).x, 2.0, str(p))
	var middle := Vector2(NARROW_EAST, 0.0)
	assert_almost_eq(_narrow.to_game(middle), _bands(_narrow, middle), Vector2(1.0, 1.0))
	assert_eq(_narrow.folds(50.0), [] as Array[Vector2])

func test_the_small_map_keeps_its_origin_and_does_not_fold() -> void:
	var ref := MapReference.load_from(SMALL + "/reference")
	var data := MapData.load_from(SMALL, ref)
	assert_eq(data.errors, PackedStringArray())
	var warp := MapWarp.make(data, ref)
	assert_almost_eq(warp.to_game(Vector2.ZERO), Vector2.ZERO, Vector2(0.01, 0.01))
	assert_eq(warp.folds(100.0), [] as Array[Vector2])
	assert_eq(warp.banks_game().size(), 1)
	assert_eq(warp.islands_game().size(), 1)
	for entry in warp.channel_widths():
		assert_gte(entry["width_game"], 150.0, str(entry))

# --- Step 3: hand moves ---

func test_a_moved_anchor_lands_exactly_where_it_was_sent() -> void:
	# Beside the narrow river, so the river floor has moved it first.
	var at := Vector2(5000.0, -200.0)
	var river := [_rect(NARROW_WEST, -NARROW_HALF, NARROW_EAST, NARROW_HALF)]
	var unmoved := _make(river, [_anchor("a", at)])
	var moved := _make(river, [_anchor("a", at, Vector2(120.0, -50.0))])
	assert_gt(unmoved.to_game(at).distance_to(_bands(unmoved, at)), 5.0, "the river floor moves it")
	assert_almost_eq(moved.to_game(at), unmoved.to_game(at) + Vector2(120.0, -50.0), Vector2(0.01, 0.01))

func test_an_unmoved_anchor_stays_put_beside_a_moved_one() -> void:
	var moved := Vector2(3000.0, 0.0)
	var beside := Vector2(3000.0, 600.0)
	var warp := _make([], [_anchor("a", moved, Vector2(100.0, 50.0)), _anchor("b", beside)])
	assert_lt(_bands(warp, moved).distance_to(_bands(warp, beside)), 300.0)
	assert_almost_eq(warp.to_game(moved), _bands(warp, moved) + Vector2(100.0, 50.0), Vector2(0.01, 0.01))
	assert_almost_eq(warp.to_game(beside), _bands(warp, beside), Vector2(0.01, 0.01))
	# Between them the ground follows: less than the move, more than nothing.
	var between := Vector2(3000.0, 300.0)
	var dragged := warp.to_game(between).distance_to(_bands(warp, between))
	assert_gt(dragged, 5.0)
	assert_lt(dragged, 100.0)

func test_a_point_far_from_any_move_does_not_move() -> void:
	var warp := _make([], [_anchor("a", Vector2(3000.0, 0.0), Vector2(100.0, 50.0)), _anchor("b", Vector2(3000.0, 600.0))])
	# 650 m in the game from the moved anchor, and farther.
	for p: Vector2 in [Vector2(5600.0, 0.0), Vector2(600.0, 0.0), Vector2(3000.0, -2600.0), Vector2(-4000.0, 9000.0)]:
		assert_gt(_bands(warp, p).distance_to(_bands(warp, Vector2(3000.0, 0.0))), 600.0)
		assert_almost_eq(warp.to_game(p), _bands(warp, p), Vector2(0.01, 0.01), str(p))

func test_no_folds_with_a_river_and_three_moves() -> void:
	var warp := _make([_rect(NARROW_WEST, -NARROW_HALF, NARROW_EAST, NARROW_HALF)], [
		_anchor("a", Vector2(5000.0, -400.0), Vector2(60.0, -80.0)),
		_anchor("b", Vector2(6500.0, 1500.0), Vector2(-120.0, 40.0)),
		_anchor("c", Vector2(-1000.0, 800.0), Vector2(0.0, 150.0)),
		_anchor("d", Vector2(4000.0, 900.0))])
	assert_eq(warp.folds(100.0), [] as Array[Vector2])

func test_a_move_that_drags_a_place_across_its_neighbour_is_reported_as_a_fold() -> void:
	# In the centre band the two are 100 m apart in the game, and the first is sent 300 m east, past the second.
	var warp := _make([], [_anchor("a", Vector2(600.0, 600.0), Vector2(300.0, 0.0)), _anchor("b", Vector2(800.0, 600.0))])
	var folds := warp.folds(100.0)
	assert_gt(folds.size(), 0)
	for at in folds:
		assert_lt(at.distance_to(Vector2(700.0, 600.0)), 1500.0, "the fold is reported where it is")

# --- What later tasks use ---

func test_a_line_is_given_more_points_before_it_is_warped() -> void:
	var from := Vector2(4000.0, -3000.0)
	var to := Vector2(5000.0, -3000.0)
	var line := _narrow.line_to_game(PackedVector2Array([from, to]))
	assert_eq(line.size(), 41, "1000 m in stretches of 25 m")
	for i in line.size():
		assert_almost_eq(line[i], _narrow.to_game(from.lerp(to, i / 40.0)), Vector2(0.01, 0.01))
	assert_eq(_narrow.line_to_game(PackedVector2Array([from, to]), 400.0).size(), 4)
	assert_eq(_narrow.line_to_game(PackedVector2Array([from])), PackedVector2Array([_narrow.to_game(from)]))
	assert_eq(_narrow.line_to_game(PackedVector2Array()), PackedVector2Array())
	var outline := _narrow.line_to_game(PackedVector2Array([from, to, Vector2(4500.0, -2500.0), from]), 100.0)
	assert_eq(outline[0], outline[outline.size() - 1], "a closed outline stays closed")

func test_banks_and_islands_come_out_warped_and_are_kept() -> void:
	var banks := _narrow.banks_game()
	assert_eq(banks.size(), 1)
	assert_eq(banks[0][0], banks[0][banks[0].size() - 1])
	assert_gt(banks[0].size(), 400, "more points than the four corners")
	# Every point of it is at the floor or wider from the far bank, or at the river's end.
	var north := PackedVector2Array()
	var south := PackedVector2Array()
	for p in banks[0]:
		if p.x > 1500.0 and p.x < 2300.0 and p.y < 0.0:
			north.append(p)
		elif p.x > 1500.0 and p.x < 2300.0:
			south.append(p)
	assert_gt(north.size(), 50)
	for p in north:
		assert_almost_eq(MapGeo.distance_to_polyline(p, south), 150.5, 0.5)
	assert_eq(_narrow.islands_game(), [] as Array[PackedVector2Array])
	assert_same(_narrow.banks_game(), banks)

func test_channel_widths_lists_the_cross_sections_measured() -> void:
	var entries := _narrow.channel_widths()
	assert_gt(entries.size(), 100)
	var middle := 0
	for entry in entries:
		assert_eq(entry.keys(), ["at_real", "at_game", "width_real", "width_step1", "width_game"])
		var at: Vector2 = entry["at_real"]
		assert_almost_eq(entry["at_game"], _narrow.to_game(at), Vector2(0.01, 0.01))
		if at.x > 3500.0 and at.x < 7500.0:
			middle += 1
			assert_almost_eq(at.y, 0.0, 1.0, "half way across")
			assert_almost_eq(entry["width_real"], 300.0, 0.5)
			assert_almost_eq(entry["width_step1"], 300.0 * _narrow.radial(at.x, 90.0) / at.x, 0.5)
			assert_almost_eq(entry["width_game"], 150.5, 0.5)
	assert_gt(middle, 100)
	assert_same(_narrow.channel_widths(), entries)

func test_a_map_with_no_water_and_no_anchors_has_nothing_to_fold() -> void:
	var warp := _make()
	assert_eq(warp.folds(100.0), [] as Array[Vector2])
	assert_eq(warp.banks_game(), [] as Array[PackedVector2Array])
	assert_eq(warp.channel_widths(), [] as Array[Dictionary])
	assert_eq(warp.to_game(Vector2.ZERO), Vector2.ZERO)

# --- The real shore ---

func test_the_real_rivers_come_out_wide_enough_and_unfolded() -> void:
	var ref := MapReference.load_from(REAL)
	var data := _data(ref, [], ONE_SECTOR, 40.441559, -80.013367, 0.3)
	var started := Time.get_ticks_msec()
	var warp := MapWarp.make(data, ref)
	var folds := warp.folds(100.0)
	var took := (Time.get_ticks_msec() - started) / 1000.0
	assert_eq(folds, [] as Array[Vector2])
	assert_lt(took, 30.0, "make and the fold test, in seconds")
	assert_almost_eq(warp.to_game(Vector2.ZERO), Vector2.ZERO, Vector2(0.01, 0.01))
	var in_city := 0
	var too_narrow: Array[Dictionary] = []
	var widened: Array[Dictionary] = []
	for entry in warp.channel_widths():
		if entry["at_real"].length() >= 9000.0:
			continue
		in_city += 1
		if entry["width_game"] < 150.0:
			too_narrow.append(entry)
		if entry["width_step1"] >= 150.0 and entry["width_game"] > entry["width_step1"] + 1.0:
			widened.append(entry)
	assert_gt(in_city, 500)
	assert_eq(too_narrow, [] as Array[Dictionary], "narrower than the floor inside the city")
	assert_eq(widened, [] as Array[Dictionary], "wide enough already, and widened by more than a metre")
	var shore := _dense_shore(warp, ref, 2.0)
	var least := _narrowest(shore, ONE_SECTOR, 3)
	assert_gte(least.x, 148.0, "bank to bank between the samples too, at %s" % _between(shore, least))
	assert_gte(_width_at_the_tip(shore), 148.0, "off the tip of the Point")
	# What decides that a middle is water must agree with MapGeo, which is too slow to use throughout.
	var game: PackedVector2Array = shore["game"]
	var wrong := 0
	var wet := 0
	for k in 300:
		var i := k * 7919 % game.size()
		var p := (game[i] + game[(i + 3000 + 61 * k) % game.size()]) / 2.0
		var in_water := MapGeo.point_in_polygon(p, game)
		wet += int(in_water)
		wrong += int(_in_shore(shore, p) != in_water)
	assert_between(wet, 30, 270, "places tried in the water, of 300")
	assert_eq(wrong, 0)

## The settings the map may use are the ones listed here, not all that lies between them: what holds
## a bank back turns on small shapes in the real shore, and does not ease evenly with the settings.
## The map's own settings are read from the map file, so the sweep follows them when they are fitted
## again: they are tried as they stand, with the city factor a step or two to either side, and with
## the centre factor and the centre radius each at the far end of its allowed range. The origin is the
## map's too. Round them is a grid with one sector, trimmed to the half of the allowed settings the
## map lies in.
## The checks on the shore every 2 real metres are made with the map's own sectors and the two other
## sets of three, to keep the time down. The rest are made at every setting.
func test_the_real_rivers_hold_across_the_settings_the_map_may_use() -> void:
	var cases: Array[Array] = []    # centre factor, centre radius, city factor, sectors
	for city: float in [0.22, 0.25, 0.28]:
		for centre: float in [0.5, 0.6]:
			for radius: float in [2000.0, 2500.0]:
				cases.append([centre, radius, city, ONE_SECTOR])
	cases.append([0.6, 2500.0, 0.20, [{"bearing_deg": 45.0, "city_radius_real_m": 10000.0, "outer_factor": 0.3},
		{"bearing_deg": 180.0, "city_radius_real_m": 7000.0, "outer_factor": 0.15},
		{"bearing_deg": 300.0, "city_radius_real_m": 8500.0, "outer_factor": 0.2}]])
	cases.append([0.5, 2000.0, 0.25, [{"bearing_deg": 0.0, "city_radius_real_m": 8000.0, "outer_factor": 0.25},
		{"bearing_deg": 120.0, "city_radius_real_m": 10000.0, "outer_factor": 0.15},
		{"bearing_deg": 240.0, "city_radius_real_m": 7000.0, "outer_factor": 0.3}]])
	# The map's own. A file that cannot be read as it should be is a failed test, not a broken script.
	var file: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/map/map.json"))
	var is_whole := file is Dictionary and file.get("condense") is Dictionary and file.get("origin") is Dictionary
	if is_whole:
		for key: String in ["centre_factor", "centre_radius_real_m", "city_factor"]:
			is_whole = is_whole and (file["condense"].get(key) is float or file["condense"].get(key) is int)
		is_whole = is_whole and file["condense"].get("sectors") is Array
		is_whole = is_whole and file["origin"].get("lat") is float and file["origin"].get("lon") is float
	assert_true(is_whole, "res://data/map/map.json has its origin and its condensing settings")
	if not is_whole:
		return
	var own: Dictionary = file["condense"]
	var lat: float = file["origin"]["lat"]
	var lon: float = file["origin"]["lon"]
	var own_sectors: Array = own["sectors"]
	assert_gt(own_sectors.size(), 1, "the map has a sector for each direction")
	for sector: Variant in own_sectors:
		is_whole = is_whole and sector is Dictionary
		for key: String in ["bearing_deg", "city_radius_real_m", "outer_factor"]:
			is_whole = is_whole and (sector.get(key) is float or sector.get(key) is int)
	assert_true(is_whole, "each sector of the map has its bearing, its city radius and its outer factor")
	if not is_whole:
		return
	for i in own_sectors.size() - 1:
		assert_lt(own_sectors[i]["bearing_deg"], own_sectors[i + 1]["bearing_deg"], "the map's sectors are in order of bearing")
	var own_city: float = own["city_factor"]
	var own_centre: float = own["centre_factor"]
	var own_radius: float = own["centre_radius_real_m"]
	assert_between(own_city, 0.18, 0.28, "the map's city factor is one it may use")
	assert_between(own_centre, 0.5, 0.6, "the map's centre factor is one it may use")
	assert_between(own_radius, 1500.0, 2500.0, "the map's centre radius is one it may use")
	for step: float in [0.0, -0.02, -0.01, 0.01, 0.02]:
		if own_city + step > 0.1799 and own_city + step < 0.2801:
			cases.append([own_centre, own_radius, own_city + step, own_sectors])
	# And with the centre at the end of its allowed range that is farther from the map's own.
	cases.append([0.6 if own_centre < 0.55 else 0.5, own_radius, own_city, own_sectors])
	cases.append([own_centre, 2500.0 if own_radius < 2000.0 else 1500.0, own_city, own_sectors])
	var ref := MapReference.load_from(REAL)
	var started := Time.get_ticks_msec()
	for case in cases:
		var sectors: Array = case[3]
		var settings := "centre %.1f to %d m, city %.2f, %d sectors" % [case[0], case[1], case[2], sectors.size()]
		var warp := MapWarp.make(_data(ref, [], sectors, lat, lon, case[2], case[1], case[0]), ref)
		assert_almost_eq(warp.to_game(Vector2.ZERO), Vector2.ZERO, Vector2(0.01, 0.01), settings)
		var in_city := 0
		var too_narrow := 0
		var least := INF
		var least_at := Vector2.ZERO
		var widened := 0.0
		for entry in warp.channel_widths():
			var at: Vector2 = entry["at_real"]
			if at.length() >= _city_radius(sectors, MapGeo.bearing_deg(at)):
				continue
			in_city += 1
			if entry["width_game"] < 150.0:
				too_narrow += 1
			if entry["width_game"] < least:
				least = entry["width_game"]
				least_at = at
			if entry["width_step1"] >= 150.0:
				widened = maxf(widened, entry["width_game"] - entry["width_step1"])
		assert_gt(in_city, 500, settings)
		assert_eq(too_narrow, 0, "%s: %d of %d widths under the floor, the least %.2f at %s" % [settings, too_narrow, in_city, least, least_at])
		# The rule is there so that wide rivers are not blown up. 3 m is looser than the 1 m of the
		# test above, and cannot be seen on a river of 150 m or more.
		assert_lte(widened, 3.0, "%s: a channel wide enough after the bands is widened by this much" % settings)
		assert_eq(warp.folds(100.0), [] as Array[Vector2], settings)
		# Round the jogs in the bank at Brunot Island, where the map is nearest to folding. The bands
		# alone leave about 0.05 of each square metre there at the least.
		var ground := _least_area(warp, Rect2(-3350.0, -3850.0, 700.0, 600.0), 6.0)
		assert_gt(ground.x, 0.01, "%s: the ground at (%.0f, %.0f) is folded, or nearly" % [settings, ground.y, ground.z])
		if sectors.size() == 1:
			continue    # what follows takes a second a case
		var shore := _dense_shore(warp, ref, 2.0)
		var gap := _narrowest(shore, sectors, 3)
		assert_gte(gap.x, 148.0, "%s: bank to bank between the samples too, at %s" % [settings, _between(shore, gap)])
		assert_gte(_width_at_the_tip(shore), 148.0, "%s: off the tip of the Point" % settings)
		assert_eq(_crossings(shore, sectors), [] as Array[Vector2], "%s: the shore crosses itself" % settings)
	assert_lt((Time.get_ticks_msec() - started) / 1000.0, 100.0, "the sweep, in seconds")

# --- Measuring the real shore closely ---

## The shore of the real rivers in the game with a place every `step` real metres, and every 25 m
## where it is well outside the city. "real" and "game" are the places, "along" the real metres of
## shore to each from the first, "whole" those all the way round, "turn" the sign of the loop's area,
## and "top" and "strips" are what _in_shore() needs.
func _dense_shore(warp: MapWarp, ref: MapReference, step: float) -> Dictionary:
	assert_eq(ref.banks_real().size(), 1, "the rivers are one body of water")
	var loop := ref.banks_real()[0]
	var real := PackedVector2Array()
	var game := PackedVector2Array()
	var along := PackedFloat32Array()
	var whole := 0.0
	var twice_area := 0.0
	for k in loop.size() - 1:
		var a := loop[k]
		var b := loop[k + 1]
		var pieces := maxi(1, ceili(a.distance_to(b) / (step if minf(a.length(), b.length()) < 11000.0 else 25.0)))
		for j in pieces:
			var p := a.lerp(b, float(j) / pieces)
			real.append(p)
			game.append(warp.to_game(p))
			along.append(whole + a.distance_to(b) * j / pieces)
		whole += a.distance_to(b)
		twice_area += a.cross(b)
	var shore := {"real": real, "game": game, "along": along, "whole": whole, "turn": signf(twice_area)}
	shore.merge(_strips(game))
	return shore

func _in_city(p: Vector2, sectors: Array) -> bool:
	return p.length() < _city_radius(sectors, MapGeo.bearing_deg(p))

## Whether the line from place `i` of the shore to place `j` is one from bank to bank: it starts
## and ends in the water, its middle is water, and it is 1,000 m or more round by the shore.
func _is_across(shore: Dictionary, i: int, j: int) -> bool:
	var along: PackedFloat32Array = shore["along"]
	var arc := absf(along[i] - along[j])
	if minf(arc, shore["whole"] - arc) < 1000.0:
		return false
	var game: PackedVector2Array = shore["game"]
	for pair: Array in [[i, j], [j, i]]:
		var from: int = pair[0]
		var here := game[from]
		var before := (here - game[posmod(from - 1, game.size())]) * float(shore["turn"])
		var after := (game[(from + 1) % game.size()] - here) * float(shore["turn"])
		var way := game[pair[1]] - here
		var inside := [before.cross(way) > 0.0, after.cross(way) > 0.0]
		var bulges := before.cross(after) * float(shore["turn"]) > 0.0
		if not (inside[0] and inside[1] if bulges else inside[0] or inside[1]):
			return false
	return _in_shore(shore, (game[i] + game[j]) / 2.0)

## The numbers of the stretches of the shore, by which of a stack of strips STRIP_M high they pass
## through: "strips", from the northernmost, which starts at "top". A stretch has the number of its first place.
func _strips(game: PackedVector2Array) -> Dictionary:
	var top := INF
	var bottom := -INF
	for p in game:
		top = minf(top, p.y)
		bottom = maxf(bottom, p.y)
	var strips: Array[PackedInt32Array] = []
	strips.resize(int((bottom - top) / STRIP_M) + 1)
	for i in game.size():
		var a := game[i].y - top
		var b := game[(i + 1) % game.size()].y - top
		for strip in range(int(minf(a, b) / STRIP_M), int(maxf(a, b) / STRIP_M) + 1):
			strips[strip].append(i)
	return {"top": top, "strips": strips}

## Whether a place in the game is inside the shore. The same test as MapGeo.point_in_polygon, made on
## the stretches in the place's own strip only. Geometry2D.is_point_in_polygon is not used because on
## this shore, with its tens of thousands of points, it now and then takes water for land.
func _in_shore(shore: Dictionary, p: Vector2) -> bool:
	var strips: Array[PackedInt32Array] = shore["strips"]
	var strip := floori((p.y - float(shore["top"])) / STRIP_M)
	if strip < 0 or strip >= strips.size():
		return false
	var game: PackedVector2Array = shore["game"]
	var inside := false
	for i in strips[strip]:
		var a := game[i]
		var b := game[(i + 1) % game.size()]
		if (a.y > p.y) != (b.y > p.y) and p.x < a.x + (b.x - a.x) * (p.y - a.y) / (b.y - a.y):
			inside = not inside
	return inside

## The least distance from bank to bank with either end in the city, in x, measured from every
## `every`-th place, and the two places in y and z. At most 160.
func _narrowest(shore: Dictionary, sectors: Array, every: int) -> Vector3:
	var real: PackedVector2Array = shore["real"]
	var game: PackedVector2Array = shore["game"]
	var best := Vector3(160.0, -1.0, -1.0)
	var boxes: Array[Rect2] = []
	var runs: Array[PackedInt32Array] = []
	var run := PackedInt32Array()
	for i in range(0, real.size(), every):
		if real[i].length() < 10500.0:
			run.append(i)
		if run.size() == 32 or (i + every >= real.size() and not run.is_empty()):
			var box := Rect2(game[run[0]], Vector2.ZERO)
			for k in run:
				box = box.expand(game[k])
			boxes.append(box.grow(best.x / 2.0))
			runs.append(run)
			run = PackedInt32Array()
	for m in runs.size():
		for n in range(m, runs.size()):
			if not boxes[m].intersects(boxes[n]):
				continue
			for i in runs[m]:
				for j in runs[n]:
					if game[i].distance_squared_to(game[j]) < best.x * best.x and _is_across(shore, i, j) \
							and (_in_city(real[i], sectors) or _in_city(real[j], sectors)):
						best = Vector3(game[i].distance_to(game[j]), i, j)
	return best

func _between(shore: Dictionary, gap: Vector3) -> String:
	return "nowhere" if gap.y < 0.0 else "%s to %s" % [shore["real"][int(gap.y)], shore["real"][int(gap.z)]]

## The least distance across the water from the shore within 60 real metres of the origin. At most 200.
func _width_at_the_tip(shore: Dictionary) -> float:
	var real: PackedVector2Array = shore["real"]
	var game: PackedVector2Array = shore["game"]
	var near := PackedInt32Array()
	for j in real.size():
		if game[j].length() < 300.0:    # the tip is the origin in the game too
			near.append(j)
	var least := 200.0
	for i in near:
		if real[i].length() > 60.0:
			continue
		for j in near:
			if game[i].distance_to(game[j]) < least and _is_across(shore, i, j):
				least = game[i].distance_to(game[j])
	return least

## Real places in the city where the shore in the game crosses itself.
func _crossings(shore: Dictionary, sectors: Array) -> Array[Vector2]:
	var real: PackedVector2Array = shore["real"]
	var game: PackedVector2Array = shore["game"]
	var found: Array[Vector2] = []
	var cells := {}
	for i in game.size():
		if not _in_city(real[i], sectors):
			continue
		var a := game[i]
		var b := game[(i + 1) % game.size()]
		var low := Vector2i((a.min(b) / 5.0).floor())
		var high := Vector2i((a.max(b) / 5.0).floor())
		for x in range(low.x, high.x + 1):
			for y in range(low.y, high.y + 1):
				var cell: Array = cells.get_or_add(Vector2i(x, y), [])
				for j: int in cell:
					if i - j > 1 and i - j < game.size() - 1 \
							and Geometry2D.segment_intersects_segment(a, b, game[j], game[(j + 1) % game.size()]) != null:
						found.append(real[i])
				cell.append(i)
	return found

## The least the ground of the game is stretched in a box: game square metres to a real one, in x,
## found from a metre east and a metre south of a place every `step`, and where in y and z. It is
## below nothing where the map is turned over.
func _least_area(warp: MapWarp, box: Rect2, step: float) -> Vector3:
	var least := Vector3(INF, 0.0, 0.0)
	for col in int(box.size.x / step) + 1:
		for row in int(box.size.y / step) + 1:
			var p := box.position + Vector2(col, row) * step
			var here := warp.to_game(p)
			var area := (warp.to_game(p + Vector2(1.0, 0.0)) - here).cross(warp.to_game(p + Vector2(0.0, 1.0)) - here)
			if area < least.x:
				least = Vector3(area, p.x, p.y)
	return least

## Real metres from the origin to the city's edge on a bearing. The sectors are in order of bearing.
func _city_radius(sectors: Array, bearing: float) -> float:
	for i in sectors.size():
		var from: Dictionary = sectors[i]
		var to: Dictionary = sectors[(i + 1) % sectors.size()]
		var wide := fposmod(to["bearing_deg"] - from["bearing_deg"], 360.0)
		var along := fposmod(bearing - from["bearing_deg"], 360.0)
		if along < wide:
			return lerpf(from["city_radius_real_m"], to["city_radius_real_m"], along / wide)
	return sectors[0]["city_radius_real_m"]
