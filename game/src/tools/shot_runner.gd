extends Node
## Plays the game by itself on a timeline and saves what it looks like: PNGs and frame times in
## `artifacts/`. Runs only with `-- --shots=<scenario>` on the command line, as `tools/shots.sh`
## starts it; without that this autoload does nothing at all.
##
## A new scenario is a function here plus its line in `_scenarios`. It drives the player through
## `intent` as the controls would, waits on physics ticks, and calls `_shot()` for each picture.
## `measure` is the exception: `Measure` does it, headless.
## The process exits 1 if any error was logged, or if a picture scenario is not done in
## `TIME_LIMIT`. `measure` is not held to that: each wait in it has a limit of its own, and
## `tools/shots.sh` limits the whole run.

const ARGUMENT := "--shots="
const TIME_LIMIT := 100.0
## Frames left out of the frame times: the first ones, and those that wait for a picture to save.
const WARM_UP_FRAMES := 60
const FRAMES_AFTER_SHOT := 5
const PERF_FRAMES := 600
const TICKS := 120

var main: Node3D
var player: Player

var _scenario := ""
var _errors := ErrorCounter.new()
var _shots := 0
## A camera of its own for views the game's camera does not give.
var _fixed: Camera3D
var _frame_ms := PackedFloat32Array()
var _last_frame_usec := 0
var _skip_frames := WARM_UP_FRAMES
var _measuring := true
## More for the frame time file, from a scenario that has it.
var _extra_times := {}

var _scenarios: Dictionary[String, Callable] = {
	"overview": _overview, "walk": _walk, "fight": _fight, "drive": _drive, "impact": _impact,
	"bike": _bike, "drunk": _drunk, "perf": _perf, "roll": _roll}


## Counts everything logged as an error. The engine calls it from any thread.
class ErrorCounter extends Logger:
	var _mutex := Mutex.new()
	var _count := 0

	func _log_error(_function: String, _file: String, _line: int, _code: String, _rationale: String,
			_editor_notify: bool, error_type: int, _script_backtraces: Array[ScriptBacktrace]) -> void:
		if error_type == ERROR_TYPE_WARNING:
			return
		_mutex.lock()
		_count += 1
		_mutex.unlock()

	func count() -> int:
		_mutex.lock()
		var now := _count
		_mutex.unlock()
		return now


func _init() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with(ARGUMENT):
			_scenario = argument.trim_prefix(ARGUMENT)


func is_active() -> bool:
	return _scenario != ""


func _ready() -> void:
	if not is_active():
		set_process(false)
		return
	OS.add_logger(_errors)
	if _scenario == "measure":    # headless, with its own limits and nothing to see
		set_process(false)
		var measure := Measure.new()
		measure.error_count = _errors.count
		add_child(measure)
		measure.run(_folder().path_join("metrics.json"))
		return
	process_mode = Node.PROCESS_MODE_ALWAYS
	# It opens beside whatever the owner is doing. The window has the keyboard by now; minimising
	# it hands that back, and being unfocusable it does not take it again.
	get_window().unfocusable = true
	get_window().mode = Window.MODE_MINIMIZED
	get_window().mode = Window.MODE_WINDOWED
	_fixed = Camera3D.new()
	add_child(_fixed)
	_run()


func _process(_delta: float) -> void:
	var now := Time.get_ticks_usec()
	if now > TIME_LIMIT * 1e6:
		printerr("shots: %s was not done in %d s" % [_scenario, TIME_LIMIT])
		_measuring = false
		set_process(false)
		get_tree().quit(1)
	if _skip_frames > 0:
		_skip_frames -= 1
	elif _measuring:
		_frame_ms.append((now - _last_frame_usec) / 1000.0)
	_last_frame_usec = now


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(_folder())
	for file in DirAccess.get_files_at(_folder()):    # of an earlier run
		var number := file.trim_prefix(_scenario + "_").trim_suffix(".png")
		if file == "%s_%s.png" % [_scenario, number] and number.length() == 2 and number.is_valid_int():
			DirAccess.remove_absolute(_folder().path_join(file))
	if not _scenarios.has(_scenario):
		push_error("shots: no scenario '%s'. There are: %s" % [_scenario, ", ".join(_scenarios.keys())])
		get_tree().quit(1)
		return
	while get_tree().current_scene == null or not get_tree().current_scene.is_node_ready():
		await get_tree().process_frame
	main = get_tree().current_scene
	player = main.player
	player.use_input = false
	await _ticks(TICKS)
	await _scenarios[_scenario].call()
	_measuring = false
	_save_frame_times()
	print("shots: %s done, %d pictures, %d errors" % [_scenario, _shots, _errors.count()])
	get_tree().quit(1 if _errors.count() > 0 else 0)


