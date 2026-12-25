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

func test_shipped_file_matches_built_in_defaults() -> void:
	t.load_from(TunablesStore.DEFAULT_PATH)
	for s in TunablesStore.DEFAULTS:
		for k in TunablesStore.DEFAULTS[s]:
			assert_eq(t.spec(s, k), TunablesStore.DEFAULTS[s][k], "%s.%s" % [s, k])
	# load_from repairs gaps and ignores min/max/step/unit, so compare the raw file too.
	var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(TunablesStore.DEFAULT_PATH))
	assert_eq(raw, TunablesStore.DEFAULTS)
	assert_push_warning_count(0)

func test_set_value_clamps_and_signals() -> void:
	watch_signals(t)
	t.set_value(&"player", &"run_speed", 99.0)
	assert_almost_eq(t.f(&"player", &"run_speed"), 9.0, 0.0001)
	assert_signal_emitted_with_parameters(t, "changed", [&"player", &"run_speed", 9.0])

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
	var f := FileAccess.open("user://partial.json", FileAccess.WRITE)
	f.store_string(JSON.stringify({"player": {"walk_speed": {"value": 500.0}}}))
	f.close()
	t.load_from("user://partial.json")
	assert_almost_eq(t.f(&"player", &"walk_speed"), 3.0, 0.0001)   # clamped to max
	assert_almost_eq(t.f(&"player", &"run_speed"), 5.0, 0.0001)    # missing -> default
	assert_almost_eq(t.f(&"car", &"mass"), 1450.0, 0.0001)         # missing section -> default
	assert_push_warning("user://partial.json: player.walk_speed")
	assert_push_warning("user://partial.json: player.run_speed")
