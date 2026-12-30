extends GutTest
## The height field: half the real height above the river, flat water, and the height edits.
## The ground is made up in the test from a function of the real position, about an origin at 40 N, 80 W.

const SMALL := "res://test/fixtures/map_small"
const REAL := "res://data/map/reference"
const LAT := 40.0
const LON := -80.0
const REAL_LAT := 40.441559    # the tip of the Point
const REAL_LON := -80.013367
const RIVER_LEVEL := 216.0
const ONE_SECTOR: Array = [{"bearing_deg": 0.0, "city_radius_real_m": 9000.0, "outer_factor": 0.2}]
## Ground 100 m above the river in reality, 50 in the game.
const LEVEL_M := 316.0

var _real_ref: MapReference
var _real_warp: MapWarp
var _real_field: MapHeights    # 3 km square about the Point

func before_all() -> void:
	_real_ref = MapReference.load_from(REAL)
	_real_warp = MapWarp.make(_data(_real_ref, [], [], REAL_LAT, REAL_LON, 0.2), _real_ref)
	_real_field = MapHeights.make(_data(_real_ref, [], [], REAL_LAT, REAL_LON, 0.2), _real_ref, _real_warp,
		Rect2(-1500.0, -1500.0, 3000.0, 3000.0))

# --- Building a map in the test ---

## A place given in real metres as the table writes it, to its millionth of a degree.
func _ll(p: Vector2) -> Array:
	return [snappedf(LAT - rad_to_deg(p.y / MapGeo.EARTH_RADIUS_M), 0.000001),
		snappedf(LON + rad_to_deg(p.x / (MapGeo.EARTH_RADIUS_M * cos(deg_to_rad(LAT)))), 0.000001)]

func _level(_p: Vector2) -> float:
	return LEVEL_M

## `ground` gives metres above the sea at a real place; the table holds it to the metre, every
## `step` seconds of arc for `reach` degrees each way from the origin.
func _reference(ground: Callable, shores: Array = [], islands: Array = [], step: int = 3, reach: float = 0.1) -> MapReference:
	var tables := {}
	if not shores.is_empty():
		tables["water"] = {"source": "test", "items": [
			{"id": "river:a", "name": "A", "polygons": shores.map(_ring), "islands": islands.map(_ring)}]}
	var half := roundi(reach * 3600.0 / step)
	var side := 2 * half + 1
	var bytes := PackedByteArray()
	bytes.resize(side * side * 2)
	for row in side:
		for col in side:
			var p := MapGeo.to_real(LAT + (half - row) * step / 3600.0, LON + (col - half) * step / 3600.0, LAT, LON)
			bytes.encode_s16((row * side + col) * 2, roundi(ground.call(p)))
	var edge := half * step / 3600.0
	tables["heights"] = {"north": LAT + edge, "south": LAT - edge, "west": LON - edge, "east": LON + edge,
		"step_arcsec": step, "cols": side, "rows": side}
	return MapReference.from_tables(tables, bytes)

func _ring(corners: PackedVector2Array) -> Array:
	var ring := []
	for p in corners:
		ring.append(_ll(p))
	ring.append(_ll(corners[0]))
	return ring

func _anchor(id: String, at: Vector2, move: Vector2 = Vector2.ZERO) -> Dictionary:
	var anchor := {"id": id, "name": id, "kind": "landmark", "ref": "hand", "real": _ll(at),
		"height_real_m": 200.0, "source": "hand: made up for the test"}
	if move != Vector2.ZERO:
		anchor["move"] = {"dx": move.x, "dz": move.y, "reason": "made up for the test"}
	return anchor

## `metres` is by_m, or to_m for a flatten.
func _edit(kind: String, centre: Vector2, radius: float, metres: float) -> Dictionary:
	return {"kind": kind, "centre_real": _ll(centre), "radius_real_m": radius,
		"to_m" if kind == "flatten" else "by_m": metres, "reason": "made up for the test"}

