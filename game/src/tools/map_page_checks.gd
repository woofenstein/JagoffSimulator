class_name MapPageChecks
extends RefCounted
## What MapChecks found, put into words for someone who has never seen the map file: without the keys and ids,
## with places as squares of the grid, in the reader's own units, and without what the builder is told to do.

const EXCEPTED := ". Listed as an exception: "

## What the checks say to the builder -> what it means on the map.
const PLAINLY: Dictionary = {
	", and the file does not say how: declare a join or a pass": ", and the map file does not say whether they join or one passes over the other",
	": split it in two there, and join the two": ", and the map file does not say whether it joins there or passes over itself",
	" are declared joined, and never meet off a bridge or tunnel": " should join, but they never meet off a bridge or tunnel",
	" are declared to pass, one over the other, and never come within": " should pass one over the other, but they never come within",
	" is not marked routable": " is not marked as a place to drive to",
	", listed as an exception with the word room in its reason": "",
	": put an anchor without a move there": "",
	", so take it out or correct its entry": "",
	", so take the limit out or correct its entry": "",
}
## The same for words with a figure in them, as patterns. A limit says which way it goes.
const PLAINLY_WITH_FIGURES: Dictionary = {
	"\\. The exception listed for it holds to (.+?), and this is .+$": ". It was let stand as far as $1, and is past that now",
	"\\. The exception listed for it has .+$": "",
	"\\bmay (be|climb|take|shift)(?: at)? (?=\\d)": "may $1 at most ",
	"\\bmust (be|run|go) (?=\\d+(?:\\.\\d+)? m\\b)": "must $1 at least ",
	"\\bwhere (\\d+(?:\\.\\d+)? m) is the limit": "and may be at most $1",
	"\\bwhere (\\d+(?:\\.\\d+)?) is the limit": "and may be at most $1 degrees",
}
## What the ids are of in the keys of a check.
const LISTS: Dictionary = {&"slopes": "road", &"crossings": "road", &"roads_apart": "road", &"bends": "road", &"dry": "road", &"links_present": "link", &"reachable": "area",
	&"room": "area", &"touching": "area", &"local_streets": "area", &"landmarks_each": "area", &"targets": "anchor", &"bearings": "anchor", &"river_floor": "anchor", &"no_folds": "anchor"}

## {wrong, accepted: Array of {title, entries}, notes: Array of entries, passed, later: Array of titles}. An
## entry is {text, at: [x, y] or null}, and an accepted one has its `reason` too. The names of what an unused
## exception is for come from `data`; without it they are given as the file has them.
static func in_words(checks: Array[Dictionary], data: MapData = null) -> Dictionary:
	var out := {"wrong": [], "accepted": [], "notes": [], "passed": [], "later": []}
	for check in checks:
		var title: String = MapChecks.TITLES.get(check["id"], check["message"])
		var figures: Array = check.get("figures", [])
		var wrong := []
		var accepted := []
		for i: int in check["entries"].size():
			var entry: String = check["entries"][i]
			var measured: Dictionary = figures[i] if i < figures.size() and figures[i] != null else {}
			var split := entry.find(EXCEPTED)
			if split < 0:
				wrong.append(_entry(_without_key(check["id"], entry, data), measured))
			else:
				accepted.append(_entry(_without_key(check["id"], entry.left(split), data), measured).merged({
					"reason": MapPageWords.in_owner_units(entry.substr(split + EXCEPTED.length()))}))
		if not wrong.is_empty():
			out["wrong"].append({"title": title, "entries": wrong})
		if not accepted.is_empty():
			out["accepted"].append({"title": title, "entries": accepted})
		for note: String in check["notes"]:
			out["notes"].append(_entry(_without_key(check["id"], note, data)))
		if check["state"] == "pass":
			out["passed"].append(title)
		elif check["state"] == "later":
			out["later"].append(title)
	return out

## An entry begins with its key, which is for the map file's exceptions. The few that say too little without it
## get other words in its place. A neighborhood that is in no area has a name in the reference table only, and
## none from there is shown.
static func _without_key(id: StringName, entry: String, data: MapData) -> String:
	var split := entry.find(": ")
	if split < 0:
		return _plainly(entry)
	var key := entry.left(split)
	var text := _plainly(entry.substr(split + 2))
	if id == &"places_present":
		return text.replace("this city neighborhood", "a city neighborhood") if key.begins_with("nb:") else "%s: %s" % [key, text]
	if id == &"well_formed":
		return _of_exception(key.trim_prefix("exception "), text, data) if key.begins_with("exception ") else "%s: %s" % [key, text]
	return text

