class_name Player
extends CharacterBase
## The Jagoff on foot, steered by `intent`. `drunk.*` is read only here, and only on foot.

signal entered_vehicle(v: Node3D)
signal left_vehicle(v: Node3D)

## Vehicles looked at when he wants to get into one.
const MAX_VEHICLES := 8

var intent := PlayerIntent.new()
## False leaves `intent` to whoever sets it, such as a test.
var use_input: bool = true
## Degrees about +Y the camera faces. 0 looks along -Z, positive is to the left.
var camera_yaw: float = 0.0
## What he is riding in or on. While set he does not walk. Set by `sit_in()` and `stand_up_at()`.
var vehicle: Node3D = null
## Source of every random drunk stumble. Seed it to repeat a walk.
var rng := RandomNumberGenerator.new()

## Mouse look in degrees since the last tick.
var _mouse_look := Vector2.ZERO
## Seconds spent drunk on foot; drives the sway.
var _drunk_time := 0.0
var _clock := 0.0
## Moves waiting out the drunk input lag, oldest first.
var _pending: Array[Move] = []
var _current := Move.new()
## `intent.interact` as of the last tick: held down, it acts once.
var _was_interacting := false
## Where he was in the scene before he got into a vehicle.
var _parent_on_foot: Node


## The part of an intent that drink delays, copied because `intent` may be changed in place.
class Move:
	var time := 0.0
	var move := Vector2.ZERO
	var run := false
	var jump := false


func _init() -> void:
	super()
	rng.randomize()


func _unhandled_input(event: InputEvent) -> void:
	if use_input and not FocusGuard.input_blocked and event is InputEventMouseMotion:
		var moved := (event as InputEventMouseMotion).screen_relative
		_mouse_look += Vector2(moved.x, -moved.y) * Tunables.f(&"camera", &"mouse_sens")


func _physics_process(delta: float) -> void:
	if use_input:
		intent = InputReader.read_player()
		intent.look += _mouse_look
		_mouse_look = Vector2.ZERO
	var interacts := intent.interact and not _was_interacting
	_was_interacting = intent.interact
	if interacts:
		if vehicle is Vehicle:
			(vehicle as Vehicle).exit()
		elif is_controllable():
			var nearest := nearest_vehicle() as Vehicle
			if nearest != null:
				nearest.enter(self)
	# Riding, limp or getting up, he does not walk, and moves asked for meanwhile are dropped
	# rather than carried out late.
	if vehicle != null or knockdown.state != Knockdown.State.STANDING:
		_pending.clear()
		_current = Move.new()
		return
	super(delta)


## A pedestrian's shove only ever staggers him, however hard.
func can_be_knocked_down_by(source: Node) -> bool:
	return not (is_instance_valid(source) and source is Pedestrian)


func is_riding() -> bool:
	return vehicle != null


## The vehicle whose doors are nearest, of those he could get into now with their doors within
## `player.interact_range` of the middle of his body. Null if there is none.
func nearest_vehicle() -> Node3D:
	var middle := global_position + Vector3.UP * HEIGHT * 0.5
	var reach := SphereShape3D.new()
	reach.radius = Tunables.f(&"player", &"interact_range")
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = reach
	query.transform.origin = middle
	query.collision_mask = Layers.INTERACT
	query.collide_with_areas = true
	query.collide_with_bodies = false
	var nearest: Vehicle = null
	for hit in get_world_3d().direct_space_state.intersect_shape(query, MAX_VEHICLES):
		var found := (hit["collider"] as Node).get_parent() as Vehicle
		if found != null and found.can_enter(self) and (nearest == null
				or found.door_distance(middle) < nearest.door_distance(middle)):
			nearest = found
	return nearest


## `Vehicle.enter()` calls this: use that. He becomes part of `v`, sitting at `seat` with no
## capsule, and whatever he was doing on foot is over.
func sit_in(v: Vehicle, seat: Node3D, pose: StringName) -> void:
	attacker.cancel()
	_stop_dead()
	vehicle = v
	_capsule.disabled = true
	_parent_on_foot = get_parent()
	_parent_on_foot.remove_child(self)    # which also ends any parting from someone
	transform = Transform3D.IDENTITY
	facing_yaw = 0.0
	seat.add_child(self)
	rig.play(pose)
	entered_vehicle.emit(v)


## `Vehicle.release_driver()` calls this: use that. Stands him at `at`, facing its -Z.
func stand_up_at(at: Transform3D) -> void:
	var left := vehicle
	var parent := _parent_on_foot if is_instance_valid(_parent_on_foot) else left.get_parent()
	vehicle = null
	_stop_dead()
	# Out of the scene for the move: the physics engine sweeps a body that is moved in it, and
	# he would bat away whatever lies between. He comes back already where he is to stand.
	get_parent().remove_child(self)
	var there := Transform3D(Basis.IDENTITY, at.origin)
	transform = (parent as Node3D).global_transform.affine_inverse() * there if parent is Node3D else there
	parent.add_child(self)
	facing_yaw = atan2(at.basis.z.x, at.basis.z.z)
	part_from_those_he_overlaps()
	_capsule.disabled = false
	rig.play(&"idle")
	left_vehicle.emit(left)


## Also forgets the moves that drink still holds back.
func put_back(at: Transform3D) -> void:
	_pending.clear()
	_current = Move.new()
	super(at)


