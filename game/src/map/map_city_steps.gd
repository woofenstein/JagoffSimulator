class_name MapCitySteps
extends MapStreetMaking
## The city steps of a built map's layer of side streets: the flights of the reference table, and those that are made
## where the map file asks for more. They come last and only add to the layer: the streets, drives and paths are as
## fixed to them as the roads. Steps are not laid on a slope but lie on the ground, so they need none of the work of
## MapStreetHeights: a flight is filed as it is found, with its two joins.

## Steps do not lie nearer than this to a street or a road for more than so many metres on end.
const STEPS_APART_M := 12.0
const STEPS_BESIDE_FOR_M := 20.0
## A flight of the reference table that rises less than this on the map, in metres to the hundred, is no steps.
const LEAST_CENSUS_PCT := 10.0
## A flight that the reference table does not have is made when its rise and its length are in these limits. There are
## as many in an area as the map file asks for: first the blocks that were left out for their slope, the steepest first,
## and then those that save the most way.
const MADE_PCT := Vector2(25.0, 100.0)
const MADE_M := Vector2(30.0, 100.0)
## A flight saves way when the way round is so many times as long as the flight, or longer. It is not looked for
## farther than ROUND_MOST_M: a way as long as that is as good as none.
const WORTH := 3.0
const ROUND_MOST_M := 1500.0
## Such a flight climbs all the way: from one tread to the next it falls no more than this.
const FALL_M := 0.5
## Such a flight leads from a corner to another corner, or to a place on a street that is this far or farther from one.
## Only where an area then still lacks some, both its ends may be such places. They are looked at so far apart.
const OFF_CORNER_M := 12.0
const SITE_STEP_M := 10.0
## Steps have a height this often along them, that of the ground. What the street they join is above the ground or
## below it, they make up over so many metres from their end.
const TREAD_M := 5.0
const FADE_M := 15.0
## A flight left out is said to lie by a street or a road of a name that is no farther from its middle than this.
const BY_REACH_M := 200.0

## The streets and roads that steps may join, and what is laid for feet, which they may not cross: in one net.
## For each line whether it is a way that a car may use, its road or its street, and where on the road it starts.
var ways := Net.new()
var way_road := PackedInt32Array()      # or NONE
var way_street := PackedInt32Array()    # or NONE
var way_m := PackedFloat32Array()
var made: Dictionary = {}    # an area -> how many flights were made in it
## Why an end of a flight reached no street or road when _with_end() last failed.
var not_reached := Others.NONE_NEAR

## The map's roads and what to keep out of are taken as for the side streets. Nothing is laid along the ground here,
## so no field of directions is made.
func _init(of: BuiltMap, into: MapStreets) -> void:
	super(null, into)
	map = of

func run() -> void:
	_take_roads()
	_take_grounds()
	_take_landmarks()
	for i in net.lines.size():
		_add_way(net.lines[i], road[i], NONE, road_m[i])
	for i in out.streets.size():
		_add_way(out.streets[i].line, NONE, i, 0.0)
	_lay_census_steps()
	_make_steps()
	_make_steps_that_save_way()

func _add_way(line: PackedVector2Array, its_road: int, its_street: int, from_m: float) -> void:
	ways.add(line)
	way_road.append(its_road)
	way_street.append(its_street)
	way_m.append(from_m)

## Whether a line of `ways` is for feet alone: no steps join it on purpose.
func _is_for_feet(way: int) -> bool:
	return way_street[way] != NONE and out.streets[way_street[way]].kind != &"local"

## The flights of the reference table, in its order.
func _lay_census_steps() -> void:
	var area_of := {}
	for entry in map.data.areas:
		for member: StringName in entry["members"]:
			area_of[member] = entry["id"]
	var not_laid := {}    # [a name, an area] -> the flights of that name there that are left out, each as [its entry, its line]
	for pin in map.ref.pins():
		if pin["kind"] != &"steps" or not area_of.has(pin["of"]):
			continue
		why = ""
		var table := map.warp.line_to_game(pin["line"])
		var line := _flight(table)
		if line.is_empty():
			var entry := {"id": pin["id"], "name": pin["name"], "area": area_of[pin["of"]], "what": &"steps", "why": why}
			out.left_out.append(entry)
			not_laid[[pin["name"], entry["area"]]] = not_laid.get([pin["name"], entry["area"]], []) + [[entry, table]]
		else:
			_file_steps(line, pin["id"], pin["name"], area_of[pin["of"]])
	# Two flights of one name in one area are told apart by what they lie by.
	for flights: Array in not_laid.values():
		if flights.size() < 2:
			continue
		var said := {}
		for flight: Array in flights:
			var by := _lies_by(flight[1], false)
			said[by] = said.get(by, 0) + 1
		for flight: Array in flights:
			var by := _lies_by(flight[1], false)
			flight[0]["by"] = by if said[by] == 1 else _lies_by(flight[1], true)

