class_name MapStreets
extends RefCounted
## The side streets of the map: a layer of its own, which the roads drawn by hand and the drive times know nothing of.
## make() lays it on a built map: first the streets pinned by name, each where the reference table has it, then
## the pattern, area by area, grown from the roads, the pins and the streets laid before. Then it cuts out of them
## what lies nearer a parkway or a ramp than clear_of() allows, finds where they all meet, gives every join a
## height, and leaves out each block that is too steep or too far from the ground, with what that leaves hanging.
## MapStreetMaking does that work, and MapStreetHeights the part of it that is about joins and heights. After them, and
## without moving any, come the drives of a park and the paths of the parks that ask for them, which MapFootWays lays,
## and the city steps, which MapCitySteps lays.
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
## A street by the water is laid no lower than the lowest road within MapRiverside.REACH_M less this of it, and it
## counts as by the water when it would be so this many metres from where it lies: the tidying may move a point of
## it, though not so far.
const BY_WATER_SPARE_M := 10.0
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
## A pin that the map file keeps beside another line (`keep_beside` of its area) is neither moved nor cut for that,
## unless it would lie nearer to the line than this, for more than PIN_NEAR_FOR_M.
const KEPT_NEAR_M := 15.0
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
## Where a pin runs beside other lines, a stretch is cut out of it no more than this many times. An end of it that
## another line only runs beside the tip of is drawn back a step at a time, for as long as the pin has lost fewer metres
## than this by it.
const PIN_CUTS := 4
const PIN_DRAWN_BACK_M := 20.0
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
## No two points of a street that follow each other are nearer than this. A point so near another says nothing of
## where the street runs, and a height of its own there is a step in the street.
const POINTS_APART_M := 0.5
## A street, a drive or a path turns no more than BEND_DEG within BEND_OVER_M, unless it is a jog: a car cannot, and
## where a line of the table does, it is a corner that the condensing of the map has pressed together.
const BEND_DEG := 100.0
const BEND_OVER_M := 10.0
## Such a bend is opened out to a curve of this radius, with a point every BEND_STEP_M: within BEND_OVER_M it then
## turns 86 degrees at most.
const BEND_RADIUS_M := 8.0
const BEND_STEP_M := 2.0
## A jog is a step to one side, as Thomas Street has one where it crosses a road: within JOG_OVER_M the line turns
## and turns back to the direction it had, to within JOG_DEG, a lane or more to one side, and between the two it
## never runs more back than across, which is JOG_BACK_DEG. It stays as the table has it.
const JOG_OVER_M := 15.0
const JOG_DEG := 20.0
const JOG_BACK_DEG := 135.0
## A line runs straight through a point where it turns less than this.
const STRAIGHT_DEG := 5.0
## A stub is a stretch across at the end of a pinned street: within STUB_M of the end, which is as far as the
## fitting of pins carries an end on, the line turns STUB_DEG or more, so that the stretch goes less than half its
## length the way the street runs. The street is drawn to its end instead (DRAWN), over DRAWN_TIMES the way there
## to one side and no less than DRAWN_LEAST_M, which is a slant of 27 degrees at most; it is left when it has not
## half as much room before its next fixed point. That is for an end that meets a line, which must stay where it
## is. At an end that meets nothing a turn under BEND_DEG is the street's own, and is left; a sharper one there
## that cannot be opened out is what a cut left of a street that came back on itself, and the stub is cut off
## (CUT), when the street then still runs MapStreetLaying.FREE_END_M to its next fixed point.
## Over twice the way and not more, because over three times Tabor Street takes Esplen's share of ground near a
## street to 0.74, under the 0.75 it must have; over twice it is 0.76.
const STUB_M := 25.0
const STUB_DEG := 60.0
enum { NO_STUB, DRAWN, CUT }
const DRAWN_TIMES := 2.0
const DRAWN_LEAST_M := 20.0
## In what without_hooks() gives: a point the line did not have.
const NO_POINT := -1
## No side street, path or flight of steps comes nearer to a landmark's footprint than this, with so much to spare
## for rounding.
const LANDMARK_CLEAR_M := 6.0
const LANDMARK_SPARE_M := 0.1
## A lane of a road is this wide, and a side street has one each way.
const LANE_M := 3.0
## How wide each kind of street is: a side street or a drive has a lane each way. A path or a flight of steps is as
## wide as two people side by side: the 2 m is our own figure, which no plan gives, until stage 2b sets it.
const WIDTH_M: Dictionary = {&"local": 2.0 * LANE_M, &"path": 2.0, &"steps": 2.0}
## The shoulder and the barrier of a parkway or a ramp, between its lanes and the edge of a street beside it: as wide
## as a lane. Less, and a street's kerb would be the parkway's; more takes streets from the neighborhoods that lie
## against a parkway, Downtown and the North Shore first.
const VERGE_M := 3.0
## The bike trails, which no side street runs beside: nearer than TRAIL_APART_M for more than TRAIL_FOR_M. A street
## so near a trail is the trail drawn twice, and of the two the trail is the one that is there. 25 m is a street's
## half width, a trail's, and a row of lots between them; 40 m is what a pin may run beside a road. The short ways
## that lead to a trail from a street are not among them: a street comes to those.
const BIKE_TRAILS: Array[StringName] = [&"strip_trail", &"great_allegheny_passage", &"great_allegheny_passage_south"]
const TRAIL_APART_M := 25.0
const TRAIL_FOR_M := 40.0
## The roads whose centre line a street keeps clear_of() from, where they are on the ground.
const KEPT_CLEAR_OF: Array[StringName] = [&"parkway", &"ramp"]
## A block is measured against the ground this often along its length: every metre, so that it is CUT_M from
## the ground nowhere, and not only at places a few metres apart.
const CUT_STEP_M := 1.0

