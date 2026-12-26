extends GutTest
## Riding a bike, falling off it, and leaving it standing.

const HZ := 120
## Level open ground far from the streets, the ramps and every prop, facing -Z.
const OPEN := Vector3(380, 0, 20)
## Clear of the potholes on the way down.
const HILL_TOP := Vector2(-3.6, -118)

var area: TestArea
var bike: Bike
var player: Player
## Times the player has gone limp.
var _falls := 0


func before_each() -> void:
	Tunables.reset_to_defaults()
	area = TestArea.new()
	add_child_autofree(area)
	area.build()
	bike = Bike.new()
	area.add_child(bike)
	player = Player.new()
	player.use_input = false
	player.rng.seed = 1
	area.add_child(player)
	_falls = 0
	player.knockdown.went_limp.connect(func() -> void: _falls += 1)
	_place_bike(Transform3D(Basis.IDENTITY, OPEN))
	await _ticks(30)


func after_all() -> void:
	Tunables.reset_to_defaults()


func _ticks(count: int) -> void:
	for i in count:
		await get_tree().physics_frame


## Parks the bike on the surface at `surface`, with the player beside it.
func _place_bike(surface: Transform3D) -> void:
	bike.place(surface)
	player.global_position = _ground(bike.to_global(Vector3(-0.9, 0, 0)))
	player.velocity = Vector3.ZERO


func _ground(at: Vector3) -> Vector3:
	var ray := PhysicsRayQueryParameters3D.create(at + Vector3.UP, at + Vector3.DOWN * 3.0, Layers.WORLD)
	return area.get_world_3d().direct_space_state.intersect_ray(ray)["position"]


## On the hill road at `x`, `z`, turned `turn` radians to the left from facing straight up it.
func _on_hill(x: float, z: float, turn: float) -> Transform3D:
	var from := Vector3(x, 60, z)
	var hit := area.get_world_3d().direct_space_state.intersect_ray(
		PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 80.0, Layers.WORLD))
	var normal: Vector3 = hit["normal"]
	var back := Vector3.BACK.rotated(Vector3.UP, turn).slide(normal).normalized()
	return Transform3D(Basis(normal.cross(back), normal, back), hit["position"])


func _place_bike_at_hill_top_facing_down() -> void:
	_place_bike(_on_hill(HILL_TOP.x, HILL_TOP.y, PI))


## The player gets on by the controls.
func _mount() -> void:
	await _ticks(2)
	player.intent.interact = true
	await _ticks(1)
	player.intent.interact = false
	await _ticks(1)
	assert_eq(player.vehicle, bike, "he got on")


## Holds these controls for `seconds`, or until he is off the bike. The bike stands held until
## its rider presses something, so when he is to press nothing he taps the handbrake first.
func _ride(throttle: float, brake: float, steer: float, seconds: float) -> void:
	await get_tree().physics_frame
	if bike.is_held() and throttle <= 0.0 and brake <= 0.0:
		bike.intent.handbrake = true
		await _ticks(2)
		bike.intent.handbrake = false
	bike.intent.throttle = throttle
	bike.intent.brake = brake
	bike.intent.steer = steer
	for i in roundi(seconds * HZ):
		await get_tree().physics_frame
		if bike.driver == null:
			return


func _dismount_when_slow() -> void:
	var ticks := 0
	while not bike.can_exit() and ticks < 6 * HZ:
		await _ride(0, 1, 0, 0.05)
		ticks += 7
	player.intent.interact = true
	await _ticks(2)
	player.intent.interact = false
	assert_null(player.vehicle, "he got off")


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


## A wall across the way with its near face `ahead` metres in front of the middle of the bike.
func _wall_ahead(ahead: float) -> StaticBody3D:
	var wall := _static_box(Vector3(12, 3, 0.5))
	wall.global_position = _ahead(ahead + 0.25) + Vector3.UP * 1.5
	return wall


## Waits until `who` is standing again. Fails the test on timeout.
func _wait_for_standing(who: CharacterBase, max_s: float) -> void:
	for i in roundi(max_s * HZ):
		if who.knockdown.state == Knockdown.State.STANDING:
			return
		await get_tree().physics_frame
	fail_test("still not standing after %.1f s" % max_s)