func _data(ref: MapReference, edits: Array = [], anchors: Array = [], lat: float = LAT, lon: float = LON,
		city: float = 0.25) -> MapData:
	var data := MapData.from_tables({"map": {
		"origin": {"lat": lat, "lon": lon, "source": "made up for the test"},
		"river_level_real_m": RIVER_LEVEL,
		"condense": {"centre_radius_real_m": 2000.0, "centre_factor": 0.5, "city_factor": city, "sectors": ONE_SECTOR},
		"anchors": anchors, "required_places": [], "targets": [], "links": [], "exceptions": []},
		"heights": edits}, ref)
	assert_eq(data.errors, PackedStringArray())
	return data

## A field on level ground, 800 m square about the origin unless told otherwise.
func _on_level(edits: Array, shores: Array = [], extent: Rect2 = Rect2(-400.0, -400.0, 800.0, 800.0)) -> MapHeights:
	var ref := _reference(_level, shores)
	var data := _data(ref, edits)
	return MapHeights.make(data, ref, MapWarp.make(data, ref), extent)

# --- The rule ---

func test_height_is_half_the_real_height_above_the_river() -> void:
	var field := _on_level([])
	for p: Vector2 in [Vector2.ZERO, Vector2(-400.0, 400.0), Vector2(133.0, -71.5)]:
		assert_almost_eq(field.height_at(p), 50.0, 0.5, str(p))

func test_ground_below_river_level_is_zero() -> void:
	var ref := _reference(func(p: Vector2) -> float: return 190.0 if p.x < 0.0 else 226.0)
	var data := _data(ref)
	var field := MapHeights.make(data, ref, MapWarp.make(data, ref), Rect2(-400.0, -400.0, 800.0, 800.0))
	assert_eq(field.height_at(Vector2(-200.0, 50.0)), 0.0)
	assert_almost_eq(field.height_at(Vector2(200.0, 50.0)), 5.0, 0.01)

func test_the_grid_runs_east_then_south_from_the_north_west_corner() -> void:
	# Real ground that rises 1 in 10 to the east and 1 in 5 to the south.
	var ref := _reference(func(p: Vector2) -> float: return 600.0 + 0.1 * p.x + 0.2 * p.y)
	var data := _data(ref)
	var extent := Rect2(-310.0, -205.0, 500.0, 250.0)
	var field := MapHeights.make(data, ref, MapWarp.make(data, ref), extent)
	assert_eq(field.cell, 20.0)
	assert_eq((field.corner() - MapHeights.GRID_CORNER) / 20.0, Vector2(302.0, 225.0), "whole cells from where every grid hangs")
	assert_almost_eq(field.corner(), Vector2(-319.755, -222.686), Vector2(0.001, 0.001), "less than a cell before the box begins")
	assert_eq(field.cols, 27)
	assert_eq(field.rows, 15, "the last row stands past an edge that is not a whole number of cells away")
	var grid := field.grid()
	assert_eq(grid.size(), field.cols * field.rows)
	for node: Vector2i in [Vector2i(0, 0), Vector2i(26, 0), Vector2i(0, 14), Vector2i(7, 3)]:
		var game := field.corner() + Vector2(node) * field.cell
		var expected := 0.5 * (600.0 + 0.1 * 2.0 * game.x + 0.2 * 2.0 * game.y - RIVER_LEVEL)
		assert_almost_eq(grid[node.y * field.cols + node.x], expected, 0.5, str(node))
		assert_almost_eq(field.height_at(game), grid[node.y * field.cols + node.x], 0.001, str(node))

func test_past_the_edge_the_height_is_that_at_the_edge() -> void:
	var ref := _reference(func(p: Vector2) -> float: return 600.0 + 0.1 * p.x)
	var data := _data(ref)
	var field := MapHeights.make(data, ref, MapWarp.make(data, ref), Rect2(-400.0, -400.0, 800.0, 800.0))
	assert_gt(field.height_at(Vector2(400.0, 30.0)), field.height_at(Vector2(-400.0, 30.0)) + 70.0)
	var last := field.corner() + Vector2(field.cols - 1, field.rows - 1) * field.cell
	assert_almost_eq(field.height_at(Vector2(9000.0, 30.0)), field.height_at(Vector2(last.x, 30.0)), 0.0001)
	assert_almost_eq(field.height_at(Vector2(-9000.0, -9000.0)), field.height_at(field.corner()), 0.0001)

