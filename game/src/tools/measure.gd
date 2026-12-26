class_name Measure
extends Node
## Measures the settled numbers Stage 2 is built from, in the real scene with the numbers the game
## would start with, and writes them to `artifacts/metrics.json`. `tools/shots.sh measure` runs it
## through `ShotRunner`, headless: nothing is drawn. Every physics tick is 1/120 s of the game
## whatever the machine does, and all times here are counted in ticks; `--fixed-fps 120` makes
## the engine run exactly one tick per frame, as fast as it can.
##
## Every wait has a limit. What does not happen in time is logged as an error and left out of
## the numbers, and the run then exits 1, as it does for a number that is missing or not finite.

const MPH_60 := 26.8224          ## m/s
const LANE_SPEED := 30.0         ## m/s, from the plan
const LANE_CLEARANCE := 0.5      ## m, the least the plan accepts on each side
const LANE_RUN := 500.0          ## m driven at LANE_SPEED
const RAMP_START := 5.0          ## m up the slope: the whole car stands on it, and the whole man
const RAMP_CLIMB := 18.0         ## m gained from there to have climbed it. The ramps are 30 m long
const FOOT_GAP := 4.0            ## m before the foot of a ramp
const HOLD_TIME := 10.0          ## s
const HOLD_SLIP := 0.02          ## m he or a parked car may move and still have held
const LEAST := 0.01              ## anything required that is smaller counts as zero
const REQUIRED: Array[String] = [
	"walk_speed", "run_speed", "car_top_speed", "car_0_to_60mph_s", "car_60mph_to_0_m",
	"car_max_grade_climb_pct", "car_max_grade_hold_pct", "player_max_grade_walk_pct",
	"bike_top_speed_flat", "car_width_m", "lane_clearance_m",
	"steepest_ramp_built_pct", "car_speed_at_2300_m", "ramps", "street_proposals"]

var main: Node3D
var player: Player
var area: TestArea
var car: RaycastCar
## Tells how many errors have been logged.
var error_count: Callable

var _metrics := {}


# --- Arithmetic

## What the plan derives for the streets of Stage 2. NAN where nothing measured will do.
static func street_proposals(measured: Dictionary) -> Dictionary:
	var lane := NAN
	var clearances: Dictionary = measured["lane_clearance_m"]
	for width: String in clearances:
		if clearances[width] >= LANE_CLEARANCE and not lane < float(width):
			lane = float(width)
	var two_abreast := 2.0 * 2.0 * CharacterBase.RADIUS + 0.5
	return {
		"lane_width_m": lane,
		"sidewalk_width_m": maxf(1.8, two_abreast),
		"block_length_on_foot_m": measured["run_speed"] * 20.0,
		"block_length_by_car_min_m": 13.0 * 6.0,
		"block_length_by_car_max_m": 13.0 * 8.0,
		"steepest_street_grade_pct":
			float(mini(measured["car_max_grade_climb_pct"], measured["player_max_grade_walk_pct"])) - 5.0}


## The steepest grade passed with every gentler one passed too; 0 if the gentlest was not.
static func steepest_passed(passed: Dictionary) -> int:
	var grades := passed.keys()
	grades.sort()
	var steepest := 0
	for grade: int in grades:
		if not passed[grade]:
			break
		steepest = grade
	return steepest


## What is wrong with `values`: a key of `required` that is not there, holds no number or holds
## one not above zero (something stood still that should have moved, or failed every ramp), and
## any number at any depth that is not finite.
static func problems(values: Dictionary, required: Array) -> PackedStringArray:
	var found := PackedStringArray()
	for key: String in required:
		if not values.has(key):
			found.append("%s is missing" % key)
		elif not (values[key] is float or values[key] is int or values[key] is Dictionary or values[key] is Array):
			found.append("%s is not a finite number" % key)
		elif not (values[key] is Dictionary or values[key] is Array) and values[key] < LEAST:
			found.append("%s is not above zero" % key)
	_find_not_finite(values, "", found)
	return found


