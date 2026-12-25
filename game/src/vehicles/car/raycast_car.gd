class_name RaycastCar
extends Vehicle
## A car on four raycast wheels: each wheel is a ray, a spring and damper, and a tyre whose
## grip depends on the load it carries. Forward is -Z and right is +X. The origin is on the
## centre line, midway between the axles, at the height of the suspension mounts; at rest it
## stands ride_height() above the ground. Built in code from plain boxes.
##
## Every [car] tunable is read each tick. `drunk.level` is never read here. Getting in and out
## is in `Vehicle`.
##
## A parked car, and one whose driver has not touched a pedal yet (`is_held()`), has all four
## wheels locked and ignores `intent`. Once it is all but still and
## nothing is touching it, it is held in place asleep (see _settled) until something hits it
## or it is let go. Hit, it slides on its locked wheels and is held again where it
## stops.

const WHEELBASE := 2.70
const TRACK := 1.55
## The whole body, sills to roof: width, height, length. A lower box with the cabin box on top.
const BODY_SIZE := Vector3(1.85, 1.25, 4.6)
const HULL_HEIGHT := 0.70
const CABIN_SIZE := Vector3(1.60, BODY_SIZE.y - HULL_HEIGHT, 2.30)
## How far behind the origin the middle of the cabin is.
const CABIN_BACK := 0.30
## Underside and bonnet line of the body you see, from the origin.
const BODY_BOTTOM := -0.19
const HULL_TOP := BODY_BOTTOM + HULL_HEIGHT
## Underside of the body that collides. It is higher than the one you see, at the suspension
## mounts: kerbs, the foot of the hill, a fallen cone and a limp body pass under it, where a
## solid floor 0.2 m off the road would ride up on them and throw the car.
const COLLISION_BOTTOM := 0.0
const WHEEL_WIDTH := 0.22
## Wheel arches cut into the sides of the lower box: their length and the height of their top.
const ARCH_LENGTH := 0.95
const ARCH_TOP := 0.33
## The centre of mass is this far ahead of the middle of the wheelbase (54 % on the front axle).
const COM_FORWARD := 0.10
## Radii of gyration in m about the car's X (pitch), Y (yaw) and Z (roll): inertia = mass * r^2.
const GYRATION := Vector3(1.35, 1.40, 0.62)

## The driver's hips, on the left as he sits, and how far he leans back, in degrees. Sitting up
## straight he is taller than the body is inside: his head or his feet would stick out of it.
const DRIVER_HIPS := Vector3(-0.40, 0.20, 0.30)
const DRIVER_LEAN := 18.0
## Where the `sit` pose has the hips, from the origin of the character rig.
const HIPS_IN_SIT := Vector3(0.0, 0.52, 0.30)
## Beside the body, his own side first, then the other, then behind the boot. His capsule is
## 0.25 m clear of the body at the sides and 0.38 m behind.
const EXITS: Array[Vector3] = [Vector3(-1.5, 0.0, 0.0), Vector3(1.5, 0.0, 0.0), Vector3(0.0, 0.0, 3.0)]

const FRONT_LEFT := 0
const FRONT_RIGHT := 1
const REAR_LEFT := 2
const REAR_RIGHT := 3

## A ray hit whose normal is further than 60 degrees from the car's up is not ground: it is the
## side of a slab, met exactly on a seam between two pieces of road. The height of such a hit is
## right, so the wheel keeps it and pushes along the car's up instead.
const MIN_GROUND_DOT := 0.5
## `brake_reverse` selects reverse only when pressed while the car is slower than this (m/s).
const REVERSE_SELECT_SPEED := 1.0
## A parked car is held once it is slower than this (m/s) and than `park_hold_turn`, on at
## least this many wheels, with its springs carrying its weight to within `park_balance`.
const PARK_HOLD_SPEED := 0.2
const PARK_MIN_WHEELS := 3

const BODY_COLOR := Color(0.52, 0.27, 0.2)
const CABIN_COLOR := Color(0.2, 0.22, 0.25)
const TIRE_COLOR := Color(0.07, 0.07, 0.07)
const HUB_COLOR := Color(0.65, 0.65, 0.65)
const HEADLIGHT_COLOR := Color(0.9, 0.88, 0.7)
const TAIL_LIGHT_COLOR := Color(0.7, 0.08, 0.06)


