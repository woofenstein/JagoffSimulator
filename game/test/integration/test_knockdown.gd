extends GutTest

const TICK := 1.0 / 120.0

var area: TestArea
var ch: CharacterBase
## Which joint `_watch_get_up` saw sink furthest, and when.
var _sank := ""
## The same for the toes, which are measured apart (see `_watch_get_up`).
var _toe_sank := 0.0
## Which joint `_watch_get_up` saw move furthest in one tick, and when.
var _popped := ""
## Where `_watch_get_up` saw his head, hips and feet (midway between the two) on the last limp
## frame: how he really lay, after settling.
var _lay_head := Vector3.ZERO
var _lay_hips := Vector3.ZERO
var _lay_feet := Vector3.ZERO
## And his two hands.
var _lay_hands: Array[Vector3] = []

func before_each() -> void:
	Tunables.reset_to_defaults()
	area = TestArea.new()
	add_child_autofree(area)
	area.build()
	ch = await _spawn(CharacterBase.new(), area.spawn_point(&"player").origin)

## Adds `who` to the area standing at `at`, and waits until it is on the floor.
func _spawn(who: CharacterBase, at: Vector3) -> CharacterBase:
	area.add_child(who)
	who.global_position = at
	await wait_physics_frames(5)
	return who

## Waits until `ch` is standing again. Returns the seconds waited; fails the test on timeout.
func _wait_for_standing(max_s: float, who: CharacterBase = ch) -> float:
	var ticks := 0
	while who.knockdown.state != Knockdown.State.STANDING:
		if ticks * TICK > max_s:
			fail_test("still not standing after %.2f s" % max_s)
			break
		await get_tree().physics_frame
		ticks += 1
	return ticks * TICK

func _ground_y(x: float, z: float) -> float:
	var ray := PhysicsRayQueryParameters3D.create(
		Vector3(x, 60, z), Vector3(x, -10, z), Layers.WORLD)
	var hit := area.get_world_3d().direct_space_state.intersect_ray(ray)
	assert_false(hit.is_empty(), "no ground at %.1f, %.1f" % [x, z])
	return hit.get("position", Vector3.ZERO).y

func _static_box(size: Vector3, layer: int = Layers.WORLD) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = layer
	body.collision_mask = 0
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	area.add_child(body)
	return body

## True if the standing capsule of `who` touches `other`.
func _capsule_overlaps(who: CharacterBase, other: CollisionObject3D) -> bool:
	var capsule: CollisionShape3D = who.get_node("Capsule")
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = capsule.shape
	query.transform = capsule.global_transform
	query.collision_mask = other.collision_layer
	for hit in area.get_world_3d().direct_space_state.intersect_shape(query):
		if hit["collider"] == other:
			return true
	return false


func test_ragdoll_has_twelve_bodies_with_total_mass() -> void:
	var bones := ch.rig.find_children("*", "PhysicalBone3D", true, false)
	assert_eq(bones.size(), 12)
	var m := 0.0
	for b in bones: m += b.mass
	assert_almost_eq(m, 80.0, 1.5)

func test_strong_hit_goes_limp_then_stands_within_cap() -> void:
	watch_signals(ch.knockdown)
	ch.receive_hit(Vector3(460, 0, 0), ch.global_position + Vector3.UP, self)
	assert_eq(ch.knockdown.state, Knockdown.State.LIMP)
	assert_signal_emitted(ch.knockdown, "went_limp")
	var waited := await _wait_for_standing(6.0 + 1.4 + 0.5)
	assert_gt(waited, 1.2)
	assert_signal_emitted(ch.knockdown, "got_up")
	assert_true(ch.is_controllable())

func test_weak_hit_only_staggers() -> void:
	ch.receive_hit(Vector3(260, 0, 0), ch.global_position + Vector3.UP, self)
	assert_eq(ch.knockdown.state, Knockdown.State.STANDING)
	assert_false(ch.is_controllable())

func test_impulse_moves_the_body() -> void:
	var start := ch.global_position
	ch.receive_hit(Vector3(900, 100, 0), start + Vector3.UP, self)
	await wait_physics_frames(120)
	assert_gt(ch.knockdown.hips_position().x - start.x, 0.8)

func test_stands_up_on_the_hill() -> void:
	ch.global_position = Vector3(0, _ground_y(0, -60) + 0.1, -60)
	ch.receive_hit(Vector3(0, 0, 600), ch.global_position + Vector3.UP, self)
	await _wait_for_standing(8.0)
	assert_almost_eq(ch.global_position.y, _ground_y(ch.global_position.x, ch.global_position.z), 0.25)

# Review Focus 3
func test_hit_again_while_limp_and_while_getting_up_still_stands() -> void:
	ch.receive_hit(Vector3(500, 0, 0), ch.global_position + Vector3.UP, self)
	await wait_physics_frames(60)
	ch.receive_hit(Vector3(0, 0, 500), ch.knockdown.hips_position(), self)
	assert_eq(ch.knockdown.state, Knockdown.State.LIMP)
	await _wait_for_state(Knockdown.State.GETTING_UP, 7.0)    # the plan's loop here had no limit
	ch.receive_hit(Vector3(-500, 0, 0), ch.knockdown.hips_position(), self)
	assert_eq(ch.knockdown.state, Knockdown.State.LIMP)
	await _wait_for_standing(8.0)

# Review Focus 2
func test_gets_up_beside_an_obstacle_not_inside_it() -> void:
	ch.receive_hit(Vector3(400, 0, 0), ch.global_position + Vector3.UP, self)
	await wait_physics_frames(180)
	var box := _static_box(Vector3(2.0, 1.2, 4.5))          # car-sized
	box.global_position = ch.knockdown.hips_position() + Vector3(0, 0.9, 0)
	await _wait_for_standing(8.0)
	assert_false(_capsule_overlaps(ch, box))
	assert_lt(ch.velocity.length(), 1.0)                    # not launched

# Review Focus 1
func test_out_of_bounds_returns_to_a_safe_point() -> void:
	ch.global_position = Vector3(5000, 10, 5000)            # no ground
	ch.receive_hit(Vector3(400, 0, 0), ch.global_position, self)
	await _wait_for_standing(8.0)
	var safe := area.nearest_safe_point(ch.global_position)
	assert_lt(ch.global_position.distance_to(safe), 1.0)

func test_never_stays_down_under_random_hits() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	for i in 20:
		var dir := Vector3(rng.randf_range(-1, 1), rng.randf_range(0, 0.6), rng.randf_range(-1, 1)).normalized()
		ch.receive_hit(dir * rng.randf_range(300, 1800), ch.global_position + Vector3.UP, self)
		await _wait_for_standing(8.0)
	assert_eq(ch.knockdown.state, Knockdown.State.STANDING)


# ---------------------------------------------------------------------------------------------
# Beyond the plan's nine: what else could strand him, pop, or let a downed player act.
# ---------------------------------------------------------------------------------------------

func _log(what: String, value: float) -> void:
	gut.p("%s: %.3f" % [what, value])

func _flat() -> Vector3:
	return area.spawn_point(&"straight_start").origin + Vector3(10, 0, 0)

func _hips_body(who: CharacterBase = ch) -> PhysicalBone3D:
	return who.rig.find_children("hips", "PhysicalBone3D", true, false)[0]

## Waits for the state to become `state`. Fails the test after `max_s`.
func _wait_for_state(state: Knockdown.State, max_s: float, who: CharacterBase = ch) -> void:
	var ticks := 0
	while who.knockdown.state != state:
		if ticks * TICK > max_s:
			fail_test("state %d not reached after %.2f s" % [state, max_s])
			break
		await get_tree().physics_frame
		ticks += 1

## For a wait loop with a body: true while `ticks` physics ticks are no more than `max_s`,
## then fails the test and returns false, so a character that never changes state cannot hang
## the run.
func _within(ticks: int, max_s: float) -> bool:
	if ticks * TICK > max_s:
		fail_test("still waiting after %.2f s" % max_s)
		return false
	return true

func _vehicle(mass: float) -> RigidBody3D:
	var car := RigidBody3D.new()
	car.mass = mass
	car.freeze = true
	car.add_to_group(&"vehicle")
	add_child_autofree(car)
	return car


## Fails unless every ragdoll body of `who` is on `layer` with `mask`, both as the node says
## and as the physics server has it.
func _assert_ragdoll_layers(who: CharacterBase, layer: int, mask: int, when: String) -> void:
	for bone: PhysicalBone3D in who.rig.find_children("*", "PhysicalBone3D", true, false):
		assert_eq(bone.collision_layer, layer, "%s: the node's layer, %s" % [when, bone.name])
		assert_eq(bone.collision_mask, mask, "%s: the node's mask, %s" % [when, bone.name])
		assert_eq(PhysicsServer3D.body_get_collision_layer(bone.get_rid()), layer,
			"%s: the layer in the physics world, %s" % [when, bone.name])
		assert_eq(PhysicsServer3D.body_get_collision_mask(bone.get_rid()), mask,
			"%s: the mask in the physics world, %s" % [when, bone.name])

func test_ragdoll_bodies_touch_nothing_unless_he_is_limp() -> void:
	var limp_mask := Layers.WORLD | Layers.VEHICLE | Layers.PROP | Layers.RAGDOLL
	_assert_ragdoll_layers(ch, 0, 0, "standing")
	ch.receive_hit(Vector3(460, 0, 0), ch.global_position + Vector3.UP, self)
	_assert_ragdoll_layers(ch, Layers.RAGDOLL, limp_mask, "limp")
	await _wait_for_state(Knockdown.State.GETTING_UP, 7.0)
	_assert_ragdoll_layers(ch, 0, 0, "getting up")
	await _wait_for_standing(2.0)
	_assert_ragdoll_layers(ch, 0, 0, "up again")

func test_ragdoll_bodies_stay_off_their_layers_when_he_leaves_and_re_enters_the_tree() -> void:
	var limp_mask := Layers.WORLD | Layers.VEHICLE | Layers.PROP | Layers.RAGDOLL
	# Standing: as when he is seated in a vehicle or a pedestrian is taken out and put back.
	area.remove_child(ch)
	area.add_child(ch)
	await wait_physics_frames(3)
	_assert_ragdoll_layers(ch, 0, 0, "standing, back in the tree")
	# After a knockdown, which is when the bodies used to keep their layers.
	ch.receive_hit(Vector3(460, 0, 0), ch.global_position + Vector3.UP, self)
	await _wait_for_standing(8.0)
	area.remove_child(ch)
	area.add_child(ch)
	await wait_physics_frames(3)
	_assert_ragdoll_layers(ch, 0, 0, "stood up, back in the tree")
	# Limp: he keeps colliding, and still gets up.
	ch.receive_hit(Vector3(460, 0, 0), ch.global_position + Vector3.UP, self)
	await wait_physics_frames(30)
	area.remove_child(ch)
	area.add_child(ch)
	await wait_physics_frames(3)
	assert_eq(ch.knockdown.state, Knockdown.State.LIMP)
	_assert_ragdoll_layers(ch, Layers.RAGDOLL, limp_mask, "limp, back in the tree")
	await _wait_for_standing(8.0)
	assert_true(ch.global_position.is_finite())
	_assert_ragdoll_layers(ch, 0, 0, "up after re-entering limp")

