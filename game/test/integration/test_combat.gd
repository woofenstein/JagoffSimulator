extends GutTest
## Shove, punch and kick, against people in every state and against props.

const TICK := 1.0 / 120.0
## Longer than any attack takes with the default tunables.
const WHOLE_ATTACK := 120
const KICK_KNOCKDOWN_CAP := 6.0 + 1.4 + 0.5

## The attacker, facing -Z, and his victim 1 m in front, on a wide flat floor with nothing else
## on it.
var a: CharacterBase
var v: CharacterBase
var plain_floor: StaticBody3D


func before_each() -> void:
	Tunables.reset_to_defaults()
	plain_floor = StaticBody3D.new()
	plain_floor.collision_layer = Layers.WORLD
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(200, 1, 200)
	shape.shape = box
	shape.position.y = -0.5
	plain_floor.add_child(shape)
	add_child_autofree(plain_floor)
	await _reset()


func after_all() -> void:
	Tunables.reset_to_defaults()


## A new attacker and a new victim, both standing. The old ones leave the scene but are freed
## only after the test: freeing several objects under `watch_signals()` in one test hung GUT.
func _reset(attacker: CharacterBase = null, a_at := Vector3.ZERO,
		v_at := Vector3(0, 0, -1.0)) -> void:
	for old: Variant in [a, v]:
		if is_instance_valid(old) and old.get_parent() == self:
			remove_child(old)
	a = attacker if attacker != null else CharacterBase.new()
	v = CharacterBase.new()
	_place(a, a_at)
	_place(v, v_at)
	await wait_physics_frames(5)
	watch_signals(a.attacker)


func _place(who: CharacterBase, at: Vector3) -> void:
	who.position = at
	add_child_autofree(who)


## Puts `v` and one more, side by side, both within reach and arc of a kick.
func _second_victim() -> CharacterBase:
	v.global_position = Vector3(-0.35, 0, -0.95)
	await wait_physics_frames(3)    # out of the way before the other arrives
	var w := CharacterBase.new()
	_place(w, Vector3(0.35, 0, -0.95))
	await wait_physics_frames(3)
	return w


func _prop(kind: StringName, at: Vector3) -> LooseProp:
	var prop := LooseProp.make(kind)
	prop.position = at + Vector3.UP * prop.half_height
	add_child_autofree(prop)
	return prop


## Waits for `who` to be in `state`; fails the test after `max_s`.
func _wait_for_state(who: CharacterBase, state: Knockdown.State, max_s: float) -> void:
	var ticks := 0
	while who.knockdown.state != state:
		if ticks * TICK > max_s:
			fail_test("not in state %d after %.2f s" % [state, max_s])
			return
		await get_tree().physics_frame
		ticks += 1


## Waits for `a` to reach `phase`; fails the test after 2 s.
func _wait_for_phase(phase: Attacker.Phase) -> void:
	var ticks := 0
	while a.attacker.phase != phase:
		if ticks * TICK > 2.0:
			fail_test("not in phase %d after 2 s" % phase)
			return
		await get_tree().physics_frame
		ticks += 1


## Puts `a` on the floor so that the hips of `v` are `ahead` metres in front of him.
func _stand_over(ahead: float) -> void:
	var hips := v.knockdown.hips_position()
	a.global_position = Vector3(hips.x, a.global_position.y, hips.z + ahead)


## Floors `v` with a direct hit and keeps him down long enough for a second blow.
func _floor_victim() -> void:
	Tunables.set_value(&"ragdoll", &"min_limp_time", 3.0)
	v.receive_hit(Vector3(0, 0, -400), v.global_position + Vector3.UP, self)
	await wait_physics_frames(200)
	assert_eq(v.knockdown.state, Knockdown.State.LIMP, "still down before the second blow")


## Metres the hips of `v` have gone from `from`, along the way `a` faces.
func _driven(from: Vector3) -> float:
	return (v.knockdown.hips_position() - from).dot(Vector3.FORWARD.rotated(Vector3.UP, a.facing_yaw))


# --- The plan's tests

func test_phases_follow_tunable_timings() -> void:
	assert_true(a.attacker.start(&"kick"))
	assert_eq(a.attacker.phase, Attacker.Phase.WINDUP)
	await wait_physics_frames(int(0.26 * 120) + 2)
	assert_eq(a.attacker.phase, Attacker.Phase.ACTIVE)
	await wait_physics_frames(int(0.10 * 120) + 2)
	assert_eq(a.attacker.phase, Attacker.Phase.RECOVERY)
	await wait_physics_frames(int(0.48 * 120) + 2)
	assert_eq(a.attacker.phase, Attacker.Phase.IDLE)

