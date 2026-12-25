extends GutTest

func before_each() -> void:
	Tunables.reset_to_defaults()

func test_suspension_force() -> void:
	assert_almost_eq(SuspensionMath.force(0.05, 0.0, 32000.0, 3200.0), 1600.0, 0.01)
	assert_almost_eq(SuspensionMath.force(0.05, 0.5, 32000.0, 3200.0), 3200.0, 0.01)
	assert_eq(SuspensionMath.force(0.01, -2.0, 32000.0, 3200.0), 0.0)     # never pulls down
	assert_eq(SuspensionMath.force(0.0, 0.0, 32000.0, 3200.0), 0.0)

func test_tire_lateral_curve() -> void:
	var peak := deg_to_rad(8.0)
	assert_almost_eq(TireMath.lateral(peak * 0.5, 4000.0, 1.0, peak, 0.72), -2000.0, 1.0)
	assert_almost_eq(TireMath.lateral(peak, 4000.0, 1.0, peak, 0.72), -4000.0, 1.0)
	assert_almost_eq(TireMath.lateral(peak * 3.0, 4000.0, 1.0, peak, 0.72), -2880.0, 1.0)
	assert_almost_eq(TireMath.lateral(peak * 9.0, 4000.0, 1.0, peak, 0.72), -2880.0, 1.0)
	assert_almost_eq(TireMath.lateral(-peak, 4000.0, 1.0, peak, 0.72), 4000.0, 1.0)
	assert_eq(TireMath.lateral(0.0, 4000.0, 1.0, peak, 0.72), 0.0)

func test_friction_circle() -> void:
	var f := TireMath.clamp_circle(3000.0, 4000.0, 2500.0)
	assert_almost_eq(f.length(), 2500.0, 0.01)
	assert_almost_eq(f.x / f.y, 0.75, 0.0001)
	assert_eq(TireMath.clamp_circle(300.0, 400.0, 2500.0), Vector2(300.0, 400.0))

func test_drivetrain_force_and_shifts() -> void:
	Tunables.reset_to_defaults()
	var d := Drivetrain.new()
	assert_eq(d.gear, 1)
	# first gear at low speed: 240 N.m * 3.06 * 3.4 / 0.32 m
	assert_almost_eq(d.drive_force(1.0, 3.0), 240.0 * 3.06 * 3.4 / 0.32, 5.0)
	assert_eq(d.drive_force(0.0, 3.0), 0.0)
	var speed := 0.0
	var gears := [1]
	while speed < 60.0:
		speed += 0.25
		d.update_gear(speed, false)
		if d.gear != gears[-1]: gears.append(d.gear)
	assert_eq(gears, [1, 2, 3, 4])
	assert_lte(d.rpm(60.0), 5800.0 * 1.05)
	d.update_gear(0.0, true)
	assert_eq(d.gear, -1)
	assert_lt(d.drive_force(1.0, 0.0), 0.0)

# --- beyond the brief's four ---

func test_tire_lateral_curve_between_the_peak_and_the_slide() -> void:
	var peak := deg_to_rad(8.0)
	# halfway from the peak (1.0) down to the slide (0.72)
	assert_almost_eq(TireMath.lateral(peak * 2.0, 4000.0, 1.0, peak, 0.72), -3440.0, 1.0)
	assert_almost_eq(TireMath.lateral(peak, 4000.0, 0.5, peak, 0.72), -2000.0, 1.0)
	assert_eq(TireMath.lateral(peak, 0.0, 1.0, peak, 0.72), 0.0)

func test_friction_circle_copes_with_nothing_to_give() -> void:
	assert_eq(TireMath.clamp_circle(300.0, 400.0, 0.0), Vector2.ZERO)
	assert_eq(TireMath.clamp_circle(0.0, 0.0, 2500.0), Vector2.ZERO)
	assert_eq(TireMath.clamp_circle(-3000.0, 0.0, 2500.0), Vector2(-2500.0, 0.0))

