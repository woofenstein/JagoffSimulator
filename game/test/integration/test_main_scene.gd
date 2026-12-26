extends GutTest
## The scene the owner plays: everything is there and wired up, the reset key puts it all back,
## and whatever leaves the area comes back.

const ROUTE_PEDESTRIANS := 3
const ALL_KEYS: Array[Key] = [KEY_W, KEY_S, KEY_E, KEY_R, KEY_F1, KEY_ESCAPE]
const ALL_BUTTONS: Array[JoyButton] = [JOY_BUTTON_A, JOY_BUTTON_Y, JOY_BUTTON_DPAD_DOWN]
const ALL_AXES: Array[JoyAxis] = [JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y, JOY_AXIS_TRIGGER_LEFT, JOY_AXIS_TRIGGER_RIGHT]


func before_each() -> void:
	Tunables.reset_to_defaults()


## The main scene has a pause menu and a guard, which reach outside it.
func after_each() -> void:
	get_tree().paused = false
	for key in ALL_KEYS:
		_key(false, key)
	for button in ALL_BUTTONS:
		_pad_button(false, button)
	for axis in ALL_AXES:
		_pad_tilt(axis, 0.0)
	Input.flush_buffered_events()
	for action in InputMap.get_actions():
		Input.action_release(action)
	FocusGuard.input_blocked = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	Tunables.reset_to_defaults()


# --- Helpers

func _start(settle: int = 60) -> Node3D:
	var main: Node3D = load("res://main.tscn").instantiate()
	add_child_autofree(main)
	await wait_physics_frames(settle)
	return main


func _level(v: Vector3) -> Vector3:
	return Vector3(v.x, 0, v.z)


## The player stands at his spawn, in charge of himself, with the camera on him, and stays so.
func _assert_player_is_back(main: Node3D) -> void:
	var player: Player = main.player
	assert_null(player.vehicle)
	assert_eq(player.knockdown.state, Knockdown.State.STANDING)
	assert_true(player.is_controllable())
	assert_eq(main.camera_rig.target, player)
	assert_eq(main.camera_rig.mode, CameraRig.Mode.FOOT)
	await wait_physics_frames(240)
	assert_lt(player.global_position.distance_to(main.area.spawn_point(&"player").origin), 0.5)
	assert_eq(player.knockdown.state, Knockdown.State.STANDING, "still, two seconds on")
	assert_true(player.is_controllable())
	assert_true(player.is_on_floor())


func _assert_parked_at(vehicle: Vehicle, at: Transform3D) -> void:
	assert_true(vehicle.parked)
	assert_null(vehicle.driver)
	assert_lt(vehicle.global_position.distance_to(at.origin), 1.0, "%s at its spawn" % vehicle.name)
	assert_gt(vehicle.global_basis.y.dot(Vector3.UP), 0.9)
	assert_lt(vehicle.speed(), 0.05)


## Ticks until `done` says so, or `seconds` of them. True if it did.
func _within(seconds: float, done: Callable) -> bool:
	for i in int(seconds * Engine.physics_ticks_per_second):
		if done.call():
			return true
		await get_tree().physics_frame
	return done.call()


# --- What is there

func test_main_scene_spawns_everything() -> void:
	var main = load("res://main.tscn").instantiate()
	add_child_autofree(main)
	await wait_physics_frames(240)
	assert_not_null(main.player)
	assert_eq(main.cars.size(), 3)
	assert_not_null(main.bike)
	assert_eq(main.pedestrians.size(), 6)
	for c in main.cars: assert_true(c.parked)
	assert_eq(main.camera_rig.target, main.player)

func test_ten_simulated_seconds_log_no_errors_and_nobody_is_down() -> void:
	var main = load("res://main.tscn").instantiate()
	add_child_autofree(main)
	await wait_physics_frames(1200)
	# GUT fails a test on any error the engine or push_error() logs while it runs.
	for p in main.pedestrians:
		assert_eq(p.knockdown.state, Knockdown.State.STANDING)
	assert_true(main.player.is_on_floor())

func test_respawn_returns_the_player_and_vehicles() -> void:
	var main = load("res://main.tscn").instantiate()
	add_child_autofree(main)
	await wait_physics_frames(60)
	main.player.global_position += Vector3(40, 0, 0)
	main.cars[0].global_position += Vector3(0, 30, 0)
	main.cars[0].rotate_z(PI)
	main.respawn_all()
	await wait_physics_frames(240)
	assert_lt(main.player.global_position.distance_to(main.area.spawn_point(&"player").origin), 0.5)
	assert_lt(main.cars[0].global_position.distance_to(main.area.spawn_point(&"car_hill").origin), 1.0)
	assert_gt(main.cars[0].global_transform.basis.y.dot(Vector3.UP), 0.9)
	assert_true(main.cars[0].parked)

