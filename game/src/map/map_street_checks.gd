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

## Slack for rounding where a measure is set against its limit: of a slope in metres to the hundred, of the clear
## width beside a parkway, and of how far in the water or inside a ring a place may seem to be.
const PCT_SLACK := 0.01
const CLEAR_SLACK_M := 0.05
const WET_M := 0.5
const INSIDE_SLACK_M := 0.01
const RING_SLACK_M := 0.01
## Between two points a street has one slope when its heights are no farther than this from the straight line.
const ONE_SLOPE_M := 0.03
## How far apart the places are at which a street is looked at: for its height above the ground, for the parkways,
## for the water, and for the rings it keeps out of.
const GROUND_STEP_M := 1.0
const CLEAR_STEP_M := 1.0
const WATER_STEP_M := 5.0
const INSIDE_STEP_M := 2.0

## The roads as a side street meets them, for the check and for the tests of the layer. `on_ground` has the parts
## of the roads that a street may join, each with its road in `on_ground_road`. `barred` has what no street may
## meet: the bridges, and the parkways, ramps and trails where they are in no tunnel, each with a name, the kind of
## its road, and in `clear` how far a street keeps from it: MapStreets.clear_of() for a parkway or a ramp on the
## ground, and 0 for a trail and for a bridge.
class Bars:
	var on_ground: Array[PackedVector2Array] = []
	var on_ground_road: Array[StringName] = []
	var barred: Array[PackedVector2Array] = []
	var barred_name := PackedStringArray()
	var barred_kind: Array[StringName] = []
	var clear := PackedFloat32Array()

	func _init(built: BuiltMap) -> void:
		for i in built.roads.roads.size():
			var road := built.roads.roads[i]
			var spans: Array[Array] = []
			for k in road.spans.size():
				spans.append([road.spans[k][0], road.spans[k][1], built.data.roads[i]["spans"][k]["kind"] == &"bridge"])
			spans.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
			spans.append([road.length(), road.length(), false])
			var at := 0.0
			for span in spans:
				if span[0] > at + 1.0:
					if MapStreetField.NOT_FOLLOWED.has(road.kind):
						barred.append(road.piece(at, span[0]))
						barred_name.append(String(road.id))
						barred_kind.append(road.kind)
						clear.append(MapStreets.clear_of(built.data.roads[i]["lanes_each_way"]) if road.kind != &"trail" else 0.0)
					else:
						on_ground.append(road.piece(at, span[0]))
						on_ground_road.append(road.id)
				if span[2]:
					barred.append(road.piece(span[0], span[1]))
					barred_name.append("the bridge of %s" % road.id)
					barred_kind.append(road.kind)
					clear.append(0.0)
				at = maxf(at, span[1])

## The most a street may rise between two of its points, in metres to the hundred: a side street of the pattern, one
## with a name (a pin or a drive), and a path. A flight of steps has no such limit: see steepest().
static func slope_limit(street: MapStreets.Street) -> float:
	match street.kind:
		&"path":
			return MapFootWays.PATH_PCT
		&"steps":
			return MapCitySteps.MADE_PCT.y
	return MapStreets.PIN_PCT if street.name != "" else MapStreets.STREET_PCT

## The steepest stretch of a street, as {pct, at_m}: what it rises in a hundred, and how far along it begins. A
## stretch runs from one place where the street changes its slope to the next. A flight of steps is taken as one,
## from its foot to its head: its treads are the laying's to judge.
static func steepest(street: MapStreets.Street) -> Dictionary:
	var along := PackedFloat32Array([0.0])
	for k in range(1, street.line.size()):
		along.append(along[k - 1] + street.line[k - 1].distance_to(street.line[k]))
	var last := along.size() - 1
	if street.kind == &"steps":
		return {"pct": absf(street.heights[last] - street.heights[0]) / maxf(along[last], 0.001) * 100.0, "at_m": 0.0}
	var worst := {"pct": 0.0, "at_m": 0.0}
	var from := 0
	for k in range(1, along.size()):
		var is_end := k == last
		if not is_end and along[k] > along[from]:
			var slope := (street.heights[k] - street.heights[from]) / (along[k] - along[from])
			is_end = absf(street.heights[k + 1] - (street.heights[k] + slope * (along[k + 1] - along[k]))) > ONE_SLOPE_M
		if is_end and along[k] > along[from]:
			var pct := absf(street.heights[k] - street.heights[from]) / (along[k] - along[from]) * 100.0
			if pct > worst["pct"]:
				worst = {"pct": pct, "at_m": along[from]}
			from = k
	return worst

