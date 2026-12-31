extends SceneTree
## The map's command line, run by tools/map.sh:
##   check    says of every check whether the map passes it
##   fit      finds the city factor that gives the drive to Highland Park its time; changes no file
##   report   prints what there is to measure on the map
##   draw     writes the page for the owner to look at and mark up, and says what the checks found
##   lay      lays the side streets anew and writes them to the file that every other command reads them from

const USAGE := "usage: bash tools/map.sh check|fit|report|draw|lay [--dir <map folder, from the top of the repository>] [--round N]
       draw also takes [--out <file, from the top of the repository>], and writes docs/map/round-NN/map.html without it"

## The report marks a pass with less room than this between the two roads.
const PASS_ROOM_M := 5.0
## How the `source` of a landmark begins that is a plain stand-in: nothing places a real one of its area.
const STANDS_IN := "hand: stands in for "
## The report marks a level crossing where the trail and the road are more than this apart in height: a rider would
## meet a ledge there.
const LEVEL_STEP_M := 0.5

const MONTHS: Array[String] = ["January", "February", "March", "April", "May", "June", "July", "August", "September", "October",
	"November", "December"]

## Stays 1 until a command is through, as a script error does not stop the engine.
var _exit_code := 1

func _initialize() -> void:
	_run(OS.get_cmdline_user_args())
	quit(_exit_code)

func _run(args: PackedStringArray) -> void:
	var dir := "res://data/map"
	var round_number := 1
	var out := ""
	var command := args[0] if args.size() > 0 else ""
	var is_known := command in ["check", "fit", "report", "draw", "lay"] and args.size() % 2 == 1
	for i in range(1, args.size() - 1, 2):
		if args[i] == "--dir":
			dir = args[i + 1]
		elif args[i] == "--round" and args[i + 1].is_valid_int() and int(args[i + 1]) >= 0:
			round_number = int(args[i + 1])
		elif args[i] == "--out" and command == "draw" and args[i + 1] != "":
			out = args[i + 1]
		else:
			is_known = false
	if not is_known:
		print(USAGE)
		return
	dir = _from_top(dir)
	if not DirAccess.dir_exists_absolute(dir):
		print("There is no folder %s" % dir)
		return
	match command:
		"check":
			_check(dir, round_number)
		"fit":
			_fit(dir)
		"report":
			_report(dir)
		"draw":
			_draw(dir, round_number, _from_top("docs/map/round-%02d/map.html" % round_number if out == "" else out))
		"lay":
			_lay(dir)

## A path given from the top of the repository, in full.
func _from_top(path: String) -> String:
	return path if path.is_absolute_path() else ProjectSettings.globalize_path("res://").path_join("..").simplify_path().path_join(path)

func _check(dir: String, round_number: int) -> void:
	var built := MapBuild.build(dir, true, MapChecks.needs_streets(round_number))
	# A file of side streets that is missing or out of date stops no other check: the checks that need the streets
	# fail and say why.
	var counts := {}
	for result in MapChecks.run(built, round_number):
		counts[result["state"]] = counts.get(result["state"], 0) + 1
		print("%-9s%-16s%s" % [result["state"].to_upper() if result["state"] == "fail" else result["state"], result["id"], result["message"]])
		for entry: String in result["entries"]:
			print("           - ", entry)
		for note: String in result["notes"]:
			print("           note: ", note)
	print("%d pass, %d fail, %d excepted, %d later. The map took %.1f s to build." % [
		counts.get("pass", 0), counts.get("fail", 0), counts.get("excepted", 0), counts.get("later", 0), built.build_seconds])
	_exit_code = 1 if counts.has("fail") else 0

## Whether a map that was built with its side streets has them. Says why not otherwise, after `before`: a command
## that needs them does not go on without them, or with old ones.
func _has_its_streets(built: BuiltMap, before: String = "") -> bool:
	if built.streets_fault != "":
		print(before + built.streets_fault)
	return built.streets_fault == ""

