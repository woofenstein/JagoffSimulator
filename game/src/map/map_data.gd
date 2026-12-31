class_name MapData
extends RefCounted
## The map file: loads it, checks it, and turns its positions into real metres from the origin.
## Entries keep the file's field names. Ids and kinds are StringNames, positions are Vector2 or
## PackedVector2Array in real metres. An optional field left out has its default, except the
## figures about_s, min_s, max_s, limit, by_m and to_m, which are then absent.

const ROAD_KINDS: Array[StringName] = [&"parkway", &"ramp", &"boulevard", &"main", &"local", &"steep", &"trail"]
const ANCHOR_KINDS: Array[StringName] = [&"centre", &"landmark", &"crossing", &"station"]
const LINK_KINDS: Array[StringName] = [&"bridge", &"tunnel", &"incline"]
const AREA_LEVELS: Array[StringName] = [&"full", &"recognizable", &"suburb"]
const GROUND_KINDS: Array[StringName] = [&"park", &"cemetery", &"zoo", &"basin"]
const LANDMARK_KINDS: Array[StringName] = [&"building", &"monument", &"stadium", &"trailhead", &"tower", &"church", &"hall", &"works", &"overlook", &"mall",
	&"court", &"pool", &"dog_park", &"track", &"playground", &"garden", &"statue", &"car_park"]
## The landmarks that must say which way they lie.
const LAID_OUT: Array[StringName] = [&"stadium", &"trailhead", &"tower", &"church", &"hall", &"works", &"overlook", &"mall",
	&"court", &"pool", &"dog_park", &"track", &"playground", &"garden", &"car_park"]
## What a court may say it is of. One that says nothing is a hard one, for tennis.
const SURFACES: Array[StringName] = [&"sand"]
## What grows in a park: woods with a few clearings, woods and fields, or grass all over.
const COVERS: Array[StringName] = [&"woods", &"mixed", &"open"]
## The paths of a park are at least so many metres apart, and at most.
const PATHS_M := Vector2(40.0, 200.0)
const FILES: Array[String] = ["map", "areas", "roads", "rivers", "heights"]
## A map may do without these.
const OPTIONAL_FILES: Array[String] = ["grounds", "landmarks"]
## The game's one list of made-up names, whatever folder the map is in.
const NAMES_PATH := "res://data/names.json"
## The rows of the reference table that begin so have an outline.
const OUTLINED: Array[String] = ["lm:", "nb:", "mu:"]
## Position comes before drive times, and a longer move tears the map.
const LONGEST_MOVE_M := 300.0
## A place farther than this from the origin is no place of the map, but a latitude and longitude the wrong way
## round, without a minus sign or with a slip in the degrees. The map built from one is so big that its checks never end.
const FARTHEST_M := 100000.0
## An outline drawn by hand holds at least this much ground, in square metres. One that runs out and back along a
## line holds none, but for rounding.
const LEAST_AREA_M2 := 1.0

# What a field must hold. In the field lists below, a field given as [type, default] may be left out.
const TEXT := "text that is not blank"
const ID := "an id"
const IDS := "a list of ids"
const NUMBER := "a number"
const POSITIVE := "a number above 0"
const QUARTER := "a number from 0 to 90"
const COUNT := "a whole number, 1 or more"
const INDEX := "a whole number, 0 or more"
const FLAG := "true or false"
const PLACE := "a [latitude, longitude]"
const LINE := "a list of at least 2 [latitude, longitude] points"
const OUTLINE := "a list of at least 3 [latitude, longitude] points"
const SIZE := "[length, width] in metres, both above 0"
const LIST := "a list"
const OBJECT := "an object"

const MAP_FIELDS: Dictionary = {"origin": OBJECT, "river_level_real_m": NUMBER, "condense": OBJECT, "anchors": LIST,
	"required_places": LIST, "targets": LIST, "links": LIST, "exceptions": LIST}
const ORIGIN_FIELDS: Dictionary = {"lat": NUMBER, "lon": NUMBER, "source": TEXT}
const CONDENSE_FIELDS: Dictionary = {"centre_radius_real_m": POSITIVE, "centre_factor": POSITIVE,
	"city_factor": POSITIVE, "sectors": LIST}
const SECTOR_FIELDS: Dictionary = {"bearing_deg": NUMBER, "city_radius_real_m": POSITIVE, "outer_factor": POSITIVE}
const ANCHOR_FIELDS: Dictionary = {"id": ID, "name": TEXT, "kind": ID, "ref": ID, "real": PLACE,
	"height_real_m": NUMBER, "source": TEXT, "routable": [FLAG, false], "move": [OBJECT, {}]}
