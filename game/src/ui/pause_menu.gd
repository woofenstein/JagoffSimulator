class_name PauseMenu
extends Control
## Stops the game while it is open. The `pause` action opens and closes it. The tuning panel
## works on its own: it can be open, opened and closed while the game is paused.

var resume_button := Button.new()
var quit_button := Button.new()


func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.6)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)
	var middle := CenterContainer.new()
	middle.set_anchors_preset(Control.PRESET_FULL_RECT)
	middle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(middle)
	var column := VBoxContainer.new()
	column.custom_minimum_size.x = 260
	column.add_theme_constant_override("separation", 12)
	middle.add_child(column)
	var title := Label.new()
	title.text = "Paused"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 32)
	column.add_child(title)
	_add_button(column, resume_button, "Resume", close)
	_add_button(column, quit_button, "Quit", func() -> void: get_tree().quit())


## A menu that goes away must not leave the game stopped for good.
func _exit_tree() -> void:
	if is_open():
		get_tree().paused = false


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"pause"):
		if is_open():
			close()
		else:
			open()
		get_viewport().set_input_as_handled()


func open() -> void:
	get_tree().paused = true
	visible = true


func close() -> void:
	get_tree().paused = false
	visible = false


func is_open() -> bool:
	return visible


func _add_button(column: Container, button: Button, label: String, action: Callable) -> void:
	button.text = label
	button.custom_minimum_size.y = 44
	button.add_theme_font_size_override("font_size", 20)
	button.focus_mode = Control.FOCUS_NONE    # Space is a game control and must not press it
	button.pressed.connect(action)
	column.add_child(button)
