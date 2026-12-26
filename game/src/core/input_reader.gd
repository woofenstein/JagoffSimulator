class_name InputReader
extends RefCounted
## Turns the project's input actions into intents. Call it from a physics tick. While
## `FocusGuard.input_blocked` is true every intent is empty.

const ATTACKS: Dictionary = {
	&"attack_shove": &"shove", &"attack_punch": &"punch", &"attack_kick": &"kick"}


## Everything but mouse look, which arrives as events; `Player` adds that.
static func read_player() -> PlayerIntent:
	var intent := PlayerIntent.new()
	if FocusGuard.input_blocked:
		return intent
	FocusGuard.hold_back()
	intent.move = Input.get_vector(&"move_left", &"move_right", &"move_back", &"move_forward")
	intent.look = Input.get_vector(&"look_left", &"look_right", &"look_down", &"look_up") \
		* Tunables.f(&"camera", &"stick_sens") / Engine.physics_ticks_per_second
	intent.run = Input.is_action_pressed(&"run")
	intent.jump = _just_pressed(&"jump")
	intent.interact = _just_pressed(&"interact")
	for action: StringName in ATTACKS:
		if _just_pressed(action):
			intent.attack = ATTACKS[action]
	return intent


static func read_drive() -> DriveIntent:
	var intent := DriveIntent.new()
	if FocusGuard.input_blocked:
		return intent
	FocusGuard.hold_back()
	intent.throttle = Input.get_action_strength(&"accelerate")
	intent.brake = Input.get_action_strength(&"brake_reverse")
	intent.steer = Input.get_axis(&"steer_left", &"steer_right")
	intent.handbrake = Input.is_action_pressed(&"handbrake")
	return intent


## True on the tick the reset key is pressed.
static func read_respawn() -> bool:
	if FocusGuard.input_blocked:
		return false
	FocusGuard.hold_back()
	return _just_pressed(&"respawn")


## Call `FocusGuard.hold_back()` first.
static func _just_pressed(action: StringName) -> bool:
	return Input.is_action_just_pressed(action) and not FocusGuard.is_held_back(action)
