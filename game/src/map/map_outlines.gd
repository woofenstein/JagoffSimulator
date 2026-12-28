class_name MapOutlines
extends RefCounted
## Measures between outlines, and of a line inside them. An outline is a closed ring, its first point
## repeated last. An area may have several, which need not share their borders exactly.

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

## How much of a line lies inside any of the rings. Where it is inside two that overlap, it counts once.
static func length_inside(line: PackedVector2Array, rings: Array[PackedVector2Array]) -> float:
	var total := 0.0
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
			var piece := cuts[k] - cuts[k - 1]
			if piece > 0.0:
				var middle := from.lerp(to, (cuts[k] + cuts[k - 1]) / 2.0 / length)
				if rings.any(func(ring: PackedVector2Array) -> bool: return MapGeo.point_in_polygon(middle, ring)):
					total += piece
	return total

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
