extends GutTest
## Cars running into people and props, and props running into people.

const HZ := 120
const TICK := 1.0 / HZ

var area: TestArea
## On the long straight, facing along it, free to roll: nobody is in it.
var car: RaycastCar
## Stands 3 m to the left of the car.
var player: Player
## Stands 8 m to the right of the car and a little ahead, with nowhere to go.
var ped: Pedestrian
var rig: CameraRig
## Someone has staggered or gone limp since `_drive_until_contact()` began.
var _touched := false


func before_each() -> void:
	Tunables.reset_to_defaults()
	area = TestArea.new()
	add_child_autofree(area)
	area.build()
	car = RaycastCar.new()
	area.add_child(car)
	car.parked = false
	car.place(area.spawn_point(&"car_straight"))
	player = Player.new()
	player.use_input = false
	player.rng.seed = 1
	player.position = car.to_global(Vector3(-3.0, -car.ride_height(), 0.0))
	area.add_child(player)
	ped = _pedestrian(car.to_global(Vector3(8.0, -car.ride_height(), -4.0)))
	rig = CameraRig.new()
	area.add_child(rig)
	rig.target = player
	await _ticks(30)


func after_all() -> void:
	Tunables.reset_to_defaults()


func _ticks(count: int) -> void:
	for i in count:
		await get_tree().physics_frame


func _pedestrian(at: Vector3) -> Pedestrian:
	var who := Pedestrian.new()
	who.rng.seed = 5
	who.forced_reaction = Pedestrian.Reaction.YELL
	who.position = at
	area.add_child(who)
	return who


## A point on the ground `ahead` metres in front of the middle of the car and `right` metres
## to its right.
func _ahead(ahead: float, right: float = 0.0) -> Vector3:
	return car.to_global(Vector3(right, -car.ride_height(), -ahead))


func _put_pedestrian_ahead(ahead: float, right: float = 0.0) -> void:
	ped.global_position = _ahead(ahead, right)


## Holds these controls for `seconds`.
func _drive(throttle: float, brake: float, steer: float, handbrake: bool, seconds: float) -> void:
	await get_tree().physics_frame
	car.intent.throttle = throttle
	car.intent.brake = brake
	car.intent.steer = steer
	car.intent.handbrake = handbrake
	await _ticks(roundi(seconds * HZ))


## Holds `throttle` until the car reaches someone: he staggers or goes limp. The throttle stays
## down. Fails the test if nobody is reached in `max_s`.
func _drive_until_contact(throttle: float, max_s: float = 12.0) -> void:
	_touched = false
	for who: CharacterBase in [ped, player]:
		for hit: Signal in [who.staggered, who.knockdown.went_limp]:
			if not hit.is_connected(_on_touched):
				hit.connect(_on_touched)
	await get_tree().physics_frame
	car.intent.throttle = throttle
	var ticks := 0
	while not _touched:
		if ticks > max_s * HZ:
			fail_test("the car reached nobody in %.1f s" % max_s)
			return
		await get_tree().physics_frame
		ticks += 1


func _on_touched() -> void:
	_touched = true


## Waits until `who` is standing again. Returns the seconds waited; fails the test on timeout.
func _wait_for_standing(who: CharacterBase, max_s: float) -> float:
	var ticks := 0
	while who.knockdown.state != Knockdown.State.STANDING:
		if ticks > max_s * HZ:
			fail_test("still not standing after %.2f s" % max_s)
			break
		await get_tree().physics_frame
		ticks += 1
	return ticks * TICK


## The player gets into the car by the controls.
func _enter() -> void:
	player.global_position = car.to_global(Vector3(-1.5, -car.ride_height(), 0.0))
	await _ticks(2)
	player.intent.interact = true
	await _ticks(1)
	player.intent.interact = false
	await _ticks(1)
	assert_eq(player.vehicle, car, "he got in")


## `count` cones standing in the car's path, the first `ahead` metres in front of its middle,
## 3 m apart and not quite in line. Each remembers where it stood as meta "start".
func _line_of_cones_ahead(count: int, ahead: float) -> Array[LooseProp]:
	var cones: Array[LooseProp] = []
	for i in count:
		var cone := LooseProp.make(&"cone")
		area.add_child(cone)
		cone.global_position = _ahead(ahead + 3.0 * i, 0.3 * (i - count / 2)) \
			+ Vector3.UP * (cone.half_height + 0.005)
		cone.set_meta("start", cone.global_position)
		cones.append(cone)
	return cones


# --- the brief's seven ---

func test_car_knocks_a_pedestrian_down_and_they_get_up() -> void:
	_put_pedestrian_ahead(20.0)
	await _drive_until_contact(1.0)
	assert_eq(ped.knockdown.state, Knockdown.State.LIMP)
	assert_gt(car.forward_speed(), 4.0)
	await _wait_for_standing(ped, 9.0)
	assert_true(ped.is_controllable())


func test_car_is_not_stopped_dead_by_a_person() -> void:
	_put_pedestrian_ahead(25.0)
	await _drive_until_contact(1.0)
	var v := car.forward_speed()
	await wait_physics_frames(60)
	assert_gt(car.forward_speed(), v * 0.7)


func test_creeping_car_only_nudges() -> void:
	_put_pedestrian_ahead(3.0)
	for i in 480:
		car.intent.throttle = 0.12 if car.forward_speed() < 1.5 else 0.0
		await wait_physics_frames(1)
	assert_eq(ped.knockdown.state, Knockdown.State.STANDING)
	assert_gt(absf(car.to_local(ped.global_position).x), 0.9)    # pushed aside


func test_car_knocks_the_player_down_and_he_gets_up() -> void:
	player.global_position = car.global_position + (-car.global_transform.basis.z) * 20.0
	await _drive_until_contact(1.0)
	assert_eq(player.knockdown.state, Knockdown.State.LIMP)
	assert_false(player.is_controllable())
	assert_eq(rig.mode, CameraRig.Mode.LIMP)
	await _wait_for_standing(player, 9.0)
	assert_eq(rig.mode, CameraRig.Mode.FOOT)


func test_driver_is_not_hit_by_his_own_car() -> void:
	await _enter()
	car.intent.throttle = 1.0
	await wait_physics_frames(600)
	assert_eq(player.knockdown.state, Knockdown.State.STANDING)
	assert_eq(player.vehicle, car)


func test_car_scatters_props() -> void:
	var cones := _line_of_cones_ahead(5, 15.0)
	await _drive(1, 0, 0, false, 5.0)
	var moved := 0
	for c in cones:
		if c.global_position.distance_to(c.get_meta("start")) > 1.0: moved += 1
	assert_gte(moved, 4)


func test_rolling_trash_can_staggers_a_pedestrian_without_knockdown() -> void:
	var can := LooseProp.make(&"trash_can")
	area.add_child(can)
	can.global_position = ped.global_position + Vector3(3, 0.6, 0)
	can.linear_velocity = Vector3(-6, 0, 0)
	watch_signals(ped)
	await wait_physics_frames(120)
	assert_signal_emitted(ped, "staggered")
	assert_eq(ped.knockdown.state, Knockdown.State.STANDING)


# --- helpers for the rest ---

func _log(what: String, value: Variant) -> void:
	gut.p("    %s: %s" % [what, value])


## Sends the car off at `speed` (m/s, forward) without waiting for it to get there.
func _launch(speed: float) -> void:
	car.linear_velocity = -car.global_transform.basis.z * speed


## One tick of holding the car at `speed`.
func _hold(speed: float) -> void:
	car.intent.throttle = 0.6 if car.forward_speed() < speed else 0.0
	await get_tree().physics_frame


## The fastest any part of `who` is moving, m/s: his limp bodies, or he himself on his feet.
func _fastest_part(who: CharacterBase) -> float:
	if who.knockdown.state != Knockdown.State.LIMP:
		return who.velocity.length()
	var fastest := 0.0
	for bone: PhysicalBone3D in who.rig.find_children("*", "PhysicalBone3D", true, false):
		fastest = maxf(fastest, bone.linear_velocity.length())
	return fastest


## Whether `point` is within the car's outline seen from above, grown by `margin`.
func _is_under_the_car(point: Vector3, margin: float = 0.0) -> bool:
	var local := car.to_local(point)
	return absf(local.x) < RaycastCar.BODY_SIZE.x * 0.5 + margin \
		and absf(local.z) < RaycastCar.BODY_SIZE.z * 0.5 + margin


## A trash can standing with its middle at `at` on the ground.
func _can_at(at: Vector3) -> LooseProp:
	var can := LooseProp.make(&"trash_can")
	area.add_child(can)
	can.global_position = at + Vector3.UP * (can.half_height + 0.005)
	return can


## Turns the view so that forward is toward `point`, and holds the stick forward for `seconds`.
func _player_goes_toward(point: Vector3, run: bool, seconds: float) -> void:
	var way := point - player.global_position
	rig.yaw_deg = rad_to_deg(atan2(-way.x, -way.z))
	player.intent.move = Vector2(0, 1)
	player.intent.run = run
	await _ticks(roundi(seconds * HZ))
	player.intent.move = Vector2.ZERO
	player.intent.run = false


func _count(counter: Array[int]) -> void:
	counter[0] += 1


# --- one meeting is one impact ---

func test_a_car_at_speed_launches_a_person_once_and_no_faster_than_it_goes() -> void:
	_put_pedestrian_ahead(12.0)
	var limps: Array[int] = [0]
	ped.knockdown.went_limp.connect(_count.bind(limps))
	var start := ped.global_position
	_launch(20.0)
	var fastest := 0.0
	var highest := 0.0
	var slowest_car := 20.0
	# How high the car rides, at its highest before it reaches him and after.
	var rode_before := -INF
	var rode_after := -INF
	for i in 4 * HZ:
		await _hold(20.0)
		if ped.knockdown.state == Knockdown.State.LIMP:
			fastest = maxf(fastest, _fastest_part(ped))
			highest = maxf(highest, ped.knockdown.hips_position().y - start.y)
		slowest_car = minf(slowest_car, car.forward_speed())
		if limps[0] == 0:
			rode_before = maxf(rode_before, car.global_position.y)
		else:
			rode_after = maxf(rode_after, car.global_position.y)
	var most_rise := rode_after - rode_before
	var thrown := car.global_transform.basis.inverse() * (ped.knockdown.hips_position() - start)
	_log("20 m/s: times he went limp", limps[0])
	_log("20 m/s: fastest part of him, m/s", fastest)
	_log("20 m/s: highest his hips went, m", highest)
	_log("20 m/s: thrown ahead, m", -thrown.z)
	_log("20 m/s: thrown aside, m", thrown.x)
	_log("20 m/s: slowest the car went, m/s", slowest_car)
	_log("20 m/s: most the car rose above how it rode before, m", most_rise)
	assert_eq(limps[0], 1, "one launch")
	assert_lt(fastest, 30.0, "not a rocket: the car was doing 20")
	assert_lt(highest, 2.5)
	assert_between(-thrown.z, 8.0, 45.0)
	assert_gt(absf(thrown.x), 1.5, "thrown clear of its path")
	assert_gt(slowest_car, 19.5, "nobody slows a car")
	assert_lt(most_rise, 0.03, "or lifts it")
	# Down for no longer than anyone is.
	var limit := Tunables.f(&"ragdoll", &"max_limp_time") + Tunables.f(&"ragdoll", &"get_up_time")
	await _wait_for_standing(ped, limit - 4.0 + 0.1)
	assert_eq(limps[0], 1)
	assert_false(_is_under_the_car(ped.global_position))


func test_a_can_that_stays_against_him_staggers_him_once() -> void:
	var staggers: Array[int] = [0]
	ped.staggered.connect(_count.bind(staggers))
	var can := _can_at(ped.global_position + Vector3(1.5, 0, 0))
	# Pushed at him the whole time, as by someone leaning on it.
	for i in 2 * HZ:
		can.linear_velocity = Vector3(-3.0, can.linear_velocity.y, 0.0)
		await get_tree().physics_frame
	assert_eq(staggers[0], 1)
	assert_eq(ped.knockdown.state, Knockdown.State.STANDING)


func test_a_body_that_came_away_can_hit_him_again_after_the_rearm_time() -> void:
	var staggers: Array[int] = [0]
	ped.staggered.connect(_count.bind(staggers))
	var from := ped.global_position + Vector3(1.5, 0, 0)
	var can := _can_at(from)
	for again in 2:
		can.global_position = from + Vector3.UP * (can.half_height + 0.005)
		can.global_rotation = Vector3.ZERO
		can.angular_velocity = Vector3.ZERO
		can.linear_velocity = (ped.global_position - from).normalized() * 5.0
		await _ticks(60)
		# Taken well away for longer than the re-arm time.
		can.linear_velocity = Vector3.ZERO
		can.global_position = from + Vector3(6, can.half_height, 0)
		await _ticks(roundi((Tunables.f(&"ragdoll", &"impact_rearm_time")
			+ Tunables.f(&"combat", &"stagger_time")) * HZ) + 30)
	assert_eq(staggers[0], 2)


func test_a_body_freed_while_it_touches_him_is_forgotten() -> void:
	var can := _can_at(ped.global_position + Vector3(1.2, 0, 0))
	can.linear_velocity = Vector3(-5.0, 0, 0)
	watch_signals(ped)
	for i in 60:
		await get_tree().physics_frame
		if ped.impact_sensor._spent.size() > 0:
			break
	assert_eq(ped.impact_sensor._spent.size(), 1, "it hit him")
	can.free()
	await _ticks(roundi(Tunables.f(&"ragdoll", &"impact_rearm_time") * HZ) + 5)
	assert_eq(ped.impact_sensor._spent.size(), 0)
	assert_eq(ped.knockdown.state, Knockdown.State.STANDING)


# --- only what runs into him counts ---

func test_running_into_a_parked_car_does_not_floor_or_stagger_him() -> void:
	watch_signals(player)
	await _player_goes_toward(car.global_position, true, 2.0)
	assert_lt(absf(car.to_local(player.global_position).x), 1.6, "he reached it")
	assert_signal_not_emitted(player, "staggered")
	assert_eq(player.knockdown.state, Knockdown.State.STANDING)
	assert_true(player.is_controllable())