func test_a_hill_lands_where_the_warp_puts_it() -> void:
	# A cone beside a river that the warp widens, so that the river floor moves the hill too.
	var top := Vector2(4000.0, 0.0)
	var ref := _reference(func(p: Vector2) -> float: return maxf(RIVER_LEVEL, 616.0 - 0.3 * p.distance_to(top)),
		[PackedVector2Array([Vector2(2500.0, 300.0), Vector2(6000.0, 300.0), Vector2(6000.0, 600.0), Vector2(2500.0, 600.0)])],
		[], 1, 0.07)
	var data := _data(ref)
	var warp := MapWarp.make(data, ref)
	assert_gt(warp.to_game(top).distance_to(top.normalized() * warp.radial(4000.0, 90.0)), 5.0, "the river floor moves the hill")
	var extent := Rect2(1000.0, -500.0, 1000.0, 1000.0)
	var field := MapHeights.make(data, ref, warp, extent)
	var grid := field.grid()
	var best := 0
	for i in grid.size():
		if grid[i] > grid[best]:
			best = i
	var peak := field.corner() + Vector2(best % field.cols, floori(float(best) / field.cols)) * field.cell
	assert_lt(peak.distance_to(warp.to_game(top)), 20.0)
	assert_almost_eq(field.height_at(warp.to_game(top)), 200.0, 10.0)

func test_height_at_is_continuous_across_cells() -> void:
	# Ground that rises 1 in 1 to the south-east, in the centre band, where the slope is the real one.
	var ref := _reference(func(p: Vector2) -> float: return 2500.0 + (p.x + p.y) / sqrt(2.0))
	var data := _data(ref)
	var field := MapHeights.make(data, ref, MapWarp.make(data, ref), Rect2(-400.0, -400.0, 800.0, 800.0))
	for way: Vector2 in [Vector2.RIGHT, Vector2.DOWN, Vector2(1.0, 1.0).normalized()]:
		var from := -way * 400.0 + Vector2(3.0, 7.0)
		var most := 0.0
		for step in 800:    # forty cells
			most = maxf(most, absf(field.height_at(from + way * (step + 1)) - field.height_at(from + way * step)))
		assert_between(most, 0.5, 2.0, str(way))

# --- Water ---

## On a 3 m grid over `box` every place in the water is at 0, and so is the shore itself. A place on
## land is not, unless the shore is near: a node at 0 is no more than a cell's diagonal (28.3 m)
## from it, and a place at 0 no more than half of one from such a node.
func _check_water(field: MapHeights, warp: MapWarp, box: Rect2) -> void:
	var wet := 0
	var raised := 0
	var dry := 0
	var sunk := 0
	for row in int(box.size.y / 3.0):
		var shores := _shores_on_row(warp, box.position.y + row * 3.0)
		for col in int(box.size.x / 3.0):
			var p := box.position + Vector2(col, row) * 3.0
			var height := field.height_at(p)
			if _is_wet(p, shores):
				wet += 1
				raised += int(height != 0.0)
			elif height > 0.0:
				dry += 1
			else:
				sunk += int(_to_shore(warp, p) > 42.5)
	assert_gt(wet, 100, "there is water in the box")
	assert_gt(dry, 100, "and land")
	assert_eq(raised, 0, "places in the water that are not at 0, of %d" % wet)
	assert_eq(sunk, 0, "dry places at 0 too far from the shore")
	var shore_raised := 0
	for loop: PackedVector2Array in warp.banks_game() + warp.islands_game():
		for i in range(1, loop.size()):
			for p: Vector2 in [loop[i], loop[i].lerp(loop[i - 1], 0.37)]:
				shore_raised += int(box.has_point(p) and field.height_at(p) != 0.0)
	assert_eq(shore_raised, 0, "places on the shore that are not at 0")

func _to_shore(warp: MapWarp, p: Vector2) -> float:
	var gap := INF
	for loop: PackedVector2Array in warp.banks_game() + warp.islands_game():
		gap = minf(gap, MapGeo.distance_to_polyline(p, loop))
	return gap

