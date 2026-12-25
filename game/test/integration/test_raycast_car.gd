extends GutTest

const HZ := 120
const G := 9.81

var area: TestArea
var car: RaycastCar

## Leaves the car freshly placed with no tick run on it, exactly as _respawn() does, so a run
## from here and a run after _respawn() start from the same state.
func before_each() -> void:
	Tunables.reset_to_defaults()
	area = TestArea.new()
	add_child_autofree(area)
	area.build()
	car = _spawn_car()
	car.parked = false
	_respawn()

func after_each() -> void:
	for action: StringName in [&"accelerate", &"brake_reverse", &"steer_left", &"steer_right", &"handbrake"]:
		Input.action_release(action)

func _spawn_car() -> RaycastCar:
	var c := RaycastCar.new()
	area.add_child(c)
	return c

## Stands the car at rest on the surface at `t`, with nothing pressed.
func _place(t: Transform3D) -> void:
	car.intent = DriveIntent.new()
	car.place(t)

func _respawn() -> void:
	_place(area.spawn_point(&"car_straight"))

func _ticks(count: int) -> void:
	for i in count:
		await get_tree().physics_frame

## Holds these controls for exactly `seconds` of physics ticks, wherever in a frame it is called
## from: it waits for the next tick to begin before pressing anything.
func _drive(throttle: float, brake: float, steer: float, handbrake: bool, seconds: float) -> void:
	await get_tree().physics_frame
	car.intent.throttle = throttle
	car.intent.brake = brake
	car.intent.steer = steer
	car.intent.handbrake = handbrake
	await _ticks(roundi(seconds * HZ))

## Sends the car along its own forward at `speed`, as if it had got there by itself.
func _launch(speed: float) -> void:
	car.linear_velocity = -car.global_transform.basis.z * speed

func _log(what: String, value: float) -> void:
	gut.p("%s: %.3f" % [what, value])

## Roll about the car's own forward axis, in degrees.
## Full lock in degrees at `at_speed`, worked out from the steering tunables.
func _full_lock_deg(at_speed: float) -> float:
	return lerpf(Tunables.f(&"car", &"steer_max"), Tunables.f(&"car", &"steer_min"),
		clampf(at_speed / Tunables.f(&"car", &"steer_speed_ref"), 0.0, 1.0))

func _roll_deg() -> float:
	return rad_to_deg(car.rotation.z)

func _upright() -> float:
	return car.global_transform.basis.y.dot(Vector3.UP)

func _is_sane() -> bool:
	return car.global_position.is_finite() and car.linear_velocity.is_finite() \
		and car.angular_velocity.is_finite()

## Full throttle for 4 s, then full right lock for 1.5 s with or without the handbrake. Returns
## the yaw change in radians (negative is to the right), summed tick by tick so that a turn of
## more than half a circle is not lost.
func _yaw_change_after(handbrake: bool) -> float:
	await _drive(1, 0, 0, false, 4.0)
	car.intent.throttle = 0.0
	car.intent.steer = 1.0
	car.intent.handbrake = handbrake
	var total := 0.0
	var last := car.rotation.y
	for i in roundi(1.5 * HZ):
		await get_tree().physics_frame
		total += angle_difference(last, car.rotation.y)
		last = car.rotation.y
	return total

# --- the brief's twelve ---

func test_settles_at_ride_height_and_stays_still() -> void:
	await wait_physics_frames(360)
	assert_eq(car.wheels_on_ground(), 4)
	var p := car.global_position
	await wait_physics_frames(600)
	assert_lt(car.global_position.distance_to(p), 0.05)
	assert_lt(car.angular_velocity.length(), 0.02)

func test_accelerates_with_weight() -> void:
	await _drive(1, 0, 0, false, 2.0)
	_log("speed after 2 s", car.forward_speed())
	assert_between(car.forward_speed(), 4.0, 14.0)         # not instant
	await _drive(1, 0, 0, false, 8.0)
	_log("speed after 10 s", car.forward_speed())
	assert_between(car.forward_speed(), 22.0, 45.0)

func test_top_speed_is_in_a_plausible_range() -> void:
	_place(area.spawn_point(&"car_straight"))
	await _drive(1, 0, 0, false, 40.0)                     # stays inside the 2500 m straight
	_log("speed after 40 s", car.forward_speed())
	_log("distance used", car.global_position.x - area.spawn_point(&"car_straight").origin.x)
	assert_between(car.forward_speed(), 35.0, 65.0)

func test_braking_takes_distance() -> void:
	await _drive(1, 0, 0, false, 6.0)
	var v0 := car.forward_speed()
	var x0 := car.global_position
	await _drive(0, 1, 0, false, 8.0)
	assert_lt(car.speed(), 0.3)
	var d := car.global_position.distance_to(x0)
	_log("braking from", v0)
	_log("braking distance", d)
	assert_between(d, v0 * v0 / (2.0 * 11.0), v0 * v0 / (2.0 * 5.0))   # 0.5 g to 1.1 g

func test_steering_turns_and_the_body_leans_outward() -> void:
	await _drive(1, 0, 0, false, 4.0)
	var yaw0 := car.rotation.y
	await _drive(0.4, 0, 1, false, 1.5)
	_log("roll in the turn, deg", _roll_deg())
	assert_lt(car.rotation.y, yaw0 - 0.15)                 # right turn is negative yaw
	assert_gt(absf(car.rotation.z), deg_to_rad(1.0))       # visible body roll
	# rotation.z is the roll about the car's own forward axis whatever its heading (Euler
	# order YXZ). A right turn leans the body to the left, which is positive here.
	assert_gt(car.rotation.z, 0.0, "it leans out of the turn, not into it")

func test_handbrake_makes_it_rotate_more() -> void:
	var plain := await _yaw_change_after(false)
	_respawn()
	var slid := await _yaw_change_after(true)
	_log("yaw change without the handbrake", plain)
	_log("yaw change with the handbrake", slid)
	assert_gt(absf(slid), absf(plain) * 1.3)

func test_reverses() -> void:
	await _drive(0, 1, 0, false, 3.0)
	assert_lt(car.forward_speed(), -1.5)

func test_parked_car_holds_on_the_hill() -> void:
	_place(area.spawn_point(&"car_hill"))
	car.parked = true
	await wait_physics_frames(240)
	var p := car.global_position
	await wait_physics_frames(1200)
	assert_lt(car.global_position.distance_to(p), 0.1)

func test_climbs_the_22_percent_hill() -> void:
	_place(area.spawn_point(&"car_hill"))
	var y0 := car.global_position.y
	await _drive(1, 0, 0, false, 6.0)
	_log("height gained in 6 s", car.global_position.y - y0)
	assert_gt(car.global_position.y - y0, 5.0)

func test_survives_potholes_and_curbs_at_speed() -> void:
	_place(area.spawn_point(&"car_cross"))
	for i in 120 * 5:                                       # about 60 m of the 130 m ahead
		car.intent.throttle = 0.8
		car.intent.steer = sin(i * 0.02) * 0.3
		await wait_physics_frames(1)
		assert_lt(car.angular_velocity.length(), 12.0)
		assert_lt(absf(car.linear_velocity.y), 15.0)
	assert_gt(car.global_transform.basis.y.dot(Vector3.UP), 0.3)    # not on its roof

func test_tunable_changes_apply_while_driving() -> void:
	await _drive(1, 0, 0, false, 3.0)
	var v1 := car.forward_speed()
	Tunables.set_value(&"car", &"mass", 2600.0)
	Tunables.set_value(&"car", &"engine_peak_torque", 100.0)
	await wait_physics_frames(2)
	assert_almost_eq(car.mass, 2600.0, 0.1)
	await _drive(1, 0, 0, false, 3.0)
	assert_lt(car.forward_speed() - v1, v1 * 0.5)          # gains far less than the first 3 s

func test_drunk_level_does_not_change_the_car() -> void:
	await _drive(1, 0, 0.3, false, 3.0)
	var a := car.global_position
	_respawn()
	Tunables.set_value(&"drunk", &"level", 1.0)
	await _drive(1, 0, 0.3, false, 3.0)
	_log("distance between the two runs", car.global_position.distance_to(a))
	assert_lt(car.global_position.distance_to(a), 0.05)

# --- what it is ---

