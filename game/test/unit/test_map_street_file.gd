extends GutTest
## The file of the side streets: what MapStreetFile writes is read back as the same layer, the real map's file is
## the layer that laying it anew gives, and a file that is missing, broken or out of date gives no streets and says so.

const DIR := "res://data/map"
const COPY := "user://map_street_file_test"
## The side streets, with their drives, paths and steps, may take this long to lay. Only `tools/map.sh lay` and this
## script lay them now, and nothing waits for it as a build of the map did when the limit was 30 s. It takes about
## 26 s, and the limit is there to catch a laying that runs away, beside another running Godot too.
const LAYER_SECONDS := 60.0
## Reading them from the file may take this long.
const READ_SECONDS := 2.0

var _laid: BuiltMap    # the real map with its side streets laid anew
var _read: BuiltMap    # the same with them read from the file

func before_all() -> void:
	_laid = MapBuild.build(DIR, true, true, true)
	_read = MapBuild.build(DIR, true, true)

func after_all() -> void:
	_remove(COPY)

func _remove(dir: String) -> void:
	if not DirAccess.dir_exists_absolute(dir):
		return
	for sub in DirAccess.get_directories_at(dir):
		_remove(dir + "/" + sub)
	for file in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir + "/" + file)
	DirAccess.remove_absolute(dir)

## A copy of the real map's folder, with its reference and its file of side streets. `changes` maps the name of a
## file, from that folder, to what gets its text and gives the text it is to have; one that gives "" leaves the
## file out.
func _copy(changes: Dictionary = {}) -> String:
	_remove(COPY)
	for sub: String in ["", "reference/"]:
		DirAccess.make_dir_recursive_absolute(COPY + "/" + sub)
		for name in DirAccess.get_files_at(DIR + "/" + sub):
			var bytes := FileAccess.get_file_as_bytes(DIR + "/" + sub + name)
			if changes.has(sub + name):
				var change: Callable = changes[sub + name]
				var text: String = change.call(bytes.get_string_from_utf8())
				if text == "":
					continue
				assert_ne(text, bytes.get_string_from_utf8(), "%s is changed" % name)
				bytes = text.to_utf8_buffer()
			var out := FileAccess.open(COPY + "/" + sub + name, FileAccess.WRITE)
			out.store_buffer(bytes)
			out.close()
	return COPY

## The text with the last digit of the first number after `after` made another digit.
func _one_digit_changed(text: String, after: String) -> String:
	var found := RegEx.create_from_string("-?[0-9]+\\.[0-9]+").search(text, maxi(text.find(after), 0))
	var digit := text[found.get_end() - 1]
	return text.left(found.get_end() - 1) + ("3" if digit != "3" else "4") + text.substr(found.get_end())

## Whether the file of side streets in a folder is still what its map gives, as MapBuild asks it.
func _is_fresh(dir: String) -> bool:
	var streets := MapStreetFile.load(dir + "/" + MapStreetFile.NAME)
	return streets != null and streets.made_from == MapStreetFile.stamp(dir, MapReference.load_from(dir + "/reference"), streets.reads)

func _same_street(a: MapStreets.Street, b: MapStreets.Street) -> bool:
	return [a.id, a.kind, a.name, a.area, a.ground, a.line, a.heights] == [b.id, b.kind, b.name, b.area, b.ground, b.line, b.heights] \
		and typeof(a.id) == typeof(b.id) and typeof(a.name) == typeof(b.name)

## Fails for each thing that two layers do not have alike, to the last digit and to the kind of each value.
func _assert_same_layer(a: MapStreets, b: MapStreets) -> void:
	assert_eq(a.streets.size(), b.streets.size(), "streets")
	assert_eq(a.joins.size(), b.joins.size(), "joins")
	var unlike := PackedStringArray()
	for i in mini(a.streets.size(), b.streets.size()):
		if not _same_street(a.streets[i], b.streets[i]):
			unlike.append(String(a.streets[i].id))
	assert_eq(unlike, PackedStringArray(), "streets that are not the same")
	var unlike_joins := 0
	for i in mini(a.joins.size(), b.joins.size()):
		var one := a.joins[i]
		var other := b.joins[i]
		unlike_joins += int([one.street, one.street_m, one.with_road, one.with_street, one.with_m] != [other.street, other.street_m, other.with_road, other.with_street, other.with_m])
	assert_eq(unlike_joins, 0, "joins that are not the same")
	for lists: Array in [[a.left_out, b.left_out, "left out"], [a.changed, b.changed, "changed"]]:
		assert_eq(lists[0].size(), lists[1].size(), lists[2])
		for i in mini(lists[0].size(), lists[1].size()):
			var one: Dictionary = lists[0][i]
			var other: Dictionary = lists[1][i]
			var is_same := one.keys() == other.keys()
			for key: String in one:
				# A name is not a text, and a whole number is not one with a point.
				is_same = is_same and typeof(one[key]) == typeof(other.get(key)) and one[key] == other[key]
			if not is_same:
				fail_test("%s, entry %d: %s is not %s" % [lists[2], i, var_to_str(one), var_to_str(other)])
	assert_eq([a.made_from, a.reads], [b.made_from, b.reads], "what they are made from")