class Wheel extends RefCounted:
	## Top of the suspension, in the car's space. The ray starts here.
	var mount: Vector3
	var front: bool
	## Steers.
	var pivot: Node3D
	## Spins.
	var spinner: Node3D
	var grounded := false
	var compression := 0.0
	var point := Vector3.ZERO
	var normal := Vector3.UP
	## Radians, positive to the right.
	var steer := 0.0
	## Force in N pressing the tyre on the ground this tick, and the part of it that the spring
	## and bump stop give with the car standing still.
	var load_n := 0.0
	var spring_n := 0.0
	## Wind-up of the tyre along and across the wheel (TireMath.hold_offset).
	var hold_long := 0.0
	var hold_lat := 0.0

	func reset() -> void:
		grounded = false
		compression = 0.0
		normal = Vector3.UP
		load_n = 0.0
		spring_n = 0.0
		hold_long = 0.0
		hold_lat = 0.0


var _drivetrain := Drivetrain.new()
var _wheels: Array[Wheel] = []
var _ray := PhysicsRayQueryParameters3D.new()
var _wheel_mesh := CylinderMesh.new()
var _gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")
## Radians, positive to the right.
var _steer := 0.0
var _throttle := 0.0
var _brake := 0.0
var _handbrake := false
var _reversing := false
## The brake has been down since the car was moving, or since before the driver got in: it stops
## the car and holds it, and must be let go and pressed again to back up.
var _brake_held_from_speed := false


func _init() -> void:
	add_to_group(&"vehicle")
	collision_layer = Layers.VEHICLE
	collision_mask = Layers.WORLD | Layers.VEHICLE | Layers.PROP
	can_sleep = parked
	# The project's default damping (0.1 /s) would outweigh the air drag many times over.
	linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	angular_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	linear_damp = 0.0
	angular_damp = 0.0
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	physics_material_override = PhysicsMaterial.new()
	# Only to know whether anything is touching a parked car (see _settled).
	contact_monitor = true
	max_contacts_reported = 1
	_ray.collision_mask = Layers.WORLD
	_build_body()
	_build_wheels()
	# The doors are the sides of the body along the cabin.
	_build_seat(DRIVER_HIPS, HIPS_IN_SIT, DRIVER_LEAN, &"sit", AABB(
		Vector3(-BODY_SIZE.x * 0.5, BODY_BOTTOM, CABIN_BACK - CABIN_SIZE.z * 0.5),
		Vector3(BODY_SIZE.x, BODY_SIZE.y, CABIN_SIZE.z)), PackedVector3Array(EXITS))
	_sync_tunables()


func wheels_on_ground() -> int:
	var count := 0
	for wheel in _wheels:
		if wheel.grounded:
			count += 1
	return count


## Height of the origin above the ground when the car stands at rest, with the tunables as they
## are now.
func ride_height() -> float:
	return _reach() - (_rest_compression(true) + _rest_compression(false)) * 0.5


## Steering angle in radians at the middle of the front axle, positive to the right.
func steer_angle() -> float:
	return _steer


## Wheels are numbered FRONT_LEFT, FRONT_RIGHT, REAR_LEFT, REAR_RIGHT.
func wheel_grounded(index: int) -> bool:
	return _wheels[index].grounded


## How far the wheel's spring is squeezed, in m; 0 when the wheel hangs free.
func wheel_compression(index: int) -> float:
	return _wheels[index].compression


## The direction the ground pushes the wheel, in world space.
func wheel_normal(index: int) -> Vector3:
	return _wheels[index].normal


## Stands the car at rest on the ground at `surface` (origin on the surface, -Z forward, Y the
## surface normal), lifted to its ride height, with everything it remembers cleared. It does
## not change `parked`.
func place(surface: Transform3D) -> void:
	_sync_tunables()
	var level := surface.orthonormalized()
	var nose_down := asin(clampf((_rest_compression(true) - _rest_compression(false)) / WHEELBASE, -1.0, 1.0))
	var at := Transform3D(level.basis * Basis(Vector3.RIGHT, -nose_down), level.origin + level.basis.y * ride_height())
	if is_inside_tree():
		global_transform = at
		# Tell the physics now. Left to the engine's queue, a move made while a frame is being
		# drawn is undone by the next read-back of where the physics had the body.
		force_update_transform()
	else:
		transform = at
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	sleeping = false
	_steer = 0.0
	_reset_controls()
	_brake_held_from_speed = false
	for wheel in _wheels:
		wheel.reset()
		wheel.steer = 0.0
		wheel.spinner.rotation.x = 0.0
	_pose_wheels()