func test_running_into_a_standing_trash_can_does_not_stagger_him() -> void:
	var can := _can_at(player.global_position + Vector3(0, 0, -3.0))
	var stood := can.global_position
	watch_signals(player)
	await _player_goes_toward(stood, true, 1.5)
	assert_gt(can.global_position.distance_to(stood), 0.3, "he ran into it")
	assert_signal_not_emitted(player, "staggered")
	assert_eq(player.knockdown.state, Knockdown.State.STANDING)


func test_a_car_passing_a_hand_away_is_not_a_hit() -> void:
	# His capsule is 5 cm clear of the side of the car as it goes by: inside the sensor's reach.
	var beside := RaycastCar.BODY_SIZE.x * 0.5 + CharacterBase.RADIUS + 0.05
	_put_pedestrian_ahead(15.0, beside)
	await _ticks(5)
	var stood := ped.global_position
	watch_signals(ped)
	_launch(15.0)
	var in_reach := 0
	for i in 2 * HZ:
		await _hold(15.0)
		if ped.impact_sensor.overlaps_body(car):
			in_reach += 1
	assert_gt(in_reach, 20, "the sensor had the car within reach as it went by")
	assert_gt(car.to_local(stood).z, 5.0, "it went by")
	assert_signal_not_emitted(ped, "staggered")
	assert_eq(ped.knockdown.state, Knockdown.State.STANDING)
	assert_lt(ped.global_position.distance_to(stood), 0.05)


func test_a_light_prop_does_not_count() -> void:
	var cone := LooseProp.make(&"cone")
	area.add_child(cone)
	cone.global_position = ped.global_position + Vector3(2, 0.8, 0)
	cone.linear_velocity = Vector3(-10, 0, 0)
	watch_signals(ped)
	await _ticks(90)
	assert_signal_not_emitted(ped, "staggered")


# --- props stagger and never knock down ---

func test_no_prop_knocks_anyone_down_however_fast_or_the_sliders_stand() -> void:
	Tunables.set_value(&"ragdoll", &"vehicle_impulse_scale", 2.0)
	Tunables.set_value(&"ragdoll", &"knockdown_impulse", 50.0)
	Tunables.set_value(&"ragdoll", &"vehicle_knockdown_speed", 0.5)
	for who: CharacterBase in [ped, player]:
		for speed: float in [14.0, 30.0]:
			var staggers: Array[int] = [0]
			var counted := _count.bind(staggers)
			who.staggered.connect(counted)
			var can := LooseProp.make(&"trash_can")
			area.add_child(can)
			can.global_position = who.global_position + Vector3(4, 0.7, 0)
			can.linear_velocity = Vector3(-speed, 0, 0)
			var fastest := 0.0
			for i in 90:
				await get_tree().physics_frame
				fastest = maxf(fastest, who.velocity.length())
			_log("%s, can at %.0f m/s: fastest he was sent, m/s" % [who.name, speed], fastest)
			assert_eq(staggers[0], 1, "%s by a can at %.0f m/s" % [who.name, speed])
			assert_eq(who.knockdown.state, Knockdown.State.STANDING)
			assert_lt(fastest, 8.0)
			who.staggered.disconnect(counted)
			can.free()
			await _ticks(roundi(Tunables.f(&"combat", &"stagger_time") * HZ) + 30)


func test_a_pedestrian_blames_whoever_sent_the_prop() -> void:
	ped.forced_reaction = Pedestrian.Reaction.BACK_AWAY
	var can := _can_at(ped.global_position + Vector3(2.0, 0, 0))
	can.receive_hit(Vector3(-9.0 * 8.0, 0, 0), can.global_position, player)
	assert_eq(can.sent_by, player)
	watch_signals(ped)
	await _ticks(60)
	assert_signal_emitted(ped, "staggered")
	assert_eq(ped._offender, player)


func test_a_pedestrian_hit_by_a_prop_nobody_sent_reacts_to_the_prop() -> void:
	var can := _can_at(ped.global_position + Vector3(2.0, 0, 0))
	can.linear_velocity = Vector3(-8.0, 0, 0)
	watch_signals(ped)
	await _ticks(60)
	assert_signal_emitted(ped, "staggered")
	assert_eq(ped._offender, can)


func test_a_prop_forgets_who_sent_it_once_it_lies_still() -> void:
	var can := _can_at(ped.global_position + Vector3(8.0, 0, 6.0))
	can.receive_hit(Vector3(0, 0, 9.0 * 2.0), can.global_position, player)
	assert_eq(can.sent_by, player)
	for i in 20 * HZ:
		await get_tree().physics_frame
		if can.sent_by == null:
			break
	assert_null(can.sent_by)


# --- the sliders, read live ---

func test_min_speed_and_min_mass_are_read_live() -> void:
	# A can that reaches him at about 2 m/s: with the sliders as they come, with the least speed
	# above that, and with the least mass above its 9 kg.
	var staggers: Array[int] = []
	for raised: Array in [[], [&"impact_min_speed", 3.0], [&"impact_min_prop_mass", 10.0]]:
		Tunables.reset_to_defaults()
		if not raised.is_empty():
			Tunables.set_value(&"ragdoll", raised[0], raised[1])
		var can := _can_at(ped.global_position + Vector3(0.75, 0, 0))
		await _ticks(2)
		var count: Array[int] = [0]
		var counted := _count.bind(count)
		ped.staggered.connect(counted)
		can.linear_velocity = Vector3(-2.5, 0, 0)
		var reached := false
		var arrived := 0.0
		for i in 90:
			if not reached:
				arrived = can.linear_velocity.length()
			await get_tree().physics_frame
			reached = reached or ped.impact_sensor.overlaps_body(can)
		assert_true(reached, "the can has to have reached him, with %s" % [raised])
		assert_between(arrived, 1.0, 2.9, "and at a speed between the two settings of the slider")
		ped.staggered.disconnect(counted)
		staggers.append(count[0])
		can.free()
		await _ticks(60)
	_log("a can arriving at about 2 m/s staggers him, times: as it comes, least speed 3 m/s, least mass 10 kg", staggers)
	assert_eq(staggers, [1, 0, 0] as Array[int])


func test_nudge_speed_is_read_live() -> void:
	var aside: Array[float] = []
	for nudge: float in [0.5, 3.0]:
		Tunables.set_value(&"ragdoll", &"vehicle_nudge_speed", nudge)
		car.place(area.spawn_point(&"car_straight"))
		_put_pedestrian_ahead(3.0)
		await _ticks(30)
		for i in 720:
			car.intent.throttle = 0.12 if car.forward_speed() < 1.5 else 0.0
			await get_tree().physics_frame
			if absf(car.to_local(ped.global_position).x) > 0.9:
				aside.append(i * TICK)
				break
		car.intent.throttle = 0.0
		assert_eq(ped.knockdown.state, Knockdown.State.STANDING)
	_log("seconds until he was clear of the car at nudge 0.5 and 3.0 m/s", aside)
	assert_eq(aside.size(), 2, "he got clear both times")
	if aside.size() == 2:
		assert_lt(aside[1], aside[0] * 0.5)


func test_a_person_dead_ahead_is_nudged_to_the_cars_right() -> void:
	_put_pedestrian_ahead(3.0)
	for i in 480:
		car.intent.throttle = 0.12 if car.forward_speed() < 1.5 else 0.0
		await get_tree().physics_frame
	assert_gt(car.to_local(ped.global_position).x, 0.9)


func test_lift_and_side_throw_are_read_live() -> void:
	var highest: Array[float] = []
	var aside: Array[float] = []
	for setting: Array in [[0.0, 0.0], [0.6, 0.8]]:
		Tunables.set_value(&"ragdoll", &"vehicle_lift", setting[0])
		Tunables.set_value(&"ragdoll", &"vehicle_side_throw", setting[1])
		car.place(area.spawn_point(&"car_straight"))
		var man := _pedestrian(_ahead(8.0, 0.3))
		await _ticks(30)
		var start := man.global_position
		_launch(10.0)
		var top := 0.0
		var off := 0.0
		for i in HZ:
			await _hold(10.0)
			top = maxf(top, man.knockdown.hips_position().y - start.y)
			off = maxf(off, absf(car.to_local(man.knockdown.hips_position()).x))
		highest.append(top)
		aside.append(off)
		man.free()
	_log("hips highest with no lift, and with 0.6, m", highest)
	_log("furthest aside with no side throw, and with 0.8, m", aside)
	assert_gt(highest[1], highest[0] + 0.3)
	assert_gt(aside[1], aside[0] + 1.0)


# --- a limp body and the car ---

## Floors the pedestrian `ahead` metres in front of the car so that he lies in its path:
## along it, or across it. Returns once he is down and still limp.
func _floor_pedestrian_ahead(ahead: float, across: bool) -> void:
	var right := car.global_transform.basis.x
	var forward := -car.global_transform.basis.z
	# Across: from the left of its path, falling to the right, to lie over the middle of it.
	_put_pedestrian_ahead(ahead, -1.0 if across else 0.0)
	await _ticks(5)
	ped.knockdown.knock_down((right if across else forward) * 150.0, ped.global_position + Vector3.UP * 1.4)
	await _ticks(36)
	assert_eq(ped.knockdown.state, Knockdown.State.LIMP)


## How often each case of the test below is driven. What a car does to a limp body turns on a
## few centimetres, and the same case driven again in the same process comes out differently:
## the physics depends on what was simulated before it, the tests that ran earlier in the suite
## included. Measured on this test's own cases, 360 tries each: at 20 m/s, 33 tries with him
## lying along its path and 11 with him across it left him 4 m or more from where he lay (11.4 m
## at the most), and in 4 a part of him was faster than the bound on that; at 5 m/s none and 3.
## One try is a draw, so those two bounds are held to the median of this many. With 1 try in 11
## over, the median of 15 is over about twice in 100 000 runs. With the rule that nothing runs
## into a limp body taken out of `ImpactSensor`, 215 tries of 216 at 20 m/s are over.
const LIMP_TRIES := 15


## The middle one of an odd number of figures.
func _median(figures: Array[float]) -> float:
	var sorted := figures.duplicate()
	sorted.sort()
	return sorted[sorted.size() / 2]


func test_driving_over_a_limp_body_neither_launches_him_nor_troubles_the_car() -> void:
	var limit := Tunables.f(&"ragdoll", &"max_limp_time") + Tunables.f(&"ragdoll", &"get_up_time")
	for speed: float in [5.0, 20.0]:
		for across: bool in [false, true]:
			var which := "%.0f m/s, lying %s its path" % [speed, "across" if across else "along"]
			# How he is thrown, try by try: held to the median (see `LIMP_TRIES`).
			var ends: Array[float] = []
			var fastests: Array[float] = []
			# The rest is the same every time, and each try is held to it.
			var unders: Array[float] = []
			var downs: Array[float] = []
			var most_rise := 0.0
			var slowest := speed
			var most_off_ground := 0
			for try in LIMP_TRIES:
				var this := "%s, try %d" % [which, try + 1]
				car.place(area.spawn_point(&"car_straight"))
				await _ticks(30)
				var limps: Array[int] = [0]
				var counted := _count.bind(limps)
				ped.knockdown.went_limp.connect(counted)
				await _floor_pedestrian_ahead(5.0 if speed < 10.0 else 8.0, across)
				var lay := ped.knockdown.hips_position()
				var rode := car.global_position.y
				_launch(speed)
				var fastest := 0.0
				var rise := 0.0
				var slow := speed
				var under := 0
				var off_ground := 0
				var down := 36
				while ped.knockdown.state != Knockdown.State.STANDING and down < (limit + 1.0) * HZ:
					await _hold(speed)
					down += 1
					fastest = maxf(fastest, _fastest_part(ped))
					rise = maxf(rise, car.global_position.y - rode)
					slow = minf(slow, car.forward_speed())
					if _is_under_the_car(ped.knockdown.hips_position()):
						under += 1
					if car.wheels_on_ground() < 4:
						off_ground += 1
				var moved := ped.global_position - lay
				ends.append(Vector2(moved.x, moved.z).length())
				fastests.append(fastest)
				unders.append(under * TICK)
				downs.append(down * TICK)
				most_rise = maxf(most_rise, rise)
				slowest = minf(slowest, slow)
				most_off_ground = maxi(most_off_ground, off_ground)
				assert_gt(car.to_local(lay).z, 3.0, "%s: it went over where he lay" % this)
				assert_eq(limps[0], 1, "%s: the car is not a second blow" % this)
				assert_lt(rise, 0.03, "%s: he lifted the car" % this)
				assert_gt(slow, speed * 0.97, "%s: he slowed the car" % this)
				assert_lt(off_ground, 6, this)
				assert_lte(down * TICK, limit, "%s: down too long" % this)
				assert_eq(ped.knockdown.state, Knockdown.State.STANDING, this)
				ped.knockdown.went_limp.disconnect(counted)
			gut.p("    %s, %d tries: he ends %.1f m from where he lay at the median (%.1f to %.1f), the fastest part of him %.1f m/s at the median (%.1f to %.1f); went limp once each time, his hips under it for %.2f to %.2f s, on his feet %.2f to %.2f s after going down; the car rose %.3f m at most, slowest %.2f m/s, a wheel off the ground for %d ticks at most" % [
				which, LIMP_TRIES, _median(ends), ends.min(), ends.max(), _median(fastests), fastests.min(),
				fastests.max(), unders.min(), unders.max(), downs.min(), downs.max(), most_rise, slowest,
				most_off_ground])
			assert_lt(_median(fastests), speed * 1.6 + 4.0, "%s: launched, in most tries" % which)
			assert_lt(_median(ends), 4.0,
				"%s: it goes over him; it does not throw him down the road, in most tries" % which)