const MOVE_FIELDS: Dictionary = {"dx": NUMBER, "dz": NUMBER, "reason": TEXT}
const REQUIRED_PLACE_FIELDS: Dictionary = {"name": TEXT, "level": ID}
const TARGET_FIELDS: Dictionary = {"from": ID, "to": ID, "kinds": [IDS, []], "about_s": [POSITIVE, null],
	"min_s": [POSITIVE, null], "max_s": [POSITIVE, null]}
const LINK_FIELDS: Dictionary = {"id": ID, "name": TEXT, "kind": ID, "road": [ID, &""], "anchors": [IDS, []]}
const EXCEPTION_FIELDS: Dictionary = {"check": ID, "entry": TEXT, "reason": TEXT, "limit": [NUMBER, null]}
const AREA_FIELDS: Dictionary = {"id": ID, "name": TEXT, "level": ID, "members": [IDS, []],
	"outline_real": [OUTLINE, []], "centre": ID, "main_street": ID, "streets": [OBJECT, {}]}
const STREETS_FIELDS: Dictionary = {"bearing_deg": [QUARTER, null], "block_m": [SIZE, null], "why": [TEXT, null], "keep_beside": [OBJECT, null],
	"steps": [COUNT, null]}
const ROAD_FIELDS: Dictionary = {"id": ID, "name": [TEXT, ""], "parody": [ID, &""], "kind": ID, "source": TEXT,
	"lanes_each_way": COUNT, "points_real": LINE, "joins": [LIST, []], "passes": [LIST, []], "spans": [LIST, []], "y_overrides": [OBJECT, {}]}
const JOIN_FIELDS: Dictionary = {"with": ID, "interchange": [FLAG, false]}
const PASS_FIELDS: Dictionary = {"with": ID, "how": ID}
const SPAN_FIELDS: Dictionary = {"kind": ID, "from": INDEX, "to": INDEX, "link": ID}
const RIVER_FIELDS: Dictionary = {"id": ID, "name": TEXT, "ref": ID}
const HEIGHT_FIELDS: Dictionary = {"kind": ID, "centre_real": PLACE, "radius_real_m": POSITIVE,
	"by_m": [POSITIVE, null], "to_m": [NUMBER, null], "reason": TEXT}
## `named_first`, here and of a landmark: the page finds room for its name before those of what lies round it.
const GROUND_FIELDS: Dictionary = {"id": ID, "name": [TEXT, ""], "parody": [ID, &""], "kind": ID, "ref": [ID, &""],
	"outline_real": [OUTLINE, []], "cover": [ID, &""], "paths_m": [NUMBER, null], "paths": [LIST, []], "named_first": [FLAG, false], "source": TEXT}
## A foot path of a park that is drawn by hand. The paths that are laid for the park start from it.
const PATH_FIELDS: Dictionary = {"points_real": LINE, "source": TEXT}
const LANDMARK_FIELDS: Dictionary = {"id": ID, "name": [TEXT, ""], "parody": [ID, &""], "kind": ID, "real": PLACE,
	"footprint_m": SIZE, "bearing_deg": [NUMBER, null], "height_m": POSITIVE, "surface": [ID, &""], "named_first": [FLAG, false], "source": TEXT}

## Every fault found, each naming its file and entry, the reference table's own included.
## An entry with a fault is left out of the lists below, so use none of them unless this is empty.
var errors: PackedStringArray = []

var origin_lat: float = 0.0
var origin_lon: float = 0.0
var river_level_real: float = 0.0
var condense: Dictionary = {}
var anchors: Dictionary = {}    # id -> Dictionary; `lat` and `lon` are its raw coordinates
var required_places: Array[Dictionary] = []
## `streets` holds what the file gives of an area's side streets, and wins over what is measured: `bearing_deg`, the
## bearing its streets run along or across on the real ground, and `block_m`, a Vector2 of a block's length and depth
## in metres of the game. It has neither unless the file gives it, and where it gives one it gives `why`, one plain
## sentence that says what the value is for. `keep_beside` names streets of the reference that lie in the area and are
## neither moved nor cut for running beside a road or another street, down to MapStreets.KEPT_NEAR_M: the id of each
## pin -> why it is kept. An end of one may still be bent to a junction nearer than MapStreetLaying.JUNCTION_M, as every
## street's may, and what then lies nearer to the line than that is cut off. `steps` is how many flights of city steps the
## area is to have, those of the reference among them; without it those are all it has.
var areas: Array[Dictionary] = []
var roads: Array[Dictionary] = []        # `name` is the one to show, also where the file gives a parody
var rivers: Array[Dictionary] = []
var height_edits: Array[Dictionary] = []
## Likewise. `cover` is one of COVERS for a park, and &"" for the rest. A park that is to have paths has `paths_m`,
## about how far apart they are in metres of the game, and no other ground has it.
var grounds: Array[Dictionary] = []
## Likewise. `footprint_m` is a Vector2, in metres of the game: how long it is along its `bearing_deg`, and how wide
## across that. One that gives no bearing has 90: its length runs from west to east.
var landmarks: Array[Dictionary] = []
var targets: Array[Dictionary] = []
var links: Array[Dictionary] = []
var exceptions: Array[Dictionary] = []

