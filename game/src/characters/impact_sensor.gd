class_name ImpactSensor
extends Area3D
## Notices vehicles and loose props running into the character it is a child of, and tells him:
## `receive_impact()` once for each time something runs into him, and `give_way()` every tick
## that a vehicle is slowly driving into him, since no vehicle is stopped by a person.
##
## Something runs into him only by its own motion: what counts is how fast its surface comes at
## him where they touch (`ragdoll.impact_min_speed` or more). His own speed can make an impact
## weaker and never stronger, so he cannot floor himself on a parked car or stagger himself on a
## trash can he walks into. A prop counts only if it is heavier than `ragdoll.impact_min_prop_mass`.
##
## Having run into him, a body cannot do so again until the two have been apart for
## `ragdoll.impact_rearm_time`: one meeting is one impact, however many ticks it lasts.
##
## A prop that a vehicle is pushing along, or has just knocked aside, into him is the vehicle
## arriving, if he is in that vehicle's way: it knocks him down or moves him aside as the
## vehicle would, whatever the prop weighs, and the two are one meeting. Beside its way, where
## the vehicle itself would miss him, the prop is only a prop.
##
## It works while he stands and while he is getting up. While he is limp nothing runs into him:
## his ragdoll bodies meet the vehicle or the prop themselves, and an impact on top of that
## would push him twice. All it does then is slide him off a moving vehicle he has landed on
## (`_shed()`). Riding, he is part of his vehicle and nothing runs into him.
##
## The area is on no layer: it only looks. On `HURTBOX` every blow would find him 0.1 m sooner.

## How far outside his capsule it reaches, all round.
const MARGIN := 0.1
## Bodies touching him at once that are looked at in one tick.
const MAX_BODIES := 6
## Closer to the middle of a vehicle's path than this (m), he has no side to be moved to.
const NO_SIDE := 0.001
## A limp body is on a vehicle when it comes this close to the middle of his hips (m).
const ON_REACH := 0.45

var _body: CharacterBase
var _query := PhysicsShapeQueryParameters3D.new()
## The sensor's own shape again, looking for vehicles only: see `in_the_way_of()`.
var _path := PhysicsShapeQueryParameters3D.new()
## Seconds apart, by instance id, for each body that has run into him and may not again yet.
var _spent: Dictionary = {}
## What his hips touch while he is limp, and where they were a tick ago, if that is known.
var _on := PhysicsShapeQueryParameters3D.new()
var _hips_before := Vector3.ZERO
var _hips_known := false


func _init() -> void:
	name = "ImpactSensor"
	# Before the characters and vehicles themselves, so he gives way on the same tick.
	process_physics_priority = -1
	collision_layer = 0
	collision_mask = Layers.VEHICLE | Layers.PROP
	monitorable = false
	var capsule := CapsuleShape3D.new()
	capsule.radius = CharacterBase.RADIUS + MARGIN
	capsule.height = CharacterBase.HEIGHT + 2.0 * MARGIN
	var shape := CollisionShape3D.new()
	shape.shape = capsule
	add_child(shape)
	position.y = CharacterBase.HEIGHT * 0.5
	_query.shape = capsule
	_query.collision_mask = collision_mask
	_path.shape = capsule
	_path.collision_mask = Layers.VEHICLE
	var hips := SphereShape3D.new()
	hips.radius = ON_REACH
	_on.shape = hips
	_on.collision_mask = Layers.VEHICLE


func setup(body: CharacterBase) -> void:
	_body = body


