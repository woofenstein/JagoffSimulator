class_name MapStreetLaying
extends RefCounted
## The work of one MapStreets.lay(): fills one piece of ground with side streets. They grow outward from the roads
## and streets that are there already, the seeds: cross streets are set out from them a block's length apart, at right
## angles or in the direction of the ground's field where that is near the right angle, then streets along them a
## block's depth apart. On level ground a street holds its direction and turns only to one of the field that lasts; on
## a hillside it follows the field.

const NEAR_M := 30.0
const JUNCTION_M := 25.0
const FREE_END_M := 40.0
## A street may leave its ground by this much to meet a road or a street, and may start from one this far outside:
## the outlines of neighbours do not meet exactly, and a road on the edge of two is not exactly on either's.
const EDGE_REACH_M := 20.0

## The rules above are kept with this much to spare, for rounding and for what a line loses when it is made simpler.
const SPARE_M := 2.0
## A free end does not stop this near a line straight ahead of it: it goes on to end on that line, or is cut back.
const SHORT_OF_M := 25.0
const ALONG_M := 4.0
## A street stops where it would run beside another line nearer than this. More than NEAR_M, so that streets that
## draw together stop before they are a sliver apart.
const BESIDE_M := 35.0
## Two lines run beside each other when their directions are no further apart than this. One more degree and they
## cross or meet instead, so no street meets another at a sharper angle.
const BESIDE_DEG := 50.0
## A street is grown this far at a time, and turns no more than this in one such step.
const STEP_M := 10.0
const TURN_DEG := 8.0
## How many more times at most streets are set out from every line, after the first.
const SWEEPS := 4
## A street runs straight while the field is no further off its direction than this: a bend is not worth so little.
const HOLD_DEG := 12.0
## On level ground it also runs straight where the field is further off than this. A quarter turn of the field
## counts for nothing, so no direction is further off than 45 degrees, and one this far off is as near to the next
## of the field's four: it is another grid, that of another road, and the street keeps to its own.
const OTHER_GRID_DEG := 33.0
const AHEAD_M := 30.0
## A street leaves a line in the field's direction, if that is no further than this from the right angle.
const AIM_DEG := 30.0
## On ground whose streets may slant, which are paths, other limits stand in for some of those of a street: how near a
## path may come to the end of a line, and to a line that goes its way, to within how many degrees; how sharply it
## may be bent to a junction; how far from the right angle it may leave a line; and how far beyond the edge it goes.
## A path that climbs a hillside of 45 in a hundred comes to a level road above it at 17 degrees: at a greater
## SLANT_BESIDE_DEG it would run beside every such road and join none.
const SLANT_NEAR_M := 20.0
const SLANT_BESIDE_M := 15.0
const SLANT_BESIDE_DEG := 15.0
const SLANT_BEND_DEG := 60.0
const SLANT_AIM_DEG := 55.0
const SLANT_REACH_M := 40.0
## A path climbs at this share of what the ground allows, to have some to spare when it is bent.
const SLANT_SHARE := 0.9
## It turns by this much a step toward the way it wants. Where all that is too steep, it turns farther, tried so many
## degrees at a time, up to a limit.
const SLANT_TURN_DEG := 20.0
const SLANT_TRY_DEG := 5.0
const SLANT_MOST_DEG := 75.0
## A path is bent to a junction only where that keeps it this near the ground.
const SLANT_CUT_M := 4.0
## A path that comes beside a line may join it this far along, either way.
const SLANT_ALONG_M := 80.0
const MOST_M := 4000.0
## A street stops this far short of what it must keep out of.
const KEEP_CLEAR_M := 8.0
## Seeds are known this far round the ground.
const KNOWN_M := 150.0
## A seed whose end is this near another seed joins it there, as MapRoads joins roads.
const SEED_TOUCH_M := 15.0
## Places on a line that are this near each other are one junction.
const SAME_M := 1.0
## Two parts of one street run beside each other only when they are this far apart along it.
const ITSELF_M := 60.0
## What a stretch of something to keep out of has for the number of its line: an open line, or a closed ring.
const BAR := -1
const RING := -2
## What _first_crossing() is asked for when only the open lines to keep out of count.
const BARS_ALONE := -3
## To end on a junction or a free end instead of beside it, a street is bent from this far back, by no more than
## this angle.
const BEND_BACK_M := 50.0
const BEND_DEG := 35.0
## A free end of another street that is this near ahead is joined, and one whose line would meet a street this far
## ahead is carried on to it.
const END_AHEAD_M := 45.0
const CARRY_M := 27.0
## A street is made simpler by leaving out points that are no farther than this from the line through the rest.
const SLACK_M := 0.2
const CELL_M := 50.0

enum { CROSSES, ENDS, THEIRS }
enum { EMPTY, FREE, JOINED, WANTS }

## One half of a street as it grows from the place it is set out from.
class Half:
	var points := PackedVector2Array()
	var at_m := PackedFloat32Array()    # metres to each point
	var met: Array[Dictionary] = []     # {how, line, m, at, own_m, ...}: what it crosses, ends on, or what ends on it
	var drops: Array[Dictionary] = []   # {line, which, own_m}: free ends that it passes just ahead of and cannot join
	var end := EMPTY

	func add(point: Vector2, metres: float) -> void:
		points.append(point)
		at_m.append(metres)

	func length() -> float:
		return at_m[at_m.size() - 1]

	func place(metres: float) -> Vector2:
		if points.size() == 1:
			return points[0]
		var i := clampi(at_m.bsearch(metres), 1, points.size() - 1)
		var step := at_m[i] - at_m[i - 1]
		return points[i - 1].lerp(points[i], clampf((metres - at_m[i - 1]) / step, 0.0, 1.0)) if step > 0.0 else points[i]

	## Shortens it to `metres`.
	func cut_to(metres: float) -> void:
		var last := place(metres)
		while points.size() > 1 and at_m[at_m.size() - 1] >= metres - 0.001:
			points.remove_at(points.size() - 1)
			at_m.remove_at(at_m.size() - 1)
		if metres > at_m[at_m.size() - 1]:
			add(last, metres)
		while not met.is_empty() and met[met.size() - 1]["own_m"] > metres + 0.001:
			met.pop_back()
		while not drops.is_empty() and drops[drops.size() - 1]["own_m"] > metres + 0.001:
			drops.pop_back()

var ground: MapStreets.Ground
var field: MapStreetField
var block: Vector2
var seed_count := 0
## The limits this ground has: those of streets, or of paths where it slants.
var near_m := NEAR_M
var beside_m := BESIDE_M
var beside_deg := BESIDE_DEG
var bend_deg := BEND_DEG
var aim_deg := AIM_DEG
var edge_reach_m := EDGE_REACH_M
## For each line, seeds first: its points, the metres to each, and the stretch that each piece of it is.
var lines: Array[PackedVector2Array] = []
var along: Array[PackedFloat32Array] = []
var pieces: Array[PackedInt32Array] = []
## For each line, where it has junctions: metres along, the place, and on which sides a street leaves (1 for the
## left of its direction, 2 for the right, 3 for both or for the line's own end).
var join_m: Array[PackedFloat32Array] = []
var join_at: Array[PackedVector2Array] = []
var join_sides: Array[PackedByteArray] = []
## For each line, 1 when its start meets nothing and 2 when its end does not; and the same for the ends that
## want a street across them.
var free := PackedByteArray()
var wants := PackedByteArray()
## Every stretch of every line and of what to keep out of, found by the cells it lies in.
var from := PackedVector2Array()
var to := PackedVector2Array()
var line_of := PackedInt32Array()    # -1 for what to keep out of
var starts_m := PackedFloat32Array()
var gone := PackedByteArray()        # 1 for a stretch of a street that was shortened
var cells: Dictionary = {}
var ends_in: Dictionary = {}    # cell -> PackedInt32Array of line * 2 + (0 for its start, 1 for its end), for free ends
var rings: Array[MapGeo.Ring] = []    # the outlines
var known := Rect2()
var closed: Array[MapGeo.Ring] = []    # the closed rings to keep out of
var axis := Vector2.RIGHT    # the way most of the seeds in the ground run
## The stretches of the lines that streets must stay near, when the ground has such, by cells as wide as that reach.
var within_from := PackedVector2Array()
var within_to := PackedVector2Array()
var within_cells: Dictionary = {}