func test_the_bike_waits_at_its_spawn() -> void:
	var main := await _start(240)
	_assert_parked_at(main.bike, main.area.spawn_point(&"bike"))
	assert_true(main.bike.sleeping)

func test_three_pedestrians_walk_each_route_evenly_spread() -> void:
	var main := await _start(1)
	var routes: Array[PackedVector3Array] = main.area.pedestrian_routes()
	assert_eq(main.pedestrians.size(), routes.size() * ROUTE_PEDESTRIANS)
	for r in routes.size():
		var length := 0.0
		for i in routes[r].size():
			length += routes[r][i].distance_to(routes[r][(i + 1) % routes[r].size()])
		var along: Array[float] = []
		for p in ROUTE_PEDESTRIANS:
			var ped: Pedestrian = main.pedestrians[r * ROUTE_PEDESTRIANS + p]
			assert_eq(ped.route, routes[r])
			# How far round he is: up to the point he is heading for, less what is left to it.
			var so_far := 0.0
			for i in ped.route_index:
				so_far += routes[r][i].distance_to(routes[r][i + 1])
			along.append(so_far - ped.global_position.distance_to(routes[r][ped.route_index]))
		for p in ROUTE_PEDESTRIANS:
			var gap := fposmod(along[(p + 1) % ROUTE_PEDESTRIANS] - along[p], length)
			assert_almost_eq(gap, length / ROUTE_PEDESTRIANS, 0.5, "route %d after pedestrian %d" % [r, p])
	await wait_physics_frames(120)
	var from: Array[Vector3] = []
	for ped: Pedestrian in main.pedestrians:
		from.append(ped.global_position)
	await wait_physics_frames(360)
	for i in main.pedestrians.size():
		var ped: Pedestrian = main.pedestrians[i]
		assert_eq(ped.mode, Pedestrian.Mode.ROUTE)
		# 3 s at 1.3 m/s, less for turning a corner on the way.
		assert_between(ped.global_position.distance_to(from[i]), 2.0, 4.5, "pedestrian %d" % i)

func test_the_menus_and_the_readout_work() -> void:
	var main := await _start(10)
	assert_eq(main.debug_hud.player, main.player)
	assert_string_contains(main.debug_hud.text, "Speed 0 mph")
	assert_gt(main.tuning_panel.get_index(), main.pause_menu.get_index(), "drawn over the dimming")
	_key(true, KEY_F1)
	await wait_physics_frames(2)
	assert_true(main.tuning_panel.visible)
	assert_true(FocusGuard.input_blocked)
	_key(false, KEY_F1)
	_key(true, KEY_F1)
	await wait_physics_frames(2)
	assert_false(main.tuning_panel.visible)
	assert_false(FocusGuard.input_blocked)
	_key(true, KEY_ESCAPE)
	await get_tree().process_frame
	await get_tree().process_frame
	assert_true(main.pause_menu.is_open())
	assert_true(get_tree().paused)
	assert_true(FocusGuard.input_blocked)
	main.pause_menu.close()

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
	_pad_tilt(axis, 1.0 if pressed else 0.0)

## A stick or trigger moved to `value`: -1 is up or left.
func _pad_tilt(axis: JoyAxis, value: float) -> void:
	var event := InputEventJoypadMotion.new()
	event.axis = axis
	event.axis_value = value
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