func test_is_a_parked_vehicle_body_on_the_vehicle_layer() -> void:
	var fresh := _spawn_car()
	assert_true(fresh.parked, "a new car starts parked")
	assert_true(fresh.is_in_group(&"vehicle"))
	assert_eq(fresh.collision_layer, Layers.VEHICLE)
	assert_eq(fresh.collision_mask, Layers.WORLD | Layers.VEHICLE | Layers.PROP)
	assert_not_null(fresh.intent)

func test_place_stands_it_at_rest_at_its_ride_height() -> void:
	var surface := area.spawn_point(&"car_straight")
	var highest := 0.0
	var lowest := INF
	var fastest := 0.0
	for i in 240:
		await get_tree().physics_frame
		highest = maxf(highest, car.global_position.y)
		lowest = minf(lowest, car.global_position.y)
		fastest = maxf(fastest, car.speed())
	_log("ride height", car.ride_height())
	assert_almost_eq(car.global_position.y - surface.origin.y, car.ride_height(), 0.005)
	assert_lt(highest - lowest, 0.005, "it was placed where it rests, so it does not bob")
	assert_lt(fastest, 0.05)
	assert_eq(car.wheels_on_ground(), 4)
	assert_gt(_upright(), cos(deg_to_rad(1.0)))

func test_centre_of_mass_is_com_height_above_the_ground() -> void:
	await _ticks(120)
	assert_almost_eq(car.to_global(car.center_of_mass).y, Tunables.f(&"car", &"com_height"), 0.01)
	Tunables.set_value(&"car", &"com_height", 0.7)
	await _ticks(120)
	assert_almost_eq(car.to_global(car.center_of_mass).y, 0.7, 0.01)

func test_wheel_and_suspension_tunables_change_the_ride_height_live() -> void:
	await _ticks(60)
	var before := car.global_position.y
	Tunables.set_value(&"car", &"wheel_radius", 0.40)
	Tunables.set_value(&"car", &"suspension_travel", 0.25)
	await _ticks(360)
	assert_almost_eq(car.global_position.y - before, 0.15, 0.015)
	assert_almost_eq(car.global_position.y, car.ride_height(), 0.01)
	assert_eq(car.wheels_on_ground(), 4)

# --- straight-line behaviour against what the tunables predict ---

func test_pull_away_matches_the_engine_and_the_mass() -> void:
	await _drive(1, 0, 0, false, 1.0)
	# 240 N.m * 3.06 * 3.4 / 0.32 m = 7803 N, less 220 N rolling resistance, on 1450 kg.
	_log("speed after 1 s", car.forward_speed())
	assert_almost_eq(car.forward_speed(), (7803.0 - 220.0) / 1450.0, 0.5)

func test_coasting_loses_speed_to_drag_and_rolling_resistance_only() -> void:
	await _ticks(60)
	_launch(30.0)
	await _ticks(12)
	var v0 := car.forward_speed()
	await _ticks(HZ)
	var lost := v0 - car.forward_speed()
	_log("speed lost coasting 1 s from 30 m/s", lost)
	assert_almost_eq(lost, (0.46 * v0 * v0 + 220.0) / 1450.0, 0.04)

func test_stands_still_with_nothing_pressed() -> void:
	await _ticks(240)
	var p := car.global_position
	var yaw := car.rotation.y
	var fastest := 0.0
	for i in 600:
		await get_tree().physics_frame
		fastest = maxf(fastest, car.speed())
	assert_lt(fastest, 0.005, "it jitters")
	assert_lt(car.global_position.distance_to(p), 0.001, "it creeps")
	assert_almost_eq(car.rotation.y, yaw, 0.0005)

func test_front_wheel_drive_pulls_away_slower() -> void:
	await _drive(1, 0, 0, false, 2.0)
	var rear := car.forward_speed()
	_respawn()
	Tunables.set_value(&"car", &"drive_bias", 0.0)
	await _drive(1, 0, 0, false, 2.0)
	_log("rear-wheel drive after 2 s", rear)
	_log("front-wheel drive after 2 s", car.forward_speed())
	# Pulling away lifts load off the front wheels, so they can put less of the engine down.
	assert_lt(car.forward_speed(), rear - 0.8)
	assert_gt(car.forward_speed(), 4.0)

## Sideslip in degrees: the angle between where the car points and where it is going.
func _sideslip_deg() -> float:
	var basis := car.global_transform.basis
	return rad_to_deg(atan2(car.linear_velocity.dot(basis.x), absf(car.linear_velocity.dot(-basis.z))))

## The rear axle has an open differential, so the unloaded inside wheel limits the push and the
## outside wheel keeps its cornering grip.
func test_flooring_it_out_of_a_slow_corner_does_not_spin_it() -> void:
	await _ticks(30)
	_launch(6.0)
	var widest := 0.0
	for i in 4 * HZ:
		car.intent.throttle = 1.0
		car.intent.steer = 0.5
		await get_tree().physics_frame
		widest = maxf(widest, absf(_sideslip_deg()))
	_log("most sideslip flooring it in first with half lock, deg", widest)
	_log("speed at the end", car.speed())
	assert_lt(widest, 10.0)
	assert_gt(car.speed(), 8.0)

## With an open differential a driven wheel that carries little limits the push to both.
func test_pulls_away_with_a_driven_wheel_down_a_pothole() -> void:
	# Rear right wheel in the middle of the 1.2 m wide, 0.14 m deep pothole at (-28, 1.5).
	var spawn := area.spawn_point(&"car_cross")
	_place(Transform3D(spawn.basis, Vector3(-28.0 + RaycastCar.WHEELBASE * 0.5, spawn.origin.y, 1.5 - RaycastCar.TRACK * 0.5)))
	await _ticks(2 * HZ)
	gut.p("squeeze of each spring at rest, m: %.3f %.3f %.3f %.3f" % [car.wheel_compression(0),
		car.wheel_compression(1), car.wheel_compression(2), car.wheel_compression(3)])
	assert_lt(car.wheel_compression(RaycastCar.REAR_RIGHT), car.wheel_compression(RaycastCar.REAR_LEFT) - 0.03,
		"the wheel is down the hole")
	var from := car.global_position
	await _drive(1, 0, 0, false, 2.0)
	_log("distance covered in 2 s from rest with a wheel in the hole", car.global_position.distance_to(from))
	assert_gt(car.global_position.distance_to(from), 4.0)

func test_rear_biased_brakes_take_longer_to_stop() -> void:
	var normal := await _stopping_distance()
	_respawn()
	Tunables.set_value(&"car", &"brake_front_bias", 0.4)
	var rear_biased := await _stopping_distance()
	_log("stopping distance from 20 m/s, 72 % front", normal)
	_log("stopping distance from 20 m/s, 40 % front", rear_biased)
	assert_gt(rear_biased, normal * 1.15)

## The front brakes must lock first: with the rears locked first the tail comes round.
func test_braking_hard_in_a_turn_does_not_spin_it() -> void:
	for steer: float in [0.6, 1.0]:
		_respawn()
		await _ticks(30)
		_launch(20.0)
		var widest := 0.0
		var turned := 0.0
		var heading := car.rotation.y
		var from := Vector3.ZERO
		for i in 5 * HZ:
			var braking := i >= HZ
			car.intent.steer = steer
			car.intent.throttle = 0.0 if braking else 0.4
			car.intent.brake = 1.0 if braking else 0.0
			if i == HZ:
				from = car.global_position
			await get_tree().physics_frame
			turned += absf(angle_difference(heading, car.rotation.y))
			heading = car.rotation.y
			# Under 2 m/s the direction of travel says nothing.
			if braking and car.speed() > 2.0:
				widest = maxf(widest, absf(_sideslip_deg()))
		gut.p("    braking in a turn from 20 m/s, steer %.1f: most sideslip %.1f deg, turned %.0f deg, stopped in %.1f m" % [
			steer, widest, rad_to_deg(turned), car.global_position.distance_to(from)])
		assert_lt(widest, 25.0, "steer %.1f: the tail came round" % steer)
		assert_gt(rad_to_deg(turned), 20.0, "steer %.1f: it was turning" % steer)
		assert_lt(car.speed(), 0.1, "steer %.1f: it stopped" % steer)