func test_hit_on_flat_ground_ends_by_coming_to_rest_not_by_the_cap() -> void:
	ch.receive_hit(Vector3(460, 0, 0), ch.global_position + Vector3.UP, self)
	var waited := await _wait_for_standing(8.0)
	_log("460 N.s on the flat: seconds down", waited)
	assert_lt(waited, Tunables.f(&"ragdoll", &"max_limp_time"))

func test_stands_up_where_he_came_to_rest() -> void:
	ch.global_position = Vector3(0, _ground_y(0, -60) + 0.1, -60)
	ch.receive_hit(Vector3(0, 0, 600), ch.global_position + Vector3.UP, self)
	var lay := Vector3.ZERO
	var ticks := 0
	while ch.knockdown.state == Knockdown.State.LIMP and _within(ticks, 7.0):
		lay = ch.knockdown.hips_position()
		await get_tree().physics_frame
		ticks += 1
	await _wait_for_standing(2.0)
	var stood := ch.global_position
	_log("hill: metres from where he lay to where he stood", Vector2(stood.x - lay.x, stood.z - lay.z).length())
	assert_lt(Vector2(stood.x - lay.x, stood.z - lay.z).length(), Knockdown.RING_MAX + 0.1)

func test_body_follows_the_hips_while_limp() -> void:
	ch.receive_hit(Vector3(900, 100, 0), ch.global_position + Vector3.UP, self)
	await wait_physics_frames(90)
	assert_eq(ch.knockdown.state, Knockdown.State.LIMP)
	assert_lt(ch.global_position.distance_to(ch.knockdown.hips_position()), 0.5)
	assert_true(ch.get_node("Capsule").disabled, "capsule off while limp")
	await _wait_for_standing(8.0)
	assert_false(ch.get_node("Capsule").disabled, "capsule back on")

func test_capped_impulse_cannot_throw_any_bone_faster_than_twice_the_body() -> void:
	ch.knockdown.knock_down(Vector3(1e9, 0, 0), ch.global_position + Vector3.UP * 1.6)
	await get_tree().physics_frame                       # bodies report their speed after a step
	await get_tree().physics_frame
	var limit := 2.0 * Tunables.f(&"ragdoll", &"max_impulse") / 79.0
	var momentum := Vector3.ZERO
	var fastest := 0.0
	for bone: PhysicalBone3D in ch.rig.find_children("*", "PhysicalBone3D", true, false):
		fastest = maxf(fastest, bone.linear_velocity.length())
		momentum += bone.linear_velocity * bone.mass
	_log("capped hit: fastest bone (m/s)", fastest)
	_log("capped hit: momentum along the hit (N.s)", momentum.x)
	assert_lt(fastest, limit)
	# All of the capped impulse and no more, less what a tick or two of the ground took.
	assert_almost_eq(momentum.x, Tunables.f(&"ragdoll", &"max_impulse"), 60.0)
	await _wait_for_standing(8.0)

func test_gets_up_beside_a_vehicle_not_inside_it() -> void:
	ch.receive_hit(Vector3(400, 0, 0), ch.global_position + Vector3.UP, self)
	await wait_physics_frames(180)
	assert_eq(ch.knockdown.state, Knockdown.State.LIMP, "still down when the car arrives")
	var car := _static_box(Vector3(2.0, 1.2, 4.5), Layers.VEHICLE)
	car.global_position = ch.knockdown.hips_position() + Vector3(0, 0.9, 0)
	await _wait_for_standing(8.0)
	assert_false(_capsule_overlaps(ch, car))
	assert_lt(Vector2(ch.global_position.x - car.global_position.x,
		ch.global_position.z - car.global_position.z).length(), Knockdown.RING_MAX + 0.1, "beside it")
	assert_lt(ch.velocity.length(), 1.0)

func test_knockdown_starts_exactly_at_the_knockdown_impulse() -> void:
	var line := Tunables.f(&"ragdoll", &"knockdown_impulse")
	ch.receive_hit(Vector3(line - 1.0, 0, 0), ch.global_position + Vector3.UP, self)
	assert_eq(ch.knockdown.state, Knockdown.State.STANDING)
	var other: CharacterBase = await _spawn(CharacterBase.new(), ch.global_position + Vector3(4, 0, 0))
	other.receive_hit(Vector3(line, 0, 0), other.global_position + Vector3.UP, self)
	assert_eq(other.knockdown.state, Knockdown.State.LIMP)
	await _wait_for_standing(8.0, other)

func test_vehicle_knocks_down_by_speed_alone() -> void:
	var car := _vehicle(1450.0)
	ch.receive_impact(Vector3(2.4, 0, 0), ch.global_position + Vector3.UP * 0.5, car)
	assert_eq(ch.knockdown.state, Knockdown.State.STANDING, "below vehicle_knockdown_speed")
	assert_false(ch.is_controllable(), "staggered instead")
	var other: CharacterBase = await _spawn(CharacterBase.new(), ch.global_position + Vector3(4, 0, 0))
	# 80 kg * 2.6 m/s * 0.6 = 125 N.s, well under knockdown_impulse: the speed decides.
	other.receive_impact(Vector3(2.6, 0, 0), other.global_position + Vector3.UP * 0.5, car)
	assert_eq(other.knockdown.state, Knockdown.State.LIMP, "at vehicle_knockdown_speed")
	await _wait_for_standing(8.0, other)

func test_other_impacts_follow_the_impulse_rule() -> void:
	var can := LooseProp.make(&"trash_can")
	add_child_autofree(can)
	can.global_position = Vector3(0, 50, 30)
	# 9 kg * 20 m/s * 0.6 = 108 N.s
	ch.receive_impact(Vector3(20, 0, 0), ch.global_position + Vector3.UP, can)
	assert_eq(ch.knockdown.state, Knockdown.State.STANDING)
	assert_false(ch.is_controllable())
	var slab := RigidBody3D.new()
	slab.mass = 500.0
	slab.freeze = true
	add_child_autofree(slab)
	var other: CharacterBase = await _spawn(CharacterBase.new(), ch.global_position + Vector3(4, 0, 0))
	# The lighter of the two masses counts: 80 kg * 6 m/s * 0.6 = 288 N.s, then 7 m/s = 336 N.s.
	other.receive_impact(Vector3(6, 0, 0), other.global_position + Vector3.UP, slab)
	assert_eq(other.knockdown.state, Knockdown.State.STANDING)
	await wait_seconds(Tunables.f(&"combat", &"stagger_time") + 0.1)
	other.receive_impact(Vector3(7, 0, 0), other.global_position + Vector3.UP, slab)
	assert_eq(other.knockdown.state, Knockdown.State.LIMP)
	await _wait_for_standing(8.0, other)

func test_stagger_then_knockdown_leaves_him_controllable_after_getting_up() -> void:
	ch.receive_hit(Vector3(260, 0, 0), ch.global_position + Vector3.UP, self)
	ch.receive_hit(Vector3(460, 0, 0), ch.global_position + Vector3.UP, self)
	assert_eq(ch.knockdown.state, Knockdown.State.LIMP)
	assert_false(ch.is_controllable())
	await _wait_for_standing(8.0)
	assert_true(ch.is_controllable())
	assert_eq(ch.velocity, Vector3.ZERO)

func test_weak_hit_while_down_changes_nothing() -> void:
	ch.receive_hit(Vector3(460, 0, 0), ch.global_position + Vector3.UP, self)
	watch_signals(ch)
	ch.receive_hit(Vector3(100, 0, 0), ch.global_position, self)
	assert_eq(ch.knockdown.state, Knockdown.State.LIMP)
	assert_signal_not_emitted(ch, "staggered")
	await _wait_for_state(Knockdown.State.GETTING_UP, 7.0)
	ch.receive_hit(Vector3(100, 0, 0), ch.global_position, self)
	assert_eq(ch.knockdown.state, Knockdown.State.GETTING_UP)
	assert_signal_not_emitted(ch, "staggered")
	await _wait_for_standing(2.0)
	assert_true(ch.is_controllable())

func test_limp_or_rising_player_cannot_walk_jump_stumble_or_push() -> void:
	var p := Player.new()
	p.use_input = false
	p.rng.seed = 5
	await _spawn(p, Vector3(_flat().x, _ground_y(_flat().x, _flat().z), _flat().z))
	Tunables.set_value(&"drunk", &"level", 1.0)
	Tunables.set_value(&"drunk", &"stumble_chance", 2.0)
	p.intent.move = Vector2(0, 1)
	p.intent.run = true
	p.intent.jump = true
	p.receive_hit(Vector3(460, 0, 0), p.global_position + Vector3.UP, self)
	var ticks := 0
	while p.knockdown.state == Knockdown.State.LIMP and _within(ticks, 7.0):
		assert_eq(p.velocity, Vector3.ZERO, "limp")
		assert_false(p.is_controllable())
		await get_tree().physics_frame
		ticks += 1
	# A cone right where a step forward would carry him.
	var cone := LooseProp.make(&"cone")
	area.add_child(cone)
	cone.global_position = p.global_position + Vector3(0, cone.half_height + 0.005, -0.6)
	var stood_at := p.global_position
	var cone_at := cone.global_position
	ticks = 0
	while p.knockdown.state == Knockdown.State.GETTING_UP and _within(ticks, 2.0):
		assert_eq(p.velocity, Vector3.ZERO, "getting up")
		assert_eq(p.global_position, stood_at, "getting up")
		assert_false(p.is_controllable())
		await get_tree().physics_frame
		ticks += 1
	assert_lt(cone.global_position.distance_to(cone_at), 0.02, "cone untouched while he got up")
	# Standing again with the stick still held, he sets off.
	assert_true(p.is_controllable())
	await wait_physics_frames(60)
	assert_gt(p.global_position.distance_to(stood_at), 0.3, "walks again once up")

func test_jump_asked_for_just_before_the_hit_is_not_carried_out_after_getting_up() -> void:
	var p := Player.new()
	p.use_input = false
	p.rng.seed = 5
	await _spawn(p, Vector3(_flat().x, _ground_y(_flat().x, _flat().z), _flat().z))
	Tunables.set_value(&"drunk", &"level", 1.0)          # his moves now arrive 0.25 s late
	Tunables.set_value(&"drunk", &"stumble_chance", 0.0)
	await wait_physics_frames(3)
	p.intent.jump = true
	await get_tree().physics_frame
	await get_tree().physics_frame
	p.intent.jump = false
	p.receive_hit(Vector3(460, 0, 0), p.global_position + Vector3.UP, self)
	await _wait_for_standing(8.0, p)
	var highest := 0.0
	for i in 60:
		await get_tree().physics_frame
		highest = maxf(highest, p.velocity.y)
	assert_lt(highest, 0.5, "no jump left over from before the hit")