# --- Scenarios

func _overview() -> void:
	await _view("the intersection", Vector3(17, 9, 17), Vector3(0, 0, -4))
	await _view("the steps, beside the hill", Vector3(4.5, 8, -17), Vector3(8.2, 3.5, -28))
	await _view("the hill from below", Vector3(-2, 4, 17), Vector3(1, 11, -60))
	await _view("the long straight", Vector3(-88, 6, 36), Vector3(-30, 0, 41))
	await _view("the ramps", Vector3(67, 11, 4), Vector3(67, 0, -32))


func _walk() -> void:
	player.intent.move = Vector2(0, 1)
	await _ticks(150)
	await _shot("walking")
	await _side_shot("walking, from the side")
	player.intent.run = true
	await _ticks(120)
	await _shot("running")
	await _side_shot("running, from the side")
	player.intent.jump = true
	await _ticks(1)
	player.intent.jump = false
	await _ticks(28)
	await _side_shot("in the air")
	player.intent = PlayerIntent.new()
	var foot: Vector3 = main.area.get_node(^"Steps").get_meta("foot")
	player.put_back(Transform3D(Basis.IDENTITY, foot))
	main.camera_rig.yaw_deg = 0.0
	player.intent.move = Vector2(0, 1)
	await _ticks(480)
	await _shot("half-way up the steps")
	await _side_shot("on the steps, from above", Vector3(0, 1.1, -1.0))
	await _until(10.0, func() -> bool: return player.global_position.y > foot.y + TestArea.STEPS_RISE - 0.1)
	await _ticks(60)
	player.intent = PlayerIntent.new()
	await _ticks(90)
	await _shot("on the top landing")


func _fight() -> void:
	var road: float = main.area.spawn_point(&"player").origin.y
	var first := _stand_pedestrian(0, Vector3(0, road, -4), PI)
	first.forced_reaction = Pedestrian.Reaction.YELL
	await _walk_up_to(first)
	await _attack(&"shove")
	await _shot("the shove lands")
	# The rest from the side: the player stands between his own camera and the man.
	for ticks: int in [36, 12, 12, 120, 420]:
		await _ticks(ticks)
		await _side_shot("%d ticks later: %s" % [ticks, Knockdown.State.find_key(first.knockdown.state)],
			Vector3.RIGHT, 3.5, first.knockdown.follow_node())
	await _shot("the same, what the player sees")
	var second := _stand_pedestrian(1, player.global_position + Vector3(-3, 0, 0), -PI * 0.5)
	second.forced_reaction = Pedestrian.Reaction.YELL
	main.camera_rig.yaw_deg = 90.0
	await _walk_up_to(second)
	await _attack(&"punch")
	await _shot("the punch lands")
	await _ticks(20)
	await _shot("he staggers")
	var can: LooseProp = get_tree().get_first_node_in_group(&"prop_trash_can")
	player.put_back(Transform3D(Basis.IDENTITY, can.global_position + Vector3(0, -can.half_height, 0.95)))
	main.camera_rig.yaw_deg = 0.0
	await _ticks(30)
	await _attack(&"kick")
	await _shot("the kick lands on a trash can")
	await _ticks(40)
	await _shot("the can goes")


func _drive() -> void:
	var car: RaycastCar = main.cars[0]
	await _view("the parked car on the hill, from the side", Vector3(-4, 9.5, -40), car.global_position)
	await _get_in(car)
	await _shot("in the car")
	# It stands facing up the hill and the road is too narrow for a U-turn: forward across it,
	# back, and away down.
	car.intent.steer = -1.0
	await _until(8.0, func() -> bool:
		car.intent.throttle = clampf(3.0 - car.speed(), 0.0, 1.0)
		return car.global_position.x < -1.5)
	await _stop(car)
	await _shot("across the road")
	await _ticks(10)
	car.intent = DriveIntent.new()
	await _ticks(2)
	car.intent.brake = 1.0    # pressed afresh at a standstill: reverse
	car.intent.steer = 1.0
	await _until(8.0, func() -> bool: return car.global_position.x > 2.5 or car.global_basis.z.z < -0.7)
	await _stop(car)
	await _shot("backed up")
	await _follow(car, [Vector3(-1.5, 0, -28)], 9.0, 6.0)
	await _side_shot("driving down the hill, from the side", Vector3.LEFT, 7.0)
	await _follow(car, [Vector3(-1.5, 0, -8)], 6.0, 8.0)
	await _shot("at the bottom")
	await _follow(car, [Vector3(1.0, 0, -1), Vector3(9, 0, 1.5)], 5.0, 8.0)
	await _shot("on the cross street")
	await _follow(car, [Vector3(24, 0, 1.0), Vector3(48, 0, 1.0)], 12.0, 10.0)
	car.intent.throttle = 0.0
	car.intent.brake = 0.0
	car.intent.steer = -1.0
	car.intent.handbrake = true
	await _ticks(60)
	await _shot("half a second into the handbrake turn")
	await _until(3.0, func() -> bool: return car.global_basis.z.x > 0.8 or car.speed() < 1.0)
	await _shot("the end of it, nose to the west: %.2f" % car.global_basis.z.x)
	await _stop(car)
	player.intent.interact = true
	await _ticks(2)
	player.intent.interact = false
	await _ticks(60)
	await _shot("parked and out of it: %s" % ("on foot" if player.vehicle == null else "STILL IN IT"))


