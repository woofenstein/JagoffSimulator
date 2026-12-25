extends GutTest

var area: TestArea
var player: Player

func before_each() -> void:
	Tunables.reset_to_defaults()
	area = TestArea.new()
	add_child_autofree(area)
	area.build()
	player = Player.new()
	player.use_input = false
	area.add_child(player)
	# Level ground with 25 m clear to the north; the player spawn has the hill 7 m ahead.
	_place(area.spawn_point(&"straight_start").origin + Vector3(10, 0, 0))
	await wait_physics_frames(5)

## Stands the player still on the ground at `pos.x`, `pos.z`, facing -Z.
func _place(pos: Vector3) -> void:
	var ray := PhysicsRayQueryParameters3D.create(
		Vector3(pos.x, 50, pos.z), Vector3(pos.x, -10, pos.z), Layers.WORLD)
	var hit := area.get_world_3d().direct_space_state.intersect_ray(ray)
	assert_false(hit.is_empty(), "no ground at %s" % pos)
	player.global_position = hit.position
	player.velocity = Vector3.ZERO
	player.facing_yaw = 0.0
	player.intent = PlayerIntent.new()

func _run(intent_move: Vector2, run: bool, seconds: float) -> void:
	player.intent.move = intent_move
	player.intent.run = run
	await wait_physics_frames(int(seconds * 120))

func _flat_speed() -> float:
	return Vector2(player.velocity.x, player.velocity.z).length()

func _log(what: String, value: float) -> void:
	gut.p("%s: %.4f" % [what, value])

## No gravity or damping: a mover keeps its speed unless something it collides with takes it.
func _rigid_box(size: Vector3, mass: float, layer: int, mask: int) -> RigidBody3D:
	var body := RigidBody3D.new()
	body.mass = mass
	body.collision_layer = layer
	body.collision_mask = mask
	body.gravity_scale = 0.0
	body.linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	body.linear_damp = 0.0
	var collision := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	collision.shape = box
	body.add_child(collision)
	area.add_child(body)
	return body

func test_walks_at_walk_speed_on_the_flat() -> void:
	await _run(Vector2(0, 1), false, 3.0)
	_log("walk speed", _flat_speed())
	assert_almost_eq(_flat_speed(), 1.5, 0.08)
	assert_almost_eq(player.get_real_velocity().length(), 1.5, 0.08, "ground really covered")

func test_runs_at_run_speed_and_takes_time_to_get_there() -> void:
	await _run(Vector2(0, 1), true, 0.25)
	assert_lt(_flat_speed(), 3.0)            # momentum: not instant
	await _run(Vector2(0, 1), true, 2.0)
	_log("run speed", _flat_speed())
	assert_almost_eq(_flat_speed(), 5.0, 0.25)

func test_takes_time_to_stop() -> void:
	await _run(Vector2(0, 1), true, 2.0)
	await _run(Vector2.ZERO, false, 0.2)
	_log("speed 0.2 s after letting go", _flat_speed())
	assert_gt(_flat_speed(), 1.0)
	await _run(Vector2.ZERO, false, 1.0)
	assert_lt(_flat_speed(), 0.05)

func test_climbs_the_hill_and_the_steps() -> void:
	_place(Vector3(TestArea.LANE_W + TestArea.PARK_W + 0.9, 0, -5))   # hill sidewalk
	var y0 := player.global_position.y
	await _run(Vector2(0, 1), true, 6.0)
	_log("hill climb", player.global_position.y - y0)
	assert_gt(player.global_position.y - y0, 4.0)
	_place(area.get_node("Steps").get_meta("foot"))
	y0 = player.global_position.y
	await _run(Vector2(0, 1), true, 8.0)
	_log("steps climb", player.global_position.y - y0)
	assert_gt(player.global_position.y - y0, 5.5)

func test_jump_apex_matches_jump_height() -> void:
	var y0 := player.global_position.y
	player.intent.jump = true
	var apex := y0
	for i in 120:
		await wait_physics_frames(1)
		player.intent.jump = false
		apex = maxf(apex, player.global_position.y)
	_log("jump apex", apex - y0)
	assert_almost_eq(apex - y0, 0.55, 0.06)

func test_pushes_loose_props() -> void:
	var cone := LooseProp.make(&"cone")
	area.add_child(cone)
	cone.global_position = player.global_position + Vector3(0, 0.3, -1.5)
	var start := cone.global_position
	await _run(Vector2(0, 1), false, 2.5)
	var moved := Vector2(cone.global_position.x - start.x, cone.global_position.z - start.z).length()
	_log("cone moved", moved)
	assert_gt(moved, 0.5)

func test_drunk_level_changes_the_path_on_foot() -> void:
	seed(7)
	Tunables.set_value(&"drunk", &"level", 1.0)
	var x0 := player.global_position.x
	var max_dev := 0.0
	for i in 600:
		player.intent.move = Vector2(0, 1)
		await wait_physics_frames(1)
		max_dev = maxf(max_dev, absf(player.global_position.x - x0))
	_log("drunk deviation", max_dev)
	assert_gt(max_dev, 0.4)

func test_run_speed_change_applies_while_running() -> void:
	await _run(Vector2(0, 1), true, 2.0)
	Tunables.set_value(&"player", &"run_speed", 7.0)
	await _run(Vector2(0, 1), true, 2.0)
	_log("retuned run speed", _flat_speed())
	assert_almost_eq(_flat_speed(), 7.0, 0.35)