func test_a_car_stopped_on_top_of_him_does_not_keep_him_down() -> void:
	var limit := Tunables.f(&"ragdoll", &"max_limp_time") + Tunables.f(&"ragdoll", &"get_up_time")
	await _floor_pedestrian_ahead(5.0, false)
	var rode := car.global_position.y
	_launch(3.0)
	var parked_over := false
	var most_rise := 0.0
	var down := 36
	while ped.knockdown.state != Knockdown.State.STANDING and down < (limit + 1.0) * HZ:
		# Rolls on until its middle is nearly over his hips, then stops there.
		car.intent.brake = 1.0 if car.to_local(ped.knockdown.hips_position()).z > -0.6 else 0.0
		await get_tree().physics_frame
		down += 1
		most_rise = maxf(most_rise, car.global_position.y - rode)
		if car.speed() < 0.05 and _is_under_the_car(ped.knockdown.hips_position()):
			parked_over = true
	var spot := car.to_local(ped.global_position)
	_log("stopped over his hips", parked_over)
	_log("on his feet after, s", down * TICK)
	_log("where he stands, from the middle of the car (x right, z back), m", Vector2(spot.x, spot.z))
	_log("most the car rose, m", most_rise)
	assert_true(parked_over, "the car has to have stopped over him")
	assert_lte(down * TICK, limit)
	assert_eq(ped.knockdown.state, Knockdown.State.STANDING)
	assert_false(_is_under_the_car(ped.global_position, CharacterBase.RADIUS - 0.05),
		"he stands clear of the car, not in it")
	assert_lt(most_rise, 0.03)
	assert_lt(car.speed(), 0.05, "he did not shift it")
	await _ticks(60)
	assert_eq(ped.knockdown.state, Knockdown.State.STANDING, "and the parked car leaves him be")


func test_a_car_floors_someone_who_is_getting_up_in_its_way() -> void:
	var limps: Array[int] = [0]
	ped.knockdown.went_limp.connect(_count.bind(limps))
	_put_pedestrian_ahead(40.0)
	await _ticks(5)
	ped.knockdown.knock_down(-car.global_transform.basis.z * 150.0, ped.global_position + Vector3.UP * 1.4)
	for i in 8 * HZ:
		await get_tree().physics_frame
		if ped.knockdown.state == Knockdown.State.GETTING_UP:
			break
	assert_eq(ped.knockdown.state, Knockdown.State.GETTING_UP)
	# The car, from 5 m short of him at 10 m/s: there before he is up.
	var spawn := area.spawn_point(&"car_straight")
	car.place(Transform3D(spawn.basis, ped.global_position + car.global_transform.basis.z * 5.0))
	_launch(10.0)
	for i in HZ:
		await _hold(10.0)
	assert_eq(limps[0], 2)
	var limit := Tunables.f(&"ragdoll", &"max_limp_time") + Tunables.f(&"ragdoll", &"get_up_time")
	await _wait_for_standing(ped, limit)
	assert_eq(limps[0], 2)


# --- in the air, and in the seat ---

func test_jumping_as_the_car_arrives_he_is_hit_not_carried() -> void:
	var limps: Array[int] = [0]
	player.knockdown.went_limp.connect(_count.bind(limps))
	player.global_position = _ahead(15.0)
	await _ticks(10)
	_launch(15.0)
	var jumped := false
	var feet_when_hit := -1.0
	var ground := player.global_position.y
	var upright_in_the_car := 0
	for i in 3 * HZ:
		var gap := -car.to_local(player.global_position).z - RaycastCar.BODY_SIZE.z * 0.5
		player.intent.jump = not jumped and gap < 15.0 * 0.3
		jumped = jumped or player.intent.jump
		var feet := player.global_position.y - ground
		await _hold(15.0)
		if feet_when_hit < 0.0 and limps[0] > 0:
			feet_when_hit = feet
		if player.knockdown.state != Knockdown.State.LIMP and _is_under_the_car(player.global_position):
			upright_in_the_car += 1
	_log("his feet were this far off the ground the tick before he was hit, m", feet_when_hit)
	assert_true(jumped)
	assert_gt(feet_when_hit, 0.15, "he was in the air")
	assert_eq(limps[0], 1)
	assert_eq(upright_in_the_car, 0, "never standing inside the car or on it")


func test_nothing_runs_into_someone_in_the_seat() -> void:
	await _enter()
	watch_signals(player)
	# A can thrown at the driver's door, and one dropped on the roof.
	var seat := player.global_position
	var left := -car.global_transform.basis.x
	var thrown := LooseProp.make(&"trash_can")
	area.add_child(thrown)
	thrown.global_position = seat + left * 2.5
	thrown.linear_velocity = -left * 12.0
	var dropped := LooseProp.make(&"trash_can")
	area.add_child(dropped)
	dropped.global_position = seat + Vector3.UP * 3.0
	await _ticks(HZ)
	assert_signal_not_emitted(player, "staggered")
	assert_eq(player.knockdown.state, Knockdown.State.STANDING)
	assert_eq(player.vehicle, car)
	assert_eq(player.impact_sensor._spent.size(), 0)


# --- what the car does to props ---

func test_a_prop_struck_by_the_car_is_sent_no_faster_than_a_car_can_send_it() -> void:
	for kind: StringName in [&"cone", &"trash_can", &"chair"]:
		for speed: float in [8.0, 20.0]:
			car.place(area.spawn_point(&"car_straight"))
			await _ticks(30)
			var prop := LooseProp.make(kind)
			area.add_child(prop)
			var stood := _ahead(10.0, 0.2) + Vector3.UP * (prop.half_height + 0.005)
			prop.global_position = stood
			var ground := stood.y - prop.half_height
			_launch(speed)
			var fastest := 0.0
			var highest := 0.0
			var lowest := INF
			var slowest := speed
			for i in 4 * HZ:
				await _hold(speed)
				fastest = maxf(fastest, prop.linear_velocity.length())
				highest = maxf(highest, prop.global_position.y - ground)
				lowest = minf(lowest, prop.global_position.y - ground)
				slowest = minf(slowest, car.forward_speed())
			var flew := prop.global_position.distance_to(stood)
			gut.p("    %s struck at %.0f m/s: fastest %.1f m/s, highest %.2f m, lowest %.2f m, ends %.1f m away; the car's slowest %.2f m/s" % [
				kind, speed, fastest, highest, lowest, flew, slowest])
			var which := "%s at %.0f m/s" % [kind, speed]
			assert_gt(flew, 3.0, "%s: it was struck" % which)
			assert_lt(fastest, speed * 1.6 + 2.0, "%s: fired off" % which)
			assert_lt(highest, 6.0, which)
			assert_gt(lowest, 0.05, "%s: pressed into the road" % which)
			assert_false(_is_under_the_car(prop.global_position), which)
			assert_gt(slowest, speed * 0.97, "%s: it slowed the car" % which)
			prop.free()


## A chair standing well clear of everything, made with the sliders as they are now.
func _chair_aside() -> LooseProp:
	var chair := LooseProp.make(&"chair")
	area.add_child(chair)
	chair.global_position = _ahead(6.0, 4.0) + Vector3.UP * (chair.half_height + 0.005)
	return chair


func test_prop_friction_is_read_live() -> void:
	# The chair exists before the slider moves, and the slider moves again while it slides.
	var slid: Array[float] = []
	for later: float in [0.1, 1.0]:
		Tunables.reset_to_defaults()
		var chair := _chair_aside()
		var from := chair.global_position
		await _ticks(30)
		Tunables.set_value(&"props", &"friction", 0.1)
		chair.linear_velocity = car.global_transform.basis.x * 3.0
		await _ticks(12)
		Tunables.set_value(&"props", &"friction", later)
		await _ticks(3 * HZ)
		slid.append(chair.global_position.distance_to(from))
		chair.free()
	_log("a chair sliding at 3 m/s with friction 0.1 goes, when it stays 0.1 and when it becomes 1.0 after 0.1 s, m", slid)
	assert_gt(slid[0], slid[1] * 1.5)


func test_a_prop_lying_asleep_takes_a_new_slider_value_at_once() -> void:
	# Every prop in the city is asleep until something touches it.
	var chair := _chair_aside()
	for i in 5 * HZ:
		if chair.sleeping:
			break
		await get_tree().physics_frame
	assert_true(chair.sleeping, "it has to have gone to sleep")
	Tunables.set_value(&"props", &"friction", 1.0)
	Tunables.set_value(&"props", &"drag", 3.0)
	await _ticks(2)
	assert_true(chair.sleeping, "and changing a slider does not wake it")
	assert_almost_eq(chair.physics_material_override.friction, 1.0, 0.001)
	assert_almost_eq(chair.linear_damp, 3.0, 0.001)
	chair.free()


func test_a_moving_prop_follows_the_sliders_when_they_are_reset_or_loaded() -> void:
	# `reset_to_defaults()` and `load_from()` announce nothing, so a prop that is moving looks.
	Tunables.set_value(&"props", &"friction", 1.0)
	Tunables.set_value(&"props", &"drag", 3.0)
	var chair := _chair_aside()
	await _ticks(30)
	chair.linear_velocity = car.global_transform.basis.x * 3.0
	await _ticks(2)
	assert_almost_eq(chair.physics_material_override.friction, 1.0, 0.001)
	Tunables.reset_to_defaults()
	await _ticks(2)
	assert_almost_eq(chair.physics_material_override.friction, Tunables.f(&"props", &"friction"), 0.001)
	assert_almost_eq(chair.linear_damp, Tunables.f(&"props", &"drag"), 0.001)
	chair.free()


# --- the camera ---

func test_the_camera_stays_with_him_while_he_is_thrown_and_when_he_gets_up() -> void:
	player.global_position = _ahead(12.0)
	await _ticks(10)
	var stood := player.global_position
	_launch(20.0)
	var farthest := 0.0
	var step_at_hit := 0.0
	var step_at_get_up := 0.0
	var biggest_other_step := 0.0
	var last_camera := rig.camera.global_position
	var last_him := player.knockdown.hips_position()
	var last_state := player.knockdown.state
	var was_limp := false
	var ticks := 0
	while ticks < 10 * HZ and not (was_limp and player.knockdown.state == Knockdown.State.STANDING and ticks % HZ == 0):
		await _hold(20.0)
		ticks += 1
		var him := player.knockdown.hips_position()
		var state := player.knockdown.state
		# How far the camera moved this tick beyond how far he did.
		var step := (rig.camera.global_position - last_camera).length() - (him - last_him).length()
		if state == Knockdown.State.LIMP and last_state == Knockdown.State.STANDING:
			step_at_hit = step
			was_limp = true
		elif state == Knockdown.State.STANDING and last_state != Knockdown.State.STANDING:
			step_at_get_up = step
		else:
			biggest_other_step = maxf(biggest_other_step, step)
		if was_limp:
			farthest = maxf(farthest, rig.camera.global_position.distance_to(him))
			if state == Knockdown.State.LIMP:
				assert_eq(rig.target, player.knockdown.follow_node())
		last_camera = rig.camera.global_position
		last_him = him
		last_state = state
	var thrown := player.global_position.distance_to(stood)
	_log("thrown, m", thrown)
	_log("farthest the camera got from his hips, m", farthest)
	_log("camera step beyond his own on the tick he was hit, m", step_at_hit)
	_log("camera step beyond his own on the tick he stood, m", step_at_get_up)
	_log("biggest such step on any other tick, m", biggest_other_step)
	assert_true(was_limp)
	assert_gt(thrown, 10.0)
	assert_lt(farthest, Tunables.f(&"camera", &"limp_distance") + 1.5,
		"it follows his body, not the spot where he was hit")
	assert_eq(rig.target, player)
	assert_eq(rig.mode, CameraRig.Mode.FOOT)
	assert_lt(rig.camera.global_position.distance_to(player.global_position), 6.0)
	assert_lt(biggest_other_step, 0.25, "no jump but the two changes of distance")


func test_prop_drag_is_read_live() -> void:
	# The cone exists before the slider moves, and the slider moves again while it flies.
	var went: Array[float] = []
	for later: float in [0.0, 3.0]:
		Tunables.reset_to_defaults()
		var cone := LooseProp.make(&"cone")
		area.add_child(cone)
		cone.global_position = _ahead(6.0, 4.0) + Vector3.UP * 3.0
		var from := cone.global_position
		await _ticks(2)
		Tunables.set_value(&"props", &"drag", 0.0)
		cone.linear_velocity = car.global_transform.basis.x * 10.0
		await _ticks(6)
		Tunables.set_value(&"props", &"drag", later)
		await _ticks(HZ / 2)
		went.append(car.global_transform.basis.x.dot(cone.global_position - from))
		cone.free()
	_log("a cone thrown at 10 m/s with no drag goes in 0.55 s, when it stays 0 and when it becomes 3 after 0.05 s, m", went)
	assert_gt(went[0], went[1] * 1.5)


# --- a prop between the car and a person ---

func test_a_prop_riding_the_nose_neither_shields_him_nor_stops_the_car() -> void:
	# A prop standing just in front of him is still on the nose when it reaches him: further
	# off it would have been knocked aside before the car got to him.
	for kind: StringName in [&"chair", &"trash_can", &"cone"]:
		for speed: float in [2.0, 5.0, 12.0]:
			var which := "%s on the nose at %.0f m/s" % [kind, speed]
			car.place(area.spawn_point(&"car_straight"))
			var man := _pedestrian(_ahead(14.0, 0.1))
			var prop := LooseProp.make(kind)
			area.add_child(prop)
			prop.global_position = _ahead(13.0) + Vector3.UP * (prop.half_height + 0.005)
			await _ticks(30)
			var stood := man.global_position
			var limps: Array[int] = [0]
			man.knockdown.went_limp.connect(_count.bind(limps))
			_launch(speed)
			var slowest := speed
			var upright_in_the_car := 0
			for i in roundi((14.0 / speed + 1.5) * HZ):
				await _hold(speed)
				slowest = minf(slowest, car.forward_speed())
				if man.knockdown.state != Knockdown.State.LIMP \
						and _is_under_the_car(man.global_position, -CharacterBase.RADIUS):
					upright_in_the_car += 1
			var aside := absf(car.global_transform.basis.x.dot(man.knockdown.hips_position() - stood))
			gut.p("    %s: the car's slowest %.2f m/s; he went limp %d times, ends %.1f m to the side, upright inside the car for %d ticks" % [
				which, slowest, limps[0], aside, upright_in_the_car])
			assert_gt(car.to_local(stood).z, 1.0, "%s: the car got to where he stood" % which)
			assert_gt(slowest, speed * 0.85, "%s: he stopped the car through it" % which)
			assert_eq(upright_in_the_car, 0, which)
			if speed >= Tunables.f(&"ragdoll", &"vehicle_knockdown_speed"):
				assert_eq(limps[0], 1, "%s: the car knocks him down as it would without it" % which)
			else:
				assert_eq(limps[0], 0, "%s: a creeping car only moves him" % which)
				assert_gt(aside, 0.9, "%s: and it does move him aside" % which)
			man.free()
			prop.free()


