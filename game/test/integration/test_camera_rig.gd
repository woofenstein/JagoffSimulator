extends GutTest

var area: TestArea
var target: Player
var rig: CameraRig

func before_each() -> void:
	Tunables.reset_to_defaults()
	area = TestArea.new()
	add_child_autofree(area)
	area.build()
	target = Player.new()
	target.use_input = false
	area.add_child(target)
	# Level ground with nothing within camera range.
	target.global_position = area.spawn_point(&"straight_start").origin + Vector3(10, 0, 0)
	rig = CameraRig.new()
	area.add_child(rig)
	rig.target = target
	await wait_physics_frames(5)

func after_each() -> void:
	Tunables.reset_to_defaults()

func _static_box(size: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = Layers.WORLD
	body.collision_mask = 0
	body.add_child(_box_shape(size))
	area.add_child(body)
	return body

## Stands in for a vehicle: keeps its velocity, points the way it goes and touches nothing.
func _moving_body(velocity: Vector3) -> RigidBody3D:
	var body := RigidBody3D.new()
	body.collision_layer = Layers.VEHICLE
	body.collision_mask = 0
	body.gravity_scale = 0.0
	body.linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	body.can_sleep = false
	body.add_child(_box_shape(Vector3(2, 1.5, 6)))
	area.add_child(body)
	body.global_position = target.global_position + Vector3.UP
	body.rotation.y = atan2(-velocity.x, -velocity.z)
	body.linear_velocity = velocity
	return body

func _box_shape(size: Vector3) -> CollisionShape3D:
	var box := BoxShape3D.new()
	box.size = size
	var collision := CollisionShape3D.new()
	collision.shape = box
	return collision

func _drive(velocity: Vector3) -> RigidBody3D:
	var body := _moving_body(velocity)
	rig.target = body
	rig.mode = CameraRig.Mode.VEHICLE
	return body

func test_orbits_at_configured_distance_in_the_open() -> void:
	await wait_physics_frames(30)
	assert_almost_eq(rig.current_distance(), 3.4, 0.1)

func test_pitch_is_clamped() -> void:
	rig.apply_look(Vector2(0, 500))
	assert_almost_eq(rig.pitch_deg, 35.0, 0.01)
	rig.apply_look(Vector2(0, -900))
	assert_almost_eq(rig.pitch_deg, -60.0, 0.01)

func test_does_not_pass_through_a_wall_behind_the_player() -> void:
	var wall := _static_box(Vector3(6, 4, 0.3))
	wall.global_position = target.global_position + Vector3(0, 2, 1.2)   # camera sits at +Z
	await wait_physics_frames(30)
	assert_lt(rig.current_distance(), 1.3)
	assert_lt(rig.camera.global_position.z, wall.global_position.z)

func test_distance_change_applies_live() -> void:
	Tunables.set_value(&"camera", &"foot_distance", 6.0)
	await wait_physics_frames(60)
	assert_almost_eq(rig.current_distance(), 6.0, 0.15)

func test_yaw_drives_player_movement_direction() -> void:
	rig.apply_look(Vector2(90, 0))
	await wait_physics_frames(2)
	assert_almost_eq(target.camera_yaw, rig.yaw_deg, 0.01)
	assert_almost_eq(rig.forward_flat().dot(Vector3.UP), 0.0, 0.0001)

func test_vehicle_mode_uses_car_distance_and_swings_behind_it() -> void:
	var body := _moving_body(Vector3(10, 0, 0))
	rig.target = body
	rig.mode = CameraRig.Mode.VEHICLE
	await wait_physics_frames(480)
	assert_almost_eq(rig.current_distance(), 6.5, 0.2)
	assert_gt(rig.forward_flat().dot(Vector3.RIGHT), 0.9)

func test_looks_right_when_the_mouse_moves_right_and_up_when_it_moves_up() -> void:
	target.use_input = true
	var motion := InputEventMouseMotion.new()
	motion.screen_relative = Vector2(100, -50)
	get_viewport().push_input(motion)
	await wait_physics_frames(5)
	var sens := Tunables.f(&"camera", &"mouse_sens")
	assert_almost_eq(rig.yaw_deg, -100.0 * sens, 0.01)
	assert_almost_eq(rig.pitch_deg, 50.0 * sens, 0.01)
	var looking := -rig.camera.global_basis.z
	assert_gt(looking.x, 0.1)
	assert_gt(looking.y, 0.05)

func test_right_stick_turns_the_view_at_the_set_speed() -> void:
	target.use_input = true
	Input.action_press(&"look_right")
	var turned := rig.yaw_deg
	var ticks := Engine.get_physics_frames()
	await wait_physics_frames(60)
	turned -= rig.yaw_deg
	var seconds := (Engine.get_physics_frames() - ticks) / float(Engine.physics_ticks_per_second)
	Input.action_release(&"look_right")
	assert_almost_eq(turned / seconds, Tunables.f(&"camera", &"stick_sens"), 6.0)

func test_camera_looks_past_the_players_head_from_behind() -> void:
	rig.apply_look(Vector2(40, -20))
	await wait_physics_frames(3)
	var pivot := target.global_position + Vector3.UP * Tunables.f(&"camera", &"foot_height")
	var to_pivot := rig.camera.global_position.direction_to(pivot)
	assert_gt(to_pivot.dot(-rig.camera.global_basis.z), 0.999)
	assert_gt(Vector3(to_pivot.x, 0, to_pivot.z).normalized().dot(rig.forward_flat()), 0.999)
	assert_almost_eq(rig.camera.fov, Tunables.f(&"camera", &"foot_fov"), 0.01)

func test_collision_margin_applies_live() -> void:
	var wall := _static_box(Vector3(6, 4, 0.3))
	wall.global_position = target.global_position + Vector3(0, 2, 2.15)   # near face 2 m behind
	for margin: float in [0.05, 0.25]:
		Tunables.set_value(&"camera", &"collision_margin", margin)
		await wait_physics_frames(3)
		assert_almost_eq(rig.current_distance(), 2.0 - margin, 0.01)

func test_widest_margin_does_not_let_the_camera_through_a_wall_he_leans_on() -> void:
	var wall := _static_box(Vector3(6, 4, 0.3))
	wall.global_position = target.global_position + Vector3(0, 2, CharacterBase.RADIUS + 0.17)
	Tunables.set_value(&"camera", &"collision_margin", 0.6)
	await wait_physics_frames(3)
	assert_lt(rig.camera.global_position.z, wall.global_position.z - 0.15)

func test_vehicle_camera_waits_for_the_look_to_rest() -> void:
	Tunables.set_value(&"camera", &"recenter_delay", 0.5)
	_drive(Vector3(10, 0, 0))
	target.intent.look = Vector2(0.01, 0)
	await wait_physics_frames(120)
	target.intent.look = Vector2.ZERO
	var held := rig.yaw_deg
	assert_almost_eq(held, 0.0, 2.0)
	await wait_physics_frames(48)
	assert_almost_eq(rig.yaw_deg, held, 0.05)
	await wait_physics_frames(240)
	assert_gt(rig.forward_flat().dot(Vector3.RIGHT), 0.9)

func test_vehicle_camera_stays_put_when_barely_moving() -> void:
	Tunables.set_value(&"camera", &"recenter_delay", 0.0)
	for velocity: Vector3 in [Vector3.ZERO, Vector3(0.05, 0, 0.02), Vector3(0, -9, 0)]:
		var body := _drive(velocity)
		await wait_physics_frames(120)
		assert_almost_eq(rig.yaw_deg, 0.0, 0.01)
		body.free()

func test_zero_chase_lag_swings_at_once() -> void:
	Tunables.set_value(&"camera", &"recenter_delay", 0.0)
	Tunables.set_value(&"camera", &"chase_lag", 0.0)
	_drive(Vector3(10, 0, 0))
	await wait_physics_frames(3)
	assert_gt(rig.forward_flat().dot(Vector3.RIGHT), 0.999)

## The heading counts, not the way it is moving: backing up, sliding, or with its body pitched
## and rolled, the camera is behind the vehicle.
func test_chases_the_heading_and_not_the_velocity_or_the_lean() -> void:
	Tunables.set_value(&"camera", &"recenter_delay", 0.0)
	Tunables.set_value(&"camera", &"chase_lag", 0.0)
	for velocity: Vector3 in [Vector3(-10, 0, 0), Vector3(0, 0, 10), Vector3(7, 0, -7)]:
		var body := _drive(Vector3(10, 0, 0))    # facing +X
		body.linear_velocity = velocity
		body.rotation = Vector3(deg_to_rad(-20), body.rotation.y, deg_to_rad(15))
		await wait_physics_frames(3)
		assert_gt(rig.forward_flat().dot(Vector3.RIGHT), 0.9999, "moving %s" % velocity)
		assert_almost_eq(rig.pitch_deg, 0.0, 0.0001)
		body.free()

func test_chase_min_speed_decides_when_it_starts_to_chase() -> void:
	assert_almost_eq(Tunables.f(&"camera", &"chase_min_speed"), 1.5, 0.0001)
	Tunables.set_value(&"camera", &"recenter_delay", 0.0)
	Tunables.set_value(&"player", &"walk_speed", 0.5)    # no longer any of its business
	_drive(Vector3(1.4, 0, 0))
	await wait_physics_frames(60)
	assert_almost_eq(rig.yaw_deg, 0.0, 0.01)
	Tunables.set_value(&"camera", &"chase_min_speed", 1.3)
	await wait_physics_frames(240)
	assert_gt(rig.forward_flat().dot(Vector3.RIGHT), 0.99)

func test_player_still_steers_the_view_from_a_vehicle() -> void:
	_drive(Vector3(0, 0, -10))
	target.intent.look = Vector2(-1, 0)
	await wait_physics_frames(30)
	assert_gt(rig.yaw_deg, 25.0)
	assert_almost_eq(target.camera_yaw, rig.yaw_deg, 0.01)
	assert_almost_eq(rig.camera.fov, Tunables.f(&"camera", &"car_fov"), 0.01)

func test_a_vehicle_blocks_the_camera_unless_it_is_the_target() -> void:
	var body := _moving_body(Vector3.ZERO)
	body.global_position += Vector3(0, 0, 5)    # near face 2 m behind the player
	await wait_physics_frames(3)
	assert_lt(rig.current_distance(), 2.0)
	rig.target = body
	rig.apply_look(Vector2(0, 35))    # looking up, the camera sinks through its own vehicle
	await wait_physics_frames(3)
	assert_almost_eq(rig.current_distance(), 3.4, 0.1)
	rig.target = target
	rig.apply_look(Vector2(0, -35))
	await wait_physics_frames(3)
	assert_lt(rig.current_distance(), 2.0)

func test_limp_mode_follows_a_node_near_the_ground() -> void:
	var hips := Node3D.new()
	area.add_child(hips)
	hips.global_position = target.global_position + Vector3(3, 0.05, 0)
	rig.target = hips
	rig.mode = CameraRig.Mode.LIMP
	await wait_physics_frames(3)
	assert_almost_eq(rig.current_distance(), 4.5, 0.1)
	assert_almost_eq(rig.camera.global_position.x, hips.global_position.x, 0.01)

func test_survives_losing_its_target() -> void:
	var body := _drive(Vector3(10, 0, 0))
	await wait_physics_frames(3)
	var at := rig.global_position
	body.free()
	await wait_physics_frames(3)
	assert_almost_eq(rig.global_position, at, Vector3.ONE * 0.2)
	rig.target = null
	rig.mode = CameraRig.Mode.FOOT
	target.free()
	await wait_physics_frames(3)
	assert_almost_eq(rig.current_distance(), 3.4, 0.1)
