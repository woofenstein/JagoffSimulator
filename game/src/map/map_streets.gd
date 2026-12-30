class_name MapStreets
extends RefCounted
## The side streets of the map: a layer of its own, which the roads drawn by hand and the drive times know nothing of.
## make() lays it on a built map: first the streets pinned by name, each where the reference table has it, then
## the pattern, area by area, grown from the roads, the pins and the streets laid before. Then it cuts out of them
## what lies nearer a parkway or a ramp than clear_of() allows, finds where they all meet, gives every join a
## height, and leaves out each block that is too steep or too far from the ground, with what that leaves hanging. MapStreetMaking does that work. After them, and without moving any, come the drives of
## a park, the paths of the parks that ask for them, and the city steps: MapFootWays does that.
##
## lay() fills one piece of ground with streets, outward from the roads and streets that are there already, the
## seeds. MapStreetLaying does that work and says how.
##
## What a line of lay() promises, so that its junctions can be found from the lines alone:
##   - a street that ends on a seed or on another street has its last point on that line, to within a centimetre;
##   - where two laid streets cross, both have a point there; where a street crosses a seed, the street has one;
##   - streets meet and cross nowhere else.
## And what keeps slivers out, among the streets and between them and the seeds:
##   - no street runs beside another line, within MapStreetLaying.NEAR_M of it, for more than a few metres. On ground
##     that `slants` the distance is SLANT_BESIDE_M, and beside means the same way to within SLANT_BESIDE_DEG;
##   - junctions on one line are MapStreetLaying.JUNCTION_M apart or more;
##   - an end that meets nothing is MapStreetLaying.FREE_END_M or more from the street's last junction.

## The length and depth of a block for each level of an area.
const BLOCKS: Dictionary = {&"full": Vector2(100.0, 70.0), &"recognizable": Vector2(120.0, 80.0), &"suburb": Vector2(140.0, 100.0)}

## Streets are laid over ground up to this steep, in metres to the hundred. The blocks that then rise more than a
## street may are left out.
const LAID_PCT := 35.0
## The most a street may rise between two joins: one of the pattern, and a pin.
const STREET_PCT := 25.0
const PIN_PCT := 35.0
## Between two joins no street is farther above or below the ground than this.
const CUT_M := 6.0
## It is kept with this much to spare, for the ground between the places where it is measured.
const CUT_SPARE_M := 0.25
## A join of side streets alone is at the ground's height, or up to this far from it where that keeps its blocks
## within their slope and near enough to the ground. Heights are tried this far apart, in this many sweeps at the most.
const SHIFT_M := 3.0
const HEIGHT_STEP_M := 0.5
const HEIGHT_SWEEPS := 6
## A block that breaks its limits at one slope may change slope at places of its own, this far or farther from
## each other and from its joins.
const KNOT_APART_M := 40.0
## A suburb has streets only this near its roads.
const SUBURB_REACH_M := 250.0
## A pin keeps PIN_APART_M from every road and earlier pin that goes its way, to within PIN_BESIDE_DEG, for more
## than PIN_BESIDE_FOR_M. It may be moved sideways to do so, by PIN_MOVE_M at the most, tried PIN_MOVE_STEP_M at a time.
const PIN_APART_M := 40.0
const PIN_BESIDE_FOR_M := 40.0
const PIN_BESIDE_DEG := 45.0
const PIN_MOVE_M := 15.0
const PIN_MOVE_STEP_M := 5.0
## A pin of which less than this can be laid is left out.
const PIN_LEAST_M := 60.0
## Where a pin cannot keep PIN_APART_M, it keeps the distance of every other side street, with its bit to spare,
## from what it runs beside for more than PIN_NEAR_FOR_M: the rule allows 40 m, and this leaves room for measuring.
const PIN_NEAR_M := MapStreetLaying.NEAR_M + MapStreetLaying.SPARE_M
const PIN_NEAR_FOR_M := 35.0
## What of a pin still runs beside another line is cut off, and the longest piece left is laid when it has this.
const PIN_PIECE_M := 100.0
## Pins of one name are one street where their ends meet, overlap or lie this near each other, in real metres.
## A pin starts at the end of a road of its name that is this near it.
const PIN_SAME_M := 60.0
## A pin cut before a place where it cannot go on ends this far short of it, farther than a free end may stop
## short of a line ahead.
const PIN_SHORT_M := 30.0
## A pin is looked at this often along its length.
const PIN_STEP_M := 2.0
## Places where lines meet that are this near each other are one join.
const SAME_JOIN_M := 1.0
## An end this near a line lies on it.
const TOUCH_M := 0.05
## Ground is filled where a road or a street that a car can turn off is this near.
const FILL_NEAR_M := 60.0
## Ground steeper than this, in metres to the hundred, need not be filled. It is measured as the field measures it,
## over 40 m.
const FILL_PCT := 25.0
## The ground is looked at in places this far apart each way. All areas together take 2 seconds; at 10 m it is 8, and
## no area's share moves by more than 0.03.
const FILL_STEP_M := 20.0
## A lane of a road is this wide, and a side street has one each way.
const LANE_M := 3.0
## The shoulder and the barrier of a parkway or a ramp, between its lanes and the edge of a street beside it: as wide
## as a lane. Less, and a street's kerb would be the parkway's; more takes streets from the neighborhoods that lie
## against a parkway, Downtown and the North Shore first.
const VERGE_M := 3.0
## The roads whose centre line a street keeps clear_of() from, where they are on the ground.
const KEPT_CLEAR_OF: Array[StringName] = [&"parkway", &"ramp"]
## A block is measured against the ground this often along its length: every metre, so that it is CUT_M from
## the ground nowhere, and not only at places a few metres apart.
const CUT_STEP_M := 1.0

