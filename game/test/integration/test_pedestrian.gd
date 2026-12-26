extends GutTest
## Pedestrians on their routes, and what they do about being hit.

const TICK := 1.0 / 120.0
## Down and up again takes at most `max_limp_time` + `get_up_time`.
const KNOCKDOWN_CAP := 6.0 + 1.4 + 0.5
## Level open ground, far from every kerb, prop and slope.
const OPEN := Vector3(0, 0, 22)
const STAGGER := Vector3(200, 0, 0)
const KNOCKDOWN := Vector3(460, 0, 0)

var area: TestArea
var player: Player
## Stands on the open ground 1.5 m from the player, with a square route around him.
var ped: Pedestrian


func before_each() -> void:
	Tunables.reset_to_defaults()
	area = TestArea.new()
	add_child_autofree(area)
	area.build()
	player = Player.new()
	player.use_input = false
	player.position = OPEN + Vector3(-1.5, 0, 0)
	area.add_child(player)
	ped = _pedestrian(OPEN, PackedVector3Array([
		OPEN, OPEN + Vector3(7, 0, 0), OPEN + Vector3(7, 0, 7), OPEN + Vector3(0, 0, 7)]))
	await wait_physics_frames(5)


func after_all() -> void:
	Tunables.reset_to_defaults()


func _pedestrian(at: Vector3, route: PackedVector3Array, index: int = 0) -> Pedestrian:
	var who := Pedestrian.new()
	who.rng.seed = 5
	who.route = route
	who.route_index = index
	who.position = at
	area.add_child(who)
	return who


## Moves the test to one of the area's own routes: `ped` is a new one, at point `index` of it.
func _use_area_route(which: int, index: int) -> void:
	area.remove_child(ped)
	ped.queue_free()
	var route := area.pedestrian_routes()[which]
	ped = _pedestrian(route[index], route, index)
	await wait_physics_frames(5)


func _hit(impulse: Vector3, source: Node = player) -> void:
	ped.receive_hit(impulse, ped.global_position + Vector3.UP, source)


## Hits `ped`, makes him react with `reaction`, and waits out the stagger.
func _provoke(reaction: Pedestrian.Reaction, source: Node = player) -> void:
	ped.forced_reaction = reaction
	_hit(STAGGER, source)
	await wait_physics_frames(int(0.6 * 120) + 10)


## Waits until `done` returns true; fails the test after `max_s`. Returns the seconds waited.
func _wait_until(done: Callable, max_s: float, what: String) -> float:
	var ticks := 0
	while not done.call():
		if ticks * TICK > max_s:
			fail_test("%s: not after %.1f s" % [what, max_s])
			break
		await get_tree().physics_frame
		ticks += 1
	return ticks * TICK


func _wait_for_mode(mode: Pedestrian.Mode, max_s: float) -> float:
	return await _wait_until(func() -> bool: return ped.mode == mode, max_s, "mode %d" % mode)


func _wait_for_standing(who: CharacterBase = ped) -> void:
	await _wait_until(func() -> bool: return who.knockdown.state == Knockdown.State.STANDING,
		KNOCKDOWN_CAP, "standing")


## Metres a second over the ground, by position, over the next `seconds`.
func _flat_speed(who: CharacterBase, seconds: float = 1.0) -> float:
	var length := 0.0
	var last := who.global_position
	var ticks := int(seconds * 120)
	for i in ticks:
		await get_tree().physics_frame
		length += _flat(who.global_position, last)
		last = who.global_position
	return length / (ticks * TICK)


func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


## Metres from `who` to the nearest leg of his route.
func _distance_to_route(who: Pedestrian) -> float:
	var nearest := INF
	for i in who.route.size():
		var on_leg := Geometry3D.get_closest_point_to_segment(who.global_position,
			who.route[i], who.route[(i + 1) % who.route.size()])
		nearest = minf(nearest, _flat(on_leg, who.global_position))
	return nearest


func _faces(who: CharacterBase, at: Vector3) -> bool:
	var to := at - who.global_position
	return absf(angle_difference(who.facing_yaw, atan2(-to.x, -to.z))) < deg_to_rad(5.0)


# --- The plan's tests

