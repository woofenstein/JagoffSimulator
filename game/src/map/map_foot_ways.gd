class_name MapFootWays
extends MapStreetMaking
## What a built map's layer of side streets has for feet and bikes: the drives of Schenley Park, the paths of the
## parks that ask for them, and the city steps. It comes after the side streets and only adds to them: to it they are
## as fixed as the roads, in their lines and their heights, and what meets them takes the height they have there.
##
## The drives are pins and are fitted as pins are. The paths are laid by MapStreets.lay(), slantwise where the ground
## is steep. Then drives and paths get their joins and heights as side streets do, in the work of MapStreetMaking.
## The steps come last. They are not laid on a slope but lie on the ground, so they need none of that work.

## A path rises no more than this between two joins, in metres to the hundred.
const PATH_PCT := 15.0
## How hard the hillside pulls at a path: harder than at a street.
const HILL_WEIGHT := 3.0
## A path may end free in the woods so many times in one park, and only this far from every line that a walker could
## step to: a road, a street, a drive, a path or a trail. A parkway is none.
const FREE_ENDS := 2
const FREE_FROM_LINES_M := 25.0
## A path from a road or a street back to the same one goes farther from it than this, or it only cuts a corner.
const CORNER_M := 20.0
## The end of a drive or of a flight of steps is carried on to a street or a road no farther than this from it.
const REACH_M := 40.0
## Steps do not lie nearer than this to a street or a road for more than so many metres on end.
const STEPS_APART_M := 12.0
const STEPS_BESIDE_FOR_M := 20.0
## A flight of the reference table that rises less than this on the map, in metres to the hundred, is no steps.
const LEAST_CENSUS_PCT := 10.0
## A block that was left out for its slope becomes steps when its rise and its length are in these limits: the
## steepest first, so many in an area.
const MADE_PCT := Vector2(25.0, 100.0)
const MADE_M := Vector2(30.0, 100.0)
const MADE_IN_AREA := 3
## Steps have a height this often along them, that of the ground. What the street they join is above the ground or
## below it, they make up over so many metres from their end.
const TREAD_M := 5.0
const FADE_M := 15.0
## A path or a drive may pass under a bridge where the deck is this far above the ground. A walker needs less: the rest
## is for the depth of the deck, which the map does not draw. The places are looked at this far apart.
const HIGH_DECK_M := 5.0
const DECK_STEP_M := 2.0
## What a note calls a street of the pattern, which has no name.
const UNNAMED := "a side street"
## A flight left out is said to lie by a street or a road of a name that is no farther from its middle than this.
const BY_REACH_M := 200.0

## How many streets there were before: the lines of the net that are roads are those of the map, and after them these.
var streets_before := 0
## The roads and earlier streets at each node, each as [its line in the net, metres along that line].
var held: Dictionary = {}
## The boxes of the parks with paths, with the ground about them that is looked at. Without any, all the map is.
var near: Array[Rect2] = []
## For each drive that was fitted, by its id: what was done to it, and why blocks of it were left out; and whether a
## stretch or a block of it is gone.
var drive_notes: Dictionary = {}
var drive_is_cut: Dictionary = {}
## Whether this work may pass under a high bridge: paths and drives may, and steps, which lie on their own real line, do not.
var goes_under: bool
## The trails, where they are in no tunnel: a walker could step from the end of a path to one.
var trails := Net.new()

## With `under_bridges` what it lays may pass under a high bridge of a street: see `goes_under`.
func _init(of: BuiltMap, into: MapStreets, under_bridges: bool = false) -> void:
	super(null, into)
	map = of
	goes_under = under_bridges
	field = MapStreetField.new()
	if map == null:
		return
	field.heights = map.heights
	field.hill_weight = HILL_WEIGHT
	for built in map.roads.roads:
		if not MapStreetField.NOT_FOLLOWED.has(built.kind):
			field.add_road(built.line)

func run() -> void:
	_run_drives()
	MapFootWays.new(map, out, true)._run_paths()
	_lay_steps()

