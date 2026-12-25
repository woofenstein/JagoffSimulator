extends GutTest
## Getting into a car, driving it, and getting out again.

const HZ := 120
## Level open ground, far from every kerb, prop and slope.
const OPEN := Vector3(0, 0, 22)
const DRIVE_ACTIONS: Array[StringName] = [&"accelerate", &"brake_reverse", &"steer_left", &"steer_right", &"handbrake"]

var area: TestArea
var car: RaycastCar
var player: Player
var rig: CameraRig


func before_each() -> void:
	Tunables.reset_to_defaults()
	area = TestArea.new()
	add_child_autofree(area)
	area.build()
	car = RaycastCar.new()
	area.add_child(car)
	player = Player.new()
	player.use_input = false
	area.add_child(player)
	rig = CameraRig.new()
	area.add_child(rig)
	rig.target = player
	_place_car(Transform3D(Basis.IDENTITY, OPEN))
	await _ticks(30)


func after_each() -> void:
	for action in DRIVE_ACTIONS + [&"interact"]:
		Input.action_release(action)
	Tunables.reset_to_defaults()


func _ticks(count: int) -> void:
	for i in count:
		await get_tree().physics_frame


## Parks the car on the surface at `surface`, with the player beside it.
func _place_car(surface: Transform3D) -> void:
	car.place(surface)
	_stand_beside_car(1.5)


## Stands `who` on the ground `distance` metres to the left of the middle of the car.
func _stand_beside_car(distance: float, who: Player = player) -> void:
	_stand_at(car.to_global(Vector3(-distance, 0, 0)), who)


func _stand_at(at: Vector3, who: CharacterBase = player) -> void:
	var ray := PhysicsRayQueryParameters3D.create(at + Vector3.UP, at + Vector3.DOWN * 3.0, Layers.WORLD)
	who.global_position = area.get_world_3d().direct_space_state.intersect_ray(ray)["position"]
	who.velocity = Vector3.ZERO


## `interact` pressed for one tick, and that tick run.
func _press_interact() -> void:
	await get_tree().physics_frame
	player.intent.interact = true
	await get_tree().physics_frame
	player.intent.interact = false


func _enter() -> void:
	_stand_beside_car(1.5)
	await _ticks(2)
	await _press_interact()
	assert_eq(player.vehicle, car, "he got in")


## Taps the handbrake: until he touches a pedal the car is held as if parked.
func _let_the_car_go() -> void:
	await _ticks(2)
	car.intent.handbrake = true
	await _ticks(2)
	car.intent.handbrake = false
	await _ticks(1)
	assert_false(car.is_held())


## Gets in by the real controls, with `action` down since before he pressed `interact`.
func _get_in_holding(action: StringName, strength: float = 1.0) -> void:
	player.use_input = true
	await get_tree().physics_frame
	Input.action_press(action, strength)
	await _ticks(12)
	Input.action_press(&"interact")
	await _ticks(2)
	Input.action_release(&"interact")
	assert_eq(player.vehicle, car, "he got in")


func _spawn_second_player_beside_car(distance: float) -> Player:
	var other := Player.new()
	other.use_input = false
	area.add_child(other)
	_stand_beside_car(distance, other)
	return other


func _person_at(at: Vector3) -> CharacterBase:
	var who := CharacterBase.new()
	who.position = at
	area.add_child(who)
	return who


