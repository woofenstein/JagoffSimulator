class_name MapReference
extends RefCounted
## The reference table: real places, water, roads and heights, read only.
## Coordinates are kept as 64-bit latitudes and longitudes. Call project() once with the map's
## origin; after that, positions come out in real metres from it (x east, y south).
## The arrays handed out are the table's own: do not change them.

const FILES: Array[String] = ["neighborhoods", "municipalities", "landmarks", "points", "roads", "water"]
## A table may do without these. They come after FILES, whose places the patterns and the pins name.
const OPTIONAL_FILES: Array[String] = ["lanes", "patterns", "pins", "places", "outlines"]
## The files of things with an outline that touch nothing: the large grounds, and what a park is laid out by. A lake
## of outlines.json is no water of the map, which is that of water.json alone.
const ALONE: Array[String] = ["landmarks", "outlines"]
const PIN_KINDS: Array[String] = ["street", "steps", "drive"]
const MICRO := 1000000.0

## Every fault found, each naming its file and entry. Complete once loading returns.
var errors: PackedStringArray = []

# In each coordinate array below, latitudes and longitudes take turns.
var _ids: Dictionary = {}           # id -> true
var _points: Dictionary = {}        # id -> PackedFloat64Array of one point
var _lines: Dictionary = {}         # id -> PackedFloat64Array
var _more: Dictionary = {}          # id -> Array[PackedFloat64Array], for the places in several pieces
var _rings: Dictionary = {}         # river id -> Array[PackedFloat64Array]
var _island_rings: Array[PackedFloat64Array] = []    # as filed; the shores are in _islands
var _islands: Array[PackedFloat64Array] = []
var _banks: Array[PackedFloat64Array] = []
var _touches: Dictionary = {}       # id -> Array[StringName]
var _patterns: Dictionary = {}      # id of a place -> {bearing_deg, share, km}
var _pins: Array[Dictionary] = []   # {id, of, name, kind}; their lines are in _lines

## The table says what was asked of it, so that what is made from it can tell later whether that has changed: see
## asked() and add_to().
const WHOLE := "all of "
const HEIGHTS := "the heights"
var _row_text: Dictionary = {}      # id -> the row as it is filed, as text
var _file_rows: Dictionary = {}     # file -> the ids of its rows, in their order
var _asked: Dictionary = {}         # the id of a row, or WHOLE and a file -> true
var _asked_heights := false
var _asked_water := false
var _asked_patterns := false
var _asked_pins := false
var _heights_head := ""

var _origin_lat := 0.0
var _origin_lon := 0.0
var _points_real: Dictionary = {}   # id -> Vector2
var _lines_real: Dictionary = {}    # id -> PackedVector2Array
var _more_real: Dictionary = {}     # id -> Array[PackedVector2Array]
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
	var optional := OPTIONAL_FILES.filter(func(file: String) -> bool: return FileAccess.file_exists("%s/%s.json" % [dir, file]))
	for file: String in FILES + optional + (["heights"] as Array[String]):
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

## The ids that begin with `prefix`, such as "nb:" for the neighborhoods, in the order of the table.
func ids(prefix: String) -> Array[StringName]:
	var out: Array[StringName] = []
	for id: StringName in _ids:
		if str(id).begins_with(prefix):
			out.append(id)
	return out

## Works out every position in metres from this origin.
func project(origin_lat: float, origin_lon: float) -> void:
	_origin_lat = origin_lat
	_origin_lon = origin_lon
	for id: StringName in _points:
		_points_real[id] = _to_real(_points[id])[0]
	for id: StringName in _lines:
		_lines_real[id] = _to_real(_lines[id])
	for id: StringName in _more:
		_more_real[id] = _all_to_real(_more[id])
	for id: StringName in _rings:
		_rings_real[id] = _all_to_real(_rings[id])
	_islands_real = _all_to_real(_islands)
	_banks_real = _all_to_real(_banks)

## The place that is farthest from the origin, as {id: StringName, metres: float}, of the same places as real() has.
## Empty for a table without any, and before project().
func farthest_place() -> Dictionary:
	var out := {}
	for id: StringName in _points_real:
		var metres: float = _points_real[id].length()
		if out.is_empty() or metres > out["metres"]:
			out = {"id": id, "metres": metres}
	return out

## The centroid of a neighborhood, municipality or landmark, or the place of a crossing or of a thing of places.json.
func real(id: StringName) -> Vector2:
	if not _points_real.has(id):
		push_error("MapReference.real: no position for %s (unknown, or project() not called)" % id)
		return Vector2.ZERO
	_asked[id] = true
	return _points_real[id]

## An outline (its first point repeated last), or the line of a road, a lane or a pin. A place in several pieces
## has the largest here and the others in more_real().
func line_real(id: StringName) -> PackedVector2Array:
	if not _lines_real.has(id):
		push_error("MapReference.line_real: no line for %s (unknown, or project() not called)" % id)
		return PackedVector2Array()
	_asked[id] = true
	return _lines_real[id]

