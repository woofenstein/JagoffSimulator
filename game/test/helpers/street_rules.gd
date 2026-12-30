extends RefCounted
## Measures laid side streets against the rules that keep slivers out, from their lines alone: it knows nothing of
## how they were laid. `streets` are what was laid, `seeds` the roads and streets that were there before.
##   - Beside: no street runs within NEAR_M of another line, the same way to within SAME_WAY_DEG, for more than
##     NEAR_FOR_M. Lines that cross or meet at a wider angle than that do not run beside each other. A street of
##     `kept` keeps KEPT_NEAR_M from the lines it has there, and NEAR_M from every other.
##   - Junctions: no two junctions on one line are nearer than JUNCTION_M, when a street has part in either.
##   - Free ends: a street's end that meets nothing is FREE_END_M or more from the street's last junction.
##   - Loose: every street can be reached from a seed by way of junctions.
##   - Stopped short: no free end stops just short of a line ahead, or of another free end.
##   - Kept out: no street crosses a line of `keep_out`, comes nearer to one than that line's share of `clear_of`,
##     goes more than ALONG_M into a closed ring of it, or goes in by one edge of a ring and out by another.
##   - Itself: no street crosses itself or runs beside itself, and every street has two points and a length.
## And two that are asked for by themselves, as steps may turn as they like and a street may not:
##   - Hooks: a street's direction changes by no more than SHARP_DEG within TURN_OVER_M, at one point or over a few,
##     unless one of them is a junction, or the turn is half of a jog. A jog is a step to one side: within
##     JOG_OVER_M the street turns and turns back, and goes on the way it came to within JOG_DEG, JOG_FROM_M or
##     more, a lane, to one side of where it would have run, and between the two it never runs more back than
##     across (JOG_BACK_DEG). A hook does not turn back, and its end points another way; a fold turns back by
##     running back; a kink steps aside by less than a lane.
##   - Crumbs: no two points of a street that follow each other are nearer than CRUMB_M.
##   - Stubs: a street does not come to a line it meets by a stretch across. Within STUB_M of an end that lies on
##     a line it turns less than STUB_DEG within TURN_OVER_M, unless there is a junction where it turns or
##     between there and the end.
## Lines that continue each other end to end (a road in two entries, a street carried on by another) are one
## line to run beside. A street runs beside what continues it only where it comes back level with it.

const NEAR_M := 30.0
const NEAR_FOR_M := 40.0
const SAME_WAY_DEG := 45.0
const WAY_OVER_M := 10.0
const JUNCTION_M := 25.0
const FREE_END_M := 40.0
## No end that meets nothing stops this near a line that lies straight ahead of it, unless something that must be
## kept out of lies between.
const SHORT_OF_M := 25.0
const ALONG_M := 4.0
## Two parts of one street run beside each other only when they are this far apart along it.
const ITSELF_M := 60.0
## An end this near a line is on it.
const TOUCH_M := 0.05
const SHARP_DEG := 100.0
const TURN_OVER_M := 10.0
const JOG_DEG := 20.0
const JOG_FROM_M := 3.0
const JOG_OVER_M := 15.0
const JOG_BACK_DEG := 135.0
const STRAIGHT_DEG := 5.0
const CRUMB_M := 0.5
const STUB_M := 25.0
const STUB_DEG := 60.0
## Junctions this near each other on a line are one: a crossing of three lines, or a street carried on by another.
const SAME_PLACE_M := 1.0
## A street is looked at this often along its length.
const EVERY_M := 2.0
const KEPT_NEAR_M := 15.0
const CELL_M := 40.0

var streets: Array[PackedVector2Array]
var seeds: Array[PackedVector2Array]
## What the streets had to keep out of, each a line or a closed ring.
var keep_out: Array[PackedVector2Array]
## For each of `keep_out`, how far the streets had to keep from it, in metres: 0, and so for all it does not reach,
## when they only had to keep out of it.
var clear_of: PackedFloat32Array
## The streets that a note of the owner's keeps beside another line: which of `streets` -> those lines, each as it is in
## `seeds` or `streets`. Only from them it keeps KEPT_NEAR_M in place of NEAR_M.
var kept: Dictionary = {}
## For each line, seeds first and then streets, the metres along it to each of its junctions, in order.
var junctions: Array[PackedFloat32Array] = []

