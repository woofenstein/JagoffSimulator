extends GutTest

var area: TestArea

func before_each() -> void:
	Tunables.reset_to_defaults()
	area = TestArea.new()
	add_child_autofree(area)
	area.build()
	await wait_physics_frames(2)

func _ground_y(x: float, z: float) -> float:
	var q := PhysicsRayQueryParameters3D.create(Vector3(x, 200, z), Vector3(x, -50, z), Layers.WORLD)
	var hit := area.get_world_3d().direct_space_state.intersect_ray(q)
	assert_false(hit.is_empty(), "no ground at %s,%s" % [x, z])
	return hit.position.y

func test_hill_has_the_specified_grade() -> void:
	var y0 := _ground_y(0.0, -20.0)
	var y1 := _ground_y(0.0, -70.0)
	assert_almost_eq((y1 - y0) / 50.0, 0.22, 0.01)

func test_cross_street_and_straight_are_flat() -> void:
	assert_almost_eq(_ground_y(-60.0, 0.0), _ground_y(60.0, 0.0), 0.02)
	var s := area.spawn_point(&"straight_start").origin
	assert_almost_eq(_ground_y(s.x + 10.0, s.z), _ground_y(s.x + 900.0, s.z), 0.02)

func test_each_ramp_has_its_grade() -> void:
	for g in TestArea.RAMP_GRADES:
		var base := area.ramp_base(g)
		var up := -base.basis.z
		var a := base.origin + up * 5.0
		var b := base.origin + up * 25.0
		var rise := _ground_y(b.x, b.z) - _ground_y(a.x, a.z)
		var run := Vector2(b.x - a.x, b.z - a.z).length()
		assert_almost_eq(rise / run, g / 100.0, 0.01, "ramp %d" % g)

## A low ray from behind must meet the slanted back face, not slip under it into a slot.
func test_no_space_under_the_back_of_any_ramp() -> void:
	for g in TestArea.RAMP_GRADES:
		var base := area.ramp_base(g).origin
		var from := Vector3(base.x, 0.05, base.z - 50.0)
		var q := PhysicsRayQueryParameters3D.create(from, Vector3(base.x, 0.05, base.z), Layers.WORLD)
		var hit := area.get_world_3d().direct_space_state.intersect_ray(q)
		assert_false(hit.is_empty(), "ramp %d: nothing hit" % g)
		if not hit.is_empty():
			assert_gt(hit.normal.y, 0.0, "ramp %d: open space under the back at %s" % [g, hit.position])

func test_steps_climb_six_metres() -> void:
	assert_true(area.has_node("Steps"))
	var steps: Node3D = area.get_node("Steps")
	assert_almost_eq(steps.get_meta("rise_m"), 6.0, 0.01)
	var foot: Vector3 = steps.get_meta("foot")
	assert_almost_eq(_ground_y(foot.x, foot.z), foot.y, 0.03, "foot stands on the ground")
	var top_z := foot.z - TestArea.STEPS_FOOT_GAP - TestArea.STEPS_RUN - TestArea.STEPS_LANDING * 0.5
	assert_almost_eq(_ground_y(foot.x, top_z), foot.y + 6.0, 0.03, "top landing")
	# Back stop, so a character running straight up does not walk off the landing.
	var from := Vector3(foot.x, 6.5, top_z)
	var q := PhysicsRayQueryParameters3D.create(from, from + Vector3(0, 0, -2), Layers.WORLD)
	assert_false(area.get_world_3d().direct_space_state.intersect_ray(q).is_empty())

func test_prop_counts() -> void:
	assert_eq(get_tree().get_nodes_in_group("prop_cone").size(), 8)
	assert_eq(get_tree().get_nodes_in_group("prop_trash_can").size(), 6)
	assert_eq(get_tree().get_nodes_in_group("prop_chair").size(), 3)
	assert_eq(get_tree().get_nodes_in_group("hittable").size(), 17)

func test_props_rest_and_react() -> void:
	var cone: LooseProp = get_tree().get_first_node_in_group("prop_cone")
	await wait_physics_frames(240)
	assert_lt(cone.linear_velocity.length(), 0.05)
	cone.receive_hit(Vector3(20, 4, 0), cone.global_position, self)
	await wait_physics_frames(30)
	assert_gt(cone.linear_velocity.length(), 1.0)

