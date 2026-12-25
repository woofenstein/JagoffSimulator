class_name GetUpBlend
extends SkeletonModifier3D
## Carries a skeleton from the pose a character lay in to whatever its animation is playing,
## so a get-up starts exactly where the ragdoll left him and ends exactly in the animation.
##
## `begin()` takes the limp pose, `advance()` moves the blend on once per physics tick, and the
## modifier lays the result over the animation each time the skeleton is drawn. On the way the
## whole body is raised by whatever keeps its joints out of the ground.
##
## Each joint is held over the ground under itself, not over one plane, so a body lying across
## a kerb does not drag its legs through the sidewalk. The ground under a joint is followed
## gradually, so the body is never moved by a step's height in one tick.
##
## Not every bone lay where he lay. The skeleton's root has no physics body: it stayed with
## the rig, where he was knocked down, perhaps 20 m off. It is brought across during the
## get-up like any bone, but his body must not ride on it (it would be swung metres out and
## back on the way): the first of his own bones on each branch is blended in the skeleton's
## space instead of on its parent.

## While getting up, no joint that began or ends this close to the ground may dip below the
## lower of the two. The thickest part of the mannequin, so above it nothing is being pushed
## into the ground.
const LIMB_RADIUS := 0.12
## The highest step a low joint is carried over, and how far above and below a joint its
## ground is looked for. Two limbs thick: more than a kerb. Anything taller is a wall.
const STEP_UP := 2.0 * LIMB_RADIUS
## The ground a joint is held over is followed gradually: a step of `STEP_UP` is taken up over
## this share of the whole get-up.
const STEP_SHARE := 0.08
## Two rotations whose quaternions' dot product is beyond this are taken as the same.
const NEARLY_SAME := 0.9999

## Each bone's pose relative to its parent when the get-up began. Empty when nothing is
## carried.
var _from: Array[Transform3D] = []
## True for each bone that is part of him: it lay where the ragdoll put it.
var _his: Array[bool] = []
## True for each bone of his whose parent is not: blended from `_from_in_skeleton`.
var _leads: Array[bool] = []
## Each bone's pose in the skeleton's space when the get-up began.
var _from_in_skeleton: Array[Transform3D] = []
## How far above the ground under it each bone's origin was then.
var _from_clearance := PackedFloat32Array()
## The height of the ground each joint is held over, following the real ground under it
## gradually. NAN while there is no ground within `STEP_UP` of the joint.
var _floor := PackedFloat32Array()
## The highest ground found under him when the get-up began.
var _top := 0.0
## How far the whole body was raised on the last tick.
var _lift := 0.0
## The rotation each bone was turning towards on the last tick. Empty until the first tick.
## A rotation can be reached two ways round; this keeps each bone to the way it set out.
var _toward: Array[Quaternion] = []
## This tick's poses, part-way from `_from` to the animation.
var _blended: Array[Transform3D] = []
## The ground he will stand on.
var _ground_point := Vector3.ZERO
var _ground_normal := Vector3.UP


func _init() -> void:
	active = false


## True from `begin()` until `drop()`.
func is_carrying() -> bool:
	return not _from.is_empty()