func _init(of: MapStreets.Ground) -> void:
	ground = of
	field = of.field
	block = of.block
	if of.slants:
		near_m = SLANT_NEAR_M
		beside_m = SLANT_BESIDE_M
		beside_deg = SLANT_BESIDE_DEG
		bend_deg = SLANT_BEND_DEG
		aim_deg = SLANT_AIM_DEG
		edge_reach_m = SLANT_REACH_M
	for ring in ground.outlines:
		rings.append(MapGeo.Ring.new(ring))
		known = rings[0].box if rings.size() == 1 else known.merge(rings[rings.size() - 1].box)
	known = known.grow(KNOWN_M)
	for line in ground.keep_out:
		var is_ring := line.size() > 3 and line[0] == line[line.size() - 1]
		for i in range(1, line.size()):
			_add_stretch(RING if is_ring else BAR, line[i - 1], line[i], 0.0)
		if is_ring:
			closed.append(MapGeo.Ring.new(line))
	for line in ground.seeds:
		if line.size() >= 2:
			_add_line(line)
	seed_count = lines.size()
	if ground.within_m > 0.0:
		for line in ground.within_of:
			for i in range(1, line.size()):
				var box := Rect2(line[i - 1], Vector2.ZERO).expand(line[i]).grow(ground.within_m)
				if not box.intersects(known):
					continue
				for x in range(floori(box.position.x / ground.within_m), floori(box.end.x / ground.within_m) + 1):
					for y in range(floori(box.position.y / ground.within_m), floori(box.end.y / ground.within_m) + 1):
						within_cells.get_or_add(Vector2i(x, y), PackedInt32Array()).append(within_from.size())
				within_from.append(line[i - 1])
				within_to.append(line[i])
	_join_seeds()
	_find_axis()

func run() -> Array[PackedVector2Array]:
	if ground.outlines.is_empty():
		return []
	for i in seed_count:
		for which: int in [1, 2]:
			if free[i] & which:
				_carry_on(i, which)
	var next := 0
	while next < lines.size():    # every street that is laid is set out from in its turn
		_branch(next)
		next += 1
	# And again from every line, while that adds streets: a street that had nothing to end on the first time
	# may have now, and a gap that was whole then may have been cut in two unevenly.
	for again in SWEEPS:
		var before := lines.size()
		for i in before:
			_branch(i)
		if lines.size() == before:
			break
		next = before
		while next < lines.size():
			_branch(next)
			next += 1
	var out: Array[PackedVector2Array] = []
	for i in range(seed_count, lines.size()):
		out.append(_with_junctions(i))
	return out

# --- Lines and where they are ---

func _add_line(points: PackedVector2Array) -> int:
	var index := lines.size()
	lines.append(points)
	along.append(PackedFloat32Array())
	pieces.append(PackedInt32Array())
	join_m.append(PackedFloat32Array())
	join_at.append(PackedVector2Array())
	join_sides.append(PackedByteArray())
	free.append(0)
	wants.append(0)
	_index(index)
	return index

## Works out the metres along a line and puts its stretches in the cells. Stretches outside what is known of
## the ground are left out.
func _index(index: int) -> void:
	var points := lines[index]
	var metres := PackedFloat32Array([0.0])
	var stretches := PackedInt32Array()
	for i in range(1, points.size()):
		if Rect2(points[i - 1], Vector2.ZERO).expand(points[i]).intersects(known, true) and points[i] != points[i - 1]:
			stretches.append(_add_stretch(index, points[i - 1], points[i], metres[i - 1]))
		else:
			stretches.append(-1)
		metres.append(metres[i - 1] + points[i - 1].distance_to(points[i]))
	along[index] = metres
	pieces[index] = stretches

func _add_stretch(index: int, a: Vector2, b: Vector2, metres: float) -> int:
	var stretch := from.size()
	from.append(a)
	to.append(b)
	line_of.append(index)
	starts_m.append(metres)
	gone.append(0)
	var box := Rect2(a, Vector2.ZERO).expand(b)
	for x in range(floori(box.position.x / CELL_M), floori(box.end.x / CELL_M) + 1):
		for y in range(floori(box.position.y / CELL_M), floori(box.end.y / CELL_M) + 1):
			var cell := Vector2i(x, y)
			if not cells.has(cell):
				cells[cell] = PackedInt32Array()
			cells[cell].append(stretch)
	return stretch

## The stretches in the cells that a box touches. One may come more than once.
func _near(box: Rect2) -> PackedInt32Array:
	var out := PackedInt32Array()
	for x in range(floori(box.position.x / CELL_M), floori(box.end.x / CELL_M) + 1):
		for y in range(floori(box.position.y / CELL_M), floori(box.end.y / CELL_M) + 1):
			out.append_array(cells.get(Vector2i(x, y), PackedInt32Array()))
	return out

func _length(index: int) -> float:
	return along[index][along[index].size() - 1]

func _place(index: int, metres: float) -> Vector2:
	var at := along[index]
	var i := clampi(at.bsearch(metres), 1, at.size() - 1)
	var step := at[i] - at[i - 1]
	return lines[index][i - 1].lerp(lines[index][i], clampf((metres - at[i - 1]) / step, 0.0, 1.0)) if step > 0.0 else lines[index][i]

## The direction of a line at a place on it.
func _way(index: int, metres: float) -> Vector2:
	var at := along[index]
	var i := clampi(at.bsearch(metres), 1, at.size() - 1)
	while i < at.size() - 1 and at[i] - at[i - 1] <= 0.0:
		i += 1
	return (lines[index][i] - lines[index][i - 1]).normalized()

## The direction in which a line leaves one of its ends: `which` is 1 for its start and 2 for its end.
func _way_out(index: int, which: int) -> Vector2:
	return -_way(index, 0.0) if which == 1 else _way(index, _length(index))

func _end(index: int, which: int) -> Vector2:
	return lines[index][0] if which == 1 else lines[index][lines[index].size() - 1]

## On which side of a line going `way` the direction `toward` leaves it: 1 or 2.
static func _side(way: Vector2, toward: Vector2) -> int:
	return 1 if way.cross(toward) > 0.0 else 2

func _inside(p: Vector2) -> bool:
	for ring in rings:
		if ring.has(p):
			return ground.within_m <= 0.0 or _is_within(p)
	return false

## Whether one of the lines that streets must stay near is near enough to `p`.
func _is_within(p: Vector2) -> bool:
	for stretch: int in within_cells.get(Vector2i(floori(p.x / ground.within_m), floori(p.y / ground.within_m)), PackedInt32Array()):
		if p.distance_to(Geometry2D.get_closest_point_to_segment(p, within_from[stretch], within_to[stretch])) <= ground.within_m:
			return true
	return false

func _kept_out(p: Vector2) -> bool:
	for ring in closed:
		if ring.has(p):
			return true
	return false

## Whether `p` lies on an open line to keep out of, to within SAME_M: no street starts there, on either side.
func _on_keep_out(p: Vector2) -> bool:
	for stretch in _near(Rect2(p, Vector2.ZERO).grow(SAME_M)):
		if line_of[stretch] == BAR and p.distance_to(Geometry2D.get_closest_point_to_segment(p, from[stretch], to[stretch])) <= SAME_M:
			return true
	return false

## Whether an open line to keep out of lies within `reach` of `p`.
func _is_by_a_bar(p: Vector2, reach: float) -> bool:
	for stretch in _near(Rect2(p, Vector2.ZERO).grow(reach)):
		if line_of[stretch] == BAR and p.distance_to(Geometry2D.get_closest_point_to_segment(p, from[stretch], to[stretch])) < reach:
			return true
	return false

## How far along a half, no farther than `metres`, it is still half of KEEP_CLEAR_M from every open line to
## keep out of: looked for a metre at a time back from there.
func _clear_of_bars(half: Half, metres: float) -> float:
	while metres > 0.0 and _is_by_a_bar(half.place(metres), KEEP_CLEAR_M / 2.0):
		metres = maxf(metres - 1.0, 0.0)
	return metres

## Whether nothing that must be kept out of lies between `p` and a place `at` on a line ahead. A line up to
## ALONG_M inside the edge of a ground is the road along that edge, and is open.
func _open_to(p: Vector2, at: Vector2) -> bool:
	var barred := _first_crossing(p, at, 0.0, true)
	if barred.is_empty():
		return not _kept_out(at)
	var edge: Vector2 = barred["at"]
	return edge.distance_to(at) <= ALONG_M and _kept_out(at) \
			and _first_crossing(edge + (at - p).normalized() * 0.05, at, 0.0, true).is_empty()

# --- Junctions ---

func _add_join(index: int, metres: float, at: Vector2, sides: int) -> void:
	for i in join_m[index].size():
		if absf(join_m[index][i] - metres) <= SAME_M:
			join_sides[index][i] |= sides
			return
	join_m[index].append(metres)
	join_at[index].append(at)
	join_sides[index].append(sides)

## How far the nearest junction of a line is from a place on it. INF without one.
func _to_join(index: int, metres: float) -> float:
	var least := INF
	for m in join_m[index]:
		least = minf(least, absf(m - metres))
	return least

## Whether a line that has a junction at `at` has another one too near it. Roads may meet so; a street that came to
## such a junction would have part in the two.
func _is_crowded(at: Vector2) -> bool:
	var asked := {}
	for stretch in _near(Rect2(at, Vector2.ZERO).grow(SAME_M)):
		var index := line_of[stretch]
		if index < 0 or gone[stretch] == 1 or asked.has(index):
			continue
		asked[index] = true
		for i in join_m[index].size():
			if join_at[index][i].distance_to(at) > SAME_M:
				continue
			for metres in join_m[index]:
				var apart := absf(metres - join_m[index][i])
				if apart > SAME_M and apart < JUNCTION_M:
					return true
	return false

