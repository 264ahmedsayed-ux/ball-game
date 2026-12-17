class_name StrategyState
extends RefCounted
## Phase 3 strategy layer facade (pure logic, no scene access, no randomness). main.gd feeds it
## game EVENTS; it returns what happened so the HUD can show it. It never changes collision/damage
## physics or the distance score.
##
## Event order for one projectile hit:
##   on_damage(spark, uid, now)                 every damaging hit, including the killing blow
##   on_destroyed(spark, uid, def_id, ...)      only when the obstacle's hp reached 0
## and when the spark's life ends:  on_spark_finished(spark)

var combo := ComboModel.new()
var accuracy := AccuracyModel.new()
var recovery := RecoveryModel.new()
var rules := MaterialRules.new()

var points := 0
var ammo_rewards := 0          # sparks from pods / optional rewards (level-placed, not capped)
var pierces := 0
var chain_blasts := 0
var chain_victims := 0
var log: Array[Dictionary] = []   # popup/event feed for the HUD ({kind, text-ish data}); trimmed by the caller


func recovered_total() -> int:
	return ammo_rewards + recovery.skill_total


# ------------------------------------------------------------------ events

func on_fire(target_uid: int) -> int:
	return accuracy.on_fire(target_uid)


func on_damage(spark_id: int, uid: int, now: float) -> void:
	accuracy.on_damage(spark_id)
	rules.on_hit(uid, now)


## Returns {valid, points, sparks (skill sparks granted now), steps, victims:Array[int], pierce:bool, mult}.
## candidates / mine_pos are only used for a mine detonation; candidates: see MineChain.
func on_destroyed(spark_id: int, uid: int, def_id: StringName, now: float, dist_ahead: float, travelled: float,
		mine_pos := Vector3.ZERO, candidates: Array = []) -> Dictionary:
	var out := {"valid": false, "points": 0, "sparks": 0, "steps": 0, "victims": [], "pierce": false, "mult": combo.multiplier()}
	var r := rules.on_destroyed(uid, def_id, spark_id, now, dist_ahead, false)
	if not r.valid:
		return out
	out.valid = true
	accuracy.on_destroyed(uid, spark_id)
	var mult_before := combo.multiplier()
	var steps := 0
	if r.step_index >= 0:
		steps = combo.on_kill(spark_id, r.step_index, now, travelled)
		if r.step_index == 1 and steps > 0:
			pierces += 1
			out.pierce = true
	var gained := int(r.points) * mult_before
	var sparks := 0
	for req in r.skill:
		sparks += recovery.grant_skill(req.source, req.amount)
	if steps > 0:
		sparks += recovery.on_multiplier(combo.multiplier(), travelled)
	if r.chain:
		chain_blasts += 1
		for vuid in MineChain.victims(mine_pos, dist_ahead, candidates):
			var vdef: StringName = &""
			for c in candidates:
				if c.uid == vuid:
					vdef = c.def_id
			accuracy.on_destroyed(vuid, spark_id)
			var vr := rules.on_destroyed(vuid, vdef, spark_id, now, dist_ahead, true)
			if vr.valid:
				gained += int(vr.points)
				chain_victims += 1
				out.victims.append(vuid)
	points += gained
	out.points = gained
	out.sparks = sparks
	out.steps = steps
	out.mult = combo.multiplier()
	return out


## Pod / optional reward ammo awarded by the existing game code (level-placed, finite).
func on_ammo_reward(n: int) -> void:
	ammo_rewards += maxi(n, 0)


## An obstacle was destroyed by the camera flying into it (not by a spark): no reward of any kind.
func on_crash(uid: int, def_id: StringName) -> void:
	if rules.ledger.claim(uid, &"destroyed"):
		accuracy.on_destroyed(uid, -1)
	combo.on_crash()


func on_spark_finished(spark_id: int) -> int:
	var r := accuracy.on_finish(spark_id)
	if r == AccuracyModel.Result.MISS:
		combo.on_miss()
	return r


func tick(travelled: float) -> void:
	combo.tick_travel(travelled)


## End of run. Returns the summary used by the end screen and the star rating.
func finish_run(finished: bool, sparks_left: int, start_sparks: int) -> Dictionary:
	for id in accuracy.unresolved_ids():
		on_spark_finished(id)
	var eff := RatingModel.efficiency_permille(sparks_left, start_sparks, recovered_total())
	var stars := RatingModel.stars(finished, accuracy.accuracy_permille(), accuracy.valid_shots(), combo.best_tier + 1, eff, combo.crashes)
	return {"stars": stars, "points": points, "accuracy_pm": accuracy.accuracy_permille(), "valid_shots": accuracy.valid_shots(),
		"fired": accuracy.fired, "hit": accuracy.hit, "miss": accuracy.miss, "void": accuracy.void_count,
		"best_mult": combo.best_tier + 1, "efficiency_pm": eff, "crashes": combo.crashes,
		"skill_recovered": recovery.skill_total, "ammo_rewards": ammo_rewards, "pierces": pierces,
		"chain_blasts": chain_blasts, "chain_victims": chain_victims}


## Compact snapshot for determinism tests.
func snapshot() -> String:
	return "%d|%d|%d|%d|%d|%d|%d|%d|%d" % [points, combo.steps, combo.best_steps, accuracy.fired, accuracy.hit,
		accuracy.miss, accuracy.void_count, recovery.skill_total, combo.crashes]