## What a line lies by, in words: on which side of the nearest street or road that has a name its middle is, and
## with `is_measured` how far from it. "" when none is within BY_REACH_M.
func _lies_by(line: PackedVector2Array, is_measured: bool) -> String:
	var middle := MapStreets.place_on(line, MapGeo.polyline_length(line) / 2.0)
	var least := INF
	var at := Vector2.ZERO
	var its_name := ""
	for stretch in ways.near(Rect2(middle, Vector2.ZERO).grow(BY_REACH_M)):
		var way := ways.line_of[stretch]
		if way_road[way] == NONE and out.streets[way_street[way]].name == "":
			continue
		var nearest := Geometry2D.get_closest_point_to_segment(middle, ways.from[stretch], ways.to[stretch])
		if middle.distance_to(nearest) < least:
			least = middle.distance_to(nearest)
			at = nearest
			its_name = _way_name(way)
	if its_name == "":
		return ""
	return ("%.0f m " % least if is_measured else "") + "%s of %s" % [_wind(middle - at), its_name]

## A flight of the table as it can be laid, or empty with `why` set. A flight that crosses streets ends on them: the
## longest stretch between two of them is laid, or the longest that can be. Its ends are joined as _reaching() says.
func _flight(line: PackedVector2Array) -> PackedVector2Array:
	var cuts := PackedFloat32Array([0.0])
	for crossing in _crossed(line):
		if crossing["m"] > cuts[cuts.size() - 1] + MapStreets.SAME_JOIN_M:
			cuts.append(crossing["m"])
	var length := MapGeo.polyline_length(line)
	if length > cuts[cuts.size() - 1] + MapStreets.SAME_JOIN_M:
		cuts.append(length)
	var stretches: Array[Vector2] = []
	for i in range(1, cuts.size()):
		stretches.append(Vector2(cuts[i - 1], cuts[i]))
	stretches.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.y - a.x > b.y - b.x)
	var first_why := ""
	for stretch in stretches:
		var tried := _reaching(MapStreets.piece_of(line, stretch.x, stretch.y))
		if not tried.is_empty() and _may_lie(tried):
			var pct := _rise_pct(tried)
			if pct >= LEAST_CENSUS_PCT:
				return tried
			why = "on this map it rises %.0f in a hundred from end to end, which is no flight of steps" % pct
		first_why = why if first_why == "" else first_why
	why = first_why
	return PackedVector2Array()

## Where a line crosses the streets and roads, as {m, way}, in order along it. An end that lies on one counts.
func _crossed(line: PackedVector2Array) -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	var walked := 0.0
	for i in range(1, line.size()):
		for stretch in ways.near(Rect2(line[i - 1], Vector2.ZERO).expand(line[i])):
			var at: Variant = Geometry2D.segment_intersects_segment(line[i - 1], line[i], ways.from[stretch], ways.to[stretch])
			if at != null:
				found.append({"m": walked + line[i - 1].distance_to(at), "way": ways.line_of[stretch]})
		walked += line[i - 1].distance_to(line[i])
	found.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["m"] < b["m"])
	return found

