class_name TunablesStore
extends Node
## Every number that affects feel. Autoloaded as `Tunables`.
## A file only ever overrides `value`; `min`, `max`, `step` and `unit` come from DEFAULTS.

## A slider moved, or a reset or a load set every key: then once for each key, after all are set.
signal changed(section: StringName, key: StringName, value: float)

const DEFAULT_PATH := "res://data/tunables.json"

const DEFAULTS: Dictionary = {
	"player": {
		"walk_speed": {"value": 1.5, "min": 0.5, "max": 3.0, "step": 0.05, "unit": "m/s"},
		"run_speed": {"value": 5.0, "min": 2.0, "max": 9.0, "step": 0.1, "unit": "m/s"},
		"accel": {"value": 9.0, "min": 2.0, "max": 40.0, "step": 0.5, "unit": "m/s2"},
		"decel": {"value": 11.0, "min": 2.0, "max": 40.0, "step": 0.5, "unit": "m/s2"},
		"walk_turn_rate": {"value": 540.0, "min": 90.0, "max": 1080.0, "step": 10.0, "unit": "deg/s"},
		"run_turn_rate": {"value": 220.0, "min": 60.0, "max": 720.0, "step": 10.0, "unit": "deg/s"},
		"jump_height": {"value": 0.55, "min": 0.2, "max": 1.5, "step": 0.05, "unit": "m"},
		"gravity": {"value": 16.0, "min": 9.8, "max": 30.0, "step": 0.2, "unit": "m/s2"},
		"air_control": {"value": 0.2, "min": 0.0, "max": 1.0, "step": 0.05, "unit": "-"},
		"max_slope": {"value": 46.0, "min": 20.0, "max": 60.0, "step": 1.0, "unit": "deg"},
		"push_impulse": {"value": 25.0, "min": 0.0, "max": 200.0, "step": 5.0, "unit": "N.s"},
		"interact_range": {"value": 2.0, "min": 1.0, "max": 4.0, "step": 0.1, "unit": "m"},
	},
	"drunk": {
		"level": {"value": 0.0, "min": 0.0, "max": 1.0, "step": 0.01, "unit": "-"},
		"sway_amplitude": {"value": 28.0, "min": 0.0, "max": 60.0, "step": 1.0, "unit": "deg"},
		"sway_period": {"value": 2.4, "min": 0.5, "max": 6.0, "step": 0.1, "unit": "s"},
		"stumble_chance": {"value": 0.35, "min": 0.0, "max": 2.0, "step": 0.05, "unit": "1/s"},
		"stumble_speed": {"value": 2.5, "min": 0.0, "max": 6.0, "step": 0.1, "unit": "m/s"},
		"input_lag": {"value": 0.25, "min": 0.0, "max": 1.0, "step": 0.05, "unit": "s"},
	},
	"shove": {
		"windup": {"value": 0.18, "min": 0.05, "max": 1.0, "step": 0.01, "unit": "s"},
		"active": {"value": 0.10, "min": 0.03, "max": 0.5, "step": 0.01, "unit": "s"},
		"recovery": {"value": 0.35, "min": 0.05, "max": 1.5, "step": 0.01, "unit": "s"},
		"reach": {"value": 1.3, "min": 0.5, "max": 3.0, "step": 0.05, "unit": "m"},
		"arc": {"value": 70.0, "min": 10.0, "max": 180.0, "step": 5.0, "unit": "deg"},
		"impulse": {"value": 380.0, "min": 50.0, "max": 1500.0, "step": 10.0, "unit": "N.s"},
		"lift": {"value": 0.10, "min": 0.0, "max": 1.0, "step": 0.05, "unit": "-"},
		"height": {"value": 1.2, "min": 0.2, "max": 1.9, "step": 0.05, "unit": "m"},
	},
	"punch": {
		"windup": {"value": 0.14, "min": 0.05, "max": 1.0, "step": 0.01, "unit": "s"},
		"active": {"value": 0.08, "min": 0.03, "max": 0.5, "step": 0.01, "unit": "s"},
		"recovery": {"value": 0.30, "min": 0.05, "max": 1.5, "step": 0.01, "unit": "s"},
		"reach": {"value": 1.1, "min": 0.5, "max": 3.0, "step": 0.05, "unit": "m"},
		"arc": {"value": 50.0, "min": 10.0, "max": 180.0, "step": 5.0, "unit": "deg"},
		"impulse": {"value": 260.0, "min": 50.0, "max": 1500.0, "step": 10.0, "unit": "N.s"},
		"lift": {"value": 0.05, "min": 0.0, "max": 1.0, "step": 0.05, "unit": "-"},
		"height": {"value": 1.55, "min": 0.2, "max": 1.9, "step": 0.05, "unit": "m"},
	},
	"kick": {
		"windup": {"value": 0.26, "min": 0.05, "max": 1.0, "step": 0.01, "unit": "s"},
		"active": {"value": 0.10, "min": 0.03, "max": 0.5, "step": 0.01, "unit": "s"},
		"recovery": {"value": 0.48, "min": 0.05, "max": 1.5, "step": 0.01, "unit": "s"},
		"reach": {"value": 1.4, "min": 0.5, "max": 3.0, "step": 0.05, "unit": "m"},
		"arc": {"value": 45.0, "min": 10.0, "max": 180.0, "step": 5.0, "unit": "deg"},
		"impulse": {"value": 460.0, "min": 50.0, "max": 1500.0, "step": 10.0, "unit": "N.s"},
		"lift": {"value": 0.35, "min": 0.0, "max": 1.0, "step": 0.05, "unit": "-"},
		"height": {"value": 0.8, "min": 0.2, "max": 1.9, "step": 0.05, "unit": "m"},
	},
	"combat": {
		"stagger_time": {"value": 0.6, "min": 0.1, "max": 2.0, "step": 0.05, "unit": "s"},
		"stagger_speed_per_impulse": {"value": 0.012, "min": 0.0, "max": 0.05, "step": 0.001, "unit": "m/s per N.s"},
		"prop_speed_scale": {"value": 2.5, "min": 1.0, "max": 6.0, "step": 0.1, "unit": "-"},
	},
	"ragdoll": {
		"knockdown_impulse": {"value": 300.0, "min": 50.0, "max": 1500.0, "step": 10.0, "unit": "N.s"},
		"body_mass": {"value": 80.0, "min": 40.0, "max": 140.0, "step": 1.0, "unit": "kg"},
		"rest_speed": {"value": 0.25, "min": 0.05, "max": 1.0, "step": 0.05, "unit": "m/s"},
		"rest_time": {"value": 0.8, "min": 0.2, "max": 3.0, "step": 0.1, "unit": "s"},
		"min_limp_time": {"value": 1.2, "min": 0.2, "max": 5.0, "step": 0.1, "unit": "s"},
		"max_limp_time": {"value": 6.0, "min": 2.0, "max": 15.0, "step": 0.5, "unit": "s"},
		"get_up_time": {"value": 1.4, "min": 0.3, "max": 4.0, "step": 0.1, "unit": "s"},
		"vehicle_knockdown_speed": {"value": 2.5, "min": 0.5, "max": 10.0, "step": 0.1, "unit": "m/s"},
		"vehicle_impulse_scale": {"value": 0.6, "min": 0.1, "max": 2.0, "step": 0.05, "unit": "-"},
		"max_impulse": {"value": 1800.0, "min": 300.0, "max": 5000.0, "step": 50.0, "unit": "N.s"},
		"out_of_bounds_y": {"value": -30.0, "min": -200.0, "max": -5.0, "step": 1.0, "unit": "m"},
		"stand_part_speed": {"value": 1.5, "min": 0.5, "max": 4.0, "step": 0.1, "unit": "m/s"},
		"impact_min_speed": {"value": 0.5, "min": 0.1, "max": 3.0, "step": 0.1, "unit": "m/s"},
		"impact_min_prop_mass": {"value": 5.0, "min": 0.5, "max": 50.0, "step": 0.5, "unit": "kg"},
		"impact_rearm_time": {"value": 0.5, "min": 0.1, "max": 3.0, "step": 0.1, "unit": "s"},
		"vehicle_nudge_speed": {"value": 1.5, "min": 0.5, "max": 4.0, "step": 0.1, "unit": "m/s"},
		"vehicle_lift": {"value": 0.2, "min": 0.0, "max": 1.0, "step": 0.05, "unit": "-"},
		"vehicle_side_throw": {"value": 0.3, "min": 0.0, "max": 1.0, "step": 0.05, "unit": "-"},
		"hard_fall_height": {"value": 3.0, "min": 2.0, "max": 30.0, "step": 0.5, "unit": "m"},
	},
	"npc": {
		"walk_speed": {"value": 1.3, "min": 0.5, "max": 3.0, "step": 0.05, "unit": "m/s"},
		"bark_time": {"value": 2.5, "min": 0.5, "max": 6.0, "step": 0.1, "unit": "s"},
		"react_yell_weight": {"value": 0.5, "min": 0.0, "max": 1.0, "step": 0.05, "unit": "-"},
		"react_back_away_weight": {"value": 0.3, "min": 0.0, "max": 1.0, "step": 0.05, "unit": "-"},
		"react_shove_back_weight": {"value": 0.2, "min": 0.0, "max": 1.0, "step": 0.05, "unit": "-"},
		"back_away_distance": {"value": 6.0, "min": 1.0, "max": 20.0, "step": 0.5, "unit": "m"},
		"shove_back_range": {"value": 8.0, "min": 1.0, "max": 20.0, "step": 0.5, "unit": "m"},
		"shove_back_approach": {"value": 1.0, "min": 0.5, "max": 1.6, "step": 0.05, "unit": "m"},
		"shove_back_scale": {"value": 0.7, "min": 0.1, "max": 1.5, "step": 0.05, "unit": "-"},
		"patience": {"value": 2.0, "min": 1.0, "max": 5.0, "step": 0.1, "unit": "-"},
	},
	"camera": {
		"foot_distance": {"value": 3.4, "min": 1.5, "max": 8.0, "step": 0.1, "unit": "m"},
		"foot_height": {"value": 1.6, "min": 0.8, "max": 2.5, "step": 0.05, "unit": "m"},
		"foot_fov": {"value": 70.0, "min": 50.0, "max": 100.0, "step": 1.0, "unit": "deg"},
		"pitch_min": {"value": -60.0, "min": -85.0, "max": 0.0, "step": 1.0, "unit": "deg"},
		"pitch_max": {"value": 35.0, "min": 0.0, "max": 85.0, "step": 1.0, "unit": "deg"},
		"mouse_sens": {"value": 0.12, "min": 0.02, "max": 0.5, "step": 0.01, "unit": "deg/px"},
		"stick_sens": {"value": 150.0, "min": 30.0, "max": 400.0, "step": 5.0, "unit": "deg/s"},
		"collision_margin": {"value": 0.2, "min": 0.05, "max": 0.25, "step": 0.05, "unit": "m"},
		"car_distance": {"value": 6.5, "min": 3.0, "max": 14.0, "step": 0.1, "unit": "m"},
		"car_height": {"value": 2.2, "min": 1.0, "max": 5.0, "step": 0.1, "unit": "m"},
		"car_fov": {"value": 75.0, "min": 50.0, "max": 110.0, "step": 1.0, "unit": "deg"},
		"chase_lag": {"value": 0.35, "min": 0.0, "max": 1.5, "step": 0.05, "unit": "s"},
		"limp_distance": {"value": 4.5, "min": 2.0, "max": 10.0, "step": 0.1, "unit": "m"},
		"recenter_delay": {"value": 1.5, "min": 0.0, "max": 5.0, "step": 0.1, "unit": "s"},
		"chase_min_speed": {"value": 1.5, "min": 0.0, "max": 5.0, "step": 0.1, "unit": "m/s"},
	},
	"car": {
		"mass": {"value": 1450.0, "min": 800.0, "max": 2600.0, "step": 10.0, "unit": "kg"},
		"com_height": {"value": 0.45, "min": 0.2, "max": 0.9, "step": 0.01, "unit": "m"},
		"wheel_radius": {"value": 0.32, "min": 0.25, "max": 0.45, "step": 0.01, "unit": "m"},
		"suspension_travel": {"value": 0.18, "min": 0.08, "max": 0.35, "step": 0.01, "unit": "m"},
		"spring_rate": {"value": 32000.0, "min": 10000.0, "max": 90000.0, "step": 500.0, "unit": "N/m"},
		"damper": {"value": 3200.0, "min": 500.0, "max": 12000.0, "step": 100.0, "unit": "N.s/m"},
		"anti_roll": {"value": 9000.0, "min": 0.0, "max": 40000.0, "step": 500.0, "unit": "N/m"},
		"tire_grip": {"value": 1.0, "min": 0.4, "max": 1.6, "step": 0.02, "unit": "-"},
		"tire_peak_slip": {"value": 8.0, "min": 3.0, "max": 20.0, "step": 0.5, "unit": "deg"},
		"tire_slide_grip_fraction": {"value": 0.72, "min": 0.3, "max": 1.0, "step": 0.02, "unit": "-"},
		"handbrake_rear_grip": {"value": 0.35, "min": 0.05, "max": 1.0, "step": 0.05, "unit": "-"},
		"engine_peak_torque": {"value": 240.0, "min": 100.0, "max": 700.0, "step": 10.0, "unit": "N.m"},
		"engine_idle_rpm": {"value": 800.0, "min": 500.0, "max": 1200.0, "step": 50.0, "unit": "rpm"},
		"engine_redline_rpm": {"value": 5800.0, "min": 4000.0, "max": 8000.0, "step": 100.0, "unit": "rpm"},
		"gear_1": {"value": 3.06, "min": 2.0, "max": 4.5, "step": 0.01, "unit": "-"},
		"gear_2": {"value": 1.63, "min": 1.2, "max": 2.6, "step": 0.01, "unit": "-"},
		"gear_3": {"value": 1.00, "min": 0.8, "max": 1.6, "step": 0.01, "unit": "-"},
		"gear_4": {"value": 0.70, "min": 0.5, "max": 1.0, "step": 0.01, "unit": "-"},
		"reverse_ratio": {"value": 2.9, "min": 2.0, "max": 4.0, "step": 0.05, "unit": "-"},
		"final_drive": {"value": 3.4, "min": 2.5, "max": 4.5, "step": 0.05, "unit": "-"},
		"shift_up_rpm": {"value": 5000.0, "min": 3000.0, "max": 7000.0, "step": 100.0, "unit": "rpm"},
		"shift_down_rpm": {"value": 1900.0, "min": 1000.0, "max": 3500.0, "step": 100.0, "unit": "rpm"},
		"drive_bias": {"value": 1.0, "min": 0.0, "max": 1.0, "step": 0.05, "unit": "-"},
		"brake_force": {"value": 14000.0, "min": 4000.0, "max": 30000.0, "step": 500.0, "unit": "N"},
		"brake_front_bias": {"value": 0.72, "min": 0.4, "max": 0.85, "step": 0.01, "unit": "-"},
		"drag": {"value": 0.46, "min": 0.2, "max": 1.2, "step": 0.02, "unit": "N.s2/m2"},
		"rolling_resistance": {"value": 220.0, "min": 50.0, "max": 800.0, "step": 10.0, "unit": "N"},
		"steer_max": {"value": 34.0, "min": 20.0, "max": 45.0, "step": 1.0, "unit": "deg"},
		"steer_min": {"value": 3.0, "min": 1.0, "max": 20.0, "step": 0.5, "unit": "deg"},
		"steer_speed_ref": {"value": 20.0, "min": 10.0, "max": 60.0, "step": 1.0, "unit": "m/s"},
		"steer_rate": {"value": 140.0, "min": 40.0, "max": 400.0, "step": 5.0, "unit": "deg/s"},
		"exit_max_speed": {"value": 2.0, "min": 0.5, "max": 6.0, "step": 0.1, "unit": "m/s"},
		"bump_stop_rate": {"value": 150000.0, "min": 50000.0, "max": 400000.0, "step": 5000.0, "unit": "N/m"},
		"tire_hold_length": {"value": 0.01, "min": 0.004, "max": 0.05, "step": 0.001, "unit": "m"},
		"tire_hold_speed": {"value": 0.5, "min": 0.1, "max": 0.9, "step": 0.05, "unit": "m/s"},
		"tire_slip_speed": {"value": 1.5, "min": 1.0, "max": 3.0, "step": 0.1, "unit": "m/s"},
		"hull_friction": {"value": 0.3, "min": 0.0, "max": 1.0, "step": 0.05, "unit": "-"},
		"park_hold_turn": {"value": 0.2, "min": 0.05, "max": 1.0, "step": 0.05, "unit": "rad/s"},
		"park_balance": {"value": 0.05, "min": 0.01, "max": 0.3, "step": 0.01, "unit": "-"},
	},
	"props": {
		"friction": {"value": 0.35, "min": 0.05, "max": 1.0, "step": 0.05, "unit": "-"},
		"drag": {"value": 0.6, "min": 0.0, "max": 3.0, "step": 0.05, "unit": "1/s"},
		"shed_min_speed": {"value": 1.0, "min": 0.2, "max": 10.0, "step": 0.1, "unit": "m/s"},
		"shed_side_share": {"value": 0.45, "min": 0.0, "max": 1.0, "step": 0.05, "unit": "-"},
		"shed_side_speed": {"value": 2.5, "min": 0.0, "max": 6.0, "step": 0.1, "unit": "m/s"},
		"shed_ahead_share": {"value": 0.1, "min": 0.0, "max": 0.5, "step": 0.05, "unit": "-"},
		"shed_rearm_time": {"value": 0.1, "min": 0.05, "max": 3.0, "step": 0.05, "unit": "s"},
	},
	"bike": {
		"mass": {"value": 14.0, "min": 8.0, "max": 30.0, "step": 0.5, "unit": "kg"},
		"pedal_force": {"value": 320.0, "min": 100.0, "max": 800.0, "step": 10.0, "unit": "N"},
		"top_speed": {"value": 9.0, "min": 4.0, "max": 16.0, "step": 0.2, "unit": "m/s"},
		"brake_force": {"value": 600.0, "min": 200.0, "max": 2000.0, "step": 20.0, "unit": "N"},
		"steer_max": {"value": 30.0, "min": 15.0, "max": 50.0, "step": 1.0, "unit": "deg"},
		"lean_max": {"value": 28.0, "min": 0.0, "max": 45.0, "step": 1.0, "unit": "deg"},
		"crash_speed_change": {"value": 4.0, "min": 1.0, "max": 12.0, "step": 0.2, "unit": "m/s"},
		"steer_min": {"value": 4.0, "min": 1.0, "max": 20.0, "step": 0.5, "unit": "deg"},
		"steer_speed_ref": {"value": 9.0, "min": 3.0, "max": 20.0, "step": 0.5, "unit": "m/s"},
		"steer_rate": {"value": 140.0, "min": 40.0, "max": 400.0, "step": 5.0, "unit": "deg/s"},
		"tire_grip": {"value": 0.9, "min": 0.4, "max": 1.6, "step": 0.02, "unit": "-"},
		"drag": {"value": 0.3, "min": 0.0, "max": 1.2, "step": 0.02, "unit": "N.s2/m2"},
		"rolling_resistance": {"value": 6.0, "min": 0.0, "max": 60.0, "step": 1.0, "unit": "N"},
		"spring_frequency": {"value": 2.5, "min": 1.0, "max": 6.0, "step": 0.1, "unit": "Hz"},
		"spring_damping": {"value": 0.8, "min": 0.1, "max": 1.5, "step": 0.05, "unit": "-"},
		"pitch_rate": {"value": 15.0, "min": 3.0, "max": 40.0, "step": 1.0, "unit": "1/s"},
		"lean_rate": {"value": 8.0, "min": 1.0, "max": 30.0, "step": 1.0, "unit": "1/s"},
		"frame_friction": {"value": 0.3, "min": 0.0, "max": 1.0, "step": 0.05, "unit": "-"},
		"crash_window": {"value": 0.1, "min": 0.05, "max": 0.5, "step": 0.05, "unit": "s"},
		"pivot_rate": {"value": 86.0, "min": 0.0, "max": 270.0, "step": 1.0, "unit": "deg/s"},
	},
}