## Starts from `limp`, the world pose of every bone as he lay. The skeleton must already be
## where he will stand, on the ground at `ground_point` with normal `ground_normal`. `his`
## says, bone by bone, which the ragdoll carried (those with a physics body and everything
## hanging from them); empty for all of them.
func begin(limp: Array[Transform3D], ground_point: Vector3, ground_normal: Vector3,
		his: Array[bool] = []) -> void:
	var skeleton := get_skeleton()
	_ground_point = ground_point
	_ground_normal = ground_normal
	_from = _as_local_poses(limp)
	_his.resize(limp.size())
	_leads.resize(limp.size())
	_from_in_skeleton.resize(limp.size())
	var into_skeleton := skeleton.global_transform.affine_inverse()
	for bone in limp.size():
		var parent := skeleton.get_bone_parent(bone)
		_his[bone] = his.is_empty() or his[bone]
		_leads[bone] = not his.is_empty() and his[bone] and (parent < 0 or not his[parent])
		_from_in_skeleton[bone] = into_skeleton * limp[bone]
	_from_clearance.resize(limp.size())
	_floor.resize(limp.size())
	_top = ground_point.y
	_lift = 0.0
	var space := skeleton.get_world_3d().direct_space_state
	for bone in limp.size():
		var at := limp[bone].origin
		var ground := _ground_under(space, at, 0.0)
		_floor[bone] = ground
		if is_nan(ground):
			_from_clearance[bone] = STEP_UP    # well clear of any ground
		else:
			_from_clearance[bone] = at.y - ground
			if _his[bone]:
				_top = maxf(_top, ground)
	_blended = _from.duplicate()
	_toward = []
	active = true


## Lets go: the skeleton shows its animation alone.
func drop() -> void:
	active = false
	_from = []


## Sets this tick's poses: every bone `weight` of the way from the limp pose (0) to this
## tick's animation (1), the whole body then raised by whatever keeps its joints out of the
## ground. A joint that lay on the ground or ends on it may not go lower over the ground under
## it than the lower of those two heights, so nothing is raised at the first moment or the
## last, and there is no jump at either end.
##
## `whole` is the length of the get-up in seconds and `time_left` what is left of it.
func advance(weight: float, whole: float, time_left: float, delta: float) -> void:
	var skeleton := get_skeleton()
	var skeleton_pose := skeleton.global_transform
	var space := skeleton.get_world_3d().direct_space_state
	# How fast (m/s) the ground a joint is held over may rise or fall, and how far in a tick.
	var follow_speed := STEP_UP / (STEP_SHARE * whole)
	var follow_step := follow_speed * delta
	var world: Array[Transform3D] = []
	world.resize(_from.size())
	# Poses are worked out before the body is raised, and a joint the blend takes deep under
	# a sidewalk would look for its ground from inside it. Look from where the joint was
	# shown: raised as on the last tick.
	var raised := _lift
	var lift := 0.0
	var setting_out := _toward.is_empty()
	if setting_out:
		_toward.resize(_from.size())
	for bone in _from.size():
		var parent := skeleton.get_bone_parent(bone)
		var on := world[parent] if parent >= 0 else skeleton_pose
		if _leads[bone]:
			var in_skeleton := _part_way(bone, _from_in_skeleton[bone],
				skeleton.get_bone_global_pose(bone), weight, setting_out)
			_blended[bone] = on.affine_inverse() * skeleton_pose * in_skeleton
		else:
			_blended[bone] = _part_way(bone, _from[bone], skeleton.get_bone_pose(bone), weight, setting_out)
		world[bone] = on * _blended[bone]
		if not _his[bone]:
			continue    # on its way over from where he was knocked down: no part of him
		var at := world[bone].origin
		if at.y - STEP_UP > _top + STEP_UP:
			_floor[bone] = NAN    # above anything he could be lying across: nothing to look for
			continue
		var ground := _ground_under(space, at, raised)
		if is_nan(ground):
			_floor[bone] = NAN
			continue
		if is_nan(_floor[bone]):
			# Ground has come within reach. Start from where it asks nothing of the joint.
			_floor[bone] = minf(ground, at.y + raised - LIMB_RADIUS)
		_floor[bone] = move_toward(_floor[bone], ground, follow_step)
		# Where the animation has this joint, which is where it will be when the blend ends,
		# and how high that is over the ground there. Only looked up if it could be low.
		var ends := (skeleton_pose * skeleton.get_bone_global_pose(bone)).origin
		var ends_at := _clearance(ends)
		if ends_at < LIMB_RADIUS + STEP_UP:
			var ends_on := _ground_under(space, ends, 0.0)
			if not is_nan(ends_on):
				ends_at = ends.y - ends_on
		var least := minf(minf(_from_clearance[bone], ends_at), LIMB_RADIUS)
		lift = maxf(lift, _floor[bone] + least - at.y)
	# Whatever the ground did in the last moments, he is back in the animation when it ends.
	lift = maxf(minf(lift, follow_speed * time_left), 0.0)
	_lift = lift
	if lift <= 0.0:
		return
	var raise := skeleton_pose.basis.inverse() * (Vector3.UP * lift)
	for bone in _from.size():
		if skeleton.get_bone_parent(bone) < 0:
			_blended[bone].origin += raise