func test_follow_node_never_jumps() -> void:
	var follow := ch.knockdown.follow_node()
	await wait_physics_frames(2)
	ch.knockdown.knock_down(Vector3.ZERO, ch.global_position + Vector3.UP)    # just collapses
	var last := follow.global_position
	var last_state := ch.knockdown.state
	var worst := 0.0
	var worst_at_change := 0.0
	var changes := 0
	var ticks := 0
	while ch.knockdown.state != Knockdown.State.STANDING or ticks < 5:
		await get_tree().physics_frame
		ticks += 1
		var step := follow.global_position.distance_to(last)
		worst = maxf(worst, step)
		if ch.knockdown.state != last_state or ticks == 1:
			worst_at_change = maxf(worst_at_change, step)
			changes += 1
			last_state = ch.knockdown.state
		elif changes == 3:
			ticks = maxi(ticks, 0)
		last = follow.global_position
		if ticks > 1200:
			fail_test("never stood")
			break
	_log("follow node: largest step in one tick (m)", worst)
	_log("follow node: largest step on a tick the state changed (m)", worst_at_change)
	assert_eq(changes, 3, "limp, getting up, standing")
	assert_lt(worst, 0.06, "a collapse under gravity moves the hips under 5 m/s")
	assert_lt(worst_at_change, 0.01)
	assert_lt(follow.global_position.distance_to(ch.knockdown.hips_position()), 0.001)

func test_shown_skeleton_matches_the_follow_node_and_never_pops() -> void:
	var skeleton := ch.rig.skeleton
	var pelvis := skeleton.find_bone("pelvis")
	var offset := _hips_body().body_offset.origin
	var shown: Array[Vector3] = []
	skeleton.skeleton_updated.connect(func() -> void:
		shown.append(skeleton.global_transform * skeleton.get_bone_global_pose(pelvis) * offset))
	ch.knockdown.knock_down(Vector3.ZERO, ch.global_position + Vector3.UP)
	var worst_step := 0.0
	var worst_gap := 0.0
	var seen := 0
	var ticks := 0
	while ch.knockdown.state != Knockdown.State.STANDING and _within(ticks, 8.0):
		ticks += 1
		await get_tree().physics_frame
		await get_tree().process_frame
		for i in range(maxi(seen, 1), shown.size()):
			worst_step = maxf(worst_step, shown[i].distance_to(shown[i - 1]))
		seen = shown.size()
		if not shown.is_empty():
			worst_gap = maxf(worst_gap, shown[-1].distance_to(ch.knockdown.follow_node().global_position))
	_log("shown hips: largest step between two skeleton updates (m)", worst_step)
	_log("shown hips: furthest from the follow node (m)", worst_gap)
	assert_gt(shown.size(), 100, "the skeleton was updated all the way through")
	assert_lt(worst_step, 0.12)
	assert_lt(worst_gap, 0.12)

func test_hit_on_the_tick_he_spawns_or_just_after_a_teleport_does_not_fling_him() -> void:
	for wait in [-1, 0, 1, 2]:
		var who := CharacterBase.new()
		area.add_child(who)
		who.global_position = area.spawn_point(&"player").origin + Vector3(3 + 2 * wait, 0, 0)
		if wait >= 0:
			await wait_physics_frames(10)
			who.global_position += Vector3(0, 0, 3)    # teleport, then hit `wait` ticks later
			for i in wait:
				await get_tree().physics_frame
		var start := who.global_position
		who.knockdown.knock_down(Vector3.ZERO, start)
		assert_eq(who.knockdown.state, Knockdown.State.LIMP)
		var fastest := 0.0
		for i in 20:
			await get_tree().physics_frame
			for bone: PhysicalBone3D in who.rig.find_children("*", "PhysicalBone3D", true, false):
				fastest = maxf(fastest, bone.linear_velocity.length())
		_log("zero hit %d ticks after a move: fastest bone (m/s)" % wait, fastest)
		assert_lt(fastest, 6.0, "ticks after the move: %d" % wait)
		assert_lt(who.knockdown.hips_position().distance_to(start + Vector3.UP), 1.0)
		await _wait_for_standing(8.0, who)
		who.free()

func test_hit_on_the_tick_he_stands_goes_limp_again_and_still_stands() -> void:
	var again := [true]
	ch.knockdown.got_up.connect(func() -> void:
		if again[0]:
			again[0] = false
			ch.receive_hit(Vector3(460, 0, 0), ch.global_position + Vector3.UP, self))
	ch.receive_hit(Vector3(460, 0, 0), ch.global_position + Vector3.UP, self)
	await _wait_for_state(Knockdown.State.GETTING_UP, 7.0)
	await _wait_for_state(Knockdown.State.LIMP, 2.0)
	assert_false(again[0], "hit from inside got_up")
	assert_true(ch.get_node("Capsule").disabled)
	await _wait_for_standing(8.0)
	assert_true(ch.is_controllable())

func test_hit_from_inside_a_physics_callback() -> void:
	var sensor := Area3D.new()
	sensor.collision_layer = 0
	sensor.collision_mask = Layers.CHARACTER
	var shape := CollisionShape3D.new()
	shape.shape = SphereShape3D.new()
	sensor.add_child(shape)
	sensor.body_entered.connect(func(body: Node3D) -> void:
		(body as CharacterBase).receive_hit(Vector3(460, 0, 0), body.global_position + Vector3.UP, sensor))
	area.add_child(sensor)
	sensor.global_position = ch.global_position + Vector3.UP
	await wait_physics_frames(5)
	assert_ne(ch.knockdown.state, Knockdown.State.STANDING, "the sensor's hit landed")
	await _wait_for_standing(8.0)

func test_broken_numbers_never_reach_him() -> void:
	ch.receive_hit(Vector3(NAN, 0, 0), ch.global_position, self)
	ch.receive_impact(Vector3(INF, 0, 0), ch.global_position, self)
	ch.stagger(Vector3(NAN, NAN, NAN))
	await wait_physics_frames(3)
	assert_true(ch.global_position.is_finite())
	assert_true(ch.is_controllable(), "ignored altogether")
	ch.knockdown.knock_down(Vector3(INF, NAN, 0), Vector3(NAN, 0, 0))
	assert_eq(ch.knockdown.state, Knockdown.State.LIMP)
	await _wait_for_standing(8.0)
	assert_true(ch.global_position.is_finite())
	assert_true(ch.knockdown.hips_position().is_finite())

func test_body_that_stops_being_anywhere_stands_at_a_safe_point() -> void:
	ch.receive_hit(Vector3(460, 0, 0), ch.global_position + Vector3.UP, self)
	await wait_physics_frames(30)
	_hips_body().global_position = Vector3(NAN, NAN, NAN)
	await _wait_for_standing(Tunables.f(&"ragdoll", &"get_up_time") + 0.5)
	assert_true(ch.global_position.is_finite())
	assert_lt(ch.global_position.distance_to(area.nearest_safe_point(ch.global_position)), 1.0)

func test_stands_even_if_the_area_is_gone() -> void:
	var holder := Node3D.new()
	add_child_autofree(holder)
	var who := CharacterBase.new()
	holder.add_child(who)
	who.global_position = area.spawn_point(&"player").origin + Vector3(3, 0, 0)
	await wait_physics_frames(5)
	var stood := who.global_position
	who.global_position = Vector3(5000, 10, 5000)
	who.receive_hit(Vector3(400, 0, 0), who.global_position, self)
	await wait_physics_frames(30)
	area.free()
	var waited := await _wait_for_standing(8.0, who)
	_log("no area: seconds down", waited)
	assert_lt(who.global_position.distance_to(stood), 0.5, "back on the last floor he stood on")

func test_settled_body_can_be_pushed_again() -> void:
	Tunables.set_value(&"ragdoll", &"rest_time", 3.0)
	ch.knockdown.knock_down(Vector3.ZERO, ch.global_position + Vector3.UP)
	await wait_physics_frames(300)                       # long enough for the engine to sleep it
	assert_eq(ch.knockdown.state, Knockdown.State.LIMP)
	var lay := ch.knockdown.hips_position()
	ch.receive_hit(Vector3(500, 0, 0), lay, self)
	await wait_physics_frames(40)
	assert_gt(ch.knockdown.hips_position().x - lay.x, 0.3)
	await _wait_for_standing(8.0)

func test_limp_and_get_up_times_are_read_live() -> void:
	Tunables.set_value(&"ragdoll", &"rest_time", 3.0)
	Tunables.set_value(&"ragdoll", &"min_limp_time", 5.0)
	ch.receive_hit(Vector3(460, 0, 0), ch.global_position + Vector3.UP, self)
	await wait_physics_frames(270)                       # 2.25 s: neither rule lets him up yet
	assert_eq(ch.knockdown.state, Knockdown.State.LIMP)
	Tunables.set_value(&"ragdoll", &"max_limp_time", 2.0)
	await wait_physics_frames(2)
	assert_eq(ch.knockdown.state, Knockdown.State.GETTING_UP, "max_limp_time wins over min_limp_time")
	Tunables.set_value(&"ragdoll", &"get_up_time", 0.3)
	await wait_physics_frames(40)
	assert_eq(ch.knockdown.state, Knockdown.State.STANDING)

func test_body_mass_is_read_at_each_knockdown() -> void:
	Tunables.set_value(&"ragdoll", &"body_mass", 120.0)
	ch.knockdown.knock_down(Vector3.ZERO, ch.global_position)
	var m := 0.0
	for bone: PhysicalBone3D in ch.rig.find_children("*", "PhysicalBone3D", true, false):
		m += bone.mass
	assert_almost_eq(m, 120.0, 2.0)
	await _wait_for_standing(8.0)


# --- How the get-up looks: the only clip starts face-up, so each landing gets its own way up ---

## Lays `ch` out limp: on his back, head to +Z, then rolled about his own length. On the flat,
## or with his hips over `hips_over` (x and z; the height is the ground's). With `pose` set to
## `sit` he is folded at the hips and knees instead of laid out straight.
func _lay_out(roll_deg: float, hips_over: Vector3 = _flat(), pose: StringName = &"lay",
		yaw_deg: float = 0.0) -> void:
	var ground := Vector3(hips_over.x, _ground_y(hips_over.x, hips_over.z), hips_over.z)
	ch.global_position = ground
	# The pose is taken through the rig, so it lies the way he faces. A get-up leaves him
	# facing wherever it ended: every layout says which way it starts (0: head to +Z).
	ch.facing_yaw = deg_to_rad(yaw_deg)
	ch.rig.play(pose, 0.0)
	await wait_physics_frames(3)
	ch.knockdown.knock_down(Vector3.ZERO, ch.global_position)
	var hips := _hips_body().global_position
	var roll := Basis(Vector3.BACK.rotated(Vector3.UP, deg_to_rad(yaw_deg)), deg_to_rad(roll_deg))
	for bone: PhysicalBone3D in ch.rig.find_children("*", "PhysicalBone3D", true, false):
		var was := bone.global_transform
		bone.global_transform = Transform3D(roll * was.basis,
			ground + Vector3.UP * 0.25 + roll * (was.origin - hips))