## A flight with each end on a street or a road: an end that lies on none is carried on, straight, to the nearest place
## of one within MapFootWays.REACH_M with nothing between. Where both ends come to the same one so, one of them goes to the next
## nearest instead: the end that has the shorter way to it, and the first end when they are equal. Empty, with `why`
## set, when an end reaches none, or both come to the same one and neither reaches another.
func _reaching(line: PackedVector2Array) -> PackedVector2Array:
	var both := _with_end(line, true)
	if not both.is_empty():
		both = _with_end(both, false)
	if both.is_empty():
		return both
	var shared := _ways_at(both[0]).filter(func(way: int) -> bool: return _ways_at(both[both.size() - 1]).has(way))
	if shared.is_empty():
		return both
	var best := PackedVector2Array()
	var least := INF
	var others := Others.NONE_NEAR
	for at_start: bool in [true, false]:
		var other := _with_end(line, not at_start)
		if other.is_empty():
			continue
		var moved := _with_end(other, at_start, _ways_at(other[other.size() - 1] if at_start else other[0]))
		others = maxi(others, not_reached) as Others
		var added := MapGeo.polyline_length(moved) - MapGeo.polyline_length(other)
		if not moved.is_empty() and added < least:
			best = moved
			least = added
	if best.is_empty():
		var its_name := _way_name(shared[0]).replace(MapFootWays.UNNAMED, "one side street")
		if others == Others.NONE_NEAR:
			why = "both its ends come to %s, and no other street or road is within %.0f m of either" % [its_name, MapFootWays.REACH_M]
		elif others == Others.AT_ITS_JUNCTIONS:
			why = "both its ends come to %s, and any other street or road within %.0f m of either is nearest where it meets that one" % [its_name, MapFootWays.REACH_M]
		else:
			why = "both its ends come to %s, and no straight way that crosses nothing leads to another street or road within %.0f m of either" % [its_name, MapFootWays.REACH_M]
	return best

## Why an end of a flight reached no street or road when _with_end() last failed: none is near but those it may not
## take, or each that is near is nearest where it meets one of those, or something lies between.
enum Others { NONE_NEAR, AT_ITS_JUNCTIONS, BARRED }

## A flight with one end on a street or a road that is none of `but_not`, or empty with `why` and `not_reached` set.
func _with_end(line: PackedVector2Array, at_start: bool, but_not: Array[int] = []) -> PackedVector2Array:
	line = line.duplicate()
	var tip := line[0] if at_start else line[line.size() - 1]
	var nearest := {}    # each line within reach -> its nearest place
	for stretch in ways.near(Rect2(tip, Vector2.ZERO).grow(MapFootWays.REACH_M)):
		var way := ways.line_of[stretch]
		var on := Geometry2D.get_closest_point_to_segment(tip, ways.from[stretch], ways.to[stretch])
		if not _is_for_feet(way) and not but_not.has(way) and tip.distance_to(on) <= MapFootWays.REACH_M \
				and (not nearest.has(way) or tip.distance_to(on) < tip.distance_to(nearest[way])):
			nearest[way] = on
	var places: Array = nearest.values()
	places.sort_custom(func(a: Vector2, b: Vector2) -> bool: return tip.distance_to(a) < tip.distance_to(b))
	not_reached = Others.NONE_NEAR
	for on: Vector2 in places:
		if not but_not.is_empty() and _ways_at(on).any(func(way: int) -> bool: return but_not.has(way)):
			not_reached = maxi(not_reached, Others.AT_ITS_JUNCTIONS) as Others
			continue
		if tip.distance_to(on) <= MapStreets.TOUCH_M:
			return line
		var link := PackedVector2Array([tip, on])
		if not _keeps_out(link, false) or _crosses_itself(PackedVector2Array([on]) + line if at_start else line + PackedVector2Array([on])) \
				or _crossed(PackedVector2Array([tip, on.move_toward(tip, MapStreets.TOUCH_M)])).size() > 0:
			not_reached = Others.BARRED
			continue
		if at_start:
			line.insert(0, on)
		else:
			line.append(on)
		return line
	why = "%s is within %.0f m of its %s end" % ["no street or road" if places.is_empty() else "no street or road that a straight way leads to and crosses nothing",
		MapFootWays.REACH_M, _wind(tip - (line[line.size() - 1] if at_start else line[0]))]
	return PackedVector2Array()

## Whether a line crosses itself. Unlike a street, steps may come back beside themselves, however near.
static func _crosses_itself(line: PackedVector2Array) -> bool:
	for i in range(1, line.size()):
		for k in range(i + 2, line.size()):
			if MapGeo.segment_crossing(line[i - 1], line[i], line[k - 1], line[k]) != null:
				return true
	return false