## Where the shores cross the line from west to east at `y`. (Geometry2D.is_point_in_polygon is
## not used here: on the real shore it is wrong about one place in a thousand.)
func _shores_on_row(warp: MapWarp, y: float) -> PackedFloat64Array:
	var crossings := PackedFloat64Array()
	for loop: PackedVector2Array in warp.banks_game() + warp.islands_game():
		for i in range(1, loop.size()):
			var a := loop[i - 1]
			var b := loop[i]
			if (a.y > y) != (b.y > y):
				crossings.append(a.x + (b.x - a.x) * (y - a.y) / (b.y - a.y))
	return crossings

## An odd number of shores lies to the east of a place in the water: islands stand inside the banks.
func _is_wet(p: Vector2, shores: PackedFloat64Array) -> bool:
	var east := 0
	for x in shores:
		east += int(x > p.x)
	return east % 2 == 1

func test_a_river_is_zero_from_bank_to_bank() -> void:
	# Aslant to the grid, and running out of the field at both ends.
	var along := Vector2.from_angle(0.4) * 1900.0
	var across := along.orthogonal().normalized() * 200.0
	var shore := PackedVector2Array([-along - across, along - across, along + across, -along + across])
	var ref := _reference(_level, [shore])
	var data := _data(ref)
	var warp := MapWarp.make(data, ref)
	var box := Rect2(-410.0, -410.0, 820.0, 820.0)
	_check_water(MapHeights.make(data, ref, warp, box), warp, box)

func test_no_more_than_a_cell_of_the_shore_is_flattened() -> void:
	# The south bank is at 110 in the game, in the middle of a row of cells.
	var field := _on_level([], [PackedVector2Array([Vector2(-1500.0, -220.0), Vector2(1500.0, -220.0),
		Vector2(1500.0, 220.0), Vector2(-1500.0, 220.0)])])
	var row_end := field.corner().y + ceilf((110.0 - field.corner().y) / field.cell) * field.cell
	assert_between(row_end, 112.0, 128.0, "the bank is well inside its row")
	assert_eq(field.height_at(Vector2(33.0, 110.0)), 0.0)
	assert_almost_eq(field.height_at(Vector2(33.0, row_end + 10.0)), 25.0, 0.5)
	assert_almost_eq(field.height_at(Vector2(33.0, row_end + 20.0)), 50.0, 0.5)

func test_an_island_stands_out_of_the_water() -> void:
	var shore := PackedVector2Array([Vector2(-1500.0, -700.0), Vector2(1500.0, -700.0), Vector2(1500.0, 700.0), Vector2(-1500.0, 700.0)])
	var island := PackedVector2Array([Vector2(-400.0, -250.0), Vector2(500.0, -150.0), Vector2(300.0, 260.0), Vector2(-350.0, 200.0)])
	var ref := _reference(_level, [shore], [island])
	var data := _data(ref)
	var warp := MapWarp.make(data, ref)
	# The field's edges are in the water on every side but the north.
	var box := Rect2(-300.0, -450.0, 600.0, 700.0)
	var field := MapHeights.make(data, ref, warp, box)
	_check_water(field, warp, box)
	assert_almost_eq(field.height_at(Vector2.ZERO), 50.0, 0.5)

func test_a_place_is_by_water_when_a_corner_of_its_cell_was_flattened() -> void:
	# On level ground at 50 m a corner at 0 is one that was flattened. A river aslant to the grid, one way and
	# the other, so that each corner of a cell is somewhere the only one.
	var alone := [0, 0, 0, 0]
	for slant: float in [0.4, -0.4]:
		var along := Vector2.from_angle(slant) * 1900.0
		var across := along.orthogonal().normalized() * 200.0
		var field := _on_level([], [PackedVector2Array([-along - across, along - across, along + across, -along + across])])
		var grid := field.grid()
		var counts := [0, 0]
		var wrong := 0
		for row in field.rows - 1:
			for col in field.cols - 1:
				var i := row * field.cols + col
				var corners := [grid[i], grid[i + 1], grid[i + field.cols], grid[i + field.cols + 1]]
				var expected := corners.has(0.0)
				counts[int(expected)] += 1
				if corners.count(0.0) == 1:
					alone[corners.find(0.0)] += 1
				for within: Vector2 in [Vector2(0.5, 0.5), Vector2(0.03, 0.03), Vector2(0.97, 0.97), Vector2(0.03, 0.97)]:
					wrong += int(field.is_by_water(field.corner() + (Vector2(col, row) + within) * field.cell) != expected)
		assert_gt(counts[0], 100)
		assert_gt(counts[1], 100)
		assert_eq(wrong, 0, str(slant))
	assert_gt(alone.min(), 0, str(alone))