func test_cannot_start_while_busy() -> void:
	assert_true(a.attacker.start(&"punch"))
	assert_false(a.attacker.start(&"shove"))
	assert_eq(a.attacker.kind, &"punch")

func test_each_attack_delivers_its_impulse_and_direction() -> void:
	for spec: Array in [[&"shove", 380.0, 0.10], [&"punch", 260.0, 0.05], [&"kick", 460.0, 0.35]]:
		await _reset()
		a.attacker.start(spec[0])
		await wait_physics_frames(WHOLE_ATTACK)
		assert_signal_emit_count(a.attacker, "hit_landed", 1, str(spec[0]))
		var p: Array = get_signal_parameters(a.attacker, "hit_landed")
		assert_eq(p[0], v)
		var imp: Vector3 = p[1]
		assert_almost_eq(imp.length(), spec[1], 1.0, str(spec[0]))
		assert_almost_eq(imp.normalized().y, spec[2] / Vector2(1.0 - spec[2], spec[2]).length(), 0.02)
		assert_lt(imp.z, 0.0)

func test_shove_and_kick_knock_down_but_punch_staggers() -> void:
	for spec: Array in [[&"shove", true], [&"punch", false], [&"kick", true]]:
		await _reset()
		watch_signals(v)
		a.attacker.start(spec[0])
		await wait_physics_frames(60)
		assert_eq(v.knockdown.state == Knockdown.State.LIMP, spec[1], str(spec[0]))
		assert_signal_emit_count(v, "staggered", 0 if spec[1] else 1, str(spec[0]))

func test_misses_out_of_reach_and_out_of_arc() -> void:
	v.global_position = a.global_position + Vector3(0, 0, -3.0)
	a.attacker.start(&"punch")
	await wait_physics_frames(WHOLE_ATTACK)
	assert_signal_not_emitted(a.attacker, "hit_landed")
	v.global_position = a.global_position + Vector3(1.0, 0, 0.2)     # beside, behind the arc
	assert_true(a.attacker.start(&"punch"))
	await wait_physics_frames(WHOLE_ATTACK)
	assert_signal_not_emitted(a.attacker, "hit_landed")

func test_hits_props() -> void:
	v.queue_free()
	var can := _prop(&"trash_can", Vector3(0, 0, -1.0))
	a.attacker.start(&"kick")
	await wait_physics_frames(90)
	assert_gt(can.linear_velocity.length(), 2.0)
	assert_signal_emit_count(a.attacker, "hit_landed", 1)
	assert_eq(get_signal_parameters(a.attacker, "hit_landed")[0], can)

func test_cannot_attack_while_limp_and_limp_cancels_attack() -> void:
	a.attacker.start(&"kick")
	a.receive_hit(Vector3(600, 0, 0), a.global_position + Vector3.UP, self)
	assert_eq(a.attacker.phase, Attacker.Phase.IDLE)
	assert_false(a.attacker.start(&"punch"))


# --- Starting, timing and cancelling

func test_unknown_attack_does_not_start() -> void:
	assert_false(a.attacker.start(&""))
	assert_false(a.attacker.start(&"headbutt"))
	assert_eq(a.attacker.phase, Attacker.Phase.IDLE)

func test_a_blow_in_any_phase_cancels_the_attack() -> void:
	for phase: Attacker.Phase in [Attacker.Phase.WINDUP, Attacker.Phase.ACTIVE, Attacker.Phase.RECOVERY]:
		for impulse: float in [100.0, 600.0]:    # staggers, knocks down
			await _reset()
			a.attacker.start(&"kick")
			await _wait_for_phase(phase)
			a.receive_hit(Vector3(impulse, 0, 0), a.global_position + Vector3.UP, self)
			var what := "phase %d, %.0f N.s" % [phase, impulse]
			assert_eq(a.attacker.phase, Attacker.Phase.IDLE, what)
			assert_false(a.attacker.start(&"punch"), what)
			await wait_physics_frames(60)
			assert_signal_emit_count(a.attacker, "hit_landed",
				0 if phase == Attacker.Phase.WINDUP else 1, what)