## Pedals on level ground until the bike goes at `speed`, which it then keeps.
func _pedal_up_to(speed: float) -> void:
	Tunables.set_value(&"bike", &"top_speed", speed)
	await _ride(1, 0, 0, 2.0 + speed * 0.5)
	assert_almost_eq(bike.forward_speed(), speed, 0.1)


## A point on the ground `ahead` metres in front of the middle of the bike.
func _ahead(ahead: float, right: float = 0.0) -> Vector3:
	return bike.to_global(Vector3(right, -Bike.WHEEL_RADIUS, -ahead))


func _prop_ahead(kind: StringName, ahead: float) -> LooseProp:
	var prop := LooseProp.make(kind)
	area.add_child(prop)
	prop.global_position = _ahead(ahead) + Vector3.UP * (prop.half_height + 0.005)
	return prop


func _car(surface: Transform3D) -> RaycastCar:
	var car := RaycastCar.new()
	area.add_child(car)
	car.parked = false
	car.place(surface)
	return car


func _uprightness() -> float:
	return bike.global_transform.basis.y.dot(Vector3.UP)


## `car` is about to run into him: it throws him once, and he gets up again.
func _is_thrown_by(car: RaycastCar, what: String) -> void:
	await _ride(1, 0, 0, 2.5)
	assert_null(player.vehicle, "off the bike: " + what)
	assert_true(bike.parked, "nobody left riding it: " + what)
	assert_eq(player.knockdown.state, Knockdown.State.LIMP, what)
	car.intent.brake = 1.0
	await _wait_for_standing(player, 9.0)
	assert_eq(_falls, 1, "thrown once: " + what)


## Sine of the angle the body leans sideways.
func _roll() -> float:
	return absf(bike.global_transform.basis.x.y)


## True while part of `body` is inside the bike's own shapes.
func _overlaps_bike(mask: int, deeper_than: float) -> bool:
	for child in bike.get_children():
		var part := child as CollisionShape3D
		if part == null:
			continue
		var shape := BoxShape3D.new()
		shape.size = ((part.shape as BoxShape3D).size - Vector3.ONE * deeper_than * 2.0).max(Vector3.ONE * 0.02)
		var query := PhysicsShapeQueryParameters3D.new()
		query.shape = shape
		query.transform = part.global_transform
		query.collision_mask = mask
		query.exclude = [bike.get_rid()]
		if not area.get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty():
			return true
	return false


# --- the brief's seven ---

func test_mount_pedal_and_reach_top_speed() -> void:
	await _mount()
	assert_eq(player.vehicle, bike)
	await _ride(1, 0, 0, 8.0)
	assert_almost_eq(bike.forward_speed(), 9.0, 0.8)


func test_steers() -> void:
	await _mount()
	await _ride(1, 0, 0, 3.0)
	var yaw0 := bike.rotation.y
	await _ride(1, 0, 1, 1.5)
	assert_lt(bike.rotation.y, yaw0 - 0.3)


func test_stays_upright_while_ridden_and_while_parked() -> void:
	await _mount()
	await _ride(1, 0, 0.6, 4.0)
	assert_gt(bike.global_transform.basis.y.dot(Vector3.UP), 0.98)
	await _dismount_when_slow()
	await wait_physics_frames(600)
	assert_gt(bike.global_transform.basis.y.dot(Vector3.UP), 0.98)


func test_coasts_downhill_faster_than_pedalling_speed() -> void:
	_place_bike_at_hill_top_facing_down()
	await _mount()
	await _ride(0, 0, 0, 9.0)
	assert_gt(bike.forward_speed(), 9.5)


func test_brakes_to_a_stop() -> void:
	await _mount()
	await _ride(1, 0, 0, 5.0)
	await _ride(0, 1, 0, 5.0)
	assert_lt(bike.speed(), 0.3)


func test_crash_throws_the_rider_who_gets_up() -> void:
	await _mount()
	var wall := _static_box(Vector3(8, 3, 0.5))
	wall.global_position = bike.global_position + (-bike.global_transform.basis.z) * 25.0 + Vector3.UP
	watch_signals(bike)
	await _ride(1, 0, 0, 6.0)
	assert_signal_emitted(bike, "crashed")
	assert_null(player.vehicle)
	assert_eq(player.knockdown.state, Knockdown.State.LIMP)
	await _wait_for_standing(player, 9.0)
	await _ticks(2 * HZ)
	assert_eq(_falls, 1, "his own bike does not knock him about again")
	assert_signal_emit_count(bike, "crashed", 1)