func test_a_prop_is_pushed_by_a_vehicle_only_while_one_drives_into_it() -> void:
	car.place(area.spawn_point(&"car_straight"))
	var can := _can_at(_ahead(RaycastCar.BODY_SIZE.z * 0.5 + 0.31))
	await _ticks(60)
	assert_null(can.pushing_vehicle(), "a can leaning on a parked car is only a can")
	# Creeping: any faster and the car knocks it off its nose.
	var creep := Tunables.f(&"props", &"shed_min_speed") * 0.7
	_launch(creep)
	var pushed := 0
	for i in HZ:
		await _hold(creep)
		if can.pushing_vehicle() == car:
			pushed += 1
	assert_gt(pushed, HZ / 2, "the car is pushing it along")
	car.linear_velocity = Vector3.ZERO
	car.intent.throttle = 0.0
	car.intent.brake = 1.0
	await _ticks(HZ)
	assert_null(can.pushing_vehicle(), "the car has stopped")


func test_a_prop_clipped_by_the_car_does_not_floor_a_bystander_the_car_would_miss() -> void:
	var half_width := RaycastCar.BODY_SIZE.x * 0.5
	var reached := 0
	var staggered := 0
	for kind: StringName in [&"chair", &"trash_can"]:
		for speed: float in [5.0, 12.0]:
			for clear: float in [0.25, 0.5]:
				var which := "%s, car at %.0f m/s, he stands %.2f m clear of its side" % [kind, speed, clear]
				car.place(area.spawn_point(&"car_straight"))
				var man := _pedestrian(_ahead(14.0, half_width + CharacterBase.RADIUS + clear))
				var prop := LooseProp.make(kind)
				area.add_child(prop)
				# A hand's breadth of it is in the car's way; it stands 0.9 m short of him.
				prop.global_position = _ahead(13.1, half_width + 0.1) + Vector3.UP * (prop.half_height + 0.005)
				await _ticks(30)
				var limps: Array[int] = [0]
				var staggers: Array[int] = [0]
				man.knockdown.went_limp.connect(_count.bind(limps))
				man.staggered.connect(_count.bind(staggers))
				_launch(speed)
				var touched := false
				var nearest_hull := INF
				for i in roundi((14.0 / speed + 1.0) * HZ):
					await _hold(speed)
					touched = touched or man.impact_sensor.overlaps_body(prop)
					var local := car.to_local(man.global_position)
					if absf(local.z) < RaycastCar.BODY_SIZE.z * 0.5:
						nearest_hull = minf(nearest_hull, absf(local.x) - half_width - CharacterBase.RADIUS)
				gut.p("    %s: the prop reached him %s; limp %d, staggers %d; the car's side passed %.2f m from him" % [
					which, touched, limps[0], staggers[0], nearest_hull])
				assert_eq(limps[0], 0, "%s: a prop does not knock anyone down" % which)
				assert_lte(staggers[0], 1, which)
				assert_gt(nearest_hull, ImpactSensor.MARGIN, "%s: the car itself has to miss him" % which)
				if kind == &"chair":
					assert_eq(staggers[0], 0, "%s: and a chair is too light to count" % which)
				reached += 1 if touched else 0
				staggered += staggers[0]
				man.free()
				prop.free()
				await _ticks(5)
	assert_gte(reached, 6, "the prop has to have reached him in most of the eight")
	assert_gte(staggered, 2, "and a can that does staggers him")


func test_who_is_in_the_way_of_a_moving_car() -> void:
	var half_width := RaycastCar.BODY_SIZE.x * 0.5
	var beside := half_width + CharacterBase.RADIUS
	# Ahead of it: dead ahead, off its side by less than the sensor reaches, and by more.
	var ahead := _pedestrian(_ahead(10.0))
	var grazed := _pedestrian(_ahead(12.0, -(beside + ImpactSensor.MARGIN - 0.05)))
	var clear := _pedestrian(_ahead(14.0, beside + ImpactSensor.MARGIN + 0.05))
	var behind := _pedestrian(_ahead(-6.0))
	await _ticks(5)
	for who: Pedestrian in [ahead, grazed, clear, behind]:
		assert_false(who.impact_sensor.in_the_way_of(car), "a car standing still is on its way to nobody")
	_launch(5.0)
	assert_true(ahead.impact_sensor.in_the_way_of(car), "dead ahead")
	assert_true(grazed.impact_sensor.in_the_way_of(car), "within reach of its side as it passes")
	assert_false(clear.impact_sensor.in_the_way_of(car), "clear of its side")
	assert_false(behind.impact_sensor.in_the_way_of(car), "behind it")
	_launch(-5.0)
	assert_true(behind.impact_sensor.in_the_way_of(car), "behind it, and it is reversing")
	assert_false(ahead.impact_sensor.in_the_way_of(car), "ahead of it, and it is reversing")
	car.linear_velocity = Vector3.ZERO
	for who: Pedestrian in [ahead, grazed, clear, behind]:
		who.free()


func test_a_parked_car_behind_him_does_not_put_him_in_the_way_of_one_that_passes() -> void:
	# He stands at the nose of a parked car, clear of the lane. What matters is whether the car
	# that clipped the can would reach him, not whether some car lies back along its way.
	var half_width := RaycastCar.BODY_SIZE.x * 0.5
	for speed: float in [5.0, 12.0]:
		car.place(area.spawn_point(&"car_straight"))
		var right := half_width + CharacterBase.RADIUS + 0.25
		var man := _pedestrian(_ahead(14.0, right))
		var parked := RaycastCar.new()
		area.add_child(parked)
		var behind_him := 14.0 - CharacterBase.RADIUS - 0.05 - RaycastCar.BODY_SIZE.z * 0.5
		parked.place(Transform3D(car.global_transform.basis,
			car.to_global(Vector3(right + half_width - 0.05, 0.0, -behind_him))))
		var can := _can_at(_ahead(13.4, half_width + 0.1))
		await _ticks(60)
		var limps: Array[int] = [0]
		var staggers: Array[int] = [0]
		man.knockdown.went_limp.connect(_count.bind(limps))
		man.staggered.connect(_count.bind(staggers))
		_launch(speed)
		var touched := false
		for i in roundi((14.0 / speed + 1.0) * HZ):
			await _hold(speed)
			touched = touched or man.impact_sensor.overlaps_body(can)
		gut.p("    car at %.0f m/s: the can reached him %s; limp %d, staggers %d" % [speed, touched, limps[0], staggers[0]])
		assert_true(touched, "the can has to have reached him")
		assert_eq(limps[0], 0, "at %.0f m/s" % speed)
		assert_lte(staggers[0], 1)
		man.free()
		can.free()
		parked.free()
		await _ticks(5)


func test_a_props_list_of_contacts_has_room_for_the_car_among_everything_else() -> void:
	# The list counts points of contact, not bodies: the road alone is four of them for a can.
	# A full list drops what does not fit, and the car is what `pushing_vehicle()` looks for.
	var most := 0
	for kind: StringName in [&"trash_can", &"chair"]:
		car.place(area.spawn_point(&"car_straight"))
		var prop := LooseProp.make(kind)
		area.add_child(prop)
		prop.global_position = _ahead(6.0) + Vector3.UP * (prop.half_height + 0.005)
		var other := _can_at(_ahead(8.2, 0.1))
		var man := _pedestrian(_ahead(7.0))
		await _ticks(30)
		man.knockdown.knock_down(car.global_transform.basis.z * 40.0, man.global_position + Vector3.UP * 1.4)
		await _ticks(150)
		_launch(4.0)
		var full := 0
		for i in 3 * HZ:
			await _hold(4.0)
			var count := PhysicsServer3D.body_get_direct_state(prop.get_rid()).get_contact_count()
			most = maxi(most, count)
			if count >= prop.max_contacts_reported:
				full += 1
		assert_eq(full, 0, "%s: ticks on which its list was full" % kind)
		prop.free()
		other.free()
		man.free()
		await _ticks(5)
	_log("most points of contact on a prop between a car, a limp body and a can", most)
	assert_gt(most, 6, "it has to have been crowded")


func test_a_thrown_can_staggers_him_whatever_part_of_a_tick_it_arrives_in() -> void:
	# At 14 m/s a can covers more than the sensor's margin in a tick: in some starts it reaches
	# his capsule, and loses its speed to it, before the sensor has seen it coming.
	var speed := 14.0
	var slowest_sent := INF
	var fastest_sent := 0.0
	for phase in 12:
		var man := _pedestrian(ped.global_position + Vector3(0, 0, 6.0))
		await _ticks(20)
		var staggers: Array[int] = [0]
		man.staggered.connect(_count.bind(staggers))
		var can := LooseProp.make(&"trash_can")
		area.add_child(can)
		can.global_position = man.global_position \
			+ Vector3(2.0 + phase * speed * TICK / 12.0, can.half_height + 0.02, 0.0)
		can.linear_velocity = Vector3(-speed, 0, 0)
		var sent := 0.0
		for i in 60:
			await get_tree().physics_frame
			sent = maxf(sent, man.velocity.length())
		slowest_sent = minf(slowest_sent, sent)
		fastest_sent = maxf(fastest_sent, sent)
		assert_eq(staggers[0], 1, "start %d of 12" % phase)
		assert_eq(man.knockdown.state, Knockdown.State.STANDING)
		man.free()
		can.free()
	_log("can at 14 m/s, 12 starts a twelfth of a tick apart: slowest he was sent, m/s", slowest_sent)
	_log("and fastest, m/s", fastest_sent)
	assert_gt(slowest_sent, 0.5, "struck with the speed it came at, not with what it had left")
	assert_gt(slowest_sent, fastest_sent * 0.9, "the same blow whenever it lands")


func test_running_at_a_creeping_car_does_not_floor_him() -> void:
	# The car is doing 1.5 m/s: a nudge. What he adds by sprinting into its nose does not count.
	car.place(area.spawn_point(&"car_straight"))
	player.global_position = _ahead(12.0)
	await _ticks(30)
	var staggers: Array[int] = [0]
	player.staggered.connect(_count.bind(staggers))
	_launch(1.5)
	var way := car.global_position - player.global_position
	rig.yaw_deg = rad_to_deg(atan2(-way.x, -way.z))
	var fastest := 0.0
	for i in 3 * HZ:
		car.intent.throttle = 0.6 if car.forward_speed() < 1.5 else 0.0
		player.intent.move = Vector2(0, 1)
		player.intent.run = true
		await get_tree().physics_frame
		if staggers[0] == 0:
			fastest = maxf(fastest, player.velocity.length())
	player.intent.move = Vector2.ZERO
	player.intent.run = false
	_log("he ran at it at, m/s", fastest)
	assert_gt(fastest, Tunables.f(&"ragdoll", &"vehicle_knockdown_speed") + 1.0,
		"he was going faster than a car needs to floor him")
	assert_eq(staggers[0], 1, "the car reached him")
	assert_eq(player.knockdown.state, Knockdown.State.STANDING)


func test_a_car_that_keeps_its_speed_does_not_carry_him_on_its_nose() -> void:
	# Hit square by a slow car, or in the air, he folds over the nose and friction keeps him
	# there. Carried, he was limp for 6 to 10 s and floored again as he got up in front of it.
	var limit := Tunables.f(&"ragdoll", &"max_limp_time") + Tunables.f(&"ragdoll", &"get_up_time")
	for case: Array in [[7.0, false], [3.0, true], [5.0, true]]:
		var speed: float = case[0]
		var jumps: bool = case[1]
		var which := "%.0f m/s, he %s" % [speed, "jumps" if jumps else "stands"]
		car.place(area.spawn_point(&"car_straight"))
		player.global_position = _ahead(8.0)
		await _ticks(30)
		var limps: Array[int] = [0]
		var counted := _count.bind(limps)
		player.knockdown.went_limp.connect(counted)
		_launch(speed)
		var jumped := false
		var on_the_car := 0
		var down := 0
		var longest_down := 0
		for i in 10 * HZ:
			var gap := -car.to_local(player.global_position).z - RaycastCar.BODY_SIZE.z * 0.5
			player.intent.jump = jumps and not jumped and gap < speed * 0.3
			jumped = jumped or player.intent.jump
			await _hold(speed)
			var hips := car.to_local(player.knockdown.hips_position())
			if player.knockdown.state == Knockdown.State.LIMP and hips.y > 0.3 \
					and _is_under_the_car(player.knockdown.hips_position()):
				on_the_car += 1
			down = down + 1 if player.knockdown.state != Knockdown.State.STANDING else 0
			longest_down = maxi(longest_down, down)
		gut.p("    %s: went limp %d times, limp on the car %.2f s, off his feet %.2f s at most" % [
			which, limps[0], on_the_car * TICK, longest_down * TICK])
		assert_eq(limps[0], 1, "%s: floored once" % which)
		assert_lt(on_the_car * TICK, 1.5, "%s: carried" % which)
		assert_lt(longest_down * TICK, limit, which)
		assert_eq(player.knockdown.state, Knockdown.State.STANDING, which)
		player.knockdown.went_limp.disconnect(counted)


# --- what runs into a prop knocks it aside ---

const PROP_REACH := {&"trash_can": 0.3, &"chair": 0.32, &"cone": 0.18}


func _prop_ahead(kind: StringName, ahead: float, right: float) -> LooseProp:
	var prop := LooseProp.make(kind)
	area.add_child(prop)
	prop.global_position = _ahead(ahead, right) + Vector3.UP * (prop.half_height + 0.005)
	return prop


