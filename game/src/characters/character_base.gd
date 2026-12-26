class_name CharacterBase
extends CharacterBody3D
## A person on foot: capsule, rig, momentum, jumping and staggering. The origin is on the ground.
## On its own it just stands there; subclasses override `_decide()` to make it go somewhere.
##
## The body itself never turns. `facing_yaw` turns the rig, and movement follows it, so running
## one way and wanting another means turning first.

signal staggered

const RADIUS := 0.32
const HEIGHT := 1.78

const RIG_SCENE: PackedScene = preload("res://src/characters/character_rig.tscn")
## Vehicle surfaces that can stop one move: two make a corner, the third is a roof.
const MAX_VEHICLE_CONTACTS := 4
## Kept between two capsules that are parting before they collide with each other again.
## More than the body's safe margin, so nothing is left to push out when they do.
const PART_CLEAR := 0.01
## Closer together than this (horizontally), two capsules have no direction apart.
const PART_NO_DIRECTION := 0.001

var rig: CharacterRig
## Takes over when he is hit hard: limp, at rest, getting up.
var knockdown: Knockdown
## Throws his shoves, punches and kicks.
var attacker: Attacker
## Tells him when a vehicle or a loose prop runs into him.
var impact_sensor: ImpactSensor
## Radians about +Y. 0 faces -Z, positive is to the left.
var facing_yaw: float = 0.0:
	set(value):
		facing_yaw = value
		rig.rotation.y = value

# What `_decide()` asks for this tick. Ignored while not controllable.
var _wish_dir := Vector3.ZERO    # horizontal, length 1 or 0
var _wish_speed := 0.0
var _turn_rate := 0.0            # degrees per second
var _wish_jump := false

var _capsule: CollisionShape3D
var _stagger_left := 0.0
var _jumping := false
var _on_vehicle := false
var _vehicle_query := PhysicsShapeQueryParameters3D.new()
## Whoever he is parting from: see `part_from_those_he_overlaps()`. Each has him in theirs.
var _parting: Array[CharacterBase] = []
## How vehicles driving slowly into him move him this tick: see `give_way()`.
var _giving_way := Vector3.ZERO
## The highest his feet have been since they last left the ground, m: what he falls from. No
## height at all (`-INF`) while he stands on something, and after anything but falling moved him.
var _fall_top := -INF


## The character a collider belongs to, or null: his standing capsule (the character itself),
## one of his ragdoll bodies, or the hurtbox he has while he is down. Use it on whatever a
## physics query or a sensor returns, then hit each character once.
static func character_of(collider: Object) -> CharacterBase:
	var node := collider as Node
	while node != null and not (node is CharacterBase):
		node = node.get_parent()
	return node as CharacterBase


func _init() -> void:
	add_to_group(&"hittable")
	collision_layer = Layers.CHARACTER
	# No VEHICLE: with it, a moving car sweeps the capsule along on its nose instead of
	# passing. _stop_at_vehicles() keeps characters from walking into vehicles.
	collision_mask = Layers.WORLD | Layers.CHARACTER | Layers.PROP
	# Not PROP: a cone rolling underfoot would pass its spin on and throw him metres.
	platform_floor_layers = Layers.WORLD
	var shape := CapsuleShape3D.new()
	shape.radius = RADIUS
	shape.height = HEIGHT
	_capsule = CollisionShape3D.new()
	_capsule.name = "Capsule"
	_capsule.shape = shape
	_capsule.position.y = HEIGHT * 0.5
	add_child(_capsule)
	_vehicle_query.shape = shape
	_vehicle_query.collision_mask = Layers.VEHICLE
	rig = RIG_SCENE.instantiate()
	add_child(rig)
	knockdown = Knockdown.new()
	knockdown.name = "Knockdown"
	add_child(knockdown)
	knockdown.went_limp.connect(_stop_dead)
	knockdown.went_limp.connect(_stop_parting)
	knockdown.got_up.connect(_stop_dead)
	tree_exiting.connect(_stop_parting)
	attacker = Attacker.new()
	attacker.name = "Attacker"
	add_child(attacker)
	attacker.setup(self)
	impact_sensor = ImpactSensor.new()
	add_child(impact_sensor)
	impact_sensor.setup(self)


func _ready() -> void:
	knockdown.setup(self, _find_area())


func _physics_process(delta: float) -> void:
	if knockdown.state != Knockdown.State.STANDING:
		return    # limp or getting up: `knockdown` has the body
	_stagger_left = maxf(_stagger_left - delta, 0.0)
	_decide(delta)
	_move(delta)


func is_controllable() -> bool:
	return knockdown.state == Knockdown.State.STANDING and _stagger_left <= 0.0 and not is_riding()


## True while he is in or on a vehicle. He then has no capsule and his vehicle takes him along:
## nothing staggers him or knocks him down, and nobody parts from him.
func is_riding() -> bool:
	return false


