class_name MapReference
extends RefCounted
## The reference table: real places, water, roads and heights, read only.
## Coordinates are kept as 64-bit latitudes and longitudes. Call project() once with the map's
## origin; after that, positions come out in real metres from it (x east, y south).
## The arrays handed out are the table's own: do not change them.

## Files whose entries have an outline and a centroid.
const OUTLINED: Array[String] = ["neighborhoods", "municipalities", "landmarks"]
const FILES: Array[String] = ["neighborhoods", "municipalities", "landmarks", "points", "roads", "water"]
const MICRO := 1000000.0

## Every fault found, each naming its file and entry. Complete once loading returns.
var errors: PackedStringArray = []

# In each coordinate array below, latitudes and longitudes take turns.
var _ids: Dictionary = {}           # id -> true
var _points: Dictionary = {}        # id -> PackedFloat64Array of one point
var _lines: Dictionary = {}         # id -> PackedFloat64Array
var _rings: Dictionary = {}         # river id -> Array[PackedFloat64Array]
var _islands: Array[PackedFloat64Array] = []
var _banks: Array[PackedFloat64Array] = []
var _touches: Dictionary = {}       # id -> Array[StringName]

var _origin_lat := 0.0
var _origin_lon := 0.0
var _points_real: Dictionary = {}   # id -> Vector2
var _lines_real: Dictionary = {}    # id -> PackedVector2Array
var _rings_real: Dictionary = {}    # river id -> Array[PackedVector2Array]
var _islands_real: Array[PackedVector2Array] = []
var _banks_real: Array[PackedVector2Array] = []

var _heights: PackedByteArray = []
var _north := 0.0
var _west := 0.0
var _per_degree := 0.0
var _cols := 0
var _rows := 0

static func load_from(dir: String) -> MapReference:
	var ref := MapReference.new()
	var tables := {}
	for file: String in FILES + (["heights"] as Array[String]):
		var table: Variant = read_json("%s/%s.json" % [dir, file], "reference/%s.json" % file, ref.errors)
		if table != null:
			tables[file] = table
	var bytes := FileAccess.get_file_as_bytes(dir + "/heights.bin") if FileAccess.file_exists(dir + "/heights.bin") \
		else PackedByteArray()
	ref._build(tables, bytes)
	return ref

## The same from tables already parsed, keyed by file name without ".json". One left out is empty.
static func from_tables(tables: Dictionary, heights_bin: PackedByteArray = PackedByteArray()) -> MapReference:
	var ref := MapReference.new()
	ref._build(tables, heights_bin)
	return ref

## The parsed file, or null with a line added to `into`. `label` is what the message calls the file.
static func read_json(path: String, label: String, into: PackedStringArray) -> Variant:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		into.append("%s: cannot be read (%s)" % [label, error_string(FileAccess.get_open_error())])
		return null
	var json := JSON.new()
	if json.parse(file.get_as_text()) != OK:
		into.append("%s: line %d: %s" % [label, json.get_error_line() + 1, json.get_error_message()])
		return null
	if json.data == null:
		into.append("%s: holds nothing" % label)
	return json.data

## True for a [latitude, longitude] pair of numbers in range.
static func is_latlon(v: Variant) -> bool:
	return v is Array and v.size() == 2 and (v[0] is float or v[0] is int) and (v[1] is float or v[1] is int) \
		and absf(v[0]) <= 90.0 and absf(v[1]) <= 180.0

func has(id: StringName) -> bool:
	return _ids.has(id)

## Works out every position in metres from this origin.
func project(origin_lat: float, origin_lon: float) -> void:
	_origin_lat = origin_lat
	_origin_lon = origin_lon
	for id: StringName in _points:
		_points_real[id] = _to_real(_points[id])[0]
	for id: StringName in _lines:
		_lines_real[id] = _to_real(_lines[id])
	for id: StringName in _rings:
		_rings_real[id] = _all_to_real(_rings[id])
	_islands_real = _all_to_real(_islands)
	_banks_real = _all_to_real(_banks)