var _lines: Array[PackedVector2Array] = []
var _from := PackedVector2Array()
var _to := PackedVector2Array()
var _line_of := PackedInt32Array()
var _starts_m := PackedFloat32Array()
var _cells: Dictionary = {}
var _met: Array[Array] = []        # for each line, [metres along, the other line] for each meeting
var _by_street: Array[PackedByteArray] = []    # for each junction of `junctions`, 1 when a street has part in it
var _chain := PackedInt32Array()    # for each line, the first of the lines that continue each other end to end
var _broken := PackedStringArray()  # streets that are no line

func _init(laid: Array[PackedVector2Array], there_before: Array[PackedVector2Array], kept_out: Array[PackedVector2Array] = [],
		kept_clear_of: PackedFloat32Array = PackedFloat32Array()) -> void:
	streets = laid
	seeds = there_before
	keep_out = kept_out
	clear_of = kept_clear_of
	_lines = seeds + streets
	for i in range(seeds.size(), _lines.size()):
		if _lines[i].size() < 2 or MapGeo.polyline_length(_lines[i]) < SAME_PLACE_M:
			_broken.append("%s is no line: %d points, %.1f m" % [_name(i), _lines[i].size(), MapGeo.polyline_length(_lines[i])])
			_lines[i] = PackedVector2Array()
	for i in _lines.size():
		_met.append([])
		_chain.append(i)
		var walked := 0.0
		for k in range(1, _lines[i].size()):
			var stretch := _from.size()
			_from.append(_lines[i][k - 1])
			_to.append(_lines[i][k])
			_line_of.append(i)
			_starts_m.append(walked)
			walked += _lines[i][k - 1].distance_to(_lines[i][k])
			for cell in _cells_over(Rect2(_from[stretch], Vector2.ZERO).expand(_to[stretch])):
				if not _cells.has(cell):
					_cells[cell] = PackedInt32Array()
				_cells[cell].append(stretch)
	_find_meetings()
	_find_chains()
	for i in _lines.size():
		_met[i].sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
		var places := PackedFloat32Array()
		var by_street := PackedByteArray()
		for meeting: Array in _met[i]:
			var is_street: bool = i >= seeds.size() or meeting[1] >= seeds.size()
			if places.is_empty() or meeting[0] - places[places.size() - 1] > SAME_PLACE_M:
				places.append(meeting[0])
				by_street.append(1 if is_street else 0)
			elif is_street:
				by_street[by_street.size() - 1] = 1
		junctions.append(places)
		_by_street.append(by_street)

## Every fault found, in words. Empty when the streets keep all the rules.
func faults() -> PackedStringArray:
	return beside() + close_junctions() + short_ends() + stopped_short() + loose() + kept_out() + itself()

