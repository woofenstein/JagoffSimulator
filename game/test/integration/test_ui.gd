extends GutTest
## The tuning panel, the pause menu, the readout, and the guard that stops input sticking.

const SCRATCH := "user://test_ui_tunables.json"
## Level open ground, far from every kerb, prop and slope.
const OPEN := Vector3(0, 0, 22)

var panel: TuningPanel
var pause_menu: PauseMenu
var hud: DebugHud
var guard: FocusGuard
var area: TestArea
var player: Player
var _window_size: Vector2i


func before_each() -> void:
	Tunables.reset_to_defaults()
	_window_size = get_window().size
	get_window().size = Vector2i(1280, 720)    # headless it is 64 x 64, with no room for the mouse
	var ui := CanvasLayer.new()
	add_child_autofree(ui)
	hud = DebugHud.new()
	ui.add_child(hud)
	pause_menu = PauseMenu.new()
	ui.add_child(pause_menu)
	panel = TuningPanel.new()
	panel.save_path = SCRATCH
	ui.add_child(panel)
	guard = FocusGuard.new()
	ui.add_child(guard)
	guard.watch(panel)
	guard.watch(pause_menu)


func after_each() -> void:
	get_tree().paused = false
	get_window().size = _window_size
	for key: Key in [KEY_W, KEY_SPACE, KEY_E, KEY_F, KEY_F1, KEY_ESCAPE]:
		_key(key, false)
	for axis: JoyAxis in [JOY_AXIS_TRIGGER_RIGHT, JOY_AXIS_LEFT_Y]:
		_axis(axis, 0.0)
	Input.flush_buffered_events()
	for action in InputMap.get_actions():
		Input.action_release(action)
	FocusGuard.input_blocked = false
	if FileAccess.file_exists(SCRATCH):
		DirAccess.remove_absolute(SCRATCH)
	Tunables.reset_to_defaults()


# --- Helpers

func _ticks(count: int) -> void:
	for i in count:
		await get_tree().physics_frame


func _tap(action: StringName) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventAction.new()
		event.action = action
		event.pressed = pressed
		Input.parse_input_event(event)


func _key(code: Key, pressed: bool, echo: bool = false) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.pressed = pressed
	event.echo = echo
	Input.parse_input_event(event)


func _button(button: JoyButton, pressed: bool) -> void:
	var event := InputEventJoypadButton.new()
	event.button_index = button
	event.pressed = pressed
	Input.parse_input_event(event)


func _axis(axis: JoyAxis, value: float) -> void:
	var event := InputEventJoypadMotion.new()
	event.axis = axis
	event.axis_value = value
	Input.parse_input_event(event)


func _build_world() -> void:
	area = TestArea.new()
	add_child_autofree(area)
	area.build()
	player = Player.new()
	player.use_input = false
	area.add_child(player)
	player.global_position = OPEN + Vector3(-1.5, 0, 0)
	hud.player = player


func _seat_him_in(vehicle: Vehicle, at: Transform3D) -> void:
	area.add_child(vehicle)
	vehicle.call(&"place", at)
	await _ticks(10)
	assert_true(vehicle.enter(player))


func _static_box(size: Vector3, at: Vector3) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = Layers.WORLD
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	area.add_child(body)
	body.global_position = at


## The number after `label` in the readout.
func _shown(label: String) -> float:
	for line in hud.text.split("\n"):
		if line.begins_with(label):
			return line.trim_prefix(label).to_float()
	fail_test("no %s in %s" % [label, hud.text])
	return NAN


# --- The panel

func test_panel_has_a_slider_for_every_tunable() -> void:
	panel.open()
	for s in Tunables.sections():
		for k in Tunables.keys(s):
			var sl := panel.slider_for(s, k)
			assert_not_null(sl, "%s.%s" % [s, k])
			var sp := Tunables.spec(s, k)
			assert_almost_eq(sl.min_value, sp["min"], 0.0001)
			assert_almost_eq(sl.max_value, sp["max"], 0.0001)
			assert_almost_eq(sl.value, sp["value"], 0.0001)