## The centroid of a neighborhood, municipality or landmark, or the place of a crossing.
func real(id: StringName) -> Vector2:
	if not _points_real.has(id):
		push_error("MapReference.real: no position for %s (unknown, or project() not called)" % id)
		return Vector2.ZERO
	return _points_real[id]

## An outline (its first point repeated last) or a road's line.
func line_real(id: StringName) -> PackedVector2Array:
	if not _lines_real.has(id):
		push_error("MapReference.line_real: no line for %s (unknown, or project() not called)" % id)
		return PackedVector2Array()
	return _lines_real[id]

func touches(id: StringName) -> Array[StringName]:
	return _touches.get(id, [] as Array[StringName])

## The edge of all the water taken together: closed loops, the first point repeated last.
## Where two stretches of water meet at a single point, one loop passes through it twice.
## Land wholly ringed by water shapes is a loop too; what the table lists as an island is not.
func banks_real() -> Array[PackedVector2Array]:
	return _banks_real

## Land in the water, lying on top of it. Closed rings, the first point repeated last.
func islands_real() -> Array[PackedVector2Array]:
	return _islands_real

## The shapes filed under one river's name, for placing its label only: the lines between
## rivers are arbitrary, so nothing may measure a width or find a bank from them.
func water_rings_real(id: StringName) -> Array[PackedVector2Array]:
	if not _rings_real.has(id):
		push_error("MapReference.water_rings_real: no river %s (or project() not called)" % id)
		return []
	return _rings_real[id]

func is_water(pt: Vector2) -> bool:
	var inside := false
	for loop in _banks_real:
		if MapGeo.point_in_polygon(pt, loop):
			inside = not inside    # a loop inside a loop is land
	if inside:
		for island in _islands_real:
			if MapGeo.point_in_polygon(pt, island):
				return false
	return inside

## Ground height in metres above sea level, between the four nearest nodes of the grid.
## Past the edge of the grid it is the height at the edge.
func height_real(lat: float, lon: float) -> float:
	if _heights.is_empty():
		push_error("MapReference.height_real: the reference has no heights")
		return 0.0
	var down := clampf((_north - lat) * _per_degree, 0.0, _rows - 1.0)
	var across := clampf((lon - _west) * _per_degree, 0.0, _cols - 1.0)
	var row := mini(int(down), _rows - 2)
	var col := mini(int(across), _cols - 2)
	return lerpf(
		lerpf(_node(row, col), _node(row, col + 1), across - col),
		lerpf(_node(row + 1, col), _node(row + 1, col + 1), across - col),
		down - row)

## The same at a position in real metres.
func height_at(pt: Vector2) -> float:
	var lat := _origin_lat - rad_to_deg(pt.y / MapGeo.EARTH_RADIUS_M)
	var lon := _origin_lon + rad_to_deg(pt.x / (MapGeo.EARTH_RADIUS_M * cos(deg_to_rad(_origin_lat))))
	return height_real(lat, lon)

func _node(row: int, col: int) -> int:
	return _heights.decode_s16((row * _cols + col) * 2)