func _static_box(size: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = Layers.WORLD
	body.collision_mask = 0
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	area.add_child(body)
	return body


func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


## The furthest `who` moves in one tick during the next `count`.
func _biggest_step(who: Node3D, count: int) -> float:
	var biggest := 0.0
	var last := who.global_position
	for i in count:
		await get_tree().physics_frame
		biggest = maxf(biggest, who.global_position.distance_to(last))
		last = who.global_position
	return biggest


# --- the brief's eight ---

func test_enters_a_parked_car_within_range() -> void:
	_stand_beside_car(1.5)
	watch_signals(player)
	await _press_interact()
	assert_eq(player.vehicle, car)
	assert_eq(car.driver, player)
	assert_false(car.parked)
	assert_eq(rig.mode, CameraRig.Mode.VEHICLE)
	assert_signal_emitted(player, "entered_vehicle")

func test_does_not_enter_from_too_far() -> void:
	_stand_beside_car(4.0)
	await _press_interact()
	assert_null(player.vehicle)

func test_cannot_exit_above_exit_speed() -> void:
	await _enter()
	car.intent.throttle = 1.0
	await wait_physics_frames(360)
	await _press_interact()
	assert_eq(player.vehicle, car)

func test_exits_on_the_drivers_side_and_car_holds() -> void:
	await _enter()
	await _press_interact()
	assert_null(player.vehicle)
	assert_true(car.parked)
	assert_eq(rig.mode, CameraRig.Mode.FOOT)
	var local := car.to_local(player.global_position)
	assert_lt(local.x, -0.9)                                  # left of the car
	assert_true(player.is_controllable())

func test_exits_on_the_other_side_when_the_door_is_blocked() -> void:
	await _enter()
	var wall := _static_box(Vector3(0.4, 3, 8))
	wall.global_position = car.to_global(Vector3(-1.4, 1.0, 0))
	await _press_interact()
	assert_null(player.vehicle)
	assert_gt(car.to_local(player.global_position).x, 0.9)

func test_exit_on_the_hill_leaves_the_car_in_place() -> void:
	_place_car(area.spawn_point(&"car_hill"))
	await _enter()
	await _press_interact()
	var p := car.global_position
	await wait_physics_frames(1200)
	assert_lt(car.global_position.distance_to(p), 0.1)

func test_cannot_enter_while_limp() -> void:
	_stand_beside_car(1.5)
	player.receive_hit(Vector3(600, 0, 0), player.global_position, self)
	await _press_interact()
	assert_null(player.vehicle)

func test_occupied_car_refuses_a_second_driver() -> void:
	await _enter()
	var other := _spawn_second_player_beside_car(1.5)
	assert_false(car.can_enter(other))
	assert_false(car.enter(other))
	assert_eq(car.driver, player)


# --- getting in ---

func test_cannot_enter_while_staggered() -> void:
	player.stagger(Vector3(100, 0, 0))
	await _press_interact()
	assert_null(player.vehicle)

func test_getting_in_ends_his_attack_and_his_run() -> void:
	player.velocity = Vector3(3, 0, 0)
	assert_true(player.attacker.start(&"shove"))
	await _press_interact()
	assert_eq(player.vehicle, car)
	assert_eq(player.attacker.phase, Attacker.Phase.IDLE)
	assert_eq(player.velocity, Vector3.ZERO)

func test_the_nearest_free_vehicle_is_the_one_he_gets_into() -> void:
	var second := RaycastCar.new()
	area.add_child(second)
	second.place(Transform3D(Basis.IDENTITY, OPEN + Vector3(-3.6, 0, 0)))
	_stand_at(OPEN + Vector3(-1.6, 0, 0))    # 0.7 m from the side of ours, 1.1 m from the other
	await _ticks(3)
	assert_eq(player.nearest_vehicle(), car)
	var other := _spawn_second_player_beside_car(1.5)
	assert_true(car.enter(other))
	assert_eq(player.nearest_vehicle(), second, "ours is taken")
	assert_true(second.enter(player))
	assert_null(player.nearest_vehicle(), "none is free")

func test_reaching_the_door_is_measured_with_interact_range() -> void:
	_stand_beside_car(3.2)    # 2.3 m from the side
	await _ticks(2)
	assert_null(player.nearest_vehicle())
	Tunables.set_value(&"player", &"interact_range", 2.6)
	assert_eq(player.nearest_vehicle(), car)

func test_the_door_area_is_on_the_interact_layer_and_looks_for_nothing() -> void:
	var areas := car.find_children("*", "Area3D", false, false)
	assert_eq(areas.size(), 1)
	assert_eq((areas[0] as Area3D).collision_layer, Layers.INTERACT)
	assert_eq((areas[0] as Area3D).collision_mask, 0)
	assert_false((areas[0] as Area3D).monitoring)

func test_holding_interact_acts_once() -> void:
	player.intent.interact = true
	await _ticks(10)
	assert_eq(player.vehicle, car)
	player.intent.interact = false
	await _ticks(2)
	player.intent.interact = true
	await _ticks(10)
	assert_null(player.vehicle)


# --- in the seat ---

func _bones_in_car() -> Dictionary:
	var skeleton := player.rig.skeleton
	var places := {}
	for bone in skeleton.get_bone_count():
		places[StringName(skeleton.get_bone_name(bone))] = car.to_local(
			skeleton.global_transform * skeleton.get_bone_global_pose(bone).origin)
	return places

func test_he_rides_in_his_seat_with_nothing_solid_and_faces_forward() -> void:
	await _enter()
	await _ticks(60)    # the sit pose fades in
	var in_car := _bones_in_car()
	assert_almost_eq(in_car[&"pelvis"], RaycastCar.DRIVER_HIPS, Vector3.ONE * 0.05)
	# The body has no windows, so none of him may stick out of it. His crown is 0.26 m from the
	# bone at the base of his head, and his soles 0.08 m from the one at his ankle.
	var up := car.global_basis.inverse() * player.rig.global_basis.y
	assert_lt((in_car[&"Head"] + up * 0.26).y, RaycastCar.HULL_TOP + RaycastCar.CABIN_SIZE.y)
	for foot: StringName in [&"foot_l", &"foot_r"]:
		assert_gt((in_car[foot] - up * 0.08).y, RaycastCar.BODY_BOTTOM)
	assert_true((player.get_node(^"Capsule") as CollisionShape3D).disabled)
	assert_true(car.is_ancestor_of(player))
	var seated := car.to_local(player.global_position)
	car.intent.throttle = 1.0
	car.intent.steer = 0.4
	await _ticks(240)
	assert_gt(car.global_position.distance_to(OPEN), 5.0)
	assert_almost_eq(car.to_local(player.global_position), seated, Vector3.ONE * 0.001)
	assert_almost_eq((car.global_basis.inverse() * player.rig.global_basis.z).x, 0.0, 0.001)
	assert_gt((-player.rig.global_basis.z).dot(-car.global_basis.z), 0.9, "facing forward, leaning back")

func test_a_new_driver_finds_a_clean_gearbox() -> void:
	await _enter()
	await _ticks(2)    # with the pedal up: one held from before he got in does not reverse
	car.intent.brake = 1.0
	await _ticks(90)
	assert_lt(car.forward_speed(), -0.5, "backing up")
	Tunables.set_value(&"car", &"exit_max_speed", 6.0)
	await _press_interact()
	assert_null(player.vehicle)
	await _ticks(240)
	assert_true(car.enter(player))
	assert_eq(car._drivetrain.gear, 1)
	assert_false(car._reversing)
	assert_eq(car.intent.brake, 0.0, "nor is the last driver's foot on a pedal")

## S walks him backwards on foot and is also the brake: held as he gets in, it holds the car.
func test_a_brake_held_from_before_he_got_in_does_not_reverse() -> void:
	await _get_in_holding(&"brake_reverse")
	var from := car.global_position
	await _ticks(120)
	assert_lt(car.global_position.distance_to(from), 0.05)
	Input.action_release(&"brake_reverse")
	await _ticks(2)
	Input.action_press(&"brake_reverse")
	await _ticks(120)
	assert_lt(car.forward_speed(), -0.5)

## Gets in on the hill and leaves the pedals alone for `wait` ticks. Returns where the car stood.
func _enter_on_the_hill(wait: int) -> Vector3:
	_place_car(area.spawn_point(&"car_hill"))
	await _ticks(120)
	var from := car.global_position
	await _enter()
	assert_false(car.parked)
	await _ticks(wait)
	return from

func test_on_the_hill_the_car_is_held_until_he_touches_a_pedal() -> void:
	var from := await _enter_on_the_hill(5 * HZ)
	gut.p("moved %.4f m in 5 s, hands off" % car.global_position.distance_to(from))
	assert_lt(car.global_position.distance_to(from), 0.1)
	assert_true(car.can_exit())
	await _press_interact()
	assert_null(player.vehicle)
	assert_true(car.parked)
	await _ticks(2 * HZ)
	assert_lt(car.global_position.distance_to(from), 0.1)
	assert_true(car.sleeping)

func test_on_the_hill_accelerating_drives_off_without_rolling_back() -> void:
	var from := await _enter_on_the_hill(HZ)
	car.intent.throttle = 1.0
	var uphill := -car.global_basis.z
	var back := 0.0
	for i in 3 * HZ:
		await get_tree().physics_frame
		back = maxf(back, -(car.global_position - from).dot(uphill))
	gut.p("rolled back %.4f m, then %.2f m/s after 3 s" % [back, car.forward_speed()])
	assert_lt(back, 0.02)
	assert_gt(car.forward_speed(), 4.0)
	assert_gt(car.global_position.y - from.y, 1.0)

func test_on_the_hill_a_fresh_brake_press_backs_down() -> void:
	var from := await _enter_on_the_hill(HZ)
	car.intent.brake = 0.3
	await _ticks(2 * HZ)
	gut.p("a third of the pedal: %.2f m/s after 2 s" % car.forward_speed())
	assert_lt(car.forward_speed(), -1.0)
	assert_true(car._reversing)
	car.intent.brake = 0.0
	car.intent.throttle = 1.0    # backing up, this is the brake
	var stopped := false
	for i in 4 * HZ:
		await get_tree().physics_frame
		stopped = stopped or car.forward_speed() > -0.1
	assert_true(stopped, "and he can stop it")
	car.place(area.spawn_point(&"car_hill"))
	car.release_driver(car.exit_transform())
	from = await _enter_on_the_hill(HZ)
	car.intent.brake = 1.0
	await _ticks(2 * HZ)
	gut.p("the whole pedal: %.2f m/s after 2 s" % car.forward_speed())
	assert_between(car.forward_speed(), -16.0, -4.0)

func test_on_the_hill_a_tap_of_the_handbrake_lets_it_roll() -> void:
	var from := await _enter_on_the_hill(HZ)
	car.intent.handbrake = true
	await _ticks(12)
	assert_lt(car.global_position.distance_to(from), 0.1)
	car.intent.handbrake = false
	await _ticks(2 * HZ)
	assert_lt(car.forward_speed(), -1.0)
	assert_gt(car.global_position.distance_to(from), 1.0)

## Nor does letting go of what was down before he got in: only a press of his in the car counts.
func test_on_the_hill_what_was_held_down_as_he_got_in_does_not_let_it_roll() -> void:
	for action: StringName in [&"accelerate", &"brake_reverse", &"handbrake"]:
		_place_car(area.spawn_point(&"car_hill"))
		await _ticks(120)
		var from := car.global_position
		await _get_in_holding(action)
		await _ticks(HZ)
		assert_lt(car.global_position.distance_to(from), 0.1, "%s held" % action)
		Input.action_release(action)
		await _ticks(HZ)
		assert_lt(car.global_position.distance_to(from), 0.1, "%s let go" % action)
		assert_true(car.is_held())
		Input.action_press(action)
		await _ticks(12)
		Input.action_release(action)
		await _ticks(HZ)
		assert_false(car.is_held())
		assert_gt(car.global_position.distance_to(from), 0.5, "%s pressed afresh" % action)
		player.use_input = false
		car.release_driver(car.exit_transform())
		await _ticks(2)

## W also walks him up to the car, and the right trigger makes him run to it.
func test_on_the_hill_walking_up_with_accelerate_down_does_not_let_it_roll() -> void:
	for hold: Array in [[1.0, 0.05], [1.0, 0.2], [1.0, 0.5], [0.3, 0.5]]:
		_place_car(area.spawn_point(&"car_hill"))
		await _ticks(120)
		var from := car.global_position
		await _get_in_holding(&"accelerate", hold[0])
		await _ticks(roundi(hold[1] * HZ))
		Input.action_release(&"accelerate")
		await _ticks(3 * HZ)
		var what := "strength %.1f, let go after %.2f s" % hold
		gut.p("%s: moved %.4f m" % [what, car.global_position.distance_to(from)])
		assert_lt(car.global_position.distance_to(from), 0.1, what)
		assert_true(car.can_exit(), what)
		player.use_input = false
		car.release_driver(car.exit_transform())
		await _ticks(2)

func test_on_the_hill_accelerate_held_throughout_drives_off_only_when_pressed_again() -> void:
	_place_car(area.spawn_point(&"car_hill"))
	await _ticks(120)
	var from := car.global_position
	await _get_in_holding(&"accelerate")
	await _ticks(2 * HZ)
	assert_lt(car.global_position.distance_to(from), 0.01)
	Input.action_release(&"accelerate")
	await _ticks(6)
	Input.action_press(&"accelerate")
	await _ticks(3 * HZ)
	assert_gt(car.forward_speed(), 4.0)
	assert_gt(car.global_position.y - from.y, 1.0)

## Letting the car go with something else does not turn the old press into a new one.
func test_accelerate_held_from_before_does_not_drive_off_after_a_tap_of_the_handbrake() -> void:
	await _get_in_holding(&"accelerate")
	var from := car.global_position
	Input.action_press(&"handbrake")
	await _ticks(6)
	Input.action_release(&"handbrake")
	await _ticks(HZ)
	assert_false(car.is_held())
	assert_lt(car.global_position.distance_to(from), 0.05)

func test_a_brake_held_from_before_does_not_reverse_after_a_touch_of_the_throttle() -> void:
	await _get_in_holding(&"brake_reverse")
	await _ticks(30)
	Input.action_press(&"accelerate", 0.4)
	await _ticks(6)
	Input.action_release(&"accelerate")
	await _ticks(HZ)
	assert_false(car.is_held())
	assert_false(car._reversing)
	assert_lt(car.speed(), 0.05)

func test_on_the_flat_it_does_not_creep_and_then_drives_off() -> void:
	await _ticks(120)
	var from := car.global_position
	await _enter()
	await _ticks(3 * HZ)
	assert_lt(car.global_position.distance_to(from), 0.001)
	car.intent.throttle = 1.0
	await _ticks(2 * HZ)
	gut.p("%.2f m/s after 2 s" % car.forward_speed())
	assert_between(car.forward_speed(), 4.0, 14.0)

func test_the_driving_actions_drive_it_and_drink_changes_nothing() -> void:
	var ended: Array[Transform3D] = []
	for level: float in [0.0, 1.0]:
		Tunables.set_value(&"drunk", &"level", level)
		Tunables.set_value(&"drunk", &"stumble_chance", 2.0)
		car.parked = false
		car.place(Transform3D(Basis.IDENTITY, OPEN))
		assert_true(car.enter(player))
		player.use_input = true
		await get_tree().physics_frame
		Input.action_press(&"accelerate")
		Input.action_press(&"steer_right", 0.3)
		await _ticks(240)
		ended.append(car.global_transform)
		Input.action_release(&"accelerate")
		Input.action_release(&"steer_right")
		player.use_input = false
		car.release_driver(Transform3D(Basis.IDENTITY, OPEN + Vector3(-1.5, 0, 0)))
		await _ticks(5)
	assert_gt(ended[0].origin.distance_to(OPEN), 5.0)
	assert_gt(ended[0].origin.x, 0.5, "and steered right")
	assert_almost_eq(ended[1].origin, ended[0].origin, Vector3.ONE * 0.05)

func test_nobody_aboard_or_a_driver_without_input_leaves_the_intent_alone() -> void:
	Input.action_press(&"accelerate")
	await _ticks(5)
	assert_eq(car.intent.throttle, 0.0)
	await _enter()
	await _ticks(5)
	assert_eq(car.intent.throttle, 0.0)

func test_nothing_that_hits_a_seated_driver_moves_or_floors_him() -> void:
	await _enter()
	var seated := car.to_local(player.global_position)
	watch_signals(player)
	player.receive_hit(Vector3(900, 0, 0), player.global_position + Vector3.UP, self)
	player.receive_impact(Vector3(12, 0, 0), player.global_position + Vector3.UP, car)
	player.stagger(Vector3(200, 0, 0))
	await _ticks(10)
	assert_eq(player.knockdown.state, Knockdown.State.STANDING)
	assert_signal_not_emitted(player, "staggered")
	assert_almost_eq(car.to_local(player.global_position), seated, Vector3.ONE * 0.001)

## A driver has no capsule: whoever stands up where it would be has nobody to part from.
func test_a_seated_driver_neither_shoves_nor_is_shoved() -> void:
	await _enter()
	var seated := car.to_local(player.global_position)
	var by := _person_at(car.to_global(Vector3(-0.925 - 0.4, 0, 0.3)) * Vector3(1, 0, 1))
	await _ticks(5)
	var from := by.global_position
	by.part_from_those_he_overlaps()
	await _ticks(60)
	assert_lt(by.global_position.distance_to(from), 0.005, "standing at the door")
	# As close as nobody but a rider on something open could be: right on top of him.
	by.global_position = player.global_position + Vector3(0.1, 0, 0)
	by.part_from_those_he_overlaps()
	assert_eq(by.get_collision_exceptions().size(), 0, "not parting from an invisible man")
	assert_eq(player.get_collision_exceptions().size(), 0)
	await _ticks(30)
	assert_almost_eq(car.to_local(player.global_position), seated, Vector3.ONE * 0.001)

func test_getting_in_while_parting_from_someone_ends_it() -> void:
	var by := _person_at(player.global_position + Vector3(0.1, 0, 0))
	player.part_from_those_he_overlaps()
	assert_eq(by.get_collision_exceptions().size(), 1)
	assert_true(car.enter(player))
	assert_eq(by.get_collision_exceptions().size(), 0)
	assert_eq(player.get_collision_exceptions().size(), 0)

func test_a_pedestrian_walks_round_a_car_with_a_driver_in_it() -> void:
	await _enter()
	car.intent.handbrake = true
	var from := OPEN + Vector3(-5, 0, 0.5)
	var ped := Pedestrian.new()
	ped.route = PackedVector3Array([from, OPEN + Vector3(5, 0, 0.5)])
	ped.route_index = 1
	ped.position = from
	area.add_child(ped)
	var at := car.global_position
	var closest := INF
	for i in 25 * HZ:
		await get_tree().physics_frame
		var local := car.to_local(ped.global_position)
		var gap := Vector2(maxf(absf(local.x) - 0.925, 0.0), maxf(absf(local.z) - 2.3, 0.0)).length()
		closest = minf(closest, gap)
		if ped.route_index == 0:
			break
	assert_eq(ped.route_index, 0, "he got to the other side")
	assert_gt(closest, 0.25, "going round it, not through")
	assert_lt(car.global_position.distance_to(at), 0.05)


# --- getting out ---

func test_he_stands_exactly_at_the_exit_point_facing_the_cars_way() -> void:
	for surface: Transform3D in [Transform3D(Basis(Vector3.UP, 0.7), OPEN), area.spawn_point(&"car_hill"),
			area.spawn_point(&"car_cross"), area.spawn_point(&"car_straight")]:
		_place_car(surface)
		await _ticks(60)
		assert_true(car.enter(player))
		await _ticks(2)
		var to := car.exit_transform()
		watch_signals(player)
		assert_true(car.exit())
		assert_signal_emitted(player, "left_vehicle")
		assert_almost_eq(player.global_position, to.origin, Vector3.ONE * 0.001)
		assert_eq(player.global_basis, Basis.IDENTITY)
		var nose := -car.global_basis.z
		assert_almost_eq(Vector3.FORWARD.rotated(Vector3.UP, player.facing_yaw),
			Vector3(nose.x, 0, nose.z).normalized(), Vector3.ONE * 0.001)
		assert_almost_eq(car.to_local(player.global_position).x, -1.5, 0.05)
		assert_eq(player.get_parent(), area)
		var step := await _biggest_step(player, 60)
		gut.p("largest step in the half second after getting out: %.4f m" % step)
		assert_lt(step, 0.005)
		assert_true(player.is_on_floor())
		assert_lt(_flat(player.global_position, to.origin), 0.01)
		assert_eq(player.rig._action, &"", "on his feet, not sitting")

## The can is 1.5 cm from where he will stand.
func test_getting_out_next_to_a_trash_can_leaves_it_alone() -> void:
	await _enter()
	var can := LooseProp.make(&"trash_can")
	can.position = car.to_global(Vector3(-1.5 - CharacterBase.RADIUS - 0.3 - 0.015, 0, 0)) * Vector3(1, 0, 1) \
		+ Vector3.UP * (can.half_height + 0.002)
	area.add_child(can)
	await _ticks(60)
	var from := can.global_position
	await _press_interact()
	assert_lt(car.to_local(player.global_position).x, -0.9, "on that side")
	await _ticks(60)
	assert_lt(can.global_position.distance_to(from), 0.02)

## However far he is put from the car, he is put there: a body moved in the physics world is swept
## there and bats away what it meets.
func test_he_is_not_swept_through_what_lies_between_the_car_and_where_he_is_put() -> void:
	await _enter()
	var can := LooseProp.make(&"trash_can")
	can.position = OPEN + Vector3(-3.0, can.half_height + 0.002, 0)
	area.add_child(can)
	await _ticks(60)
	var from := can.global_position
	car.release_driver(Transform3D(Basis.IDENTITY, OPEN + Vector3(-6.0, 0, 0)))
	await _ticks(60)
	assert_almost_eq(player.global_position, OPEN + Vector3(-6.0, 0, 0), Vector3.ONE * 0.01)
	assert_lt(can.global_position.distance_to(from), 0.02)

func test_getting_out_lets_go_of_the_controls() -> void:
	await _enter()
	car.intent.steer = 1.0
	car.intent.throttle = 0.1
	await _press_interact()
	assert_eq(car.intent.throttle, 0.0)
	assert_eq(car.intent.steer, 0.0)
	assert_null(car.driver)

func test_getting_out_of_a_rolling_car_stops_it() -> void:
	await _enter()
	await _let_the_car_go()
	car.linear_velocity = -car.global_basis.z * 1.8
	await _press_interact()
	assert_null(player.vehicle)
	await _ticks(120)
	var p := car.global_position
	await _ticks(120)
	assert_eq(car.global_position, p)
	assert_true(car.sleeping)

func test_exit_max_speed_applies_live() -> void:
	await _enter()
	car.linear_velocity = -car.global_basis.z * 3.0
	assert_false(car.can_exit())
	Tunables.set_value(&"car", &"exit_max_speed", 4.0)
	assert_true(car.can_exit())

func test_gets_out_at_the_back_if_both_sides_are_blocked_and_not_at_all_if_that_is_too() -> void:
	await _enter()
	for side: float in [-1.4, 1.4]:
		_static_box(Vector3(0.4, 3, 8)).global_position = car.to_global(Vector3(side, 1.0, 0))
	var back := _static_box(Vector3(6, 3, 0.4))
	back.global_position = car.to_global(Vector3(0, 1.0, 3.0))
	await _ticks(2)
	assert_false(car.can_exit())
	await _press_interact()
	assert_eq(player.vehicle, car)
	assert_false(car.parked)
	assert_eq(rig.mode, CameraRig.Mode.VEHICLE)
	back.global_position.z += 20.0
	await _ticks(2)
	await _press_interact()
	assert_null(player.vehicle)
	assert_almost_eq(car.to_local(player.global_position).z, 3.0, 0.05)

func test_does_not_get_out_through_a_thin_wall() -> void:
	await _enter()
	var fence := _static_box(Vector3(0.05, 3, 8))    # room for him to stand on its far side
	fence.global_position = car.to_global(Vector3(-1.05, 1.0, 0))
	await _press_interact()
	assert_gt(car.to_local(player.global_position).x, 0.9)

func test_does_not_get_out_over_a_drop() -> void:
	var deck := _static_box(Vector3(5, 1.2, 8))
	deck.global_position = OPEN + Vector3(1.4, 0.6, 0)    # its left edge 1.1 m left of the car's middle
	await _ticks(2)
	car.place(Transform3D(Basis.IDENTITY, OPEN + Vector3(0, 1.2, 0)))
	await _ticks(60)
	assert_true(car.enter(player))
	await _press_interact()
	assert_null(player.vehicle)
	assert_gt(car.to_local(player.global_position).x, 0.9)
	assert_almost_eq(player.global_position.y, 1.2, 0.02)

func test_someone_at_the_door_sends_him_to_the_other_side() -> void:
	await _enter()
	var by := _person_at(car.exit_transform().origin)
	await _ticks(3)
	await _press_interact()
	assert_gt(car.to_local(player.global_position).x, 0.9)
	assert_lt(await _biggest_step(by, 30), 0.001)

func test_with_people_on_every_side_he_gets_out_and_they_slide_apart() -> void:
	await _enter()
	var door := _person_at(car.exit_transform().origin + Vector3(-0.1, 0, 0))
	_person_at(car.to_global(Vector3(1.5, 0, 0.0)) * Vector3(1, 0, 1))
	_person_at(car.to_global(Vector3(0, 0, 3.0)) * Vector3(1, 0, 1))
	await _ticks(3)
	await _press_interact()
	assert_null(player.vehicle)
	assert_lt(car.to_local(player.global_position).x, -0.9)
	var step := await _biggest_step(door, 60)
	assert_between(step, 0.005, 0.02)
	assert_gt(_flat(door.global_position, player.global_position), 0.64)

func test_gets_out_of_a_car_on_its_roof_or_its_side() -> void:
	for roll: float in [PI, PI / 2.0, -PI / 2.0]:
		assert_true(car.enter(player))
		await _let_the_car_go()
		car.global_transform = Transform3D(Basis(Vector3.BACK, roll), OPEN + Vector3(0, 1.2, 0))
		car.force_update_transform()
		car.linear_velocity = Vector3.ZERO
		car.angular_velocity = Vector3.ZERO
		await _ticks(180)
		assert_lt(car.global_basis.y.y, 0.3, "it stayed over")
		await _press_interact()
		assert_null(player.vehicle)
		assert_eq(player.global_basis, Basis.IDENTITY)
		assert_almost_eq(_flat(player.global_position, car.global_position), 1.5, 0.05)
		await _ticks(30)
		assert_almost_eq(player.global_position.y, 0.0, 0.02)

## A capsule put down on the road close to a kerb's face overlaps it and is thrown out by up to
## 0.08 m in a tick. Getting out has to put him where one really rests, wherever the kerb is.
func test_getting_out_beside_a_kerb_does_not_throw_him() -> void:
	var worst := 0.0
	for i in 15:
		var from_kerb := -0.35 + 0.05 * i    # of the exit point; positive is on the road
		# Facing west, so that the driver's side is the south kerb.
		var z := TestArea.ROAD_HALF - from_kerb - 1.5
		car.place(Transform3D(Basis(Vector3.UP, PI / 2.0), Vector3(-30, TestArea.CURB_H, z)))
		await _ticks(40)
		assert_true(car.enter(player))
		await _ticks(2)
		assert_true(car.exit())
		assert_almost_eq(car.to_local(player.global_position).x, -1.5, 0.05, "beside the kerb, not round the car")
		var step := await _biggest_step(player, 60)
		worst = maxf(worst, step)
		assert_true(player.is_on_floor(), "%.2f m from the kerb" % from_kerb)
	gut.p("largest step after getting out beside a kerb: %.4f m" % worst)
	assert_lt(worst, 0.02)


## His ragdoll and its bones left the scene and came back with him.
func test_he_can_be_knocked_down_and_get_up_after_a_ride() -> void:
	await _enter()
	await _ticks(30)
	await _press_interact()
	var from := player.global_position
	await _ticks(5)
	player.receive_hit(Vector3(-460, 0, 0), from + Vector3.UP, self)
	assert_eq(player.knockdown.state, Knockdown.State.LIMP)
	var furthest := 0.0
	var ticks := 0
	while player.knockdown.state != Knockdown.State.STANDING and ticks < 8 * HZ:
		await get_tree().physics_frame
		furthest = maxf(furthest, _flat(player.global_position, from))
		ticks += 1
	assert_eq(player.knockdown.state, Knockdown.State.STANDING)
	assert_between(furthest, 0.5, 8.0)
	assert_true(player.is_controllable())


# --- a parked car and people on foot ---

func test_walking_into_a_parked_car_on_the_hill_and_leaning_on_it_does_not_move_it() -> void:
	car.place(area.spawn_point(&"car_hill"))
	_stand_at(car.to_global(Vector3(-3, 0, 0)))
	await _ticks(240)
	assert_true(car.sleeping)
	var p := car.global_position
	rig.yaw_deg = -90.0    # +X, at the car's side
	player.intent.move = Vector2(0, 1)
	player.intent.run = true
	await _ticks(2 * HZ)
	assert_almost_eq(car.to_local(player.global_position).x, -0.925 - CharacterBase.RADIUS, 0.05, "he is at the car")
	await _ticks(5 * HZ)
	assert_almost_eq(car.to_local(player.global_position).x, -0.925 - CharacterBase.RADIUS, 0.05, "leaning on it")
	assert_lt(car.global_position.distance_to(p), 0.1)
	player.intent.move = Vector2(0, -1)
	await _ticks(2 * HZ)
	assert_lt(car.to_local(player.global_position).x, -3.0, "he walked away")
	assert_true(car.sleeping)
	assert_lt(car.global_position.distance_to(p), 0.1)


# --- the camera ---

func test_the_camera_follows_the_car_and_comes_back_to_him() -> void:
	await _enter()
	assert_eq(rig.target, car)
	await _ticks(2)
	assert_almost_eq(rig.global_position, car.global_position, Vector3.ONE * 0.05)
	await _press_interact()
	assert_eq(rig.target, player)
	await _ticks(2)
	assert_almost_eq(rig.global_position, player.global_position, Vector3.ONE * 0.01)

func test_a_rig_that_has_moved_to_another_player_ignores_the_first() -> void:
	var other := _spawn_second_player_beside_car(3.0)
	rig.target = other
	rig.target = player
	rig.target = other
	await _press_interact()
	assert_eq(player.vehicle, car)
	assert_eq(rig.mode, CameraRig.Mode.FOOT)
	assert_eq(rig.target, other)

func test_the_camera_stays_behind_a_car_that_backs_up() -> void:
	await _enter()
	await _ticks(2)
	car.intent.brake = 1.0
	await _ticks(5 * HZ)
	assert_lt(car.forward_speed(), -3.0)
	assert_gt(rig.forward_flat().dot(-car.global_basis.z), 0.99)