## The ground normal a wheel should use for a ray hit, given the car's up.
static func contact_normal(hit_normal: Vector3, up: Vector3) -> Vector3:
	return hit_normal if hit_normal.dot(up) >= MIN_GROUND_DOT else up


func _physics_process(delta: float) -> void:
	_sync_tunables()
	_read_driver()
	if intent.brake <= 0.0:
		_brake_held_from_speed = false    # also while held: the press that lets it go is a fresh one
	if is_held() and sleeping:
		return
	_cast_wheels()
	_load_wheels()
	if is_held():
		_throttle = 0.0
		_brake = 0.0
		_handbrake = false
		if _settled():
			linear_velocity = Vector3.ZERO
			angular_velocity = Vector3.ZERO
			sleeping = true
			_pose_wheels()
			return
	else:
		_read_intent(delta)
	_apply_forces(delta)
	_pose_wheels()


func _hold_changed() -> void:
	can_sleep = is_held()
	if not can_sleep:
		sleeping = false


## In first gear with no pedal down. One that is already down as he gets in (S also walks him
## backwards) brakes, but does not reverse until it is pressed afresh. The front wheels stay as
## the last driver left them and turn from there.
func _reset_controls() -> void:
	_throttle = 0.0
	_brake = 0.0
	_handbrake = false
	_reversing = false
	_brake_held_from_speed = true
	_drivetrain.gear = 1


## Mass, inertia, centre of mass, hull friction and wheel size follow the tunables.
func _sync_tunables() -> void:
	var tuned_mass := Tunables.f(&"car", &"mass")
	if not is_equal_approx(mass, tuned_mass):
		mass = tuned_mass
		inertia = GYRATION * GYRATION * tuned_mass
	var com := Vector3(0.0, Tunables.f(&"car", &"com_height") - ride_height(), -COM_FORWARD)
	if not center_of_mass.is_equal_approx(com):
		center_of_mass = com
	var friction := Tunables.f(&"car", &"hull_friction")
	if not is_equal_approx(physics_material_override.friction, friction):
		physics_material_override.friction = friction
	var radius := Tunables.f(&"car", &"wheel_radius")
	if not is_equal_approx(_wheel_mesh.top_radius, radius):
		_wheel_mesh.top_radius = radius
		_wheel_mesh.bottom_radius = radius


func _reach() -> float:
	return Tunables.f(&"car", &"suspension_travel") + Tunables.f(&"car", &"wheel_radius")


## How far one wheel of the front or rear axle is squeezed when the car stands on level ground.
func _rest_compression(front: bool) -> float:
	var front_share := 0.5 + COM_FORWARD / WHEELBASE
	var carried := Tunables.f(&"car", &"mass") * _gravity * (front_share if front else 1.0 - front_share) * 0.5
	var spring := Tunables.f(&"car", &"spring_rate")
	var travel := Tunables.f(&"car", &"suspension_travel")
	if carried <= spring * travel:
		return carried / spring
	return minf(travel + (carried - spring * travel) / (spring + Tunables.f(&"car", &"bump_stop_rate")), _reach())


## One ray per wheel, straight down the car from the suspension mount. Only the world counts as
## ground: a loose prop under a wheel must not lift the car.
func _cast_wheels() -> void:
	var xform := global_transform
	var up := xform.basis.y
	var reach := _reach()
	var space := get_world_3d().direct_space_state
	for wheel in _wheels:
		var from := xform * wheel.mount
		_ray.from = from
		_ray.to = from - up * reach
		var hit := space.intersect_ray(_ray)
		if hit.is_empty():
			wheel.reset()
			continue
		wheel.grounded = true
		wheel.point = hit.position
		wheel.compression = reach - from.distance_to(wheel.point)
		wheel.normal = contact_normal(hit.normal, up)


