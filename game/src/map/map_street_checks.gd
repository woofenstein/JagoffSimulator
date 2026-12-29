class_name MapStreetChecks
extends RefCounted
## The check of the side streets. MapChecks runs it, from round 3 on.

## The least share of its usable ground that a full neighborhood has near a road or a street, and any other area.
const LEAST_FULL := 0.9
const LEAST := 0.75

static func least_of(area: Dictionary) -> float:
	return LEAST_FULL if area["level"] == &"full" else LEAST

## Keys: an area's id.
static func local_streets(found: MapFindings) -> void:
	var built := found.built
	if built.streets == null:
		found.could_not_check("side streets", "the map was built without its side streets, so there is nothing to look at")
		return
	found.looked_at = MapFindings.count(built.data.areas.size(), "area")
	var filling := MapStreets.Filling.new(built)
	for area in built.data.areas:
		var share: float = filling.fill_of(area)["share"]
		if share < least_of(area):
			found.add_measured(area["id"], "%s has %.2f %s within %.0f m of a road or a side street, and must have %.2f" % [area["name"],
				MapFindings.rounded(share, MapFindings.GROUND, MapFindings.Worse.LOWER), MapFindings.GROUND, MapStreets.FILL_NEAR_M, least_of(area)],
				share, MapFindings.GROUND, MapFindings.Worse.LOWER)