func test_slider_changes_take_effect_live() -> void:
	panel.open()
	panel.slider_for(&"player", &"run_speed").value = 7.0
	assert_almost_eq(Tunables.f(&"player", &"run_speed"), 7.0, 0.0001)
	panel.drunk_slider.value = 0.8
	assert_almost_eq(Tunables.f(&"drunk", &"level"), 0.8, 0.0001)

func test_reset_restores_defaults_and_refreshes_sliders() -> void:
	panel.open()
	panel.slider_for(&"car", &"mass").value = 2000.0
	panel.reset_button.pressed.emit()
	assert_almost_eq(Tunables.f(&"car", &"mass"), 1450.0, 0.0001)
	assert_almost_eq(panel.slider_for(&"car", &"mass").value, 1450.0, 0.0001)

func test_toggle_action_opens_and_closes() -> void:
	_tap(&"toggle_tuning_panel")
	await wait_process_frames(2)
	assert_true(panel.is_open())
	_tap(&"toggle_tuning_panel")
	await wait_process_frames(2)
	assert_false(panel.is_open())

func test_every_slider_shows_its_value_and_unit() -> void:
	panel.open()
	assert_eq(panel.value_text(&"car", &"mass"), "1450 kg")
	assert_eq(panel.value_text(&"player", &"walk_speed"), "1.50 m/s")
	assert_eq(panel.value_text(&"combat", &"stagger_speed_per_impulse"), "0.012 m/s per N.s")
	assert_eq(panel.value_text(&"car", &"tire_grip"), "1.00")
	panel.slider_for(&"car", &"mass").value = 2000.0
	assert_eq(panel.value_text(&"car", &"mass"), "2000 kg")

func test_opening_changes_nothing_and_refreshing_does_not_answer_back() -> void:
	Tunables.set_value(&"player", &"run_speed", 5.03)    # between two steps of the slider
	var count: Array[int] = [0]
	var counter := func(_s: StringName, _k: StringName, _v: float) -> void: count[0] += 1
	Tunables.changed.connect(counter)
	panel.open()
	panel.close()
	panel.open()
	assert_eq(count[0], 0)
	assert_eq(Tunables.f(&"player", &"run_speed"), 5.03)
	panel.slider_for(&"car", &"mass").value = 2000.0
	assert_eq(count[0], 1)
	var keys := 0
	for s in Tunables.sections():
		keys += Tunables.keys(s).size()
	count[0] = 0
	panel.reset_button.pressed.emit()
	assert_eq(count[0], keys)
	Tunables.changed.disconnect(counter)

func test_sliders_follow_a_change_made_elsewhere_open_or_not() -> void:
	panel.open()
	panel.drunk_slider.value = 0.8
	assert_almost_eq(panel.slider_for(&"drunk", &"level").value, 0.8, 0.0001)
	panel.slider_for(&"drunk", &"level").value = 0.3
	assert_almost_eq(panel.drunk_slider.value, 0.3, 0.0001)
	Tunables.set_value(&"car", &"mass", 1600.0)
	assert_eq(Tunables.save(SCRATCH), OK)
	panel.close()
	Tunables.reset_to_defaults()
	panel.open()
	assert_almost_eq(panel.slider_for(&"car", &"mass").value, 1450.0, 0.0001)
	Tunables.load_from(SCRATCH)
	assert_almost_eq(panel.slider_for(&"car", &"mass").value, 1600.0, 0.0001)
	assert_almost_eq(panel.drunk_slider.value, 0.3, 0.0001)

func test_save_writes_to_the_save_path_and_reset_leaves_the_file_alone() -> void:
	var shipped := FileAccess.get_file_as_string(TunablesStore.DEFAULT_PATH)
	panel.open()
	panel.slider_for(&"car", &"mass").value = 2000.0
	assert_false(FileAccess.file_exists(SCRATCH), "nothing is written until Save")
	panel.save_button.pressed.emit()
	assert_string_contains(panel.status, "Saved")
	panel.reset_button.pressed.emit()
	Tunables.load_from(SCRATCH)
	assert_almost_eq(Tunables.f(&"car", &"mass"), 2000.0, 0.0001)
	assert_eq(FileAccess.get_file_as_string(TunablesStore.DEFAULT_PATH), shipped)

