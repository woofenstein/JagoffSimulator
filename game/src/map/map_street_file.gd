class_name MapStreetFile
extends RefCounted
## The side streets of a map in a file: MapStreets written out once by `tools/map.sh lay`, and read by MapBuild
## every time after. Laying them takes half a minute; reading them takes a moment.
##
## The file says what it was made from: stamp() is a hash of everything the laying reads. When that is no longer what
## is on the disk, the file is out of date and MapBuild gives no side streets, only the reason.
##
## The file also holds a hash of its own text, `sum`, which load() tests: one that a hand has changed, or that lost
## a part, is not read. The layer in it would no longer be what the laying made, and nothing else would say so.
##
## The file is JSON, a street to a line. Every number of a layer is one of 32 bits (see MapStreets.single()), and is
## written with as few digits as read back as that number, so what is read is the layer that was laid, to the last
## digit. A layer with a number of more bits is not written: Godot does not read every long number back as it wrote
## it.
##
## An exported game has its scripts compiled and not as text, so stamp() gives "" there, the file counts as out of
## date, and the map has no side streets, with `streets_fault` set. Stage 2b, which exports first, decides what is
## done there: trust `sum`, skip the stamp, and name `*.json` and `*.bin` of `data/map` in the export filter, as they
## are no resources and are packed only when a filter names them.

const NAME := "streets.json"
const OUT_OF_DATE := "the side streets are out of date: run tools/map.sh lay"
const RUN := "run tools/map.sh lay"
## The shape of the file. A reader that finds another number does not know the file.
const FORMAT := 2
## How the line of the file begins that holds the hash of all its other lines.
const SUM_LINE := "\"sum\": \""
const ABOUT := "The side streets of the map, with the drives and paths of its parks and its flights of steps. " \
	+ "This file is made by a tool, tools/map.sh lay, from the map file, the reference table and the scripts that lay the streets. " \
	+ "It is not edited by hand: change what it is made from and run the tool again. " \
	+ "Lines are x, y, x, y in metres of the game, heights in metres above the rivers, one for each point of the line. " \
	+ "A join names its streets by their place in the list, the first being 0, with the metres along each to where they meet."
## The scripts of src/map that the build of a map and the laying of its streets run: a change to one of them may move
## a street. They are every script that MapBuild or this one names, and every script that one of those names.
## No check is among them: what the laying needs of a footprint is in MapGeo and MapStreets.
const SCRIPTS: Array[String] = ["built_map", "map_build", "map_city_steps", "map_cover", "map_data", "map_foot_ways",
	"map_geo", "map_grades", "map_graph", "map_heights", "map_reference", "map_river_floor",
	"map_riverside", "map_roads", "map_street_field", "map_street_file", "map_street_heights", "map_street_laying",
	"map_street_making", "map_streets", "map_warp"]
const SCRIPT_DIR := "res://src/map"
## What map.json holds for the checks alone. The laying does not read it, so a change to it leaves the streets as
## they are.
const NOT_READ: Array[String] = ["targets", "links", "exceptions", "required_places"]

## A hash of all that the side streets of the map in `dir` are laid from: the files of the map, but for NOT_READ; of
## the reference table `ref`, which was loaded from that folder, what `asked` names (see MapReference.asked()); and
## SCRIPTS, of which only the code counts (see code_of()). Line endings do not count. "" when one of them cannot be
## read, as none of the scripts can in an exported game. The scripts are read from `script_dir`.
static func stamp(dir: String, ref: MapReference, asked: PackedStringArray, script_dir: String = SCRIPT_DIR) -> String:
	var sum := HashingContext.new()
	sum.start(HashingContext.HASH_SHA256)
	_add(sum, "format", str(FORMAT))
	for file: String in MapData.FILES + MapData.OPTIONAL_FILES:
		var path := "%s/%s.json" % [dir, file]
		if not FileAccess.file_exists(path):
			_add(sum, file, "")
			continue
		var text := FileAccess.get_file_as_string(path)
		if file == "map":
			var json := JSON.new()
			if json.parse(text) != OK or not json.data is Dictionary:
				return ""
			var read: Dictionary = json.data
			for key in NOT_READ:
				read.erase(key)
			text = JSON.stringify(read, "", true, true)
		_add(sum, file, text)
	ref.add_to(sum, asked)
	for script in SCRIPTS:
		var path := "%s/%s.gd" % [script_dir, script]
		if not FileAccess.file_exists(path):
			return ""
		_add(sum, script, code_of(FileAccess.get_file_as_string(path)))
	return sum.finish().hex_encode()