## Knocks the character off balance: it slides along `impulse` (N.s) and cannot act for a while.
## Does nothing to a character that is limp, getting up or riding.
func stagger(impulse: Vector3) -> void:
	if knockdown.state != Knockdown.State.STANDING or is_riding() or not impulse.is_finite():
		return
	_stagger_left = Tunables.f(&"combat", &"stagger_time")
	var push := impulse * Tunables.f(&"combat", &"stagger_speed_per_impulse")
	velocity += Vector3(push.x, 0.0, push.z)
	_jumping = false    # landing must not cut the stagger animation short
	rig.play(&"stagger")
	staggered.emit()


## A blow of `impulse` (N.s) landing at `at` (world coordinates). Hard enough, from something
## that can knock him down, sends him limp; anything less staggers him.
func receive_hit(impulse: Vector3, at: Vector3, source: Node) -> void:
	if not impulse.is_finite() or is_riding():
		return    # a broken number must never reach his position
	if impulse.length() >= Tunables.f(&"ragdoll", &"knockdown_impulse") \
			and can_be_knocked_down_by(source):
		knockdown.knock_down(impulse, at)
	else:
		stagger(impulse)


## Something ran into the character. `rel_velocity` is its velocity relative to the character.
## A vehicle knocks him down by its speed alone, however little it weighs. A loose prop only
## ever staggers him, however the sliders stand.
func receive_impact(rel_velocity: Vector3, at: Vector3, source: Node) -> void:
	if not rel_velocity.is_finite() or is_riding():
		return
	var mass := Tunables.f(&"ragdoll", &"body_mass")
	if source is RigidBody3D:
		mass = minf(mass, (source as RigidBody3D).mass)
	var impulse := (rel_velocity * mass * Tunables.f(&"ragdoll", &"vehicle_impulse_scale")) \
		.limit_length(Tunables.f(&"ragdoll", &"max_impulse"))
	if not (is_instance_valid(source) and source.is_in_group(&"vehicle")):
		if source is RigidBody3D and (source as RigidBody3D).collision_layer & Layers.PROP:
			stagger(impulse)
		else:
			receive_hit(impulse, at, source)
	elif rel_velocity.length() >= Tunables.f(&"ragdoll", &"vehicle_knockdown_speed") \
			and can_be_knocked_down_by(source):
		knockdown.knock_down(_thrown_by_vehicle(impulse, source as Node3D), at)
	else:
		stagger(impulse)


func can_be_knocked_down_by(_source: Node) -> bool:
	return true


## What a vehicle's push of `impulse` becomes when it knocks him down: besides sending him
## ahead of it, it lifts him (`ragdoll.vehicle_lift`) and throws him off to the side of its path
## that he is nearer (`ragdoll.vehicle_side_throw`), both as shares of the push ahead. Without
## them he folds onto the bonnet and is carried for as long as the vehicle keeps its speed.
func _thrown_by_vehicle(impulse: Vector3, vehicle: Node3D) -> Vector3:
	var ahead := Vector3(impulse.x, 0.0, impulse.z)
	if vehicle == null or ahead.is_zero_approx():
		return impulse
	var right := ahead.normalized().cross(Vector3.UP)
	var off := (knockdown.hips_position() - vehicle.global_position).dot(right)
	# Dead ahead of it there is no nearer side: to its right, the kerb side, every time.
	var side := -1.0 if off < -PART_NO_DIRECTION else 1.0
	return impulse + ahead.length() * (Vector3.UP * Tunables.f(&"ragdoll", &"vehicle_lift")
		+ right * side * Tunables.f(&"ragdoll", &"vehicle_side_throw"))


## Moves him at `velocity` for this tick, out of the way of a vehicle that is driving slowly into
## him: his `ImpactSensor` asks every tick that one is. No vehicle is stopped or turned by a
## person, so without this it would drive through him. It is a move of its own, not part of his
## momentum, and stops at whatever stops him. Does nothing unless he is on his feet.
func give_way(velocity: Vector3) -> void:
	_giving_way += velocity


## Puts him on his feet at `at` (or beside it, if something solid is there), facing its -Z and
## free to act, whatever he was in the middle of: limp, getting up, staggering, hitting out or in
## the air. Not for someone who is riding: `Vehicle.release_driver()` first.
func put_back(at: Transform3D) -> void:
	attacker.cancel()
	_stop_parting()
	knockdown.stand_at(at.origin)
	_stop_dead()
	facing_yaw = atan2(at.basis.z.x, at.basis.z.z)
	rig.play(&"idle")