func test_the_game_saves_to_the_shipped_file() -> void:
	var fresh: TuningPanel = autofree(TuningPanel.new())
	assert_eq(fresh.save_path, TunablesStore.DEFAULT_PATH)

func test_a_save_that_fails_says_so() -> void:
	panel.save_path = "user://no_such_folder/tunables.json"
	panel.open()
	panel.save_button.pressed.emit()
	assert_string_contains(panel.status, "Could not save")

func test_the_wheel_scrolls_the_list_and_never_moves_a_slider() -> void:
	panel.open()
	panel.unfold(&"car")
	await wait_process_frames(3)
	var slider := panel.slider_for(&"car", &"mass")
	var scroll := panel.find_children("*", "ScrollContainer", true, false)[0] as ScrollContainer
	scroll.ensure_control_visible(slider)
	await wait_process_frames(2)
	var before := scroll.scroll_vertical
	var wheel := InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_DOWN
	wheel.pressed = true
	wheel.factor = 1.0
	wheel.position = slider.get_global_rect().get_center()
	wheel.global_position = wheel.position
	get_viewport().push_input(wheel, true)
	await wait_process_frames(2)
	assert_eq(slider.value, 1450.0)
	assert_gt(scroll.scroll_vertical, before)


# --- Pause

func test_pause_stops_and_resume_restarts_the_tree() -> void:
	_tap(&"pause")
	await wait_process_frames(2)
	assert_true(get_tree().paused)
	pause_menu.resume_button.pressed.emit()
	assert_false(get_tree().paused)

func test_pause_action_also_resumes() -> void:
	_tap(&"pause")
	await wait_process_frames(2)
	assert_true(pause_menu.is_open())
	_tap(&"pause")
	await wait_process_frames(2)
	assert_false(pause_menu.is_open())
	assert_false(get_tree().paused)

func test_a_pause_menu_that_goes_away_does_not_leave_the_game_stopped() -> void:
	pause_menu.open()
	pause_menu.get_parent().remove_child(pause_menu)
	assert_false(get_tree().paused)
	pause_menu.free()

func test_panel_and_pause_are_independent_and_input_waits_for_both() -> void:
	_tap(&"toggle_tuning_panel")
	await wait_process_frames(2)
	_tap(&"pause")
	await wait_process_frames(2)
	assert_true(panel.is_open(), "pausing leaves the panel up")
	assert_true(get_tree().paused)
	panel.slider_for(&"car", &"mass").value = 2000.0
	assert_almost_eq(Tunables.f(&"car", &"mass"), 2000.0, 0.0001)
	_tap(&"pause")
	await wait_process_frames(2)
	assert_false(get_tree().paused)
	assert_true(panel.is_open())
	assert_true(FocusGuard.input_blocked, "the panel is still up")
	assert_eq(guard.wanted_mouse_mode(), Input.MOUSE_MODE_VISIBLE)
	_tap(&"pause")
	await wait_process_frames(2)
	_tap(&"toggle_tuning_panel")
	await wait_process_frames(2)
	assert_false(panel.is_open(), "the panel opens and closes while paused")
	assert_true(FocusGuard.input_blocked, "still paused")
	_tap(&"toggle_tuning_panel")
	await wait_process_frames(2)
	assert_true(panel.is_open())
	panel.close()
	pause_menu.close()
	assert_false(FocusGuard.input_blocked)
	assert_eq(guard.wanted_mouse_mode(), Input.MOUSE_MODE_CAPTURED)

func test_keys_and_pad_buttons_open_and_close_both() -> void:
	for open: bool in [true, false]:
		_key(KEY_F1, true)
		_key(KEY_F1, false)
		await wait_process_frames(2)
		assert_eq(panel.is_open(), open)
		_key(KEY_ESCAPE, true)
		_key(KEY_ESCAPE, false)
		await wait_process_frames(2)
		assert_eq(pause_menu.is_open(), open)
	for open: bool in [true, false]:
		_button(JOY_BUTTON_BACK, true)
		_button(JOY_BUTTON_BACK, false)
		await wait_process_frames(2)
		assert_eq(panel.is_open(), open)
		_button(JOY_BUTTON_START, true)
		_button(JOY_BUTTON_START, false)
		await wait_process_frames(2)
		assert_eq(pause_menu.is_open(), open)