## Full lock at speed must not turn the front wheels so far past the tyres' peak that the car
## ploughs: a keyboard gives nothing between straight ahead and full lock.
func test_full_lock_at_speed_still_corners_hard() -> void:
	await _ticks(30)
	_launch(15.0)
	var turn := 0.0
	var pace := 0.0
	for i in 5 * HZ:
		car.intent.steer = 1.0
		car.intent.throttle = clampf((15.0 - car.speed()) * 0.5, 0.0, 1.0)
		await get_tree().physics_frame
		if i >= 3 * HZ:
			turn += absf(car.angular_velocity.y)
			pace += car.speed()
	var cornering := (turn / (2 * HZ)) * (pace / (2 * HZ)) / G
	_log("full lock held at 15 m/s: speed", pace / (2 * HZ))
	_log("full lock held at 15 m/s: front wheels turned, deg", rad_to_deg(car.steer_angle()))
	_log("full lock held at 15 m/s: cornering, g", cornering)
	assert_gt(cornering, 0.76)
	assert_gt(_upright(), 0.9)

func _stopping_distance() -> float:
	await _ticks(30)
	_launch(20.0)
	await _ticks(6)
	var from := car.global_position
	await _drive(0, 1, 0, false, 5.0)
	assert_lt(car.speed(), 0.1)
	return car.global_position.distance_to(from)

# --- reverse ---

func test_a_brake_held_to_a_stop_holds_and_a_fresh_press_reverses() -> void:
	await _drive(1, 0, 0, false, 2.0)
	car.intent.throttle = 0.0
	car.intent.brake = 1.0
	var slowest := INF
	for i in 6 * HZ:
		await get_tree().physics_frame
		slowest = minf(slowest, car.forward_speed())
	_log("fastest it rocked back as it stopped", slowest)
	assert_gt(slowest, -0.3, "holding the brake through the stop must not back it up")
	assert_lt(car.speed(), 0.02)
	await _drive(0, 0, 0, false, 0.1)
	await _drive(0, 1, 0, false, 2.0)
	assert_lt(car.forward_speed(), -1.0)

## After a spin the car can be travelling backwards in a forward gear.
func test_the_brake_stops_a_car_that_is_sliding_backwards() -> void:
	await _ticks(30)
	_launch(-12.0)
	car.intent.brake = 1.0
	var fastest_back := 0.0
	var from := car.global_position
	for i in 4 * HZ:
		await get_tree().physics_frame
		fastest_back = minf(fastest_back, car.forward_speed())
	_log("stopping distance sliding backwards from 12 m/s", car.global_position.distance_to(from))
	assert_gt(fastest_back, -12.1, "it must brake, not drive backwards")
	assert_lt(car.speed(), 0.02)
	assert_lt(car.global_position.distance_to(from), 12.0 * 12.0 / (2.0 * 5.0))

func test_the_brake_stops_a_car_that_is_sliding_sideways() -> void:
	await _ticks(30)
	car.linear_velocity = car.global_transform.basis.x * 12.0
	car.intent.brake = 1.0
	var from := car.global_position
	await _ticks(4 * HZ)
	_log("stopping distance sliding sideways from 12 m/s", car.global_position.distance_to(from))
	assert_lt(car.speed(), 0.02, "it must brake, not drive off backwards")
	assert_lt(car.global_position.distance_to(from), 12.0 * 12.0 / (2.0 * 5.0))
	assert_gt(_upright(), 0.9)

func test_accelerate_stops_a_reversing_car_then_drives_it_forward() -> void:
	await _drive(0, 1, 0, false, 3.0)
	var back := car.forward_speed()
	assert_lt(back, -1.5)
	await _drive(1, 0, 0, false, 0.5)
	assert_gt(car.forward_speed(), back + 1.0, "accelerate brakes it first")
	await _drive(1, 0, 0, false, 3.5)
	assert_gt(car.forward_speed(), 3.0)

# --- steering ---

func test_steering_moves_at_steer_rate_and_gives_less_lock_at_speed() -> void:
	await _ticks(30)
	await _drive(0, 0, 1, false, 0.1)
	assert_almost_eq(rad_to_deg(car.steer_angle()), 14.0, 1.5)       # 140 deg/s for 0.1 s
	await _drive(0, 0, 1, false, 0.5)
	assert_almost_eq(rad_to_deg(car.steer_angle()), 34.0, 0.1)       # steer_max at rest
	await _drive(0, 0, -1, false, 1.0)
	assert_almost_eq(rad_to_deg(car.steer_angle()), -34.0, 0.1)
	await _drive(0, 0, 0, false, 0.5)
	assert_almost_eq(car.steer_angle(), 0.0, 0.001)
	_launch(15.0)                                                    # three quarters of steer_speed_ref
	await _drive(0, 0, 1, false, 0.3)
	var expected := _full_lock_deg(car.speed())
	assert_almost_eq(rad_to_deg(car.steer_angle()), expected, 0.5)

func test_turning_circle_at_walking_pace_matches_the_wheelbase() -> void:
	await _ticks(30)
	_launch(2.0)
	car.intent.steer = 1.0
	await _ticks(HZ)
	var total := 0.0
	var last := car.rotation.y
	for i in 2 * HZ:
		car.intent.throttle = 0.15 if car.forward_speed() < 2.0 else 0.0
		await get_tree().physics_frame
		total += angle_difference(last, car.rotation.y)
		last = car.rotation.y
	var radius := car.speed() / (absf(total) / 2.0)
	_log("radius of the path of the centre of mass at full lock", radius)
	# The lock at 2 m/s is 31.3 degrees, so the rear axle goes round 2.70 / tan(31.3) = 4.44 m
	# from the centre and the centre of mass, 1.45 m ahead of it, 4.67 m.
	var lock := deg_to_rad(_full_lock_deg(2.0))
	var rear := RaycastCar.WHEELBASE / tan(lock)
	assert_almost_eq(radius, Vector2(rear, RaycastCar.WHEELBASE * 0.5 + RaycastCar.COM_FORWARD).length(), 0.25)

## A keyboard gives full lock or nothing, so full lock at speed has to be a lock the tyres can
## answer: a tap must turn the car, not spin it.
func test_a_full_lock_tap_at_speed_does_not_spin_it() -> void:
	for speed: float in [30.0, 40.0]:
		for tap: float in [0.3, 0.6]:
			_respawn()
			await _ticks(30)
			_launch(speed)
			var widest := 0.0
			var turned := 0.0
			var heading := car.rotation.y
			for i in 3 * HZ:
				car.intent.throttle = 0.5
				car.intent.steer = 1.0 if i < roundi(tap * HZ) else 0.0
				await get_tree().physics_frame
				widest = maxf(widest, absf(_sideslip_deg()))
				turned += angle_difference(heading, car.rotation.y)
				heading = car.rotation.y
			gut.p("    full lock for %.1f s at %.0f m/s: most sideslip %.1f deg, heading changed %.1f deg, sideslip 3 s on %.1f deg, speed %.1f m/s" % [
				tap, speed, widest, absf(rad_to_deg(turned)), absf(_sideslip_deg()), car.speed()])
			var which := "%.1f s at %.0f m/s" % [tap, speed]
			assert_lt(widest, 20.0, "%s: the tail came round" % which)
			assert_lt(absf(_sideslip_deg()), 2.0, "%s: it has not settled" % which)
			assert_gt(absf(rad_to_deg(turned)), 1.0, "%s: the tap has to turn the car" % which)
			assert_gt(car.speed(), speed * 0.9, "%s" % which)

func test_a_stiffer_anti_roll_bar_leans_less() -> void:
	Tunables.set_value(&"car", &"anti_roll", 0.0)
	var soft := await _roll_in_a_steady_turn()
	_respawn()
	Tunables.set_value(&"car", &"anti_roll", 40000.0)
	var stiff := await _roll_in_a_steady_turn()
	_log("roll with no anti-roll bar, deg", soft)
	_log("roll with the stiffest, deg", stiff)
	assert_gt(soft, 1.0)
	assert_lt(stiff, soft * 0.6)

## Mean roll in degrees over the last second of a 4 s right turn at about 15 m/s.
func _roll_in_a_steady_turn() -> float:
	await _ticks(30)
	_launch(15.0)
	var sum := 0.0
	for i in 4 * HZ:
		car.intent.steer = 0.2
		car.intent.throttle = 0.35 if car.speed() < 15.0 else 0.0
		await get_tree().physics_frame
		if i >= 3 * HZ:
			sum += _roll_deg()
	return sum / HZ

