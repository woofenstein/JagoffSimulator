class_name MapStreetHeights
extends RefCounted
## Where the lines of a layer of side streets meet, the blocks between those places, and the heights of both: the part
## of the work of MapStreetMaking that comes after the laying. MapStreetMaking has the rest and extends this, and so
## does what extends that. It gives the net its lines; here they are joined, measured against the ground, and left out
## where they cannot be.

enum { ROAD, PIN, LAID }
const NONE := -1
## How the reason starts of a block left out that the roads by the water hold up.
const HELD_UP := "no lower than the roads by the water, "

var map: BuiltMap
var out: MapStreets
var field: MapStreetField
## The lines that streets grow from and join: the roads in the pieces of them that are on the ground, then the
## pins, then the streets as they are laid. For each, what it is and its area; for a piece of road the road's index
## and the metres along the road to where the piece starts; for a pin its name and id.
var net := Net.new()
var kind := PackedByteArray()
var area: Array[StringName] = []
var road := PackedInt32Array()
var road_m := PackedFloat32Array()
var pin_name := PackedStringArray()
var pin_id: Array[StringName] = []
## Where lines meet. For each such place: where it is, the road that is there with the metres along it, or NONE,
## the ground's height and the height the streets have there.
var node_at := PackedVector2Array()
var node_road := PackedInt32Array()
var node_road_m := PackedFloat32Array()
var node_ground := PackedFloat32Array()
var node_height := PackedFloat32Array()
var node_cells: Dictionary = {}    # Vector2i -> PackedInt32Array of nodes, by cells of 2 * MapStreets.SAME_JOIN_M
## For each line of the net that is no road: the nodes along it, its two ends among them, with the metres to
## each; the line with a point at each of them, and which point that is; and whether the stretch from each node
## to the next is still part of the layer.
var met: Array[Dictionary] = []    # while the nodes are found: node -> metres along
var stop_node: Array[PackedInt32Array] = []
var stop_m: Array[PackedFloat32Array] = []
var stop_point: Array[PackedInt32Array] = []
var points: Array[PackedVector2Array] = []
var points_m: Array[PackedFloat32Array] = []
var alive: Array[PackedByteArray] = []
## How many lines have a living stretch at each node, and whether it is a join: two lines, or a line and a road.
var node_lines := PackedInt32Array()
var is_join := PackedByteArray()
## The blocks: stretches of one line from a join or an end to the next. For each its line and its first and last
## stop on it.
var block_line := PackedInt32Array()
var block_from := PackedInt32Array()
var block_to := PackedInt32Array()
var blocks_out := 0
var ground_under: Dictionary = {}    # (line, first stop, last stop) of a block -> the ground under it
## By the water no street lies lower than the lowest road there: see MapRiverside. A run is what is left of a line
## from one gap to the next, which becomes a street. For each run the height it may not be under, -INF when it is not
## by the water; the same for each block, which is that of its run; and for each node the greatest of the runs there.
var riverside: MapRiverside
var run_lowest: Dictionary = {}    # (line, first stop, last stop) of a run -> the height
var block_lowest := PackedFloat32Array()
var node_lowest := PackedFloat32Array()
var profiles: Dictionary = {}        # the same of a block that changes slope between its joins -> its profile_over()

# --- Where the lines meet ---

## A node wherever a street crosses or touches a road or another street. Roads among themselves are not looked at.
func _find_nodes() -> void:
	for i in net.lines.size():
		met.append({})
	var done := {}
	for here: PackedInt32Array in net.cells.values():
		for a in here:
			for b in here:
				var first := net.line_of[a]
				var second := net.line_of[b]
				if a >= b or first == second or (kind[first] == ROAD and kind[second] == ROAD) or done.has(Vector2i(a, b)):
					continue
				done[Vector2i(a, b)] = true
				var at: Variant = Geometry2D.segment_intersects_segment(net.from[a], net.to[a], net.from[b], net.to[b])
				if at != null:
					var node := _node_at(at)
					_meet(node, first, net.starts_m[a] + net.from[a].distance_to(at))
					_meet(node, second, net.starts_m[b] + net.from[b].distance_to(at))
	# A point of a street that lies on another line, where rounding may hide the crossing: its end, or the
	# point it has where it crosses.
	for i in net.lines.size():
		if kind[i] == ROAD:
			continue
		var line := net.lines[i]
		var walked := 0.0
		for k in line.size():
			walked += line[k].distance_to(line[k - 1]) if k > 0 else 0.0
			for stretch in net.near(Rect2(line[k], Vector2.ZERO).grow(MapStreets.TOUCH_M)):
				var on := Geometry2D.get_closest_point_to_segment(line[k], net.from[stretch], net.to[stretch])
				if net.line_of[stretch] != i and line[k].distance_to(on) <= MapStreets.TOUCH_M:
					var node := _node_at(line[k])
					_meet(node, i, walked)
					_meet(node, net.line_of[stretch], net.starts_m[stretch] + net.from[stretch].distance_to(on))