## A layer with one of each thing a layer can hold, and numbers that are awkward to write.
func _made_up() -> MapStreets:
	var layer := MapStreets.new()
	layer.made_from = "0123abcd"
	layer.reads = PackedStringArray(["all of pins", "nb:A Place", "the heights"])
	var awkward: Array[float] = [1.0 / 3.0, -1234.5677, 0.0000001, 16000.123, -0.1, 7999.9995, 2.0 / 3.0, 100.0]
	for i in 3:
		var street := MapStreets.Street.new()
		street.id = [&"pin:a-place-long-street", &"path:a_park:120_-45", &"steps:a_place:7_3"][i]
		street.kind = [&"local", &"path", &"steps"][i]
		street.name = ["Long Street, \"the long one\"", "", ""][i]
		street.area = [&"a_place", &"", &"a_place"][i]
		street.ground = [&"", &"a_park", &""][i]
		for k in 4:
			street.line.append(Vector2(awkward[(i + k) % 8] * (k + 1), awkward[(i + 2 * k + 3) % 8]))
			street.heights.append(awkward[(3 * i + k) % 8] / 7.0)
		layer.streets.append(street)
	for i in 2:
		var join := MapStreets.Join.new()
		join.street = i
		join.street_m = MapStreets.single([PI * 100.0, 0.1 + 0.2][i])
		join.with_road = [&"a_road", &""][i]
		join.with_street = [-1, 2][i]
		join.with_m = MapStreets.single([1234.56789012345678, 1e-9][i])
		layer.joins.append(join)
	layer.left_out = [
		{"id": &"out:a_place:55_-3", "name": "", "area": &"a_place", "what": &"block", "why": "it rises 3.2 m in 10 m, which is 32 in a hundred",
			"pin": &"", "line": PackedVector2Array([Vector2(1.0 / 3.0, 2.5), Vector2(-7.125, 1e-7)]), "length_m": MapStreets.single(107.0255584716796875), "pct": MapStreets.single(32.0000001),
			"is_joined": true, "steps": &"steps:a_place:7_3", "count": 3},
		{"id": &"pin:a-place-short-street", "name": "Short Street", "area": &"a_place", "what": &"pin", "why": "less than 60 m of it can be laid"}]
	layer.changed = [{"id": &"pin:a-place-long-street", "name": "Long Street", "area": &"a_place", "what": "cut off where it runs beside A Road",
		"is_part": false, "street": &"pin:a-place-other-street"}]
	return layer

func test_a_layer_that_is_saved_and_read_again_is_the_same_layer() -> void:
	DirAccess.make_dir_recursive_absolute(COPY)
	var path := COPY + "/made_up.json"
	var layer := _made_up()
	assert_eq(MapStreetFile.save(layer, path), "")
	var faults := PackedStringArray()
	var back := MapStreetFile.load(path, faults)
	assert_eq(faults, PackedStringArray())
	if back != null:
		_assert_same_layer(layer, back)
	# A number of more than 32 bits would not read back as it is, so a layer with one is not written.
	layer.joins[0].street_m = PI
	assert_string_contains(MapStreetFile.save(layer, COPY + "/not_written.json"), "is not written: 1 of the layer's values")
	layer.joins[0].street_m = MapStreets.single(PI)
	# A second time over the first, as the tool does every time but the first: nothing is left beside it.
	layer.streets[0].heights[0] = 5.5
	assert_eq(MapStreetFile.save(layer, path), "")
	assert_eq(MapStreetFile.load(path).streets[0].heights[0], 5.5)
	assert_eq(Array(DirAccess.get_files_at(COPY)), ["made_up.json"])