func _to_real(flat: PackedFloat64Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in range(0, flat.size(), 2):
		out.append(MapGeo.to_real(flat[i], flat[i + 1], _origin_lat, _origin_lon))
	return out

func _all_to_real(flats: Array[PackedFloat64Array]) -> Array[PackedVector2Array]:
	var out: Array[PackedVector2Array] = []
	for flat in flats:
		out.append(_to_real(flat))
	return out

# --- Loading ---

func _build(tables: Dictionary, heights_bin: PackedByteArray) -> void:
	for file in FILES:
		if not tables.has(file):
			continue
		var table: Variant = tables[file]
		if not (table is Dictionary and table.get("items") is Array):
			errors.append("reference/%s.json: has no list of items" % file)
			continue
		var items: Array = table["items"]
		for i in items.size():
			_add(file, i, items[i])
	_chain_banks()
	if tables.has("heights"):
		_take_heights(tables["heights"], heights_bin)

func _add(file: String, index: int, raw: Variant) -> void:
	var item: Dictionary = raw if raw is Dictionary else {}
	if not item.get("id") is String:
		errors.append("reference/%s.json: entry %d has no id" % [file, index + 1])
		return
	var id := StringName(item["id"])
	var where := "reference/%s.json: %s" % [file, id]
	if _ids.has(id):
		errors.append("%s: the id is used twice" % where)
		return
	_ids[id] = true
	if file == "points":
		_take_point(item, "at", id, where)
	elif file == "roads":
		_lines[id] = _flat(item.get("line"), 2, where + ": line")
	elif file == "water":
		_rings[id] = _take_rings(item, "polygons", where)
		_islands.append_array(_take_rings(item, "islands", where))
	else:
		_take_point(item, "centroid", id, where)
		_lines[id] = _ring(item.get("outline"), where + ": outline")
		var touching: Array[StringName] = []
		if item.get("touches") is Array:
			for other: Variant in item["touches"]:
				touching.append(StringName(str(other)))
		_touches[id] = touching

func _take_point(item: Dictionary, field: String, id: StringName, where: String) -> void:
	if is_latlon(item.get(field)):
		_points[id] = PackedFloat64Array(item[field])
	else:
		errors.append("%s: %s is not a [latitude, longitude]" % [where, field])

## The good rings of a list; each bad one is reported and left out.
func _take_rings(item: Dictionary, field: String, where: String) -> Array[PackedFloat64Array]:
	var out: Array[PackedFloat64Array] = []
	if not item.get(field) is Array:
		errors.append("%s: %s is not a list of rings" % [where, field])
		return out
	var list: Array = item[field]
	for i in list.size():
		var ring := _ring(list[i], "%s: %s, ring %d" % [where, field, i + 1])
		if not ring.is_empty():
			out.append(ring)
	return out

func _ring(raw: Variant, where: String) -> PackedFloat64Array:
	var flat := _flat(raw, 4, where)
	var n := flat.size()
	if n > 0 and (flat[0] != flat[n - 2] or flat[1] != flat[n - 1]):
		errors.append("%s: is not closed (its last point is not its first)" % where)
		return PackedFloat64Array()
	return flat

func _flat(raw: Variant, least: int, where: String) -> PackedFloat64Array:
	var flat := PackedFloat64Array()
	if not raw is Array or raw.size() < least:
		errors.append("%s: is not a list of at least %d points" % [where, least])
		return flat
	for pair: Variant in raw:
		if not is_latlon(pair):
			errors.append("%s: %s is not a [latitude, longitude]" % [where, pair])
			return PackedFloat64Array()
		flat.append(pair[0])
		flat.append(pair[1])
	return flat

func _take_heights(raw: Variant, bytes: PackedByteArray) -> void:
	var head: Dictionary = raw if raw is Dictionary else {}
	for field: String in ["north", "south", "west", "east", "step_arcsec", "cols", "rows"]:
		if not (head.get(field) is float or head.get(field) is int):
			errors.append("reference/heights.json: %s is not a number" % field)
			return
	_cols = int(head["cols"])
	_rows = int(head["rows"])
	_north = head["north"]
	_west = head["west"]
	var step: float = head["step_arcsec"]
	if _cols < 2 or _rows < 2 or step <= 0.0:
		errors.append("reference/heights.json: needs at least 2 cols, 2 rows and a step above 0")
		return
	_per_degree = 3600.0 / step
	if absf((_north - float(head["south"])) * _per_degree - (_rows - 1)) > 0.01 \
			or absf((float(head["east"]) - _west) * _per_degree - (_cols - 1)) > 0.01:
		errors.append("reference/heights.json: cols and rows do not fit its edges and step")
		return
	if bytes.size() != _cols * _rows * 2:
		errors.append("reference/heights.bin: should be %d bytes (cols x rows x 2) and is %d" % [_cols * _rows * 2, bytes.size()])
		return
	_heights = bytes

# --- The banks ---

## Every edge that two rings share is water on both sides, so it is dropped; the rest are
## chained into loops. Vertices are matched as whole millionths of a degree, the table's own
## precision, and rings are first turned the same way round, so a shared edge is met once in
## each direction.
func _chain_banks() -> void:
	var edges := {}    # Vector4i(from, to) -> true
	for id: StringName in _rings:
		for ring: PackedFloat64Array in _rings[id]:
			var corners := _corners(ring)
			for i in corners.size():
				var a := corners[i]
				var b := corners[(i + 1) % corners.size()]
				if edges.erase(Vector4i(b.x, b.y, a.x, a.y)):
					continue
				var edge := Vector4i(a.x, a.y, b.x, b.y)
				if edges.has(edge):
					errors.append("reference/water.json: %s: the banks cannot be told apart at %s: two shapes lie on top of each other" % [id, _place(a)])
				edges[edge] = true
	var ways_on := {}    # vertex -> Array of the vertices the bank goes on to
	for edge: Vector4i in edges:
		ways_on.get_or_add(Vector2i(edge.x, edge.y), []).append(Vector2i(edge.z, edge.w))
	# Loops start where there is one way on, so that a point with two is always passed through.
	for only_simple: bool in [true, false]:
		for start: Vector2i in ways_on:
			while not ways_on[start].is_empty() and (ways_on[start].size() == 1 or not only_simple):
				_walk_bank(start, ways_on)

func _walk_bank(start: Vector2i, ways_on: Dictionary) -> void:
	var loop := PackedFloat64Array([start.x / MICRO, start.y / MICRO])
	var from := start
	var at: Vector2i = ways_on[start].pop_back()
	while at != start:
		loop.append(at.x / MICRO)
		loop.append(at.y / MICRO)
		var ways: Array = ways_on.get(at, [])
		if ways.is_empty():
			errors.append("reference/water.json: the bank from %s stops at %s" % [_place(start), _place(at)])
			return
		# Where water meets water at one point, take the first way on across the land between
		# them. The loop then runs through the point twice and never crosses itself.
		var back := _direction(at, from)
		var best := 0
		for i in range(1, ways.size()):
			if fposmod(_direction(at, ways[i]) - back, TAU) < fposmod(_direction(at, ways[best]) - back, TAU):
				best = i
		from = at
		at = ways.pop_at(best)
	loop.append(loop[0])
	loop.append(loop[1])
	_banks.append(loop)

## A ring's vertices as (latitude, longitude) in millionths of a degree, without the repeated
## last one, turned so the water is on the right of the way they run.
func _corners(ring: PackedFloat64Array) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for i in range(0, ring.size(), 2):
		var corner := Vector2i(roundi(ring[i] * MICRO), roundi(ring[i + 1] * MICRO))
		if out.is_empty() or out[out.size() - 1] != corner:
			out.append(corner)
	if out.size() > 1 and out[0] == out[out.size() - 1]:
		out.pop_back()
	var twice_area := 0    # (north, east) pairs, so positive is clockwise on a map
	for i in range(1, out.size() - 1):
		var a := out[i] - out[0]
		var b := out[i + 1] - out[0]
		twice_area += a.x * b.y - a.y * b.x
	if twice_area < 0:
		out.reverse()
	return out

## Angle from one vertex to another, clockwise on a map.
func _direction(from: Vector2i, to: Vector2i) -> float:
	return atan2(from.x - to.x, to.y - from.y)

func _place(v: Vector2i) -> String:
	return "(%.6f, %.6f)" % [v.x / MICRO, v.y / MICRO]