## Where the seeds cross and meet each other, and which of their ends meet nothing.
func _join_seeds() -> void:
	var done := {}
	var crossed := {}    # (a seed, another that it crosses) -> the metres along the first to each crossing
	for a in from.size():
		if line_of[a] < 0:
			continue
		for b in _near(Rect2(from[a], Vector2.ZERO).expand(to[a])):
			if b <= a or line_of[b] < 0 or line_of[b] == line_of[a] or done.has(Vector2i(a, b)):
				continue
			done[Vector2i(a, b)] = true
			var crossing: Variant = Geometry2D.segment_intersects_segment(from[a], to[a], from[b], to[b])
			if crossing != null:
				# A seed that ends here leaves the other on one side only.
				_add_join(line_of[a], starts_m[a] + from[a].distance_to(crossing), crossing, _sides_at(line_of[b], crossing, to[a] - from[a]))
				_add_join(line_of[b], starts_m[b] + from[b].distance_to(crossing), crossing, _sides_at(line_of[a], crossing, to[b] - from[b]))
				crossed.get_or_add(Vector2i(line_of[a], line_of[b]), PackedFloat32Array()).append(starts_m[a] + from[a].distance_to(crossing))
				crossed.get_or_add(Vector2i(line_of[b], line_of[a]), PackedFloat32Array()).append(starts_m[b] + from[b].distance_to(crossing))
	for i in seed_count:
		for which: int in [1, 2]:
			var end := _end(i, which)
			var metres := 0.0 if which == 1 else _length(i)
			if not known.has_point(end) or _to_join(i, metres) <= SAME_M:
				continue
			var nearest := -1
			var least := SEED_TOUCH_M
			for stretch in _near(Rect2(end, Vector2.ZERO).grow(SEED_TOUCH_M)):
				if line_of[stretch] < 0 or line_of[stretch] == i:
					continue
				var apart := end.distance_to(Geometry2D.get_closest_point_to_segment(end, from[stretch], to[stretch]))
				if apart < least:
					least = apart
					nearest = stretch
			# An end just past the seed's junction with the line it is near meets nothing more: the seed crossed
			# that line and stops a little beyond it.
			var is_past := false
			if nearest >= 0:
				for crossing_m: float in crossed.get(Vector2i(i, line_of[nearest]), PackedFloat32Array()):
					is_past = is_past or absf(crossing_m - metres) < JUNCTION_M + SPARE_M
			if nearest < 0 or is_past:
				free[i] |= which
				_file_end(i, which)
				continue
			var on := Geometry2D.get_closest_point_to_segment(end, from[nearest], to[nearest])
			_add_join(line_of[nearest], starts_m[nearest] + from[nearest].distance_to(on), on,
				_side(to[nearest] - from[nearest], -_way_out(i, which)))
			_add_join(i, metres, end, 3)

## On which sides of a line going `way` a seed leaves it at a place where the two meet: both, unless the seed
## ends there.
func _sides_at(index: int, at: Vector2, way: Vector2) -> int:
	for which: int in [1, 2]:
		if _end(index, which).distance_to(at) <= SAME_M:
			return _side(way, -_way_out(index, which))
	return 3

## The way most of the length of the seeds inside the ground runs, counting either way along as one.
func _find_axis() -> void:
	var sum := Vector2.ZERO
	for stretch in from.size():
		if line_of[stretch] >= 0 and _inside((from[stretch] + to[stretch]) / 2.0):
			var run := to[stretch] - from[stretch]
			sum += Vector2.from_angle(2.0 * run.angle()) * run.length()
	if sum.length_squared() > 0.0:
		axis = Vector2.from_angle(sum.angle() / 2.0)

# --- The ground under a street ---

## How steep the ground is at a place, in metres for a hundred, and the unit arrow along the hillside there.
func _hillside(p: Vector2) -> Vector3:
	var up := field.rise(p)
	var line := up.orthogonal().normalized()
	return Vector3(line.x, line.y, 0.0 if field.is_by_hand(p) else up.length() * 100.0)

## Whether a street going `way` at `p` climbs a hillside: the ground slopes, and it goes across the hillside's line.
func _climbs(p: Vector2, way: Vector2) -> bool:
	var hill := _hillside(p)
	return hill.z > MapStreetField.FLAT_PCT and absf(way.dot(Vector2(hill.x, hill.y))) < sqrt(0.5)

## Whether a line going `way` at `p` is one of the long sides of the blocks there: along the hillside on sloping
## ground, and else the way most of the seeds run.
func _runs_along(p: Vector2, way: Vector2) -> bool:
	var hill := _hillside(p)
	if hill.z > MapStreetField.FLAT_PCT:
		return absf(way.dot(Vector2(hill.x, hill.y))) >= sqrt(0.5)
	return absf(way.dot(axis)) >= sqrt(0.5)

## The direction of the field's four at `p` that is nearest to `way`, or `way` itself where nothing pulls.
func _wanted(way: Vector2, p: Vector2) -> Vector2:
	if ground.slants:
		var hill := _hillside(p)
		if hill.z > ground.most_pct * SLANT_SHARE:
			return _slant(way, Vector2(hill.x, hill.y), hill.z)
	var wanted := field.direction(p)
	if wanted == Vector2.ZERO:
		return way
	var best := wanted
	for other: Vector2 in [-wanted, wanted.orthogonal(), -wanted.orthogonal()]:
		if other.dot(way) > best.dot(way):
			best = other
	return best

## The way nearest to `way` that climbs a hillside of `pct` in a hundred, whose line is `level`, at SLANT_SHARE of what
## the ground allows: one of the two that slant across that line, either way along. Where those are far enough from
## the hillside's line for a street to leave it, that line is one of the ways too.
func _slant(way: Vector2, level: Vector2, pct: float) -> Vector2:
	var off := asin(ground.most_pct * SLANT_SHARE / pct)
	var best := Vector2.ZERO
	for turn: float in [off, -off, 0.0] if off > deg_to_rad(beside_deg) else [off, -off]:
		for one: Vector2 in [level.rotated(turn), -level.rotated(turn)]:
			if best == Vector2.ZERO or one.dot(way) > best.dot(way):
				best = one
	return best

## Whether the ground between two places near each other rises more than it may, along the way from one to the other.
func _too_steep(p: Vector2, q: Vector2, way: Vector2) -> bool:
	return ground.most_pct > 0.0 and absf(field.rise((p + q) / 2.0).dot(way)) * 100.0 > ground.most_pct

# --- Growing a street ---

## Which way a street that may slant goes on from `p`: turned toward the way that the ground there wants, by
## SLANT_TURN_DEG at the most, or all the way to it where it would be too steep otherwise. At its start it turns
## only for that.
func _turned_on_foot(p: Vector2, way: Vector2, at_start: bool) -> Vector2:
	var wanted := _wanted(way, p + way * STEP_M / 2.0)
	var off := way.angle_to(wanted)
	var turned := way if at_start else way.rotated(clampf(off, -deg_to_rad(SLANT_TURN_DEG), deg_to_rad(SLANT_TURN_DEG)))
	for step in 2 * roundi(SLANT_MOST_DEG / SLANT_TRY_DEG) + 1:
		# No farther, then a little one way, a little the other, and so on: the first of them that is not too steep.
		var tried := turned.rotated(deg_to_rad(SLANT_TRY_DEG) * ceili(step / 2.0) * (1.0 if step % 2 == 1 else -1.0))
		if absf(field.rise(p + tried * STEP_M / 2.0).dot(tried)) * 100.0 <= ground.most_pct * SLANT_SHARE + 0.01:
			return tried
	return turned

## The first line that the way from `p` to `q` crosses, as {stretch, at, m}: `m` the metres from `p`. Empty when
## it crosses none. Crossings nearer `p` than `clear` do not count, of the line `left` alone or of every line when
## `left` is -1: there the street has just left a line. With `keep_outs` it is the lines to keep out of instead:
## `left` is then -1, or RING for an allowance on the edges of closed rings alone, or BARS_ALONE to leave those edges out.
func _first_crossing(p: Vector2, q: Vector2, clear: float, keep_outs: bool, left: int = -1) -> Dictionary:
	var best := {}
	var least := INF
	for stretch in _near(Rect2(p, Vector2.ZERO).expand(q)):
		if (line_of[stretch] < 0) != keep_outs or gone[stretch] == 1 or (left == BARS_ALONE and line_of[stretch] != BAR):
			continue
		var crossing: Variant = Geometry2D.segment_intersects_segment(p, q, from[stretch], to[stretch])
		if crossing != null:
			var metres := p.distance_to(crossing)
			if (metres >= clear or (left != -1 and line_of[stretch] != left)) and metres < least:
				least = metres
				best = {"stretch": stretch, "at": crossing, "m": metres}
	return best