## Drives at `speed` for `seconds` and says how the car and `prop` got on:
## `on_nose`: seconds from the car first touching it until it was out of the car's way for good
## (not touching, and beside the width the car sweeps or behind its nose and not under it); -1.0
## if they never touched. `fastest`: the prop's top speed. `slowest`: the car's lowest.
## `aside`: the prop's speed across the car's path a tenth of a second after they touched.
func _drive_into_prop(prop: LooseProp, speed: float, seconds: float) -> Dictionary:
	var half := RaycastCar.BODY_SIZE * 0.5
	var reach: float = PROP_REACH[prop.kind]
	var contact := -1
	var last_in_way := -1
	var out := {&"on_nose": -1.0, &"fastest": 0.0, &"slowest": speed, &"aside": 0.0, &"rise": 0.0}
	var level := car.global_position.y
	_launch(speed)
	for i in roundi(seconds * HZ):
		await _hold(speed)
		var touching := car in prop.get_colliding_bodies()
		if touching and contact < 0:
			contact = i
		if contact < 0:
			continue
		var at := car.to_local(prop.global_position)
		var ahead := absf(at.x) < half.x + reach and at.z < -half.z + reach
		var under := absf(at.x) < half.x and absf(at.z) < half.z
		if touching or ahead or under:
			last_in_way = i
		if i == contact + 12:
			out[&"aside"] = absf(prop.linear_velocity.dot(car.global_transform.basis.x))
		out[&"fastest"] = maxf(out[&"fastest"], prop.linear_velocity.length())
		out[&"slowest"] = minf(out[&"slowest"], car.forward_speed())
		out[&"rise"] = maxf(out[&"rise"], car.global_position.y - level)
	if contact >= 0:
		out[&"on_nose"] = (last_in_way - contact) * TICK
	return out


func test_a_prop_struck_by_the_car_is_knocked_off_its_nose() -> void:
	# Sliding on the road it stays upright against the nose, and a car loses nothing to it: left
	# to the contact alone it rode there for as long as the car kept going.
	for speed: float in [8.0, 20.0]:
		for layout: Array in [[&"trash_can", 0.0], [&"trash_can", 0.5], [&"chair", 0.0],
				[&"chair", -0.5], [&"cone", 0.5]]:
			var which := "%s %.1f m off centre at %.0f m/s" % [layout[0], layout[1], speed]
			car.place(area.spawn_point(&"car_straight"))
			var prop := _prop_ahead(layout[0], 8.0, layout[1])
			await _ticks(30)
			var run := await _drive_into_prop(prop, speed, 3.5)
			var at := car.to_local(prop.global_position)
			gut.p("    %s: on the nose %.2f s, leaves %.1f m/s across; fastest %.1f m/s; the car's slowest %.2f, rose %.3f m; ends %.1f m to its %s, %s" % [
				which, run[&"on_nose"], run[&"aside"], run[&"fastest"], run[&"slowest"], run[&"rise"],
				absf(at.x), "right" if at.x > 0.0 else "left",
				"standing" if prop.global_transform.basis.y.y > 0.7 else "lying"])
			assert_gte(run[&"on_nose"], 0.0, "%s: the car has to have struck it" % which)
			assert_lt(run[&"on_nose"], 1.0, "%s: it rode the nose" % which)
			assert_lt(run[&"fastest"], speed * 1.5, "%s: fired off" % which)
			assert_gt(run[&"slowest"], speed * 0.95, "%s: it slowed the car" % which)
			assert_lt(run[&"rise"], 0.03, "%s: it lifted the car" % which)
			# Dead ahead it goes to the right; otherwise to the side it was nearer.
			assert_eq(at.x > 0.0, layout[1] >= 0.0, "%s: the side it went" % which)
			prop.free()


func test_a_slow_car_still_knocks_it_aside_and_a_creeping_one_only_pushes_it() -> void:
	for kind: StringName in [&"trash_can", &"chair"]:
		car.place(area.spawn_point(&"car_straight"))
		var prop := _prop_ahead(kind, 4.0, 0.0)
		await _ticks(30)
		var run := await _drive_into_prop(prop, 3.0, 5.0)
		gut.p("    %s at 3 m/s: on the nose %.2f s, fastest %.1f m/s" % [kind, run[&"on_nose"], run[&"fastest"]])
		assert_gte(run[&"on_nose"], 0.0)
		assert_lt(run[&"on_nose"], 2.0, "%s: within a few seconds" % kind)
		prop.free()
	# Slower than `props.shed_min_speed` it is pushed along, as anything is.
	var least := Tunables.f(&"props", &"shed_min_speed")
	car.place(area.spawn_point(&"car_straight"))
	var pushed := _prop_ahead(&"trash_can", 3.0, 0.0)
	await _ticks(30)
	var slow := await _drive_into_prop(pushed, least * 0.7, 5.0)
	gut.p("    can at %.1f m/s: on the nose %.2f s, across at %.2f m/s" % [least * 0.7, slow[&"on_nose"], slow[&"aside"]])
	assert_gt(slow[&"on_nose"], 3.0, "it is still on the nose")
	assert_lt(slow[&"aside"], 0.2, "nothing sent it aside")
	assert_true(car in pushed.get_colliding_bodies())


func test_a_car_never_sends_a_prop_aside_faster_than_it_came() -> void:
	# `props.shed_side_speed` is more than this car's own speed.
	var speed := 1.6
	assert_gt(Tunables.f(&"props", &"shed_side_speed"), speed)
	assert_gt(speed, Tunables.f(&"props", &"shed_min_speed"))
	for kind: StringName in [&"trash_can", &"cone"]:
		car.place(area.spawn_point(&"car_straight"))
		var prop := _prop_ahead(kind, 3.0, 0.0)
		await _ticks(30)
		var run := await _drive_into_prop(prop, speed, 4.0)
		gut.p("    %s at %.1f m/s: fastest %.2f m/s, across at %.2f m/s, on the nose %.2f s" % [
			kind, speed, run[&"fastest"], run[&"aside"], run[&"on_nose"]])
		assert_gt(run[&"aside"], speed * 0.3, "%s: it is knocked aside" % kind)
		# Aside no faster than the car came, and ahead a tenth faster: 1.49 of its speed.
		assert_lt(run[&"aside"], speed * 1.1, "%s: flicked aside" % kind)
		assert_lt(run[&"fastest"], speed * 1.6, "%s: flicked away" % kind)
		prop.free()


func test_a_fast_car_sends_what_it_strikes_on_ahead_and_how_much_is_read_live() -> void:
	# At 28 m/s the car covers 0.23 m a tick, so its nose is past the front of a can lying in
	# the road before the two are seen to touch. Only brought up to the car's speed, the can
	# stays under the leading edge of the hull, pressed into the road and lifting the car,
	# until it has slid off the nose, and the next thing in the road meets a car still
	# rocking from it. How far past depends on where the tick falls, and one can by chance:
	# twenty-four, a centimetre apart, over the road covered in a tick.
	var speed := 28.0
	var lying := Basis(Vector3.RIGHT, PI / 2.0)    # its axis across the road
	var under: Array[int] = []
	var rose: Array[float] = []
	var fastest: Array[float] = []
	for share: float in [Tunables.f(&"props", &"shed_ahead_share"), 0.0, 0.3]:
		Tunables.set_value(&"props", &"shed_ahead_share", share)
		under.append(0)
		rose.append(0.0)
		fastest.append(0.0)
		for nth in 24:
			car.place(area.spawn_point(&"car_straight"))
			var can := _prop_ahead(&"trash_can", 20.0, 0.0)
			can.global_transform = Transform3D(lying, _ahead(20.0 + nth * 0.01) + Vector3.UP * 0.33)
			await _ticks(60)
			var height := car.global_position.y
			_launch(speed)
			for i in HZ:
				await _hold(speed)
				var at := car.to_local(can.global_position)
				# Its middle is less than 0.27 m ahead of the nose (0.32 when they only touch).
				if absf(at.x) < RaycastCar.BODY_SIZE.x * 0.5 and at.z < 0.0 \
						and at.z > -RaycastCar.BODY_SIZE.z * 0.5 - 0.27:
					under[-1] += 1
				rose[-1] = maxf(rose[-1], car.global_position.y - height)
				fastest[-1] = maxf(fastest[-1], can.linear_velocity.length())
			can.free()
	gut.p("    sent ahead 0.1, 0 and 0.3 faster: under the leading edge for %s ticks in all, the car rose %s m, fastest %s m/s" % [
		str(under), str(rose), str(fastest)])
	assert_lt(float(under[0]), under[1] * 0.75, "sent ahead, it parts from the nose")
	assert_lt(float(under[2]), under[0] * 0.6, "and sooner with three times the share")
	assert_gt(fastest[2], fastest[0] + speed * 0.1, "three times the share")
	assert_lt(fastest[0], speed * 1.35, "fired off")


func test_how_a_prop_is_knocked_aside_is_read_live() -> void:
	# The least speed: above the car's, and the can rides the nose as it would without any of this.
	Tunables.set_value(&"props", &"shed_min_speed", 10.0)
	var can := _prop_ahead(&"trash_can", 6.0, 0.0)
	await _ticks(30)
	var run := await _drive_into_prop(can, 8.0, 3.0)
	gut.p("    least speed 10 m/s, car at 8: on the nose %.2f s" % run[&"on_nose"])
	assert_gt(run[&"on_nose"], 2.0)
	assert_true(car in can.get_colliding_bodies())
	can.free()
	# The share of the car's speed and the least speed aside.
	var across: Array[float] = []
	for setting: Array in [[0.45, 2.5], [0.9, 2.5], [0.0, 2.5], [0.0, 5.0]]:
		Tunables.reset_to_defaults()
		Tunables.set_value(&"props", &"shed_side_share", setting[0])
		Tunables.set_value(&"props", &"shed_side_speed", setting[1])
		car.place(area.spawn_point(&"car_straight"))
		can = _prop_ahead(&"trash_can", 6.0, 0.0)
		await _ticks(30)
		run = await _drive_into_prop(can, 8.0, 1.5)
		across.append(run[&"aside"])
		can.free()
	gut.p("    across at share 0.45, 0.9, and at no share with 2.5 and 5.0 m/s least: %s m/s" % str(across))
	assert_gt(across[1], across[0] * 1.5, "twice the share")
	assert_lt(across[2], across[0] * 0.8, "no share leaves the least speed")
	assert_gt(across[3], across[2] * 1.5, "twice the least speed")
	# The time before it can be knocked again: a can the car is still pushing is knocked once
	# more after it, so with a long time it is on the nose for longer.
	var on_nose: Array[float] = []
	for rearm: float in [0.3, 3.0]:
		Tunables.reset_to_defaults()
		Tunables.set_value(&"props", &"shed_rearm_time", rearm)
		Tunables.set_value(&"props", &"shed_side_speed", 1.5)
		car.place(area.spawn_point(&"car_straight"))
		can = _prop_ahead(&"trash_can", 4.0, 0.0)
		await _ticks(30)
		run = await _drive_into_prop(can, 2.0, 7.0)
		on_nose.append(run[&"on_nose"])
		can.free()
	gut.p("    on the nose, knocked at 1.5 m/s every 0.3 s and every 3 s: %s s" % str(on_nose))
	assert_lt(on_nose[0], on_nose[1] - 1.0)


func test_walking_or_running_into_a_standing_prop_knocks_it_out_of_his_way() -> void:
	# His capsule gives nothing: left to the contact alone, a prop that slides stays against his
	# legs for as far as he goes.
	# Along the road, 3 m to the left of the car.
	var from := player.global_position
	var forward := -car.global_transform.basis.z
	var right := car.global_transform.basis.x
	for run: bool in [false, true]:
		for layout: Array in [[&"trash_can", 0.0], [&"trash_can", 0.1], [&"chair", 0.0],
				[&"chair", -0.1], [&"cone", 0.0]]:
			var which := "%s into a %s %.1f m off his line" % ["running" if run else "walking", layout[0], layout[1]]
			player.global_position = from
			player.velocity = Vector3.ZERO
			var prop := LooseProp.make(layout[0])
			area.add_child(prop)
			prop.global_position = from + forward * 3.0 + right * layout[1] + Vector3.UP * (prop.half_height + 0.005)
			await _ticks(30)
			var stood := prop.global_position
			# Lying down it is longer than it is wide.
			var reach: float = CharacterBase.RADIUS + PROP_REACH[layout[0]] + 0.2
			var staggers: Array[int] = [0]
			var counted := _count.bind(staggers)
			player.staggered.connect(counted)
			var touched := -1
			var last_in_way := -1
			var sender: Node3D = null
			rig.yaw_deg = rad_to_deg(atan2(-forward.x, -forward.z))
			for i in 5 * HZ:
				player.intent.move = Vector2(0, 1)
				player.intent.run = run
				await get_tree().physics_frame
				if touched < 0 and prop.global_position.distance_to(stood) > 0.01:
					touched = i
					sender = prop.sent_by
				if touched < 0:
					continue
				var apart := prop.global_position - player.global_position
				# Ahead of him or level with him, and within his width and its own.
				if apart.dot(forward) > -0.2 and absf(apart.dot(right)) < reach:
					last_in_way = i
			player.intent.move = Vector2.ZERO
			player.intent.run = false
			var behind := (player.global_position - prop.global_position).dot(forward)
			gut.p("    %s: in his way %.2f s; it ends %.1f m behind him and %.1f m to the side of his line, %s; he ends %.2f m off his line" % [
				which, (last_in_way - touched) * TICK, behind, absf((prop.global_position - from).dot(right)),
				"standing" if prop.global_transform.basis.y.y > 0.7 else "lying",
				absf((player.global_position - from).dot(right))])
			assert_gte(touched, 0, "%s: he has to have walked into it" % which)
			assert_lt((last_in_way - touched) * TICK, 1.0, "%s: it stayed in his way" % which)
			assert_gt(behind, 2.0, "%s: he left it behind" % which)
			assert_eq(sender, player, "%s: what it runs into is his doing" % which)
			assert_eq(staggers[0], 0, "%s: he staggered himself on it" % which)
			assert_eq(player.knockdown.state, Knockdown.State.STANDING)
			player.staggered.disconnect(counted)
			prop.free()
			await _ticks(30)


