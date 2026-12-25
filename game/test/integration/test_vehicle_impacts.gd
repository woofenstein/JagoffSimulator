extends GutTest
## Cars running into people and props, and props running into people.

const HZ := 120
const TICK := 1.0 / HZ

var area: TestArea
## On the long straight, facing along it, free to roll: nobody is in it.
var car: RaycastCar
## Stands 3 m to the left of the car.
var player: Player
## Stands 8 m to the right of the car and a little ahead, with nowhere to go.
var ped: Pedestrian
var rig: CameraRig
## Someone has staggered or gone limp since `_drive_until_contact()` began.
var _touched := false


func before_each() -> void:
	Tunables.reset_to_defaults()
	area = TestArea.new()
	add_child_autofree(area)
	area.build()
	car = RaycastCar.new()
	area.add_child(car)
	car.parked = false
	car.place(area.spawn_point(&"car_straight"))
	player = Player.new()
	player.use_input = false
	player.rng.seed = 1
	player.position = car.to_global(Vector3(-3.0, -car.ride_height(), 0.0))
	area.add_child(player)
	ped = _pedestrian(car.to_global(Vector3(8.0, -car.ride_height(), -4.0)))
	rig = CameraRig.new()
	area.add_child(rig)
	rig.target = player
	await _ticks(30)


func after_all() -> void:
	Tunables.reset_to_defaults()


func _ticks(count: int) -> void:
	for i in count:
		await get_tree().physics_frame


func _pedestrian(at: Vector3) -> Pedestrian:
	var who := Pedestrian.new()
	who.rng.seed = 5
	who.forced_reaction = Pedestrian.Reaction.YELL
	who.position = at
	area.add_child(who)
	return who


## A point on the ground `ahead` metres in front of the middle of the car and `right` metres
## to its right.
func _ahead(ahead: float, right: float = 0.0) -> Vector3:
	return car.to_global(Vector3(right, -car.ride_height(), -ahead))


func _put_pedestrian_ahead(ahead: float, right: float = 0.0) -> void:
	ped.global_position = _ahead(ahead, right)


## Holds these controls for `seconds`.
func _drive(throttle: float, brake: float, steer: float, handbrake: bool, seconds: float) -> void:
	await get_tree().physics_frame
	car.intent.throttle = throttle
	car.intent.brake = brake
	car.intent.steer = steer
	car.intent.handbrake = handbrake
	await _ticks(roundi(seconds * HZ))


## Holds `throttle` until the car reaches someone: he staggers or goes limp. The throttle stays
## down. Fails the test if nobody is reached in `max_s`.
func _drive_until_contact(throttle: float, max_s: float = 12.0) -> void:
	_touched = false
	for who: CharacterBase in [ped, player]:
		for hit: Signal in [who.staggered, who.knockdown.went_limp]:
			if not hit.is_connected(_on_touched):
				hit.connect(_on_touched)
	await get_tree().physics_frame
	car.intent.throttle = throttle
	var ticks := 0
	while not _touched:
		if ticks > max_s * HZ:
			fail_test("the car reached nobody in %.1f s" % max_s)
			return
		await get_tree().physics_frame
		ticks += 1


func _on_touched() -> void:
	_touched = true


## Waits until `who` is standing again. Returns the seconds waited; fails the test on timeout.
func _wait_for_standing(who: CharacterBase, max_s: float) -> float:
	var ticks := 0
	while who.knockdown.state != Knockdown.State.STANDING:
		if ticks > max_s * HZ:
			fail_test("still not standing after %.2f s" % max_s)
			break
		await get_tree().physics_frame
		ticks += 1
	return ticks * TICK


## The player gets into the car by the controls.
func _enter() -> void:
	player.global_position = car.to_global(Vector3(-1.5, -car.ride_height(), 0.0))
	await _ticks(2)
	player.intent.interact = true
	await _ticks(1)
	player.intent.interact = false
	await _ticks(1)
	assert_eq(player.vehicle, car, "he got in")


## `count` cones standing in the car's path, the first `ahead` metres in front of its middle,
## 3 m apart and not quite in line. Each remembers where it stood as meta "start".
func _line_of_cones_ahead(count: int, ahead: float) -> Array[LooseProp]:
	var cones: Array[LooseProp] = []
	for i in count:
		var cone := LooseProp.make(&"cone")
		area.add_child(cone)
		cone.global_position = _ahead(ahead + 3.0 * i, 0.3 * (i - count / 2)) \
			+ Vector3.UP * (cone.half_height + 0.005)
		cone.set_meta("start", cone.global_position)
		cones.append(cone)
	return cones


# --- the brief's seven ---

func test_car_knocks_a_pedestrian_down_and_they_get_up() -> void:
	_put_pedestrian_ahead(20.0)
	await _drive_until_contact(1.0)
	assert_eq(ped.knockdown.state, Knockdown.State.LIMP)
	assert_gt(car.forward_speed(), 4.0)
	await _wait_for_standing(ped, 9.0)
	assert_true(ped.is_controllable())


func test_car_is_not_stopped_dead_by_a_person() -> void:
	_put_pedestrian_ahead(25.0)
	await _drive_until_contact(1.0)
	var v := car.forward_speed()
	await wait_physics_frames(60)
	assert_gt(car.forward_speed(), v * 0.7)


func test_creeping_car_only_nudges() -> void:
	_put_pedestrian_ahead(3.0)
	for i in 480:
		car.intent.throttle = 0.12 if car.forward_speed() < 1.5 else 0.0
		await wait_physics_frames(1)
	assert_eq(ped.knockdown.state, Knockdown.State.STANDING)
	assert_gt(absf(car.to_local(ped.global_position).x), 0.9)    # pushed aside


func test_car_knocks_the_player_down_and_he_gets_up() -> void:
	player.global_position = car.global_position + (-car.global_transform.basis.z) * 20.0
	await _drive_until_contact(1.0)
	assert_eq(player.knockdown.state, Knockdown.State.LIMP)
	assert_false(player.is_controllable())
	assert_eq(rig.mode, CameraRig.Mode.LIMP)
	await _wait_for_standing(player, 9.0)
	assert_eq(rig.mode, CameraRig.Mode.FOOT)


func test_driver_is_not_hit_by_his_own_car() -> void:
	await _enter()
	car.intent.throttle = 1.0
	await wait_physics_frames(600)
	assert_eq(player.knockdown.state, Knockdown.State.STANDING)
	assert_eq(player.vehicle, car)


func test_car_scatters_props() -> void:
	var cones := _line_of_cones_ahead(5, 15.0)
	await _drive(1, 0, 0, false, 5.0)
	var moved := 0
	for c in cones:
		if c.global_position.distance_to(c.get_meta("start")) > 1.0: moved += 1
	assert_gte(moved, 4)


func test_rolling_trash_can_staggers_a_pedestrian_without_knockdown() -> void:
	var can := LooseProp.make(&"trash_can")
	area.add_child(can)
	can.global_position = ped.global_position + Vector3(3, 0.6, 0)
	can.linear_velocity = Vector3(-6, 0, 0)
	watch_signals(ped)
	await wait_physics_frames(120)
	assert_signal_emitted(ped, "staggered")
	assert_eq(ped.knockdown.state, Knockdown.State.STANDING)
