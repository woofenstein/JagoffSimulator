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


func test_driving_over_a_limp_body_neither_launches_him_nor_troubles_the_car() -> void:
	var limit := Tunables.f(&"ragdoll", &"max_limp_time") + Tunables.f(&"ragdoll", &"get_up_time")
	for speed: float in [5.0, 20.0]:
		for across: bool in [false, true]:
			var which := "%.0f m/s, lying %s its path" % [speed, "across" if across else "along"]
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
			var most_rise := 0.0
			var slowest := speed
			var under := 0
			var off_ground := 0
			var down := 36
			while ped.knockdown.state != Knockdown.State.STANDING and down < (limit + 1.0) * HZ:
				await _hold(speed)
				down += 1
				fastest = maxf(fastest, _fastest_part(ped))
				most_rise = maxf(most_rise, car.global_position.y - rode)
				slowest = minf(slowest, car.forward_speed())
				if _is_under_the_car(ped.knockdown.hips_position()):
					under += 1
				if car.wheels_on_ground() < 4:
					off_ground += 1
			var moved := ped.global_position - lay
			gut.p("    %s: went limp %d times, his hips under it for %.2f s, fastest part of him %.1f m/s, ends %.1f m from where he lay, on his feet %.2f s after going down; the car rose %.3f m, slowest %.2f m/s, a wheel off the ground for %d ticks" % [
				which, limps[0], under * TICK, fastest, Vector2(moved.x, moved.z).length(), down * TICK, most_rise, slowest, off_ground])
			assert_gt(car.to_local(lay).z, 3.0, "%s: it went over where he lay" % which)
			assert_eq(limps[0], 1, "%s: the car is not a second blow" % which)
			assert_lt(fastest, speed * 1.6 + 4.0, "%s: launched" % which)
			assert_lt(Vector2(moved.x, moved.z).length(), 4.0,
				"%s: it goes over him; it does not throw him down the road" % which)
			assert_lt(most_rise, 0.03, "%s: he lifted the car" % which)
			assert_gt(slowest, speed * 0.97, "%s: he slowed the car" % which)
			assert_lt(off_ground, 6, which)
			assert_lte(down * TICK, limit, "%s: down too long" % which)
			assert_eq(ped.knockdown.state, Knockdown.State.STANDING, which)
			ped.knockdown.went_limp.disconnect(counted)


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
	# Cans and chairs slide ahead of the nose. One of them reaches him before the car does.
	for kind: StringName in [&"chair", &"trash_can", &"cone"]:
		for speed: float in [2.0, 5.0, 12.0]:
			var which := "%s on the nose at %.0f m/s" % [kind, speed]
			car.place(area.spawn_point(&"car_straight"))
			var man := _pedestrian(_ahead(14.0, 0.1))
			var prop := LooseProp.make(kind)
			area.add_child(prop)
			prop.global_position = _ahead(4.0) + Vector3.UP * (prop.half_height + 0.005)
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
	_launch(4.0)
	var pushed := 0
	for i in HZ:
		await _hold(4.0)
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

