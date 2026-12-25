extends GutTest

const GAMEPLAY_ACTIONS := [
	&"move_forward", &"move_back", &"move_left", &"move_right",
	&"look_left", &"look_right", &"look_up", &"look_down",
	&"run", &"jump", &"attack_shove", &"attack_punch", &"attack_kick",
	&"interact", &"accelerate", &"brake_reverse", &"steer_left", &"steer_right",
	&"handbrake", &"pause", &"toggle_tuning_panel", &"respawn"]

func test_uses_jolt_at_120_ticks() -> void:
	assert_eq(ProjectSettings.get_setting("physics/3d/physics_engine"), "Jolt Physics")
	assert_eq(ProjectSettings.get_setting("physics/common/physics_ticks_per_second"), 120)

func test_layers_are_named() -> void:
	var names := ["world", "character", "vehicle", "prop", "ragdoll", "hurtbox", "interact"]
	for i in names.size():
		assert_eq(ProjectSettings.get_setting("layer_names/3d_physics/layer_%d" % (i + 1)), names[i])
	assert_eq(Layers.RAGDOLL, 16)

func test_every_action_has_keyboard_or_mouse_and_gamepad() -> void:
	for action in GAMEPLAY_ACTIONS:
		assert_true(InputMap.has_action(action), "missing action %s" % action)
		var has_kbm := false
		var has_pad := false
		for ev in InputMap.action_get_events(action):
			if ev is InputEventKey or ev is InputEventMouseButton: has_kbm = true
			if ev is InputEventJoypadButton or ev is InputEventJoypadMotion: has_pad = true
		assert_true(has_kbm, "%s has no keyboard/mouse binding" % action)
		assert_true(has_pad, "%s has no gamepad binding" % action)

func test_main_scene_loads() -> void:
	var scene: PackedScene = load("res://main.tscn")
	assert_not_null(scene)