## The node within MapStreets.SAME_JOIN_M of a place, or a new one there.
func _node_at(at: Vector2) -> int:
	var cell := Vector2i((at / (2.0 * MapStreets.SAME_JOIN_M)).floor())
	for x in range(-1, 2):
		for y in range(-1, 2):
			for node: int in node_cells.get(cell + Vector2i(x, y), PackedInt32Array()):
				if node_at[node].distance_to(at) <= MapStreets.SAME_JOIN_M:
					return node
	node_cells.get_or_add(cell, PackedInt32Array()).append(node_at.size())
	return _new_node(at)

func _new_node(at: Vector2) -> int:
	node_at.append(at)
	node_road.append(NONE)
	node_road_m.append(0.0)
	node_ground.append(field.height_at(at))
	node_height.append(0.0)
	return node_at.size() - 1

func _meet(node: int, line: int, metres: float) -> void:
	if kind[line] != ROAD:
		if not met[line].has(node):
			met[line][node] = metres
	elif node_road[node] == NONE:
		node_road[node] = road[line]
		node_road_m[node] = road_m[line] + metres

## Puts the nodes of each line in order along it, gives the line a node at each end that has none, and a point at
## every node.
func _find_stops() -> void:
	for i in net.lines.size():
		var nodes := PackedInt32Array()
		var metres := PackedFloat32Array()
		var at_points := PackedInt32Array()
		var with_nodes := PackedVector2Array()
		var with_m := PackedFloat32Array()
		if kind[i] != ROAD:
			var line := net.lines[i]
			var length := MapGeo.polyline_length(line)
			var order: Array = met[i].keys()
			order.sort_custom(func(a: int, b: int) -> bool: return met[i][a] < met[i][b])
			for node: int in order:
				nodes.append(node)
				metres.append(0.0 if met[i][node] <= MapStreets.SAME_JOIN_M else length if met[i][node] >= length - MapStreets.SAME_JOIN_M else met[i][node])
			if nodes.is_empty() or metres[0] > 0.0:
				nodes.insert(0, _new_node(line[0]))
				metres.insert(0, 0.0)
			if metres[metres.size() - 1] < length - MapStreets.SAME_JOIN_M:
				nodes.append(_new_node(line[line.size() - 1]))
				metres.append(length)
			var next := 0
			var walked := 0.0
			for k in line.size():
				walked += line[k].distance_to(line[k - 1]) if k > 0 else 0.0
				while next < nodes.size() and metres[next] < walked - 0.01:
					at_points.append(with_nodes.size())
					with_nodes.append(line[k - 1].lerp(line[k], 1.0 - (walked - metres[next]) / line[k].distance_to(line[k - 1])))
					with_m.append(metres[next])
					next += 1
				if next < nodes.size() and absf(metres[next] - walked) <= 0.01:
					at_points.append(with_nodes.size())
					next += 1
				with_nodes.append(line[k])
				with_m.append(walked)
			while next < nodes.size():    # rounding: what is left is at the end
				at_points.append(with_nodes.size() - 1)
				next += 1
		stop_node.append(nodes)
		stop_m.append(metres)
		stop_point.append(at_points)
		points.append(with_nodes)
		points_m.append(with_m)
		var living := PackedByteArray()
		living.resize(maxi(nodes.size() - 1, 0))
		living.fill(1)
		alive.append(living)
	node_lines.resize(node_at.size())
	is_join.resize(node_at.size())

# --- Heights, and what is left out ---

## Which nodes are joins, and the blocks between them.
func _find_blocks() -> void:
	node_lines.fill(0)
	for i in alive.size():
		for k in stop_node[i].size():
			if (k > 0 and alive[i][k - 1] == 1) or (k < alive[i].size() and alive[i][k] == 1):
				node_lines[stop_node[i][k]] += 1
	for node in node_lines.size():
		is_join[node] = 1 if node_lines[node] >= 2 or (node_lines[node] == 1 and node_road[node] != NONE) else 0
	block_line.clear()
	block_from.clear()
	block_to.clear()
	for i in alive.size():
		var k := 0
		while k < alive[i].size():
			if alive[i][k] == 0:
				k += 1
				continue
			var last := k + 1
			while last < alive[i].size() and alive[i][last] == 1 and is_join[stop_node[i][last]] == 0:
				last += 1
			block_line.append(i)
			block_from.append(k)
			block_to.append(last)
			k = last