func test_can_attack_again_after_a_stagger() -> void:
	a.attacker.start(&"punch")
	a.stagger(Vector3(100, 0, 0))
	await wait_physics_frames(int(0.6 * 120) + 5)
	assert_true(a.attacker.start(&"punch"))

func test_longer_windup_during_the_attack_takes_effect_and_he_is_hit_once() -> void:
	a.attacker.start(&"kick")
	await wait_physics_frames(12)
	Tunables.set_value(&"kick", &"windup", 0.6)
	await wait_physics_frames(36)    # 0.4 s in: past the old wind-up
	assert_eq(a.attacker.phase, Attacker.Phase.WINDUP)
	await _wait_for_phase(Attacker.Phase.ACTIVE)
	Tunables.set_value(&"kick", &"windup", 1.0)
	await wait_physics_frames(4)
	assert_eq(a.attacker.phase, Attacker.Phase.ACTIVE)
	await wait_physics_frames(WHOLE_ATTACK)
	assert_eq(a.attacker.phase, Attacker.Phase.IDLE)
	assert_signal_emit_count(a.attacker, "hit_landed", 1)

func test_shorter_windup_during_the_attack_does_not_eat_the_phases_after_it() -> void:
	Tunables.set_value(&"kick", &"windup", 1.0)
	a.attacker.start(&"kick")
	await wait_physics_frames(108)
	Tunables.set_value(&"kick", &"windup", 0.05)
	await wait_physics_frames(5)
	assert_eq(a.attacker.phase, Attacker.Phase.ACTIVE)
	await wait_physics_frames(int((0.10 + 0.48) * 120) - 15)
	assert_eq(a.attacker.phase, Attacker.Phase.RECOVERY)

func test_target_freed_during_the_windup_is_no_hit() -> void:
	a.attacker.start(&"kick")
	await wait_physics_frames(10)
	v.free()
	await wait_physics_frames(WHOLE_ATTACK)
	assert_signal_not_emitted(a.attacker, "hit_landed")
	assert_eq(a.attacker.phase, Attacker.Phase.IDLE)

func test_targets_freed_or_attacker_floored_by_the_first_hit_ends_it_there() -> void:
	for strike_back: bool in [false, true]:
		await _reset()
		var w := await _second_victim()
		a.attacker.hit_landed.connect(func(target: Node, _impulse: Vector3) -> void:
			if strike_back:
				a.receive_hit(Vector3(0, 0, 600), a.global_position + Vector3.UP, target)
			else:
				(w if target == v else v).free(), CONNECT_ONE_SHOT)
		a.attacker.start(&"kick")
		await wait_physics_frames(60)
		assert_signal_emit_count(a.attacker, "hit_landed", 1, "strike back: %s" % strike_back)

func test_impulse_scale_scales_the_blow() -> void:
	a.attacker.impulse_scale = 0.5
	a.attacker.start(&"kick")
	await wait_physics_frames(60)
	assert_almost_eq((get_signal_parameters(a.attacker, "hit_landed")[1] as Vector3).length(), 230.0, 1.0)
	assert_eq(v.knockdown.state, Knockdown.State.STANDING)


# --- Finding targets

func test_strikes_the_way_he_faces_not_the_way_the_node_points() -> void:
	a.facing_yaw = -PI / 2.0    # to the right: +X
	v.global_position = Vector3(1.0, 0, 0)
	await wait_physics_frames(2)
	a.attacker.start(&"shove")
	await wait_physics_frames(60)
	assert_signal_emit_count(a.attacker, "hit_landed", 1)
	assert_gt((get_signal_parameters(a.attacker, "hit_landed")[1] as Vector3).x, 300.0)

func test_within_reach_but_to_one_side_is_hit_only_by_a_wider_arc() -> void:
	for kind: StringName in Attacker.KINDS:
		for wide: bool in [false, true]:
			Tunables.reset_to_defaults()
			await _reset()
			v.global_position = Vector3(0.7, 0, -0.7)    # 45 degrees off
			await wait_physics_frames(2)
			if wide:
				Tunables.set_value(kind, &"arc", 100.0)
			a.attacker.start(kind)
			await wait_physics_frames(60)
			assert_signal_emit_count(a.attacker, "hit_landed", 1 if wide else 0, "%s, wide: %s" % [kind, wide])