func test_the_file_says_in_plain_words_that_a_tool_makes_it_and_holds_what_the_city_is_built_from() -> void:
	DirAccess.make_dir_recursive_absolute(COPY)
	assert_eq(MapStreetFile.save(_made_up(), COPY + "/made_up.json"), "")
	var text := FileAccess.get_file_as_string(COPY + "/made_up.json")
	assert_string_contains(text.split("\n")[1], "made by a tool, tools/map.sh lay")
	assert_string_contains(text.split("\n")[1], "not edited by hand")
	var data: Dictionary = JSON.parse_string(text)
	assert_eq(data["sum"], MapStreetFile.sum_of(text), "its hash of its own text")
	assert_eq(data["sum"].length(), 64)
	assert_eq(data["streets"].size(), 3)
	for street: Dictionary in data["streets"]:
		assert_true(street.has_all(["id", "kind", "name", "area", "ground", "width_m", "line", "heights"]), street["id"])
		assert_eq(street["width_m"], 6.0 if street["kind"] == "local" else 2.0, "metres wide")
	# A flight of steps has its foot and its top, the lower end and the higher: x, y and height.
	var steps: Dictionary = data["streets"][2]
	assert_eq([steps["area"], steps["foot"].size(), steps["top"].size()], ["a_place", 3, 3])
	assert_lt(steps["foot"][2], steps["top"][2])
	assert_true([steps["foot"].slice(0, 2), steps["top"].slice(0, 2)] in [[steps["line"].slice(0, 2), steps["line"].slice(-2)], [steps["line"].slice(-2), steps["line"].slice(0, 2)]])
	assert_eq(data["joins"][0], {"street": 0.0, "at_m": 314.15927, "road": "a_road", "with_m": 1234.5679})
	assert_eq(data["joins"][1], {"street": 1.0, "at_m": 0.3, "with": 2.0, "with_m": 0.000000001})

func test_a_file_that_is_missing_cut_short_or_not_of_side_streets_gives_none_and_names_the_file_and_the_command() -> void:
	DirAccess.make_dir_recursive_absolute(COPY)
	var path := COPY + "/made_up.json"
	assert_eq(MapStreetFile.save(_made_up(), path), "")
	var whole := FileAccess.get_file_as_string(path)
	# A file with a changed digit, or with a line gone, is not as the tool wrote it. One whose hash is right for what
	# it holds, and which holds something else than a layer, is not known.
	var signed := func(text: String) -> String: return MapStreetFile.with_sum(text)
	var a_height := RegEx.create_from_string("\"heights\":\\[-?[0-9]+\\.[0-9]").search(whole)
	var one_digit := whole.left(a_height.get_end() - 1) + ("1" if whole[a_height.get_end() - 1] != "1" else "2") + whole.substr(a_height.get_end())
	assert_eq(one_digit.length(), whole.length(), "one digit of one height is another digit")
	var a_line_less := "\n".join(whole.split("\n").slice(0, 8) + whole.split("\n").slice(9))
	assert_eq(JSON.parse_string(a_line_less)["streets"].size(), 2, "the file without one of its streets is still JSON")
	for case: Array in [["", "is missing"], [whole.left(whole.length() / 2), "is cut short or is not JSON"], ["These are no streets.", "is cut short or is not JSON"],
			[one_digit, "is not as the tool wrote it"], [a_line_less, "is not as the tool wrote it"],
			[whole.replace("\"sum\": \"", "\"sum\": \"0"), "is not as the tool wrote it"],
			[signed.call(one_digit).replace("\n", "\r\n"), ""],
			["[1, 2]", "does not hold the side streets"], [signed.call(whole.replace("\"format\": 2,", "\"format\": 3,")), "does not hold the side streets"],
			[signed.call(whole.replace("\"with\":2", "\"with\":3")), "does not hold the side streets"],
			[signed.call(whole.replace("\"heights\":[", "\"heights\":[1,")), "does not hold the side streets"]]:
		DirAccess.remove_absolute(path)
		if case[0] != "":
			var file := FileAccess.open(path, FileAccess.WRITE)
			file.store_string(case[0])
			file.close()
		var faults := PackedStringArray()
		if case[1] == "":
			# With its hash made anew, as the tool would, the changed file is read, whatever its line endings.
			assert_not_null(MapStreetFile.load(path, faults))
			assert_eq(faults, PackedStringArray())
			continue
		assert_null(MapStreetFile.load(path, faults), case[1])
		assert_eq(faults.size(), 1)
		if faults.size() == 1:
			assert_string_contains(faults[0], path)
			assert_string_contains(faults[0], case[1])
			assert_string_ends_with(faults[0], ": run tools/map.sh lay")