func _length(block: int) -> float:
	return stop_m[block_line[block]][block_to[block]] - stop_m[block_line[block]][block_from[block]]

func _first(block: int) -> int:
	return stop_node[block_line[block]][block_from[block]]

func _last(block: int) -> int:
	return stop_node[block_line[block]][block_to[block]]

## Takes out the blocks that no road can be reached from by way of joins, and the ones under FREE_END_M with an
## end that meets nothing. True when it took any out.
func _drop_loose_and_stubs() -> bool:
	var reached := PackedByteArray()
	reached.resize(node_at.size())
	var at_node: Array[PackedInt32Array] = []
	at_node.resize(node_at.size())
	for block in block_line.size():
		at_node[_first(block)].append(block)
		at_node[_last(block)].append(block)
	var open := PackedInt32Array()
	for node in node_at.size():
		if node_road[node] != NONE and node_lines[node] > 0:
			reached[node] = 1
			open.append(node)
	while not open.is_empty():
		var node := open[open.size() - 1]
		open.remove_at(open.size() - 1)
		for block in at_node[node]:
			for other: int in [_first(block), _last(block)]:
				if reached[other] == 0:
					reached[other] = 1
					open.append(other)
	var dropped := false
	for block in block_line.size():
		if reached[_first(block)] == 0:
			_leave_out(block, "no road can be reached from it")
			dropped = true
		elif (is_join[_first(block)] == 0 or is_join[_last(block)] == 0) and _length(block) < MapStreetLaying.FREE_END_M:
			_leave_out(block, "a dead end of %.0f m, which is under %.0f m" % [_length(block), MapStreetLaying.FREE_END_M])
			dropped = true
	return dropped

func _cap(block: int) -> float:
	return MapStreets.PIN_PCT if kind[block_line[block]] == PIN else MapStreets.STREET_PCT

## The ground under a block at places MapStreets.CUT_STEP_M apart or nearer, its two ends among them.
func _ground_under(block: int) -> PackedFloat32Array:
	var key := Vector3i(block_line[block], block_from[block], block_to[block])
	if not ground_under.has(key):
		var under := PackedFloat32Array()
		var start := stop_m[key.x][key.y]
		var steps := maxi(ceili(_length(block) / MapStreets.CUT_STEP_M), 1)
		for step in steps + 1:
			under.append(field.height_at(_place(key.x, start + _length(block) * step / steps)))
		ground_under[key] = under
	return ground_under[key]

## How far a block is beyond what it may be with these heights at its ends, in metres: the rise it has more than
## its slope allows, and how much farther than MapStreets.CUT_M less MapStreets.CUT_SPARE_M it is above or below the ground.
func _beyond(block: int, from_h: float, to_h: float) -> float:
	return MapStreets.beyond_of(PackedVector2Array([Vector2(0.0, from_h), Vector2(_length(block), to_h)]), _ground_under(block), _cap(block), block_lowest[block])

## The last block of the run that `block` is the first of.
func _run_end(block: int) -> int:
	while block + 1 < block_line.size() and block_line[block + 1] == block_line[block] and block_from[block + 1] == block_to[block]:
		block += 1
	return block

## What the run that goes from one block to another may not be lower than: the lowest road by the water, or -INF
## when the run is not by the water.
func _lowest_of(first: int, last: int) -> float:
	if map == null or map.banks_game.is_empty():
		return -INF
	var i := block_line[first]
	var key := Vector3i(i, block_from[first], block_to[last])
	if not run_lowest.has(key):
		if riverside == null:
			riverside = MapRiverside.of(map)
		var line := points[i].slice(stop_point[i][block_from[first]], stop_point[i][block_to[last]] + 1)
		run_lowest[key] = riverside.lowest_road_by(line, MapRiverside.REACH_M - MapStreets.BY_WATER_SPARE_M) \
			if riverside.is_by_water(line, MapStreets.BY_WATER_SPARE_M) else -INF
	return run_lowest[key]

