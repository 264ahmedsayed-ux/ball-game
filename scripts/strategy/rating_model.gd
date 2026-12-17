class_name RatingModel
extends RefCounted
## Star rating (pure). Same thresholds in every chamber. 0 stars = did not finish.
## efficiency_permille = sparks_left * 1000 / (START_BALLS + recovered_total)

static func efficiency_permille(sparks_left: int, start: int, recovered_total: int) -> int:
	return (maxi(sparks_left, 0) * 1000) / maxi(1, start + recovered_total)


static func stars(finished: bool, accuracy_pm: int, valid_shots: int, best_mult: int, efficiency_pm: int, crashes: int) -> int:
	if not finished:
		return 0
	var enough := valid_shots >= StrategyTuning.STAR_MIN_VALID_SHOTS
	if enough and accuracy_pm >= StrategyTuning.STAR3_ACCURACY_PM and best_mult >= StrategyTuning.STAR3_MULT \
			and efficiency_pm >= StrategyTuning.STAR3_EFFICIENCY_PM and crashes <= StrategyTuning.STAR3_MAX_CRASHES:
		return 3
	if enough and accuracy_pm >= StrategyTuning.STAR2_ACCURACY_PM and best_mult >= StrategyTuning.STAR2_MULT:
		return 2
	return 1
