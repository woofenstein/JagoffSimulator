extends GutTest
## A hard fall (design B3): whoever lands from `ragdoll.hard_fall_height` or more goes limp, comes
## to rest and gets up, once. From less he lands on his feet, and so does anyone who was put where
## he is instead of falling there.

const HZ := 120
## Down and up again takes at most `max_limp_time` + `get_up_time`.
const KNOCKDOWN_CAP := 6.0 + 1.4 + 0.5
## Level open ground, far from every kerb, prop and slope.
const OPEN := Vector3(20, 0, 20)
const STANDING := Knockdown.State.STANDING
const LIMP := Knockdown.State.LIMP

var area: TestArea
## Times each character added with `_add()` has gone limp.
var _falls: Dictionary[CharacterBase, int] = {}
## Where each one's feet were the last time he went limp.
var _fell_at: Dictionary[CharacterBase, Vector3] = {}


func before_each() -> void:
	Tunables.reset_to_defaults()
	area = TestArea.new()
	add_child_autofree(area)
	area.build()
	_falls.clear()
	_fell_at.clear()
	await _ticks(2)


func after_all() -> void:
	Tunables.reset_to_defaults()


# --- Helpers

func _ticks(count: int) -> void:
	for i in count:
		await get_tree().physics_frame


## Ticks until `done` says so, or `seconds` of them. True if it did.
func _within(seconds: float, done: Callable) -> bool:
	for i in int(seconds * HZ):
		if done.call():
			return true
		await get_tree().physics_frame
	return done.call()


## Puts `who` in the area with his feet at `at`, in the air or not, and counts his falls.
func _add(who: CharacterBase, at: Vector3) -> CharacterBase:
	area.add_child(who)
	who.global_position = at
	_falls[who] = 0
	who.knockdown.went_limp.connect(func() -> void:
		_falls[who] += 1
		_fell_at[who] = who.global_position)
	return who


func _player(at: Vector3) -> Player:
	var player := Player.new()
	player.use_input = false
	player.rng.seed = 1
	return _add(player, at) as Player


func _ground_y(at: Vector3) -> float:
	var ray := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 60.0, at + Vector3.DOWN * 20.0, Layers.WORLD)
	return area.get_world_3d().direct_space_state.intersect_ray(ray)["position"].y


func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


## He went limp once, gets up within the cap, and two seconds on is still up, on the ground and
## his own master, never having gone limp a second time.
func _assert_floored_once_and_up_again(who: CharacterBase, what: String) -> void:
	assert_eq(_falls[who], 1, "%s: went limp" % what)
	assert_true(await _within(KNOCKDOWN_CAP, func() -> bool: return who.knockdown.state == STANDING),
		"%s: up again" % what)
	await _ticks(2 * HZ)
	assert_eq(_falls[who], 1, "%s: floored once, not again as he got up" % what)
	assert_eq(who.knockdown.state, STANDING, what)
	assert_true(who.is_on_floor(), "%s: on the ground" % what)
	assert_true(who.is_controllable(), what)


## He is on his feet on the ground, his own master, and never went limp.
func _assert_never_floored(who: CharacterBase, what: String) -> void:
	assert_eq(_falls[who], 0, "%s: never went limp" % what)
	assert_eq(who.knockdown.state, STANDING, what)
	assert_true(who.is_on_floor(), "%s: on the ground" % what)
	assert_true(who.is_controllable(), what)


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


# --- How far is a hard fall

func test_a_drop_shorter_than_the_line_lands_on_his_feet() -> void:
	var who := _add(CharacterBase.new(), OPEN + Vector3.UP * 2.5)
	await _ticks(3 * HZ)
	_assert_never_floored(who, "2.5 m")
	assert_lt(_flat(who.global_position, OPEN), 0.05)