## What each block and each node may not be lower than.
func _find_lowest() -> void:
	node_lowest.resize(node_at.size())
	node_lowest.fill(-INF)
	block_lowest.resize(block_line.size())
	var first := 0
	while first < block_line.size():
		var last := _run_end(first)
		var lowest := _lowest_of(first, last)
		for block in range(first, last + 1):
			block_lowest[block] = lowest
			for node: int in [_first(block), _last(block)]:
				node_lowest[node] = maxf(node_lowest[node], lowest)
		first = last + 1

## Whether a block is held up by the roads by the water: somewhere it may not be as low as the ground is.
func _is_held_up(block: int) -> bool:
	for node: int in [_first(block), _last(block)]:
		if node_road[node] == NONE and node_lowest[node] > node_ground[node] + 0.001:
			return true
	for ground in _ground_under(block):
		if block_lowest[block] > ground + 0.001:
			return true
	return false

## The height of the road at a node that has one.
func _road_height(node: int) -> float:
	return map.roads.height_at(map.roads.roads[node_road[node]].id, node_road_m[node])

## A join with a road is at the road's height. Any other is at the ground's, or by the water at the lowest it may
## be if that is higher. Where a block is then beyond what it may be, its ends that are no joins with a road are
## tried MapStreets.HEIGHT_STEP_M at a time up to MapStreets.SHIFT_M above and below that, never under the lowest
## they may be, and each takes the height nearest the ground at which the blocks that meet there are least beyond it.
func _set_heights() -> void:
	_find_lowest()
	var at_node: Array[PackedInt32Array] = []
	at_node.resize(node_at.size())
	for block in block_line.size():
		at_node[_first(block)].append(block)
		at_node[_last(block)].append(block)
	for node in node_at.size():
		node_height[node] = maxf(node_ground[node], node_lowest[node]) if node_road[node] == NONE else _road_height(node)
	for again in MapStreets.HEIGHT_SWEEPS:
		var changed := false
		for block in block_line.size():
			if _beyond(block, node_height[_first(block)], node_height[_last(block)]) <= 0.0:
				continue
			for node: int in [_first(block), _last(block)]:
				if node_road[node] != NONE:
					continue
				var best := node_height[node]
				var least := INF
				for step in range(0, 2 * roundi(MapStreets.SHIFT_M / MapStreets.HEIGHT_STEP_M) + 1):
					# 0, then one step up, one down, two up and so on: the first of equals is nearest the ground.
					var tried := maxf(node_ground[node], node_lowest[node]) + ceili(step / 2.0) * MapStreets.HEIGHT_STEP_M * (1.0 if step % 2 == 1 else -1.0)
					if tried < node_lowest[node]:
						continue
					var beyond := 0.0
					for other in at_node[node]:
						beyond += _beyond(other, tried if _first(other) == node else node_height[_first(other)],
							tried if _last(other) == node else node_height[_last(other)])
					if beyond < least - 0.001:
						least = beyond
						best = tried
				changed = changed or absf(best - node_height[node]) > 0.001
				node_height[node] = best
		if not changed:
			break

## Takes out the blocks that rise more than they may, or are too far above or below the ground, and that no
## change of slope between their joins brings within those limits. True when it took any.
func _drop_steep() -> bool:
	var dropped := false
	profiles.clear()
	for block in block_line.size():
		var from_h := node_height[_first(block)]
		var to_h := node_height[_last(block)]
		if _beyond(block, from_h, to_h) <= 0.0:
			continue
		var profile := MapStreets.profile_over(_ground_under(block), _length(block), from_h, to_h, _cap(block), block_lowest[block])
		if not profile.is_empty():
			profiles[Vector3i(block_line[block], block_from[block], block_to[block])] = profile
			continue
		dropped = true
		# A block that is too steep may become a flight of steps, but not one that is so for being held up.
		var held_up := HELD_UP if _is_held_up(block) else ""
		var pct := absf(to_h - from_h) / _length(block) * 100.0
		if pct > _cap(block):
			_leave_out(block, held_up + "it rises %.1f m in %.0f m, which is %.0f in a hundred" % [absf(to_h - from_h), _length(block), pct], pct if held_up == "" else -1.0)
			continue
		var under := _ground_under(block)
		var worst := 0.0
		for step in under.size():
			var off := lerpf(from_h, to_h, float(step) / (under.size() - 1)) - under[step]
			worst = off if absf(off) > absf(worst) else worst
		_leave_out(block, held_up + "it would be %.1f m %s the ground" % [absf(worst), "above" if worst > 0.0 else "below"])
	return dropped