func test_two_people_and_a_prop_in_the_arc_are_each_hit_once() -> void:
	var w := await _second_victim()
	var cone := _prop(&"cone", Vector3(0, 0, -0.55))
	await wait_physics_frames(3)
	var hit: Array[Node] = []
	a.attacker.hit_landed.connect(func(target: Node, _impulse: Vector3) -> void: hit.append(target))
	a.attacker.start(&"kick")
	await wait_physics_frames(60)
	assert_eq(hit.size(), 3)
	for target: Node in [v, w, cone]:
		assert_has(hit, target)

func test_someone_standing_in_the_same_spot_is_hit() -> void:
	v.part_from_those_he_overlaps()
	var rid := v.get_rid()    # moved out of the world, so the move does not bat `a` aside
	var space := PhysicsServer3D.body_get_space(rid)
	PhysicsServer3D.body_set_space(rid, RID())
	v.global_position = a.global_position
	v.force_update_transform()
	PhysicsServer3D.body_set_space(rid, space)
	v.part_from_those_he_overlaps()
	Tunables.set_value(&"kick", &"windup", 0.05)    # before they have slid apart
	a.attacker.start(&"kick")
	await wait_physics_frames(30)
	assert_signal_emit_count(a.attacker, "hit_landed", 1)
	assert_eq(get_signal_parameters(a.attacker, "hit_landed")[0], v)


## A thin wall of world geometry, 2 m high, turned `yaw` degrees about its middle.
func _wall(at: Vector3, yaw: float, width: float) -> StaticBody3D:
	var wall := StaticBody3D.new()
	wall.collision_layer = Layers.WORLD
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(width, 2.0, 0.04)
	shape.shape = box
	wall.add_child(shape)
	wall.position = at + Vector3.UP
	wall.rotation_degrees.y = yaw
	add_child_autofree(wall)
	return wall

func test_no_blow_lands_on_someone_through_a_wall() -> void:
	for kind: StringName in Attacker.KINDS:
		await _reset()
		watch_signals(v)
		_wall(Vector3(0, 0, -0.5), 0.0, 2.0)
		await wait_physics_frames(3)
		a.attacker.start(kind)
		await wait_physics_frames(60)
		assert_signal_not_emitted(a.attacker, "hit_landed", str(kind))
		assert_signal_not_emitted(v, "staggered", str(kind))
		assert_eq(v.knockdown.state, Knockdown.State.STANDING, str(kind))

func test_a_wall_beside_them_does_not_stop_the_blow() -> void:
	_wall(Vector3(0.4, 0, -0.5), 90.0, 2.0)    # along the way he faces, inside the sphere
	await wait_physics_frames(3)
	a.attacker.start(&"kick")
	await wait_physics_frames(60)
	assert_signal_emit_count(a.attacker, "hit_landed", 1)
	assert_eq(v.knockdown.state, Knockdown.State.LIMP)

func test_a_prop_behind_a_wall_is_not_hit() -> void:
	v.queue_free()
	var can := _prop(&"trash_can", Vector3(0, 0, -1.0))
	_wall(Vector3(0, 0, -0.5), 0.0, 2.0)
	await wait_physics_frames(3)
	var from := can.global_position
	a.attacker.start(&"kick")
	await wait_physics_frames(60)
	assert_signal_not_emitted(a.attacker, "hit_landed")
	assert_almost_eq(can.global_position, from, Vector3.ONE * 0.02)

func test_people_props_and_vehicles_in_between_do_not_stop_the_blow() -> void:
	v.global_position = Vector3(0, 0, -1.3)
	var chair := _prop(&"chair", Vector3(0, 0, -0.65))
	var vehicle := StaticBody3D.new()
	vehicle.collision_layer = Layers.VEHICLE
	vehicle.collision_mask = 0
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1.0, 2.0, 0.02)
	shape.shape = box
	vehicle.add_child(shape)
	vehicle.position = Vector3(0, 1, -0.38)
	add_child_autofree(vehicle)
	await wait_physics_frames(3)
	a.attacker.start(&"kick")
	await wait_physics_frames(60)
	assert_signal_emit_count(a.attacker, "hit_landed", 2)
	assert_eq(v.knockdown.state, Knockdown.State.LIMP)
	assert_gt(chair.linear_velocity.length(), 2.0)


# --- On a slope

func _area() -> TestArea:
	var area := TestArea.new()
	add_child_autofree(area)
	area.build()
	return area