func test_dismount_leaves_the_player_standing_beside_it() -> void:
	await _mount()
	await _dismount_when_slow()
	assert_null(player.vehicle)
	assert_true(player.is_controllable())
	assert_between(player.global_position.distance_to(bike.global_position), 0.5, 2.0)


# --- falling off, and not falling off ---

func test_the_rider_is_thrown_ahead_with_the_speed_the_bike_had() -> void:
	await _mount()
	await _pedal_up_to(9.0)
	_wall_ahead(6.0)
	var before: Array[Vector3] = []
	bike.crashed.connect(func(velocity: Vector3) -> void: before.append(velocity))
	await _ride(1, 0, 0, 2.0)
	assert_eq(before.size(), 1)
	assert_almost_eq(before[0].length(), 9.0, 0.3, "what it was doing before the crash")
	assert_true(bike.parked)
	assert_false(_overlaps_bike(Layers.RAGDOLL, 0.02), "he comes off clear of the bike")
	var hips := player.knockdown.hips_position()
	assert_lt(absf(bike.to_local(hips).x), 0.3, "over the handlebars, not off to the side")
	await _ticks(6)
	var his := (player.knockdown.hips_position() - hips) / (6.0 / HZ)
	assert_gt(-his.z, 4.0, "he goes on the way he was going")
	assert_lt(-his.z, 11.0, "and no faster")


func test_a_crash_puts_him_down_however_light_the_sliders_make_him() -> void:
	Tunables.set_value(&"ragdoll", &"body_mass", 40.0)
	for turn: float in [0.0, 0.3, 0.7, 1.1, 1.9, 2.6]:
		_place_bike(Transform3D(Basis(Vector3.UP, turn), OPEN))
		await _ticks(10)
		await _mount()
		await _pedal_up_to(5.0)
		var wall := _wall_ahead(5.0)
		wall.rotation.y = turn
		await _ride(1, 0, 0, 2.0)
		assert_eq(player.knockdown.state, Knockdown.State.LIMP, "turned %.1f" % turn)
		wall.queue_free()
		await _wait_for_standing(player, 9.0)
		Tunables.set_value(&"bike", &"top_speed", 9.0)


func test_a_crash_with_no_room_over_the_bike_puts_him_off_beside_it() -> void:
	await _mount()
	await _pedal_up_to(6.0)
	_wall_ahead(6.0)
	var roof := _static_box(Vector3(8, 0.2, 14))
	roof.global_position = _ahead(2.0) + Vector3.UP * 2.3
	await _ride(1, 0, 0, 2.0)
	assert_null(player.vehicle)
	var hips := bike.to_local(player.knockdown.hips_position())
	assert_gt(Vector2(hips.x, hips.z).length(), 0.5, "beside it")
	assert_lt(hips.y, 1.2, "and not in the roof")
	await _wait_for_standing(player, 9.0)


func test_a_slow_bump_into_a_wall_does_not_throw_him() -> void:
	await _mount()
	_wall_ahead(2.2)
	await _ride(1, 0, 0, 2.0)
	assert_eq(player.vehicle, bike)
	assert_lt(bike.speed(), 0.1, "the wall stopped it")


func test_he_can_get_away_from_a_wall_without_reverse() -> void:
	await _mount()
	var wall := _wall_ahead(2.2)
	await _ride(1, 0, 0, 2.0)
	await _ride(1, 0, 1, 3.0)
	await _ride(1, 0, 0, 1.0)
	assert_gt(bike.speed(), 2.0)
	assert_gt(bike.global_position.z - wall.global_position.z, 2.0)


func test_with_a_brake_on_he_does_not_turn_it_on_the_spot() -> void:
	await _mount()
	for control: StringName in [&"brake", &"handbrake"]:
		var yaw := bike.rotation.y
		await _ride(1, 0, 1, 0.0)
		bike.intent.brake = 1.0 if control == &"brake" else 0.0
		bike.intent.handbrake = control == &"handbrake"
		var turned := 0.0
		for i in 2 * HZ:
			await get_tree().physics_frame
			turned = maxf(turned, absf(angle_difference(yaw, bike.rotation.y)))
		assert_lt(rad_to_deg(turned), 5.0, "with the %s on" % control)