static func _add(sum: HashingContext, name: String, text: String) -> void:
	sum.update(("\n%s\n%s" % [name, text.replace("\r\n", "\n")]).to_utf8_buffer())

## A script without its comments, its blank lines and the spaces that end a line: what is left is all that it runs by.
## A text in quotes stays whole, with any # and any blank line in it.
static func code_of(script: String) -> String:
	# A text in quotes is passed over (SKIP and F), so that nothing in it is taken for what ends a line.
	var in_quotes := "\"\"\"(?:[^\"\\\\]|\\\\[\\s\\S]|\"(?!\"\"))*+\"\"\"|'''(?:[^'\\\\]|\\\\[\\s\\S]|'(?!''))*+'''" \
		+ "|\"(?:[^\"\\\\]|\\\\[\\s\\S])*+\"|'(?:[^'\\\\]|\\\\[\\s\\S])*+'"
	var line_ends := RegEx.create_from_string("(?:%s)(*SKIP)(*F)|(?:[ \\t]*+(?:#[^\\n]*+)?\\n)++" % in_quotes)
	return line_ends.sub("\n%s\n" % script.replace("\r\n", "\n"), "\n", true)

## The hash of a file's text without the line that holds it. Line endings do not count.
static func sum_of(text: String) -> String:
	var rest := PackedStringArray()
	for line in text.replace("\r\n", "\n").split("\n"):
		if not line.begins_with(SUM_LINE):
			rest.append(line)
	return "\n".join(rest).sha256_text()

## The text with the hash of its other lines in its line for it.
static func with_sum(text: String) -> String:
	var lines := text.replace("\r\n", "\n").split("\n")
	for i in lines.size():
		if lines[i].begins_with(SUM_LINE):
			lines[i] = "%s%s\"," % [SUM_LINE, sum_of(text)]
	return "\n".join(lines)

## Writes a layer to a file, whole or not at all: to another name beside it first, which then takes its name and
## with it the place of the file that was there (see put_in_place()). Gives "" when it is written, and else what went wrong.
static func save(streets: MapStreets, path: String) -> String:
	_unwritten = 0
	var lines := PackedStringArray()
	lines.append("{")
	lines.append("\"about\": %s," % JSON.stringify(ABOUT))
	lines.append("\"format\": %d," % FORMAT)
	lines.append(SUM_LINE + "\",")
	lines.append("\"made_from\": %s," % JSON.stringify(streets.made_from))
	lines.append("\"reads\": %s," % JSON.stringify(Array(streets.reads)))
	lines.append("\"streets\": [")
	for i in streets.streets.size():
		lines.append(_street_text(streets.streets[i]) + ("," if i < streets.streets.size() - 1 else ""))
	lines.append("],")
	lines.append("\"joins\": [")
	for i in streets.joins.size():
		var join := streets.joins[i]
		var with := "\"road\":%s" % JSON.stringify(String(join.with_road)) if join.with_road != &"" else "\"with\":%d" % join.with_street
		lines.append("{\"street\":%d,\"at_m\":%s,%s,\"with_m\":%s}%s" % [join.street, _short(join.street_m), with, _short(join.with_m),
			"," if i < streets.joins.size() - 1 else ""])
	lines.append("],")
	for list: Array in [["left_out", streets.left_out], ["changed", streets.changed]]:
		lines.append("\"%s\": [" % list[0])
		var entries: Array[Dictionary] = list[1]
		for i in entries.size():
			lines.append(_entry_text(entries[i]) + ("," if i < entries.size() - 1 else ""))
		lines.append("]" + ("," if list[0] == "left_out" else ""))
	lines.append("}")
	if _unwritten > 0:
		return "%s is not written: %d of the layer's values are no numbers of 32 bits, or of a kind that a layer does not hold" % [path, _unwritten]
	var beside := path + ".part"
	var file := FileAccess.open(beside, FileAccess.WRITE)
	if file == null:
		return "%s cannot be written (%s)" % [beside, error_string(FileAccess.get_open_error())]
	file.store_string(with_sum("\n".join(lines) + "\n"))
	var fault := file.get_error()
	file.close()
	if fault != OK:
		DirAccess.remove_absolute(beside)
		return "%s cannot be written (%s)" % [beside, error_string(fault)]
	return put_in_place(beside, path)

