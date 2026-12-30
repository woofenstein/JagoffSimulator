extends GutTest
## What the tests of the owner's notes share: the real map, built once with its heights, and once more with places
## to drive between and no heights. A test script of a round extends this and builds both in its before_all().

const DIR := "res://data/map"
const NAMES := "res://data/names.json"
## Along a line, places are looked at no farther apart than this.
const STEP_M := 5.0
## The trails themselves, in the order a bike rides them from the Strip; the Passage is two entries. Every other road
## of kind trail is a path from one of them to a street.
const TRAILS: Array[StringName] = [&"strip_trail", &"great_allegheny_passage", &"great_allegheny_passage_south"]

var _built: BuiltMap
var _probed: BuiltMap    # the same map with the script's probes among its anchors, and no heights

## `probes` maps the id of each place to drive between to its [latitude, longitude]. The side streets are laid only
## when asked for, and on the first of the two maps alone: they take longer than all the rest.
func _build_both(probes: Dictionary, with_streets: bool = false) -> void:
	_built = MapBuild.build(DIR, true, with_streets)
	var tables := _tables()
	for id: String in probes:
		tables["map"]["anchors"].append({"id": id, "name": id, "kind": "landmark", "ref": "hand", "real": probes[id], "height_real_m": 0.0,
			"source": "hand: a place for a test to drive to", "routable": true})
	_probed = MapBuild.build_from(MapData.from_tables(tables, _built.ref), _built.ref, false)

## The map file as it stands on disk.
func _tables() -> Dictionary:
	var tables := {}
	for file: String in MapData.FILES + MapData.OPTIONAL_FILES:
		if FileAccess.file_exists("%s/%s.json" % [DIR, file]):
			tables[file] = JSON.parse_string(FileAccess.get_file_as_string("%s/%s.json" % [DIR, file]))
	return tables

## False, with the test failed, when the map did not load: nothing else can then be looked at.
func _is_loaded() -> bool:
	if _built.data.errors.is_empty() and _probed.data.errors.is_empty() and _built.warp != null:
		return true
	fail_test("the map file did not load: %s" % ", ".join((_built.data.errors + _probed.data.errors).slice(0, 5)))
	return false

## The entry with this id, or one with nothing in it and the test failed.
func _entry(list: Array[Dictionary], id: StringName, what: String) -> Dictionary:
	for entry in list:
		if entry["id"] == id:
			return entry
	fail_test("there is no %s %s" % [what, id])
	return {}

func _road(id: StringName) -> Dictionary:
	return _entry(_built.data.roads, id, "road")

## A road of a built map, or null with the test failed.
func _built_road_of(built: BuiltMap, id: StringName) -> MapRoads.Road:
	for road in built.roads.roads:
		if road.id == id:
			return road
	fail_test("there is no road %s" % id)
	return null

func _ground(id: StringName) -> Dictionary:
	return _entry(_built.data.grounds, id, "ground")

func _length_of(id: StringName) -> float:
	return MapGeo.polyline_length(_built.roads.line(id))

## Places no more than STEP_M apart all along a line, its points among them.
func _along(line: PackedVector2Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in range(1, line.size()):
		var steps := maxi(ceili(line[i - 1].distance_to(line[i]) / STEP_M), 1)
		for k in steps:
			out.append(line[i - 1].lerp(line[i], float(k) / steps))
	out.append(line[line.size() - 1])
	return out

## The least distance between two lines that do not cross.
func _gap(a: PackedVector2Array, b: PackedVector2Array) -> float:
	var least := INF
	for p in _along(a):
		least = minf(least, MapGeo.distance_to_polyline(p, b))
	for p in _along(b):
		least = minf(least, MapGeo.distance_to_polyline(p, a))
	return least

## The entry of the names file with this id, or one with nothing in it and the test failed.
func _name_of(parody: String) -> Dictionary:
	for entry: Dictionary in JSON.parse_string(FileAccess.get_file_as_string(NAMES)):
		if entry["id"] == parody:
			return entry
	fail_test("names.json has no %s" % parody)
	return {}