func test_walking_into_a_prop_he_is_kicking_does_not_knock_it_off_his_aim() -> void:
	# All but touching it: he walks into it while the kick is still winding up.
	var can := _can_at(player.global_position + Vector3(0, 0, -0.75))
	await _ticks(30)
	rig.yaw_deg = 0.0
	var started := false
	var across := 0.0
	var fastest := 0.0
	for i in 2 * HZ:
		player.intent.move = Vector2(0, 1)
		if not started:
			started = player.attacker.start(&"kick")
		await get_tree().physics_frame
		fastest = maxf(fastest, can.linear_velocity.length())
		if can.linear_velocity.length() > 6.0:
			across = maxf(across, absf(can.linear_velocity.x))
	player.intent.move = Vector2.ZERO
	_log("kicked on the move: the can's fastest, m/s", fastest)
	_log("kicked on the move: its speed across his aim, m/s", across)
	assert_gt(fastest, 8.0, "the kick has to have landed")
	assert_lt(across, 0.3)


func test_a_can_knocked_off_the_nose_into_a_bystander_staggers_him_and_he_blames_the_car() -> void:
	# Where the can goes, with nobody there.
	var speed := 12.0
	var can := _prop_ahead(&"trash_can", 8.0, 0.3)
	await _ticks(30)
	_launch(speed)
	var struck := -1
	var path: Array[Vector3] = []
	for i in 2 * HZ:
		await _hold(speed)
		if struck < 0 and car in can.get_colliding_bodies():
			struck = i
		if struck >= 0:
			path.append(can.global_position)
	assert_gte(struck, 0)
	can.free()
	# The same again with a man standing where it was 0.6 s after the car struck it.
	car.place(area.spawn_point(&"car_straight"))
	var where := path[72]
	var man := _pedestrian(Vector3(where.x, ped.global_position.y, where.z))
	man.forced_reaction = Pedestrian.Reaction.BACK_AWAY
	can = _prop_ahead(&"trash_can", 8.0, 0.3)
	await _ticks(30)
	var beside := absf(car.to_local(man.global_position).x) - RaycastCar.BODY_SIZE.x * 0.5 - CharacterBase.RADIUS
	_log("the bystander stands clear of the side of the car by, m", beside)
	assert_gt(beside, 0.5, "the car itself has to miss him")
	var staggers: Array[int] = [0]
	var limps: Array[int] = [0]
	man.staggered.connect(_count.bind(staggers))
	man.knockdown.went_limp.connect(_count.bind(limps))
	_launch(speed)
	var sender: Node3D = null
	var offender: Node3D = null
	for i in 3 * HZ:
		await _hold(speed)
		if can.sent_by != null:
			sender = can.sent_by
		if man._offender != null:
			offender = man._offender
	_log("the bystander staggered, times", staggers[0])
	assert_eq(sender, car, "the car sent it")
	assert_eq(staggers[0], 1, "the can staggers him")
	assert_eq(limps[0], 0, "a prop never knocks anyone down")
	assert_eq(offender, car, "and it is the car he blames")
	assert_eq(man.knockdown.state, Knockdown.State.STANDING)


func test_a_prop_knocked_into_him_and_the_car_behind_it_are_one_arrival() -> void:
	# The prop stands just before a man in the car's way. The car knocks it into him and is
	# there itself a moment later: he is nudged once or floored once, never both, never twice.
	var worst_early := 0.0
	for kind: StringName in [&"trash_can", &"chair"]:
		for speed: float in [2.0, 5.0, 12.0]:
			for gap: float in [0.6, 0.7, 1.0, 1.5]:
				# The player only where he keeps his feet: floored, he is not back where
				# the next row wants him.
				for who: String in (["pedestrian", "player"] if speed < 2.5 else ["pedestrian"]):
					var which := "%s %.1f m before the %s, car at %.0f m/s" % [kind, gap, who, speed]
					car.place(area.spawn_point(&"car_straight"))
					var man: CharacterBase = _pedestrian(_ahead(14.0, 0.1)) if who == "pedestrian" else player
					if who == "player":
						player.global_position = _ahead(14.0, 0.1)
						player.velocity = Vector3.ZERO
					var prop := _prop_ahead(kind, 14.0 - gap, 0.0)
					await _ticks(30)
					var stood := man.global_position
					var limps: Array[int] = [0]
					var staggers: Array[int] = [0]
					var limped := _count.bind(limps)
					var staggered := _count.bind(staggers)
					man.knockdown.went_limp.connect(limped)
					man.staggered.connect(staggered)
					_launch(speed)
					var slowest := speed
					var early := -1.0
					for i in roundi((14.0 / speed + 1.5) * HZ):
						await _hold(speed)
						slowest = minf(slowest, car.forward_speed())
						if early < 0.0 and limps[0] + staggers[0] > 0:
							# How far the nose still was from him when he was first moved.
							early = maxf(-car.to_local(stood).z - RaycastCar.BODY_SIZE.z * 0.5 - CharacterBase.RADIUS, 0.0)
					worst_early = maxf(worst_early, early)
					gut.p("    %s: staggers %d, limp %d, the nose was %.2f m from him; the car's slowest %.2f" % [
						which, staggers[0], limps[0], early, slowest])
					if speed >= Tunables.f(&"ragdoll", &"vehicle_knockdown_speed"):
						assert_eq(limps[0], 1, "%s: the car floors him once" % which)
						assert_eq(staggers[0], 0, "%s: and the prop does not stagger him first" % which)
					else:
						assert_eq(staggers[0], 1, "%s: nudged once" % which)
						assert_eq(limps[0], 0, which)
					# The prop used to be held between the nose and him once he lay there, and
					# could go under the car on top of him: that cost it up to a quarter of its
					# speed. It passes over him now (see the test of that below): 0.95 or more.
					assert_gt(slowest, speed * 0.85, "%s: he stopped the car through it" % which)
					man.knockdown.went_limp.disconnect(limped)
					man.staggered.disconnect(staggered)
					if who == "pedestrian":
						man.free()
					prop.free()
					await _ticks(60)
	_log("the furthest the nose was from him when its prop made it arrive, m", worst_early)
	assert_lt(worst_early, 1.0)


## A wall 50 m long beside the line through `origin` (a point on the ground) along the car's
## heading, its near face `face` metres to the right of that line (negative: to the left).
func _wall_alongside(origin: Vector3, face: float, height := 3.0) -> StaticBody3D:
	var wall := StaticBody3D.new()
	wall.collision_layer = Layers.WORLD
	var box := BoxShape3D.new()
	box.size = Vector3(0.5, height, 50.0)
	var collision := CollisionShape3D.new()
	collision.shape = box
	wall.add_child(collision)
	area.add_child(wall)
	var middle := face + signf(face) * box.size.x * 0.5
	wall.global_transform = Transform3D(car.global_transform.basis, origin
		+ car.global_transform.basis.x * middle - car.global_transform.basis.z * 20.0 + Vector3.UP * height * 0.5)
	return wall


## The player walks (`stick` of the way, or runs) along the car's heading for `seconds` into
## `prop`. `in_way`: seconds from his touching it until it was last ahead of him or level with
## him and within his width and its own; -1.0 if he never touched it. `behind`: how far behind
## him it ends, m. `aside`: how far to the right of where it stood it ends, m. `went`: how far
## on. `fastest`: its top speed over his. `sender`: its `sent_by` when he touched it.
func _walk_into_prop(prop: LooseProp, stick: float, run: bool, seconds: float) -> Dictionary:
	var forward := -car.global_transform.basis.z
	var right := car.global_transform.basis.x
	var stood := prop.global_position
	var reach: float = CharacterBase.RADIUS + PROP_REACH[prop.kind] + 0.2
	var touched := -1
	var last_in_way := -1
	var fastest := 0.0
	var his := 0.0
	var sender: Node3D = null
	rig.yaw_deg = rad_to_deg(atan2(-forward.x, -forward.z))
	for i in roundi(seconds * HZ):
		player.intent.move = Vector2(0, stick)
		player.intent.run = run
		await get_tree().physics_frame
		his = maxf(his, player.velocity.length())
		if touched < 0 and prop.global_position.distance_to(stood) > 0.01:
			touched = i
			sender = prop.sent_by
		if touched < 0:
			continue
		fastest = maxf(fastest, prop.linear_velocity.length())
		var apart := prop.global_position - player.global_position
		if apart.dot(forward) > -0.2 and absf(apart.dot(right)) < reach:
			last_in_way = i
	player.intent.move = Vector2.ZERO
	player.intent.run = false
	return {
		&"in_way": (last_in_way - touched) * TICK if touched >= 0 else -1.0,
		&"behind": (player.global_position - prop.global_position).dot(forward),
		&"aside": (prop.global_position - stood).dot(right),
		&"went": (prop.global_position - stood).dot(forward),
		&"fastest": fastest / maxf(his, 0.01),
		&"his": his,
		&"sender": sender,
		&"standing": prop.global_transform.basis.y.y > 0.7,
	}


func test_a_prop_against_a_wall_beside_him_is_knocked_to_the_open_side() -> void:
	# He passes 0.1 m from a wall and the prop stands against it, 3 m ahead: the side it is
	# nearer has no room. Sent there it would stay in front of him for as far as he went.
	# Sent the other way it has to cross the whole width of him, no faster than he walks:
	# 1.02 to 1.13 s at a walk, 0.42 to 0.51 s at a run.
	var from := player.global_position
	var forward := -car.global_transform.basis.z
	var right := car.global_transform.basis.x
	# The last: the wall 0.45 m from his side and the can 0.4 m from the wall. It could move
	# that way, but not far enough to be out of his way: there is no room for it beside him.
	for layout: Array in [[false, &"trash_can", 1.0, 0.1], [false, &"chair", 1.0, 0.1], [true, &"trash_can", 1.0, 0.1],
			[true, &"chair", 1.0, 0.1], [false, &"trash_can", -1.0, 0.1], [false, &"trash_can", 1.0, 0.45],
			[false, &"chair", 1.0, 0.11], [false, &"trash_can", 1.0, 0.1, TestArea.CURB_H],
			[false, &"chair", -1.0, 0.1, TestArea.CURB_H]]:
		var run: bool = layout[0]
		var side: float = layout[2]
		var face: float = CharacterBase.RADIUS + layout[3]
		# The last two: no wall but a kerb, as high as the ones along the road.
		var height: float = layout[4] if layout.size() > 4 else 3.0
		var which := "%s %.2f m from a %s on his %s into a %s" % ["running" if run else "walking", layout[3],
			"wall" if height > 1.0 else "kerb", "right" if side > 0.0 else "left", layout[1]]
		player.global_position = from
		player.velocity = Vector3.ZERO
		var wall := _wall_alongside(from, face * side, height)
		var prop := LooseProp.make(layout[1])
		area.add_child(prop)
		var half_width := 0.3 if layout[1] == &"trash_can" else 0.225
		# 0.11: set 0.01 m into the wall, to come to rest pressed against it.
		var against: float = face - half_width - 0.005 if layout[3] < 0.2 else 0.1
		if layout[3] == 0.11:
			against += 0.015
		prop.global_position = from + forward * 3.0 + right * side * against \
			+ Vector3.UP * (prop.half_height + 0.005)
		await _ticks(30)
		var out := await _walk_into_prop(prop, 1.0, run, 5.0)
		gut.p("    %s: in his way %.2f s; it ends %.1f m behind him, %+.2f m to the right of where it stood, %s" % [
			which, out[&"in_way"], out[&"behind"], out[&"aside"], "standing" if out[&"standing"] else "lying"])
		assert_gte(out[&"in_way"], 0.0, "%s: he has to have walked into it" % which)
		assert_lt(out[&"in_way"], 1.0 if run else 1.5, "%s: it stayed in his way" % which)
		assert_gt(out[&"behind"], 2.0, "%s: he left it behind" % which)
		assert_lt(out[&"aside"] * side, -0.3, "%s: it went to the open side" % which)
		assert_eq(player.knockdown.state, Knockdown.State.STANDING)
		prop.free()
		wall.free()
		await _ticks(30)


func test_a_prop_the_car_cannot_send_to_the_nearer_side_goes_to_the_other() -> void:
	# A wall 0.25 m from the side of the car, the prop on that side of its middle: no room
	# for a can between car and wall, and the whole road on the other side.
	var half_width := RaycastCar.BODY_SIZE.x * 0.5
	for layout: Array in [[8.0, &"trash_can", 1.0], [8.0, &"chair", 1.0], [20.0, &"trash_can", 1.0],
			[20.0, &"chair", 1.0], [8.0, &"trash_can", -1.0]]:
		var speed: float = layout[0]
		var side: float = layout[2]
		var which := "%s 0.5 m %s of the middle, wall on that side, car at %.0f m/s" % [
			layout[1], "right" if side > 0.0 else "left", speed]
		car.place(area.spawn_point(&"car_straight"))
		var wall := _wall_alongside(_ahead(0.0), side * (half_width + 0.25))
		var prop := _prop_ahead(layout[1], 8.0, 0.5 * side)
		await _ticks(30)
		var run := await _drive_into_prop(prop, speed, 8.0 / speed + 2.0)
		var at := car.to_local(prop.global_position)
		gut.p("    %s: on the nose %.2f s; it ends %+.2f m right of the car's middle; car rose %.3f m, slowest %.2f" % [
			which, run[&"on_nose"], at.x, run[&"rise"], run[&"slowest"]])
		assert_gte(run[&"on_nose"], 0.0, "%s: the car has to have struck it" % which)
		assert_lt(run[&"on_nose"], 1.0, "%s: it stayed on the nose" % which)
		assert_lt(at.x * side, -half_width, "%s: it went to the open side" % which)
		assert_lt(run[&"rise"], 0.03, "%s: hopped" % which)
		assert_gt(run[&"slowest"], speed * 0.95, which)
		prop.free()
		wall.free()
		car.linear_velocity = Vector3.ZERO
		await _ticks(10)