## One side street of the built map.
class Street:
	## The pin's id, or "st:<area>:<x>_<y>", "path:<ground>:<x>_<y>", "steps:<area>:<x>_<y>": see MapStreets.id_at()
	var id: StringName
	## Who may use it. &"local": cars, bikes and feet, a side street or a drive of a park. &"path": bikes and feet.
	## &"steps": feet alone, and a bike that is carried.
	var kind: StringName
	var name: String            # "" for all but a pin
	var area: StringName        # the area it is in, or &"" for a path or a drive of a park
	var ground: StringName      # the park that a path or a drive lies in, or &"" for all else. An area and a park
	                            # may have one id, so the id alone does not tell which is meant.
	var line: PackedVector2Array
	var heights: PackedFloat32Array   # one for each point of line

## A place where a street meets a road or another street. The metres are numbers of 32 bits, as the points of a
## line are: see single().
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
			_taken.append(MapGeo.Ring.new(MapGeo.footprint(map.landmarks_game[landmark["id"]], landmark["footprint_m"], landmark["bearing_deg"])))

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
		for on_ground in road.on_ground():
			var piece := road.piece(on_ground[0], on_ground[1])
			_roads.add(piece)
			_ways.add(piece)

	func _is_usable(at: Vector2) -> bool:
		return (not _is_in(at, _water) or _is_in(at, _islands)) and not _is_in(at, _taken) and _ground.rise(at).length() * 100.0 <= FILL_PCT

	static func _is_in(at: Vector2, rings: Array[MapGeo.Ring]) -> bool:
		for ring in rings:
			if ring.has(at):
				return true
		return false

## A hash of what the layer was laid from, and what of the reference table that was: see MapStreetFile.stamp(). Both
## are empty for a layer that was not laid from a folder.
var made_from := ""
var reads := PackedStringArray()
## The ids that id_at() has given in this layer.
var ids_given: Dictionary = {}
var streets: Array[Street] = []
## Each place where a street meets a road, once, and each where two streets meet, once: with the earlier street as
## `street`. Where several lines meet at one place there is one for each street with the road, and one for each two
## streets. Where two roads meet there, the join names one of them. Drives, paths and steps have joins as streets do.
var joins: Array[Join] = []
## What was not laid, as {id, name, area, why, what}. `what` is &"pin" for a pin of the reference table of which
## nothing is laid, with its id and name: one that could not be laid, or one that was laid and then lost every
## block. Or it is &"block": a stretch of a street between two joins that was laid and then left out, with an
## id of its own ("out:<area>:<x>_<y>", see id_at()), and with the name of its pin and that pin's id as `pin` ("" and &"" for a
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
	MapCitySteps.new(map, out).run()
	for join in out.joins:
		join.street_m = single(join.street_m)
		join.with_m = single(join.with_m)
	for entry in out.left_out + out.changed:
		for key: String in entry:
			if entry[key] is float:
				entry[key] = single(entry[key])
	return out

