class_name CharacterRig
extends Node3D
## The visible half of a character: the mannequin and its animations, played by logical key.
## The origin is on the ground between the feet and the model faces -Z.
##
## `set_locomotion()` may be called every tick; it only steers the idle/walk/run blend, so it
## never interrupts a key started with `play()`. Attacks, `stagger` and `get_up` return to
## locomotion by themselves. `jump`, `lay`, `sit` and `ride` hold until another key is played;
## `play(&"idle")` ends them.

const KEYS: Array[StringName] = [
	&"idle", &"walk", &"run", &"jump", &"shove", &"punch", &"kick",
	&"stagger", &"lay", &"get_up", &"sit", &"ride"]

const MAP_PATH := "res://data/animation_map.json"
## Both packs share one skeleton. The mannequin comes from the first. Their .import files
## scale them to 1.78 m, so no node here is scaled (physics bones need that).
const PACKS: Dictionary = {
	&"ual1": preload("res://assets/characters/ual/UAL1_Standard.glb"),
	&"ual2": preload("res://assets/characters/ual/UAL2_Standard.glb"),
}

## Keys that are part of the locomotion blend rather than separate actions.
const LOCOMOTION: Array[StringName] = [&"idle", &"walk", &"run"]
## Held on the first frame of its clip: `get_up` starts lying on its back.
const STILL: Array[StringName] = [&"lay"]
## Keys that last as long as the tunables that time them, whatever the clip's own length.
const TIMED_BY: Dictionary = {
	&"shove": [[&"shove", &"windup"], [&"shove", &"active"], [&"shove", &"recovery"]],
	&"punch": [[&"punch", &"windup"], [&"punch", &"active"], [&"punch", &"recovery"]],
	&"kick": [[&"kick", &"windup"], [&"kick", &"active"], [&"kick", &"recovery"]],
	&"stagger": [[&"combat", &"stagger_time"]],
	&"get_up": [[&"ragdoll", &"get_up_time"]],
}

## Ground covered by one cycle of the walk and run clips, in metres, measured from the planted
## foot at 1.78 m height. Facts about the clips, used to keep the feet from sliding.
const WALK_STRIDE := 1.27
const RUN_STRIDE := 5.40

var skeleton: Skeleton3D

var _map: Dictionary = {}
var _player: AnimationPlayer
var _tree: AnimationTree
var _switch: AnimationNodeTransition
## The key being played, or empty while in locomotion.
var _action: StringName = &""
## Seconds until `_action` returns to locomotion. INF while it holds.
var _time_left := INF
var _blend_out := 0.0


func _ready() -> void:
	_map = JSON.parse_string(FileAccess.get_file_as_string(MAP_PATH))
	var model: Node3D = PACKS[&"ual1"].instantiate()
	model.name = "Model"
	model.rotation.y = PI  # The packs face +Z.
	add_child(model)
	skeleton = model.find_children("*", "Skeleton3D", true, false)[0]
	_player = model.get_node("AnimationPlayer")
	_merge_libraries()
	_build_tree(model)


func _physics_process(delta: float) -> void:
	if _action == &"":
		return
	_time_left -= delta
	if _time_left <= 0.0:
		_enter_locomotion(_blend_out)


## Starts `key`, blending from the current pose over `blend_s`. An unknown key does nothing.
## Replaying an attack restarts it; replaying a key that is being held does not.
## `idle`, `walk` and `run` set the locomotion blend: `blend_s` applies when leaving another key.
func play(key: StringName, blend_s: float = 0.15) -> void:
	if not has_clip(key):
		return
	if key in LOCOMOTION:
		set_locomotion({
			&"idle": 0.0,
			&"walk": Tunables.f(&"player", &"walk_speed"),
			&"run": Tunables.f(&"player", &"run_speed"),
		}[key])
		if _action != &"":
			_enter_locomotion(blend_s)
		return
	var ends: bool = key in TIMED_BY or not _loops(key)
	if key == _action and not ends:
		return
	_action = key
	_time_left = clip_length(key) if ends else INF
	_blend_out = blend_s
	_tree.set("parameters/speed_%s/scale" % key, _playback_speed(key))
	_switch.xfade_time = blend_s
	_tree.set("parameters/switch/transition_request", String(key))


## Blends idle, walk and run for a ground speed: a full walk at `player.walk_speed`, a full run
## at `player.run_speed`. The step rate follows the speed so planted feet stay put.
func set_locomotion(speed_m_s: float) -> void:
	var walk: float = Tunables.f(&"player", &"walk_speed")
	var run: float = Tunables.f(&"player", &"run_speed")
	var speed := maxf(speed_m_s, 0.0)
	var run_amount := 0.0
	if speed > walk:
		run_amount = clampf((speed - walk) / maxf(run - walk, 0.001), 0.0, 1.0)
	var stride := lerpf(WALK_STRIDE, RUN_STRIDE, run_amount)
	_tree.set("parameters/moving/blend_amount", clampf(speed / walk, 0.0, 1.0))
	_tree.set("parameters/gait/blend_position", run_amount)
	_tree.set("parameters/cadence/scale", maxf(speed, walk) / stride)