# --- Held input. Review Focus 5

func test_opening_the_panel_releases_held_input() -> void:
	Input.action_press(&"accelerate")
	Input.action_press(&"move_forward")
	panel.open()
	guard.refresh()
	assert_true(FocusGuard.input_blocked)
	assert_false(Input.is_action_pressed(&"accelerate"))
	assert_eq(InputReader.read_drive().throttle, 0.0)
	assert_eq(InputReader.read_player().move, Vector2.ZERO)

func test_focus_loss_blocks_input_and_focus_return_restores_mouse_capture() -> void:
	Input.action_press(&"accelerate")
	guard.notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
	assert_true(FocusGuard.input_blocked)
	assert_false(Input.is_action_pressed(&"accelerate"))
	guard.notification(NOTIFICATION_APPLICATION_FOCUS_IN)
	assert_false(FocusGuard.input_blocked)
	assert_eq(guard.wanted_mouse_mode(), Input.MOUSE_MODE_CAPTURED)

func test_gamepad_disconnect_releases_input() -> void:
	Input.action_press(&"accelerate")
	guard._on_joy_connection_changed(0, false)
	assert_false(Input.is_action_pressed(&"accelerate"))

func test_a_gamepad_that_connects_disturbs_nothing() -> void:
	Input.action_press(&"accelerate")
	guard._on_joy_connection_changed(0, true)
	assert_true(Input.is_action_pressed(&"accelerate"))

func test_focus_coming_back_does_not_unblock_an_open_panel() -> void:
	panel.open()
	guard.notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
	guard.notification(NOTIFICATION_APPLICATION_FOCUS_IN)
	assert_true(FocusGuard.input_blocked)
	assert_eq(guard.wanted_mouse_mode(), Input.MOUSE_MODE_VISIBLE)

func test_nothing_is_read_while_blocked() -> void:
	panel.open()
	for action in InputMap.get_actions():
		Input.action_press(action)
	var on_foot := InputReader.read_player()
	assert_eq([on_foot.move, on_foot.look, on_foot.run, on_foot.jump, on_foot.attack, on_foot.interact],
		[Vector2.ZERO, Vector2.ZERO, false, false, &"", false])
	var driving := InputReader.read_drive()
	assert_eq([driving.throttle, driving.brake, driving.steer, driving.handbrake], [0.0, 0.0, 0.0, false])

func test_a_guard_that_goes_away_or_is_not_in_the_scene_blocks_nothing() -> void:
	panel.open()
	assert_true(FocusGuard.input_blocked)
	guard.get_parent().remove_child(guard)
	assert_false(FocusGuard.input_blocked)
	guard.notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
	assert_false(FocusGuard.input_blocked)
	guard.free()

func test_a_key_held_throughout_does_nothing_until_pressed_again() -> void:
	_key(KEY_W, true)
	await wait_process_frames(2)
	assert_eq(InputReader.read_drive().throttle, 1.0)
	panel.open()
	_key(KEY_W, true, true)
	await wait_process_frames(2)
	panel.close()
	_key(KEY_W, true, true)
	await wait_process_frames(2)
	assert_eq(InputReader.read_drive().throttle, 0.0)
	assert_eq(InputReader.read_player().move, Vector2.ZERO)
	_key(KEY_W, false)
	_key(KEY_W, true)
	await wait_process_frames(2)
	assert_eq(InputReader.read_drive().throttle, 1.0)
	assert_eq(InputReader.read_player().move, Vector2(0, 1))

func test_a_key_first_pressed_while_blocked_does_nothing_until_pressed_again() -> void:
	panel.open()
	_key(KEY_W, true)
	await wait_process_frames(2)
	panel.close()
	assert_eq(InputReader.read_drive().throttle, 0.0)

## How many of the next `count` ticks report a jump, an interact or a shove. While `held` is
## a key, it repeats every fourth tick.
func _fires(count: int, held: Key = KEY_NONE) -> int:
	var fires := 0
	for i in count:
		if held != KEY_NONE and i % 4 == 0:
			_key(held, true, true)
		await get_tree().physics_frame
		var intent := InputReader.read_player()
		if intent.jump or intent.interact or intent.attack != &"":
			fires += 1
		if held != KEY_NONE:
			assert_false(InputReader.read_drive().handbrake)
	return fires