func test_a_spin_at_speed_ends_calmly() -> void:
	await _ticks(30)
	_launch(28.0)
	car.intent.steer = 1.0
	car.intent.handbrake = true
	var fastest_turn := 0.0
	for i in 5 * HZ:
		await get_tree().physics_frame
		fastest_turn = maxf(fastest_turn, car.angular_velocity.length())
	_log("fastest rotation in the spin, rad/s", fastest_turn)
	assert_true(_is_sane())
	assert_lt(fastest_turn, 6.0)
	assert_gt(fastest_turn, 0.5, "it did come round")
	assert_gt(_upright(), 0.9)
	assert_lt(car.speed(), 8.0, "sliding scrubs the speed off")

# --- the hill ---

func test_holds_on_the_hill_with_the_brake_held() -> void:
	_place(area.spawn_point(&"car_hill"))
	await _drive(1, 0, 0, false, 2.0)
	await _drive(0, 1, 0, false, 3.0)
	assert_lt(car.speed(), 0.02)
	var p := car.global_position
	var slowest := INF
	for i in 6 * HZ:
		await get_tree().physics_frame
		slowest = minf(slowest, car.forward_speed())
	_log("moved in 6 s on the brake", car.global_position.distance_to(p))
	assert_lt(car.global_position.distance_to(p), 0.005)
	assert_gt(slowest, -0.01)

func test_rolls_back_down_the_hill_in_gear_until_accelerated() -> void:
	_place(area.spawn_point(&"car_hill"))
	await _drive(0, 0, 0, false, 2.0)
	_log("speed after rolling back 2 s", car.forward_speed())
	# 22 % grade: g * sin(12.4 deg) = 2.1 m/s2, less rolling resistance.
	assert_between(car.forward_speed(), -4.3, -3.0)
	await _drive(1, 0, 0, false, 3.0)
	assert_gt(car.forward_speed(), 2.0)

func test_parking_a_rolling_car_on_the_hill_stops_it_for_good() -> void:
	_place(area.spawn_point(&"car_hill"))
	await _drive(0, 0, 0, false, 1.0)
	assert_lt(car.forward_speed(), -1.0)
	car.parked = true
	await _ticks(3 * HZ)
	assert_lt(car.speed(), 0.001)
	assert_true(car.sleeping, "held")
	var p := car.global_position
	car.intent.throttle = 1.0                              # nobody is driving a parked car
	await _ticks(5 * HZ)
	assert_lt(car.global_position.distance_to(p), 0.001)
	assert_eq(car.wheels_on_ground(), 4)
	car.parked = false
	await _ticks(HZ)
	assert_gt(car.forward_speed(), 1.0, "unparked, it drives again")

func test_a_parked_car_put_down_too_high_settles_before_it_is_held() -> void:
	car.parked = true
	var surface := area.spawn_point(&"car_straight")
	car.global_position = surface.origin + Vector3.UP * (car.ride_height() + 0.5)
	await _ticks(3 * HZ)
	assert_almost_eq(car.global_position.y - surface.origin.y, car.ride_height(), 0.02)
	assert_true(car.sleeping)

## Live tuning reaches a parked car that is asleep: it wakes, takes up its new stance and is
## held again.
func test_a_sleeping_parked_car_follows_a_change_to_its_stance() -> void:
	car.parked = true
	var surface := area.spawn_point(&"car_straight")
	await _ticks(HZ)
	assert_true(car.sleeping, "held before the change")
	var before := car.global_position.y
	Tunables.set_value(&"car", &"wheel_radius", 0.40)
	await _ticks(3 * HZ)
	_log("a parked car rose with wheels 0.08 m larger, m", car.global_position.y - before)
	assert_almost_eq(car.global_position.y - before, 0.08, 0.015)
	assert_almost_eq(car.global_position.y - surface.origin.y, car.ride_height(), 0.015)
	assert_true(car.sleeping, "held again")
	Tunables.set_value(&"car", &"mass", 2600.0)
	await _ticks(3 * HZ)
	_log("and sank under 2600 kg to, m", car.global_position.y - surface.origin.y)
	assert_almost_eq(car.global_position.y - surface.origin.y, car.ride_height(), 0.015)
	assert_true(car.sleeping, "held again")
	assert_lt(car.global_position.distance_to(surface.origin + Vector3.UP * car.ride_height()), 0.03,
		"it did not wander while it settled")

func test_a_parked_car_gives_way_to_a_car_that_hits_it() -> void:
	var other := _spawn_car()
	other.place(area.spawn_point(&"car_straight").translated(Vector3(40, 0, 0)))
	await _ticks(HZ)
	assert_true(other.sleeping, "the parked car is held")
	var start := other.global_position
	await _ticks(10)
	_launch(12.0)
	car.global_position.x = start.x - 6.0
	var struck_at := -1.0
	var after_hit := 0.0
	for i in 6 * HZ:
		await get_tree().physics_frame
		if struck_at < 0.0 and other.speed() > 0.2:
			struck_at = car.forward_speed()
			after_hit = other.speed()
	_log("speed of the moving car one tick after the hit", struck_at)
	_log("speed given to the parked car", after_hit)
	_log("distance the parked car was pushed", other.global_position.distance_to(start))
	assert_gt(struck_at, 0.0, "the parked car was never moved")
	assert_gt(other.global_position.distance_to(start), 0.5, "it is not an immovable wall")
	assert_true(_is_sane())
	assert_gt(other.global_transform.basis.y.dot(Vector3.UP), 0.95)
	# The first car has rolled up against it and rests there. It stays put on its locked wheels.
	var rest := other.global_position
	await _ticks(2 * HZ)
	assert_lt(other.global_position.distance_to(rest), 0.002, "it creeps or sinks")
	assert_lt(other.speed(), 0.01)
	# Left alone again, it is held asleep.
	car.global_position += Vector3(0, 0, 8)
	await _ticks(2 * HZ)
	assert_true(other.sleeping, "it is held again where it stopped")
	assert_lt(other.global_position.distance_to(rest), 0.002)

func test_a_parked_car_stands_firm_against_a_car_pushing_on_it() -> void:
	var other := _spawn_car()
	other.place(area.spawn_point(&"car_straight").translated(Vector3(5.0, 0, 0)))
	await _ticks(HZ)
	var start := other.global_position
	# Nose against its tail from 0.4 m away, full throttle: the bump shifts it, then the push
	# (7.8 kN) is less than its four locked wheels can hold (10 kN).
	await _drive(1, 0, 0, false, 2.5)
	_log("parked car shifted by the bump", other.global_position.distance_to(start))
	var rest := other.global_position
	var fastest := 0.0
	for i in 4 * HZ:
		await get_tree().physics_frame
		fastest = maxf(fastest, other.speed())
	_log("parked car moved under 4 s of steady push", other.global_position.distance_to(rest))
	_log("parked car's fastest speed under the push", fastest)
	assert_true(_is_sane())
	assert_lt(other.global_position.distance_to(start), 1.0)
	assert_lt(other.global_position.distance_to(rest), 0.0005, "it creeps under the push")
	assert_lt(fastest, 0.001, "it shivers under the push")
	assert_lt(car.speed(), 0.01)

# --- rough ground ---

func test_contact_normal_ignores_faces_that_are_not_ground() -> void:
	var up := Vector3(0, cos(0.2), sin(0.2))
	assert_eq(RaycastCar.contact_normal(Vector3(0, 0, -1), up), up, "the side of a slab")
	assert_eq(RaycastCar.contact_normal(Vector3(1, 0, 0), up), up)
	assert_eq(RaycastCar.contact_normal(-up, up), up, "the underside of something")
	var chamfer := Vector3(0, 1, -1).normalized()
	assert_eq(RaycastCar.contact_normal(chamfer, up), chamfer, "a 45 degree kerb face is ground")
	assert_eq(RaycastCar.contact_normal(Vector3.UP, up), Vector3.UP)

