extends GutTest

func before_each() -> void:
	Tunables.reset_to_defaults()

func test_distribution_follows_weights() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var counts := [0, 0, 0]
	for i in 4000:
		counts[ReactionPicker.pick(rng, 0.5, 0.3, 0.2)] += 1
	assert_almost_eq(counts[0] / 4000.0, 0.5, 0.03)
	assert_almost_eq(counts[1] / 4000.0, 0.3, 0.03)
	assert_almost_eq(counts[2] / 4000.0, 0.2, 0.03)

func test_zero_weights_yell_and_single_weight_wins() -> void:
	var rng := RandomNumberGenerator.new()
	assert_eq(ReactionPicker.pick(rng, 0, 0, 0), Pedestrian.Reaction.YELL)
	for i in 50:
		assert_eq(ReactionPicker.pick(rng, 0, 0, 1), Pedestrian.Reaction.SHOVE_BACK)