static func _find_not_finite(value: Variant, path: String, found: PackedStringArray) -> void:
	if value is float and not is_finite(value):
		found.append("%s is not a finite number" % path)
	elif value is Dictionary:
		for key: Variant in value:
			_find_not_finite(value[key], str(key) if path == "" else "%s.%s" % [path, key], found)
	elif value is Array:
		for i in value.size():
			_find_not_finite(value[i], "%s.%d" % [path, i], found)


# --- The run

func run(file_path: String) -> void:
	while get_tree().current_scene == null or not get_tree().current_scene.is_node_ready():
		await get_tree().process_frame
	main = get_tree().current_scene
	player = main.player
	area = main.area
	car = main.cars[2]
	player.use_input = false
	if Engine.physics_ticks_per_second != 120:
		push_error("measure: %d physics ticks a second, not 120" % Engine.physics_ticks_per_second)
	# A saved drunk level would bend his walk. For this run only: nothing is saved.
	Tunables.set_value(&"drunk", &"level", 0.0)
	# They have no part in this and cost most of the time.
	for ped: Pedestrian in main.pedestrians:
		ped.process_mode = Node.PROCESS_MODE_DISABLED
	await _ticks(120)
	await _measure_walking()
	await _measure_pull_away()
	_note("car_top_speed", await _top_speed())
	_note("car_60mph_to_0_m", await _braking_distance())
	_note("car_width_m", car.half_width() * 2.0)
	await _measure_lanes()
	await _measure_ramps()
	_note("bike_top_speed_flat", await _bike_top_speed())
	_finish(file_path)


func _finish(file_path: String) -> void:
	if problems(_metrics, ["run_speed", "lane_clearance_m", "car_max_grade_climb_pct",
			"player_max_grade_walk_pct"]).is_empty():
		_note("street_proposals", street_proposals(_metrics))
	for problem in problems(_metrics, REQUIRED):
		push_error("measure: %s" % problem)
	if error_count.call() == 0:    # a file from a run that failed would look like a good one
		var file := FileAccess.open(file_path, FileAccess.WRITE)
		if file == null:
			push_error("measure: %s could not be written" % file_path)
		else:
			file.store_string(JSON.stringify(_metrics, "\t", false))
			file.close()
	else:
		DirAccess.remove_absolute(file_path)
	print("measure: done, %d errors" % error_count.call())
	get_tree().quit(1 if error_count.call() > 0 else 0)


# --- On foot

## Straight along the long straight, full stick. The distance covered in 3 s, after 2 s to get
## up to speed, over the time: what he covers and not what his `velocity` says.
func _measure_walking() -> void:
	for gait: String in ["walk_speed", "run_speed"]:
		player.put_back(area.spawn_point(&"straight_start").translated_local(Vector3(0, 0, -10)))
		_look_along(area.spawn_point(&"straight_start"))
		await _ticks(30)
		player.intent.move = Vector2(0, 1)
		player.intent.run = gait == "run_speed"
		await _ticks(240)
		var from := player.global_position
		await _ticks(360)
		_note(gait, _flat_distance(from, player.global_position) / 3.0)
		player.intent = PlayerIntent.new()
		await _ticks(120)


# --- The car on the straight. Nobody is in it: a driver adds no weight.

## Full throttle from rest. 0 to 60 mph is from the tick the throttle goes down to the first at
## 60 mph or more; the speed 2300 m on is what the length of the straight allows from rest.
func _measure_pull_away() -> void:
	await _stand_car(area.spawn_point(&"car_straight"))
	var from := car.global_position
	car.intent.throttle = 1.0
	var ticks := await _until(60.0, "the car to reach 60 mph",
		func() -> bool: return car.forward_speed() >= MPH_60)
	if ticks < 0:
		return
	_note("car_0_to_60mph_s", ticks / 120.0)
	if await _until(90.0, "the car to cover 2300 m",
			func() -> bool: return _flat_distance(from, car.global_position) >= 2300.0) >= 0:
		_note("car_speed_at_2300_m", car.forward_speed())