## Nothing but the pad, from the start of the game: he walks and runs to the bike, jumps on the
## way, gets on, pedals, steers, stops and gets off.
func test_he_can_walk_run_jump_and_ride_the_bike_with_a_pad_alone() -> void:
	var main := await _start()
	var player: Player = main.player
	var bike: Bike = main.bike
	assert_true(player.use_input)
	var steer_to_the_bike := func() -> void:
		# The camera looks north all the while, so the stick points the way the map does.
		var way := _level(bike.global_position - player.global_position).normalized()
		_pad_tilt(JOY_AXIS_LEFT_X, way.x)
		_pad_tilt(JOY_AXIS_LEFT_Y, way.z)
	var from := player.global_position
	for i in 120:
		steer_to_the_bike.call()
		await get_tree().physics_frame
	assert_almost_eq(_level(player.velocity).length(), Tunables.f(&"player", &"walk_speed"), 0.1, "walks")
	assert_gt(_level(player.global_position - from).length(), 1.0, "walks")

	from = player.global_position
	_pad_axis(true, JOY_AXIS_TRIGGER_RIGHT)
	for i in 90:
		steer_to_the_bike.call()
		await get_tree().physics_frame
	assert_gt(_level(player.velocity).length(), 3.5, "runs")
	assert_gt(_level(player.global_position - from).length(), 1.5, "runs")
	_pad_axis(false, JOY_AXIS_TRIGGER_RIGHT)

	var ground := player.global_position.y
	_pad_button(true, JOY_BUTTON_A)
	assert_true(await _within(0.5, func() -> bool:
		steer_to_the_bike.call()
		return not player.is_on_floor() and player.global_position.y > ground + 0.3), "left the ground")
	_pad_button(false, JOY_BUTTON_A)

	assert_true(await _within(12.0, func() -> bool:
		steer_to_the_bike.call()
		return player.is_on_floor() and player.nearest_vehicle() == bike), "reached the bike")
	_pad_tilt(JOY_AXIS_LEFT_X, 0.0)
	_pad_tilt(JOY_AXIS_LEFT_Y, 0.0)
	await wait_physics_frames(30)
	_pad_button(true, JOY_BUTTON_Y)
	await wait_physics_frames(3)
	_pad_button(false, JOY_BUTTON_Y)
	assert_eq(player.vehicle, bike, "on the bike")
	await wait_physics_frames(10)

	from = bike.global_position
	var heading := bike.global_rotation.y
	_pad_axis(true, JOY_AXIS_TRIGGER_RIGHT)
	await wait_physics_frames(150)
	assert_gt(bike.forward_speed(), 2.0, "pedals")
	_pad_tilt(JOY_AXIS_LEFT_X, 0.6)    # right, off the sidewalk and into the street
	await wait_physics_frames(60)
	assert_lt(angle_difference(heading, bike.global_rotation.y), -0.2, "steers to the right")
	_pad_tilt(JOY_AXIS_LEFT_X, 0.0)
	_pad_axis(false, JOY_AXIS_TRIGGER_RIGHT)
	assert_gt(_level(bike.global_position - from).length(), 3.0, "the bike moved")
	assert_eq(player.vehicle, bike, "still on it")

	_pad_axis(true, JOY_AXIS_TRIGGER_LEFT)
	assert_true(await _within(5.0, func() -> bool: return bike.speed() < 0.3), "brakes")
	_pad_button(true, JOY_BUTTON_Y)
	await wait_physics_frames(3)
	_pad_button(false, JOY_BUTTON_Y)
	_pad_axis(false, JOY_AXIS_TRIGGER_LEFT)
	assert_null(player.vehicle, "off the bike")
	await wait_physics_frames(30)
	assert_true(player.is_controllable())
	assert_true(player.is_on_floor())

# --- The trash cans on the hill

func _hill_cans(main: Node3D) -> Array[LooseProp]:
	var cans: Array[LooseProp] = []
	for prop: LooseProp in main.area.props:
		if prop.kind == &"trash_can" and prop.global_position.z < TestArea.HILL_START_Z - 5.0:
			cans.append(prop)
	return cans

func test_the_cans_on_the_hill_stand_still_until_touched() -> void:
	var main := await _start(1)
	var cans := _hill_cans(main)
	assert_eq(cans.size(), 2)
	var homes: Array[Transform3D] = []
	for can in cans:
		homes.append(can.global_transform)
	await wait_physics_frames(1200)
	for i in cans.size():
		assert_lt(cans[i].global_position.distance_to(homes[i].origin), 0.05)
		assert_gt(cans[i].global_basis.y.dot(homes[i].basis.y), 0.99, "standing")
		assert_true(cans[i].sleeping)

func test_a_can_laid_across_the_hill_rolls_down_it() -> void:
	var main := await _start()
	var cans := _hill_cans(main)
	assert_eq(cans.size(), 2)
	for can in cans:
		var slope := can.global_basis
		var from := can.global_position
		can.global_transform = Transform3D(slope * Basis(Vector3.BACK, PI * 0.5), from - slope.y * 0.195)
		can.sleeping = false
		await wait_physics_frames(600)
		gut.p("    rolled %.1f m down the hill in 5 s, %.1f m sideways" % [
			can.global_position.z - from.z, can.global_position.x - from.x])
		assert_gt(can.global_position.z - from.z, 5.0)
		assert_lt(absf(can.global_position.x), TestArea.ROAD_HALF, "down the road")
		assert_gt(absf(can.angular_velocity.dot(can.global_basis.y)), 3.0, "rolling, not sliding")