var _values: Dictionary = DEFAULTS.duplicate(true)


func _ready() -> void:
	load_from(DEFAULT_PATH)


func f(section: StringName, key: StringName) -> float:
	if not _has(section, key):
		return 0.0
	return _values[section][key]["value"]


func set_value(section: StringName, key: StringName, value: float) -> void:
	if not _has(section, key):
		return
	if not is_finite(value):
		push_warning("Tunables: %s.%s cannot be set to %s, left as it was" % [section, key, value])
		return
	var entry: Dictionary = _values[section][key]
	var clamped: float = clampf(value, entry["min"], entry["max"])
	entry["value"] = clamped
	changed.emit(section, key, clamped)


## Returns a copy, so editing it does not change the store.
func spec(section: StringName, key: StringName) -> Dictionary:
	if not _has(section, key):
		return {}
	return _values[section][key].duplicate()


func sections() -> PackedStringArray:
	return PackedStringArray(_values.keys())


func keys(section: StringName) -> PackedStringArray:
	var entries: Dictionary = _values.get(section, {})
	return PackedStringArray(entries.keys())


## Starts from the defaults, then applies whatever in the file is usable.
func load_from(path: String) -> void:
	_values = DEFAULTS.duplicate(true)
	_read_file(path)
	_signal_every_key()