## Where `ch` is in his get-up, for a log line.
func _how_far_through() -> String:
	if ch.knockdown.state == Knockdown.State.STANDING:
		return "after he stood"
	return "%d %% through" % roundi(100.0 * ch.knockdown._up_time / Tunables.f(&"ragdoll", &"get_up_time"))

## Height of `point` above the WORLD surface directly under it (negative: inside it).
func _height_over_ground(point: Vector3) -> float:
	var ray := PhysicsRayQueryParameters3D.create(
		point + Vector3.UP * 1.5, point + Vector3.DOWN * 3.0, Layers.WORLD)
	var hit := area.get_world_3d().direct_space_state.intersect_ray(ray)
	return point.y - hit.get("position", Vector3(0, -99, 0)).y

## Watches the skeleton as it is drawn while he gets up from `_lay_out(roll_deg, hips_over)`,
## from the last limp frame until he has stood for a third of a second. Returns, in metres:
## [0] how far any joint sank (negative: below both the surface under it at that moment and
##     the depth it lay at on the first frame of the get-up; hands and feet have no body of
##     their own, so they can lie in the ground already). `_sank` names the joint. The toes are left out
##     and go to `_toe_sank`: the standing pose itself can have a toe in a kerb he stands
##     beside, and the blend has to end in that pose,
## [1] the largest move of any joint in one physics tick (a fingertip in the clip reaches 0.036;
##     with no blend at all the first frame alone moves a joint 0.29 to 1.8),
## [2] the largest move of any joint from the last limp frame to the first frame of the get-up,
##     beyond what it moved the frame before: a limb can still be swinging when the hips have
##     come to rest, and the get-up stops it where it is,
## [3] how far along the ground he stands from where his hips lay: the clip stands him at its
##     own origin, towards his feet; the blend into standing leaves him over his hips.
func _watch_get_up(roll_deg: float, hips_over: Vector3 = _flat(),
		pose: StringName = &"lay", yaw_deg: float = 0.0) -> Array[float]:
	await _lay_out(roll_deg, hips_over, pose, yaw_deg)
	var skeleton := ch.rig.skeleton
	var result: Array[float] = [INF, 0.0, 0.0, 0.0]
	# A lambda keeps its own copy of plain locals, so what it gathers goes in a dictionary.
	var seen := {"last": [], "moved": [], "lay": [], "depth": [], "tick": 0, "hips": Vector3.ZERO}
	_sank = ""
	_toe_sank = INF
	_popped = ""
	var watch := func() -> void:
		var now: Array[Vector3] = []
		for bone in skeleton.get_bone_count():
			now.append((skeleton.global_transform * skeleton.get_bone_global_pose(bone)).origin)
		# From the first frame of the get-up on, through standing and the idle that follows.
		if ch.knockdown.state == Knockdown.State.GETTING_UP or not seen["lay"].is_empty():
			var first: bool = seen["lay"].is_empty()
			var ticks := maxi(Engine.get_physics_frames() - int(seen["tick"]), 1)
			if first:
				seen["lay"] = seen["last"]
				# The get-up starts from the limp pose as the physics left it, which is one
				# step on from the last limp frame drawn: that is the pose to measure from.
				for at in now:
					seen["depth"].append(minf(_height_over_ground(at), 0.0))
				_lay_head = seen["lay"][skeleton.find_bone("Head")]
				_lay_hips = seen["lay"][skeleton.find_bone("pelvis")]
				_lay_feet = 0.5 * (seen["lay"][skeleton.find_bone("foot_l")] + seen["lay"][skeleton.find_bone("foot_r")])
				_lay_hands = [seen["lay"][skeleton.find_bone("hand_l")], seen["lay"][skeleton.find_bone("hand_r")]]
			for bone in now.size():
				if first:
					var was_moving: float = seen["moved"][bone]
					result[2] = maxf(result[2], now[bone].distance_to(seen["last"][bone]) - was_moving)
				var depth: float = seen["depth"][bone]
				var before: Vector3 = seen["last"][bone]
				var sank := _height_over_ground(now[bone]) - depth
				if skeleton.get_bone_name(bone).begins_with("ball_"):
					_toe_sank = minf(_toe_sank, sank)
				elif sank < result[0]:
					result[0] = sank
					_sank = "%s, %s" % [skeleton.get_bone_name(bone), _how_far_through()]
				var moved_now := now[bone].distance_to(before) / ticks
				if moved_now > result[1]:
					result[1] = moved_now
					_popped = "%s, %s" % [skeleton.get_bone_name(bone), _how_far_through()]
		if ch.knockdown.state == Knockdown.State.LIMP:
			seen["hips"] = ch.knockdown.hips_position()
			if Engine.get_physics_frames() != int(seen["tick"]) and not seen["last"].is_empty():
				var moved: Array[float] = []
				for bone in now.size():
					moved.append(now[bone].distance_to(seen["last"][bone]))
				seen["moved"] = moved
		seen["tick"] = Engine.get_physics_frames()
		seen["last"] = now
	skeleton.skeleton_updated.connect(watch)
	await _wait_for_standing(8.0)
	await wait_physics_frames(40)
	skeleton.skeleton_updated.disconnect(watch)
	var lay_at: Vector3 = seen["hips"]
	result[3] = Vector2(ch.global_position.x - lay_at.x, ch.global_position.z - lay_at.z).length()
	return result

func test_on_his_back_he_gets_up_with_the_clip_facing_past_his_feet() -> void:
	var seen := await _watch_get_up(0.0)
	_log("on his back: lowest joint while getting up (m)", seen[0])
	_log("on his back: largest move of a joint in one tick (m)", seen[1])
	_log("on his back: largest move of a joint as the get-up begins (m)", seen[2])
	assert_gt(seen[0], -0.01, "no joint under the ground")
	assert_lt(seen[1], 0.08, "no pop")
	assert_lt(seen[2], 0.01, "the get-up starts in the pose he lay in")
	_log("on his back: stands this far from where his hips lay (m)", seen[3])
	assert_gt(seen[3], 0.15, "the clip was used: it stands him where its own feet are")
	# He lay head to +Z, feet to -Z; the clip sits him up facing his feet.
	assert_lt(absf(angle_difference(ch.facing_yaw, 0.0)), deg_to_rad(30.0))

func test_face_down_he_is_blended_up_without_passing_through_the_ground() -> void:
	var seen := await _watch_get_up(180.0)
	_log("face down: lowest joint while getting up (m)", seen[0])
	_log("face down: largest move of a joint in one tick (m)", seen[1])
	_log("face down: largest move of a joint as the get-up begins (m)", seen[2])
	assert_gt(seen[0], -0.01, "no joint under the ground")
	assert_lt(seen[1], 0.08, "no pop")
	assert_lt(seen[2], 0.01, "the get-up starts in the pose he lay in")
	_log("face down: stands this far from where his hips lay (m)", seen[3])
	assert_lt(seen[3], 0.05, "blended into standing over his hips, not put through the clip")
	# Face down he pushes up the way his head points instead of being rolled over.
	assert_lt(absf(angle_difference(ch.facing_yaw, PI)), deg_to_rad(30.0))

func test_on_his_side_he_is_blended_up_without_passing_through_the_ground() -> void:
	var seen := await _watch_get_up(90.0)
	_log("on his side: lowest joint while getting up (m)", seen[0])
	_log("on his side: largest move of a joint in one tick (m)", seen[1])
	_log("on his side: largest move of a joint as the get-up begins (m)", seen[2])
	assert_gt(seen[0], -0.01, "no joint under the ground")
	assert_lt(seen[1], 0.08, "no pop")
	assert_lt(seen[2], 0.01, "the get-up starts in the pose he lay in")


# --- Review round 1 ---

func test_a_bone_half_a_turn_from_the_animation_does_not_jump_across_when_the_animation_moves() -> void:
	# A bone can be turned to where the animation has it either way round. When it lies about
	# half a turn off, which way is shorter changes with the slightest move of the animation:
	# the blend has to keep to the way it set out, or everything hanging from that bone jumps
	# to the other side.
	ch.global_position = Vector3(_flat().x, _ground_y(_flat().x, _flat().z), _flat().z)
	await wait_physics_frames(3)
	var skeleton := ch.rig.skeleton
	var blend: GetUpBlend = ch.knockdown._blend
	var chest := skeleton.find_bone("spine_03")
	var head := skeleton.find_bone("Head")
	var animated := skeleton.get_bone_pose_rotation(chest)
	# How he "lay": as he stands, but with the chest just short of half a turn from there.
	skeleton.set_bone_pose_rotation(chest, animated * Quaternion(Vector3.RIGHT, PI - 0.02))
	var limp: Array[Transform3D] = []
	for bone in skeleton.get_bone_count():
		limp.append(skeleton.global_transform * skeleton.get_bone_global_pose(bone))
	skeleton.set_bone_pose_rotation(chest, animated)
	var whole := Tunables.f(&"ragdoll", &"get_up_time")
	blend.begin(limp, ch.global_position, Vector3.UP)
	blend.advance(0.5, whole, 0.5 * whole, TICK)
	var before := blend.world_poses()[head].origin
	# The animation moves the chest a little: now the other way round is the shorter one.
	skeleton.set_bone_pose_rotation(chest, animated * Quaternion(Vector3.RIGHT, -0.04))
	blend.advance(0.5, whole, 0.5 * whole, TICK)
	var after := blend.world_poses()[head].origin
	blend.drop()
	_log("chest half a turn off: metres his head moved when the animation moved 0.04 rad", before.distance_to(after))
	assert_gt(before.distance_to(limp[head].origin), 0.1, "half-way, the head is well away from where it lay")
	assert_lt(before.distance_to(after), 0.03, "and stays on the side it set out on")

func test_does_not_stand_inside_a_vehicle_that_arrives_while_he_gets_up() -> void:
	ch.global_position = Vector3(_flat().x, _ground_y(_flat().x, _flat().z), _flat().z)
	ch.receive_hit(Vector3(460, 0, 0), ch.global_position + Vector3.UP, self)
	await _wait_for_state(Knockdown.State.GETTING_UP, 7.0)
	await wait_physics_frames(10)
	var box := _static_box(Vector3(2.0, 1.2, 4.5), Layers.VEHICLE)     # a parked car, on his spot
	box.global_position = ch.global_position + Vector3(0, 0.9, 0)
	var was_at := ch.global_position
	var waited := await _wait_for_standing(Tunables.f(&"ragdoll", &"get_up_time"))
	_log("car on his spot: metres he stood aside", ch.global_position.distance_to(was_at))
	assert_false(_capsule_overlaps(ch, box), "not inside the car")
	assert_lt(waited, Tunables.f(&"ragdoll", &"get_up_time"), "and not a tick later for it")
	assert_lt(ch.velocity.length(), 1.0, "not launched")
	assert_almost_eq(ch.global_position.y, _ground_y(ch.global_position.x, ch.global_position.z), 0.05)

