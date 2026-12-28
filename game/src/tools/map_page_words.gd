class_name MapPageWords
extends RefCounted
## Times and lengths as the page's reader thinks of them: minutes, feet and miles.

const FEET_PER_M := 3.28084
const M_PER_MILE := 1609.344
## From this many metres up, a length is given in miles too, and below it in feet.
const MILES_FROM_M := 1000.0

const FIGURE := "(?<![\\d.])(-?\\d+(?:\\.\\d+)?)(?: to (\\d+(?:\\.\\d+)?))?"
const HAS_BOTH := " \\([\\d.]+(?: to [\\d.]+)? (?:ft|mi)\\)"

## A text with its seconds as minutes and seconds, and with feet or miles after its metres.
static func in_owner_units(text: String) -> String:
	var out := _replaced(text, FIGURE + " s\\b", func(least: float, most: float) -> String:
		return time(least) if is_nan(most) else _time_between(least, most, "min"))
	return _replaced(out, FIGURE + " m\\b(?!" + HAS_BOTH + ")", func(least: float, most: float) -> String:
		return _also(least, most), true)

## The same words as the drive card's.
static func time(seconds: float) -> String:
	var whole := roundi(seconds)
	if whole < 60:
		return "%d s" % whole
	return "%d min" % (whole / 60) + ("" if whole % 60 == 0 else " %d s" % (whole % 60))

## What a target asks for: "about 3 minutes, and never more than 4 minutes".
static func asked(target: Dictionary) -> String:
	var has_least := target.has("min_s")
	var has_most := target.has("max_s")
	if target.has("about_s"):
		var limits := PackedStringArray()
		if has_least:
			limits.append("less than " + _long_time(target["min_s"]))
		if has_most:
			limits.append("more than " + _long_time(target["max_s"]))
		return "about " + _long_time(target["about_s"]) + ("" if limits.is_empty() else ", and never " + " or ".join(limits))
	if has_least and has_most:
		return _time_between(target["min_s"], target["max_s"], "minutes")
	return _long_time(target["min_s"]) + " or more" if has_least else _long_time(target["max_s"]) + " or less"

static func _long_time(seconds: float) -> String:
	var whole := roundi(seconds)
	if whole < 60 or whole % 60 != 0:
		return time(seconds)
	return "1 minute" if whole == 60 else "%d minutes" % (whole / 60)

static func _time_between(least: float, most: float, minutes: String) -> String:
	var low := roundi(least)
	var high := roundi(most)
	if high < 60:
		return "%d to %d s" % [low, high]
	if low > 0 and low % 60 == 0 and high % 60 == 0:
		return "%d to %d %s" % [low / 60, high / 60, minutes]
	return "%s to %s" % [time(least), time(most)]

## " (75 ft)" for a length in metres, or for two that it lies between.
static func _also(least: float, most: float) -> String:
	var longest := least if is_nan(most) else most
	var is_far := absf(longest) >= MILES_FROM_M
	var figures := PackedStringArray()
	for metres: float in [least] if is_nan(most) else [least, most]:
		var figure := metres / M_PER_MILE if is_far else metres * FEET_PER_M
		figures.append(("%.1f" if is_far or absf(figure) < 10.0 else "%.0f") % figure)
	return " (%s %s)" % [" to ".join(figures), "mi" if is_far else "ft"]

## `words` is given the one or two figures of each find, the second NAN when there is one only. What it gives
## takes the place of the find, or goes after it.
static func _replaced(text: String, pattern: String, words: Callable, is_after: bool = false) -> String:
	var out := ""
	var done := 0
	for found in RegEx.create_from_string(pattern).search_all(text):
		var most := NAN if found.get_string(2) == "" else float(found.get_string(2))
		out += text.substr(done, (found.get_end() if is_after else found.get_start()) - done) + words.call(float(found.get_string(1)), most)
		done = found.get_end()
	return out + text.substr(done)