func beside() -> PackedStringArray:
	var out := PackedStringArray()
	var same_way := cos(deg_to_rad(SAME_WAY_DEG))
	for i in range(seeds.size(), _lines.size()):
		var runs := {}    # the other line, by its chain -> [metres along where the run began, where it was last seen]
		var walked := 0.0
		for k in range(1, _lines[i].size()):
			var a := _lines[i][k - 1]
			var b := _lines[i][k]
			var length := a.distance_to(b)
			if length <= 0.0:
				continue
			var way := (b - a) / length
			for n in ceili(length / EVERY_M):
				var along := n * EVERY_M
				var p := a + way * along
				var seen := {}
				for stretch in _near(Rect2(p, Vector2.ZERO).grow(NEAR_M)):
					var other := _line_of[stretch]
					if other == i or seen.has(_chain[other]):
						continue
					var nearest := Geometry2D.get_closest_point_to_segment(p, _from[stretch], _to[stretch])
					if p.distance_to(nearest) >= (KEPT_NEAR_M if _is_kept_pair(i, other) else NEAR_M):
						continue
					# A line that continues this one lies ahead of it or behind where its end is the nearest
					# place of it: that is not beside.
					if _chain[other] == _chain[i] and (nearest.distance_to(_lines[other][0]) < TOUCH_M or nearest.distance_to(_lines[other][_lines[other].size() - 1]) < TOUCH_M):
						continue
					# Which way the other line runs there is taken over WAY_OVER_M to either side: a jog of a few
					# metres in a road drawn by hand is not a line that runs beside anything.
					var metres := _starts_m[stretch] + _from[stretch].distance_to(nearest)
					var over := WAY_OVER_M if other < seeds.size() else 0.5
					var its_way := (_place(other, metres + over) - _place(other, metres - over)).normalized()
					if absf(way.dot(its_way)) > same_way:
						seen[_chain[other]] = true
				for other: int in seen:
					if runs.has(other) and walked + along - runs[other][1] <= 2.0 * EVERY_M:
						runs[other][1] = walked + along
					else:
						_report_run(out, i, other, runs)
						runs[other] = [walked + along, walked + along]
			walked += length
		for other: int in runs.keys():
			_report_run(out, i, other, runs)
	return out

func _is_kept_pair(a: int, b: int) -> bool:
	return kept.get(a - seeds.size(), []).has(_lines[b]) or kept.get(b - seeds.size(), []).has(_lines[a])

func close_junctions() -> PackedStringArray:
	var out := PackedStringArray()
	for i in _lines.size():
		for k in range(1, junctions[i].size()):
			var gap := junctions[i][k] - junctions[i][k - 1]
			if gap < JUNCTION_M and (_by_street[i][k] == 1 or _by_street[i][k - 1] == 1):
				out.append("%s has junctions %.1f m apart, at %.0f and %.0f m (%s)" % [_name(i), gap, junctions[i][k - 1], junctions[i][k], _at(i, junctions[i][k])])
	return out

func short_ends() -> PackedStringArray:
	var out := PackedStringArray()
	for i in range(seeds.size(), _lines.size()):
		var length := MapGeo.polyline_length(_lines[i])
		var places := junctions[i]
		if places.is_empty():
			continue    # loose() reports it
		if places[0] > SAME_PLACE_M and places[0] < FREE_END_M:
			out.append("%s has a free end %.1f m from its first junction (%s)" % [_name(i), places[0], _lines[i][0]])
		var last := length - places[places.size() - 1]
		if last > SAME_PLACE_M and last < FREE_END_M:
			out.append("%s has a free end %.1f m from its last junction (%s)" % [_name(i), last, _lines[i][_lines[i].size() - 1]])
	return out