func _run_paths() -> void:
	_take_all()
	_lay_paths()
	_join_up()

## The roads, the streets there are by now, and what to keep out of, as far as they come near a park with paths.
func _take_all() -> void:
	streets_before = out.streets.size()
	for ground in map.data.grounds:
		if ground.has("paths_m"):
			near.append(_box_of(map.grounds_game[ground["id"]]).grow(MapStreetLaying.KNOWN_M))
	_take_roads()
	for i in streets_before:
		if not _is_near(out.streets[i].line):
			continue
		var index := _add(out.streets[i].line, ROAD, &"")
		road[index] = map.roads.roads.size() + i
		pin_name[index] = out.streets[i].name if out.streets[i].name != "" else UNNAMED
		beside.add(out.streets[i].line)
		beside_name.append(pin_name[index])
	_take_grounds()

## Finds where what was laid meets all the rest, gives it its heights, leaves out what cannot be, and files it.
func _join_up() -> void:
	_cut_by_parkways()
	_find_nodes()
	_find_stops()
	while true:
		_find_blocks()
		if _drop_loose_and_stubs() or _drop_cut_short() or _drop_cut_corners():
			continue
		_set_heights()
		if not _drop_steep() and not _drop_free_ends():
			break
	_file()

func _is_near(line: PackedVector2Array) -> bool:
	var its_box := _box_of(line)
	return near.any(func(park: Rect2) -> bool: return park.intersects(its_box))

func _take_road(index: int, from_m: float, to_m: float, is_kept_out: bool, is_on_ground: bool = true) -> void:
	var built := map.roads.roads[index]
	if near.is_empty() or _is_near(built.line):
		if goes_under and not is_on_ground and not MapStreetField.NOT_FOLLOWED.has(built.kind):
			beside.add(built.piece(from_m, to_m))    # under it, not along under it
			beside_name.append(_road_name(map.data.roads[index]))
			for low in _low_parts(built, from_m, to_m):
				_keep_out(built.piece(low.x, low.y))
			return
		super(index, from_m, to_m, is_kept_out, is_on_ground)
		if built.kind == &"trail":
			trails.add(built.piece(from_m, to_m))

## The parts of a bridge, from x to y metres along its road, where the deck is less than HIGH_DECK_M above the ground:
## by its ends, where nobody could pass under it. Under the rest the ground is open. The bridges of parkways, ramps
## and trails are not asked about: they are kept out of whole.
func _low_parts(built: MapRoads.Road, from_m: float, to_m: float) -> Array[Vector2]:
	var parts: Array[Vector2] = []
	var count := maxi(ceili((to_m - from_m) / DECK_STEP_M), 1)
	for i in count:
		var part := Vector2(lerpf(from_m, to_m, float(i) / count), lerpf(from_m, to_m, float(i + 1) / count))
		var is_low := map.heights == null
		for metres: float in [part.x, part.y]:
			is_low = is_low or map.roads.height_at(built.id, metres) - map.heights.height_at(built.at(metres)) < HIGH_DECK_M
		if not is_low:
			continue
		if not parts.is_empty() and parts[parts.size() - 1].y == part.x:
			parts[parts.size() - 1].y = part.y
		else:
			parts.append(part)
	return parts

func _keep_out(line: PackedVector2Array) -> void:
	if near.is_empty() or _is_near(line):
		super(line)

## The parks with paths are open to this work. What else MapStreetMaking keeps out of, it keeps out of too.
func _take_grounds() -> void:
	for bank in map.banks_game:
		_keep_out(bank)
	for ground in map.data.grounds:
		if not ground.has("paths_m"):
			_keep_out(_ring_of(ground["id"]))
	for landmark in map.data.landmarks:
		_keep_out(MapGroundChecks.footprint(map.landmarks_game[landmark["id"]], landmark["footprint_m"], landmark["bearing_deg"]))