## An id for a line of this layer that has none from the reference table: `of`, which says what it is and the area
## or ground it is in ("st:shadyside", "steps:troy_hill", "out:a_park"; for a later piece of a pin, the pin's id), and
## the middle of the line in whole metres east and south, as in "st:shadyside:1840_-312". So a line keeps its id for
## as long as it lies where it lies, whatever is laid or left out elsewhere, and no id is made by counting. Should
## two lines of one area have their middles in the same metre, the later gets ":2" behind it, which the real map
## does not need.
func id_at(of: String, line: PackedVector2Array) -> StringName:
	var middle := place_on(line, MapGeo.polyline_length(line) * 0.5).round()
	var id := "%s:%d_%d" % [of, int(middle.x), int(middle.y)]
	var again := 2
	while ids_given.has(id):
		id = "%s:%d_%d:%d" % [of, int(middle.x), int(middle.y), again]
		again += 1
	ids_given[id] = true
	return StringName(id)

## What the side streets keep out of round a landmark: its footprint, and LANDMARK_CLEAR_M on every side of it.
## The laying keeps out of this ring. The check of the layer measures from the footprint itself: see
## MapStreetChecks.by_a_landmark().
static func kept_clear(map: BuiltMap, landmark: Dictionary) -> PackedVector2Array:
	var size: Vector2 = landmark["footprint_m"] + Vector2.ONE * 2.0 * (LANDMARK_CLEAR_M + LANDMARK_SPARE_M)
	return MapGeo.footprint(map.landmarks_game[landmark["id"]], size, landmark["bearing_deg"])

## The footprint of a landmark, which nothing of the layer enters. With `less`, the ring is that much smaller on
## every side: for the check, which allows for rounding.
static func footprint_of(map: BuiltMap, landmark: Dictionary, less: float = 0.0) -> PackedVector2Array:
	return MapGeo.footprint(map.landmarks_game[landmark["id"]], landmark["footprint_m"] - Vector2.ONE * 2.0 * less, landmark["bearing_deg"])

## Whether a street keeps the ground round a landmark clear as well as its footprint (see kept_clear()). One with a
## name does not: it lies where the city has it, and the map file puts no landmark nearer to one than it stands.
## And a trailhead's lot has nothing round it for any street, as it lies beside the path it is for.
static func keeps_clear_of(landmark: Dictionary, is_named: bool) -> bool:
	return not is_named and landmark["kind"] != &"trailhead"

## The closed rings that nothing of the layer is laid in, each as {ring, name, ground}: the water inside its banks,
## the grounds, and the footprints of the landmarks, in that order. `ground` is the id of a ground, and &"" for the
## rest. The streets of an area keep out of them all. A drive or a path of a park (`in_a_park`) keeps out of all
## but the grounds that have paths. The laying takes them from here, and so does the check of the layer.
static func kept_out_of(map: BuiltMap, in_a_park: bool) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for bank in map.banks_game:
		out.append({"ring": bank, "name": "the water", "ground": &""})
	for ground in map.data.grounds:
		if in_a_park and ground.has("paths_m"):
			continue
		var ring: PackedVector2Array = map.grounds_game[ground["id"]].duplicate()
		if ring[0] != ring[ring.size() - 1]:
			ring.append(ring[0])
		out.append({"ring": ring, "name": ground["name"], "ground": ground["id"]})
	for landmark in map.data.landmarks:
		out.append({"ring": footprint_of(map, landmark), "name": landmark["name"], "ground": &""})
	return out

## A number as 32 bits keep it. Every number of a layer is one of these: its points and heights are kept so, and what
## is measured along them is no finer. So the layer can be written to a file and read back as it was: see MapStreetFile.
static func single(value: float) -> float:
	return PackedFloat32Array([value])[0]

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
## among them. Nor is it anywhere lower than `lowest`.
## Empty when no such heights are found.
static func profile_over(under: PackedFloat32Array, length: float, from_h: float, to_h: float, cap_pct: float, lowest: float = -INF) -> PackedVector2Array:
	var profile := PackedVector2Array([Vector2(0.0, from_h), Vector2(length, to_h)])
	if beyond_of(profile, under, cap_pct, lowest) <= 0.0:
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
					var beyond := beyond_of(profile, under, cap_pct, lowest)
					profile[k].y = before
					if beyond < least - 0.001:
						least = beyond
						best = tried
				is_changed = is_changed or absf(best - profile[k].y) > 0.001
				profile[k].y = best
			if not is_changed:
				break
		if beyond_of(profile, under, cap_pct, lowest) <= 0.0:
			return profile
	return PackedVector2Array()

