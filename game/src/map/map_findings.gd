class_name MapFindings
extends RefCounted
## What one check of the map finds wrong, and the words it says it in. Each thing found has a key: a short
## name that stays the same when the figures change and that no other finding of the check has. An exception
## in the map file names the thing it is for by that key.

## Which exceptions a finding takes.
enum Takes {ANY, ROOM, NONE}    # any at all; one whose reason has the word "room"; none

var built: BuiltMap
## {key: String, text: String, takes: Takes}, in the order found.
var list: Array[Dictionary] = []
## Worth showing, and nothing wrong.
var notes: PackedStringArray = []
## False when the check could not be made at all, so that no exception can be said to match nothing.
var was_made := true

func _init(of: BuiltMap) -> void:
	built = of

func add(key: String, text: String, takes: Takes = Takes.ANY) -> void:
	list.append({"key": key, "text": text, "takes": takes})

## The one thing found by a check that could not be made.
func could_not_check(key: String, why: String) -> void:
	was_made = false
	add(key, why, Takes.NONE)

## Puts one finding for each group, which names its worst case and how many there are. `cases` maps a key to
## an Array of {how_bad: float, text: String}, where `how_bad` is 0 for all when none is worse than another.
func add_worst(cases: Dictionary) -> void:
	for key: String in cases:
		var worst: Dictionary = cases[key][0]
		for case: Dictionary in cases[key]:
			if case["how_bad"] > worst["how_bad"]:
				worst = case
		var count: int = cases[key].size()
		add(key, worst["text"] + ("" if count == 1 else " (%s of %d such places)" % ["one" if worst["how_bad"] == 0.0 else "the worst", count]))

# --- Words ---

## A place in the game, for someone who looks for it on the drawing.
func where(at: Vector2) -> String:
	var near := nearest_anchor(at)
	return spot(at) if near == &"" else "%s, near %s" % [spot(at), anchor_name(near)]

static func spot(at: Vector2) -> String:
	return "at (%d, %d)" % [roundi(at.x), roundi(at.y)]

## The anchor nearest to a place in the game, or &"" on a map without any.
func nearest_anchor(at: Vector2) -> StringName:
	var best: StringName = &""
	var least := INF
	for id: StringName in built.anchors_game:
		var gap := at.distance_to(built.anchors_game[id])
		if gap < least:
			least = gap
			best = id
	return best

## The key of a finding that has no name but the place it is at.
func key_at(at: Vector2) -> String:
	var near := nearest_anchor(at)
	return "the map" if near == &"" else str(near)

func anchor_name(id: StringName) -> String:
	return built.data.anchors[id]["name"] if built.data.anchors.has(id) else str(id)

## The road's name in the map file, or its id when the file has no such road.
func road_name(id: StringName) -> String:
	for road in built.data.roads:
		if road["id"] == id:
			return road["name"]
	return str(id)