func test_a_can_kicked_from_above_ends_lower_down_and_the_reset_key_stands_both_up_again() -> void:
	var main := await _start()
	var player: Player = main.player
	var cans := _hill_cans(main)
	assert_eq(cans.size(), 2)
	player.use_input = false
	var homes: Array[Transform3D] = []
	for can in cans:
		homes.append(can.global_transform)
		var from := can.global_position
		# 0.95 m up the slope from it, facing down.
		var feet := from - can.global_basis.y * can.half_height - can.global_basis.z * 0.95
		player.put_back(Transform3D(Basis(Vector3.UP, PI), feet))
		await wait_physics_frames(30)
		assert_true(player.attacker.start(&"kick"))
		await wait_physics_frames(600)
		gut.p("    kicked %.1f m down the hill" % (can.global_position.z - from.z))
		assert_gt(can.global_position.z - from.z, 2.0)
		assert_lt(can.global_position.y, from.y - 0.4)
	player.use_input = true
	_key(true, KEY_R)
	await wait_physics_frames(240)
	for i in cans.size():
		assert_lt(cans[i].global_position.distance_to(homes[i].origin), 0.05)
		assert_gt(cans[i].global_basis.y.dot(homes[i].basis.y), 0.99, "standing")
		assert_lt(cans[i].linear_velocity.length(), 0.05)

# --- The reset key

func _count_presses_that_respawn(main: Node3D, press: Callable) -> bool:
	main.player.put_back(Transform3D(Basis.IDENTITY, Vector3(0, 0, 22)))
	press.call()
	await wait_physics_frames(3)
	return main.player.global_position.distance_to(main.area.spawn_point(&"player").origin) < 0.5

func test_the_reset_key_and_button_put_everything_back() -> void:
	var main := await _start()
	assert_true(await _count_presses_that_respawn(main, _key.bind(true, KEY_R)), "R")
	assert_false(await _count_presses_that_respawn(main, func() -> void: pass), "still held")
	_key(false, KEY_R)
	assert_true(await _count_presses_that_respawn(main, _pad_button.bind(true, JOY_BUTTON_DPAD_DOWN)), "pad")
	_pad_button(false, JOY_BUTTON_DPAD_DOWN)

func test_the_reset_key_does_nothing_in_a_menu_nor_when_held_through_one() -> void:
	var main := await _start()
	main.tuning_panel.visible = true
	assert_false(await _count_presses_that_respawn(main, _key.bind(true, KEY_R)), "panel open")
	main.tuning_panel.visible = false
	var repeat := InputEventKey.new()
	repeat.physical_keycode = KEY_R
	repeat.pressed = true
	repeat.echo = true
	for i in 5:
		assert_false(await _count_presses_that_respawn(main, Input.parse_input_event.bind(repeat)), "held through it")
	_key(false, KEY_R)
	await wait_physics_frames(3)
	assert_true(await _count_presses_that_respawn(main, _key.bind(true, KEY_R)), "pressed afresh")

func test_respawn_while_driving_fast() -> void:
	var main := await _start()
	var car: RaycastCar = main.cars[1]
	main.player.use_input = false
	assert_true(car.enter(main.player))
	car.intent.throttle = 1.0
	assert_true(await _within(10.0, func() -> bool: return car.forward_speed() > 12.0), "up to speed")
	main.respawn_all()
	await _assert_player_is_back(main)
	for i in 3:
		_assert_parked_at(main.cars[i], main.area.spawn_point([&"car_hill", &"car_cross", &"car_straight"][i]))
	assert_true(car.enter(main.player), "and it can be driven again")
	car.intent.throttle = 1.0
	assert_true(await _within(3.0, func() -> bool: return car.forward_speed() > 3.0))

func test_respawn_while_riding_the_bike() -> void:
	var main := await _start()
	var bike: Bike = main.bike
	main.player.use_input = false
	watch_signals(bike)
	assert_true(bike.enter(main.player))
	bike.intent.throttle = 1.0
	assert_true(await _within(10.0, func() -> bool: return bike.forward_speed() > 5.0), "up to speed")
	main.respawn_all()
	await _assert_player_is_back(main)
	_assert_parked_at(bike, main.area.spawn_point(&"bike"))
	assert_signal_not_emitted(bike, "crashed")

func test_respawn_while_limp_and_while_getting_up() -> void:
	var main := await _start()
	var player: Player = main.player
	player.use_input = false
	for state: Knockdown.State in [Knockdown.State.LIMP, Knockdown.State.GETTING_UP]:
		player.put_back(Transform3D(Basis.IDENTITY, Vector3(0, 0, 22)))
		await wait_physics_frames(30)
		player.receive_hit(Vector3(500, 200, 0), player.global_position + Vector3.UP, self)
		assert_true(await _within(8.0, func() -> bool: return player.knockdown.state == state))
		await wait_physics_frames(20)
		assert_eq(player.knockdown.state, state)
		assert_eq(main.camera_rig.mode, CameraRig.Mode.LIMP)
		main.respawn_all()
		assert_false(player.rig.top_level)
		await _assert_player_is_back(main)
		assert_lt(player.knockdown.hips_position().distance_to(player.global_position + Vector3.UP * 0.95), 0.3,
			"his body is where he is")
		player.intent.move = Vector2(0, 1)
		await wait_physics_frames(120)
		assert_gt(player.global_position.distance_to(main.area.spawn_point(&"player").origin), 0.8, "he walks")
		player.intent.move = Vector2.ZERO

