class_name MapStreetMaking
extends MapStreetHeights
## The work of one MapStreets.make(): the side streets of a built map, laid, joined and given their heights. What is
## there already is taken, the pins and the pattern are laid, and what lies too near a parkway is cut out. Where the
## lines then meet, the blocks between and their heights are the work of MapStreetHeights, which this extends. Last,
## the streets and their joins are filed.

## A pin's end that is nearer than this to the last line it crosses is cut back to that line.
const TAIL_M := MapStreetLaying.FREE_END_M + MapStreetLaying.SPARE_M
## Where a pin is near no more of another line than this, a jog of a few metres in a line that it crosses, the
## room for measuring is not asked for, nor the 40 m that a pin keeps where it can: it runs beside the jog only
## by the rule of every street, NEAR_M for more than MapStreets.PIN_BESIDE_FOR_M.
const JOG_M := 10.0
## The note of a pin that keeps the lesser distance from a line: one that is within MapStreets.PIN_APART_M of it
## for more than MapStreets.PIN_BESIDE_FOR_M as it lies in the end, as the rule has it. Two such lines are both
## named, with "and" between them.
const KEEPS_30 := "it keeps %.0f m from %s, not %.0f m"
## The note of a pin that the map file keeps beside a line it is nearer to than that.
const KEPT_BESIDE := "it is kept by hand beside %s, nearer than %.0f m"
## The notes that say how many metres of a pin are not laid, and are not cuts: what lies where no street may be,
## and what lies along the road of its name.
const BEYOND := "%.0f m of it lie in or beyond the water, a ground, a parkway or a trail and are not laid"
## The note of a pin of which a part was cut off for lying nearer a parkway or a ramp than a street may: the metres
## cut, how far it has to keep, and from what.
const BY_PARKWAY := "%.0f m of it lie within %.0f m of %s and are not laid"
## What is said of a pin that still runs nearer a bike trail than a street may, moved as far from it as a pin may
## be: for how many metres, how near it comes, and to which trail.
const BY_TRAIL := "for %.0f m it keeps %.0f m from %s, not %.0f m"
## What is said of a pin whose street had a hook taken out of it when it was filed.
const HOOK_CUT := "a hook of %.0f m is cut off its end, which meets nothing"
const EASED := "eased where it turned too sharply for a street, it lies up to %.0f m from where it was laid"
## A street that was eased by less than this is not said to have been.
const EASED_TOLD_M := 1.0
## What is cut for that ends this far outside the distance to keep, so that rounding leaves it outside.
const CLEAR_SPARE_M := 0.1
const ALONG := "%.0f m of it lie along the road of its name and are not laid again"
## What is said of a pin of which a part was cut off: the metres it is shorter by for that, and the line it ran beside.
const CUT_BESIDE := "%.0f m cut off where it runs beside %s"
## The note of a pin laid in part: the metres of its streets as they lie in the end, and of its line in the table. A
## pin bent at its ends may come out a little longer than its line: it says no more than the line has.
const LAID_M := "%.0f m of its %.0f m laid"
## The reason of a pin that is short at its ends and of which nothing was cut: see _with_ends().
const SHORT_ENDS := "an end that would lie less than %.0f m past the last line it meets stops at that line"
## A pin's end that meets nothing is carried on to a line this near straight ahead of it.
const AHEAD_M := MapStreetLaying.SHORT_OF_M + MapStreetLaying.SPARE_M

## What no street may enter or cross: the water, the grounds, the landmarks, the parkways, ramps
## and trails where they are in no tunnel, and the bridges of the other roads. Each with the box it lies in.
var keep_out: Array[PackedVector2Array] = []
var keep_out_box: Array[Rect2] = []
var fences := Net.new()               # the open lines among them
var rings: Array[MapGeo.Ring] = []    # the closed rings among them
## The parkways and ramps where they are on the ground, on no bridge and in no tunnel: each with how far a street
## keeps from its centre line, MapStreets.clear_of(), and with its name. `parkway_reach` is the most of those.
var parkways := Net.new()
var parkway_clear := PackedFloat32Array()
var parkway_name := PackedStringArray()
var parkway_reach := 0.0
## The bike trails that no pin runs beside (see MapStreets.BIKE_TRAILS), and the name of each.
var bike_trails := Net.new()
var bike_trail_name := PackedStringArray()
## The lines of the net of which an end was cut off for a parkway: 1 for its start, 2 for its end, 3 for both.
var cut_ends: Dictionary = {}
## The box that each line of the net lies in.
var box: Array[Rect2] = []
## The roads a pin may not run beside, parkways among them, and the pins laid before it, each with its name.
var beside := Net.new()
var beside_name := PackedStringArray()
## While the pins are laid: for each line of the net, the metres along it to the junctions it has, and why the
## pin last looked at cannot be laid.
var joins_on: Array[PackedFloat32Array] = []
var why := ""
var bad_places := PackedVector2Array()    # where the pin being fitted cannot be as it is: the two ends of the stretch
var cut_notes := PackedStringArray()    # each cut made in the pin being fitted
var own_name := ""                # the name of the pin being fitted: it never fails against a line of that name
var own_near_m := MapStreets.PIN_NEAR_M    # how near it may run beside another line before that part is cut off
var kept_beside: Dictionary = {}  # the ids of the pins that the map file keeps beside another line, each with why
var has_joins := false
## Whether a part was cut off the pin that fit() laid last.
var is_last_in_part := false
var first_pin := 0       # the first pin's place in the net, and among the lines not to run beside
var first_beside := 0

var pins_laid: Dictionary = {}       # the id of each pin that was laid -> its entry of _pins_as_one()

func _init(of: BuiltMap, into: MapStreets) -> void:
	map = of
	out = into
	if map != null:
		field = MapStreetField.make(map)

func run() -> void:
	_take_roads()
	_take_grounds()
	_lay_pins()
	_take_landmarks()
	_lay_areas()
	_cut_by_parkways()
	_find_nodes()
	_find_stops()
	while true:
		_find_blocks()
		if _drop_loose_and_stubs() or _drop_cut_short():
			continue
		_set_heights()
		if not _drop_steep():
			break
	_file()

# --- What is there already ---

## A bridge is kept out of, and what is in a tunnel is not there at all for a street. The rest of a parkway, a
## ramp or a trail is kept out of too, and the rest of any other road is a line to grow from.
func _take_roads() -> void:
	for i in map.roads.roads.size():
		var built := map.roads.roads[i]
		var entry: Dictionary = map.data.roads[i]
		# Its pieces on the ground and its bridges, in their order along it.
		var pieces: Array[Array] = []
		for piece in built.on_ground(MapStreets.SAME_JOIN_M):
			pieces.append([piece[0], piece[1], true])
		for k in built.spans.size():
			if entry["spans"][k]["kind"] == &"bridge":
				pieces.append([built.spans[k][0], built.spans[k][1], false])
		pieces.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
		for piece in pieces:
			_take_road(i, piece[0], piece[1], not piece[2] or MapStreetField.NOT_FOLLOWED.has(built.kind), piece[2])

func _take_road(index: int, from_m: float, to_m: float, is_kept_out: bool, is_on_ground: bool = true) -> void:
	var built := map.roads.roads[index]
	var entry: Dictionary = map.data.roads[index]
	var line := built.piece(from_m, to_m)
	if is_on_ground and MapStreets.KEPT_CLEAR_OF.has(built.kind):
		keep_clear_of(line, MapStreets.clear_of(entry["lanes_each_way"]), _road_name(entry))
	if MapStreets.BIKE_TRAILS.has(built.id):
		keep_from_trail(line, _road_name(entry))
	if built.kind != &"trail":
		beside.add(line)
		beside_name.append(_road_name(entry))
	if is_kept_out:
		_keep_out(line)
		return
	pin_name[_add(line, ROAD, &"")] = _road_name(entry)
	road[road.size() - 1] = index
	road_m[road_m.size() - 1] = from_m

## What a road of the map file is called in a note: its name, or else its id.
static func _road_name(entry: Dictionary) -> String:
	return entry["name"] if entry["name"] != "" else String(entry["id"])

func _take_grounds() -> void:
	for bank in map.banks_game:
		_keep_out(bank)
	for ground in map.data.grounds:
		var ring: PackedVector2Array = map.grounds_game[ground["id"]].duplicate()
		if ring[0] != ring[ring.size() - 1]:
			ring.append(ring[0])
		_keep_out(ring)
	for landmark in map.data.landmarks:
		_keep_out(MapGroundChecks.footprint(map.landmarks_game[landmark["id"]], landmark["footprint_m"], landmark["bearing_deg"]))

## The ground round the landmarks as well. It is taken after the streets with a name, which keep out of the footprints
## alone: the map file puts no landmark nearer to one. The streets without a name are laid round this too.
## A trailhead's lot has nothing round it, as it lies beside the path it is for: its footprint is taken already.
func _take_landmarks() -> void:
	for landmark in map.data.landmarks:
		if landmark["kind"] != &"trailhead":
			_keep_out(MapGroundChecks.kept_clear(map, landmark))

func _keep_out(line: PackedVector2Array) -> void:
	keep_out.append(line)
	keep_out_box.append(_box_of(line))
	if line.size() > 3 and line[0] == line[line.size() - 1]:
		rings.append(MapGeo.Ring.new(line))
	else:
		fences.add(line)

func _add(line: PackedVector2Array, what: int, where: StringName) -> int:
	kind.append(what)
	box.append(_box_of(line))
	area.append(where)
	road.append(NONE)
	road_m.append(0.0)
	pin_name.append("")
	pin_id.append(&"")
	joins_on.append(PackedFloat32Array())
	return net.add(line)

# --- The pins ---