## The outline's further pieces, largest first: closed loops, the first point repeated last. Empty for a
## place in one piece.
func more_real(id: StringName) -> Array[PackedVector2Array]:
	if not _lines_real.has(id):
		push_error("MapReference.more_real: no outline for %s (unknown, or project() not called)" % id)
		return []
	_asked[id] = true
	return _more_real.get(id, [] as Array[PackedVector2Array])

func touches(id: StringName) -> Array[StringName]:
	_asked[id] = true
	return _touches.get(id, [] as Array[StringName])

## Which way the streets of a neighborhood or municipality run, as {bearing_deg, share, km}, all floats: the
## bearing, from 0 up to 90 degrees east of north, that most of their length runs along or across, the share of
## it that does, and the length of all of them. Empty for a place without one.
func pattern(id: StringName) -> Dictionary:
	_asked_patterns = true    # that a place has none is known from all of them
	return _patterns.get(id, {})

## The real side streets, steps and park drives to draw by name, in the order of the table: in each neighborhood
## the one to draw first comes first. Each is {id: StringName, of: StringName, name: String, kind: StringName,
## line: PackedVector2Array}, `of` the place it lies in, `kind` one of PIN_KINDS, and the line in real metres.
func pins() -> Array[Dictionary]:
	_asked_pins = true
	var out: Array[Dictionary] = []
	for pin in _pins:
		out.append(pin.merged({"line": _lines_real.get(pin["id"], PackedVector2Array())}))
	return out

## The outer shore of all the water taken together: closed loops, the first point repeated last.
## Where two stretches of water meet at a single point, one loop passes through it twice.
func banks_real() -> Array[PackedVector2Array]:
	_asked_water = true
	return _banks_real

## The shores of the land standing in the water: closed loops, the first point repeated last.
## Water that the table files inside an island's ring is taken out of the island, and land that
## water shapes ring round is an island whether or not the table lists it.
func islands_real() -> Array[PackedVector2Array]:
	_asked_water = true
	return _islands_real

## The shapes filed under one river's name, for placing its label only: the lines between
## rivers are arbitrary, so nothing may measure a width or find a bank from them.
func water_rings_real(id: StringName) -> Array[PackedVector2Array]:
	if not _rings_real.has(id):
		push_error("MapReference.water_rings_real: no river %s (or project() not called)" % id)
		return []
	_asked_water = true
	return _rings_real[id]

func is_water(pt: Vector2) -> bool:
	_asked_water = true
	return _in_any(pt, _banks_real) and not _in_any(pt, _islands_real)

func _in_any(pt: Vector2, loops: Array[PackedVector2Array]) -> bool:
	for loop in loops:
		if MapGeo.point_in_polygon(pt, loop):
			return true
	return false

## Ground height in metres above sea level, between the four nearest nodes of the grid.
## Past the edge of the grid it is the height at the edge.
func height_real(lat: float, lon: float) -> float:
	if _heights.is_empty():
		push_error("MapReference.height_real: the reference has no heights")
		return 0.0
	_asked_heights = true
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

## What was asked of the table since it was loaded, in the order of the alphabet: the id of each row whose place,
## line, pieces or neighbours were asked for, WHOLE and the name of a file for the patterns, the pins and the water,
## and HEIGHTS for the heights. Whether an id is there (has() and ids()) is not asking.
func asked() -> PackedStringArray:
	var out := PackedStringArray()
	for one: Variant in _asked:
		out.append(String(one))
	for whole: Array in [[_asked_patterns, "patterns"], [_asked_pins, "pins"], [_asked_water, "water"]]:
		if whole[0]:
			out.append(WHOLE + whole[1])
	if _asked_heights:
		out.append(HEIGHTS)
	out.sort()
	return out

## Adds to a hash what the table holds of each thing that asked() can name: a row as it is filed, every row of a
## file, or the heights. A row that is not there adds that it is not.
func add_to(sum: HashingContext, of: PackedStringArray) -> void:
	for one in of:
		var text := "\n%s\n" % one
		if one == HEIGHTS:
			text += _heights_head
		elif one.begins_with(WHOLE):
			for id: StringName in _file_rows.get(one.trim_prefix(WHOLE), []):
				text += _row_text[id] + "\n"
		else:
			text += _row_text.get(StringName(one), "no such row")
		sum.update(text.to_utf8_buffer())
		if one == HEIGHTS and not _heights.is_empty():
			sum.update(_heights)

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
	for file: String in FILES + OPTIONAL_FILES:
		if not tables.has(file):
			continue
		var table: Variant = tables[file]
		if not (table is Dictionary and table.get("items") is Array):
			errors.append("reference/%s.json: has no list of items" % file)
			continue
		var items: Array = table["items"]
		var ids := {}    # of the whole file, since an entry may touch a later one
		for item: Variant in items:
			if item is Dictionary:
				ids[item.get("id")] = true
		for i in items.size():
			_add(file, i, items[i], ids)
	_chain_shores()
	if tables.has("heights"):
		_take_heights(tables["heights"], heights_bin)