func test_respawn_in_mid_attack_mid_air_and_staggering() -> void:
	var main := await _start()
	var player: Player = main.player
	player.use_input = false
	var in_the_middle_of: Dictionary[String, Callable] = {
		"kick": func() -> void: assert_true(player.attacker.start(&"kick")),
		"jump": func() -> void: player.intent.jump = true,
		"stagger": func() -> void: player.stagger(Vector3(200, 0, 0)),
		"fall": func() -> void: player.put_back(Transform3D(Basis.IDENTITY, Vector3(0, 6, 22))),
	}
	for what in in_the_middle_of:
		player.put_back(Transform3D(Basis.IDENTITY, Vector3(0, 0, 22)))
		await wait_physics_frames(30)
		in_the_middle_of[what].call()
		await wait_physics_frames(20)
		player.intent.jump = false
		main.respawn_all()
		assert_eq(player.attacker.phase, Attacker.Phase.IDLE, what)
		assert_eq(player.velocity, Vector3.ZERO, what)
		await _assert_player_is_back(main)

## Drink delays his moves; those asked for before the reset are not to be made after it.
func test_respawn_forgets_the_moves_still_to_come_when_drunk() -> void:
	var main := await _start()
	var player: Player = main.player
	player.use_input = false
	Tunables.set_value(&"drunk", &"level", 1.0)
	Tunables.set_value(&"drunk", &"stumble_chance", 0.0)
	player.intent.move = Vector2(0, 1)
	await wait_physics_frames(120)
	player.intent.move = Vector2.ZERO
	main.respawn_all()
	await wait_physics_frames(60)
	assert_lt(_level(player.global_position).length(), 0.02)

func test_respawn_puts_the_pedestrians_back_on_their_routes() -> void:
	var main := await _start(1)
	var peds: Array[Pedestrian] = main.pedestrians
	var homes: Array[Vector3] = []
	for ped in peds:
		homes.append(ped.global_position)
	await wait_physics_frames(60)
	peds[0].receive_hit(Vector3(500, 100, 0), peds[0].global_position + Vector3.UP, main.player)
	peds[1].receive_hit(Vector3(200, 0, 0), peds[1].global_position + Vector3.UP, main.player)
	peds[3].put_back(Transform3D(Basis.IDENTITY, main.area.ramp_base(35).origin))
	await wait_physics_frames(60)
	assert_eq(peds[0].knockdown.state, Knockdown.State.LIMP)
	assert_true(peds[1].bark_label.visible or peds[1].mode != Pedestrian.Mode.ROUTE)
	main.respawn_all()
	for i in peds.size():
		assert_eq(peds[i].knockdown.state, Knockdown.State.STANDING, "pedestrian %d" % i)
		assert_eq(peds[i].mode, Pedestrian.Mode.ROUTE, "pedestrian %d" % i)
		assert_false(peds[i].bark_label.visible)
		assert_lt(peds[i].global_position.distance_to(homes[i]), 0.1, "pedestrian %d" % i)
	await wait_physics_frames(360)
	for i in peds.size():
		assert_eq(peds[i].mode, Pedestrian.Mode.ROUTE, "pedestrian %d" % i)
		assert_between(peds[i].global_position.distance_to(homes[i]), 2.0, 4.5, "pedestrian %d walks on" % i)

func test_respawn_puts_the_loose_props_back() -> void:
	var main := await _start(1)
	var props: Array[LooseProp] = main.area.props
	assert_eq(props.size(), 17)
	var homes: Array[Transform3D] = []
	for prop in props:
		homes.append(prop.global_transform)
	await wait_physics_frames(60)
	for i in props.size():
		props[i].receive_hit(Vector3(3, 4, 5) * props[i].mass, props[i].global_position + Vector3.UP * 0.3, main.player)
	# One lies in a limp man and does not touch him for now, as when a car pushes it over him.
	var ped: Pedestrian = main.pedestrians[0]
	ped.receive_hit(Vector3(400, 0, 0), ped.global_position + Vector3.UP, self)
	for part in ped.rig.skeleton.get_node(^"Ragdoll").get_children():
		if part is PhysicalBone3D:
			props[0]._passed.append(part.get_rid())
			PhysicsServer3D.body_add_collision_exception(props[0].get_rid(), part.get_rid())
	props[0].can_sleep = false
	await wait_physics_frames(40)
	main.respawn_all()
	assert_false(props[0].is_passing_over())
	assert_eq(props[0].get_collision_exceptions().size(), 0, "touches him again")
	assert_true(props[0].can_sleep)
	for i in 2:
		for p in props.size():
			assert_lt(props[p].global_position.distance_to(homes[p].origin), 0.05, "%s" % props[p].name)
			assert_gt(props[p].global_basis.y.dot(homes[p].basis.y), 0.99, "%s upright" % props[p].name)
			assert_lt(props[p].linear_velocity.length(), 0.05, "%s at rest" % props[p].name)
			assert_null(props[p].sent_by)
		await wait_physics_frames(240)