func _physics_process(delta: float) -> void:
	# The area is what makes a tick cost nothing with no vehicle or prop within reach.
	var near := has_overlapping_bodies()
	var limp := _body != null and _body.knockdown.state == Knockdown.State.LIMP
	if limp and not _body.is_riding():
		_shed(delta)    # his hips are the foot of the sensor now: the area is no guide
	else:
		_hips_known = false
	if _body == null or not (near or not _spent.is_empty()):
		return
	var active := near and not limp and not _body.is_riding()
	var touching: Array[int] = []
	if active:
		var space := get_world_3d().direct_space_state
		var seen: Array[RID] = []
		_query.transform = global_transform
		for i in MAX_BODIES:
			_query.exclude = seen
			# The deepest contact with whatever touches the sensor now: the area's own list is a
			# tick old and says nothing about where.
			var contact := space.get_rest_info(_query)
			if contact.is_empty():
				break
			seen.append(contact["rid"])
			var found := instance_from_id(contact["collider_id"])
			# The space can still hold a body whose node was freed this tick.
			if not is_instance_valid(found) or found.is_queued_for_deletion():
				continue
			var other := found as RigidBody3D
			if other != null:
				touching.append(other.get_instance_id())
				var behind := _meet(other, contact["point"], contact["normal"])
				if behind != null:
					touching.append(behind.get_instance_id())
	_rearm(touching, active, delta)


## `other` touches the sensor at `point`, where its surface faces along `normal`. Returns the
## vehicle that is pushing `other` into him, if one is and he is in its way: it is what meets
## him, and it is touching him for as long as what it pushes is.
func _meet(other: RigidBody3D, point: Vector3, normal: Vector3) -> RigidBody3D:
	var prop := other as LooseProp
	var behind := _vehicle_behind(prop) if prop != null else null
	if behind != null:
		# A prop on the nose of a car does not stand between him and the car. He cannot be
		# pushed by a prop, so the car would be stopped by him through it; and a chair, too
		# light to count, would shield him. The car meets him here, a prop's width early,
		# and the prop has no meeting of its own to come: moved out of the car's way by
		# this, he is not struck again by the can that it was.
		_spent[prop.get_instance_id()] = 0.0
		other = behind
		prop = null
	var is_vehicle := other.is_in_group(&"vehicle")
	if not is_vehicle and other.mass <= Tunables.f(&"ragdoll", &"impact_min_prop_mass"):
		return null
	var its := _velocity_at(other, point)
	var approach := its.dot(normal)
	if prop != null:
		# A prop that has already struck his capsule has lost its speed to it. What it had
		# when the last step began is what it hit him with.
		var before := prop.velocity_before_step(point)
		if before.dot(normal) > approach:
			its = before
			approach = before.dot(normal)
	if approach <= 0.0:
		return behind    # standing still, sliding past or leaving
	var standing := _body.knockdown.state == Knockdown.State.STANDING
	var his := _body.velocity if standing else Vector3.ZERO
	if is_vehicle and standing:
		_body.give_way(_way_out(other, its, normal, approach))
	var id := other.get_instance_id()
	var closing := minf(approach, (its - his).dot(normal))
	if _spent.has(id) or closing < Tunables.f(&"ragdoll", &"impact_min_speed"):
		return behind
	_spent[id] = 0.0
	# No faster than the thing itself is going: what he adds by running at it does not count.
	_body.receive_impact((its - his).limit_length(its.length()), point, other)
	return behind


## The vehicle that `prop` stands for, if it does: one that is pushing it or that knocked it
## aside and that it is still on its way from, with him in that vehicle's way.
func _vehicle_behind(prop: LooseProp) -> RigidBody3D:
	var vehicle := prop.pushing_vehicle()
	if vehicle == null and is_instance_valid(prop.sent_by) and prop.sent_by.is_in_group(&"vehicle"):
		vehicle = prop.sent_by as RigidBody3D
	return vehicle if vehicle != null and in_the_way_of(vehicle) else null