## Where a street is farthest above or below the ground, as {m, at}: looked at every metre from half a metre along,
## which is not where the laying measures.
static func off_the_ground(built: BuiltMap, street: MapStreets.Street) -> Dictionary:
	var worst := {"m": 0.0, "at": street.line[0]}
	var walked := 0.0
	var next := 0.5 * GROUND_STEP_M
	for k in range(1, street.line.size()):
		var step := street.line[k - 1].distance_to(street.line[k])
		while next <= walked + step and step > 0.0:
			var part := (next - walked) / step
			var at := street.line[k - 1].lerp(street.line[k], part)
			var off := absf(lerpf(street.heights[k - 1], street.heights[k], part) - built.heights.height_at(at))
			if off > worst["m"]:
				worst = {"m": off, "at": at}
			next += GROUND_STEP_M
		walked += step
	return worst

## Where a street comes nearest to a parkway or a ramp that it is nearer to than it may be, as {m, clear, name, at},
## or {} when it keeps clear of them all.
static func by_a_parkway(street: MapStreets.Street, bars: Bars) -> Dictionary:
	var box := box_of(street.line)
	var worst := {}
	var places := PackedVector2Array()
	for k in bars.barred.size():
		if bars.clear[k] <= 0.0 or not box_of(bars.barred[k]).grow(bars.clear[k]).intersects(box):
			continue
		if places.is_empty():
			places = MapGeo.resample(street.line, CLEAR_STEP_M)
		for p in places:
			var apart := MapGeo.distance_to_polyline(p, bars.barred[k])
			if apart < bars.clear[k] - CLEAR_SLACK_M and apart < worst.get("m", INF):
				worst = {"m": apart, "clear": bars.clear[k], "name": bars.barred_name[k], "at": p}
	return worst

## The first place of a street that is in the water, as {m, at}: `m` how far from the shore, as
## MapRoadChecks.out_from_shore() has it. {} when it is dry. `water` is what water_of() gives for the map: it finds
## quickly the few places that are worth measuring.
static func in_the_water(built: BuiltMap, street: MapStreets.Street, water: Array[MapGeo.Ring]) -> Dictionary:
	for p in MapGeo.resample(street.line, WATER_STEP_M):
		if water.any(func(ring: MapGeo.Ring) -> bool: return ring.has(p)):
			var out := MapRoadChecks.out_from_shore(built, p)
			if out > WET_M:
				return {"m": out, "at": p}
	return {}

## The water of a map inside its banks, islands and all, for in_the_water().
static func water_of(built: BuiltMap) -> Array[MapGeo.Ring]:
	var out: Array[MapGeo.Ring] = []
	for bank in built.banks_game:
		out.append(MapGeo.Ring.new(bank))
	return out

## The landmarks of a map as a street meets them, for by_a_landmark(). For each its name, its footprint, the
## footprint made smaller by RING_SLACK_M on every side, which no street enters or crosses, whether a street without
## a name keeps the ground round it clear as well, and the box of all that.
class Standing:
	var name := PackedStringArray()
	var footprint: Array[PackedVector2Array] = []
	var tight: Array[PackedVector2Array] = []
	var is_kept_clear := PackedByteArray()
	var box: Array[Rect2] = []

	func _init(built: BuiltMap) -> void:
		for landmark in built.data.landmarks:
			name.append(landmark["name"])
			footprint.append(MapStreets.footprint_of(built, landmark))
			tight.append(MapStreets.footprint_of(built, landmark, RING_SLACK_M))
			is_kept_clear.append(int(MapStreets.keeps_clear_of(landmark, false)))
			box.append(MapStreetChecks.box_of(footprint[footprint.size() - 1]).grow(LANDMARK_APART_M))

## How far the line of a street without a name, of a path or of a flight of steps is from a landmark's footprint at
## the least: what the laying keeps clear on every side of it, MapStreets.LANDMARK_CLEAR_M and its spare, less the
## rounding. The laying keeps out of a ring with square corners, MapStreets.kept_clear(), and lets a line that goes
## along the edge of a ring be a little inside it, as on the edge of a ground. So the ring is not what is judged
## here but the distance itself, which holds on every side of the footprint and at its corners alike.
const LANDMARK_APART_M := MapStreets.LANDMARK_CLEAR_M + MapStreets.LANDMARK_SPARE_M - RING_SLACK_M