func test_every_prop_settles_where_it_was_put() -> void:
	var props := get_tree().get_nodes_in_group("hittable")
	var starts: Array[Transform3D] = []
	for p: LooseProp in props:
		starts.append(p.global_transform)
	await wait_physics_frames(360)
	for i in props.size():
		var p: LooseProp = props[i]
		assert_lt(p.global_position.distance_to(starts[i].origin), 0.1, "%s moved" % p.name)
		assert_gt(p.global_basis.y.dot(starts[i].basis.y), 0.99, "%s fell over" % p.name)

func test_potholes_are_dips_of_the_listed_depth() -> void:
	assert_eq(TestArea.CROSS_POTHOLES.size(), 4)
	assert_eq(TestArea.HILL_POTHOLES.size(), 2)
	for h: Vector4 in TestArea.CROSS_POTHOLES:
		assert_between(h.z, 0.599, 1.201)
		assert_between(h.w, 0.079, 0.151)
		assert_almost_eq(_ground_y(h.x, h.y), _ground_y(h.x + 3.0, h.y) - h.w, 0.01)
	for h: Vector4 in TestArea.HILL_POTHOLES:
		var z := TestArea.HILL_START_Z - h.y * cos(atan(TestArea.HILL_GRADE))
		var smooth := _ground_y(0.0, z)
		assert_almost_eq(smooth - _ground_y(h.x, z), h.w, 0.02)

func test_top_landing_and_wall_heights() -> void:
	var angle := atan(TestArea.HILL_GRADE)
	var top_z := TestArea.HILL_START_Z - TestArea.HILL_LEN * cos(angle)
	var top_y := TestArea.CURB_H + TestArea.HILL_LEN * sin(angle)
	assert_almost_eq(_ground_y(0.0, top_z + 0.5), top_y - 0.5 * TestArea.HILL_GRADE, 0.02, "end of the slope")
	assert_almost_eq(_ground_y(0.0, top_z - 0.5), top_y, 0.02, "start of the landing")
	assert_almost_eq(_ground_y(0.0, top_z - TestArea.TOP_LANDING + 0.5), top_y, 0.02, "end of the landing")
	var west_wall_x := TestArea.STRAIGHT_X0 - TestArea.APRON - TestArea.WALL_T * 0.5
	assert_almost_eq(_ground_y(west_wall_x, 20.0), TestArea.WALL_H, 0.02, "wall top")

func test_car_spawns_sit_on_the_surface() -> void:
	for spawn: StringName in [&"player", &"car_hill", &"car_cross", &"car_straight", &"bike"]:
		var o := area.spawn_point(spawn).origin
		assert_almost_eq(_ground_y(o.x, o.z), o.y, 0.03, str(spawn))
	assert_gt((-area.spawn_point(&"car_hill").basis.z).y, 0.2, "car_hill faces uphill")
	assert_gt((-area.spawn_point(&"car_cross").basis.z).x, 0.99)
	assert_gt((-area.spawn_point(&"car_straight").basis.z).x, 0.99)

func test_navmesh_and_routes() -> void:
	assert_gt(area.nav_region.navigation_mesh.get_polygon_count(), 0)
	var routes := area.pedestrian_routes()
	assert_eq(routes.size(), 2)
	for r in routes:
		assert_gt(r.size(), 3)
	var p := area.nearest_safe_point(Vector3(0, -80, 0))
	assert_almost_eq(p.y, _ground_y(p.x, p.z), 0.3)

func test_navmesh_covers_hill_steps_and_straight() -> void:
	var surface := _ground_y(0, -70)
	var on_hill := area.nearest_safe_point(Vector3(0, surface + 2.0, -70))
	assert_almost_eq(on_hill.y, surface, 0.6)
	assert_lt(Vector2(on_hill.x, on_hill.z + 70.0).length(), 2.0)
	var far := area.nearest_safe_point(Vector3(1500, -20, 40))
	assert_lt(far.distance_to(Vector3(1500, 0, 40)), 1.0)
	var foot: Vector3 = area.get_node("Steps").get_meta("foot")
	var top := Vector3(foot.x, 6.0, foot.z - TestArea.STEPS_FOOT_GAP - TestArea.STEPS_RUN - 0.9)
	_assert_path(foot, top)