## Whether the map file loaded. Says what is wrong with it otherwise.
func _is_loaded(data: MapData) -> bool:
	if not data.errors.is_empty():
		print("The map file did not load:")
		for error in data.errors:
			print("  - ", error)
	return data.errors.is_empty()

# --- lay ---

func _lay(dir: String) -> void:
	var built := MapBuild.build(dir, true, true, true)
	if not _is_loaded(built.data):
		return
	var path := dir.path_join(MapStreetFile.NAME)
	if built.streets.made_from == "":
		print("The side streets were laid but not written: what they are laid from could not all be read.")
		return
	var fault := MapStreetFile.save(built.streets, path)
	if fault != "":
		print("The side streets were laid but not written: ", fault)
		return
	var kinds := {}
	for street in built.streets.streets:
		kinds[street.kind] = kinds.get(street.kind, 0) + 1
	print("Wrote %s, %.2f MB: %d side streets and drives, %d paths, %d flights of steps, %d joins. The map took %.1f s to build and lay." % [
		path, FileAccess.get_file_as_bytes(path).size() / 1000000.0, kinds.get(&"local", 0), kinds.get(&"path", 0), kinds.get(&"steps", 0),
		built.streets.joins.size(), built.build_seconds])
	_exit_code = 0

# --- fit ---

func _fit(dir: String) -> void:
	var now := MapBuild.build(dir, false)
	if not _is_loaded(now.data):
		return
	var index := now.data.targets.find_custom(func(target: Dictionary) -> bool: return target.has("about_s"))
	if index < 0:
		print("No target has an about_s, so there is no drive to fit the city to")
		return
	var target := now.data.targets[index]
	var current: float = now.data.condense["city_factor"]
	print("%s, at the city factor %.3f of the map file: %s" % [_drive(now, target), current, _time(now, target)])
	var fit := MapFit.make(func(factor: float) -> float:
		now.data.condense["city_factor"] = factor
		return MapBuild.build_from(now.data, now.ref, false).roads.drive_time(target["from"], target["to"], target["kinds"]))
	var is_all_found := true
	for wanted: float in [target["about_s"], target["max_s"]] if target.has("max_s") else [target["about_s"]]:
		var found := fit.factor_for(wanted)
		is_all_found = is_all_found and found.has("factor")
		print("  %.0f s: %s" % [wanted, "city factor %.3f" % found["factor"] if found.has("factor") else "no factor can be given, as " + found["why"]])
	if not is_all_found:
		print("  tried: ", ", ".join(range(fit.factors.size()).map(func(i: int) -> String:
			return "%.2f %s" % [fit.factors[i], _seconds(fit.seconds[i])])))
	if now.data.targets.size() > 1:
		print("The other targets at the city factor %.3f:" % current)
	for i in now.data.targets.size():
		if i != index:
			print("  %s: %s, asked %s" % [_drive(now, now.data.targets[i]), _time(now, now.data.targets[i]), MapRoadChecks.time_asked(now.data.targets[i])])
	_exit_code = 0

# --- report ---