## Gives a newly written file the name of the file it is to stand for. Godot's rename deletes what has that name
## before it renames, on Windows at least, so a rename that fails would leave no file at all. The old file is
## therefore kept under another name, `.old`, until the new one stands, and is put back when it does not.
## Gives "" when the new file stands, and else what went wrong.
static func put_in_place(beside: String, path: String) -> String:
	var kept := path + ".old"
	var had_one := FileAccess.file_exists(path)
	if had_one:
		var aside := DirAccess.rename_absolute(path, kept)
		if aside != OK:
			return "%s cannot be set aside as %s (%s), and is as it was" % [path, kept, error_string(aside)]
	var fault := DirAccess.rename_absolute(beside, path)
	if fault == OK:
		if had_one:
			DirAccess.remove_absolute(kept)
		return ""
	var said := "%s cannot take the name %s (%s)" % [beside, path, error_string(fault)]
	if not had_one:
		return said
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)
	var back := DirAccess.rename_absolute(kept, path)
	return "%s, and %s" % [said, "%s is as it was" % path if back == OK else "the file that was there is now %s (%s)" % [kept, error_string(back)]]

## One street as a line of the file. A flight of steps has its foot and its top beside its line: x, y and height.
static func _street_text(street: MapStreets.Street) -> String:
	var parts := PackedStringArray([
		"\"id\":%s" % JSON.stringify(String(street.id)), "\"kind\":%s" % JSON.stringify(String(street.kind)),
		"\"name\":%s" % JSON.stringify(street.name), "\"area\":%s" % JSON.stringify(String(street.area)),
		"\"ground\":%s" % JSON.stringify(String(street.ground)), "\"width_m\":%s" % _short(MapStreets.WIDTH_M[street.kind])])
	if street.kind == &"steps":
		var last := street.line.size() - 1
		var is_up := street.heights[last] >= street.heights[0]
		for end: Array in [["foot", 0 if is_up else last], ["top", last if is_up else 0]]:
			parts.append("\"%s\":[%s,%s,%s]" % [end[0], _short(street.line[end[1]].x), _short(street.line[end[1]].y), _short(street.heights[end[1]])])
	var line := PackedStringArray()
	for p in street.line:
		line.append(_short(p.x))
		line.append(_short(p.y))
	var heights := PackedStringArray()
	for height in street.heights:
		heights.append(_short(height))
	parts.append("\"line\":[%s]" % ",".join(line))
	parts.append("\"heights\":[%s]" % ",".join(heights))
	return "{%s}" % ",".join(parts)

## A number of 32 bits, with as few digits as read back as the same. One of more bits is counted as not written.
static func _short(value: float) -> String:
	var kept := PackedFloat32Array([value])
	if kept[0] != value:
		_unwritten += 1
		return "null"
	var tried := PackedFloat32Array([0.0])
	for decimals in 10:
		var text := String.num(value, decimals)
		tried[0] = text.to_float()
		if tried[0] == kept[0]:
			return text
	var long := JSON.stringify(value, "", false, true)
	tried[0] = long.to_float()
	if tried[0] != kept[0] or not long.is_valid_float():
		_unwritten += 1
		return "null"
	return long

## How many values save() could not write since it began.
static var _unwritten := 0

## What the layer tells of a pin or a block, as a line of the file. A text starts with "s:", a name with "n:" and a
## whole number with "i:", so that each comes back as what it was; a line is its x, y, x, y.
static func _entry_text(entry: Dictionary) -> String:
	var parts := PackedStringArray()
	for key: Variant in entry:
		var value: Variant = entry[key]
		var text := "null"
		match typeof(value):
			TYPE_STRING:
				text = JSON.stringify("s:" + value)
			TYPE_STRING_NAME:
				text = JSON.stringify("n:" + String(value))
			TYPE_INT:
				text = JSON.stringify("i:%d" % value)
			TYPE_BOOL:
				text = "true" if value else "false"
			TYPE_FLOAT:
				text = _short(value)
			TYPE_PACKED_VECTOR2_ARRAY:
				var flat := PackedStringArray()
				for p: Vector2 in value:
					flat.append(_short(p.x))
					flat.append(_short(p.y))
				text = "[%s]" % ",".join(flat)
			_:
				_unwritten += 1
		parts.append("%s:%s" % [JSON.stringify(String(key)), text])
	return "{%s}" % ",".join(parts)

