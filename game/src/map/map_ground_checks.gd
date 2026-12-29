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
