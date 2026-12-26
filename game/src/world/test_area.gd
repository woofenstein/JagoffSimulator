class_name TestArea
extends Node3D
## The gray test area, built in code. Origin is the centre of the intersection,
## +X runs east along the cross street, -Z runs north up the hill.
##
## One flat ground plane at y = 0 lies under everything. The cross street and hill
## carry a CURB_H road skin on top of it, so potholes are gaps in that skin: road
## surface is at y = CURB_H, sidewalks at 2 * CURB_H, the straight and ramps at 0.

const LANE_W := 3.0
const PARK_W := 2.4
const SIDEWALK_W := 1.8
const CURB_H := 0.15
const CROSS_LEN := 150.0
const HILL_LEN := 120.0
const HILL_GRADE := 0.22
const TOP_LANDING := 20.0
const STRAIGHT_LEN := 2500.0
const STRAIGHT_LANES: Array[float] = [2.7, 3.0, 3.3, 3.6]
const RAMP_GRADES: Array[int] = [10, 15, 20, 25, 30, 35, 40]
const RAMP_LEN := 30.0
const RAMP_W := 8.0
const APRON := 60.0
const WALL_H := 3.0
const WALL_T := 1.0
## Whatever is lower than this has fallen out of the world.
const LOWEST_Y := -10.0

const STEPS_RISE := 6.0
const STEPS_W := 1.8
const STEPS_TREAD := 0.30
const STEPS_COUNT := 35                        # risers of 6.0 / 35 = 0.171 m
const STEPS_RUN := STEPS_COUNT * STEPS_TREAD
const STEPS_LANDING := 1.8
const STEPS_FOOT_Z := -21.7                    # puts the top beside the hill sidewalk at 6 m
const STEPS_FOOT_GAP := 0.8

const ROAD_HALF := LANE_W + PARK_W
const STREET_HALF := ROAD_HALF + SIDEWALK_W
const HILL_START_Z := -STREET_HALF
const STRAIGHT_X0 := -CROSS_LEN * 0.5
const STRAIGHT_Z := 40.0
const RAMP_X0 := 31.0
const RAMP_SPACING := 12.0
const RAMP_Z := -20.0

const HOUSE_SIZE := Vector3(5, 9, 10)
const HOUSE_COUNT := 10
const HOUSE_FIRST_Z := -15.0
const HOUSE_SPACING := 11.0

## x, z, width across, depth.
const CROSS_POTHOLES: Array[Vector4] = [
	Vector4(-45, 1.5, 0.9, 0.10), Vector4(-36, -1.5, 0.6, 0.08),
	Vector4(-28, 1.5, 1.2, 0.14), Vector4(30, -1.5, 1.0, 0.12),
]
## x, distance up the slope, width across, depth.
const HILL_POTHOLES: Array[Vector4] = [Vector4(1.5, 45, 1.0, 0.12), Vector4(-1.5, 85, 0.8, 0.09)]

const AGENT_RADIUS := 0.4
const NAV_CELL := 0.4
const NAV_CELL_H := 0.15
## Recast counts heights up from the bottom of the bake, so pin it: left to the geometry,
## the depth of the buried slope boxes would decide how high the navmesh floats.
const NAV_BOTTOM := -NAV_CELL_H * 7.0

# Curb chamfer sides.
const WEST := 1
const EAST := 2
const NORTH := 4
const SOUTH := 8

const GRAY_GROUND := Color(0.42, 0.42, 0.42)
const GRAY_ROAD := Color(0.2, 0.2, 0.2)
const GRAY_HOLE := Color(0.08, 0.08, 0.08)
const GRAY_WALK := Color(0.62, 0.62, 0.62)
const GRAY_BLOCK := Color(0.5, 0.5, 0.5)
const GRAY_DARK := Color(0.35, 0.35, 0.35)
const PAINT := Color(0.85, 0.85, 0.85)

## Baking the navmesh is the slow part and the layout never changes, so bake once per run.
static var _cached_navmesh: NavigationMesh

var nav_region: NavigationRegion3D
## Every loose prop, each built where it belongs.
var props: Array[LooseProp] = []

