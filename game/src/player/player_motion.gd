class_name PlayerMotion
extends RefCounted
## The arithmetic of moving on foot, free of nodes and tunables.


## Moves the horizontal part of `current` toward `wish_dir * target_speed` at `accel`, or toward
## rest at `decel` when `wish_dir` is zero. The vertical part is kept.
static func step_velocity(current: Vector3, wish_dir: Vector3, target_speed: float,
		accel: float, decel: float, delta: float) -> Vector3:
	var rate := decel if wish_dir.is_zero_approx() else accel
	var flat := Vector3(current.x, 0.0, current.z)
	var target := Vector3(wish_dir.x, 0.0, wish_dir.z) * target_speed
	var next := flat.move_toward(target, rate * delta)
	return Vector3(next.x, current.y, next.z)


## Turns `current_yaw` toward `target_yaw` the short way round. Yaws are in radians.
static func step_heading(current_yaw: float, target_yaw: float, max_rate_deg_s: float,
		delta: float) -> float:
	return wrapf(rotate_toward(current_yaw, target_yaw, deg_to_rad(max_rate_deg_s) * delta), -PI, PI)


## Take-off speed that reaches `height` under `gravity`.
static func jump_velocity(height: float, gravity: float) -> float:
	return sqrt(2.0 * gravity * height)