func test_kerbs_do_not_throw_him() -> void:
	for speed: float in [4.0, 9.0]:
		_place_bike(Transform3D(Basis(Vector3.UP, PI), Vector3(49, 0, -35)))
		await _ticks(10)
		await _mount()
		Tunables.set_value(&"bike", &"top_speed", speed)
		await _ride(1, 0, 0, 0.0)
		# Up onto the sidewalk, down to the road, up the kerb over it and off the far side.
		var highest := 0.0
		for i in 15 * HZ:
			await get_tree().physics_frame
			var over := bike.global_position.y - Bike.WHEEL_RADIUS - _ground(bike.global_position).y
			highest = maxf(highest, over)
			if bike.global_position.z > 12.0:
				break
		assert_gt(bike.global_position.z, 12.0, "over all of them at %.0f m/s" % speed)
		assert_eq(player.vehicle, bike, "and still on it at %.0f m/s" % speed)
		assert_lt(highest, 0.6, "off the ground at %.0f m/s, most of it the 0.3 m drop at the end" % speed)
		bike.release_driver(bike.exit_transform())
		Tunables.reset_to_defaults()


func test_potholes_do_not_throw_him() -> void:
	_place_bike(Transform3D(Basis(Vector3.UP, -PI / 2.0), Vector3(-66, TestArea.CURB_H, 1.5)))
	await _mount()
	await _ride(1, 0, 0, 7.0)
	assert_gt(bike.global_position.x, -27.0, "past all three on this side")
	assert_eq(player.vehicle, bike)


func test_braking_hard_is_not_a_crash_however_the_slider_stands() -> void:
	await _mount()
	await _pedal_up_to(14.0)
	Tunables.set_value(&"bike", &"brake_force", 2000.0)
	await _ride(0, 1, 0, 3.0)
	assert_eq(player.vehicle, bike)
	assert_lt(bike.speed(), 0.3)


func test_a_car_running_into_him_throws_him_even_before_he_sets_off() -> void:
	await _mount()
	assert_true(bike.is_held())
	var car := _car(Transform3D(Basis.IDENTITY, _ahead(-8.0)))
	await _ticks(2)
	car.linear_velocity = Vector3(0, 0, -10)
	for i in 2 * HZ:
		await get_tree().physics_frame
		if player.vehicle == null:
			break
	assert_null(player.vehicle)
	assert_eq(player.knockdown.state, Knockdown.State.LIMP)
	car.intent.brake = 1.0
	await _wait_for_standing(player, 9.0)
	assert_gt(_uprightness(), 0.98)


func test_a_car_meeting_him_head_on_throws_him() -> void:
	for car_speed: float in [5.0, 10.0]:
		_place_bike(Transform3D(Basis.IDENTITY, OPEN))
		await _ticks(10)
		_falls = 0
		await _mount()
		await _pedal_up_to(9.0)
		var car := _car(Transform3D(Basis(Vector3.UP, PI), _ahead(10.0)))
		await _ticks(2)
		car.linear_velocity = Vector3(0, 0, car_speed)
		await _is_thrown_by(car, "head-on at %.0f m/s" % car_speed)
		car.queue_free()
		await _ticks(2)


func test_a_car_meeting_him_from_the_side_throws_him() -> void:
	for car_speed: float in [7.0, 10.0]:
		_place_bike(Transform3D(Basis.IDENTITY, OPEN))
		await _ticks(10)
		_falls = 0
		await _mount()
		await _pedal_up_to(9.0)
		# From his left, to meet him in one second.
		var car := _car(Transform3D(Basis(Vector3.UP, -PI / 2.0), _ahead(9.0, -car_speed - 2.4)))
		await _ticks(2)
		car.linear_velocity = Vector3(car_speed, 0, 0)
		await _is_thrown_by(car, "from the side at %.0f m/s" % car_speed)
		car.queue_free()
		await _ticks(2)