func test_follows_its_route_in_order() -> void:
	await _use_area_route(0, 0)
	var seen: Array[int] = []
	for i in 120 * 40:
		await get_tree().physics_frame
		if not seen.has(ped.route_index):
			seen.append(ped.route_index)
		if seen.size() >= 3:
			break
	assert_eq(seen, [1, 2, 3] as Array[int])
	assert_almost_eq(await _flat_speed(ped), 1.3, 0.25)

func test_returns_to_route_after_being_moved() -> void:
	await _use_area_route(0, 1)
	ped.global_position += Vector3(6, 0.2, 4)
	await wait_physics_frames(5)
	assert_gt(_distance_to_route(ped), 1.5)
	await wait_physics_frames(120 * 15)
	assert_lt(_distance_to_route(ped), 1.5)

func test_yell_shows_a_bark_then_resumes() -> void:
	assert_false(ped.bark_label.visible)
	ped.forced_reaction = Pedestrian.Reaction.YELL
	_hit(STAGGER)
	await wait_physics_frames(int(0.6 * 120) + 10)
	assert_eq(ped.mode, Pedestrian.Mode.YELLING)
	assert_true(ped.bark_label.visible)
	assert_gt(ped.bark_label.text.length(), 0)
	await wait_physics_frames(int(2.5 * 120) + 30)
	assert_eq(ped.mode, Pedestrian.Mode.ROUTE)
	assert_false(ped.bark_label.visible)

func test_back_away_increases_distance() -> void:
	ped.forced_reaction = Pedestrian.Reaction.BACK_AWAY
	var d0 := ped.global_position.distance_to(player.global_position)
	_hit(STAGGER)
	await wait_physics_frames(120 * 6)
	assert_gt(ped.global_position.distance_to(player.global_position), d0 + 3.0)

func test_shove_back_staggers_the_player_but_never_knocks_him_down() -> void:
	ped.forced_reaction = Pedestrian.Reaction.SHOVE_BACK
	Tunables.set_value(&"npc", &"shove_back_scale", 1.5)      # 570 N.s, above the knockdown line
	watch_signals(player)
	watch_signals(player.knockdown)
	watch_signals(ped.attacker)
	_hit(STAGGER)
	await wait_physics_frames(120 * 8)
	assert_signal_emitted(player, "staggered")
	assert_eq(player.knockdown.state, Knockdown.State.STANDING)
	assert_signal_not_emitted(player.knockdown, "went_limp")
	assert_signal_emit_count(ped.attacker, "hit_landed", 1)    # through the Attacker, and once
	assert_almost_eq((get_signal_parameters(ped.attacker, "hit_landed")[1] as Vector3).length(), 570.0, 1.0)

func test_reacts_after_getting_up_from_a_knockdown() -> void:
	ped.forced_reaction = Pedestrian.Reaction.YELL
	_hit(KNOCKDOWN)
	assert_eq(ped.knockdown.state, Knockdown.State.LIMP)
	assert_false(ped.bark_label.visible, "nobody yells while limp")
	await _wait_for_standing()
	await wait_physics_frames(10)
	assert_eq(ped.mode, Pedestrian.Mode.YELLING)

func test_barks_contain_enough_lines() -> void:
	var lines: Array = JSON.parse_string(FileAccess.get_file_as_string("res://data/barks.json"))
	assert_gte(lines.size(), 12)
	for line: Variant in lines:
		assert_true(line is String and not (line as String).strip_edges().is_empty())


# --- Routes

func test_walks_from_the_street_up_the_hill() -> void:
	await _use_area_route(1, 2)
	await _wait_until(func() -> bool: return ped.route_index == 6, 40.0, "up the hill")
	assert_lt(_distance_to_route(ped), 0.5)
	assert_gt(ped.global_position.y, 2.5)

func test_walks_round_the_corner_of_a_house_and_not_into_it() -> void:
	await _use_area_route(1, 7)
	area.remove_child(ped)
	ped.position = Vector3(17, 0, -30)    # behind the houses; the corner in his way is at (14, -10)
	area.add_child(ped)
	ped.route_index = 8                     # up the hill, on its other side
	var is_round := func() -> bool: return ped.global_position.x < 12.0
	await _wait_until(is_round, 45.0, "round the corner")
	assert_true(is_round.call())

func test_goes_back_to_the_first_point_after_the_last() -> void:
	await _use_area_route(0, 17)
	await _wait_until(func() -> bool: return ped.route_index == 1, 10.0, "round the loop")
	assert_eq(ped.route_index, 1)