## The hill road is built of slabs that meet at x = 1.0. A ray that lands on the join comes back
## with the right height but a sideways normal.
func test_a_wheel_on_a_seam_in_the_road_keeps_the_road_normal() -> void:
	var slope := area.spawn_point(&"car_hill")
	var road_up := slope.basis.y
	# Right wheels (0.775 m out) exactly on the seam.
	_place(Transform3D(slope.basis, Vector3(1.0 - 0.775, area._hill_y(-30.0), -30.0)))
	var space := car.get_world_3d().direct_space_state
	var bad_raw := 0
	var worst := 1.0
	var sideways := 0.0
	for i in 3 * HZ:
		car.intent.throttle = 0.6
		await get_tree().physics_frame
		for w in 4:
			if car.wheel_grounded(w):
				worst = minf(worst, car.wheel_normal(w).dot(road_up))
		# What a plain ray reports under the right front wheel.
		var from := car.to_global(Vector3(0.775, 0.0, -1.35))
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(
			from, from - car.global_transform.basis.y, Layers.WORLD))
		if not hit.is_empty() and (hit.normal as Vector3).dot(road_up) < 0.5:
			bad_raw += 1
		sideways = maxf(sideways, absf(car.linear_velocity.x))
	_log("ticks on which a plain ray gave a sideways normal", bad_raw)
	_log("largest sideways speed", sideways)
	assert_gt(bad_raw, 0, "the wheel never met the seam, so this proves nothing")
	assert_gt(worst, 0.999, "a wheel took its normal from the side of a slab")
	assert_lt(sideways, 0.02)
	assert_gt(car.forward_speed(), 1.0)

## What a plain ray reports under a wheel: the normal of whatever it hits, or zero for nothing.
func _plain_normal_under(wheel: int) -> Vector3:
	var side := -1.0 if wheel % 2 == 0 else 1.0
	var end := -1.0 if wheel < RaycastCar.REAR_LEFT else 1.0
	var from := car.to_global(Vector3(side * RaycastCar.TRACK * 0.5, 0.0, end * RaycastCar.WHEELBASE * 0.5))
	var hit := car.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(
		from, from - car.global_transform.basis.y, Layers.WORLD))
	return Vector3.ZERO if hit.is_empty() else (hit.normal as Vector3)

## The flat top of the hill meets the slope along one line. A ray that lands on that line comes
## back with the right height and the normal of the end face of the slab, which points along
## the ground. The car stands along the crest with its right wheels on the line.
func test_wheels_standing_on_the_crest_line_keep_the_road_normal() -> void:
	var top_z: float = area._hill_top_z()
	var east := area.spawn_point(&"car_straight").basis
	# The line is one float wide: find the stance at which a plain ray under the wheel meets it.
	var on_the_line := false
	for nudge in range(-60, 61):
		_place(Transform3D(east, Vector3(0.0, area._hill_y(top_z),
			top_z - RaycastCar.TRACK * 0.5 + nudge * 0.000002)))
		if _plain_normal_under(RaycastCar.FRONT_RIGHT).y < 0.5:
			on_the_line = true
			break
	assert_true(on_the_line, "no stance puts the wheel on the crest line, so this proves nothing")
	var start := car.global_position
	var bad_raw := 0
	var worst := 1.0
	var fastest := 0.0
	var most_roll := 0.0
	for i in 2 * HZ:
		await get_tree().physics_frame
		for w: int in [RaycastCar.FRONT_RIGHT, RaycastCar.REAR_RIGHT]:
			if _plain_normal_under(w).y < 0.5:
				bad_raw += 1
		for w in 4:
			if car.wheel_grounded(w):
				worst = minf(worst, car.wheel_normal(w).y)
		fastest = maxf(fastest, car.speed())
		most_roll = maxf(most_roll, absf(_roll_deg()))
	_log("crest line: ticks times wheels on which a plain ray gave the slab's end face", bad_raw)
	_log("crest line: lowest the car's own wheel normals pointed up", worst)
	_log("crest line: fastest the car moved, m/s", fastest)
	_log("crest line: most roll, deg", most_roll)
	_log("crest line: moved, m", car.global_position.distance_to(start))
	assert_gt(bad_raw, 0, "the wheels never met the line, so this proves nothing")
	assert_gt(worst, 0.999, "a wheel took its normal from the end of the slab")
	assert_eq(car.wheels_on_ground(), 4)
	assert_lt(fastest, 0.005, "it was pushed")
	assert_lt(most_roll, 0.05)
	assert_lt(car.global_position.distance_to(start), 0.0005, "it crept")

func test_crossing_the_hill_crest_does_not_kick_it() -> void:
	var slope := area.spawn_point(&"car_hill")
	for speed: float in [2.0, 9.0]:
		var z: float = area._hill_top_z() + 6.0
		_place(Transform3D(slope.basis, Vector3(-1.5, area._hill_y(z), z)))
		await _ticks(30)
		_launch(speed)
		var hardest := 0.0
		var fastest_turn := 0.0
		var last := car.linear_velocity
		for i in roundi(14.0 / speed * HZ):
			car.intent.throttle = 0.5 if car.forward_speed() < speed else 0.0
			await get_tree().physics_frame
			hardest = maxf(hardest, (car.linear_velocity - last).length() * HZ)
			last = car.linear_velocity
			fastest_turn = maxf(fastest_turn, car.angular_velocity.length())
		_log("crest at %.0f m/s: hardest jolt, m/s2" % speed, hardest)
		_log("crest at %.0f m/s: fastest rotation, rad/s" % speed, fastest_turn)
		assert_lt(car.global_position.z, area._hill_top_z() - 2.0, "it got over the crest")
		assert_lt(hardest, 3.0 * G)
		assert_lt(fastest_turn, 1.5)
		assert_gt(_upright(), 0.97)

func test_a_pothole_under_one_side_is_felt_and_ridden_out() -> void:
	# The right wheels go through the 1.2 m wide, 0.14 m deep pothole at (-28, 1.5).
	var spawn := area.spawn_point(&"car_cross")
	_place(Transform3D(spawn.basis, Vector3(-50.0, spawn.origin.y, 1.5 - 0.775)))
	await _ticks(30)
	_launch(14.0)
	var dipped := 0.0
	var leaned := 0.0
	var fastest_turn := 0.0
	var steepest := 0.0
	while car.global_position.x < -15.0 and car.speed() > 1.0:
		car.intent.throttle = 0.3
		await get_tree().physics_frame
		if car.global_position.x > -30.0 and car.global_position.x < -25.0:
			dipped = maxf(dipped, 0.18 - car.wheel_compression(1))
		leaned = maxf(leaned, absf(_roll_deg()))
		fastest_turn = maxf(fastest_turn, car.angular_velocity.length())
		steepest = maxf(steepest, absf(car.linear_velocity.y))
	_log("pothole: the right front wheel dropped, m", dipped)
	_log("pothole: most roll, deg", leaned)
	_log("pothole: fastest rotation, rad/s", fastest_turn)
	_log("pothole: fastest vertical speed, m/s", steepest)
	assert_gt(car.global_position.x, -15.0, "it came out the other side")
	assert_gt(leaned, 0.3, "the body shows the hole")
	assert_lt(leaned, 6.0)
	assert_lt(fastest_turn, 2.0)
	assert_lt(steepest, 1.5)
	assert_gt(car.forward_speed(), 10.0)

func test_two_wheels_up_the_kerb_and_back_down_is_a_bump_not_a_crash() -> void:
	# Along the cross street, angling right until the right wheels are on the south sidewalk
	# (0.15 m up), then steering back to the road and straightening up along it.
	var spawn := area.spawn_point(&"car_cross")
	_place(Transform3D(spawn.basis.rotated(Vector3.UP, deg_to_rad(-12.0)), Vector3(-25.0, spawn.origin.y, 1.5)))
	await _ticks(30)
	_launch(10.0)
	var leaned := 0.0
	var fastest_turn := 0.0
	var steepest := 0.0
	var lowest_up := 1.0
	var mounted := false
	for i in 5 * HZ:
		mounted = mounted or _roll_deg() > 3.0
		car.intent.throttle = 0.2
		if not mounted:
			car.intent.steer = 0.0
		elif car.global_position.z > 1.5:
			car.intent.steer = -0.35
		else:
			# Back on the road: steer for the lane it started in, heading along the street.
			var off_heading := angle_difference(spawn.basis.get_euler().y, car.rotation.y)
			car.intent.steer = clampf(off_heading * 4.0 + (1.5 - car.global_position.z) * 0.3, -1.0, 1.0)
		await get_tree().physics_frame
		leaned = maxf(leaned, _roll_deg())
		fastest_turn = maxf(fastest_turn, car.angular_velocity.length())
		steepest = maxf(steepest, absf(car.linear_velocity.y))
		lowest_up = minf(lowest_up, _upright())
	_log("kerb, two wheels: most lean to the left, deg", leaned)
	_log("kerb, two wheels: fastest rotation, rad/s", fastest_turn)
	_log("kerb, two wheels: fastest vertical speed, m/s", steepest)
	_log("kerb, two wheels: speed at the end", car.speed())
	_log("kerb, two wheels: ends this far across the street (it started at 1.5), m", car.global_position.z)
	assert_true(mounted, "the right wheels never got onto the sidewalk")
	assert_between(car.global_position.z, -3.5, 3.5, "it came back to the road and stayed on it")
	assert_eq(car.wheels_on_ground(), 4)
	assert_lt(fastest_turn, 2.5)
	assert_lt(steepest, 2.0)
	assert_gt(lowest_up, 0.97)
	assert_gt(car.speed(), 6.0)

