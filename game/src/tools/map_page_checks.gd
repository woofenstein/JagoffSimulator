class_name MapPageChecks
extends RefCounted
## What MapChecks found, put into words for someone who has never seen the map file: without the keys and
## ids, with places as squares of the grid, and in the reader's own units.

const EXCEPTED := ". Listed as an exception: "

## What the check of crossings says to the builder -> what it means on the map.
const CROSSINGS: Dictionary = {
	", and the file does not say how: declare a join or a pass": ", and the map file does not say whether they join or one passes over the other",
	": split it in two there, and join the two": ", and the map file does not say whether it joins there or passes over itself",
	" are declared joined, and never meet off a bridge or tunnel": " should join, but they never meet off a bridge or tunnel",
}

## {wrong, accepted: Array of {title, entries}, notes: Array of entries, passed, later: Array of titles}. An
## entry is {text, at: [x, y] or null}, and an accepted one has its `reason` too.
static func in_words(checks: Array[Dictionary]) -> Dictionary:
	var out := {"wrong": [], "accepted": [], "notes": [], "passed": [], "later": []}
	for check in checks:
		var title: String = MapChecks.TITLES.get(check["id"], check["message"])
		var wrong := []
		var accepted := []
		for entry: String in check["entries"]:
			var split := entry.find(EXCEPTED)
			if split < 0:
				wrong.append(_entry(_without_key(check["id"], entry)))
			else:
				accepted.append(_entry(_without_key(check["id"], entry.left(split))).merged({"reason": MapPageWords.in_owner_units(entry.substr(split + EXCEPTED.length()))}))
		if not wrong.is_empty():
			out["wrong"].append({"title": title, "entries": wrong})
		if not accepted.is_empty():
			out["accepted"].append({"title": title, "entries": accepted})
		for note: String in check["notes"]:
			out["notes"].append(_entry(_without_key(check["id"], note)))
		if check["state"] == "pass":
			out["passed"].append(title)
		elif check["state"] == "later":
			out["later"].append(title)
	return out

## An entry begins with its key, which is for the map file's exceptions. The few that say too little without it
## get other words in its place. A neighborhood that is in no area has a name in the reference table only, and
## none from there is shown.
static func _without_key(id: StringName, entry: String) -> String:
	var split := entry.find(": ")
	if split < 0:
		return entry
	var key := entry.left(split)
	var text := entry.substr(split + 2)
	if id == &"places_present":
		return text.replace("this city neighborhood", "a city neighborhood") if key.begins_with("nb:") else entry
	if id == &"well_formed":
		if not key.begins_with("exception "):
			return entry
		var check := StringName(key.trim_prefix("exception ").get_slice(" / ", 0))
		return "An exception listed under \"%s\": %s" % [MapChecks.TITLES.get(check, check), text]
	if id == &"crossings":
		for words: String in CROSSINGS:
			text = text.replace(words, CROSSINGS[words])
	return text

static func _entry(text: String) -> Dictionary:
	var words := RegEx.create_from_string("the anchor \\S+ \\((.+?)\\)").sub(text, "$1", true)
	var spot := RegEx.create_from_string("\\bat \\((-?\\d+), (-?\\d+)\\)")
	var first := spot.search(words)
	var at: Variant = null if first == null else [int(first.get_string(1)), int(first.get_string(2))]
	for found in spot.search_all(words):
		var square := MapPageData.square(Vector2(float(found.get_string(1)), float(found.get_string(2))))
		words = words.replace(found.get_string(), "past the edge of the map" if square == "" else "in square " + square)
	words = MapPageWords.in_owner_units(words)
	return {"text": words.left(1).to_upper() + words.substr(1), "at": at}