## Moves him to `point` (world coordinates) with nothing in between noticing. A kinematic body
## whose position is only set is not put there: the physics engine sweeps it there on the next
## step, at whatever speed that takes, and it bats away what is in between. Out of the physics
## world for the move, he simply appears at the new spot.
func move_to(point: Vector3) -> void:
	_fall_top = -INF    # he was put here: he did not fall here
	var rid := get_rid()
	var space := PhysicsServer3D.body_get_space(rid)
	PhysicsServer3D.body_set_space(rid, RID())
	global_position = point
	force_update_transform()
	PhysicsServer3D.body_set_space(rid, space)


## For a capsule about to come on where it may overlap other characters' (he has just got
## up: he had none, so anyone could walk onto him). Call it first. Two capsules that overlap
## are otherwise pushed fully apart in a tick, and which of the two is thrown depends on
## their order in the scene tree. Instead he and each character he overlaps stop colliding
## with each other and slide apart at `ragdoll.stand_part_speed`, both free to move as they
## like meanwhile; once clear they collide again.
func part_from_those_he_overlaps() -> void:
	for node in get_tree().get_nodes_in_group(&"hittable"):
		var other := node as CharacterBase
		if other == null or other == self or _parting.has(other) or other.is_riding():
			continue
		# Not by a physics query: a capsule that came on earlier in this tick may not be in
		# the physics world yet.
		if other.knockdown.state == Knockdown.State.STANDING and _capsule_gap(other) < PART_CLEAR:
			_parting.append(other)
			other._parting.append(self)
			add_collision_exception_with(other)
			other.add_collision_exception_with(self)


## Going limp and standing up again both start from nothing: no slide, no stagger, no jump, and
## no height fallen from. So do getting into a vehicle and out of it, and being put back.
func _stop_dead() -> void:
	velocity = Vector3.ZERO
	_giving_way = Vector3.ZERO
	_stagger_left = 0.0
	_jumping = false
	_fall_top = -INF


## The test area this character is in: an ancestor, or a child of one (the main scene keeps
## the area beside the characters). Null if there is none.
func _find_area() -> TestArea:
	var node := get_parent()
	while node != null:
		if node is TestArea:
			return node
		for child in node.get_children():
			if child is TestArea:
				return child
		node = node.get_parent()
	return null


## Sets `_wish_dir`, `_wish_speed`, `_turn_rate` and `_wish_jump` for this tick.
func _decide(_delta: float) -> void:
	pass


## Called after `move_and_slide()`, which treats whatever he touched as a wall. `before` is the
## velocity he went in with.
func _after_slide(_before: Vector3, _delta: float) -> void:
	pass


func _is_grounded() -> bool:
	return is_on_floor() or _on_vehicle


func _move(delta: float) -> void:
	floor_max_angle = deg_to_rad(Tunables.f(&"player", &"max_slope"))
	var gravity := Tunables.f(&"player", &"gravity")
	var grounded := _is_grounded()
	var control := 1.0 if grounded else Tunables.f(&"player", &"air_control")
	# Before his own move, which then leaves the floor under him as it always does.
	_part(delta)
	_give_way(delta)

	var dir := _wish_dir if is_controllable() else Vector3.ZERO
	var speed := 0.0
	if not dir.is_zero_approx():
		var wish_yaw := atan2(-dir.x, -dir.z)
		facing_yaw = PlayerMotion.step_heading(facing_yaw, wish_yaw, _turn_rate * control, delta)
		# Travel follows the body. The further it still has to turn, the less it pushes on.
		dir = Vector3.FORWARD.rotated(Vector3.UP, facing_yaw)
		speed = _wish_speed * maxf(cos(angle_difference(facing_yaw, wish_yaw)), 0.0)
	velocity = PlayerMotion.step_velocity(velocity, dir, speed,
		Tunables.f(&"player", &"accel") * control, Tunables.f(&"player", &"decel") * control, delta)
	if attacker.is_slowing():
		# At once: braking from a run would take longer than a punch.
		var flat := Vector2(velocity.x, velocity.z).limit_length(Tunables.f(&"player", &"walk_speed"))
		velocity = Vector3(flat.x, velocity.y, flat.y)

	if grounded:
		velocity.y = 0.0
		if _wish_jump and is_controllable():
			velocity.y = PlayerMotion.jump_velocity(Tunables.f(&"player", &"jump_height"), gravity)
			_jumping = true
			if attacker.phase == Attacker.Phase.IDLE:
				rig.play(&"jump")
	velocity.y -= gravity * delta

	var falling := velocity    # a vehicle under him is about to take the way down out of it
	_stop_at_vehicles(delta)
	var before := velocity
	move_and_slide()
	_after_slide(before, delta)
	if _lands_hard(falling):
		return    # limp: `knockdown` has the body

	if _jumping and _is_grounded():
		_jumping = false
		if attacker.phase == Attacker.Phase.IDLE:    # an attack plays on, and ends by itself
			rig.play(&"idle")    # `jump` holds until another key is played
	rig.set_locomotion(Vector2(velocity.x, velocity.z).length())


