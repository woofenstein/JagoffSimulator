class_name MapRoadChecks
extends RefCounted
## The checks of the roads: slopes, junctions, crossings of the rivers, and drives. MapChecks runs them. Each
## puts what it finds into the MapFindings it is given.

const FROM: StringName = &"downtown_centre"
## A drive given as "about" may take this share more or less.
const ABOUT_SHARE := 0.2
## A graded road sits right at its limits, so it is over one only by more than rounding.
const SLACK := 0.01
## Places along a road are looked at no farther apart than this.
const DRY_STEP_M := 10.0
## No road along a shore strays over it: at six settings of the warp none of the 32 real roads was in the water
## but where it crosses it. This is for the ends of bridges, which stand on the shore itself and come out some
## centimetres to either side of it.
const DRY_SLACK_M := 1.0
const KIND_NAMES: Dictionary = {&"parkway": "parkways", &"ramp": "ramps", &"boulevard": "boulevards", &"main": "main streets",
	&"local": "local streets", &"steep": "steep streets"}

## Keys: a link's id.
static func links_present(found: MapFindings) -> void:
	found.looked_at = "%d on the list" % found.built.data.links.size()
	for link in found.built.data.links:
		var fault := "" if link["road"] == &"" else _fault_of_crossing(found, link)
		if fault == "" and link["road"] == &"" and link["anchors"].size() < 2:
			fault = "it names %d of its two ends" % link["anchors"].size()
		if fault != "":
			found.add(link["id"], "%s: %s" % [link["name"], fault])

## What is wrong with a link that a road carries, or "". With several spans on the road, one that is right will do.
static func _fault_of_crossing(found: MapFindings, link: Dictionary) -> String:
	var index := found.built.data.roads.find_custom(func(entry: Dictionary) -> bool: return entry["id"] == link["road"])
	if index < 0:
		return "there is no road %s to carry it" % link["road"]
	var road := found.built.roads.roads[index]
	var name: String = found.built.data.roads[index]["name"]
	var spans: Array = found.built.data.roads[index]["spans"]
	var fault := "no bridge or tunnel on %s is marked as this one" % name
	for i in spans.size():
		if spans[i]["link"] != link["id"]:
			continue
		if spans[i]["kind"] != link["kind"]:
			fault = "it is a %s, and is marked on %s as a %s" % [link["kind"], name, spans[i]["kind"]]
			continue
		var ends := PackedVector2Array()    # those that lead nowhere
		for end in 2:
			if not _leads_on(found.built.roads, road, i, end):
				ends.append(road.at(road.spans[i][end]))
		if ends.is_empty():
			return ""
		fault = "it leads nowhere at its end %s: %s stops there and joins nothing" % [found.where(ends[0]), name] if ends.size() == 1 \
			else "it leads nowhere at either end: %s is no longer than it, and joins nothing there" % name
	return fault

## Whether there is more of the road, or a junction, past one end of its span: 0 for the first end, 1 for the last.
## A junction with a trail leads nowhere for a car.
static func _leads_on(roads: MapRoads, road: MapRoads.Road, span: int, end: int) -> bool:
	var metres := road.spans[span][end]
	if metres > MapRoads.TOUCH_M if end == 0 else metres < road.length() - MapRoads.TOUCH_M:
		return true
	for junction in roads.junctions:
		var other := junction.b if junction.a == road else junction.a
		if MapRoads.CAR_KINDS.has(road.kind) and not MapRoads.CAR_KINDS.has(other.kind):
			continue
		if junction.a == road and absf(junction.a_m - metres) <= MapRoads.TOUCH_M \
				or junction.b == road and absf(junction.b_m - metres) <= MapRoads.TOUCH_M:
			return true
	return false

## Keys: an area's id; "downtown_centre" when no drive can start.
static func reachable(found: MapFindings) -> void:
	found.looked_at = MapFindings.count(found.built.data.areas.size(), "area")
	var why := _why_off_roads(found, FROM, [])
	if why != "":
		found.add(FROM, "no drive can start Downtown: " + why)
		return
	for area in found.built.data.areas:
		if not is_finite(found.built.roads.drive_time(FROM, area["centre"])):
			found.add(area["id"], "%s cannot be reached by road from Downtown: %s" % [area["name"], _why_no_route(found, FROM, area["centre"], [])])

static func _why_no_route(found: MapFindings, from: StringName, to: StringName, kinds: Array[StringName]) -> String:
	for id: StringName in [from, to]:
		var why := _why_off_roads(found, id, kinds)
		if why != "":
			return why
	return "the roads by the two places are not joined to each other"

