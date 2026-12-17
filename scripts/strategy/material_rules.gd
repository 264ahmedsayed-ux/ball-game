class_name MaterialRules
extends RefCounted
## Material gameplay roles as pure rules ON TOP of the unchanged collision/damage physics:
##  Frost    pierce enabler : a spark whose previous kill was frost and which kills a second obstacle earns
##                            the pierce bonus step (+5 points). After any other material there is no pierce credit.
##  Resin    cover/terminator: breaks in one hit; a pierce chain cannot continue past it (no pierce credit
##                            for a kill that follows a non-frost kill).
##  Obsidian commitment     : all hits (first to killing blow) within 2.0 s = "focus break": +2 sparks.
##  Brass    timing         : killed >= 14 m ahead = "safe kill": +1 spark.
##  Mine     chain reaction : see MineChain (>= 8 m ahead).
## Every reward is claimed through the RewardLedger, so it is granted at most once per obstacle however
## many projectiles / events / chain reactions touch it.
##
## Result of on_destroyed():
##  valid      false when this obstacle was already accounted for (duplicate event) - ignore everything else
##  points     base points (x multiplier is applied by the caller); pierce bonus included
##  step_index -1 = no combo step, 0 = base step, 1 = pierce bonus step (pass to ComboModel kill_index)
##  skill      Array of {source, amount} requests (RecoveryModel applies the cap)
##  chain      true when the mine detonates (caller resolves victims with MineChain)

var ledger := RewardLedger.new()
var _hit_times := {}       # uid -> Array[float] of damaging-hit times
var _spark_kills := {}     # spark id -> Array[StringName] roles of the kills it made directly


func on_hit(uid: int, now: float) -> void:
	var a: Array = _hit_times.get(uid, [])
	a.append(now)
	_hit_times[uid] = a


func on_destroyed(uid: int, def_id: StringName, spark_id: int, now: float, dist_ahead: float, by_chain := false) -> Dictionary:
	var out := {"valid": false, "points": 0, "step_index": -1, "skill": [], "chain": false}
	if not ledger.claim(uid, &"destroyed"):
		return out
	out.valid = true
	var role := StrategyTuning.role_of(def_id)
	var base := StrategyTuning.points_of(def_id)
	if by_chain:
		out.points = base / 2          # no steps, no skill refunds, never detonates
		return out
	var kills: Array = _spark_kills.get(spark_id, [])
	var idx := kills.size()
	var pts := base
	var step := -1
	if idx == 0:
		step = 0
	elif idx == 1 and kills[0] == &"frost":
		step = 1
		pts += StrategyTuning.PIERCE_BONUS_POINTS
	kills.append(role)
	_spark_kills[spark_id] = kills
	out.points = pts
	out.step_index = step
	match role:
		&"obsidian":
			var h: Array = _hit_times.get(uid, [])
			if h.size() >= 2 and now - float(h[0]) <= StrategyTuning.OBSIDIAN_FOCUS_WINDOW \
					and ledger.claim(uid, &"focus"):
				out.skill.append({"source": &"obsidian_focus", "amount": StrategyTuning.OBSIDIAN_FOCUS_REWARD})
		&"brass":
			if dist_ahead >= StrategyTuning.BRASS_SAFE_DIST and ledger.claim(uid, &"safe"):
				out.skill.append({"source": &"brass_safe", "amount": StrategyTuning.BRASS_SAFE_REWARD})
		&"mine":
			out.chain = dist_ahead >= StrategyTuning.MINE_CHAIN_MIN_DIST
	return out