func _lay_pins() -> void:
	_know_joins()
	var laid: Array[Dictionary] = []    # for each pin laid, its entry and what was done to it
	for pin in _pins_as_one():
		var notes := PackedStringArray()
		var line := fit(map.warp.line_to_game(pin["line"]), pin["name"], notes, pin["area"], kept_beside.has(pin["id"]))
		if line.is_empty():
			_pin_out(pin, notes[notes.size() - 1])
		else:
			laid.append({"pin": pin, "notes": notes, "is_part": is_last_in_part})
	# The end of an earlier pin may now stop just short of a later one: the ends of each are fitted once more,
	# to all the others, and the net is made again of the roads and the pins as they then are.
	var lines: Array[PackedVector2Array] = []
	for k in laid.size():
		own_name = laid[k]["pin"]["name"]
		own_near_m = _near_of(kept_beside.has(laid[k]["pin"]["id"]))
		cut_notes.clear()
		var was := net.lines[first_pin + k]
		var line := _with_ends(was, first_pin + k)
		if line != was:
			var failed := ""
			line = _sound(line, first_pin + k, MapStreets.PIN_LEAST_M)
			if line.is_empty():
				failed = why
			elif _beside(line, own_near_m, MapStreets.PIN_NEAR_FOR_M, first_beside + k)["m"] > MapStreets.PIN_NEAR_FOR_M:
				failed = "its end stops just short of a street laid after it, and carried on to that street it would run beside %s" % _beside(line, own_near_m, MapStreets.PIN_NEAR_FOR_M, first_beside + k)["name"]
			if failed == "":
				laid[k]["notes"].append("an end fitted to a street laid after it")
				laid[k]["notes"].append_array(cut_notes)
				laid[k]["is_part"] = laid[k]["is_part"] or not cut_notes.is_empty()
			elif _is_sound_as_it_is(was, first_pin + k, first_beside + k):
				line = was    # it stays as it was laid, when that still keeps the rules
			else:
				laid[k]["notes"].append(failed)
				line = PackedVector2Array()
		lines.append(line)
	var road_lines := net.lines.slice(0, first_pin)
	net = Net.new()
	for list: Variant in [kind, box, area, road, road_m, pin_name, pin_id, joins_on]:
		list.resize(first_pin)
	for line in road_lines:
		net.add(line)
	var kept := PackedInt32Array()
	for k in laid.size():
		var pin: Dictionary = laid[k]["pin"]
		if lines[k].is_empty():
			_pin_out(pin, laid[k]["notes"][laid[k]["notes"].size() - 1])
			continue
		var index := _add(lines[k], PIN, pin["area"])
		pin_name[index] = pin["name"]
		pin_id[index] = pin["id"]
		pins_laid[pin["id"]] = pin
		kept.append(k)
	for k in kept:
		var pin: Dictionary = laid[k]["pin"]
		# Whether it keeps 40 m or 30 m is said in the end, of the streets that are left: see _settle_pins().
		var notes := PackedStringArray()
		for note: String in laid[k]["notes"]:
			if not note.begins_with(KEEPS_30.get_slice("%", 0)):
				notes.append(note)
		if not notes.is_empty():
			out.changed.append({"id": pin["id"], "name": pin["name"], "area": pin["area"], "what": ", ".join(notes), "is_part": laid[k]["is_part"]})
		for other: Dictionary in pin["with"]:
			out.changed.append({"id": other["id"], "name": pin["name"], "area": other["area"], "is_part": laid[k]["is_part"], "street": pin["id"],
				"what": "laid as one street with %s, its part in %s" % [pin["id"], pin["area"]]})

## The pinned streets to lay, in the order of the table, as {id, name, area, line, with}: the line in real metres.
## Pins of one name whose ends meet, overlap or lie within MapStreets.PIN_SAME_M of each other are one street, under the
## first of them; `with` has the others, as {id, area}. It is kept beside another line when any of them is.
func _pins_as_one() -> Array[Dictionary]:
	var area_of := {}
	for entry in map.data.areas:
		for member: StringName in entry["members"]:
			area_of[member] = entry["id"]
		kept_beside.merge(entry["streets"].get("keep_beside", {}))
	var pins: Array[Dictionary] = []
	for pin in map.ref.pins():
		if pin["kind"] == &"street" and area_of.has(pin["of"]):
			pins.append({"id": pin["id"], "name": pin["name"], "area": area_of[pin["of"]], "line": pin["line"], "with": []})
	var i := 0
	while i < pins.size():
		var k := i + 1
		while k < pins.size():
			var one := MapStreets.as_one(pins[i]["line"], pins[k]["line"], MapStreets.PIN_SAME_M) if pins[k]["name"] == pins[i]["name"] else PackedVector2Array()
			if one.is_empty():
				k += 1
				continue
			pins[i]["line"] = one
			pins[i]["with"].append({"id": pins[k]["id"], "area": pins[k]["area"]})
			pins[i]["with"].append_array(pins[k]["with"])
			if kept_beside.has(pins[k]["id"]):
				kept_beside[pins[i]["id"]] = kept_beside[pins[k]["id"]]
			pins.remove_at(k)
			k = i + 1    # what was too far from it may be near it now
		i += 1
	return pins

func _pin_out(pin: Dictionary, reason: String) -> void:
	out.left_out.append({"id": pin["id"], "name": pin["name"], "area": pin["area"], "what": &"pin", "why": reason})
	for other: Dictionary in pin["with"]:
		out.left_out.append({"id": other["id"], "name": pin["name"], "area": other["area"], "what": &"pin", "why": reason})

## A road to lay pins among, for a test: what _take_roads() does for each part of a road that is on the ground.
func take_line(line: PackedVector2Array, its_name: String) -> void:
	beside.add(line)
	beside_name.append(its_name)
	pin_name[_add(line, ROAD, &"")] = its_name

## A line or a closed ring that nothing may cross or enter.
func keep_out_line(line: PackedVector2Array) -> void:
	_keep_out(line)

## A line that every street, path and flight of steps keeps `clear` metres from: a parkway or a ramp on the ground.
func keep_clear_of(line: PackedVector2Array, clear: float, its_name: String) -> void:
	parkways.add(line)
	parkway_clear.append(clear)
	parkway_name.append(its_name)
	parkway_reach = maxf(parkway_reach, clear)

## A bike trail that no pin runs beside.
func keep_from_trail(line: PackedVector2Array, its_name: String) -> void:
	bike_trails.add(line)
	bike_trail_name.append(its_name)

## How a line runs beside the bike trails, as {m, gap, name}: the longest stretch of it that lies nearer one than
## MapStreets.TRAIL_APART_M, how near it comes in that stretch, and the name of the trail it is.
func _by_a_trail(line: PackedVector2Array) -> Dictionary:
	var best := {"m": 0.0, "gap": INF, "name": ""}
	var places := MapGeo.resample(line, 1.0)
	var run := 0.0
	var gap := INF
	for i in range(1, places.size()):
		var here := INF
		var its := NONE
		for stretch in bike_trails.near(Rect2(places[i], Vector2.ZERO).grow(MapStreets.TRAIL_APART_M)):
			var apart := places[i].distance_to(Geometry2D.get_closest_point_to_segment(places[i], bike_trails.from[stretch], bike_trails.to[stretch]))
			if apart < here:
				here = apart
				its = bike_trails.line_of[stretch]
		if here >= MapStreets.TRAIL_APART_M:
			run = 0.0
			gap = INF
			continue
		run += places[i].distance_to(places[i - 1])
		gap = minf(gap, here)
		if run > best["m"]:
			best = {"m": run, "gap": gap, "name": bike_trail_name[its]}
	return best

## A pin that runs beside a bike trail for more than MapStreets.TRAIL_FOR_M, moved to the side away from it: as
## little as keeps it MapStreets.TRAIL_APART_M from the trail, tried MapStreets.PIN_MOVE_STEP_M at a time, and
## else as far as a pin may be moved, MapStreets.PIN_MOVE_M. It is not moved where that would take more than
## TAIL_M of it into what it must keep out of. `notes` gets what was done, and how near the trail it then still is.
func _off_the_trails(line: PackedVector2Array, notes: PackedStringArray) -> PackedVector2Array:
	var by := _by_a_trail(line)
	if by["m"] <= MapStreets.TRAIL_FOR_M:
		return line
	var best := line
	var best_by := by
	var note := ""
	for step in range(1, roundi(MapStreets.PIN_MOVE_M / MapStreets.PIN_MOVE_STEP_M) + 1):
		for side: float in [1.0, -1.0]:
			var tried := _clear_part(MapStreets.moved(line, side * step * MapStreets.PIN_MOVE_STEP_M))
			if tried.size() < 2 or MapGeo.polyline_length(tried) < MapGeo.polyline_length(line) - TAIL_M:
				continue
			var its := _by_a_trail(tried)
			# Beside the trail no more; or else farther from it; or else as far, with less of it beside the trail.
			if best_by["m"] > MapStreets.TRAIL_FOR_M and (its["m"] <= MapStreets.TRAIL_FOR_M or its["gap"] > best_by["gap"] + 0.5 \
					or (its["gap"] > best_by["gap"] - 0.5 and its["m"] < best_by["m"] - 1.0)):
				best = tried
				best_by = its
				note = "moved %.0f m to the %s, away from %s" % [step * MapStreets.PIN_MOVE_STEP_M, _wind(MapStreets.moved(line, side)[0] - line[0]), by["name"]]
		if best_by["m"] <= MapStreets.TRAIL_FOR_M:
			break
	if note != "":
		notes.append(note)
	if best_by["m"] > MapStreets.TRAIL_FOR_M:
		notes.append(BY_TRAIL % [best_by["m"], best_by["gap"], best_by["name"], MapStreets.TRAIL_APART_M])
	return best

## Says of a pin's street that it runs beside a bike trail as it is filed, when that was not said of its line before:
## the carrying on of an end to a join can bring more of it near the trail than its line had.
func _tell_by_a_trail(street: MapStreets.Street) -> void:
	if street.name == "" or street.kind != &"local" or bike_trails.lines.is_empty():
		return
	var by := _by_a_trail(street.line)
	if by["m"] <= MapStreets.TRAIL_FOR_M:
		return
	var id := StringName(String(street.id).get_slice(":", 0) + ":" + String(street.id).get_slice(":", 1))
	for entry in out.changed:
		if entry["id"] == id and String(entry["what"]).contains("from %s, not %.0f m" % [by["name"], MapStreets.TRAIL_APART_M]):
			return
	_tell_cut(id, street.name, street.area, BY_TRAIL % [by["m"], by["gap"], by["name"], MapStreets.TRAIL_APART_M])