# --- What leaves the area comes back

func test_the_area_knows_its_bounds() -> void:
	var main := await _start(1)
	var area: TestArea = main.area
	for inside: Vector3 in [Vector3.ZERO, Vector3(0, 60, 0), Vector3(-134, 1, 40), Vector3(2484, 1, 40),
			Vector3(0, 27, -140), Vector3(0, -9, 0)]:
		assert_true(area.contains(inside), str(inside))
	for outside: Vector3 in [Vector3(-136, 1, 40), Vector3(2486, 1, 40), Vector3(0, 1, 120), Vector3(0, 1, -210),
			Vector3(0, -11, 0), Vector3(NAN, 0, 0)]:
		assert_false(area.contains(outside), str(outside))

func test_a_car_that_leaves_the_area_comes_back_without_its_driver() -> void:
	var main := await _start()
	var spawn: Transform3D = main.area.spawn_point(&"car_cross")
	var car: RaycastCar = main.cars[1]
	main.player.use_input = false
	for out: Vector3 in [Vector3(-140, 1, 0), Vector3(0, -10.5, 0)]:
		assert_true(car.enter(main.player))
		car.intent.throttle = 1.0
		await wait_physics_frames(30)
		car.place(Transform3D(Basis.IDENTITY, out))
		car.linear_velocity = Vector3(-20, 0, 0)
		await wait_physics_frames(3)
		await _assert_player_is_back(main)
		_assert_parked_at(car, spawn)

func test_the_bike_comes_back_too() -> void:
	var main := await _start()
	main.player.use_input = false
	assert_true(main.bike.enter(main.player))
	main.bike.place(Transform3D(Basis.IDENTITY, Vector3(0, 1, 130)))
	await wait_physics_frames(3)
	await _assert_player_is_back(main)
	_assert_parked_at(main.bike, main.area.spawn_point(&"bike"))

func test_a_car_comes_back_behind_another_that_stands_at_its_spawn() -> void:
	var main := await _start()
	var spawn: Transform3D = main.area.spawn_point(&"car_cross")
	main.cars[2].place(spawn)
	await wait_physics_frames(120)
	main.cars[1].place(Transform3D(Basis.IDENTITY, Vector3(-140, 1, 0)))
	await wait_physics_frames(240)
	_assert_parked_at(main.cars[2], spawn)
	_assert_parked_at(main.cars[1], spawn.translated_local(Vector3.BACK * 5.0))

func test_a_standing_character_outside_the_area_comes_back() -> void:
	var main := await _start()
	main.player.use_input = false
	for who: CharacterBase in [main.player, main.pedestrians[0]]:
		for out: Vector3 in [Vector3(-140, 1, 20), Vector3(30, 3, 107), Vector3(20, -12, 20)]:
			who.put_back(Transform3D(Basis.IDENTITY, out))
			await wait_physics_frames(30)
			assert_true(main.area.contains(who.global_position), "from %s" % out)
			assert_true(who.is_on_floor(), "from %s" % out)
			assert_eq(who.knockdown.state, Knockdown.State.STANDING)
			assert_lt(_level(who.global_position - out).length(), 12.0, "near where he left, from %s" % out)

func test_a_character_thrown_over_the_wall_comes_back() -> void:
	var main := await _start()
	for who: CharacterBase in [main.player, main.pedestrians[0]]:
		who.put_back(Transform3D(Basis.IDENTITY, Vector3(-125, 0, 20)))
		await wait_physics_frames(10)
		who.knockdown.knock_down(Vector3(-1500, 900, 0), who.global_position + Vector3.UP)
		assert_true(await _within(4.0, func() -> bool: return not main.area.contains(who.knockdown.hips_position())),
			"over the wall")
		var back := func() -> bool: return who.knockdown.state == Knockdown.State.STANDING \
			and main.area.contains(who.global_position) and who.is_on_floor()
		assert_true(await _within(12.0, back), "back on his feet inside")
		await wait_physics_frames(60)
		assert_true(main.area.contains(who.global_position))
		assert_true(who.is_on_floor())

