class_name MapPageData
extends RefCounted
## What the drawing's page holds, as one Dictionary to be written as JSON. Every name in it comes from the map
## file. Lines are packed: the first point, then the step from each point to the next, as x, y, x, y ... in
## units of UNIT_M. Other figures are metres and seconds.

const UNIT_M := 0.1
## The lines of the page are no farther than this from the map's own, so that with rounding it is under 1 m.
const LINE_SLACK_M := 0.9
const CONTOUR_STEP_M := 10.0
const CONTOUR_SLACK_M := 1.5
## Rings shorter than this are bumps of a few steps across, and only clutter the drawing.
const LEAST_RING_M := 150.0
## The grid starts where no map can reach past, so that a square keeps its name from round to round.
const GRID_FROM_M := -MapBuild.REACH_M
const GRID_STEP_M := 500.0
const GRID_COUNT := int(2.0 * MapBuild.REACH_M / GRID_STEP_M)

## An edge of an outline is inside its area when there is area this far off on both sides. More than the gap
## there may be between the outlines of two members.
const INNER_M := 15.0

## The place for a ground's name is looked for on a net of this many steps along its longer side.
const NAME_NET_STEPS := 32

## Near the Point the table's shapes of the three rivers run on beside each other, so none is named there.
const RIVER_NAME_FROM_M := 1000.0
const RIVER_NAME_EVERY_M := 2200.0
const RIVER_ROW_M := 40.0
## A river's direction at a place is that of its water within this.
const RIVER_NEAR_M := 250.0

static func make(built: BuiltMap, checks: Array[Dictionary], round_number: int) -> Dictionary:
	var stops: Array[StringName] = []
	for id: StringName in built.data.anchors:
		if built.data.anchors[id]["routable"]:
			stops.append(id)
	var pieces := {}
	var drives := _drives(built.roads, stops, pieces)
	var targets := _targets(built, pieces)
	return {
		"round": round_number,
		"unit": UNIT_M,
		"box": [roundi(built.extent.position.x), roundi(built.extent.position.y), roundi(built.extent.end.x), roundi(built.extent.end.y)],
		"grid": {"from": int(GRID_FROM_M), "step": int(GRID_STEP_M), "count": GRID_COUNT},
		"shade": _shade(built),
		"contours": _contours(built),
		"banks": built.banks_game.map(_drawn),
		"islands": built.islands_game.map(_drawn),
		"rivers": built.data.rivers.map(func(river: Dictionary) -> Dictionary:
			return {"name": river["name"], "labels": _river_labels(built, river["ref"])}),
		"areas": built.data.areas.map(func(area: Dictionary) -> Dictionary: return _area(built, area)),
		"grounds": _grounds(built),
		"landmarks": _landmarks(built),
		"roads": built.roads.roads.map(func(road: MapRoads.Road) -> Dictionary: return _road(built, road)),
		"streets": _streets(built),
		"links": _links(built),
		"places": _places(built),
		"pieces": pieces.keys().map(func(piece: Vector3i) -> Array[int]: return [piece.x, piece.y, piece.z]),
		"drives": drives,
		"targets": targets,
		"checks": MapPageChecks.in_words(checks, built.data),
	}

## The grid square of a place, "C4", or "" past the edge of the grid.
static func square(at: Vector2) -> String:
	var col := floori((at.x - GRID_FROM_M) / GRID_STEP_M)
	var row := floori((at.y - GRID_FROM_M) / GRID_STEP_M)
	if col < 0 or row < 0 or col >= GRID_COUNT or row >= GRID_COUNT:
		return ""
	return ("" if col < 26 else String.chr(64 + col / 26)) + String.chr(65 + col % 26) + str(row + 1)

# --- Lines ---

static func _packed(line: PackedVector2Array) -> Array[int]:
	var out: Array[int] = []
	var last := Vector2i.ZERO
	for p in line:
		var at := Vector2i((p / UNIT_M).round())
		out.append(at.x - last.x)
		out.append(at.y - last.y)
		last = at
	return out