func test_the_real_maps_file_holds_the_layer_that_laying_it_anew_gives_and_in_no_more_than_a_minute() -> void:
	assert_eq(_read.streets_fault, "")
	if _read.streets == null or _laid.streets == null:
		fail_test("the map has no side streets: %s" % ", ".join(_laid.data.errors.slice(0, 3)))
		return
	_assert_same_layer(_laid.streets, _read.streets)
	gut.p("the layer took %.1f s to lay; the map takes %.1f s to build with it laid and %.1f s with it read" % [
		_laid.streets_seconds, _laid.build_seconds, _read.build_seconds])
	assert_lt(_laid.streets_seconds, LAYER_SECONDS)

func test_the_real_maps_file_is_read_in_under_two_seconds() -> void:
	var started := Time.get_ticks_usec()
	var streets := MapStreetFile.load(DIR + "/" + MapStreetFile.NAME)
	var seconds := (Time.get_ticks_usec() - started) / 1000000.0
	assert_not_null(streets)
	gut.p("read in %.2f s; %.2f MB" % [seconds, FileAccess.get_file_as_bytes(DIR + "/" + MapStreetFile.NAME).size() / 1000000.0])
	assert_lt(seconds, READ_SECONDS)
	assert_lt(_read.streets_seconds, READ_SECONDS, "and no longer with the look at whether it is out of date")

func test_a_new_file_that_cannot_take_its_name_leaves_the_old_file_as_it_was() -> void:
	var dir := OS.get_user_data_dir().path_join("street_file_in_place")
	DirAccess.make_dir_recursive_absolute(dir)
	var path := dir.path_join("streets.json")
	var old := "the old file, which must not be lost\n"
	for name: String in ["streets.json", "streets.json.part", "streets.json.old"]:
		DirAccess.remove_absolute(dir.path_join(name))
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(old)
	file.close()
	# There is no new file to rename: Godot's rename fails, and on Windows it has deleted its target by then.
	var said := MapStreetFile.put_in_place(path + ".part", path)
	assert_string_contains(said, "streets.json.part cannot take the name ")
	assert_string_ends_with(said, "streets.json is as it was")
	assert_eq(FileAccess.get_file_as_bytes(path), old.to_utf8_buffer(), "the old file, byte for byte")
	assert_false(FileAccess.file_exists(path + ".old"), "and under its own name alone")
	# With a new file it takes the name, and nothing is left beside it.
	file = FileAccess.open(path + ".part", FileAccess.WRITE)
	file.store_string("the new file\n")
	file.close()
	assert_eq(MapStreetFile.put_in_place(path + ".part", path), "")
	assert_eq(FileAccess.get_file_as_string(path), "the new file\n")
	assert_false(FileAccess.file_exists(path + ".old") or FileAccess.file_exists(path + ".part"))
	# And where there was no file before.
	DirAccess.remove_absolute(path)
	assert_string_ends_with(MapStreetFile.put_in_place(path + ".part", path), ")")
	assert_false(FileAccess.file_exists(path))
	# A whole layer written over an old file leaves nothing beside it either.
	assert_eq(MapStreetFile.save(_made_up(), path), "")
	assert_eq(MapStreetFile.save(_made_up(), path), "")
	assert_false(FileAccess.file_exists(path + ".old") or FileAccess.file_exists(path + ".part"))
	DirAccess.remove_absolute(path)