## The speed at which full throttle in top gear no longer gains anything. From rest it is only
## crept up to, further than the straight is long. So: set off at a speed, 3 s for the gears and
## the springs to settle, and see whether the next 2 s gain or lose speed; halve the range and
## again. 11 halvings of 20 to 100 m/s leave 0.04 m/s.
func _top_speed() -> float:
	var low := 20.0
	var high := 100.0
	for i in 11:
		var speed := (low + high) * 0.5
		await _launch_car(speed)
		car.intent.throttle = 1.0
		await _ticks(360)
		var before := car.forward_speed()
		await _ticks(240)
		if car.forward_speed() > before:
			low = speed
		else:
			high = speed
	if low == 20.0 or high == 100.0:
		push_error("measure: the car's top speed is not between 20 and 100 m/s")
		return NAN
	return (low + high) * 0.5


## From exactly 60 mph on the level, full brake, to a standstill.
func _braking_distance() -> float:
	await _launch_car(MPH_60)
	var from := car.global_position
	car.intent.brake = 1.0
	if await _until(20.0, "the car to stop", func() -> bool: return car.speed() < 0.05) < 0:
		return NAN
	return _flat_distance(from, car.global_position)


## Each lane from rest, steered at its centre line 30 m ahead, held at 30 m/s for 500 m. The
## clearance is from the outermost corner of the body to the nearer line, at its smallest.
func _measure_lanes() -> void:
	var clearances := {}
	var line := TestArea.STRAIGHT_Z
	for width in TestArea.STRAIGHT_LANES:
		line -= width * 0.5
	for width in TestArea.STRAIGHT_LANES:
		var centre := line + width * 0.5
		line += width
		var start := area.spawn_point(&"straight_start")
		start.origin.z = centre
		await _stand_car(start)
		var steer := func() -> void:
			var ahead := car.to_local(Vector3(car.global_position.x + 30.0, car.global_position.y, centre))
			car.intent.steer = clampf(atan2(ahead.x, -ahead.z) / deg_to_rad(20.0), -1.0, 1.0)
			car.intent.throttle = clampf(LANE_SPEED - car.forward_speed(), 0.0, 1.0)
		if await _until(40.0, "the car to reach 30 m/s", func() -> bool:
				steer.call()
				return car.forward_speed() >= LANE_SPEED - 0.5) < 0:
			return
		var from := car.global_position.x
		var least := {"m": INF}
		if await _until(40.0, "the car to drive the lane", func() -> bool:
				steer.call()
				least["m"] = minf(least["m"], width * 0.5 - _reach_from(centre))
				return car.global_position.x - from >= LANE_RUN) < 0:
			return
		clearances["%.1f" % width] = least["m"]
	_note("lane_clearance_m", clearances)


## How far the outermost corner of the car is from the line z = `centre`.
func _reach_from(centre: float) -> float:
	var furthest := 0.0
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			var corner := car.to_global(Vector3(x * RaycastCar.BODY_SIZE.x, 0, z * RaycastCar.BODY_SIZE.z) * 0.5)
			furthest = maxf(furthest, absf(corner.z - centre))
	return furthest


# --- The ramps

