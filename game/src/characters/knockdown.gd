class_name Knockdown
extends Node
## What happens to a character hit hard: it goes limp and tumbles as a ragdoll, comes to rest,
## and gets back up. Always: nobody stays down longer than `ragdoll.max_limp_time` plus
## `ragdoll.get_up_time`, wherever they land.
##
## While limp the character's own node follows the hips, its capsule is off and its rig stays
## where it was (the bones move on their own). Getting up moves the node to a spot a standing
## capsule fits in, then blends the limp pose into the animation.
##
## From going limp until he stands he has no capsule, so he carries a hurtbox instead: an area
## on layer `HURTBOX` around the hips that blocks and pushes nothing. A shape query with
## `collide_with_areas` or a sensor area finds it; `CharacterBase.character_of()` turns it, or
## one of his ragdoll bodies, back into the character.
##
## Having no capsule also means anyone can walk onto him. If his capsule comes back on
## overlapping another character's, the two pass through each other and slide apart at
## `ragdoll.stand_part_speed` (see `CharacterBase.part_from_those_he_overlaps()`).

signal went_limp
signal got_up

enum State { STANDING, LIMP, GETTING_UP }

## The search for somewhere to stand, as the plan gives it: rings 0.5 m apart out to 4 m.
const RING_STEP := 0.5
const RING_MAX := 4.0
const RING_POINTS := 12
## Ground further below the hips than this is not ground he is lying on.
const GROUND_REACH := 3.0
## Ground rays start this far above the hips, so ground he has sunk a little into, a curb
## beside him and the next step up all count.
const GROUND_RAY_LIFT := 0.5
## Kept between a standing capsule and anything it must not touch.
const FIT_MARGIN := 0.02
## What a capsule must not stand inside. VEHICLE too, though the standing capsule ignores it:
## he must not get up inside a car.
const SOLID := Layers.WORLD | Layers.VEHICLE | Layers.PROP
## What a spot is chosen clear of: other characters as well.
const SOLID_OR_SOMEONE := SOLID | Layers.CHARACTER
## He counts as lying on his back, and gets up with the `get_up` clip, when hips and chest are
## both within this many degrees of how that clip starts. Otherwise the limp pose is blended
## straight into standing.
const ON_BACK_MAX_DEG := 60.0
## The ragdoll body that stands for the chest in that comparison.
const CHEST_BODY := ^"chest"
## The `get_up` clip is made for one level floor: his hands push on the plane his feet will
## stand on, wherever the clip puts them. How far off that plane the ground may be, under him
## and under everything the clip reaches, for the clip to be used. Less than any kerb or
## step, more than the unevenness of a slope.
const CLIP_LEVEL := 0.05
## Everywhere the `get_up` clip takes a joint, on the ground around where he will stand, as
## he will face (the rig faces -Z): x from -0.6 to 0.6 m, z from -0.75 to 0.9 m. Measured on
## the clip (x -0.58 to 0.44, z -0.73 to 0.87) and rounded out. At any height: a hand in the
## air counts too, so near an edge the clip is passed over a little more often than it need be.
const CLIP_REACH := Rect2(-0.6, -0.75, 1.2, 1.65)
## How far apart the ground is looked at across `CLIP_REACH`. A raised edge narrower than
## this could be missed; a kerb or a step is not.
const CLIP_REACH_STEP := 0.2
## Radius of the hurtbox, as a share of his height: from the hips, half-way to the head and
## half-way to the feet.
const HURTBOX_SHARE := 0.25

var state: State = State.STANDING

var _body: CharacterBase
var _area: TestArea
var _skeleton: Skeleton3D
var _simulator: PhysicalBoneSimulator3D
var _bones: Array[PhysicalBone3D] = []
## The physics body driving each skeleton bone, or null.
var _body_of_bone: Array[PhysicalBone3D] = []
## True for each skeleton bone that goes where the ragdoll goes: it has a body, or hangs from
## a bone that has. The rest (the skeleton's root) are above every body and stay with the
## rig, where he was knocked down, however far he is thrown.
var _on_a_body: Array[bool] = []
var _hips: PhysicalBone3D
var _capsule: CollisionShape3D
var _blend: GetUpBlend
var _follow: Node3D
var _hurtbox: Area3D