# One-way collision under Jolt: Task 12 depends on this.
func test_vehicle_layer_body_blocks_the_player_but_is_not_blocked_by_him() -> void:
	var parked := _rigid_box(Vector3(2, 1.2, 4.5), 1450.0, Layers.VEHICLE, Layers.WORLD | Layers.VEHICLE | Layers.PROP)
	parked.global_position = player.global_position + Vector3(0, 0.7, -3.0)
	parked.freeze = true
	await _run(Vector2(0, 1), false, 4.0)
	assert_gt(player.global_position.z, parked.global_position.z + 2.0)     # stopped by it
	_place(Vector3(20, 0, 20))
	var mover := _rigid_box(Vector3(2, 1.2, 4.5), 1450.0, Layers.VEHICLE, Layers.WORLD | Layers.VEHICLE | Layers.PROP)
	mover.global_position = player.global_position + Vector3(0, 0.7, 12.0)
	mover.linear_velocity = Vector3(0, 0, -10.0)
	await wait_physics_frames(180)
	_log("mover z", mover.global_position.z)
	_log("player z", player.global_position.z)
	assert_lt(mover.global_position.z, player.global_position.z - 2.0)       # went through him
	assert_lt(mover.linear_velocity.z, -6.0)                                 # and was not stopped

func test_stagger_removes_control_for_stagger_time() -> void:
	player.stagger(Vector3(300, 0, 0))
	assert_false(player.is_controllable())
	await wait_physics_frames(int(0.6 * 120) + 12)
	assert_true(player.is_controllable())

# Beyond the brief's list: behaviour its text asks for that the tests above do not reach.

func test_turning_round_at_a_run_takes_time() -> void:
	await _run(Vector2(0, 1), true, 2.0)
	await _run(Vector2(0, -1), true, 0.25)
	assert_lt(player.velocity.z, -1.0, "still carried forward")
	assert_lt(absf(player.facing_yaw), deg_to_rad(220.0 * 0.25 + 5.0))
	await _run(Vector2(0, -1), true, 2.0)
	assert_almost_eq(player.velocity.z, 5.0, 0.25)
	assert_almost_eq(absf(player.facing_yaw), PI, 0.02)

func test_moves_relative_to_the_camera_and_scales_with_the_stick() -> void:
	player.camera_yaw = -90.0      # looking along +X
	await _run(Vector2(0, 0.5), false, 2.0)
	assert_almost_eq(player.velocity.x, 0.75, 0.04)
	assert_almost_eq(player.velocity.z, 0.0, 0.04)

func test_drunk_input_arrives_late() -> void:
	Tunables.set_value(&"drunk", &"level", 1.0)
	Tunables.set_value(&"drunk", &"stumble_chance", 0.0)
	await _run(Vector2(0, 1), true, 0.2)
	assert_almost_eq(_flat_speed(), 0.0, 0.001)
	await _run(Vector2(0, 1), true, 0.3)
	assert_gt(_flat_speed(), 1.0)

func test_drunk_stumbles_sideways_while_standing() -> void:
	seed(7)
	Tunables.set_value(&"drunk", &"level", 1.0)
	Tunables.set_value(&"drunk", &"stumble_chance", 2.0)
	var sideways := 0.0
	for i in 1200:
		await get_tree().physics_frame
		sideways = maxf(sideways, absf(player.velocity.x))
	assert_gt(sideways, 2.0)

func test_drunk_level_does_nothing_in_a_vehicle() -> void:
	Tunables.set_value(&"drunk", &"level", 1.0)
	Tunables.set_value(&"drunk", &"stumble_chance", 2.0)
	player.vehicle = area
	var at := player.global_position
	await _run(Vector2(0, 1), true, 3.0)
	assert_eq(player.global_position, at)

func test_hit_staggers_and_shoves_away() -> void:
	watch_signals(player)
	var x0 := player.global_position.x
	player.receive_hit(Vector3(300, 0, 0), player.global_position + Vector3.UP, self)
	assert_signal_emitted(player, "staggered")
	assert_almost_eq(player.velocity.x, 3.6, 0.001)
	await wait_physics_frames(60)
	assert_gt(player.global_position.x - x0, 0.3)

func test_stands_on_a_vehicle_and_can_jump_off_it() -> void:
	var parked := _rigid_box(Vector3(2, 1.2, 4.5), 1450.0, Layers.VEHICLE, Layers.WORLD)
	parked.freeze = true
	parked.global_position = player.global_position + Vector3(0, 0.6, 0)
	player.global_position.y += 1.4
	await wait_physics_frames(60)
	var roof := player.global_position.y
	assert_almost_eq(roof, 1.2, 0.02)
	player.intent.jump = true
	await wait_physics_frames(20)
	player.intent.jump = false
	assert_gt(player.global_position.y - roof, 0.3)
	await wait_physics_frames(60)
	await _run(Vector2(0, 1), false, 3.0)
	assert_almost_eq(player.global_position.y, 0.0, 0.02, "walked off the end")

func test_is_not_trapped_by_a_vehicle_that_ends_up_on_him() -> void:
	var parked := _rigid_box(Vector3(2, 1.2, 4.5), 1450.0, Layers.VEHICLE, Layers.WORLD)
	parked.freeze = true
	parked.global_position = player.global_position + Vector3(-0.8, 0.7, 0)
	await _run(Vector2(1, 0), false, 2.0)
	assert_gt(player.global_position.x - parked.global_position.x, 1.32)