func test_one_changed_point_of_a_road_puts_the_file_out_of_date_and_the_map_then_has_no_side_streets() -> void:
	var same := MapBuild.build(_copy(), false, true)
	assert_eq(same.streets_fault, "", "a copy of the map has its side streets")
	assert_not_null(same.streets)
	var changed := MapBuild.build(_copy({"roads.json": func(text: String) -> String: return _one_digit_changed(text, "\"points_real\"")}), false, true)
	assert_eq(changed.data.errors, PackedStringArray())
	assert_eq(changed.streets_fault, "the side streets are out of date: run tools/map.sh lay")
	assert_null(changed.streets, "and not the old ones")
	# One digit of one height in the file itself, by hand: the file is not read.
	var by_hand := MapBuild.build(_copy({"streets.json": func(text: String) -> String: return _one_digit_changed(text, "\"heights\"")}), false, true)
	assert_null(by_hand.streets)
	assert_string_contains(by_hand.streets_fault, "streets.json is not as the tool wrote it, so it was changed by hand or a part of it is lost: run tools/map.sh lay")
	var without := MapBuild.build(_copy({"streets.json": func(_text: String) -> String: return ""}), false, true)
	assert_null(without.streets)
	assert_string_contains(without.streets_fault, "streets.json is missing: run tools/map.sh lay")
	var unasked := MapBuild.build(COPY, false)
	assert_null(unasked.streets, "a map built without them has none")
	assert_eq(unasked.streets_fault, "", "and nothing is wrong with that")

func test_the_file_is_out_of_date_only_when_something_the_laying_reads_has_changed() -> void:
	assert_true(_is_fresh(_copy()))
	# Line endings do not count: Git may turn them.
	assert_true(_is_fresh(_copy({"roads.json": func(text: String) -> String: return text.replace("\r\n", "\n").replace("\n", "\r\n"),
		"reference/pins.json": func(text: String) -> String: return text.replace("\r\n", "\n").replace("\n", "\r\n")})), "with other line endings")
	# What map.json holds for the checks is not read by the laying; its places are.
	assert_true(_is_fresh(_copy({"map.json": func(text: String) -> String:
		var data: Dictionary = JSON.parse_string(text)
		data["exceptions"].append({"check": "room", "entry": "somewhere", "reason": "It is tried here."})
		data["targets"].clear()
		return JSON.stringify(data, "\t")})), "with another exception and no targets")
	assert_false(_is_fresh(_copy({"map.json": func(text: String) -> String: return _one_digit_changed(text, "\"anchors\"")})), "with a place of the map moved")
	for file: String in ["areas.json", "grounds.json", "landmarks.json"]:
		assert_false(_is_fresh(_copy({file: func(text: String) -> String: return _one_digit_changed(text, "")})), "with a number of %s changed" % file)
	# Of the reference, the rows that were asked for count, and no others.
	var reads := _read.streets.reads if _read.streets != null else PackedStringArray()
	assert_true(reads.has("nb:Point Breeze North") and reads.has("all of pins") and reads.has("the heights"), "the laying reads these")
	assert_false(reads.has("wd:Q2740919") or reads.has("all of places"), "and not this")
	assert_false(_is_fresh(_copy({"reference/neighborhoods.json": func(text: String) -> String: return _one_digit_changed(text, "\"nb:Point Breeze North\"")})), "with a neighborhood's row changed")
	assert_false(_is_fresh(_copy({"reference/pins.json": func(text: String) -> String: return _one_digit_changed(text, "\"line\"")})), "with a pin moved")
	assert_true(_is_fresh(_copy({"reference/places.json": func(text: String) -> String: return _one_digit_changed(text, "\"wd:Q2740919\"")})), "with a row changed that the laying does not read")
	var bin := COPY + "/reference/heights.bin"
	var bytes := FileAccess.get_file_as_bytes(bin)
	bytes[bytes.size() / 2] ^= 1
	var out := FileAccess.open(bin, FileAccess.WRITE)
	out.store_buffer(bytes)
	out.close()
	assert_false(_is_fresh(COPY), "with one height of the ground changed")

func test_what_counts_of_a_script_is_its_code_without_comments_and_blank_lines() -> void:
	var quotes := "\"\"\""
	for case: Array in [
		["the plain code", "var a := 1\nvar b := 2\n", "\nvar a := 1\nvar b := 2\n"],
		["comments and blank lines", "# one\n\nvar a := 1    # two\n\t## three, don't\n  \nvar b := 2\n\n# four", "\nvar a := 1\nvar b := 2\n"],
		["Windows' line endings", "# one\r\nvar a := 1\r\n\r\nvar b := 2\r\n", "\nvar a := 1\nvar b := 2\n"],
		["the depth of a line", "if a:\n\t# why\n\n\tb()  \n", "\nif a:\n\tb()\n"],
		["a # in quotes", "a(\"# no\", '#\"', &\"#n\")  # yes \"\n", "\na(\"# no\", '#\"', &\"#n\")\n"],
		["a quote with a stroke before it", "a(\"\\\" # no\")  # yes\n", "\na(\"\\\" # no\")\n"],
		["a stroke before the last quote", "a(\"\\\\\")  # yes\n", "\na(\"\\\\\")\n"],
		["no text in the quotes", "a(\"\", '')  # yes\n", "\na(\"\", '')\n"],
		["a text of several lines", "a(%s\n# no\n\n \"b\"  \n%s)  # yes\n" % [quotes, quotes], "\na(%s\n# no\n\n \"b\"  \n%s)\n" % [quotes, quotes]]]:
		assert_eq(MapStreetFile.code_of(case[1]), case[2], case[0])

