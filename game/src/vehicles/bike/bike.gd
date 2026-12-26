class_name Bike
extends Vehicle
## A bicycle on two raycast wheels, one behind the other. Forward is -Z and right is +X. The
## origin is midway between the hubs: standing at rest it is WHEEL_RADIUS above the ground.
## Built in code from plain boxes and cylinders. Getting on and off is in `Vehicle`.
##
## It cannot tip. Its roll is held level and its pitch follows the ground under the two wheels
## (`_hold_upright()`); only its heading is left to the tyres. The lean into a corner is for the
## eye alone: the frame and the rider lean, the body and its shapes do not.
##
## Pedalling pushes up to `bike.top_speed` and no further; downhill nothing holds it back but the
## air. The handbrake is the brake at full strength, and there is no reverse. Held (`is_held()`)
## it stands on locked wheels and goes to sleep where it is, as a parked car does, until
## something hits it or it is let go.
##
## A sudden change of speed throws the rider off, and so does a sudden change of direction if
## something hit the frame: see `_watch_for_crash()`.
##
## Every [bike] tunable is read each tick. The [car] ones that say when a tyre or a parked
## vehicle counts as standing still serve here too. `drunk.level` is never read.

## He has been thrown off. `velocity` is what the bike was doing before the crash.
signal crashed(velocity: Vector3)

const WHEEL_RADIUS := 0.34
const WHEELBASE := 1.05
const WHEEL_WIDTH := 0.05
## The frame that collides: width, height, length. It reaches from the front of one tyre to the
## back of the other, so a wall meets it and not the rays. Its floor is at the hubs, so that a
## kerb, the foot of a hill or a limp body passes under it.
const FRAME_SIZE := Vector3(0.16, 0.60, WHEELBASE + 2.0 * WHEEL_RADIUS)
const BARS_SIZE := Vector3(0.56, 0.08, 0.08)
const BARS_AT := Vector3(0.0, 0.80, -0.32)
const TOP := BARS_AT.y + BARS_SIZE.y * 0.5
const COM := Vector3(0.0, 0.35, 0.0)
## The wheel rays start this far above the hubs, so that a kerb is met from above.
const RAY_TOP := 0.35
## Radii of gyration in m about the bike's X, Y and Z: inertia = mass * r^2. About the vertical
## it is a bike's; about the other two it is so large that nothing it runs into turns it over.
const GYRATION := Vector3(10.0, 0.55, 10.0)
## How fast it is brought back upright, 1/s, and the steepest it can point up or down, in degrees.
const UPRIGHT_RATE := 30.0
const MAX_PITCH := 50.0
## Leaning less than this, in radians (half a degree), it is seen to stand straight.
const STRAIGHT := 0.009

## The rider's hips, on the saddle, and how far he leans back, in degrees.
const RIDER_HIPS := Vector3(0.0, 0.62, 0.22)
const RIDER_LEAN := -24.0
## Where the `ride` pose has the hips, from the origin of the character rig.
const HIPS_IN_RIDE := Vector3(0.0, 0.52, 0.30)
## On his left, on his right, behind. His capsule is 0.2 m clear of the handlebars at the sides.
const EXITS: Array[Vector3] = [Vector3(-0.8, 0.0, 0.0), Vector3(0.8, 0.0, 0.0), Vector3(0.0, 0.0, 1.4)]
## Kept between the bike and the feet of a rider who is thrown over it.
const THROW_CLEAR := 0.05

const FRAME_COLOR := Color(0.16, 0.36, 0.46)
const TIRE_COLOR := Color(0.07, 0.07, 0.07)
const METAL_COLOR := Color(0.65, 0.65, 0.65)


class Wheel extends RefCounted:
	## The hub at rest, in the bike's space.
	var hub: Vector3
	var front: bool
	## Carries the wheel you see up and down, and the front one round as it steers.
	var pivot: Node3D
	var spinner: Node3D
	var grounded := false
	var compression := 0.0
	## Where it touches the ground; in the air, the furthest down it reaches.
	var point := Vector3.ZERO
	var normal := Vector3.UP
	## Force in N pressing the tyre on the ground this tick.
	var load_n := 0.0
	## Wind-up of the tyre along and across the wheel (TireMath.hold_offset).
	var hold_long := 0.0
	var hold_lat := 0.0