func _impact() -> void:
	var car: RaycastCar = main.cars[1]
	var lane: Vector3 = car.global_position * Vector3(0, 0, 1)
	var ped := _stand_pedestrian(0, Vector3(-8, main.area.spawn_point(&"car_cross").origin.y, lane.z), PI * 0.5)
	await _get_in(car)
	var ends := {"hit": false}
	ped.knockdown.went_limp.connect(func() -> void: ends["hit"] = true)
	var target := Vector3(40, 0, lane.z)
	var near := func() -> bool: return car.global_position.distance_to(ped.global_position) < 7.0
	await _follow(car, [target], 10.0, 12.0, near)
	await _shot("just before, at %.1f m/s" % car.speed())
	await _follow(car, [target], 10.0, 3.0, func() -> bool: return ends["hit"])
	await _side_shot("the car hits him, at %.1f m/s" % car.speed(), Vector3.BACK, 7.0, ped)
	_drive_towards(car, target, 10.0)
	await _ticks(36)
	await _side_shot("0.3 s later, from the side", Vector3.BACK, 9.0, ped.knockdown.follow_node())
	car.intent = DriveIntent.new()
	car.intent.brake = 1.0
	await _ticks(180)
	await _side_shot("1.8 s after: %s" % Knockdown.State.find_key(ped.knockdown.state), Vector3.BACK, 5.0,
		ped.knockdown.follow_node())
	await _ticks(504)
	await _side_shot("6 s after: %s" % Knockdown.State.find_key(ped.knockdown.state), Vector3.BACK, 5.0,
		ped.knockdown.follow_node())
	await _shot("6 s after, what the player sees")


func _bike() -> void:
	var bike: Bike = main.bike
	await _view("the bike at its spawn", bike.global_position + Vector3(-2.5, 1.2, 2.5), bike.global_position)
	# From the top of the hill, pointing down it.
	bike.place(_on_hill(-1.5, -100.0, true))
	await _get_in(bike)
	await _shot("mounted at the top of the hill")
	var crash := {"at": 0.0}
	bike.crashed.connect(func(velocity: Vector3) -> void: crash["at"] = velocity.length())
	await _follow(bike, [Vector3(-1.5, 0, -72)], 9.0, 12.0)
	await _shot("riding down, at %.1f m/s" % bike.speed())
	await _side_shot("riding down, from the side", Vector3.LEFT, 3.5)
	# Into the middle of the front of a house.
	await _follow(bike, [Vector3(-10, 0, -59)], 9.0, 6.0, func() -> bool: return crash["at"] > 0.0)
	await _shot("the crash, at %.1f m/s" % crash["at"])
	await _ticks(60)
	await _shot("half a second later: %s" % Knockdown.State.find_key(player.knockdown.state))
	await _ticks(540)
	await _shot("five seconds after it: %s" % Knockdown.State.find_key(player.knockdown.state))


func _drunk() -> void:
	player.rng.seed = 7
	player.put_back(Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(-20, main.area.spawn_point(&"player").origin.y, 0)))
	main.camera_rig.yaw_deg = -90.0
	Tunables.set_value(&"drunk", &"level", 1.0)
	player.intent.move = Vector2(0, 1)
	for i in 4:
		await _ticks(2 * TICKS)
		await _shot("%d s of walking east from (-20, 0): at (%.1f, %.1f), facing %d degrees off" % [2 * i + 2,
			player.global_position.x, player.global_position.z,
			roundi(rad_to_deg(angle_difference(-PI * 0.5, player.facing_yaw)))])