var _built := false
var _materials: Dictionary = {}
## Footprints of solid pieces, cut out of the navmesh: [Rect2 in x/z, bottom, height].
var _solids: Array[Array] = []

func build() -> void:
	if _built:
		return
	_built = true
	_build_ground_and_walls()
	_build_cross_street()
	_build_hill()
	_build_houses()
	_build_steps()
	_build_straight()
	_build_ramps()
	_build_props()
	_build_navmesh()

func spawn_point(spawn_name: StringName) -> Transform3D:
	var east := Basis(Vector3.UP, -PI / 2.0)
	var straight_lane_z := _lane_start_z() + STRAIGHT_LANES[0] + STRAIGHT_LANES[1] + STRAIGHT_LANES[2] * 0.5
	match spawn_name:
		&"player":
			return Transform3D(Basis.IDENTITY, Vector3(0, CURB_H, 0))
		&"car_hill":
			var at := Vector3(LANE_W + PARK_W * 0.5, _hill_y(-40.0), -40.0)
			return Transform3D(Basis(Vector3.RIGHT, atan(HILL_GRADE)), at)
		&"car_cross":
			return Transform3D(east, Vector3(-65, CURB_H, LANE_W * 0.5))
		&"car_straight":
			return Transform3D(east, Vector3(STRAIGHT_X0, 0, straight_lane_z))
		&"bike":
			return Transform3D(east, Vector3(-9, CURB_H * 2.0, -(ROAD_HALF + SIDEWALK_W * 0.5)))
		&"straight_start":
			return Transform3D(east, Vector3(STRAIGHT_X0, 0, STRAIGHT_Z))
	push_error("TestArea: unknown spawn point %s" % spawn_name)
	return Transform3D.IDENTITY

## Foot of a ramp on the ground; -Z of the result points up it.
func ramp_base(grade_pct: int) -> Transform3D:
	var i := RAMP_GRADES.find(grade_pct)
	if i < 0:
		push_error("TestArea: no %d%% ramp" % grade_pct)
		return Transform3D.IDENTITY
	return Transform3D(Basis.IDENTITY, Vector3(RAMP_X0 + RAMP_SPACING * i, 0, RAMP_Z))

## Two loops on the sidewalks; walkers go from the last point back to the first.
func pedestrian_routes() -> Array[PackedVector3Array]:
	var south: Array[Vector2] = []
	for i in 9:
		south.append(Vector2(-60.0 + 15.0 * i, 5.75))
	for i in 9:
		south.append(Vector2(60.0 - 15.0 * i, 6.85))
	var hill: Array[Vector2] = [
		Vector2(39, -5.9), Vector2(26, -5.9), Vector2(13, -5.9), Vector2(5.9, -5.9),
		Vector2(5.9, HILL_START_Z), Vector2(5.9, -20), Vector2(5.9, -33), Vector2(5.9, -46),
		Vector2(5.9, -60), Vector2(6.7, -60), Vector2(6.7, -46), Vector2(6.7, -33),
		Vector2(6.7, -20), Vector2(6.7, -6.7), Vector2(13, -6.7), Vector2(26, -6.7), Vector2(39, -6.7),
	]
	var routes: Array[PackedVector3Array] = []
	for loop: Array[Vector2] in [south, hill]:
		var route := PackedVector3Array()
		for p in loop:
			var road_y := _hill_y(p.y) if p.y < HILL_START_Z else CURB_H
			route.append(Vector3(p.x, road_y + CURB_H, p.y))
		routes.append(route)
	return routes

func nearest_safe_point(pos: Vector3) -> Vector3:
	return NavigationServer3D.map_get_closest_point(get_world_3d().navigation_map, pos)

## False for what is beyond the walls, on top of one, or below the world. Height does not count.
func contains(point: Vector3) -> bool:
	return point.is_finite() and point.y >= LOWEST_Y \
		and _ground_rect().has_point(Vector2(point.x, point.z))

## The ground between the walls, in x/z.
func _ground_rect() -> Rect2:
	return _rect(STRAIGHT_X0 - APRON, _hill_top_z() - TOP_LANDING - APRON,
		STRAIGHT_X0 + STRAIGHT_LEN + APRON, STRAIGHT_Z + (STRAIGHT_Z - _lane_start_z()) + APRON)