var _front := Wheel.new()
var _rear := Wheel.new()
var _wheels: Array[Wheel] = [_front, _rear]
var _ray := PhysicsRayQueryParameters3D.new()
var _gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")
## Radians, positive to the right.
var _steer := 0.0
var _lean := 0.0
## What you see of it, turned about the line where the tyres meet the ground.
var _leaning := Node3D.new()
var _handlebars := Node3D.new()
var _seat_upright: Transform3D
## Its velocity on each of the last ticks that he has been on it, oldest first, and how many
## ticks ago something last touched its frame: `_watch_for_crash()`.
var _velocities: PackedVector3Array
var _ticks_since_touch := 0


func _init() -> void:
	add_to_group(&"vehicle")
	collision_layer = Layers.VEHICLE
	collision_mask = Layers.WORLD | Layers.VEHICLE | Layers.PROP
	can_sleep = parked
	linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	angular_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	linear_damp = 0.0
	angular_damp = 0.0
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = COM
	physics_material_override = PhysicsMaterial.new()
	# Only to know whether anything is touching the frame (see _settled and _watch_for_crash).
	# What it is, and at how many points, does not matter, so one point is enough: a full list
	# drops the rest of them but is never empty.
	contact_monitor = true
	max_contacts_reported = 1
	_ray.collision_mask = Layers.WORLD
	_build_bike()
	_build_seat(RIDER_HIPS, HIPS_IN_RIDE, RIDER_LEAN, &"ride",
		AABB(Vector3(-FRAME_SIZE.x * 0.5, 0.0, -FRAME_SIZE.z * 0.5), FRAME_SIZE), PackedVector3Array(EXITS))
	_seat_upright = _seat.transform
	_sync_tunables()


func wheels_on_ground() -> int:
	return int(_front.grounded) + int(_rear.grounded)


## Angle of the front wheel in radians, positive to the right.
func steer_angle() -> float:
	return _steer


## How far the frame and the rider are seen to lean, in radians, positive to the right.
func lean_angle() -> float:
	return _lean


## Stands the bike at rest on the ground at `surface` (origin on the surface, -Z forward, Y the
## surface normal), upright, with everything it remembers cleared. It does not change `parked`.
func place(surface: Transform3D) -> void:
	_sync_tunables()
	var back := surface.basis.z.normalized()
	var right := Vector3.UP.cross(back).normalized()
	var up := back.cross(right)
	var at := Transform3D(Basis(right, up, back), surface.origin + up * WHEEL_RADIUS)
	if is_inside_tree():
		global_transform = at
		force_update_transform()    # see RaycastCar.place()
	else:
		transform = at
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	sleeping = false
	_steer = 0.0
	_lean = 0.0
	_reset_controls()
	for wheel in _wheels:
		wheel.grounded = false
		wheel.compression = _sag()
		wheel.hold_long = 0.0
		wheel.hold_lat = 0.0
	_pose()


func _physics_process(delta: float) -> void:
	_sync_tunables()
	_read_driver()
	_watch_for_crash()
	if is_held() and sleeping:
		return
	_cast_wheels()
	# Not until it is seen to stand straight too: asleep, whatever lean is left would stay.
	if is_held() and _settled() and absf(_lean) < STRAIGHT:
		linear_velocity = Vector3.ZERO
		angular_velocity = Vector3.ZERO
		sleeping = true
		_lean = 0.0
	else:
		_turn_handlebars(delta)
		var turning := _apply_forces(delta)
		_hold_upright(_steadied(turning))
	_lean_into_corner(delta)
	_pose()


func _hold_changed() -> void:
	can_sleep = is_held()
	if not can_sleep:
		sleeping = false


func _reset_controls() -> void:
	_velocities.clear()