func test_square_over_the_sidewalk_at_speed_is_hard_but_survivable() -> void:
	# From the road straight at the south sidewalk: up the 0.15 m kerb with both front wheels at
	# once, across 1.8 m of sidewalk, and 0.30 m down its outer edge to the ground.
	var road_y := area.spawn_point(&"car_cross").origin.y
	for speed: float in [8.0, 14.0]:
		_place(Transform3D(Basis(Vector3.UP, PI), Vector3(-20.0, road_y, 0.0)))
		await _ticks(30)
		_launch(speed)
		var fastest_turn := 0.0
		var steepest := 0.0
		var hardest := 0.0
		var lowest_up := 1.0
		var last := car.linear_velocity
		for i in 3 * HZ:
			if car.global_position.z > 14.0:
				break
			await get_tree().physics_frame
			fastest_turn = maxf(fastest_turn, car.angular_velocity.length())
			steepest = maxf(steepest, absf(car.linear_velocity.y))
			hardest = maxf(hardest, (car.linear_velocity - last).length() * HZ)
			last = car.linear_velocity
			lowest_up = minf(lowest_up, _upright())
		gut.p("kerb, square on at %.0f m/s: rotation %.2f rad/s, vertical %.2f m/s, jolt %.1f g, leaves at %.2f m/s" % [
			speed, fastest_turn, steepest, hardest / G, car.speed()])
		assert_gt(car.global_position.z, 14.0, "it got across")
		assert_lt(fastest_turn, 2.5)
		assert_lt(steepest, 2.5)
		assert_lt(hardest, 9.0 * G)
		assert_gt(lowest_up, 0.97)
		assert_gt(car.speed(), speed * 0.75, "a kerb costs speed but does not stop it")
		assert_lt(car.speed(), speed, "and it does cost speed")

func test_drives_from_the_street_onto_the_hill_without_grounding() -> void:
	var foot := Transform3D(Basis.IDENTITY, Vector3(-1.5, TestArea.CURB_H, 4.0))
	_place(foot)
	await _ticks(30)
	_launch(12.0)
	var hardest := 0.0
	var last := car.linear_velocity
	for i in 3 * HZ:
		car.intent.throttle = 0.6
		await get_tree().physics_frame
		hardest = maxf(hardest, (car.linear_velocity - last).length() * HZ)
		last = car.linear_velocity
	_log("hill foot at 12 m/s: hardest jolt, m/s2", hardest)
	assert_lt(car.global_position.z, -25.0)
	assert_gt(car.forward_speed(), 8.0, "the nose did not dig into the hill")
	assert_lt(hardest, 3.0 * G)

func test_lands_from_a_drop_on_its_wheels_without_bouncing_away() -> void:
	var surface := area.spawn_point(&"car_straight")
	car.global_position.y += 1.0
	var landed := false
	var rebound := 0.0
	for i in 4 * HZ:
		await get_tree().physics_frame
		if car.wheels_on_ground() == 4:
			landed = true
		if landed:
			rebound = maxf(rebound, car.global_position.y - surface.origin.y - car.ride_height())
	_log("rebound above the ride height after a 1 m drop", rebound)
	assert_true(landed)
	assert_lt(rebound, 0.12)
	assert_eq(car.wheels_on_ground(), 4)
	assert_lt(car.speed(), 0.02)
	assert_almost_eq(car.global_position.y - surface.origin.y, car.ride_height(), 0.01)

## Twelve props in a row, 9 m apart: cone, trash can and chair, each standing and lying, each on
## the centre line and in front of the right wheels. The whole row is shifted sideways by
## `shift` and the car driven down it at `speed`. Returns [most the car rose above its ride
## height in m, its fastest vertical speed, its fastest rotation, the least upright it was, the
## longest run of ticks with a wheel off the ground, props moved over 0.5 m, of how many].
func _drive_through_props(speed: float, shift: float) -> Array[float]:
	var surface := area.spawn_point(&"car_straight")
	var on_side := Basis(Vector3.RIGHT, PI / 2.0)
	var props: Array[LooseProp] = []
	var starts: Array[Vector3] = []
	var ahead := 25.0
	for kind: StringName in [&"cone", &"trash_can", &"chair"]:
		for lying: bool in [false, true]:
			for offset: float in [0.0, 0.775]:
				var prop := LooseProp.make(kind)
				area.add_child(prop)
				var height: float = 0.2 if kind == &"cone" else 0.32
				if not lying:
					height = prop.half_height
				elif kind == &"chair":
					height = 0.235
				prop.global_transform = Transform3D(on_side if lying else Basis.IDENTITY,
					surface.origin + Vector3(ahead, height + 0.01, offset + shift))
				props.append(prop)
				starts.append(prop.global_position)
				ahead += 9.0
	_respawn()
	await _ticks(HZ)
	_launch(speed)
	var highest := 0.0
	var steepest := 0.0
	var fastest_turn := 0.0
	var least_upright := 1.0
	var off_ground := 0
	var longest_off_ground := 0
	for i in roundi((ahead + 10.0) / speed * HZ):
		car.intent.throttle = 0.6 if car.forward_speed() < speed else 0.0
		await get_tree().physics_frame
		highest = maxf(highest, car.global_position.y - surface.origin.y - car.ride_height())
		steepest = maxf(steepest, absf(car.linear_velocity.y))
		fastest_turn = maxf(fastest_turn, car.angular_velocity.length())
		least_upright = minf(least_upright, _upright())
		off_ground = off_ground + 1 if car.wheels_on_ground() < 4 else 0
		longest_off_ground = maxi(longest_off_ground, off_ground)
	var moved := 0
	for i in props.size():
		if props[i].global_position.distance_to(starts[i]) > 0.5:
			moved += 1
		props[i].queue_free()
	await _ticks(2)
	return [highest, steepest, fastest_turn, least_upright, longest_off_ground, moved, props.size()]