func test_a_loose_prop_outside_the_area_comes_back() -> void:
	var main := await _start()
	var props: Array[LooseProp] = main.area.props
	var homes: Array[Vector3] = []
	for prop in props:
		homes.append(prop.global_position)
	props[0].global_position = Vector3(-120, 5, 20)
	props[0].linear_velocity = Vector3(-60, 6, 0)
	props[9].global_position = Vector3(40, -9.8, 20)
	await wait_physics_frames(2)
	assert_gt(props[0].global_position.distance_to(homes[0]), 50.0, "still inside the bounds")
	await wait_physics_frames(360)
	for i: int in [0, 9]:
		assert_lt(props[i].global_position.distance_to(homes[i]), 0.1)
		assert_gt(props[i].global_basis.y.y, 0.99)
		assert_lt(props[i].linear_velocity.length(), 0.05)

func test_a_prop_waits_until_there_is_room_where_it_belongs() -> void:
	var main := await _start()
	var prop: LooseProp = main.area.props[0]
	var home := prop.global_position
	var car: RaycastCar = main.cars[1]
	prop.global_position = Vector3(-140, 1, 20)
	car.place(Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(home.x, 0.15, home.z)))
	await wait_physics_frames(120)
	assert_gt(prop.global_position.distance_to(home), 50.0, "a car is parked there")
	assert_lt(absf(car.global_position.y - 0.15 - car.ride_height()), 0.03, "and is not lifted")
	main.respawn_all()
	await wait_physics_frames(60)
	assert_lt(prop.global_position.distance_to(home), 0.1)

## The mesh used to lead over the low sides of these ramps, higher than anyone can step.
func test_a_pedestrian_put_down_at_the_steep_ramps_finds_his_way_back() -> void:
	var main := await _start()
	var on := func(grade: int, up: float, across: float) -> Vector3:
		var base: Vector3 = main.area.ramp_base(grade).origin
		return base + Vector3(across, maxf(up, 0.0) * grade / 100.0, -up)
	var from: Dictionary[String, Vector3] = {
		"on the 30 % ramp": on.call(30, 8.0, 0.0), "on the 35 % ramp": on.call(35, 8.0, 0.0),
		"on the 40 % ramp": on.call(40, 8.0, 0.0), "before the 35 % ramp": on.call(35, -1.5, 0.0),
		"before the 40 % ramp": on.call(40, -1.5, 0.0), "between the 35 and 40 % ramps": on.call(40, 1.0, -6.0)}
	var peds: Array[Pedestrian] = main.pedestrians
	# Back means at the point of his route he set off for, not near some point of it: a man stuck
	# against the side of the hill stands 1.4 m from one.
	var sent_to: Array[Vector3] = []
	for i in peds.size():
		peds[i].put_back(Transform3D(Basis.IDENTITY, from.values()[i]))
		sent_to.append(peds[i].route[peds[i].route_index])
	var lost: Array[String] = from.keys()
	var all_back := func() -> bool:
		for i in peds.size():
			if peds[i].global_position.distance_to(sent_to[i]) < 0.8:
				lost.erase(from.keys()[i])
		return lost.is_empty()
	await _within(120.0, all_back)
	assert_eq(lost, [] as Array[String], "still not back on their routes")


# --- A hard fall

func _count_falls(player: Player) -> Array[int]:
	var falls: Array[int] = [0]
	player.knockdown.went_limp.connect(func() -> void: falls[0] += 1)
	return falls

## True if the standing capsule of `who` touches `vehicle`.
func _is_inside(who: CharacterBase, vehicle: Vehicle) -> bool:
	var capsule: CollisionShape3D = who.get_node("Capsule")
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = capsule.shape
	query.transform = capsule.global_transform
	query.collision_mask = Layers.VEHICLE
	for hit in who.get_world_3d().direct_space_state.intersect_shape(query):
		if hit["collider"] == vehicle:
			return true
	return false