## Streets that cross a line they had to keep out of or come nearer to it than they had to keep, that go more than
## ALONG_M into a closed ring, or that go through one. A street goes through a ring, however thin the ring is there,
## when the way round its edge from where the street goes in to where it comes out is more than twice as long as the
## street between the two and 2 * ALONG_M: a road drawn along the edge, a little inside it, goes in and out by the
## same edge, and one across a corner is no longer than the corner.
func kept_out() -> PackedStringArray:
	var out := PackedStringArray()
	for n in keep_out.size():
		var bar := keep_out[n]
		var ring: MapGeo.Ring = MapGeo.Ring.new(bar) if bar.size() > 3 and bar[0] == bar[bar.size() - 1] else null
		var clear := clear_of[n] if n < clear_of.size() else 0.0
		var crossed := {}
		var edges := {}    # a street -> [metres along it, metres round the ring] for each place it crosses the ring's edge
		var round_m := 0.0
		for k in range(1, bar.size()):
			for stretch in _near(Rect2(bar[k - 1], Vector2.ZERO).expand(bar[k])):
				var i := _line_of[stretch]
				if i < seeds.size() or crossed.has(i):
					continue
				var crossing: Variant = Geometry2D.segment_intersects_segment(_from[stretch], _to[stretch], bar[k - 1], bar[k])
				if crossing == null:
					continue
				if ring == null:
					crossed[i] = true
					out.append("%s crosses line %d that it must keep out of (%s)" % [_name(i), n, (crossing as Vector2).round()])
				else:
					if not edges.has(i):
						edges[i] = []
					edges[i].append([_starts_m[stretch] + _from[stretch].distance_to(crossing), round_m + bar[k - 1].distance_to(crossing)])
			round_m += bar[k - 1].distance_to(bar[k])
		if ring == null:
			if clear > 0.0:
				for i in range(seeds.size(), _lines.size()):
					if crossed.has(i) or _lines[i].is_empty() or not _box(_lines[i]).grow(clear).intersects(_box(bar)):
						continue
					var least := clear - TOUCH_M
					var where := Vector2.ZERO
					for p in MapGeo.resample(_lines[i], EVERY_M / 2.0):
						if MapGeo.distance_to_polyline(p, bar) < least:
							least = MapGeo.distance_to_polyline(p, bar)
							where = p
					if least < clear - TOUCH_M:
						out.append("%s is %.1f m from line %d, and must keep %.0f m from it (%s)" % [_name(i), least, n, clear, where.round()])
			continue
		for i: int in edges:
			var places: Array = edges[i]
			places.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
			for k in range(1, places.size()):
				var between: float = places[k][0] - places[k - 1][0]
				var round_it := absf(places[k][1] - places[k - 1][1])
				round_it = minf(round_it, round_m - round_it)
				if between > TOUCH_M and ring.has(_place(i, (places[k][0] + places[k - 1][0]) / 2.0)) and round_it > 2.0 * (between + ALONG_M):
					out.append("%s goes through ring %d that it must keep out of, %.1f m of it (%s)" % [_name(i), n, between, _place(i, places[k][0]).round()])
					break
		for i in range(seeds.size(), _lines.size()):
			if _lines[i].is_empty() or not Rect2(_lines[i][0], Vector2.ZERO).expand(_lines[i][_lines[i].size() - 1]).grow(MapGeo.polyline_length(_lines[i])).intersects(ring.box):
				continue
			for p in MapGeo.resample(_lines[i], EVERY_M):
				if ring.has(p) and MapGeo.distance_to_polyline(p, bar) > ALONG_M + TOUCH_M:
					out.append("%s is %.1f m inside ring %d that it must keep out of (%s)" % [_name(i), MapGeo.distance_to_polyline(p, bar), n, p.round()])
					break
	return out

static func _box(line: PackedVector2Array) -> Rect2:
	var box := Rect2(line[0], Vector2.ZERO)
	for p in line:
		box = box.expand(p)
	return box