var _ref: MapReference
var _has_origin := false    # whether there is one to measure from
var _parodies: Dictionary = {}    # id -> the name to show; read when an entry first asks for one
var _known: Dictionary = {}    # "anchor", "road", "link" -> {id: true}; absent when its file could not be read

## Reads the map file in `dir`, and projects `ref` about the map's origin.
static func load_from(dir: String, ref: MapReference) -> MapData:
	var data := MapData.new()
	var tables := {}
	for file: String in FILES + OPTIONAL_FILES.filter(func(name: String) -> bool: return FileAccess.file_exists("%s/%s.json" % [dir, name])):
		var table: Variant = MapReference.read_json("%s/%s.json" % [dir, file], file + ".json", data.errors)
		if table != null:
			tables[file] = table
	data._build(tables, ref)
	return data

## The same from files already parsed, keyed by file name without ".json". One left out is not looked at.
static func from_tables(tables: Dictionary, ref: MapReference) -> MapData:
	var data := MapData.new()
	data._build(tables, ref)
	return data

## An anchor's real position, in metres from the origin.
func real_of(id: StringName) -> Vector2:
	if not anchors.has(id):
		push_error("MapData.real_of: no anchor %s" % id)
		return Vector2.ZERO
	return anchors[id]["real"]

func _build(tables: Dictionary, ref: MapReference) -> void:
	_ref = ref
	errors.append_array(ref.errors)
	var map := {}
	if tables.has("map"):
		map = _fields(tables["map"], MAP_FIELDS, "map.json")
		if map.has("origin"):
			_take_origin(map["origin"])
	# Ids first, so that an entry with a fault does not put a fault in each entry that names it.
	if map.has("anchors"):
		_known["anchor"] = _ids(map["anchors"], "map.json: anchor")
	if map.has("links"):
		_known["link"] = _ids(map["links"], "map.json: link")
	var lists := {}
	for file: String in ["areas", "roads", "rivers", "heights"] + OPTIONAL_FILES:
		if tables.has(file) and not tables[file] is Array:
			errors.append("%s.json: must be a list" % file)
		elif tables.has(file):
			lists[file] = tables[file]
	if lists.has("roads"):
		_known["road"] = _ids(lists["roads"], "roads.json: road")
	_ids(lists.get("areas", []), "areas.json: area")
	_ids(lists.get("rivers", []), "rivers.json: river")
	_ids(lists.get("grounds", []), "grounds.json: ground")
	_ids(lists.get("landmarks", []), "landmarks.json: landmark")

	if map.has("river_level_real_m"):
		river_level_real = map["river_level_real_m"]
	if map.has("condense"):
		_take_condense(map["condense"])
	for anchor in _entries(map.get("anchors", []), "map.json: anchor", ANCHOR_FIELDS, _check_anchor):
		anchors[anchor["id"]] = anchor
	required_places = _entries(map.get("required_places", []), "map.json: required place", REQUIRED_PLACE_FIELDS, _check_required_place)
	targets = _entries(map.get("targets", []), "map.json: target", TARGET_FIELDS, _check_target.bind({}))
	links = _entries(map.get("links", []), "map.json: link", LINK_FIELDS, _check_link)
	exceptions = _entries(map.get("exceptions", []), "map.json: exception", EXCEPTION_FIELDS, _check_exception)
	areas = _entries(lists.get("areas", []), "areas.json: area", AREA_FIELDS, _check_area)
	roads = _entries(lists.get("roads", []), "roads.json: road", ROAD_FIELDS, _check_road)
	_check_pairs("joins", "join")
	_check_pairs("passes", "pass")
	rivers = _entries(lists.get("rivers", []), "rivers.json: river", RIVER_FIELDS, _check_river)
	height_edits = _entries(lists.get("heights", []), "heights.json: edit", HEIGHT_FIELDS, _check_height_edit)
	grounds = _entries(lists.get("grounds", []), "grounds.json: ground", GROUND_FIELDS, _check_ground)
	landmarks = _entries(lists.get("landmarks", []), "landmarks.json: landmark", LANDMARK_FIELDS, _check_landmark)