static func _picked(line: PackedVector2Array, keep: PackedInt32Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in keep:
		out.append(line[i])
	return out

## A line, packed, with the points left out that make no difference to the eye.
static func _drawn(line: PackedVector2Array, slack: float = LINE_SLACK_M) -> Array[int]:
	return _packed(_picked(line, MapGeo.points_to_keep(line, slack)))

# --- The ground ---

static func _shade(built: BuiltMap) -> Variant:
	if built.heights == null:
		return null
	var field := built.heights
	var ground := MapRelief.ground_to_draw(field.grid(), field.cols, field.rows)
	var png := MapRelief.shade(ground, field.cols, field.rows, field.cell).save_png_to_buffer()
	return {
		"image": "data:image/png;base64," + Marshalls.raw_to_base64(png),
		# A node is the middle of its pixel.
		"x": snappedf(field.corner().x - field.cell / 2.0, 0.1), "y": snappedf(field.corner().y - field.cell / 2.0, 0.1),
		"width": field.cols * field.cell, "height": field.rows * field.cell,
	}

static func _contours(built: BuiltMap) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if built.heights == null:
		return out
	var field := built.heights
	var ground := MapRelief.ground_to_draw(field.grid(), field.cols, field.rows)
	var levels := MapRelief.contours(ground, field.cols, field.rows, CONTOUR_STEP_M, field.corner(), field.cell)
	for height: float in levels:
		var lines: Array = levels[height].filter(func(line: PackedVector2Array) -> bool:
			return line[0] != line[line.size() - 1] or MapGeo.polyline_length(line) >= LEAST_RING_M)
		if not lines.is_empty():
			out.append({"height": int(height), "lines": lines.map(_drawn.bind(CONTOUR_SLACK_M))})
	return out

# --- Rivers ---

## Where to write a river's name, as [x, y, degrees clockwise from level]: along the middle of its water,
## and again every RIVER_NAME_EVERY_M.
static func _river_labels(built: BuiltMap, ref_id: StringName) -> Array[Array]:
	var water := _water_places(built, ref_id)
	water.sort_custom(func(p: Vector2, q: Vector2) -> bool: return p.length() < q.length())
	var spots := PackedVector2Array()
	for p in water:
		if p.length() >= RIVER_NAME_FROM_M and not Array(spots).any(func(spot: Vector2) -> bool: return spot.distance_to(p) < RIVER_NAME_EVERY_M):
			spots.append(p)
	if spots.is_empty() and not water.is_empty():
		spots.append(water[water.size() - 1])
	var out: Array[Array] = []
	for spot in spots:
		var near := water.filter(func(p: Vector2) -> bool: return p.distance_to(spot) <= RIVER_NEAR_M)
		var middle := Vector2.ZERO
		for p: Vector2 in near:
			middle += p / near.size()
		var across := 0.0
		var down := 0.0
		var both := 0.0
		for p: Vector2 in near:
			across += (p.x - middle.x) ** 2
			down += (p.y - middle.y) ** 2
			both += (p.x - middle.x) * (p.y - middle.y)
		# In a bend the middle may be off this river's water. The place it was worked out from is in it.
		var closest := spot
		for p: Vector2 in near:
			if p.distance_to(middle) < closest.distance_to(middle):
				closest = p
		out.append([roundi(closest.x), roundi(closest.y), roundi(rad_to_deg(0.5 * atan2(2.0 * both, across - down)))])
	return out

## Places all over the water filed under one river's name, where it is well inside the map.
static func _water_places(built: BuiltMap, ref_id: StringName) -> Array[Vector2]:
	var box := built.extent.grow(-MapBuild.MARGIN_M)
	var out: Array[Vector2] = []
	for ring in built.ref.water_rings_real(ref_id):
		var line := built.warp.line_to_game(ring)
		var crossings := {}    # row -> where the outline crosses it
		for i in range(1, line.size()):
			var a := line[i - 1]
			var b := line[i]
			for row in range(ceili(minf(a.y, b.y) / RIVER_ROW_M), ceili(maxf(a.y, b.y) / RIVER_ROW_M)):
				crossings.get_or_add(row, []).append(lerpf(a.x, b.x, (row * RIVER_ROW_M - a.y) / (b.y - a.y)))
		for row: int in crossings:
			var xs: Array = crossings[row]
			xs.sort()
			for i in range(1, xs.size(), 2):
				for col in range(ceili(xs[i - 1] / RIVER_ROW_M), ceili(xs[i] / RIVER_ROW_M)):
					var p := Vector2(col, row) * RIVER_ROW_M
					if box.has_point(p):
						out.append(p)
	return out

# --- Areas ---

## The first `mains` of the `rings` are the main outlines, and the room for the name is measured on those. The rest
## are further pieces.
static func _area(built: BuiltMap, area: Dictionary) -> Dictionary:
	var rings: Array[PackedVector2Array] = []
	for ring: PackedVector2Array in built.areas_game[area["id"]]:
		# All the same way round, so that the page can fill them together where they overlap.
		var turned := ring.duplicate()
		if not Geometry2D.is_polygon_clockwise(turned):
			turned.reverse()
		rings.append(turned)
	var borders := _borders(rings)
	var at: Vector2 = built.anchors_game[area["centre"]].round()
	return {"name": area["name"], "level": area["level"], "at": [int(at.x), int(at.y)], "rings": rings.map(_drawn),
		"mains": built.main_rings(area).size(), "outer": borders[0].map(_drawn), "inner": borders[1].map(_drawn)}

## The edges of an area's outlines, joined into lines: [those round the whole area, those between its members].
static func _borders(rings: Array[PackedVector2Array]) -> Array[Array]:
	var out: Array[Array] = [[], []]
	if rings.size() == 1:
		return [rings, []]
	var boxes := rings.map(_box_of)
	var is_area := func(p: Vector2) -> bool:
		return range(rings.size()).any(func(k: int) -> bool: return boxes[k].has_point(p) and MapGeo.point_in_polygon(p, rings[k]))
	for ring in rings:
		var line := PackedVector2Array()
		var was_inner := -1
		for i in range(1, ring.size()):
			var middle := (ring[i - 1] + ring[i]) / 2.0
			var aside := (ring[i] - ring[i - 1]).normalized().orthogonal() * INNER_M
			var is_inner := int(is_area.call(middle + aside) and is_area.call(middle - aside))
			if is_inner != was_inner:
				if was_inner >= 0:
					out[was_inner].append(line)
				line = PackedVector2Array([ring[i - 1]])
				was_inner = is_inner
			line.append(ring[i])
		if was_inner >= 0:
			out[was_inner].append(line)
	return out

# --- Grounds and landmarks ---

## The parks, cemeteries, zoos and basins, the largest first, so that one within another is drawn over it. `at` is
## the place for its name, or null when there is none. A park has its open ground in `open`, as closed rings that may
## be holes in one another, and what that leaves of a park that `has_woods` is woods.
static func _grounds(built: BuiltMap) -> Array[Dictionary]:
	var size_of := func(ground: Dictionary) -> float: return _size_of(built.grounds_game[ground["id"]])
	var order := built.data.grounds.duplicate()
	order.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return size_of.call(a) > size_of.call(b))
	var out: Array[Dictionary] = []
	for ground in order:
		var ring: PackedVector2Array = built.grounds_game[ground["id"]]
		var open: Array[PackedVector2Array] = []
		open.assign(built.open_ground.get(ground["id"], []))
		out.append({"name": ground["name"], "kind": ground["kind"], "named_first": ground["named_first"], "rings": [_drawn(ring)], "at": _well_inside(ring),
			"open": open.map(_drawn), "has_woods": ground["kind"] == &"park" and ground["cover"] != &"open"})
	return out

