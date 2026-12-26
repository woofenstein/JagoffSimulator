extends GutTest
## The arithmetic behind the Stage 2 record: what `Measure` derives and what it refuses.


func before_each() -> void:
	Tunables.reset_to_defaults()


func _measured() -> Dictionary:
	return {"run_speed": 5.0, "car_max_grade_climb_pct": 40, "player_max_grade_walk_pct": 35,
		"lane_clearance_m": {"2.7": 0.42, "3.0": 0.57, "3.3": 0.72, "3.6": 0.87}}


func test_proposals_follow_the_plans_rules() -> void:
	var proposed := Measure.street_proposals(_measured())
	assert_eq(proposed["lane_width_m"], 3.0, "the narrowest with 0.5 m to spare")
	assert_eq(proposed["sidewalk_width_m"], 1.8)
	assert_eq(proposed["block_length_on_foot_m"], 100.0)
	assert_eq(proposed["block_length_by_car_min_m"], 78.0)
	assert_eq(proposed["block_length_by_car_max_m"], 104.0)
	assert_eq(proposed["steepest_street_grade_pct"], 30.0, "5 points below the lower of the two")


func test_the_car_can_be_what_limits_the_grade() -> void:
	var measured := _measured()
	measured["car_max_grade_climb_pct"] = 25
	assert_eq(Measure.street_proposals(measured)["steepest_street_grade_pct"], 20.0)


func test_exactly_half_a_metre_is_enough() -> void:
	var measured := _measured()
	measured["lane_clearance_m"]["2.7"] = 0.5
	assert_eq(Measure.street_proposals(measured)["lane_width_m"], 2.7)


func test_no_lane_wide_enough_is_a_problem_and_not_a_number() -> void:
	var measured := _measured()
	for lane: String in measured["lane_clearance_m"]:
		measured["lane_clearance_m"][lane] = 0.1
	var proposed := Measure.street_proposals(measured)
	assert_true(is_nan(proposed["lane_width_m"]))
	assert_eq(Measure.problems(proposed, ["lane_width_m"]).size(), 1)


func test_the_steepest_passed_stops_at_the_first_failure() -> void:
	assert_eq(Measure.steepest_passed({10: true, 15: true, 20: false, 25: true}), 15)
	assert_eq(Measure.steepest_passed({10: false, 15: true}), 0)
	assert_eq(Measure.steepest_passed({15: true, 10: true}), 15, "in any order")


func test_problems_finds_what_is_missing_or_not_finite_at_any_depth() -> void:
	var good := {"a": 1.0, "b": 2, "c": {"d": 3.0}, "e": [1.0, 2.0], "f": true, "g": "text"}
	assert_eq(Measure.problems(good, ["a", "b", "c", "e"]), PackedStringArray())
	assert_eq(Measure.problems(good, ["a", "z"]), PackedStringArray(["z is missing"]))
	assert_eq(Measure.problems({"a": NAN}, ["a"]), PackedStringArray(["a is not a finite number"]))
	assert_eq(Measure.problems({"c": {"d": INF}}, ["c"]), PackedStringArray(["c.d is not a finite number"]))
	assert_eq(Measure.problems({"e": [0.0, NAN]}, []), PackedStringArray(["e.1 is not a finite number"]))
	assert_eq(Measure.problems({"a": null}, ["a"]), PackedStringArray(["a is not a finite number"]))
	assert_eq(Measure.problems({"a": "7"}, ["a"]), PackedStringArray(["a is not a finite number"]))


func test_a_required_number_that_is_not_above_zero_is_a_problem() -> void:
	assert_eq(Measure.problems({"speed": 0.0}, ["speed"]), PackedStringArray(["speed is not above zero"]))
	assert_eq(Measure.problems({"speed": 0.00006}, ["speed"]), PackedStringArray(["speed is not above zero"]))
	assert_eq(Measure.problems({"slip": 0.0}, []), PackedStringArray(), "others may be zero")


func test_every_key_the_plan_asks_for_is_required() -> void:
	for key: String in ["walk_speed", "run_speed", "car_top_speed", "car_0_to_60mph_s", "car_60mph_to_0_m",
			"car_max_grade_climb_pct", "car_max_grade_hold_pct", "player_max_grade_walk_pct",
			"bike_top_speed_flat", "car_width_m", "lane_clearance_m"]:
		assert_has(Measure.REQUIRED, key)


func test_frame_statistics() -> void:
	var ms := PackedFloat32Array()
	for i in 100:
		ms.append(100 - i)
	var stats := FrameProbe.stats(ms)
	assert_eq(stats["avg_ms"], 50.5)
	assert_eq(stats["p95_ms"], 95.0)
	assert_eq(stats["max_ms"], 100.0)
	assert_eq(stats["over_16_7_ms"], 84, "the frames too long for 60 a second")
	assert_eq(FrameProbe.worst(ms, 3), PackedInt32Array([0, 1, 2]))
	assert_eq(FrameProbe.stats(PackedFloat32Array())["avg_ms"], 0.0)
