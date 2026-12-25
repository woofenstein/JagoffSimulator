class_name SuspensionMath
extends RefCounted
## Spring and damper of one wheel.

## Force in N pushing the body away from the ground. `compression_m` is how far the spring is
## squeezed and `compression_speed` how fast it is being squeezed (m/s). Never negative: a
## wheel cannot pull the body down.
static func force(compression_m: float, compression_speed: float, spring: float, damper: float) -> float:
	return maxf(0.0, compression_m * spring + compression_speed * damper)
