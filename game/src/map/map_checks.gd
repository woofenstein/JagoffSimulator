class_name MapChecks
extends RefCounted
## The checks that say whether the map file is sound. The checks themselves are in MapPlaceChecks, MapRoadChecks,
## MapGroundChecks and MapStreetChecks; here they are run, and what they find is set against the exceptions listed in the map file.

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
	&"landmarks_dry": "No landmark is in a river, no park or other ground runs into one, and no road runs too near a stadium",
	&"local_streets": "Every neighborhood and suburb is filled with streets where its ground can take them",
	&"roads_apart": "No two roads for cars lie on each other or run too near side by side",
	&"bends": "No parkway bends more sharply than a car can hold at its speed",
	&"landmarks_each": "Every neighborhood and suburb has a landmark, a park or a station, and every full neighborhood a landmark or a ground of its own",
	&"side_streets": "Every side street, path and flight of steps keeps the rules of the layer: its slope, the ground, the parkways, the water, the grounds and the landmarks, a way to a road, the roads by the water, and level joins",
}
## These look at the side streets, which the map has from round 3.
const FROM_ROUND_3: Array[StringName] = [&"local_streets"]
## These came with round 4, for the roads the owner found lying on each other, the bends a car could not hold and the
## landmarks asked for in every neighborhood; and the last for the side streets, which the map reads from a file since
## then.
const FROM_ROUND_4: Array[StringName] = [&"roads_apart", &"bends", &"landmarks_each", &"side_streets"]

## Said of an exception in `well_formed`.
const LIMIT_FOR_NOTHING := "it has a limit, and what is wrong there has no figure to hold to it, so take the limit out or correct its entry"

## Notes the first script error while it listens. Such an error ends the function it is in and not the check that
## called it, which goes on with nothing in its hands and may well find nothing wrong.
class Faults extends Logger:
	var first := ""

	func _log_error(_function: String, _file: String, _line: int, code: String, rationale: String, _editor_notify: bool, error_type: int,
			_backtraces: Array[ScriptBacktrace]) -> void:
		if error_type == ERROR_TYPE_SCRIPT and first == "":
			first = code if rationale == "" else rationale

## What does the looking, for each check but `well_formed`.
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
		&"landmarks_dry": MapGroundChecks.landmarks_dry,
		&"local_streets": MapStreetChecks.local_streets,
		&"roads_apart": MapRoadChecks.roads_apart,
		&"bends": MapRoadChecks.bends,
		&"landmarks_each": MapGroundChecks.landmarks_each,
		&"side_streets": MapStreetChecks.side_streets,
	}

## Whether the checks of a round look at the side streets, so that the map has to be built with them.
static func needs_streets(round_number: int) -> bool:
	return round_number >= 3

## The round from which a check is made: 1, but for those of FROM_ROUND_3 and FROM_ROUND_4.
static func first_round(id: StringName) -> int:
	return 4 if FROM_ROUND_4.has(id) else 3 if FROM_ROUND_3.has(id) else 1

## One result for each check: {id: StringName, state: "pass" | "fail" | "excepted" | "later", entries, notes:
## PackedStringArray, message: String}. An entry is "<key>: <what is wrong>", and an exception in the map file
## names an entry by its key. It says so when it is under an exception; one that is not makes the check fail.
## An exception for something with a figure holds only while the figure is no worse than its `limit`.
## A check that measures also has `figures`, one for each entry: {figure, unit, is_high}, or null for an entry without
## one. It is what the entry says, not rounded, and `is_high` when it is wrong for being too high.
## The notes are worth showing and never change the state. The message says what must hold and how it stands.
static func run(built: BuiltMap, round_number: int) -> Array[Dictionary]:
	var is_loaded := built.data.errors.is_empty()
	var found := {}    # check -> MapFindings
	var looks := makers()
	var faults := Faults.new()
	OS.add_logger(faults)
	for id: StringName in looks:
		if round_number < first_round(id):
			continue
		found[id] = MapFindings.new(built)
		if is_loaded:
			faults.first = ""
			looks[id].call(found[id])
			if faults.first != "":
				found[id].could_not_check("check", "it did not finish, as its script has an error: %s" % faults.first)
		else:
			found[id].could_not_check("map file", "it did not load, so there is nothing to check")
	OS.remove_logger(faults)
	var used := {}    # the places in `data.exceptions` of those that match something found -> what is wrong with it, or ""
	var results: Array[Dictionary] = []
	for id: StringName in TITLES:
		if found.has(id):
			results.append(_settle(id, found[id], used))
		elif first_round(id) > 1:
			results.append(_later(id))
	results.push_front(_well_formed(built, found, used))
	return results

