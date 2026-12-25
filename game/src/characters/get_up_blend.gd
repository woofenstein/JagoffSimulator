class_name GetUpBlend
extends SkeletonModifier3D
## Carries a skeleton from the pose a character lay in to whatever its animation is playing,
## so a get-up starts exactly where the ragdoll left him and ends exactly in the animation.
##
## `begin()` takes the limp pose, `advance()` moves the blend on once per physics tick, and the
## modifier lays the result over the animation each time the skeleton is drawn. On the way the
## whole body is raised by whatever keeps its joints out of the ground.

## While getting up, no joint that began or ends this close to the ground may dip below the
## lower of the two. The thickest part of the mannequin, so above it nothing is being pushed
## into the ground.
const LIMB_RADIUS := 0.12

## Each bone's pose relative to its parent when the get-up began. Empty when nothing is
## carried.
var _from: Array[Transform3D] = []
## How far above the ground each bone's origin was then.
var _from_clearance := PackedFloat32Array()
## This tick's poses, part-way from `_from` to the animation.
var _blended: Array[Transform3D] = []
## The ground he is getting up on.
var _ground_point := Vector3.ZERO
var _ground_normal := Vector3.UP


func _init() -> void:
	active = false


## True from `begin()` until `drop()`.
func is_carrying() -> bool:
	return not _from.is_empty()


## Starts from `limp`, the world pose of every bone as he lay. The skeleton must already be
## where he will stand, on the ground at `ground_point` with normal `ground_normal`.
func begin(limp: Array[Transform3D], ground_point: Vector3, ground_normal: Vector3) -> void:
	_ground_point = ground_point
	_ground_normal = ground_normal
	_from = _as_local_poses(limp)
	_from_clearance.resize(limp.size())
	for bone in limp.size():
		_from_clearance[bone] = _clearance(limp[bone].origin)
	_blended = _from.duplicate()
	active = true


## Lets go: the skeleton shows its animation alone.
func drop() -> void:
	active = false
	_from = []


## Sets this tick's poses: every bone `weight` of the way from the limp pose (0) to this
## tick's animation (1), the whole body then raised by whatever keeps its joints out of the
## ground. A joint that lay on the ground or ends on it may not go lower than the lower of
## those two heights, so nothing is raised at the first moment or the last, and there is no
## jump at either end.
func advance(weight: float) -> void:
	var skeleton := get_skeleton()
	var skeleton_pose := skeleton.global_transform
	var world: Array[Transform3D] = []
	world.resize(_from.size())
	var lift := 0.0
	for bone in _from.size():
		_blended[bone] = _from[bone].interpolate_with(skeleton.get_bone_pose(bone), weight)
		var parent := skeleton.get_bone_parent(bone)
		world[bone] = (world[parent] if parent >= 0 else skeleton_pose) * _blended[bone]
		var ends_at := _clearance((skeleton_pose * skeleton.get_bone_global_pose(bone)).origin)
		var least := minf(minf(_from_clearance[bone], ends_at), LIMB_RADIUS)
		lift = maxf(lift, least - _clearance(world[bone].origin))
	if lift <= 0.0:
		return
	var raise := skeleton_pose.basis.inverse() * (_ground_normal * lift)
	for bone in _from.size():
		if skeleton.get_bone_parent(bone) < 0:
			_blended[bone].origin += raise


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


## Height of a world point above the ground he is getting up on.
func _clearance(point: Vector3) -> float:
	return (point - _ground_point).dot(_ground_normal)