func test_without_a_route_he_stands_where_he_is() -> void:
	ped.route = PackedVector3Array()
	await wait_physics_frames(60)
	var from := ped.global_position
	await wait_physics_frames(120)
	assert_lt(_flat(ped.global_position, from), 0.01)
	await _provoke(Pedestrian.Reaction.YELL)
	assert_eq(ped.mode, Pedestrian.Mode.YELLING)
	await _wait_for_mode(Pedestrian.Mode.ROUTE, 3.0)

func test_walk_speed_applies_while_walking() -> void:
	await wait_physics_frames(60)
	Tunables.set_value(&"npc", &"walk_speed", 2.0)
	await wait_physics_frames(60)
	assert_almost_eq(await _flat_speed(ped), 2.0, 0.1)

func test_resumes_at_the_nearest_route_point() -> void:
	await _wait_until(func() -> bool: return ped.route_index == 1, 2.0, "under way")
	ped.global_position = OPEN + Vector3(1, 0, 6)
	await _provoke(Pedestrian.Reaction.YELL)
	await _wait_for_mode(Pedestrian.Mode.ROUTE, 3.0)
	assert_eq(ped.route_index, 3)


# --- Things in his way

## Sends `ped` down an 8 m stretch of open ground and gives him 5 s more than it takes.
func _walk_the_stretch() -> void:
	ped.route = PackedVector3Array([OPEN + Vector3(8, 0, 0), OPEN])
	ped.route_index = 0
	await _wait_until(func() -> bool: return ped.route_index == 1, 8.0 / 1.3 + 5.0, "walked the stretch")
	assert_eq(ped.route_index, 1)

func test_two_who_meet_head_on_pass_each_other() -> void:
	var other := _pedestrian(OPEN + Vector3(8, 0, 0), PackedVector3Array([OPEN, OPEN + Vector3(8, 0, 0)]))
	await _walk_the_stretch()
	await wait_physics_frames(60)
	assert_eq(other.route_index, 1)

func test_walks_round_someone_standing_in_his_way() -> void:
	player.global_position = OPEN + Vector3(4, 0, 0)
	await _walk_the_stretch()
	assert_almost_eq(player.global_position, OPEN + Vector3(4, 0, 0), Vector3.ONE * 0.02)

func test_walks_round_props_and_parked_cars() -> void:
	for what: String in ["cone", "trash_can", "chair", "car"]:
		var body: PhysicsBody3D
		if what == "car":
			body = StaticBody3D.new()
			body.collision_layer = Layers.VEHICLE
			var shape := CollisionShape3D.new()
			var box := BoxShape3D.new()
			box.size = Vector3(1.8, 1.4, 4.5)
			shape.shape = box
			body.add_child(shape)
			body.position = OPEN + Vector3(4, 0.8, 0.5)
		else:
			var prop := LooseProp.make(what)
			prop.position = OPEN + Vector3(4, prop.half_height + 0.005, 0)
			body = prop
		area.add_child(body)
		ped.global_position = OPEN
		await wait_physics_frames(5)
		await _walk_the_stretch()
		area.remove_child(body)
		body.queue_free()

func test_goes_on_to_the_next_point_if_someone_is_standing_on_this_one() -> void:
	player.global_position = OPEN + Vector3(8, 0, 0)
	await _walk_the_stretch()

func test_passes_someone_on_the_hill_without_stepping_off_it() -> void:
	await _use_area_route(1, 6)
	# Up the outer edge: there is no room to pass on the right, where he would rather go.
	var edge := PackedVector3Array()
	for point in ped.route:
		edge.append(Vector3(6.6, point.y, point.z))
	ped.route = edge
	ped.global_position = edge[6]
	player.global_position = edge[7].lerp(edge[6], 0.6) + Vector3.UP * 0.05
	var furthest_out := 0.0
	for i in 120 * 13:
		await get_tree().physics_frame
		furthest_out = maxf(furthest_out, ped.global_position.x)
		if ped.route_index == 8:
			break
	assert_eq(ped.route_index, 8)
	assert_lt(furthest_out, TestArea.STREET_HALF)


# --- Reactions

