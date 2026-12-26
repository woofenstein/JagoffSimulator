class_name Pedestrian
extends CharacterBase
## Someone out for a walk. Goes round and round `route`, and when he is hit either yells, backs
## away or shoves back, then walks on from the nearest point of it.

enum Reaction { YELL, BACK_AWAY, SHOVE_BACK }
enum Mode { ROUTE, YELLING, BACKING_AWAY, SHOVING_BACK }

const BARKS_PATH := "res://data/barks.json"
## Shown if the file of lines cannot be used.
const PLAIN_BARK := "Hey!"
## Metres above his feet of the bottom line of a bark: just clear of his head.
const BARK_HEIGHT := HEIGHT + 0.2
## He has reached a point once he stands over it.
const ARRIVED := RADIUS
## How far ahead he looks for something in his way, and for the ground to go on where no path
## has seen to that.
const LOOK_AHEAD := RADIUS * 2.0
## How close, over the ground, he goes to a corner of his path before he turns. The mesh keeps
## only a little further from walls than he is wide, so cutting one would run him into it.
const CORNER := RADIUS * 0.25
## What he walks round. The navigation mesh sees to the rest.
const OBSTACLES := Layers.CHARACTER | Layers.PROP | Layers.VEHICLE
## He goes left round something only if that is clearly shorter: it is this far off square to
## him (the sine of the angle). Otherwise two who meet head-on would each pick a side by chance
## and could go on stepping the same way.
const KEEP_RIGHT := 0.1

var mode: Mode = Mode.ROUTE
## The points he walks to in turn, going on to the first after the last.
var route: PackedVector3Array
## The point he is heading for.
var route_index: int = 0
## Source of every random choice of his. Seed it to repeat them.
var rng := RandomNumberGenerator.new()
## A `Reaction` to have every time, or -1 to leave it to chance.
var forced_reaction: int = -1
var bark_label: Label3D

## The lines of `BARKS_PATH`, read once.
static var _barks: PackedStringArray

var _agent: NavigationAgent3D
## The path was made for somewhere he no longer is.
var _is_path_stale := false
## The corner of the path he is walking to.
var _corner := 0
## Whoever he is reacting to. May have been freed, or have left the scene: `_has_offender()`.
var _offender: Node3D
## The source of the hit he is being given, for as long as that takes.
var _hit_by: Node3D
var _bark_time := 0.0
## Seconds he has been free to act since he began to react.
var _react_time := 0.0
## Where he began to back away, and which way. No direction until he has begun.
var _back_from := Vector3.ZERO
var _back_dir := Vector3.ZERO
var _has_shoved := false
## What he is walking round, and which side of it: 1 to its right, -1 to its left.
var _passing := RID()
var _side := 1.0
## Something was in his way when he last looked.
var _is_blocked := false
var _way_query := PhysicsShapeQueryParameters3D.new()


func _init() -> void:
	super()
	rng.randomize()
	bark_label = Label3D.new()
	bark_label.name = "Bark"
	bark_label.position.y = BARK_HEIGHT
	bark_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	bark_label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	bark_label.font_size = 48
	bark_label.outline_size = 16
	bark_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	bark_label.width = 450.0
	bark_label.visible = false
	add_child(bark_label)
	_agent = NavigationAgent3D.new()
	_agent.name = "NavigationAgent"
	_agent.path_changed.connect(_on_path_changed)
	add_child(_agent)
	_way_query.shape = (get_node(^"Capsule") as CollisionShape3D).shape
	_way_query.collision_mask = OBSTACLES
	staggered.connect(_on_staggered)
	knockdown.went_limp.connect(_on_went_limp)
	knockdown.got_up.connect(_on_got_up)


func receive_hit(impulse: Vector3, at: Vector3, source: Node) -> void:
	_hit_by = source as Node3D
	super(impulse, at, source)
	_hit_by = null


## A prop that someone sent into him is that someone's doing: he reacts to whoever struck it,
## and to the prop itself only if nobody did.
func receive_impact(rel_velocity: Vector3, at: Vector3, source: Node) -> void:
	_hit_by = source as Node3D
	var prop := source as LooseProp
	if prop != null and is_instance_valid(prop.sent_by):
		_hit_by = prop.sent_by
	super(rel_velocity, at, source)
	_hit_by = null