func _report(dir: String) -> void:
	var built := MapBuild.build(dir, true, true)
	if not _is_loaded(built.data) or not _has_its_streets(built):
		return
	var roads := built.roads
	var words := MapFindings.new(built)
	print("The map took %.1f s to build." % built.build_seconds)
	var things := MapPlaceChecks.farthest(built)
	things.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["far_m"] > b["far_m"])
	print("\nReach")
	print("  the farthest thing from the Point is %s, %.0f m off %s" % [things[0]["name"], things[0]["far_m"], MapFindings.spot(things[0]["at"])] \
		if not things.is_empty() else "  there is nothing on the map")

	print("\nRoads by kind")
	var lengths := roads.length_by_kind()
	for kind: StringName in lengths:
		var of_kind := roads.roads.filter(func(road: MapRoads.Road) -> bool: return road.kind == kind)
		if of_kind.is_empty():
			print("  %-10s none" % kind)
			continue
		var steepest := {"pct": -1.0}
		var tightest := {"radius_m": INF}
		for road: MapRoads.Road in of_kind:
			var slope := roads.steepest(road.id)
			if slope["pct"] > steepest["pct"]:
				steepest = slope.merged({"road": road.id})
			var curve := roads.tightest_bend(road.id)
			if curve["radius_m"] < tightest["radius_m"]:
				tightest = curve.merged({"road": road.id})
		print("  %-10s %6.2f km, steepest %.1f %% (%s %s), tightest curve %s" % [kind, lengths[kind] / 1000.0, steepest["pct"],
			words.road_name(steepest["road"]), MapFindings.spot(steepest["at"]), "none" if tightest["radius_m"] == INF \
				else "%.0f m radius (%s %s)" % [tightest["radius_m"], words.road_name(tightest["road"]), MapFindings.spot(tightest["at"])]])

	print("\nDeepest cut or fill of each road, and by the water")
	for road in roads.roads:
		print("  %-28s %-32s by the water %s" % [words.road_name(road.id), _depth(roads.deepest_cut(road.id)), _depth(roads.deepest_by_water(road.id))])

	print("\nPasses: which road the file means to go over the other, how high each is there, and the room between them")
	var marked := 0
	for found in roads.passes():
		var line := pass_line(found, words)
		marked += int(line.contains("<-"))
		print("  ", line)
	print("  %d of %d have less than %.0f m of room or are the wrong way up. No check fails for it yet." % [marked, roads.passes().size(), PASS_ROOM_M])

	print("\nLevel crossings: where a trail crosses a road with nothing declared, and how high each is there")
	var stepped := 0
	for found in roads.level_crossings():
		var line := level_line(found, words)
		stepped += int(line.contains("<-"))
		print("  ", line)
	print("  %d of %d have a step of more than %.1f m: declare a join there, or give the trail a height. No check fails for it." % [
		stepped, roads.level_crossings().size(), LEVEL_STEP_M])

	print("\nDrives: cruising, and the least possible time (the same way at top speed)")
	for target in built.data.targets:
		var least := roads.route_length(target["from"], target["to"], target["kinds"]) / MapRoads.TOP_SPEED
		print("  %s: cruising %s, least %s, asked %s" % [_drive(built, target), _time(built, target), _seconds(least), MapRoadChecks.time_asked(target)])

	for line in landmark_lines(built):
		print(line)
	_report_streets(built)
	_exit_code = 0

## The landmarks in words: how many of each kind, the most first, and the stand-ins, each with the area it is for. Then
## the grounds that have a name, with their kind and how large they are in the game.
static func landmark_lines(built: BuiltMap) -> PackedStringArray:
	var out := PackedStringArray(["", "Landmarks: %d" % built.data.landmarks.size()])
	var kinds := {}    # a kind in words -> how many there are
	var stand_ins := PackedStringArray()
	for landmark in built.data.landmarks:
		var kind := String(landmark["kind"]).replace("_", " ")
		kinds[kind] = kinds.get(kind, 0) + 1
		if landmark["source"].begins_with(STANDS_IN):
			var at: Vector2 = built.landmarks_game[landmark["id"]]
			var its := built.data.areas.filter(func(area: Dictionary) -> bool:
				return built.areas_game[area["id"]].any(func(ring: PackedVector2Array) -> bool: return MapGeo.point_in_polygon(at, ring)))
			stand_ins.append("    %s: %s" % [its[0]["name"] if not its.is_empty() else "in no area", landmark["name"]])
	if not kinds.is_empty():
		var in_order := kinds.keys()
		in_order.sort_custom(func(a: String, b: String) -> bool: return kinds[a] > kinds[b] or kinds[a] == kinds[b] and a < b)
		out.append("  by kind: %s" % ", ".join(in_order.map(func(kind: String) -> String: return "%s %d" % [kind, kinds[kind]])))
	if not stand_ins.is_empty():
		stand_ins.sort()
		out.append("  %d are plain stand-ins, each for a landmark of the area it stands in:" % stand_ins.size())
		out.append_array(stand_ins)
	var named := built.data.grounds.filter(func(ground: Dictionary) -> bool: return ground["name"] != "")
	out.append_array(["", "Grounds with a name: %d" % named.size()])
	for ground in named:
		out.append("  %s: %s, %.1f ha" % [ground["name"], ground["kind"], _hectares(built.grounds_game[ground["id"]])])
	return out

