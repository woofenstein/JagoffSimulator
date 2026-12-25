class_name TireMath
extends RefCounted
## Tyre forces at one contact patch. Forces are in N, along the wheel (long) and across it (lat).


## Angle in radians between where the wheel points and where it is going. Positive when the
## contact patch moves toward the wheel's right.
static func slip_angle(long_speed: float, lat_speed: float) -> float:
	return atan2(lat_speed, absf(long_speed))


## Cornering force for a slip angle. Its sign opposes the slip. It rises in a straight line to
## `grip * load_n` at `peak_rad`, falls in a straight line to `slide_fraction` of that at three
## times `peak_rad`, and stays there.
static func lateral(slip_rad: float, load_n: float, grip: float, peak_rad: float, slide_fraction: float) -> float:
	var slip := absf(slip_rad)
	var share := slide_fraction
	if slip <= peak_rad:
		share = slip / peak_rad if peak_rad > 0.0 else 1.0
	elif slip < 3.0 * peak_rad:
		share = lerpf(1.0, slide_fraction, (slip - peak_rad) / (2.0 * peak_rad))
	return -signf(slip_rad) * share * grip * load_n


## Scales (long, lat) down to length `max_n` if it is longer, keeping its direction.
static func clamp_circle(long_n: float, lat_n: float, max_n: float) -> Vector2:
	return Vector2(long_n, lat_n).limit_length(maxf(max_n, 0.0))


## Friction of a tyre that is gripping or nearly stopped, along one axis: a stiff damped spring
## wound up by `offset_m` (see hold_offset), giving at most `max_n`. It brings the car to rest
## and keeps it there on a slope, where a force that only opposed the speed would let it creep.
## At speed it is simply `max_n` against the motion. `hold_length` is how far, in m, the tyre
## winds up when it carries a force equal to its load.
static func hold(offset_m: float, speed: float, load_n: float, max_n: float, hold_length: float) -> float:
	if load_n <= 0.0 or max_n <= 0.0:
		return 0.0
	return -clampf(load_n * (offset_m / hold_length + speed * hold_damping(hold_length)), -max_n, max_n)


## Damping of the wind-up, in (N per N of load) per m/s: critical for the mass the load carries.
static func hold_damping(hold_length: float) -> float:
	return 2.0 / sqrt(hold_length * 9.81)


## The wind-up after one more tick at `speed`. It stops growing where the spring alone would
## give `max_n`: beyond that the tyre slips.
static func hold_offset(offset_m: float, speed: float, delta: float, load_n: float, max_n: float,
		hold_length: float) -> float:
	if load_n <= 0.0 or max_n <= 0.0:
		return 0.0
	var limit := hold_length * max_n / load_n
	return clampf(offset_m + speed * delta, -limit, limit)