func test_a_drop_past_the_line_floors_him_once_and_he_gets_up() -> void:
	var gravity := Tunables.f(&"player", &"gravity")
	for height: float in [3.5, 6.0, 12.0, 26.0]:
		var what := "%.1f m" % height
		var who := _add(CharacterBase.new(), OPEN + Vector3.UP * height)
		var lowest := {"hips": INF}
		var landing := sqrt(2.0 * height / gravity)
		assert_true(await _within(landing + 0.25, func() -> bool: return who.knockdown.state == LIMP),
			"%s: limp as he lands, %.2f s after he was let go" % [what, landing])
		if _falls[who] == 1:
			assert_lt(_fell_at[who].y, 0.3, "%s: on landing, not in the air" % what)
		var up := await _within(KNOCKDOWN_CAP, func() -> bool:
			lowest["hips"] = minf(lowest["hips"], who.knockdown.hips_position().y)
			return who.knockdown.state == STANDING)
		assert_true(up, "%s: up again" % what)
		await _assert_floored_once_and_up_again(who, what)
		gut.p("    %s: lowest hips %.2f m, stands %.2f m from where he came down" % [
			what, lowest["hips"], _flat(who.global_position, OPEN)])
		assert_gt(lowest["hips"], -0.05, "%s: not through the ground" % what)
		assert_lt(_flat(who.global_position, OPEN), 3.0, "%s: where he came down" % what)
		assert_almost_eq(who.global_position.y, 0.0, 0.1, what)
		area.remove_child(who)
		who.queue_free()
		await _ticks(3)


func test_the_highest_jump_the_slider_allows_does_not_floor_him() -> void:
	Tunables.set_value(&"player", &"jump_height", Tunables.spec(&"player", &"jump_height")["max"])
	assert_lt(Tunables.f(&"player", &"jump_height"), Tunables.spec(&"ragdoll", &"hard_fall_height")["min"],
		"no jump on the flat reaches the lowest line the slider allows")
	for run: bool in [false, true]:
		var what := "a running jump" if run else "a standing jump"
		var player := _player(OPEN + Vector3(0.0, 0.05, 4.0 if run else 0.0))
		player.camera_yaw = -90.0    # east, where the ground stays level
		await _ticks(30)
		player.intent.run = run
		player.intent.move = Vector2(0, 1) if run else Vector2.ZERO
		await _ticks(HZ)
		player.intent.jump = true
		var highest := {"m": 0.0}
		await _within(0.5, func() -> bool:
			highest["m"] = maxf(highest["m"], player.global_position.y)
			return false)
		player.intent.jump = false
		await _within(2.5, func() -> bool:
			highest["m"] = maxf(highest["m"], player.global_position.y)
			return false)
		player.intent.move = Vector2.ZERO
		await _ticks(HZ)
		assert_gt(highest["m"], 1.3, "%s: he did jump" % what)
		_assert_never_floored(player, what)


## Down everything in the area that drops away under a runner: he leaves the ground at every crest
## and every step, but never for long.
func test_running_down_the_steps_the_steepest_ramp_the_hill_and_off_a_kerb_does_not_floor_him() -> void:
	var ramp := area.ramp_base(40).origin
	var up_ramp := 20.0    # m along it
	var slope := atan(0.4)
	# From, seconds, least way down in m.
	var runs: Dictionary[String, Array] = {
		"down the steps from the landing": [Vector3(8.1, 6.05, -33.0), 12.0, 5.8],
		"down the 40 % ramp": [ramp + Vector3(0, up_ramp * sin(slope) + 0.05, -up_ramp * cos(slope)), 6.0, 7.0],
		"down the hill road": [Vector3(0, area._hill_y(-100.0) + 0.05, -100.0), 20.0, 19.0],
		"off the kerbs, across the street": [Vector3(22.5, 0.35, -6.5), 5.0, 0.2],
	}
	for what in runs:
		var player := _player(runs[what][0])
		player.camera_yaw = 180.0    # south: down everything here
		await _ticks(20)
		var from := player.global_position
		player.intent.move = Vector2(0, 1)
		player.intent.run = true
		await _ticks(int(runs[what][1] * HZ))
		gut.p("    %s: ran %.1f m and came %.1f m down" % [
			what, _flat(player.global_position, from), from.y - player.global_position.y])
		assert_gt(from.y - player.global_position.y, runs[what][2], "%s: he did come down" % what)
		assert_gt(_flat(player.global_position, from), 10.0, "%s: at a run" % what)
		assert_eq(_falls[player], 0, "%s: never went limp" % what)
		assert_eq(player.knockdown.state, STANDING, what)
		area.remove_child(player)
		player.queue_free()
		await _ticks(3)