## Why a drive can neither start nor end at an anchor, or "" when it can.
static func _why_off_roads(found: MapFindings, id: StringName, kinds: Array[StringName]) -> String:
	if not found.built.data.anchors.has(id):
		return "there is no anchor %s" % id
	if not found.built.data.anchors[id]["routable"]:
		return "the anchor %s (%s) is not marked routable" % [id, found.anchor_name(id)]
	if is_finite(found.built.roads.drive_time(id, id, kinds)):
		return ""
	return "%s is within %.0f m of the anchor %s (%s); bridges and tunnels do not count" % [
		"no road" if kinds.is_empty() else "no such road", MapRoads.ANCHOR_REACH_M, id, found.anchor_name(id)]

## How a drive goes, to follow the names of its two ends.
static func by_kinds(kinds: Array[StringName]) -> String:
	return "" if kinds.is_empty() else " by %s only" % " and ".join(kinds.map(func(kind: StringName) -> String: return KIND_NAMES[kind]))

## Keys: a road's id, for its slope; "<road> cut", for how deep it is cut or filled; "<road> x <road>", for a
## junction that is not level.
static func slopes(found: MapFindings) -> void:
	var roads := found.built.roads
	if found.built.heights == null:
		found.could_not_check("heights", "the map was built without heights, and slopes cannot be checked without them")
		return
	for road in roads.roads:
		var name := found.road_name(road.id)
		var steepest := roads.steepest(road.id)
		var cap: float = MapRoads.CAP_PCT[road.kind]
		if steepest["pct"] > cap + SLACK:
			found.add_measured(road.id, "%s climbs at %.1f %% %s%s, and may climb at %.0f %%" % [name, steepest["pct"], found.where(steepest["at"]),
				", between two heights given too near each other" if steepest["is_short"] else "", cap], steepest["pct"], "%")
		var limit: float = MapRoads.CUT_LIMIT_M[road.kind]
		var cut := roads.deepest_cut(road.id)
		if cut["depth_m"] > limit + SLACK:
			found.add_measured("%s cut" % road.id, "%s is %.1f m %s the ground %s, and may be %.0f m" % [
				name, cut["depth_m"], "above" if cut["is_fill"] else "below", found.where(cut["at"]), limit], cut["depth_m"], "m")
		var bank := roads.deepest_by_water(road.id)
		if bank["depth_m"] > limit + SLACK:
			found.notes.append("%s: %s %s a bank by the river, %.1f m %s the ground %s. The ground there is shaped in the next stage" % [
				road.id, name, "stands on" if bank["is_fill"] else "is cut into", bank["depth_m"], "above" if bank["is_fill"] else "below", found.where(bank["at"])])
	var steps := {}
	for uneven in roads.uneven_junctions():
		steps.get_or_add("%s x %s" % [uneven["a"], uneven["b"]], []).append({"figure": uneven["step_m"],
			"text": "%s and %s join %s and one is %.1f m higher there, where they must be level" % [
				found.road_name(uneven["a"]), found.road_name(uneven["b"]), found.where(uneven["at"]), uneven["step_m"]]})
	found.add_worst(steps, "m")

## Keys: "<from> > <to>". Where two targets have the same ends, the kinds of road follow: "<from> > <to> by main".
static func targets(found: MapFindings) -> void:
	var data := found.built.data
	found.looked_at = MapFindings.count(data.targets.size(), "drive")
	for target in data.targets:
		var same := data.targets.filter(func(other: Dictionary) -> bool: return other["from"] == target["from"] and other["to"] == target["to"])
		var key := "%s > %s" % [target["from"], target["to"]]
		if same.size() > 1:
			key += " by %s" % ("any" if target["kinds"].is_empty() else ", ".join(target["kinds"]))
		var seconds := found.built.roads.drive_time(target["from"], target["to"], target["kinds"])
		var verdict := judge_time(seconds, target)
		if verdict.is_empty():
			continue
		var drive := "%s to %s%s" % [found.anchor_name(target["from"]), found.anchor_name(target["to"]), by_kinds(target["kinds"])]
		if is_finite(seconds):
			var is_quick := seconds < maxf(target.get("min_s", 0.0), target.get("about_s", 0.0))
			found.add_measured(key, "%s takes %.1f s, and %s" % [drive, seconds, verdict["text"]], seconds, "s",
				MapFindings.Worse.LOWER if is_quick else MapFindings.Worse.HIGHER, verdict["takes"])
		else:
			found.add(key, "%s has no way by road: %s" % [drive, _why_no_route(found, target["from"], target["to"], target["kinds"])], verdict["takes"])

## What is wrong with a drive that takes this long, as {text: String, takes: MapFindings.Takes}, or {} when
## nothing is. One with an `about_s` may take longer than about that where a place needs the room, up to its
## `max_s`; past that no reason will do. Nor will any for INF, a drive that has no way at all.
static func judge_time(seconds: float, target: Dictionary) -> Dictionary:
	var least: float = target.get("min_s", 0.0)
	var most: float = target.get("max_s", INF)
	if not is_finite(seconds):
		return {"text": "must have a way by road", "takes": MapFindings.Takes.NONE}
	if not target.has("about_s"):
		return {} if seconds >= least and seconds <= most else {"text": "must take " + time_asked(target), "takes": MapFindings.Takes.ANY}
	var about: float = target["about_s"]
	if seconds > most:
		return {"text": "must never take more than %.0f s" % most, "takes": MapFindings.Takes.NONE}
	if seconds >= least and absf(seconds - about) <= about * ABOUT_SHARE:
		return {}
	if seconds > about and is_finite(most):
		return {"text": "must take %s. It may take up to %.0f s where a place needs the room, listed as an exception with the word room in its reason" % [time_asked(target), most],
			"takes": MapFindings.Takes.ROOM}
	return {"text": "must take " + time_asked(target), "takes": MapFindings.Takes.ANY}

