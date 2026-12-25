class_name ReactionPicker
extends RefCounted
## Chooses how a pedestrian reacts to being hit.


## A `Pedestrian.Reaction`, each as likely as its weight is large. Yells if no weight is above 0.
static func pick(rng: RandomNumberGenerator, w_yell: float, w_back: float, w_shove: float) -> int:
	var weights: Dictionary[int, float] = {
		Pedestrian.Reaction.YELL: maxf(w_yell, 0.0),
		Pedestrian.Reaction.BACK_AWAY: maxf(w_back, 0.0),
		Pedestrian.Reaction.SHOVE_BACK: maxf(w_shove, 0.0),
	}
	var total := 0.0
	for weight: float in weights.values():
		total += weight
	var left := rng.randf() * total
	var picked: int = Pedestrian.Reaction.YELL
	for reaction in weights:
		if weights[reaction] <= 0.0:
			continue
		picked = reaction
		left -= weights[reaction]
		if left < 0.0:
			break
	return picked