func test_he_is_thrown_with_the_faster_of_the_speeds_before_and_after() -> void:
	# [his speed, the car's], and the way he goes: on over the car, or back with it.
	for row: Array in [[9.0, 4.0, -1.0], [4.0, 14.0, 1.0]]:
		_place_bike(Transform3D(Basis.IDENTITY, OPEN))
		await _ticks(10)
		await _mount()
		await _pedal_up_to(row[0])
		var car := _car(Transform3D(Basis(Vector3.UP, PI), _ahead(8.0)))
		await _ticks(2)
		car.linear_velocity = Vector3(0, 0, row[1])
		var before: Array[Vector3] = []
		bike.crashed.connect(func(velocity: Vector3) -> void: before.append(velocity), CONNECT_ONE_SHOT)
		await _ride(1, 0, 0, 2.0)
		assert_null(player.vehicle)
		if before.size() == 1:
			assert_almost_eq(before[0].z, -float(row[0]), 0.3, "crashed carries the velocity before")
		var hips := player.knockdown.hips_position()
		await _ticks(3)
		var his := (player.knockdown.hips_position().z - hips.z) * HZ / 3.0
		assert_gt(his * float(row[2]), 2.0, "he at %.0f, the car at %.0f" % [row[0], row[1]])
		car.intent.brake = 1.0
		await _wait_for_standing(player, 9.0)
		car.queue_free()
		await _ticks(2)
		Tunables.set_value(&"bike", &"top_speed", 9.0)


func test_a_wall_met_at_a_slant_throws_him() -> void:
	await _mount()
	await _pedal_up_to(9.0)
	var wall := _wall_ahead(6.0)
	wall.rotation.y = deg_to_rad(60.0)
	await _ride(1, 0, 0, 2.0)
	assert_null(player.vehicle)
	assert_eq(player.knockdown.state, Knockdown.State.LIMP)
	await _wait_for_standing(player, 9.0)


func test_a_kerb_taken_fast_turns_him_as_hard_as_a_crash_and_does_not_throw_him() -> void:
	_place_bike(Transform3D(Basis(Vector3.UP, PI), Vector3(-60, 0, -12)))
	await _ticks(10)
	await _mount()
	await _ride(0, 0, 0, 0.0)
	var window := roundi(Tunables.f(&"bike", &"crash_window") * HZ)
	# Onto the 0.3 m edge of the sidewalk and on over the street, starting a sixth of a tick
	# further on each time: how hard it is depends on where the wheel meets the edge.
	for row: Array in [[13.0, 40.0], [16.0, 30.0]]:
		Tunables.set_value(&"bike", &"top_speed", row[0])
		var hardest := 0.0
		for start in 12:
			var way := Vector3.BACK.rotated(Vector3.UP, deg_to_rad(row[1]))
			var speed: float = row[0]
			var from := _ground(Vector3(-60, 0, -10) + way * speed / HZ * start / 6.0)
			bike.place(Transform3D(Basis.looking_at(way), from))
			bike.linear_velocity = way * speed
			var past: Array[Vector3] = []
			for i in 2 * HZ:
				await get_tree().physics_frame
				if player.vehicle == null or bike.global_position.z > 12.0 or bike.global_position.x > -16.0:
					break
				past.append(bike.linear_velocity * Vector3(1, 0, 1))
				if past.size() > window + 1:
					past.pop_front()
				for earlier in past:
					hardest = maxf(hardest, earlier.distance_to(past[-1]))
			assert_eq(player.vehicle, bike, "still on it at %.0f m/s, start %d" % [speed, start])
			if player.vehicle == null:
				return
		gut.p("largest level change at %.0f m/s: %.2f" % [row[0], hardest])
		if row[0] == 16.0:    # at 13 m/s it is on the line, to within the scatter
			assert_gt(hardest, Tunables.f(&"bike", &"crash_speed_change"), "as hard as a crash")


func test_crashing_again_after_getting_back_on() -> void:
	await _mount()
	_wall_ahead(12.0)
	await _ride(1, 0, 0, 5.0)
	await _wait_for_standing(player, 9.0)
	player.global_position = _ground(bike.to_global(Vector3(-0.9, 0, 0)))
	await _mount()
	await _ride(0, 0, 0, 0.5)
	assert_eq(player.vehicle, bike, "the last crash is forgotten")


# --- props and people ---