func _add(file: String, index: int, raw: Variant, ids: Dictionary) -> void:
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
	_row_text[id] = JSON.stringify(raw, "", true, true)
	_file_rows.get_or_add(file, []).append(id)
	if file == "points" or file == "places":
		_take_point(item, "at", id, where)
	elif file == "roads" or file == "lanes":
		_lines[id] = _flat(item.get("line"), 2, where + ": line")
	elif file == "patterns":
		_take_pattern(item, where)
	elif file == "pins":
		_take_pin(item, id, where)
	elif file == "water":
		_rings[id] = _take_rings(item, "polygons", where)
		_island_rings.append_array(_take_rings(item, "islands", where))
	else:
		_take_point(item, "centroid", id, where)
		_lines[id] = _ring(item.get("outline"), where + ": outline")
		if item.has("more"):
			_more[id] = _take_rings(item, "more", where)
		if not ALONE.has(file):
			_take_touches(item, id, ids, where)

func _take_touches(item: Dictionary, id: StringName, ids: Dictionary, where: String) -> void:
	if not item.get("touches") is Array:
		errors.append("%s: touches is not a list of ids" % where)
		return
	var touching: Array[StringName] = []
	for other: Variant in item["touches"]:
		if other is String and ids.has(other):
			touching.append(StringName(other))
		else:
			errors.append("%s: touches: %s is not an id of this file" % [where, other])
	_touches[id] = touching

func _take_pattern(item: Dictionary, where: String) -> void:
	if not _names_a_place(item, where):
		return
	var of := StringName(item["of"])
	if _patterns.has(of):
		errors.append("%s: of: %s has a pattern already" % [where, of])
		return
	var bearing: Variant = item.get("bearing_deg")
	var share: Variant = item.get("share")
	var km: Variant = item.get("km")
	if not ((bearing is float or bearing is int) and bearing >= 0.0 and bearing < 90.0):
		errors.append("%s: bearing_deg is not a number from 0 up to 90" % where)
	elif not ((share is float or share is int) and share > 0.0 and share <= 1.0):
		errors.append("%s: share is not a number above 0 and up to 1" % where)
	elif not ((km is float or km is int) and km > 0.0):
		errors.append("%s: km is not a number above 0" % where)
	else:
		_patterns[of] = {"bearing_deg": float(bearing), "share": float(share), "km": float(km)}

func _take_pin(item: Dictionary, id: StringName, where: String) -> void:
	if not _names_a_place(item, where):
		return
	if not item.get("name") is String or item["name"] == "":
		errors.append("%s: name is missing" % where)
		return
	if not item.get("kind") in PIN_KINDS:
		errors.append("%s: kind is none of %s" % [where, ", ".join(PIN_KINDS)])
		return
	var line := _flat(item.get("line"), 2, where + ": line")
	if line.is_empty():
		return
	_lines[id] = line
	_pins.append({"id": id, "of": StringName(item["of"]), "name": item["name"], "kind": StringName(item["kind"])})

func _names_a_place(item: Dictionary, where: String) -> bool:
	# Only a place has both a centroid and an outline.
	if item.get("of") is String and _points.has(StringName(item["of"])) and _lines.has(StringName(item["of"])):
		return true
	errors.append("%s: of: %s is no place of the table" % [where, item.get("of")])
	return false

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
	_heights_head = JSON.stringify(head, "", true, true)

# --- The shores ---

## Water rings run with the water on their right, and island rings the other way round, so they
## have it on their right too. An edge that is met in both directions then has the same on both
## sides (two water shapes side by side, or water filed inside an island) and is dropped. The
## rest are chained into loops: clockwise ones are banks, the others the shores of islands.
## Vertices are matched as whole millionths of a degree, the table's own precision.
func _chain_shores() -> void:
	var met := {}    # Vector4i(from, to) -> how many rings run along it that way
	for id: StringName in _rings:
		for ring: PackedFloat64Array in _rings[id]:
			_count_edges(_corners(ring), met)
	for ring in _island_rings:
		var corners := _corners(ring)
		corners.reverse()
		_count_edges(corners, met)

	var ways_on := {}    # vertex -> Array of the vertices the shore goes on to
	var doubled: Array[Vector2i] = []
	for edge: Vector4i in met:
		var left: int = met[edge] - met.get(Vector4i(edge.z, edge.w, edge.x, edge.y), 0)
		if left > 0:
			ways_on.get_or_add(Vector2i(edge.x, edge.y), []).append(Vector2i(edge.z, edge.w))
		if left > 1:
			doubled.append(Vector2i(edge.x, edge.y))
	if not doubled.is_empty():
		errors.append("reference/water.json: the banks cannot be told apart along %d edges, the first at %s: two shapes lie on top of each other" % [
			doubled.size(), _place(doubled[0])])

	# Loops start where there is one way on, so that a point with two is always passed through.
	var loops: Array[Array] = []    # of Array[Vector2i]
	for only_simple: bool in [true, false]:
		for start: Vector2i in ways_on:
			while not ways_on[start].is_empty() and (ways_on[start].size() == 1 or not only_simple):
				var loop := _walk_shore(start, ways_on)
				if not loop.is_empty():
					loops.append(loop)
	_sort_loops(loops)

