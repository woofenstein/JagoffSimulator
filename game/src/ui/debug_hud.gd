class_name DebugHud
extends Control
## The readout in the top left corner: speed, frames per second, slope of the ground, gear and
## drunk level, and for a moment why he could not get out of what he is driving.

const MPH_PER_M_S := 2.23694
const REFUSAL_TIME := 2.0
## The ground is looked for from this far above his feet, or the vehicle's origin, to this far below.
const GROUND_ABOVE := 0.5
const GROUND_BELOW := 1.5

var player: Player
var text: String:
	get:
		return _label.text

var _label := Label.new()
var _refusal := ""
var _refusal_left := 0.0
## As of the last tick: pressing `interact` and still being in the same vehicle is a refusal.
var _was_interacting := false
var _last_vehicle: Node3D


func _init() -> void:
	# After the player and the vehicles, so that a press has already had its effect.
	process_physics_priority = 1
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.position = Vector2(12, 12)
	_label.add_theme_font_size_override("font_size", 18)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0, 0, 0, 0.55)
	style.set_content_margin_all(8)
	_label.add_theme_stylebox_override("normal", style)
	add_child(_label)


func _physics_process(delta: float) -> void:
	var here := is_instance_valid(player)
	if here:
		_watch_for_refusal(delta)
	var lines := PackedStringArray([
		"Speed %s" % (_speed() if here else "-"),
		"FPS %d" % Engine.get_frames_per_second(),
		"Slope %s" % (_slope() if here else "-"),
		"Gear %s" % (_gear() if here else "-"),
		"Drunk %.2f" % Tunables.f(&"drunk", &"level")])
	if _refusal_left > 0.0:
		lines.append("Can't get out: %s" % _refusal)
	var now := "\n".join(lines)
	if now != _label.text:
		_label.text = now
		_label.reset_size()    # a label does not shrink by itself


## Asks nothing of the vehicle but its speed: with that low enough, only room can be lacking.
func _watch_for_refusal(delta: float) -> void:
	var vehicle := player.vehicle as Vehicle
	_refusal_left = maxf(_refusal_left - delta, 0.0) if vehicle != null else 0.0
	if player.intent.interact and not _was_interacting and vehicle != null and vehicle == _last_vehicle:
		_refusal = "too fast" if vehicle.speed() > Tunables.f(&"car", &"exit_max_speed") else "no room"
		_refusal_left = REFUSAL_TIME
	_was_interacting = player.intent.interact
	_last_vehicle = vehicle


## Negative when backing up.
func _speed() -> String:
	var vehicle := player.vehicle as Vehicle
	var speed := vehicle.forward_speed() if vehicle != null \
		else Vector2(player.velocity.x, player.velocity.z).length()
	return "%d mph" % roundi(speed * MPH_PER_M_S)


## How steep the ground below is, whichever way he faces.
func _slope() -> String:
	var on := player.vehicle if player.vehicle != null else player as Node3D
	var ray := PhysicsRayQueryParameters3D.create(on.global_position + Vector3.UP * GROUND_ABOVE,
		on.global_position + Vector3.DOWN * GROUND_BELOW, Layers.WORLD)
	var hit := on.get_world_3d().direct_space_state.intersect_ray(ray)
	if hit.is_empty():
		return "-"
	return "%d %%" % roundi(tan((hit["normal"] as Vector3).angle_to(Vector3.UP)) * 100.0)


func _gear() -> String:
	var car := player.vehicle as RaycastCar
	if car == null:
		return "-"
	return "R" if car.gear() == Drivetrain.REVERSE else str(car.gear())