## Mass, inertia and the friction of the frame follow the tunables, and the mass whether he is on.
func _sync_tunables() -> void:
	var tuned_mass := Tunables.f(&"bike", &"mass")
	if is_instance_valid(driver):
		tuned_mass += Tunables.f(&"ragdoll", &"body_mass")
	if not is_equal_approx(mass, tuned_mass):
		mass = tuned_mass
		inertia = GYRATION * GYRATION * mass
	var friction := Tunables.f(&"bike", &"frame_friction")
	if not is_equal_approx(physics_material_override.friction, friction):
		physics_material_override.friction = friction


# --- Wheels

## Radians per second at which the bike bounces on its tyres. They are so many times stiffer
## with him on as it is heavier, so it stands and bounces the same with and without him.
func _bounce() -> float:
	return TAU * Tunables.f(&"bike", &"spring_frequency")


## How far each tyre is squeezed when the bike stands still.
func _sag() -> float:
	return _gravity / (_bounce() * _bounce())


## One ray per wheel, down the bike. Only the world counts as ground, as for the car.
func _cast_wheels() -> void:
	var up := global_transform.basis.y
	var reach := RAY_TOP + WHEEL_RADIUS + _sag()
	var spring := mass * 0.5 * _bounce() * _bounce()
	var damper := mass * Tunables.f(&"bike", &"spring_damping") * _bounce()
	var space := get_world_3d().direct_space_state
	for wheel in _wheels:
		_ray.from = global_transform * (wheel.hub + Vector3.UP * RAY_TOP)
		_ray.to = _ray.from - up * reach
		var hit := space.intersect_ray(_ray)
		wheel.grounded = not hit.is_empty()
		if not wheel.grounded:
			wheel.compression = 0.0
			wheel.point = _ray.to
			wheel.normal = up
			wheel.load_n = 0.0
			continue
		wheel.point = hit["position"]
		wheel.compression = reach - _ray.from.distance_to(wheel.point)
		wheel.normal = RaycastCar.contact_normal(hit["normal"], up)
		# From the motion of the body, not the change in the ray: see RaycastCar._load_wheels().
		var closing := -_velocity_at(wheel.point).dot(wheel.normal)
		wheel.load_n = SuspensionMath.force(wheel.compression, closing, spring, damper)


## True when a held bike is all but still, standing where its tyres carry it, with nothing
## touching it: the same rule as for the car, which says why.
func _settled() -> bool:
	if wheels_on_ground() < _wheels.size() or get_contact_count() > 0:
		return false
	if linear_velocity.length() >= RaycastCar.PARK_HOLD_SPEED \
			or angular_velocity.length() >= Tunables.f(&"car", &"park_hold_turn"):
		return false
	var up := global_transform.basis.y
	var carried := 0.0
	for wheel in _wheels:
		carried += wheel.compression * 0.5 * wheel.normal.dot(up)
	var weight := _sag() * up.y
	return absf(carried - weight) < weight * Tunables.f(&"car", &"park_balance")


## The faster it goes the less the front wheel turns, as on the car.
func _turn_handlebars(delta: float) -> void:
	if is_held():
		return
	var lock := deg_to_rad(lerpf(Tunables.f(&"bike", &"steer_max"), Tunables.f(&"bike", &"steer_min"),
		clampf(speed() / Tunables.f(&"bike", &"steer_speed_ref"), 0.0, 1.0)))
	_steer = move_toward(_steer, clampf(intent.steer, -1.0, 1.0) * lock,
		deg_to_rad(Tunables.f(&"bike", &"steer_rate")) * delta)