func _take_origin(raw: Variant) -> void:
	var origin := _fields(raw, ORIGIN_FIELDS, "map.json: origin")
	if not origin.has_all(["lat", "lon"]):
		return
	if not MapReference.is_latlon([origin["lat"], origin["lon"]]):
		errors.append("map.json: origin: lat and lon are out of range")
		return
	origin_lat = origin["lat"]
	origin_lon = origin["lon"]
	_ref.project(origin_lat, origin_lon)
	var farthest := _ref.farthest_place()
	if not farthest.is_empty() and farthest["metres"] > FARTHEST_M:
		errors.append("map.json: origin: lat %s and lon %s are %.0f km from %s in the reference: is lat the latitude and lon the longitude, each with its sign?" % [
			origin_lat, origin_lon, farthest["metres"] / 1000.0, farthest["id"]])
		return    # every other place would be far from it too
	_has_origin = true

func _take_condense(raw: Variant) -> void:
	condense = _fields(raw, CONDENSE_FIELDS, "map.json: condense")
	if not condense.has("sectors"):
		return
	if condense["sectors"].is_empty():
		errors.append("map.json: condense: needs at least one sector")
	var bearings := {}
	condense["sectors"] = _entries(condense["sectors"], "map.json: condense sector", SECTOR_FIELDS,
		func(sector: Dictionary, where: String) -> void:
			if not sector.has("bearing_deg"):
				return
			var bearing: float = sector["bearing_deg"]
			if bearing < 0.0 or bearing >= 360.0:
				errors.append("%s: bearing_deg must be from 0 up to 360, and is %s" % [where, bearing])
			elif bearings.has(bearing):
				errors.append("%s: another sector has the bearing %s" % [where, bearing])
			bearings[bearing] = true)

# --- One check for each kind of entry. A field that was itself at fault is not in `e`. ---

func _check_anchor(e: Dictionary, where: String) -> void:
	_check_one_of(e, "kind", ANCHOR_KINDS, where)
	if e.has("real"):
		var pair: Array = e["real"]
		e["lat"] = float(pair[0])
		e["lon"] = float(pair[1])
		e["real"] = _place(pair)
		_check_near([pair], where + ": real")
	if e.get("ref") == &"hand":
		_check_hand_reason(e, where)
	elif e.has("ref") and not _ref.has(e["ref"]):
		errors.append("%s: ref %s is not in the reference (use hand, with the reason in source)" % [where, e["ref"]])
	if e.has("move") and not e["move"].is_empty():
		var move := _fields(e["move"], MOVE_FIELDS, where + ": move")
		e["move"] = move
		if move.has_all(["dx", "dz"]) and Vector2(move["dx"], move["dz"]).length() > LONGEST_MOVE_M:
			errors.append("%s: move is longer than %d m" % [where, LONGEST_MOVE_M])

## `hand` alone, with or without a colon, gives no reason.
func _check_hand_reason(e: Dictionary, where: String) -> void:
	if str(e.get("source", "?")).trim_prefix("hand").lstrip(": ").is_empty():
		errors.append("%s: placed by hand, so source must give the reason" % where)

func _check_required_place(e: Dictionary, where: String) -> void:
	_check_one_of(e, "level", AREA_LEVELS, where)

## Targets are for cars, so none is by trail.
## `known` holds the targets before this one: a drive, as its ends and kinds -> what to call it.
func _check_target(e: Dictionary, where: String, known: Dictionary) -> void:
	_check_known(e, "from", "anchor", where)
	_check_known(e, "to", "anchor", where)
	for kind: StringName in e.get("kinds", []):
		if not MapRoads.CAR_KINDS.has(kind):
			errors.append("%s: kinds: %s is not one of %s" % [where, kind, ", ".join(MapRoads.CAR_KINDS)])
	# A figure left out is absent, not null, so that has() answers whether the target asks for it.
	var asked := false
	for field: String in ["about_s", "min_s", "max_s"]:
		asked = asked or not e.has(field) or e[field] != null
		if e.has(field) and e[field] == null:
			e.erase(field)
	if not asked:
		errors.append("%s: needs about_s, min_s or max_s" % where)
	if e.has_all(["min_s", "max_s"]) and e["min_s"] > e["max_s"]:
		errors.append("%s: min_s is %s and max_s is %s, so no time is right" % [where, e["min_s"], e["max_s"]])
	if e.has_all(["from", "to", "kinds"]):
		var kinds := MapRoads.CAR_KINDS.filter(func(kind: StringName) -> bool: return e["kinds"].has(kind))
		var drive := [e["from"], e["to"], kinds]
		if known.has(drive):
			errors.append("%s: asks for the same drive as %s, by the same kinds of road" % [where, known[drive]])
		else:
			known[drive] = where.trim_prefix("map.json: ")