## The three slopes of the test area, all rising towards -Z, by a point half-way up each:
## the hill road (22 %, 12.4 degrees), the steepest ramp (21.8) and the steps (29.7).
func _slopes(area: TestArea) -> Dictionary:
	var steps: Vector3 = area.get_node(^"Steps").get_meta("foot")
	return {
		"hill": Vector2(0, -40),
		"ramp": Vector2(area.ramp_base(40).origin.x, area.ramp_base(40).origin.z - 12.0),
		"steps": Vector2(steps.x, steps.z - 6.0),
	}

func _on_ground(x: float, z: float) -> Vector3:
	var hit := get_viewport().world_3d.direct_space_state.intersect_ray(
		PhysicsRayQueryParameters3D.create(Vector3(x, 60, z), Vector3(x, -5, z), Layers.WORLD))
	return hit["position"]

## A new attacker at `at`, facing a new victim `ahead` metres up or down the slope from him.
func _face_off(at: Vector2, ahead: float, uphill: bool) -> void:
	var way := -1.0 if uphill else 1.0
	await _reset(null, _on_ground(at.x, at.y), _on_ground(at.x, at.y + way * ahead))
	a.facing_yaw = 0.0 if uphill else PI

## Out to the distances the sphere reaches on the steepest of them: it is centred at the
## attacker's own height, so a slope takes it a little further from the target than the flat.
func test_attacks_land_up_and_down_every_slope() -> void:
	var slopes := _slopes(_area())
	await wait_physics_frames(2)
	for spec: Array in [
			[&"kick", 0.8, [0.7, 1.1, 1.5]], [&"kick", 0.4, [0.7, 1.1, 1.4]], [&"kick", 0.2, [0.7, 0.95, 1.2]],
			[&"punch", 1.55, [0.7, 0.95]], [&"shove", 1.2, [0.7, 1.1, 1.3]]]:
		Tunables.set_value(spec[0], &"height", spec[1])
		for slope: String in slopes:
			for uphill: bool in [true, false]:
				for ahead: float in spec[2]:
					await _face_off(slopes[slope], ahead, uphill)
					a.attacker.start(spec[0])
					await wait_physics_frames(40)
					var what := "%s at %.2f, %s, %s, %.2f m" % [
						spec[0], spec[1], slope, "up" if uphill else "down", ahead]
					assert_signal_emit_count(a.attacker, "hit_landed", 1, what)

func test_a_wall_on_a_slope_still_stops_the_blow() -> void:
	var slopes := _slopes(_area())
	await wait_physics_frames(2)
	for height: float in [0.8, 0.4]:
		Tunables.set_value(&"kick", &"height", height)
		for slope: String in slopes:
			for uphill: bool in [true, false]:
				var at: Vector2 = slopes[slope]
				await _face_off(at, 1.1, uphill)
				var wall := _wall(_on_ground(at.x, at.y + (-0.55 if uphill else 0.55)), 0.0, 1.5)
				await wait_physics_frames(3)
				a.attacker.start(&"kick")
				await wait_physics_frames(40)
				assert_signal_not_emitted(a.attacker, "hit_landed",
					"%.1f, %s, %s" % [height, slope, "up" if uphill else "down"])
				wall.free()

func test_a_low_kick_hits_props_up_and_down_the_hill_and_lying_on_the_flat() -> void:
	Tunables.set_value(&"kick", &"height", 0.2)
	var slopes := _slopes(_area())
	await wait_physics_frames(2)
	for uphill: bool in [true, false]:
		for kind: StringName in LooseProp.MASSES:
			var at: Vector2 = slopes["hill"]
			await _face_off(at, 3.0, uphill)
			var prop := _prop(kind, _on_ground(at.x, at.y + (-1.3 if uphill else 1.3)) + Vector3.UP * 0.05)
			await wait_physics_frames(3)
			a.attacker.start(&"kick")
			await wait_physics_frames(40)
			assert_signal_emit_count(a.attacker, "hit_landed", 1, "%s, uphill: %s" % [kind, uphill])
			prop.free()
	for kind: StringName in LooseProp.MASSES:
		await _reset(null, _on_ground(-60, 40), _on_ground(-60, 45))
		var prop := LooseProp.make(kind)
		prop.position = _on_ground(-60, 39) + Vector3.UP * 0.4
		prop.rotation_degrees.z = 90.0
		add_child_autofree(prop)
		await wait_physics_frames(90)    # it settles on its side
		a.attacker.start(&"kick")
		await wait_physics_frames(40)
		assert_signal_emit_count(a.attacker, "hit_landed", 1, "%s on its side" % kind)
		prop.free()