func test_faces_whoever_hit_him_while_yelling() -> void:
	await _wait_until(func() -> bool: return ped.route_index == 1, 2.0, "under way")
	await wait_physics_frames(60)
	assert_false(_faces(ped, player.global_position))
	await _provoke(Pedestrian.Reaction.YELL)
	await wait_physics_frames(60)
	assert_true(_faces(ped, player.global_position))

func test_backs_away_the_set_distance_and_yells() -> void:
	Tunables.set_value(&"npc", &"back_away_distance", 4.0)
	await _provoke(Pedestrian.Reaction.BACK_AWAY)
	assert_eq(ped.mode, Pedestrian.Mode.BACKING_AWAY)
	assert_true(ped.bark_label.visible)
	var from := ped.global_position
	await _wait_for_mode(Pedestrian.Mode.ROUTE, 8.0)
	assert_almost_eq(ped.global_position.x - from.x, 4.0, 0.3)
	assert_almost_eq(ped.global_position.z, from.z, 0.3)

func test_the_default_shove_back_lands_on_the_player_who_hit_him_from_behind() -> void:
	ped.facing_yaw = PI / -2.0    # his back to the player
	watch_signals(ped.attacker)
	await _provoke(Pedestrian.Reaction.SHOVE_BACK)
	await _wait_for_mode(Pedestrian.Mode.ROUTE, 6.0)
	assert_signal_emit_count(ped.attacker, "hit_landed", 1)
	var hit: Array = get_signal_parameters(ped.attacker, "hit_landed")
	assert_eq(hit[0], player)
	assert_almost_eq((hit[1] as Vector3).length(), 380.0 * 0.7, 1.0)

func test_walks_up_to_the_approach_distance_before_shoving() -> void:
	for approach: float in [0.5, 1.0, 1.4]:    # 0.5 is nearer than two capsules can stand
		Tunables.set_value(&"npc", &"shove_back_approach", approach)
		player.global_position = ped.global_position + Vector3(-4, 0, 0)
		await wait_physics_frames(5)
		await _provoke(Pedestrian.Reaction.SHOVE_BACK)
		await _wait_until(func() -> bool: return ped.attacker.phase == Attacker.Phase.WINDUP,
			8.0, "shoves at %.1f" % approach)
		assert_almost_eq(_flat(ped.global_position, player.global_position), maxf(approach, 0.65), 0.1)
		await _wait_for_mode(Pedestrian.Mode.ROUTE, 3.0)

func test_yells_instead_if_the_offender_is_out_of_range_or_not_a_person() -> void:
	await _provoke(Pedestrian.Reaction.SHOVE_BACK, area)
	assert_eq(ped.mode, Pedestrian.Mode.YELLING)
	player.global_position = ped.global_position + Vector3(-9, 0, 0)
	await wait_physics_frames(5)
	await _provoke(Pedestrian.Reaction.SHOVE_BACK)
	assert_eq(ped.mode, Pedestrian.Mode.YELLING)

func test_gives_up_the_shove_when_the_offender_is_no_longer_there_to_shove() -> void:
	for how: String in ["runs off", "is knocked down", "drives off"]:
		player.global_position = ped.global_position + Vector3(-6, 0, 0)
		player.vehicle = null
		await wait_physics_frames(5)
		await _provoke(Pedestrian.Reaction.SHOVE_BACK)
		assert_eq(ped.mode, Pedestrian.Mode.SHOVING_BACK, how)
		match how:
			"runs off": player.global_position += Vector3(-6, 0, 0)
			"is knocked down": player.receive_hit(Vector3(0, 0, -400), player.global_position + Vector3.UP, self)
			"drives off": player.vehicle = area
		await wait_physics_frames(5)
		assert_eq(ped.mode, Pedestrian.Mode.YELLING, how)
		await _wait_for_mode(Pedestrian.Mode.ROUTE, 3.0)
		await _wait_for_standing(player)

## Sets `ped` after the player, who stays 5 m ahead of him and in range for ever.
func _start_hopeless_chase() -> void:
	Tunables.set_value(&"player", &"walk_speed", 1.3)
	Tunables.set_value(&"npc", &"shove_back_range", 6.0)
	ped.global_position = Vector3(-60, 0, 22)
	player.global_position = Vector3(-55, 0, 22)
	player.camera_yaw = -90.0
	await wait_physics_frames(5)
	ped.forced_reaction = Pedestrian.Reaction.SHOVE_BACK
	ped.react_to(player)
	player.intent.move = Vector2(0, 1)
	await wait_physics_frames(120)
	assert_eq(ped.mode, Pedestrian.Mode.SHOVING_BACK)