func test_past_the_edge_a_place_is_by_water_when_the_nearest_cell_is() -> void:
	# Water in the south of the field only.
	var field := _on_level([], [PackedVector2Array([Vector2(-1500.0, 500.0), Vector2(1500.0, 500.0), Vector2(1500.0, 1500.0), Vector2(-1500.0, 1500.0)])])
	for x: float in [-9000.0, 0.0, 9000.0]:
		assert_true(field.is_by_water(Vector2(x, 9000.0)), str(x))
		assert_false(field.is_by_water(Vector2(x, -9000.0)), str(x))

func test_low_ground_away_from_water_is_not_by_it() -> void:
	var ref := _reference(func(_p: Vector2) -> float: return 190.0)    # under the river's level
	var data := _data(ref)
	var field := MapHeights.make(data, ref, MapWarp.make(data, ref), Rect2(-400.0, -400.0, 800.0, 800.0))
	assert_eq(field.height_at(Vector2.ZERO), 0.0)
	assert_false(field.is_by_water(Vector2.ZERO))

func test_on_the_real_table_a_place_is_by_water_when_the_water_is_near() -> void:
	# Always when it is in the water or within a cell of the shore, and never when that is farther than the far
	# corner of the next cell but one.
	var wet := 0
	var near := 0
	var dry := 0
	var wrong := 0
	for row in 98:
		var y := -1490.0 + row * 30.7
		var shores := _shores_on_row(_real_warp, y)
		for col in 98:
			var p := Vector2(-1490.0 + col * 30.7, y)
			var found := _real_field.is_by_water(p)
			var gap := _to_shore(_real_warp, p)
			if _is_wet(p, shores):
				wet += 1
				wrong += int(not found)
			elif gap < 19.9:
				near += 1
				wrong += int(not found)
			elif gap > 2.0 * sqrt(2.0) * 20.0 + 0.1:
				dry += 1
				wrong += int(found)
	assert_gt(wet, 100)
	assert_gt(near, 50)
	assert_gt(dry, 100)
	assert_eq(wrong, 0)

func test_a_field_that_lies_all_in_the_water_is_zero() -> void:
	var shore := PackedVector2Array([Vector2(-1500.0, -700.0), Vector2(1500.0, -700.0), Vector2(1500.0, 700.0), Vector2(-1500.0, 700.0)])
	var grid := _on_level([], [shore], Rect2(-100.0, -100.0, 200.0, 200.0)).grid()
	assert_eq(grid.size(), 144, "11 cells each way, as the box begins between two nodes")
	assert_eq(grid.count(0.0), 144)

func test_a_channel_narrower_than_a_cell_is_zero_along_its_whole_middle() -> void:
	# A creek that runs aslant out of a river, 16 m wide in reality and 8 in the game. The warp
	# leaves an inlet as narrow as it is.
	var mouth := Vector2(0.0, 600.0)
	var head := Vector2(700.0, -700.0)
	var side := (head - mouth).orthogonal().normalized() * 8.0
	var shore := PackedVector2Array([Vector2(-1500.0, 600.0), mouth - side, head - side, head + side, mouth + side,
		Vector2(1500.0, 600.0), Vector2(1500.0, 1000.0), Vector2(-1500.0, 1000.0)])
	var ref := _reference(_level, [shore])
	var data := _data(ref)
	var warp := MapWarp.make(data, ref)
	var field := MapHeights.make(data, ref, warp, Rect2(-400.0, -400.0, 900.0, 900.0))
	var raised := 0
	var wet := 0
	for i in range(5, 1000):
		var p := warp.to_game(mouth.lerp(head, i / 1000.0))
		wet += int(_is_wet(p, _shores_on_row(warp, p.y)))
		raised += int(field.height_at(p) != 0.0)
	assert_eq(wet, 995, "the walk keeps to the creek")
	assert_eq(raised, 0)
	var middle := mouth.lerp(head, 0.5)
	assert_lt(warp.to_game(middle - side).distance_to(warp.to_game(middle + side)), 12.0, "the creek is narrower than a cell")
	assert_almost_eq(field.height_at(warp.to_game(middle + side * 12.0)), 50.0, 0.5, "the land beside it stands")