var _limp_time := 0.0
var _rest_time := 0.0
var _last_hips := Vector3.ZERO
var _up_time := 0.0
## The last place he stood on a floor, for when nowhere else can be found.
var _last_floor := Vector3.ZERO


## Builds the ragdoll on `body`'s rig. `body` must be in the tree. `area` supplies the safe
## point for a body that has left the world; calling again only replaces the area.
func setup(body: CharacterBase, area: TestArea) -> void:
	_area = area
	if _simulator != null:
		return
	_body = body
	_skeleton = body.rig.skeleton
	_capsule = body.get_node(^"Capsule")
	_last_floor = body.global_position
	_simulator = RagdollBuilder.build(body.rig, Tunables.f(&"ragdoll", &"body_mass"))
	_bones = RagdollBuilder.bones(_simulator)
	_hips = _bones[0]
	_body_of_bone.resize(_skeleton.get_bone_count())
	for bone in _bones:
		_body_of_bone[bone.get_bone_id()] = bone
	_on_a_body.resize(_skeleton.get_bone_count())
	for bone in _on_a_body.size():    # a bone always comes after its parent
		var parent := _skeleton.get_bone_parent(bone)
		_on_a_body[bone] = _body_of_bone[bone] != null or (parent >= 0 and _on_a_body[parent])
	RagdollBuilder.set_colliding(_simulator, false)
	_blend = GetUpBlend.new()
	_blend.name = "GetUpBlend"
	_skeleton.add_child(_blend)
	_follow = Node3D.new()
	_follow.name = "Follow"
	add_child(_follow)
	_follow.global_position = hips_position()
	var sphere := SphereShape3D.new()
	sphere.radius = CharacterBase.HEIGHT * HURTBOX_SHARE
	var shape := CollisionShape3D.new()
	shape.shape = sphere
	_hurtbox = Area3D.new()
	_hurtbox.name = "Hurtbox"
	_hurtbox.collision_layer = 0    # `HURTBOX` while he is down
	_hurtbox.collision_mask = 0
	_hurtbox.monitoring = false     # it is there to be found; it looks for nothing itself
	_hurtbox.add_child(shape)
	_follow.add_child(_hurtbox)     # so it stays on the hips


## Sends the character limp, or pushes it again if it already is. `impulse` in N.s, `at` in
## world coordinates.
func knock_down(impulse: Vector3, at: Vector3) -> void:
	if _simulator == null:
		push_error("Knockdown.knock_down() before setup(): nothing to knock down. "
			+ "A subclass of CharacterBase that overrides _ready() must call super().")
		return
	if not is_inside_tree():
		return
	var push := Vector3.ZERO
	if impulse.is_finite():
		push = impulse.limit_length(Tunables.f(&"ragdoll", &"max_impulse"))
	if not at.is_finite():
		at = hips_position()
	if state == State.LIMP:
		_push(push, at)    # the limp timer runs on
		return
	_go_limp()
	_push(push, at)
	went_limp.emit()


## Centre of the hips, wherever they are shown: animated, limp or getting up.
func hips_position() -> Vector3:
	if _simulator == null:
		return Vector3.ZERO
	if state == State.LIMP:
		return _hips.global_position
	var bone := _hips.get_bone_id()
	var pose := _skeleton.get_bone_global_pose(bone)
	if state == State.GETTING_UP and _blend.is_carrying():
		pose = _blend.bone_pose_in_skeleton(bone)
	return _skeleton.global_transform * pose * _hips.body_offset.origin


## A node that stays on `hips_position()`: what the camera watches while he is down.
func follow_node() -> Node3D:
	return _follow


