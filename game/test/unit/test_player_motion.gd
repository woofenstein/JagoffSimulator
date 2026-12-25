extends GutTest

func test_accelerates_at_accel_until_target() -> void:
	var v := Vector3.ZERO
	for i in 60:   # 0.5 s at 120 Hz
		v = PlayerMotion.step_velocity(v, Vector3.FORWARD, 5.0, 9.0, 11.0, 1.0 / 120.0)
	assert_almost_eq(v.length(), 4.5, 0.05)
	for i in 120:
		v = PlayerMotion.step_velocity(v, Vector3.FORWARD, 5.0, 9.0, 11.0, 1.0 / 120.0)
	assert_almost_eq(v.length(), 5.0, 0.001)

func test_decelerates_to_rest_without_reversing() -> void:
	var v := Vector3(0, 0, -5.0)
	for i in 240:
		v = PlayerMotion.step_velocity(v, Vector3.ZERO, 5.0, 9.0, 11.0, 1.0 / 120.0)
	assert_eq(v, Vector3.ZERO)

func test_vertical_velocity_is_untouched() -> void:
	var v := PlayerMotion.step_velocity(Vector3(0, -3, 0), Vector3.FORWARD, 5.0, 9.0, 11.0, 0.1)
	assert_almost_eq(v.y, -3.0, 0.0001)

func test_heading_turns_the_short_way_at_limited_rate() -> void:
	var yaw := PlayerMotion.step_heading(deg_to_rad(170.0), deg_to_rad(-170.0), 220.0, 0.05)
	# 11 degrees, through 180: 181 degrees, which is the same heading as -179
	assert_lt(absf(angle_difference(yaw, deg_to_rad(-179.0))), 0.001)

func test_jump_velocity_reaches_height() -> void:
	var v0 := PlayerMotion.jump_velocity(0.55, 16.0)
	assert_almost_eq(v0 * v0 / (2.0 * 16.0), 0.55, 0.0001)

func test_drunk_sway_is_zero_when_sober_and_bounded_when_drunk() -> void:
	for i in 200:
		var t := i * 0.05
		assert_eq(DrunkSway.heading_offset_deg(t, 0.0, 28.0, 2.4), 0.0)
		assert_lte(absf(DrunkSway.heading_offset_deg(t, 1.0, 28.0, 2.4)), 28.0)
		assert_lte(absf(DrunkSway.heading_offset_deg(t, 0.5, 28.0, 2.4)), 14.0)