func test_the_line_is_read_from_the_slider_as_he_lands() -> void:
	var high := _add(CharacterBase.new(), OPEN + Vector3.UP * 6.0)
	await _ticks(30)    # in the air
	assert_false(high.is_on_floor())
	Tunables.set_value(&"ragdoll", &"hard_fall_height", 8.0)
	await _ticks(3 * HZ)
	_assert_never_floored(high, "6 m with the line raised to 8 m while he fell")
	var low := _add(CharacterBase.new(), OPEN + Vector3(4, 2.5, 0))
	await _ticks(30)
	assert_false(low.is_on_floor())
	Tunables.set_value(&"ragdoll", &"hard_fall_height", 2.0)
	await _ticks(HZ)
	await _assert_floored_once_and_up_again(low, "2.5 m with the line lowered to 2 m while he fell")
	assert_eq(_falls[high], 0, "standing beside him, he is not floored by the slider")


# --- Being put somewhere is not a fall

func test_put_somewhere_in_mid_fall_he_stands_there() -> void:
	var home := area.spawn_point(&"player")
	var ways: Dictionary[String, Callable] = {
		"put_back": func(who: Player) -> void: who.put_back(home),
		"stand_at": func(who: Player) -> void: who.knockdown.stand_at(home.origin),
		"move_to": func(who: Player) -> void: who.move_to(home.origin),
	}
	for way in ways:
		var player := _player(OPEN + Vector3.UP * 12.0)
		await _ticks(60)    # 2 m down, 10 m still to go
		assert_gt(player.global_position.y, 9.0)
		assert_lt(player.global_position.y, 11.0)
		ways[way].call(player)
		await _ticks(3 * HZ)
		_assert_never_floored(player, way)
		assert_lt(player.global_position.distance_to(home.origin), 0.5, way)
		area.remove_child(player)
		player.queue_free()
		await _ticks(3)


func test_knocked_limp_in_mid_air_he_is_not_floored_again_as_he_gets_up() -> void:
	var player := _player(OPEN + Vector3.UP * 12.0)
	await _ticks(40)
	player.receive_hit(Vector3(500, 0, 0), player.global_position + Vector3.UP, self)
	assert_eq(player.knockdown.state, LIMP)
	assert_gt(_fell_at[player].y, 9.0, "in the air")
	await _assert_floored_once_and_up_again(player, "hit on the way down")


## He jumps beside a car parked on the hill and gets in before he lands. Wherever he next stands,
## the height he jumped from is not a fall.
func test_what_he_fell_before_he_got_in_is_forgotten_when_he_gets_out() -> void:
	var car := RaycastCar.new()
	area.add_child(car)
	car.place(area.spawn_point(&"car_hill"))
	var beside := car.to_global(Vector3(-1.5, 0, 0))
	var player := _player(Vector3(beside.x, _ground_y(beside) + 0.02, beside.z))
	await _ticks(30)
	var ground := player.global_position.y
	assert_gt(ground, 6.0, "well up the hill")
	player.intent.jump = true
	assert_true(await _within(0.5, func() -> bool:
		return not player.is_on_floor() and player.global_position.y > ground + 0.3), "in the air")
	player.intent.jump = false
	assert_true(car.enter(player), "gets in in mid-jump")
	await _ticks(30)
	car.release_driver(area.spawn_point(&"player"))    # as the reset key does, 7 m lower
	await _ticks(2 * HZ)
	_assert_never_floored(player, "out of the car at the bottom")
	assert_lt(player.global_position.distance_to(area.spawn_point(&"player").origin), 0.5)