## Tyre and air forces for this tick. Returns how fast it is to be turning about the vertical
## after it, in rad/s: `_hold_upright()` turns the body.
func _apply_forces(delta: float) -> float:
	var up := global_transform.basis.y
	var forward := -global_transform.basis.z
	var held := is_held()
	var grip := Tunables.f(&"bike", &"tire_grip")
	var hold_length := Tunables.f(&"car", &"tire_hold_length")
	var braking := 1.0 if intent.handbrake else clampf(intent.brake, 0.0, 1.0)
	var resist := 0.5 * (braking * Tunables.f(&"bike", &"brake_force") + Tunables.f(&"bike", &"rolling_resistance"))
	var com := global_transform * COM

	var force := -linear_velocity * linear_velocity.length() * Tunables.f(&"bike", &"drag")
	var torque := 0.0
	for wheel in _wheels:
		var along := (forward.rotated(up, -_steer) if wheel.front else forward).slide(wheel.normal)
		if wheel.load_n <= 0.0 or along.is_zero_approx():
			wheel.hold_long = 0.0
			wheel.hold_lat = 0.0
			continue
		along = along.normalized()
		var across := along.cross(wheel.normal)
		var velocity := _velocity_at(wheel.point)
		var long_speed := velocity.dot(along)
		var lat_speed := velocity.dot(across)
		var grip_n := grip * wheel.load_n
		# A tyre slammed into a kerb grips by its whole load but is no stiffer for it: that much
		# damping in one tick would throw the wheel the other way.
		var load_n := minf(wheel.load_n, mass * _gravity * 0.5)
		# Held, the wheels are locked. Across the wheel it holds the same way at any speed: a
		# bike does not slide until it slides out.
		var most := grip_n if held else resist
		wheel.hold_long = TireMath.hold_offset(wheel.hold_long, long_speed, delta, load_n, most, hold_length)
		wheel.hold_lat = TireMath.hold_offset(wheel.hold_lat, lat_speed, delta, load_n, grip_n, hold_length)
		var long_n := TireMath.hold(wheel.hold_long, long_speed, load_n, most, hold_length)
		if not (held or wheel.front):
			long_n += _pedalling(long_speed, delta)
		var tire := TireMath.clamp_circle(long_n,
			TireMath.hold(wheel.hold_lat, lat_speed, load_n, grip_n, hold_length), grip_n)
		var push := wheel.normal * wheel.load_n + along * tire.x + across * tire.y
		force += push
		torque += (wheel.point - com).cross(push).y
		if not held:
			wheel.spinner.rotation.x = wrapf(wheel.spinner.rotation.x - long_speed / WHEEL_RADIUS * delta, -PI, PI)
	apply_central_force(force)
	return angular_velocity.y + torque / inertia.y * delta


## `turning`, in rad/s, as the rider lets it be. On its wheels the bike never comes round faster
## than its tyres can bend its path, or it would spin. And all but stopped, pedalling with the
## bars turned and neither brake on, he hauls it round at `bike.pivot_rate`. That is for a bike
## that has met a wall: there is no reverse, and it would never get away. Nothing checks for the
## wall, so he also comes round a little as he sets off with the bars turned.
func _steadied(turning: float) -> float:
	if is_held() or wheels_on_ground() == 0:
		return turning
	var braking := intent.brake > 0.0 or intent.handbrake
	if speed() < Tunables.f(&"car", &"tire_hold_speed") and intent.throttle > 0.0 and not braking \
			and not is_zero_approx(intent.steer):
		return -clampf(intent.steer, -1.0, 1.0) * deg_to_rad(Tunables.f(&"bike", &"pivot_rate"))
	var most := Tunables.f(&"bike", &"tire_grip") * _gravity / maxf(speed(), 0.1)
	return clampf(turning, -most, most)


## His push at the rear wheel: none at `bike.top_speed` or above, and no more than gets it there.
func _pedalling(along: float, delta: float) -> float:
	var wanted := clampf(intent.throttle, 0.0, 1.0) * Tunables.f(&"bike", &"pedal_force")
	return minf(wanted, maxf(Tunables.f(&"bike", &"top_speed") - along, 0.0) * mass / delta)


## Turns the body at `turning` about the vertical, its roll back to level, and its pitch to the
## line between the two points under the wheels. A wheel over an edge reaches down, so the nose
## drops; with both in the air it keeps the pitch it has.
func _hold_upright(turning: float) -> void:
	var right := global_transform.basis.x
	var forward := -global_transform.basis.z
	var line := _front.point - _rear.point
	var limit := deg_to_rad(MAX_PITCH)
	var pitch := clampf(atan2(line.y, Vector2(line.x, line.z).length()), -limit, limit)
	var nose_up := (pitch - asin(clampf(forward.y, -1.0, 1.0))) * Tunables.f(&"bike", &"pitch_rate")
	var leaning_left := atan2(right.y, global_transform.basis.y.y)
	angular_velocity = Vector3.UP * turning + right * nose_up + forward * leaning_left * UPRIGHT_RATE