# --- How fast props leave

## A prop in front of `a`, hanging just off the floor: with nothing to push off from, it leaves
## with exactly what the blow gave it.
func _hanging_prop(kind: StringName) -> LooseProp:
	var prop := _prop(kind, Vector3(0, 0.15, -0.8))
	prop.gravity_scale = 0.0
	return prop

## Kicks `prop` and returns its speed on the first tick it moves.
func _kicked_speed(prop: LooseProp) -> float:
	assert_true(a.attacker.start(&"kick"))
	for i in 60:
		await get_tree().physics_frame
		if prop.linear_velocity.length() > 1.0:
			return prop.linear_velocity.length()
	fail_test("the kick did not move the prop")
	return 0.0

func test_a_kick_gives_every_prop_the_ruled_speed() -> void:
	v.queue_free()
	for kind: StringName in [&"cone", &"chair", &"trash_can"]:
		var prop := _hanging_prop(kind)
		await wait_physics_frames(3)
		assert_almost_eq(await _kicked_speed(prop), 460.0 / 80.0 * 2.5, 0.1, str(kind))
		prop.free()
		await wait_physics_frames(WHOLE_ATTACK)

## Standing on the ground it goes a little faster: the blow lands above its centre, so it tips
## and its lower edge pushes off from the floor (measured: cone and can 3 % more, chair 13 %).
func test_props_kicked_off_the_ground_stay_near_that_speed_and_in_the_area() -> void:
	plain_floor.free()    # it would hold up a prop that had left the area
	var area := _area()
	var start := area.spawn_point(&"straight_start").origin + Vector3(20, 0, 0)
	for kind: StringName in [&"cone", &"chair", &"trash_can"]:
		await _reset()
		v.free()
		a.global_position = start
		await wait_physics_frames(3)
		var prop := _prop(kind, start + Vector3(0, 0, -0.8))
		await wait_physics_frames(3)
		var speed := await _kicked_speed(prop)
		gut.p("%s left at %.2f m/s" % [kind, speed])
		var ruled := 460.0 / 80.0 * 2.5
		assert_between(speed, ruled * 0.95, ruled * 1.2, str(kind))
		await wait_physics_frames(360)
		var at := prop.global_position
		gut.p("%s is at %s" % [kind, at])
		assert_false(area.get_world_3d().direct_space_state.intersect_ray(
			PhysicsRayQueryParameters3D.create(at, at + Vector3.DOWN * 5.0, Layers.WORLD)).is_empty(),
			"%s has ground under it" % kind)
		assert_lt(at.distance_to(start), 40.0, str(kind))
		prop.free()

func test_prop_speed_scale_and_body_mass_apply_from_the_next_attack() -> void:
	v.queue_free()
	for spec: Array in [[1.0, 80.0, 5.75], [2.0, 80.0, 11.5], [2.0, 100.0, 9.2]]:
		Tunables.set_value(&"combat", &"prop_speed_scale", spec[0])
		Tunables.set_value(&"ragdoll", &"body_mass", spec[1])
		var chair := _hanging_prop(&"chair")
		await wait_physics_frames(3)
		assert_almost_eq(await _kicked_speed(chair), spec[2], 0.1, str(spec))
		assert_almost_eq((get_signal_parameters(a.attacker, "hit_landed")[1] as Vector3).length(), 460.0, 1.0)
		chair.free()
		await wait_physics_frames(WHOLE_ATTACK)

func test_a_heavy_prop_gets_the_plain_impulse() -> void:
	v.queue_free()
	var can := _hanging_prop(&"trash_can")
	can.mass = 60.0
	await wait_physics_frames(3)
	assert_almost_eq(await _kicked_speed(can), 460.0 / 60.0, 0.1)


# --- A man who is down

func test_kick_pushes_a_limp_man_again_and_he_still_stands_up() -> void:
	for ahead: float in [0.8, 0.0]:    # in front of him; right under him
		await _reset()
		await _floor_victim()
		_stand_over(ahead)
		var from := v.knockdown.hips_position()
		a.attacker.start(&"kick")
		await _wait_for_phase(Attacker.Phase.ACTIVE)
		assert_eq(v.knockdown.state, Knockdown.State.LIMP)
		await wait_physics_frames(60)
		assert_gt(_driven(from), 0.5, "%.1f m ahead" % ahead)
		assert_signal_emit_count(a.attacker, "hit_landed", 1)
		assert_eq(get_signal_parameters(a.attacker, "hit_landed")[0], v)
		await _wait_for_state(v, Knockdown.State.STANDING, KICK_KNOCKDOWN_CAP)

