class_name CameraRig
extends Node3D
## Third-person camera that orbits a point above its target and comes closer rather than pass
## through a wall. It takes look input from the player and tells him which way it faces.
##
## Add it beside the target, not under it, in a parent that is not turned or scaled.

enum Mode { FOOT, VEHICLE, LIMP }

## Largest camera clearance. The point it orbits on foot is this close to a wall he leans on,
## and a wider sphere would start inside that wall, which makes the cast ignore it.
const MAX_CLEARANCE := CharacterBase.RADIUS * 0.9

## What the camera follows. The last `Player` put here keeps steering the view, and being told
## `yaw_deg`, while the target is his vehicle or his limp body. When he gets into a vehicle or out
## of it, and when he is knocked down or gets up again, the camera goes with him by itself:
## `target` and `mode` both change. Knocked down, it follows his hips wherever he is thrown.
var target: Node3D:
	set(value):
		target = value
		if value is Player and value != _player:
			if is_instance_valid(_player):
				_player.entered_vehicle.disconnect(_on_entered_vehicle)
				_player.left_vehicle.disconnect(_on_left_vehicle)
				_player.knockdown.went_limp.disconnect(_on_went_limp)
				_player.knockdown.got_up.disconnect(_on_got_up)
			_player = value
			_player.entered_vehicle.connect(_on_entered_vehicle)
			_player.left_vehicle.connect(_on_left_vehicle)
			_player.knockdown.went_limp.connect(_on_went_limp)
			_player.knockdown.got_up.connect(_on_got_up)
		_arm.clear_excluded_objects()
		if value is CollisionObject3D:
			_arm.add_excluded_object((value as CollisionObject3D).get_rid())
var mode: Mode = Mode.FOOT
## 0 looks along -Z, positive is to the left, as in `Player.camera_yaw`.
var yaw_deg: float = 0.0
## 0 is level, positive looks up.
var pitch_deg: float = 0.0
## The arm sets its position every tick. Its rotation, `h_offset` and `v_offset` are free.
var camera: Camera3D

var _player: Player
var _arm := SpringArm3D.new()
var _clearance := SphereShape3D.new()
## Seconds since the player last moved the view.
var _look_idle := 0.0
## How far above his feet the player's hips were when he was knocked down. While he is down the
## camera follows his hips, and orbits this much lower above them, so that the point it orbits
## does not jump as he goes down and as he stands.
var _hips_above_feet := 0.0


func _init() -> void:
	# After everything that moves. The arm places the camera on its own tick, so it must share
	# the rig's priority to run after it.
	process_physics_priority = 1
	_arm.process_physics_priority = 1
	_arm.collision_mask = Layers.WORLD | Layers.VEHICLE
	# SpringArm3D ignores its own `margin` unless it casts a ray, and a ray lets the camera
	# graze a wall and see through it. A sphere keeps the margin on every side.
	_arm.shape = _clearance
	add_child(_arm)
	camera = Camera3D.new()
	camera.current = true
	_arm.add_child(camera)


func _physics_process(delta: float) -> void:
	_look_idle += delta
	apply_look(_player.intent.look if is_instance_valid(_player) else Vector2.ZERO)
	if mode == Mode.VEHICLE and is_instance_valid(target) and target is RigidBody3D \
			and _look_idle >= Tunables.f(&"camera", &"recenter_delay"):
		_swing_behind(target as RigidBody3D, delta)

	var height := Tunables.f(&"camera", &"foot_height")
	var fov := Tunables.f(&"camera", &"foot_fov")
	var distance := Tunables.f(&"camera", &"foot_distance")
	match mode:
		Mode.VEHICLE:
			height = Tunables.f(&"camera", &"car_height")
			fov = Tunables.f(&"camera", &"car_fov")
			distance = Tunables.f(&"camera", &"car_distance")
		Mode.LIMP:
			height -= _hips_above_feet
			distance = Tunables.f(&"camera", &"limp_distance")
	if is_instance_valid(target):
		global_position = target.global_position
	_arm.position.y = height
	_arm.rotation = Vector3(deg_to_rad(pitch_deg), deg_to_rad(yaw_deg), 0.0)
	_arm.spring_length = distance
	_clearance.radius = minf(Tunables.f(&"camera", &"collision_margin"), MAX_CLEARANCE)
	camera.fov = fov
	if is_instance_valid(_player):
		_player.camera_yaw = yaw_deg


## Turns the view by `delta_deg`: x right, y up.
func apply_look(delta_deg: Vector2) -> void:
	if not delta_deg.is_zero_approx():
		_look_idle = 0.0
	yaw_deg -= delta_deg.x
	pitch_deg = clampf(pitch_deg + delta_deg.y,
		Tunables.f(&"camera", &"pitch_min"), Tunables.f(&"camera", &"pitch_max"))


## The way the camera faces, level, length 1.
func forward_flat() -> Vector3:
	return Vector3.FORWARD.rotated(Vector3.UP, deg_to_rad(yaw_deg))


## Metres from the point the camera orbits to the camera, as of the last physics tick.
func current_distance() -> float:
	return _arm.get_hit_length()


func _on_entered_vehicle(v: Node3D) -> void:
	target = v
	mode = Mode.VEHICLE


func _on_left_vehicle(_v: Node3D) -> void:
	target = _player
	mode = Mode.FOOT


func _on_went_limp() -> void:
	var hips := _player.knockdown.follow_node()
	if mode != Mode.LIMP:    # hit again while getting up, it is following his hips already
		_hips_above_feet = hips.global_position.y - _player.global_position.y
	target = hips
	mode = Mode.LIMP


func _on_got_up() -> void:
	target = _player
	mode = Mode.FOOT


## Goes by where the vehicle points, not by where it is going: backing up or sliding, it is
## still seen from behind. Only its heading counts, so the view does not nod and roll with the
## body. All but standing still, it leaves the view where the player has it.
func _swing_behind(body: RigidBody3D, delta: float) -> void:
	var velocity := body.linear_velocity
	if Vector2(velocity.x, velocity.z).length() < Tunables.f(&"camera", &"chase_min_speed"):
		return
	var back := body.global_basis.z
	var lag := Tunables.f(&"camera", &"chase_lag")
	var turn := 1.0 - exp(-delta / lag) if lag > 0.0 else 1.0
	yaw_deg = rad_to_deg(lerp_angle(deg_to_rad(yaw_deg), atan2(back.x, back.z), turn))
