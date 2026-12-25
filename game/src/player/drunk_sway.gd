class_name DrunkSway
extends RefCounted
## How far a drunk walker veers from where he means to go.


## Degrees to add to the intended heading at time `t`, within `level * amplitude_deg` either way.
static func heading_offset_deg(t: float, level: float, amplitude_deg: float, period_s: float) -> float:
	return level * amplitude_deg * sin(TAU * t / period_s)