func test_gives_up_on_someone_he_cannot_catch() -> void:
	await _start_hopeless_chase()
	var more := await _wait_for_mode(Pedestrian.Mode.YELLING, 12.0)
	assert_almost_eq(1.0 + more, 2.0 * 6.0 / 1.3, 0.2)

func test_less_patience_ends_a_chase_under_way_sooner() -> void:
	await _start_hopeless_chase()
	Tunables.set_value(&"npc", &"patience", 1.0)
	var more := await _wait_for_mode(Pedestrian.Mode.YELLING, 12.0)
	assert_almost_eq(1.0 + more, 1.0 * 6.0 / 1.3, 0.2)

func test_copes_with_every_kind_of_offender() -> void:
	for reaction: int in Pedestrian.Reaction.values():
		for offender: Node in [self, null, ped, area]:
			await _provoke(reaction, offender)
			assert_true(ped.global_position.is_finite())
			await _wait_for_mode(Pedestrian.Mode.ROUTE, 10.0)

func test_copes_with_an_offender_who_is_freed() -> void:
	for reaction: int in Pedestrian.Reaction.values():
		var other := CharacterBase.new()
		other.position = ped.global_position + Vector3(-3, 0, 0)
		area.add_child(other)
		await _provoke(reaction, other)
		assert_ne(ped.mode, Pedestrian.Mode.ROUTE)
		other.free()
		await _wait_for_mode(Pedestrian.Mode.ROUTE, 10.0)

func test_copes_with_an_offender_freed_while_he_is_down() -> void:
	var other := CharacterBase.new()
	other.position = ped.global_position + Vector3(-3, 0, 0)
	area.add_child(other)
	ped.forced_reaction = Pedestrian.Reaction.SHOVE_BACK
	_hit(KNOCKDOWN, other)
	other.free()
	await _wait_for_standing()
	await wait_physics_frames(10)
	assert_eq(ped.mode, Pedestrian.Mode.YELLING)

func test_blames_whoever_knocked_him_down_not_a_tap_while_he_lay_there() -> void:
	var other := CharacterBase.new()
	other.position = ped.global_position + Vector3(4, 0, 4)
	area.add_child(other)
	ped.forced_reaction = Pedestrian.Reaction.YELL
	_hit(KNOCKDOWN)
	await wait_physics_frames(30)
	_hit(Vector3(50, 0, 0), other)
	await _wait_for_standing()
	await wait_physics_frames(80)
	assert_true(_faces(ped, player.global_position))

func test_reacts_to_being_run_into() -> void:
	var car := RigidBody3D.new()
	car.mass = 1450.0
	car.freeze = true
	car.collision_layer = 0
	car.add_to_group(&"vehicle")
	car.position = ped.global_position + Vector3(-4, 1, 0)
	area.add_child(car)
	ped.forced_reaction = Pedestrian.Reaction.YELL
	ped.receive_impact(Vector3(1, 0, 0), ped.global_position + Vector3.UP, car)
	assert_eq(ped.mode, Pedestrian.Mode.YELLING)
	ped.receive_impact(Vector3(6, 0, 0), ped.global_position + Vector3.UP, car)
	assert_eq(ped.knockdown.state, Knockdown.State.LIMP)
	await _wait_for_standing()
	await wait_physics_frames(80)
	assert_eq(ped.mode, Pedestrian.Mode.YELLING)
	assert_true(_faces(ped, car.global_position))

func test_hit_again_he_starts_a_new_reaction_from_any_mode() -> void:
	player.global_position += Vector3(-3, 0, 0)    # far enough to be still walking up to him
	for reaction: int in Pedestrian.Reaction.values():
		await _provoke(reaction)
		var mode := ped.mode
		assert_ne(mode, Pedestrian.Mode.ROUTE)
		await _provoke(Pedestrian.Reaction.YELL)
		assert_eq(ped.mode, Pedestrian.Mode.YELLING, "after mode %d" % mode)
		assert_true(ped.bark_label.visible)
		await _wait_for_mode(Pedestrian.Mode.ROUTE, 3.0)