## What _entry_text() wrote, or an empty one when it is not that.
static func _entry_of(raw: Variant) -> Dictionary:
	var out := {}
	if not raw is Dictionary:
		return out
	for key: Variant in raw:
		var value: Variant = raw[key]
		if value is String and value.begins_with("s:"):
			out[key] = value.substr(2)
		elif value is String and value.begins_with("n:"):
			out[key] = StringName(value.substr(2))
		elif value is String and value.begins_with("i:") and value.substr(2).is_valid_int():
			out[key] = int(value.substr(2))
		elif value is bool:
			out[key] = value
		elif value is float:
			out[key] = MapStreets.single(value)
		elif _is_numbers(value) and value.size() % 2 == 0:
			var line := PackedVector2Array()
			for k in range(0, value.size(), 2):
				line.append(Vector2(value[k], value[k + 1]))
			out[key] = line
		else:
			return {}
	return out

## Reads a layer from a file. Null, with a line in `faults` that names the file and what to run, when there is no
## such file, or it is cut short, or it is not what save() writes.
static func load(path: String, faults: PackedStringArray = PackedStringArray()) -> MapStreets:
	if not FileAccess.file_exists(path):
		faults.append("%s is missing: %s" % [path, RUN])
		return null
	var text := FileAccess.get_file_as_string(path)
	var json := JSON.new()
	if json.parse(text) != OK:
		faults.append("%s is cut short or is not JSON (line %d: %s): %s" % [path, json.get_error_line() + 1, json.get_error_message(), RUN])
		return null
	if json.data is Dictionary and json.data.get("format") == FORMAT and json.data.get("sum") != sum_of(text):
		faults.append("%s is not as the tool wrote it, so it was changed by hand or a part of it is lost: %s" % [path, RUN])
		return null
	var out := _layer_of(json.data)
	if out == null:
		faults.append("%s does not hold the side streets as they are written now: %s" % [path, RUN])
	return out

## The layer that a parsed file holds, or null when it is not one.
static func _layer_of(data: Variant) -> MapStreets:
	if not data is Dictionary or data.get("format") != FORMAT or not data.get("made_from") is String:
		return null
	for list: String in ["reads", "streets", "joins", "left_out", "changed"]:
		if not data.get(list) is Array:
			return null
	var out := MapStreets.new()
	out.made_from = data["made_from"]
	for one: Variant in data["reads"]:
		if not one is String:
			return null
		out.reads.append(one)
	for raw: Variant in data["streets"]:
		if not raw is Dictionary:
			return null
		for field: String in ["id", "kind", "name", "area", "ground"]:
			if not raw.get(field) is String:
				return null
		if not (_is_numbers(raw.get("line")) and _is_numbers(raw.get("heights")) and raw["line"].size() == 2 * raw["heights"].size() and raw["heights"].size() >= 2):
			return null
		var street := MapStreets.Street.new()
		street.id = StringName(raw["id"])
		street.kind = StringName(raw["kind"])
		street.name = raw["name"]
		street.area = StringName(raw["area"])
		street.ground = StringName(raw["ground"])
		var flat: Array = raw["line"]
		street.line.resize(flat.size() / 2)
		for k in street.line.size():
			street.line[k] = Vector2(flat[2 * k], flat[2 * k + 1])
		street.heights = PackedFloat32Array(raw["heights"])
		out.streets.append(street)
	for raw: Variant in data["joins"]:
		if not (raw is Dictionary and _is_index(raw.get("street"), out) and _is_number(raw.get("at_m")) and _is_number(raw.get("with_m")) \
				and (raw.get("road") is String) != _is_index(raw.get("with"), out)):
			return null
		var join := MapStreets.Join.new()
		join.street = int(raw["street"])
		join.street_m = MapStreets.single(raw["at_m"])
		join.with_road = StringName(raw.get("road", ""))
		join.with_street = int(raw.get("with", -1))
		join.with_m = MapStreets.single(raw["with_m"])
		out.joins.append(join)
	for list: Array in [[data["left_out"], out.left_out], [data["changed"], out.changed]]:
		for raw: Variant in list[0]:
			var entry := _entry_of(raw)
			if entry.is_empty():
				return null
			list[1].append(entry)
	return out

static func _is_number(value: Variant) -> bool:
	return value is float or value is int

static func _is_numbers(value: Variant) -> bool:
	if not value is Array:
		return false
	for one: Variant in value:
		if not (one is float or one is int):
			return false
	return true

## Whether a value is the place of a street in the list of a layer.
static func _is_index(value: Variant, layer: MapStreets) -> bool:
	return _is_number(value) and float(value) == floorf(value) and value >= 0 and value < layer.streets.size()