## Where the way from `p` (inside) to `q` (outside) leaves the ground.
func _way_out_of_ground(p: Vector2, q: Vector2) -> Vector2:
	var inside := 0.0
	var outside := 1.0
	for i in 12:
		var middle := (inside + outside) / 2.0
		if _inside(p.lerp(q, middle)):
			inside = middle
		else:
			outside = middle
	return p.lerp(q, inside)

## The lines that a street going `way` at `q` is near, of those that go the same way to within BESIDE_DEG, each
## -1 when there is none. x: one it would run beside, within BESIDE_M of it and level with `q`, not only ahead of
## it or behind. y: one whose end is within NEAR_M, ahead of it or behind: that may last a few steps.
func _beside(q: Vector2, way: Vector2) -> Vector2i:
	var same_way := cos(deg_to_rad(beside_deg))
	var out := Vector2i(-1, -1)
	var least := beside_m
	for stretch in _near(Rect2(q, Vector2.ZERO).grow(beside_m)):
		if line_of[stretch] < 0 or gone[stretch] == 1:
			continue
		var run := to[stretch] - from[stretch]
		var length := run.length()
		if absf(run.dot(way)) <= same_way * length:
			continue
		var level := (q - from[stretch]).dot(run) / length
		# Just past the end of a line that ends on another there, it is beyond that other line, not beside this one.
		var line := line_of[stretch]
		var past_join := (level < 0.0 and starts_m[stretch] < 0.01 and not free[line] & 1) \
				or (level > length and starts_m[stretch] + length > _length(line) - 0.01 and not free[line] & 2)
		if past_join or level < -STEP_M / 2.0 or level > length + STEP_M / 2.0:
			var tip := from[stretch] if level < 0.0 else to[stretch]
			if q.distance_to(tip) < near_m + SPARE_M / 2.0:
				out.y = line_of[stretch]
			continue
		var apart := absf((q - from[stretch]).cross(run)) / length
		if apart < least:
			least = apart
			out.x = line_of[stretch]
	return out

## Whether the step from `p` to `q` of a growing half would cross the street it is part of, or run beside it:
## the half itself and its `twin`, the half that grew the other way from the same place, neither of which is
## filed yet. Beside is within NEAR_M + SPARE_M of a part ITSELF_M or more away along the street that goes the
## same way to within BESIDE_DEG.
func _meets_itself(half: Half, twin: Half, p: Vector2, q: Vector2, way: Vector2, walked: float) -> bool:
	var same_way := cos(deg_to_rad(beside_deg))
	for part: Half in [half, twin]:
		# A twin that came to nothing is not laid. The half's own end is not known while it grows.
		if part == null or part.points.size() < 2 or (part != half and part.end == EMPTY):
			continue
		# Its own last piece ends where the step starts; the twin's first starts where the half's first did.
		for k in range(1, part.points.size() - (1 if part == half else 0)):
			var a := part.points[k - 1]
			var b := part.points[k]
			var crossing: Variant = MapGeo.segment_crossing(p, q, a, b)
			if crossing != null and (part == half or (crossing as Vector2).distance_to(twin.points[0]) > SAME_M):
				return true
			var apart := walked + STEP_M - part.at_m[k] if part == half else walked + STEP_M + part.at_m[k - 1]
			if apart >= ITSELF_M and q.distance_to(Geometry2D.get_closest_point_to_segment(q, a, b)) < near_m + SPARE_M \
					and absf((b - a).normalized().dot(way)) > same_way:
				return true
	return false

## Grows half a street from `start` in the direction `way` until it can go no farther. `twin` is the half that
## grew from there the other way before it.
func _grow(start: Vector2, way: Vector2, twin: Half = null) -> Half:
	var half := Half.new()
	half.add(start, 0.0)
	var p := start
	var walked := 0.0
	var last_m := 0.0    # where its last junction is: it starts on one
	var entered := _inside(start)
	var climbs := _climbs(start, way)
	var rung := maxf(block.y, FREE_END_M + SPARE_M)    # how far a street that climbs a hillside goes with nothing to meet
	var left := -1    # the line it met last: where it starts, every line there
	var passing := 0    # how many steps on end it has been near a line that goes its way
	var bends := false    # whether it is turning to the field's direction
	var steps := 0
	while walked < MOST_M and steps < 1000:
		if ground.slants:
			left = -2 if left == -1 and steps > 0 else left
			way = _turned_on_foot(p, way, steps == 0)
		elif steps > 0:
			left = -2 if left == -1 else left    # past its first step, no line but the one it met last
			var wanted := _wanted(way, p)
			var off := absf(way.angle_to(wanted))
			var on_hill := _hillside(p).z > MapStreetField.FLAT_PCT
			# On level ground it turns only to a direction that still holds farther on: where a road bends
			# for a moment, or the field swings on to another road's grid, the street keeps to its own.
			var lasts := on_hill or off < deg_to_rad(OTHER_GRID_DEG)
			if lasts and not on_hill and not bends:
				for ahead: int in [1, 2, 3]:
					var then := way.angle_to(_wanted(way, p + way * AHEAD_M * ahead))
					if absf(then) >= deg_to_rad(OTHER_GRID_DEG) or then * way.angle_to(wanted) <= 0.0 or absf(then) < deg_to_rad(HOLD_DEG) / 2.0:
						lasts = false
			if lasts and (bends or off > deg_to_rad(HOLD_DEG)):
				bends = off > deg_to_rad(TURN_DEG)
				way = way.rotated(signf(way.angle_to(wanted)) * deg_to_rad(TURN_DEG)) if bends else wanted
			else:
				bends = false
		steps += 1
		var clear := 0.5 if steps == 1 else 0.05
		var q := p + way * STEP_M
		if _too_steep(p, q, way):
			return _end_free(half, walked, last_m, way)
		if _meets_itself(half, twin, p, q, way, walked):
			return _end_free(half, walked, last_m, way)
		var crossing := _first_crossing(p, q, clear, false, left)
		var crossing_m: float = crossing.get("m", INF)
		# Where it starts it may lie on the edge of a ring, which it leaves; it never starts on an open line.
		var barred := _first_crossing(p, q + way * KEEP_CLEAR_M, clear, true, RING)
		var barred_m: float = 0.0 if _kept_out(q) and barred.is_empty() else barred.get("m", INF)
		if not barred.is_empty() and crossing_m > barred_m:
			# A line that lies before what it must keep out of, though beyond this step: it meets that first.
			# So it does a road along the edge of a ground, drawn a little inside that edge.
			var beyond := _first_crossing(p, barred["at"] + way * ALONG_M, clear, false, left)
			if not beyond.is_empty() and (beyond["m"] <= barred_m or _open_to(p, beyond["at"])):
				crossing = beyond
				crossing_m = beyond["m"]
				barred_m = maxf(barred_m, crossing_m)
		var out_m := INF
		var leaves := Vector2.ZERO
		if entered and not _inside(q):
			leaves = _way_out_of_ground(p, q)
			out_m = p.distance_to(leaves)
		elif not entered:
			entered = _inside(q)
			if not entered and walked + STEP_M > edge_reach_m:
				return _cut_back(half)
		if not crossing.is_empty() and crossing_m <= minf(barred_m, out_m):
			var met := _meet(half, crossing, way, walked + crossing_m, last_m, false)
			if met.is_empty():
				return _cut_back(half)
			if met.has("bend_from"):
				half.cut_to(met["bend_from"])
				met["own_m"] = half.length() + half.points[half.points.size() - 1].distance_to(met["at"])
			half.add(met["at"], met["own_m"])
			half.met.append(met)
			if met["how"] == ENDS or met.get("stops", false):
				half.end = JOINED
				return half
			p = met["at"]
			walked = met["own_m"]
			last_m = walked
			left = met["line"]
			continue
		# A free end that points at this step from just behind it is joined, or the two are kept apart.
		var carried := _carried_to(half, p, p + way * maxf(minf(STEP_M, minf(barred_m - KEEP_CLEAR_M, out_m - 0.5)), 0.1), way, walked, last_m)
		if carried.has("blocked"):
			return _cut_back(half)
		if not carried.is_empty():
			if carried.has("bend_from"):
				half.cut_to(carried["bend_from"])
				carried["own_m"] = half.length() + half.points[half.points.size() - 1].distance_to(carried["at"])
			half.add(carried["at"], carried["own_m"])
			half.met.append(carried)
			if carried["how"] == ENDS:
				half.end = JOINED
				return half
			p = carried["at"]
			walked = carried["own_m"]
			last_m = walked
			left = carried["line"]
			continue
		if barred_m < INF and barred_m - KEEP_CLEAR_M <= minf(STEP_M, out_m):
			# Coming slantwise to an open line it must keep out of, it would be right beside that line there: it
			# ends where it is still half as far from it.
			var stop := maxf(barred_m - KEEP_CLEAR_M, 0.0)
			while stop > 0.0 and _is_by_a_bar(p + way * stop, KEEP_CLEAR_M / 2.0):
				stop = maxf(stop - 1.0, 0.0)
			if _is_by_a_bar(p + way * stop, KEEP_CLEAR_M / 2.0):
				return _end_free(half, _clear_of_bars(half, walked), last_m, way)
			return _end_free(half, walked + stop, last_m, way, p + way * stop)
		if out_m < INF:
			# It may go a little farther to end on a road or a street just outside.
			var ahead := _first_crossing(leaves, leaves + way * edge_reach_m, 0.0, false)
			if not ahead.is_empty() and _open_to(leaves, ahead["at"]):
				var met := _meet(half, ahead, way, walked + out_m + ahead["m"], last_m, true)
				if met.is_empty():
					return _cut_back(half)
				if met.has("bend_from"):
					half.cut_to(met["bend_from"])
					met["own_m"] = half.length() + half.points[half.points.size() - 1].distance_to(met["at"])
				half.add(met["at"], met["own_m"])
				half.met.append(met)
				half.end = JOINED
				return half
			return _end_free(half, walked + maxf(out_m - 0.5, 0.0), last_m, way, p + way * maxf(out_m - 0.5, 0.0))
		var near := _beside(q, way)
		passing = passing + 1 if near.y >= 0 else 0
		if near.x >= 0 or passing * STEP_M > near_m:
			var met := _join_end(half, near.x if near.x >= 0 else near.y, q, way, walked + STEP_M, last_m)
			if met.is_empty() and ground.slants:
				met = _join_beside(half, near.x if near.x >= 0 else near.y, q, way, walked, last_m)
			if met.is_empty():
				return _cut_back(half)
			half.cut_to(met["bend_from"])
			met["own_m"] = half.length() + half.points[half.points.size() - 1].distance_to(met["at"])
			half.add(met["at"], met["own_m"])
			half.met.append(met)
			half.end = JOINED
			return half
		walked += STEP_M
		half.add(q, walked)
		p = q
		if climbs and half.met.is_empty() and walked >= rung:
			if not _climbs(p, way):
				climbs = false
			elif walked >= 1.5 * rung:
				# It met nothing to end on. It stops a block's depth up, and a street is laid across its end.
				half.cut_to(rung)
				# Unless a line lies just ahead of that end or another free end beside it: then it ends as
				# any street that meets nothing does.
				var top := half.points[half.points.size() - 1]
				if not _first_crossing(top, top + way * (SHORT_OF_M + SPARE_M), 0.05, false).is_empty() or _is_by_a_free_end(top):
					return _end_free(half, rung, last_m, way)
				half.end = WANTS
				return half
	return _end_free(half, walked, last_m, way)