## Whether steps may lie on a line whose two ends are on streets or roads: it crosses nothing between them, enters
## nothing to keep out of, and is not beside a street or a road for long. Sets `why` when not.
func _may_lie(line: PackedVector2Array) -> bool:
	var length := MapGeo.polyline_length(line)
	if not _keeps_out(line, true):
		why = "it would cross the water, a ground, a landmark, a parkway or a trail"
		return false
	for p in MapGeo.resample(line, 1.0):
		if _parkway_by(p) != NONE:
			why = "it would lie within %.0f m of %s" % [parkway_clear[_parkway_by(p)], parkway_name[_parkway_by(p)]]
			return false
	for crossing in _crossed(line):
		if crossing["m"] > MapStreets.SAME_JOIN_M and crossing["m"] < length - MapStreets.SAME_JOIN_M:
			why = "joined at both ends, it would cross %s" % _way_name(crossing["way"])
			return false
	if _crosses_itself(line):
		why = "joined at both ends, it would cross itself"
		return false
	var run := {}    # each line it is beside -> for how many metres on end by now
	for p in MapGeo.resample(line, 1.0):
		var beside_now := {}
		for stretch in ways.near(Rect2(p, Vector2.ZERO).grow(STEPS_APART_M)):
			if p.distance_to(Geometry2D.get_closest_point_to_segment(p, ways.from[stretch], ways.to[stretch])) < STEPS_APART_M:
				beside_now[ways.line_of[stretch]] = run.get(ways.line_of[stretch], -1.0) + 1.0
		run = beside_now
		for way: int in run:
			if run[way] > STEPS_BESIDE_FOR_M:
				why = "it would lie within %.0f m of %s for more than %.0f m" % [STEPS_APART_M, _way_name(way), STEPS_BESIDE_FOR_M]
				return false
	return true

func _way_name(way: int) -> String:
	if way_road[way] != NONE:
		return _name(way)
	var street := out.streets[way_street[way]]
	return street.name if street.name != "" else {&"local": MapFootWays.UNNAMED, &"steps": "other steps", &"path": "a path"}[street.kind]

## The streets and roads, those that a car may use, that are at a place.
func _ways_at(at: Vector2) -> Array[int]:
	var found: Array[int] = []
	for stretch in ways.near(Rect2(at, Vector2.ZERO).grow(MapStreets.TOUCH_M)):
		var way := ways.line_of[stretch]
		if not _is_for_feet(way) and not found.has(way) \
				and at.distance_to(Geometry2D.get_closest_point_to_segment(at, ways.from[stretch], ways.to[stretch])) <= MapStreets.TOUCH_M:
			found.append(way)
	return found

## The street or road, one that a car may use, that is at a place, as Net.nearest() gives it. Empty when none is.
func _way_at(at: Vector2) -> Dictionary:
	var best := {}
	for stretch in ways.near(Rect2(at, Vector2.ZERO).grow(MapStreets.TOUCH_M)):
		var way := ways.line_of[stretch]
		var on := Geometry2D.get_closest_point_to_segment(at, ways.from[stretch], ways.to[stretch])
		if not _is_for_feet(way) and at.distance_to(on) <= MapStreets.TOUCH_M and (best.is_empty() or way < best["line"]):
			best = {"line": way, "line_m": ways.starts_m[stretch] + ways.from[stretch].distance_to(on)}
	return best

## The height of the street or road at an end of a flight.
func _height_there(at: Vector2) -> float:
	var on := _way_at(at)
	return _height_of_way(on["line"], on["line_m"])

func _height_of_way(way: int, metres: float) -> float:
	if way_road[way] != NONE:
		return map.roads.height_at(map.roads.roads[way_road[way]].id, way_m[way] + metres)
	return MapFootWays.height_on(out.streets[way_street[way]], metres)

## The rise of a flight from end to end, in metres to the hundred.
func _rise_pct(line: PackedVector2Array) -> float:
	return absf(_height_there(line[0]) - _height_there(line[line.size() - 1])) / MapGeo.polyline_length(line) * 100.0

## How many flights an area still lacks of those the map file asks for, for each area that asks for any.
func _flights_lacking() -> Dictionary:
	var lacking := {}
	for entry in map.data.areas:
		if entry["streets"].has("steps"):
			lacking[entry["id"]] = entry["streets"]["steps"]
	for street in out.streets:
		if street.kind == &"steps" and lacking.has(street.area):
			lacking[street.area] -= 1
	return lacking

## Files a flight that was made, and gives its id.
func _file_made(line: PackedVector2Array, its_name: String, where: StringName) -> StringName:
	var id := StringName("steps:%s:%d" % [where, made.get(where, 0)])
	made[where] = made.get(where, 0) + 1
	_file_steps(line, id, its_name, where)
	return id