static func _plainly(text: String) -> String:
	for words: String in PLAINLY:
		text = text.replace(words, PLAINLY[words])
	for pattern: String in PLAINLY_WITH_FIGURES:
		text = RegEx.create_from_string(pattern).sub(text, PLAINLY_WITH_FIGURES[pattern], true)
	return text

static func _entry(text: String, measured: Dictionary = {}) -> Dictionary:
	var words := RegEx.create_from_string("the anchor \\S+ \\((.+?)\\)").sub(text, "$1", true)
	var spot := RegEx.create_from_string("\\bat \\((-?\\d+), (-?\\d+)\\)")
	var first := spot.search(words)
	var at: Variant = null if first == null else [int(first.get_string(1)), int(first.get_string(2))]
	for found in spot.search_all(words):
		var square := MapPageData.square(Vector2(float(found.get_string(1)), float(found.get_string(2))))
		words = words.replace(found.get_string(), "past the edge of the map" if square == "" else "in square " + square)
	words = MapPageWords.in_owner_units(MapPageWords.told_apart(words, measured))
	return {"text": words.left(1).to_upper() + words.substr(1), "at": at}

# --- Exceptions for nothing ---

## `key` is "<check> / <entry>", as in the map file.
static func _of_exception(key: String, text: String, data: MapData) -> String:
	var check := StringName(key.get_slice(" / ", 0))
	var entry := key.substr(check.length() + 3)
	var out := "An exception listed under \"%s\" for %s: %s" % [MapChecks.TITLES.get(check, check), _thing(check, entry, data), text]
	for exception in data.exceptions if data != null else ([] as Array[Dictionary]):
		if exception["check"] == check and exception["entry"] == entry:
			return out + ". The reason it gave: " + exception["reason"]
	return out

## What an exception is for, by name. Its entry is a key of the check, and each check says what its keys are.
static func _thing(check: StringName, entry: String, data: MapData) -> String:
	if check == &"places_present":
		return _neighborhood(entry, data) if entry.begins_with("nb:") else entry
	if check in [&"reach", &"landmarks_dry"]:
		var kind := entry.get_slice(" ", 0)
		var called: String = {"anchor": "the place ", "area": "the outline of ", "road": "the road ", "ground": "the outline of ",
			"landmark": "the landmark "}.get(kind, "")
		var id := entry.substr(kind.length() + 1)
		if kind == "landmark" and id.ends_with(" roads"):
			return called + _name(kind, id.trim_suffix(" roads"), data) + ", how near it is to a road"
		return _quoted(entry) if called == "" else called + _name(kind, id, data)
	if entry in ["the Point", "the map"]:
		return entry
	if check == &"room" and entry == "downtown depth":
		return "how deep Downtown is"
	var list: String = LISTS.get(check, "")
	if check == &"bends" and entry.contains(", "):
		return "%s, where it bends near %s" % [_name(list, entry.get_slice(", ", 0), data), _name("anchor", entry.get_slice(", ", 1), data)]
	if check == &"slopes" and entry.ends_with(" cut"):
		return _name(list, entry.trim_suffix(" cut"), data) + ", how deep it is cut or filled"
	var by := ""
	if check == &"targets" and entry.contains(" by "):
		var kinds := PackedStringArray()
		for kind in entry.get_slice(" by ", 1).split(", "):
			kinds.append(MapRoadChecks.KIND_NAMES.get(StringName(kind), kind))
		by = " by any road" if kinds == PackedStringArray(["any"]) else " by %s only" % " and ".join(kinds)
		entry = entry.get_slice(" by ", 0)
	for joint: String in [" > ", " x "]:
		if entry.contains(joint):
			return "%s %s %s%s" % [_name(list, entry.get_slice(joint, 0), data), "to" if joint == " > " else "and",
				_name(list, entry.get_slice(joint, 1), data), by]
	return _name(list, entry, data)

static func _name(list: String, id: String, data: MapData) -> String:
	if data == null:
		return _quoted(id)
	if list == "anchor":
		return data.anchors[StringName(id)]["name"] if data.anchors.has(StringName(id)) else _quoted(id)
	for thing: Dictionary in {"road": data.roads, "link": data.links, "area": data.areas, "ground": data.grounds,
			"landmark": data.landmarks}.get(list, []):
		if thing["id"] == StringName(id):
			return thing["name"]
	return _quoted(id)

## An id that is not in the map file is most likely misspelled, so it is given as it stands there.
static func _quoted(id: String) -> String:
	return "\"%s\"" % id

static func _neighborhood(id: String, data: MapData) -> String:
	for area in data.areas if data != null else ([] as Array[Dictionary]):
		if area["members"].has(StringName(id)):
			return "a city neighborhood in " + area["name"]
	return "a city neighborhood"