# --- Edits ---

func test_lower_takes_the_stated_metres_off_the_top_and_nothing_at_the_rim() -> void:
	# 500 real metres is 250 in the game here.
	var field := _on_level([_edit("lower", Vector2(100.0, -60.0), 500.0, 20.0)])
	var top := Vector2(50.0, -30.0)
	assert_almost_eq(field.height_at(top), 30.0, 0.5)
	assert_almost_eq(field.height_at(top + Vector2(125.0, 0.0)), 40.0, 1.0, "half way out")
	assert_almost_eq(field.height_at(top + Vector2(0.0, 250.0)), 50.0, 0.2, "at the rim")
	assert_almost_eq(field.height_at(top + Vector2(-280.0, 0.0)), 50.0, 0.01, "past the rim")

func test_raise_adds_the_stated_metres_at_the_centre_and_nothing_at_the_rim() -> void:
	var field := _on_level([_edit("raise", Vector2(100.0, -60.0), 500.0, 20.0)])
	var top := Vector2(50.0, -30.0)
	assert_almost_eq(field.height_at(top), 70.0, 0.5)
	assert_almost_eq(field.height_at(top + Vector2(0.0, 250.0)), 50.0, 0.2)

func test_flatten_sets_the_height_inside_its_radius() -> void:
	# In the game: 12 m to 150 m out, then up to the untouched 50 at 225.
	var field := _on_level([_edit("flatten", Vector2.ZERO, 300.0, 12.0)])
	for p: Vector2 in [Vector2.ZERO, Vector2(120.0, 0.0), Vector2(-80.0, 80.0)]:
		assert_almost_eq(field.height_at(p), 12.0, 0.001, str(p))
	assert_almost_eq(field.height_at(Vector2(0.0, 255.0)), 50.0, 0.001)
	var most := 0.0
	for x in 300:
		var step := field.height_at(Vector2(x + 1, 0.0)) - field.height_at(Vector2(x, 0.0))
		assert_gte(step, -0.0001)
		most = maxf(most, step)
	assert_lt(most, 1.0, "38 m over 75 is no cliff")

func test_edits_are_made_in_the_order_of_the_file() -> void:
	var flatten := _edit("flatten", Vector2.ZERO, 300.0, 12.0)
	var lift := _edit("raise", Vector2.ZERO, 500.0, 10.0)
	assert_almost_eq(_on_level([flatten, lift]).height_at(Vector2.ZERO), 22.0, 0.1)
	assert_almost_eq(_on_level([lift, flatten]).height_at(Vector2.ZERO), 12.0, 0.001)

func test_an_edit_takes_nothing_below_the_river() -> void:
	var lowered := _on_level([_edit("lower", Vector2.ZERO, 500.0, 80.0)])
	assert_eq(lowered.height_at(Vector2.ZERO), 0.0)
	assert_almost_eq(lowered.height_at(Vector2(0.0, 300.0)), 50.0, 0.01)
	assert_eq(_on_level([_edit("flatten", Vector2.ZERO, 300.0, -5.0)]).height_at(Vector2(60.0, 0.0)), 0.0)