func test_knocked_down_in_any_mode_he_goes_quiet_and_reacts_once_up() -> void:
	player.global_position += Vector3(-3, 0, 0)
	for reaction: int in Pedestrian.Reaction.values():
		await _provoke(reaction)
		_hit(KNOCKDOWN)
		assert_false(ped.bark_label.visible)
		assert_eq(ped.mode, Pedestrian.Mode.ROUTE)
		assert_eq(ped.attacker.phase, Attacker.Phase.IDLE)
		ped.forced_reaction = Pedestrian.Reaction.YELL
		await _wait_for_standing()
		await wait_physics_frames(10)
		assert_eq(ped.mode, Pedestrian.Mode.YELLING)
		await _wait_for_mode(Pedestrian.Mode.ROUTE, 3.0)

func test_walks_on_after_getting_up() -> void:
	ped.forced_reaction = Pedestrian.Reaction.YELL
	_hit(KNOCKDOWN)
	await _wait_for_standing()
	await _wait_for_mode(Pedestrian.Mode.ROUTE, 4.0)
	await wait_physics_frames(120)
	assert_almost_eq(await _flat_speed(ped, 0.5), 1.3, 0.25)

func test_gets_up_under_the_man_who_floored_him_and_still_shoves_him() -> void:
	ped.forced_reaction = Pedestrian.Reaction.SHOVE_BACK
	watch_signals(ped.attacker)
	_hit(KNOCKDOWN)
	await _wait_until(func() -> bool: return ped.knockdown.state == Knockdown.State.GETTING_UP, 7.0, "rising")
	player.global_position = ped.global_position + Vector3(-0.2, 0, 0)
	await _wait_for_standing()
	assert_eq(ped.mode, Pedestrian.Mode.SHOVING_BACK)
	await _wait_for_mode(Pedestrian.Mode.ROUTE, 3.0)
	assert_signal_emit_count(ped.attacker, "hit_landed", 1)
	assert_gt(_flat(ped.global_position, player.global_position), 0.63)

func test_bark_time_applies_to_a_bark_already_showing() -> void:
	await _provoke(Pedestrian.Reaction.YELL)
	Tunables.set_value(&"npc", &"bark_time", 0.5)
	await wait_physics_frames(3)
	assert_false(ped.bark_label.visible)
	assert_eq(ped.mode, Pedestrian.Mode.ROUTE)

func test_plans_his_way_afresh_from_where_he_got_up() -> void:
	# He gets up a few metres further on, still bound for the same point.
	await _use_area_route(0, 2)
	ped.global_position = Vector3(-37, 0.3, 5.75)
	ped.route_index = 2    # he stood on it, and had gone on to the next
	await wait_physics_frames(30)
	ped.forced_reaction = Pedestrian.Reaction.YELL
	_hit(Vector3(0, 0, 460))
	await _wait_until(func() -> bool: return ped.knockdown.state == Knockdown.State.GETTING_UP, 7.0, "rising")
	ped.global_position = Vector3(-33, 0.3, 5.75)
	await _wait_for_standing()
	await _wait_for_mode(Pedestrian.Mode.ROUTE, 4.0)
	assert_eq(ped.route_index, 2)
	await wait_physics_frames(2)
	var path := ped._agent.get_current_navigation_path()
	assert_lt(_flat(path[0], ped.global_position), 0.5, "the path starts where he is")

func test_never_backs_off_the_edge_of_the_hill() -> void:
	await _use_area_route(1, 8)    # 12 m up, 1.3 m from the drop
	ped.forced_reaction = Pedestrian.Reaction.BACK_AWAY
	player.global_position = ped.global_position + Vector3(-1.5, 0, 0)
	await wait_physics_frames(5)
	_hit(Vector3(50, 0, 0))
	var furthest_out := 0.0
	var below_path := 0.0
	for i in 120 * 7:
		await get_tree().physics_frame
		furthest_out = maxf(furthest_out, ped.global_position.x)
		below_path = maxf(below_path, area._hill_y(ped.global_position.z) - ped.global_position.y)
	gut.p("furthest out %.2f m, the drop is at %.2f" % [furthest_out, TestArea.STREET_HALF])
	assert_gt(furthest_out, 6.1, "he did back away")
	assert_lt(furthest_out, TestArea.STREET_HALF)
	assert_lt(below_path, 0.3)