func test_slip_angle_is_defined_at_every_speed() -> void:
	assert_eq(TireMath.slip_angle(0.0, 0.0), 0.0)
	assert_almost_eq(TireMath.slip_angle(10.0, 10.0), PI / 4.0, 0.0001)
	assert_almost_eq(TireMath.slip_angle(-10.0, 10.0), PI / 4.0, 0.0001)   # reversing: same side
	assert_almost_eq(TireMath.slip_angle(0.0, -3.0), -PI / 2.0, 0.0001)    # sliding sideways

func test_hold_grips_like_a_spring_up_to_its_limit() -> void:
	var load_n := 4000.0
	var length := 0.01
	# A tyre wound up by the hold length pushes back with its whole load.
	assert_almost_eq(TireMath.hold(length * 0.25, 0.0, load_n, 4000.0, length), -1000.0, 0.01)
	assert_almost_eq(TireMath.hold(-length * 0.25, 0.0, load_n, 4000.0, length), 1000.0, 0.01)
	assert_almost_eq(TireMath.hold(length * 0.25, 0.0, load_n, 600.0, length), -600.0, 0.01)
	assert_almost_eq(TireMath.hold(0.0, 30.0, load_n, 600.0, length), -600.0, 0.01)   # sliding: opposes motion
	assert_almost_eq(TireMath.hold(0.0, -30.0, load_n, 600.0, length), 600.0, 0.01)
	assert_eq(TireMath.hold(0.0, 0.0, load_n, 600.0, length), 0.0)
	assert_eq(TireMath.hold(0.01, 5.0, 0.0, 600.0, length), 0.0)                      # a wheel in the air

func test_a_longer_hold_length_is_a_softer_spring() -> void:
	var load_n := 4000.0
	assert_almost_eq(TireMath.hold(0.002, 0.0, load_n, 4000.0, 0.01), -800.0, 0.01)
	assert_almost_eq(TireMath.hold(0.002, 0.0, load_n, 4000.0, 0.04), -200.0, 0.01)
	# Damping stays critical for the mass the tyre carries: 2 / sqrt(length * g).
	assert_almost_eq(TireMath.hold_damping(0.01), 2.0 / sqrt(0.01 * 9.81), 0.0001)
	assert_almost_eq(TireMath.hold(0.0, 0.01, load_n, 4000.0, 0.04), -load_n * 0.01 * 2.0 / sqrt(0.04 * 9.81), 0.01)
	assert_almost_eq(TireMath.hold_offset(0.0, 30.0, 1.0 / 120.0, load_n, 600.0, 0.04), 0.04 * 600.0 / load_n, 0.000001)

func test_hold_offset_follows_the_wheel_and_stops_at_the_limit() -> void:
	var load_n := 4000.0
	var length := 0.01
	assert_almost_eq(TireMath.hold_offset(0.0, 0.12, 1.0 / 120.0, load_n, 4000.0, length), 0.001, 0.000001)
	# With 600 N to give, the tyre winds up 600 / 4000 of the hold length and then slips.
	var limit := length * 600.0 / load_n
	assert_almost_eq(TireMath.hold_offset(0.0, 30.0, 1.0 / 120.0, load_n, 600.0, length), limit, 0.000001)
	assert_almost_eq(TireMath.hold_offset(0.0, -30.0, 1.0 / 120.0, load_n, 600.0, length), -limit, 0.000001)
	assert_eq(TireMath.hold_offset(0.003, 1.0, 1.0 / 120.0, 0.0, 600.0, length), 0.0)

func test_a_held_mass_on_a_slope_stops_and_stays() -> void:
	# A quarter of the car on a 22 % grade, rolling back at 0.5 m/s with the brake on.
	var mass := 362.5
	var load_n := mass * 9.81
	var pull := -load_n * 0.215
	var x := 0.0
	var v := -0.5
	var offset := 0.0
	var dt := 1.0 / 120.0
	for i in 600:
		offset = TireMath.hold_offset(offset, v, dt, load_n, 3000.0, 0.01)
		v += (pull + TireMath.hold(offset, v, load_n, 3000.0, 0.01)) / mass * dt
		x += v * dt
	var rest := x
	for i in 1200:
		offset = TireMath.hold_offset(offset, v, dt, load_n, 3000.0, 0.01)
		v += (pull + TireMath.hold(offset, v, load_n, 3000.0, 0.01)) / mass * dt
		x += v * dt
	assert_almost_eq(x, rest, 0.0005, "it creeps")
	assert_lt(absf(v), 0.0005)