static func _hectares(ring: PackedVector2Array) -> float:
	var twice := 0.0
	for i in ring.size():
		twice += (ring[i] - ring[0]).cross(ring[(i + 1) % ring.size()] - ring[0])
	return absf(twice) / 2.0 / 10000.0

func _report_streets(built: BuiltMap) -> void:
	var layer := built.streets
	var area_ids := {}
	for area in built.data.areas:
		area_ids[area["id"]] = true
	var count := 0
	var metres := 0.0
	var pins := {}    # the id of each pin that has a street of its own -> true
	for street in layer.streets:
		if street.kind == &"local" and street.area != &"":    # and no drive of a park
			count += 1
			metres += MapGeo.polyline_length(street.line)
			if street.name != "":
				pins[street.id] = true
	print("\nSide streets: %d, %.1f km together. With the drives, paths and steps they have %d joins" % [count, metres / 1000.0, layer.joins.size()])
	print("  The fill is the share of an area's usable ground that lies within %.0f m of a road or a street. Usable is what is dry, in no" % MapStreets.FILL_NEAR_M)
	print("  park or other ground and under no landmark, and climbs no more than %.0f %%; in a suburb, only within %.0f m of its roads." % [
		MapStreets.FILL_PCT, MapStreets.SUBURB_REACH_M])
	var filling := MapStreets.Filling.new(built)
	for area in built.data.areas:
		print("  ", area_line(area, layer, filling.fill_of(area)))

	for entry in layer.changed:
		pins.erase(entry["id"])
	print("\nStreets pinned by name: %d are laid whole, where the reference table has them" % pins.size())
	var groups := pin_groups(layer, built.data, built.ref.pins())
	var titles: Array[String] = ["laid with a change", "laid as one street with another of the same name", "left out"]
	for i in titles.size():
		print("  %d %s%s" % [groups[i].size(), titles[i], ":" if groups[i].size() > 0 else ""])
		for line in groups[i]:
			print("    ", line)
	for line in steps_lines(layer, built.data) + park_lines(built):
		print(line)

## The city steps in words: how many flights each area has, with those the map file asks for when it has fewer, and the
## flights of the reference table that are not laid.
static func steps_lines(layer: MapStreets, data: MapData) -> PackedStringArray:
	var from_table := {}    # an area -> how many it has
	var made := {}
	for street in layer.streets:
		if street.kind == &"steps":
			var counts := from_table if String(street.id).begins_with("pin:") else made
			counts[street.area] = counts.get(street.area, 0) + 1
	var out := PackedStringArray(["", "City steps: %s of the reference table, and %d made" % [
		MapFindings.count(from_table.values().reduce(func(sum: int, one: int) -> int: return sum + one, 0), "flight"),
		made.values().reduce(func(sum: int, one: int) -> int: return sum + one, 0)]])
	var names := {}
	for area in data.areas:
		names[area["id"]] = area["name"]
		var asked: int = area["streets"].get("steps", 0)
		var has: int = from_table.get(area["id"], 0) + made.get(area["id"], 0)
		if has > 0 or asked > 0:
			out.append("  %s: %d of the table, %d made%s" % [area["name"], from_table.get(area["id"], 0), made.get(area["id"], 0),
				" <- %d ASKED FOR" % asked if has < asked else ""])
	var not_laid := PackedStringArray()
	for entry in layer.left_out:
		if entry["what"] == &"steps":
			# Two flights of one name in one area say what each lies by.
			not_laid.append("    %s, %s%s: %s" % [entry["name"], names[entry["area"]], " (%s)" % entry["by"] if entry.get("by", "") != "" else "", entry["why"]])
	not_laid.sort()
	out.append("  %d of the table left out%s" % [not_laid.size(), ":" if not_laid.size() > 0 else ""])
	out.append_array(not_laid)
	return out