func test_kick_sends_a_rising_man_limp_again_and_he_still_stands_up() -> void:
	v.receive_hit(Vector3(0, 0, -400), v.global_position + Vector3.UP, self)
	await _wait_for_state(v, Knockdown.State.GETTING_UP, KICK_KNOCKDOWN_CAP)
	_stand_over(0.8)
	watch_signals(v.knockdown)
	a.attacker.start(&"kick")
	await wait_physics_frames(int(0.2 * 120))
	assert_eq(v.knockdown.state, Knockdown.State.GETTING_UP)
	var from := v.knockdown.hips_position()
	await wait_physics_frames(60)
	assert_eq(v.knockdown.state, Knockdown.State.LIMP)
	assert_signal_emit_count(v.knockdown, "went_limp", 1)
	assert_gt(_driven(from), 0.5)
	assert_signal_emit_count(a.attacker, "hit_landed", 1)
	await _wait_for_state(v, Knockdown.State.STANDING, KICK_KNOCKDOWN_CAP)

func test_weak_kick_on_a_rising_man_lands_but_he_goes_on_getting_up() -> void:
	v.receive_hit(Vector3(0, 0, -400), v.global_position + Vector3.UP, self)
	await _wait_for_state(v, Knockdown.State.GETTING_UP, KICK_KNOCKDOWN_CAP)
	_stand_over(0.8)
	watch_signals(v.knockdown)
	a.attacker.impulse_scale = 0.5
	a.attacker.start(&"kick")
	await wait_physics_frames(60)
	assert_signal_emit_count(a.attacker, "hit_landed", 1)
	assert_eq(v.knockdown.state, Knockdown.State.GETTING_UP)
	assert_signal_not_emitted(v.knockdown, "went_limp")

func test_a_rising_man_is_aimed_at_where_his_hips_are_not_where_he_will_stand() -> void:
	Tunables.set_value(&"kick", &"windup", 0.05)
	# Laid on his back a little above the floor, so he gets up with the clip, which stands him
	# to one side of where his hips lay.
	v.global_position.y = 0.3
	v.rig.play(&"lay", 0.0)
	await wait_physics_frames(3)
	v.knockdown.knock_down(Vector3.ZERO, v.global_position)
	await _wait_for_state(v, Knockdown.State.GETTING_UP, KICK_KNOCKDOWN_CAP)
	var hips := v.knockdown.hips_position()
	var aside := v.global_position - hips
	aside.y = 0.0
	gut.p("stand point %.3f m from his hips" % aside.length())
	assert_gt(aside.length(), 0.25, "he will stand to one side of his hips")
	var forward := aside.normalized().rotated(Vector3.UP, PI / 2.0)
	a.facing_yaw = atan2(-forward.x, -forward.z)
	a.global_position = Vector3(hips.x, a.global_position.y, hips.z) - forward * 0.4
	a.attacker.start(&"kick")
	await wait_physics_frames(20)
	assert_signal_emit_count(a.attacker, "hit_landed", 1)
	assert_eq(v.knockdown.state, Knockdown.State.LIMP)

func test_a_man_down_behind_him_is_not_kicked() -> void:
	await _floor_victim()
	_stand_over(-0.6)
	a.attacker.start(&"kick")
	await wait_physics_frames(WHOLE_ATTACK)
	assert_signal_not_emitted(a.attacker, "hit_landed")

func test_punch_passes_over_a_man_on_the_ground() -> void:
	await _floor_victim()
	_stand_over(0.6)
	a.attacker.start(&"punch")
	await wait_physics_frames(WHOLE_ATTACK)
	assert_signal_not_emitted(a.attacker, "hit_landed")

func test_weak_kick_on_a_limp_man_lands_but_does_not_move_him() -> void:
	await _floor_victim()
	_stand_over(0.8)
	var from := v.knockdown.hips_position()
	a.attacker.impulse_scale = 0.5    # 230 N.s, under the knockdown line
	a.attacker.start(&"kick")
	await wait_physics_frames(60)
	assert_signal_emit_count(a.attacker, "hit_landed", 1)
	assert_lt(v.knockdown.hips_position().distance_to(from), 0.1)