## True if `key` has a clip of its own or reaches one through its fallback.
func has_clip(key: StringName) -> bool:
	return _clip_path(key) != &""


## Seconds `key` plays for: the tunable time for attacks, `stagger` and `get_up`, otherwise the
## length of its clip (one cycle if it loops). 0 for an unknown key.
func clip_length(key: StringName) -> float:
	if not has_clip(key):
		return 0.0
	if not key in TIMED_BY:
		return _clip(key).length
	var total := 0.0
	for tunable: Array in TIMED_BY[key]:
		total += Tunables.f(tunable[0], tunable[1])
	return total


## Height of the mannequin in its rest pose.
func height_m() -> float:
	var mesh: MeshInstance3D = skeleton.find_children("*", "MeshInstance3D", true, false)[0]
	var to_rig := global_transform.affine_inverse() * mesh.global_transform
	return (to_rig * mesh.get_aabb()).size.y


func _enter_locomotion(blend_s: float) -> void:
	_action = &""
	_time_left = INF
	_switch.xfade_time = blend_s
	_tree.set("parameters/switch/transition_request", "locomotion")


func _loops(key: StringName) -> bool:
	return _map[key]["loop"]


## A looping clip runs at its own speed; a one-shot is stretched to fill its time.
func _playback_speed(key: StringName) -> float:
	if key in STILL:
		return 0.0
	if _loops(key):
		return 1.0
	return _clip(key).length / clip_length(key)


func _clip(key: StringName) -> Animation:
	return _player.get_animation(_clip_path(key))


## The key's clip as "library/clip", following fallbacks. Empty if there is none.
func _clip_path(key: StringName) -> StringName:
	var next := key
	for step in KEYS.size():
		if not _map.has(next):
			return &""
		var clip: String = _map[next]["clip"]
		for pack: StringName in PACKS:
			var path := StringName("%s/%s" % [pack, clip])
			if clip != "" and _player.has_animation(path):
				return path
		next = StringName(_map[next]["fallback"])
	return &""


## Puts both packs in one AnimationPlayer as "ual1/<clip>" and "ual2/<clip>".
func _merge_libraries() -> void:
	var first := _player.get_animation_library(&"")
	_player.remove_animation_library(&"")
	_player.add_animation_library(&"ual1", first)
	var second: Node = PACKS[&"ual2"].instantiate()
	var second_player: AnimationPlayer = second.get_node("AnimationPlayer")
	_player.add_animation_library(&"ual2", second_player.get_animation_library(&""))
	second.free()


## idle + (walk <-> run, in step) -> locomotion; `switch` crossfades it with one input per key.
func _build_tree(model: Node3D) -> void:
	var gait := AnimationNodeBlendSpace1D.new()
	gait.min_space = 0.0
	gait.max_space = 1.0
	gait.sync_mode = AnimationNodeBlendSpace1D.SYNC_MODE_CYCLIC_CONSTANT
	gait.cyclic_length = 1.0  # One second per cycle, so `cadence` is cycles per second.
	gait.add_blend_point(_clip_node(&"walk"), 0.0, -1, &"walk")
	gait.add_blend_point(_clip_node(&"run"), 1.0, -1, &"run")

	var graph := AnimationNodeBlendTree.new()
	graph.add_node(&"idle", _clip_node(&"idle"))
	graph.add_node(&"gait", gait)
	graph.add_node(&"cadence", AnimationNodeTimeScale.new())
	graph.add_node(&"moving", AnimationNodeBlend2.new())
	graph.connect_node(&"cadence", 0, &"gait")
	graph.connect_node(&"moving", 0, &"idle")
	graph.connect_node(&"moving", 1, &"cadence")

	_switch = AnimationNodeTransition.new()
	_switch.allow_transition_to_self = true
	_switch.add_input("locomotion")
	_switch.set_input_reset(0, false)
	graph.add_node(&"switch", _switch)
	graph.connect_node(&"switch", 0, &"moving")
	for key in KEYS:
		if key in LOCOMOTION or not has_clip(key):
			continue
		graph.add_node("clip_%s" % key, _clip_node(key))
		graph.add_node("speed_%s" % key, AnimationNodeTimeScale.new())
		graph.connect_node("speed_%s" % key, 0, "clip_%s" % key)
		_switch.add_input(key)
		graph.connect_node(&"switch", _switch.get_input_count() - 1, "speed_%s" % key)
	graph.connect_node(&"output", 0, &"switch")

	_tree = AnimationTree.new()
	_tree.name = "AnimationTree"
	_tree.tree_root = graph
	_tree.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_PHYSICS
	model.add_child(_tree)
	_tree.anim_player = _tree.get_path_to(_player)
	set_locomotion(0.0)
	_tree.set("parameters/switch/transition_request", "locomotion")
	_tree.advance(0.0)


func _clip_node(key: StringName) -> AnimationNodeAnimation:
	var node := AnimationNodeAnimation.new()
	node.animation = _clip_path(key)
	return node