func _check_exception(e: Dictionary, _where: String) -> void:
	if e.has("limit") and e["limit"] == null:
		e.erase("limit")

func _check_link(e: Dictionary, where: String) -> void:
	_check_one_of(e, "kind", LINK_KINDS, where)
	if e.get("road") == &"" and e.get("anchors") == []:
		errors.append("%s: needs a road or anchors" % where)
	elif e.get("road") != &"":
		_check_known(e, "road", "road", where)
	for id: StringName in e.get("anchors", []):
		_check_known({"anchors": id}, "anchors", "anchor", where)

func _check_area(e: Dictionary, where: String) -> void:
	_check_one_of(e, "level", AREA_LEVELS, where)
	_check_known(e, "centre", "anchor", where)
	# Whether the main street is drawn yet is a check of the built map, not of the file.
	if e.has("members") and e.has("outline_real") and e["members"].is_empty() != (e["outline_real"].size() > 0):
		errors.append("%s: needs members or outline_real, and not both" % where)
	for id: StringName in e.get("members", []):
		if not _ref.has(id):
			errors.append("%s: member %s is not in the reference" % [where, id])
	_take_outline(e, where)
	if e.has("streets"):
		var given := _fields(e["streets"], STREETS_FIELDS, where + ": streets")
		for field: String in given.keys():
			if given[field] == null:
				given.erase(field)
		# What is set by hand says what for, so that the next change of the layer can tell whether it still holds.
		var raw: Dictionary = e["streets"] if e["streets"] is Dictionary else {}
		var by_hand: bool = raw.has("bearing_deg") or raw.has("block_m")
		if given.has("why"):
			var why: String = given["why"].strip_edges()
			if not by_hand:
				errors.append("%s: streets: why is given, and it gives neither bearing_deg nor block_m" % where)
			elif not why.ends_with(".") or why.contains(". ") or not why.contains(" "):
				errors.append("%s: streets: why must be one plain sentence that ends with a full stop" % where)
		elif (given.has("bearing_deg") or given.has("block_m")) and not raw.has("why"):
			errors.append("%s: streets: a bearing_deg or a block_m set by hand needs why, one plain sentence that says what it is for" % where)
		if given.has("keep_beside"):
			given["keep_beside"] = _kept_beside(given["keep_beside"], e.get("members", []), where + ": streets: keep_beside")
		e["streets"] = given

## The streets to keep beside another line as {pin id: why}, each a street of the reference in one of `members`.
func _kept_beside(raw: Dictionary, members: Array, where: String) -> Dictionary:
	var streets := {}
	for pin in _ref.pins():
		if pin["kind"] == &"street" and members.has(pin["of"]):
			streets[String(pin["id"])] = true
	var out := {}
	for id: String in raw:
		if not streets.has(id):
			errors.append("%s: %s is no street of the reference in this area" % [where, id])
		elif not raw[id] is String or raw[id].strip_edges() == "":
			errors.append("%s: %s needs a reason, in words" % [where, id])
		else:
			out[StringName(id)] = raw[id]
	return out

## Turns an outline drawn by hand into a closed ring in real metres. One that is no ring is reported: it has fewer
## than three different points, it crosses itself, or it goes out and back along one line and has no area.
func _take_outline(e: Dictionary, where: String) -> void:
	if not e.has("outline_real"):
		return
	_check_near(e["outline_real"], where + ": outline_real")
	var outline := _places(e["outline_real"])
	if not outline.is_empty() and outline[0] != outline[outline.size() - 1]:
		outline.append(outline[0])
	e["outline_real"] = outline
	if outline.is_empty():
		return
	var different := {}
	for point in outline:
		different[point] = true
	if different.size() < 3:
		errors.append("%s: outline_real: has fewer than 3 different points" % where)
		return
	for i in range(1, outline.size()):
		for j in range(i + 2, outline.size()):
			if MapGeo.segment_crossing(outline[i - 1], outline[i], outline[j - 1], outline[j]) != null:
				errors.append("%s: outline_real: crosses itself, from point %d to point %d and from point %d to point %d" % [
					where, i - 1, i, j - 1, j % (outline.size() - 1)])
				return
	var twice_area := 0.0    # measured from its first point, as a place far from the origin has few decimals left
	for i in range(1, outline.size()):
		twice_area += (outline[i - 1] - outline[0]).cross(outline[i] - outline[0])
	if absf(twice_area) / 2.0 < LEAST_AREA_M2:
		errors.append("%s: outline_real: has no area: it runs out and back along one line" % where)