## The square metres inside a closed outline.
static func _size_of(ring: PackedVector2Array) -> float:
	var twice := 0.0
	for i in range(1, ring.size()):
		twice += ring[i - 1].cross(ring[i])
	return absf(twice) / 2.0

static func _box_of(ring: PackedVector2Array) -> Rect2:
	var box := Rect2(ring[0], Vector2.ZERO)
	for p in ring:
		box = box.expand(p)
	return box

## The place inside an outline that is farthest from its edge, to the metre, as [x, y]. The middle of a bent one
## may lie outside it. Null for one too thin for the net that is laid over it.
static func _well_inside(ring: PackedVector2Array) -> Variant:
	var box := _box_of(ring)
	var step := maxf(box.size.x, box.size.y) / NAME_NET_STEPS
	var best: Variant = null
	var most := 0.0
	for row in floori(box.size.y / step) + 1:
		for col in floori(box.size.x / step) + 1:
			var p := (box.position + Vector2(col, row) * step).round()
			if MapGeo.point_in_polygon(p, ring):
				var gap := MapGeo.distance_to_polyline(p, ring)
				if gap > most:
					most = gap
					best = [int(p.x), int(p.y)]
	return best

## The kind that the page draws a landmark as. A court that says what it is of has a look of its own.
static func landmark_kind(landmark: Dictionary) -> StringName:
	return landmark["kind"] if landmark["surface"] == &"" else StringName("%s_%s" % [landmark["surface"], landmark["kind"]])

## `at` is the middle of the footprint. That is [its length along `bearing`, its width across that] in metres, and
## `bearing` is in degrees clockwise from north, all as the map builds it.
static func _landmarks(built: BuiltMap) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for landmark in built.data.landmarks:
		var at: Vector2 = built.landmarks_game[landmark["id"]]
		var size: Vector2 = landmark["footprint_m"]
		out.append({"name": landmark["name"], "kind": landmark_kind(landmark), "named_first": landmark["named_first"], "at": [snappedf(at.x, UNIT_M), snappedf(at.y, UNIT_M)],
			"footprint": [size.x, size.y], "bearing": landmark["bearing_deg"]})
	return out

# --- Roads and other ways ---

