class_name MapOutlines
extends RefCounted
## Measures between outlines, and of a line inside them. An outline is a closed ring, its first point
## repeated last. An area may have several, which need not share their borders exactly.

## Two stretches of a line that are no farther apart than this meet: rounding is less.
const SAME_PLACE_M := 0.01
## How closely the end of a stretch near an edge is found.
const END_WITHIN_M := 0.001

## Whether two lines come within `limit` of each other anywhere.
static func is_within(a: PackedVector2Array, b: PackedVector2Array, limit: float) -> bool:
	var near_b := _segments_near(b, _box(a).grow(limit))
	if near_b.is_empty():
		return false
	for i in _segments_near(a, _box(b).grow(limit)):
		var reach := _box_of(a[i - 1], a[i]).grow(limit)
		for j in near_b:
			if reach.intersects(_box_of(b[j - 1], b[j]), true) and _apart(a, i, b, j) <= limit:
				return true
	return false

## Whether any line of one comes within `limit` of any line of the other.
static func any_within(a: Array[PackedVector2Array], b: Array[PackedVector2Array], limit: float) -> bool:
	for line in a:
		for other in b:
			if is_within(line, other, limit):
				return true
	return false

## The least distance between any line of one and any line of the other. Slow: every piece of the one is
## measured against every piece of the other.
static func gap(a: Array[PackedVector2Array], b: Array[PackedVector2Array]) -> float:
	var least := INF
	for line in a:
		for other in b:
			for i in range(1, line.size()):
				for j in range(1, other.size()):
					least = minf(least, _apart(line, i, other, j))
	return least

## How much of a line lies inside any of the rings or runs along the edge of one: within `reach` of it, on
## either side, for `least` metres without a break. Such a stretch counts whole, and no part counts twice.
static func length_served(line: PackedVector2Array, rings: Array[PackedVector2Array], reach: float, least: float) -> float:
	var stretches := _stretches_inside(line, rings)
	for stretch in _joined(_stretches_near(line, rings, reach)):
		if stretch[1] - stretch[0] >= least:
			stretches.append(stretch)
	var total := 0.0
	for stretch in _joined(stretches):
		total += stretch[1] - stretch[0]
	return total

## Stretches of a line are [from, to], in metres along it.
static func _stretches_inside(line: PackedVector2Array, rings: Array[PackedVector2Array]) -> Array[PackedFloat64Array]:
	var out: Array[PackedFloat64Array] = []
	var walked := 0.0
	for i in range(1, line.size()):
		var from := line[i - 1]
		var to := line[i]
		var length := from.distance_to(to)
		var cuts := PackedFloat64Array([0.0, length])    # in and out change only where the line crosses a ring
		for ring in rings:
			for j in _segments_near(ring, _box_of(from, to)):
				var crossing: Variant = MapGeo.segment_crossing(from, to, ring[j - 1], ring[j])
				if crossing != null:
					cuts.append(from.distance_to(crossing))
		cuts.sort()
		for k in range(1, cuts.size()):
			if cuts[k] > cuts[k - 1]:
				var middle := from.lerp(to, (cuts[k] + cuts[k - 1]) / 2.0 / length)
				if rings.any(func(ring: PackedVector2Array) -> bool: return MapGeo.point_in_polygon(middle, ring)):
					out.append(PackedFloat64Array([walked + cuts[k - 1], walked + cuts[k]]))
		walked += length
	return out

## The stretches within `reach` of any ring's line, one for each pair of segments that are.
static func _stretches_near(line: PackedVector2Array, rings: Array[PackedVector2Array], reach: float) -> Array[PackedFloat64Array]:
	var out: Array[PackedFloat64Array] = []
	var walked := 0.0
	for i in range(1, line.size()):
		var from := line[i - 1]
		var to := line[i]
		var length := from.distance_to(to)
		for ring in rings:
			for j in _segments_near(ring, _box_of(from, to).grow(reach)):
				var nearest := Geometry2D.get_closest_points_between_segments(from, to, ring[j - 1], ring[j])
				if nearest[0].distance_to(nearest[1]) <= reach:
					# Away from its nearest place a straight line only gets farther from a segment, either way.
					var middle := from.distance_to(nearest[0])
					out.append(PackedFloat64Array([
						walked + middle - _still_near(nearest[0], from, ring[j - 1], ring[j], reach),
						walked + middle + _still_near(nearest[0], to, ring[j - 1], ring[j], reach)]))
		walked += length
	return out

## How far one can go from `start`, which is within `reach` of the segment from a to b, towards `end` and still be so.
static func _still_near(start: Vector2, end: Vector2, a: Vector2, b: Vector2, reach: float) -> float:
	var length := start.distance_to(end)
	var near := 0.0
	var far := 1.0
	if end.distance_to(Geometry2D.get_closest_point_to_segment(end, a, b)) <= reach:
		near = 1.0
	while (far - near) * length > END_WITHIN_M:
		var middle := (near + far) / 2.0
		var at := start.lerp(end, middle)
		if at.distance_to(Geometry2D.get_closest_point_to_segment(at, a, b)) <= reach:
			near = middle
		else:
			far = middle
	return length * near

## The same stretches in order, with those that meet or overlap made one.
static func _joined(stretches: Array[PackedFloat64Array]) -> Array[PackedFloat64Array]:
	stretches.sort_custom(func(a: PackedFloat64Array, b: PackedFloat64Array) -> bool: return a[0] < b[0])    # sort() cannot order these
	var out: Array[PackedFloat64Array] = []
	for stretch in stretches:
		if out.is_empty() or stretch[0] > out[-1][1] + SAME_PLACE_M:
			out.append(stretch.duplicate())
		elif stretch[1] > out[-1][1]:
			out[-1][1] = stretch[1]
	return out

static func _apart(a: PackedVector2Array, i: int, b: PackedVector2Array, j: int) -> float:
	var nearest := Geometry2D.get_closest_points_between_segments(a[i - 1], a[i], b[j - 1], b[j])
	return nearest[0].distance_to(nearest[1])

## The segments whose box meets this one, each known by its second point.
static func _segments_near(line: PackedVector2Array, box: Rect2) -> PackedInt32Array:
	var out := PackedInt32Array()
	for i in range(1, line.size()):
		if box.intersects(_box_of(line[i - 1], line[i]), true):
			out.append(i)
	return out

static func _box_of(p: Vector2, q: Vector2) -> Rect2:
	return Rect2(p, Vector2.ZERO).expand(q)

static func _box(line: PackedVector2Array) -> Rect2:
	var box := Rect2(line[0], Vector2.ZERO)
	for p in line:
		box = box.expand(p)
	return box