func _decide(delta: float) -> void:
	if intent.attack != &"":
		attacker.start(intent.attack)    # drink delays his feet, not his fists
	var level := Tunables.f(&"drunk", &"level")
	_take_move(Tunables.f(&"drunk", &"input_lag") * level, delta)
	var stick := _current.move.limit_length(1.0)
	var gait := &"run" if _current.run else &"walk"
	_wish_speed = Tunables.f(&"player", gait + "_speed") * stick.length()
	_turn_rate = Tunables.f(&"player", gait + "_turn_rate")
	_wish_jump = _current.jump

	var yaw := deg_to_rad(camera_yaw)
	if level > 0.0:
		_drunk_time += delta
		yaw += deg_to_rad(DrunkSway.heading_offset_deg(_drunk_time, level,
			Tunables.f(&"drunk", &"sway_amplitude"), Tunables.f(&"drunk", &"sway_period")))
		if _is_grounded() and is_controllable() \
				and rng.randf() < Tunables.f(&"drunk", &"stumble_chance") * level * delta:
			var side := Vector3.RIGHT if rng.randf() < 0.5 else Vector3.LEFT
			velocity += side.rotated(Vector3.UP, facing_yaw) * Tunables.f(&"drunk", &"stumble_speed")
	_wish_dir = Vector3(stick.x, 0.0, -stick.y).normalized().rotated(Vector3.UP, yaw)


## Makes `_current` the newest move at least `lag` seconds old. Sober, that is this tick's.
func _take_move(lag: float, delta: float) -> void:
	_clock += delta
	var newest := Move.new()
	newest.time = _clock
	newest.move = intent.move
	newest.run = intent.run
	newest.jump = intent.jump
	_pending.append(newest)
	_current.jump = false
	while not _pending.is_empty() and _pending[0].time <= _clock - lag:
		var jump := _current.jump
		_current = _pending.pop_front()
		_current.jump = _current.jump or jump    # a shrinking lag must not swallow a press


## Pushes the props he ran into, knocks them out of his way, and gives him back the speed the
## slide took, less what the push cost him.
func _after_slide(before: Vector3, delta: float) -> void:
	var pushed: Array[RigidBody3D] = []
	for i in get_slide_collision_count():
		var hit := get_slide_collision(i)
		for contact in hit.get_collision_count():    # one hit can be the ground and a prop
			var prop := hit.get_collider(contact) as RigidBody3D
			if prop == null or not prop.collision_layer & Layers.PROP or prop in pushed:
				continue
			var normal := hit.get_normal(contact)
			if _is_floor(normal):
				continue
			pushed.append(prop)
			# Level: a prop tips as it is pushed, and a tilted normal would cost him speed.
			var into := -Vector3(normal.x, 0.0, normal.z).normalized()
			var gave := _push_prop(prop, into, before, delta)
			# Out of his way, unless it is stuck and stops him, or he is in the middle of
			# kicking or shoving it somewhere.
			if gave and prop is LooseProp and attacker.phase == Attacker.Phase.IDLE:
				(prop as LooseProp).knock_aside(self, RADIUS, before, into)
	if not pushed.is_empty():
		# Props side by side each give speed back along their own normal, which can add up.
		var flat := Vector2(velocity.x, velocity.z).limit_length(Vector2(before.x, before.z).length())
		velocity = Vector3(flat.x, velocity.y, flat.y)


## `into` points from him into the prop. False if the prop is stuck: it has nowhere to go.
func _push_prop(prop: RigidBody3D, into: Vector3, before: Vector3, delta: float) -> bool:
	var his_speed := before.dot(into)
	var prop_speed := prop.linear_velocity.dot(into)
	var closing := maxf(his_speed - prop_speed, 0.0)
	var impulse := minf(prop.mass * closing, Tunables.f(&"player", &"push_impulse"))
	prop.apply_central_impulse(into * impulse)
	# He may not go on into the prop faster than it moves away, which is not at all if stuck.
	var room := prop_speed
	var gave := not _is_stuck(prop, into * closing * delta, [])
	if gave:
		room += impulse / prop.mass
	var kept := minf(his_speed - impulse / Tunables.f(&"ragdoll", &"body_mass"), room)
	velocity += into * maxf(kept - velocity.dot(into), 0.0)
	return gave


## True if something other than a floor or slope stops `prop` from moving by `motion`. A loose
## prop in its way counts only if that one is stuck too. `seen` holds the props already asked.
## A wall it is pushed more along than into does not stop it: it slides along that one, and a
## prop standing against the wall he walks beside would else count as stuck for good.
func _is_stuck(prop: RigidBody3D, motion: Vector3, seen: Array[RigidBody3D]) -> bool:
	seen.append(prop)
	var hits := KinematicCollision3D.new()
	if not prop.test_move(prop.global_transform, motion, hits, safe_margin, false, max_slides):
		return false
	for i in hits.get_collision_count():
		var normal := hits.get_normal(i)
		if _is_floor(normal) or motion.slide(normal).length() > -motion.dot(normal):
			continue
		var other := hits.get_collider(i) as RigidBody3D
		if other == null or other.freeze or not other.collision_layer & Layers.PROP:
			return true
		if not other in seen and _is_stuck(other, motion, seen):
			return true
	return false


func _is_floor(normal: Vector3) -> bool:
	return normal.angle_to(Vector3.UP) <= floor_max_angle
