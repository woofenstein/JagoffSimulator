extends GutTest
## Finding the city factor that gives a drive its time.

func _assert_factor(found: Dictionary, factor: float) -> void:
	assert_true(found.has("factor"), str(found))
	assert_almost_eq(found.get("factor", INF), factor, 0.0005)

func test_the_factor_is_found_to_a_thousandth() -> void:
	var fit := MapFit.make(func(f: float) -> float: return 60.0 + 400.0 * f)
	assert_eq(fit.factors.size(), 11)
	_assert_factor(fit.factor_for(180.0), 0.3)
	_assert_factor(fit.factor_for(240.0), 0.45)
	_assert_factor(fit.factor_for(100.0), 0.1)
	_assert_factor(fit.factor_for(211.3), 0.37825)

func test_a_time_that_is_never_reached_gives_no_factor() -> void:
	var fit := MapFit.make(func(f: float) -> float: return 60.0 + 400.0 * f)
	assert_string_contains(fit.factor_for(301.0)["why"], "100.0 to 300.0 s")
	assert_false(fit.factor_for(301.0).has("factor"))
	assert_false(fit.factor_for(99.0).has("factor"))

func test_a_time_that_falls_as_the_factor_rises_gives_no_factor() -> void:
	var dips := MapFit.make(func(f: float) -> float: return 100.0 + 400.0 * f if f < 0.42 else 400.0 * f)
	assert_string_contains(dips.factor_for(180.0)["why"], "not rise steadily")
	# The dip is between two of the factors tried, where 0.30 takes 220 s and 0.35 takes 240 s.
	var hidden := MapFit.make(func(f: float) -> float: return 100.0 + 400.0 * f - (60.0 if f > 0.31 and f < 0.34 else 0.0))
	assert_string_contains(hidden.factor_for(230.0)["why"], "not rise steadily")
	var bump := MapFit.make(func(f: float) -> float: return 100.0 + 400.0 * f + (60.0 if f > 0.31 and f < 0.34 else 0.0))
	assert_string_contains(bump.factor_for(230.0)["why"], "not rise steadily")

func test_a_time_that_is_jumped_over_gives_no_factor() -> void:
	var fit := MapFit.make(func(f: float) -> float: return 100.0 + 100.0 * f + (50.0 if f > 0.333 else 0.0))
	assert_string_contains(fit.factor_for(150.0)["why"], "jumps from 133.3 to 183.3 s")

func test_factors_without_a_route_are_passed_over_or_named() -> void:
	var ends := MapFit.make(func(f: float) -> float: return 60.0 + 400.0 * f if f < 0.42 else INF)
	_assert_factor(ends.factor_for(180.0), 0.3)
	assert_false(ends.factor_for(240.0).has("factor"))
	var hole := MapFit.make(func(f: float) -> float: return INF if f > 0.28 and f < 0.32 else 60.0 + 400.0 * f)
	assert_string_contains(hole.factor_for(180.0)["why"], "no route")
	var hidden := MapFit.make(func(f: float) -> float: return INF if f > 0.31 and f < 0.34 else 60.0 + 400.0 * f)
	assert_string_contains(hidden.factor_for(190.0)["why"], "no route")
	assert_string_contains(MapFit.make(func(_f: float) -> float: return INF).factor_for(180.0)["why"], "no route at any factor")