func test_props_in_the_way_are_knocked_aside() -> void:
	for kind: StringName in [&"trash_can", &"cone", &"chair"]:
		for speed: float in [4.0, 9.0]:
			var what := "%s at %.0f m/s" % [kind, speed]
			_place_bike(Transform3D(Basis.IDENTITY, OPEN))
			await _ticks(10)
			await _mount()
			await _pedal_up_to(speed)
			var prop := _prop_ahead(kind, 4.0)
			var slowest := speed
			var highest := 0.0
			for i in 2 * HZ:
				await get_tree().physics_frame
				slowest = minf(slowest, bike.forward_speed())
				highest = maxf(highest, bike.global_position.y - Bike.WHEEL_RADIUS)
			assert_eq(player.vehicle, bike, "still on it: " + what)
			assert_gt(slowest, speed * 0.75, "hardly slowed: " + what)
			if kind == &"trash_can":
				assert_lt(slowest, speed * 0.96, "but he feels it: " + what)
			assert_lt(highest, 0.05, "no hop: " + what)
			assert_gt(prop.global_position.distance_to(bike.global_position), 2.0, "left behind: " + what)
			prop.queue_free()
			bike.release_driver(bike.exit_transform())
			Tunables.reset_to_defaults()


func test_a_can_against_a_wall_stops_it_and_does_not_end_up_inside_it() -> void:
	await _mount()
	await _pedal_up_to(9.0)
	_prop_ahead(&"trash_can", 6.0)
	_wall_ahead(6.6)
	var highest := 0.0
	for i in 3 * HZ:
		await get_tree().physics_frame
		highest = maxf(highest, bike.global_position.y - Bike.WHEEL_RADIUS)
	assert_null(player.vehicle, "as good as a wall")
	assert_lt(highest, 0.15)
	assert_false(_overlaps_bike(Layers.PROP, 0.04))


func test_someone_ridden_into_goes_down_and_gets_up() -> void:
	await _mount()
	await _pedal_up_to(9.0)
	var ped := Pedestrian.new()
	ped.rng.seed = 5
	ped.position = _ahead(5.0)
	area.add_child(ped)
	await _ride(1, 0, 0, 0.8)
	assert_eq(ped.knockdown.state, Knockdown.State.LIMP)
	assert_eq(player.vehicle, bike, "the rider stays on")
	await _wait_for_standing(ped, 9.0)


# --- standing where it was left ---

func test_getting_on_does_not_let_it_roll_until_he_presses_something() -> void:
	_place_bike_at_hill_top_facing_down()
	await _ticks(30)
	var start := bike.global_position
	await _mount()
	await _ticks(3 * HZ)
	assert_lt(bike.global_position.distance_to(start), 0.02)
	await _ride(0, 0, 0, 2.0)
	assert_gt(bike.global_position.distance_to(start), 1.0, "a tap of the handbrake lets it go")


func test_there_is_no_reverse() -> void:
	await _mount()
	var start := bike.global_position
	for press in 2:
		await _ride(0, 1, 0, 1.0)
		await _ride(0, 0, 0, 0.1)
	assert_lt(bike.global_position.distance_to(start), 0.02)


func test_parked_on_the_hill_it_stays_whichever_way_it_faces() -> void:
	for turn: float in [0.0, PI / 2.0, PI]:
		_place_bike(_on_hill(-3.6, -60.0, turn))
		var start := bike.global_position
		await _ticks(4 * HZ)
		assert_lt(bike.global_position.distance_to(start), 0.02, "turned %.1f" % turn)
		assert_lt(_roll(), 0.01, "not tipped, turned %.1f" % turn)


func test_a_person_does_not_push_the_parked_bike_over() -> void:
	var start := bike.global_transform
	for run: bool in [false, true]:
		player.global_position = _ground(bike.to_global(Vector3(-2.5, 0, 0)))
		player.camera_yaw = -90.0
		player.intent.move = Vector2(0, 1)
		player.intent.run = run
		await _ticks(2 * HZ)
		player.intent.move = Vector2.ZERO
		assert_lt(bike.to_local(player.global_position).x, 0.0, "it stopped him")
	assert_lt(bike.global_position.distance_to(start.origin), 0.01)
	assert_gt(_uprightness(), 0.999)


func test_a_parked_bike_hit_by_a_car_slides_upright_and_is_held_again() -> void:
	player.global_position = OPEN + Vector3(8, 0, 0)
	var car := _car(Transform3D(Basis.IDENTITY, _ahead(-6.0, 0.4)))
	await _ticks(2)
	car.linear_velocity = Vector3(0, 0, -10)
	await _ticks(HZ)
	assert_gt(bike.global_position.distance_to(OPEN), 1.0, "it is not nailed to the road")
	car.intent.brake = 1.0
	await _ticks(5 * HZ)
	var rest := bike.global_position
	await _ticks(HZ)
	assert_lt(bike.global_position.distance_to(rest), 0.01)
	assert_gt(_uprightness(), 0.98)