func _ring_of(ground: StringName) -> PackedVector2Array:
	var ring: PackedVector2Array = map.grounds_game[ground].duplicate()
	if ring[0] != ring[ring.size() - 1]:
		ring.append(ring[0])
	return ring

# --- Drives and paths ---

## The drives of the reference table that lie in a ground of the map, in the form of _pins_as_one().
func _drive_pins() -> Array[Dictionary]:
	var ground_of := {}    # a row of the table -> the ground drawn from it
	for ground in map.data.grounds:
		ground_of[ground["ref"]] = ground["id"]
	var pins: Array[Dictionary] = []
	for pin in map.ref.pins():
		if pin["kind"] == &"drive" and ground_of.has(pin["of"]):
			pins.append({"id": pin["id"], "name": pin["name"], "area": ground_of[pin["of"]], "line": map.warp.line_to_game(pin["line"])})
	return pins

## Lays the drives. On this map they lie closer together than two streets may, and the one that is laid later gives
## way, so it matters which comes first. From the order of the table, two neighbors in it that come near each other
## change places where that gives more metres of all of them together, for as long as any two do.
func _run_drives() -> void:
	var order := _drive_pins()
	if order.is_empty():
		return
	var best := _tried(order)
	var i := 1
	while i < order.size():
		if _box_of(order[i - 1]["line"]).grow(MapStreets.PIN_APART_M + MapStreets.PIN_MOVE_M).intersects(_box_of(order[i]["line"])):
			var other := order.duplicate()
			other.insert(i - 1, other.pop_at(i))
			var work := _tried(other)
			if work._new_metres() > best._new_metres() + MapStreets.SAME_JOIN_M:
				best = work
				order = other
				i = 0
		i += 1
	var best_m := {}    # the id of a drive -> the metres of it that are laid
	for street in best.out.streets.slice(best.streets_before):
		best_m[_pin_of(street.id)] = best_m.get(_pin_of(street.id), 0.0) + MapGeo.polyline_length(street.line)
	out.streets = best.out.streets
	out.joins.append_array(best.out.joins)
	for pin in _drive_pins():
		var notes: PackedStringArray = best.drive_notes[pin["id"]]
		var table := MapGeo.polyline_length(pin["line"])
		var entry := {"id": pin["id"], "name": pin["name"], "area": &"", "ground": pin["area"]}
		if not best_m.has(pin["id"]):
			entry.merge({"what": &"drive", "why": ", ".join(notes)})
			out.left_out.append(entry)
			continue
		var is_cut: bool = best.drive_is_cut[pin["id"]]
		var is_part: bool = is_cut or best_m[pin["id"]] < table - MapStreets.PIN_SHORT_M
		if is_part:
			if not is_cut:
				notes.append(SHORT_ENDS % TAIL_M)
			if roundi(minf(best_m[pin["id"]], table)) < roundi(table):    # nothing of metres when none is missing
				notes.append(LAID_M % [minf(best_m[pin["id"]], table), table])
		if not notes.is_empty():
			entry.merge({"what": ", ".join(notes), "is_part": is_part})
			out.changed.append(entry)

## The drives laid in one order, on a layer of their own that has the streets of this one.
func _tried(order: Array[Dictionary]) -> MapFootWays:
	var layer := MapStreets.new()
	layer.streets.assign(out.streets)
	var work := MapFootWays.new(map, layer, true)
	work._take_all()
	work._lay_drives(order)
	work._join_up()
	return work

## The metres of the streets that this work added.
func _new_metres() -> float:
	var metres := 0.0
	for street in out.streets.slice(streets_before):
		metres += MapGeo.polyline_length(street.line)
	return metres

## The pin that a street is laid from, whose id it has, with a number after it from its second piece on.
static func _pin_of(street: StringName) -> StringName:
	return StringName(":".join(String(street).split(":").slice(0, 2)))

func _lay_drives(pins: Array[Dictionary]) -> void:
	_know_joins()
	for pin in pins:
		var notes := PackedStringArray()
		var line := _drive(pin["line"], pin["name"], pin["area"], notes)
		if not line.is_empty():
			pin_id[net.lines.size() - 1] = pin["id"]
		drive_notes[pin["id"]] = notes
		drive_is_cut[pin["id"]] = is_last_in_part