func test_does_not_stand_inside_a_prop_that_arrives_while_he_gets_up() -> void:
	ch.global_position = Vector3(_flat().x, _ground_y(_flat().x, _flat().z), _flat().z)
	ch.receive_hit(Vector3(460, 0, 0), ch.global_position + Vector3.UP, self)
	await _wait_for_state(Knockdown.State.GETTING_UP, 7.0)
	var can := LooseProp.make(&"trash_can")
	area.add_child(can)
	# A little to the side the search for a free spot tries first, so he has to get past it.
	can.global_position = ch.global_position + Vector3(0.1, can.half_height + 0.01, 0)
	var was_at := ch.global_position
	await _wait_for_standing(Tunables.f(&"ragdoll", &"get_up_time") + 0.05)
	var can_at := can.global_position
	_log("can on his spot: metres he stood aside", ch.global_position.distance_to(was_at))
	assert_false(_capsule_overlaps(ch, can), "not inside the can")
	await wait_physics_frames(20)
	assert_lt(can.global_position.distance_to(can_at), 0.02, "and the can is not shoved away")
	assert_lt(ch.velocity.length(), 1.0)

# --- Standing up where somebody else is standing ---

## Ticks looked at before the tick he stands on and after it, in `_watch_them_part`.
const WATCH_BEFORE := 10
const WATCH_AFTER := 60
## The most a capsule nobody is moving may shift in one tick: the body's safe margin.
const STILL := 0.001
## What `CharacterBase.PART_CLEAR` keeps between two capsules before they collide again.
const KEPT_APART := 0.01

## Knocks a new character down at `at` and, while he is getting up, stands `other` (if any)
## `offset` from the spot he will stand on. Records where he, `other` and his follow node are
## after every physics tick, from `WATCH_BEFORE` ticks before the tick he stands on until
## `after` ticks after it: {"riser", "other", "follow"} are the three tracks, {"who"} the
## riser himself. Index `WATCH_BEFORE` is the tick he stood on. `riser_first` says which of
## the two is earlier in the scene tree, so moves first in every tick. `wall`, if any, is put
## `wall_offset` from his spot when `other` is.
func _watch_them_part(at: Vector3, offset: Vector3, riser_first: bool, other: CharacterBase,
		after: int = WATCH_AFTER, wall: Node3D = null, wall_offset := Vector3.ZERO) -> Dictionary:
	var riser := CharacterBase.new()
	var aside := at + Vector3(0, 0, 2.5)
	if riser_first:
		await _spawn(riser, at)
	if other != null:
		await _spawn(other, aside)
	if not riser_first:
		await _spawn(riser, at)
	riser.knockdown.knock_down(Vector3.ZERO, riser.global_position)
	await _wait_for_state(Knockdown.State.GETTING_UP, 7.0, riser)
	await wait_physics_frames(10)
	if other != null:
		other.global_position = riser.global_position + offset
	if wall != null:
		wall.global_position = riser.global_position + wall_offset
	var follow := riser.knockdown.follow_node()
	var his: Array[Vector3] = []
	var theirs: Array[Vector3] = []
	var followed: Array[Vector3] = []
	var stood := -1
	var ticks := 0
	while (stood < 0 or his.size() <= stood + after) and _within(ticks, 3.0 + after * TICK):
		await get_tree().physics_frame
		ticks += 1
		if stood < 0 and riser.knockdown.state == Knockdown.State.STANDING:
			stood = his.size()
		his.append(riser.global_position)
		theirs.append(other.global_position if other != null else Vector3.ZERO)
		followed.append(follow.global_position)
	assert_gt(stood, WATCH_BEFORE, "he was watched from well before he stood")
	var from := maxi(stood - WATCH_BEFORE, 0)
	return {"who": riser, "riser": his.slice(from), "other": theirs.slice(from),
		"follow": followed.slice(from)}

## The furthest `track` moves in one tick.
func _largest_step(track: Array) -> float:
	var largest := 0.0
	for i in range(1, track.size()):
		largest = maxf(largest, (track[i] as Vector3).distance_to(track[i - 1]))
	return largest