## The upper can on the hill, laid on its side across the slope and let go.
func _roll() -> void:
	var can: LooseProp = main.area.props[-1]
	var from := can.global_transform
	can.global_transform = Transform3D(from.basis * Basis(Vector3.BACK, PI * 0.5), from.origin - from.basis.y * 0.195)
	can.sleeping = false
	await _ticks(300)
	await _view("a can rolling, %.1f m down the hill at %.1f m/s, turning at %.1f rad/s" % [
		can.global_position.z - from.origin.z, can.linear_velocity.length(), can.angular_velocity.length()],
		can.global_position + Vector3(1.5, 1.6, 5.0), can.global_position + Vector3(0.5, 0.3, 0))


## The same drive twice: what is slow only the first time does not come back in the second.
func _perf() -> void:
	_measuring = false
	var probe := FrameProbe.new()
	add_child(probe)
	var passes: Array[Dictionary] = []
	for i in 2:
		if i > 0:
			main.respawn_all()
			player.intent = PlayerIntent.new()
			await _ticks(TICKS)
		await _perf_drive(probe, i == 0)
		passes.append(probe.result(PERF_FRAMES))
	_frame_ms.resize(mini(_frame_ms.size(), PERF_FRAMES))
	_extra_times = {
		"passes": passes,
		"vsync_mode": DisplayServer.window_get_vsync_mode(),
		"max_fps": Engine.max_fps,
		"screen_refresh_hz": DisplayServer.screen_get_refresh_rate(),
		"window": str(get_window().size),
		"renderer": RenderingServer.get_current_rendering_driver_name(),
		"processor": OS.get_processor_name()}
	await _shot("after the second drive, at x = %.0f" % player.global_position.x)


func _perf_drive(probe: FrameProbe, counted: bool) -> void:
	# All six on the pavements ahead, walking along the street.
	for i in main.pedestrians.size():
		var ped: Pedestrian = main.pedestrians[i]
		var route: PackedVector3Array = main.area.pedestrian_routes()[0]
		var side := 1.0 if i % 2 == 0 else -1.0
		var at := Vector3(22 + 6 * i, route[0].y, route[0].z * side)
		ped.route = PackedVector3Array([at + Vector3(-15, 0, 0), at])
		ped.put_back(Transform3D(Basis(Vector3.UP, PI * 0.5), at))
	var car: RaycastCar = main.cars[1]
	await _get_in(car)
	var target := Vector3(74, 0, 1.5)
	await _follow(car, [target], 12.0, 10.0, func() -> bool: return car.speed() > 4.0)
	var seen := {"frames": 0, "all": 0}
	var look := func() -> void:
		seen["frames"] += 1
		var camera := get_viewport().get_camera_3d()
		if main.pedestrians.all(func(ped: Pedestrian) -> bool:
				return camera.is_position_in_frustum(ped.global_position + Vector3.UP)):
			seen["all"] += 1
	get_tree().process_frame.connect(look)
	if counted:
		_frame_ms.clear()
		_measuring = true
	probe.start()
	await _follow(car, [target], 12.0, 30.0, func() -> bool: return probe.frames() > PERF_FRAMES)
	_measuring = false
	probe.recording = false
	get_tree().process_frame.disconnect(look)
	print("shots: %d frames, to x = %.0f; all six in view in %d of %d" % [
		probe.frames(), car.global_position.x, seen["all"], seen["frames"]])


# --- Driving the game

func _ticks(count: int) -> void:
	for i in count:
		await get_tree().physics_frame


## Waits for `done`, but no longer than `seconds` of the game.
func _until(seconds: float, done: Callable) -> void:
	for i in int(seconds * TICKS):
		if done.call():
			return
		await get_tree().physics_frame
	push_error("shots: %s waited %.0f s for something that did not happen" % [_scenario, seconds])


## Pedestrian `index` stands still at `at`, facing `yaw`.
func _stand_pedestrian(index: int, at: Vector3, yaw: float) -> Pedestrian:
	var ped: Pedestrian = main.pedestrians[index]
	ped.route = PackedVector3Array()
	ped.put_back(Transform3D(Basis(Vector3.UP, yaw), at))
	return ped


func _walk_up_to(who: CharacterBase) -> void:
	player.intent.move = Vector2(0, 1)
	await _until(6.0, func() -> bool: return player.global_position.distance_to(who.global_position) < 1.1)
	player.intent.move = Vector2.ZERO
	await _ticks(30)