## The parks that have paths or drives, in words, and what became of the drives.
static func park_lines(built: BuiltMap) -> PackedStringArray:
	var out := PackedStringArray(["", "Paths and drives of the parks:"])
	for ground in built.data.grounds:
		if not ground.has("paths_m"):
			continue
		var has := MapFootWays.of_park(built, ground["id"])
		out.append("  %s: %.0f m of paths in %s, which meet roads, streets and drives in %s and end free %s; %.0f m of drives" % [ground["name"], has["paths_m"],
			MapFindings.count(has["pieces"], "piece"), MapFindings.count(has["meetings"], "place"), MapFindings.count(has["free_ends"], "time"), has["drives_m"]])
	for entry in built.streets.changed:
		if entry.get("ground", &"") != &"":
			out.append("    %s: %s%s" % [entry["name"], "in part: " if entry["is_part"] else "", entry["what"]])
	for entry in built.streets.left_out:
		if entry["what"] == &"drive":
			out.append("    %s: left out: %s" % [entry["name"], entry["why"]])
	return out

## One area of the map file and its side streets, in words. `fill` is what MapStreets.Filling gives for it. A mark
## follows when that is too little.
static func area_line(area: Dictionary, layer: MapStreets, fill: Dictionary) -> String:
	var count := 0
	var metres := 0.0
	for street in layer.streets:
		if street.area == area["id"] and street.kind == &"local":
			count += 1
			metres += MapGeo.polyline_length(street.line)
	var least := MapStreetChecks.least_of(area)
	return "%s: %s, %.0f m, fill %.2f%s" % [area["name"], MapFindings.count(count, "street"), metres,
		MapFindings.rounded(fill["share"], MapFindings.GROUND, MapFindings.Worse.LOWER),
		", as it has no usable ground" if fill["places"] == 0 else " <- UNDER %.2f" % least if fill["share"] < least else ""]

## The pins that are not laid as the reference table has them, in words and in order of their names: those laid with a
## change, those laid as one street with another, and those left out. `pins` are those of the table: where two in one
## area share a name, each says which of the area's own neighborhoods it lies in.
static func pin_groups(layer: MapStreets, data: MapData, pins: Array[Dictionary]) -> Array[PackedStringArray]:
	var area_names := {}
	var area_with := {}    # a place of the table -> the id of the area it is in
	for area in data.areas:
		area_names[area["id"]] = area["name"]
		for member: StringName in area["members"]:
			area_with[member] = area["id"]
	var namesakes := {}    # [an area's id, a street's name] -> the pins it has of that name
	for pin in pins:
		if pin["kind"] == &"street" and area_with.has(pin["of"]):
			var key := [area_with[pin["of"]], pin["name"]]
			namesakes[key] = namesakes.get(key, []) + [pin]
	var labels := {}    # the id of a pin that shares its name -> what tells it apart
	for key: Array in namesakes:
		if namesakes[key].size() > 1:
			for pin: Dictionary in namesakes[key]:
				labels[pin["id"]] = " (%s)" % String(pin["of"]).get_slice(":", 1)
	var area_of := {}    # the id of a pin that has a street -> its area
	for street in layer.streets:
		area_of[street.id] = street.area
	var out: Array[PackedStringArray] = [PackedStringArray(), PackedStringArray(), PackedStringArray()]
	for entry in layer.changed:
		if entry.get("ground", &"") != &"":
			continue    # a drive of a park: see park_lines()
		var pin := "%s, %s%s: " % [entry["name"], area_names[entry["area"]], labels.get(entry["id"], "")]
		if entry.has("street"):
			var with: StringName = area_of[entry["street"]]
			out[1].append(pin + "laid as one street with its %s" % ("other part there" if with == entry["area"] else "part in " + area_names[with]))
		else:
			out[0].append(pin + ("in part: " if entry["is_part"] else "") + entry["what"])
	for entry in layer.left_out:
		if entry["what"] == &"pin":
			out[2].append("%s, %s%s: %s" % [entry["name"], area_names[entry["area"]], labels.get(entry["id"], ""), entry["why"]])
	for group in out:
		group.sort()
	return out

