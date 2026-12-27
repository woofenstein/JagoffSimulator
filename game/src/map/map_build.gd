class_name MapBuild
extends RefCounted
## Builds the whole map from a folder that holds the map file, with the reference table in `reference`.

## Ground kept round what is on the map.
const MARGIN_M := 200.0
## The map goes no farther from the origin than this on any side.
const REACH_M := 8000.0

## A map whose `data.errors` is not empty has nothing more in it. Without heights the rest is the same.
static func build(dir: String, with_heights: bool = true) -> BuiltMap:
	var started := Time.get_ticks_usec()
	var map := BuiltMap.new()
	map.ref = MapReference.load_from(dir + "/reference")
	map.data = MapData.load_from(dir, map.ref)
	if map.data.errors.is_empty():
		_build(map, with_heights)
	map.build_seconds = (Time.get_ticks_usec() - started) / 1000000.0
	return map

static func _build(map: BuiltMap, with_heights: bool) -> void:
	map.warp = MapWarp.make(map.data, map.ref)
	map.banks_game = map.warp.banks_game()
	map.islands_game = map.warp.islands_game()
	for id: StringName in map.data.anchors:
		map.anchors_game[id] = map.warp.to_game(map.data.real_of(id))
	for area in map.data.areas:
		map.areas_game[area["id"]] = _area_rings(area, map)
	map.extent = _extent(map)
	if with_heights:
		map.heights = MapHeights.make(map.data, map.ref, map.warp, map.extent)
	map.roads = MapRoads.make(map.data, map.warp, map.heights)

static func _area_rings(area: Dictionary, map: BuiltMap) -> Array[PackedVector2Array]:
	var rings: Array[PackedVector2Array] = []
	for member: StringName in area["members"]:
		rings.append(map.warp.line_to_game(map.ref.line_real(member)))
	if rings.is_empty():
		rings.append(map.warp.line_to_game(area["outline_real"]))
	return rings

static func _extent(map: BuiltMap) -> Rect2:
	var points := PackedVector2Array(map.anchors_game.values())
	for rings: Array[PackedVector2Array] in map.areas_game.values():
		for ring in rings:
			points.append_array(ring)
	for road in map.data.roads:    # the roads themselves need the heights, and those the extent
		points.append_array(map.warp.line_to_game(road["points_real"]))
	if points.is_empty():
		return Rect2()
	var box := Rect2(points[0], Vector2.ZERO)
	for p in points:
		box = box.expand(p)
	return box.grow(MARGIN_M).intersection(Rect2(-REACH_M, -REACH_M, 2.0 * REACH_M, 2.0 * REACH_M))