func test_nothing_walkable_inside_solids() -> void:
	# Under the hill, inside a house and under a ramp.
	for inside: Vector3 in [Vector3(0, 0, -80), Vector3(-9.7, 0, -48), Vector3(103, 0, -40)]:
		assert_gt(area.nearest_safe_point(inside).distance_to(inside), 1.0, str(inside))

func test_routes_lie_on_connected_navmesh() -> void:
	for route in area.pedestrian_routes():
		for i in route.size():
			var a := route[i]
			var b := route[(i + 1) % route.size()]
			assert_lt(area.nearest_safe_point(a).distance_to(a), 0.5, "waypoint %s" % a)
			assert_lt(a.distance_to(b), 16.0, "spacing at %s" % a)
			_assert_path(a, b)

func _assert_path(a: Vector3, b: Vector3) -> void:
	var path := NavigationServer3D.map_get_path(area.get_world_3d().navigation_map, a, b, true)
	assert_gt(path.size(), 1, "no path %s to %s" % [a, b])
	if path.size() > 1:
		assert_lt(path[path.size() - 1].distance_to(b), 0.6, "path stops short of %s" % b)

## Ramp-shaped collision must let a capsule with no step-up logic climb every curb.
func test_a_walking_capsule_climbs_curbs_and_steps() -> void:
	var apron := await _walk(Vector3(20, 0.05, 9), Vector3.FORWARD, 2.0)
	assert_almost_eq(apron.y, 0.3, 0.02, "onto the sidewalk's outer edge")
	var road := await _walk(Vector3(20, 0.16, 3), Vector3.BACK, 2.0)
	assert_almost_eq(road.y, 0.3, 0.02, "road curb")
	var steps := await _walk(area.get_node("Steps").get_meta("foot"), Vector3.FORWARD, 12.0)
	assert_almost_eq(steps.y, 6.0, 0.05, "up the steps, stopping on the landing")

## Walks a plain capsule at 1.5 m/s and returns where it ends up.
func _walk(start: Vector3, direction: Vector3, seconds: float) -> Vector3:
	var body := CharacterBody3D.new()
	var collision := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.32
	capsule.height = 1.8
	collision.shape = capsule
	collision.position.y = 0.9
	body.add_child(collision)
	body.collision_mask = Layers.WORLD
	body.floor_max_angle = deg_to_rad(46.0)
	body.floor_snap_length = 0.3
	area.add_child(body)
	body.global_position = start
	for i in int(seconds * 120):
		await wait_physics_frames(1)
		body.velocity = Vector3(direction.x * 1.5, body.velocity.y - 16.0 / 120.0, direction.z * 1.5)
		body.move_and_slide()
	var end := body.global_position
	body.free()
	return end

func test_area_is_walled_in() -> void:
	var s := area.spawn_point(&"straight_start").origin
	var q := PhysicsRayQueryParameters3D.create(Vector3(s.x + 100, 1.5, s.z), Vector3(s.x + 4000, 1.5, s.z), Layers.WORLD)
	assert_false(area.get_world_3d().direct_space_state.intersect_ray(q).is_empty())
	q = PhysicsRayQueryParameters3D.create(Vector3(0, 1.5, 20), Vector3(-4000, 1.5, 20), Layers.WORLD)
	assert_false(area.get_world_3d().direct_space_state.intersect_ray(q).is_empty())

func test_build_is_idempotent() -> void:
	var n := area.get_child_count()
	area.build()
	assert_eq(area.get_child_count(), n)

## The cuts in the mesh beside the hill and the ramps must not send a walker the long way round
## between two points of his route.
func test_no_leg_of_a_route_is_a_detour() -> void:
	var map := area.get_world_3d().navigation_map
	for route in area.pedestrian_routes():
		for i in route.size():
			var a := route[i]
			var b := route[(i + 1) % route.size()]
			var path := NavigationServer3D.map_get_path(map, a, b, true)
			var length := 0.0
			for j in range(1, path.size()):
				length += path[j - 1].distance_to(path[j])
			# On the mesh as it was before those cuts the longest was 0.62 m over the straight line.
			assert_lt(length, a.distance_to(b) + 2.0, "the way from %s to %s" % [a, b])