func _count_edges(corners: Array[Vector2i], met: Dictionary) -> void:
	for i in corners.size():
		var a := corners[i]
		var b := corners[(i + 1) % corners.size()]
		var edge := Vector4i(a.x, a.y, b.x, b.y)
		met[edge] = met.get(edge, 0) + 1

## Splits the loops into banks and islands, and reports one that is where is_water() would
## misread it: an island out of the water, or water inside an island or inside other water.
func _sort_loops(loops: Array[Array]) -> void:
	var banks: Array[Array] = []
	var islands: Array[Array] = []
	for loop: Array[Vector2i] in loops:
		var turned := _twice_area(loop)
		if turned == 0:
			errors.append("reference/water.json: the shore at %s encloses nothing" % _place(loop[0]))
		elif turned > 0:
			banks.append(loop)
			_banks.append(_flat_loop(loop))
		else:
			islands.append(loop)
			_islands.append(_flat_loop(loop))
	for island: Array[Vector2i] in islands:
		if not banks.any(_is_within.bind(island)):
			errors.append("reference/water.json: the island at %s has no water round it" % _place(island[0]))
	for bank: Array[Vector2i] in banks:
		if banks.any(func(other: Array[Vector2i]) -> bool: return other != bank and _is_within(other, bank)):
			errors.append("reference/water.json: the bank at %s lies inside another, and shares no edge with what is round it" % _place(bank[0]))

## Whether `inner` lies in `outer`, given that they do not cross. No edge is in two loops, so the
## middle of one of its edges is not on the other's line.
func _is_within(outer: Array[Vector2i], inner: Array[Vector2i]) -> bool:
	var base := inner[0]    # near it, whole millionths are exact in a Vector2
	var poly := PackedVector2Array()
	for corner in outer:
		poly.append(Vector2(corner - base))
	return MapGeo.point_in_polygon(Vector2(inner[1] - base) / 2.0, poly)

func _flat_loop(loop: Array[Vector2i]) -> PackedFloat64Array:
	var flat := PackedFloat64Array()
	for corner: Vector2i in loop + ([loop[0]] as Array[Vector2i]):
		flat.append(corner.x / MICRO)
		flat.append(corner.y / MICRO)
	return flat

## The loop from `start`, its edges taken out of `ways_on`; empty, and reported, if it does not close.
func _walk_shore(start: Vector2i, ways_on: Dictionary) -> Array[Vector2i]:
	var loop: Array[Vector2i] = [start]
	var from := start
	var at: Vector2i = ways_on[start].pop_back()
	while at != start:
		loop.append(at)
		var ways: Array = ways_on.get(at, [])
		if ways.is_empty():
			errors.append("reference/water.json: the shore from %s stops at %s" % [_place(start), _place(at)])
			return []
		# Where shores meet at one point, take the first way on across the land. Two waters that
		# meet there then make one loop, which runs through the point twice and never crosses
		# itself; an island that touches a bank or another island there keeps a loop of its own.
		var back := _direction(at, from)
		var best := 0
		for i in range(1, ways.size()):
			if fposmod(_direction(at, ways[i]) - back, TAU) < fposmod(_direction(at, ways[best]) - back, TAU):
				best = i
		from = at
		at = ways.pop_at(best)
	return loop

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
	if _twice_area(out) < 0:
		out.reverse()
	return out

## Above 0 when the loop runs clockwise on a map: its corners are (north, east) pairs.
func _twice_area(corners: Array[Vector2i]) -> int:
	var total := 0
	for i in range(1, corners.size() - 1):
		var a := corners[i] - corners[0]
		var b := corners[i + 1] - corners[0]
		total += a.x * b.y - a.y * b.x
	return total

## Angle from one vertex to another, clockwise on a map.
func _direction(from: Vector2i, to: Vector2i) -> float:
	return atan2(from.x - to.x, to.y - from.y)

func _place(v: Vector2i) -> String:
	return "(%.6f, %.6f)" % [v.x / MICRO, v.y / MICRO]
