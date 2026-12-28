class_name MapFit
extends RefCounted
## Finds the city factor at which a drive takes a given time. A larger factor makes a larger city, so the drive
## should take longer the larger it is. Where it does not, or there is no such factor, this says so.

const LOWEST := 0.10
const HIGHEST := 0.60
## The range is first tried at this many factors, evenly spread.
const TRIES := 11
## The factor is found to within this, which leaves the third decimal right to within one.
const NEAR := 0.0005
## A drive that gets this much longer over NEAR has jumped: its route has changed. A 10 km drive along main
## streets gets about 0.4 s longer.
const JUMP_S := 3.0
## A drive that gets shorter by no more than this has not: the warp bends lines a little as it changes.
const WOBBLE_S := 0.1

var factors := PackedFloat64Array()
var seconds := PackedFloat64Array()    # INF where there is no route
var _time_at: Callable

## `time_at` gives the seconds the drive takes at a city factor, or INF when there is no route.
static func make(time_at: Callable) -> MapFit:
	var fit := MapFit.new()
	fit._time_at = time_at
	for i in TRIES:
		fit.factors.append(lerpf(LOWEST, HIGHEST, i / (TRIES - 1.0)))
		fit.seconds.append(time_at.call(fit.factors[i]))
	return fit

## {factor: float} at which the drive takes `wanted` seconds, or {why: String} when none can be given.
func factor_for(wanted: float) -> Dictionary:
	var last := -1    # the last factor tried that has a route
	var bracket := -1
	for i in factors.size():
		if not is_finite(seconds[i]):
			continue
		if last >= 0 and seconds[i] < seconds[last] - WOBBLE_S:
			return {"why": _not_steady(factors[last], seconds[last], factors[i], seconds[i])}
		if last >= 0 and bracket < 0 and seconds[last] <= wanted and wanted <= seconds[i]:
			if last != i - 1:
				return {"why": "between the factors %.2f and %.2f there is no route" % [factors[last], factors[i]]}
			bracket = i
		last = i
	if last < 0:
		return {"why": "there is no route at any factor from %.2f to %.2f" % [LOWEST, HIGHEST]}
	if bracket < 0:
		var routes := Array(seconds).filter(func(s: float) -> bool: return is_finite(s))
		return {"why": "from %.2f to %.2f it takes %.1f to %.1f s" % [LOWEST, HIGHEST, routes[0], routes[-1]]}
	return _narrow_down(wanted, bracket)

func _narrow_down(wanted: float, bracket: int) -> Dictionary:
	var low := factors[bracket - 1]
	var high := factors[bracket]
	var low_s := seconds[bracket - 1]
	var high_s := seconds[bracket]
	while high - low > NEAR:
		var middle := (low + high) / 2.0
		var middle_s: float = _time_at.call(middle)
		if not is_finite(middle_s):
			return {"why": "at the factor %.3f there is no route" % middle}
		if middle_s < low_s - WOBBLE_S:
			return {"why": _not_steady(low, low_s, middle, middle_s)}
		if middle_s > high_s + WOBBLE_S:
			return {"why": _not_steady(middle, middle_s, high, high_s)}
		if middle_s < wanted:
			low = middle
			low_s = middle_s
		else:
			high = middle
			high_s = middle_s
	if high_s - low_s > JUMP_S:
		return {"why": "the drive jumps from %.1f to %.1f s at the factor %.3f, where its route changes" % [low_s, high_s, high]}
	return {"factor": (low + high) / 2.0}

func _not_steady(low: float, low_s: float, high: float, high_s: float) -> String:
	return "the time does not rise steadily with the factor: it is %.1f s at %.3f and %.1f s at %.3f" % [low_s, low, high_s, high]