func _check_road(e: Dictionary, where: String) -> void:
	_check_one_of(e, "kind", ROAD_KINDS, where)
	_take_shown_name(e, where)
	_check_source(e, where)
	var count := -1    # points in the line, when that is known
	if e.has("points_real"):
		_check_near(e["points_real"], where + ": points_real")
		e["points_real"] = _places(e["points_real"])
		count = e["points_real"].size()
	if e.has("joins"):
		e["joins"] = _entries(e["joins"], where + ": join", JOIN_FIELDS, _check_other_road.bind(e))
	if e.has("passes"):
		e["passes"] = _entries(e["passes"], where + ": pass", PASS_FIELDS, func(p: Dictionary, at: String) -> void:
			_check_other_road(p, at, e)
			_check_one_of(p, "how", [&"over", &"under"], at))
	if e.has("spans"):
		e["spans"] = _entries(e["spans"], where + ": span", SPAN_FIELDS, _check_span.bind(count))
	if e.has("y_overrides"):
		e["y_overrides"] = _y_overrides(e["y_overrides"], count, where)

func _check_source(e: Dictionary, where: String) -> void:
	if e.has("source") and not _is_source(e["source"]):
		errors.append("%s: source must begin with an id of the reference, or be hand: and the reason, and is \"%s\"" % [where, e["source"]])

## A reference id may be followed by a remark, but not by more letters: that is another id.
func _is_source(source: String) -> bool:
	if source.begins_with("hand:"):
		return not source.trim_prefix("hand:").strip_edges().is_empty()
	for n in range(1, source.length() + 1):
		var ends_here := n == source.length() or not (source[n] in "-_" or source[n].is_valid_identifier() or source[n].is_valid_int())
		if ends_here and _ref.has(source.left(n)):
			return true
	return false

func _check_other_road(e: Dictionary, where: String, road: Dictionary) -> void:
	_check_known(e, "with", "road", where)
	if e.has("with") and e["with"] == road.get("id"):
		errors.append("%s: is with itself" % where)

func _check_span(e: Dictionary, where: String, count: int) -> void:
	_check_one_of(e, "kind", [&"bridge", &"tunnel"], where)
	_check_known(e, "link", "link", where)
	if not e.has_all(["from", "to"]):
		return
	if e["to"] <= e["from"]:
		errors.append("%s: must run from a lower point to a higher one, and runs from %d to %d" % [where, e["from"], e["to"]])
	elif count >= 0 and e["to"] >= count:
		errors.append("%s: to is %d, past the road's last point, which is %d" % [where, e["to"], count - 1])

func _y_overrides(raw: Dictionary, count: int, where: String) -> Dictionary:
	var out := {}
	for key: String in raw:
		if not key.is_valid_int() or int(key) < 0 or (count >= 0 and int(key) >= count):
			errors.append("%s: y_overrides: %s is not the number of a point on the road" % [where, key])
		elif _value(NUMBER, raw[key]) == null:
			errors.append("%s: y_overrides: %s must be %s" % [where, key, NUMBER])
		else:
			out[int(key)] = float(raw[key])
	return out

func _check_river(e: Dictionary, where: String) -> void:
	if e.has("ref") and not (_ref.has(e["ref"]) and str(e["ref"]).begins_with("river:")):
		errors.append("%s: ref %s is not a river of the reference" % [where, e["ref"]])

func _check_height_edit(e: Dictionary, where: String) -> void:
	_check_one_of(e, "kind", [&"lower", &"raise", &"flatten"], where)
	if e.has("centre_real"):
		_check_near([e["centre_real"]], where + ": centre_real")
		e["centre_real"] = _place(e["centre_real"])
	if not e.has("kind") or not e.has_all(["by_m", "to_m"]):
		return
	var used := "to_m" if e["kind"] == &"flatten" else "by_m"
	var unused := "by_m" if used == "to_m" else "to_m"
	if e[used] == null or e[unused] != null:
		errors.append("%s: %s takes %s and not %s" % [where, e["kind"], used, unused])
	e.erase(unused)