## What becomes of a street going `way` that comes to a line `own_m` along itself: {how, line, m, at, own_m},
## with `bend_from` when it is bent from there to end on a junction that is too near to pass. Empty when it may
## not meet the line there at all. `must_end` when it cannot go on beyond the line.
func _meet(half: Half, crossing: Dictionary, way: Vector2, own_m: float, last_m: float, must_end: bool) -> Dictionary:
	var stretch: int = crossing["stretch"]
	var other := line_of[stretch]
	var at: Vector2 = crossing["at"]
	var run := (to[stretch] - from[stretch]).normalized()
	if absf(run.dot(way)) > cos(deg_to_rad(beside_deg)) or own_m - last_m < JUNCTION_M + SPARE_M:
		return {}
	var metres := starts_m[stretch] + from[stretch].distance_to(at)
	var met := {"how": ENDS if must_end else CROSSES, "line": other, "m": metres, "at": at, "own_m": own_m,
		"side": _side(run, -way)}
	# A junction too near on the line: the street ends on that junction, if it can be bent to it.
	var nearest := -1
	for i in join_m[other].size():
		if absf(join_m[other][i] - metres) < JUNCTION_M + SPARE_M and (nearest < 0 or absf(join_m[other][i] - metres) < absf(join_m[other][nearest] - metres)):
			nearest = i
	if nearest >= 0:
		met["how"] = ENDS
		met["m"] = join_m[other][nearest]
		met["at"] = join_at[other][nearest]
		return met if not _is_crowded(met["at"]) and _bend(half, met, own_m, last_m, way) else {}
	# Past the last junction of a line with a free end, too near that end: a street is shortened to here. A seed
	# cannot be, so the street ends on the seed's end if it can be bent to it.
	for which: int in [1, 2]:
		var to_end := metres if which == 1 else _length(other) - metres
		if free[other] & which and to_end < FREE_END_M + SPARE_M and _is_past_joins(other, metres, which):
			met["which"] = which
			if other >= seed_count:
				met["how"] = THEIRS
				met["side"] = _side(way, -_way_out(other, which))
				met["stops"] = must_end or _climbs(at, way)    # the two then end on each other
				return met
			met["how"] = ENDS
			met["m"] = 0.0 if which == 1 else _length(other)
			met["at"] = _end(other, which)
			return met if _bend(half, met, own_m, last_m, way) else {}
	if not must_end and _climbs(at, way):
		met["how"] = ENDS
	return met

## Whether no junction of a line lies between a place on it and one of its ends.
func _is_past_joins(index: int, metres: float, which: int) -> bool:
	for m in join_m[index]:
		if (which == 1 and m < metres) or (which == 2 and m > metres):
			return false
	return true

## Bends the end of a growing street to `met["at"]`, from up to BEND_BACK_M before the place `own_m` where it
## would have met the line. False when that is too sharp, crosses something, or leaves too little after its last junction.
func _bend(half: Half, met: Dictionary, own_m: float, last_m: float, way: Vector2) -> bool:
	var from_m := maxf(last_m, minf(own_m, half.length()) - BEND_BACK_M)
	var start := half.place(from_m)
	var target: Vector2 = met["at"]
	var bent := target - start
	var length := bent.length()
	if length < JUNCTION_M + SPARE_M or bent.normalized().dot(way) < cos(deg_to_rad(bend_deg)):
		return false
	var run := _way(met["line"], met["m"])
	if _is_sharp(target, -bent / length):
		return false
	if ground.slants and not _is_walkable(start, target):
		return false
	# The bent piece must not run beside a line either.
	var along_m := STEP_M
	while along_m < length - STEP_M / 2.0:
		if _beside(start + bent * (along_m / length), bent / length).x >= 0:
			return false
		along_m += STEP_M
	var short := start + bent * (1.0 - 0.5 / length)
	if not _first_crossing(start, short, 0.5, false).is_empty() or not _first_crossing(start, target, 0.0, true, BARS_ALONE).is_empty() \
			or not _first_crossing(start, short, 0.5, true).is_empty() or _on_keep_out(target):
		return false
	met["bend_from"] = from_m
	met["side"] = _side(run, -bent)
	return true

## Whether a straight piece of path keeps its slope from end to end, and stays within SLANT_CUT_M of the ground.
func _is_walkable(a: Vector2, b: Vector2) -> bool:
	var from_h := field.height_at(a)
	var to_h := field.height_at(b)
	var length := a.distance_to(b)
	if absf(to_h - from_h) * 100.0 > ground.most_pct * SLANT_SHARE * length:
		return false
	var metres := STEP_M / 2.0
	while metres < length:
		if absf(lerpf(from_h, to_h, metres / length) - field.height_at(a.lerp(b, metres / length))) > SLANT_CUT_M:
			return false
		metres += STEP_M / 2.0
	return true

## Whether a street that leaves `at` in the direction `way` would leave it beside a line that is there already:
## no further from its direction than BESIDE_DEG.
func _is_sharp(at: Vector2, way: Vector2) -> bool:
	var same_way := cos(deg_to_rad(beside_deg))
	for stretch in _near(Rect2(at, Vector2.ZERO).grow(SAME_M)):
		if line_of[stretch] < 0 or gone[stretch] == 1:
			continue
		if at.distance_to(Geometry2D.get_closest_point_to_segment(at, from[stretch], to[stretch])) > SAME_M / 2.0:
			continue
		var run := (to[stretch] - from[stretch]).normalized()
		if (at.distance_to(to[stretch]) > SAME_M and run.dot(way) > same_way) or (at.distance_to(from[stretch]) > SAME_M and -run.dot(way) > same_way):
			return true
	return false

## A street that would run beside a line may end on that line's free end, if the end is just ahead and faces it.
## Gives what it meets, as _meet() does, or nothing.
func _join_end(half: Half, other: int, q: Vector2, way: Vector2, own_m: float, last_m: float) -> Dictionary:
	for which: int in [1, 2]:
		if not free[other] & which:
			continue
		var end := _end(other, which)
		if end.distance_to(q) > END_AHEAD_M or (end - q).dot(way) < -1.5 * STEP_M or _way_out(other, which).dot(way) > -0.5:
			continue
		var met := {"how": ENDS, "line": other, "m": 0.0 if which == 1 else _length(other), "at": end, "own_m": own_m, "which": which}
		if _to_join(other, met["m"]) < JUNCTION_M + SPARE_M:
			continue    # the end is just past a junction of its line: a street on it would make another too near
		if _bend(half, met, own_m, last_m, way):
			return met
	return {}