## Keeps count of how far he has fallen, and sends him limp if he has just landed from
## `ragdoll.hard_fall_height` or more: true if it did. `falling` is the velocity he came down
## with. It goes by the height alone, from the highest point since his feet left the ground, so a
## jump, a kerb, a flight of steps taken at a run and a change of `player.gravity` are not falls.
## Nobody is hurt by it: it is a knockdown like any other, and he gets up.
func _lands_hard(falling: Vector3) -> bool:
	if not _is_grounded():
		_fall_top = maxf(_fall_top, global_position.y)
		return false
	var fell := _fall_top - global_position.y
	_fall_top = -INF
	if fell < Tunables.f(&"ragdoll", &"hard_fall_height"):
		return false
	knockdown.knock_down(falling * Tunables.f(&"ragdoll", &"body_mass"),
		global_position + Vector3.UP * HEIGHT * 0.5)
	return knockdown.state != Knockdown.State.STANDING


## Metres between the surface of his capsule and that of `other`: negative if they overlap.
func _capsule_gap(other: CharacterBase) -> float:
	var apart := other.global_position - global_position
	var level := Vector2(apart.x, apart.z).length()
	# Two upright capsules: the straight parts are side by side unless one is above the other.
	var above := maxf(absf(apart.y) - (HEIGHT - 2.0 * RADIUS), 0.0)
	return Vector2(level, above).length() - 2.0 * RADIUS


## One tick of sliding away from everyone he is parting from; ends it with those he is clear
## of. A move of its own besides whatever he does this tick, never part of his momentum, and
## made like any other move of his: along the floor, and walls, props, other characters and
## vehicles stop it. If that leaves no way apart he stays where he is, still passing through
## the other, until one of them walks off.
func _part(delta: float) -> void:
	if _parting.is_empty():
		return
	var away := Vector3.ZERO
	for other: CharacterBase in _parting.duplicate():
		if other.knockdown.state != Knockdown.State.STANDING or _capsule_gap(other) >= PART_CLEAR:
			_stop_parting_from(other)
			continue
		var from := global_position - other.global_position
		from.y = 0.0
		if from.length() < PART_NO_DIRECTION:
			# In the same place. Opposite ways, and the same ways every time.
			from = Vector3.RIGHT if get_instance_id() < other.get_instance_id() else Vector3.LEFT
		away += from.normalized()
	if is_on_floor():
		away = away.slide(get_floor_normal())    # on a slope the speed is along it
	if away.is_zero_approx():
		return
	var own := velocity
	velocity = away.normalized() * Tunables.f(&"ragdoll", &"stand_part_speed")
	_stop_at_vehicles(delta)
	move_and_slide()
	velocity = own


## One tick of being moved out of the way of the vehicles that asked: see `give_way()`.
func _give_way(delta: float) -> void:
	var away := _giving_way
	_giving_way = Vector3.ZERO
	if is_on_floor():
		away = away.slide(get_floor_normal())
	if away.is_zero_approx():
		return
	var own := velocity
	velocity = away
	_stop_at_vehicles(delta)    # the one pushing him only blocks moving further into it
	move_and_slide()
	velocity = own


func _stop_parting_from(other: CharacterBase) -> void:
	_parting.erase(other)
	other._parting.erase(self)
	remove_collision_exception_with(other)
	other.remove_collision_exception_with(self)


## He is limp, or leaving the scene: nobody is parting from him any more.
func _stop_parting() -> void:
	for other: CharacterBase in _parting.duplicate():
		_stop_parting_from(other)


## Takes out the part of `velocity` that would carry the capsule into a vehicle this tick. One
## that is already touching or overlapping him only blocks moving further in, never out.
func _stop_at_vehicles(delta: float) -> void:
	_on_vehicle = false
	var space := get_world_3d().direct_space_state
	var from := global_transform.translated_local(Vector3.UP * HEIGHT * 0.5)
	for i in MAX_VEHICLE_CONTACTS:
		_vehicle_query.transform = from
		_vehicle_query.motion = velocity * delta
		# [last free, first touching]. Also [1, 1] if already overlapping, so always look for a
		# contact at the end of the cast.
		var fractions := space.cast_motion(_vehicle_query)
		_vehicle_query.transform = from.translated(velocity * delta * fractions[1])
		var contact := space.get_rest_info(_vehicle_query)
		if contact.is_empty():
			return
		var normal: Vector3 = contact["normal"]
		if normal.angle_to(Vector3.UP) <= floor_max_angle:
			_on_vehicle = velocity.y <= 0.0
		elif is_on_floor():
			normal = Vector3(normal.x, 0.0, normal.z).normalized()    # never ride up its side
		if velocity.dot(normal) >= 0.0:
			return
		velocity = velocity.slide(normal)