## Climbed: full throttle from a standstill, twice, and both must do it within 20 s. Once with the
## whole car on the slope, 18 m further up; once from the flat, its middle 4 m before the foot, to
## the same height, which also shows whether the nose clears the foot. Held: parked there, no more than 0.02 m from where it was put down after 10 s.
## Walked: from a standstill on the slope, at a walk, 18 m further up in no more than twice the
## time the flat would take, and then not slid back more than 0.02 m in 2 s.
## The steepest is the last before the first failure, so 40 only means that no ramp is steeper.
func _measure_ramps() -> void:
	var climbed := {}
	var held := {}
	var walked := {}
	var details := {}
	for grade in TestArea.RAMP_GRADES:
		var foot := area.ramp_base(grade)
		var up := Basis(Vector3.RIGHT, atan(grade / 100.0))
		var start := Transform3D(foot.basis * up, foot.origin + foot.basis * up * Vector3(0, 0, -RAMP_START))
		car.intent = DriveIntent.new()
		car.parked = true
		car.place(start)
		var at := car.global_position
		await _ticks(roundi(HOLD_TIME * 120))
		var slip := car.global_position.distance_to(at)
		held[grade] = slip <= HOLD_SLIP

		car.parked = false
		car.intent.throttle = 1.0
		var ticks := await _try(20.0, func() -> bool:
			return car.global_position.distance_to(at) >= RAMP_CLIMB and car.global_position.y > at.y)
		var detail := {"car_slip_m": slip, "car_climb_s": ticks / 120.0 if ticks >= 0 else -1.0}
		var top := car.global_position.y
		climbed[grade] = ticks >= 0
		await _stand_car(foot.translated_local(Vector3(0, 0, FOOT_GAP)))
		car.intent.throttle = 1.0
		ticks = await _try(20.0, func() -> bool: return car.global_position.y >= top)
		climbed[grade] = climbed[grade] and ticks >= 0
		detail["car_climb_from_flat_s"] = ticks / 120.0 if ticks >= 0 else -1.0
		car.parked = true
		car.place(area.spawn_point(&"car_straight"))

		player.put_back(Transform3D(foot.basis, start.origin))
		_look_along(foot)
		await _ticks(30)
		at = player.global_position
		player.intent.move = Vector2(0, 1)
		var flat_time := RAMP_CLIMB / Tunables.f(&"player", &"walk_speed")
		ticks = await _try(flat_time * 2.0, func() -> bool:
			return player.global_position.distance_to(at) >= RAMP_CLIMB)
		player.intent = PlayerIntent.new()
		await _ticks(60)
		at = player.global_position
		await _ticks(240)
		slip = player.global_position.distance_to(at)
		walked[grade] = ticks >= 0 and slip <= HOLD_SLIP
		detail["player_walk_s"] = ticks / 120.0 if ticks >= 0 else -1.0
		detail["player_slip_m"] = slip
		details[str(grade)] = detail
	_note("car_max_grade_climb_pct", steepest_passed(climbed))
	_note("car_max_grade_hold_pct", steepest_passed(held))
	_note("player_max_grade_walk_pct", steepest_passed(walked))
	_note("steepest_ramp_built_pct", TestArea.RAMP_GRADES.max())
	_note("ramps", details)


# --- The bike

## With the rider on, pedalling flat out on the straight from rest until 2 s gain less than
## 0.01 m/s.
func _bike_top_speed() -> float:
	var bike: Bike = main.bike
	# The car stands at the start of the straight.
	bike.place(area.spawn_point(&"car_straight").translated_local(Vector3(0, 0, -10)))
	player.put_back(bike.exit_transform())
	await _ticks(60)
	if not bike.enter(player):
		push_error("measure: he did not get on the bike")
		return NAN
	bike.intent.throttle = 1.0
	await _ticks(240)
	var last := {"speed": 0.0, "ticks": 0}
	var steady := func() -> bool:
		last["ticks"] += 1
		if last["ticks"] % 240 != 0:
			return false
		var gained: float = bike.forward_speed() - last["speed"]
		last["speed"] = bike.forward_speed()
		return absf(gained) < 0.01
	if await _until(90.0, "the bike to stop gaining speed", steady) < 0:
		return NAN
	return bike.forward_speed()


# --- Helpers

func _note(key: String, value: Variant) -> void:
	_metrics[key] = value
	print("measure: %s = %s" % [key, value])


func _ticks(count: int) -> void:
	for i in count:
		await get_tree().physics_frame


## The number of ticks until `done`, or -1 if `seconds` of the game went by first.
func _try(seconds: float, done: Callable) -> int:
	for i in roundi(seconds * 120):
		if done.call():
			return i
		await get_tree().physics_frame
	return -1


## The same, where -1 is an error.
func _until(seconds: float, what: String, done: Callable) -> int:
	var ticks := await _try(seconds, done)
	if ticks < 0:
		push_error("measure: waited %.0f s for %s" % [seconds, what])
	return ticks


func _look_along(way: Transform3D) -> void:
	main.camera_rig.yaw_deg = rad_to_deg(way.basis.get_euler().y)


func _stand_car(at: Transform3D) -> void:
	car.intent = DriveIntent.new()
	car.parked = false
	car.place(at)
	await _ticks(60)


func _launch_car(speed: float) -> void:
	await _stand_car(area.spawn_point(&"car_straight"))
	car.linear_velocity = -car.global_basis.z * speed
	await _ticks(2)


static func _flat_distance(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x, a.z).distance_to(Vector2(b.x, b.z))
