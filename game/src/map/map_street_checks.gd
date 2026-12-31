class_name MapStreetChecks
extends RefCounted
## The checks of the side streets. MapChecks runs them: `local_streets` from round 3 on, `side_streets` from round 4.

## The least share of its usable ground that a full neighborhood has near a road or a street, and any other area.
const LEAST_FULL := 0.9
const LEAST := 0.75

## Two things that join are as high as each other there to this, in metres.
const JOIN_LEVEL_M := 0.1

static func least_of(area: Dictionary) -> float:
	return LEAST_FULL if area["level"] == &"full" else LEAST

## The layer's own rules, looked at in the layer the map has, which is the one its file holds: a file can be old
## work or edited by hand, whatever its first lines say. Each street, path and flight of steps has an id that no
## other has, a line, a height for each point of it, and an area or a ground. None that is by the water lies lower
## than the lowest road there (see MapRiverside). And at a join a street is as high as the road or the street it
## meets, which is a road of the map, at a place along it.
## Keys: a street's id; for a join, the ids of both with " + " between.
static func side_streets(found: MapFindings) -> void:
	var built := found.built
	if built.streets == null:
		found.could_not_check("side streets", built.streets_fault if built.streets_fault != "" else
			"the map was built without its side streets, so there is nothing to look at")
		return
	var streets := built.streets.streets
	found.looked_at = "%s and %s" % [MapFindings.count(streets.size(), "street"), MapFindings.count(built.streets.joins.size(), "join")]
	var seen := {}
	var is_sound := PackedByteArray()
	var river := MapRiverside.of(built)
	for street in streets:
		var id := String(street.id)
		is_sound.append(int(street.line.size() >= 2 and street.heights.size() == street.line.size()))
		if id == "" or seen.has(id):
			found.add(id, "%s is the id of more than one street" % id if id != "" else "a street has no id")
		seen[id] = true
		if is_sound[is_sound.size() - 1] == 0:
			found.add(id, "%s has no line, or not one height for each point of it" % id)
			continue
		if not MapStreets.WIDTH_M.has(street.kind) or (street.area == &"") == (street.ground == &""):
			found.add(id, "%s is no street, path or flight of steps, or is not of one area or one ground" % id)
		var under := river.below(street.line, street.heights)
		if under["m"] > MapRiverside.SPARE_M:
			found.add_measured(id, "%s lies %.2f m lower than the lowest road by the water there, which is at %.2f m, %s" % [
				_named(street), under["m"], under["road_m"], found.where(under["at"])], under["m"], "m")
	var road_length := {}    # the id of each road of the map -> its length
	for road in built.roads.roads:
		road_length[road.id] = road.length()
	for join in built.streets.joins:
		var of_road := join.with_road != &""
		var with_id := String(join.with_road if of_road else streets[join.with_street].id if join.with_street >= 0 and join.with_street < streets.size() else &"")
		var key := "%s + %s" % [streets[join.street].id if join.street >= 0 and join.street < streets.size() else &"", with_id]
		var is_there := join.street >= 0 and join.street < streets.size() and is_sound[join.street] == 1 and with_id != ""
		is_there = is_there and (road_length.has(join.with_road) if of_road else is_sound[join.with_street] == 1)
		if not is_there:
			found.add(key, "a join is of a street or a road that the map does not have: %s" % key)
			continue
		var street := streets[join.street]
		var its_length: float = road_length[join.with_road] if of_road else MapGeo.polyline_length(streets[join.with_street].line)
		if join.street_m < -MapStreets.SAME_JOIN_M or join.street_m > MapGeo.polyline_length(street.line) + MapStreets.SAME_JOIN_M \
				or join.with_m < -MapStreets.SAME_JOIN_M or join.with_m > its_length + MapStreets.SAME_JOIN_M:
			found.add(key, "%s joins %s at a place that is not on both" % [_named(street), with_id])
			continue
		var here := MapFootWays.height_on(street, join.street_m)
		var there := built.roads.height_at(join.with_road, join.with_m) if of_road else MapFootWays.height_on(streets[join.with_street], join.with_m)
		if absf(here - there) > JOIN_LEVEL_M:
			found.add_measured(key, "%s is %.2f m %s than %s where they join, %s" % [_named(street), absf(here - there), "higher" if here > there else "lower",
				found.road_name(join.with_road) if of_road else _named(streets[join.with_street]),
				found.where(MapStreets.place_on(street.line, join.street_m))], absf(here - there), "m")

## A street by its name and its id, or by its id alone.
static func _named(street: MapStreets.Street) -> String:
	return "%s (%s)" % [street.name, street.id] if street.name != "" else String(street.id)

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
