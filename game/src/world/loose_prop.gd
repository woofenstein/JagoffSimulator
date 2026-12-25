class_name LooseProp
extends RigidBody3D
## A light object that can be knocked around: cone, trash can or parking chair.
## The origin is the centre of the collision shape, `half_height` above the base.
##
## It slides on the road (`props.friction`) rather than gripping it. With the grip of a tyre a
## can struck above its middle by the nose of a car, whose floor is 0.39 m up, could not slide
## out from under: it wedged between car and road and hopped a 1450 kg car a hand's breadth.
## Sliding that easily it would go 60 m when struck at 20 m/s, so the air slows it too
## (`props.drag`, as `linear_damp`): something this light and this big is stopped mostly by air.
## And sliding, it stays upright against whatever pushes it, so what runs into it also knocks it
## aside: see `knock_aside()`.

const MASSES: Dictionary = {&"cone": 1.5, &"trash_can": 9.0, &"chair": 4.0}

## Slower than this (m/s) it is no longer on its way from whoever struck it, and a vehicle
## touching it is not pushing it.
const AT_REST := 0.2
## Points of contact it keeps count of at once. Points, not bodies: the road alone is four of
## them under a standing can, and a list that is full drops what does not fit, which can be
## the vehicle `pushing_vehicle()` and `_shed()` look for. Between a car, a limp body and
## another prop the most seen is 15.
const MAX_CONTACTS := 32
## Nearer than this (m) to the line through the middle of what runs into it, it is on neither
## side of that one's path: see `knock_aside()`.
const NO_SIDE := 0.001

var kind: StringName
var half_height: float
## Whoever last struck it or knocked it aside, a person or a vehicle, while it is still moving
## from that: the one to blame for what it runs into. Null once it has come to rest.
var sent_by: Node3D

## How it was moving after the last physics step, and after the one before: the engine calls
## `_integrate_forces` when a step is over, so the older pair is how it went into the last step.
var _linear_now := Vector3.ZERO
var _angular_now := Vector3.ZERO
var _linear_before := Vector3.ZERO
var _angular_before := Vector3.ZERO
## The physics frame in which it was last knocked aside: see `knock_aside()`.
var _shed_frame := -1000000

static func make(kind_name: StringName) -> LooseProp:
	assert(MASSES.has(kind_name), "unknown prop kind %s" % kind_name)
	var prop := LooseProp.new()
	prop.kind = kind_name
	prop.mass = MASSES[kind_name]
	prop.collision_layer = Layers.PROP
	prop.collision_mask = Layers.WORLD | Layers.CHARACTER | Layers.VEHICLE | Layers.PROP | Layers.RAGDOLL
	prop.physics_material_override = PhysicsMaterial.new()
	prop._read_sliders()
	# For `pushing_vehicle()`.
	prop.contact_monitor = true
	prop.max_contacts_reported = MAX_CONTACTS
	prop.add_to_group(&"hittable")
	prop.add_to_group(StringName("prop_" + kind_name))
	match kind_name:
		&"cone":
			prop._add_cylinder_shape(0.18, 0.6)
			prop._add_cylinder_mesh(0.03, 0.16, 0.6, Vector3.ZERO, 0.75)
			prop._add_box_mesh(Vector3(0.36, 0.04, 0.36), Vector3(0, -0.28, 0), 0.35)
		&"trash_can":
			prop._add_cylinder_shape(0.3, 1.0)
			prop._add_cylinder_mesh(0.3, 0.27, 0.96, Vector3(0, -0.02, 0), 0.45)
			prop._add_cylinder_mesh(0.32, 0.32, 0.04, Vector3(0, 0.48, 0), 0.3)
		&"chair":
			prop._add_box_shape(Vector3(0.45, 0.9, 0.45))
			prop._add_box_mesh(Vector3(0.45, 0.05, 0.45), Vector3.ZERO, 0.65)
			prop._add_box_mesh(Vector3(0.45, 0.45, 0.05), Vector3(0, 0.225, 0.2), 0.65)
			for x: float in [-0.2, 0.2]:
				for z: float in [-0.2, 0.2]:
					prop._add_box_mesh(Vector3(0.05, 0.45, 0.05), Vector3(x, -0.225, z), 0.3)
	return prop

func _ready() -> void:
	# A prop lying asleep is not stepped, so it hears of a slider that moves; one that is
	# moving looks every tick as well (`_integrate_forces`).
	Tunables.changed.connect(_on_slider_changed)

func _on_slider_changed(section: StringName, _key: StringName, _value: float) -> void:
	if section == &"props":
		_read_sliders()

## `props.friction` and `props.drag` as they stand now. Setting either does not wake it.
func _read_sliders() -> void:
	var friction := Tunables.f(&"props", &"friction")
	if not is_equal_approx(physics_material_override.friction, friction):
		physics_material_override.friction = friction
	var drag := Tunables.f(&"props", &"drag")
	if not is_equal_approx(linear_damp, drag):
		linear_damp = drag

## `impulse` in N.s, `at` in world coordinates.
func receive_hit(impulse: Vector3, at: Vector3, source: Node) -> void:
	sent_by = source as Node3D
	sleeping = false
	apply_impulse(impulse, at - global_position)