## Yells at `offender`, backs away from him or shoves him back. With nobody to do that to (null,
## himself, or for a shove something that is not a person within `npc.shove_back_range`) he just
## yells. Does nothing while he is down: he reacts when he has got up.
func react_to(offender: Node3D) -> void:
	if knockdown.state != Knockdown.State.STANDING:
		return
	_offender = offender if offender != self else null
	_react_time = 0.0
	_back_dir = Vector3.ZERO
	_has_shoved = false
	_is_path_stale = true
	bark_label.visible = false
	var reaction := forced_reaction
	if reaction < 0:
		reaction = ReactionPicker.pick(rng, Tunables.f(&"npc", &"react_yell_weight"),
			Tunables.f(&"npc", &"react_back_away_weight"),
			Tunables.f(&"npc", &"react_shove_back_weight"))
	if reaction == Reaction.SHOVE_BACK and _can_shove_offender():
		mode = Mode.SHOVING_BACK
		return
	_yell()
	if reaction == Reaction.BACK_AWAY and _has_offender():
		mode = Mode.BACKING_AWAY


## Back to his walk, with nobody to be angry at any more.
func put_back(at: Transform3D) -> void:
	super(at)    # he may get up in this, and would react to whoever floored him
	_offender = null
	bark_label.visible = false
	_resume()


# --- Being hit

func _on_staggered() -> void:
	react_to(_hit_by)


## Whatever he was doing is over. He blames whoever floored him, whatever else touches him
## while he lies there.
func _on_went_limp() -> void:
	_offender = _hit_by
	mode = Mode.ROUTE
	bark_label.visible = false


func _on_got_up() -> void:
	react_to(_offender if _has_offender() else null)


# --- What to do this tick

func _decide(delta: float) -> void:
	_wish_dir = Vector3.ZERO
	_wish_speed = 0.0
	_turn_rate = Tunables.f(&"player", &"walk_turn_rate")
	if bark_label.visible:
		_bark_time += delta
		bark_label.visible = _bark_time < Tunables.f(&"npc", &"bark_time")
	if not is_controllable():
		return
	_react_time += delta
	match mode:
		Mode.ROUTE:
			_follow_route()
		Mode.YELLING:
			_face_offender()
			if not bark_label.visible:
				_resume()
		Mode.BACKING_AWAY:
			_back_away()
		Mode.SHOVING_BACK:
			_shove_back()


func _follow_route() -> void:
	if route.is_empty():
		return
	route_index = posmod(route_index, route.size())
	_walk_to(route[route_index])
	var end := _path_end(route[route_index])
	if _flat_to(end).length() < ARRIVED or (_is_blocked and _is_taken(end)):
		route_index = (route_index + 1) % route.size()
		_passing = RID()    # next time he picks a side afresh


## Back to the walk, from the nearest point of it.
func _resume() -> void:
	mode = Mode.ROUTE
	_is_path_stale = true
	var nearest := INF
	for i in route.size():
		var distance := global_position.distance_squared_to(route[i])
		if distance < nearest:
			nearest = distance
			route_index = i


func _yell() -> void:
	mode = Mode.YELLING
	if _barks.is_empty():
		_barks = _read_barks()
	bark_label.text = _barks[rng.randi_range(0, _barks.size() - 1)]
	bark_label.visible = true
	_bark_time = 0.0


## Straight away from where the offender was when he set off, as far as there is ground to walk
## on. With nowhere left to go he turns round and has the rest of his say.
func _back_away() -> void:
	if _back_dir.is_zero_approx():
		if _has_offender():
			_back_dir = -_flat_to(_offender.global_position).normalized()
		if _back_dir.is_zero_approx():    # gone, or in the very same place
			_back_dir = Vector3.BACK.rotated(Vector3.UP, facing_yaw)
		_back_from = global_position
	var distance := Tunables.f(&"npc", &"back_away_distance")
	if -_flat_to(_back_from).dot(_back_dir) >= distance:
		_resume()
	elif _is_out_of_patience(distance) or not _is_walkable(global_position + _back_dir * LOOK_AHEAD):
		mode = Mode.YELLING
	else:
		_wish_dir = _round_obstacles(_back_dir, LOOK_AHEAD)
		_wish_speed = Tunables.f(&"npc", &"walk_speed")