func _physics_process(delta: float) -> void:
	if _simulator == null:
		return
	match state:
		State.STANDING:
			if _body.is_on_floor():
				_last_floor = _body.global_position
		State.LIMP:
			_tick_limp(delta)
		State.GETTING_UP:
			_up_time += delta
			var whole := maxf(Tunables.f(&"ragdoll", &"get_up_time"), 0.001)
			if _up_time >= whole:
				_stand()
			elif _blend.is_carrying():
				_blend.advance(_blend_weight(), whole, whole - _up_time, delta)
	_follow.global_position = hips_position()


func _go_limp() -> void:
	# Where every bone is shown right now, and how fast he was going.
	var shown := _shown_pose()
	var speed := _body.velocity if state == State.STANDING else Vector3.ZERO
	var rig := _body.rig
	_blend.drop()
	_capsule.disabled = true
	_hurtbox.collision_layer = Layers.HURTBOX
	rig.play(&"lay")
	# The bones move on their own from here. The rig stays put, so the skeleton does not
	# shift under them when the character's node follows the hips.
	rig.top_level = true
	RagdollBuilder.set_total_mass(_simulator, Tunables.f(&"ragdoll", &"body_mass"))
	RagdollBuilder.set_colliding(_simulator, true)
	_simulator.physical_bones_start_simulation()
	for bone in _bones:
		bone.global_transform = shown[bone.get_bone_id()] * bone.body_offset
		# Always set: a body that was moved while idle starts with that move as its speed, and
		# a spawn or a teleport on the tick before would throw him at hundreds of m/s.
		bone.linear_velocity = speed
		bone.angular_velocity = Vector3.ZERO
	_limp_time = 0.0
	_rest_time = 0.0
	_last_hips = _hips.global_position
	state = State.LIMP


## Shares `impulse` over the whole body as if it were one stiff lump struck at the bone nearest
## `at`: every bone gets the same push, plus a tumble about the centre of mass from where the
## blow landed. Put on the nearest bone alone, a hard hit would ask a 2 kg forearm to leave at
## a kilometre a second. The tumble never moves any bone faster than the push itself does.
func _push(impulse: Vector3, at: Vector3) -> void:
	var mass := 0.0
	var centre := Vector3.ZERO
	var nearest := _hips
	for bone in _bones:
		mass += bone.mass
		centre += bone.global_position * bone.mass
		if bone.global_position.distance_squared_to(at) \
				< nearest.global_position.distance_squared_to(at):
			nearest = bone
	centre /= mass
	var spread := 0.0
	for bone in _bones:
		spread += bone.mass * bone.global_position.distance_squared_to(centre)
	var drift := impulse / mass
	var spin := Vector3.ZERO
	if spread > 0.0:
		spin = (nearest.global_position - centre).cross(impulse) / spread
	var fastest := 0.0
	for bone in _bones:
		fastest = maxf(fastest, spin.cross(bone.global_position - centre).length())
	if fastest > drift.length():
		spin *= drift.length() / fastest
	for bone in _bones:
		var change := drift + spin.cross(bone.global_position - centre)
		bone.apply_central_impulse(change * bone.mass)    # also wakes a body that has settled
		bone.angular_velocity += spin


func _tick_limp(delta: float) -> void:
	if not _limp_pose_is_finite() \
			or _hips.global_position.y < Tunables.f(&"ragdoll", &"out_of_bounds_y"):
		_get_up(true)
		return
	var hips := _hips.global_position
	_limp_time += delta
	# Measured from where the hips are, not from the body's own speed: a body the physics
	# engine has put to sleep stops reporting.
	var moved := hips.distance_to(_last_hips)
	_last_hips = hips
	if moved < Tunables.f(&"ragdoll", &"rest_speed") * delta:
		_rest_time += delta
	else:
		_rest_time = 0.0
	_body.global_position = hips
	var rested := _limp_time >= Tunables.f(&"ragdoll", &"min_limp_time") \
		and _rest_time >= Tunables.f(&"ragdoll", &"rest_time")
	if rested or _limp_time >= Tunables.f(&"ragdoll", &"max_limp_time"):
		_get_up(false)