## Turns blocks that were left out for their slope into steps, as many as their area lacks at the most, the steepest first.
func _make_steps() -> void:
	var lacking := _flights_lacking()
	var blocks: Array[Dictionary] = []
	var pct := {}    # the id of a block -> what it rises, between the streets as they are now
	for entry in out.left_out:
		if entry["what"] != &"block" or not entry.has("pct") or not entry["is_joined"] or entry["length_m"] < MADE_M.x or entry["length_m"] > MADE_M.y:
			continue
		var line: PackedVector2Array = entry["line"]
		if _way_at(line[0]).is_empty() or _way_at(line[line.size() - 1]).is_empty():
			continue
		pct[entry["id"]] = _rise_pct(line)
		if pct[entry["id"]] >= MADE_PCT.x and pct[entry["id"]] <= MADE_PCT.y:
			blocks.append(entry)
	blocks.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return pct[a["id"]] > pct[b["id"]])
	for entry in blocks:
		if lacking.get(entry["area"], 0) > 0 and _may_lie(entry["line"]):
			lacking[entry["area"]] -= 1
			entry["steps"] = _file_made(entry["line"], entry["name"], entry["area"])

## A place where a flight may begin or end.
class Site:
	var at: Vector2
	var way: int               # a line of `ways` that it is on
	var m: float               # and where on it
	var height: float
	var is_corner: bool
	var area: Variant = null   # the area it lies in, &"" for none, or null when nobody has asked yet

## A straight flight that could be made.
class Flight:
	var foot: Site
	var head: Site
	var length: float
	var saved_m: float    # how much shorter it is than the way round
	var laid: int         # how many flights there were when that was measured
	var nth: int          # its place among all that could be made, to tell apart two that save the same

	func line() -> PackedVector2Array:
		return PackedVector2Array([foot.at, head.at])

	## The area that it would be made for, of those that lack flights, or &"" when it is in none.
	func area_of(lacking: Dictionary) -> StringName:
		for area: StringName in [head.area, foot.area]:
			if lacking.get(area, 0) > 0:
				return area
		return &""

	static func saves_less(a: Flight, b: Flight) -> bool:
		return a.saved_m < b.saved_m or (a.saved_m == b.saved_m and a.nth > b.nth)

## Makes the flights that the areas still lack, each straight from one street or road to another: whichever saves a
## walker the most way, then the one that saves the most when that is there, and so on. So no flight is made beside
## another that does as well. A flight is of the area that its head lies in, the hill it climbs, or if that lacks none
## of the one its foot lies in.
func _make_steps_that_save_way() -> void:
	var lacking := _flights_lacking()
	var walk: Walk = null
	var sites: Array[Site] = []
	for from_corners: bool in [true, false]:
		if not lacking.values().any(func(count: int) -> bool: return count > 0):
			return
		if walk == null:
			walk = Walk.new(map.roads, out)
			sites = _sites(_boxes_of(lacking))
		_make_the_best_of(_flights_that_save_way(sites, from_corners, lacking, walk), lacking, walk)

func _make_the_best_of(waiting: Array[Flight], lacking: Dictionary, walk: Walk) -> void:
	waiting.sort_custom(Flight.saves_less)
	var laid := 0
	# Each turn a flight leaves the list for good, or is measured anew, once for each flight laid at the most.
	while not waiting.is_empty():
		var best: Flight = waiting.pop_back()
		var where := best.area_of(lacking)
		if where == &"":
			continue
		if best.laid < laid:
			best.laid = laid
			best.saved_m = walk.round_m(_walked(best.foot), [_walked(best.head)])[0] - best.length
			if best.saved_m >= (WORTH - 1.0) * best.length:
				waiting.insert(waiting.bsearch_custom(best, Flight.saves_less), best)
			continue
		if not _may_lie(best.line()) or not _climbs(best.line()):
			continue
		_file_made(best.line(), "", where)
		lacking[where] -= 1
		laid += 1
		walk.take_new()