## Height of the hill road surface.
func _hill_y(z: float) -> float:
	return CURB_H + (HILL_START_Z - z) * HILL_GRADE

func _hill_top_z() -> float:
	return HILL_START_Z - HILL_LEN * cos(atan(HILL_GRADE))

func _lane_start_z() -> float:
	var width := 0.0
	for w in STRAIGHT_LANES:
		width += w
	return STRAIGHT_Z - width * 0.5

func _build_ground_and_walls() -> void:
	var ground := _ground_rect()
	var west := ground.position.x
	var east := ground.end.x
	var north := ground.position.y
	var south := ground.end.y
	_block(ground, -1.0, 0.0, GRAY_GROUND)
	for r: Rect2 in [
		_rect(west - WALL_T, north - WALL_T, west, south + WALL_T),
		_rect(east, north - WALL_T, east + WALL_T, south + WALL_T),
		_rect(west, north - WALL_T, east, north),
		_rect(west, south, east, south + WALL_T),
	]:
		_block(r, -1.0, WALL_H, GRAY_DARK)
		_solids.append([r, -1.0, WALL_H + 2.0])

func _build_cross_street() -> void:
	var half := CROSS_LEN * 0.5
	var end := half + CURB_H          # the road reaches past the sidewalk to carry its end chamfer
	# The sidewalks' outer edges stand 2 * CURB_H above the ground, so a band along each is
	# one wedge body with nothing overlapping it: edges of other bodies lying on the slope
	# stop a walking character.
	var band := CURB_H * 2.0
	var flat_x := half - band
	var flat_z := STREET_HALF - band
	var skin := Transform3D(Basis.IDENTITY, Vector3(0, CURB_H, 0))
	_road(skin, _rect(-end, -ROAD_HALF, end, ROAD_HALF), WEST | EAST, CROSS_POTHOLES)
	_slab(skin, _rect(-flat_x, ROAD_HALF, flat_x, flat_z), 0, GRAY_WALK)
	_slab(skin, _rect(-flat_x, -flat_z, -STREET_HALF, -ROAD_HALF), 0, GRAY_WALK)
	_slab(skin, _rect(-STREET_HALF, -STREET_HALF, STREET_HALF, -ROAD_HALF), 0, GRAY_WALK)
	_slab(skin, _rect(STREET_HALF, -flat_z, flat_x, -ROAD_HALF), 0, GRAY_WALK)

	var walk := Transform3D(Basis.IDENTITY, Vector3(0, CURB_H * 2.0, 0))
	_slab(walk, _rect(-flat_x, ROAD_HALF, flat_x, flat_z), NORTH, GRAY_WALK)
	_slab(walk, _rect(-flat_x, -flat_z, -STREET_HALF, -ROAD_HALF), SOUTH, GRAY_WALK)
	_slab(walk, _rect(-STREET_HALF, -STREET_HALF, -ROAD_HALF, -ROAD_HALF), EAST | SOUTH, GRAY_WALK)
	_slab(walk, _rect(ROAD_HALF, -STREET_HALF, STREET_HALF, -ROAD_HALF), WEST | SOUTH, GRAY_WALK)
	_slab(walk, _rect(STREET_HALF, -flat_z, flat_x, -ROAD_HALF), SOUTH, GRAY_WALK)

	_outer_ramp(Vector2(-half, STREET_HALF), Vector2(half, STREET_HALF), Vector2(0, 1))
	_outer_ramp(Vector2(-half, -STREET_HALF), Vector2(-STREET_HALF, -STREET_HALF), Vector2(0, -1))
	_outer_ramp(Vector2(STREET_HALF, -STREET_HALF), Vector2(half, -STREET_HALF), Vector2(0, -1))
	for side: float in [-1.0, 1.0]:
		_outer_ramp(Vector2(side * half, ROAD_HALF), Vector2(side * half, flat_z), Vector2(side, 0))
		_outer_ramp(Vector2(side * half, -flat_z), Vector2(side * half, -ROAD_HALF), Vector2(side, 0))
	for z: float in [-LANE_W, 0.0, LANE_W]:
		_paint(_rect(-half, z - 0.06, half, z + 0.06), CURB_H)
	_label("Street %d m" % CROSS_LEN, Vector3(-14.0, 3.0, -STREET_HALF), 0.02)

