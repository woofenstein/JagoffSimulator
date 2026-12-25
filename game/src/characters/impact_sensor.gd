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
## It works while he stands and while he is getting up. While he is limp it does nothing: his
## ragdoll bodies meet the vehicle or the prop themselves, and an impact on top of that would
## push him twice. Riding, he is part of his vehicle and nothing runs into him.
##
## The area is on no layer: it only looks. On `HURTBOX` every blow would find him 0.1 m sooner.

## How far outside his capsule it reaches, all round.
const MARGIN := 0.1
## Bodies touching him at once that are looked at in one tick.
const MAX_BODIES := 6
## Closer to the middle of a vehicle's path than this (m), he has no side to be moved to.
const NO_SIDE := 0.001

var _body: CharacterBase
var _query := PhysicsShapeQueryParameters3D.new()
## Seconds apart, by instance id, for each body that has run into him and may not again yet.
var _spent: Dictionary = {}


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


func setup(body: CharacterBase) -> void:
	_body = body


func _physics_process(delta: float) -> void:
	# The area is what makes a tick cost nothing with no vehicle or prop within reach.
	var near := has_overlapping_bodies()
	if _body == null or not (near or not _spent.is_empty()):
		return
	var active := near and _body.knockdown.state != Knockdown.State.LIMP and not _body.is_riding()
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
				_meet(other, contact["point"], contact["normal"])
	_rearm(touching, active, delta)


## `other` touches the sensor at `point`, where its surface faces along `normal`.
func _meet(other: RigidBody3D, point: Vector3, normal: Vector3) -> void:
	var is_vehicle := other.is_in_group(&"vehicle")
	if not is_vehicle and other.mass <= Tunables.f(&"ragdoll", &"impact_min_prop_mass"):
		return
	var its := _velocity_at(other, point)
	var approach := its.dot(normal)
	if other is LooseProp:
		# A prop that has already struck his capsule has lost its speed to it. What it had
		# when the last step began is what it hit him with.
		var before := (other as LooseProp).velocity_before_step(point)
		if before.dot(normal) > approach:
			its = before
			approach = before.dot(normal)
	if approach <= 0.0:
		return    # standing still, sliding past or leaving
	var standing := _body.knockdown.state == Knockdown.State.STANDING
	var his := _body.velocity if standing else Vector3.ZERO
	if is_vehicle and standing:
		_body.give_way(_way_out(other, its, normal, approach))
	var id := other.get_instance_id()
	var closing := minf(approach, (its - his).dot(normal))
	if _spent.has(id) or closing < Tunables.f(&"ragdoll", &"impact_min_speed"):
		return
	_spent[id] = 0.0
	# No faster than the thing itself is going: what he adds by running at it does not count.
	_body.receive_impact((its - his).limit_length(its.length()), point, other)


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