## Ends the limp. `lost` means he is out of the world or his body is no longer anywhere.
##
## Where he lies, if a capsule fits there or close by, the limp pose is blended into the
## animation: the `get_up` clip if he is on his back as that clip starts and everything the
## clip reaches is one level floor, standing otherwise (the only get-up clip there is starts
## face-up, on flat ground).
## Put back at a safe point instead, he gets up from the clip's own starting pose: he was
## moved, so there is no pose to carry over.
func _get_up(lost: bool) -> void:
	var hips := _hips.global_position
	if not hips.is_finite():
		hips = _last_floor
	var limp: Array[Transform3D] = []
	if not lost:
		limp = _limp_pose()
	_simulator.physical_bones_stop_simulation()
	# Stopped, the bodies stay in the world following the animation; off every layer they
	# touch nothing.
	RagdollBuilder.set_colliding(_simulator, false)

	var spot: Dictionary = {}    # the ground he will stand on, as a ray reports it
	var key := &"idle"
	var yaw := _body.facing_yaw
	if not lost:
		var ground := _ground_below(hips)
		if not ground.is_empty():
			var on_back := _clip_start(limp)
			if not on_back.is_empty():
				var under := _ground_below(on_back["origin"])
				if not under.is_empty() and _fits(under["position"]) \
						and _is_one_floor(under, on_back["yaw"], limp):
					spot = under
					key = &"get_up"
					yaw = on_back["yaw"]
			if spot.is_empty():
				spot = _free_spot_near(ground)
				yaw = _least_turn(_in_rig(_skeleton.get_bone_global_rest(_hips.get_bone_id())).basis,
					limp[_hips.get_bone_id()].basis)
	var carried := not spot.is_empty()
	if not carried:
		spot = _safe_spot(hips)
		key = &"get_up"

	var rig := _body.rig
	_body.global_position = spot["position"]
	rig.top_level = false
	rig.transform = Transform3D.IDENTITY
	_body.facing_yaw = yaw
	_up_time = 0.0
	if key == &"idle":
		# No cross-fade from the pose held under the ragdoll: the blend from how he lay is
		# the fade, and it needs one animation to turn towards, not two. (The clip starts in
		# that pose, so there it makes no difference, and its fade is also its fade out.)
		rig.play(key, 0.0)
	else:
		rig.play(key)
	if carried:
		_blend.begin(limp, spot["position"], spot["normal"], _on_a_body)
	state = State.GETTING_UP


func _stand() -> void:
	_step_clear()
	_blend.drop()
	_body.part_from_those_he_overlaps()
	_capsule.disabled = false
	_hurtbox.collision_layer = 0
	_body.rig.play(&"idle")
	state = State.STANDING
	got_up.emit()


# --- Where to stand ---

## The spot was free when he began to get up, but he has had no capsule since, so a car or a
## prop may have taken it. Moves him to the nearest free spot, or failing that the safe point,
## before the capsule comes back on. He stands on this tick either way.
##
## Another character on his spot does not move him: somebody walking up to a man on the
## ground is ordinary, and the two slide apart once he is up (see
## `CharacterBase.part_from_those_he_overlaps()`). Only once he has to move for something
## solid is the new spot chosen clear of people too.
func _step_clear() -> void:
	if _fits(_body.global_position, SOLID):
		return
	var spot: Dictionary = {}
	var ground := _ground_below(_body.global_position)
	if not ground.is_empty():
		spot = _free_spot_near(ground)
	if spot.is_empty():
		spot = _safe_spot(_body.global_position)
	# A kinematic body that is moved is not put there: the physics engine sweeps it there on
	# the next step, at whatever speed that takes, and with his capsule coming back on it
	# would bat away the very thing he is stepping clear of. Out of the physics world for the
	# move, he simply appears at the new spot.
	var rid := _body.get_rid()
	var space := PhysicsServer3D.body_get_space(rid)
	PhysicsServer3D.body_set_space(rid, RID())
	_body.global_position = spot["position"]
	_body.force_update_transform()
	PhysicsServer3D.body_set_space(rid, space)