func test_engine_torque_curve() -> void:
	var d := Drivetrain.new()
	assert_almost_eq(d.torque(800.0), 240.0, 0.01)
	assert_almost_eq(d.torque(5800.0 * 0.75), 240.0, 0.01)
	assert_almost_eq(d.torque(5800.0 * 0.875), 240.0 * 0.8, 0.01)   # halfway down to 60 %
	assert_almost_eq(d.torque(5800.0), 240.0 * 0.6, 0.01)
	assert_eq(d.torque(5801.0), 0.0)

func test_rpm_idles_when_the_wheels_are_slow_or_turning_the_wrong_way() -> void:
	var d := Drivetrain.new()
	assert_eq(d.rpm(0.0), 800.0)
	assert_eq(d.rpm(-5.0), 800.0)                    # rolling back in a forward gear
	# 10 m/s in first: 10 / 0.32 rad/s * 3.06 * 3.4, in rpm
	assert_almost_eq(d.rpm(10.0), 10.0 / 0.32 * 3.06 * 3.4 * 60.0 / TAU, 0.5)
	d.update_gear(0.0, true)
	assert_almost_eq(d.rpm(-10.0), 10.0 / 0.32 * 2.9 * 3.4 * 60.0 / TAU, 0.5)
	assert_eq(d.rpm(10.0), 800.0)

func test_drive_force_follows_the_tunables() -> void:
	var d := Drivetrain.new()
	Tunables.set_value(&"car", &"engine_peak_torque", 120.0)
	assert_almost_eq(d.drive_force(1.0, 3.0), 120.0 * 3.06 * 3.4 / 0.32, 5.0)
	assert_almost_eq(d.drive_force(0.5, 3.0), 60.0 * 3.06 * 3.4 / 0.32, 5.0)
	Tunables.set_value(&"car", &"wheel_radius", 0.4)
	assert_almost_eq(d.drive_force(1.0, 3.0), 120.0 * 3.06 * 3.4 / 0.4, 5.0)

func test_shifts_down_as_it_slows_and_leaves_reverse() -> void:
	var d := Drivetrain.new()
	var speed := 0.0
	while speed < 60.0:
		speed += 0.25
		d.update_gear(speed, false)
	var gears := [4]
	while speed > 0.0:
		speed -= 0.25
		d.update_gear(speed, false)
		if d.gear != gears[-1]: gears.append(d.gear)
	assert_eq(gears, [4, 3, 2, 1])
	d.update_gear(0.0, true)
	d.update_gear(-2.0, true)
	assert_eq(d.gear, -1)
	d.update_gear(-0.5, false)
	assert_eq(d.gear, 1)

func test_gears_do_not_hunt_when_the_shift_points_cross() -> void:
	Tunables.set_value(&"car", &"shift_up_rpm", 3000.0)
	Tunables.set_value(&"car", &"shift_down_rpm", 3500.0)
	var d := Drivetrain.new()
	var changes := 0
	var last := d.gear
	for i in 240:
		d.update_gear(12.0, false)
		if d.gear != last:
			changes += 1
			last = d.gear
	assert_lte(changes, 3, "it settles on a gear instead of changing every tick")

func test_shifts_up_before_the_redline_even_if_told_to_wait_longer() -> void:
	Tunables.set_value(&"car", &"shift_up_rpm", 7000.0)   # past the 5800 redline
	var d := Drivetrain.new()
	d.update_gear(25.0, false)                              # 7900 rpm in first
	assert_gt(d.gear, 1)
	assert_gt(d.drive_force(1.0, 25.0), 0.0)

func test_drive_intent_starts_empty() -> void:
	var intent := DriveIntent.new()
	assert_eq(intent.throttle, 0.0)
	assert_eq(intent.brake, 0.0)
	assert_eq(intent.steer, 0.0)
	assert_false(intent.handbrake)