func _check_ground(e: Dictionary, where: String) -> void:
	_check_one_of(e, "kind", GROUND_KINDS, where)
	_take_shown_name(e, where)
	_check_source(e, where)
	if e.has("ref") and e.has("outline_real") and (e["ref"] == &"") == e["outline_real"].is_empty():
		errors.append("%s: needs ref or outline_real, and not both" % where)
	elif e.has("ref") and e["ref"] != &"" and not (_ref.has(e["ref"]) and OUTLINED.has(str(e["ref"]).left(3))):
		errors.append("%s: ref %s is not a row of the reference with an outline" % [where, e["ref"]])
	_take_outline(e, where)
	if e.has_all(["kind", "cover"]):
		if e["kind"] == &"park":
			e["cover"] = &"open" if e["cover"] == &"" else e["cover"]
			_check_one_of(e, "cover", COVERS, where)
		elif e["cover"] != &"":
			errors.append("%s: cover: only a park has one" % where)
	if e.has("paths_m") and e["paths_m"] == null:
		e.erase("paths_m")
	if e.has_all(["kind", "paths_m"]):
		if e["kind"] != &"park":
			errors.append("%s: paths_m: only a park has them" % where)
		elif e["paths_m"] < PATHS_M.x or e["paths_m"] > PATHS_M.y:
			errors.append("%s: paths_m must be from %.0f to %.0f, and is %s" % [where, PATHS_M.x, PATHS_M.y, e["paths_m"]])
	if e.has("paths"):
		if not e["paths"].is_empty() and not e.has("paths_m"):
			errors.append("%s: paths: only a park with paths_m has paths drawn by hand" % where)
		e["paths"] = _entries(e["paths"], where + ": path", PATH_FIELDS, func(path: Dictionary, at: String) -> void:
			_check_source(path, at)
			if path.has("points_real"):
				_check_near(path["points_real"], at + ": points_real")
				path["points_real"] = _places(path["points_real"]))

func _check_landmark(e: Dictionary, where: String) -> void:
	_check_one_of(e, "kind", LANDMARK_KINDS, where)
	if e.get("surface", &"") != &"":
		_check_one_of(e, "surface", SURFACES, where)
		if e.get("kind", &"court") != &"court":
			errors.append("%s: surface: only a court has one, and this is a %s" % [where, e["kind"]])
	_take_shown_name(e, where)
	_check_source(e, where)
	if e.has("real"):
		_check_near([e["real"]], where + ": real")
		e["real"] = _place(e["real"])
	if not e.has("bearing_deg"):
		return
	if e["bearing_deg"] == null:
		if e.has("kind") and LAID_OUT.has(e["kind"]):
			errors.append("%s: a %s needs bearing_deg, the way its length runs" % [where, e["kind"]])
		e["bearing_deg"] = 90.0
	elif e["bearing_deg"] < 0.0 or e["bearing_deg"] >= 360.0:
		errors.append("%s: bearing_deg must be from 0 up to 360, and is %s" % [where, e["bearing_deg"]])

## Fills in the name to show of an entry that gives a parody.
func _take_shown_name(e: Dictionary, where: String) -> void:
	if not e.has_all(["name", "parody"]):
		return
	if (e["name"] == "") == (e["parody"] == &""):
		errors.append("%s: needs name or parody, and not both" % where)
	elif e["parody"] != &"":
		if _parodies.is_empty():
			_read_parodies()
		if _parodies.has(e["parody"]):
			e["name"] = _parodies[e["parody"]]
		else:
			errors.append("%s: parody: there is no %s in names.json" % [where, e["parody"]])

func _read_parodies() -> void:
	var list: Variant = MapReference.read_json(NAMES_PATH, "names.json", errors)
	for entry: Variant in list if list is Array else []:
		if entry is Dictionary and entry.get("id") is String and entry.get("name") is String:
			_parodies[StringName(entry["id"])] = entry["name"]

## A join or a pass is declared on one road of the pair, once.
func _check_pairs(field: String, what: String) -> void:
	var declared := {}    # the two ids in order -> the road that declared it
	for road in roads:
		for other: Dictionary in road[field]:
			var pair := [str(road["id"]), str(other["with"])]
			pair.sort()
			if declared.has(pair):
				errors.append("roads.json: road %s: its %s with %s is already declared on %s" % [
					road["id"], what, other["with"], declared[pair]])
			declared[pair] = road["id"]

## Names the first of these places that is too far from the origin, by its number when there are several to a field.
func _check_near(pairs: Array, where: String) -> void:
	if not _has_origin:
		return
	var far := range(pairs.size()).filter(func(i: int) -> bool: return _place(pairs[i]).length() > FARTHEST_M)
	if far.is_empty():
		return
	var pair: Array = pairs[far[0]]
	errors.append("%s: %s%s is %.0f km from the origin: is it [latitude, longitude], each with its sign?%s" % [
		where, "" if pairs.size() == 1 else "point %d, " % far[0], pair, _place(pair).length() / 1000.0,
		"" if far.size() == 1 else " (the first of %d such points)" % far.size()])