## One side street of the built map.
class Street:
	## "st:<area>:<n>", "path:<ground>:<n>", "steps:<area>:<n>", or the pin's id
	var id: StringName
	## Who may use it. &"local": cars, bikes and feet, a side street or a drive of a park. &"path": bikes and feet.
	## &"steps": feet alone, and a bike that is carried.
	var kind: StringName
	var name: String            # "" for all but a pin
	var area: StringName        # an area, or a ground for a path or a drive: the two may have the same id
	var line: PackedVector2Array
	var heights: PackedFloat32Array   # one for each point of line

## A place where a street meets a road or another street.
class Join:
	var street: int             # index in streets
	var street_m: float
	var with_road: StringName   # a hand-drawn road, or &""
	var with_street: int        # or -1
	var with_m: float

## What one laying needs to know. All lines are in metres of the game.
class Ground:
	## Closed rings. Streets are laid inside any of them.
	var outlines: Array[PackedVector2Array] = []
	## No street enters a closed ring of these, and none crosses a line of them. A ring is closed when it has more
	## than three points and repeats its first point as its last; anything else is an open line.
	var keep_out: Array[PackedVector2Array] = []
	## The roads and streets that are there already, whole or in part, in the order to grow from them. Streets start
	## on them, end on them and keep their distance from them, also where one lies outside the outlines. Only what
	## lies within MapStreetLaying.KNOWN_M of the outlines is looked at.
	var seeds: Array[PackedVector2Array] = []
	## The length and the depth of a block.
	var block := Vector2(100.0, 70.0)
	var field: MapStreetField
	## No street is laid where the ground rises more steeply than this along it, in metres to the hundred, as the
	## field measures the rise, over 40 m.
	var most_pct: float = 25.0
	## For paths. Where the ground is steeper than `most_pct`, they do not stop: they climb it slantwise. On all of the
	## ground, level or steep, the limits named SLANT_ in MapStreetLaying then stand in for those of streets. A path
	## keeps 15 m from a line that goes its way to within 15 degrees, and 20 m from another part of itself; it may leave
	## a line at 15 degrees to it, is bent to a junction by up to 60, and goes up to 40 m beyond the outlines. And where
	## it can go no farther it is bent to a line no farther off than a block is deep, and ends free only when none will do.
	var slants := false
	## With a `within_m` above 0, streets are laid only where one of the lines `within_of` is no farther than that.
	var within_of: Array[PackedVector2Array] = []
	var within_m: float = 0.0

