extends GutTest

func test_one_hundredth_of_a_degree_north_is_1111_95_m() -> void:
	var p := MapGeo.to_real(40.01, -80.0, 40.0, -80.0)
	assert_almost_eq(p, Vector2(0.0, -1111.95), Vector2(0.01, 0.01))

func test_one_hundredth_of_a_degree_east_at_40_north_is_851_80_m() -> void:
	var p := MapGeo.to_real(40.0, -79.99, 40.0, -80.0)
	assert_almost_eq(p, Vector2(851.80, 0.0), Vector2(0.01, 0.01))

func test_bearing_is_clockwise_from_north() -> void:
	assert_almost_eq(MapGeo.bearing_deg(Vector2(0, -1)), 0.0, 0.0001)
	assert_almost_eq(MapGeo.bearing_deg(Vector2(1, 0)), 90.0, 0.0001)
	assert_almost_eq(MapGeo.bearing_deg(Vector2(0, 1)), 180.0, 0.0001)
	assert_almost_eq(MapGeo.bearing_deg(Vector2(-1, 0)), 270.0, 0.0001)

func test_bearing_is_never_360() -> void:
	assert_lt(MapGeo.bearing_deg(Vector2(-1e-9, -1.0)), 360.0)

func test_length_of_a_bent_line() -> void:
	assert_almost_eq(MapGeo.polyline_length([Vector2(0, 0), Vector2(30, 40), Vector2(30, 50)]), 60.0, 0.0001)
	assert_eq(MapGeo.polyline_length([Vector2(3, 3)]), 0.0)

func test_resample_keeps_both_ends_and_the_spacing() -> void:
	var line := PackedVector2Array([Vector2(0, 0), Vector2(35, 0), Vector2(35, 30)])
	var r := MapGeo.resample(line, 10.0)
	assert_eq(r.size(), 8)
	assert_eq(r[0], line[0])
	assert_eq(r[7], line[2])
	assert_almost_eq(r[3], Vector2(30, 0), Vector2(0.001, 0.001))
	assert_almost_eq(r[4], Vector2(35, 5), Vector2(0.001, 0.001))    # 40 m along, round the bend
	assert_almost_eq(r[6], Vector2(35, 25), Vector2(0.001, 0.001))

func test_resample_does_not_double_the_last_point() -> void:
	assert_eq(MapGeo.resample([Vector2(0, 0), Vector2(30, 0)], 10.0).size(), 4)
	assert_eq(MapGeo.resample([Vector2(0, 0), Vector2(5, 0)], 10.0), PackedVector2Array([Vector2(0, 0), Vector2(5, 0)]))

func test_crossing_is_found_where_the_lines_cross() -> void:
	var at: Variant = MapGeo.segment_crossing(Vector2(0, 0), Vector2(10, 10), Vector2(0, 10), Vector2(10, 0))
	assert_almost_eq(at, Vector2(5, 5), Vector2(0.001, 0.001))
	assert_null(MapGeo.segment_crossing(Vector2(0, 0), Vector2(4, 4), Vector2(0, 10), Vector2(10, 0)))
	assert_null(MapGeo.segment_crossing(Vector2(0, 0), Vector2(10, 0), Vector2(0, 1), Vector2(10, 1)))

func test_crossing_ignores_a_shared_endpoint() -> void:
	assert_null(MapGeo.segment_crossing(Vector2(0, 0), Vector2(10, 0), Vector2(10, 0), Vector2(10, 10)))
	assert_null(MapGeo.segment_crossing(Vector2(0, 0), Vector2(10, 0), Vector2(5, 5), Vector2(0, 0)))

func test_an_end_that_touches_the_middle_of_the_other_line_is_a_crossing() -> void:
	var at: Variant = MapGeo.segment_crossing(Vector2(0, 0), Vector2(10, 0), Vector2(4, 0), Vector2(4, 10))
	assert_almost_eq(at, Vector2(4, 0), Vector2(0.001, 0.001))

func test_a_crossing_at_a_vertex_that_lies_on_the_other_line_is_never_lost() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4
	var lost := 0
	for i in 20000:
		var a := Vector2(rng.randf_range(-5000, 5000), rng.randf_range(-5000, 5000))
		var along := Vector2.from_angle(rng.randf_range(0, TAU)) * rng.randf_range(50, 1500)
		var vertex := a + along * rng.randf_range(0.1, 0.9)
		var side := along.orthogonal().normalized()
		var before := vertex + side * rng.randf_range(20, 800) + along * rng.randf_range(-0.5, 0.5)
		var after := vertex - side * rng.randf_range(20, 800) + along * rng.randf_range(-0.5, 0.5)
		var first: Variant = MapGeo.segment_crossing(a, a + along, before, vertex)
		var second: Variant = MapGeo.segment_crossing(a, a + along, vertex, after)
		if first == null and second == null:
			lost += 1
		for at: Variant in [first, second]:
			if at != null and vertex.distance_to(at) > 0.02:
				fail_test("found at %s, not at %s" % [at, vertex])
	assert_eq(lost, 0)

