class_name TuningPanel
extends Control
## A column on the right with a slider for every tunable, built from `Tunables` when it is first
## opened. The `toggle_tuning_panel` action opens and closes it, and the game goes on meanwhile.
##
## The sliders follow `Tunables.changed`, so they are right after a reset, a load or a change
## made anywhere else, and setting one from there does not send the value back.

const WIDTH := 400.0
const MARGIN := 10
const FONT_SIZE := 14

## Where Save writes: the file the game starts from. A test points it at a scratch file.
var save_path: String = TunablesStore.DEFAULT_PATH
var save_button := Button.new()
var reset_button := Button.new()
## `drunk.level`, always in reach at the top. The same key has its own slider in its group.
var drunk_slider: Range
## What was last done with the numbers, as shown under the buttons.
var status: String:
	get:
		return _status.text

var _status := Label.new()
var _groups := VBoxContainer.new()
var _group_of: Dictionary[String, FoldableContainer] = {}
## "section.key" -> its rows. Only `drunk.level` has two; the one in its group is the first.
var _rows: Dictionary[String, Array] = {}


class Row extends VBoxContainer:
	var slider := HSlider.new()
	var value_label := Label.new()
	var unit := ""
	var decimals := 0

	func _init(section: String, key: String, spec: Dictionary) -> void:
		add_theme_constant_override("separation", 0)
		unit = "" if spec["unit"] == "-" else " " + spec["unit"]
		decimals = step_decimals(spec["step"])
		var line := HBoxContainer.new()
		add_child(line)
		var title := Label.new()
		title.text = key.replace("_", " ")
		title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		line.add_child(title)
		line.add_child(value_label)
		for label: Label in [title, value_label]:
			label.add_theme_font_size_override("font_size", FONT_SIZE)
		slider.min_value = spec["min"]
		slider.max_value = spec["max"]
		slider.step = spec["step"]
		slider.scrollable = false    # the wheel scrolls the list
		slider.focus_mode = Control.FOCUS_CLICK    # then the arrow keys move it a step at a time
		slider.tooltip_text = "%s.%s, from %s to %s" % [section, key, spec["min"], spec["max"]]
		add_child(slider)
		show_value(spec["value"])
		slider.value_changed.connect(func(value: float) -> void:
			Tunables.set_value(section, key, value))

	func show_value(value: float) -> void:
		slider.set_value_no_signal(value)
		value_label.text = "%.*f%s" % [decimals, value, unit]


func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS    # it works while the game is paused
	visible = false
	anchor_left = 1.0
	anchor_right = 1.0
	anchor_bottom = 1.0
	offset_left = -WIDTH
	var back := PanelContainer.new()
	back.set_anchors_preset(Control.PRESET_FULL_RECT)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.09, 0.1, 0.12, 0.92)
	style.set_content_margin_all(MARGIN)
	back.add_theme_stylebox_override("panel", style)
	add_child(back)
	var column := VBoxContainer.new()
	back.add_child(column)
	var buttons := HBoxContainer.new()
	column.add_child(buttons)
	_add_button(buttons, save_button, "Save", _on_save)
	_add_button(buttons, reset_button, "Reset to defaults", _on_reset)
	_status.add_theme_font_size_override("font_size", FONT_SIZE)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.text = "Changes work at once. Save keeps them."
	column.add_child(_status)
	column.add_child(HSeparator.new())
	var drunk := Row.new("drunk", "level", Tunables.spec(&"drunk", &"level"))
	(drunk.get_child(0).get_child(0) as Label).text = "drunk level"
	drunk_slider = drunk.slider
	_rows["drunk.level"] = [drunk]
	column.add_child(drunk)
	column.add_child(HSeparator.new())
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(scroll)
	_groups.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_groups)
	Tunables.changed.connect(_on_tunable_changed)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"toggle_tuning_panel"):
		if is_open():
			close()
		else:
			open()
		get_viewport().set_input_as_handled()


func open() -> void:
	if _group_of.is_empty():
		_build_groups()
	visible = true


func close() -> void:
	visible = false


func is_open() -> bool:
	return visible


## Null before the panel is first opened, and for a key that does not exist.
func slider_for(section: StringName, key: StringName) -> Range:
	var row := _row_for(section, key)
	return row.slider if row != null else null


## The value and unit shown beside a slider.
func value_text(section: StringName, key: StringName) -> String:
	var row := _row_for(section, key)
	return row.value_label.text if row != null else ""


## Opens the group of `section`. The panel must have been opened once.
func unfold(section: StringName) -> void:
	_group_of[String(section)].folded = false


func _row_for(section: StringName, key: StringName) -> Row:
	if _group_of.is_empty():
		return null
	var rows: Array = _rows.get("%s.%s" % [section, key], [])
	return rows.front()


func _build_groups() -> void:
	for section in Tunables.sections():
		var keys := Tunables.keys(section)
		var group := FoldableContainer.new()
		group.title = "%s (%d)" % [section, keys.size()]
		group.folded = true
		group.focus_mode = Control.FOCUS_NONE
		_groups.add_child(group)
		_group_of[section] = group
		var list := VBoxContainer.new()
		group.add_child(list)
		for key in keys:
			var row := Row.new(section, key, Tunables.spec(section, key))
			list.add_child(row)
			_rows.get_or_add("%s.%s" % [section, key], []).push_front(row)


func _add_button(line: Container, button: Button, label: String, action: Callable) -> void:
	button.text = label
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.focus_mode = Control.FOCUS_NONE    # Space is a game control and must not press it
	button.pressed.connect(action)
	line.add_child(button)


func _on_tunable_changed(section: StringName, key: StringName, value: float) -> void:
	for row: Row in _rows.get("%s.%s" % [section, key], []):
		row.show_value(value)
	_status.text = "Changed, not saved."


func _on_save() -> void:
	var error := Tunables.save(save_path)
	_status.text = "Saved." if error == OK else "Could not save: %s." % error_string(error)


func _on_reset() -> void:
	Tunables.reset_to_defaults()
	_status.text = "Back to the defaults, not saved."