## True if `vehicle`, going on the way it is going, would itself reach him: the sensor, taken
## back along that way as far as the vehicle, meets it. A prop the corner of a car clips and
## sends into a man on the pavement does not make that car arrive at him.
func in_the_way_of(vehicle: RigidBody3D) -> bool:
	var going := Vector3(vehicle.linear_velocity.x, 0.0, vehicle.linear_velocity.z)
	if going.length() < LooseProp.AT_REST:
		return false    # standing still, it is on its way to nobody
	var heading := going.normalized()
	var ahead := (global_position - vehicle.global_position).dot(heading)
	if ahead <= 0.0:
		return false    # he is behind it
	var space := get_world_3d().direct_space_state
	_path.transform = global_transform
	_path.motion = -heading * ahead
	var reached := space.cast_motion(_path)[1]
	if reached >= 1.0:
		return false
	# Some vehicle is in the way back. Is it this one?
	_path.transform.origin += _path.motion * reached
	var found := space.get_rest_info(_path)
	return not found.is_empty() and found["collider_id"] == vehicle.get_instance_id()


## A limp body does not ride a vehicle that is on the move. Lying on it or folded over its nose,
## with his hips above its middle, he is slid off toward the side he is nearer at
## `ragdoll.vehicle_nudge_speed`: a car that keeps its speed would otherwise carry him for as
## long as he is limp and floor him again when he gets up in front of it. One lying on the
## road as it passes over him, or on one that stands still, is left alone.
func _shed(delta: float) -> void:
	var hips := _body.knockdown.hips_position()
	var his := (hips - _hips_before) / delta
	var known := _hips_known
	_hips_before = hips
	_hips_known = true
	if not known:
		return
	_on.transform = Transform3D(Basis.IDENTITY, hips)
	for found: Dictionary in get_world_3d().direct_space_state.intersect_shape(_on, 2):
		var vehicle := found["collider"] as RigidBody3D
		if not is_instance_valid(vehicle) or not vehicle.is_in_group(&"vehicle"):
			continue
		var local := vehicle.to_local(hips)
		if local.y <= 0.0 \
				or vehicle.linear_velocity.length() < Tunables.f(&"ragdoll", &"impact_min_speed"):
			continue
		var right := vehicle.global_transform.basis.x
		var side := -1.0 if local.x < -NO_SIDE else 1.0
		var short := Tunables.f(&"ragdoll", &"vehicle_nudge_speed") \
			- (his - vehicle.linear_velocity).dot(right) * side
		if short > 0.0:
			_body.knockdown.knock_down(
				right * side * short * Tunables.f(&"ragdoll", &"body_mass"), hips)
		return


## The velocity at which a standing man is moved out of the path of `vehicle`: with its surface
## where it presses on him, so that it does not pass through him, and to the side of where it
## is going at `ragdoll.vehicle_nudge_speed`. Level: he is not lifted.
func _way_out(vehicle: RigidBody3D, its: Vector3, normal: Vector3, approach: float) -> Vector3:
	var along := Vector3(normal.x, 0.0, normal.z).normalized() * approach
	var heading := Vector3(its.x, 0.0, its.z)
	if heading.is_zero_approx():
		return along
	var right := heading.normalized().cross(Vector3.UP)
	var off := (_body.global_position - vehicle.global_position).dot(right)
	# Dead ahead of it there is no nearer side: to its right, the kerb side, every time.
	var side := -1.0 if off < -NO_SIDE else 1.0
	return along + right * side * Tunables.f(&"ragdoll", &"vehicle_nudge_speed")


func _velocity_at(other: RigidBody3D, point: Vector3) -> Vector3:
	var state := PhysicsServer3D.body_get_direct_state(other.get_rid())
	if state == null:
		return other.linear_velocity
	return state.get_velocity_at_local_position(point - other.global_position)


## A body that has run into him can do so again once it has been clear of him for
## `ragdoll.impact_rearm_time`. While the sensor is not looking (he is limp, or riding) nothing
## is known to be touching him, and the time runs.
func _rearm(touching: Array[int], looked: bool, delta: float) -> void:
	var rearm_time := Tunables.f(&"ragdoll", &"impact_rearm_time")
	for id: int in _spent.keys():
		if looked and id in touching:
			_spent[id] = 0.0
			continue
		_spent[id] += delta
		if _spent[id] >= rearm_time:
			_spent.erase(id)