## The parkway or ramp that a place is nearer to than a street may be, as its place among `parkways`: NONE when it
## is near none.
func _parkway_by(p: Vector2) -> int:
	for stretch in parkways.near(Rect2(p, Vector2.ZERO).grow(parkway_reach)):
		if p.distance_to(Geometry2D.get_closest_point_to_segment(p, parkways.from[stretch], parkways.to[stretch])) < parkway_clear[parkways.line_of[stretch]]:
			return parkways.line_of[stretch]
	return NONE

## Lays one pinned street among the roads and the pins laid before it, and gives its line: empty when it cannot
## be laid. `notes` gets what was done to it, and last why it cannot be laid. `is_last_in_part` then says
## whether a part of it was cut off. With `is_kept` it runs beside another line as near as MapStreets.KEPT_NEAR_M.
func fit(line: PackedVector2Array, its_name: String, notes: PackedStringArray, in_area: StringName = &"", is_kept: bool = false) -> PackedVector2Array:
	_know_joins()
	own_name = its_name
	own_near_m = _near_of(is_kept)
	is_last_in_part = false
	line = _fitted(_from_its_road(line, notes), notes)
	if line.is_empty():
		return line
	var index := _add(line, PIN, in_area)
	pin_name[index] = its_name
	beside.add(line)
	beside_name.append(its_name)
	for crossing in _crossings(line, index):
		joins_on[index].append(crossing["own_m"])
		joins_on[crossing["line"]].append(crossing["line_m"])
	return line

## How near a pin may run beside another line before that part of it is cut off.
static func _near_of(is_kept: bool) -> float:
	return MapStreets.KEPT_NEAR_M if is_kept else MapStreets.PIN_NEAR_M

## A pin that continues a road of its own name starts at that road's end: what of it lies along the road is not
## laid a second time.
func _from_its_road(line: PackedVector2Array, notes: PackedStringArray) -> PackedVector2Array:
	for i in first_pin:
		if pin_name[i] != own_name or line.size() < 2:
			continue
		var its_road := net.lines[i]
		for end: Vector2 in [its_road[0], its_road[its_road.size() - 1]]:
			if line.size() < 2 or MapGeo.distance_to_polyline(end, line) > MapStreets.PIN_SAME_M:
				continue
			var at := MapStreets.metres_on(line, end)
			var length := MapGeo.polyline_length(line)
			# The part to keep is the one that leads away from the road.
			var keeps_end := MapGeo.distance_to_polyline(line[line.size() - 1], its_road) > MapGeo.distance_to_polyline(line[0], its_road)
			var kept := MapStreets.piece_of(line, at, length) if keeps_end else MapStreets.piece_of(line, 0.0, at)
			if kept.size() < 2:
				kept = PackedVector2Array([end]) if kept.is_empty() else kept
			if keeps_end and kept[0] != end:
				kept.insert(0, end)
			elif not keeps_end and kept[kept.size() - 1] != end:
				kept.append(end)
			if MapGeo.polyline_length(kept) < length - 1.0:
				notes.append(ALONG % (length - MapGeo.polyline_length(kept)))
			line = kept
	return line

## What a line of the net is called.
func _name(index: int) -> String:
	return pin_name[index]

## Before the first pin is laid: the roads' junctions, and where the pins start in the lists.
func _know_joins() -> void:
	if not has_joins:
		has_joins = true
		_find_joins()
		first_pin = net.lines.size()
		first_beside = beside.lines.size()

## Where the lines of the net have junctions with each other already: where they cross, and where one ends within
## the reach in which the laying takes a road's end for joined.
func _find_joins() -> void:
	for i in net.lines.size():
		for crossing in _crossings(net.lines[i], i):
			joins_on[i].append(crossing["own_m"])
		for at_start: bool in [true, false]:
			var line := net.lines[i]
			var near := net.nearest(line[0] if at_start else line[line.size() - 1], MapStreetLaying.SEED_TOUCH_M, i)
			if not near.is_empty():
				joins_on[i].append(0.0 if at_start else MapGeo.polyline_length(line))
				joins_on[near["line"]].append(near["line_m"])

## A pin as it can be laid: the longest part of it that is clear of what must be kept out of, with its ends on
## the lines they come to and bent to the junctions it passes too near (see _sound()). It keeps MapStreets.PIN_APART_M from
## what it runs beside, moved sideways for that if need be; or else MapStreets.PIN_NEAR_M; or else what of it runs beside
## another line is cut off, and the longest piece left is laid when it has MapStreets.PIN_PIECE_M. A pin that is kept
## beside another line is not moved, and is cut only where it is nearer than MapStreets.KEPT_NEAR_M. Empty when it cannot be
## laid. `notes` gets what was done to it, and last why it cannot be laid.
func _fitted(line: PackedVector2Array, notes: PackedStringArray) -> PackedVector2Array:
	if line.size() < 2:
		notes.append("all of it lies along the road of its name")
		return PackedVector2Array()
	var whole := MapGeo.polyline_length(line)
	line = _clear_part(line)
	var clear := MapGeo.polyline_length(line)
	if clear < MapStreets.PIN_LEAST_M:
		notes.append("only %.0f m of its %.0f m are clear of the water, the grounds, the parkways and the trails" % [clear, whole])
		return PackedVector2Array()
	if clear < whole - 1.0:
		notes.append(BEYOND % (whole - clear))
		is_last_in_part = clear < whole - TAIL_M
	line = _off_the_trails(line, notes)
	cut_notes.clear()
	var base := _sound(line, NONE, MapStreets.PIN_LEAST_M)
	if base.is_empty():
		notes.append(why)
		return base
	var is_kept := own_near_m < MapStreets.PIN_NEAR_M
	var near := _beside(base, MapStreets.PIN_APART_M, MapStreets.PIN_BESIDE_FOR_M)
	if near["m"] > MapStreets.PIN_BESIDE_FOR_M:
		var held := cut_notes.duplicate()
		var fits := PackedVector2Array()
		for step in range(1, 1 if is_kept else roundi(MapStreets.PIN_MOVE_M / MapStreets.PIN_MOVE_STEP_M) + 1):
			for side: float in [1.0, -1.0]:
				var tried := MapStreets.moved(line, side * step * MapStreets.PIN_MOVE_STEP_M)
				if not fits.is_empty() or not _keeps_out(tried, false):
					continue
				cut_notes.clear()
				tried = _sound(tried, NONE, MapStreets.PIN_LEAST_M)
				if not tried.is_empty() and cut_notes.is_empty() and _beside(tried, MapStreets.PIN_APART_M, MapStreets.PIN_BESIDE_FOR_M)["m"] <= MapStreets.PIN_BESIDE_FOR_M:
					fits = tried
					notes.append("moved %.0f m to the %s, away from %s" % [step * MapStreets.PIN_MOVE_STEP_M,
						_wind(MapStreets.moved(line, side)[0] - line[0]), near["name"]])
		if not fits.is_empty():
			return fits
		cut_notes = held
		# A stretch is cut out no more than MapStreets.PIN_CUTS times. An end that is only drawn back a step is not counted
		# among those: it is drawn back until it is clear, for as long as that has cost less than MapStreets.PIN_DRAWN_BACK_M.
		# The steps are counted too, as many as make up that length: _sound() carries an end on to a line ahead of it
		# again, so a step may cost less than its length, and one that costs nothing would be taken for ever.
		var cuts := 0
		var drawn_back := 0.0
		var steps_back := 0
		var cut_beside := {}    # the name of a line -> [the place of its note in `cut_notes`, the metres cut off beside it]
		while true:
			near = _beside(base, own_near_m, MapStreets.PIN_NEAR_FOR_M)
			var runs: Array[Vector2] = near["runs"]
			if runs.is_empty():
				break
			# The longest piece between the stretches that run beside something.
			var length := MapGeo.polyline_length(base)
			var best := Vector2.ZERO
			var at := 0.0
			for run: Vector2 in runs + ([Vector2(length, length)] as Array[Vector2]):
				if run.x - at > best.y - best.x:
					best = Vector2(at, run.x)
				at = maxf(at, run.y)
			# Another pin may run beside the very end of this one: then no length of this one is beside it, and that end
			# is drawn back a step.
			var is_step := best.y - best.x > length - 0.01
			if is_step:
				if drawn_back >= MapStreets.PIN_DRAWN_BACK_M or steps_back >= roundi(MapStreets.PIN_DRAWN_BACK_M / MapStreets.PIN_STEP_M):
					break
				steps_back += 1
				best = Vector2(MapStreets.PIN_STEP_M if runs[0].y < 0.01 else 0.0, length - (MapStreets.PIN_STEP_M if runs[runs.size() - 1].x > length - 0.01 else 0.0))
			else:
				cuts += 1
				if cuts > MapStreets.PIN_CUTS:
					break
			if best.y - best.x < MapStreets.PIN_PIECE_M:
				if best.y - best.x < 0.5:
					notes.append("all of it runs beside %s" % near["name"])
				else:
					notes.append("it runs beside %s, and no piece of %.0f m is left that does not: the longest has %.0f m" % [near["name"], MapStreets.PIN_PIECE_M, best.y - best.x])
				return PackedVector2Array()
			# All that is cut off beside one line is told as one figure. It is measured when the piece that is left has its
			# ends on the lines they come to again, so that it is what the pin is shorter by in the end.
			if not cut_beside.has(near["name"]):
				cut_beside[near["name"]] = [cut_notes.size(), 0.0]
				cut_notes.append("")
			var told: Array = cut_beside[near["name"]]
			cut_notes[told[0]] = CUT_BESIDE % [told[1] + length - (best.y - best.x), near["name"]]
			base = _sound(MapStreets.piece_of(base, best.x, best.y), NONE, MapStreets.PIN_PIECE_M)
			if base.is_empty():
				notes.append(why)
				return base
			if is_step and length - MapGeo.polyline_length(base) < 0.01:
				notes.append("its end runs beside %s, and drawn back a step it is carried on to the same place again" % near["name"])
				return PackedVector2Array()
			told[1] += length - MapGeo.polyline_length(base)
			if is_step:
				drawn_back += length - MapGeo.polyline_length(base)
			cut_notes[told[0]] = CUT_BESIDE % [told[1], near["name"]]
		if not _beside(base, own_near_m, MapStreets.PIN_NEAR_FOR_M)["runs"].is_empty():
			notes.append("it runs beside %s however it is cut" % near["name"])
			return PackedVector2Array()
		# What it still runs beside at 40 m, as it is laid: that it keeps 30 m from.
		near = _beside(base, MapStreets.PIN_APART_M, MapStreets.PIN_NEAR_FOR_M)
		if near["m"] > MapStreets.PIN_NEAR_FOR_M and not is_kept:    # what a kept one runs beside is said in _settle_pins()
			notes.append(KEEPS_30 % [MapStreetLaying.NEAR_M, near["name"], MapStreets.PIN_APART_M])
	if not cut_notes.is_empty():
		is_last_in_part = true
		if MapGeo.polyline_length(base) < MapStreets.PIN_PIECE_M:
			notes.append("%s, and only %.0f m are left, under %.0f m" % [", ".join(cut_notes), MapGeo.polyline_length(base), MapStreets.PIN_PIECE_M])
			return PackedVector2Array()
		notes.append_array(cut_notes)
	return base