## One of MapRoads.passes(), in words. A mark follows when there is too little room, or the wrong road is higher.
static func pass_line(found: Dictionary, words: MapFindings) -> String:
	var over := words.road_name(found["over"])
	var under := words.road_name(found["under"])
	if found["at"] == null:
		return "%s over %s: they never come near each other" % [over, under]
	var room := snappedf(found["over_m"] - found["under_m"], 0.1) + 0.0    # so that none is -0.0
	return "%s at %.1f m over %s at %.1f m: %.1f m of room %s%s%s%s" % [over, found["over_m"], under, found["under_m"], room,
		MapFindings.spot(found["at"]), "" if found["is_touching"] else ", where they are nearest, as they never cross",
		MapFindings.of_several("the least", found["places"]),
		" <- THE WRONG WAY UP" if room < 0.0 else " <- LESS THAN %.0f m" % PASS_ROOM_M if room < PASS_ROOM_M else ""]

## One of MapRoads.level_crossings(), in words. A mark follows when the step is over LEVEL_STEP_M.
static func level_line(found: Dictionary, words: MapFindings) -> String:
	var step := snappedf(absf(found["trail_m"] - found["road_m"]), 0.1)
	return "%s at %.1f m and %s at %.1f m: a step of %.1f m %s%s" % [words.road_name(found["trail"]), found["trail_m"],
		words.road_name(found["road"]), found["road_m"], step, MapFindings.spot(found["at"]),
		" <- MORE THAN %.1f m" % LEVEL_STEP_M if step > LEVEL_STEP_M else ""]

func _depth(deepest: Dictionary) -> String:
	if deepest["depth_m"] < 0.05:
		return "none"
	return "%.1f m %s %s" % [deepest["depth_m"], "fill" if deepest["is_fill"] else "cut", MapFindings.spot(deepest["at"])]

# --- draw ---

func _draw(dir: String, round_number: int, path: String) -> void:
	var built := MapBuild.build(dir, true, MapChecks.needs_streets(round_number))
	if not _is_loaded(built.data) or not _has_its_streets(built):
		return
	var fault := MapDrawing.fault_of(built)
	if fault != "":
		print("No page was written. ", fault)
		return
	var results := MapChecks.run(built, round_number)
	var started := Time.get_ticks_msec()
	var today := Time.get_date_dict_from_system()
	var date := "%s %d, %d" % [MONTHS[today["month"] - 1], today["day"], today["year"]]
	var error := MapDrawing.write_html(built, results, path, round_number, date)
	if error != OK:
		print("The page could not be written to %s: %s" % [path, error_string(error)])
		return
	print("Wrote %s, %.2f MB. The map took %.1f s to build and the page %.1f s to write." % [
		path, FileAccess.get_file_as_bytes(path).size() / 1000000.0, built.build_seconds, (Time.get_ticks_msec() - started) / 1000.0])
	var failed := results.filter(func(result: Dictionary) -> bool: return result["state"] == "fail").size()
	print("The page lists what %d failed %s found." % [failed, "check" if failed == 1 else "checks"] if failed > 0 else "No check failed.")
	_exit_code = 0

# --- Words ---

func _drive(built: BuiltMap, target: Dictionary) -> String:
	var words := MapFindings.new(built)
	return "%s to %s%s" % [words.anchor_name(target["from"]), words.anchor_name(target["to"]), MapRoadChecks.by_kinds(target["kinds"])]

func _time(built: BuiltMap, target: Dictionary) -> String:
	return _seconds(built.roads.drive_time(target["from"], target["to"], target["kinds"]))

func _seconds(seconds: float) -> String:
	return "%.1f s" % seconds if is_finite(seconds) else "no route"
