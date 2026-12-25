class_name CameraRig
extends Node3D
## Third-person camera that orbits a point above its target and comes closer rather than pass
## through a wall. It takes look input from the player and tells him which way it faces.
##
## Add it beside the target, not under it, in a parent that is not turned or scaled.

enum Mode { FOOT, VEHICLE, LIMP }

## Largest camera clearance. The point it orbits on foot is this close to a wall he leans on,
## and a wider sphere would start inside that wall and pull the camera into his head.
const MAX_CLEARANCE := CharacterBase.RADIUS * 0.9

## What the camera follows. The last `Player` put here keeps steering the view, and being told
## `yaw_deg`, while the target is his vehicle or his limp body.
var target: Node3D:
	set(value):
		target = value
		if value is Player:
			_player = value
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
		_swing_behind((target as RigidBody3D).linear_velocity, delta)

	var height := Tunables.f(&"camera", &"foot_height")
	var fov := Tunables.f(&"camera", &"foot_fov")
	var distance := Tunables.f(&"camera", &"foot_distance")
	match mode:
		Mode.VEHICLE:
			height = Tunables.f(&"camera", &"car_height")
			fov = Tunables.f(&"camera", &"car_fov")
			distance = Tunables.f(&"camera", &"car_distance")
		Mode.LIMP:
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


## Below walking pace the direction of travel is mostly noise, so the view stays put.
func _swing_behind(velocity: Vector3, delta: float) -> void:
	if Vector2(velocity.x, velocity.z).length() < Tunables.f(&"player", &"walk_speed"):
		return
	var lag := Tunables.f(&"camera", &"chase_lag")
	var turn := 1.0 - exp(-delta / lag) if lag > 0.0 else 1.0
	yaw_deg = rad_to_deg(lerp_angle(deg_to_rad(yaw_deg), atan2(-velocity.x, -velocity.z), turn))