func _build_hill() -> void:
	var angle := atan(HILL_GRADE)
	var frame := Transform3D(Basis(Vector3.RIGHT, angle), Vector3(0, CURB_H, HILL_START_Z))
	_slope(frame.translated_local(Vector3(0, -CURB_H, 0)), STREET_HALF * 2.0, HILL_LEN, GRAY_BLOCK)
	var holes: Array[Vector4] = []
	for h in HILL_POTHOLES:
		holes.append(Vector4(h.x, -h.y, h.z, h.w))
	_hill_section(frame, -HILL_LEN, 0.0, holes)
	_label("Hill %d %%" % roundi(HILL_GRADE * 100.0), Vector3(-ROAD_HALF, 4.0, HILL_START_Z), 0.02)

	var top_y := CURB_H + HILL_LEN * sin(angle)
	var z1 := _hill_top_z()
	var z0 := z1 - TOP_LANDING
	_block(_rect(-STREET_HALF, z0, STREET_HALF, z1), 0.0, top_y - CURB_H, GRAY_BLOCK)
	_hill_section(Transform3D(Basis.IDENTITY, Vector3(0, top_y, 0)), z0, z1, [])
	# Cut the ground under the hill from where there is head room, about 1 m up.
	var toe_end := HILL_START_Z - 0.85 / HILL_GRADE
	_solids.append([_rect(-STREET_HALF, z0, STREET_HALF, toe_end), -0.5, 1.0])
	# Nearer the toe the mesh would lead over the hill's low sides: they are higher than anyone can
	# step up (0.11 m). A strip along each side, to half a cell before the toe, leaves the toe as the
	# only way on and off down there.
	for side: float in [-1.0, 1.0]:
		var inner := side * (STREET_HALF - NAV_CELL)
		var outer := side * (STREET_HALF + 2.0 * NAV_CELL)
		_solids.append([_rect(minf(inner, outer), toe_end, maxf(inner, outer),
			HILL_START_Z + NAV_CELL * 0.5), -0.5, 2.0])

## Road, sidewalks and paint for the hill or its top landing, in `frame` (road surface at y = 0).
func _hill_section(frame: Transform3D, z0: float, z1: float, holes: Array[Vector4]) -> void:
	_road(frame, _rect(-ROAD_HALF, z0, ROAD_HALF, z1), 0, holes)
	var walk := frame.translated_local(Vector3(0, CURB_H, 0))
	for side: float in [-1.0, 1.0]:
		var r := _rect(minf(side * ROAD_HALF, side * STREET_HALF), z0, maxf(side * ROAD_HALF, side * STREET_HALF), z1)
		_slab(frame, r, 0, GRAY_WALK)
		_slab(walk, r, WEST if side > 0.0 else EAST, GRAY_WALK)
	for x: float in [-LANE_W, 0.0, LANE_W]:
		var line := _box_mesh(Vector3(0.12, 0.01, z1 - z0), PAINT)
		line.transform = frame.translated_local(Vector3(x, 0.005, (z0 + z1) * 0.5))
		add_child(line)

func _build_houses() -> void:
	for i in HOUSE_COUNT:
		var z := HOUSE_FIRST_Z - HOUSE_SPACING * i
		var base := _hill_y(z)
		# West houses abut the hill; east ones leave room for the steps.
		for x: float in [-STREET_HALF - HOUSE_SIZE.x * 0.5, STREET_HALF + STEPS_W + HOUSE_SIZE.x * 0.5]:
			var r := _rect(x - HOUSE_SIZE.x * 0.5, z - HOUSE_SIZE.z * 0.5, x + HOUSE_SIZE.x * 0.5, z + HOUSE_SIZE.z * 0.5)
			_block(r, 0.0, base, GRAY_DARK)
			_block(r, base, base + HOUSE_SIZE.y, GRAY_BLOCK if i % 2 == 0 else GRAY_WALK)
			_solids.append([r, -0.5, base + HOUSE_SIZE.y + 1.0])