## Every flight that could be made in the areas that lack some, by its rise, its length and the way it saves. Whether
## it may lie where it would is not asked yet.
func _flights_that_save_way(sites: Array[Site], from_corners: bool, lacking: Dictionary, walk: Walk) -> Array[Flight]:
	var rings := {}    # an area that lacks flights -> its rings
	for area: StringName in lacking:
		if lacking[area] > 0:
			rings[area] = map.areas_game[area].map(func(ring: PackedVector2Array) -> MapGeo.Ring: return MapGeo.Ring.new(ring))
	var boxes := _boxes_of(lacking)
	var cells := {}    # a cell as wide as the longest flight -> the sites in it that lie in one of those boxes
	for i in sites.size():
		if _is_in_one(sites[i].at, boxes):
			cells.get_or_add(Vector2i((sites[i].at / MADE_M.y).floor()), PackedInt32Array()).append(i)
	var found: Array[Flight] = []
	for cell: Vector2i in cells:
		var round_it := PackedInt32Array()
		for x in range(cell.x - 1, cell.x + 2):
			for y in range(cell.y - 1, cell.y + 2):
				round_it.append_array(cells.get(Vector2i(x, y), PackedInt32Array()))
		for i in cells[cell]:
			if from_corners and not sites[i].is_corner:
				continue
			var here := _ways_at(sites[i].at)
			var from_here: Array[Flight] = []
			var to: Array[Vector2] = []    # the other end of each
			for k in round_it:
				var length := sites[i].at.distance_to(sites[k].at)
				var rise := sites[k].height - sites[i].height
				var pct := absf(rise) / maxf(length, 0.001) * 100.0
				if length < MADE_M.x or length > MADE_M.y or pct < MADE_PCT.x or pct > MADE_PCT.y:
					continue
				if k < i and (sites[k].is_corner or not from_corners):
					continue    # it was found from its other end
				var flight := Flight.new()
				flight.foot = sites[i] if rise > 0.0 else sites[k]
				flight.head = sites[k] if rise > 0.0 else sites[i]
				for site: Site in [flight.foot, flight.head]:
					if site.area == null:
						site.area = _area_at(site.at, rings)
				if flight.area_of(lacking) == &"" or _ways_at(sites[k].at).any(func(way: int) -> bool: return here.has(way)):
					continue
				flight.length = length
				from_here.append(flight)
				to.append(_walked(sites[k]))
			var round_m := walk.round_m(_walked(sites[i]), to)
			for n in from_here.size():
				from_here[n].saved_m = round_m[n] - from_here[n].length
				if from_here[n].saved_m >= (WORTH - 1.0) * from_here[n].length:
					from_here[n].nth = found.size()
					found.append(from_here[n])
	return found

## Whether steps on a line, from their foot to their head, climb all the way, and nowhere more steeply than steps may.
func _climbs(line: PackedVector2Array) -> bool:
	var steps := _steps_on(line)
	for i in range(1, steps.line.size()):
		var rise := steps.heights[i] - steps.heights[i - 1]
		if rise < -FALL_M or rise > MADE_PCT.y / 100.0 * steps.line[i].distance_to(steps.line[i - 1]):
			return false
	return true

## The boxes of the areas that lack flights, with the ground about them from which a flight may lead there.
func _boxes_of(lacking: Dictionary) -> Array[Rect2]:
	var boxes: Array[Rect2] = []
	for area: StringName in lacking:
		if lacking[area] > 0:
			for ring: PackedVector2Array in map.areas_game[area]:
				boxes.append(_box_of(ring).grow(MADE_M.y))
	return boxes

static func _is_in_one(at: Vector2, boxes: Array[Rect2]) -> bool:
	for its in boxes:
		if its.has_point(at):
			return true
	return false

static func _area_at(at: Vector2, rings: Dictionary) -> StringName:
	for area: StringName in rings:
		if rings[area].any(func(ring: MapGeo.Ring) -> bool: return ring.has(at)):
			return area
	return &""

## The corners in these boxes, where streets and roads for cars meet or end, and the places between them.
func _sites(boxes: Array[Rect2]) -> Array[Site]:
	var corners := PackedVector2Array()
	for road in map.roads.roads:
		corners.append_array([road.line[0], road.line[road.line.size() - 1]])
	for junction in map.roads.junctions:
		corners.append(junction.a.at(junction.a_m))
	for street in out.streets:
		if street.kind == &"local":
			corners.append_array([street.line[0], street.line[street.line.size() - 1]])
	for join in out.joins:
		if out.streets[join.street].kind == &"local" and (join.with_road != &"" or out.streets[join.with_street].kind == &"local"):
			corners.append(MapStreets.place_on(out.streets[join.street].line, join.street_m))
	var sites: Array[Site] = []
	var known := {}         # a corner, to the metre
	var corners_m := {}     # a way -> the metres along it of each corner on it
	for at in corners:
		if not _is_in_one(at, boxes):
			continue
		var on := _way_at(at)
		if on.is_empty() or known.has(Vector2i(at.round())):
			continue
		known[Vector2i(at.round())] = true
		sites.append(_site(at, on["line"], on["line_m"], true))
		for way in _ways_at(at):
			corners_m.get_or_add(way, PackedFloat32Array()).append(MapStreets.metres_on(ways.lines[way], at))
	for way in ways.lines.size():
		if _is_for_feet(way):
			continue
		var length := MapGeo.polyline_length(ways.lines[way])
		for k in range(1, ceili(length / SITE_STEP_M)):
			var metres := k * SITE_STEP_M
			var at := MapStreets.place_on(ways.lines[way], metres)
			if _is_in_one(at, boxes) and not Array(corners_m.get(way, PackedFloat32Array())).any(func(corner: float) -> bool: return absf(corner - metres) < OFF_CORNER_M):
				sites.append(_site(at, way, metres, false))
	return sites

