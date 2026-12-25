extends GutTest

var area: TestArea
var player: Player

func before_each() -> void:
	Tunables.reset_to_defaults()
	area = TestArea.new()
	add_child_autofree(area)
	area.build()
	await _spawn_player()

func _spawn_player() -> void:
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

## Puts a prop on the ground `ahead` metres in front of the player.
func _prop(kind: StringName, ahead: float) -> LooseProp:
	var prop := LooseProp.make(kind)
	area.add_child(prop)
	prop.global_position = player.global_position + Vector3(0, prop.half_height + 0.005, -ahead)
	return prop

## Goes straight at a prop from far enough off to be at full speed, and on for 0.25 s after
## touching it. Returns [his lowest speed from the touch on, the prop's peak speed].
func _bump(kind: StringName, run: bool) -> Array[float]:
	var full := Tunables.f(&"player", &"run_speed" if run else &"walk_speed")
	var prop := _prop(kind, 4.0)
	player.intent.move = Vector2(0, 1)
	player.intent.run = run
	var slowest := INF
	var peak := 0.0
	var left := 30
	for i in 600:
		await get_tree().physics_frame
		peak = maxf(peak, Vector2(prop.linear_velocity.x, prop.linear_velocity.z).length())
		if peak > 0.2:
			slowest = minf(slowest, _flat_speed())
			left -= 1
			if left == 0:
				break
	assert_eq(left, 0, "never reached the %s" % kind)
	var gait := "run" if run else "walk"
	_log("%s at a %s: his lowest speed" % [kind, gait], slowest)
	_log("%s at a %s: its peak speed" % [kind, gait], peak)
	assert_lte(peak, full * 1.5)
	prop.free()
	return [slowest, peak]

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

# Stumbles go either way and can cancel the sway, so one walk proves little: average ten.
func test_drunk_level_changes_the_path_on_foot() -> void:
	var total := 0.0
	for walk in 10:
		player.free()
		Tunables.set_value(&"drunk", &"level", 0.0)    # no stumbles before the seed is set
		await _spawn_player()
		player.rng.seed = walk + 1
		Tunables.set_value(&"drunk", &"level", 1.0)
		var x0 := player.global_position.x
		var max_dev := 0.0
		for i in 600:
			player.intent.move = Vector2(0, 1)
			await get_tree().physics_frame
			max_dev = maxf(max_dev, absf(player.global_position.x - x0))
		_log("drunk deviation, seed %d" % (walk + 1), max_dev)
		total += max_dev
	_log("drunk deviation, mean", total / 10.0)
	assert_gt(total / 10.0, 0.4)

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
	# Where he stands now: since Task 12 it knocks him down as it goes through, and he is thrown.
	var stood := player.global_position.z
	await wait_physics_frames(180)
	_log("mover z", mover.global_position.z)
	_log("player z", player.global_position.z)
	assert_lt(mover.global_position.z, stood - 2.0)                          # went through where he stood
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
	player.rng.seed = 7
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
	# Just under ragdoll.knockdown_impulse (300): from there up a hit knocks him down instead.
	player.receive_hit(Vector3(290, 0, 0), player.global_position + Vector3.UP, self)
	assert_signal_emitted(player, "staggered")
	assert_almost_eq(player.velocity.x, 3.48, 0.001)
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

func test_runs_through_a_cone_with_little_loss() -> void:
	assert_gte((await _bump(&"cone", true))[0], 5.0 * 0.9)

func test_walks_through_a_cone_with_little_loss() -> void:
	assert_gte((await _bump(&"cone", false))[0], 1.5 * 0.9)

func test_heavier_props_slow_him_more_without_stopping_him() -> void:
	for run: bool in [true, false]:
		var lowest: Dictionary = {}
		for kind: StringName in [&"cone", &"chair", &"trash_can"]:
			player.free()
			await _spawn_player()
			lowest[kind] = (await _bump(kind, run))[0]
		assert_lt(lowest[&"trash_can"], lowest[&"cone"])
		assert_gt(lowest[&"trash_can"], 0.5)

func test_a_prop_against_a_wall_blocks_him() -> void:
	for kind: StringName in [&"cone", &"trash_can"]:
		player.free()
		await _spawn_player()
		var wall := StaticBody3D.new()
		wall.collision_layer = Layers.WORLD
		var collision := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(6, 3, 0.5)
		collision.shape = box
		wall.add_child(collision)
		area.add_child(wall)
		var prop := _prop(kind, 4.0)
		var radius := 0.18 if kind == &"cone" else 0.3
		wall.global_position = prop.global_position + Vector3(0, 0, -0.25 - radius - 0.002)
		await _run(Vector2(0, 1), true, 2.0)
		var fastest := 0.0
		var z0 := player.global_position.z
		for i in 120:
			await get_tree().physics_frame
			fastest = maxf(fastest, _flat_speed())
		_log("%s on a wall: his top speed" % kind, fastest)
		assert_lt(fastest, 0.3)
		assert_almost_eq(player.global_position.z, z0, 0.05)
		assert_gt(player.global_position.z, prop.global_position.z)
		wall.free()
		prop.free()