## Up to the offender, face him, one shove, and that settles it. If he cannot be got at any
## more he is yelled at instead.
func _shove_back() -> void:
	if _has_shoved:
		_face_offender()
		if attacker.phase == Attacker.Phase.IDLE:
			_resume()
		return
	if not _has_offender():
		_resume()
		return
	if not _can_shove_offender() or _is_out_of_patience(Tunables.f(&"npc", &"shove_back_range")):
		_yell()
		return
	var who := _offender as CharacterBase
	# The slider goes nearer than two people can stand, so touching him is near enough.
	if global_position.distance_to(who.global_position) > Tunables.f(&"npc", &"shove_back_approach") \
			and _capsule_gap(who) > PART_CLEAR:
		_walk_to(who.global_position, ARRIVED, who)
		return
	_face_offender()
	# He goes on turning during the wind-up, so in the arc now is well inside it on the hit.
	var off := absf(angle_difference(facing_yaw, atan2(-_wish_dir.x, -_wish_dir.z)))
	if _wish_dir.is_zero_approx() or rad_to_deg(off) <= Tunables.f(&"shove", &"arc") * 0.5:
		attacker.impulse_scale = Tunables.f(&"npc", &"shove_back_scale")
		_has_shoved = attacker.start(&"shove")


# --- The offender

func _has_offender() -> bool:
	return is_instance_valid(_offender) and _offender.is_inside_tree()


## True if he is a person on his feet and not too far away.
func _can_shove_offender() -> bool:
	if not _has_offender() or not _offender is CharacterBase:
		return false
	if _offender is Player and (_offender as Player).vehicle != null:
		return false
	return (_offender as CharacterBase).knockdown.state == Knockdown.State.STANDING \
		and global_position.distance_to(_offender.global_position) \
			<= Tunables.f(&"npc", &"shove_back_range")


## Turns to him on the spot: a direction without a speed.
func _face_offender() -> void:
	if _has_offender():
		_wish_dir = _flat_to(_offender.global_position).normalized()


## True once he has spent `npc.patience` times as long on it as `distance` takes at walking speed.
func _is_out_of_patience(distance: float) -> bool:
	return _react_time > Tunables.f(&"npc", &"patience") * distance / Tunables.f(&"npc", &"walk_speed")


# --- Getting about

## One tick of walking to `target` along the navigation mesh, or straight at it if there is
## none. A new path is looked for once `target` is more than `slack` from where the last one went.
## `whom` is who he is walking up to, if anyone: not an obstacle.
func _walk_to(target: Vector3, slack: float = 0.0, whom: CharacterBase = null) -> void:
	# Also while he is going round something: that can take him wide of a corner of the path,
	# and he would turn back for it.
	if _is_path_stale or _is_blocked or _agent.target_position.distance_to(target) > slack:
		_agent.target_position = target
		_is_path_stale = false
	_agent.get_next_path_position()    # makes the path, if one is due
	_wish_dir = _round_obstacles(_flat_to(_next_corner(target)).normalized(),
		minf(_flat_to(_path_end(target)).length(), LOOK_AHEAD), whom)
	_wish_speed = Tunables.f(&"npc", &"walk_speed")


func _on_path_changed() -> void:
	_corner = 0


## The next corner of the path that he has not reached or passed. The agent's own answer will not
## do: it judges by distance in 3D from a mesh that can be half a metre off the ground, so it
## has to be told to be generous, and then it cuts corners.
func _next_corner(target: Vector3) -> Vector3:
	var path := _agent.get_current_navigation_path()
	if path.is_empty():
		return target
	# The start of the path is the mesh nearest to him: worth going to only if he is off it.
	if _corner == 0 and _flat_to(path[0]).length() < ARRIVED * 0.5:
		_corner = 1
	while _corner > 0 and _corner < path.size() - 1:
		var leg := path[_corner] - path[_corner - 1]
		leg.y = 0.0
		var to := _flat_to(path[_corner])
		if to.length() > CORNER and to.dot(leg) > 0.0:
			break
		_corner += 1
	return path[mini(_corner, path.size() - 1)]