## The stamp of the real map with one of the scripts changed: `from` in it becomes `to`.
func _stamp_with(script: String, from: String, to: String) -> String:
	_remove(COPY)
	DirAccess.make_dir_recursive_absolute(COPY)
	for name in MapStreetFile.SCRIPTS:
		var text := FileAccess.get_file_as_string("%s/%s.gd" % [MapStreetFile.SCRIPT_DIR, name])
		if name == script:
			assert_string_contains(text, from)
			text = text.replace(from, to)
		var out := FileAccess.open("%s/%s.gd" % [COPY, name], FileAccess.WRITE)
		out.store_string(text)
		out.close()
	return MapStreetFile.stamp(DIR, _read.ref, _laid.streets.reads, COPY)

func test_a_changed_comment_of_a_script_leaves_the_stamp_and_changed_code_does_not() -> void:
	var now := _laid.streets.made_from
	assert_ne(now, "")
	assert_eq(_stamp_with("map_build", "## Ground kept round what is on the map.\n", "## Ground kept round what is on the map.\n"), now, "with the scripts as they are")
	assert_eq(_stamp_with("map_build", "## Ground kept round what is on the map.\n", "\n## Another remark.\n# And one more.\n"), now, "with another comment")
	assert_ne(_stamp_with("map_build", "const MARGIN_M := 200.0", "const MARGIN_M := 201.0"), now, "with another figure")
	# No script of the map has a # in quotes today: one is put there, and then changed.
	var with_text := func(text: String) -> String: return _stamp_with("map_build", "const MARGIN_M := 200.0", "const MARGIN_M := 200.0\nconst TEXT := \"%s\"" % text)
	assert_ne(with_text.call("a # b"), with_text.call("a # c"), "with another text after a # in quotes")
	# What an exported game has.
	DirAccess.remove_absolute(COPY + "/map_geo.gd")
	assert_eq(MapStreetFile.stamp(DIR, _read.ref, _laid.streets.reads, COPY), "", "with a script that is not there as text")

## The classes that a script names outside its comments, of those that `known` has.
func _named_in(text: String, known: Dictionary) -> Array:
	var out := {}
	for found in RegEx.create_from_string("\\b[A-Z][A-Za-z0-9]+\\b").search_all(MapStreetFile.code_of(text)):
		if known.has(found.get_string()):
			out[found.get_string()] = true
	return out.keys()

func test_the_scripts_that_count_for_the_file_are_all_that_the_build_and_the_laying_can_reach() -> void:
	var file_of := {}    # class -> its script, for every script of the game
	var open: Array[String] = ["res://src"]
	while not open.is_empty():
		var dir: String = open.pop_back()
		for sub in DirAccess.get_directories_at(dir):
			open.append(dir + "/" + sub)
		for name in DirAccess.get_files_at(dir):
			if name.ends_with(".gd"):
				var named := RegEx.create_from_string("(?m)^class_name (\\w+)").search(FileAccess.get_file_as_string(dir + "/" + name))
				if named != null:
					file_of[named.get_string(1)] = dir + "/" + name
	var reached := {}
	var todo: Array = ["MapBuild", "MapStreetFile"]
	while not todo.is_empty():
		var one: String = todo.pop_back()
		if not reached.has(one):
			reached[one] = true
			todo.append_array(_named_in(FileAccess.get_file_as_string(file_of[one]), file_of))
	var scripts: Array[String] = []
	for one: String in reached:
		assert_eq(String(file_of[one]).get_base_dir(), MapStreetFile.SCRIPT_DIR, "%s is a script of the map" % one)
		scripts.append(String(file_of[one]).get_file().get_basename())
	scripts.sort()
	assert_eq(scripts, MapStreetFile.SCRIPTS, "a script that the laying runs is one whose change puts the file out of date")