## The first WORLD surface under `from`, as `intersect_ray` reports it. Empty if there is none
## within `GROUND_REACH`.
func _ground_below(from: Vector3) -> Dictionary:
	var ray := PhysicsRayQueryParameters3D.create(
		from + Vector3.UP * GROUND_RAY_LIFT, from + Vector3.DOWN * GROUND_REACH, Layers.WORLD)
	return _body.get_world_3d().direct_space_state.intersect_ray(ray)


## True if the ground is one floor, flat or sloping, with no kerb, step or edge: under every
## joint as he lies in `limp`, and everywhere the `get_up` clip would take one if he stood at
## `spot` (the ground there, as a ray reports it) facing `yaw`. The clip's hands reach wider
## than he lies, so where he lies is not enough to go by.
func _is_one_floor(spot: Dictionary, yaw: float, limp: Array[Transform3D]) -> bool:
	var origin: Vector3 = spot["position"]
	var normal: Vector3 = spot["normal"]
	var over: Array[Vector3] = []
	for bone in limp.size():
		if _on_a_body[bone]:    # the others are still where he was knocked down
			over.append(limp[bone].origin)
	var turn := Basis(Vector3.UP, yaw)
	var across := ceili(CLIP_REACH.size.x / CLIP_REACH_STEP)
	var along := ceili(CLIP_REACH.size.y / CLIP_REACH_STEP)
	for i in across + 1:
		for j in along + 1:
			var reached := CLIP_REACH.position + CLIP_REACH.size * Vector2(float(i) / across, float(j) / along)
			over.append(origin + turn * Vector3(reached.x, 0.0, reached.y))
	for at in over:
		# Looked for from the height of the floor there, were it all one plane.
		var apart := at - origin
		at.y = origin.y - (normal.x * apart.x + normal.z * apart.z) / maxf(normal.y, 0.001)
		var ground := _ground_below(at)
		if ground.is_empty():
			return false
		var hit: Vector3 = ground["position"]
		if absf((hit - origin).dot(normal)) > CLIP_LEVEL:
			return false
	return true


## True if a standing capsule with its foot at `point` touches nothing on the layers in `mask`.
func _fits(point: Vector3, mask: int = SOLID_OR_SOMEONE) -> bool:
	# Lifted clear of the steepest floor he can stand on, so the ground itself never counts.
	var slope := deg_to_rad(Tunables.f(&"player", &"max_slope"))
	var lift := minf(CharacterBase.RADIUS * (1.0 / maxf(cos(slope), 0.001) - 1.0), CharacterBase.RADIUS)
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = _capsule.shape
	query.transform = Transform3D(Basis.IDENTITY,
		point + Vector3.UP * (CharacterBase.HEIGHT * 0.5 + lift + FIT_MARGIN))
	query.collision_mask = mask
	query.exclude = [_body.get_rid()]
	return _body.get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty()


## `ground` (a ray's report) if a capsule fits there, else the nearest ground on the rings
## around it where one does. Empty if there is none.
func _free_spot_near(ground: Dictionary) -> Dictionary:
	if _fits(ground["position"]):
		return ground
	var radius := RING_STEP
	while radius <= RING_MAX:
		for step in RING_POINTS:
			var offset := Vector3(radius, 0.0, 0.0).rotated(Vector3.UP, TAU * step / RING_POINTS)
			var hit := _ground_below(ground["position"] + offset)
			if not hit.is_empty() and _fits(hit["position"]):
				return hit
		radius += RING_STEP
	return {}


## Somewhere safe near `near`: the area's safe point (or a free spot beside it), or failing
## that the last floor he stood on.
func _safe_spot(near: Vector3) -> Dictionary:
	if is_instance_valid(_area) and _area.is_inside_tree():
		# The safe point can float a little above the surface; put it on the ground.
		var ground := _ground_below(_area.nearest_safe_point(near))
		if not ground.is_empty():
			var spot := _free_spot_near(ground)
			if not spot.is_empty():
				return spot
	return {"position": _last_floor, "normal": Vector3.UP}


