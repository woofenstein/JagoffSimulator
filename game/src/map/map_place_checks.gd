class_name MapPlaceChecks
extends RefCounted
## The checks of where things are: areas, anchors, rivers and the ground itself. MapChecks runs them. Each
## puts what it finds into the MapFindings it is given.

const FARTHEST_M := 7000.0
## The least width of a river. A width measured from bank to bank may come out LEAST_WIDTH_M: the warp keeps
## the floor where it samples the shore, and to within 2 m between those places.
const RIVER_FLOOR_M := MapWarp.RIVER_FLOOR_M
const LEAST_WIDTH_M := 148.0
## The Point may be this far from the origin.
const POINT_SLACK_M := 0.5
## Nearer the Point than this, in reality, a few metres swing the direction by a lot.
const BEARING_FROM_M := 1500.0
const BEARING_LIMIT_DEG := 15.0
## Outlines this near each other touch.
const TOUCH_M := 5.0
## The table lists what touches within the city and within the suburbs, and not from one to the other. The two
## come from two sources, which draw the border they share up to 26 m apart in reality; the next nearest pair is
## 88 m apart, across a river. So those within TOUCH_REAL_M touch. That gap is up to 9.8 m in the game at the
## settings the map may use (McKees Rocks and Chartiers City, centre 0.6, city 0.28).
const TOUCH_REAL_M := 30.0
const TOUCH_ACROSS_M := 12.0
const FOLD_STEP_REAL_M := 100.0
const DOWNTOWN: StringName = &"downtown"
const MAIN_STREET_M := 400.0
## City neighborhoods meet along the middle of their main streets. So a street also counts where it runs along
## the area's edge: this near it, on either side, for a block or more without a break.
const EDGE_M := 20.0
const ALONG_EDGE_M := 100.0
const DOWNTOWN_DEPTH_M := 500.0

## Keys: a required place's name; the reference id of a neighborhood.
static func places_present(found: MapFindings) -> void:
	var data := found.built.data
	var neighborhoods := found.built.ref.ids("nb:")
	found.looked_at = "%s, %s" % [MapFindings.count(data.required_places.size(), "place"), MapFindings.count(neighborhoods.size(), "neighborhood")]
	for place in data.required_places:
		var levels := PackedStringArray()
		for area in data.areas:
			if area["name"] == place["name"]:
				levels.append(area["level"])
		if levels.is_empty():
			found.add(place["name"], "there is no area of that name, and there must be one marked %s" % place["level"])
		elif not levels.has(place["level"]):
			found.add(place["name"], "it is marked %s, and must be %s" % [", ".join(levels), place["level"]])
	var areas_of := {}    # reference id -> the names of the areas it is in
	for area in data.areas:
		for member: StringName in area["members"]:
			areas_of.get_or_add(member, PackedStringArray()).append(area["name"])
	for id in neighborhoods:
		var names: PackedStringArray = areas_of.get(id, PackedStringArray())
		if names.is_empty():
			found.add(id, "this city neighborhood is in no area, and must be in one")
		elif names.size() > 1:
			found.add(id, "this city neighborhood is listed %d times, in %s, and must be in one area only" % [names.size(), " and ".join(names)])

## How far each thing on the map goes from the origin: {key, name, far_m, at, past, of}, where `past` of its `of`
## points are farther than FARTHEST_M. Keys: "anchor <id>", "area <id>", "road <id>",
## "ground <id>", "landmark <id>".
static func farthest(built: BuiltMap) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for id: StringName in built.anchors_game:
		out.append(_farthest_of("anchor %s" % id, built.data.anchors[id]["name"], PackedVector2Array([built.anchors_game[id]])))
	for area in built.data.areas:
		var points := PackedVector2Array()
		for ring: PackedVector2Array in built.areas_game[area["id"]]:
			points.append_array(ring)
		out.append(_farthest_of("area %s" % area["id"], "the outline of %s" % area["name"], points))
	for road in built.data.roads:
		out.append(_farthest_of("road %s" % road["id"], road["name"], built.roads.line(road["id"])))
	for ground in built.data.grounds:
		out.append(_farthest_of("ground %s" % ground["id"], "the outline of %s" % ground["name"], built.grounds_game[ground["id"]]))
	for landmark in built.data.landmarks:
		out.append(_farthest_of("landmark %s" % landmark["id"], landmark["name"], PackedVector2Array([built.landmarks_game[landmark["id"]]])))
	return out

static func _farthest_of(key: String, name: String, points: PackedVector2Array) -> Dictionary:
	var far := points[0]
	var past := 0
	for p in points:
		if p.length() > far.length():
			far = p
		if p.length() > FARTHEST_M:
			past += 1
	return {"key": key, "name": name, "far_m": far.length(), "at": far, "past": past, "of": points.size()}

## Keys: those of farthest().
static func reach(found: MapFindings) -> void:
	for thing in farthest(found.built):
		if thing["past"] > 0:
			found.add_measured(thing["key"], "%s is %.0f m from the Point %s, and may be %.0f m%s" % [thing["name"], thing["far_m"],
				MapFindings.spot(thing["at"]), FARTHEST_M,
				"" if thing["of"] == 1 else " (%d of its %d points are past that)" % [thing["past"], thing["of"]]], thing["far_m"], "m")