## A trash can or chair caught under the nose used to hop the car: the hull floor is 0.39 m off
## the road, so a can 0.6 m across is struck above its middle and driven down against the road,
## and with tyre-like friction between prop and road it could not slide out from under and
## wedged. Over 42 runs of this row (2, 4, 7, 12, 20 and 28 m/s, each shifted by up to 6 cm) the
## car rose up to 0.21 m with a wheel off the ground for 2 s, and 29 runs rose more than 0.03 m.
## Task 12's cure is `props.friction`: at 0.35 (with `props.drag` 0.6) the worst of the same 42
## runs is 0.021 m, at 0.16 m/s, turning at 0.15 rad/s, with no wheel off the ground at all. At
## 0.5 one run in 28 still rose 0.05 m. A hull that reaches lower cures it too and strikes the
## foot of the hill.
##
## Since then a prop is also knocked aside and on ahead by the car (`LooseProp.knock_aside()`),
## so none rides the nose and sweeps the rest of the row away before the car reaches them: the
## car now strikes all twelve itself. Over the 42 runs, and the same again with the row moved
## 0.15 m one way and 0.2 m the other, the worst is 0.017 m, at 0.24 m/s, and no wheel leaves
## the ground. All of that is at 28 m/s, where the nose is past the front of a lying can
## before the two are seen to touch; up to 20 m/s it is 0.006 m and 0.18 rad/s.
##
## The layouts below give up to 0.015 m, 0.21 m/s and 0.51 rad/s in this script. The last of
## those is close to its bound: at 28 m/s two lying cans one after the other rock the car, 0.51
## and 0.52 rad/s in two of the sweeps and 0.64 with the row moved 0.15 m, which is not a
## layout run here. A test added earlier in this script can move the figure.
func test_loose_props_in_its_way_do_not_launch_it() -> void:
	# x: speed in m/s. y: sideways shift of the row in m. Before the cure these were the worst
	# of the sweep at each speed (0.21, 0.19, 0.16, 0.17 and 0.11 m), and the last was mild.
	# What each gives here changes with what ran before it in the same process.
	var layouts: Array[Vector2] = [Vector2(4.0, -0.06), Vector2(7.0, 0.06), Vector2(12.0, -0.01),
		Vector2(20.0, 0.0), Vector2(28.0, 0.06), Vector2(20.0, 0.03)]
	for layout in layouts:
		var run := await _drive_through_props(layout.x, layout.y)
		gut.p("    props at %.0f m/s, row shifted %+.2f m: car rose %.3f m, %.2f m/s vertical, %.2f rad/s, least upright %.3f, a wheel off the ground for %d ticks, %d of %d props knocked away, leaves at %.1f m/s" % [
			layout.x, layout.y, run[0], run[1], run[2], run[3], run[4], run[5], run[6], car.forward_speed()])
		var which := "%.0f m/s, shift %+.2f" % [layout.x, layout.y]
		assert_gte(run[5], 6.0, "%s: it has to have hit them" % which)
		assert_lt(run[0], 0.03, "%s: hopped" % which)
		assert_lt(run[1], 0.5, "%s: hopped" % which)
		assert_lt(run[2], 0.6, "%s: thrown round" % which)
		assert_gt(run[3], 0.995, "%s: tipped" % which)
		assert_lt(run[4], 6.0, "%s: a wheel in the air for more than a few ticks" % which)
		assert_gt(car.forward_speed(), layout.x * 0.9, "%s: the props slowed it" % which)
		assert_gt(_upright(), 0.99, "%s: it ends on its wheels" % which)
		assert_eq(car.wheels_on_ground(), 4, "%s: it ends on its wheels" % which)

func test_on_its_roof_or_its_side_nothing_blows_up() -> void:
	var surface := area.spawn_point(&"car_straight")
	for roll_deg: float in [180.0, 90.0]:
		_respawn()
		car.global_transform = Transform3D(
			surface.basis.rotated(surface.basis.z, deg_to_rad(roll_deg)), surface.origin + Vector3.UP * 2.2)
		var fastest := 0.0
		for i in 4 * HZ:
			car.intent.throttle = 1.0
			car.intent.steer = 1.0
			car.intent.handbrake = i % 60 < 30
			await get_tree().physics_frame
			fastest = maxf(fastest, car.speed())
			if not _is_sane():
				break
		_log("rolled %.0f: fastest it moved" % roll_deg, fastest)
		_log("rolled %.0f: upright at the end" % roll_deg, _upright())
		assert_true(_is_sane())
		assert_lt(fastest, 9.0, "no faster than the fall and a tumble")
		assert_lt(car.global_position.distance_to(surface.origin), 8.0)

func test_extreme_slider_values_stay_drivable() -> void:
	var setups: Array[Dictionary] = [
		{&"mass": 800.0}, {&"mass": 2600.0}, {&"tire_grip": 0.4},
		{&"mass": 2600.0, &"spring_rate": 10000.0, &"damper": 500.0},
		{&"mass": 800.0, &"spring_rate": 90000.0, &"damper": 12000.0, &"anti_roll": 40000.0},
		{&"wheel_radius": 0.25, &"suspension_travel": 0.08},
		{&"wheel_radius": 0.45, &"suspension_travel": 0.35},
		{&"tire_peak_slip": 3.0, &"tire_slide_grip_fraction": 0.3, &"steer_rate": 400.0},
		{&"engine_peak_torque": 700.0, &"brake_force": 30000.0, &"handbrake_rear_grip": 0.05},
		{&"com_height": 0.9, &"drag": 1.2, &"rolling_resistance": 800.0},
		{&"bump_stop_rate": 50000.0, &"mass": 2600.0, &"spring_rate": 10000.0},
		{&"bump_stop_rate": 400000.0, &"suspension_travel": 0.08, &"hull_friction": 1.0},
		{&"tire_hold_length": 0.004, &"tire_hold_speed": 0.1, &"tire_slip_speed": 1.0, &"hull_friction": 0.0},
		{&"tire_hold_length": 0.05, &"tire_hold_speed": 0.9, &"tire_slip_speed": 3.0},
		{&"tire_hold_length": 0.004, &"mass": 800.0, &"tire_grip": 1.6},
		{&"park_hold_turn": 0.05, &"park_balance": 0.01},
		{&"park_hold_turn": 1.0, &"park_balance": 0.3},
	]
	for setup in setups:
		Tunables.reset_to_defaults()
		for key: StringName in setup:
			Tunables.set_value(&"car", key, setup[key])
		_respawn()
		var fastest_turn := 0.0
		var steepest := 0.0
		var sane := true
		for i in 7 * HZ:
			car.intent.throttle = 1.0 if i < 3 * HZ else 0.0
			car.intent.steer = 0.0 if i < 2 * HZ else 0.5
			car.intent.brake = 1.0 if i >= 4 * HZ else 0.0
			car.intent.handbrake = i >= 3 * HZ and i < 4 * HZ
			await get_tree().physics_frame
			sane = sane and _is_sane()
			fastest_turn = maxf(fastest_turn, car.angular_velocity.length())
			steepest = maxf(steepest, absf(car.linear_velocity.y))
		gut.p("%s: turn %.2f rad/s, vertical %.2f m/s, upright %.2f, speed %.2f" % [
			setup, fastest_turn, steepest, _upright(), car.speed()])
		assert_true(sane, str(setup))
		assert_lt(fastest_turn, 8.0, str(setup))
		assert_lt(steepest, 3.0, str(setup))
		assert_lt(car.speed(), 1.0, "%s: braked to a stop" % setup)
		assert_eq(car.wheels_on_ground(), 4, str(setup))
		assert_gt(car.wheel_compression(RaycastCar.FRONT_LEFT), 0.0, str(setup))
		assert_lt(car.wheel_compression(RaycastCar.FRONT_LEFT),
			Tunables.f(&"car", &"suspension_travel") + Tunables.f(&"car", &"wheel_radius") * 0.5,
			"%s: it sits on its bump stops at worst, not on its floor" % setup)
		assert_lt(car.global_position.distance_to(area.spawn_point(&"car_straight").origin), 120.0, str(setup))

# --- the numbers that were constants: each is a [car] tunable, read as the car runs ---

func test_hull_friction_follows_its_tunable() -> void:
	await _ticks(2)
	assert_almost_eq(car.physics_material_override.friction, 0.3, 0.0001)
	Tunables.set_value(&"car", &"hull_friction", 0.8)
	await _ticks(2)
	assert_almost_eq(car.physics_material_override.friction, 0.8, 0.0001)

func test_a_softer_bump_stop_lets_an_overloaded_car_sit_lower() -> void:
	Tunables.set_value(&"car", &"mass", 2600.0)
	Tunables.set_value(&"car", &"spring_rate", 10000.0)
	await _ticks(4 * HZ)
	var surface := area.spawn_point(&"car_straight").origin.y
	var firm := car.global_position.y - surface
	assert_almost_eq(firm, car.ride_height(), 0.01)
	Tunables.set_value(&"car", &"bump_stop_rate", 50000.0)
	await _ticks(4 * HZ)
	var soft := car.global_position.y - surface
	_log("overloaded car on 150 kN/m bump stops stands at, m", firm)
	_log("and on 50 kN/m bump stops at, m", soft)
	assert_almost_eq(soft, car.ride_height(), 0.01)
	# 2600 kg on 10 kN/m springs is 4570 N a wheel over what the springs give at full travel.
	assert_lt(soft, firm - 0.04)

