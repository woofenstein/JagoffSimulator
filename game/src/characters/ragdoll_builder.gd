class_name RagdollBuilder
extends RefCounted
## Builds the physics bodies a limp character is made of, from `ragdoll_profile.json`: one
## `PhysicalBone3D` per profile body under a `PhysicalBoneSimulator3D` on the rig's skeleton.
##
## The bodies are built on `LAYER` with `MASK`, and a simulator that is not simulating still
## leaves them in the world as kinematic bodies that follow the animation. Whoever owns the
## ragdoll must call `set_colliding(simulator, false)` whenever it is not simulating, or a
## walking character shoves props with a second, unseen body. `Knockdown` does.

const PROFILE_PATH := "res://data/ragdoll_profile.json"
const SIMULATOR_NAME := "Ragdoll"

const JOINT_TYPES: Dictionary = {
	"none": PhysicalBone3D.JOINT_TYPE_NONE,
	"cone": PhysicalBone3D.JOINT_TYPE_CONE,
	"hinge": PhysicalBone3D.JOINT_TYPE_HINGE,
}

## The joint's frame in bone space. Its X, the axis a cone joint twists about, runs along the
## bone. Its Z, the axis a hinge turns about, is the bone's own X: on this skeleton that is the
## axis knees and elbows bend about, and bending is a positive turn on both sides of the body.
const JOINT_BASIS := Basis(Vector3(0, 1, 0), Vector3(0, 0, 1), Vector3(1, 0, 0))

## How far each cone joint may lean from the skeleton's rest pose and twist about its own
## bone, in degrees: [swing, twist]. Facts about the mannequin's build, like its capsule sizes.
const CONE_LIMITS: Dictionary = {
	"spine": [25.0, 20.0],
	"chest": [25.0, 20.0],
	"head": [40.0, 50.0],
	"upper_arm_l": [90.0, 60.0],
	"upper_arm_r": [90.0, 60.0],
	"thigh_l": [75.0, 25.0],
	"thigh_r": [75.0, 25.0],
}
const CONE_LIMIT_DEFAULT: Array = [45.0, 30.0]
## How far a knee or elbow bends, in degrees from straight: [least, most].
const HINGE_LIMITS: Array = [-140.0, 5.0]

const FRACTION_META := &"mass_fraction"

## Where a limp body is, and what it runs into.
const LAYER := Layers.RAGDOLL
const MASK := Layers.WORLD | Layers.VEHICLE | Layers.PROP | Layers.RAGDOLL


## Adds the simulator and its bodies to the rig's skeleton. The rig must be in the tree.
static func build(rig: CharacterRig, total_mass: float) -> PhysicalBoneSimulator3D:
	var skeleton := rig.skeleton
	var simulator := PhysicalBoneSimulator3D.new()
	simulator.name = SIMULATOR_NAME
	skeleton.add_child(simulator)

	var profile: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(PROFILE_PATH))
	var by_name: Dictionary = {}
	for spec: Dictionary in profile["bodies"]:
		var length: float = spec["length"]
		var capsule := CapsuleShape3D.new()
		capsule.radius = spec["radius"]
		capsule.height = length
		var shape := CollisionShape3D.new()
		shape.shape = capsule
		var bone := PhysicalBone3D.new()
		bone.name = spec["name"]
		bone.bone_name = spec["bone"]
		bone.set_meta(FRACTION_META, spec["mass_fraction"])
		bone.collision_layer = LAYER
		bone.collision_mask = MASK
		bone.add_child(shape)
		simulator.add_child(bone)
		# The capsule runs along the bone's +Y from the bone's origin, where the joint sits.
		bone.body_offset = Transform3D(Basis.IDENTITY, Vector3(0.0, length * 0.5, 0.0))
		bone.joint_offset = Transform3D(JOINT_BASIS, Vector3(0.0, -length * 0.5, 0.0))
		by_name[spec["name"]] = bone
	set_total_mass(simulator, total_mass)

	# A joint measures its limits from the pose its two bodies are in when it is made, so make
	# them all in the rest pose, whatever the animation is showing at the moment.
	for bone: PhysicalBone3D in by_name.values():
		bone.global_transform = skeleton.global_transform \
			* skeleton.get_bone_global_rest(bone.get_bone_id()) * bone.body_offset
	for spec: Dictionary in profile["bodies"]:
		var bone: PhysicalBone3D = by_name[spec["name"]]
		if spec["parent"] == "":
			continue
		var parent: PhysicalBone3D = by_name[spec["parent"]]
		# Jointed capsules overlap at the joint; left to collide they push each other apart.
		bone.add_collision_exception_with(parent)
		parent.add_collision_exception_with(bone)
		bone.joint_type = JOINT_TYPES[spec["joint"]]
		match spec["joint"]:
			"cone":
				var limits: Array = CONE_LIMITS.get(spec["name"], CONE_LIMIT_DEFAULT)
				bone.set(&"joint_constraints/swing_span", limits[0])
				bone.set(&"joint_constraints/twist_span", limits[1])
			"hinge":
				bone.set(&"joint_constraints/angular_limit_enabled", true)
				bone.set(&"joint_constraints/angular_limit_lower", HINGE_LIMITS[0])
				bone.set(&"joint_constraints/angular_limit_upper", HINGE_LIMITS[1])
	return simulator


## The simulator's bodies, in profile order (parents before children).
static func bones(simulator: PhysicalBoneSimulator3D) -> Array[PhysicalBone3D]:
	var found: Array[PhysicalBone3D] = []
	for child in simulator.get_children():
		if child is PhysicalBone3D:
			found.append(child)
	return found


## Shares `total_mass` among the bodies by the profile's fractions.
static func set_total_mass(simulator: PhysicalBoneSimulator3D, total_mass: float) -> void:
	for bone in bones(simulator):
		bone.mass = total_mass * float(bone.get_meta(FRACTION_META))


## Puts the bodies on their layer (`on`) or takes them off every layer. Set on the nodes
## themselves, so it holds when the character leaves the tree and comes back.
static func set_colliding(simulator: PhysicalBoneSimulator3D, on: bool) -> void:
	for bone in bones(simulator):
		bone.collision_layer = LAYER if on else 0
		bone.collision_mask = MASK if on else 0