func test_a_line_that_stops_short_of_the_other_does_not_cross_it() -> void:
	assert_null(MapGeo.segment_crossing(Vector2(0, 0), Vector2(1000, 0), Vector2(400, 0.01), Vector2(400, 90)))
	assert_not_null(MapGeo.segment_crossing(Vector2(0, 0), Vector2(1000, 0), Vector2(400, 0.0005), Vector2(400, 90)))

func test_a_ring_kept_for_many_questions_answers_as_point_in_polygon_does() -> void:
	# A wobbly ring of 400 points, 2 km across, asked at 4000 places in and around it: the same answer each time.
	var ring := PackedVector2Array()
	for i in 400:
		var turn := TAU * i / 400.0
		ring.append(Vector2.from_angle(turn) * (700.0 + 250.0 * sin(turn * 7.0) + 60.0 * sin(turn * 41.0)))
	for closed: bool in [false, true]:
		if closed:
			ring.append(ring[0])
		var kept := MapGeo.Ring.new(ring)
		var differ := 0
		var inside := 0
		for n in 4000:
			var p := Vector2(fmod(n * 617.31, 2400.0) - 1200.0, fmod(n * 389.17, 2400.0) - 1200.0)
			inside += 1 if kept.has(p) else 0
			differ += 1 if kept.has(p) != MapGeo.point_in_polygon(p, ring) else 0
		assert_eq(differ, 0, "the first point repeated last: %s" % closed)
		assert_between(inside, 1000, 3000, "some in, some out")
	assert_false(MapGeo.Ring.new(PackedVector2Array()).has(Vector2.ZERO), "an empty ring holds nothing")

func test_point_in_polygon_on_a_square_with_a_notch() -> void:
	# A 10 m square with a notch cut down from the middle of its top edge to (5, 5).
	var notched := PackedVector2Array([Vector2(0, 0), Vector2(4, 0), Vector2(5, 5), Vector2(6, 0),
		Vector2(10, 0), Vector2(10, 10), Vector2(0, 10)])
	assert_true(MapGeo.point_in_polygon(Vector2(2, 2), notched))
	assert_true(MapGeo.point_in_polygon(Vector2(8, 2), notched))
	assert_false(MapGeo.point_in_polygon(Vector2(5, 2), notched), "in the notch")
	assert_true(MapGeo.point_in_polygon(Vector2(2, 5), notched), "level with the tip of the notch")
	assert_false(MapGeo.point_in_polygon(Vector2(-1, 5), notched))
	assert_false(MapGeo.point_in_polygon(Vector2(-1, 10), notched))
	notched.append(notched[0])
	assert_true(MapGeo.point_in_polygon(Vector2(2, 2), notched), "the same with the first point repeated last")
	assert_false(MapGeo.point_in_polygon(Vector2(5, 2), notched))

func test_distance_to_a_line_is_to_its_nearest_part() -> void:
	var line := PackedVector2Array([Vector2(0, 0), Vector2(10, 0), Vector2(10, 10)])
	assert_almost_eq(MapGeo.distance_to_polyline(Vector2(5, -3), line), 3.0, 0.0001)
	assert_almost_eq(MapGeo.distance_to_polyline(Vector2(13, 14), line), 5.0, 0.0001)
	assert_almost_eq(MapGeo.distance_to_polyline(Vector2(3, 4), [Vector2.ZERO]), 5.0, 0.0001)

func test_points_to_keep_leaves_out_what_is_within_the_slack() -> void:
	var bent := PackedVector2Array([Vector2(0, 0), Vector2(5, 0.9), Vector2(10, 0), Vector2(10, 5), Vector2(10, 10)])
	assert_eq(MapGeo.points_to_keep(bent, 1.0), PackedInt32Array([0, 2, 4]))
	assert_eq(MapGeo.points_to_keep(bent, 0.8), PackedInt32Array([0, 1, 2, 4]))

func test_points_to_keep_of_a_ring_and_of_very_short_lines() -> void:
	var ring := PackedVector2Array([Vector2(0, 0), Vector2(10, 0), Vector2(10, 10), Vector2(0, 10), Vector2(0, 0)])
	assert_eq(MapGeo.points_to_keep(ring, 1.0), PackedInt32Array([0, 1, 2, 3, 4]))
	assert_eq(MapGeo.points_to_keep(PackedVector2Array([Vector2.ZERO]), 1.0), PackedInt32Array([0]))
	assert_eq(MapGeo.points_to_keep(PackedVector2Array(), 1.0), PackedInt32Array())
