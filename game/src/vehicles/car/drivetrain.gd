class_name Drivetrain
extends RefCounted
## Engine, automatic gearbox and final drive. Speeds are the driven wheels' speed over the
## ground in m/s, positive forward. Every number is read from Tunables when it is needed.

const REVERSE := -1
const TOP_GEAR := 4
## The brief's torque curve: flat to this share of the redline, then falling in a straight
## line to FADE_TORQUE of the peak at the redline, and nothing beyond it.
const FADE_START := 0.75
const FADE_TORQUE := 0.6

## -1 reverse, 1..4 forward.
var gear: int = 1


## Engine speed for a wheel speed in the current gear. It never drops below idle: the
## automatic's coupling slips when the wheels are slow or turning the other way.
func rpm(wheel_speed: float) -> float:
	return _rpm_in(gear, wheel_speed)


## Engine torque in N.m at full throttle.
func torque(engine_rpm: float) -> float:
	var peak := Tunables.f(&"car", &"engine_peak_torque")
	var redline := Tunables.f(&"car", &"engine_redline_rpm")
	if engine_rpm > redline:
		return 0.0
	var fade_from := redline * FADE_START
	if engine_rpm <= fade_from:
		return peak
	return peak * lerpf(1.0, FADE_TORQUE, (engine_rpm - fade_from) / (redline - fade_from))


## Force in N at the driven wheels' contact, both wheels together. Negative in reverse.
func drive_force(throttle: float, wheel_speed: float) -> float:
	var push := clampf(throttle, 0.0, 1.0) * torque(rpm(wheel_speed)) * _ratio(gear) \
		* Tunables.f(&"car", &"final_drive") / Tunables.f(&"car", &"wheel_radius")
	return -push if gear == REVERSE else push


## Picks the gear for this wheel speed. `wants_reverse` selects reverse at once (the car decides
## when that is allowed); without it a gearbox in reverse goes back to first.
func update_gear(wheel_speed: float, wants_reverse: bool) -> void:
	if wants_reverse:
		gear = REVERSE
		return
	if gear == REVERSE:
		gear = 1
	var redline := Tunables.f(&"car", &"engine_redline_rpm")
	# Never hold a gear past the redline, where the engine gives nothing.
	var up_at := minf(Tunables.f(&"car", &"shift_up_rpm"), redline)
	var down_at := Tunables.f(&"car", &"shift_down_rpm")
	for i in TOP_GEAR:
		if gear < TOP_GEAR and _rpm_in(gear, wheel_speed) >= up_at:
			gear += 1
		# Only change down if the lower gear would not change straight back up.
		elif gear > 1 and _rpm_in(gear, wheel_speed) < down_at and _rpm_in(gear - 1, wheel_speed) < up_at:
			gear -= 1
		else:
			return


func _rpm_in(in_gear: int, wheel_speed: float) -> float:
	var along := -wheel_speed if in_gear == REVERSE else wheel_speed
	var wheel_rad_s := maxf(along, 0.0) / Tunables.f(&"car", &"wheel_radius")
	var engine_rpm := wheel_rad_s * _ratio(in_gear) * Tunables.f(&"car", &"final_drive") * 60.0 / TAU
	return maxf(engine_rpm, Tunables.f(&"car", &"engine_idle_rpm"))


func _ratio(in_gear: int) -> float:
	if in_gear == REVERSE:
		return Tunables.f(&"car", &"reverse_ratio")
	return Tunables.f(&"car", StringName("gear_%d" % in_gear))