## `block` takes control away and `unblock` gives it back.
func _hold_through(code: Key, block: Callable, unblock: Callable) -> void:
	_key(code, true)
	assert_eq(await _fires(8), 1, "the press before")
	block.call()
	assert_eq(await _fires(24, code), 0, "blocked")
	unblock.call()
	assert_eq(await _fires(48, code), 0, "handed back, still held")
	# The last repeat and the key-up can come together when the frame rate is low.
	_key(code, true, true)
	_key(code, false)
	assert_eq(await _fires(8), 0, "let go")
	_key(code, true)
	assert_eq(await _fires(24), 1, "pressed again")
	_key(code, false)

func _lose_focus() -> void:
	guard.notification(NOTIFICATION_APPLICATION_FOCUS_OUT)

func _regain_focus() -> void:
	guard.notification(NOTIFICATION_APPLICATION_FOCUS_IN)

func test_jump_held_through_the_panel_fires_only_when_pressed_again() -> void:
	await _hold_through(KEY_SPACE, panel.open, panel.close)

func test_interact_held_through_the_panel_fires_only_when_pressed_again() -> void:
	await _hold_through(KEY_E, panel.open, panel.close)

func test_shove_held_through_the_panel_fires_only_when_pressed_again() -> void:
	await _hold_through(KEY_F, panel.open, panel.close)

func test_jump_held_through_a_focus_loss_fires_only_when_pressed_again() -> void:
	await _hold_through(KEY_SPACE, _lose_focus, _regain_focus)

func test_interact_held_through_a_focus_loss_fires_only_when_pressed_again() -> void:
	await _hold_through(KEY_E, _lose_focus, _regain_focus)

func test_shove_held_through_a_focus_loss_fires_only_when_pressed_again() -> void:
	await _hold_through(KEY_F, _lose_focus, _regain_focus)

func test_he_does_not_jump_after_the_panel_closes_with_space_held() -> void:
	_build_world()
	await _ticks(30)
	assert_true(player.is_on_floor())
	var ground := player.global_position.y
	panel.open()
	player.use_input = true
	_key(KEY_SPACE, true)
	await _ticks(10)
	panel.close()
	var highest := ground
	for i in 120:
		if i % 4 == 0:
			_key(KEY_SPACE, true, true)
		await get_tree().physics_frame
		highest = maxf(highest, player.global_position.y)
	assert_almost_eq(highest, ground, 0.02)
	_key(KEY_SPACE, false)
	await _ticks(2)
	_key(KEY_SPACE, true)
	for i in 60:
		await get_tree().physics_frame
		highest = maxf(highest, player.global_position.y)
	assert_gt(highest - ground, 0.3, "pressed again, he jumps")

## The other window gets the key-up, so this one never hears of it.
func test_a_key_let_go_while_the_window_is_away_does_not_block_the_trigger() -> void:
	_key(KEY_W, true)
	await wait_process_frames(2)
	guard.notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
	guard.notification(NOTIFICATION_APPLICATION_FOCUS_IN)
	_axis(JOY_AXIS_TRIGGER_RIGHT, 1.0)
	await wait_process_frames(2)
	assert_eq(InputReader.read_drive().throttle, 1.0)

func test_a_key_still_down_when_the_window_comes_back_does_nothing_until_pressed_again() -> void:
	_key(KEY_W, true)
	await wait_process_frames(2)
	guard.notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
	guard.notification(NOTIFICATION_APPLICATION_FOCUS_IN)
	for repeat in 3:
		_key(KEY_W, true, true)
		await wait_process_frames(2)
		assert_eq(InputReader.read_drive().throttle, 0.0)
	_key(KEY_W, false)
	_key(KEY_W, true)
	await wait_process_frames(2)
	assert_eq(InputReader.read_drive().throttle, 1.0)