## Spring, damper, bump stop and anti-roll bar: the force pressing each tyre on the ground.
## The bump stop is an extra spring (`bump_stop_rate`) once a wheel is pushed past
## `suspension_travel`, so an overloaded or hard-landing car sits on it and not on its floor.
func _load_wheels() -> void:
	var com := global_transform * center_of_mass
	var spring := Tunables.f(&"car", &"spring_rate")
	var damper := Tunables.f(&"car", &"damper")
	var travel := Tunables.f(&"car", &"suspension_travel")
	var bump_stop_rate := Tunables.f(&"car", &"bump_stop_rate")
	for wheel in _wheels:
		wheel.load_n = 0.0
		if wheel.grounded:
			# How fast the body is closing on the ground here. Taken from the body's motion, not
			# from the change in ray length, so a step in the ground is felt through the spring
			# and does not read as an instant, enormous damper speed.
			var closing := -_velocity_at(wheel.point, com).dot(wheel.normal)
			var bump_stop := SuspensionMath.force(wheel.compression - travel, 0.0, bump_stop_rate, 0.0)
			wheel.spring_n = SuspensionMath.force(wheel.compression, 0.0, spring, 0.0) + bump_stop
			wheel.load_n = SuspensionMath.force(wheel.compression, closing, spring, damper) + bump_stop
	var anti_roll := Tunables.f(&"car", &"anti_roll")
	for axle: int in [FRONT_LEFT, REAR_LEFT]:
		var left := _wheels[axle]
		var right := _wheels[axle + 1]
		var bar := anti_roll * (left.compression - right.compression)
		if left.grounded:
			left.load_n = maxf(left.load_n + bar, 0.0)
		if right.grounded:
			right.load_n = maxf(right.load_n - bar, 0.0)


## True when a parked car is all but still, standing where its springs carry it, with nothing
## touching it. A car that something leans on stays awake on its locked wheels instead: put
## to sleep, it would be woken every tick and moved a little each time with no tyres to resist.
func _settled() -> bool:
	if wheels_on_ground() < PARK_MIN_WHEELS or get_contact_count() > 0:
		return false
	if linear_velocity.length() >= PARK_HOLD_SPEED \
			or angular_velocity.length() >= Tunables.f(&"car", &"park_hold_turn"):
		return false
	var up := global_transform.basis.y
	var carried := 0.0
	for wheel in _wheels:
		carried += wheel.spring_n * wheel.normal.dot(up)
	var weight := mass * _gravity * up.dot(Vector3.UP)
	return absf(carried - weight) < weight * Tunables.f(&"car", &"park_balance")


## Steering, reverse selection and gear, from `intent`.
func _read_intent(delta: float) -> void:
	var throttle := clampf(intent.throttle, 0.0, 1.0)
	var brake := clampf(intent.brake, 0.0, 1.0)
	var along := forward_speed()
	# brake_reverse brakes a moving car, whichever way it is moving (after a spin that can be
	# backwards or sideways), and holds it once stopped. Pressed afresh on a car that is all but
	# stopped, it selects reverse and drives it back.
	if brake > 0.0 and not _reversing and speed() >= REVERSE_SELECT_SPEED:
		_brake_held_from_speed = true
	if _reversing:
		if throttle > 0.0 and along > -REVERSE_SELECT_SPEED:
			_reversing = false
	elif brake > 0.0 and throttle <= 0.0 and not _brake_held_from_speed:
		_reversing = true
	_drivetrain.update_gear(along, _reversing)
	# Backing up, the two pedals swap: brake_reverse drives and accelerate brakes.
	_throttle = brake if _reversing else throttle
	_brake = throttle if _reversing else brake
	_handbrake = intent.handbrake

	var lock := lerpf(Tunables.f(&"car", &"steer_max"), Tunables.f(&"car", &"steer_min"),
		clampf(speed() / Tunables.f(&"car", &"steer_speed_ref"), 0.0, 1.0))
	var target := clampf(intent.steer, -1.0, 1.0) * deg_to_rad(lock)
	_steer = move_toward(_steer, target, deg_to_rad(Tunables.f(&"car", &"steer_rate")) * delta)
	# The inside wheel turns more than the outside one, so that both roll round the centre
	# the rear axle points at. With one angle for both they scrub against each other.
	var turn_radius := WHEELBASE / tan(_steer) if not is_zero_approx(_steer) else INF
	for wheel in _wheels:
		if wheel.front:
			wheel.steer = atan(WHEELBASE / (turn_radius - wheel.mount.x))


