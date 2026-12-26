class_name FocusGuard
extends Node
## Keeps the game's controls from sticking, and says who has the mouse. While a menu it watches
## is open, or the window is not the active one, `InputReader` reads nothing. Whatever was held
## down when that begins or ends, or when a gamepad drops out, counts as let go: it does nothing
## until it is pressed again.
##
## `input_blocked` is static, but only a guard in the scene can set it, and one that leaves the
## scene clears it.

## Everything else that is not Godot's own (`ui_*`) is let go and blocked.
const NOT_GAMEPLAY: Array[StringName] = [&"pause", &"toggle_tuning_panel"]
const STILL_HELD := -1

static var input_blocked: bool = false
## Actions that were still being held as they were let go. A held key repeats and a held trigger
## or stick trembles, and each of those events would press the action again. The value is the
## physics tick on which it was found to be up or at rest, STILL_HELD until then.
static var _held_back: Dictionary[StringName, int] = {}
## The last event of every key, and of every axis of every gamepad. What `Input` itself knows is
## forgotten when the window loses the focus, though the trigger is still held.
static var _last: Dictionary[Vector3i, InputEvent] = {}

var _menus: Array[Control] = []
var _focused := true


func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS    # sticks move during a pause too


func _ready() -> void:
	Input.joy_connection_changed.connect(_on_joy_connection_changed)
	refresh()


func _exit_tree() -> void:
	input_blocked = false
	_held_back.clear()
	_last.clear()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_APPLICATION_FOCUS_IN:
		_focused = what == NOTIFICATION_APPLICATION_FOCUS_IN
		# Keys let go from now on are let go in another window. One still down when this
		# window is back shows itself by repeating: see `_input()`.
		for source: Vector3i in _last.keys():
			if source.x == 0:
				_last.erase(source)
		refresh()


func _input(event: InputEvent) -> void:
	if event is InputEventJoypadMotion:
		var motion := event as InputEventJoypadMotion
		_last[Vector3i(1, motion.device, motion.axis)] = motion
	elif event is InputEventKey:
		var key := event as InputEventKey
		var source := Vector3i(0, 0, key.physical_keycode)
		var was_down: bool = _last.has(source) and _last[source].is_pressed()
		_last[source] = key
		if key.pressed and not key.echo:    # a fresh press, whatever else is held
			for action: StringName in _held_back.keys():
				if key.is_action(action):
					_held_back.erase(action)
		elif key.pressed and not was_down:    # down since before the window was back
			for action in _gameplay_actions():
				if key.is_action(action):
					_held_back[action] = STILL_HELD


## Blocks input and frees the mouse whenever `menu` is visible. It must live as long as this does.
func watch(menu: Control) -> void:
	_menus.append(menu)
	menu.visibility_changed.connect(refresh)
	refresh()


## Works out afresh whether input is blocked. It happens by itself when a watched menu opens or
## closes and when the window gains or loses the focus.
func refresh() -> void:
	if not is_inside_tree():
		return
	var blocked := not _focused or _menus.any(func(menu: Control) -> bool: return menu.visible)
	if blocked != input_blocked:
		input_blocked = blocked
		_let_go()
	Input.mouse_mode = wanted_mouse_mode()


func wanted_mouse_mode() -> Input.MouseMode:
	return Input.MOUSE_MODE_VISIBLE if input_blocked else Input.MOUSE_MODE_CAPTURED


## `InputReader` calls this before it reads: what has been held since before the last `_let_go()`
## stays let go until it has been up, or at rest.
static func hold_back() -> void:
	var tick := Engine.get_physics_frames()
	for action: StringName in _held_back.keys():
		var up_at := _held_back[action]
		if up_at != STILL_HELD and tick > up_at:
			_held_back.erase(action)
		elif _is_held(action):
			Input.action_release(action)
		elif up_at == STILL_HELD:
			_held_back[action] = tick    # its last repeat may have come on this very tick


## True if a press of `action` seen on this tick is only a held key repeating. Releasing the
## action does not undo that: `Input.is_action_just_pressed()` stays true for the tick.
static func is_held_back(action: StringName) -> bool:
	return _held_back.has(action)


func _on_joy_connection_changed(device: int, connected: bool) -> void:
	if connected:
		return
	for source: Vector3i in _last.keys():
		if source.x == 1 and source.y == device:
			_last.erase(source)
	_let_go()


static func _let_go() -> void:
	_held_back.clear()
	for action in _gameplay_actions():
		Input.action_release(action)
		if _is_held(action):
			_held_back[action] = STILL_HELD


static func _gameplay_actions() -> Array[StringName]:
	return InputMap.get_actions().filter(func(action: StringName) -> bool:
		return not action in NOT_GAMEPLAY and not action.begins_with("ui_"))


## Whether a key is down, or a trigger or stick far enough over, that works `action`.
static func _is_held(action: StringName) -> bool:
	return _last.values().any(func(event: InputEvent) -> bool:
		return event.is_action_pressed(action, true))