## `dir`, unless something stands in the way within `room` metres: then the way past it, along
## its near side. He stays on the side he first chose until he meets something else, there is
## no ground on that side, or something blocks that too. Zero if he can get by on neither side.
func _round_obstacles(dir: Vector3, room: float, whom: CharacterBase = null) -> Vector3:
	var ignored: Array[RID] = [get_rid()]
	if whom != null:
		ignored.append(whom.get_rid())
	for other in _parting:    # they pass through each other for now
		ignored.append(other.get_rid())
	var in_way := _first_in_way(dir * room, ignored)
	_is_blocked = not in_way.is_empty()
	if not _is_blocked:
		return dir
	var normal: Vector3 = in_way["normal"]
	var right := Vector3.UP.cross(normal)
	if in_way["rid"] != _passing:
		_passing = in_way["rid"]
		_side = 1.0 if right.dot(dir) > -KEEP_RIGHT else -1.0
	ignored.append(_passing)
	for i in 2:
		var step := right * _side * LOOK_AHEAD
		if _is_walkable(global_position + step) and _first_in_way(step, ignored).is_empty():
			return right * _side
		_side = -_side
	return Vector3.ZERO


## The first obstacle he would walk into going `motion`: its `rid`, and the level `normal` of the
## side he would touch. Empty if there is none.
func _first_in_way(motion: Vector3, ignored: Array[RID]) -> Dictionary:
	var space := get_world_3d().direct_space_state
	var from := Transform3D(Basis.IDENTITY, global_position + Vector3.UP * HEIGHT * 0.5)
	_way_query.exclude = ignored
	_way_query.transform = from
	_way_query.motion = motion
	var touching := space.cast_motion(_way_query)[1]
	_way_query.transform = from.translated(motion * touching)
	var contact := space.get_rest_info(_way_query)
	if contact.is_empty():
		return {}
	var normal: Vector3 = contact["normal"]
	normal = Vector3(normal.x, 0.0, normal.z).normalized()
	if normal.dot(motion) >= 0.0:
		return {}    # underfoot, or already behind him
	return {"rid": contact["rid"], "normal": normal}


## True if there is no room for him to stand at `point`.
func _is_taken(point: Vector3) -> bool:
	_way_query.exclude = [get_rid()]
	_way_query.motion = Vector3.ZERO
	_way_query.transform = Transform3D(Basis.IDENTITY, point + Vector3.UP * HEIGHT * 0.5)
	return not get_world_3d().direct_space_state.intersect_shape(_way_query, 1).is_empty()


## As near to `target` as the path being walked goes.
func _path_end(target: Vector3) -> Vector3:
	var path := _agent.get_current_navigation_path()
	return target if path.is_empty() else path[-1]


## True if the navigation mesh has ground at `point`, and not at the bottom of a drop.
func _is_walkable(point: Vector3) -> bool:
	var map := _agent.get_navigation_map()
	if NavigationServer3D.map_get_regions(map).is_empty():
		return true
	var ground := NavigationServer3D.map_get_closest_point(map, point)
	return Vector2(ground.x - point.x, ground.z - point.z).length() < RADIUS \
		and absf(ground.y - point.y) < HEIGHT * 0.5


## From him to `point`, level.
func _flat_to(point: Vector3) -> Vector3:
	return Vector3(point.x - global_position.x, 0.0, point.z - global_position.z)


## The file is edited by hand, so anything but a list of lines is warned about and left out.
static func _read_barks() -> PackedStringArray:
	var lines := PackedStringArray()
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(BARKS_PATH)) == OK and json.data is Array:
		for line: Variant in json.data:
			if line is String and not (line as String).strip_edges().is_empty():
				lines.append(line)
	if lines.is_empty():
		push_warning("%s is missing, broken or holds no lines" % BARKS_PATH)
		lines.append(PLAIN_BARK)
	return lines