## A pin with its ends on the lines they come to, that meets every line at a junction or far enough from one,
## and does not meet itself. Where it cannot be so, it is cut there, and the longer side is tried: it ends
## MapStreets.PIN_SHORT_M short of the place when that makes a free end as a free end may be, or else at the last line it
## crosses before. `cut_notes` gets each cut. Empty, with `why` set, when less than `least` is left.
func _sound(line: PackedVector2Array, skip: int, least: float) -> PackedVector2Array:
	for again in 8:
		if line.size() < 2 or MapGeo.polyline_length(line) < least:
			break
		line = _with_ends(line, skip)
		bad_places.clear()
		var bad := Vector2(NONE, NONE)    # the stretch to take out, from x to y metres along the line
		var joined := _on_joins(line, skip)
		if not joined.is_empty():
			bad = _meets_itself(joined)
			if bad.x < 0.0:
				if MapGeo.polyline_length(joined) < least:
					line = joined
					break
				return joined
			why = "it crosses itself or comes back beside itself"
			line = joined
		elif bad_places.is_empty():
			return joined
		else:
			var from := MapStreets.metres_on(line, bad_places[0])
			var to := MapStreets.metres_on(line, bad_places[1])
			bad = Vector2(minf(from, to), maxf(from, to))
		if not cut_notes.has("cut where %s" % why):
			cut_notes.append("cut where %s" % why)
		# Where it meets itself, one of the two places is enough to take out: it is cut short of where it
		# comes back, or starts after where it first passes.
		line = _without(line, Vector2(bad.y, bad.x) if not joined.is_empty() else bad, skip)
	var left := roundi(MapGeo.polyline_length(line)) if line.size() >= 2 else 0
	why = ("nothing of it is left" if left == 0 else "only %d m of it are left" % left) + ("" if cut_notes.is_empty() else ": " + ", ".join(cut_notes))
	return PackedVector2Array()

## Whether a pin that is in the net keeps the rules as it lies, among all the lines that are there now: it meets
## every line at a junction or far enough from one, runs beside none, and each of its ends lies on a line or
## may end where it is.
func _is_sound_as_it_is(line: PackedVector2Array, index: int, in_beside: int) -> bool:
	if _on_joins(line, index) != line or _meets_itself(line).x >= 0.0:
		return false
	if not _beside(line, own_near_m, MapStreets.PIN_NEAR_FOR_M, in_beside)["runs"].is_empty():
		return false
	for at_start: bool in [true, false]:
		var tip := line[0] if at_start else line[line.size() - 1]
		var before := line[1] if at_start else line[line.size() - 2]
		if net.nearest(tip, MapStreets.TOUCH_M, index).is_empty() \
				and not (_may_end(tip, before, index) and net.nearest(tip, AHEAD_M, index).is_empty()):
			return false
	return true

## Whether a pin may end at `tip`, coming from `before`, and meet nothing there: _with_ends() would carry it on
## to no line.
func _may_end(tip: Vector2, before: Vector2, skip: int) -> bool:
	return net.first_crossing(tip, tip + (tip - before).normalized() * AHEAD_M, skip).is_empty() \
		and net.nearest(tip, MapStreetLaying.SEED_TOUCH_M + MapStreetLaying.SPARE_M, skip).is_empty()

## The longer of the two sides of a pin when the stretch `stretch` (from x to y metres along it) is taken out:
## what lies before x, and what lies after y. With x after y the two overlap, and each has one of the two places.
func _without(line: PackedVector2Array, stretch: Vector2, skip: int) -> PackedVector2Array:
	var length := MapGeo.polyline_length(line)
	var before := 0.0
	var after := length
	for crossing in _crossings(line, skip):
		if crossing["own_m"] < stretch.x - MapStreets.SAME_JOIN_M:
			before = crossing["own_m"]
		if crossing["own_m"] > stretch.y + MapStreets.SAME_JOIN_M and after == length:
			after = crossing["own_m"]
	var left := PackedVector2Array()
	var stop := stretch.x - MapStreets.PIN_SHORT_M
	if stop - before >= TAIL_M and _may_end(MapStreets.place_on(line, stop), MapStreets.place_on(line, stop - 1.0), skip):
		left = MapStreets.piece_of(line, 0.0, stop)
	elif before > 0.0:
		left = MapStreets.piece_of(line, 0.0, before)
	var right := PackedVector2Array()
	var start := stretch.y + MapStreets.PIN_SHORT_M
	if after - start >= TAIL_M and _may_end(MapStreets.place_on(line, start), MapStreets.place_on(line, start + 1.0), skip):
		right = MapStreets.piece_of(line, start, length)
	elif after < length:
		right = MapStreets.piece_of(line, after, length)
	if left.size() < 2 or (right.size() >= 2 and MapGeo.polyline_length(right) > MapGeo.polyline_length(left)):
		return right
	return left

## Whether a line enters no ring to keep out of and crosses no line of them. With `along`, it may be up to
## ALONG_M inside a ring: on a road drawn along the edge of a ground.
func _keeps_out(line: PackedVector2Array, along: bool) -> bool:
	var places := MapGeo.resample(line, MapStreets.PIN_STEP_M)
	for i in places.size():
		if (_is_deep(places[i]) if along else _is_kept_out(places[i])) or (i > 0 and not fences.first_crossing(places[i - 1], places[i]).is_empty()):
			return false
	return true

func _is_kept_out(p: Vector2) -> bool:
	for ring in rings:
		if ring.has(p):
			return true
	return false

## Whether a place is more than ALONG_M inside a ring to keep out of.
func _is_deep(p: Vector2) -> bool:
	for ring in rings:
		if ring.has(p) and MapGeo.distance_to_polyline(p, ring.points) > MapStreetLaying.ALONG_M:
			return true
	return false

## The longest part of a line that enters no ring to keep out of and crosses no line of them.
func _clear_part(line: PackedVector2Array) -> PackedVector2Array:
	var places := MapGeo.resample(line, MapStreets.PIN_STEP_M)
	var bad := PackedByteArray()
	bad.resize(places.size())
	for i in places.size():
		if _is_kept_out(places[i]):
			bad[i] = 1
		if i > 0 and not fences.first_crossing(places[i - 1], places[i]).is_empty():
			bad[i] = 1
			bad[i - 1] = 1
	var best := Vector2i(0, -1)
	var first := 0
	for i in places.size() + 1:
		if i == places.size() or bad[i] == 1:
			if i - 1 - first > best.y - best.x:
				best = Vector2i(first, i - 1)
			first = i + 1
	if best == Vector2i(0, places.size() - 1):
		return line
	if best.y <= best.x:
		return PackedVector2Array()
	return MapStreets.piece_of(line, best.x * MapStreets.PIN_STEP_M, minf(best.y * MapStreets.PIN_STEP_M, MapGeo.polyline_length(line)))

## Where a line runs beside a road or a pin of another name, nearer than `apart` for more than `for_m`: as
## {m, name, runs}, the longest such run with the name of what it is beside, and each run as metres along the
## line from x to y. A line that starts where this one ends lies ahead of it or behind where that end is its
## nearest place, as a road that the pin carries on: that is not beside. The pin itself is `skip` when it is among them.
func _beside(line: PackedVector2Array, apart: float, for_m: float, skip: int = NONE) -> Dictionary:
	var best := _beside_among(line, beside, skip, apart, for_m)
	# And the pins laid before it must not run beside this one, measured along them.
	var alone := Net.new()
	alone.add(line)
	var reach := _box_of(line).grow(apart)
	for i in range(first_pin, net.lines.size()):
		if i != first_pin + skip - first_beside and pin_name[i] != own_name and box[i].intersects(reach):
			var back := _beside_among(net.lines[i], alone, NONE, apart, for_m)
			# Each run is put where it is on this line: from the first to the last of the places that the other
			# was near on its way.
			best["runs"].append_array(back["theirs"])
			if back["m"] > best["m"]:
				best["m"] = back["m"]
				best["name"] = pin_name[i]
	best["runs"].sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.x < b.x)
	return best