## A path that comes beside a line ends on it, a little ahead: on a junction of that line, or far enough from all of
## them, wherever the path turns least to reach it. Gives what it meets, as _meet() does, or nothing.
func _join_beside(half: Half, other: int, q: Vector2, way: Vector2, own_m: float, last_m: float) -> Dictionary:
	var nearest := _metres_at(other, q)
	var places := PackedFloat32Array()
	var reach := roundi(SLANT_ALONG_M / STEP_M)
	for step in range(-reach, reach + 1):
		places.append(clampf(nearest + step * STEP_M, 0.0, _length(other)))
	for m in join_m[other]:
		if absf(m - nearest) <= SLANT_ALONG_M:
			places.append(m)
	var tries: Array[Array] = []
	for m in places:
		var apart := _to_join(other, m)
		if (apart > SAME_M and apart < JUNCTION_M + SPARE_M) or (apart > SAME_M and minf(m, _length(other) - m) < FREE_END_M + SPARE_M):
			continue
		if apart <= SAME_M and _is_crowded(_place(other, m)):
			continue
		tries.append([(_place(other, m) - half.place(maxf(last_m, half.length() - BEND_BACK_M))).normalized().dot(way), m])
	tries.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	for one in tries:
		var m: float = one[1]
		var met := {"how": ENDS, "line": other, "m": m, "at": _place(other, m), "own_m": own_m}
		if _bend(half, met, own_m, last_m, way):
			return met
	return {}

## A path that can go no farther ends on the nearest line about it that it can be bent to, no farther off than the
## paths are apart. Gives what it meets, as _meet() does, or nothing.
func _join_near(half: Half, way: Vector2, last_m: float) -> Dictionary:
	var end := half.points[half.points.size() - 1]
	var apart := {}
	for stretch in _near(Rect2(end, Vector2.ZERO).grow(block.y)):
		if line_of[stretch] >= 0 and gone[stretch] == 0:
			var metres := end.distance_to(Geometry2D.get_closest_point_to_segment(end, from[stretch], to[stretch]))
			if metres <= block.y and metres < apart.get(line_of[stretch], INF):
				apart[line_of[stretch]] = metres
	var near: Array = apart.keys()
	near.sort_custom(func(a: int, b: int) -> bool: return apart[a] < apart[b])
	for other: int in near:
		var met := _join_beside(half, other, end, way, half.length(), last_m)
		if not met.is_empty():
			return met
	return {}

## A street whose free end points at the step from `p` to `q`, from no farther than CARRY_M, is carried on to
## it: gives the meeting, as _meet() does, or nothing.
func _carried_to(half: Half, p: Vector2, q: Vector2, way: Vector2, walked: float, last_m: float) -> Dictionary:
	var middle := (p + q) / 2.0
	for x in range(floori((middle.x - CARRY_M - STEP_M) / CELL_M), floori((middle.x + CARRY_M + STEP_M) / CELL_M) + 1):
		for y in range(floori((middle.y - CARRY_M - STEP_M) / CELL_M), floori((middle.y + CARRY_M + STEP_M) / CELL_M) + 1):
			for end: int in ends_in.get(Vector2i(x, y), PackedInt32Array()):
				var other := end >> 1
				var which := 1 + (end & 1)
				if not free[other] & which or half.met.any(func(met: Dictionary) -> bool: return met["line"] == other):
					continue
				var out := _way_out(other, which)
				var tip := _end(other, which)
				var at: Variant = Geometry2D.segment_intersects_segment(p, q, tip - out * 0.5, tip + out * CARRY_M)
				if at == null:
					continue
				if not _first_crossing(tip, at, 0.05, false).is_empty() or not _first_crossing(tip, at, 0.0, true).is_empty():
					continue    # something lies between the two
				var own_m := walked + p.distance_to(at)
				if absf(out.dot(way)) > cos(deg_to_rad(beside_deg)) or own_m - last_m < JUNCTION_M + SPARE_M or p.distance_to(at) < 0.05:
					# It cannot be joined here, and would stop just short of this street: it loses its free end.
					if other >= seed_count:
						if not _can_drop(other, which):
							return {"blocked": true}    # nor can it lose its tail: this street stops instead
						half.drops.append({"line": other, "which": which, "own_m": own_m})
						continue
				if other < seed_count:
					# A seed is neither carried on nor shortened: the street is bent to end on its end, or stops.
					# Not on an end just past a junction of the seed: that would make another too near.
					var onto := {"how": ENDS, "line": other, "m": 0.0 if which == 1 else _length(other), "at": tip, "own_m": own_m, "which": which}
					if _to_join(other, onto["m"]) < JUNCTION_M + SPARE_M:
						return {"blocked": true}
					return onto if _bend(half, onto, own_m, last_m, way) else {"blocked": true}
				return {"how": THEIRS, "line": other, "which": which, "at": at, "own_m": own_m, "side": _side(way, -out),
					"m": 0.0 if which == 1 else _length(other)}
	return {}

## The half ends where it is, meeting nothing, if that is far enough from its last junction; else at that junction.
## A path does so only when it can be joined to nothing near.
func _end_free(half: Half, metres: float, last_m: float, way: Vector2, at: Variant = null) -> Half:
	if ground.slants:
		half.cut_to(minf(metres, half.length()))
		var met := _join_near(half, way, last_m)
		if met.is_empty():
			return _cut_back(half)
		half.cut_to(met["bend_from"])
		met["own_m"] = half.length() + half.points[half.points.size() - 1].distance_to(met["at"])
		half.add(met["at"], met["own_m"])
		half.met.append(met)
		half.end = JOINED
		return half
	if metres - last_m < FREE_END_M + SPARE_M:
		return _cut_back(half)
	if at != null and metres > half.length():
		half.add(at, metres)
	else:
		half.cut_to(metres)
	# Not just short of a line straight ahead: it ends on that line, or at its last junction. What it must keep
	# out of may lie between, and then it stays where it is.
	var end := half.points[half.points.size() - 1]
	var ahead := _first_crossing(end, end + way * (SHORT_OF_M + SPARE_M), 0.05, false)
	if not ahead.is_empty() and _open_to(end, ahead["at"]):
		var met := _meet(half, ahead, way, half.length() + ahead["m"], last_m, true)
		if met.is_empty():
			return _cut_back(half)
		if met.has("bend_from"):
			half.cut_to(met["bend_from"])
			met["own_m"] = half.length() + half.points[half.points.size() - 1].distance_to(met["at"])
		half.add(met["at"], met["own_m"])
		half.met.append(met)
		half.end = JOINED
		return half
	# Nor does it stop a few metres from another free end with nothing between the two.
	if _is_by_a_free_end(end):
		return _cut_back(half)
	half.end = FREE
	return half

## Whether a free end of a line lies within SHORT_OF_M of `p`, with no line and nothing to keep out of between.
func _is_by_a_free_end(p: Vector2) -> bool:
	for x in range(floori((p.x - SHORT_OF_M) / CELL_M), floori((p.x + SHORT_OF_M) / CELL_M) + 1):
		for y in range(floori((p.y - SHORT_OF_M) / CELL_M), floori((p.y + SHORT_OF_M) / CELL_M) + 1):
			for end: int in ends_in.get(Vector2i(x, y), PackedInt32Array()):
				var other := end >> 1
				var which := 1 + (end & 1)
				if not free[other] & which:
					continue
				var tip := _end(other, which)
				if p.distance_to(tip) < SHORT_OF_M \
						and _first_crossing(p, tip.lerp(p, 0.01), 0.05, false).is_empty() \
						and _first_crossing(p, tip, 0.0, true).is_empty():
					return true
	return false

## The half ends on the last line it met, or comes to nothing if it met none. A path ends at the farthest place of it
## that is well clear of every line, if there is one far enough from the last line it met.
func _cut_back(half: Half) -> Half:
	if ground.slants:
		var last_m: float = half.met[half.met.size() - 1]["own_m"] if not half.met.is_empty() else 0.0
		var metres := half.length()
		while metres - last_m >= FREE_END_M + SPARE_M:
			if _is_clear(half.place(metres)):
				half.cut_to(metres)
				half.end = FREE
				return half
			metres -= STEP_M
	if half.met.is_empty():
		half.end = EMPTY
		half.drops.clear()    # it is not laid: no street loses its tail to it
		return half
	var last: Dictionary = half.met[half.met.size() - 1]
	half.cut_to(last["own_m"])
	if last["how"] == CROSSES:
		last["how"] = ENDS
	half.end = JOINED
	return half