## How far heights along a block are beyond its limits, in metres: the rise each stretch has more than its slope
## allows, and how much farther than CUT_M less CUT_SPARE_M the block is above or below the ground at its worst.
## And what it is lower than `lowest` at its worst.
static func beyond_of(profile: PackedVector2Array, under: PackedFloat32Array, cap_pct: float, lowest: float = -INF) -> float:
	var length := profile[profile.size() - 1].x
	var short := 0.0
	for knot in profile:
		short = maxf(short, lowest - knot.y)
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
	return over + maxf(off - CUT_M + CUT_SPARE_M, 0.0) + short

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

## The bends of a line that are too sharp for a street, each as (its first point, its last): the points between
## which it turns more than BEND_DEG within BEND_OVER_M, but for the turns of a jog. A point the line runs straight
## through starts no bend.
static func bends_of(line: PackedVector2Array) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var along := PackedFloat32Array([0.0])
	var turn := PackedFloat32Array([0.0])
	for k in range(1, line.size()):
		along.append(along[k - 1] + line[k - 1].distance_to(line[k]))
		turn.append(_turn_at(line, k))
	var a := 1
	while a < line.size() - 1:
		var net := 0.0
		var last := a
		for b in range(a, line.size() - 1):
			if along[b] - along[a] > BEND_OVER_M:
				break
			net += turn[b]
			if absf(net) > BEND_DEG:
				var from := a
				while from < b and absf(turn[from]) < STRAIGHT_DEG:
					from += 1
				if not _is_jog(line, turn, along, from, b):
					out.append(Vector2i(from, b))
					last = b
				break
		a = last + 1
	return out

## How far a line turns at one of its points, in degrees: 0 at its ends, and where two of its points are one.
static func _turn_at(line: PackedVector2Array, k: int) -> float:
	if k <= 0 or k >= line.size() - 1 or line[k].distance_to(line[k - 1]) < 0.001 or line[k].distance_to(line[k + 1]) < 0.001:
		return 0.0
	return rad_to_deg((line[k] - line[k - 1]).angle_to(line[k + 1] - line[k]))

## Whether the turns from point `a` to point `b` of a line are part of a jog: see JOG_OVER_M.
static func _is_jog(line: PackedVector2Array, turn: PackedFloat32Array, along: PackedFloat32Array, a: int, b: int) -> bool:
	for first in range(a, 0, -1):
		if along[b] - along[first] > JOG_OVER_M:
			break
		var came := (line[first] - line[first - 1]).normalized()
		var net := 0.0
		var most := 0.0
		for last in range(first, line.size() - 1):
			if along[last] - along[first] > JOG_OVER_M:
				break
			net += turn[last]
			most = maxf(most, absf(net))
			if last >= b and absf(net) <= JOG_DEG and most <= JOG_BACK_DEG and absf(came.cross(line[last] - line[first])) >= LANE_M:
				return true
	return false

## A street's line without its hooks: [the line, which of its points are fixed, which point of the line as it was
## each is]. `fixed` says which points may not be moved or taken out, 1 for each: its ends, its joins and where it
## changes slope. They are there afterwards in the same order. A point that was moved is the point it was, and one
## that is new is NO_POINT. What is done, in this order:
##   - A stub at an end is taken out: see STUB_M. `stubs` says of its start (x) and its end (y) how: NO_STUB,
##     DRAWN or CUT. One that is cut off is cut off last, when the bend there could not be opened out: the end is
##     then the point where the stub turned, and it is fixed.
##   - A kink or a fold, where the line turns sharply and within JOG_OVER_M turns back to the direction it had
##     without being a jog, loses the points between: it runs straight on.
##   - Any other bend too sharp for a street is opened out to a curve of BEND_RADIUS_M, which lies inside the bend.
## A bend with a fixed point in it is a corner at a join and stays. So does one that would have to be moved farther
## than a pin may be, PIN_MOVE_M, which is one of more than 139 degrees, and one with a fixed point or an end of
## the line where the curve would lie.
static func without_hooks(line: PackedVector2Array, fixed: PackedByteArray, stubs: Vector2i) -> Array:
	var was := PackedInt32Array(range(line.size()))
	for is_start: bool in [true, false]:
		if (stubs.x if is_start else stubs.y) == DRAWN:
			var drawn := _without_stub(line, fixed, was, is_start, false)
			line = drawn[0]
			fixed = drawn[1]
			was = drawn[2]
	for again in 4:    # what is done to one bend may leave a little of it, or show another
		var is_changed := false
		var bends := bends_of(line)
		for n in range(bends.size() - 1, -1, -1):    # from the last, so that the points before keep their places
			var a := bends[n].x
			var b := bends[n].y
			if fixed.slice(a, b + 1).has(1):
				continue
			var kink := _kink_about(line, a, b)
			var made := [PackedVector2Array(), PackedByteArray(), PackedInt32Array()]
			if kink.x >= 0:
				for k in line.size():
					if k < kink.x or k > kink.y or fixed[k] == 1:
						made[0].append(line[k])
						made[1].append(fixed[k])
						made[2].append(was[k])
			else:
				made = _curve_through(line, fixed, was, a, b)
			if made[0].size() >= 2 and made[0] != line:
				line = made[0]
				fixed = made[1]
				was = made[2]
				is_changed = true
		if not is_changed:
			break
	for is_start: bool in [true, false]:
		if (stubs.x if is_start else stubs.y) == CUT:
			var cut := _without_stub(line, fixed, was, is_start, true)
			line = cut[0]
			fixed = cut[1]
			was = cut[2]
	return [line, fixed, was]