## The same against the lines of one net, walking `line`. `theirs` has for each run from where to where along
## the other line the places it was near are: all of it when it was near more lines than one.
## With `only`, that line of the net alone is looked at.
func _beside_among(line: PackedVector2Array, others: Net, skip: int, apart: float, for_m: float, only: int = NONE) -> Dictionary:
	var same_way := cos(deg_to_rad(MapStreets.PIN_BESIDE_DEG))
	var places := MapGeo.resample(line, 5.0)
	var run := 0.0
	var walked := 0.0
	var runs: Array[Vector2] = []
	var theirs: Array[Vector2] = []
	var names := PackedStringArray()
	var their_m := Vector2(INF, -INF)
	var their_line := NONE
	var best := {"m": 0.0, "name": "", "runs": runs, "theirs": theirs}
	for i in range(1, places.size()):
		var step := places[i].distance_to(places[i - 1])
		walked += step
		var way := (places[i] - places[i - 1]) / step
		var seen := NONE
		var seen_m := 0.0
		var least := apart    # with `only`, the nearest place on that line is taken, not the first that is near
		for stretch in others.near(Rect2(places[i], Vector2.ZERO).grow(apart)):
			var other := others.lines[others.line_of[stretch]]
			if others.line_of[stretch] == skip or (others == beside and beside_name[others.line_of[stretch]] == own_name) \
					or (only != NONE and others.line_of[stretch] != only):
				continue
			var nearest := Geometry2D.get_closest_point_to_segment(places[i], others.from[stretch], others.to[stretch])
			var carries_on := (nearest == other[0] or nearest == other[other.size() - 1]) \
				and minf(nearest.distance_to(line[0]), nearest.distance_to(line[line.size() - 1])) <= MapStreets.SAME_JOIN_M
			if places[i].distance_to(nearest) < least and absf(way.dot((others.to[stretch] - others.from[stretch]).normalized())) > same_way and not carries_on:
				seen = others.line_of[stretch]
				seen_m = others.starts_m[stretch] + others.from[stretch].distance_to(nearest)
				if only == NONE:
					break
				least = places[i].distance_to(nearest)
		run = run + step if seen != NONE else 0.0
		if seen == NONE:
			their_m = Vector2(INF, -INF)
			their_line = NONE
		elif their_line != NONE and their_line != seen:
			their_m = Vector2(-INF, INF)    # more lines than one: no jog
		else:
			their_m = Vector2(minf(their_m.x, seen_m), maxf(their_m.y, seen_m))
			their_line = seen
		if run > for_m:
			if not runs.is_empty() and runs[runs.size() - 1].y >= walked - step - 0.01:
				runs[runs.size() - 1].y = walked
				theirs[theirs.size() - 1] = their_m
			else:
				runs.append(Vector2(walked - run, walked))
				theirs.append(their_m)
				names.append(beside_name[seen] if others == beside else "")
	# A run beside a jog is one only by the rule itself, without the room for measuring.
	var has_room := for_m < MapStreets.PIN_BESIDE_FOR_M or apart > MapStreetLaying.NEAR_M
	var exact: Array[Vector2] = []
	var is_measured := false
	for k in range(runs.size() - 1, -1, -1):
		if has_room and theirs[k].y - theirs[k].x < JOG_M:
			if not is_measured:
				is_measured = true
				exact = _beside_among(line, others, skip, MapStreetLaying.NEAR_M, MapStreets.PIN_BESIDE_FOR_M, only)["runs"]
			if not exact.any(func(other: Vector2) -> bool: return other.x < runs[k].y and other.y > runs[k].x):
				runs.remove_at(k)
				theirs.remove_at(k)
				names.remove_at(k)
				continue
		if runs[k].y - runs[k].x > best["m"]:
			best["m"] = runs[k].y - runs[k].x
			best["name"] = names[k]
	return best

## Where a line crosses itself, or comes back within NEAR_M of a part of itself ITSELF_M or more away along it
## that goes the same way: the metres along it to the two places, or NONE twice when it does neither.
func _meets_itself(line: PackedVector2Array) -> Vector2:
	var along := PackedFloat32Array([0.0])
	for i in range(1, line.size()):
		along.append(along[i - 1] + line[i - 1].distance_to(line[i]))
	for i in range(1, line.size()):
		for k in range(i + 2, line.size()):
			var at: Variant = MapGeo.segment_crossing(line[i - 1], line[i], line[k - 1], line[k])
			if at != null:
				return Vector2(along[i - 1] + line[i - 1].distance_to(at), along[k - 1] + line[k - 1].distance_to(at))
	var places := MapGeo.resample(line, 5.0)
	var apart := ceili(MapStreetLaying.ITSELF_M / 5.0)
	for i in range(1, places.size()):
		for k in range(i + apart, places.size()):
			if places[i].distance_to(places[k]) < MapStreetLaying.NEAR_M \
					and absf((places[i] - places[i - 1]).normalized().dot((places[k] - places[k - 1]).normalized())) > cos(deg_to_rad(MapStreets.PIN_BESIDE_DEG)):
				return Vector2(i * 5.0, k * 5.0)
	return Vector2(NONE, NONE)

## Where a line meets the lines of the net, in order along it, as {own_m, at, line, line_m}: where it crosses
## one, and where a point of it lies on one. The line itself is `skip` when it is in the net.
func _crossings(line: PackedVector2Array, skip: int) -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	var walked := 0.0
	for i in line.size():
		walked += line[i - 1].distance_to(line[i]) if i > 0 else 0.0
		for stretch in net.near(Rect2(line[i], Vector2.ZERO).grow(MapStreets.TOUCH_M)):
			var on := Geometry2D.get_closest_point_to_segment(line[i], net.from[stretch], net.to[stretch])
			if net.line_of[stretch] != skip and line[i].distance_to(on) <= MapStreets.TOUCH_M:
				found.append({"own_m": walked, "at": line[i], "line": net.line_of[stretch], "line_m": net.starts_m[stretch] + net.from[stretch].distance_to(on)})
		if i == 0:
			continue
		for stretch in net.near(Rect2(line[i - 1], Vector2.ZERO).expand(line[i])):
			var at: Variant = Geometry2D.segment_intersects_segment(line[i - 1], line[i], net.from[stretch], net.to[stretch])
			if at != null and net.line_of[stretch] != skip:
				found.append({"own_m": walked - line[i].distance_to(at), "at": at, "line": net.line_of[stretch],
					"line_m": net.starts_m[stretch] + net.from[stretch].distance_to(at)})
	found.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["own_m"] < b["own_m"])
	var once: Array[Dictionary] = []
	for crossing in found:
		if not once.any(func(other: Dictionary) -> bool: return other["line"] == crossing["line"] and crossing["own_m"] - other["own_m"] <= MapStreets.SAME_JOIN_M):
			once.append(crossing)
	return once

## A pin with each end on a line of the net, where one is near: cut back to the last line it crosses when its
## end is less than TAIL_M beyond; else carried on to a line straight ahead within AHEAD_M, or to the nearest
## place of a line within the reach in which the laying takes a road's end for joined. Empty when nothing is left.
func _with_ends(line: PackedVector2Array, skip: int) -> PackedVector2Array:
	line = line.duplicate()
	for at_start: bool in [true, false]:
		if line.size() < 2:
			return PackedVector2Array()
		var crossings := _crossings(line, skip)
		var length := MapGeo.polyline_length(line)
		if not crossings.is_empty():
			var last: Dictionary = crossings[0] if at_start else crossings[crossings.size() - 1]
			var beyond: float = last["own_m"] if at_start else length - last["own_m"]
			if beyond < TAIL_M:
				if beyond > MapStreets.TOUCH_M:
					line = MapStreets.piece_of(line, last["own_m"], length) if at_start else MapStreets.piece_of(line, 0.0, last["own_m"])
				if line.size() >= 2:
					line[0 if at_start else line.size() - 1] = last["at"]
				continue
		var tip := line[0] if at_start else line[line.size() - 1]
		var way := (line[0] - line[1]).normalized() if at_start else (line[line.size() - 1] - line[line.size() - 2]).normalized()
		var onto := net.first_crossing(tip, tip + way * AHEAD_M, skip)
		if onto.is_empty():
			onto = net.nearest(tip, MapStreetLaying.SEED_TOUCH_M, skip)
		if onto.is_empty():
			onto = _free_end_by(tip, skip)
		if onto.is_empty() or onto["m"] <= MapStreets.TOUCH_M or _is_deep(onto["at"]) or not fences.first_crossing(tip, onto["at"]).is_empty():
			continue
		if at_start:
			line.insert(0, onto["at"])
		else:
			line.append(onto["at"])
	return line

## The end of another pin that meets nothing and lies within AHEAD_M of `tip`, wherever that is, with no line
## between the two: as {at, m}, or empty. A pin's free end does not stop just short of such an end: the two
## are made one.
func _free_end_by(tip: Vector2, skip: int) -> Dictionary:
	var best := {}
	for i in range(first_pin, net.lines.size()):
		if i == skip or not box[i].grow(AHEAD_M).has_point(tip):
			continue
		var its := net.lines[i]
		for end: Vector2 in [its[0], its[its.size() - 1]]:
			var apart := tip.distance_to(end)
			if apart > AHEAD_M or apart >= best.get("m", INF) or not net.nearest(end, MapStreets.TOUCH_M, i).is_empty():
				continue
			var between := net.first_crossing(tip, end, skip)
			if between.is_empty() or between["m"] >= apart - MapStreets.TOUCH_M:
				best = {"at": end, "m": apart}
	return best

## The junction of a line of the net that is nearer than `within` to a place on it, in metres along it: NONE when
## there is none so near, or when the place is at a junction.
func _join_near(index: int, metres: float, within: float) -> float:
	var nearest := float(NONE)
	for at in joins_on[index]:
		if absf(at - metres) <= MapStreets.SAME_JOIN_M:
			return NONE
		if absf(at - metres) < within and (nearest == NONE or absf(at - metres) < absf(nearest - metres)):
			nearest = at
	return nearest