## Streets that are no line, that cross themselves, or that run beside themselves: within NEAR_M of a part of
## themselves ITSELF_M or more away along the street, the same way, for more than NEAR_FOR_M.
func itself() -> PackedStringArray:
	var out := _broken.duplicate()
	var same_way := cos(deg_to_rad(SAME_WAY_DEG))
	for i in range(seeds.size(), _lines.size()):
		var line := _lines[i]
		if line.is_empty():
			continue
		var starts := PackedFloat32Array([0.0])
		for k in range(1, line.size()):
			starts.append(starts[k - 1] + line[k - 1].distance_to(line[k]))
		var crosses := false
		for k in range(1, line.size()):
			for j in range(k + 2, line.size()):
				# MapGeo's, which does not take two pieces in one straight line for a crossing as the engine's does.
				var crossing: Variant = MapGeo.segment_crossing(line[k - 1], line[k], line[j - 1], line[j])
				if crossing != null and not crosses:
					crosses = true
					out.append("%s crosses itself at %.0f and %.0f m (%s)" % [_name(i), starts[k - 1] + line[k - 1].distance_to(crossing), starts[j - 1] + line[j - 1].distance_to(crossing), (crossing as Vector2).round()])
		var run_from := -1.0
		var run_to := -1.0
		var walked := 0.0
		for p in MapGeo.resample(line, EVERY_M):
			var is_beside := false
			for stretch in _near(Rect2(p, Vector2.ZERO).grow(NEAR_M)):
				if _line_of[stretch] != i or is_beside:
					continue
				var nearest := Geometry2D.get_closest_point_to_segment(p, _from[stretch], _to[stretch])
				var metres := _starts_m[stretch] + _from[stretch].distance_to(nearest)
				if p.distance_to(nearest) < NEAR_M and absf(metres - walked) >= ITSELF_M:
					var way := (_place(i, walked + 0.5) - _place(i, walked - 0.5)).normalized()
					is_beside = absf(way.dot((_to[stretch] - _from[stretch]).normalized())) > same_way
			if is_beside:
				run_from = walked if run_from < 0.0 else run_from
				run_to = walked
			if (not is_beside and walked - run_to > 2.0 * EVERY_M) or walked + EVERY_M > starts[starts.size() - 1]:
				if run_from >= 0.0 and run_to - run_from > NEAR_FOR_M:
					out.append("%s runs beside itself for %.0f m, from %.0f m along (%s)" % [_name(i), run_to - run_from, run_from, _at(i, run_from)])
					break
				run_from = -1.0
			walked += EVERY_M
	return out

## Streets with two points that follow each other nearer than CRUMB_M: each once, with how many such it has.
func crumbs() -> PackedStringArray:
	var out := PackedStringArray()
	for street in streets.size():
		var line := _lines[seeds.size() + street]
		var count := 0
		var first := 0
		for k in range(1, line.size()):
			if line[k].distance_to(line[k - 1]) < CRUMB_M:
				first = k if count == 0 else first
				count += 1
		if count > 0:
			out.append("street %d has %d points under %.1f m from the one before, the first %.2f m (%s)" % [street, count, CRUMB_M, line[first].distance_to(line[first - 1]), line[first].round()])
	return out

## The ends of one street that are stubs.
func stubs_of(street: int) -> PackedStringArray:
	var out := PackedStringArray()
	var i := seeds.size() + street
	for is_start: bool in [true, false]:
		var points := PackedVector2Array()
		for p in _lines[i]:
			if points.is_empty() or p.distance_to(points[points.size() - 1]) > 0.001:
				points.append(p)
		if not is_start:
			points.reverse()
		var length := MapGeo.polyline_length(points)
		var joined := false
		var joins := PackedFloat32Array()    # from this end
		for metres in junctions[i]:
			joins.append(metres if is_start else length - metres)
			joined = joined or joins[joins.size() - 1] <= SAME_PLACE_M
		var along := 0.0
		var a := 1
		while joined and a < points.size() - 1:
			along += points[a - 1].distance_to(points[a])
			if along > STUB_M:
				break
			var net := 0.0
			var reach := 0.0
			var is_at_join := false
			for b in range(a, points.size() - 1):
				reach += points[b - 1].distance_to(points[b]) if b > a else 0.0
				if reach > TURN_OVER_M:
					break
				for at in joins:
					is_at_join = is_at_join or (at > SAME_PLACE_M and at <= along + reach + SAME_PLACE_M)
				net += rad_to_deg((points[b] - points[b - 1]).angle_to(points[b + 1] - points[b]))
				if absf(net) >= STUB_DEG:
					break
			if is_at_join:
				break
			if absf(net) >= STUB_DEG:
				out.append("street %d comes to its %s by a stretch of %.1f m across: it turns %.0f degrees there (%s)" % [street, "start" if is_start else "end", along, absf(net), points[a].round()])
				break
			a += 1
	return out

## The places where the streets turn more sharply than they may.
func hooks() -> PackedStringArray:
	var out := PackedStringArray()
	for street in streets.size():
		out.append_array(hooks_of(street))
	return out

