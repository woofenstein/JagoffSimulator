extends RefCounted
## Measures laid side streets against the rules that keep slivers out, from their lines alone: it knows nothing of
## how they were laid. `streets` are what was laid, `seeds` the roads and streets that were there before.
##   - Beside: no street runs within NEAR_M of another line, the same way to within SAME_WAY_DEG, for more than
##     NEAR_FOR_M. Lines that cross or meet at a wider angle than that do not run beside each other.
##   - Junctions: no two junctions on one line are nearer than JUNCTION_M, when a street has part in either.
##   - Free ends: a street's end that meets nothing is FREE_END_M or more from the street's last junction.
##   - Loose: every street can be reached from a seed by way of junctions.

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
## An end this near a line is on it.
const TOUCH_M := 0.05
## Junctions this near each other on a line are one: a crossing of three lines, or a street carried on by another.
const SAME_PLACE_M := 1.0
## A street is looked at this often along its length.
const EVERY_M := 2.0
const CELL_M := 40.0

var streets: Array[PackedVector2Array]
var seeds: Array[PackedVector2Array]
## What the streets had to keep out of, each a line or a closed ring.
var keep_out: Array[PackedVector2Array]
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

func _init(laid: Array[PackedVector2Array], there_before: Array[PackedVector2Array], kept_out: Array[PackedVector2Array] = []) -> void:
	streets = laid
	seeds = there_before
	keep_out = kept_out
	_lines = seeds + streets
	for i in _lines.size():
		_met.append([])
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
	return beside() + close_junctions() + short_ends() + stopped_short() + loose()

func beside() -> PackedStringArray:
	var out := PackedStringArray()
	var same_way := cos(deg_to_rad(SAME_WAY_DEG))
	for i in range(seeds.size(), _lines.size()):
		var runs := {}    # the other line -> [metres along where the run began, where it was last seen]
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
					if other == i or seen.has(other):
						continue
					var nearest := Geometry2D.get_closest_point_to_segment(p, _from[stretch], _to[stretch])
					if p.distance_to(nearest) >= NEAR_M:
						continue
					# Which way the other line runs there is taken over WAY_OVER_M to either side: a jog of a few
					# metres in a road drawn by hand is not a line that runs beside anything.
					var metres := _starts_m[stretch] + _from[stretch].distance_to(nearest)
					var over := WAY_OVER_M if other < seeds.size() else 0.5
					var its_way := (_place(other, metres + over) - _place(other, metres - over)).normalized()
					if absf(way.dot(its_way)) > same_way:
						seen[other] = true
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
				if is_ground and edges == 0 and Geometry2D.is_point_in_polygon(end.lerp(ahead, least / SHORT_OF_M), ring):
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
		if reached[i] == 0:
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
		for end: Vector2 in [_lines[i][0], _lines[i][_lines[i].size() - 1]]:
			for stretch in _near(Rect2(end, Vector2.ZERO).grow(TOUCH_M)):
				if _line_of[stretch] == i:
					continue
				var nearest := Geometry2D.get_closest_point_to_segment(end, _from[stretch], _to[stretch])
				if end.distance_to(nearest) <= TOUCH_M:
					_met[i].append([0.0 if end == _lines[i][0] else MapGeo.polyline_length(_lines[i]), _line_of[stretch]])
					_met[_line_of[stretch]].append([_starts_m[stretch] + _from[stretch].distance_to(nearest), i])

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