## Sets what a check found against the exceptions. Those that match are noted in `used`, also where the
## finding does not take them.
static func _settle(id: StringName, found: MapFindings, used: Dictionary) -> Dictionary:
	var entries := PackedStringArray()
	var figures := []
	var excepted := 0
	for finding in found.list:
		var reason := ""
		var trouble := ""
		for i in found.built.data.exceptions.size():
			var exception := found.built.data.exceptions[i]
			if exception["check"] == id and exception["entry"] == finding["key"]:
				var is_limit_wrong: bool = exception.has("limit") and not finding.has("figure") and finding["takes"] != MapFindings.Takes.NONE
				used[i] = LIMIT_FOR_NOTHING if is_limit_wrong else ""
				var past := _past_limit(finding, exception)
				if reason == "" and past == "" and _takes(finding["takes"], exception["reason"]):
					reason = exception["reason"]
				elif trouble == "":
					trouble = past
		var entry := "%s: %s" % [finding["key"], finding["text"]]
		if reason != "":
			excepted += 1
			entry += ". Listed as an exception: %s" % reason
		elif trouble != "":
			entry += ". The exception listed for it " + trouble
		entries.append(entry)
		figures.append({"figure": finding["figure"], "unit": finding["unit"], "is_high": finding["worse"] == MapFindings.Worse.HIGHER} if finding.has("figure") else null)
	return _result(id, entries, excepted, found.notes, found.looked_at).merged({"figures": figures})

static func _takes(takes: MapFindings.Takes, reason: String) -> bool:
	match takes:
		MapFindings.Takes.ANY:
			return true
		MapFindings.Takes.ROOM:
			return RegEx.create_from_string("(?i)\\broom\\b").search(reason) != null
	return false

## Why an exception does not reach as far as a finding, to follow "The exception listed for it", or "" when it
## does. Nothing is said for a finding that takes no exception, as mending the limit would not help.
static func _past_limit(finding: Dictionary, exception: Dictionary) -> String:
	if finding["takes"] == MapFindings.Takes.NONE:
		return ""
	if not finding.has("figure"):
		return "has a limit, and there is no figure here to hold to it" if exception.has("limit") else ""
	var is_lower_worse: bool = finding["worse"] == MapFindings.Worse.LOWER
	var figure: float = finding["figure"]
	var shown := MapFindings.rounded(figure, finding["unit"], finding["worse"])
	if not exception.has("limit"):
		return "has no limit: write \"limit\": %s, %s %s, to accept this and nothing worse" % [
			_number(shown), "as a share" if finding["unit"] == MapFindings.GROUND else "in", finding["unit"]]
	var limit: float = exception["limit"]
	if figure < limit if is_lower_worse else figure > limit:
		return "holds to %s, and this is %s" % [_with_unit(limit, finding["unit"]), _with_unit(shown, finding["unit"])]
	return ""

static func _number(figure: float) -> String:
	return String.num(figure).trim_suffix(".0")

static func _with_unit(figure: float, unit: String) -> String:
	return "%s %s" % [_number(figure), "place" if figure == 1.0 and unit == "places" else unit]

static func _result(id: StringName, entries: PackedStringArray, excepted: int, notes: PackedStringArray, looked_at: String = "") -> Dictionary:
	var failing := entries.size() - excepted
	var parts := PackedStringArray()
	if failing > 0:
		parts.append("%d wrong" % failing)
	if excepted > 0:
		parts.append("%d listed as %s" % [excepted, "an exception" if excepted == 1 else "exceptions"])
	return {"id": id, "state": "fail" if failing > 0 else "excepted" if excepted > 0 else "pass", "entries": entries,
		"notes": notes, "message": TITLES[id] + ("" if looked_at == "" else " (%s)" % looked_at) + ("" if parts.is_empty() else ": " + ", ".join(parts))}

## The file's own faults, and the exceptions that are for nothing. None of these can be excepted. An exception for a
## check that was not made yet, or could not be, is not blamed.
static func _well_formed(built: BuiltMap, found: Dictionary, used: Dictionary) -> Dictionary:
	var entries := built.data.errors.duplicate()
	var said := {}
	for i in built.data.exceptions.size() if entries.is_empty() else 0:
		var check: StringName = built.data.exceptions[i]["check"]
		var key := "exception %s / %s" % [check, built.data.exceptions[i]["entry"]]
		var fault: String = used.get(i, "it matches nothing that is wrong now, so take it out or correct its entry")
		if fault == "" or said.has(key) or (not found[check].was_made if found.has(check) else first_round(check) > 1):
			continue
		said[key] = true
		if not TITLES.has(check):
			entries.append("%s: there is no check called %s" % [key, check])
		else:
			entries.append("%s: %s" % [key, fault])
	return _result(&"well_formed", entries, 0, PackedStringArray())

static func _later(id: StringName) -> Dictionary:
	return {"id": id, "state": "later", "entries": PackedStringArray(), "notes": PackedStringArray(),
		"message": TITLES[id] + ": checked from round %d" % first_round(id)}

static func _build_time(found: MapFindings) -> void:
	if found.built.build_seconds > LONGEST_BUILD_S:
		found.add_measured("build", "building the map took %.0f s, and may take %.0f s" % [found.built.build_seconds, LONGEST_BUILD_S],
			found.built.build_seconds, "s")
