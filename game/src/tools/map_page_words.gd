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
	var lengths := FIGURE + " m\\b(?!" + HAS_BOTH + ")"
	var finer := _finer(out, lengths)
	return _replaced(out, lengths, func(least: float, most: float) -> String:
		return _also(least, most, finer), true)

## The words of a failure, whose figure is rounded in them, with "just over" or "just under" before it where it
## would look the same as its limit. `measured` is {figure, unit, is_high}, or empty. A time is put in as the
## drive card has it, to a hundredth of a second, or it could be rounded once more than there.
static func told_apart(text: String, measured: Dictionary) -> String:
	if measured.is_empty():
		return text
	var unit: String = " " + measured["unit"]
	for form: String in ["%.1f", "%.0f"]:
		var shown: String = form % measured["figure"]
		var start := text.find(shown + unit)
		if start < 0:
			continue
		var exact := snappedf(measured["figure"], 0.01)
		var after := text.substr(start + shown.length())
		var is_like_another := RegEx.create_from_string("(?<![\\w.])\\d+(?:\\.\\d+)?(?!\\w|\\.\\d)").search_all(after).any(func(other: RegExMatch) -> bool:
			var limit := float(other.get_string())
			return limit != measured["figure"] and (roundi(limit) == roundi(exact) if unit == " s" else is_equal_approx(limit, float(shown))))
		var just := "" if not is_like_another else "just over " if measured["is_high"] else "just under "
		return text.left(start) + just + (String.num(exact, 2) if unit == " s" else shown) + after
	return text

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

## " (75 ft)" for a length in metres, or for two that it lies between, with `finer` more decimals than it would have.
static func _also(least: float, most: float, finer: int) -> String:
	var longest := least if is_nan(most) else most
	var is_far := absf(longest) >= MILES_FROM_M
	var figures := PackedStringArray()
	for metres: float in [least] if is_nan(most) else [least, most]:
		var figure := metres / M_PER_MILE if is_far else metres * FEET_PER_M
		var decimals := finer + int(is_far or absf(figure) < 10.0)
		figures.append("0" if metres == 0.0 else ("%." + str(decimals) + "f") % figure)
	return " (%s %s)" % [" to ".join(figures), "mi" if is_far else "ft"]

## How many more decimals it takes for no two different lengths of a text to be the same in feet or miles.
static func _finer(text: String, pattern: String) -> int:
	var found := RegEx.create_from_string(pattern).search_all(text)
	for finer in 3:
		var said := {}    # the words -> the metres
		var is_plain := true
		for one in found:
			var metres := float(one.get_string(1))
			var words := _also(metres, NAN, finer)
			is_plain = is_plain and is_equal_approx(said.get_or_add(words, metres), metres)
		if is_plain:
			return finer
	return 3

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
