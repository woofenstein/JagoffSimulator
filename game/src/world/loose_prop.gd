class_name LooseProp
extends RigidBody3D
## A light object that can be knocked around: cone, trash can or parking chair.
## The origin is the centre of the collision shape, `half_height` above the base.

const MASSES: Dictionary = {&"cone": 1.5, &"trash_can": 9.0, &"chair": 4.0}

var kind: StringName
var half_height: float

## How it was moving when the last physics step began.
var _linear_before := Vector3.ZERO
var _angular_before := Vector3.ZERO

static func make(kind_name: StringName) -> LooseProp:
	assert(MASSES.has(kind_name), "unknown prop kind %s" % kind_name)
	var prop := LooseProp.new()
	prop.kind = kind_name
	prop.mass = MASSES[kind_name]
	prop.collision_layer = Layers.PROP
	prop.collision_mask = Layers.WORLD | Layers.CHARACTER | Layers.VEHICLE | Layers.PROP | Layers.RAGDOLL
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

## `impulse` in N.s, `at` in world coordinates.
func receive_hit(impulse: Vector3, at: Vector3, _source: Node) -> void:
	sleeping = false
	apply_impulse(impulse, at - global_position)

## The velocity that `point` of it (world coordinates) had when the last physics step began. A
## prop that struck something that does not give, such as a standing person, in that step has
## already lost its speed: this is what it struck with.
func velocity_before_step(point: Vector3) -> Vector3:
	return _linear_before + _angular_before.cross(point - global_position)

func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
	_linear_before = state.linear_velocity
	_angular_before = state.angular_velocity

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
