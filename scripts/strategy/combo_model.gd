class_name ComboModel
extends RefCounted
## Combo: steps -> multiplier x1..x5. Pure logic, no scene, no randomness.
##  * kill_index 0 (first kill of a spark): +1 step if the cooldown allows.
##  * kill_index 1 (the spark pierced through to a second kill): +1 bonus step, only if this spark
##    was credited its base step (so a spark can never earn more than 2 steps).
##  * miss: halve, crash: reset, 30 m idle: drop one tier.

var steps := 0
var best_steps := 0
var best_tier := 0
var misses := 0
var crashes := 0
var _last_credit_time := -1000.0
var _last_credit_spark := -1
var _idle_anchor := 0.0       # travelled metres at the last credit (or last decay)


func multiplier() -> int:
	return StrategyTuning.tier_of(steps) + 1


func tier() -> int:
	return StrategyTuning.tier_of(steps)


## Returns the number of steps credited (0, 1 or 2 over a spark's kills; each call 0 or 1).
func on_kill(spark_id: int, kill_index: int, now: float, travelled: float) -> int:
	var credit := 0
	if kill_index == 0:
		if now - _last_credit_time >= StrategyTuning.STEP_COOLDOWN - 0.0001:   # epsilon: float time stamps
			credit = 1
			_last_credit_spark = spark_id
			_last_credit_time = now
	elif kill_index == 1:
		if _last_credit_spark == spark_id:
			credit = 1
			_last_credit_spark = -1    # the spark's allowance is used up
	if credit > 0:
		steps = mini(StrategyTuning.STEP_CAP, steps + credit)
		_idle_anchor = travelled
		_record_best()
	return credit


func on_miss() -> void:
	misses += 1
	steps /= 2


func on_crash() -> void:
	crashes += 1
	steps = 0
	_idle_anchor_reset_hint()


## Call every frame with total camera travel (metres).
func tick_travel(travelled: float) -> void:
	while travelled - _idle_anchor >= StrategyTuning.IDLE_WINDOW_M:
		_idle_anchor += StrategyTuning.IDLE_WINDOW_M
		var t := StrategyTuning.tier_of(steps)
		if t <= 0:
			steps = 0
		else:
			steps = StrategyTuning.TIER_STEPS[t - 1]


func _record_best() -> void:
	best_steps = maxi(best_steps, steps)
	best_tier = maxi(best_tier, StrategyTuning.tier_of(steps))


func _idle_anchor_reset_hint() -> void:
	pass   # the idle window keeps running from the last credit; with 0 steps there is nothing to drop