## How well the areas of a built map are filled with roads and streets. It keeps what it needs for all of them, so
## make one and ask it of each area.
class Filling:
	var _map: BuiltMap
	var _ground := MapStreetField.new()
	var _roads := MapStreetMaking.Net.new()    # the roads a car can turn off, in the pieces that are on the ground
	var _ways := MapStreetMaking.Net.new()     # those, and the side streets
	var _water: Array[MapGeo.Ring] = []
	var _islands: Array[MapGeo.Ring] = []
	var _taken: Array[MapGeo.Ring] = []        # the grounds and the footprints of the landmarks

	func _init(map: BuiltMap) -> void:
		_map = map
		_ground.heights = map.heights
		for road in map.roads.roads:
			if not MapStreetField.NOT_FOLLOWED.has(road.kind):
				_add_road(road)
		if map.streets != null:
			for street in map.streets.streets:
				if street.kind == &"local":
					_ways.add(street.line)
		for bank in map.banks_game:
			_water.append(MapGeo.Ring.new(bank))
		for island in map.islands_game:
			_islands.append(MapGeo.Ring.new(island))
		for ground in map.data.grounds:
			_taken.append(MapGeo.Ring.new(map.grounds_game[ground["id"]]))
		for landmark in map.data.landmarks:
			_taken.append(MapGeo.Ring.new(MapGroundChecks.footprint(map.landmarks_game[landmark["id"]], landmark["footprint_m"], landmark["bearing_deg"])))

	## The share of an area's usable ground, from 0 to 1, that is within FILL_NEAR_M of a road or a street, its own or
	## a neighbor's, as {share, places}: `places` is how many places of usable ground were looked at. Usable is what
	## is dry, in no ground and under no landmark, and no steeper than FILL_PCT; in a suburb it is also no farther than
	## SUBURB_REACH_M from a road. An area without any has a share of 1. `area` is an entry of the map file.
	func fill_of(area: Dictionary) -> Dictionary:
		var outlines: Array[MapGeo.Ring] = []
		for ring: PackedVector2Array in _map.areas_game[area["id"]]:
			outlines.append(MapGeo.Ring.new(ring))
		var box := outlines[0].box
		for ring in outlines:
			box = box.merge(ring.box)
		var places := 0
		var filled := 0
		for row in range(floori(box.position.y / FILL_STEP_M), ceili(box.end.y / FILL_STEP_M)):
			for col in range(floori(box.position.x / FILL_STEP_M), ceili(box.end.x / FILL_STEP_M)):
				var at := (Vector2(col, row) + Vector2(0.5, 0.5)) * FILL_STEP_M
				if _is_in(at, outlines) and _is_usable(at) and (area["level"] != &"suburb" or not _roads.nearest(at, SUBURB_REACH_M).is_empty()):
					places += 1
					filled += int(not _ways.nearest(at, FILL_NEAR_M).is_empty())
		return {"share": float(filled) / places if places > 0 else 1.0, "places": places}

	func _add_road(road: MapRoads.Road) -> void:
		var spans := road.spans.duplicate()
		spans.sort_custom(func(a: PackedFloat64Array, b: PackedFloat64Array) -> bool: return a[0] < b[0])
		spans.append(PackedFloat64Array([road.length(), road.length()]))
		var from := 0.0
		for span in spans:
			if span[0] > from:
				var piece := road.piece(from, span[0])
				_roads.add(piece)
				_ways.add(piece)
			from = maxf(from, span[1])

	func _is_usable(at: Vector2) -> bool:
		return (not _is_in(at, _water) or _is_in(at, _islands)) and not _is_in(at, _taken) and _ground.rise(at).length() * 100.0 <= FILL_PCT

	static func _is_in(at: Vector2, rings: Array[MapGeo.Ring]) -> bool:
		for ring in rings:
			if ring.has(at):
				return true
		return false

var streets: Array[Street] = []
## Each place where a street meets a road, once, and each where two streets meet, once: with the earlier street as
## `street`. Where several lines meet at one place there is one for each street with the road, and one for each two
## streets. Where two roads meet there, the join names one of them. Drives, paths and steps have joins as streets do.
var joins: Array[Join] = []
## What was not laid, as {id, name, area, why, what}. `what` is &"pin" for a pin of the reference table of which
## nothing is laid, with its id and name: one that could not be laid, or one that was laid and then lost every
## block. Or it is &"block": a stretch of a street between two joins that was laid and then left out, with an
## id of its own ("out:<area>:<n>"), and with the name of its pin and that pin's id as `pin` ("" and &"" for a
## street of the pattern). A block also has `line`, `length_m`, and `is_joined`: whether both its ends lie on a
## road or on a street that is left. One left out for its slope has `pct`, its rise in metres to the hundred
## between the heights of its ends, and has `steps`, the id of the steps, when it was made into steps.
## A flight of steps of the table that is not laid is here with &"steps" as `what`, and a drive with &"drive", whose
## `area` is a ground. No path is: one that cannot be is not told of.
var left_out: Array[Dictionary] = []
## The pins that are laid, but not as the reference table has them, as {id, name, area, what, is_part}.
## `is_part` is true when less of the pin is laid than the table has: a stretch of it was cut off, a block of
## it was left out, or its streets are more than PIN_SHORT_M shorter than its line in the table (an end fitted
## to a junction may take that much, and is not counted). A pin that is laid as one street with another of its name has `street`, the id of the pin
## whose street carries it, and no street of its own. Every street pin of the table whose area is on the map is
## in one place alone: it has a street and no entry here (laid whole), or one entry here, or one in `left_out`. So has
## every drive whose park is on the map; its `area` is that park.
var changed: Array[Dictionary] = []