## Where a street is nearer to a landmark than it may be, as {name, m, clear, at}: `m` how far its line is from the
## footprint, 0 when it is in it; `clear` whether it keeps the ground round the landmark clear as well; `at` where it
## is nearest, or where it first is in the footprint. {} when it is so near to none.
## A street without a name, a path and a flight of steps keep LANDMARK_APART_M from the footprint. A street with a
## name, and any street at a trailhead's lot, keep out of the footprint alone: MapStreets.keeps_clear_of() says
## which, as it does to the laying. The line itself is measured, not places along it, so that no landmark is too
## small to be found.
static func by_a_landmark(street: MapStreets.Street, standing: Standing) -> Dictionary:
	var box := box_of(street.line)
	var is_named := street.kind == &"local" and street.name != ""
	var worst := {}
	for k in standing.box.size():
		if not standing.box[k].intersects(box, true):
			continue
		var keeps_clear := not is_named and standing.is_kept_clear[k] == 1
		var entered: Variant = first_in(street.line, standing.tight[k])
		var gap := 0.0 if entered != null else gap_to(street.line, standing.footprint[k])
		if (entered != null or (keeps_clear and gap < LANDMARK_APART_M)) and gap < worst.get("m", INF):
			worst = {"name": standing.name[k], "m": gap, "clear": keeps_clear, "at": entered if entered != null else nearest_to(street.line, standing.footprint[k])}
	return worst

## The first place where a line is in a closed ring or on it: its first point, or where it first crosses the ring.
## null when it is outside all the way.
static func first_in(line: PackedVector2Array, ring: PackedVector2Array) -> Variant:
	if MapGeo.point_in_polygon(line[0], ring):
		return line[0]
	for i in range(1, line.size()):
		var first: Variant = null
		for k in range(1, ring.size()):
			var crossing: Variant = MapGeo.segment_crossing(line[i - 1], line[i], ring[k - 1], ring[k])
			if crossing != null and (first == null or line[i - 1].distance_squared_to(crossing) < line[i - 1].distance_squared_to(first)):
				first = crossing
		if first != null:
			return first
	return null

## How far a line is from a closed ring at the least: 0 when it begins in it or crosses it.
static func gap_to(line: PackedVector2Array, ring: PackedVector2Array) -> float:
	return 0.0 if first_in(line, ring) != null else nearest_to(line, ring).distance_to(_nearest_on(nearest_to(line, ring), ring))

## The place on a line that is nearest to a ring which it does not cross: two lines that do not cross are nearest
## to each other at a point of one of them.
static func nearest_to(line: PackedVector2Array, ring: PackedVector2Array) -> Vector2:
	var best := line[0]
	var least := INF
	for p in line:
		var apart := MapGeo.distance_to_polyline(p, ring)
		if apart < least:
			least = apart
			best = p
	for p in ring:
		var on := _nearest_on(p, line)
		if p.distance_to(on) < least:
			least = p.distance_to(on)
			best = on
	return best

static func _nearest_on(p: Vector2, line: PackedVector2Array) -> Vector2:
	var best := line[0]
	for i in range(1, line.size()):
		var on := Geometry2D.get_closest_point_to_segment(p, line[i - 1], line[i])
		if p.distance_squared_to(on) < p.distance_squared_to(best):
			best = on
	return best

## The first place of a street that is inside a ground it keeps out of, as {name, at, m}: `m` how far in from the
## edge. {} when it is in none. It may run on a road drawn along the edge, MapStreetLaying.ALONG_M in and no deeper.
## `rings` is the grounds of what MapStreets.kept_out_of() gives for it: the water among the rest is in_the_water()'s
## to find, and the landmarks are by_a_landmark()'s.
static func inside(street: MapStreets.Street, rings: Array[Dictionary], boxes: Array[Rect2]) -> Dictionary:
	var box := box_of(street.line)
	var places := PackedVector2Array()
	for k in rings.size():
		if not boxes[k].intersects(box):
			continue
		if places.is_empty():
			places = MapGeo.resample(street.line, INSIDE_STEP_M)
		var ring: PackedVector2Array = rings[k]["ring"]
		for p in places:
			if MapGeo.point_in_polygon(p, ring):
				var deep := MapGeo.distance_to_polyline(p, ring)
				if deep > MapStreetLaying.ALONG_M + INSIDE_SLACK_M:
					return {"name": rings[k]["name"], "at": p, "m": deep}
	return {}