## Fits a drive as a pin is fitted, with each end that would meet nothing carried on to the nearest line within
## REACH_M where that can be: the way with the most ends on a line, and of those the longest. `is_last_in_part` then
## says whether a part was cut off it.
func _drive(line: PackedVector2Array, its_name: String, where: StringName, notes: PackedStringArray) -> PackedVector2Array:
	own_name = its_name
	var best := PackedVector2Array()
	var best_notes := PackedStringArray()
	var best_ends := -1
	var best_in_part := false
	var beyond: Array[Dictionary] = [net.nearest(line[0], REACH_M), net.nearest(line[line.size() - 1], REACH_M)]
	for place in beyond:
		if not place.is_empty() and place["m"] <= MapStreets.TOUCH_M:
			place.clear()
	for carried in 4:    # its first end carried on or not, and its last
		if (carried & 1 and beyond[0].is_empty()) or (carried & 2 and beyond[1].is_empty()):
			continue
		var tried := line.duplicate()
		if carried & 1:
			tried.insert(0, beyond[0]["at"])
		if carried & 2:
			tried.append(beyond[1]["at"])
		var its_notes := PackedStringArray()
		is_last_in_part = false
		tried = _fitted(tried, its_notes)
		if tried.is_empty():
			best_notes = its_notes if best.is_empty() else best_notes
			continue
		var ends := 0
		for tip: Vector2 in [tried[0], tried[tried.size() - 1]]:
			ends += 0 if net.nearest(tip, MapStreets.TOUCH_M).is_empty() else 1
		if ends > best_ends or (ends == best_ends and MapGeo.polyline_length(tried) > MapGeo.polyline_length(best)):
			best = tried
			best_ends = ends
			best_notes = its_notes
			best_in_part = is_last_in_part
	is_last_in_part = best_in_part
	notes.append_array(best_notes)
	if best.is_empty():
		return best
	var index := _add(best, PIN, where)
	pin_name[index] = its_name
	beside.add(best)
	beside_name.append(its_name)
	for crossing in _crossings(best, index):
		joins_on[index].append(crossing["own_m"])
		joins_on[crossing["line"]].append(crossing["line_m"])
	return best

func _lay_paths() -> void:
	for entry in map.data.grounds:
		if not entry.has("paths_m"):
			continue
		var ground := MapStreets.Ground.new()
		ground.outlines = [_ring_of(entry["id"])]
		var known := _box_of(ground.outlines[0]).grow(MapStreetLaying.KNOWN_M)
		for i in net.lines.size():
			if box[i].intersects(known) and _comes_into(net.lines[i], known):
				ground.seeds.append(net.lines[i])
		for i in keep_out.size():
			if keep_out_box[i].intersects(known):
				ground.keep_out.append(keep_out[i])
		ground.block = Vector2.ONE * float(entry["paths_m"])
		ground.field = field
		ground.most_pct = PATH_PCT
		ground.slants = true
		for line in MapStreets.lay(ground):
			_add(line, LAID, entry["id"])

## A path or a drive is of the park it was laid for, and of no area.
func _put_in(street: MapStreets.Street, where: StringName) -> void:
	street.ground = where

func _kind_of(line: int) -> StringName:
	return &"local" if kind[line] == PIN else &"path"

func _cap(block: int) -> float:
	return PATH_PCT if kind[block_line[block]] == LAID else super(block)

func _meet(node: int, line: int, metres: float) -> void:
	super(node, line, metres)
	if kind[line] == ROAD:
		var here: Array = held.get_or_add(node, [])
		if not here.any(func(other: Array) -> bool: return other[0] == line):
			here.append([line, metres])

func _road_height(node: int) -> float:
	var here: Array = held[node][0]
	return _height_of_line(here[0], here[1])