## The same of one street.
func hooks_of(street: int) -> PackedStringArray:
	var out := PackedStringArray()
	var i := seeds.size() + street
	var points := PackedVector2Array()    # without those that lie on the one before
	for p in _lines[i]:
		if points.is_empty() or p.distance_to(points[points.size() - 1]) > 0.001:
			points.append(p)
	var along := PackedFloat32Array([0.0])
	var turn := PackedFloat32Array([0.0])
	for k in range(1, points.size()):
		along.append(along[k - 1] + points[k - 1].distance_to(points[k]))
		turn.append(rad_to_deg((points[k] - points[k - 1]).angle_to(points[k + 1] - points[k])) if k < points.size() - 1 else 0.0)
	var a := 1
	while a < points.size() - 1:
		var net := 0.0
		var found := false
		for b in range(a, points.size() - 1):
			if along[b] - along[a] > TURN_OVER_M:
				break
			net += turn[b]
			if absf(net) > SHARP_DEG:
				# Judged where it first turns so far: what comes after is looked at from the points after. The
				# turn starts at the first point that turns, not at one the street runs straight through.
				var from := a
				while from < b and absf(turn[from]) < STRAIGHT_DEG:
					from += 1
				if not _has_junction(i, along[from], along[b]) and not _is_jog(points, turn, along, from, b):
					out.append("street %d turns %.0f degrees in %.1f m, %.0f m along (%s)" % [street, absf(net), along[b] - along[from], along[from], points[from].round()])
					found = true
				break
		# What follows a hook within TURN_OVER_M is the same hook.
		var from_m := along[a]
		a += 1
		while found and a < points.size() - 1 and along[a] - from_m <= TURN_OVER_M:
			a += 1
	return out

func _has_junction(i: int, from_m: float, to_m: float) -> bool:
	for metres in junctions[i]:
		if metres >= from_m - SAME_PLACE_M and metres <= to_m + SAME_PLACE_M:
			return true
	return false

## Whether the turns from point `a` to point `b` are part of a jog: with the turns before or after them, all within
## JOG_OVER_M, the street comes back to the direction it had to within JOG_DEG, has never turned more than
## JOG_BACK_DEG from it, and lies JOG_FROM_M or more to one side of where it would have run.
static func _is_jog(points: PackedVector2Array, turn: PackedFloat32Array, along: PackedFloat32Array, a: int, b: int) -> bool:
	for first in range(a, 0, -1):
		if along[b] - along[first] > JOG_OVER_M:
			break
		var came := (points[first] - points[first - 1]).normalized()
		var net := 0.0
		var most := 0.0
		for last in range(first, turn.size() - 1):
			if along[last] - along[first] > JOG_OVER_M:
				break
			net += turn[last]
			most = maxf(most, absf(net))
			if last >= b and absf(net) <= JOG_DEG and most <= JOG_BACK_DEG and absf(came.cross(points[last] - points[first])) >= JOG_FROM_M:
				return true
	return false

## Streets whose free end stops just short of a line straight ahead.
func stopped_short() -> PackedStringArray:
	var out := PackedStringArray()
	for street in streets.size():
		var i := seeds.size() + street
		var line := _lines[i]
		for at_start: bool in [true, false]:
			if junctions[i].is_empty() or not is_free(street, at_start):
				continue
			var end := line[0] if at_start else line[line.size() - 1]
			var before := end
			for k in range(1, line.size()):
				before = line[k] if at_start else line[line.size() - 1 - k]
				if before.distance_to(end) >= 1.0:
					break
			var by := _free_end_by(i, end)
			if by != "":
				out.append("%s stops %s (%s)" % [_name(i), by, end.round()])
			var ahead := end + (end - before).normalized() * SHORT_OF_M
			var least := INF
			var nearest := -1
			for stretch in _near(Rect2(end, Vector2.ZERO).expand(ahead)):
				if _line_of[stretch] == i:
					continue
				var crossing: Variant = Geometry2D.segment_intersects_segment(end, ahead, _from[stretch], _to[stretch])
				if crossing != null and end.distance_to(crossing) < least:
					least = end.distance_to(crossing)
					nearest = _line_of[stretch]
			if nearest < 0:
				continue
			# What must be kept out of may lie between. The edge of a ground does not count when the line is within
			# ALONG_M inside it: that is the road along the ground's edge.
			var barred := false
			for ring in keep_out:
				var is_ground := ring.size() > 3 and ring[0] == ring[ring.size() - 1]
				var edges := 0
				for k in range(1, ring.size()):
					var crossing: Variant = Geometry2D.segment_intersects_segment(end, ahead, ring[k - 1], ring[k])
					if crossing != null and end.distance_to(crossing) < least:
						edges += 1
						if not is_ground or least - end.distance_to(crossing) > ALONG_M:
							barred = true
				if is_ground and edges == 0 and MapGeo.point_in_polygon(end.lerp(ahead, least / SHORT_OF_M), ring):
					barred = true
			if not barred:
				out.append("%s stops %.1f m short of %s (%s)" % [_name(i), least, _name(nearest), end.round()])
	return out