## A bone's pose `weight` of the way from `from`, how it lay, to `target`.
##
## The turn sets out the shorter way round and then keeps to that way. The animation it turns
## towards is moving, and for a bone that lay about half a turn from it the shorter way can
## change sides from one tick to the next: taken afresh each tick, the bone and everything
## hanging from it would jump across.
func _part_way(bone: int, from: Transform3D, target: Transform3D, weight: float,
		setting_out: bool) -> Transform3D:
	var start := from.basis.get_rotation_quaternion()
	var to := target.basis.get_rotation_quaternion()
	if to.dot(start if setting_out else _toward[bone]) < 0.0:
		to = -to
	_toward[bone] = to
	# `slerpni` goes the way it is given, but gives up when the two are almost the same.
	var turn := start.slerpni(to, weight) if absf(start.dot(to)) < NEARLY_SAME else start.slerp(to, weight)
	var size := from.basis.get_scale().lerp(target.basis.get_scale(), weight)
	return Transform3D(Basis(turn) * Basis.from_scale(size), from.origin.lerp(target.origin, weight))


## A bone's pose as it is shown, in skeleton space.
func bone_pose_in_skeleton(bone: int) -> Transform3D:
	var skeleton := get_skeleton()
	var pose := _blended[bone]
	while skeleton.get_bone_parent(bone) >= 0:
		bone = skeleton.get_bone_parent(bone)
		pose = _blended[bone] * pose
	return pose


## World pose of every bone as it is shown.
func world_poses() -> Array[Transform3D]:
	var skeleton := get_skeleton()
	var poses: Array[Transform3D] = []
	poses.resize(_blended.size())
	var skeleton_pose := skeleton.global_transform
	for bone in poses.size():
		var parent := skeleton.get_bone_parent(bone)
		poses[bone] = (poses[parent] if parent >= 0 else skeleton_pose) * _blended[bone]
	return poses


func _process_modification_with_delta(_delta: float) -> void:
	var skeleton := get_skeleton()
	for bone in _blended.size():
		skeleton.set_bone_pose(bone, _blended[bone])


## Turns world poses into poses relative to each bone's parent, on the skeleton where it is now.
func _as_local_poses(world: Array[Transform3D]) -> Array[Transform3D]:
	var skeleton := get_skeleton()
	var locals: Array[Transform3D] = []
	locals.resize(world.size())
	var skeleton_pose := skeleton.global_transform
	for bone in world.size():
		var parent := skeleton.get_bone_parent(bone)
		locals[bone] = (world[parent] if parent >= 0 else skeleton_pose).affine_inverse() * world[bone]
	return locals


## Height of a world point above the ground he will stand on, taken as a plane.
func _clearance(point: Vector3) -> float:
	return (point - _ground_point).dot(_ground_normal)


## Height of the WORLD surface under `at`, looked for from `STEP_UP` above it, and above
## `raised` more than that, to `STEP_UP` below. NAN if there is none: the ground is further
## down, or `at` is deep inside something.
func _ground_under(space: PhysicsDirectSpaceState3D, at: Vector3, raised: float) -> float:
	var ray := PhysicsRayQueryParameters3D.create(
		at + Vector3.UP * (raised + STEP_UP), at + Vector3.DOWN * STEP_UP, Layers.WORLD)
	var hit := space.intersect_ray(ray)
	if hit.is_empty():
		return NAN
	var point: Vector3 = hit["position"]
	return point.y
