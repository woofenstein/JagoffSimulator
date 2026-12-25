class_name Player
extends CharacterBase
## The Jagoff on foot, steered by `intent`. `drunk.*` is read only here, and only on foot.

var intent := PlayerIntent.new()
## False leaves `intent` to whoever sets it, such as a test.
var use_input: bool = true
## Degrees about +Y the camera faces. 0 looks along -Z, positive is to the left.
var camera_yaw: float = 0.0
## What he is riding in or on. While set he does not walk.
var vehicle: Node3D = null

## Mouse look in degrees since the last tick.
var _mouse_look := Vector2.ZERO
## Seconds spent drunk on foot; drives the sway.
var _drunk_time := 0.0
var _clock := 0.0
## Moves waiting out the drunk input lag, oldest first.
var _pending: Array[Move] = []
var _current := Move.new()


## The part of an intent that drink delays, copied because `intent` may be changed in place.
class Move:
	var time := 0.0
	var move := Vector2.ZERO
	var run := false
	var jump := false


func _unhandled_input(event: InputEvent) -> void:
	if use_input and event is InputEventMouseMotion:
		var moved := (event as InputEventMouseMotion).screen_relative
		_mouse_look += Vector2(moved.x, -moved.y) * Tunables.f(&"camera", &"mouse_sens")


func _physics_process(delta: float) -> void:
	if use_input:
		intent = InputReader.read_player()
		intent.look += _mouse_look
		_mouse_look = Vector2.ZERO
	if vehicle != null:
		_pending.clear()
		_current = Move.new()
		return
	super(delta)
	_push_props()


func _decide(delta: float) -> void:
	var level := Tunables.f(&"drunk", &"level")
	_take_move(Tunables.f(&"drunk", &"input_lag") * level, delta)
	var stick := _current.move.limit_length(1.0)
	var gait := &"run" if _current.run else &"walk"
	_wish_speed = Tunables.f(&"player", gait + "_speed") * stick.length()
	_turn_rate = Tunables.f(&"player", gait + "_turn_rate")
	_wish_jump = _current.jump

	var yaw := deg_to_rad(camera_yaw)
	if level > 0.0:
		_drunk_time += delta
		yaw += deg_to_rad(DrunkSway.heading_offset_deg(_drunk_time, level,
			Tunables.f(&"drunk", &"sway_amplitude"), Tunables.f(&"drunk", &"sway_period")))
		if _is_grounded() and is_controllable() \
				and randf() < Tunables.f(&"drunk", &"stumble_chance") * level * delta:
			var side := Vector3.RIGHT if randf() < 0.5 else Vector3.LEFT
			velocity += side.rotated(Vector3.UP, facing_yaw) * Tunables.f(&"drunk", &"stumble_speed")
	_wish_dir = Vector3(stick.x, 0.0, -stick.y).normalized().rotated(Vector3.UP, yaw)


## Makes `_current` the newest move at least `lag` seconds old. Sober, that is this tick's.
func _take_move(lag: float, delta: float) -> void:
	_clock += delta
	var newest := Move.new()
	newest.time = _clock
	newest.move = intent.move
	newest.run = intent.run
	newest.jump = intent.jump
	_pending.append(newest)
	_current.jump = false
	while not _pending.is_empty() and _pending[0].time <= _clock - lag:
		var jump := _current.jump
		_current = _pending.pop_front()
		_current.jump = _current.jump or jump    # a shrinking lag must not swallow a press


func _push_props() -> void:
	for i in get_slide_collision_count():
		var hit := get_slide_collision(i)
		var prop := hit.get_collider() as RigidBody3D
		if prop != null and prop.collision_layer & Layers.PROP:
			prop.apply_central_impulse(-hit.get_normal() * Tunables.f(&"player", &"push_impulse"))