## The layer of a built map. Its roads are not touched, and know nothing of it.
static func make(map: BuiltMap) -> MapStreets:
	var out := MapStreets.new()
	MapStreetMaking.new(map, out).run()
	MapFootWays.new(map, out).run()
	return out

## The length and depth of the blocks of an area of the map file: what the file gives, or else what its level has.
static func block_of(area: Dictionary) -> Vector2:
	return area["streets"].get("block_m", BLOCKS[area["level"]])

## How far a side street, a path or a flight of steps keeps from the centre line of a parkway or a ramp that is on the
## ground, in metres: the lanes it has on that side, half the street's own width, which is one lane, and the verge
## between the two. 12 m from a parkway of two lanes each way, 9 m from a ramp of one. Where the parkway is on a
## bridge or in a tunnel it is not on the ground, and this does not hold.
static func clear_of(lanes_each_way: int) -> float:
	return (lanes_each_way + 1) * LANE_M + VERGE_M

## The streets of one piece of ground, in the order they were laid. The same ground gives the same streets.
static func lay(ground: Ground) -> Array[PackedVector2Array]:
	return MapStreetLaying.new(ground).run()

## The part of a line from `from_m` along it to `to_m`.
static func piece_of(line: PackedVector2Array, from_m: float, to_m: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	var walked := 0.0
	for i in range(1, line.size()):
		var step := line[i - 1].distance_to(line[i])
		if step > 0.0 and walked + step > from_m and walked < to_m:
			if out.is_empty():
				out.append(line[i - 1].lerp(line[i], maxf(from_m - walked, 0.0) / step))
			out.append(line[i - 1].lerp(line[i], minf(to_m - walked, step) / step))
		walked += step
	return out

## The place `metres` along a line, or its nearer end.
static func place_on(line: PackedVector2Array, metres: float) -> Vector2:
	var walked := 0.0
	for i in range(1, line.size()):
		var step := line[i - 1].distance_to(line[i])
		if walked + step >= metres and step > 0.0:
			return line[i - 1].lerp(line[i], maxf(metres - walked, 0.0) / step)
		walked += step
	return line[line.size() - 1]

## The heights of a block between two joins, as (metres along it, height) from its start to its end: its two ends
## alone when it keeps its limits at one slope, and else with places between where it changes slope, KNOT_APART_M
## or more from each other and from the ends. Its limits: no slope above `cap_pct` in a hundred, and nowhere
## farther from the ground than CUT_M less CUT_SPARE_M. `under` is the ground at places evenly along it, its ends
## among them. Empty when no such heights are found.
static func profile_over(under: PackedFloat32Array, length: float, from_h: float, to_h: float, cap_pct: float) -> PackedVector2Array:
	var profile := PackedVector2Array([Vector2(0.0, from_h), Vector2(length, to_h)])
	if beyond_of(profile, under, cap_pct) <= 0.0:
		return profile
	# The places are spread evenly, as few as will do.
	for count in range(1, floori(length / KNOT_APART_M)):
		profile = PackedVector2Array([Vector2(0.0, from_h)])
		for k in range(1, count + 1):
			var metres := length * k / (count + 1)
			profile.append(Vector2(metres, _ground_at(under, metres / length)))
		profile.append(Vector2(length, to_h))
		for again in HEIGHT_SWEEPS:
			var is_changed := false
			for k in range(1, count + 1):
				var ground := _ground_at(under, profile[k].x / length)
				var best := profile[k].y
				var least := INF
				for step in range(0, 2 * roundi(CUT_M / HEIGHT_STEP_M) + 1):
					# 0, then one step up, one down, two up and so on: the first of equals is nearest the ground.
					var tried := ground + ceili(step / 2.0) * HEIGHT_STEP_M * (1.0 if step % 2 == 1 else -1.0)
					var before := profile[k].y
					profile[k].y = tried
					var beyond := beyond_of(profile, under, cap_pct)
					profile[k].y = before
					if beyond < least - 0.001:
						least = beyond
						best = tried
				is_changed = is_changed or absf(best - profile[k].y) > 0.001
				profile[k].y = best
			if not is_changed:
				break
		if beyond_of(profile, under, cap_pct) <= 0.0:
			return profile
	return PackedVector2Array()

## How far heights along a block are beyond its limits, in metres: the rise each stretch has more than its slope
## allows, and how much farther than CUT_M less CUT_SPARE_M the block is above or below the ground at its worst.
static func beyond_of(profile: PackedVector2Array, under: PackedFloat32Array, cap_pct: float) -> float:
	var length := profile[profile.size() - 1].x
	var over := 0.0
	for i in range(1, profile.size()):
		over += maxf(absf(profile[i].y - profile[i - 1].y) - cap_pct / 100.0 * (profile[i].x - profile[i - 1].x), 0.0)
	var off := 0.0
	var at := 1
	for step in under.size():
		var metres := length * step / (under.size() - 1)
		while at < profile.size() - 1 and profile[at].x < metres:
			at += 1
		var height := lerpf(profile[at - 1].y, profile[at].y, clampf((metres - profile[at - 1].x) / (profile[at].x - profile[at - 1].x), 0.0, 1.0))
		off = maxf(off, absf(height - under[step]))
	return over + maxf(off - CUT_M + CUT_SPARE_M, 0.0)

static func _ground_at(under: PackedFloat32Array, share: float) -> float:
	var place := share * (under.size() - 1)
	var before := clampi(floori(place), 0, under.size() - 2)
	return lerpf(under[before], under[before + 1], place - before)

## How far along a line the place of it nearest to `p` is.
static func metres_on(line: PackedVector2Array, p: Vector2) -> float:
	var best := 0.0
	var least := INF
	var walked := 0.0
	for i in range(1, line.size()):
		var on := Geometry2D.get_closest_point_to_segment(p, line[i - 1], line[i])
		if p.distance_to(on) < least:
			least = p.distance_to(on)
			best = walked + line[i - 1].distance_to(on)
		walked += line[i - 1].distance_to(line[i])
	return best

## Two lines as one, when an end of one is no farther than `within` from the other: the first up to where the
## second takes over, and the second from there on. What of the second lies along the first is not laid twice, and
## a second that lies all along the first adds nothing. Empty when they are farther apart.
static func as_one(first: PackedVector2Array, second: PackedVector2Array, within: float) -> PackedVector2Array:
	var from_start := MapGeo.distance_to_polyline(second[0], first)
	var from_end := MapGeo.distance_to_polyline(second[second.size() - 1], first)
	if minf(from_start, from_end) > within:
		# An end of the first may still be near the middle of the second.
		if minf(MapGeo.distance_to_polyline(first[0], second), MapGeo.distance_to_polyline(first[first.size() - 1], second)) > within:
			return PackedVector2Array()
		return as_one(second, first, within)
	if maxf(from_start, from_end) <= within:
		return first
	if from_end < from_start:
		second = second.duplicate()
		second.reverse()
	var length := MapGeo.polyline_length(first)
	var meets := metres_on(first, second[0])
	var leads := metres_on(first, second[second.size() - 1])
	var out := PackedVector2Array()
	if leads > meets or (leads == meets and meets > length / 2.0):
		out = piece_of(first, 0.0, meets) if meets > 0.0 else PackedVector2Array([first[0]])
		if out[out.size() - 1].distance_to(second[0]) < 0.01:
			out.remove_at(out.size() - 1)
		out.append_array(second)
	else:
		out = second.duplicate()
		out.reverse()
		var rest := piece_of(first, meets, length) if meets < length else PackedVector2Array([first[first.size() - 1]])
		if rest[0].distance_to(out[out.size() - 1]) < 0.01:
			rest.remove_at(0)
		out.append_array(rest)
	return out

## A line moved sideways by `by` metres, to the right of its direction, or to the left for less than 0.
static func moved(line: PackedVector2Array, by: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in line.size():
		var before := (line[i] - line[i - 1]).normalized() if i > 0 else (line[1] - line[0]).normalized()
		var after := (line[i + 1] - line[i]).normalized() if i < line.size() - 1 else before
		var across := (before.orthogonal() + after.orthogonal()).normalized()
		out.append(line[i] - across * by / maxf(across.dot(before.orthogonal()), 0.5))
	return out