func _site(at: Vector2, way: int, metres: float, is_corner: bool) -> Site:
	var site := Site.new()
	site.at = at
	site.way = way
	site.m = metres
	site.height = _height_of_way(way, metres)
	site.is_corner = is_corner
	return site

## A site as a place of Walk: the number of its line there, and the metres along it.
func _walked(site: Site) -> Vector2:
	return Vector2(way_road[site.way] if way_road[site.way] != NONE else map.roads.roads.size() + way_street[site.way], way_m[site.way] + site.m)

## How far it is from place to place along everything there is, for cars or for feet: the roads of a map, and after
## them the streets of a layer, its paths and steps among them. So the way that a car has is never shorter. A place is
## the number of a line and the metres along it. MapGraph holds the other search for a shortest way: that one is over
## the roads alone, by the time a car takes, and gives the way itself.
class Walk:
	var _streets: MapStreets
	var _line_of := {}         # the id of a road -> its line; the streets come after the roads
	var _streets_taken := 0
	var _joins_taken := 0
	var _joins_m: Array[PackedFloat32Array] = []    # of each line, the metres along it to each of its joins, in order
	var _joins_on: Array[PackedInt32Array] = []     # and which joins those are
	var _next: Array[PackedInt32Array] = []         # of each join, those it can be left for along a line
	var _next_m: Array[PackedFloat32Array] = []     # and how far each of them is

	func _init(roads: MapRoads, streets: MapStreets) -> void:
		_streets = streets
		for road in roads.roads:
			_line_of[road.id] = _line_of.size()
			_add_line()
		for junction in roads.junctions:
			_add_join(_line_of[junction.a.id], junction.a_m, _line_of[junction.b.id], junction.b_m)
		take_new()

	## Takes the streets and the joins that the layer has got since.
	func take_new() -> void:
		for i in range(_streets_taken, _streets.streets.size()):
			_add_line()
		_streets_taken = _streets.streets.size()
		for i in range(_joins_taken, _streets.joins.size()):
			var join := _streets.joins[i]
			_add_join(_line_of.size() + join.street, join.street_m,
				_line_of[join.with_road] if join.with_road != &"" else _line_of.size() + join.with_street, join.with_m)
		_joins_taken = _streets.joins.size()

	func _add_line() -> void:
		_joins_m.append(PackedFloat32Array())
		_joins_on.append(PackedInt32Array())

	## Two joins with a third between them on their line stay next to each other: that is as far as by the third.
	func _add_join(a: int, a_m: float, b: int, b_m: float) -> void:
		var join := _next.size()
		_next.append(PackedInt32Array())
		_next_m.append(PackedFloat32Array())
		for place: Vector2 in [Vector2(a, a_m), Vector2(b, b_m)]:
			for beside: Vector2 in _beside(place):
				_next[join].append(int(beside.x))
				_next_m[join].append(beside.y)
				_next[int(beside.x)].append(join)
				_next_m[int(beside.x)].append(beside.y)
			var k := _joins_m[int(place.x)].bsearch(place.y)
			_joins_m[int(place.x)].insert(k, place.y)
			_joins_on[int(place.x)].insert(k, join)

	## The joins on either side of a place on its line, each with the metres to it.
	func _beside(place: Vector2) -> Array[Vector2]:
		var found: Array[Vector2] = []
		var its_m := _joins_m[int(place.x)]
		var k := its_m.bsearch(place.y)
		for i in range(maxi(k - 1, 0), mini(k + 1, its_m.size())):
			found.append(Vector2(_joins_on[int(place.x)][i], absf(its_m[i] - place.y)))
		return found

	## The metres from one place to each of others on other lines, by the shortest way. ROUND_MOST_M where there is no
	## way, or it is longer than that.
	func round_m(from: Vector2, to: Array[Vector2]) -> PackedFloat32Array:
		var goals := {}
		for place in to:
			for beside in _beside(place):
				goals[int(beside.x)] = true
		var least_m := {}    # a join -> the metres to it, as far as is known
		var waiting := PackedInt32Array()
		for beside in _beside(from):
			if not least_m.has(int(beside.x)):
				waiting.append(int(beside.x))
			least_m[int(beside.x)] = minf(beside.y, least_m.get(int(beside.x), INF))
		# Dijkstra's method. A join that is taken out of `waiting` never comes back into it.
		while not waiting.is_empty() and not goals.is_empty():
			var first := 0
			for i in range(1, waiting.size()):
				if least_m[waiting[i]] < least_m[waiting[first]]:
					first = i
			var join := waiting[first]
			waiting[first] = waiting[waiting.size() - 1]
			waiting.resize(waiting.size() - 1)
			var here: float = least_m[join]
			if here > ROUND_MOST_M:
				break
			goals.erase(join)
			for i in _next[join].size():
				var other := _next[join][i]
				if here + _next_m[join][i] < least_m.get(other, INF):
					if not least_m.has(other):
						waiting.append(other)
					least_m[other] = here + _next_m[join][i]
		var out := PackedFloat32Array()
		for place in to:
			var least := ROUND_MOST_M
			for beside in _beside(place):
				least = minf(least, least_m.get(int(beside.x), INF) + beside.y)
			out.append(least)
		return out