func _velocity_at(point: Vector3) -> Vector3:
	return linear_velocity + angular_velocity.cross(point - global_transform * COM)


# --- Crash

## A crash is a change of `bike.crash_speed_change` or more within `bike.crash_window`, either of
## speed, whatever the cause, or of level velocity if something touched the frame in that time.
## So a car that turns the bike round at the speed it had is a crash. A kerb taken fast at a
## slant can change its way as much, but is met by the wheels alone, and he rides that out. Up
## and down does not count: it is a drop or the foot of a hill. A bike with nobody on it cannot
## crash.
func _watch_for_crash() -> void:
	if not is_instance_valid(driver):
		return
	_ticks_since_touch = 0 if get_contact_count() > 0 else _ticks_since_touch + 1
	_velocities.append(linear_velocity)
	var kept := 1 + maxi(roundi(Tunables.f(&"bike", &"crash_window") * Engine.physics_ticks_per_second), 1)
	if _velocities.size() > kept:
		_velocities = _velocities.slice(-kept)
	var touched := _ticks_since_touch < _velocities.size() - 1
	var before := linear_velocity
	var largest := 0.0
	for earlier in _velocities:
		var change := absf(earlier.length() - speed())
		if touched:
			change = maxf(change, ((earlier - linear_velocity) * Vector3(1.0, 0.0, 1.0)).length())
		if change > largest:
			largest = change
			before = earlier
	if largest >= Tunables.f(&"bike", &"crash_speed_change"):
		_crash(before)


## Throws the rider off over the handlebars and parks the bike. He goes with the faster of the
## velocities the bike had `before` the blow and after it: on over the car that turned him back,
## or, struck while he stood or was slow, the way the bike was sent.
## A crash always puts him down, however slow the sliders let one be.
func _crash(before: Vector3) -> void:
	var rider := driver
	var thrown := before if before.length() > speed() else linear_velocity
	# Above the bike, clear of all of it. With no room over it he comes off beside it.
	var at := Transform3D(Basis(Vector3.UP, _heading()),
		global_position + Vector3.UP * (TOP / global_transform.basis.y.y + THROW_CLEAR))
	if not _has_room(at.origin, SOLID):
		at = exit_transform()
	release_driver(at)
	var impulse := thrown * Tunables.f(&"ragdoll", &"body_mass")
	# A hair over the line: rounding must not leave it under.
	var least := Tunables.f(&"ragdoll", &"knockdown_impulse") * 1.001
	if impulse.length() < least:
		impulse = thrown.normalized() * least
	rider.receive_hit(impulse, rider.knockdown.hips_position(), self)
	crashed.emit(before)


# --- What you see

func _lean_into_corner(delta: float) -> void:
	var sideways := -angular_velocity.y * forward_speed()    # m/s2, positive to the right
	var limit := deg_to_rad(Tunables.f(&"bike", &"lean_max"))
	var wanted := clampf(atan(sideways / _gravity), -limit, limit)
	_lean = lerpf(_lean, wanted, 1.0 - exp(-Tunables.f(&"bike", &"lean_rate") * delta))


func _pose() -> void:
	var road := Vector3.DOWN * WHEEL_RADIUS
	var lean := Transform3D(Basis(Vector3.BACK, -_lean), road)
	_leaning.transform = lean
	_seat.transform = lean * _seat_upright.translated(-road)
	_handlebars.rotation.y = -_steer
	_front.pivot.rotation.y = -_steer
	for wheel in _wheels:
		wheel.pivot.position = wheel.hub - road + Vector3.UP * (wheel.compression - _sag())


