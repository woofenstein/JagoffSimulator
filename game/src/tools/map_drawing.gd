class_name MapDrawing
extends RefCounted
## Writes the drawing of the map: one page that opens by itself in a browser, for the owner to look at and
## mark up. MapPageData says what is on it. Its markup, style and script are the files in map_page/.

const PARTS := "res://src/tools/map_page/"
## In the order they run in.
const SCRIPTS: Array[String] = ["page_logic.js", "page_notebook.js", "page_looks.js", "page_map.js", "page_picture.js",
	"page_drives.js", "page_notes.js", "page.js"]

## Writes the page, and makes its folder when there is none. `date` is shown as it is given. Nothing is written
## for a map that did not load, or one that fault_of() finds something of.
static func write_html(built: BuiltMap, checks: Array[Dictionary], path: String, round_number: int, date: String) -> Error:
	if not built.data.errors.is_empty() or fault_of(built) != "":
		return ERR_INVALID_DATA
	var error := DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	if error != OK:
		return error
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_string(_page({
		"style": _part("page.css"),
		"script": "\n".join(SCRIPTS.map(_part)),
		"when": "Round %d, %s" % [round_number, date.xml_escape()],
		"data": _json(MapPageData.make(built, checks, round_number)),
	}))
	return file.get_error()

## What is on the map that the page cannot draw, as it is of a kind that the page's legend has no line for, or "".
static func fault_of(built: BuiltMap) -> String:
	var legend := _part("page.html")
	var kinds := {}    # each kind on the map -> the first thing of it
	for ground in built.data.grounds:
		kinds.get_or_add(ground["kind"], ground["name"])
	for landmark in built.data.landmarks:
		kinds.get_or_add(MapPageData.landmark_kind(landmark), landmark["name"])
	var unknown := PackedStringArray()
	for kind: StringName in kinds:
		if not legend.contains("<li data-kind=\"%s\">" % kind):
			unknown.append("%s, the kind of %s" % [kind, kinds[kind]])
	return "" if unknown.is_empty() else "The page has no look for %s. Give it one in page_looks.js, or a ground in page_map.js, and a line in the legend of page.html." % "; ".join(unknown)

static func _part(name: String) -> String:
	return FileAccess.get_file_as_string(PARTS + name).replace("\r\n", "\n")

## page.html with each {{name}} filled in. What is filled in is never searched for names itself, as the map
## file may hold any text.
static func _page(parts: Dictionary) -> String:
	var pieces := _part("page.html").split("{{")
	var out := PackedStringArray([pieces[0]])
	for piece in pieces.slice(1):
		out.append(parts[piece.get_slice("}}", 0)])
		out.append(piece.get_slice("}}", 1))
	return "".join(out)

## JSON that can stand in a page: no text in it can end the script it is in, or start markup.
static func _json(data: Dictionary) -> String:
	return JSON.stringify(data).replace("<", "\\u003c").replace(">", "\\u003e").replace("&", "\\u0026") \
		.replace("\u2028", "\\u2028").replace("\u2029", "\\u2029")