func test_an_edit_does_not_lift_water() -> void:
	var shore := PackedVector2Array([Vector2(-1500.0, -200.0), Vector2(1500.0, -200.0), Vector2(1500.0, 200.0), Vector2(-1500.0, 200.0)])
	for edit: Dictionary in [_edit("raise", Vector2.ZERO, 600.0, 40.0), _edit("flatten", Vector2.ZERO, 600.0, 90.0)]:
		var field := _on_level([edit], [shore])
		var raised := 0
		for x in range(-300, 301, 7):
			for y in range(-99, 100, 3):
				raised += int(field.height_at(Vector2(x, y)) != 0.0)
		assert_eq(raised, 0, edit["kind"])
		assert_gt(field.height_at(Vector2(0.0, 140.0)), 55.0, "the land beside it is raised")

# --- Finding the real place ---

func test_a_folded_warp_and_a_short_table_still_give_the_same_sound_field_each_time() -> void:
	# The first anchor is sent past the second, which turns the ground between them over. The
	# table ends 1,100 m from the origin, and the field goes on to 40 km in the corners.
	var ref := _reference(func(p: Vector2) -> float: return 316.0 + 0.1 * p.x, [], [], 3, 0.01)
	var data := _data(ref, [], [_anchor("a", Vector2(600.0, 600.0), Vector2(300.0, 0.0)), _anchor("b", Vector2(800.0, 600.0))])
	var warp := MapWarp.make(data, ref)
	assert_gt(warp.folds(100.0).size(), 0)
	for extent: Rect2 in [Rect2(-200.0, -200.0, 1200.0, 1000.0), Rect2(-7000.0, 5000.0, 2000.0, 2000.0)]:
		var grid := MapHeights.make(data, ref, warp, extent).grid()
		var unsound := 0
		for height in grid:
			unsound += int(not (height >= 0.0 and height <= 110.0))    # a NAN is neither
		assert_gt(grid.size(), 1000)
		assert_eq(unsound, 0, str(extent))
		assert_gt(grid[0], 1.0, "the field is not empty")
		assert_eq(MapHeights.make(data, ref, warp, extent).grid(), grid, str(extent))

func test_the_small_map_field_builds_in_under_five_seconds() -> void:
	var ref := MapReference.load_from(SMALL + "/reference")
	var data := MapData.load_from(SMALL, ref)
	assert_eq(data.errors, PackedStringArray())
	var warp := MapWarp.make(data, ref)
	var box := Rect2(-2500.0, -2500.0, 5000.0, 5000.0)
	var started := Time.get_ticks_msec()
	var field := MapHeights.make(data, ref, warp, box)
	assert_lt((Time.get_ticks_msec() - started) / 1000.0, 5.0, "seconds")
	_check_water(field, warp, Rect2(-1500.0, -600.0, 1500.0, 1200.0))
	# The ridge the tunnel goes through: 320 m, over a river at 200.
	assert_almost_eq(field.height_at(warp.to_game(data.real_of(&"southview_tunnel"))), 60.0, 3.0)

# --- The real ground ---

func test_the_real_river_off_the_point_is_zero() -> void:
	for real: Vector2 in [Vector2(-60.0, 0.0), Vector2(-200.0, 0.0), Vector2(-400.0, -100.0)]:
		assert_true(_real_ref.is_water(real), str(real))
		assert_eq(_real_field.height_at(_real_warp.to_game(real)), 0.0, str(real))
	_check_water(_real_field, _real_warp, Rect2(-700.0, -500.0, 1400.0, 1000.0))

## Half the real height above the river, which is what the game's ground is made from.
func _half(real: Vector2) -> float:
	return maxf(0.0, 0.5 * (_real_ref.height_at(real) - RIVER_LEVEL))

func test_mount_washington_stands_at_half_its_real_height() -> void:
	var outline := _real_ref.line_real(&"nb:Mount Washington")
	var box := Rect2(outline[0], Vector2.ZERO)
	for p in outline:
		box = box.expand(p)
	var top := outline[0]
	for row in int(box.size.y / 30.0):
		for col in int(box.size.x / 30.0):
			var p := box.position + Vector2(col, row) * 30.0
			if MapGeo.point_in_polygon(p, outline) and _real_ref.height_at(p) > _real_ref.height_at(top):
				top = p
	assert_between(_half(top), 50.0, 90.0)
	# A height between nodes is a mean of four, on average no more than half a cell's diagonal
	# (14 m) off. Where the ground falls 1 in 3 beside the top, that is 5 m.
	assert_almost_eq(_real_field.height_at(_real_warp.to_game(top)), _half(top), 5.0)