## The points about the bend from `a` to `b` between which a line turns and turns back: the fewest, within
## JOG_OVER_M, after which it has the direction it had to within JOG_DEG. (-1, -1) when it does not turn back.
static func _kink_about(line: PackedVector2Array, a: int, b: int) -> Vector2i:
	var along := PackedFloat32Array([0.0])
	for k in range(1, line.size()):
		along.append(along[k - 1] + line[k - 1].distance_to(line[k]))
	var best := Vector2i(-1, -1)
	for first in range(a, 0, -1):
		if along[b] - along[first] > JOG_OVER_M:
			break
		var net := 0.0
		for last in range(first, line.size() - 1):
			if along[last] - along[first] > JOG_OVER_M:
				break
			net += _turn_at(line, last)
			if last >= b and absf(net) <= JOG_DEG and (best.x < 0 or last - first < best.y - best.x):
				best = Vector2i(first, last)
	return best

## A line with the bend from point `a` to point `b` made a curve, or the line as it is when that cannot be, in the
## form of without_hooks().
static func _curve_through(line: PackedVector2Array, fixed: PackedByteArray, was: PackedInt32Array, a: int, b: int) -> Array:
	var along := PackedFloat32Array([0.0])
	for k in range(1, line.size()):
		along.append(along[k - 1] + line[k - 1].distance_to(line[k]))
	var net := 0.0
	for k in range(a, b + 1):
		net += _turn_at(line, k)
	var half := deg_to_rad(absf(net)) / 2.0
	if half >= PI / 2.0 - 0.01 or BEND_RADIUS_M * (1.0 / cos(half) - 1.0) > PIN_MOVE_M:
		return [line, fixed, was]
	var comes := (line[a] - line[a - 1]).normalized()
	var goes := (line[b + 1] - line[b]).normalized()
	# The corner the two legs would have, and how far from it the curve leaves each of them.
	var crossing: Variant = Geometry2D.line_intersects_line(line[a], comes, line[b], goes) if a != b else line[a]
	if crossing == null:
		return [line, fixed, was]
	var corner: Vector2 = crossing
	var reach := BEND_RADIUS_M * tan(half)
	var from_m := along[a] - (reach - (corner - line[a]).dot(comes))
	var to_m := along[b] + (reach - (line[b] - corner).dot(goes))
	if from_m <= 0.0 or to_m >= along[along.size() - 1] or from_m >= along[a] or to_m <= along[b]:
		return [line, fixed, was]
	for k in line.size():
		if fixed[k] == 1 and along[k] > from_m - POINTS_APART_M and along[k] < to_m + POINTS_APART_M:
			return [line, fixed, was]
	var out := PackedVector2Array()
	var out_fixed := PackedByteArray()
	var out_was := PackedInt32Array()
	var start := place_on(line, from_m)
	var end := place_on(line, to_m)
	for k in line.size():
		if along[k] < from_m and line[k].distance_to(start) >= POINTS_APART_M:
			out.append(line[k])
			out_fixed.append(fixed[k])
			out_was.append(was[k])
	var way := (start - out[out.size() - 1]).normalized()
	out.append(start)
	out_fixed.append(0)
	out_was.append(NO_POINT)
	var chord := end - start
	var swing := way.angle_to(chord)    # the curve turns twice as far as its chord lies off the way it starts
	if absf(swing) > 0.01:
		var radius := chord.length() / (2.0 * sin(absf(swing)))
		var centre := start + way.rotated(signf(swing) * PI / 2.0) * radius
		var parts := maxi(ceili(radius * 2.0 * absf(swing) / BEND_STEP_M), 1)
		for part in range(1, parts):
			out.append(centre + (start - centre).rotated(2.0 * swing * part / parts))
			out_fixed.append(0)
			out_was.append(NO_POINT)
	out.append(end)
	out_fixed.append(0)
	out_was.append(NO_POINT)
	for k in line.size():
		if along[k] > to_m and line[k].distance_to(end) >= POINTS_APART_M:
			out.append(line[k])
			out_fixed.append(fixed[k])
			out_was.append(was[k])
	return [out, out_fixed, out_was]