func test_backed_against_a_wall_he_stops_and_yells() -> void:
	var wall_z := area._hill_top_z() - TestArea.TOP_LANDING - TestArea.APRON
	ped.global_position = Vector3(40, 0, wall_z + 2.0)
	player.global_position = ped.global_position + Vector3(0, 0, 1.5)
	await wait_physics_frames(5)
	ped.forced_reaction = Pedestrian.Reaction.BACK_AWAY
	_hit(Vector3(0, 0, -50))
	assert_eq(ped.mode, Pedestrian.Mode.BACKING_AWAY)
	await _wait_for_mode(Pedestrian.Mode.YELLING, 2.0)
	gut.p("stopped %.2f m from the wall" % (ped.global_position.z - wall_z))
	assert_between(ped.global_position.z - wall_z, 0.4, 1.8)
	await wait_physics_frames(60)
	assert_true(ped.bark_label.visible)
	assert_true(_faces(ped, player.global_position))
	await _wait_for_mode(Pedestrian.Mode.ROUTE, 2.0)

func test_random_reactions_follow_the_weights() -> void:
	var modes := {
		&"react_yell_weight": Pedestrian.Mode.YELLING,
		&"react_back_away_weight": Pedestrian.Mode.BACKING_AWAY,
		&"react_shove_back_weight": Pedestrian.Mode.SHOVING_BACK,
	}
	for only: StringName in modes:
		for key: StringName in modes:
			Tunables.set_value(&"npc", key, 1.0 if key == only else 0.0)
		_hit(STAGGER)
		assert_eq(ped.mode, modes[only], only)

func test_a_pedestrian_can_floor_another_but_not_the_player() -> void:
	assert_false(player.can_be_knocked_down_by(ped))
	assert_true(player.can_be_knocked_down_by(self))
	assert_true(player.can_be_knocked_down_by(null))
	assert_true(ped.can_be_knocked_down_by(ped))
	assert_true(ped.can_be_knocked_down_by(player))


# --- Beside the hill

## The mesh used to lead over the hill's low sides at its toe, and from the steps onto the hill's
## sidewalk where the two are not level (below the landing, and at its north end): further up than
## anyone can step. A pedestrian knocked off the
## hill walked into one of those places and stood there for good. Each of these is put down beside
## the hill, alone, and sent to one point of the hill route: he has to get there, not near it.
func test_put_down_beside_the_hill_he_reaches_the_route_point_he_is_sent_to() -> void:
	var route := area.pedestrian_routes()[1]
	var walks: Array[Array] = [
		["from the alley before the steps to route point 12", Vector3(8.1, 0.05, -15.0), 12],
		["from the alley before the steps to route point 10, by the steps", Vector3(8.1, 0.05, -18.0), 10],
		["from west of the hill's toe to route point 4", Vector3(-9.0, 0.05, -9.0), 4],
		["from west of the hill's toe to route point 5", Vector3(-9.0, 0.05, -8.5), 5],
		["from open ground east of the toe to route point 6", Vector3(9.5, 0.05, -8.5), 6],
		["from open ground east of the toe to route point 13", Vector3(9.5, 0.05, -8.5), 13],
		# The landing's north end, where the sidewalk beside it is already 0.18 m higher: he used
		# to be led into the corner of the landing's railing and that edge.
		["from the north end of the steps' landing to route point 8, up the hill", Vector3(8.1, 6.02, -33.6), 8],
		["from the north end of the landing, by the sidewalk, to route point 10", Vector3(7.6, 6.02, -33.7), 10],
	]
	for walk in walks:
		var index: int = walk[2]
		var walker := _pedestrian(walk[1], route, index)
		await wait_physics_frames(3)
		var arrived := -1.0
		for tick in 60 * 120:
			await get_tree().physics_frame
			if walker.global_position.distance_to(route[index]) < 0.8:
				arrived = tick * TICK
				break
			walker.route_index = index    # he may not give the point up for the next
		if arrived >= 0.0:
			gut.p("    %s: there in %.1f s" % [walk[0], arrived])
		assert_gt(arrived, -1.0, "%s %s: after 60 s he is at %s, %.1f m from it, moving at %.2f m/s" % [
			walk[0], route[index], walker.global_position, walker.global_position.distance_to(route[index]),
			walker.velocity.length()])
		area.remove_child(walker)
		walker.queue_free()
		await wait_physics_frames(3)