## A free end of a later street within SHORT_OF_M of `end`, a free end of street `i`, with no line and nothing to
## keep out of between the two: "" when there is none.
func _free_end_by(i: int, end: Vector2) -> String:
	for other in range(i + 1, _lines.size()):
		for at_start: bool in [true, false]:
			if junctions[other].is_empty() or not is_free(other - seeds.size(), at_start):
				continue
			var tip := _lines[other][0] if at_start else _lines[other][_lines[other].size() - 1]
			if end.distance_to(tip) >= SHORT_OF_M:
				continue
			var between := false
			for stretch in _near(Rect2(end, Vector2.ZERO).expand(tip)):
				if _line_of[stretch] != i and _line_of[stretch] != other \
						and Geometry2D.segment_intersects_segment(end, tip, _from[stretch], _to[stretch]) != null:
					between = true
			for ring in keep_out:
				for k in range(1, ring.size()):
					if Geometry2D.segment_intersects_segment(end, tip, ring[k - 1], ring[k]) != null:
						between = true
			if not between:
				return "%.1f m from the free end of %s" % [end.distance_to(tip), _name(other)]
	return ""

func loose() -> PackedStringArray:
	var reached := PackedByteArray()
	reached.resize(_lines.size())
	var open: Array[int] = []
	for i in seeds.size():
		reached[i] = 1
		open.append(i)
	while not open.is_empty():
		var i: int = open.pop_back()
		for meeting: Array in _met[i]:
			if reached[meeting[1]] == 0:
				reached[meeting[1]] = 1
				open.append(meeting[1])
	var out := PackedStringArray()
	for i in range(seeds.size(), _lines.size()):
		if reached[i] == 0 and not _lines[i].is_empty():
			out.append("%s cannot be reached from a seed (%s)" % [_name(i), _lines[i][0]])
	return out

## The metres between each junction of a line and the next, for a line of `streets`.
func gaps(street: int) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	var places := junctions[seeds.size() + street]
	for k in range(1, places.size()):
		out.append(places[k] - places[k - 1])
	return out

## Whether an end of a street meets nothing: `at_start` for its first point, else its last.
func is_free(street: int, at_start: bool) -> bool:
	var i := seeds.size() + street
	var places := junctions[i]
	if places.is_empty():
		return true
	return places[0] > SAME_PLACE_M if at_start else MapGeo.polyline_length(_lines[i]) - places[places.size() - 1] > SAME_PLACE_M

func _report_run(out: PackedStringArray, i: int, other: int, runs: Dictionary) -> void:
	if runs.has(other) and runs[other][1] - runs[other][0] > NEAR_FOR_M:
		out.append("%s runs beside %s for %.0f m, from %.0f m along (%s)" % [_name(i), _name(other), runs[other][1] - runs[other][0], runs[other][0], _at(i, runs[other][0])])
	runs.erase(other)