func test_getting_out_of_a_car_or_off_the_bike_on_the_hill_does_not_floor_him() -> void:
	var car := RaycastCar.new()
	var bike := Bike.new()
	var spawn := area.spawn_point(&"car_hill")
	area.add_child(car)
	area.add_child(bike)
	car.place(spawn)
	bike.place(spawn.translated_local(Vector3(0, 0, -10)))
	var beside := car.to_global(Vector3(-1.5, 0, 0))
	var player := _player(Vector3(beside.x, _ground_y(beside) + 0.02, beside.z))
	await _ticks(30)
	for vehicle: Vehicle in [car, bike]:
		var what := "the car" if vehicle == car else "the bike"
		player.put_back(vehicle.exit_transform())
		await _ticks(30)
		assert_true(vehicle.enter(player), "into %s" % what)
		await _ticks(30)
		assert_true(vehicle.exit(), "out of %s" % what)
		await _ticks(2 * HZ)
		_assert_never_floored(player, "out of %s" % what)
		assert_lt(player.global_position.distance_to(vehicle.global_position), 3.0, what)


# --- Wherever he lands, and whoever he is

func test_landing_on_a_car_roof_floors_him_and_he_gets_up_clear_of_the_car() -> void:
	var car := RaycastCar.new()
	area.add_child(car)
	car.place(Transform3D(Basis.IDENTITY, OPEN))
	await _ticks(60)
	var roof := car.to_global(Vector3(0, RaycastCar.BODY_BOTTOM + RaycastCar.BODY_SIZE.y, 0.3))
	var player := _player(roof + Vector3.UP * 6.0)
	assert_true(await _within(1.2, func() -> bool: return player.knockdown.state == LIMP), "limp as he lands")
	assert_almost_eq(_fell_at[player].y, roof.y, 0.3, "on the roof, not on the road")
	await _assert_floored_once_and_up_again(player, "onto the roof")
	gut.p("    stands %.2f m from the middle of the car, feet at %.2f m" % [
		_flat(player.global_position, car.global_position), player.global_position.y])
	assert_false(_capsule_overlaps(player, car), "not inside the car")
	assert_almost_eq(player.global_position.y, 0.0, 0.1, "on the ground beside it")
	assert_gt(car.global_basis.y.dot(Vector3.UP), 0.99, "the car stands as it stood")


func test_the_same_drop_floors_a_pedestrian_and_he_goes_back_to_his_route() -> void:
	var ped := Pedestrian.new()
	ped.rng.seed = 5
	ped.route = PackedVector3Array([
		OPEN, OPEN + Vector3(7, 0, 0), OPEN + Vector3(7, 0, 7), OPEN + Vector3(0, 0, 7)])
	_add(ped, OPEN + Vector3(3.5, 6.0, 3.5))
	assert_true(await _within(1.2, func() -> bool: return ped.knockdown.state == LIMP), "limp as he lands")
	await _assert_floored_once_and_up_again(ped, "the pedestrian")
	# He has his say first, with nobody to say it to.
	assert_true(await _within(6.0, func() -> bool: return ped.mode == Pedestrian.Mode.ROUTE), "walking again")
	var sent_to := ped.route[ped.route_index]
	assert_true(await _within(15.0, func() -> bool: return ped.global_position.distance_to(sent_to) < 0.8),
		"back at the point of his route he set off for")
	assert_eq(_falls[ped], 1)


func test_drunk_he_is_floored_by_the_fall_and_not_by_his_stumbles() -> void:
	Tunables.set_value(&"drunk", &"level", 1.0)
	var player := _player(OPEN + Vector3(0, 6.0, 0))
	player.camera_yaw = -90.0    # east, where the ground stays level
	player.intent.move = Vector2(0, 1)
	assert_true(await _within(1.2, func() -> bool: return player.knockdown.state == LIMP), "limp as he lands")
	await _assert_floored_once_and_up_again(player, "drunk")
	var from := player.global_position
	await _ticks(20 * HZ)
	assert_gt(_flat(player.global_position, from), 10.0, "he walks on, after his fashion")
	assert_eq(_falls[player], 1, "stumbling about on the flat is not a fall")
	assert_eq(player.knockdown.state, STANDING)