## The streets of a layer that no road can be reached from by way of the joins, by their places in it.
static func cut_off(layer: MapStreets) -> PackedInt32Array:
	var joins_of: Array[PackedInt32Array] = []
	joins_of.resize(layer.streets.size())
	var reached := PackedByteArray()
	reached.resize(layer.streets.size())
	var next := PackedInt32Array()
	for join in layer.joins:
		if join.street < 0 or join.street >= layer.streets.size() or join.with_street >= layer.streets.size():
			continue
		if join.with_road != &"":
			if reached[join.street] == 0:
				reached[join.street] = 1
				next.append(join.street)
		elif join.with_street >= 0:
			joins_of[join.street].append(join.with_street)
			joins_of[join.with_street].append(join.street)
	while not next.is_empty():
		var street := next[next.size() - 1]
		next.remove_at(next.size() - 1)
		for other in joins_of[street]:
			if reached[other] == 0:
				reached[other] = 1
				next.append(other)
	var out := PackedInt32Array()
	for i in reached.size():
		if reached[i] == 0:
			out.append(i)
	return out

static func box_of(line: PackedVector2Array) -> Rect2:
	var box := Rect2(line[0], Vector2.ZERO)
	for p in line:
		box = box.expand(p)
	return box

## The layer's own rules, looked at in the layer the map has, which is the one its file holds. The file has a hash
## of its own text, so a hand cannot change it unseen; the check is for a layer that the laying itself got wrong.
## - Each street, path and flight of steps has an id that no other has, a line, a height for each point of it, a
##   kind, and an area or a ground.
## - None rises more between two points than its kind may (slope_limit()), and none is farther above or below the
##   ground than MapStreets.CUT_M.
## - None comes nearer to a parkway or a ramp on the ground than MapStreets.clear_of() says.
## - None is in the water, and none inside a ground that the laying keeps it out of (MapStreets.kept_out_of()).
## - None enters a landmark's footprint, and none without a name comes nearer to one than the laying keeps clear
##   round it (by_a_landmark()).
## - Every one can be reached from a road by way of the joins.
## - None that is by the water lies lower than the lowest road there (see MapRiverside).
## - At a join a street is as high as the road or the street it meets, which the map has, at a place on both.
## The rules about slivers, which are a street that runs beside another for long, junctions close to each other, and
## short ends, are not here: they are judged with all the lines round a street, by `game/test/helpers/street_rules.gd`,
## which the tests run on this same layer.
## Keys: a street's id and the rule, as "<id> steep"; for a join, the ids of both and the metres along the first.
static func side_streets(found: MapFindings) -> void:
	var built := found.built
	if built.streets == null:
		found.could_not_check("side streets", no_streets(built))
		return
	var streets := built.streets.streets
	found.looked_at = "%s and %s" % [MapFindings.count(streets.size(), "street"), MapFindings.count(built.streets.joins.size(), "join")]
	var seen := {}
	var is_sound := PackedByteArray()
	var river := MapRiverside.of(built)
	var bars := Bars.new(built)
	var water := water_of(built)
	var standing := Standing.new(built)
	var rings: Array[Array] = []    # the grounds that a street of an area keeps out of, and those that one of a park does
	var boxes: Array[Array] = []
	for in_a_park: bool in [false, true]:
		var kept: Array[Dictionary] = grounds_kept_out_of(built, in_a_park)
		var its_boxes: Array[Rect2] = []
		for bar in kept:
			its_boxes.append(box_of(bar["ring"]))
		rings.append(kept)
		boxes.append(its_boxes)
	for street in streets:
		var id := String(street.id)
		var named := _named(street)
		is_sound.append(int(street.line.size() >= 2 and street.heights.size() == street.line.size()))
		if id == "" or seen.has(id):
			found.add("%s id" % id, "%s is the id of more than one street" % id if id != "" else "a street has no id")
		seen[id] = true
		if is_sound[is_sound.size() - 1] == 0:
			found.add("%s line" % id, "%s has no line, or not one height for each point of it" % id)
			continue
		if not MapStreets.WIDTH_M.has(street.kind) or (street.area == &"") == (street.ground == &""):
			found.add("%s kind" % id, "%s is no street, path or flight of steps, or is not of one area or one ground" % id)
			continue
		var steep := steepest(street)
		if steep["pct"] > slope_limit(street) + PCT_SLACK:
			found.add_measured("%s steep" % id, "%s rises %.1f in a hundred from %.0f m along it, and may rise %.0f" % [
				named, steep["pct"], steep["at_m"], slope_limit(street)], steep["pct"], "in a hundred")
		var off := off_the_ground(built, street) if built.heights != null else {"m": 0.0}
		if off["m"] > MapStreets.CUT_M:
			found.add_measured("%s ground" % id, "%s is %.1f m above or below the ground %s, and may be %.0f m" % [
				named, off["m"], found.where(off["at"]), MapStreets.CUT_M], off["m"], "m")
		var near := by_a_parkway(street, bars)
		if not near.is_empty():
			found.add_measured("%s parkway" % id, "%s is %.1f m from the middle of %s %s, and keeps %.0f m from it" % [
				named, near["m"], found.road_name(StringName(near["name"])), found.where(near["at"]), near["clear"]], near["m"], "m", MapFindings.Worse.LOWER)
		var wet := in_the_water(built, street, water)
		if not wet.is_empty():
			found.add_measured("%s water" % id, "%s is in the water %s, %.1f m from the shore" % [named, found.where(wet["at"]), wet["m"]], wet["m"], "m")
		var of_a_park := int(street.ground != &"")
		var within := inside(street, rings[of_a_park], boxes[of_a_park])
		if not within.is_empty():
			found.add_measured("%s in" % id, "%s is inside %s %s, %.1f m from its edge" % [named, within["name"], found.where(within["at"]), within["m"]],
				within["m"], "m")
		var by := by_a_landmark(street, standing)
		if not by.is_empty():
			found.add_measured("%s landmark" % id, "%s is %.1f m from %s %s, and keeps %s" % [named, by["m"], by["name"], found.where(by["at"]),
				"%.0f m from it" % MapStreets.LANDMARK_CLEAR_M if by["clear"] else "out of it"], by["m"], "m", MapFindings.Worse.LOWER)
		var under := river.below(street.line, street.heights)
		if under["m"] > MapRiverside.SPARE_M:
			found.add_measured("%s low" % id, "%s lies %.2f m lower than the lowest road by the water there, which is at %.2f m, %s" % [
				named, under["m"], under["road_m"], found.where(under["at"])], under["m"], "m")
	for i in cut_off(built.streets):
		if is_sound[i] == 1:
			found.add("%s reach" % streets[i].id, "%s cannot be reached from a road by way of the joins" % _named(streets[i]))
	var road_length := {}    # the id of each road of the map -> its length
	for road in built.roads.roads:
		road_length[road.id] = road.length()
	for join in built.streets.joins:
		var of_road := join.with_road != &""
		var with_id := String(join.with_road if of_road else streets[join.with_street].id if join.with_street >= 0 and join.with_street < streets.size() else &"")
		var key := "%s + %s at %.0f m" % [streets[join.street].id if join.street >= 0 and join.street < streets.size() else &"", with_id, join.street_m]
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

