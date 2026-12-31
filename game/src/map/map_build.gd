class_name MapBuild
extends RefCounted
## Builds the whole map from a folder that holds the map file, with the reference table in `reference`.

## Ground kept round what is on the map.
const MARGIN_M := 200.0
## The map goes no farther from the origin than this on any side.
const REACH_M := 8000.0

## A map whose `data.errors` is not empty has nothing more in it. Without heights the rest is the same.
## The side streets are there only when asked for. They are read from the file that MapStreetFile keeps in the
## folder, and not laid, which takes longer than all the rest: when that file is missing, not whole or out of date,
## the map has none, and `streets_fault` says why. With `lays` they are laid anew, as `tools/map.sh lay` does to
## write the file, and as a folder made up for a test needs it.
## In an exported game the scripts that the streets were laid by are not there as text, so MapStreetFile.stamp() gives
## "", the map has no side streets, and `streets_fault` is set. MapStreetFile says what Stage 2b is to decide for it.
static func build(dir: String, with_heights: bool = true, with_streets: bool = false, lays: bool = false) -> BuiltMap:
	var started := Time.get_ticks_usec()
	var ref := MapReference.load_from(dir + "/reference")
	var map := build_from(MapData.load_from(dir, ref), ref, with_heights, with_streets and lays)
	if with_streets and map.data.errors.is_empty():
		var read_from := Time.get_ticks_usec()
		if lays:
			map.streets.reads = ref.asked()
			map.streets.made_from = MapStreetFile.stamp(dir, ref, map.streets.reads)
		else:
			var faults := PackedStringArray()
			var streets := MapStreetFile.load(dir.path_join(MapStreetFile.NAME), faults)
			if streets == null:
				map.streets_fault = faults[0]
			elif streets.made_from == "" or streets.made_from != MapStreetFile.stamp(dir, ref, streets.reads):
				map.streets_fault = MapStreetFile.OUT_OF_DATE
			else:
				map.streets = streets
			map.streets_seconds = (Time.get_ticks_usec() - read_from) / 1000000.0
	map.build_seconds = (Time.get_ticks_usec() - started) / 1000000.0
	return map

## The same from a map file already loaded, for one that was changed after it was read. `data` is loaded with `ref`.
## Its side streets are always laid: there is no file of them for a map that is on no disk.
static func build_from(data: MapData, ref: MapReference, with_heights: bool = true, with_streets: bool = false) -> BuiltMap:
	var started := Time.get_ticks_usec()
	var map := BuiltMap.new()
	map.ref = ref
	map.data = data
	if data.errors.is_empty():
		_build(map, with_heights)
		if with_streets:
			var laid_from := Time.get_ticks_usec()
			map.streets = MapStreets.make(map)
			map.streets_seconds = (Time.get_ticks_usec() - laid_from) / 1000000.0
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
	for ground in map.data.grounds:
		map.grounds_game[ground["id"]] = map.warp.line_to_game(
			ground["outline_real"] if ground["ref"] == &"" else map.ref.line_real(ground["ref"]))
	for landmark in map.data.landmarks:
		map.landmarks_game[landmark["id"]] = map.warp.to_game(landmark["real"])
	map.extent = _extent(map)
	if with_heights:
		map.heights = MapHeights.make(map.data, map.ref, map.warp, map.extent)
	for ground in map.data.grounds:
		if ground["kind"] == &"park":
			map.open_ground[ground["id"]] = MapCover.make(ground, map.grounds_game[ground["id"]], map.heights, _grounds_meeting(ground["id"], map))
	map.roads = MapRoads.make(map.data, map.warp, map.heights)

## The outlines of the other grounds that have some of their ground inside this one, or this one inside them.
static func _grounds_meeting(id: StringName, map: BuiltMap) -> Array[PackedVector2Array]:
	var out: Array[PackedVector2Array] = []
	for other: StringName in map.grounds_game:
		if other != id and not Geometry2D.intersect_polygons(map.grounds_game[id], map.grounds_game[other]).is_empty():
			out.append(map.grounds_game[other])
	return out

static func _area_rings(area: Dictionary, map: BuiltMap) -> Array[PackedVector2Array]:
	var rings: Array[PackedVector2Array] = []
	for member: StringName in area["members"]:
		rings.append(map.warp.line_to_game(map.ref.line_real(member)))
	for member: StringName in area["members"]:
		for piece in map.ref.more_real(member):
			rings.append(map.warp.line_to_game(piece))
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