func _build_bike() -> void:
	_add_shape(FRAME_SIZE, Vector3(0.0, FRAME_SIZE.y * 0.5, 0.0))
	_add_shape(BARS_SIZE, BARS_AT)
	add_child(_leaning)
	var frame := Node3D.new()
	frame.position.y = WHEEL_RADIUS
	_leaning.add_child(frame)

	_front.front = true
	_front.hub = Vector3(0.0, 0.0, -WHEELBASE * 0.5)
	_rear.hub = Vector3(0.0, 0.0, WHEELBASE * 0.5)
	for wheel in _wheels:
		wheel.compression = _sag()
		wheel.pivot = Node3D.new()
		wheel.spinner = Node3D.new()
		_leaning.add_child(wheel.pivot)
		wheel.pivot.add_child(wheel.spinner)
		_add_wheel(wheel.spinner)

	var crank := Vector3(0.0, -0.04, 0.08)
	var saddle := Vector3(0.0, 0.52, 0.24)
	var head := Vector3(0.0, 0.46, -0.36)
	_add_tube(frame, crank, saddle, 0.02, FRAME_COLOR)
	_add_tube(frame, crank, head, 0.022, FRAME_COLOR)
	_add_tube(frame, Vector3(0.0, 0.42, 0.21), head, 0.02, FRAME_COLOR)
	_add_box(frame, Vector3(0.14, 0.05, 0.26), saddle + Vector3.UP * 0.02, TIRE_COLOR)
	_add_box(frame, Vector3(0.30, 0.03, 0.08), crank, METAL_COLOR)    # the pedals
	for side: float in [-0.05, 0.05]:
		var out := Vector3.RIGHT * side
		_add_tube(frame, crank + out, _rear.hub + out, 0.012, FRAME_COLOR)
		_add_tube(frame, Vector3(0.0, 0.42, 0.21) + out, _rear.hub + out, 0.012, FRAME_COLOR)
	# The fork and the bars turn about a vertical line through the front hub.
	_handlebars.position = _front.hub
	frame.add_child(_handlebars)
	var stem := BARS_AT - _front.hub
	for side: float in [-0.05, 0.05]:
		_add_tube(_handlebars, Vector3(side, 0.0, 0.0), Vector3(side, 0.40, 0.12), 0.014, METAL_COLOR)
	_add_tube(_handlebars, Vector3(0.0, 0.40, 0.12), stem, 0.02, METAL_COLOR)
	_add_tube(_handlebars, stem + Vector3.LEFT * 0.28, stem + Vector3.RIGHT * 0.28, 0.018, TIRE_COLOR)


func _add_wheel(parent: Node3D) -> void:
	var tire := TorusMesh.new()
	tire.outer_radius = WHEEL_RADIUS
	tire.inner_radius = WHEEL_RADIUS - WHEEL_WIDTH
	var node := _add_mesh(parent, tire, TIRE_COLOR)
	node.rotation.z = PI / 2.0
	# Three bars across it for spokes, so that it can be seen to turn.
	for i in 3:
		var spoke := _add_box(parent, Vector3(0.012, 2.0 * WHEEL_RADIUS - WHEEL_WIDTH, 0.012), Vector3.ZERO, METAL_COLOR)
		spoke.rotation.x = PI / 3.0 * i


func _add_shape(size: Vector3, at: Vector3) -> void:
	var shape := BoxShape3D.new()
	shape.size = size
	var node := CollisionShape3D.new()
	node.shape = shape
	node.position = at
	add_child(node)


func _add_tube(parent: Node3D, from: Vector3, to: Vector3, radius: float, color: Color) -> void:
	var tube := CylinderMesh.new()
	tube.top_radius = radius
	tube.bottom_radius = radius
	tube.height = from.distance_to(to)
	var node := _add_mesh(parent, tube, color)
	node.transform = Transform3D(Basis(Quaternion(Vector3.UP, (to - from).normalized())), (from + to) * 0.5)


func _add_box(parent: Node3D, size: Vector3, at: Vector3, color: Color) -> MeshInstance3D:
	var box := BoxMesh.new()
	box.size = size
	var node := _add_mesh(parent, box, color)
	node.position = at
	return node


func _add_mesh(parent: Node3D, mesh: PrimitiveMesh, color: Color) -> MeshInstance3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	mesh.material = material
	var node := MeshInstance3D.new()
	node.mesh = mesh
	parent.add_child(node)
	return node