## Keys: the id of the anchor nearest the narrow place; "the Point".
static func river_floor(found: MapFindings) -> void:
	var warp := found.built.warp
	var off := warp.to_game(Vector2.ZERO).length()
	if off > POINT_SLACK_M:
		found.add_measured("the Point", "a hand move has carried the Point %.1f m from where the map starts, and it may shift %.1f m: put an anchor without a move there" % [
			off, POINT_SLACK_M], off, "m")
	var narrow := {}
	for width in warp.channel_widths():
		var real: Vector2 = width["at_real"]
		if width["width_game"] >= LEAST_WIDTH_M or real.length() > warp.city_radius(MapGeo.bearing_deg(real)):
			continue
		narrow.get_or_add(found.key_at(width["at_game"]), []).append({"figure": width["width_game"],
			"text": "the river is %.1f m wide %s, and must be %.0f m" % [width["width_game"], found.where(width["at_game"]), RIVER_FLOOR_M]})
	found.add_worst(narrow, "m", MapFindings.Worse.LOWER)

## Keys: an anchor's id.
static func bearings(found: MapFindings) -> void:
	var data := found.built.data
	for id: StringName in data.anchors:
		var real := data.real_of(id)
		if real.length() <= BEARING_FROM_M:
			continue
		var was := MapGeo.bearing_deg(real)
		var now := MapGeo.bearing_deg(found.built.anchors_game[id])
		var off := absf(wrapf(now - was, -180.0, 180.0))
		if off > BEARING_LIMIT_DEG:
			found.add_measured(id, "%s lies %.0f degrees round from north, seen from the Point, and is really at %.0f degrees: %.1f degrees off, where %.0f is the limit" % [
				found.anchor_name(id), now, was, off, BEARING_LIMIT_DEG], off, "degrees")

## Keys: "<area> x <area>", in the order of the map file.
static func touching(found: MapFindings) -> void:
	var data := found.built.data
	var ref := found.built.ref
	var area_of := {}    # reference id -> the index of its area
	for i in data.areas.size():
		for member: StringName in data.areas[i]["members"]:
			area_of[member] = i
	var allowed := {}    # Vector2i, the indices of two areas that touch, the lower first -> how far apart they may be
	for id: StringName in area_of:
		for other in ref.touches(id):
			_must_touch(allowed, area_of[id], area_of.get(other, -1), TOUCH_M)
	for city in ref.ids("nb:"):
		for suburb in ref.ids("mu:"):
			if area_of.has(city) and area_of.has(suburb) \
					and MapOutlines.is_within(ref.line_real(city), ref.line_real(suburb), TOUCH_REAL_M):
				_must_touch(allowed, area_of[city], area_of[suburb], TOUCH_ACROSS_M)
	for pair: Vector2i in allowed:
		var a := data.areas[pair.x]
		var b := data.areas[pair.y]
		var rings_a := found.built.main_rings(a)    # as the table tells what touches by these alone
		var rings_b := found.built.main_rings(b)
		if not MapOutlines.any_within(rings_a, rings_b, allowed[pair]):
			var gap := MapOutlines.gap(rings_a, rings_b)
			found.add_measured("%s x %s" % [a["id"], b["id"]], "%s and %s touch in reality, and are %.0f m apart on the map, where %.0f m is the limit" % [
				a["name"], b["name"], gap, allowed[pair]], gap, "m")

## Where two areas touch in both ways, the stricter figure holds.
static func _must_touch(allowed: Dictionary, a: int, b: int, within: float) -> void:
	if b >= 0 and a != b:
		var pair := Vector2i(mini(a, b), maxi(a, b))
		allowed[pair] = minf(allowed.get(pair, INF), within)

## Keys: the id of the anchor nearest the fold. The figure is the number of folds there.
static func no_folds(found: MapFindings) -> void:
	var folds := {}
	for real in found.built.warp.folds(FOLD_STEP_REAL_M):
		var at := found.built.warp.to_game(real)
		folds.get_or_add(found.key_at(at), []).append("the ground is folded over %s, so places there would swap sides" % found.where(at))
	for key: String in folds:
		var number: int = folds[key].size()
		found.add_measured(key, folds[key][0] + MapFindings.of_several("one", number), number, "places")

## Keys: an area's id, for its main street; "downtown depth".
static func room(found: MapFindings) -> void:
	var has_downtown := false
	for area in found.built.data.areas:
		var rings: Array[PackedVector2Array] = found.built.areas_game[area["id"]]
		var street: StringName = area["main_street"]
		var index := found.built.data.roads.find_custom(func(road: Dictionary) -> bool: return road["id"] == street)
		if index < 0:
			found.add(area["id"], "the main street of %s is given as %s, and there is no such road" % [area["name"], street])
		elif not MapRoads.CAR_KINDS.has(found.built.data.roads[index]["kind"]):
			found.add(area["id"], "the main street of %s is given as %s, and that is a trail" % [area["name"], found.road_name(street)])
		elif area["level"] == &"full":
			var served := MapOutlines.length_served(found.built.roads.line(street), rings, EDGE_M, ALONG_EDGE_M)
			if served < MAIN_STREET_M:
				found.add_measured(area["id"], "%s runs %.0f m inside %s or along its edge, and must run %.0f m" % [
					found.road_name(street), served, area["name"], MAIN_STREET_M], served, "m", MapFindings.Worse.LOWER)
		if area["id"] == DOWNTOWN:
			has_downtown = true
			var depth := 0.0
			for ring in rings:
				for p in ring:
					depth = maxf(depth, p.length())
			if depth < DOWNTOWN_DEPTH_M:
				found.add_measured("downtown depth", "%s goes %.0f m inland from the Point, and must go %.0f m" % [
					area["name"], depth, DOWNTOWN_DEPTH_M], depth, "m", MapFindings.Worse.LOWER)
	if not has_downtown:
		found.add("downtown depth", "there is no area with the id %s to measure, and it must go %.0f m inland from the Point" % [DOWNTOWN, DOWNTOWN_DEPTH_M])