## The height of a road or an earlier street of the net at a place along its line.
func _height_of_line(line: int, metres: float) -> float:
	if road[line] < map.roads.roads.size():
		return map.roads.height_at(map.roads.roads[road[line]].id, road_m[line] + metres)
	return height_on(out.streets[road[line] - map.roads.roads.size()], metres)

static func height_on(street: MapStreets.Street, metres: float) -> float:
	var walked := 0.0
	for i in range(1, street.line.size()):
		var step := street.line[i - 1].distance_to(street.line[i])
		if walked + step >= metres and step > 0.0:
			return lerpf(street.heights[i - 1], street.heights[i], clampf((metres - walked) / step, 0.0, 1.0))
		walked += step
	return street.heights[street.heights.size() - 1]

## One join with a road, though several may meet there, and one with each earlier street.
func _join_road(street: int, street_m: float, node: int) -> void:
	var has_road := false
	for here: Array in held[node]:
		var its: int = road[here[0]]
		if its >= map.roads.roads.size():
			_join(its - map.roads.roads.size(), here[1], &"", street, street_m)
		elif not has_road:
			has_road = true
			_join(street, street_m, map.roads.roads[its].id, NONE, road_m[here[0]] + here[1])

## What is left out of a path is not told of; of a drive it is.
func _leave_out(block: int, reason: String, _pct: float = -1.0) -> void:
	var line := block_line[block]
	for k in range(block_from[block], block_to[block]):
		alive[line][k] = 0
	if kind[line] == PIN:
		drive_is_cut[pin_id[line]] = true
		drive_notes[pin_id[line]].append("%.0f m of it left out: %s" % [_length(block), reason])

## Leaves out the paths that leave a road or a street, stay by it and come back to it. Says whether it left out any.
func _drop_cut_corners() -> bool:
	var dropped := false
	for block in block_line.size():
		var line := block_line[block]
		if kind[line] != LAID or not held.has(_first(block)) or not held.has(_last(block)):
			continue
		for here: Array in held[_first(block)]:
			if not held[_last(block)].any(func(there: Array) -> bool: return there[0] == here[0]):
				continue
			var farthest := 0.0
			var metres := stop_m[line][block_from[block]]
			while metres < stop_m[line][block_to[block]]:
				farthest = maxf(farthest, _apart_from(here[0], _place(line, metres)))
				metres += TREAD_M
			if farthest < CORNER_M:
				_leave_out(block, "")
				dropped = true
				break
	return dropped

func _apart_from(line: int, at: Vector2) -> float:
	var least := INF
	for i in range(1, net.lines[line].size()):
		least = minf(least, at.distance_to(Geometry2D.get_closest_point_to_segment(at, net.lines[line][i - 1], net.lines[line][i])))
	return least

## Leaves out the paths that end free where they may not: by another line, or as more than FREE_ENDS in one park,
## where the longest stay. Says whether it left out any.
func _drop_free_ends() -> bool:
	var tails := {}    # ground -> the blocks of its paths that end free
	var dropped := false
	for block in block_line.size():
		if kind[block_line[block]] != LAID:
			continue
		for node: int in [_first(block), _last(block)]:
			if is_join[node] == 1:
				continue
			if _is_by_a_line(node, block):
				_leave_out(block, "free end by a line")
				dropped = true
			else:
				tails.get_or_add(area[block_line[block]], []).append(block)
			break
	if dropped:
		return true
	for ground: StringName in tails:
		var ends: Array = tails[ground]
		ends.sort_custom(func(a: int, b: int) -> bool: return _length(a) > _length(b))
		for block: int in ends.slice(FREE_ENDS):
			_leave_out(block, "more than two free ends")
			dropped = true
	return dropped