func _build_steps() -> void:
	var steps := Node3D.new()
	steps.name = "Steps"
	add_child(steps)
	var x0 := STREET_HALF
	var x1 := STREET_HALF + STEPS_W
	var x := (x0 + x1) * 0.5
	var top_z := STEPS_FOOT_Z - STEPS_RUN
	var end_z := top_z - STEPS_LANDING
	_label("Steps %d m" % STEPS_RISE, Vector3(x, 5.5, STEPS_FOOT_Z + STEPS_FOOT_GAP), 0.02)
	steps.set_meta("rise_m", STEPS_RISE)
	steps.set_meta("foot", Vector3(x, 0, STEPS_FOOT_Z + STEPS_FOOT_GAP))

	var points := PackedVector3Array()
	for px: float in [x0, x1]:
		points.append_array([Vector3(px, 0, STEPS_FOOT_Z), Vector3(px, STEPS_RISE, top_z), Vector3(px, 0, top_z)])
	_hull(points, Transform3D.IDENTITY, steps)
	var riser := STEPS_RISE / STEPS_COUNT
	for i in range(1, STEPS_COUNT):        # the landing is the last riser
		var height := riser * i
		var mesh := _box_mesh(Vector3(STEPS_W, height, STEPS_TREAD), GRAY_WALK)
		mesh.position = Vector3(x, height * 0.5, STEPS_FOOT_Z - STEPS_TREAD * (i + 0.5))
		steps.add_child(mesh)
	_block(_rect(x0, end_z, x1, top_z), 0.0, STEPS_RISE, GRAY_WALK, steps)
	# Railing, so someone running up stops on the landing.
	_block(_rect(x0, end_z, x1, end_z + 0.1), STEPS_RISE, STEPS_RISE + 1.0, GRAY_DARK, steps)
	_block(_rect(x1 - 0.1, end_z, x1, top_z), STEPS_RISE, STEPS_RISE + 1.0, GRAY_DARK, steps)
	var head_room_z := STEPS_FOOT_Z - STEPS_RUN / STEPS_RISE
	_solids.append([_rect(x0, end_z, x1, head_room_z), -0.5, 1.0])
	# Beside the steps runs the hill's sidewalk, and the mesh would join the two wherever it takes
	# the difference in height for a step, which is more than anyone can step up (0.11 m). A strip
	# between them, up to three treads below the landing, keeps them apart where the steps are lower.
	var level_z := top_z + 3.0 * STEPS_TREAD
	_solids.append([_rect(x0, level_z, x0 + NAV_CELL, STEPS_FOOT_Z), 0.0, STEPS_RISE + 1.0])
	# The same at the landing's north end, where the sidewalk has climbed past it and the railing
	# makes a corner with that edge. They stay joined in between, where route points 6 and 11 are.
	_solids.append([_rect(x0, end_z, x0 + NAV_CELL, end_z + 1.0), STEPS_RISE - 1.0, 3.0])

func _build_straight() -> void:
	var x1 := STRAIGHT_X0 + STRAIGHT_LEN
	var z := _lane_start_z()
	var end_z := 2.0 * STRAIGHT_Z - z
	_paint(_rect(STRAIGHT_X0, z, x1, end_z), -0.005, GRAY_ROAD)
	_paint(_rect(STRAIGHT_X0, z - 0.06, x1, z + 0.06), 0.005)
	for w in STRAIGHT_LANES:
		_label("%.1f m" % w, Vector3(STRAIGHT_X0 + 8.0, 2.0, z + w * 0.5))
		z += w
		_paint(_rect(STRAIGHT_X0, z - 0.06, x1, z + 0.06), 0.005)
	_label("Straight %d m" % STRAIGHT_LEN, Vector3(STRAIGHT_X0 + 8.0, 4.0, STRAIGHT_Z), 0.02)
	var post_z := _lane_start_z() - 1.0
	for i in int(STRAIGHT_LEN / 100.0) + 1:
		var x := STRAIGHT_X0 + 100.0 * i
		_block(_rect(x - 0.1, post_z - 0.1, x + 0.1, post_z + 0.1), 0.0, 1.5, PAINT)
		_label("%d m" % (100 * i), Vector3(x, 2.0, post_z))