## The vehicle that is touching it and coming at it faster than `AT_REST`, if one is: it is
## being pushed along, and what it is pushed into is the vehicle's doing. Null if none is: a
## prop leaning on a parked car is only a prop.
func pushing_vehicle() -> RigidBody3D:
	for body: Node3D in get_colliding_bodies():
		var vehicle := body as RigidBody3D
		if vehicle == null or not vehicle.is_in_group(&"vehicle"):
			continue
		var toward := (global_position - vehicle.global_position).normalized()
		if vehicle.linear_velocity.dot(toward) > AT_REST:
			return vehicle
	return null

## The velocity that `point` of it (world coordinates) had when the last physics step began. A
## prop that struck something that does not give, such as a standing person, in that step has
## already lost its speed: this is what it struck with. Stale, and near nothing, for a prop
## that was asleep.
func velocity_before_step(point: Vector3) -> Vector3:
	return _linear_before + _angular_before.cross(point - global_position)

func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
	_linear_before = _linear_now
	_angular_before = _angular_now
	_linear_now = state.linear_velocity
	_angular_now = state.angular_velocity
	# `Tunables.reset_to_defaults()` and `load_from()` announce nothing: a moving prop looks.
	_read_sliders()
	if sent_by != null and (state.sleeping or not is_instance_valid(sent_by)
			or _linear_now.length() < AT_REST):
		sent_by = null
	_shed(state)

## Something that it does not slow, a vehicle or a person on foot, has run into it: `coming` is
## that one's velocity and `into` the level direction from that one into it. Left to the contact
## alone it would stay on the nose of the car, or against his legs, for as long as they kept
## going. So it is knocked aside: sent across their path, to the side of it that it is nearer
## (dead ahead, to the right), at `props.shed_side_share` of the speed they came at and no slower
## than `props.shed_side_speed`, but never faster than they came: a car creeping into it or a
## man walking into it does not flick it away. Nothing slower than `props.shed_min_speed` does
## any of this, and nothing does it again within `props.shed_rearm_time`: one that is still
## being pushed then is knocked again, which keeps it going aside for as long as it is.
## `ahead` is for what comes fast: it is also sent on along their way that share faster than
## they came, so that it parts from them (see `_shed()`).
func knock_aside(by: Node3D, coming: Vector3, into: Vector3, ahead := 0.0) -> void:
	var rearm := Tunables.f(&"props", &"shed_rearm_time") * Engine.physics_ticks_per_second
	if Engine.get_physics_frames() - _shed_frame < rearm:
		return
	coming.y = 0.0
	var closing := coming.dot(into)
	if closing < Tunables.f(&"props", &"shed_min_speed"):
		return
	var heading := coming.normalized()
	var aside := heading.cross(Vector3.UP)
	if (global_position - by.global_position).dot(aside) < -NO_SIDE:
		aside = -aside
	var want := minf(maxf(closing * Tunables.f(&"props", &"shed_side_share"),
		Tunables.f(&"props", &"shed_side_speed")), closing)
	var send := aside * maxf(want - linear_velocity.dot(aside), 0.0)
	if ahead > 0.0:
		send += heading * maxf(coming.length() * (1.0 + ahead) - linear_velocity.dot(heading), 0.0)
	if not send.is_zero_approx():
		sleeping = false
		apply_central_impulse(send * mass)
	sent_by = by
	_shed_frame = Engine.get_physics_frames()

## A vehicle driving into it knocks it aside: see `knock_aside()`. The level part of the contact
## normal is the way in, so one that is lying on it, or that it is lying on, does nothing. A
## person on foot calls `knock_aside()` himself: his capsule is among its contacts only now and
## then, and by then has lost the speed it came with.
##
## A vehicle also sends it on ahead, `props.shed_ahead_share` faster than itself. The contact
## alone only brings it up to the vehicle's speed, and a fast vehicle (0.23 m a tick at 28 m/s)
## is first seen touching it with its nose already past the front of it: a can lying in the
## road then stays under the leading edge of the hull, pressed into the road and lifting the
## car, for as long as it takes to slide off the nose.
func _shed(state: PhysicsDirectBodyState3D) -> void:
	for i in state.get_contact_count():
		var vehicle := state.get_contact_collider_object(i) as RigidBody3D
		if vehicle == null or not vehicle.is_in_group(&"vehicle"):
			continue
		var normal := state.get_contact_local_normal(i)
		knock_aside(vehicle, state.get_contact_collider_velocity_at_position(i),
			Vector3(normal.x, 0.0, normal.z), Tunables.f(&"props", &"shed_ahead_share"))

func _add_cylinder_shape(radius: float, height: float) -> void:
	var shape := CylinderShape3D.new()
	shape.radius = radius
	shape.height = height
	_add_shape(shape, height)

func _add_box_shape(size: Vector3) -> void:
	var shape := BoxShape3D.new()
	shape.size = size
	_add_shape(shape, size.y)

func _add_shape(shape: Shape3D, height: float) -> void:
	var node := CollisionShape3D.new()
	node.shape = shape
	add_child(node)
	half_height = height * 0.5

func _add_cylinder_mesh(top: float, bottom: float, height: float, at: Vector3, gray: float) -> void:
	var mesh := CylinderMesh.new()
	mesh.top_radius = top
	mesh.bottom_radius = bottom
	mesh.height = height
	_add_mesh(mesh, at, gray)

func _add_box_mesh(size: Vector3, at: Vector3, gray: float) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	_add_mesh(mesh, at, gray)

func _add_mesh(mesh: PrimitiveMesh, at: Vector3, gray: float) -> void:
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(gray, gray, gray)
	mesh.material = material
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.position = at
	add_child(node)
