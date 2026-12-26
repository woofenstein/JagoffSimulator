class_name Vehicle
extends RigidBody3D
## Something with one seat that a player gets into, drives and gets out of. The subclass gives
## it a body and drives it by `intent`; this is the driver's side of it: the seat, the area that
## is found when he looks for a vehicle, and where he stands when he gets out.
##
## Forward is -Z and right is +X. A subclass calls `_build_seat()` once from `_init()` and
## `_read_driver()` at the start of each physics tick, and holds still while `is_held()`.
##
## `drunk.level` is never read here, nor by `InputReader.read_drive()`: drink is for feet.

## What a man getting out must not be inside of.
const SOLID := Layers.WORLD | Layers.VEHICLE | Layers.PROP
## The ground he gets out on is looked for from this far above the origin of the vehicle to
## this far below it, along the way the vehicle stands: up a kerb or down a slope, but not down
## a drop nor on top of a wall.
const EXIT_GROUND_ABOVE := 0.2
const EXIT_GROUND_BELOW := 1.4
## Kept between his capsule and the ground when checking that nothing else is in its way.
const EXIT_MARGIN := 0.01
## A vehicle tilted further than this (the cosine, 60 degrees) has no left side to step out of:
## the exits are then laid out level around it.
const EXIT_UPRIGHT := 0.5

var intent := DriveIntent.new()
## Nobody is driving, and it is held where it stands: see `is_held()`.
var parked: bool = true:
	set(value):
		parked = value
		_hold_changed()
var driver: Player = null

## He has got in and not pressed a pedal afresh yet, so it stands as it did parked: see `is_held()`.
var _waits_for_pedal := false
## Which of the real controls have been down since before he got in. That was for something he
## did on foot (W also walks, the right trigger runs, Space jumps), so none of them is a press
## until it has been let go and pressed again.
var _throttle_from_before := false
var _brake_from_before := false
var _handbrake_from_before := false
## Where the driver's own origin goes (between his feet, not his hips).
var _seat := Node3D.new()
## The key of the character rig he plays in it.
var _seat_pose: StringName
var _doors := Area3D.new()
var _door_box: AABB
## In the order they are tried.
var _exits: PackedVector3Array
var _exit_query := PhysicsShapeQueryParameters3D.new()


## How far to the side of its middle something has to be to be out of its way, m: half the
## width of the widest box it is built of.
func half_width() -> float:
	var half := 0.0
	for child in get_children():
		var part := child as CollisionShape3D
		if part != null and part.shape is BoxShape3D:
			half = maxf(half, absf(part.position.x) + (part.shape as BoxShape3D).size.x * 0.5)
	return half


func forward_speed() -> float:
	return linear_velocity.dot(-global_transform.basis.z)


func speed() -> float:
	return linear_velocity.length()


## True while it is to stand where it is, whatever `intent` says: parked, or with a driver who
## has not pressed accelerate, the brake or the handbrake afresh since he got in. So a car on a hill
## does not roll away under him before he has done anything.
func is_held() -> bool:
	return parked or _waits_for_pedal


## Metres from `point` to the doors: what `player.interact_range` is compared with.
func door_distance(point: Vector3) -> float:
	var local := to_local(point)
	return local.distance_to(local.clamp(_door_box.position, _door_box.end))


## Whether `p` could take the seat. How far away he is does not come into it: see
## `Player.nearest_vehicle()`.
func can_enter(p: Player) -> bool:
	return not is_instance_valid(driver) and p.vehicle == null and p.is_controllable()


func enter(p: Player) -> bool:
	if not can_enter(p):
		return false
	driver = p
	intent = DriveIntent.new()
	_reset_controls()
	_waits_for_pedal = true
	var down := InputReader.read_drive() if p.use_input else DriveIntent.new()
	_throttle_from_before = down.throttle > 0.0
	_brake_from_before = down.brake > 0.0
	_handbrake_from_before = down.handbrake
	parked = false
	p.sit_in(self, _seat, _seat_pose)
	return true


## Slow enough, and there is somewhere to stand.
func can_exit() -> bool:
	return is_instance_valid(driver) and speed() <= Tunables.f(&"car", &"exit_max_speed") \
		and _free_exit().is_finite()


func exit() -> bool:
	if not can_exit():
		return false
	release_driver(exit_transform())
	return true


## Where he would stand if he got out now, turned the way the vehicle points. With no room
## anywhere it is his own side of the vehicle all the same: ask `can_exit()`.
func exit_transform() -> Transform3D:
	var at := _free_exit()
	if not at.is_finite():
		at = _exit_frame() * _exits[0]
	return Transform3D(Basis(Vector3.UP, _heading()), at)


## Puts the driver on his feet at `at`, whatever the speed and whatever is there, and parks.
func release_driver(at: Transform3D) -> void:
	if not is_instance_valid(driver):
		return
	var who := driver
	driver = null
	intent = DriveIntent.new()
	_waits_for_pedal = false
	parked = true
	who.stand_up_at(at)


# --- For the subclass