## Suspension, tyre and air forces for this tick, applied as one force and one torque about
## the centre of mass.
func _apply_forces(delta: float) -> void:
	var xform := global_transform
	var com := xform * center_of_mass
	var up := xform.basis.y
	var forward := -xform.basis.z
	var grip := Tunables.f(&"car", &"tire_grip")
	var peak := deg_to_rad(Tunables.f(&"car", &"tire_peak_slip"))
	var slide := Tunables.f(&"car", &"tire_slide_grip_fraction")
	var handbrake_grip := Tunables.f(&"car", &"handbrake_rear_grip")
	var held := is_held()
	var drive := 0.0 if held else _drivetrain.drive_force(_throttle, linear_velocity.dot(forward))
	var drive_bias := Tunables.f(&"car", &"drive_bias")
	var front_drive := _axle_drive(drive * (1.0 - drive_bias), FRONT_LEFT, grip)
	var rear_drive := 0.0 if _handbrake else _axle_drive(drive * drive_bias, REAR_LEFT, grip)
	var brake := Tunables.f(&"car", &"brake_force") * _brake
	var brake_front_bias := Tunables.f(&"car", &"brake_front_bias")
	var rolling_resistance := Tunables.f(&"car", &"rolling_resistance") / _wheels.size()
	# Below `tire_hold_speed` at the contact a tyre holds sideways like a brake (TireMath.hold);
	# above `tire_slip_speed` it corners by slip angle, which means nothing at a standstill.
	var hold_length := Tunables.f(&"car", &"tire_hold_length")
	var hold_below := Tunables.f(&"car", &"tire_hold_speed")
	var slip_above := maxf(Tunables.f(&"car", &"tire_slip_speed"), hold_below + 0.01)

	var force := -linear_velocity * linear_velocity.length() * Tunables.f(&"car", &"drag")
	var torque := Vector3.ZERO
	for wheel in _wheels:
		if wheel.load_n <= 0.0:
			wheel.hold_long = 0.0
			wheel.hold_lat = 0.0
			continue
		var push := wheel.normal * wheel.load_n
		var heading := forward.rotated(up, -wheel.steer)
		var along := heading.slide(wheel.normal)
		if along.length_squared() > 0.0001:
			along = along.normalized()
			var across := along.cross(wheel.normal)
			var velocity := _velocity_at(wheel.point, com)
			var long_speed := velocity.dot(along)
			var lat_speed := velocity.dot(across)
			var grip_n := grip * wheel.load_n
			var hand_braked := _handbrake and not wheel.front

			# Along the wheel: the engine pushes; brakes and rolling resistance oppose travel.
			# A locked wheel slides.
			var engine := 0.0
			var resist := grip_n * slide
			if not (held or hand_braked):
				engine = front_drive if wheel.front else rear_drive
				resist = brake * (brake_front_bias if wheel.front else 1.0 - brake_front_bias) * 0.5 \
					+ rolling_resistance
			wheel.hold_long = TireMath.hold_offset(wheel.hold_long, long_speed, delta, wheel.load_n, resist, hold_length)
			var long_n := engine + TireMath.hold(wheel.hold_long, long_speed, wheel.load_n, resist, hold_length)

			# Across the wheel: cornering force by slip angle, or a hold when all but stopped.
			var rolling := clampf((Vector2(long_speed, lat_speed).length() - hold_below) / (slip_above - hold_below), 0.0, 1.0)
			wheel.hold_lat = 0.0 if rolling >= 1.0 \
				else TireMath.hold_offset(wheel.hold_lat, lat_speed, delta, wheel.load_n, grip_n, hold_length)
			var lat_n := lerpf(
				TireMath.hold(wheel.hold_lat, lat_speed, wheel.load_n, grip_n, hold_length),
				TireMath.lateral(TireMath.slip_angle(long_speed, lat_speed), wheel.load_n, grip, peak, slide),
				rolling)
			if hand_braked:
				lat_n *= handbrake_grip

			var tire := TireMath.clamp_circle(long_n, lat_n, grip_n)
			push += along * tire.x + across * tire.y
			if not (held or hand_braked):
				wheel.spinner.rotation.x = wrapf(
					wheel.spinner.rotation.x - long_speed / Tunables.f(&"car", &"wheel_radius") * delta, -PI, PI)
		force += push
		torque += (wheel.point - com).cross(push)
	apply_central_force(force)
	apply_torque(torque)


## The engine's push at each wheel of an axle, given the push meant for the pair. The axle has
## an open differential: both wheels get the same, and no more than the one carrying less load
## can put down. So a wheel that is unloaded in a corner, or in the air, limits both.
func _axle_drive(axle_force: float, left: int, grip: float) -> float:
	var limit := grip * minf(_wheels[left].load_n, _wheels[left + 1].load_n)
	return clampf(axle_force * 0.5, -limit, limit)