func save(path: String = DEFAULT_PATH) -> Error:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	if not file.store_string(JSON.stringify(_values, "\t", false) + "\n"):
		return ERR_FILE_CANT_WRITE
	return OK


func reset_to_defaults() -> void:
	_values = DEFAULTS.duplicate(true)
	_signal_every_key()


func _signal_every_key() -> void:
	for section: String in _values:
		for key: String in _values[section]:
			changed.emit(StringName(section), StringName(key), _values[section][key]["value"])


func _read_file(path: String) -> void:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		push_warning("Tunables: cannot open %s, using defaults for every key" % path)
		return
	var json := JSON.new()
	if json.parse(file.get_as_text()) != OK or not json.data is Dictionary:
		push_warning("Tunables: %s is not a valid tunables file, using defaults for every key" % path)
		return
	var data: Dictionary = json.data
	for section: String in _values:
		for key: String in _values[section]:
			_apply(path, data, section, key)


func _apply(path: String, data: Dictionary, section: String, key: String) -> void:
	var file_section: Variant = data.get(section)
	var file_entry: Variant = file_section.get(key) if file_section is Dictionary else null
	var value: Variant = file_entry.get("value") if file_entry is Dictionary else null
	if not (value is float or value is int):
		push_warning("Tunables: %s: %s.%s is missing or not a number, using the default" % [path, section, key])
		return
	var entry: Dictionary = _values[section][key]
	var clamped: float = clampf(value, entry["min"], entry["max"])
	if clamped != value:
		push_warning("Tunables: %s: %s.%s = %s is out of range, clamped to %s" % [path, section, key, value, clamped])
	entry["value"] = clamped


func _has(section: StringName, key: StringName) -> bool:
	if _values.has(section) and _values[section].has(key):
		return true
	push_error("Tunables: unknown key %s.%s" % [section, key])
	return false
