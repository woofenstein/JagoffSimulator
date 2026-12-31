class_name MapGeo
extends RefCounted
## Projection and flat geometry for the map code.
## Positions are metres from the origin: x east, y south.

const EARTH_RADIUS_M := 6371008.8
## Segments this close to touching at an end do touch.
const TOUCH_M := 0.001

## Latitude and longitude stay 64-bit floats up to here: a Vector2 holds 32 bits, which at
## 80 degrees west is a third of a metre. In metres from the origin 32 bits are ample.
static func to_real(lat: float, lon: float, origin_lat: float, origin_lon: float) -> Vector2:
	return Vector2(
		deg_to_rad(lon - origin_lon) * EARTH_RADIUS_M * cos(deg_to_rad(origin_lat)),
		-deg_to_rad(lat - origin_lat) * EARTH_RADIUS_M)

## Compass bearing of `v`: 0 north, clockwise, from 0 up to but not including 360.
static func bearing_deg(v: Vector2) -> float:
	var deg := fposmod(rad_to_deg(atan2(v.x, -v.y)), 360.0)
	return 0.0 if deg >= 360.0 else deg

static func polyline_length(p: PackedVector2Array) -> float:
	var total := 0.0
	for i in range(1, p.size()):
		total += p[i - 1].distance_to(p[i])
	return total

## Points every `spacing` along the line, measured round its bends, and its last point.
static func resample(p: PackedVector2Array, spacing: float) -> PackedVector2Array:
	assert(spacing > 0.0)
	if p.size() < 2:
		return p.duplicate()
	var out := PackedVector2Array([p[0]])
	var last := polyline_length(p) - spacing * 0.001    # a point this near the end is the end
	var next := spacing
	var walked := 0.0
	for i in range(1, p.size()):
		var step := p[i - 1].distance_to(p[i])
		while next <= walked + step and next < last:
			out.append(p[i - 1].lerp(p[i], (next - walked) / step))
			next += spacing
		walked += step
	out.append(p[p.size() - 1])
	return out

## Which points of a line are enough to draw it, in order: none of those left out is farther than `slack` from
## the line through the rest. The two ends are always kept.
static func points_to_keep(p: PackedVector2Array, slack: float) -> PackedInt32Array:
	var keep := PackedByteArray()
	keep.resize(p.size())
	var open: Array[Vector2i] = [Vector2i(0, p.size() - 1)]
	while not open.is_empty():
		var part: Vector2i = open.pop_back()
		if part.y < 0:
			break
		keep[part.x] = 1
		keep[part.y] = 1
		var most := slack
		var farthest := -1
		for i in range(part.x + 1, part.y):
			var off := p[i].distance_to(Geometry2D.get_closest_point_to_segment(p[i], p[part.x], p[part.y]))
			if off > most:
				most = off
				farthest = i
		if farthest >= 0:
			open.append(Vector2i(part.x, farthest))
			open.append(Vector2i(farthest, part.y))
	var out := PackedInt32Array()
	for i in p.size():
		if keep[i] == 1:
			out.append(i)
	return out

## A ring kept for many point_in_polygon questions. `has` gives the same answers, and looks only at the edges
## that are level with the point.
class Ring:
	const BAND_M := 40.0
	var points: PackedVector2Array
	var box := Rect2()
	var _bands: Array[PackedInt32Array] = []    # for each band of BAND_M from the top of the box, the edges in it, by their second point

	func _init(ring: PackedVector2Array) -> void:
		points = ring
		if ring.is_empty():
			return
		box = Rect2(ring[0], Vector2.ZERO)
		for p in ring:
			box = box.expand(p)
		_bands.resize(floori(box.size.y / BAND_M) + 1)
		for i in ring.size():
			var a := ring[i - 1 if i > 0 else ring.size() - 1]
			var b := ring[i]
			for band in range(floori((minf(a.y, b.y) - box.position.y) / BAND_M), floori((maxf(a.y, b.y) - box.position.y) / BAND_M) + 1):
				_bands[band].append(i)

	func has(pt: Vector2) -> bool:
		if _bands.is_empty() or not box.has_point(pt):
			return false
		var inside := false
		for i in _bands[floori((pt.y - box.position.y) / BAND_M)]:
			var a := points[i - 1 if i > 0 else points.size() - 1]
			var b := points[i]
			if (a.y > pt.y) != (b.y > pt.y) and pt.x < a.x + (b.x - a.x) * (pt.y - a.y) / (b.y - a.y):
				inside = not inside
		return inside

## The first point may be repeated last or not. A point exactly on the edge may read either way.
static func point_in_polygon(pt: Vector2, poly: PackedVector2Array) -> bool:
	if poly.is_empty():
		return false
	var inside := false
	var a := poly[poly.size() - 1]
	for b in poly:
		if (a.y > pt.y) != (b.y > pt.y) and pt.x < a.x + (b.x - a.x) * (pt.y - a.y) / (b.y - a.y):
			inside = not inside
		a = b
	return inside

## Where two segments cross, as a Vector2, or null. An end shared by both does not count;
## an end of one on the middle of the other does, to within a millimetre. Parallel segments
## never cross. Where a line has a vertex on another line, both of its segments that meet
## there may report the crossing.
static func segment_crossing(a1: Vector2, a2: Vector2, b1: Vector2, b2: Vector2) -> Variant:
	if a1 == b1 or a1 == b2 or a2 == b1 or a2 == b2:
		return null
	var a := a2 - a1
	var b := b2 - b1
	var gap := b1 - a1
	# Written out, because Vector2.cross() rounds to 32 bits.
	var turn := a.x * b.y - a.y * b.x
	if is_zero_approx(turn):
		return null
	var along_a := (gap.x * b.y - gap.y * b.x) / turn
	var along_b := (gap.x * a.y - gap.y * a.x) / turn
	var spare_a := TOUCH_M / a.length()
	var spare_b := TOUCH_M / b.length()
	if along_a < -spare_a or along_a > 1.0 + spare_a or along_b < -spare_b or along_b > 1.0 + spare_b:
		return null
	return a1 + a * clampf(along_a, 0.0, 1.0)

## INF for an empty line.
static func distance_to_polyline(pt: Vector2, p: PackedVector2Array) -> float:
	if p.size() == 1:
		return pt.distance_to(p[0])
	var best := INF
	for i in range(1, p.size()):
		best = minf(best, pt.distance_to(Geometry2D.get_closest_point_to_segment(pt, p[i - 1], p[i])))
	return best

## A landmark's footprint as a closed ring: size.x along its compass bearing, and size.y across that. Its first side
## is the one on the left of someone who looks along the bearing, from its near end.
static func footprint(middle: Vector2, size: Vector2, bearing_deg: float) -> PackedVector2Array:
	var along := Vector2.UP.rotated(deg_to_rad(bearing_deg)) * size.x / 2.0
	var across := Vector2.RIGHT.rotated(deg_to_rad(bearing_deg)) * size.y / 2.0
	return PackedVector2Array([middle - along - across, middle + along - across, middle + along + across, middle - along + across, middle - along - across])