func test_a_parked_car_or_a_bystander_on_the_nearer_side_sends_it_to_the_other() -> void:
	var half_width := RaycastCar.BODY_SIZE.x * 0.5
	for what: String in ["parked car", "bystander"]:
		for speed: float in [8.0, 20.0]:
			var which := "can 0.5 m right of the middle, a %s beside the car's way on the right, car at %.0f m/s" % [what, speed]
			car.place(area.spawn_point(&"car_straight"))
			var parked: RaycastCar = null
			var staggers: Array[int] = [0]
			var counted := _count.bind(staggers)
			if what == "parked car":
				parked = RaycastCar.new()
				area.add_child(parked)
				parked.place(Transform3D(car.global_transform.basis,
					car.to_global(Vector3(half_width * 2.0 + 0.25, 0.0, -8.0))))
			else:
				# The player: a pedestrian would be out of the way by the time it got there.
				player.global_position = _ahead(8.0, half_width + 0.25 + CharacterBase.RADIUS)
				player.velocity = Vector3.ZERO
				player.staggered.connect(counted)
				player.knockdown.went_limp.connect(counted)
			var prop := _prop_ahead(&"trash_can", 8.0, 0.5)
			await _ticks(30)
			var run := await _drive_into_prop(prop, speed, 8.0 / speed + 2.0)
			var at := car.to_local(prop.global_position)
			gut.p("    %s: on the nose %.2f s; it ends %+.2f m right of the car's middle; he was struck %d times" % [
				which, run[&"on_nose"], at.x, staggers[0]])
			assert_gte(run[&"on_nose"], 0.0, "%s: the car has to have struck it" % which)
			assert_lt(run[&"on_nose"], 1.0, "%s: it stayed on the nose" % which)
			# The side is chosen afresh at each knock: at 8 m/s the car has carried the can past
			# the man by the second, and it goes his way after all, ahead of him.
			assert_gt(absf(at.x), half_width, "%s: it is out of the car's way" % which)
			if parked != null:
				assert_lt(at.x, 0.0, "%s: it went to the open side" % which)
			assert_eq(staggers[0], 0, "%s: it was knocked into him" % which)
			prop.free()
			if parked != null:
				parked.free()
			else:
				player.staggered.disconnect(counted)
				player.knockdown.went_limp.disconnect(counted)
			car.linear_velocity = Vector3.ZERO
			await _ticks(10)


func test_another_loose_prop_beside_it_is_no_wall() -> void:
	# Three cans side by side across the car's way: each has one beside it, and those give way.
	var half_width := RaycastCar.BODY_SIZE.x * 0.5
	for speed: float in [8.0, 20.0]:
		car.place(area.spawn_point(&"car_straight"))
		var cans: Array[LooseProp] = []
		for right: float in [0.3, -0.35, 0.95]:
			cans.append(_prop_ahead(&"trash_can", 8.0, right))
		await _ticks(30)
		var run := await _drive_into_prop(cans[0], speed, 8.0 / speed + 2.0)
		var at := car.to_local(cans[0].global_position)
		gut.p("    the middle one of three cans, car at %.0f m/s: on the nose %.2f s; it ends %+.2f m right of the car's middle; car rose %.3f m" % [
			speed, run[&"on_nose"], at.x, run[&"rise"]])
		assert_gte(run[&"on_nose"], 0.0, "the car has to have struck it")
		assert_lt(run[&"on_nose"], 1.0, "at %.0f m/s it stayed on the nose" % speed)
		assert_gt(absf(at.x), half_width, "at %.0f m/s it is out of the car's way" % speed)
		assert_lt(run[&"rise"], 0.03)
		for can in cans:
			can.free()
		car.linear_velocity = Vector3.ZERO
		await _ticks(10)
	# One can beside it on its nearer side: that is the way it goes all the same.
	car.place(area.spawn_point(&"car_straight"))
	var struck := _prop_ahead(&"trash_can", 8.0, 0.5)
	var beside := _prop_ahead(&"trash_can", 8.0, 1.15)
	await _ticks(30)
	var drive := await _drive_into_prop(struck, 8.0, 3.0)
	var ends := car.to_local(struck.global_position)
	gut.p("    a can 0.5 m right of the middle with another beside it on the right, car at 8 m/s: on the nose %.2f s; it ends %+.2f m right of the car's middle, the other %+.2f m" % [
		drive[&"on_nose"], ends.x, car.to_local(beside.global_position).x])
	assert_lt(drive[&"on_nose"], 1.0, "it stayed on the nose")
	assert_gt(ends.x, half_width, "it went the long way round, as if the other were a wall")
	struck.free()
	beside.free()
	car.linear_velocity = Vector3.ZERO
	await _ticks(10)


func test_on_foot_a_man_standing_or_lying_on_the_nearer_side_sends_it_to_the_other() -> void:
	var from := player.global_position
	var forward := -car.global_transform.basis.z
	var right := car.global_transform.basis.x
	for lying: bool in [false, true]:
		var which := "walking into a can with a man %s beside it on the right" % ("lying" if lying else "standing")
		player.global_position = from
		player.velocity = Vector3.ZERO
		var man: Pedestrian
		var can_at := from + forward * 3.0 + right * 0.1
		if lying:
			# Knocked forward from further back and further right, he lies along the road,
			# and for long enough.
			Tunables.set_value(&"ragdoll", &"min_limp_time", 5.0)
			man = _pedestrian(from + forward * 1.0 + right * 0.85)
			await _ticks(5)
			man.knockdown.knock_down(forward * 150.0, man.global_position + Vector3.UP * 1.4)
			await _ticks(180)
			var hips := man.knockdown.hips_position()
			can_at = from + forward * (hips - from).dot(forward) + right * ((hips - from).dot(right) - 0.55)
			player.global_position = can_at - forward * 1.5 - right * 0.1
		else:
			man = _pedestrian(can_at + right * (0.3 + CharacterBase.RADIUS + 0.05))
		var struck: Array[int] = [0]
		man.staggered.connect(_count.bind(struck))
		var prop := LooseProp.make(&"trash_can")
		area.add_child(prop)
		prop.global_position = can_at + Vector3.UP * (prop.half_height + 0.005)
		await _ticks(10)
		var lay := man.knockdown.hips_position()
		var out := await _walk_into_prop(prop, 1.0, false, 3.0)
		var moved := man.knockdown.hips_position().distance_to(lay)
		assert_eq(man.knockdown.state, Knockdown.State.LIMP if lying else Knockdown.State.STANDING, which)
		gut.p("    %s: in his way %.2f s; it ends %.1f m behind him, %+.2f m to the right of where it stood; the man was struck %d times and moved %.2f m" % [
			which, out[&"in_way"], out[&"behind"], out[&"aside"], struck[0], moved])
		assert_gte(out[&"in_way"], 0.0, "%s: he has to have walked into it" % which)
		assert_lt(out[&"in_way"], 1.5, "%s: it stayed in his way" % which)
		assert_lt(out[&"aside"], -0.3, "%s: it went to the open side" % which)
		assert_eq(struck[0], 0, "%s: it was knocked into the man" % which)
		assert_lt(moved, 0.2, "%s: it shoved the man" % which)
		prop.free()
		man.free()
		await _ticks(30)


func test_one_who_is_not_coming_at_a_prop_does_not_knock_it() -> void:
	# Standing against it, or moving away from it as it touches him.
	var forward := -car.global_transform.basis.z
	var prop := LooseProp.make(&"trash_can")
	area.add_child(prop)
	prop.global_position = player.global_position + forward * 0.7 + Vector3.UP * (prop.half_height + 0.005)
	await _ticks(30)
	for coming: Vector3 in [Vector3.ZERO, -forward * 1.5]:
		prop.knock_aside(player, Player.RADIUS, coming, forward)
		assert_null(prop.sent_by, "coming at it at %.1f m/s: put down to him" % coming.dot(forward))
		assert_lt(prop.linear_velocity.length(), 0.01, "coming at it at %.1f m/s: sent" % coming.dot(forward))
	prop.knock_aside(player, Player.RADIUS, forward * 1.5, forward)
	assert_eq(prop.sent_by, player, "coming at it at 1.5 m/s")
	prop.free()
	await _ticks(10)


func test_a_prop_lying_across_before_the_nose_is_knocked_aside_all_the_same() -> void:
	# Lying across the road it reaches further than it is wide: tried for room beside the car,
	# part of it is still before the nose. The car that is knocking it is not in its way.
	var across := Basis(Vector3.FORWARD, PI / 2.0)
	for speed: float in [8.0, 20.0]:
		for layout: Array in [[&"trash_can", 0.3], [&"trash_can", -0.6], [&"chair", 0.2]]:
			var which := "%s lying across the road %+.1f m right of the middle, car at %.0f m/s" % [layout[0], layout[1], speed]
			car.place(area.spawn_point(&"car_straight"))
			var prop := LooseProp.make(layout[0])
			area.add_child(prop)
			var low: float = 0.3 if prop.kind == &"trash_can" else 0.225
			prop.global_transform = Transform3D(car.global_transform.basis * across,
				_ahead(8.0, layout[1]) + Vector3.UP * (low + 0.005))
			await _ticks(60)
			var out := await _drive_into_prop(prop, speed, 3.0)
			var ends := car.to_local(prop.global_position)
			gut.p("    %s: on the nose %.2f s, going across at %.1f m/s a tenth of a second on; it ends %+.2f m right of the car's middle; car rose %.3f m, slowest %.2f" % [
				which, out[&"on_nose"], out[&"aside"], ends.x, out[&"rise"], out[&"slowest"]])
			# 2.9 to 7.7 m/s; with the car counted as in its way, 0.0 in four of the six.
			assert_gt(out[&"aside"], 1.5, "%s: it was not sent aside" % which)
			assert_gt(ends.x * signf(layout[1]), RaycastCar.BODY_SIZE.x * 0.5, "%s: it did not go to its nearer side" % which)
			assert_lt(out[&"on_nose"], 0.8, "%s: it stayed on the nose" % which)
			assert_lt(out[&"rise"], 0.03, "%s: it lifted the car" % which)
			prop.free()
			car.linear_velocity = Vector3.ZERO
			await _ticks(10)


func test_a_prop_nothing_is_driving_does_not_pass_through_a_man_lying_in_the_road() -> void:
	# Thrown at him, and pushed into him by a car that only creeps.
	var forward := -car.global_transform.basis.z
	var spawn := area.spawn_point(&"car_straight")
	Tunables.set_value(&"ragdoll", &"min_limp_time", 5.0)
	for how: String in ["thrown", "pushed by a creeping car"]:
		car.place(spawn)
		var man := _pedestrian(_ahead(10.0))
		await _ticks(5)
		man.knockdown.knock_down(forward * 150.0, man.global_position + Vector3.UP * 1.4)
		await _ticks(120)
		assert_eq(man.knockdown.state, Knockdown.State.LIMP)
		var hips := car.to_local(man.knockdown.hips_position())
		# The car with its nose 2.5 m short of his hips, on the line through them.
		var nose := RaycastCar.BODY_SIZE.z * 0.5
		car.place(Transform3D(spawn.basis, spawn.origin + car.global_transform.basis.x * hips.x
			+ forward * (-hips.z - nose - 2.5)))
		var creep := Tunables.f(&"props", &"shed_min_speed") * 0.7
		var prop := _prop_ahead(&"trash_can", nose + (0.5 if how == "thrown" else 0.4), 0.0)
		await _ticks(30)
		if how == "thrown":
			prop.receive_hit(forward * prop.mass * 4.0, prop.global_position, ped)
		else:
			_launch(creep)
		var passing := false
		var inside := 0
		var met := false
		for i in roundi((2.0 if how == "thrown" else 4.0 / creep) * HZ):
			if how == "thrown":
				await get_tree().physics_frame
			else:
				await _hold(creep)
			passing = passing or prop.is_passing_over()
			inside += int(_is_inside_him(prop, man))
			for body in prop.get_colliding_bodies():
				met = met or man.is_ancestor_of(body)
		gut.p("    %s: it met him %s, its middle was inside him for %d ticks" % [how, met, inside])
		assert_true(met, "%s: it has to have met him" % how)
		assert_false(passing, "%s: it stopped touching him" % how)
		assert_eq(inside, 0, "%s: ticks its middle was inside him" % how)
		man.free()
		prop.free()
		car.linear_velocity = Vector3.ZERO
		await _ticks(10)


func test_with_no_room_on_either_side_a_prop_is_not_sent_aside() -> void:
	# Walls 0.25 m from both sides of the car: there is nowhere for it to go but ahead.
	var half_width := RaycastCar.BODY_SIZE.x * 0.5
	var right := car.global_transform.basis.x
	for kind: StringName in [&"trash_can", &"chair"]:
		car.place(area.spawn_point(&"car_straight"))
		var walls: Array[StaticBody3D] = [_wall_alongside(_ahead(0.0), half_width + 0.25),
			_wall_alongside(_ahead(0.0), -half_width - 0.25)]
		var prop := _prop_ahead(kind, 8.0, 0.3)
		await _ticks(30)
		var speed := 8.0
		var across := 0.0
		var rise := 0.0
		var level := car.global_position.y
		_launch(speed)
		for i in 3 * HZ:
			await _hold(speed)
			across = maxf(across, absf(prop.linear_velocity.dot(right)))
			rise = maxf(rise, car.global_position.y - level)
		var at := car.to_local(prop.global_position)
		gut.p("    %s between two walls, car at 8 m/s: fastest across %.2f m/s; ends %.2f m ahead of the nose, %+.2f m right of the middle; car rose %.3f m, at %.2f m/s" % [
			kind, across, -at.z - RaycastCar.BODY_SIZE.z * 0.5, at.x, rise, car.forward_speed()])
		assert_lt(across, 1.0, "%s: thrown at a wall" % kind)
		assert_gt(-at.z, RaycastCar.BODY_SIZE.z * 0.5, "%s: it is still ahead of the car" % kind)
		assert_lt(rise, 0.03, "%s: hopped" % kind)
		assert_gt(car.forward_speed(), speed * 0.95, kind)
		prop.free()
		for wall in walls:
			wall.free()
		car.linear_velocity = Vector3.ZERO
		await _ticks(10)