func test_standing_on_a_prop_does_not_push_it() -> void:
	# Hanging in the air, so that any push shows as movement.
	var can := _prop(&"trash_can", 0.0)
	can.gravity_scale = 0.0
	can.global_position.y += 2.0
	player.global_position.y = can.global_position.y + can.half_height + 0.01
	var fastest := 0.0
	for i in 120:
		await get_tree().physics_frame
		fastest = maxf(fastest, can.linear_velocity.length())
	_log("speed of a can he stands on", fastest)
	assert_true(player.is_on_floor())
	assert_lt(fastest, 0.3)

# Godot carries a character along with the floor under him, and a rolling cone spins fast.
func test_a_prop_rolling_under_him_does_not_launch_him() -> void:
	for run: bool in [true, false]:
		for offset: float in [0.0, 0.15]:
			player.free()
			await _spawn_player()
			var prop := _prop(&"cone", 4.0)
			prop.global_position.x -= offset
			player.intent.move = Vector2(0, 1)
			player.intent.run = run
			var highest := 0.0
			var fastest := 0.0
			for i in 600:
				await get_tree().physics_frame
				highest = maxf(highest, player.global_position.y)
				fastest = maxf(fastest, _flat_speed())
				if player.global_position.z < 20.0:
					break
			_log("over a cone: highest", highest)
			_log("over a cone: fastest", fastest)
			assert_lt(highest, 0.5)
			assert_lt(fastest, 5.5 if run else 2.0)
			prop.free()

## Goes straight on at full speed until a second after the first of `props` moves.
## Returns [his lowest speed, his highest speed] in that second.
func _plough(what: String, props: Array[LooseProp], run: bool) -> Array[float]:
	player.intent.move = Vector2(0, 1)
	player.intent.run = run
	var slowest := INF
	var fastest := 0.0
	var left := 120
	for i in 720:
		await get_tree().physics_frame
		var pushed := props.any(func(prop: LooseProp) -> bool:
			return Vector2(prop.linear_velocity.x, prop.linear_velocity.z).length() > 0.2)
		if pushed or left < 120:
			slowest = minf(slowest, _flat_speed())
			fastest = maxf(fastest, _flat_speed())
			left -= 1
			if left == 0:
				break
	assert_eq(left, 0, "never reached %s" % what)
	_log("%s: his lowest speed" % what, slowest)
	_log("%s: his highest speed" % what, fastest)
	for prop in props:
		prop.free()
	return [slowest, fastest]

## Two props of a kind in line, `gap` metres of air between them.
func _in_line(kind: StringName, radius: float, gap: float) -> Array[LooseProp]:
	return [_prop(kind, 4.0), _prop(kind, 4.0 + radius * 2.0 + gap)]

func test_a_free_prop_behind_the_first_does_not_block_him() -> void:
	for gap: float in [0.002, 1.0, 2.0]:
		player.free()
		await _spawn_player()
		var speeds := await _plough("cones %.0f m apart at a run" % gap, _in_line(&"cone", 0.18, gap), true)
		assert_gte(speeds[0], 5.0 * 0.88)
	player.free()
	await _spawn_player()
	var walk := await _plough("cones touching at a walk", _in_line(&"cone", 0.18, 0.002), false)
	# 1.239 to 1.472 m/s, depending on the order of the bodies in the physics engine.
	assert_gte(walk[0], 1.5 * 0.75)
	player.free()
	await _spawn_player()
	var cans := await _plough("trash cans 1 m apart at a walk", _in_line(&"trash_can", 0.3, 1.0), false)
	assert_gte(cans[0], 1.5 * 0.75)

func test_a_row_of_props_against_a_wall_blocks_him() -> void:
	var props := _in_line(&"cone", 0.18, 0.002)
	var wall := StaticBody3D.new()
	wall.collision_layer = Layers.WORLD
	var collision := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(6, 3, 0.5)
	collision.shape = box
	wall.add_child(collision)
	area.add_child(wall)
	wall.global_position = props[1].global_position + Vector3(0, 0, -0.25 - 0.18 - 0.002)
	await _run(Vector2(0, 1), true, 2.0)
	var fastest := 0.0
	for i in 120:
		await get_tree().physics_frame
		fastest = maxf(fastest, _flat_speed())
	_log("two cones on a wall: his top speed", fastest)
	assert_lt(fastest, 0.3)
	assert_gt(player.global_position.z, props[0].global_position.z)

func test_props_side_by_side_never_speed_him_up() -> void:
	for run: bool in [true, false]:
		for kind: StringName in [&"cone", &"trash_can"]:
			player.free()
			await _spawn_player()
			var props: Array[LooseProp] = [_prop(kind, 4.0), _prop(kind, 4.0)]
			var half := 0.19 if kind == &"cone" else 0.31
			props[0].global_position.x -= half
			props[1].global_position.x += half
			var gait := "run" if run else "walk"
			var speeds := await _plough("two %ss side by side at a %s" % [kind, gait], props, run)
			assert_lte(speeds[1], (5.0 if run else 1.5) + 0.001)