## A line without the stub at one of its ends, or the line as it is when it has none there or has not the room, in
## the form of without_hooks(): see STUB_M. Cut off, the line starts where it has turned. Else the end stays where
## it is, and the line is drawn to it from the place where it is nearest to the end after the stub.
static func _without_stub(line: PackedVector2Array, fixed: PackedByteArray, was: PackedInt32Array, is_start: bool, is_cut: bool) -> Array:
	var same := [line, fixed, was]
	if not is_start:
		line = line.duplicate()
		fixed = fixed.duplicate()
		was = was.duplicate()
		line.reverse()
		fixed.reverse()
		was.reverse()
	var along := PackedFloat32Array([0.0])
	for k in range(1, line.size()):
		along.append(along[k - 1] + line[k - 1].distance_to(line[k]))
	var length := along[along.size() - 1]
	for a in range(1, line.size() - 1):
		if along[a] > STUB_M or fixed[a] == 1:
			break
		var net := 0.0
		var b := a
		var least_turn := BEND_DEG if is_cut else STUB_DEG
		while b < line.size() - 1 and along[b] - along[a] <= BEND_OVER_M and fixed[b] == 0 and absf(net) < least_turn:
			net += _turn_at(line, b)
			b += 1
		if absf(net) < least_turn:
			continue
		# The place after the stub that is nearest the end, no farther on than the stub is long and before the
		# next fixed point; and the room from there to that point.
		var from := b - 1
		var room_to := length
		for k in range(from + 1, line.size()):
			if fixed[k] == 1:
				room_to = along[k]
				break
		if is_cut:
			if room_to - along[from] < MapStreetLaying.FREE_END_M + MapStreetLaying.SPARE_M:
				return same
			var cut := [line.slice(from), fixed.slice(from), was.slice(from)]
			cut[1][0] = 1
			if not is_start:
				for list: Variant in cut:
					list.reverse()
			return cut
		var nearest := along[from]
		var least := line[from].distance_to(line[0])
		for step in range(1, ceili(minf(along[from], room_to - along[from])) + 1):
			var metres := minf(along[from] + step, room_to)
			if place_on(line, metres).distance_to(line[0]) < least:
				least = place_on(line, metres).distance_to(line[0])
				nearest = metres
		var over := minf(maxf(least * DRAWN_TIMES, DRAWN_LEAST_M), room_to - nearest)
		if over < least * DRAWN_TIMES / 2.0 or least < POINTS_APART_M:
			return same
		var out := [PackedVector2Array([line[0]]), PackedByteArray([fixed[0]]), PackedInt32Array([was[0]])]
		var by := line[0] - place_on(line, nearest)
		for k in line.size():
			if along[k] > nearest + POINTS_APART_M:
				out[0].append(line[k] + by * maxf(1.0 - (along[k] - nearest) / over, 0.0))
				out[1].append(fixed[k])
				out[2].append(was[k])
		if not is_start:
			for list: Variant in out:
				list.reverse()
		return out
	return same

## A line moved sideways by `by` metres, to the right of its direction, or to the left for less than 0.
static func moved(line: PackedVector2Array, by: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in line.size():
		var before := (line[i] - line[i - 1]).normalized() if i > 0 else (line[1] - line[0]).normalized()
		var after := (line[i + 1] - line[i]).normalized() if i < line.size() - 1 else before
		var across := (before.orthogonal() + after.orthogonal()).normalized()
		out.append(line[i] - across * by / maxf(across.dot(before.orthogonal()), 0.5))
	return out