func test_on_foot_between_two_walls_it_is_pushed_along_until_it_stops_him() -> void:
	# A passage 0.9 m wide and a can in it: no room for it on either side of him. He gives it
	# no knock at all and pushes it along, as he pushed everything before props were knocked
	# aside, and as he still pushes one against a wall. Said, not wanted.
	var from := player.global_position
	var forward := -car.global_transform.basis.z
	var right := car.global_transform.basis.x
	player.velocity = Vector3.ZERO
	var walls: Array[StaticBody3D] = [_wall_alongside(from, CharacterBase.RADIUS + 0.1),
		_wall_alongside(from, -CharacterBase.RADIUS - 0.1)]
	var prop := LooseProp.make(&"trash_can")
	area.add_child(prop)
	prop.global_position = from + forward * 3.0 + Vector3.UP * (prop.half_height + 0.005)
	await _ticks(30)
	var across := 0.0
	rig.yaw_deg = rad_to_deg(atan2(-forward.x, -forward.z))
	for i in 5 * HZ:
		player.intent.move = Vector2(0, 1)
		await get_tree().physics_frame
		across = maxf(across, absf(prop.linear_velocity.dot(right)))
	player.intent.move = Vector2.ZERO
	var went := (prop.global_position - from).dot(forward) - 3.0
	gut.p("    walking into a can between two walls for 5 s: it went %.1f m on, %.2f m/s across at most, %s; he went %.1f m" % [
		went, across, "standing" if prop.global_transform.basis.y.y > 0.7 else "lying", (player.global_position - from).dot(forward)])
	assert_lt(across, 0.5, "thrown at a wall")
	assert_gt(went, 1.0, "he pushes it along the passage")
	assert_eq(player.knockdown.state, Knockdown.State.STANDING)
	prop.free()
	for wall in walls:
		wall.free()
	await _ticks(30)


func test_walking_slowly_into_a_prop_still_leaves_it_behind() -> void:
	# A stick held part of the way: slower than `props.shed_min_speed`, which is for vehicles.
	# It goes aside no faster than he walks, so he has it before him for 1.1 to 1.6 m of his
	# way whatever his pace (it used to go the whole way with him, upright).
	var from := player.global_position
	var forward := -car.global_transform.basis.z
	for stick: float in [0.6, 0.4, 0.25]:
		for kind: StringName in [&"trash_can", &"chair", &"cone"]:
			var speed := stick * Tunables.f(&"player", &"walk_speed")
			var which := "walking at %.2f m/s into a %s" % [speed, kind]
			player.global_position = from
			player.velocity = Vector3.ZERO
			var prop := LooseProp.make(kind)
			area.add_child(prop)
			prop.global_position = from + forward * 1.5 + Vector3.UP * (prop.half_height + 0.005)
			await _ticks(30)
			var out := await _walk_into_prop(prop, stick, false, 1.5 / speed + 4.0 / speed)
			gut.p("    %s: in his way %.2f s, in which he walks %.2f m; it went %.2f m on and %+.2f m aside, %s, top speed %.2f of his; ends %.1f m behind him" % [
				which, out[&"in_way"], out[&"in_way"] * speed, out[&"went"], out[&"aside"],
				"standing" if out[&"standing"] else "lying", out[&"fastest"], out[&"behind"]])
			assert_gte(out[&"in_way"], 0.0, "%s: he has to have walked into it" % which)
			assert_lt(out[&"in_way"] * speed, 2.0, "%s: it stayed in his way" % which)
			assert_lt(out[&"went"], 1.0, "%s: pushed along" % which)
			assert_gt(out[&"behind"], 1.0, "%s: he left it behind" % which)
			assert_lt(out[&"fastest"], 1.5, "%s: flicked away" % which)
			assert_eq(out[&"sender"], player, which)
			prop.free()
			await _ticks(30)


## True if the low middle of `prop` is inside some part of `man` lying limp. A ball that the
## shape of every kind of prop holds whole, so it is not true of one that only touches him.
func _is_inside_him(prop: LooseProp, man: CharacterBase) -> bool:
	var ball := SphereShape3D.new()
	ball.radius = 0.1
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = ball
	query.transform = Transform3D(Basis.IDENTITY, prop.to_global(Vector3(0.0, 0.15 - prop.half_height, 0.0)))
	query.collision_mask = Layers.RAGDOLL
	for hit in prop.get_world_3d().direct_space_state.intersect_shape(query):
		if man.is_ancestor_of(hit[&"collider"]):
			return true
	return false


## One row of `test_a_prop_before_a_man_the_car_knocks_down_...`: a prop (none if `kind` is
## empty) standing `gap` metres before a man who stands `right` metres off the car's line, the
## car at `speed`. `thrown`: how far along the road from where he stood he ends, m.
## `kept`: the least share of its speed the car had. `rose`: how high it rose, m.
## `shoved`: for how long (s) the prop was against the car and against him lying limp, both at
## once, and `along`: how far (m) he was moved along the road in that time.
## `its`: the top speed of the prop, as a share of the car's. `limp`: how often he went limp.
## `passed`: whether the prop ever stopped touching him. `inside`: for how many ticks it could
## touch him while its middle was inside him. `kept_off`: whether it still cannot touch him at
## the end, though no part of him is within 1.5 m of its middle.
func _knock_down_beside_a_prop(kind: StringName, speed: float, gap: float, right: float) -> Dictionary:
	car.place(area.spawn_point(&"car_straight"))
	var man := _pedestrian(_ahead(14.0, right))
	var prop: LooseProp = _prop_ahead(kind, 14.0 - gap, 0.0) if kind != &"" else null
	await _ticks(30)
	var forward := -car.global_transform.basis.z
	var level := car.global_position.y
	var stood := man.global_position
	var out := {&"kept": 1.0, &"rose": 0.0, &"shoved": 0.0, &"along": 0.0, &"its": 0.0,
		&"passed": false, &"inside": 0, &"kept_off": false}
	var limps: Array[int] = [0]
	man.knockdown.went_limp.connect(_count.bind(limps))
	var was := Vector3.ZERO
	var between := false
	_launch(speed)
	for i in roundi((14.0 / speed + 3.0) * HZ):
		await _hold(speed)
		out[&"kept"] = minf(out[&"kept"], car.forward_speed() / speed)
		out[&"rose"] = maxf(out[&"rose"], car.global_position.y - level)
		var hips := man.knockdown.hips_position()
		var now := false
		if prop != null and man.knockdown.state == Knockdown.State.LIMP:
			var touching := prop.get_colliding_bodies()
			if car in touching:
				for body in touching:
					now = now or man.is_ancestor_of(body)
			if not prop.is_passing_over():
				out[&"inside"] += int(_is_inside_him(prop, man))
			else:
				out[&"passed"] = true
		if prop != null:
			out[&"its"] = maxf(out[&"its"], prop.linear_velocity.length() / speed)
		if now and between:
			out[&"shoved"] += TICK
			out[&"along"] += (hips - was).dot(forward)
		between = now
		was = hips
	out[&"limp"] = limps[0]
	out[&"thrown"] = (man.knockdown.hips_position() - stood).dot(forward)
	if prop != null:
		var nearest := INF
		if prop.is_passing_over():
			for bone: PhysicalBone3D in man.rig.find_children("*", "PhysicalBone3D", true, false):
				nearest = minf(nearest, bone.global_position.distance_to(prop.global_position))
		out[&"kept_off"] = nearest > 1.5 and nearest < INF
		prop.free()
	man.free()
	await _ticks(30)
	return out


func test_a_prop_before_a_man_the_car_knocks_down_neither_shoves_him_along_nor_lifts_the_car() -> void:
	# The car knocks the prop into him and then him down, and he falls in front of the prop.
	# Held between the nose and him it could not be knocked aside: it pushed him along the road
	# (over 1 m in 20 of these 48 rows, up to 6.2 m in 2.3 s), and in some it then went under
	# the car on top of him: the car rose 0.05 to 0.13 m and lost up to a quarter of its speed.
	# Which rows did that moved with everything that ran before them, so it is bounded as a rate.
	# Now the prop passes over him: none of the 48 does any of it (the car rises 0.006 m at most
	# and keeps 0.95 of its speed), and 2 are allowed of each.
	var rows := 0
	var slowed := 0
	var ridden := 0
	var lifted := 0
	var passed := 0
	var worst := {&"kept": 1.0, &"rose": 0.0, &"shoved": 0.0, &"along": 0.0, &"its": 0.0, &"further": 0.0}
	var further_sum := 0.0
	# How far the car alone throws him.
	var alone := {}
	for speed: float in [5.0, 12.0]:
		for right: float in [0.1, -0.3, 0.5]:
			alone[Vector2(speed, right)] = (await _knock_down_beside_a_prop(&"", speed, 1.0, right))[&"thrown"]
	for kind: StringName in [&"chair", &"trash_can"]:
		for speed: float in [5.0, 12.0]:
			for gap: float in [0.5, 0.7, 1.0, 1.5]:
				for right: float in [0.1, -0.3, 0.5]:
					var which := "%s %.1f m before him, he %+.1f m off its line, car at %.0f m/s" % [kind, gap, right, speed]
					var row := await _knock_down_beside_a_prop(kind, speed, gap, right)
					var further: float = row[&"thrown"] - alone[Vector2(speed, right)]
					worst[&"further"] = maxf(worst[&"further"], further)
					further_sum += further
					rows += 1
					slowed += int(row[&"kept"] < 0.85)
					ridden += int(row[&"along"] > 1.0)
					lifted += int(row[&"rose"] > 0.03)
					passed += int(row[&"passed"])
					worst[&"kept"] = minf(worst[&"kept"], row[&"kept"])
					for key: StringName in [&"rose", &"shoved", &"along", &"its"]:
						worst[key] = maxf(worst[key], row[key])
					if row[&"kept"] < 0.9 or row[&"along"] > 0.5 or row[&"rose"] > 0.03:
						gut.p("    %s: kept %.2f of its speed, rose %.3f m; the prop was between it and him for %.2f s and moved him %.1f m" % [
							which, row[&"kept"], row[&"rose"], row[&"shoved"], row[&"along"]])
					assert_eq(row[&"limp"], 1, "%s: the prop and the car are one arrival" % which)
					assert_eq(row[&"inside"], 0, "%s: ticks it could touch him while inside him" % which)
					assert_false(row[&"kept_off"], "%s: clear of him, it touches him again" % which)
	gut.p("    of %d rows: the car slowed under 0.85 of its speed in %d and rose over 0.03 m in %d, he was moved over 1 m by the prop on its nose in %d; the prop passed over him in %d" % [
		rows, slowed, lifted, ridden, passed])
	gut.p("    worst: kept %.2f of its speed, rose %.3f m; the prop between it and him %.2f s, moved him %.1f m; the prop's fastest %.2f of the car's speed" % [
		worst[&"kept"], worst[&"rose"], worst[&"shoved"], worst[&"along"], worst[&"its"]])
	gut.p("    he ends %+.1f m further along the road than with no prop on average, %+.1f m at most" % [
		further_sum / rows, worst[&"further"]])
	assert_lte(slowed, 2, "rows in which the car lost over 0.15 of its speed")
	assert_lte(lifted, 2, "rows in which the car rose over 0.03 m")
	assert_lte(ridden, 2, "rows in which the prop on its nose moved him over 1 m")
	assert_gt(passed, rows / 4, "rows in which the prop was driven into him at all")
	# Let go of between one knock and the next it was against him again for up to 0.17 s,
	# with the car coming up behind it, and moved him 0.6 m.
	assert_lt(worst[&"along"], 0.3, "the furthest the prop on its nose moved him, m")
	# 1.34 to 1.51 as these rows stand; let go of inside him it would be thrown out of him.
	assert_lt(worst[&"its"], 2.0, "the prop was fired off")
	# Shoved along for 6 m he still ended only 2.7 m further than the car alone throws him
	# (4.7 m at 5 m/s, 11 m at 12 m/s): now 1.0 m at most, and nearer on average.
	assert_lt(worst[&"further"], 2.0, "how much further along the road he ends than with no prop, m")


func test_a_prop_that_is_passing_over_a_man_touches_him_again_only_when_clear_of_him() -> void:
	# The car drives a chair into a man lying in the road and stops; the chair is left in him.
	var forward := -car.global_transform.basis.z
	var right := car.global_transform.basis.x
	var spawn := area.spawn_point(&"car_straight")
	for ending: String in ["he gets up", "he is gone"]:
		Tunables.set_value(&"ragdoll", &"min_limp_time", 5.0)
		car.place(spawn)
		var man := _pedestrian(_ahead(10.0))
		await _ticks(5)
		man.knockdown.knock_down(forward * 150.0, man.global_position + Vector3.UP * 1.4)
		await _ticks(120)
		assert_eq(man.knockdown.state, Knockdown.State.LIMP)
		# Wherever he came to lie: the car on the line through his hips, the chair 1 m before them.
		var hips := car.to_local(man.knockdown.hips_position())
		car.place(Transform3D(spawn.basis, spawn.origin + right * hips.x))
		var prop := _prop_ahead(&"chair", -hips.z - 1.0, 0.0)
		await _ticks(30)
		_launch(5.0)
		var passing := false
		for i in 3 * HZ:
			await _hold(5.0)
			if prop.is_passing_over():
				passing = true
				break
		assert_true(passing, "%s: the car drove the chair into him" % ending)
		car.linear_velocity = Vector3.ZERO
		car.parked = true
		prop.linear_velocity = Vector3.ZERO
		prop.angular_velocity = Vector3.ZERO
		prop.global_position = man.knockdown.hips_position() + Vector3.UP * 0.25
		await _ticks(HZ)
		gut.p("    %s: left in him for a second, the chair is %.2f m above the road" % [
			ending, prop.global_position.y - _ahead(0.0).y])
		assert_true(prop.is_passing_over(), "%s: let go while inside him" % ending)
		assert_true(_is_inside_him(prop, man), "%s: the chair is in him" % ending)
		if ending == "he gets up":
			Tunables.set_value(&"ragdoll", &"min_limp_time", 0.2)
			await _wait_for_standing(man, 8.0)
		else:
			man.free()
		await _ticks(30)
		assert_false(prop.is_passing_over(), "%s: it still passes through him" % ending)
		assert_true(prop.get_collision_exceptions().is_empty(), "%s: the engine's own list" % ending)
		if is_instance_valid(man):
			man.free()
		prop.free()
		car.parked = false
		await _ticks(10)
