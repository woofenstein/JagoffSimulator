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