func _velocity_at(point: Vector3, com: Vector3) -> Vector3:
	return linear_velocity + angular_velocity.cross(point - com)


## Puts the wheels you see where the suspension has them.
func _pose_wheels() -> void:
	var travel := Tunables.f(&"car", &"suspension_travel")
	for wheel in _wheels:
		wheel.pivot.position = wheel.mount + Vector3.DOWN * (travel - wheel.compression)
		wheel.pivot.rotation.y = -wheel.steer


func _build_body() -> void:
	var half_length := BODY_SIZE.z * 0.5
	var hull_shape := Vector3(BODY_SIZE.x, HULL_TOP - COLLISION_BOTTOM, BODY_SIZE.z)
	_add_shape(hull_shape, Vector3(0.0, (HULL_TOP + COLLISION_BOTTOM) * 0.5, 0.0))
	var cabin_at := Vector3(0.0, HULL_TOP + CABIN_SIZE.y * 0.5, CABIN_BACK)
	_add_shape(CABIN_SIZE, cabin_at)
	_add_box(CABIN_SIZE, cabin_at, CABIN_COLOR)

	# The lower box with a wheel arch cut into each corner: a narrow tub between the wheels,
	# the bonnet, roof-line and boot deck above them, and full-width sides between and beyond.
	var low := ARCH_TOP - BODY_BOTTOM
	var low_y := (ARCH_TOP + BODY_BOTTOM) * 0.5
	var arch_inner := WHEELBASE * 0.5 - ARCH_LENGTH * 0.5
	var arch_outer := WHEELBASE * 0.5 + ARCH_LENGTH * 0.5
	_add_box(Vector3(TRACK - WHEEL_WIDTH - 0.08, low, BODY_SIZE.z), Vector3(0.0, low_y, 0.0), BODY_COLOR)
	_add_box(Vector3(BODY_SIZE.x, HULL_TOP - ARCH_TOP, BODY_SIZE.z), Vector3(0.0, (HULL_TOP + ARCH_TOP) * 0.5, 0.0), BODY_COLOR)
	_add_box(Vector3(BODY_SIZE.x, low, arch_inner * 2.0), Vector3(0.0, low_y, 0.0), BODY_COLOR)
	for end: float in [-1.0, 1.0]:
		_add_box(Vector3(BODY_SIZE.x, low, half_length - arch_outer),
			Vector3(0.0, low_y, end * (half_length + arch_outer) * 0.5), BODY_COLOR)
		for side: float in [-1.0, 1.0]:
			_add_box(Vector3(0.3, 0.12, 0.04), Vector3(side * 0.65, 0.3, end * (half_length + 0.01)),
				HEADLIGHT_COLOR if end < 0.0 else TAIL_LIGHT_COLOR)


func _build_wheels() -> void:
	_wheel_mesh.height = WHEEL_WIDTH
	_wheel_mesh.material = _material(TIRE_COLOR)
	for index in 4:
		var wheel := Wheel.new()
		wheel.front = index < REAR_LEFT
		var side := -1.0 if index % 2 == 0 else 1.0
		wheel.mount = Vector3(side * TRACK * 0.5, 0.0, (-0.5 if wheel.front else 0.5) * WHEELBASE)
		wheel.pivot = Node3D.new()
		add_child(wheel.pivot)
		wheel.spinner = Node3D.new()
		wheel.pivot.add_child(wheel.spinner)
		var tire := MeshInstance3D.new()
		tire.mesh = _wheel_mesh
		tire.rotation.z = PI / 2.0
		wheel.spinner.add_child(tire)
		# A bar across the hub, so the wheel can be seen to turn.
		var hub := _box_mesh(Vector3(WHEEL_WIDTH + 0.02, 0.4, 0.07), HUB_COLOR)
		wheel.spinner.add_child(hub)
		_wheels.append(wheel)
	_pose_wheels()


func _add_shape(size: Vector3, at: Vector3) -> void:
	var shape := BoxShape3D.new()
	shape.size = size
	var node := CollisionShape3D.new()
	node.shape = shape
	node.position = at
	add_child(node)


func _add_box(size: Vector3, at: Vector3, color: Color) -> void:
	var node := _box_mesh(size, color)
	node.position = at
	add_child(node)


func _box_mesh(size: Vector3, color: Color) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = _material(color)
	var node := MeshInstance3D.new()
	node.mesh = mesh
	return node


func _material(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	return material