## Whether another line that a walker could step to, or another part of its own, is within FREE_FROM_LINES_M of the free
## end of a block.
func _is_by_a_line(node: int, block: int) -> bool:
	var at := node_at[node]
	if not trails.nearest(at, FREE_FROM_LINES_M).is_empty():
		return true
	for stretch in net.near(Rect2(at, Vector2.ZERO).grow(FREE_FROM_LINES_M)):
		var line := net.line_of[stretch]
		var on := Geometry2D.get_closest_point_to_segment(at, net.from[stretch], net.to[stretch])
		if at.distance_to(on) >= FREE_FROM_LINES_M:
			continue
		if kind[line] == ROAD:
			return true
		var metres := net.starts_m[stretch] + net.from[stretch].distance_to(on)
		# The metres of a line's own end come out a hair off those of its last stop, which are kept in fewer digits.
		if line == block_line[block] and metres >= stop_m[line][block_from[block]] - MapStreets.TOUCH_M and metres <= stop_m[line][block_to[block]] + MapStreets.TOUCH_M:
			continue
		var k := clampi(stop_m[line].bsearch(metres) - 1, 0, alive[line].size() - 1)
		if alive[line][k] == 1:
			return true
	return false

## The drives are told of in _run_drives().
func _settle_pins(_streets_of: Dictionary) -> void:
	pass

## A drive that was cut for a parkway says so with its other notes, and is laid in part.
func _tell_cut(id: StringName, _its_name: String, _where: StringName, note: String) -> void:
	if drive_notes.has(id):
		drive_notes[id].append(note)
		drive_is_cut[id] = true

## A drive that was eased says so with its other notes, and is as much laid as it was.
func _tell_eased(id: StringName, _its_name: String, _where: StringName, note: String) -> void:
	if drive_notes.has(id):
		drive_notes[id].append(note)

# --- The city steps ---

## The streets and roads that steps may join, and what is laid for feet, which they may not cross: in one net.
## For each line whether it is a way that a car may use, its road or its street, and where on the road it starts.
var ways := Net.new()
var way_road := PackedInt32Array()      # or NONE
var way_street := PackedInt32Array()    # or NONE
var way_m := PackedFloat32Array()

func _lay_steps() -> void:
	_take_roads()
	_take_grounds()
	for ground in map.data.grounds:
		if ground.has("paths_m"):
			_keep_out(_ring_of(ground["id"]))
	for i in net.lines.size():
		_add_way(net.lines[i], road[i], NONE, road_m[i])
	for i in out.streets.size():
		_add_way(out.streets[i].line, NONE, i, 0.0)
	_lay_census_steps()
	_make_steps()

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
## of one within REACH_M with nothing between. Where both ends come to the same one so, one of them goes to the next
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
		var its_name := _way_name(shared[0]).replace(UNNAMED, "one side street")
		if others == Others.NONE_NEAR:
			why = "both its ends come to %s, and no other street or road is within %.0f m of either" % [its_name, REACH_M]
		elif others == Others.AT_ITS_JUNCTIONS:
			why = "both its ends come to %s, and any other street or road within %.0f m of either is nearest where it meets that one" % [its_name, REACH_M]
		else:
			why = "both its ends come to %s, and no straight way that crosses nothing leads to another street or road within %.0f m of either" % [its_name, REACH_M]
	return best

## Why an end of a flight reached no street or road when _with_end() last failed: none is near but those it may not
## take, or each that is near is nearest where it meets one of those, or something lies between.
enum Others { NONE_NEAR, AT_ITS_JUNCTIONS, BARRED }
var not_reached := Others.NONE_NEAR

## A flight with one end on a street or a road that is none of `but_not`, or empty with `why` and `not_reached` set.
func _with_end(line: PackedVector2Array, at_start: bool, but_not: Array[int] = []) -> PackedVector2Array:
	line = line.duplicate()
	var tip := line[0] if at_start else line[line.size() - 1]
	var nearest := {}    # each line within reach -> its nearest place
	for stretch in ways.near(Rect2(tip, Vector2.ZERO).grow(REACH_M)):
		var way := ways.line_of[stretch]
		var on := Geometry2D.get_closest_point_to_segment(tip, ways.from[stretch], ways.to[stretch])
		if not _is_for_feet(way) and not but_not.has(way) and tip.distance_to(on) <= REACH_M \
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
		REACH_M, _wind(tip - (line[line.size() - 1] if at_start else line[0]))]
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
	return street.name if street.name != "" else {&"local": UNNAMED, &"steps": "other steps", &"path": "a path"}[street.kind]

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
	if way_road[on["line"]] != NONE:
		return map.roads.height_at(map.roads.roads[way_road[on["line"]]].id, way_m[on["line"]] + on["line_m"])
	return height_on(out.streets[way_street[on["line"]]], on["line_m"])

