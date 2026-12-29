class_name MapFindings
extends RefCounted
## What one check of the map finds wrong, and the words it says it in. Each thing found has a key: a short
## name that stays the same when the figures change and that no other finding of the check has. An exception
## in the map file names the thing it is for by that key.

## Which exceptions a finding takes.
enum Takes {ANY, ROOM, NONE}    # any at all; one whose reason has the word "room"; none
## Which way the figure of a finding gets worse.
enum Worse {HIGHER, LOWER}
## The unit of a figure that is a share of an area's usable ground, from 0 to 1.
const GROUND := "of its usable ground"
## So much of the last place shown is taken for an error of the arithmetic: 0.29 * 100 comes to a little under 29.
const ROUNDING_ERROR := 0.000001

var built: BuiltMap
## {key: String, text: String, takes: Takes}, in the order found. One that has a figure also has {figure: float,
## unit: String, worse: Worse}, and an exception for it must say how bad that may get.
var list: Array[Dictionary] = []
## Worth showing, and nothing wrong.
var notes: PackedStringArray = []
## How much there was to look at, in words, where that comes from a list that may be empty.
var looked_at := ""
## False when the check could not be made at all, so that no exception can be said to match nothing.
var was_made := true

func _init(of: BuiltMap) -> void:
	built = of

func add(key: String, text: String, takes: Takes = Takes.ANY) -> void:
	list.append({"key": key, "text": text, "takes": takes})

func add_measured(key: String, text: String, figure: float, unit: String, worse: Worse = Worse.HIGHER, takes: Takes = Takes.ANY) -> void:
	list.append({"key": key, "text": text, "takes": takes, "figure": figure, "unit": unit, "worse": worse})

## A figure as an exception for it would have it: to 0.1, or a share to 0.01, and rounded to the worse side, so that
## it holds when it is written as the limit.
static func rounded(figure: float, unit: String, worse: Worse) -> float:
	var parts := 100.0 if unit == GROUND else 10.0
	return (floorf(figure * parts + ROUNDING_ERROR) if worse == Worse.LOWER else ceilf(figure * parts - ROUNDING_ERROR)) / parts

## The one thing found by a check that could not be made.
func could_not_check(key: String, why: String) -> void:
	was_made = false
	add(key, why, Takes.NONE)

## Puts one finding for each group, which names its worst case and how many there are. `cases` maps a key to
## an Array of {figure: float, text: String}.
func add_worst(cases: Dictionary, unit: String, worse: Worse = Worse.HIGHER) -> void:
	for key: String in cases:
		var worst: Dictionary = cases[key][0]
		for case: Dictionary in cases[key]:
			if case["figure"] < worst["figure"] if worse == Worse.LOWER else case["figure"] > worst["figure"]:
				worst = case
		add_measured(key, worst["text"] + of_several("the worst", cases[key].size()), worst["figure"], unit, worse)

static func of_several(which: String, count: int) -> String:
	return "" if count == 1 else " (%s of %d such places)" % [which, count]

# --- Words ---

static func count(number: int, thing: String) -> String:
	return "%d %s%s" % [number, thing, "" if number == 1 else "s"]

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