## Whether every line is SHORT_OF_M or more from a place.
func _is_clear(p: Vector2) -> bool:
	for stretch in _near(Rect2(p, Vector2.ZERO).grow(SHORT_OF_M + SPARE_M)):
		if line_of[stretch] >= 0 and gone[stretch] == 0 \
				and p.distance_to(Geometry2D.get_closest_point_to_segment(p, from[stretch], to[stretch])) < SHORT_OF_M + SPARE_M:
			return false
	return true

# --- Setting streets out ---

## Lays a street on from the free end of a seed.
func _carry_on(index: int, which: int) -> void:
	var start := _end(index, which)
	var way := _way_out(index, which)
	if not (_inside(start) or _inside(start + way * edge_reach_m)) or _kept_out(start + way) or _on_keep_out(start):
		return
	if _to_join(index, 0.0 if which == 1 else _length(index)) < JUNCTION_M + SPARE_M:
		return    # the seed ends just past a junction: a street from its end would make another too near
	var half := _grow(start, way) if not ground.slants else _best_of(start, way, Vector2.ZERO)
	if half.end != EMPTY:
		_commit(index, 0.0 if which == 1 else _length(index), 3, half, Half.new())

## The best path that can be grown from `start` about the way `out`: in that way itself, or in one of those that the
## hillside there wants, on the same side of the line `along` it leaves and no nearer to its direction than one path
## may meet another. The longest that comes to a line is best, or else the longest.
func _best_of(start: Vector2, out: Vector2, along: Vector2, twin: Half = null) -> Half:
	var ways: Array[Vector2] = [out]
	var hill := _hillside(start + out * STEP_M)
	var level := Vector2(hill.x, hill.y)
	var off := asin(minf(ground.most_pct * SLANT_SHARE / maxf(hill.z, 0.001), 1.0))
	for turn: float in [0.0, off, -off]:
		for one: Vector2 in [level.rotated(turn), -level.rotated(turn)]:
			if one.dot(out) > cos(deg_to_rad(SLANT_MOST_DEG)) and absf(one.dot(along)) < cos(deg_to_rad(beside_deg)):
				ways.append(one)
	ways.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.dot(out) > b.dot(out))
	var best := Half.new()
	for one in ways:
		var half := _grow(start, one, twin)
		if half.end != EMPTY and not _strays(half) and (best.end == EMPTY or (half.end == JOINED and best.end != JOINED) \
				or (half.length() > best.length() and (half.end == JOINED or best.end != JOINED))):
			best = half
	return best

## Whether a path is outside the ground for more than SLANT_REACH_M on end.
func _strays(half: Half) -> bool:
	var outside := 0.0
	var metres := 0.0
	while metres <= half.length():
		outside = 0.0 if _inside(half.place(metres)) else outside + STEP_M / 2.0
		if outside > SLANT_REACH_M:
			return true
		metres += STEP_M / 2.0
	return false

## Lays a street across the end of a street that climbed a hillside and met nothing.
func _lay_across(index: int, which: int) -> void:
	var start := _end(index, which)
	var out := _way_out(index, which)
	if _on_keep_out(start):
		return
	var one := _grow(start, out.orthogonal())
	var other := _grow(start, -out.orthogonal(), one)
	if one.end != EMPTY or other.end != EMPTY:
		_commit(index, 0.0 if which == 1 else _length(index), 3, one, other)

## Sets streets out from a line: opposite the streets that end on its other side, where the ground is level, and
## in the gaps between its junctions, on each side by itself.
func _branch(index: int) -> void:
	for which: int in [1, 2]:
		if wants[index] & which and free[index] & which:
			_lay_across(index, which)
		wants[index] &= ~which
	var length := _length(index)
	var order: Array = range(join_m[index].size())
	order.sort_custom(func(a: int, b: int) -> bool: return join_m[index][a] < join_m[index][b])
	var places := PackedFloat32Array()    # where to set out, and on which sides
	var masks := PackedByteArray()
	for side: int in [1, 2]:
		for i: int in order:
			if not join_sides[index][i] & side and not _staggers(index, join_m[index][i]):
				_want(places, masks, join_m[index][i], side)
	var opposite := places.size()    # so many of the places, the first ones, are opposite a street on the other side
	for side: int in [1, 2]:
		var taken := PackedFloat32Array()
		var others := PackedFloat32Array()
		for i: int in order:
			var metres := join_m[index][i]
			if join_sides[index][i] & side or not _staggers(index, metres):
				taken.append(metres)
			else:
				others.append(metres)
		for metres in _in_gaps(index, taken, others, length):
			_want(places, masks, metres, side)
	var by_place: Array = range(places.size())
	by_place.sort_custom(func(a: int, b: int) -> bool: return places[a] < places[b])
	for i: int in by_place:
		var outside := _set_out(index, places[i], masks[i])
		# Opposite a street of a neighbor that ends just past the corner of the ground, the ground's own street
		# would start outside it. One is set out as near along the line as junctions may be: farther along it,
		# or else nearer its start. _set_out() judges that place as it does any other.
		if i < opposite and outside != 0:
			for shift: float in [JUNCTION_M + SPARE_M + 0.5, -(JUNCTION_M + SPARE_M + 0.5)]:
				var metres := places[i] + shift
				var before := lines.size()
				if metres > 0.0 and metres < length:
					_set_out(index, metres, outside)
				if lines.size() > before:
					break

func _want(places: PackedFloat32Array, masks: PackedByteArray, metres: float, side: int) -> void:
	for i in places.size():
		if absf(places[i] - metres) <= 0.5:
			masks[i] |= side
			return
	places.append(metres)
	masks.append(side)

## Whether the streets on the two sides of a line need not face each other at a place: it runs along a hillside
## there, and the streets that climb to it from below and from above each have their own places.
func _staggers(index: int, metres: float) -> bool:
	var p := _place(index, metres)
	var hill := _hillside(p)
	return hill.z > MapStreetField.FLAT_PCT and absf(_way(index, metres).dot(Vector2(hill.x, hill.y))) >= sqrt(0.5)

func _spacing(index: int, metres: float) -> float:
	var at := clampf(metres, 0.0, _length(index))
	return block.x if _runs_along(_place(index, at), _way(index, at)) else block.y

## Places for new streets on one side of a line: evenly in each gap between the places `taken` that holds two
## or more, and a spacing apart from the outermost of them to the line's ends. With none taken they are a spacing
## apart from the line's start. Where the streets of the other side have places of their own, `others`, and
## they are more than the places taken, the places are halfway between those instead, and `_set_out` drops the
## ones too near a place that is taken.
func _in_gaps(index: int, taken: PackedFloat32Array, others: PackedFloat32Array, length: float) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	if others.size() > taken.size():
		var first := others[0] - _spacing(index, others[0]) / 2.0
		while first > 0.0:
			out.append(first)
			first -= _spacing(index, first)
		for i in range(1, others.size()):
			var gap := others[i] - others[i - 1]
			var count := maxi(roundi(gap / _spacing(index, (others[i] + others[i - 1]) / 2.0)), 1)
			for k in count:
				out.append(others[i - 1] + gap * (k + 0.5) / count)
		var last := others[others.size() - 1] + _spacing(index, others[others.size() - 1]) / 2.0
		while last < length:
			out.append(last)
			last += _spacing(index, last)
		return out
	if taken.is_empty():
		var metres := _spacing(index, 0.0)
		while metres < length:
			out.append(metres)
			metres += _spacing(index, metres)
		return out
	var before := taken[0] - _spacing(index, taken[0])
	while before > 0.0:
		out.append(before)
		before -= _spacing(index, before)
	for i in range(1, taken.size()):
		var gap := taken[i] - taken[i - 1]
		var count := roundi(gap / _spacing(index, (taken[i] + taken[i - 1]) / 2.0))
		for k in range(1, count):
			out.append(taken[i - 1] + gap * k / count)
	var after := taken[taken.size() - 1] + _spacing(index, taken[taken.size() - 1])
	while after < length:
		out.append(after)
		after += _spacing(index, after)
	return out