func test_knocked_over_it_comes_back_upright() -> void:
	bike.global_transform = bike.global_transform.rotated_local(Vector3.BACK, 0.6)
	await _ticks(HZ)
	assert_lt(_roll(), 0.01)
	assert_true(bike.sleeping, "and is held again")


func test_left_in_the_middle_of_a_turn_it_ends_up_standing_straight() -> void:
	for rate: float in [Tunables.f(&"bike", &"lean_rate"), 1.0]:
		_place_bike(Transform3D(Basis.IDENTITY, OPEN))
		await _ticks(10)
		await _mount()
		Tunables.set_value(&"bike", &"lean_rate", rate)
		await _pedal_up_to(4.0)
		await _ride(1, 0, 1, 1.5)
		assert_gt(bike.lean_angle(), deg_to_rad(5.0), "leaning into the turn")
		bike.intent.throttle = 0.0
		bike.intent.brake = 1.0
		for i in 3 * HZ:
			if bike.can_exit():
				break
			await get_tree().physics_frame
		assert_gt(bike.lean_angle(), deg_to_rad(1.0), "and still leaning as he gets off")
		assert_true(bike.exit())
		await _ticks(8 * HZ)
		assert_almost_eq(bike.lean_angle(), 0.0, 0.001, "lean_rate %.0f" % rate)
		assert_true(bike.sleeping, "held, at lean_rate %.0f" % rate)


# --- how it rides ---

func test_it_follows_the_slope_and_never_tips_sideways() -> void:
	# From the level at the foot of the hill, up it, and round to face back down.
	_place_bike(Transform3D(Basis.IDENTITY, Vector3(-2, TestArea.CURB_H, 0)))
	await _mount()
	await _ride(1, 0, 0, 5.0)
	assert_gt(bike.forward_speed(), 4.0, "he can pedal up it")
	var nose_up := asin(-bike.global_transform.basis.z.y)
	assert_almost_eq(nose_up, atan(TestArea.HILL_GRADE), 0.03)
	Tunables.set_value(&"bike", &"top_speed", 4.0)
	await _ride(0, 1, 0, 0.6)
	await _ride(1, 0, 1, 0.0)
	var most := 0.0
	for i in 2 * HZ:
		await get_tree().physics_frame
		most = maxf(most, _roll())
	assert_gt(bike.global_transform.basis.z.y, 0.1, "it has come round")
	assert_lt(most, 0.02, "level from side to side all the way round")


func test_the_lean_is_only_seen_and_the_rider_leans_with_it() -> void:
	await _mount()
	await _pedal_up_to(9.0)
	for side: float in [1.0, -1.0]:
		await _ride(1, 0, side, 1.5)
		assert_gt(bike.lean_angle() * side, deg_to_rad(15.0), "into the corner")
		assert_lte(absf(bike.lean_angle()), deg_to_rad(Tunables.f(&"bike", &"lean_max")) + 0.001)
		assert_gt(player.global_transform.basis.y.dot(bike.global_transform.basis.x) * side, 0.2)
		assert_lt(_roll(), 0.01, "the body stays level")
	Tunables.set_value(&"bike", &"lean_max", 0.0)
	await _ride(1, 0, 1, 1.5)
	assert_almost_eq(bike.lean_angle(), 0.0, 0.01, "the slider is read as he rides")


func test_full_lock_at_downhill_speed_does_not_spin_it() -> void:
	await _mount()
	await _pedal_up_to(16.0)
	for side: float in [1.0, -1.0, 1.0]:
		await _ride(1, 0, side, 1.0)
		assert_gt(bike.forward_speed(), bike.speed() * 0.98, "still going the way it points")
	assert_eq(player.vehicle, bike)


func test_drink_does_not_change_the_ride() -> void:
	var ends: Array[Vector3] = []
	for level: float in [0.0, 1.0]:
		_place_bike(Transform3D(Basis.IDENTITY, OPEN))
		await _ticks(10)
		await _mount()
		Tunables.set_value(&"drunk", &"level", level)
		await _ride(1, 0, 0.3, 4.0)
		ends.append(bike.global_position)
		bike.release_driver(bike.exit_transform())
		Tunables.reset_to_defaults()
	assert_almost_eq(ends[0].distance_to(ends[1]), 0.0, 0.05)