func _build_ramps() -> void:
	for grade in RAMP_GRADES:
		var base := ramp_base(grade)
		var angle := atan(grade / 100.0)
		_slope(base * Transform3D(Basis(Vector3.RIGHT, angle)), RAMP_W, RAMP_LEN, GRAY_BLOCK)
		_label("%d %%" % grade, base.origin + Vector3(0, 1.5, 1.0), 0.03)
		# The slanted back face reaches rise * grade beyond the top edge.
		var back_z := RAMP_Z - RAMP_LEN * cos(angle) - RAMP_LEN * sin(angle) * grade / 100.0
		var head_room_z := RAMP_Z - 100.0 / grade
		var x := base.origin.x
		_solids.append([_rect(x - RAMP_W * 0.5, back_z, x + RAMP_W * 0.5, head_room_z), -0.5, 1.0])
		# Nearer the foot the mesh would lead over the sides: it climbs more than anyone can step
		# up (0.11 m). A strip along each side leaves the foot as the only way on and off.
		for side_x: float in [x - RAMP_W * 0.5, x + RAMP_W * 0.5]:
			_solids.append([_rect(side_x - NAV_CELL, head_room_z, side_x + NAV_CELL, RAMP_Z), -0.5, 1.0])

func _build_props() -> void:
	var park := LANE_W + PARK_W * 0.5
	for at: Vector2 in [
		Vector2(12, park), Vector2(19, park), Vector2(26, park), Vector2(58, park),
		Vector2(-15, -park), Vector2(-22, -park), Vector2(-52, -park), Vector2(36, -park),
	]:
		_prop(&"cone", at, CURB_H)
	for at: Vector2 in [Vector2(-30, -6.6), Vector2(-55, -6.6), Vector2(52, -6.6), Vector2(-68, 6.6)]:
		_prop(&"trash_can", at, CURB_H * 2.0)
	for at: Vector2 in [Vector2(-12, park), Vector2(-33, park), Vector2(33, park)]:
		_prop(&"chair", at, CURB_H)
	# To be knocked over and roll down the road: in the empty parking lane on the left going up,
	# not in line, so that one rolls past the other. The other lane has the car, the sidewalk
	# beyond it the walkers.
	for at: Vector2 in [Vector2(-3.6, -20), Vector2(-4.6, -28)]:
		_prop_on(&"trash_can", Transform3D(
			Basis(Vector3.RIGHT, atan(HILL_GRADE)), Vector3(at.x, _hill_y(at.y), at.y)))

func _prop(kind: StringName, at: Vector2, surface_y: float) -> void:
	_prop_on(kind, Transform3D(Basis.IDENTITY, Vector3(at.x, surface_y, at.y)))

## Stands it on `surface`: origin on the ground, Y the way the ground faces.
func _prop_on(kind: StringName, surface: Transform3D) -> void:
	var prop := LooseProp.make(kind)
	prop.transform = surface.translated_local(Vector3.UP * (prop.half_height + 0.005))
	add_child(prop, true)
	props.append(prop)

func _build_navmesh() -> void:
	var map := get_world_3d().navigation_map
	NavigationServer3D.map_set_cell_size(map, NAV_CELL)
	NavigationServer3D.map_set_cell_height(map, NAV_CELL_H)
	# Synchronous updates, so nearest_safe_point() works as soon as build() returns.
	NavigationServer3D.map_set_use_async_iterations(map, false)
	if _cached_navmesh == null:
		var mesh := NavigationMesh.new()
		mesh.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
		mesh.geometry_collision_mask = Layers.WORLD
		mesh.cell_size = NAV_CELL
		mesh.cell_height = NAV_CELL_H
		mesh.agent_max_climb = NAV_CELL_H * 2.0
		mesh.agent_radius = AGENT_RADIUS
		var source := NavigationMeshSourceGeometryData3D.new()
		NavigationServer3D.parse_source_geometry_data(mesh, source, self)
		for solid in _solids:
			var r: Rect2 = solid[0]
			var outline := PackedVector3Array([
				Vector3(r.position.x, 0, r.position.y), Vector3(r.end.x, 0, r.position.y),
				Vector3(r.end.x, 0, r.end.y), Vector3(r.position.x, 0, r.end.y),
			])
			source.add_projected_obstruction(outline, solid[1], solid[2], true)
		var bounds := source.get_bounds()
		mesh.filter_baking_aabb = AABB(
			Vector3(bounds.position.x, NAV_BOTTOM, bounds.position.z),
			Vector3(bounds.size.x, bounds.end.y - NAV_BOTTOM, bounds.size.z))
		NavigationServer3D.bake_from_source_geometry_data(mesh, source)
		_cached_navmesh = mesh
	nav_region = NavigationRegion3D.new()
	nav_region.navigation_mesh = _cached_navmesh
	add_child(nav_region)
	NavigationServer3D.region_set_use_async_iterations(nav_region.get_rid(), false)
	NavigationServer3D.map_force_update(map)