## `steps` holds the metres along the road's own line to each point kept, as the step from the one before,
## since a drive names its pieces by those metres.
static func _road(built: BuiltMap, road: MapRoads.Road) -> Dictionary:
	var entry := built.data.roads[road.index]
	var keep := MapGeo.points_to_keep(road.line, LINE_SLACK_M)
	var steps: Array[int] = []
	var walked := 0
	for i in keep:
		var here := _units(road.along[i])
		steps.append(here - walked)
		walked = here
	var spans: Array[Dictionary] = []
	for i in road.spans.size():
		var span: Dictionary = entry["spans"][i]
		spans.append({"kind": span["kind"], "from": _units(road.spans[i][0]), "to": _units(road.spans[i][1]), "name": _link_name(built, span["link"])})
	return {"name": entry["name"], "kind": road.kind, "line": _packed(_picked(road.line, keep)), "steps": steps, "spans": spans}

static func _units(metres: float) -> int:
	return roundi(metres / UNIT_M)

static func _link_name(built: BuiltMap, id: StringName) -> String:
	for link in built.data.links:
		if link["id"] == id:
			return link["name"]
	return ""

## The side streets, city steps and park paths, with a name where one has it. They are kept apart from the roads, as
## no drive takes them. A map built without them has none.
static func _streets(built: BuiltMap) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if built.streets == null:
		return out
	for street in built.streets.streets:
		var entry := {"kind": street.kind, "line": _drawn(street.line)}
		if street.name != "":
			entry["name"] = street.name
		out.append(entry)
	return out

## The inclines. A link of another kind that no road carries is not drawn, as the page has no mark for it.
static func _links(built: BuiltMap) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for link in built.data.links:
		if link["kind"] == &"incline" and link["road"] == &"" and link["anchors"].size() > 1:
			var line := PackedVector2Array(link["anchors"].map(func(id: StringName) -> Vector2: return built.anchors_game[id]))
			out.append({"name": link["name"], "line": _packed(line)})
	return out

## Every anchor. A drive can start and end at a stop, and a stop is `is_by_road` when a road is near enough.
## A place that a drive of the list runs from or to `ends_drive`: the page names it at every zoom.
static func _places(built: BuiltMap) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var centres := built.data.areas.map(func(area: Dictionary) -> StringName: return area["centre"])
	var ends := {}
	for target in built.data.targets:
		ends[target["from"]] = true
		ends[target["to"]] = true
	for id: StringName in built.data.anchors:
		var anchor: Dictionary = built.data.anchors[id]
		var at: Vector2 = built.anchors_game[id].round()
		out.append({"name": anchor["name"], "at": [int(at.x), int(at.y)], "is_stop": anchor["routable"],
			"is_by_road": is_finite(built.roads.drive_time(id, id)), "is_centre": centres.has(id), "ends_drive": ends.has(id)})
	return out

## The drive between each two stops, once for each pair: 0 with 1, 0 with 2 ... 1 with 2 and so on.
static func _drives(roads: MapRoads, stops: Array[StringName], pieces: Dictionary) -> Array:
	var out := []
	for i in stops.size():
		for j in range(i + 1, stops.size()):
			out.append(_drive(roads, stops[i], stops[j], [], pieces))
	return out

## The quickest drive on roads of these kinds, or of any a car may use when none is given, as [seconds, least
## seconds, piece, piece ...], or null when there is no way. Most drives go over the same pieces of road, so each
## is held once, as a key of `pieces`: the road's place in the list of roads, and units along it, the lower first.
## Its value is its place among them. Piece k driven that way is k, and driven the other way -1 - k.
static func _drive(roads: MapRoads, from: StringName, to: StringName, kinds: Array[StringName], pieces: Dictionary) -> Variant:
	var seconds := roads.drive_time(from, to, kinds)
	if not is_finite(seconds):
		return null
	var drive := [snappedf(seconds, 0.01), snappedf(roads.route_length(from, to, kinds) / MapRoads.TOP_SPEED, 0.01)]
	for leg in roads.legs(from, to, kinds):
		var start := _units(leg.from_m)
		var end := _units(leg.to_m)
		var piece := Vector3i(leg.road.index, mini(start, end), maxi(start, end))
		var place: int = pieces.get_or_add(piece, pieces.size())
		drive.append(place if start <= end else -1 - place)
	return drive

## The drives that the map file has a time for. `from` and `to` are places in the list of places, `by` says which
## roads the drive keeps to, or nothing, and `asked` is the time to hit.
static func _targets(built: BuiltMap, pieces: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var places := built.data.anchors.keys()
	for target in built.data.targets:
		out.append({"from": places.find(target["from"]), "to": places.find(target["to"]),
			"by": MapRoadChecks.by_kinds(target["kinds"]).strip_edges(), "asked": MapPageWords.asked(target),
			"drive": _drive(built.roads, target["from"], target["to"], target["kinds"], pieces)})
	return out