## Sets a street out from a place on a line, at right angles to it, on the sides of `mask`. Gives the sides on
## which it set none out because the street would start outside the ground.
func _set_out(index: int, metres: float, mask: int) -> int:
	var start := _place(index, metres)
	var way := _way(index, metres)
	# Not too near another junction of the line, and not too near an end of it that meets nothing.
	for i in join_m[index].size():
		var apart := absf(join_m[index][i] - metres)
		if apart > SAME_M and apart < JUNCTION_M + SPARE_M:
			return 0
		if apart <= SAME_M:
			mask &= ~join_sides[index][i]
	if metres <= SAME_M or metres >= _length(index) - SAME_M:
		return 0    # from its end a line is carried on, if at all: the line it ends on has its own junctions
	if _on_keep_out(start) or _is_crowded(start):
		return 0
	if metres < JUNCTION_M + SPARE_M or metres > _length(index) - JUNCTION_M - SPARE_M:
		if _to_join(index, metres) > SAME_M:
			return 0
	if (free[index] & 1 and metres < FREE_END_M + SPARE_M) or (free[index] & 2 and metres > _length(index) - FREE_END_M - SPARE_M):
		return 0
	var halves: Array[Half] = [Half.new(), Half.new()]
	var outside := 0
	for side: int in [1, 2]:
		var across := way.orthogonal() if _side(way, way.orthogonal()) == side else -way.orthogonal()
		# It leaves in the field's direction half a block out, if that is near enough to the right angle.
		var aim := _wanted(across, start + across * block.y / 2.0)
		if absf(across.angle_to(aim)) <= deg_to_rad(aim_deg):
			across = aim
		if mask & side and not (_inside(start) or _inside(start + across * edge_reach_m)):
			outside |= side
		elif mask & side and not _kept_out(start + across):
			halves[side - 1] = _grow(start, across, halves[0] if side == 2 else null) if not ground.slants \
				else _best_of(start, across, way, halves[0] if side == 2 else null)
	var sides := (1 if halves[0].end != EMPTY else 0) | (2 if halves[1].end != EMPTY else 0)
	if sides != 0:
		_commit(index, metres, sides, halves[0], halves[1])
	return outside

## Makes one street of two halves that grew from the same place on a line, and files it with what it met.
## Either half may have come to nothing, not both. `sides` are the sides of the line the street leaves it on.
func _commit(parent: int, parent_m: float, sides: int, one: Half, other: Half) -> void:
	# The other half is turned round, so that the street runs from its end through the start to the end of the first.
	var points := PackedVector2Array()
	var hard := PackedInt32Array([0])    # points to keep: where it meets a line, and its ends
	var met: Array[Dictionary] = []
	var start := 0
	if other.end != EMPTY:
		for i in range(other.points.size() - 1, 0, -1):
			points.append(other.points[i])
		start = points.size()
		for i in range(other.met.size() - 1, -1, -1):
			var entry := other.met[i]
			entry["point"] = start - other.at_m.bsearch(entry["own_m"] - 0.001)
			if entry["how"] == THEIRS and entry["side"] != 3:
				entry["side"] = 3 - int(entry["side"])    # its side of this street, which runs the other way now
			met.append(entry)
	points.append(one.points[0] if one.end != EMPTY else other.points[0])
	if one.end != EMPTY:
		for i in range(1, one.points.size()):
			points.append(one.points[i])
		for entry in one.met:
			entry["point"] = start + one.at_m.bsearch(entry["own_m"] - 0.001)
			met.append(entry)
	for entry in met:
		hard.append(entry["point"])
	hard.append(start)
	hard.append(points.size() - 1)
	hard.sort()
	# Made simpler between the points that must stay.
	var kept := PackedVector2Array([points[0]])
	var now_at := {0: 0}
	for i in range(1, hard.size()):
		if hard[i] == hard[i - 1]:
			continue
		var part := points.slice(hard[i - 1], hard[i] + 1)
		var keep := MapGeo.points_to_keep(part, SLACK_M)
		for k in range(1, keep.size()):
			kept.append(part[keep[k]])
		now_at[hard[i]] = kept.size() - 1
	var index := _add_line(kept)
	var metres := along[index]
	var at_start: float = metres[now_at[start]]
	# Its ends.
	var first_end := other.end if other.end != EMPTY else JOINED
	var last_end := one.end if one.end != EMPTY else JOINED
	for which: int in [1, 2]:
		var how := first_end if which == 1 else last_end
		if how == FREE or how == WANTS:
			free[index] |= which
			_file_end(index, which)
		if how == WANTS:
			wants[index] |= which
	# Where it leaves the line it was set out from.
	_add_join(parent, parent_m, kept[now_at[start]], sides)
	if parent_m <= SAME_M or parent_m >= _length(parent) - SAME_M:
		free[parent] &= ~(1 if parent_m <= SAME_M else 2)
	# Where a line ends on the middle of this street, the street's other side is still open there.
	var own_way := _way(index, at_start)
	var parent_way := _way(parent, parent_m)
	var ends_here := parent_m <= SAME_M or parent_m >= _length(parent) - SAME_M
	_add_join(index, at_start, kept[now_at[start]], _side(own_way, parent_way if parent_m <= SAME_M else -parent_way) \
		if ends_here and absf(parent_way.dot(own_way)) <= sqrt(0.5) else 3)
	# The free ends it passed just ahead of.
	for drop: Dictionary in one.drops + other.drops:
		_drop_tail(drop["line"], drop["which"])
	# What it met on its way. A line that lost its tail just now, or had an end moved, is measured from its new
	# start: where it was met is found on it again.
	var changed := {}
	for drop: Dictionary in one.drops + other.drops:
		changed[drop["line"]] = true
	for entry in met:
		var own_m: float = metres[now_at[entry["point"]]]
		var its: int = entry["line"]
		var its_m: float = entry["m"]
		if changed.has(its) and entry["how"] != THEIRS:
			its_m = _metres_at(its, entry["at"]) if not entry.has("which") else 0.0 if entry["which"] == 1 else _length(its)
		if entry["how"] == THEIRS:
			changed[its] = true
		match entry["how"]:
			CROSSES:
				_add_join(its, its_m, entry["at"], 3)
				_add_join(index, own_m, entry["at"], 3)
			ENDS:
				_add_join(its, its_m, entry["at"], 3 if entry.has("which") else entry["side"])
				_add_join(index, own_m, entry["at"], 3)
				if entry.has("which"):
					free[its] &= ~int(entry["which"])
			THEIRS:
				_move_end(its, entry["which"], entry["at"], entry["m"])
				_add_join(its, 0.0 if entry["which"] == 1 else _length(its), entry["at"], 3)
				_add_join(index, own_m, entry["at"], entry["side"])

## How far along a line the place of it nearest to `at` is.
func _metres_at(index: int, at: Vector2) -> float:
	var points := lines[index]
	var best := 0.0
	var least := INF
	for i in range(1, points.size()):
		var on := Geometry2D.get_closest_point_to_segment(at, points[i - 1], points[i])
		if at.distance_to(on) < least:
			least = at.distance_to(on)
			best = along[index][i - 1] + points[i - 1].distance_to(on)
	return best

## Files a free end of a line by the cell it lies in.
func _file_end(index: int, which: int) -> void:
	var cell := Vector2i(floori(_end(index, which).x / CELL_M), floori(_end(index, which).y / CELL_M))
	if not ends_in.has(cell):
		ends_in[cell] = PackedInt32Array()
	ends_in[cell].append(index * 2 + which - 1)

## Takes away the part of a street beyond its last junction at a free end.
func _drop_tail(index: int, which: int) -> void:
	if not _can_drop(index, which):
		return
	var last := _last_join(index, which)
	if (which == 1 and last > SAME_M) or (which == 2 and last < _length(index) - SAME_M):
		_move_end(index, which, _place(index, last), last)
	free[index] &= ~which
	wants[index] &= ~which

## The junction of a line nearest one of its ends, in metres along it. The line has one.
func _last_join(index: int, which: int) -> float:
	var last := join_m[index][0]
	for m in join_m[index]:
		last = minf(last, m) if which == 1 else maxf(last, m)
	return last

## Whether a street can lose its free tail at an end: a junction is left to end on, and a length of street
## between that and its other end.
func _can_drop(index: int, which: int) -> bool:
	if index < seed_count or not free[index] & which or join_m[index].is_empty():
		return false
	var last := _last_join(index, which)
	return (_length(index) - last if which == 1 else last) >= JUNCTION_M

## Moves a free end of a street to a place on its line or straight ahead of it, where another street now runs.
func _move_end(index: int, which: int, at: Vector2, metres: float) -> void:
	var points := lines[index]
	var shift := 0.0
	var changed := PackedVector2Array()
	if which == 2:
		for i in points.size():
			if along[index][i] < metres - 0.01:
				changed.append(points[i])
		changed.append(at)
	else:
		changed.append(at)
		for i in points.size():
			if along[index][i] > metres + 0.01:
				changed.append(points[i])
		shift = metres if metres > 0.0 else -points[0].distance_to(at)
	for stretch in pieces[index]:
		if stretch >= 0:
			gone[stretch] = 1
	lines[index] = changed
	_index(index)
	for i in join_m[index].size():
		join_m[index][i] -= shift
	free[index] &= ~which
	wants[index] &= ~which

## A laid street with a point at each of its junctions.
func _with_junctions(index: int) -> PackedVector2Array:
	var points := lines[index]
	var places: Array[Array] = []
	for i in points.size():
		places.append([along[index][i], points[i]])
	for i in join_m[index].size():
		if join_m[index][i] > 0.01 and join_m[index][i] < _length(index) - 0.01:
			places.append([join_m[index][i], join_at[index][i]])
	places.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var out := PackedVector2Array()
	for place in places:
		if out.is_empty() or out[out.size() - 1].distance_to(place[1]) > 0.01:
			out.append(place[1])
	out[out.size() - 1] = points[points.size() - 1]
	return out