func _check_known(e: Dictionary, field: String, what: String, where: String) -> void:
	if e.has(field) and _known.has(what) and not _known[what].has(e[field]):
		errors.append("%s: %s: there is no %s %s" % [where, field, what, e[field]])

func _check_one_of(e: Dictionary, field: String, allowed: Array[StringName], where: String) -> void:
	if e.has(field) and not allowed.has(e[field]):
		errors.append("%s: %s: %s is not one of %s" % [where, field, e[field], ", ".join(allowed)])

# --- Reading entries and fields ---

## The set of ids in a list, faulty entries included. An id used twice is reported.
func _ids(list: Array, what: String) -> Dictionary:
	var out := {}
	for raw: Variant in list:
		if raw is Dictionary and raw.get("id") is String:
			var id := StringName(raw["id"])
			if out.has(id):
				errors.append("%s %s: the id is used twice" % [what, id])
			out[id] = true
	return out

## The entries of a list that have no fault. `check` gets each entry and what to call it, reports
## what is wrong between its fields, and may turn a field into the form it is handed out in.
func _entries(list: Array, what: String, fields: Dictionary, check: Callable = Callable()) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for i in list.size():
		var raw: Variant = list[i]
		var named: bool = raw is Dictionary and raw.get("id") is String and not raw["id"].is_empty()
		var where := "%s %s" % [what, raw["id"] if named else str(i + 1)]
		var before := errors.size()
		var entry := _fields(raw, fields, where)
		if check.is_valid() and raw is Dictionary:
			check.call(entry, where)
		if errors.size() == before:
			out.append(entry)
	return out

## The fields of one object that hold what they must, with defaults for those that may be left
## out. Unknown and missing fields make one error, since a misspelled field is both.
func _fields(raw: Variant, fields: Dictionary, where: String) -> Dictionary:
	var out := {}
	if not raw is Dictionary:
		errors.append("%s: must be %s" % [where, OBJECT])
		return out
	var names := PackedStringArray()
	for field: String in raw:
		if not fields.has(field):
			names.append("unknown field \"%s\"" % field)
	for field: String in fields:
		var optional: bool = fields[field] is Array
		if raw.has(field):
			var type: String = fields[field][0] if optional else fields[field]
			var value: Variant = _value(type, raw[field])
			if value == null:
				errors.append("%s: %s must be %s" % [where, field, type])
			else:
				out[field] = value
		elif optional:
			var default: Variant = fields[field][1]
			if fields[field][0] == IDS:
				default = [] as Array[StringName]
			out[field] = default.duplicate() if default is Dictionary else default    # a constant is read-only
		else:
			names.append("missing field \"%s\"" % field)
	if not names.is_empty():
		errors.append("%s: %s" % [where, ", ".join(names)])
	return out

## `raw` as the type asks, or null when it is something else.
func _value(type: String, raw: Variant) -> Variant:
	var is_number: bool = (raw is float or raw is int) and is_finite(raw)
	match type:
		TEXT:
			return raw if raw is String and not raw.strip_edges().is_empty() else null
		ID:
			return StringName(raw) if raw is String and not raw.is_empty() else null
		NUMBER:
			return float(raw) if is_number else null
		POSITIVE:
			return float(raw) if is_number and raw > 0.0 else null
		QUARTER:
			return float(raw) if is_number and raw >= 0.0 and raw <= 90.0 else null
		COUNT:
			return int(raw) if is_number and raw >= 1.0 and raw == floorf(raw) else null
		INDEX:
			return int(raw) if is_number and raw >= 0.0 and raw == floorf(raw) else null
		FLAG:
			return raw if raw is bool else null
		PLACE:
			return raw if MapReference.is_latlon(raw) else null
		LINE:
			return raw if raw is Array and raw.size() >= 2 and raw.all(MapReference.is_latlon) else null
		OUTLINE:
			return raw if raw is Array and raw.size() >= 3 and raw.all(MapReference.is_latlon) else null
		SIZE:
			if not raw is Array or raw.size() != 2 or raw.any(func(side: Variant) -> bool: return _value(POSITIVE, side) == null):
				return null
			return Vector2(raw[0], raw[1])
		LIST:
			return raw if raw is Array else null
		OBJECT:
			return raw if raw is Dictionary else null
		IDS:
			var ids: Array[StringName] = []
			if not raw is Array:
				return null
			for id: Variant in raw:
				if not id is String or id.is_empty():
					return null
				ids.append(StringName(id))
			return ids
	return null

func _place(pair: Array) -> Vector2:
	return MapGeo.to_real(pair[0], pair[1], origin_lat, origin_lon)

func _places(pairs: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for pair: Array in pairs:
		out.append(_place(pair))
	return out
