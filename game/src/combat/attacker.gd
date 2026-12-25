class_name Attacker
extends Node
## Throws a character's shoves, punches and kicks: a wind-up, a hit moment, a recovery. The
## three phases last as long as the tunables say, whatever the animation is doing, and the blow
## lands on the first tick of `ACTIVE`.

## `target` is a `CharacterBase` or a prop. Emitted for every blow that lands, also one too
## weak to do anything to someone who is down.
## `impulse` is the attack's own, also for a light prop, which is given less of it.
signal hit_landed(target: Node, impulse: Vector3)

enum Phase { IDLE, WINDUP, ACTIVE, RECOVERY }

## Each is a section of the tunables and a key of the rig.
const KINDS: Array[StringName] = [&"shove", &"punch", &"kick"]
## The tunable that times each phase.
const TIMED_BY: Dictionary = {
	Phase.WINDUP: &"windup", Phase.ACTIVE: &"active", Phase.RECOVERY: &"recovery"}
## Everything that can be hit. Someone who is down has no capsule, only an area on `HURTBOX`.
const TARGETS := Layers.CHARACTER | Layers.HURTBOX | Layers.PROP
const MAX_TARGETS := 64

var phase: Phase = Phase.IDLE
## The attack being thrown, or the last one.
var kind: StringName
## Multiplies the impulse of every blow.
var impulse_scale: float = 1.0

var _body: CharacterBase
var _phase_time := 0.0


func setup(owner_body: CharacterBase) -> void:
	_body = owner_body
	_body.knockdown.went_limp.connect(cancel)
	_body.staggered.connect(cancel)


## Begins an attack. False if one is under way, he cannot act, or there is no such attack.
func start(new_kind: StringName) -> bool:
	if phase != Phase.IDLE or not new_kind in KINDS or not _body.is_controllable():
		return false
	kind = new_kind
	phase = Phase.WINDUP
	_phase_time = 0.0
	_body.rig.play(kind)
	return true


## Ends the attack where it is. A blow that has not landed will not. Leaves the rig alone:
## whatever knocked him off his stride has already started its own animation.
func cancel() -> void:
	phase = Phase.IDLE


## True while the attack holds him to a walk.
func is_slowing() -> bool:
	return phase == Phase.WINDUP or phase == Phase.ACTIVE


func _physics_process(delta: float) -> void:
	if phase == Phase.IDLE:
		return
	_phase_time += delta
	var lasts := Tunables.f(kind, TIMED_BY[phase])
	if _phase_time < lasts:
		return
	# Less than a tick is left over, unless a slider has just cut the phase short.
	_phase_time = minf(_phase_time - lasts, delta)
	match phase:
		Phase.WINDUP:
			phase = Phase.ACTIVE
			_strike()
		Phase.ACTIVE:
			phase = Phase.RECOVERY
		Phase.RECOVERY:
			phase = Phase.IDLE


func _strike() -> void:
	var forward := Vector3.FORWARD.rotated(Vector3.UP, _body.facing_yaw)
	var lift := Tunables.f(kind, &"lift")
	var impulse := (forward * (1.0 - lift) + Vector3.UP * lift).normalized() \
		* Tunables.f(kind, &"impulse") * impulse_scale
	for target: Variant in _targets(forward):
		if not is_instance_valid(target):
			continue    # an earlier blow's listener removed it
		target.receive_hit(_share_of(impulse, target), _blow_point(target), _body)
		hit_landed.emit(target, impulse)
		if phase != Phase.ACTIVE:
			return    # he was hit back, and is no longer attacking


## What `target` is given of a blow: all of it, unless it is a prop so light that it would
## leave faster than `combat.prop_speed_scale` times the speed the blow gives a person.
func _share_of(impulse: Vector3, target: Node3D) -> Vector3:
	var prop := target as RigidBody3D
	if prop == null:
		return impulse
	var most := prop.mass / Tunables.f(&"ragdoll", &"body_mass") \
		* Tunables.f(&"combat", &"prop_speed_scale")
	return impulse * minf(1.0, most)


## Everyone and everything the blow reaches, once each.
func _targets(forward: Vector3) -> Array[Node3D]:
	var radius := Tunables.f(kind, &"reach") * 0.5
	var sphere := SphereShape3D.new()
	sphere.radius = radius
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = sphere
	query.transform.origin = _body.global_position + forward * radius \
		+ Vector3.UP * Tunables.f(kind, &"height")
	query.collision_mask = TARGETS
	query.collide_with_areas = true
	var found: Array[Node3D] = []
	for hit in _body.get_world_3d().direct_space_state.intersect_shape(query, MAX_TARGETS):
		var target: Node3D = CharacterBase.character_of(hit["collider"])
		if target == null:
			target = hit["collider"] as Node3D
		if target == null or target == _body or target in found \
				or not target.is_in_group(&"hittable"):
			continue
		if _is_in_arc(_place_of(target), forward) and not _is_walled_off(_blow_point(target)):
			found.append(target)
	return found


func _is_in_arc(place: Vector3, forward: Vector3) -> bool:
	var to := place - _body.global_position
	to.y = 0.0
	# Right under him, as a man he is standing over can be, there is no telling which way.
	if to.length() < CharacterBase.RADIUS:
		return true
	return rad_to_deg(forward.angle_to(to)) <= Tunables.f(kind, &"arc") * 0.5


## True if the world is between him, at the height of the blow, and `point`.
func _is_walled_off(point: Vector3) -> bool:
	var from := _body.global_position + Vector3.UP * Tunables.f(kind, &"height")
	var ray := PhysicsRayQueryParameters3D.create(from, point, Layers.WORLD)
	return not _body.get_world_3d().direct_space_state.intersect_ray(ray).is_empty()


## Where the blow lands on a target: at the height of the blow above the ground *he* stands on,
## which on a slope is not the attacker's, or on the hips of someone who is down.
func _blow_point(target: Node3D) -> Vector3:
	var point := _place_of(target)
	if _is_down(target):
		return point
	var height := Tunables.f(kind, &"height")
	var prop := target as LooseProp
	if prop == null:
		return point + Vector3.UP * height
	# Its origin is its centre. One lying on its side is lower than it is tall: never aim
	# under its lowest point, into the ground.
	var lowest := prop.half_height * absf(prop.global_basis.y.y)
	return point + Vector3.UP * maxf(height - prop.half_height, -lowest)


## Where a target is: for someone who is down, his hips.
func _place_of(target: Node3D) -> Vector3:
	if _is_down(target):
		return (target as CharacterBase).knockdown.hips_position()
	return target.global_position


func _is_down(target: Node3D) -> bool:
	var who := target as CharacterBase
	return who != null and who.knockdown.state != Knockdown.State.STANDING