## A pin that meets every line at a junction that line has already, or JUNCTION_M or more from all of them:
## where it comes nearer, it is bent to go through the junction, from BEND_BACK_M before it to as far after.
## Empty when that cannot be done at some place, or when it then has junctions too near each other itself:
## `why` says which, and `bad_places` has the two ends of the stretch where it is.
func _on_joins(line: PackedVector2Array, skip: int) -> PackedVector2Array:
	var spare := MapStreetLaying.JUNCTION_M + MapStreetLaying.SPARE_M
	var back := MapStreetLaying.BEND_BACK_M
	for again in 6:
		var bent := PackedVector2Array()
		for crossing in _crossings(line, skip):
			var near := _join_near(crossing["line"], crossing["line_m"], spare)
			if near != NONE and bent.is_empty():
				var length := MapGeo.polyline_length(line)
				var through := MapStreets.place_on(net.lines[crossing["line"]], near)
				var bend := PackedVector2Array([MapStreets.place_on(line, maxf(crossing["own_m"] - back, 0.0)), through,
					MapStreets.place_on(line, minf(crossing["own_m"] + back, length))])
				if not _keeps_out(bend, true):
					why = "bent to the junction it passes on %s, it would cross the water, a ground, a parkway or a trail" % _name(crossing["line"])
					bad_places = PackedVector2Array([crossing["at"], crossing["at"]])
					return PackedVector2Array()
				if crossing["own_m"] > back:
					bent = MapStreets.piece_of(line, 0.0, crossing["own_m"] - back)
				# No two points a hair apart: such a stretch has no direction, and the pin would seem to cross itself.
				while not bent.is_empty() and bent[bent.size() - 1].distance_to(through) < MapStreets.TOUCH_M:
					bent.remove_at(bent.size() - 1)
				bent.append(through)
				if length - crossing["own_m"] > back:
					for p in MapStreets.piece_of(line, crossing["own_m"] + back, length):
						if p.distance_to(bent[bent.size() - 1]) >= MapStreets.TOUCH_M:
							bent.append(p)
		if bent.is_empty():
			break
		line = bent
	if line.size() < 2:
		why = "nothing of it is left between the roads it meets"
		return PackedVector2Array()
	var crossings := _crossings(line, skip)
	for k in crossings.size():
		var near := _join_near(crossings[k]["line"], crossings[k]["line_m"], MapStreetLaying.JUNCTION_M)
		if near != NONE:
			why = "it would meet %s %.0f m from another junction there" % [_name(crossings[k]["line"]), absf(near - crossings[k]["line_m"])]
			bad_places = PackedVector2Array([crossings[k]["at"], crossings[k]["at"]])
			return PackedVector2Array()
		var gap: float = crossings[k]["own_m"] - crossings[k - 1]["own_m"] if k > 0 else INF
		if gap > MapStreets.SAME_JOIN_M and gap < MapStreetLaying.JUNCTION_M:
			why = "it would meet %s and %s %.0f m apart" % [_name(crossings[k - 1]["line"]), _name(crossings[k]["line"]), gap]
			bad_places = PackedVector2Array([crossings[k - 1]["at"], crossings[k]["at"]])
			return PackedVector2Array()
	return line

# --- The pattern ---

func _lay_areas() -> void:
	for entry in map.data.areas:
		var ground := MapStreets.Ground.new()
		ground.outlines = map.areas_game[entry["id"]]
		var known := _box_of(ground.outlines[0])
		for ring in ground.outlines:
			known = known.merge(_box_of(ring))
		known = known.grow(MapStreetLaying.KNOWN_M)
		for i in net.lines.size():
			if box[i].intersects(known) and _comes_into(net.lines[i], known):
				ground.seeds.append(net.lines[i])
				if kind[i] == ROAD and entry["level"] == &"suburb":
					ground.within_of.append(net.lines[i])
		for i in keep_out.size():
			if keep_out_box[i].intersects(known):
				ground.keep_out.append(keep_out[i])
		ground.within_m = MapStreets.SUBURB_REACH_M if entry["level"] == &"suburb" else 0.0
		ground.block = MapStreets.block_of(entry)
		ground.field = field
		ground.most_pct = MapStreets.LAID_PCT
		for line in MapStreets.lay(ground):
			_add(line, LAID, entry["id"])

static func _comes_into(line: PackedVector2Array, known: Rect2) -> bool:
	for i in range(1, line.size()):
		if Rect2(line[i - 1], Vector2.ZERO).expand(line[i]).intersects(known, true):
			return true
	return false

# --- Clear of the parkways ---

## Cuts out of every pin and every street of the pattern what lies nearer a parkway or a ramp than a street may, and
## keeps each piece that is left as a line of its own, in the place of the whole. All the rest stays as it was laid.
## What then hangs by nothing, or ends too soon after its last junction, is left out with the blocks, as ever.
func _cut_by_parkways() -> void:
	var lines := net.lines
	var was := [kind.duplicate(), area.duplicate(), road.duplicate(), road_m.duplicate(), pin_name.duplicate(), pin_id.duplicate()]
	net = Net.new()
	for list: Variant in [kind, box, area, road, road_m, pin_name, pin_id, joins_on]:
		list.clear()
	for i in lines.size():
		var pieces: Array[PackedVector2Array] = []
		pieces.append(lines[i])
		if was[0][i] != ROAD:
			var by := {}    # the parkway a part was cut for -> the metres cut
			pieces = _clear_pieces(lines[i], by)
			for parkway: int in by:
				_tell_cut(was[5][i], was[4][i], was[1][i], BY_PARKWAY % [by[parkway], parkway_clear[parkway], parkway_name[parkway]])
		for piece in pieces:
			var index := _add(piece, was[0][i], was[1][i])
			var ends := (0 if piece[0] == lines[i][0] else 1) + (0 if piece[piece.size() - 1] == lines[i][lines[i].size() - 1] else 2)
			if ends > 0:
				cut_ends[index] = ends
			road[index] = was[2][i]
			road_m[index] = was[3][i]
			pin_name[index] = was[4][i]
			pin_id[index] = was[5][i]

## The pieces of a line that are no nearer a parkway or a ramp than a street may be, in order: the line itself when
## all of it is. `cut` gets, for each parkway that a part was cut for, the metres cut.
func _clear_pieces(line: PackedVector2Array, cut: Dictionary) -> Array[PackedVector2Array]:
	var pieces: Array[PackedVector2Array] = []
	var length := MapGeo.polyline_length(line)
	var steps := maxi(ceili(length / MapStreets.CUT_STEP_M), 1)
	var from := float(NONE)    # where the piece that is being walked starts
	var last := 0.0
	var is_whole := true
	for step in steps + 2:
		var metres := minf(length * step / steps, length)
		var by := _parkway_by(MapStreets.place_on(line, metres)) if step <= steps else 0
		if by == NONE:
			if from < 0.0:
				from = 0.0 if step == 0 else _edge_of_clear(line, metres, last)
		else:
			if from >= 0.0:
				var to := length if step > steps else _edge_of_clear(line, last, metres)
				if to - from > MapStreets.SAME_JOIN_M:
					pieces.append(line if from == 0.0 and to == length else MapStreets.piece_of(line, from, to))
				from = NONE
			if step <= steps:
				is_whole = false
				cut[by] = cut.get(by, 0.0) + (length / steps if step > 0 else 0.0)
		last = metres
	if is_whole:
		pieces.assign([line])
	return pieces

## Between a place along a line that is clear of the parkways and one that is not, the last that is clear, less
## CLEAR_SPARE_M towards the clear one.
func _edge_of_clear(line: PackedVector2Array, clear_m: float, near_m: float) -> float:
	for again in 10:
		var middle := (clear_m + near_m) / 2.0
		if _parkway_by(MapStreets.place_on(line, middle)) == NONE:
			clear_m = middle
		else:
			near_m = middle
	return clear_m + signf(clear_m - near_m) * CLEAR_SPARE_M

## An end that was cut for a parkway meets nothing. Where it then stops short of a line straight ahead of it, with
## nothing to keep out of between, or by the free end of another street, its last block is taken out too, as the
## laying would have ended it at its last junction. True when it took one out: one at a time, as of two such ends
## side by side one may stay.
func _drop_cut_short() -> bool:
	var free_ends := PackedInt32Array()    # the nodes where one line ends and meets nothing
	for node in node_at.size():
		if node_lines[node] == 1 and is_join[node] == 0:
			free_ends.append(node)
	for block in block_line.size():
		var i := block_line[block]
		for which: int in [1, 2]:
			var stop := block_from[block] if which == 1 else block_to[block]
			var node := stop_node[i][stop]
			if not (cut_ends.get(i, 0) & which) or stop != (0 if which == 1 else stop_node[i].size() - 1) or is_join[node] == 1:
				continue
			var tip := node_at[node]
			var before := _place(i, stop_m[i][stop] + (1.0 if which == 1 else -1.0))
			var ahead := net.first_crossing(tip, tip + (tip - before).normalized() * (MapStreetLaying.SHORT_OF_M + MapStreetLaying.SPARE_M), i)
			if not ahead.is_empty() and _is_there(ahead["line"], ahead["line_m"]) and _is_open(tip, ahead["at"]):
				_leave_out(block, "cut back from a parkway, it would stop %.0f m short of %s" % [ahead["m"], _name_of(ahead["line"])])
				return true
			for other in free_ends:
				if other != node and node_at[other].distance_to(tip) < MapStreetLaying.SHORT_OF_M and _is_open(tip, node_at[other]) \
						and net.first_crossing(tip, node_at[other].lerp(tip, 0.01), i).is_empty():
					_leave_out(block, "cut back from a parkway, it would stop %.0f m from the end of another street" % node_at[other].distance_to(tip))
					return true
	return false

## Whether nothing to keep out of lies between two places: no open line, and no ground but for its edge.
func _is_open(from: Vector2, to: Vector2) -> bool:
	return fences.first_crossing(from, to).is_empty() and not _is_deep(from.lerp(to, 0.5)) and not _is_deep(to)

## What a line of the net is called in a note: its name, or what it is.
func _name_of(line: int) -> String:
	return pin_name[line] if pin_name[line] != "" else "a side street"

## Says of a pin that a part of it was cut off after it was laid.
func _tell_cut(id: StringName, its_name: String, where: StringName, note: String) -> void:
	if id == &"":
		return
	for entry in out.changed:
		if entry["id"] == id:
			entry["what"] = "%s, %s" % [entry["what"], note]
			return
	out.changed.append({"id": id, "name": its_name, "area": where, "what": note, "is_part": false})