## The grounds among what MapStreets.kept_out_of() gives, which has the water before them and the landmarks after.
static func grounds_kept_out_of(built: BuiltMap, in_a_park: bool) -> Array[Dictionary]:
	var all := MapStreets.kept_out_of(built, in_a_park)
	return all.slice(built.banks_game.size(), all.size() - built.data.landmarks.size())

## Why a map has no side streets: what is wrong with their file, or that they were not asked for.
static func no_streets(built: BuiltMap) -> String:
	return built.streets_fault if built.streets_fault != "" else "the map was built without its side streets, so there is nothing to look at"

## A street by its name and its id, or by its id alone.
static func _named(street: MapStreets.Street) -> String:
	return "%s (%s)" % [street.name, street.id] if street.name != "" else String(street.id)

## Keys: an area's id.
static func local_streets(found: MapFindings) -> void:
	var built := found.built
	if built.streets == null:
		found.could_not_check("side streets", no_streets(built))
		return
	found.looked_at = MapFindings.count(built.data.areas.size(), "area")
	var filling := MapStreets.Filling.new(built)
	for area in built.data.areas:
		var share: float = filling.fill_of(area)["share"]
		if share < least_of(area):
			found.add_measured(area["id"], "%s has %.2f %s within %.0f m of a road or a side street, and must have %.2f" % [area["name"],
				MapFindings.rounded(share, MapFindings.GROUND, MapFindings.Worse.LOWER), MapFindings.GROUND, MapStreets.FILL_NEAR_M, least_of(area)],
				share, MapFindings.GROUND, MapFindings.Worse.LOWER)