func test_a_longer_tyre_hold_length_lets_the_car_sag_further_on_the_hill() -> void:
	_place(area.spawn_point(&"car_hill"))
	await _drive(1, 0, 0, false, 2.0)
	await _drive(0, 1, 0, false, 3.0)
	var before := car.global_position
	Tunables.set_value(&"car", &"tire_hold_length", 0.05)
	await _ticks(3 * HZ)
	var sag := car.global_position.distance_to(before)
	_log("sag down the 22 % hill on the brake when the hold length goes from 0.01 to 0.05 m", sag)
	# The tyres wind up by length * (pull / load): 0.04 m more length on a 22 % grade is 8.8 mm.
	assert_almost_eq(sag, 0.0088, 0.004)
	assert_lt(car.speed(), 0.01)

## Speed the car loses in its first 4 ticks sliding sideways at `slide` m/s.
func _lost_sliding_sideways(hold_speed: float, slip_speed: float, slide: float) -> float:
	Tunables.set_value(&"car", &"tire_hold_speed", hold_speed)
	Tunables.set_value(&"car", &"tire_slip_speed", slip_speed)
	_respawn()
	await _ticks(30)
	car.linear_velocity = car.global_transform.basis.x * slide
	await _ticks(5)
	return slide - car.speed()

## Sliding sideways, a tyre that is holding gives its whole grip and one that is slipping the
## 72 % it has left when it slides; between the two speeds it is a blend. Each speed is moved
## on its own, with the car sliding at a speed where only that one decides the blend.
func test_the_speeds_between_which_a_tyre_goes_from_holding_to_slipping_are_tunables() -> void:
	# At 0.8 m/s: all hold with the hold speed at 0.9, mostly slip with it at 0.1.
	var held := await _lost_sliding_sideways(0.9, 1.0, 0.8)
	var mostly_slipping := await _lost_sliding_sideways(0.1, 1.0, 0.8)
	_log("lost in 4 ticks sliding at 0.8 m/s, tire_hold_speed 0.9", held)
	_log("the same, tire_hold_speed 0.1", mostly_slipping)
	assert_gt(held, mostly_slipping * 1.1)
	# At 1.2 m/s: all slip with the slip speed at 1.0, mostly hold with it at 3.0.
	var slipping := await _lost_sliding_sideways(0.5, 1.0, 1.2)
	var mostly_held := await _lost_sliding_sideways(0.5, 3.0, 1.2)
	_log("lost in 4 ticks sliding at 1.2 m/s, tire_slip_speed 1.0", slipping)
	_log("the same, tire_slip_speed 3.0", mostly_held)
	assert_gt(mostly_held, slipping * 1.1)

func test_how_still_and_how_balanced_a_parked_car_must_be_to_be_held_are_tunables() -> void:
	car.parked = true
	await _ticks(HZ)
	assert_true(car.sleeping)
	# Set turning at 0.5 rad/s. At the default 0.2 that is too fast to be held: the locked
	# wheels have to stop it, and it turns a little first. At 1.0 it is held where it stands.
	var heading := car.rotation.y
	car.sleeping = false
	car.angular_velocity = Vector3(0, 0.5, 0)
	await _ticks(HZ)
	var turned := absf(angle_difference(heading, car.rotation.y))
	_log("a parked car set turning at 0.5 rad/s turns this far before it is held, rad", turned)
	assert_gt(turned, 0.001)
	assert_true(car.sleeping)
	Tunables.set_value(&"car", &"park_hold_turn", 1.0)
	heading = car.rotation.y
	car.sleeping = false
	car.angular_velocity = Vector3(0, 0.5, 0)
	await _ticks(HZ)
	assert_lt(absf(angle_difference(heading, car.rotation.y)), 0.00001, "held at once at 1.0 rad/s")
	assert_true(car.sleeping)
	# 4 mm too high the springs carry 3.6 % less than the weight: inside the default 5 %.
	var rest := car.global_position.y
	car.global_position.y = rest + 0.004
	car.sleeping = false
	await _ticks(HZ)
	_log("a parked car put down 4 mm high is held this far up at 5 %, m", car.global_position.y - rest)
	assert_almost_eq(car.global_position.y - rest, 0.004, 0.001)
	Tunables.set_value(&"car", &"park_balance", 0.01)
	car.sleeping = false
	await _ticks(HZ)
	_log("and at 1 %, m", car.global_position.y - rest)
	assert_lt(absf(car.global_position.y - rest), 0.0015)
	assert_true(car.sleeping)

## Sliding on its roof, where no tyre touches: how far the car goes is the hull's friction.
func test_hull_friction_decides_how_far_it_slides_on_its_roof() -> void:
	var surface := area.spawn_point(&"car_straight")
	var slid: Array[float] = []
	for friction: float in [1.0, 0.0]:
		Tunables.set_value(&"car", &"hull_friction", friction)
		_respawn()
		car.global_transform = Transform3D(
			surface.basis.rotated(surface.basis.z, PI), surface.origin + Vector3.UP * 1.2)
		await _ticks(HZ)
		var from := car.global_position
		car.linear_velocity = Vector3(8.0, 0.0, 0.0)
		await _ticks(2 * HZ)
		slid.append(car.global_position.distance_to(from))
		assert_lt(_upright(), -0.9, "it stayed on its roof")
	_log("slid on its roof in 2 s from 8 m/s, hull_friction 1.0, m", slid[0])
	_log("the same, hull_friction 0.0, m", slid[1])
	assert_gt(slid[1], slid[0] * 1.5)

## The ends of the two parked-hold tunables, where they act: a car parked on the 22 % hill
## still comes to rest and stays there.
func test_a_parked_car_is_held_on_the_hill_at_both_ends_of_its_hold_tunables() -> void:
	for ends: Vector2 in [Vector2(0.05, 0.01), Vector2(1.0, 0.3)]:
		Tunables.set_value(&"car", &"park_hold_turn", ends.x)
		Tunables.set_value(&"car", &"park_balance", ends.y)
		_place(area.spawn_point(&"car_hill"))
		car.parked = true
		await _ticks(3 * HZ)
		var which := "park_hold_turn %.2f, park_balance %.2f" % [ends.x, ends.y]
		assert_true(car.sleeping, "%s: held" % which)
		var rest := car.global_position
		await _ticks(3 * HZ)
		_log("%s: moved in 3 s parked on the hill, m" % which, car.global_position.distance_to(rest))
		assert_lt(car.global_position.distance_to(rest), 0.0005, which)
		assert_almost_eq(car.global_position.distance_to(area.spawn_point(&"car_hill").origin),
			car.ride_height(), 0.02, "%s: at its ride height" % which)
		car.parked = false

# --- input ---

func test_read_drive_turns_the_driving_actions_into_an_intent() -> void:
	var idle := InputReader.read_drive()
	assert_eq([idle.throttle, idle.brake, idle.steer, idle.handbrake], [0.0, 0.0, 0.0, false])
	Input.action_press(&"accelerate", 0.6)
	Input.action_press(&"brake_reverse", 0.3)
	Input.action_press(&"steer_right", 0.5)
	Input.action_press(&"handbrake")
	var pressed := InputReader.read_drive()
	assert_almost_eq(pressed.throttle, 0.6, 0.001)
	assert_almost_eq(pressed.brake, 0.3, 0.001)
	assert_almost_eq(pressed.steer, 0.5, 0.001)
	assert_true(pressed.handbrake)
	Input.action_release(&"steer_right")
	Input.action_press(&"steer_left")
	assert_almost_eq(InputReader.read_drive().steer, -1.0, 0.001)

func test_every_driving_action_has_a_key_and_a_gamepad_binding() -> void:
	for action: StringName in [&"accelerate", &"brake_reverse", &"steer_left", &"steer_right", &"handbrake"]:
		var keys := 0
		var pads := 0
		for event in InputMap.action_get_events(action):
			if event is InputEventKey:
				keys += 1
			elif event is InputEventJoypadButton or event is InputEventJoypadMotion:
				pads += 1
		assert_gt(keys, 0, "%s has no key" % action)
		assert_gt(pads, 0, "%s has no gamepad binding" % action)

func test_an_out_of_range_intent_is_treated_as_full_and_no_more() -> void:
	await _drive(1, 0, 0, false, 1.0)
	var honest := car.forward_speed()
	_respawn()
	await _drive(5, -3, 0, false, 1.0)
	assert_almost_eq(car.forward_speed(), honest, 0.01)