func _place(line: int, metres: float) -> Vector2:
	var at := points_m[line]
	var k := clampi(at.bsearch(metres), 1, at.size() - 1)
	var step := at[k] - at[k - 1]
	return points[line][k - 1].lerp(points[line][k], clampf((metres - at[k - 1]) / step, 0.0, 1.0)) if step > 0.0 else points[line][k]

func _leave_out(block: int, why: String, pct: float = -1.0) -> void:
	var i := block_line[block]
	for k in range(block_from[block], block_to[block]):
		alive[i][k] = 0
	var entry := {"id": StringName("out:%s:%d" % [area[i], blocks_out]), "name": pin_name[i] if kind[i] == PIN else "", "area": area[i], "what": &"block", "why": why,
		"pin": pin_id[i] if kind[i] == PIN else &"",
		"line": points[i].slice(stop_point[i][block_from[block]], stop_point[i][block_to[block]] + 1), "length_m": _length(block),
		"ends": Vector2i(_first(block), _last(block))}
	if pct >= 0.0:
		entry["pct"] = pct
	blocks_out += 1
	out.left_out.append(entry)

## Whether a line of the net is still part of the layer at a place along it: a road is, and a street where its
## stretch there was not left out.
func _is_there(line: int, metres: float) -> bool:
	if kind[line] == ROAD:
		return true
	for k in alive[line].size():
		if alive[line][k] == 1 and metres >= stop_m[line][k] - MapStreets.SAME_JOIN_M and metres <= stop_m[line][k + 1] + MapStreets.SAME_JOIN_M:
			return true
	return false

## Lines kept by the cells that their stretches lie in, to find the ones near a place.
class Net:
	const CELL_M := 50.0
	var lines: Array[PackedVector2Array] = []
	var from := PackedVector2Array()    # every stretch of every line
	var to := PackedVector2Array()
	var line_of := PackedInt32Array()
	var starts_m := PackedFloat32Array()
	var cells: Dictionary = {}

	func add(line: PackedVector2Array) -> int:
		var walked := 0.0
		for i in range(1, line.size()):
			var box := Rect2(line[i - 1], Vector2.ZERO).expand(line[i])
			for x in range(floori(box.position.x / CELL_M), floori(box.end.x / CELL_M) + 1):
				for y in range(floori(box.position.y / CELL_M), floori(box.end.y / CELL_M) + 1):
					cells.get_or_add(Vector2i(x, y), PackedInt32Array()).append(from.size())
			from.append(line[i - 1])
			to.append(line[i])
			line_of.append(lines.size())
			starts_m.append(walked)
			walked += line[i - 1].distance_to(line[i])
		lines.append(line)
		return lines.size() - 1

	## The stretches in the cells that a box touches. One may come more than once.
	func near(box: Rect2) -> PackedInt32Array:
		var out := PackedInt32Array()
		for x in range(floori(box.position.x / CELL_M), floori(box.end.x / CELL_M) + 1):
			for y in range(floori(box.position.y / CELL_M), floori(box.end.y / CELL_M) + 1):
				out.append_array(cells.get(Vector2i(x, y), PackedInt32Array()))
		return out

	## Where the way from `p` to `q` first crosses a line, as {at, m, line, line_m}: `m` the metres from `p`. Empty
	## when it crosses none. The line `skip` is not looked at.
	func first_crossing(p: Vector2, q: Vector2, skip: int = -1) -> Dictionary:
		var best := {}
		for stretch in near(Rect2(p, Vector2.ZERO).expand(q)):
			var at: Variant = Geometry2D.segment_intersects_segment(p, q, from[stretch], to[stretch])
			if at != null and line_of[stretch] != skip and p.distance_to(at) < best.get("m", INF):
				best = {"at": at, "m": p.distance_to(at), "line": line_of[stretch], "line_m": starts_m[stretch] + from[stretch].distance_to(at)}
		return best

	## The place of a line nearest to `p`, as {at, m, line, line_m}: `m` the metres from `p`. Empty when none is
	## within `reach`. The line `skip` is not looked at.
	func nearest(p: Vector2, reach: float, skip: int = -1) -> Dictionary:
		var best := {}
		for stretch in near(Rect2(p, Vector2.ZERO).grow(reach)):
			var at := Geometry2D.get_closest_point_to_segment(p, from[stretch], to[stretch])
			if line_of[stretch] != skip and p.distance_to(at) <= reach and p.distance_to(at) < best.get("m", INF):
				best = {"at": at, "m": p.distance_to(at), "line": line_of[stretch], "line_m": starts_m[stretch] + from[stretch].distance_to(at)}
		return best