## The time a target asks for, in words.
static func time_asked(target: Dictionary) -> String:
	if target.has("about_s"):
		var about: float = target["about_s"]
		return "about %.0f s (%.0f to %.0f s)" % [about, about * (1.0 - ABOUT_SHARE), about * (1.0 + ABOUT_SHARE)]
	if target.has("min_s") and target.has("max_s"):
		return "%.0f to %.0f s" % [target["min_s"], target["max_s"]]
	return "%.0f s or more" % target["min_s"] if target.has("min_s") else "%.0f s or less" % target["max_s"]

## Keys: "<road> x <road>", in the order of the map file; the same road twice for one that meets itself. A pass that
## is declared where the two roads never come near each other names the wrong road, or one that has moved.
static func crossings(found: MapFindings) -> void:
	var open := {}
	for crossing in found.built.roads.unjoined_crossings():
		var a := found.road_name(crossing["a"])
		var b := found.road_name(crossing["b"])
		var text: String
		if crossing["at"] == null:
			text = "%s and %s are declared joined, and never meet off a bridge or tunnel, so there is no way from one to the other" % [a, b]
		elif crossing["a"] == crossing["b"]:
			text = "%s meets itself %s: split it in two there, and join the two" % [a, found.where(crossing["at"])]
		else:
			text = "%s and %s meet %s, and the file does not say how: declare a join or a pass" % [a, b, found.where(crossing["at"])]
		open.get_or_add("%s x %s" % [crossing["a"], crossing["b"]], []).append(text)
	var ids := found.built.roads.roads.map(func(road: MapRoads.Road) -> StringName: return road.id)
	for declared in found.built.roads.passes():
		if declared["at"] == null:
			var pair := [declared["over"], declared["under"]]
			pair.sort_custom(func(a: StringName, b: StringName) -> bool: return ids.find(a) < ids.find(b))
			open.get_or_add("%s x %s" % pair, []).append("%s and %s are declared to pass, one over the other, and never come within %.0f m of each other" % [
				found.road_name(pair[0]), found.road_name(pair[1]), MapRoads.JOIN_REACH_M])
	for key: String in open:
		found.add(key, open[key][0] + MapFindings.of_several("one", open[key].size()))

## Keys: a road's id.
static func dry(found: MapFindings) -> void:
	for road in found.built.roads.roads:
		var stretches := 0
		var deepest := 0.0
		var deepest_at := Vector2.ZERO
		var was_wet := false
		for metres in _places_along(road):
			var at := road.at(metres)
			var depth := 0.0 if road.in_span(metres, -MapRoads.TOUCH_M) else out_from_shore(found.built, at)
			var is_wet := depth > DRY_SLACK_M
			if is_wet and not was_wet:
				stretches += 1
			was_wet = is_wet
			if is_wet and depth > deepest:
				deepest = depth
				deepest_at = at
		if stretches > 0:
			found.add_measured(road.id, "%s is in the river %s, %.0f m from the shore, with no bridge or tunnel marked there%s" % [
				found.road_name(road.id), found.where(deepest_at), deepest, MapFindings.of_several("the worst", stretches)], deepest, "m")

## Metres to every point of the road's line, and to places between them no more than DRY_STEP_M apart.
static func _places_along(road: MapRoads.Road) -> PackedFloat64Array:
	var out := PackedFloat64Array([0.0])
	for i in range(1, road.along.size()):
		var from := road.along[i - 1]
		var steps := ceili((road.along[i] - from) / DRY_STEP_M)
		for step in steps:
			out.append(lerpf(from, road.along[i], (step + 1.0) / steps))
	return out

## How far a place in a river is from the nearest shore, and 0 on land. A basin is no river: it is land here.
static func out_from_shore(built: BuiltMap, at: Vector2) -> float:
	if not _is_wet(built, at):
		return 0.0
	var least := INF
	for shore in built.banks_game + built.islands_game:
		least = minf(least, MapGeo.distance_to_polyline(at, shore))
	return least

static func _is_wet(built: BuiltMap, at: Vector2) -> bool:
	return built.banks_game.any(func(loop: PackedVector2Array) -> bool: return MapGeo.point_in_polygon(at, loop)) \
		and not built.islands_game.any(func(loop: PackedVector2Array) -> bool: return MapGeo.point_in_polygon(at, loop))