static func _rect(x0: float, z0: float, x1: float, z1: float) -> Rect2:
	return Rect2(x0, z0, x1 - x0, z1 - z0)

## Road skin with square potholes. `holes` are (x, z, across, depth) in `frame`,
## and no two may overlap in x. `chamfer` may only name WEST and EAST.
func _road(frame: Transform3D, rect: Rect2, chamfer: int, holes: Array[Vector4]) -> void:
	var sorted := holes.duplicate()
	sorted.sort_custom(func(a: Vector4, b: Vector4) -> bool: return a.x < b.x)
	var x := rect.position.x
	var west := chamfer & WEST
	for h: Vector4 in sorted:
		var half := h.z * 0.5
		_slab(frame, _rect(x, rect.position.y, h.x - half, rect.end.y), west, GRAY_ROAD)
		_slab(frame, _rect(h.x - half, rect.position.y, h.x + half, h.y - half), 0, GRAY_ROAD)
		_slab(frame, _rect(h.x - half, h.y + half, h.x + half, rect.end.y), 0, GRAY_ROAD)
		_pothole(frame, _rect(h.x - half, h.y - half, h.x + half, h.y + half), h.w)
		x = h.x + half
		west = 0
	_slab(frame, _rect(x, rect.position.y, rect.end.x, rect.end.y), west | (chamfer & EAST), GRAY_ROAD)

## A floor `depth` below the road and four 45-degree walls, so feet and wheels can climb out.
func _pothole(frame: Transform3D, r: Rect2, depth: float) -> void:
	var floor_size := Vector3(r.size.x, CURB_H - depth, r.size.y)
	var centre := r.get_center()
	_box(frame.translated_local(Vector3(centre.x, -(depth + CURB_H) * 0.5, centre.y)), floor_size, GRAY_HOLE)
	var corners: Array[Vector2] = [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]
	for i in 4:
		var a := corners[i]
		var b := corners[(i + 1) % 4]
		var inward := (b - a).normalized().orthogonal()
		if inward.dot(centre - a) < 0.0:
			inward = -inward
		var points := PackedVector3Array()
		for c: Vector2 in [a, b]:
			var low := c + inward * depth
			points.append_array([Vector3(c.x, 0, c.y), Vector3(c.x, -depth, c.y), Vector3(low.x, -depth, low.y)])
		_hull(points, frame, self)

## A CURB_H thick slab with its top at y = 0 of `frame`: a square-edged visual over
## collision chamfered at 45 degrees on the sides named in `chamfer`.
func _slab(frame: Transform3D, r: Rect2, chamfer: int, color: Color) -> void:
	var x0 := r.position.x
	var x1 := r.end.x
	var z0 := r.position.y
	var z1 := r.end.y
	var tx0 := x0 + (CURB_H if chamfer & WEST else 0.0)
	var tx1 := x1 - (CURB_H if chamfer & EAST else 0.0)
	var tz0 := z0 + (CURB_H if chamfer & NORTH else 0.0)
	var tz1 := z1 - (CURB_H if chamfer & SOUTH else 0.0)
	_hull(PackedVector3Array([
		Vector3(x0, -CURB_H, z0), Vector3(x1, -CURB_H, z0), Vector3(x1, -CURB_H, z1), Vector3(x0, -CURB_H, z1),
		Vector3(tx0, 0, tz0), Vector3(tx1, 0, tz0), Vector3(tx1, 0, tz1), Vector3(tx0, 0, tz1),
	]), frame, self)
	var mesh := _box_mesh(Vector3(r.size.x, CURB_H, r.size.y), color)
	mesh.transform = frame.translated_local(Vector3(r.get_center().x, -CURB_H * 0.5, r.get_center().y))
	add_child(mesh)