## Returns on the tick the blow lands.
func _attack(kind: StringName) -> void:
	var landed := {"yes": false}
	var on_hit := func(_target: Node, _impulse: Vector3) -> void: landed["yes"] = true
	player.attacker.hit_landed.connect(on_hit, CONNECT_ONE_SHOT)
	player.intent.attack = kind
	await _ticks(2)
	player.intent.attack = &""
	await _until(1.0, func() -> bool: return landed["yes"])


## Stands him at the driver's side and presses the key.
func _get_in(vehicle: Vehicle) -> void:
	player.put_back(vehicle.exit_transform())
	await _ticks(30)
	player.intent.interact = true
	await _ticks(2)
	player.intent.interact = false
	main.camera_rig.yaw_deg = rad_to_deg(vehicle.global_rotation.y)
	await _ticks(30)
	if player.vehicle != vehicle:
		push_error("shots: he did not get in")


## Through `points` in turn, `speed` in m/s, for at most `seconds` or until `done`.
func _follow(vehicle: Vehicle, points: Array[Vector3], speed: float, seconds: float,
		done: Callable = func() -> bool: return false) -> void:
	for i in int(seconds * TICKS):
		if done.call() or player.vehicle != vehicle:
			return
		var off := points[0] - vehicle.global_position
		if Vector2(off.x, off.z).length() < 2.5:
			points.remove_at(0)
			if points.is_empty():
				return
		_drive_towards(vehicle, points[0], speed)
		await get_tree().physics_frame
	push_error("shots: %s did not get to %s in %.0f s" % [_scenario, points[0], seconds])


func _drive_towards(vehicle: Vehicle, point: Vector3, speed: float) -> void:
	var to := vehicle.to_local(Vector3(point.x, vehicle.global_position.y, point.z))
	var short := speed - vehicle.forward_speed()
	vehicle.intent.steer = clampf(atan2(to.x, -to.z) / deg_to_rad(20.0), -1.0, 1.0)
	vehicle.intent.throttle = clampf(short, 0.0, 1.0)
	vehicle.intent.brake = clampf(-short * 0.3, 0.0, 1.0)
	vehicle.intent.handbrake = false


## With the handbrake, which leaves the brake to be pressed afresh for reverse.
func _stop(vehicle: Vehicle) -> void:
	vehicle.intent = DriveIntent.new()
	vehicle.intent.handbrake = true
	await _until(8.0, func() -> bool: return vehicle.speed() < 0.3)


## On the road surface of the hill at `x`, `z`, pointing up it or down it.
func _on_hill(x: float, z: float, down: bool) -> Transform3D:
	var up_it: Transform3D = main.area.spawn_point(&"car_hill")
	var along := (z - up_it.origin.z) / up_it.basis.z.z
	var at := up_it.origin + up_it.basis.z * along
	return Transform3D(up_it.basis.rotated(up_it.basis.y, PI) if down else up_it.basis, Vector3(x, at.y, at.z))


# --- Taking pictures

func _view(what: String, from: Vector3, at: Vector3) -> void:
	_fixed.look_at_from_position(from, at)
	await _shot(what, _fixed)


## `subject` (the player if none is given) from `distance` to the side that `from` points.
func _side_shot(what: String, from := Vector3.RIGHT, distance := 3.0, subject: Node3D = null) -> void:
	var at := (player if subject == null else subject).global_position + Vector3.UP * 0.8
	await _view(what, at + from * distance + Vector3.UP * 0.3, at)


## The next frame drawn, by the game's own camera unless another is given.
func _shot(what: String, camera: Camera3D = null) -> void:
	(camera if camera != null else main.camera_rig.camera as Camera3D).make_current()
	await RenderingServer.frame_post_draw
	_shots += 1
	var file := "%s_%02d.png" % [_scenario, _shots]
	var error := get_viewport().get_texture().get_image().save_png(_folder().path_join(file))
	if error != OK:
		push_error("shots: %s could not be saved: %s" % [file, error_string(error)])
	main.camera_rig.camera.make_current()
	_skip_frames = FRAMES_AFTER_SHOT
	print("%s: %s" % [file, what])


func _save_frame_times() -> void:
	var times := FrameProbe.stats(_frame_ms)
	times["frames"] = _frame_ms.size()
	times["adapter"] = RenderingServer.get_video_adapter_name()
	times.merge(_extra_times)
	var path := _folder().path_join("perf_%s.json" % _scenario)
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		push_error("shots: %s could not be written" % path)
		return
	file.store_string(JSON.stringify(times, "\t", false))
	print("perf_%s.json: %s" % [_scenario, times])


func _folder() -> String:
	return ProjectSettings.globalize_path("res://").path_join("../artifacts").simplify_path()