# --- Poses ---

func _limp_pose_is_finite() -> bool:
	for bone in _bones:
		if not bone.global_transform.is_finite():
			return false
	return true


## World pose of every skeleton bone as it is shown right now.
func _shown_pose() -> Array[Transform3D]:
	if state == State.LIMP:
		return _limp_pose()
	if state == State.GETTING_UP and _blend.is_carrying():
		return _blend.world_poses()
	var poses: Array[Transform3D] = []
	poses.resize(_skeleton.get_bone_count())
	var skeleton_pose := _skeleton.global_transform
	for bone in poses.size():
		poses[bone] = skeleton_pose * _skeleton.get_bone_global_pose(bone)
	return poses


## World pose of every skeleton bone while limp: the physics bodies where there is one, and
## the animation's pose on its parent for the rest (hands, feet, neck).
func _limp_pose() -> Array[Transform3D]:
	var poses: Array[Transform3D] = []
	poses.resize(_skeleton.get_bone_count())
	var skeleton_pose := _skeleton.global_transform
	for bone in poses.size():
		var body := _body_of_bone[bone]
		if body != null:
			poses[bone] = body.global_transform * body.body_offset.affine_inverse()
			continue
		var parent := _skeleton.get_bone_parent(bone)
		poses[bone] = (poses[parent] if parent >= 0 else skeleton_pose) * _skeleton.get_bone_pose(bone)
	return poses


## How far the get-up has gone from the limp pose (0) to the animation (1).
func _blend_weight() -> float:
	return smoothstep(0.0, 1.0, _up_time / maxf(Tunables.f(&"ragdoll", &"get_up_time"), 0.001))


## A pose in skeleton space, in the rig's space instead (the rig's forward is -Z, its origin
## between the feet).
func _in_rig(pose: Transform3D) -> Transform3D:
	var rig := _body.rig
	return rig.global_transform.affine_inverse() * _skeleton.global_transform * pose


## Where the rig must stand and face for the `get_up` clip to start in the pose he is lying
## in: {"origin": world position, "yaw": radians}. Empty unless he is on his back, hips and
## chest both close to how the clip starts. `limp` is his pose in world space; the rig is
## showing `lay`, the clip's first frame.
func _clip_start(limp: Array[Transform3D]) -> Dictionary:
	var hips := _hips.get_bone_id()
	var lay_hips := _in_rig(_skeleton.get_bone_global_pose(hips))
	var yaw := _least_turn(lay_hips.basis, limp[hips].basis)
	var turn := Basis(Vector3.UP, yaw)
	var compared: Array[int] = [hips]
	var chest := _simulator.get_node_or_null(CHEST_BODY) as PhysicalBone3D
	if chest != null:
		compared.append(chest.get_bone_id())
	for bone in compared:
		var lay := turn * _in_rig(_skeleton.get_bone_global_pose(bone)).basis
		var off := (lay.inverse() * limp[bone].basis).get_rotation_quaternion().get_angle()
		if minf(off, TAU - off) > deg_to_rad(ON_BACK_MAX_DEG):
			return {}
	return {"origin": limp[hips].origin - turn * lay_hips.origin, "yaw": yaw}


## The turn about +Y, in radians, that brings `upright` (a basis in the rig's space) closest
## to `lying` (a world basis): the way to face that turns him least as he gets up.
func _least_turn(upright: Basis, lying: Basis) -> float:
	# The trace of turn * upright * lying^-1 is greatest where the two are closest.
	var m := upright * lying.inverse()
	var sine := m.x.z - m.z.x
	var cosine := m.x.x + m.z.z
	if is_zero_approx(sine) and is_zero_approx(cosine):
		return _body.facing_yaw
	return atan2(sine, cosine)