## The outer band of a sidewalk along the edge from `a` to `b`: a square-edged visual over a
## 45-degree wedge from the ground up to sidewalk height.
func _outer_ramp(a: Vector2, b: Vector2, outward: Vector2) -> void:
	var points := PackedVector3Array()
	for p: Vector2 in [a, b]:
		var toe := p + outward * CURB_H
		var crest := p - outward * CURB_H
		var back := p - outward * CURB_H * 2.0
		points.append_array([
			Vector3(toe.x, 0, toe.y), Vector3(crest.x, CURB_H * 2.0, crest.y),
			Vector3(back.x, CURB_H * 2.0, back.y), Vector3(back.x, 0, back.y),
		])
	_hull(points, Transform3D.IDENTITY, self)
	var r := Rect2(a, Vector2.ZERO).expand(b).expand(a - outward * CURB_H * 2.0)
	var mesh := _box_mesh(Vector3(r.size.x, CURB_H * 2.0, r.size.y), GRAY_WALK)
	mesh.position = Vector3(r.get_center().x, CURB_H, r.get_center().y)
	add_child(mesh)

## A rotated box whose top face starts at `frame` and runs `length` along its -Z.
## It is thick enough to reach below the ground everywhere, leaving no space under it.
func _slope(frame: Transform3D, width: float, length: float, color: Color) -> void:
	var up := -frame.basis.z
	var thickness := length * up.y / Vector2(up.x, up.z).length() + 1.0   # length * tan + 1
	_box(frame.translated_local(Vector3(0, -thickness * 0.5, -length * 0.5)), Vector3(width, thickness, length), color)

## An upright box over footprint `r` from `bottom` to `top`.
func _block(r: Rect2, bottom: float, top: float, color: Color, parent: Node3D = self) -> void:
	var centre := Vector3(r.get_center().x, (bottom + top) * 0.5, r.get_center().y)
	_box(Transform3D(Basis.IDENTITY, centre), Vector3(r.size.x, top - bottom, r.size.y), color, parent)

func _box(xform: Transform3D, size: Vector3, color: Color, parent: Node3D = self) -> void:
	var shape := BoxShape3D.new()
	shape.size = size
	_body(shape, xform, parent).add_child(_box_mesh(size, color))

func _hull(points: PackedVector3Array, xform: Transform3D, parent: Node3D) -> void:
	var shape := ConvexPolygonShape3D.new()
	shape.points = points
	_body(shape, xform, parent)

func _body(shape: Shape3D, xform: Transform3D, parent: Node3D) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.transform = xform
	body.collision_layer = Layers.WORLD
	body.collision_mask = 0
	var collision := CollisionShape3D.new()
	collision.shape = shape
	body.add_child(collision)
	parent.add_child(body)
	return body

## Flat paint on a level surface at height `y`.
func _paint(r: Rect2, y: float, color: Color = PAINT) -> void:
	var mesh := _box_mesh(Vector3(r.size.x, 0.01, r.size.y), color)
	mesh.position = Vector3(r.get_center().x, y + 0.005, r.get_center().y)
	add_child(mesh)

func _box_mesh(size: Vector3, color: Color) -> MeshInstance3D:
	if not _materials.has(color):
		var material := StandardMaterial3D.new()
		material.albedo_color = color
		_materials[color] = material
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = _materials[color]
	var node := MeshInstance3D.new()
	node.mesh = mesh
	return node

func _label(text: String, at: Vector3, pixel_size: float = 0.01) -> void:
	var label := Label3D.new()
	label.text = text
	label.position = at
	label.pixel_size = pixel_size
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	add_child(label)
