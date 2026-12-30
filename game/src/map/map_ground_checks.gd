class_name MapGroundChecks
extends RefCounted
## The checks of the grounds (parks, cemeteries, zoos and basins) and of the landmarks. MapChecks runs them. Each
## puts what it finds into the MapFindings it is given.

## Along a footprint, which is small, places are looked at no farther apart than this.
const FOOTPRINT_STEP_M := 1.0
## A footprint that touches the water by no more than this only touches the shore: rounding is less.
const TOUCH_M := 0.01
## A stadium keeps this far from the line of every road, a trail among them.
const STADIUM_CLEAR_M := 6.0
## No side street, path or flight of steps comes nearer to a footprint than this, with so much to spare for rounding.
const LANDMARK_CLEAR_M := 6.0
const LANDMARK_SPARE_M := 0.1
## What is no farther from an area than this serves it as what is in it does.
const SERVES_M := 60.0

## Keys: "landmark <id>", "landmark <id> roads" for a stadium by a road, "ground <id>". A landmark must be dry all
## over. A ground may stray over the bank as far as a road may.
static func landmarks_dry(found: MapFindings) -> void:
	var built := found.built
	found.looked_at = "%s, %s" % [MapFindings.count(built.data.landmarks.size(), "landmark"), MapFindings.count(built.data.grounds.size(), "ground")]
	for landmark in built.data.landmarks:
		var outline := footprint(built.landmarks_game[landmark["id"]], landmark["footprint_m"], landmark["bearing_deg"])
		_add_if_wet(found, "landmark %s" % landmark["id"], landmark["name"], outline, FOOTPRINT_STEP_M, TOUCH_M)
		if landmark["kind"] == &"stadium":
			_add_if_by_a_road(found, landmark, outline)
	for ground in built.data.grounds:
		_add_if_wet(found, "ground %s" % ground["id"], "the outline of %s" % ground["name"], built.grounds_game[ground["id"]],
			MapRoadChecks.DRY_STEP_M, MapRoadChecks.DRY_SLACK_M)

## Key: the area. A trailhead is a place to park and no landmark. What is a full neighborhood's own has its middle in it.
static func landmarks_each(found: MapFindings) -> void:
	var built := found.built
	found.looked_at = MapFindings.count(built.data.areas.size(), "area")
	var things: Array[PackedVector2Array] = []
	var middles := PackedVector2Array()
	for landmark in built.data.landmarks:
		if landmark["kind"] != &"trailhead":
			things.append(footprint(built.landmarks_game[landmark["id"]], landmark["footprint_m"], landmark["bearing_deg"]))
			middles.append(built.landmarks_game[landmark["id"]])
	for ground in built.data.grounds:
		things.append(built.grounds_game[ground["id"]])
		middles.append(_middle(built.grounds_game[ground["id"]]))
	var stations := PackedVector2Array()
	for id: StringName in built.data.anchors:
		if built.data.anchors[id]["kind"] == &"station":
			stations.append(built.anchors_game[id])
	for area in built.data.areas:
		var rings: Array[PackedVector2Array] = built.areas_game[area["id"]]
		if not Array(things).any(func(thing: PackedVector2Array) -> bool: return _serves(thing, rings)) \
				and not Array(stations).any(func(at: Vector2) -> bool: return _serves(PackedVector2Array([at, at]), rings)):
			found.add(String(area["id"]), "%s has no landmark, no park or other ground and no station, in it or within %.0f m of it" % [area["name"], SERVES_M])
		elif area["level"] == &"full" and not Array(middles).any(func(at: Vector2) -> bool: return _is_in(at, rings)):
			found.add(String(area["id"]), "%s is a full neighborhood and has no landmark or ground of its own" % area["name"])

static func _is_in(at: Vector2, rings: Array[PackedVector2Array]) -> bool:
	return rings.any(func(ring: PackedVector2Array) -> bool: return MapGeo.point_in_polygon(at, ring))

## Whether a thing is in an area or near it, or lies all round it.
static func _serves(thing: PackedVector2Array, rings: Array[PackedVector2Array]) -> bool:
	return _is_in(thing[0], rings) or rings.any(func(ring: PackedVector2Array) -> bool:
		return MapOutlines.is_within(thing, ring, SERVES_M) or thing.size() > 3 and MapGeo.point_in_polygon(ring[0], thing))

## The centre of what a ring encloses.
static func _middle(ring: PackedVector2Array) -> Vector2:
	var sum := Vector2.ZERO
	var twice := 0.0
	for i in ring.size():
		var a := ring[i] - ring[0]
		var b := ring[(i + 1) % ring.size()] - ring[0]
		sum += (a + b) * a.cross(b)
		twice += a.cross(b)
	return ring[0] + sum / (3.0 * twice)

## What the side streets keep out of round a landmark: its footprint, and LANDMARK_CLEAR_M on every side of it. A
## trailhead's lot lies beside the path it is for, so it has nothing round it.
static func kept_clear(built: BuiltMap, landmark: Dictionary) -> PackedVector2Array:
	var size: Vector2 = landmark["footprint_m"]
	if landmark["kind"] != &"trailhead":
		size += Vector2.ONE * 2.0 * (LANDMARK_CLEAR_M + LANDMARK_SPARE_M)
	return footprint(built.landmarks_game[landmark["id"]], size, landmark["bearing_deg"])

## A landmark's footprint as a closed ring: size.x along its compass bearing, and size.y across that. Its first side
## is the one on the left of someone who looks along the bearing, from its near end.
static func footprint(middle: Vector2, size: Vector2, bearing_deg: float) -> PackedVector2Array:
	var along := Vector2.UP.rotated(deg_to_rad(bearing_deg)) * size.x / 2.0
	var across := Vector2.RIGHT.rotated(deg_to_rad(bearing_deg)) * size.y / 2.0
	return PackedVector2Array([middle - along - across, middle + along - across, middle + along + across, middle - along + across, middle - along - across])

## Names the road nearest to a stadium, when that is too near.
static func _add_if_by_a_road(found: MapFindings, landmark: Dictionary, outline: PackedVector2Array) -> void:
	var least := INF
	var nearest: MapRoads.Road = null
	for road in found.built.roads.roads:
		var rings: Array[PackedVector2Array] = [outline]
		var lines: Array[PackedVector2Array] = [road.line]
		var gap := 0.0 if MapGeo.point_in_polygon(road.line[0], outline) else MapOutlines.gap(rings, lines)
		if gap < least:
			least = gap
			nearest = road
	if least < STADIUM_CLEAR_M:
		found.add_measured("landmark %s roads" % landmark["id"], "%s stands %.1f m from %s %s, and must be %.0f m" % [
			landmark["name"], least, found.road_name(nearest.id), found.where(found.built.landmarks_game[landmark["id"]]), STADIUM_CLEAR_M],
			least, "m", MapFindings.Worse.LOWER)

## No river is so small that it could lie inside a ring and not reach its line.
static func _add_if_wet(found: MapFindings, key: String, name: String, ring: PackedVector2Array, step: float, slack: float) -> void:
	var farthest := 0.0
	var farthest_at := Vector2.ZERO
	for i in range(1, ring.size()):
		var steps := maxi(ceili(ring[i - 1].distance_to(ring[i]) / step), 1)
		for k in steps:
			var at := ring[i - 1].lerp(ring[i], (k + 1.0) / steps)
			var out := MapRoadChecks.out_from_shore(found.built, at)
			if out > farthest:
				farthest = out
				farthest_at = at
	if farthest > slack:
		found.add_measured(key, "%s is in the river %s, %.1f m from the shore" % [name, found.where(farthest_at), farthest], farthest, "m")