## Files a flight and its joins.
func _file_steps(line: PackedVector2Array, id: StringName, its_name: String, where: StringName) -> void:
	var steps := _steps_on(line)
	steps.id = id
	steps.name = its_name
	steps.area = where
	var index := out.streets.size()
	out.streets.append(steps)
	for at_start: bool in [true, false]:
		_join_end(index, 0.0 if at_start else MapGeo.polyline_length(steps.line), line[0] if at_start else line[line.size() - 1])
	_add_way(steps.line, NONE, index, 0.0)

## A flight on a line, with its heights: between its ends it lies on the ground.
func _steps_on(line: PackedVector2Array) -> MapStreets.Street:
	var steps := MapStreets.Street.new()
	steps.kind = &"steps"
	# A point of the flight that lies on the one before it, or on its end, is no landing: the flight has its ends
	# and the points between that are MapStreets.POINTS_APART_M from both neighbours.
	var ends := line
	line = PackedVector2Array([ends[0]])
	for i in range(1, ends.size() - 1):
		if ends[i].distance_to(line[line.size() - 1]) >= MapStreets.POINTS_APART_M and ends[i].distance_to(ends[ends.size() - 1]) >= MapStreets.POINTS_APART_M:
			line.append(ends[i])
	line.append(ends[ends.size() - 1])
	for i in range(1, line.size()):
		var treads := maxi(ceili(line[i - 1].distance_to(line[i]) / TREAD_M), 1)
		for k in treads:
			steps.line.append(line[i - 1].lerp(line[i], float(k) / treads))
	steps.line.append(line[line.size() - 1])
	var length := MapGeo.polyline_length(steps.line)
	var first_off := _height_there(line[0]) - map.heights.height_at(line[0])
	var last_off := _height_there(line[line.size() - 1]) - map.heights.height_at(line[line.size() - 1])
	var fade := minf(FADE_M, length / 2.0)
	var walked := 0.0
	for i in steps.line.size():
		walked += steps.line[i - 1].distance_to(steps.line[i]) if i > 0 else 0.0
		steps.heights.append(map.heights.height_at(steps.line[i]) + first_off * maxf(1.0 - walked / fade, 0.0) + last_off * maxf(1.0 - (length - walked) / fade, 0.0))
	return steps

## The joins of a street at one of its ends: one with a road that lies there, and one with each street.
func _join_end(street: int, street_m: float, at: Vector2) -> void:
	var there := {}    # each line there -> metres along it
	for stretch in ways.near(Rect2(at, Vector2.ZERO).grow(MapStreets.TOUCH_M)):
		var on := Geometry2D.get_closest_point_to_segment(at, ways.from[stretch], ways.to[stretch])
		if at.distance_to(on) <= MapStreets.TOUCH_M and not there.has(ways.line_of[stretch]):
			there[ways.line_of[stretch]] = ways.starts_m[stretch] + ways.from[stretch].distance_to(on)
	var has_road := false
	for way: int in there:
		if way_street[way] != NONE:
			_join(way_street[way], there[way], &"", street, street_m)
		elif not has_road:
			has_road = true
			_join(street, street_m, map.roads.roads[way_road[way]].id, NONE, way_m[way] + there[way])