# --- The player

## A running player with nobody in the way.
func _run_player() -> Player:
	var player := Player.new()
	player.use_input = false
	await _reset(player)
	v.free()
	player.intent.move = Vector2(0, 1)
	player.intent.run = true
	await wait_physics_frames(150)
	return player

func test_no_faster_than_a_walk_until_the_recovery() -> void:
	var walk := Tunables.f(&"player", &"walk_speed")
	for kind: StringName in Attacker.KINDS:
		var player: Player = await _run_player()
		assert_gt(-player.velocity.z, 4.5, "running first")
		player.intent.attack = kind
		await get_tree().physics_frame    # that tick has yet to run
		await get_tree().physics_frame
		player.intent.attack = &""
		assert_eq(player.attacker.kind, kind)
		var last := player.global_position
		var fastest := 0.0
		var ticks := 0
		while player.attacker.phase in [Attacker.Phase.WINDUP, Attacker.Phase.ACTIVE] and ticks < 240:
			await get_tree().physics_frame
			var now := player.global_position
			fastest = maxf(fastest, Vector2(now.x - last.x, now.z - last.z).length() / TICK)
			last = now
			ticks += 1
		assert_between(fastest, walk * 0.9, walk * 1.02, str(kind))
		await wait_physics_frames(100)
		assert_gt(-player.velocity.z, 2.5, "picks up speed again after the %s" % kind)

func test_attack_in_the_air_plays_on_through_the_landing() -> void:
	var player := Player.new()
	player.use_input = false
	await _reset(player)
	player.intent.jump = true
	await wait_physics_frames(2)
	player.intent.jump = false
	await wait_physics_frames(45)
	assert_false(player.is_on_floor())
	assert_true(player.attacker.start(&"kick"))
	var ticks := 0
	while not player.is_on_floor() and ticks < 240:
		await get_tree().physics_frame
		ticks += 1
	await wait_physics_frames(2)
	assert_ne(player.attacker.phase, Attacker.Phase.IDLE, "landed before the kick was over")
	assert_eq(player.rig._action, &"kick")

func test_jump_during_an_attack_leaves_the_ground_but_not_the_attack() -> void:
	var player := Player.new()
	player.use_input = false
	await _reset(player)
	assert_true(player.attacker.start(&"kick"))
	await wait_physics_frames(5)
	player.intent.jump = true
	await wait_physics_frames(2)
	player.intent.jump = false
	await wait_physics_frames(10)
	assert_gt(player.global_position.y, 0.1)
	assert_eq(player.rig._action, &"kick")
	assert_eq(player.attacker.phase, Attacker.Phase.WINDUP)

func test_keys_mouse_and_gamepad_start_every_attack() -> void:
	await _reset(Player.new())    # reads real input
	v.free()
	var presses: Array = [
		[&"shove", _key(KEY_F)], [&"punch", _mouse(MOUSE_BUTTON_LEFT)],
		[&"kick", _mouse(MOUSE_BUTTON_RIGHT)], [&"shove", _pad(JOY_BUTTON_X)],
		[&"punch", _pad(JOY_BUTTON_RIGHT_SHOULDER)], [&"kick", _pad(JOY_BUTTON_B)]]
	for press: Array in presses:
		var event: InputEvent = press[1]
		event.pressed = true
		Input.parse_input_event(event)
		await wait_physics_frames(3)
		assert_eq(a.attacker.kind, press[0], event.as_text())
		assert_eq(a.attacker.phase, Attacker.Phase.WINDUP, event.as_text())
		await wait_physics_frames(WHOLE_ATTACK)
		assert_eq(a.attacker.phase, Attacker.Phase.IDLE, "holding %s attacks once" % event.as_text())
		event = event.duplicate()
		event.pressed = false
		Input.parse_input_event(event)
		await wait_physics_frames(2)

func _key(code: Key) -> InputEventKey:
	var event := InputEventKey.new()
	event.physical_keycode = code
	return event

func _mouse(button: MouseButton) -> InputEventMouseButton:
	var event := InputEventMouseButton.new()
	event.button_index = button
	return event

func _pad(button: JoyButton) -> InputEventJoypadButton:
	var event := InputEventJoypadButton.new()
	event.button_index = button
	return event
