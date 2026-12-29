class_name MapGroundChecks
extends RefCounted
## The checks of the grounds (parks, cemeteries, zoos and basins) and of the landmarks. MapChecks runs them. Each
## puts what it finds into the MapFindings it is given.

## Along a footprint, which is small, places are looked at no farther apart than this.
const FOOTPRINT_STEP_M := 1.0
## A footprint that touches the water by no more than this only touches the shore: rounding is less.
const TOUCH_M := 0.01

## Keys: "landmark <id>", "ground <id>". A landmark must be dry all over. A ground may stray over the bank as far as a
## road may.
static func landmarks_dry(found: MapFindings) -> void:
	var built := found.built
	found.looked_at = "%s, %s" % [MapFindings.count(built.data.landmarks.size(), "landmark"), MapFindings.count(built.data.grounds.size(), "ground")]
	for landmark in built.data.landmarks:
		var outline := footprint(built.landmarks_game[landmark["id"]], landmark["footprint_m"])
		_add_if_wet(found, "landmark %s" % landmark["id"], landmark["name"], outline, FOOTPRINT_STEP_M, TOUCH_M)
	for ground in built.data.grounds:
		_add_if_wet(found, "ground %s" % ground["id"], "the outline of %s" % ground["name"], built.grounds_game[ground["id"]],
			MapRoadChecks.DRY_STEP_M, MapRoadChecks.DRY_SLACK_M)

## A landmark's footprint as a closed ring. It stands square to the map: its width runs from west to east and its
## depth from north to south.
static func footprint(middle: Vector2, size: Vector2) -> PackedVector2Array:
	var half := size / 2.0
	return PackedVector2Array([middle - half, middle + Vector2(half.x, -half.y), middle + half, middle + Vector2(-half.x, half.y), middle - half])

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