## `hips` is where the driver's hips go, `hips_in_pose` where they are from his own origin in
## `pose`, and `lean` how far back he leans, in degrees. `doors` is the box he has to be near to get in. `exits` are points beside the
## vehicle, his own side first. All in the vehicle's space.
func _build_seat(hips: Vector3, hips_in_pose: Vector3, lean: float, pose: StringName,
		doors: AABB, exits: PackedVector3Array) -> void:
	_seat.name = "Seat"
	var tilt := Basis(Vector3.RIGHT, deg_to_rad(lean))
	_seat.transform = Transform3D(tilt, hips - tilt * hips_in_pose)
	add_child(_seat)
	_seat_pose = pose
	_door_box = doors
	_exits = exits
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = doors.size
	shape.shape = box
	shape.position = doors.get_center()
	_doors.name = "Doors"
	_doors.collision_layer = Layers.INTERACT
	_doors.collision_mask = 0
	_doors.monitoring = false    # it is there to be found
	_doors.add_child(shape)
	add_child(_doors)
	var capsule := CapsuleShape3D.new()
	capsule.radius = CharacterBase.RADIUS
	capsule.height = CharacterBase.HEIGHT
	_exit_query.shape = capsule


## Takes `intent` from the real controls while a driver who uses them is aboard, and lets the
## vehicle go at his first fresh press of a pedal. Accelerate does nothing until it is one.
func _read_driver() -> void:
	if is_instance_valid(driver) and driver.use_input:
		intent = InputReader.read_drive()
	_throttle_from_before = _throttle_from_before and intent.throttle > 0.0
	_brake_from_before = _brake_from_before and intent.brake > 0.0
	_handbrake_from_before = _handbrake_from_before and intent.handbrake
	if _throttle_from_before:
		intent.throttle = 0.0
	if _waits_for_pedal and (intent.throttle > 0.0 or (intent.brake > 0.0 and not _brake_from_before) \
			or (intent.handbrake and not _handbrake_from_before)):
		_waits_for_pedal = false
		_hold_changed()


## Stands it at rest on the ground at `surface`, facing its -Z. Get its driver out first.
func place(_surface: Transform3D) -> void:
	pass


## `is_held()` may have changed.
func _hold_changed() -> void:
	pass


## Someone is getting in: forgets what the last driver was doing with the pedals and gears.
func _reset_controls() -> void:
	pass


# --- Getting out

func _heading() -> float:
	var back := global_transform.basis.z
	return atan2(back.x, back.z)


## The space the exits are laid out in.
func _exit_frame() -> Transform3D:
	if global_transform.basis.y.y >= EXIT_UPRIGHT:
		return global_transform
	return Transform3D(Basis(Vector3.UP, _heading()), global_position)


## The first exit with room for him, as the point his feet go. One with someone standing on it
## is used only if there is no other: they then part (see
## `CharacterBase.part_from_those_he_overlaps()`). `Vector3.INF` if there is none.
func _free_exit() -> Vector3:
	var frame := _exit_frame()
	for in_the_way: int in [SOLID | Layers.CHARACTER, SOLID]:
		for exit_point in _exits:
			var at := _standing_point(frame * exit_point)
			if at.is_finite() and _has_room(at, in_the_way) and _is_open(at):
				return at
	return Vector3.INF


## Where a standing capsule let down at `near` comes to rest on the world: on a slope or a
## kerb's edge that is higher than a ray finds the ground, and from there nothing pushes him
## out. `Vector3.INF` if it meets no ground.
func _standing_point(near: Vector3) -> Vector3:
	var from := near + Vector3.UP * EXIT_GROUND_ABOVE
	var drop := Vector3.DOWN * (EXIT_GROUND_ABOVE + EXIT_GROUND_BELOW)
	_exit_query.collision_mask = Layers.WORLD
	_exit_query.transform = _capsule_at(from)
	_exit_query.motion = drop
	var fell := get_world_3d().direct_space_state.cast_motion(_exit_query)[0]
	return from + drop * fell if fell < 1.0 else Vector3.INF


func _has_room(at: Vector3, in_the_way: int) -> bool:
	_exit_query.collision_mask = in_the_way
	_exit_query.transform = _capsule_at(at + Vector3.UP * EXIT_MARGIN)
	_exit_query.motion = Vector3.ZERO
	return get_world_3d().direct_space_state.intersect_shape(_exit_query, 1).is_empty()


## No wall between the seat and `at`, however thin.
func _is_open(at: Vector3) -> bool:
	var ray := PhysicsRayQueryParameters3D.create(to_global(Vector3(_seat.position.x, _door_box.get_center().y, 0.0)),
		at + Vector3.UP * CharacterBase.HEIGHT * 0.5, Layers.WORLD)
	return get_world_3d().direct_space_state.intersect_ray(ray).is_empty()


func _capsule_at(feet: Vector3) -> Transform3D:
	return Transform3D(Basis.IDENTITY, feet + Vector3.UP * CharacterBase.HEIGHT * 0.5)