## What the playtest sheet asks the owner to try: he walks off, goes limp where he lands with the
## camera on him, gets up, and walks on where he is steered.
func test_stepping_off_the_steps_or_the_side_of_the_hill_he_goes_limp_and_gets_up() -> void:
	var main := await _start()
	var player: Player = main.player
	var rig: CameraRig = main.camera_rig
	player.use_input = false
	var falls := _count_falls(player)
	var steps_y := TestArea.STEPS_RISE * (TestArea.STEPS_FOOT_Z + 31.5) / TestArea.STEPS_RUN
	# Where he starts, and which way he is steered once he is up again (the camera's yaw, degrees).
	var places: Dictionary[String, Array] = {
		"off the steps, through the gap between the houses just below the landing":
			[Vector3(8.1, steps_y + 0.05, -31.5), -90.0],
		"off the east side of the hill":
			[Vector3(6.6, main.area._hill_y(-80.0) + TestArea.CURB_H + 0.05, -80.0), 180.0],
	}
	for what in places:
		falls[0] = 0
		player.put_back(Transform3D(Basis(Vector3.UP, -PI * 0.5), places[what][0]))
		rig.yaw_deg = -90.0    # east, off the edge
		await wait_physics_frames(30)
		assert_true(player.is_on_floor(), what)
		var top := player.global_position.y
		player.intent.move = Vector2(0, 1)
		assert_true(await _within(6.0, func() -> bool: return player.knockdown.state == Knockdown.State.LIMP),
			"%s: limp" % what)
		player.intent.move = Vector2.ZERO
		assert_eq(falls[0], 1, what)
		gut.p("    %s: fell %.1f m" % [what, top - player.knockdown.hips_position().y])
		assert_gt(top - player.knockdown.hips_position().y, 3.0, "%s: at the bottom of a fall" % what)
		assert_eq(rig.mode, CameraRig.Mode.LIMP, what)
		assert_eq(rig.target, player.knockdown.follow_node(), what)
		await wait_physics_frames(30)
		assert_lt(rig.camera.global_position.distance_to(player.knockdown.hips_position()),
			Tunables.f(&"camera", &"limp_distance") + 1.0, "%s: the camera is with him" % what)
		assert_true(await _within(8.0, func() -> bool: return player.knockdown.state == Knockdown.State.STANDING),
			"%s: up again" % what)
		assert_eq(rig.mode, CameraRig.Mode.FOOT, what)
		assert_eq(rig.target, player, what)
		await wait_physics_frames(60)
		assert_true(player.is_controllable(), what)
		assert_true(player.is_on_floor(), what)
		rig.yaw_deg = places[what][1]
		var from := player.global_position
		player.intent.move = Vector2(0, 1)
		await wait_physics_frames(240)
		player.intent.move = Vector2.ZERO
		assert_gt(_level(player.global_position - from).length(), 1.0, "%s: he walks on" % what)
		assert_eq(falls[0], 1, "%s: floored once" % what)

func test_the_reset_key_in_mid_fall_leaves_him_standing_at_his_spawn() -> void:
	var main := await _start()
	var player: Player = main.player
	var falls := _count_falls(player)
	player.put_back(Transform3D(Basis.IDENTITY, Vector3(20, 12, 20)))
	await wait_physics_frames(60)
	assert_between(player.global_position.y, 9.0, 11.5, "in mid-fall")
	_key(true, KEY_R)
	await wait_physics_frames(3)
	await _assert_player_is_back(main)
	assert_eq(falls[0], 0, "he was put there: he did not land there")

## However he got under the ground: being brought back from below the world is not a landing.
func test_fallen_below_the_world_from_a_height_he_is_brought_back_standing() -> void:
	var main := await _start()
	var player: Player = main.player
	player.use_input = false
	var falls := _count_falls(player)
	player.put_back(Transform3D(Basis.IDENTITY, Vector3(20, 12, 20)))
	await wait_physics_frames(40)
	assert_gt(player.global_position.y, 9.0, "in mid-fall")
	player.global_position = Vector3(20, -3, 20)    # as if the ground had not held him
	assert_true(await _within(3.0, func() -> bool:
		return player.is_on_floor() and player.global_position.y > -0.5), "back on the ground")
	await wait_physics_frames(240)
	assert_eq(falls[0], 0, "never went limp")
	assert_eq(player.knockdown.state, Knockdown.State.STANDING)
	assert_true(player.is_controllable())
	assert_true(player.is_on_floor())
	assert_lt(_level(player.global_position - Vector3(20, 0, 20)).length(), 2.0, "where he fell through")


# --- Brought back with something standing on his spawn

func test_leaving_the_area_on_the_bike_with_a_car_on_his_spawn_he_stands_clear_of_the_car() -> void:
	var main := await _start()
	var player: Player = main.player
	var car: RaycastCar = main.cars[1]
	var spawn: Transform3D = main.area.spawn_point(&"player")
	player.use_input = false
	player.put_back(main.bike.exit_transform())
	car.place(spawn)
	await wait_physics_frames(120)
	assert_true(main.bike.enter(player))
	main.bike.place(Transform3D(Basis.IDENTITY, Vector3(0, 1, 130)))
	await wait_physics_frames(3)
	assert_null(player.vehicle)
	assert_eq(player.knockdown.state, Knockdown.State.STANDING)
	assert_false(_is_inside(player, car), "not inside the car")
	await wait_physics_frames(240)
	gut.p("    he stands %.2f m from his spawn" % player.global_position.distance_to(spawn.origin))
	assert_false(_is_inside(player, car), "still not, two seconds on")
	assert_between(player.global_position.distance_to(spawn.origin), 1.0, 5.0, "beside it")
	assert_true(player.is_controllable())
	assert_true(player.is_on_floor())
	assert_eq(main.camera_rig.target, player)
	assert_eq(main.camera_rig.mode, CameraRig.Mode.FOOT)
	_assert_parked_at(car, spawn)
	_assert_parked_at(main.bike, main.area.spawn_point(&"bike"))