## A held trigger or stick never holds quite still, and each tremor is a new event.
func test_a_trigger_or_stick_held_throughout_does_nothing_until_let_go() -> void:
	_axis(JOY_AXIS_TRIGGER_RIGHT, 1.0)
	_axis(JOY_AXIS_LEFT_Y, -1.0)
	await wait_process_frames(2)
	assert_eq(InputReader.read_drive().throttle, 1.0)
	assert_eq(InputReader.read_player().move, Vector2(0, 1))
	guard.notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
	await wait_process_frames(2)
	guard.notification(NOTIFICATION_APPLICATION_FOCUS_IN)
	for tremor: float in [0.97, 0.99, 0.6]:
		_axis(JOY_AXIS_TRIGGER_RIGHT, tremor)
		_axis(JOY_AXIS_LEFT_Y, -tremor)
		await wait_process_frames(2)
		assert_eq(InputReader.read_drive().throttle, 0.0, "trigger at %.2f" % tremor)
		assert_eq(InputReader.read_player().move, Vector2.ZERO)
		assert_false(InputReader.read_player().run)
	_axis(JOY_AXIS_TRIGGER_RIGHT, 0.0)
	_axis(JOY_AXIS_LEFT_Y, 0.0)
	await wait_process_frames(2)
	assert_eq(InputReader.read_drive().throttle, 0.0)
	_axis(JOY_AXIS_TRIGGER_RIGHT, 1.0)
	_axis(JOY_AXIS_LEFT_Y, -1.0)
	await wait_process_frames(2)
	assert_eq(InputReader.read_drive().throttle, 1.0)
	assert_eq(InputReader.read_player().move, Vector2(0, 1))

func test_a_trigger_let_go_while_paused_works_at_once_afterwards() -> void:
	_axis(JOY_AXIS_TRIGGER_RIGHT, 1.0)
	await wait_process_frames(2)
	pause_menu.open()
	_axis(JOY_AXIS_TRIGGER_RIGHT, 0.0)
	await wait_process_frames(2)
	pause_menu.close()
	_axis(JOY_AXIS_TRIGGER_RIGHT, 1.0)
	await wait_process_frames(2)
	assert_eq(InputReader.read_drive().throttle, 1.0)

func test_the_car_does_not_drive_on_under_the_panel_nor_after_it() -> void:
	_build_world()
	var car := RaycastCar.new()
	await _seat_him_in(car, Transform3D(Basis.IDENTITY, OPEN))
	player.use_input = true
	_axis(JOY_AXIS_TRIGGER_RIGHT, 1.0)
	await _ticks(60)
	assert_gt(car.forward_speed(), 1.0)
	panel.open()
	await _ticks(3)
	assert_eq(car.intent.throttle, 0.0)
	var coasting := car.forward_speed()
	_axis(JOY_AXIS_TRIGGER_RIGHT, 0.98)
	await _ticks(60)
	assert_lt(car.forward_speed(), coasting)
	panel.close()
	_axis(JOY_AXIS_TRIGGER_RIGHT, 0.96)
	await _ticks(10)
	assert_eq(car.intent.throttle, 0.0)

func test_getting_in_with_the_key_down_then_using_the_panel_is_not_a_press() -> void:
	_build_world()
	player.use_input = true
	_key(KEY_W, true)
	await wait_process_frames(2)
	var car := RaycastCar.new()
	area.add_child(car)
	car.place(Transform3D(Basis.IDENTITY, OPEN))
	assert_true(car.enter(player))
	await _ticks(5)
	assert_true(car.is_held())
	panel.open()
	await _ticks(5)
	panel.close()
	_key(KEY_W, true, true)
	await _ticks(5)
	assert_true(car.is_held())
	_key(KEY_W, false)
	_key(KEY_W, true)
	await _ticks(5)
	assert_false(car.is_held())

func test_the_mouse_turns_the_view_only_when_nothing_is_open() -> void:
	_build_world()
	player.use_input = true
	var rig := CameraRig.new()
	area.add_child(rig)
	rig.target = player
	for open: bool in [false, true]:
		if open:
			panel.open()
		var yaw := rig.yaw_deg
		var motion := InputEventMouseMotion.new()
		motion.position = Vector2(100, 100)
		motion.screen_relative = Vector2(200, 0)
		get_viewport().push_input(motion)
		await _ticks(3)
		assert_almost_eq(yaw - rig.yaw_deg, 0.0 if open else 200.0 * Tunables.f(&"camera", &"mouse_sens"), 0.01)


