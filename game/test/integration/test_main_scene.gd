extends GutTest

func before_each() -> void:
	Tunables.reset_to_defaults()

func test_first_playable_starts_with_the_player_standing_on_the_road() -> void:
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child_autofree(main)
	await wait_physics_frames(120)
	assert_true(main.area is TestArea)
	assert_true(main.player is Player)
	assert_true(main.camera_rig is CameraRig)
	assert_true(main.player.use_input)
	assert_eq(main.camera_rig.target, main.player)
	assert_eq(get_viewport().get_camera_3d(), main.camera_rig.camera)
	assert_true(main.player.is_on_floor())
	assert_almost_eq(main.player.global_position, main.area.spawn_point(&"player").origin, Vector3.ONE * 0.05)

func test_keyboard_walks_the_player_where_the_mouse_points_the_camera() -> void:
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child_autofree(main)
	await wait_physics_frames(10)
	var from: Vector3 = main.player.global_position
	var motion := InputEventMouseMotion.new()
	motion.screen_relative = Vector2(90.0 / Tunables.f(&"camera", &"mouse_sens"), 0)
	get_viewport().push_input(motion)
	var key := InputEventKey.new()
	key.physical_keycode = KEY_W
	key.pressed = true
	Input.parse_input_event(key)
	await wait_physics_frames(180)
	key = key.duplicate()
	key.pressed = false
	Input.parse_input_event(key)
	await wait_physics_frames(2)
	assert_gt(main.player.global_position.x - from.x, 1.0)    # a quarter turn right of -Z is +X
	assert_false(Input.is_action_pressed(&"move_forward"))

func test_a_pedestrian_walks_each_route() -> void:
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child_autofree(main)
	await wait_physics_frames(120)
	var routes: Array[PackedVector3Array] = main.area.pedestrian_routes()
	assert_eq(main.pedestrians.size(), routes.size())
	var from: Array[Vector3] = []
	for i in main.pedestrians.size():
		var ped: Pedestrian = main.pedestrians[i]
		assert_eq(ped.route, routes[i])
		from.append(ped.global_position)
	await wait_physics_frames(360)
	for i in main.pedestrians.size():
		var ped: Pedestrian = main.pedestrians[i]
		assert_eq(ped.mode, Pedestrian.Mode.ROUTE)
		# 3 s at 1.3 m/s, less for turning a corner on the way.
		assert_between(ped.global_position.distance_to(from[i]), 2.0, 4.5, "pedestrian %d" % i)

func test_a_parked_car_waits_at_each_car_spawn() -> void:
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child_autofree(main)
	await wait_physics_frames(240)
	var spawns: Array[StringName] = [&"car_hill", &"car_cross", &"car_straight"]
	assert_eq(main.cars.size(), spawns.size())
	for i in spawns.size():
		var car: RaycastCar = main.cars[i]
		var at: Transform3D = main.area.spawn_point(spawns[i])
		assert_true(car.parked)
		assert_true(car.sleeping, "%s is held" % spawns[i])
		assert_almost_eq(car.global_position, at.origin + at.basis.y * car.ride_height(), Vector3.ONE * 0.05)
		assert_gt((-car.global_basis.z).dot(-at.basis.z), 0.999)

func _key(pressed: bool, code: Key) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.pressed = pressed
	Input.parse_input_event(event)

func _pad_button(pressed: bool, button: JoyButton) -> void:
	var event := InputEventJoypadButton.new()
	event.button_index = button
	event.pressed = pressed
	event.pressure = 1.0 if pressed else 0.0
	Input.parse_input_event(event)

func _pad_axis(pressed: bool, axis: JoyAxis) -> void:
	var event := InputEventJoypadMotion.new()
	event.axis = axis
	event.axis_value = 1.0 if pressed else 0.0
	Input.parse_input_event(event)

## What the owner does: gets in, drives off, stops, gets out. By keyboard, then by gamepad.
func test_he_can_get_in_drive_and_get_out_with_the_keyboard_and_with_a_pad() -> void:
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child_autofree(main)
	var car: RaycastCar = main.cars[2]
	var player: Player = main.player
	player.global_position = car.to_global(Vector3(-1.6, 0, 0)) * Vector3(1, 0, 1)
	await wait_physics_frames(30)
	var ways: Array[Dictionary] = [
		{"interact": _key.bind(KEY_E), "go": _key.bind(KEY_W), "stop": _key.bind(KEY_S)},
		{"interact": _pad_button.bind(JOY_BUTTON_Y), "go": _pad_axis.bind(JOY_AXIS_TRIGGER_RIGHT),
			"stop": _pad_axis.bind(JOY_AXIS_TRIGGER_LEFT)}]
	for way in ways:
		var from := car.global_position
		way["interact"].call(true)
		await wait_physics_frames(3)
		way["interact"].call(false)
		assert_eq(player.vehicle, car)
		way["go"].call(true)
		await wait_physics_frames(240)
		way["go"].call(false)
		assert_gt(car.forward_speed(), 4.0)
		assert_gt(car.global_position.x - from.x, 4.0)
		way["stop"].call(true)
		await wait_physics_frames(300)
		assert_lt(car.speed(), 0.3)
		way["interact"].call(true)
		await wait_physics_frames(3)
		way["interact"].call(false)
		way["stop"].call(false)
		assert_null(player.vehicle)
		assert_true(car.parked)
		await wait_physics_frames(30)
		assert_true(player.is_on_floor())