# --- The layer ---

## Makes a street of each run of blocks that is left of a line, and the joins.
func _file() -> void:
	var count := {}    # a pin -> how many streets it has
	var at_node: Array[Array] = []    # for each node, [street, which of its points] for each street there
	at_node.resize(node_at.size())
	var first_street := out.streets.size()
	var ends_of: Array[PackedInt32Array] = []    # for each street made here, its points that end a block or change its slope
	var stubs_of: Array[Vector2i] = []           # for each street made here, what may be done with a stub at each end
	var cap_of := PackedFloat32Array()           # for each street made here, how steep it may be
	var lowest_of := PackedFloat32Array()        # for each street made here, what it may not be lower than
	var named_by := PackedStringArray()          # for each street made here, what its id begins with, or "" when it has its id
	for block in block_line.size():
		var i := block_line[block]
		var is_first := block_from[block] == 0 or alive[i][block_from[block] - 1] == 0
		if is_first:
			var street := MapStreets.Street.new()
			street.kind = _kind_of(i)
			_put_in(street, area[i])
			street.name = pin_name[i] if kind[i] == PIN else ""
			if kind[i] == PIN:
				count[pin_id[i]] = count.get(pin_id[i], 0) + 1
				# The first street of a pin has the pin's id. Every other street gets its id when its line is whole.
				street.id = pin_id[i] if count[pin_id[i]] == 1 else &""
				named_by.append("" if count[pin_id[i]] == 1 else String(pin_id[i]))
			else:
				named_by.append("%s:%s" % ["st" if street.kind == &"local" else String(street.kind), area[i]])
			street.line.append(points[i][stop_point[i][block_from[block]]])
			street.heights.append(node_height[_first(block)])
			out.streets.append(street)
			ends_of.append(PackedInt32Array([0]))
			stubs_of.append(Vector2i(_stub_at(i, _first(block)), MapStreets.NO_STUB))
			cap_of.append(_cap(block))
			lowest_of.append(_lowest_of(block, _run_end(block)))
			at_node[_first(block)].append([out.streets.size() - 1, 0])
		var street: MapStreets.Street = out.streets[out.streets.size() - 1]
		var start := stop_m[i][block_from[block]]
		# Its heights: one slope from join to join, or the slopes of its profile, with a point where they change.
		var profile: PackedVector2Array = profiles.get(Vector3i(i, block_from[block], block_to[block]),
			PackedVector2Array([Vector2(0.0, node_height[_first(block)]), Vector2(_length(block), node_height[_last(block)])]))
		var knot := 1
		for k in range(stop_point[i][block_from[block]] + 1, stop_point[i][block_to[block]] + 1):
			var metres := points_m[i][k] - start
			while knot < profile.size() - 1 and profile[knot].x <= metres + 0.01:
				if profile[knot].x < metres - 0.01:
					street.line.append(_place(i, start + profile[knot].x))
					street.heights.append(profile[knot].y)
				ends_of[ends_of.size() - 1].append(street.line.size() - (1 if profile[knot].x < metres - 0.01 else 0))
				knot += 1
			street.line.append(points[i][k])
			street.heights.append(lerpf(profile[knot - 1].y, profile[knot].y, clampf((metres - profile[knot - 1].x) / (profile[knot].x - profile[knot - 1].x), 0.0, 1.0)))
		street.heights[street.heights.size() - 1] = node_height[_last(block)]
		ends_of[ends_of.size() - 1].append(street.line.size() - 1)
		stubs_of[stubs_of.size() - 1].y = _stub_at(i, _last(block))
		if is_join[_last(block)] == 1:
			at_node[_last(block)].append([out.streets.size() - 1, street.line.size() - 1])
	# No street keeps a hook, or a point that lies on the one before it. The points where its blocks end and
	# where it changes slope stay where they are, with their heights.
	var metres_of: Array[Dictionary] = []    # for each street made here: each of those points -> how far along it lies
	for k in ends_of.size():
		metres_of.append(_tidy(out.streets[first_street + k], ends_of[k], stubs_of[k], cap_of[k], lowest_of[k]))
		if named_by[k] != "":
			out.streets[first_street + k].id = out.id_at(named_by[k], out.streets[first_street + k].line)
		_tell_by_a_trail(out.streets[first_street + k])
	for node in node_at.size():
		for here: Array in at_node[node]:
			here[1] = metres_of[here[0] - first_street][here[1]]
	for node in node_at.size():
		if is_join[node] == 0:
			continue
		for k in at_node[node].size():
			var here: Array = at_node[node][k]
			if node_road[node] != NONE:
				_join_road(here[0], here[1], node)
			for other: Array in at_node[node].slice(k + 1):
				_join(here[0], here[1], &"", other[0], other[1])
	for entry in out.left_out:
		if entry.has("ends"):
			var ends: Vector2i = entry["ends"]
			entry["is_joined"] = (node_lines[ends.x] > 0 or node_road[ends.x] != NONE) and (node_lines[ends.y] > 0 or node_road[ends.y] != NONE)
			entry.erase("ends")
	_settle_pins(count)

## Says of a street where it is: what its line was laid for, which here is an area.
func _put_in(street: MapStreets.Street, where: StringName) -> void:
	street.area = where

## What is done with a stub at an end of a street of line `i`, at `node`: only a pin has stubs. At an end that
## meets a line the street is drawn to it, and at one that meets nothing the stub is cut off.
func _stub_at(i: int, node: int) -> int:
	return MapStreets.NO_STUB if kind[i] != PIN else MapStreets.DRAWN if is_join[node] == 1 else MapStreets.CUT

## Takes out of a street its hooks (see MapStreets.without_hooks()), and each point nearer than
## MapStreets.POINTS_APART_M to the one before it. The points in `ends` stay where they are, with their heights: of
## two points that are near, the other goes. Between them the street keeps one slope, as it had, along the line it
## then is. `stubs` says what is done with a stub at each end. A street that would then be steeper than `cap_pct`
## or too far from the ground keeps its stubs, and if it would be so still, its hooks too. Gives, for each point
## of `ends`, how far along the street it then lies.
func _tidy(street: MapStreets.Street, ends: PackedInt32Array, stubs: Vector2i, cap_pct: float, lowest: float = -INF) -> Dictionary:
	var is_end := PackedByteArray()
	is_end.resize(street.line.size())
	for k in ends:
		is_end[k] = 1
	ends = PackedInt32Array()    # each once, in their order along the street
	for k in is_end.size():
		if is_end[k] == 1:
			ends.append(k)
	var best_ends := is_end
	for way: Vector2i in [stubs, Vector2i.ZERO]:
		var tidy: Array = MapStreets.without_hooks(street.line, is_end, way)
		if tidy[0] == street.line:
			break
		# The fixed points have the heights they had; an end where a stub was cut off, that of the point it is.
		var heights := PackedFloat32Array()
		for k: int in tidy[0].size():
			heights.append(street.heights[tidy[2][k]] if tidy[1][k] == 1 else 0.0)
		var tried := MapStreets.Street.new()
		tried.line = tidy[0].duplicate()
		tried.heights = heights.duplicate()
		_without_crumbs(tried, tidy[1])
		if _keeps_limits(tried, cap_pct, lowest):
			_tell_tidied(street, tidy[0], tidy[2])
			street.line = tidy[0]
			street.heights = heights
			best_ends = tidy[1]
			break
	var metres := _without_crumbs(street, best_ends)
	var out_m := {}
	var next_end := 0
	for k in best_ends.size():
		if best_ends[k] == 1:
			out_m[ends[next_end]] = metres[k]
			next_end += 1
	return out_m

## Says of a pin's street what the tidying did to it: `line` is what it is to be, and `was` which of its points
## each point of that is.
func _tell_tidied(street: MapStreets.Street, line: PackedVector2Array, was: PackedInt32Array) -> void:
	if street.name == "":
		return
	var id := StringName(String(street.id).get_slice(":", 0) + ":" + String(street.id).get_slice(":", 1))
	var cut_m := 0.0
	for k in range(1, street.line.size()):
		if k <= was[0] or k > was[was.size() - 1]:
			cut_m += street.line[k - 1].distance_to(street.line[k])
	if cut_m > 0.0:
		_tell_cut(id, street.name, street.area, HOOK_CUT % cut_m)
	var off := 0.0
	for p in line:
		off = maxf(off, MapGeo.distance_to_polyline(p, street.line))
	if off >= EASED_TOLD_M:
		_tell_eased(id, street.name, street.area, EASED % off)

## Adds to what is said of a pin that its street was eased.
func _tell_eased(id: StringName, its_name: String, where: StringName, note: String) -> void:
	_tell_cut(id, its_name, where, note)

## Whether a street with these heights is nowhere steeper than `cap_pct` in a hundred, nor farther from the ground
## than a block may be, measured as a block is: every MapStreets.CUT_STEP_M. Nor is it anywhere lower than `lowest`.
func _keeps_limits(street: MapStreets.Street, cap_pct: float, lowest: float = -INF) -> bool:
	for height in street.heights:
		if height < lowest:
			return false
	for k in range(1, street.line.size()):
		var length := street.line[k - 1].distance_to(street.line[k])
		if absf(street.heights[k] - street.heights[k - 1]) > cap_pct / 100.0 * length + 0.005:
			return false
		var steps := maxi(ceili(length / MapStreets.CUT_STEP_M), 1)
		for step in range(1, steps + 1):
			var share := float(step) / steps
			if absf(lerpf(street.heights[k - 1], street.heights[k], share) - field.height_at(street.line[k - 1].lerp(street.line[k], share))) > MapStreets.CUT_M - MapStreets.CUT_SPARE_M:
				return false
	return true