## Metres between the surfaces of two standing capsules on the same floor; negative if they
## overlap.
func _between(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length() - 2.0 * CharacterBase.RADIUS

## What the follow node moves in a tick by itself as he stands at `at` with nobody near: the
## end of the get-up animation settling. Also checks that he himself moves no more than
## `body_settles` in a tick: not at all, unless told that the ground there shifts him.
func _follow_settling(at: Vector3, body_settles: float = 0.0) -> float:
	var alone := await _watch_them_part(at, Vector3.ZERO, true, null)
	gut.p("nobody near: largest move in one tick, he %.4f m, the follow node %.4f m" % [
		_largest_step(alone["riser"]), _largest_step(alone["follow"])])
	assert_lt(_largest_step(alone["riser"]), body_settles + STILL,
		"with nobody near he stands where he got up")
	var settling := _largest_step(alone["follow"])
	(alone["who"] as Node).free()
	await wait_physics_frames(2)
	return settling

## Fails unless the tracks `seen` (from `_watch_them_part`) show the riser and `other`, who
## began `distance` apart, moving apart at no more than `step` metres a tick and ending clear
## of each other, on the ground, in control, colliding with each other again, and no further
## from where they began than `reach`. `settling` is from `_follow_settling`; `body_settles`
## is what the ground there may shift a capsule by itself in a tick.
func _assert_parted(what: String, seen: Dictionary, other: CharacterBase, step: float,
		reach: float, settling: float, body_settles: float = 0.0) -> void:
	var riser: CharacterBase = seen["who"]
	var his: Array = seen["riser"]
	var theirs: Array = seen["other"]
	var most_his := _largest_step(his)
	var most_theirs := _largest_step(theirs)
	var most_follow := _largest_step(seen["follow"])
	var went_his: float = (his[-1] as Vector3).distance_to(his[0])
	var went_theirs: float = (theirs[-1] as Vector3).distance_to(theirs[0])
	gut.p("%s: largest move in one tick, he %.4f m, the bystander %.4f m, the follow node %.4f m (bound %.4f); he ended %.3f m from where he stood up, the bystander %.3f m (bound %.3f); %.3f m between the capsules" % [
		what, most_his, most_theirs, most_follow, step, went_his, went_theirs, reach,
		_between(his[-1], theirs[-1])])
	assert_lt(most_his, step + STILL + body_settles, "%s: he never moves more than the bound in a tick" % what)
	assert_lt(most_theirs, step + STILL + body_settles, "%s: nor does the bystander" % what)
	assert_lt(most_follow, step + STILL + body_settles + settling, "%s: nor the follow node" % what)
	assert_gt(maxf(most_his, most_theirs), step * 0.9, "%s: and they do part at that speed" % what)
	assert_gt(_between(his[-1], theirs[-1]), 0.0, "%s: the capsules end clear of each other" % what)
	assert_false(_capsule_overlaps(riser, other), "%s: as the physics engine sees them too" % what)
	assert_lt(went_his, reach, "%s: he ends near where he stood up" % what)
	assert_lt(went_theirs, reach, "%s: and the bystander near where he was" % what)
	assert_lt((his[-1] as Vector3).distance_to(his[-10]), STILL, "%s: he has stopped" % what)
	assert_lt((theirs[-1] as Vector3).distance_to(theirs[-10]), STILL, "%s: so has the bystander" % what)
	for who: CharacterBase in [riser, other]:
		assert_almost_eq(who.global_position.y, _ground_y(who.global_position.x, who.global_position.z),
			0.02, "%s: both on the ground" % what)
		assert_true(who.is_on_floor(), "%s: standing on it" % what)
		assert_true(who.is_controllable(), "%s: and in control" % what)
		assert_eq(who.get_collision_exceptions().size(), 0, "%s: they collide again" % what)

func test_a_bystander_on_his_spot_and_he_part_at_a_bounded_speed_whichever_is_first_in_the_tree() -> void:
	# A rising character has no capsule, so anyone can walk onto him: the player stepping up
	# to a man he has just floored. When his capsule comes back on, overlapping, neither may
	# be thrown: they pass through each other and slide apart at `ragdoll.stand_part_speed`.
	var flat := Vector3(_flat().x, _ground_y(_flat().x, _flat().z), _flat().z)
	var step := Tunables.f(&"ragdoll", &"stand_part_speed") * TICK
	var settling := await _follow_settling(flat)
	var distances: Array[float] = [0.0, 0.2, 0.4, 0.62]    # on his spot ... just touching
	for distance in distances:
		for riser_first: bool in [true, false]:
			var what := "bystander %.2f m from his spot, %s first in the tree" % [
				distance, "the riser" if riser_first else "the bystander"]
			var other := CharacterBase.new()
			var seen := await _watch_them_part(flat, Vector3(distance, 0, 0), riser_first, other)
			# Each gives half of what they overlap by, plus half the gap kept between them;
			# and the one that moves first in a tick may take one step more than the other.
			var reach := (2.0 * CharacterBase.RADIUS + KEPT_APART - distance) * 0.5 + step + STILL
			_assert_parted(what, seen, other, step, reach, settling)
			(seen["who"] as Node).free()
			other.free()
			await wait_physics_frames(2)

func test_the_player_is_parted_the_same_way_at_the_speed_set_live() -> void:
	var flat := Vector3(_flat().x, _ground_y(_flat().x, _flat().z), _flat().z)
	var settling := await _follow_settling(flat)
	var speeds: Array[float] = [1.5, 3.0]
	for speed in speeds:
		var player := Player.new()
		player.use_input = false
		# The player is the usual bystander, and usually the earlier of the two in the tree.
		var seen := await _watch_them_part(flat, Vector3(0.1, 0, 0.1), false, player, 5)
		Tunables.set_value(&"ragdoll", &"stand_part_speed", speed)    # while they are parting
		var his: Array[Vector3] = []
		var theirs: Array[Vector3] = []
		his.append((seen["who"] as CharacterBase).global_position)
		theirs.append(player.global_position)
		for tick in WATCH_AFTER:
			await get_tree().physics_frame
			his.append((seen["who"] as CharacterBase).global_position)
			theirs.append(player.global_position)
		seen["riser"] = his
		seen["other"] = theirs
		seen["follow"] = []
		var step := speed * TICK
		var apart := Vector2(0.1, 0.1).length()
		var reach := (2.0 * CharacterBase.RADIUS + KEPT_APART - apart) * 0.5 + step + STILL
		_assert_parted("the player, speed set to %.1f m/s as they part" % speed, seen, player,
			step, reach, settling)
		(seen["who"] as Node).free()
		player.free()
		Tunables.reset_to_defaults()
		await wait_physics_frames(2)

func test_parting_moves_neither_of_them_into_a_wall_a_vehicle_or_a_prop() -> void:
	# Something solid 0.03 m behind the bystander, who is 0.2 m to one side of the riser's
	# spot or exactly on it. Whoever is sent that way can give 0.03 m; the other gives the
	# rest, alone, at the same bounded speed. (On the same spot the two have no direction
	# apart and are sent opposite ways along X: one of them into the wall.)
	var flat := Vector3(_flat().x, _ground_y(_flat().x, _flat().z), _flat().z)
	var step := Tunables.f(&"ragdoll", &"stand_part_speed") * TICK
	var settling := await _follow_settling(flat)
	var layers := {"a wall": Layers.WORLD, "a vehicle": Layers.VEHICLE, "a prop": Layers.PROP}
	var rows: Array[Array] = []         # [what is in the way, bystander's distance, riser first]
	for what: String in layers:
		rows.append([what, 0.2, true])
		rows.append([what, 0.2, false])
	rows.append(["a wall", 0.0, true])
	rows.append(["a vehicle", 0.0, false])
	for r in rows:
		var distance: float = r[1]
		var row := "%s 0.03 m behind the bystander, who is %.1f m from his spot, %s first in the tree" % [
			r[0], distance, "the riser" if r[2] else "the bystander"]
		var other := CharacterBase.new()
		var box := _static_box(Vector3(1.0, 2.0, 3.0), layers[r[0]])
		box.global_position = flat + Vector3(0, 1.0, 10.0)    # out of the way until then
		var to_face := distance + CharacterBase.RADIUS + 0.03
		var seen := await _watch_them_part(flat, Vector3(distance, 0, 0), r[2], other, 100,
			box, Vector3(to_face + 0.5, 1.0, 0))
		var face: float = (seen["riser"][0] as Vector3).x + to_face
		var furthest := -INF
		for track: String in ["riser", "other"]:
			for at: Vector3 in seen[track]:
				furthest = maxf(furthest, at.x)
		gut.p("%s: the bystander gave %.3f m, the riser %.3f m; the nearer capsule came within %.4f m of it" % [
			row, (seen["other"][-1] as Vector3).distance_to(seen["other"][0]),
			(seen["riser"][-1] as Vector3).distance_to(seen["riser"][0]),
			face - CharacterBase.RADIUS - furthest])
		assert_lt(furthest, face - CharacterBase.RADIUS + STILL, "%s: neither is pushed into it" % row)
		assert_false(_capsule_overlaps(other, box), "%s: the bystander does not end inside it" % row)
		assert_false(_capsule_overlaps(seen["who"], box), "%s: nor the riser" % row)
		# Blocked, one of them may have to give all of it.
		var reach := 2.0 * CharacterBase.RADIUS + KEPT_APART - distance + step + STILL
		_assert_parted(row, seen, other, step, reach, settling)
		(seen["who"] as Node).free()
		other.free()
		box.free()
		await wait_physics_frames(2)

func test_two_capsules_in_exactly_the_same_place_are_sent_opposite_ways() -> void:
	# With no direction apart each is sent along X, and it must not be the same way for both:
	# against a wall on that side neither would ever leave. Both orders in the tree, since
	# which of the two is sent at the wall goes by which was made first.
	var flat := Vector3(_flat().x, _ground_y(_flat().x, _flat().z), _flat().z)
	var step := Tunables.f(&"ragdoll", &"stand_part_speed") * TICK
	for wall_side: float in [1.0, -1.0]:
		var wall := _static_box(Vector3(1.0, 2.0, 3.0))
		wall.global_position = flat + Vector3(wall_side * (CharacterBase.RADIUS + 0.002 + 0.5), 1.0, 0)
		var two: Array[CharacterBase] = [
			await _spawn(CharacterBase.new(), flat + Vector3(0, 0, 4)),
			await _spawn(CharacterBase.new(), flat)]
		two[0].global_position = two[1].global_position
		two[0].part_from_those_he_overlaps()        # before either moves again
		var tracks: Array[Array] = [[two[0].global_position], [two[1].global_position]]
		for tick in 100:
			await get_tree().physics_frame
			for i in 2:
				tracks[i].append(two[i].global_position)
		var what := "same place, wall on the %s" % ("+X side" if wall_side > 0.0 else "-X side")
		gut.p("%s: they gave %.3f m and %.3f m, largest move in one tick %.4f m and %.4f m; %.3f m between the capsules" % [
			what, (tracks[0][-1] as Vector3).distance_to(tracks[0][0]),
			(tracks[1][-1] as Vector3).distance_to(tracks[1][0]),
			_largest_step(tracks[0]), _largest_step(tracks[1]),
			_between(two[0].global_position, two[1].global_position)])
		assert_gt(_between(two[0].global_position, two[1].global_position), 0.0, "%s: they part" % what)
		for i in 2:
			assert_lt(_largest_step(tracks[i]), step + STILL, "%s: at no more than the bound" % what)
			assert_false(_capsule_overlaps(two[i], wall), "%s: and not into the wall" % what)
			assert_eq(two[i].get_collision_exceptions().size(), 0, "%s: colliding again" % what)
		for node: Node in [two[0], two[1], wall]:
			node.free()
		await wait_physics_frames(2)

func test_on_the_hill_they_part_along_the_slope_at_the_same_bounded_speed() -> void:
	# The bound is on the move along the slope, up it or down it, not only on its level part.
	# A capsule put on a slope with its foot at the height a ray reports also shifts a little
	# by itself when it comes on (about 0.007 m here): that is not the parting, so it is
	# measured with nobody near and allowed for.
	var hill := Vector3(0, _ground_y(0, -40), -40)
	var step := Tunables.f(&"ragdoll", &"stand_part_speed") * TICK
	var slope_shifts := 0.01
	var settling := await _follow_settling(hill, slope_shifts)
	for riser_first: bool in [true, false]:
		var what := "on the hill, bystander 0.2 m down the slope from his spot, %s first in the tree" % (
			"the riser" if riser_first else "the bystander")
		var other := CharacterBase.new()
		var seen := await _watch_them_part(hill, Vector3(0, 0, 0.2), riser_first, other)
		var his: Array = seen["riser"]
		var theirs: Array = seen["other"]
		var fastest := 0.0        # after the tick the capsule came on and the one after
		for track: Array in [his, theirs]:
			fastest = maxf(fastest, _largest_step(track.slice(WATCH_BEFORE + 2)))
		gut.p("%s: he went %s, the bystander %s; largest move in a tick once the capsule had settled %.4f m" % [
			what, (his[-1] as Vector3) - (his[0] as Vector3),
			(theirs[-1] as Vector3) - (theirs[0] as Vector3), fastest])
		assert_lt(fastest, step + STILL, "%s: up or down the slope, never more than the bound" % what)
		var reach := (2.0 * CharacterBase.RADIUS + KEPT_APART - 0.2) * 0.5 + step + slope_shifts
		_assert_parted(what, seen, other, step, reach, settling, slope_shifts)
		(seen["who"] as Node).free()
		other.free()
		await wait_physics_frames(2)

func test_two_who_are_put_back_at_the_same_safe_point_on_the_same_tick_part_too() -> void:
	# Neither has a capsule while he gets up, so each is given the very same spot.
	var step := Tunables.f(&"ragdoll", &"stand_part_speed") * TICK
	var two: Array[CharacterBase] = [ch, await _spawn(CharacterBase.new(), _flat())]
	for i in 2:
		# No ground. Apart, so the two ragdolls fall alike instead of into each other.
		two[i].global_position = Vector3(5000, 10, 5000 + 10 * i)
	for who in two:
		who.receive_hit(Vector3(400, 0, 0), who.global_position, self)
	await _wait_for_state(Knockdown.State.GETTING_UP, 8.0, two[0])
	assert_eq(two[1].knockdown.state, Knockdown.State.GETTING_UP, "both lost on the same tick")
	assert_lt(two[0].global_position.distance_to(two[1].global_position), 0.001,
		"and given the same spot (if this fails the case no longer arises: drop the test)")
	var began := two[0].global_position
	var tracks: Array[Array] = [[], []]
	var stood := -1
	var ticks := 0
	while (stood < 0 or ticks < stood + WATCH_AFTER) and _within(ticks, 4.0):
		await get_tree().physics_frame
		ticks += 1
		if stood < 0 and two[0].knockdown.state == Knockdown.State.STANDING:
			stood = ticks
			assert_eq(two[1].knockdown.state, Knockdown.State.STANDING, "both stand on the same tick")
		for i in 2:
			tracks[i].append(two[i].global_position)
	gut.p("two on one safe point: largest move in one tick %.4f m and %.4f m (bound %.4f); they ended %.3f m and %.3f m from it, %.3f m between the capsules" % [
		_largest_step(tracks[0]), _largest_step(tracks[1]), step,
		two[0].global_position.distance_to(began), two[1].global_position.distance_to(began),
		_between(two[0].global_position, two[1].global_position)])
	# The safe point for somewhere that far off is beside the wall at the edge of the area,
	# which stops one of them after 0.27 m: the other may have to give the rest.
	var reach := 2.0 * CharacterBase.RADIUS + KEPT_APART + step + STILL
	for i in 2:
		assert_lt(_largest_step(tracks[i]), step + STILL, "neither moves more than the bound in a tick")
		assert_lt(two[i].global_position.distance_to(began), reach, "both end near the safe point")
		assert_true(two[i].is_on_floor(), "on the ground")
		assert_true(two[i].is_controllable(), "and in control")
		assert_eq(two[i].get_collision_exceptions().size(), 0, "colliding with each other again")
	assert_gt(_between(two[0].global_position, two[1].global_position), 0.0, "clear of each other")
	assert_false(_capsule_overlaps(two[0], two[1]))

func test_parting_ends_when_one_of_them_goes_limp_or_leaves() -> void:
	var flat := Vector3(_flat().x, _ground_y(_flat().x, _flat().z), _flat().z)
	# Knocked down while they part: the two are done with each other.
	var other := CharacterBase.new()
	var seen := await _watch_them_part(flat, Vector3(0.1, 0, 0), true, other, 3)
	var riser: CharacterBase = seen["who"]
	assert_eq(riser.get_collision_exceptions().size(), 1, "parting: he passes through the bystander")
	assert_eq(other.get_collision_exceptions().size(), 1, "and the bystander through him")
	other.knockdown.knock_down(Vector3.ZERO, other.global_position)
	assert_eq(riser.get_collision_exceptions().size(), 0, "bystander limp: nothing left on him")
	assert_eq(other.get_collision_exceptions().size(), 0, "nor on the bystander")
	var stays := riser.global_position
	await wait_physics_frames(10)
	assert_lt(riser.global_position.distance_to(stays), STILL, "and he is moved no further")
	riser.free()
	other.free()
	await wait_physics_frames(2)
	# Taken out of the scene while they part.
	other = CharacterBase.new()
	seen = await _watch_them_part(flat, Vector3(0.1, 0, 0), false, other, 3)
	riser = seen["who"]
	assert_eq(other.get_collision_exceptions().size(), 1)
	riser.free()
	assert_eq(other.get_collision_exceptions().size(), 0, "riser gone: nothing left on the bystander")
	stays = other.global_position
	await wait_physics_frames(10)
	assert_lt(other.global_position.distance_to(stays), STILL, "and he is moved no further")
	assert_true(other.is_controllable())

## The characters a sphere at `at` finds on `mask`, each once: how an attack or a car's sensor
## looks for people. Areas count, because a downed character's hurtbox is one.
func _characters_in_sphere(at: Vector3, radius: float, mask: int) -> Array[CharacterBase]:
	var sphere := SphereShape3D.new()
	sphere.radius = radius
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = sphere
	query.transform = Transform3D(Basis.IDENTITY, at)
	query.collision_mask = mask
	query.collide_with_areas = true
	var found: Array[CharacterBase] = []
	for hit in area.get_world_3d().direct_space_state.intersect_shape(query, 64):
		var who := CharacterBase.character_of(hit["collider"])
		if who != null and not found.has(who):
			found.append(who)
	return found

func test_a_downed_character_can_be_found_and_told_from_the_one_beside_him() -> void:
	var flat := Vector3(_flat().x, _ground_y(_flat().x, _flat().z), _flat().z)
	ch.global_position = flat
	var other := await _spawn(CharacterBase.new(), flat + Vector3(0, 0, 1.2))
	var on_foot := Layers.CHARACTER | Layers.HURTBOX
	# Standing: the capsule finds him, and nothing of him is on HURTBOX or RAGDOLL.
	assert_eq(_characters_in_sphere(ch.global_position + Vector3.UP, 0.4, on_foot), [ch])
	assert_eq(_characters_in_sphere(ch.global_position + Vector3.UP, 3.0, Layers.HURTBOX | Layers.RAGDOLL), [])
	# `ch` rising, `other` limp beside him.
	ch.knockdown.knock_down(Vector3.ZERO, ch.global_position)
	await _wait_for_state(Knockdown.State.GETTING_UP, 7.0)
	await wait_physics_frames(20)
	other.knockdown.knock_down(Vector3.ZERO, other.global_position)
	await wait_physics_frames(60)
	assert_eq(ch.knockdown.state, Knockdown.State.GETTING_UP)
	assert_eq(other.knockdown.state, Knockdown.State.LIMP)
	assert_gt(ch.knockdown.hips_position().distance_to(other.knockdown.hips_position()), 0.6,
		"far enough apart for a small sphere to tell them apart")
	assert_eq(_characters_in_sphere(ch.knockdown.hips_position(), 0.1, on_foot), [ch], "rising")
	assert_eq(_characters_in_sphere(other.knockdown.hips_position(), 0.1, on_foot), [other], "limp")
	assert_eq(_characters_in_sphere(other.knockdown.hips_position(), 0.1, Layers.RAGDOLL), [other],
		"limp, by his ragdoll bodies")
	assert_eq(_characters_in_sphere(ch.knockdown.hips_position(), 0.1, Layers.RAGDOLL), [],
		"a rising character has no ragdoll body in the world")
	var both := _characters_in_sphere(ch.knockdown.hips_position(), 3.0, on_foot | Layers.RAGDOLL)
	assert_eq(both.size(), 2, "each found once, however many of his colliders the sphere touches")
	assert_true(both.has(ch) and both.has(other))
	# Kicking a man while he is getting up: found by the query, hit through what it found.
	var found := _characters_in_sphere(ch.knockdown.hips_position(), 0.1, on_foot)
	found[0].receive_hit(Vector3(460, 0, 0), ch.knockdown.hips_position(), self)
	assert_eq(ch.knockdown.state, Knockdown.State.LIMP)
	await _wait_for_standing(8.0)
	await _wait_for_standing(8.0, other)
	assert_eq(_characters_in_sphere(ch.global_position + Vector3.UP, 3.0, Layers.HURTBOX | Layers.RAGDOLL), [],
		"standing again, both")

func test_the_hurtbox_of_a_rising_character_pushes_and_blocks_nothing() -> void:
	var flat := Vector3(_flat().x, _ground_y(_flat().x, _flat().z), _flat().z)
	ch.global_position = flat
	ch.knockdown.knock_down(Vector3.ZERO, ch.global_position)
	await _wait_for_state(Knockdown.State.GETTING_UP, 7.0)
	# A cone standing inside the hurtbox, and a character standing half a metre from it.
	var hips := ch.knockdown.hips_position()
	var cone := LooseProp.make(&"cone")
	area.add_child(cone)
	cone.global_position = Vector3(hips.x + 0.25, flat.y + cone.half_height + 0.005, hips.z)
	var bystander := await _spawn(CharacterBase.new(), Vector3(hips.x, flat.y, hips.z + 0.5))
	var cone_at := cone.global_position
	var bystander_at := bystander.global_position
	assert_eq(ch.knockdown.state, Knockdown.State.GETTING_UP)
	assert_eq(_characters_in_sphere(cone.global_position, 0.05, Layers.HURTBOX), [ch], "the cone is inside it")
	await wait_physics_frames(40)
	assert_eq(ch.knockdown.state, Knockdown.State.GETTING_UP)
	assert_lt(cone.global_position.distance_to(cone_at), 0.02, "cone not moved")
	assert_lt(bystander.global_position.distance_to(bystander_at), 0.02, "a character beside him not moved")
	assert_true(bystander.is_on_floor())

func test_hits_that_keep_coming_do_not_keep_him_down_past_the_cap() -> void:
	Tunables.set_value(&"ragdoll", &"max_limp_time", 3.0)
	ch.global_position = Vector3(_flat().x, _ground_y(_flat().x, _flat().z), _flat().z)
	ch.knockdown.knock_down(Vector3(300, 0, 0), ch.global_position + Vector3.UP)
	var ticks := 0
	var hits := 0
	while ch.knockdown.state == Knockdown.State.LIMP and _within(ticks, 4.0):
		if ticks % 30 == 29:                       # every quarter second, back and forth
			hits += 1
			ch.knockdown.knock_down(Vector3(200.0 if hits % 2 == 0 else -200.0, 60, 0),
				ch.knockdown.hips_position())
		await get_tree().physics_frame
		ticks += 1
	_log("hit every 0.25 s: seconds limp", ticks * TICK)
	assert_eq(ch.knockdown.state, Knockdown.State.GETTING_UP)
	assert_gt(hits, 9, "he was hit all the way through")
	assert_almost_eq(ticks * TICK, 3.0, 0.05, "the cap ended it, counted from the first hit")
	await _wait_for_standing(Tunables.f(&"ragdoll", &"get_up_time") + 0.1)

func test_knock_down_before_setup_says_so() -> void:
	var alone := Knockdown.new()
	add_child_autofree(alone)
	alone.knock_down(Vector3(500, 0, 0), Vector3.ZERO)
	assert_push_error("before setup")
	assert_eq(alone.state, Knockdown.State.STANDING)

# The cross street has a kerb along z = 5.4 and another along z = -5.4: road at 0.15 between
# them, sidewalk at 0.30 outside. He is always laid out with his head to +Z, so at the first
# kerb his head is towards the sidewalk and at the second towards the road.
func test_thrown_a_long_way_he_gets_up_where_he_lies_and_is_not_swung_out_from_where_he_was_hit() -> void:
	# The rig, and with it the skeleton's root bone, stays where he was knocked down while
	# the ragdoll flies. The get-up must start from his body alone: carried across from the
	# old place, the root would swing all of him metres out and back on the way up.
	var flat := Vector3(_flat().x, _ground_y(_flat().x, _flat().z), _flat().z)
	var skeleton := ch.rig.skeleton
	var pelvis := skeleton.find_bone("pelvis")
	var hits: Array[Vector3] = [Vector3(1500, 300, 0), Vector3(0, 300, -1500), Vector3(-1000, 300, 1000)]
	for hit in hits:
		ch.global_position = flat
		ch.facing_yaw = 1.0
		await wait_physics_frames(3)
		ch.receive_hit(hit, ch.global_position + Vector3.UP, self)
		var seen := {"strayed": 0.0, "step": 0.0, "last": Vector3.ZERO, "tick": 0, "updates": 0}
		var watch := func() -> void:
			if ch.knockdown.state != Knockdown.State.GETTING_UP:
				return
			var hips: Vector3 = (skeleton.global_transform * skeleton.get_bone_global_pose(pelvis)).origin
			var from_spot := hips - ch.global_position
			seen["strayed"] = maxf(seen["strayed"], Vector2(from_spot.x, from_spot.z).length())
			if seen["updates"] > 0:
				var ticks := maxi(Engine.get_physics_frames() - int(seen["tick"]), 1)
				seen["step"] = maxf(seen["step"], hips.distance_to(seen["last"]) / ticks)
			seen["last"] = hips
			seen["tick"] = Engine.get_physics_frames()
			seen["updates"] += 1
		skeleton.skeleton_updated.connect(watch)
		await _wait_for_standing(8.0)
		skeleton.skeleton_updated.disconnect(watch)
		var thrown := ch.global_position.distance_to(flat)
		gut.p("thrown %.1f m: while getting up his hips were never more than %.2f m (along the ground) from where he stood, and moved at most %.3f m in a tick" % [
			thrown, seen["strayed"], seen["step"]])
		assert_gt(thrown, 5.0, "he was thrown a long way")
		assert_gt(int(seen["updates"]), 100, "the get-up was watched")
		# The clip stands him 0.35 m from where his hips lay; nothing puts them further off.
		assert_lt(float(seen["strayed"]), 0.6, "his hips stay over where he lay and where he stands")
		assert_lt(float(seen["step"]), 0.08, "no pop")

const ROAD := 0.15
const SIDEWALK := 0.30
## The kerbs of the cross street run along X at z = +KERB_LINE and -KERB_LINE, the road
## between them. From the line the kerb's face slopes up over KERB_FACE to the sidewalk.
const KERB_LINE := 5.4
const KERB_FACE := 0.15
## A capsule standing on the road nearer the kerb line than this overlaps the face and is
## pushed out of it when it comes on (0.02 to 0.08 m in a tick; so is one standing on the
## face). That is not what these tests are about: they keep his standing point clear of it.
const KERB_POP_REACH := 0.14
## Where a ragdoll dropped across a kerb settles shifts by up to 0.10 m with whatever the
## physics engine did earlier in the run. Every layout is placed so that the joints its name
## speaks of and the point he stands on are at least 0.12 m clear of the kerb's edges when
## this script is run alone, and must come out at least this clear, whatever ran before.
const LAYOUT_CLEAR := 0.02

## Metres `point` is past the kerb line, away from the road: negative over the road, more
## than `KERB_FACE` over the sidewalk.
func _past_kerb_line(point: Vector3) -> float:
	return absf(point.z) - KERB_LINE

## Fails unless `point`, a part of him as he lay, is where the layout's name says, clear of
## the kerb's edges: over the "road", over the "sidewalk", past the kerb line at all ("kerb":
## over the face or the sidewalk), or short of the sidewalk ("off the sidewalk").
func _assert_lay(what: String, part: String, point: Vector3, where: String) -> void:
	var past := _past_kerb_line(point)
	var said := "%s: his %s lay over the %s" % [what, part, where]
	match where:
		"road":
			assert_lt(past, -LAYOUT_CLEAR, said)
			assert_almost_eq(_ground_y(point.x, point.z), ROAD, 0.01, said)
		"sidewalk":
			assert_gt(past, KERB_FACE + LAYOUT_CLEAR, said)
			assert_almost_eq(_ground_y(point.x, point.z), SIDEWALK, 0.01, said)
		"kerb":
			assert_gt(past, LAYOUT_CLEAR, said)
		"off the sidewalk":
			assert_lt(past, KERB_FACE - LAYOUT_CLEAR, "%s: his %s lay off the sidewalk" % [what, part])
		_:
			fail_test("no such place: %s" % where)

## Lays him out, watches him get up and asserts it is clean. `lies` says where the parts of
## him it names ("head", "hips", "feet", "hands") must be lying when the get-up begins (see
## `_assert_lay`), so each layout is the one its name says; empty for no check, and then
## nothing is asked of where he stands either.
func _assert_gets_up_cleanly(what: String, roll_deg: float, hips_over: Vector3,
		pose: StringName = &"lay", lies: Dictionary = {}, yaw_deg: float = 0.0) -> void:
	var seen := await _watch_get_up(roll_deg, hips_over, pose, yaw_deg)
	gut.p("%s: furthest any joint sank %.3f m (%s), a toe %.3f m; largest move in one tick %.3f m (%s); first frame %.3f m" % [
		what, seen[0], _sank, _toe_sank, seen[1], _popped, seen[2]])
	if not lies.is_empty():
		gut.p("    lay, metres past the kerb line: head %.2f, hips %.2f, feet %.2f, hands %.2f and %.2f; stood %.2f past it on ground %.2f, %.2f m from his hips" % [
			_past_kerb_line(_lay_head), _past_kerb_line(_lay_hips), _past_kerb_line(_lay_feet),
			_past_kerb_line(_lay_hands[0]), _past_kerb_line(_lay_hands[1]),
			_past_kerb_line(ch.global_position), ch.global_position.y, seen[3]])
		var parts := {"head": [_lay_head], "hips": [_lay_hips], "feet": [_lay_feet], "hands": _lay_hands}
		for part: String in lies:
			for point: Vector3 in parts[part]:
				_assert_lay(what, part, point, lies[part])
		var stood := _past_kerb_line(ch.global_position)
		assert_true(stood < -(KERB_POP_REACH + LAYOUT_CLEAR) or stood > KERB_FACE + LAYOUT_CLEAR,
			"%s: he stood clear of the kerb's face (%.2f m past the kerb line)" % [what, stood])
	assert_gt(seen[0], -0.01, "%s: no joint under the surface beneath it (%s)" % [what, _sank])
	assert_lt(seen[1], 0.08, "%s: no pop" % what)
	assert_lt(seen[2], 0.01, "%s: the get-up starts in the pose he lay in" % what)

func test_across_a_kerb_hips_on_the_sidewalk_legs_over_the_road() -> void:
	assert_almost_eq(_ground_y(-36, 5.0), ROAD, 0.01, "road")
	assert_almost_eq(_ground_y(-36, 6.0), SIDEWALK, 0.01, "sidewalk")
	var lies := {"head": "sidewalk", "hips": "sidewalk", "feet": "road"}
	await _assert_gets_up_cleanly("kerb, legs over the road, face down", 180.0, Vector3(-36, 0, 5.90), &"lay", lies)
	await _assert_gets_up_cleanly("kerb, legs over the road, on his back", 0.0, Vector3(-40, 0, 5.90), &"lay", lies)
	await _assert_gets_up_cleanly("kerb, legs over the road, on his side", 90.0, Vector3(-44, 0, 5.90), &"lay", lies)

func test_across_a_kerb_hips_on_the_road_chest_over_the_kerb() -> void:
	# From his hips to his head is 0.45 m, and between where a capsule can stand on the road
	# and the sidewalk are 0.29 m of kerb: with his hips well clear of that on the road, his
	# head is over the kerb's face or just past it.
	var lies := {"head": "kerb", "hips": "road", "feet": "road"}
	await _assert_gets_up_cleanly("kerb, chest over the kerb, face down", 180.0, Vector3(-28, 0, 5.12), &"lay", lies)
	await _assert_gets_up_cleanly("kerb, chest over the kerb, on his back", 0.0, Vector3(-32, 0, 5.12), &"lay", lies)
	await _assert_gets_up_cleanly("kerb, chest over the kerb, on his side", 90.0, Vector3(-44, 0, 5.12), &"lay", lies)

func test_across_a_kerb_head_over_the_road() -> void:
	assert_almost_eq(_ground_y(-36, -5.0), ROAD, 0.01, "road")
	assert_almost_eq(_ground_y(-36, -6.0), SIDEWALK, 0.01, "sidewalk")
	var on_sidewalk := {"head": "road", "hips": "sidewalk", "feet": "sidewalk"}
	await _assert_gets_up_cleanly("kerb, head over the road, on his back", 0.0, Vector3(-36, 0, -5.72), &"lay", on_sidewalk)
	await _assert_gets_up_cleanly("kerb, head over the road, face down", 180.0, Vector3(-40, 0, -5.72), &"lay", on_sidewalk)
	var on_road := {"head": "road", "hips": "road", "feet": "sidewalk"}
	await _assert_gets_up_cleanly("kerb, feet over the sidewalk, on his back", 0.0, Vector3(-28, 0, -5.05), &"lay", on_road)
	await _assert_gets_up_cleanly("kerb, feet over the sidewalk, face down", 180.0, Vector3(-32, 0, -5.05), &"lay", on_road)

func test_along_a_kerb_on_his_back_no_hand_goes_under_it() -> void:
	# Head, hips and feet on the road, one hand by the kerb line; or all of him on the
	# sidewalk. Under his hips and where he would stand the ground is level, but the `get_up`
	# clip spreads his hands wider than he lies and puts them on the level of his feet: under
	# the kerb, or in the air beyond the sidewalk's edge.
	var on_road := {"head": "road", "hips": "road", "feet": "road", "hands": "off the sidewalk"}
	await _assert_gets_up_cleanly("along the kerb on the road, head to +X", 0.0, Vector3(-36, 0, 5.10), &"lay", on_road, 90.0)
	await _assert_gets_up_cleanly("along the kerb on the road, head to -X", 0.0, Vector3(-40, 0, 5.10), &"lay", on_road, -90.0)
	var on_sidewalk := {"head": "sidewalk", "hips": "sidewalk", "feet": "sidewalk", "hands": "sidewalk"}
	await _assert_gets_up_cleanly("along the kerb on the sidewalk, head to +X", 0.0, Vector3(-28, 0, 6.05), &"lay", on_sidewalk, 90.0)
	await _assert_gets_up_cleanly("along the kerb on the sidewalk, head to -X", 0.0, Vector3(-32, 0, 6.05), &"lay", on_sidewalk, -90.0)

func test_the_get_up_clip_keeps_every_joint_within_the_reach_the_floor_is_checked_over() -> void:
	# `Knockdown.CLIP_REACH` is where the ground is looked at before the clip is used. If
	# the clip is ever replaced by one that reaches further, this says so.
	var flat := Vector3(_flat().x, _ground_y(_flat().x, _flat().z), _flat().z)
	ch.global_position = flat
	ch.facing_yaw = 0.0
	await wait_physics_frames(3)
	ch.rig.play(&"get_up", 0.0)
	var skeleton := ch.rig.skeleton
	var reach := Knockdown.CLIP_REACH
	var low := Vector2(INF, INF)
	var high := -low
	for tick in 300:      # the clip is shorter than this, and then holds its last pose
		await get_tree().physics_frame
		for bone in skeleton.get_bone_count():
			var joint := ch.rig.global_transform.affine_inverse() \
				* skeleton.global_transform * skeleton.get_bone_global_pose(bone).origin
			low = low.min(Vector2(joint.x, joint.z))
			high = high.max(Vector2(joint.x, joint.z))
	gut.p("the clip takes its joints from x %.2f to %.2f and from z %.2f to %.2f about where he stands" % [
		low.x, high.x, low.y, high.y])
	assert_gt(high.y - low.y, 1.0, "the clip was watched: lying down, he is longer than this")
	assert_true(reach.has_point(low) and reach.has_point(high),
		"every joint stays within CLIP_REACH %s" % reach)

func test_on_his_back_on_the_hill_he_still_gets_up_with_the_clip() -> void:
	# A slope is one floor. The rule that keeps the clip off kerbs and steps must not take
	# it off the hill.
	var up_hill := _ground_y(0, -41.0) - _ground_y(0, -40.0)
	assert_gt(up_hill, 0.05, "the road climbs here")
	var seen := await _watch_get_up(0.0, Vector3(0, 0, -40))
	gut.p("hill, on his back: furthest any joint sank %.3f m (%s), a toe %.3f m; largest move in one tick %.3f m (%s); stood %.3f m from his hips" % [
		seen[0], _sank, _toe_sank, seen[1], _popped, seen[3]])
	assert_gt(seen[3], 0.15, "got up with the clip, which stands him towards his feet")
	assert_gt(seen[0], -0.01, "no joint under the road (%s)" % _sank)
	assert_lt(seen[1], 0.08, "no pop")
	assert_lt(seen[2], 0.01, "the get-up starts in the pose he lay in")

func test_folded_up_he_gets_up_cleanly_on_the_flat_and_at_a_kerb() -> void:
	# Bent at the hips and knees as if sitting, then dropped on his side or upside down.
	await _assert_gets_up_cleanly("folded, on his side, flat", 90.0, _flat(), &"sit")
	await _assert_gets_up_cleanly("folded, upside down, flat", 180.0, _flat() + Vector3(4, 0, 0), &"sit")
	var beside := {"head": "road", "hips": "road", "feet": "road"}
	await _assert_gets_up_cleanly("folded, on his side, on the road beside the kerb", -90.0, Vector3(-40, 0, 5.05), &"sit", beside)
	# Folded, he is too short to have his hips well onto the sidewalk and his feet well out
	# over the road (and nearer the edge he slides off it): his feet are past the edge.
	var across := {"head": "sidewalk", "hips": "sidewalk", "feet": "off the sidewalk"}
	await _assert_gets_up_cleanly("folded, on his side, hips on the sidewalk, feet past its edge", 90.0, Vector3(-36, 0, 5.80), &"sit", across)