# --- The readout

func test_readout_on_foot() -> void:
	_build_world()
	Tunables.set_value(&"drunk", &"level", 0.25)
	player.rng.seed = 1
	player.intent.move = Vector2(0, 1)
	player.intent.run = true
	await _ticks(180)
	var mph := Vector2(player.velocity.x, player.velocity.z).length() * 2.23694
	assert_gt(mph, 8.0)
	assert_almost_eq(_shown("Speed "), mph, 1.0)
	assert_string_contains(hud.text, " mph")
	assert_almost_eq(_shown("Slope "), 0.0, 1.0)
	assert_string_contains(hud.text, "Gear -")
	assert_eq(_shown("Drunk "), 0.25)
	assert_almost_eq(_shown("FPS "), Engine.get_frames_per_second(), 5.0)

func test_readout_in_the_car() -> void:
	_build_world()
	var car := RaycastCar.new()
	await _seat_him_in(car, area.spawn_point(&"car_hill"))
	await _ticks(2)
	assert_almost_eq(_shown("Slope "), tan(deg_to_rad(12.4)) * 100.0, 2.0)
	assert_string_contains(hud.text, "Gear 1")
	assert_string_contains(hud.text, "Speed 0 mph")
	car.place(area.spawn_point(&"car_straight"))
	car.intent.throttle = 1.0
	await _ticks(840)
	assert_gt(car.gear(), 1)
	assert_string_contains(hud.text, "Gear %d" % car.gear())
	assert_almost_eq(_shown("Speed "), car.forward_speed() * 2.23694, 1.0)

func test_readout_in_reverse() -> void:
	_build_world()
	var car := RaycastCar.new()
	await _seat_him_in(car, Transform3D(Basis.IDENTITY, OPEN))
	car.intent.brake = 1.0
	await _ticks(120)
	assert_string_contains(hud.text, "Gear R")
	assert_lt(_shown("Speed "), -1.0)

func test_readout_on_the_bike() -> void:
	_build_world()
	var bike := Bike.new()
	await _seat_him_in(bike, Transform3D(Basis.IDENTITY, OPEN))
	bike.intent.throttle = 1.0
	await _ticks(180)
	assert_gt(bike.forward_speed(), 3.0)
	assert_almost_eq(_shown("Speed "), bike.forward_speed() * 2.23694, 1.0)
	assert_string_contains(hud.text, "Gear -")

func _press_interact() -> void:
	await get_tree().physics_frame
	player.intent.interact = true
	await _ticks(2)
	player.intent.interact = false

func test_readout_says_he_is_going_too_fast_to_get_out_for_two_seconds() -> void:
	_build_world()
	var car := RaycastCar.new()
	area.add_child(car)
	car.place(Transform3D(Basis.IDENTITY, OPEN))
	await _ticks(10)
	await _press_interact()
	assert_eq(player.vehicle, car)
	assert_false(hud.text.contains("get out"), "getting in is no refusal")
	car.intent.throttle = 1.0
	await _ticks(180)
	assert_false(hud.text.contains("get out"))
	await _press_interact()
	assert_eq(player.vehicle, car)
	assert_string_contains(hud.text, "too fast")
	await _ticks(180)
	assert_string_contains(hud.text, "too fast")
	await _ticks(90)
	assert_false(hud.text.contains("too fast"))

func test_readout_says_there_is_no_room_to_get_out() -> void:
	_build_world()
	var car := RaycastCar.new()
	await _seat_him_in(car, Transform3D(Basis.IDENTITY, OPEN))
	for side: float in [-1.4, 1.4]:
		_static_box(Vector3(0.4, 3, 8), car.to_global(Vector3(side, 1, 0)))
	_static_box(Vector3(6, 3, 0.4), car.to_global(Vector3(0, 1, 3)))
	await _ticks(2)
	await _press_interact()
	assert_eq(player.vehicle, car)
	assert_string_contains(hud.text, "no room")

func test_readout_without_a_player_does_not_fail() -> void:
	await _ticks(3)
	assert_string_contains(hud.text, "FPS")