## Takes out of a street each point nearer than MapStreets.POINTS_APART_M to the one before it, with its height.
## The points marked in `is_end` are kept. Between them the street keeps one slope along the line it is. Gives how
## far along the street, as it then is, each point it had lies: one that is gone, where the point that stands for it
## lies.
func _without_crumbs(street: MapStreets.Street, is_end: PackedByteArray) -> PackedFloat32Array:
	var kept := PackedInt32Array()    # the points that stay
	var stands := PackedInt32Array()  # for each point, which of the kept stands for it
	stands.resize(street.line.size())
	for k in street.line.size():
		if is_end[k] == 1:
			while not kept.is_empty() and is_end[kept[kept.size() - 1]] == 0 and street.line[kept[kept.size() - 1]].distance_to(street.line[k]) < MapStreets.POINTS_APART_M:
				kept.remove_at(kept.size() - 1)
			# What stood for points that are gone now stands no more: this one does.
			for before in range(k - 1, -1, -1):
				if stands[before] < kept.size():
					break
				stands[before] = kept.size()
		elif not kept.is_empty() and street.line[kept[kept.size() - 1]].distance_to(street.line[k]) < MapStreets.POINTS_APART_M:
			stands[k] = kept.size() - 1
			continue
		stands[k] = kept.size()
		kept.append(k)
	var line := PackedVector2Array()
	var heights := PackedFloat32Array()
	var along := PackedFloat32Array()
	for k in kept:
		along.append(along[along.size() - 1] + line[line.size() - 1].distance_to(street.line[k]) if not line.is_empty() else 0.0)
		line.append(street.line[k])
		heights.append(street.heights[k])
	var before := 0    # the last of `ends` so far, among the points that stay
	for k in range(1, kept.size()):
		if is_end[kept[k]] == 1:
			for between in range(before + 1, k):
				heights[between] = lerpf(heights[before], heights[k], (along[between] - along[before]) / (along[k] - along[before]))
			before = k
	street.line = line
	street.heights = heights
	var metres := PackedFloat32Array()
	for k in stands:
		metres.append(along[k])
	return metres

## What the streets made of a line of the net are.
func _kind_of(_line: int) -> StringName:
	return &"local"

## Files the join of a street with the road at a node.
func _join_road(street: int, street_m: float, node: int) -> void:
	_join(street, street_m, map.roads.roads[node_road[node]].id, NONE, node_road_m[node])

## Makes the lists true of the pins as they are in the end. A pin that lost blocks is laid in part, and says so
## in `changed`. One with no block left is left out, with the reasons of its blocks, and is in `changed` no more;
## nor are the pins that were laid as one street with it.
func _settle_pins(streets_of: Dictionary) -> void:
	var lost := {}    # the id of a pin -> [metres left out, the reasons]
	for entry in out.left_out:
		if entry["what"] == &"block" and entry["pin"] != &"":
			if not lost.has(entry["pin"]):
				lost[entry["pin"]] = [0.0, PackedStringArray()]
			lost[entry["pin"]][0] += entry["length_m"]
			if not lost[entry["pin"]][1].has(entry["why"]):
				lost[entry["pin"]][1].append(entry["why"])
	for id: StringName in lost:
		var pin: Dictionary = pins_laid[id]
		var ids: Array[StringName] = [id]
		for other: Dictionary in pin["with"]:
			ids.append(other["id"])
		if streets_of.get(id, 0) == 0:
			out.changed = out.changed.filter(func(entry: Dictionary) -> bool: return not ids.has(entry["id"]))
			_pin_out(pin, "it was laid, and every block of it was then left out: %s" % "; ".join(lost[id][1]))
			continue
		var note := "%.0f m of it left out block by block: %s" % [lost[id][0], "; ".join(lost[id][1])]
		var is_listed := false
		for entry in out.changed:
			if ids.has(entry["id"]):
				entry["is_part"] = true
				if entry["id"] == id:
					entry["what"] = "%s, %s" % [entry["what"], note]
					is_listed = true
		if not is_listed:
			out.changed.append({"id": id, "name": pin["name"], "area": pin["area"], "what": note, "is_part": true})
	# How much of each pin lies there now, against what the table has of it: an end fitted to a junction may
	# take up to MapStreets.PIN_SHORT_M from it, and more than that is a pin laid in part, whatever took it.
	var metres := {}
	for street in out.streets:
		if street.name != "":
			var of_pin := StringName(String(street.id).get_slice(":", 0) + ":" + String(street.id).get_slice(":", 1))
			metres[of_pin] = float(metres.get(of_pin, 0.0)) + MapGeo.polyline_length(street.line)
	for id: StringName in metres:
		var pin: Dictionary = pins_laid[id]
		var ids: Array[StringName] = [id]
		var table := MapGeo.polyline_length(map.warp.line_to_game(pin["line"]))
		for other: Dictionary in pin["with"]:    # its line is theirs too, made one
			ids.append(other["id"])
		var is_short: bool = metres[id] < table - MapStreets.PIN_SHORT_M
		var own := {}
		for entry in out.changed:
			if ids.has(entry["id"]):
				entry["is_part"] = entry["is_part"] or is_short
				if entry["id"] == id:
					own = entry
		if own.is_empty() and is_short:
			own = {"id": id, "name": pin["name"], "area": pin["area"], "what": "", "is_part": true}
			out.changed.append(own)
		if own.is_empty() or not own["is_part"]:
			continue
		# What it says of itself: the metres that lie there, and why the rest does not, when no note has said.
		var notes: PackedStringArray = String(own["what"]).split(", ", false)
		var told := 0.0    # the metres that its notes say are not laid
		var is_cut := false
		for note in notes:
			if note.contains(" m of it lie in or beyond the water") or note.contains(" m of it lie along the road") or note.contains(" m of it lie within "):
				told += float(note)
			is_cut = is_cut or note.contains("cut ") or note.contains("left out")
		if not is_cut and table - metres[id] - told > MapStreets.PIN_MOVE_M:
			notes.append(SHORT_ENDS % TAIL_M)
		if roundi(minf(metres[id], table)) < roundi(table):    # nothing of metres when none is missing
			notes.append(LAID_M % [minf(metres[id], table), table])
		own["what"] = ", ".join(notes)
	# Which pins keep 30 m from a line and not 40 m, as they lie now: among the roads and the pins' streets
	# that are left, each measured along itself and each other pin's street along that one. Of a pin that is kept
	# beside a line and is nearer to it than 30 m, that is said instead.
	var road_lines := beside.lines.slice(0, first_beside)
	beside = Net.new()
	beside_name.resize(first_beside)
	for line in road_lines:
		beside.add(line)
	var theirs: Array[MapStreets.Street] = []
	for street in out.streets:
		if street.name != "":
			theirs.append(street)
			beside.add(street.line)
			beside_name.append(street.name)
	var near := {}    # the id of a pin -> the names of what it keeps 30 m from
	var nearer := {}  # the id of a pin that is kept beside a line -> the names of what it is nearer to than that
	for k in theirs.size():
		var id := StringName(String(theirs[k].id).get_slice(":", 0) + ":" + String(theirs[k].id).get_slice(":", 1))
		own_name = theirs[k].name
		# Line by line: within 40 m of one line and then of another is beside neither.
		var names := PackedStringArray()
		var reach := _box_of(theirs[k].line).grow(MapStreets.PIN_APART_M)
		var lines := {}
		for stretch in beside.near(reach):
			lines[beside.line_of[stretch]] = true
		for its: int in lines:
			if kept_beside.has(id):
				var nearest := _beside_among(theirs[k].line, beside, NONE, MapStreetLaying.NEAR_M, MapStreets.PIN_BESIDE_FOR_M, its)
				if nearest["m"] > MapStreets.PIN_BESIDE_FOR_M:
					var so_far: PackedStringArray = nearer.get(id, PackedStringArray())
					if not so_far.has(nearest["name"]):
						so_far.append(nearest["name"])
					nearer[id] = so_far
					continue
			var by := _beside_among(theirs[k].line, beside, NONE, MapStreets.PIN_APART_M, MapStreets.PIN_BESIDE_FOR_M, its)
			if by["m"] > MapStreets.PIN_BESIDE_FOR_M and not names.has(by["name"]):
				names.append(by["name"])
		var alone := Net.new()
		alone.add(theirs[k].line)
		for other in theirs:
			if other.name != own_name and not names.has(other.name) and reach.intersects(_box_of(other.line)) \
					and _beside_among(other.line, alone, NONE, MapStreets.PIN_APART_M, MapStreets.PIN_BESIDE_FOR_M)["m"] > MapStreets.PIN_BESIDE_FOR_M:
				names.append(other.name)
		if not near.has(id):
			near[id] = PackedStringArray()
		for name in names:
			if not near[id].has(name):
				near[id].append(name)
	for id: StringName in near:
		var notes := PackedStringArray()
		if nearer.has(id):
			notes.append(KEPT_BESIDE % [" and ".join(nearer[id]), MapStreetLaying.NEAR_M])
		if not near[id].is_empty():
			notes.append(KEEPS_30 % [MapStreetLaying.NEAR_M, " and ".join(near[id]), MapStreets.PIN_APART_M])
		if notes.is_empty():
			continue
		var note := ", ".join(notes)
		var is_listed := false
		for entry in out.changed:
			if entry["id"] == id:
				entry["what"] = note if entry["what"] == "" else "%s, %s" % [entry["what"], note]
				is_listed = true
		if not is_listed:
			out.changed.append({"id": id, "name": pins_laid[id]["name"], "area": pins_laid[id]["area"], "what": note, "is_part": false})

func _join(street: int, street_m: float, with_road: StringName, with_street: int, with_m: float) -> void:
	var join := MapStreets.Join.new()
	join.street = street
	join.street_m = street_m
	join.with_road = with_road
	join.with_street = with_street
	join.with_m = with_m
	out.joins.append(join)

static func _box_of(line: PackedVector2Array) -> Rect2:
	var box := Rect2(line[0], Vector2.ZERO)
	for p in line:
		box = box.expand(p)
	return box

## The nearest of the eight winds to a direction of the game.
static func _wind(way: Vector2) -> String:
	return ["east", "south-east", "south", "south-west", "west", "north-west", "north", "north-east"][posmod(roundi(way.angle() / (PI / 4.0)), 8)]