func _find_meetings() -> void:
	var done := {}
	for cell: Vector2i in _cells:
		var here: PackedInt32Array = _cells[cell]
		for a in here:
			for b in here:
				if a >= b or _line_of[a] == _line_of[b] or done.has(Vector2i(a, b)):
					continue
				done[Vector2i(a, b)] = true
				var crossing: Variant = Geometry2D.segment_intersects_segment(_from[a], _to[a], _from[b], _to[b])
				if crossing != null:
					_meet(a, crossing, b, crossing)
	# An end that lies on another line, where rounding may hide the crossing.
	for i in _lines.size():
		if _lines[i].is_empty():
			continue
		for end: Vector2 in [_lines[i][0], _lines[i][_lines[i].size() - 1]]:
			for stretch in _near(Rect2(end, Vector2.ZERO).grow(TOUCH_M)):
				if _line_of[stretch] == i:
					continue
				var nearest := Geometry2D.get_closest_point_to_segment(end, _from[stretch], _to[stretch])
				if end.distance_to(nearest) <= TOUCH_M:
					_met[i].append([0.0 if end == _lines[i][0] else MapGeo.polyline_length(_lines[i]), _line_of[stretch]])
					_met[_line_of[stretch]].append([_starts_m[stretch] + _from[stretch].distance_to(nearest), i])

## Lines that continue each other: an end of one within SAME_PLACE_M of an end of another, the one going on the
## way the other came to within SAME_WAY_DEG.
func _find_chains() -> void:
	var ends := {}    # cell -> [line, its end, the way out of the line there]
	var same_way := cos(deg_to_rad(SAME_WAY_DEG))
	for i in _lines.size():
		if _lines[i].is_empty():
			continue
		var length := MapGeo.polyline_length(_lines[i])
		for at_start: bool in [true, false]:
			var end := _lines[i][0] if at_start else _lines[i][_lines[i].size() - 1]
			var out := (end - _place(i, minf(WAY_OVER_M, length) if at_start else maxf(length - WAY_OVER_M, 0.0))).normalized()
			for cell in _cells_over(Rect2(end, Vector2.ZERO).grow(SAME_PLACE_M)):
				for other: Array in ends.get(cell, []):
					if other[0] != i and end.distance_to(other[1]) <= SAME_PLACE_M and _chain[other[0]] != _chain[i] \
							and out.dot(other[2]) < -same_way:
						var old := _chain[i]
						for n in _chain.size():
							if _chain[n] == old:
								_chain[n] = _chain[other[0]]
			var home := Vector2i(floori(end.x / CELL_M), floori(end.y / CELL_M))
			if not ends.has(home):
				ends[home] = []
			ends[home].append([i, end, out])

func _meet(a: int, at_a: Vector2, b: int, at_b: Vector2) -> void:
	_met[_line_of[a]].append([_starts_m[a] + _from[a].distance_to(at_a), _line_of[b]])
	_met[_line_of[b]].append([_starts_m[b] + _from[b].distance_to(at_b), _line_of[a]])

func _near(box: Rect2) -> PackedInt32Array:
	var out := PackedInt32Array()
	for cell in _cells_over(box):
		out.append_array(_cells.get(cell, PackedInt32Array()))
	return out

static func _cells_over(box: Rect2) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for x in range(floori(box.position.x / CELL_M), floori(box.end.x / CELL_M) + 1):
		for y in range(floori(box.position.y / CELL_M), floori(box.end.y / CELL_M) + 1):
			out.append(Vector2i(x, y))
	return out

func _name(i: int) -> String:
	return "seed %d" % i if i < seeds.size() else "street %d" % (i - seeds.size())

func _at(i: int, metres: float) -> String:
	return str(_place(i, metres).round())

## The place `metres` along a line, or its nearer end.
func _place(i: int, metres: float) -> Vector2:
	var walked := 0.0
	for k in range(1, _lines[i].size()):
		var step := _lines[i][k - 1].distance_to(_lines[i][k])
		if walked + step >= metres and step > 0.0:
			return _lines[i][k - 1].lerp(_lines[i][k], maxf(metres - walked, 0.0) / step)
		walked += step
	return _lines[i][_lines[i].size() - 1]