## The rise of a flight from end to end, in metres to the hundred.
func _rise_pct(line: PackedVector2Array) -> float:
	return absf(_height_there(line[0]) - _height_there(line[line.size() - 1])) / MapGeo.polyline_length(line) * 100.0

## Turns blocks that were left out for their slope into steps: MADE_IN_AREA in an area at the most, the steepest first.
func _make_steps() -> void:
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
	var made := {}    # an area -> how many it has
	for entry in blocks:
		var count: int = made.get(entry["area"], 0)
		if count < MADE_IN_AREA and _may_lie(entry["line"]):
			entry["steps"] = StringName("steps:%s:%d" % [entry["area"], count])
			made[entry["area"]] = count + 1
			_file_steps(entry["line"], entry["steps"], entry["name"], entry["area"])

## Files a flight and its joins. Between its ends it lies on the ground.
func _file_steps(line: PackedVector2Array, id: StringName, its_name: String, where: StringName) -> void:
	var steps := MapStreets.Street.new()
	steps.id = id
	steps.kind = &"steps"
	steps.name = its_name
	steps.area = where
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
	var index := out.streets.size()
	out.streets.append(steps)
	for at_start: bool in [true, false]:
		_join_end(index, 0.0 if at_start else length, line[0] if at_start else line[line.size() - 1])
	_add_way(steps.line, NONE, index, 0.0)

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

# --- What there is ---

## The paths and drives of one ground, as {paths_m, drives_m, pieces, meetings, free_ends}: the metres of each, in how
## many pieces the paths are, in how many places they meet a road, a street or a drive, and how many of their ends
## meet nothing.
static func of_park(built: BuiltMap, ground: StringName) -> Dictionary:
	var layer := built.streets
	var paths_m := 0.0
	var drives_m := 0.0
	var piece := {}    # each path -> the first path of its piece
	var length := {}
	for i in layer.streets.size():
		var street := layer.streets[i]
		if street.ground != ground:
			continue
		if street.kind == &"path":
			piece[i] = i
			length[i] = MapGeo.polyline_length(street.line)
			paths_m += length[i]
		else:    # a drive: nothing else is of a park
			drives_m += MapGeo.polyline_length(street.line)
	var places := PackedVector2Array()
	var joined := {}    # [a path, whether it is its start] of each end that has a join
	for join in layer.joins:
		for here: Array in [[join.street, join.street_m], [join.with_street, join.with_m]]:
			if piece.has(here[0]):
				if here[1] <= MapStreets.SAME_JOIN_M:
					joined[[here[0], true]] = true
				if here[1] >= length[here[0]] - MapStreets.SAME_JOIN_M:
					joined[[here[0], false]] = true
		if piece.has(join.street) and piece.has(join.with_street):
			var was: int = piece[join.with_street]
			for path: int in piece:
				if piece[path] == was:
					piece[path] = piece[join.street]
		elif piece.has(join.street) or piece.has(join.with_street):
			var at := MapStreets.place_on(layer.streets[join.street].line, join.street_m)
			if not Array(places).any(func(other: Vector2) -> bool: return other.distance_to(at) <= 2.0 * MapStreets.SAME_JOIN_M):
				places.append(at)
	var pieces := {}
	for path: int in piece:
		pieces[piece[path]] = true
	return {"paths_m": paths_m, "drives_m": drives_m, "pieces": pieces.size(), "meetings": places.size(), "free_ends": 2 * piece.size() - joined.size()}