func test_the_real_ground_stands_at_half_its_height_away_from_water() -> void:
	var shore := PackedVector2Array()    # no more than 13 m from one point to the next
	for loop: PackedVector2Array in _real_warp.banks_game() + _real_warp.islands_game():
		for p in loop:
			if p.length() < 2500.0:
				shore.append(p)
	var off := PackedFloat32Array()
	var outside := 0
	for x in range(-3000, 3001, 150):
		for y in range(-3000, 3001, 150):
			var real := Vector2(x, y)
			var game := _real_warp.to_game(real)
			if maxf(absf(game.x), absf(game.y)) > 1450.0 or _near_any(game, shore, 70.0):
				continue
			var height := _real_field.height_at(game)
			off.append(absf(height - _half(real)))
			# The four nodes round a place are within a cell's diagonal of it, and a mean of them is
			# neither above nor below all the ground so near. 1 m is for ground between the places tried.
			var least := INF
			var most := 0.0
			for dx in range(-150, 151, 15):
				for dy in range(-150, 151, 15):
					var beside := real + Vector2(dx, dy)
					if _real_warp.to_game(beside).distance_to(game) < 28.3:
						least = minf(least, _half(beside))
						most = maxf(most, _half(beside))
			outside += int(height < least - 1.0 or height > most + 1.0)
	assert_gt(off.size(), 300)
	assert_eq(outside, 0, "places higher or lower than all the ground within a cell")
	# A field out of place by one cell would be off by 2 m on a slope of 1 in 10.
	off.sort()
	assert_lt(off[off.size() / 2], 0.5, "metres off at half of the places")
	assert_lt(off[off.size() * 19 / 20], 3.0, "metres off at all but a twentieth")

func test_the_ground_of_the_full_map_is_the_real_ground_out_to_the_corners() -> void:
	# The whole map, 7 km each way from the Point: the other real tests stop at 1,450 m.
	var data := _data(_real_ref, [], [], REAL_LAT, REAL_LON, 0.2)
	var started := Time.get_ticks_msec()
	var field := MapHeights.make(data, _real_ref, _real_warp, Rect2(-7000.0, -7000.0, 14000.0, 14000.0))
	assert_lt((Time.get_ticks_msec() - started) / 1000.0, 30.0, "seconds")
	var shore := PackedVector2Array()
	for loop: PackedVector2Array in _real_warp.banks_game() + _real_warp.islands_game():
		shore.append_array(loop)
	# Places on rings about the Point, by metres in the game. Past 7 km only the corners of the map
	# are left. The last kilometre and a half to each corner is not tried: out there the map runs past
	# the table of heights, and the ground goes on as it was at the table's edge.
	for ring: float in [1500.0, 2500.0, 3500.0, 4500.0, 5500.0, 6500.0, 7500.0, 8400.0]:
		var off := PackedFloat32Array()
		var ground := PackedFloat32Array()
		for k in 96:
			var way := Vector2.from_angle((k + 0.5) * TAU / 96.0)
			# The bands put 2,000 m at 1,000, and past that a real metre is 0.2 in the game.
			var real := way * (2000.0 + (ring - 1000.0) / 0.2)
			var game := _real_warp.to_game(real)
			if maxf(absf(game.x), absf(game.y)) > 6990.0 or _near_any(game, shore, 70.0):
				continue
			off.append(absf(field.height_at(game) - _half(real)))
			ground.append(_half(real))
		var where := "%d m out, %d places" % [ring, off.size()]
		off.sort()
		ground.sort()
		assert_gt(off.size(), 10, where)
		assert_gt(ground[ground.size() - 1] - ground[0], 20.0, "the ground is not level: " + where)
		assert_lt(off[off.size() / 2], 1.0, "metres off at half of them, " + where)
		assert_lt(off[off.size() - 1], 10.0, "metres off at the worst, " + where)

func _near_any(p: Vector2, others: PackedVector2Array, reach: float) -> bool:
	for other in others:
		if p.distance_squared_to(other) < reach * reach:
			return true
	return false
