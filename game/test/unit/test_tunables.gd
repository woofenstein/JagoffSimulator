extends GutTest

var t: TunablesStore

func before_each() -> void:
	t = TunablesStore.new()
	add_child_autofree(t)
	t.reset_to_defaults()

func test_autoload_is_present() -> void:
	assert_true(get_tree().root.has_node("Tunables"))

func test_reads_spec_values() -> void:
	assert_almost_eq(t.f(&"player", &"run_speed"), 5.0, 0.0001)
	assert_almost_eq(t.f(&"car", &"mass"), 1450.0, 0.0001)
	assert_eq(t.spec(&"kick", &"impulse")["unit"], "N.s")

## The owner saves his tuning into this file, so its values are his to choose.
func test_shipped_file_has_every_key_and_nothing_else_with_values_in_range() -> void:
	var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(TunablesStore.DEFAULT_PATH))
	assert_eq(raw.keys(), TunablesStore.DEFAULTS.keys())
	for s: String in TunablesStore.DEFAULTS:
		assert_eq(raw[s].keys(), TunablesStore.DEFAULTS[s].keys(), s)
		for k: String in TunablesStore.DEFAULTS[s]:
			var shipped: Dictionary = raw[s][k]
			var built_in: Dictionary = TunablesStore.DEFAULTS[s][k]
			assert_between(shipped["value"], built_in["min"], built_in["max"], "%s.%s" % [s, k])
			for field: String in ["min", "max", "step", "unit"]:
				assert_eq(shipped[field], built_in[field], "%s.%s %s" % [s, k, field])
	t.load_from(TunablesStore.DEFAULT_PATH)
	assert_push_warning_count(0)

func test_the_camera_margin_slider_ends_where_it_stops_having_an_effect() -> void:
	assert_eq(t.spec(&"camera", &"collision_margin")["max"], 0.25)

func test_set_value_clamps_and_signals() -> void:
	watch_signals(t)
	t.set_value(&"player", &"run_speed", 99.0)
	assert_almost_eq(t.f(&"player", &"run_speed"), 9.0, 0.0001)
	assert_signal_emitted_with_parameters(t, "changed", [&"player", &"run_speed", 9.0])

func test_set_value_refuses_what_is_not_a_finite_number() -> void:
	t.set_value(&"player", &"run_speed", 6.0)
	watch_signals(t)
	for bad: float in [NAN, INF, -INF]:
		t.set_value(&"player", &"run_speed", bad)
		assert_eq(t.f(&"player", &"run_speed"), 6.0)
	assert_signal_not_emitted(t, "changed")
	assert_push_warning_count(3)

## "section.key" -> the value last signalled; `count` is how many signals came.
func _record_changes(heard: Dictionary, count: Array[int]) -> void:
	t.changed.connect(func(section: StringName, key: StringName, value: float) -> void:
		heard["%s.%s" % [section, key]] = value
		count[0] += 1)

func _assert_one_signal_for_every_key(heard: Dictionary, count: int) -> void:
	var keys := 0
	for s in t.sections():
		for k in t.keys(s):
			keys += 1
			assert_eq(heard.get("%s.%s" % [s, k]), t.f(s, k), "%s.%s" % [s, k])
	assert_eq(count, keys)

func test_reset_signals_every_key_once_with_its_default() -> void:
	t.set_value(&"car", &"mass", 1600.0)
	var heard := {}
	var count: Array[int] = [0]
	_record_changes(heard, count)
	t.reset_to_defaults()
	_assert_one_signal_for_every_key(heard, count[0])
	assert_eq(heard["car.mass"], 1450.0)

func test_load_signals_every_key_once_with_what_was_loaded() -> void:
	var path := "user://tunables_test.json"
	t.set_value(&"car", &"mass", 1600.0)
	assert_eq(t.save(path), OK)
	t.reset_to_defaults()
	var heard := {}
	var count: Array[int] = [0]
	_record_changes(heard, count)
	t.load_from(path)
	_assert_one_signal_for_every_key(heard, count[0])
	assert_eq(heard["car.mass"], 1600.0)

func test_a_load_that_fails_still_signals_the_defaults() -> void:
	t.set_value(&"car", &"mass", 1600.0)
	var heard := {}
	var count: Array[int] = [0]
	_record_changes(heard, count)
	t.load_from("user://does_not_exist.json")
	_assert_one_signal_for_every_key(heard, count[0])
	assert_eq(heard["car.mass"], 1450.0)
	assert_push_warning("does_not_exist.json")

func test_save_and_reload_round_trip() -> void:
	var path := "user://tunables_test.json"
	t.set_value(&"car", &"mass", 1600.0)
	assert_eq(t.save(path), OK)
	t.reset_to_defaults()
	t.load_from(path)
	assert_almost_eq(t.f(&"car", &"mass"), 1600.0, 0.0001)

func test_missing_file_falls_back_to_defaults() -> void:
	t.load_from("user://does_not_exist.json")
	assert_almost_eq(t.f(&"player", &"walk_speed"), 1.5, 0.0001)
	assert_push_warning("does_not_exist.json")

func test_corrupt_file_falls_back_to_defaults() -> void:
	var f := FileAccess.open("user://corrupt.json", FileAccess.WRITE)
	f.store_string("{ \"player\": { \"walk_speed\": ")
	f.close()
	t.load_from("user://corrupt.json")
	assert_almost_eq(t.f(&"player", &"walk_speed"), 1.5, 0.0001)
	assert_push_warning("corrupt.json")

func test_missing_key_and_out_of_range_value_are_repaired() -> void:
	var data := TunablesStore.DEFAULTS.duplicate(true)
	data["player"]["walk_speed"]["value"] = 500.0
	data["player"].erase("run_speed")
	data.erase("combat")
	var f := FileAccess.open("user://partial.json", FileAccess.WRITE)
	f.store_string(JSON.stringify(data))
	f.close()
	t.set_value(&"player", &"run_speed", 7.0)
	t.set_value(&"combat", &"stagger_time", 1.0)
	t.load_from("user://partial.json")
	assert_almost_eq(t.f(&"player", &"walk_speed"), 3.0, 0.0001)      # clamped to max
	assert_almost_eq(t.f(&"player", &"run_speed"), 5.0, 0.0001)       # missing -> default
	assert_almost_eq(t.f(&"combat", &"stagger_time"), 0.6, 0.0001)    # missing section -> default
	assert_push_warning("user://partial.json: player.walk_speed")
	assert_push_warning("user://partial.json: player.run_speed")
	assert_push_warning("user://partial.json: combat.stagger_time")
	assert_push_warning_count(2 + TunablesStore.DEFAULTS["combat"].size())
