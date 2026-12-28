class_name MapChecks
extends RefCounted
## The checks that say whether the map file is sound. The checks themselves are in MapPlaceChecks and
## MapRoadChecks; here they are run, and what they find is set against the exceptions listed in the map file.

const LONGEST_BUILD_S := 120.0

## Every check, in the order given, with what must hold.
const TITLES: Dictionary = {
	&"well_formed": "The map file has no missing, misspelled or unused entry",
	&"places_present": "Every place the map must hold is there, and each city neighborhood is in one area",
	&"links_present": "Every bridge, tunnel and incline on the list is there and leads somewhere at both ends",
	&"reachable": "Every area can be reached by road from Downtown",
	&"slopes": "No road is too steep, or cut or filled too deep, and roads that join are level with each other",
	&"targets": "Every drive takes the time it should",
	&"reach": "Nothing is too far from the Point",
	&"river_floor": "No river in the city is too narrow",
	&"bearings": "Every place lies in its real direction from the Point",
	&"touching": "Places that touch in reality touch on the map",
	&"no_folds": "The ground is not folded over anywhere",
	&"room": "Every full neighborhood has a long enough main street, and Downtown is deep enough",
	&"crossings": "Wherever two roads meet, the file says how",
	&"build_time": "The map is built quickly enough",
	&"dry": "No road runs in a river, but for its bridges and tunnels",
	&"local_streets": "Local streets",
	&"landmarks_dry": "No landmark is in a river",
}
## These have nothing to look at until round 2.
const FROM_ROUND_2: Array[StringName] = [&"local_streets", &"landmarks_dry"]

## What does the looking, for each check but `well_formed` and those of round 2.
static func makers() -> Dictionary:
	return {
		&"places_present": MapPlaceChecks.places_present,
		&"links_present": MapRoadChecks.links_present,
		&"reachable": MapRoadChecks.reachable,
		&"slopes": MapRoadChecks.slopes,
		&"targets": MapRoadChecks.targets,
		&"reach": MapPlaceChecks.reach,
		&"river_floor": MapPlaceChecks.river_floor,
		&"bearings": MapPlaceChecks.bearings,
		&"touching": MapPlaceChecks.touching,
		&"no_folds": MapPlaceChecks.no_folds,
		&"room": MapPlaceChecks.room,
		&"crossings": MapRoadChecks.crossings,
		&"build_time": _build_time,
		&"dry": MapRoadChecks.dry,
	}

## One result for each check: {id: StringName, state: "pass" | "fail" | "excepted" | "later", entries, notes:
## PackedStringArray, message: String}. An entry is "<key>: <what is wrong>", and an exception in the map file
## names an entry by its key. It says so when it is under an exception; one that is not makes the check fail.
## The notes are worth showing and never change the state. The message says what must hold and how it stands.
static func run(built: BuiltMap, round_number: int) -> Array[Dictionary]:
	var is_loaded := built.data.errors.is_empty()
	var found := {}    # check -> MapFindings
	var looks := makers()
	for id: StringName in looks:
		found[id] = MapFindings.new(built)
		if is_loaded:
			looks[id].call(found[id])
		else:
			found[id].could_not_check("map file", "it did not load, so there is nothing to check")
	var used := {}    # the places in `data.exceptions` of those that match something found
	var results: Array[Dictionary] = []
	for id: StringName in TITLES:
		if found.has(id):
			results.append(_settle(id, found[id], used))
		elif FROM_ROUND_2.has(id):
			results.append(_not_written(id, round_number))
	results.push_front(_well_formed(built, found, used))
	return results

## Sets what a check found against the exceptions. Those that match are noted in `used`, also where the
## finding does not take them.
static func _settle(id: StringName, found: MapFindings, used: Dictionary) -> Dictionary:
	var entries := PackedStringArray()
	var excepted := 0
	for finding in found.list:
		var reason := ""
		for i in found.built.data.exceptions.size():
			var exception := found.built.data.exceptions[i]
			if exception["check"] == id and exception["entry"] == finding["key"]:
				used[i] = true
				if reason == "" and _takes(finding["takes"], exception["reason"]):
					reason = exception["reason"]
		var entry := "%s: %s" % [finding["key"], finding["text"]]
		if reason != "":
			excepted += 1
			entry += ". Listed as an exception: %s" % reason
		entries.append(entry)
	return _result(id, entries, excepted, found.notes)

static func _takes(takes: MapFindings.Takes, reason: String) -> bool:
	match takes:
		MapFindings.Takes.ANY:
			return true
		MapFindings.Takes.ROOM:
			return RegEx.create_from_string("(?i)\\broom\\b").search(reason) != null
	return false

static func _result(id: StringName, entries: PackedStringArray, excepted: int, notes: PackedStringArray) -> Dictionary:
	var failing := entries.size() - excepted
	var parts := PackedStringArray()
	if failing > 0:
		parts.append("%d wrong" % failing)
	if excepted > 0:
		parts.append("%d listed as %s" % [excepted, "an exception" if excepted == 1 else "exceptions"])
	return {"id": id, "state": "fail" if failing > 0 else "excepted" if excepted > 0 else "pass", "entries": entries,
		"notes": notes, "message": TITLES[id] + ("" if parts.is_empty() else ": " + ", ".join(parts))}

## The file's own faults, and the exceptions that are for nothing. None of these can be excepted.
static func _well_formed(built: BuiltMap, found: Dictionary, used: Dictionary) -> Dictionary:
	var entries := built.data.errors.duplicate()
	var said := {}
	for i in built.data.exceptions.size() if entries.is_empty() else 0:
		var check: StringName = built.data.exceptions[i]["check"]
		var key := "exception %s / %s" % [check, built.data.exceptions[i]["entry"]]
		if used.has(i) or said.has(key) or (found.has(check) and not found[check].was_made):
			continue
		said[key] = true
		if not TITLES.has(check):
			entries.append("%s: there is no check called %s" % [key, check])
		else:
			entries.append("%s: it matches nothing that is wrong now, so take it out or correct its entry" % key)
	return _result(&"well_formed", entries, 0, PackedStringArray())

static func _not_written(id: StringName, round_number: int) -> Dictionary:
	if round_number > 1:
		return _result(id, PackedStringArray(["check: it is due from round 2, and is not written yet"]), 0, PackedStringArray())
	return {"id": id, "state": "later", "entries": PackedStringArray(), "notes": PackedStringArray(),
		"message": TITLES[id] + ": checked from round 2"}

static func _build_time(found: MapFindings) -> void:
	if found.built.build_seconds > LONGEST_BUILD_S:
		found.add("build", "building the map took %.0f s, and may take %.0f s" % [found.built.build_seconds, LONGEST_BUILD_S])
