extends SceneTree
## Phase 3 strategy-layer tests (pure logic, headless). Each mechanic is tested ALONE first
## (combo, accuracy, recovery, materials, mine chain, ledger, rating); interaction and exploit
## tests follow in the second half. No randomness anywhere in the models.
## Run: Godot --headless --path . -s tests/phase3_tests.gd

var passed := 0
var failed: Array[String] = []


func check(cond: bool, msg: String) -> void:
	if cond:
		passed += 1
	else:
		failed.append(msg)
		print("  FAIL: ", msg)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for fn in [&"_test_combo", &"_test_accuracy", &"_test_recovery", &"_test_materials", &"_test_mine_chain",
			&"_test_ledger", &"_test_rating", &"_test_tuning"]:
		print("-- ", fn)
		call(fn)
	for fn in _later_sections():
		print("-- ", fn)
		call(fn)
	print("phase 3 tests: %d checks passed, %d failed" % [passed, failed.size()])
	for f in failed:
		print("  - ", f)
	print("PHASE3_TESTS PASS" if failed.is_empty() else "PHASE3_TESTS FAIL")
	quit(0 if failed.is_empty() else 1)


func _later_sections() -> Array[StringName]:
	var list: Array[StringName] = [&"_test_interactions", &"_test_exploits", &"_test_state_determinism", &"_test_pacing_knobs"]
	return list


# ------------------------------------------------------------------ tuning sanity

func _test_tuning() -> void:
	check(StrategyTuning.TIER_STEPS == [0, 3, 7, 12, 18], "tier thresholds are the approved x1..x5 values")
	check(StrategyTuning.SKILL_CAP == 12 and StrategyTuning.VOID_CAP == 6, "skill cap 12, void cap 6")
	check(StrategyTuning.tier_of(2) == 0 and StrategyTuning.tier_of(3) == 1 and StrategyTuning.tier_of(6) == 1 \
		and StrategyTuning.tier_of(7) == 2 and StrategyTuning.tier_of(11) == 2 and StrategyTuning.tier_of(12) == 3 \
		and StrategyTuning.tier_of(17) == 3 and StrategyTuning.tier_of(18) == 4 and StrategyTuning.tier_of(99) == 4,
		"tier_of boundaries")
	for id in ObstacleDefs.all():
		var def_id: StringName = (id as ObstacleDef).id
		check(StrategyTuning.role_of(def_id) != &"other", "every obstacle archetype has a material role (%s)" % def_id)
		check(StrategyTuning.points_of(def_id) > 0, "every obstacle archetype has base points (%s)" % def_id)


# ------------------------------------------------------------------ combo

var _t := 0.0

## Credits n base steps with a spark each, 0.4 s apart.
func _earn(c: ComboModel, n: int, travelled := 0.0) -> void:
	for i in n:
		_t += 0.4
		c.on_kill(1000 + int(_t * 100.0), 0, _t, travelled)


func _test_combo() -> void:
	var c := ComboModel.new()
	_t = 0.0
	check(c.multiplier() == 1 and c.steps == 0, "starts at x1, 0 steps")
	for pair in [[2, 1], [3, 2], [6, 2], [7, 3], [11, 3], [12, 4], [17, 4], [18, 5], [24, 5], [40, 5]]:
		var cc := ComboModel.new()
		_earn(cc, pair[0])
		check(cc.multiplier() == pair[1], "%d steps -> x%d (got x%d)" % [pair[0], pair[1], cc.multiplier()])
	var cap := ComboModel.new()
	_earn(cap, 40)
	check(cap.steps == StrategyTuning.STEP_CAP, "steps are capped at %d" % StrategyTuning.STEP_CAP)

	# cooldown: a second spark within 0.35 s earns nothing, at exactly 0.35 s it does
	c = ComboModel.new()
	check(c.on_kill(1, 0, 10.0, 0.0) == 1, "first kill credits a step")
	check(c.on_kill(2, 0, 10.2, 0.0) == 0, "kill 0.2 s later is inside the cooldown")
	check(c.on_kill(3, 0, 10.34, 0.0) == 0, "0.34 s is still inside the cooldown")
	check(c.on_kill(4, 0, 10.35, 0.0) == 1, "0.35 s later credits")
	check(c.steps == 2, "two credits so far")

	# pierce: +1 bonus only for the second kill of the SAME spark, never more than 2 per spark
	c = ComboModel.new()
	check(c.on_kill(1, 0, 5.0, 0.0) == 1 and c.on_kill(1, 1, 5.0, 0.0) == 1 and c.on_kill(1, 2, 5.0, 0.0) == 0, "a spark earns at most 2 steps")
	check(c.steps == 2, "pierce spark = 2 steps")
	check(c.on_kill(1, 1, 5.0, 0.0) == 0, "the pierce allowance cannot be reused")
	c = ComboModel.new()
	c.on_kill(1, 0, 5.0, 0.0)
	check(c.on_kill(2, 0, 5.1, 0.0) == 0, "cooldown refusal ...")
	check(c.on_kill(2, 1, 5.1, 0.0) == 0, "... also refuses that spark's pierce bonus (no base credit)")
	check(c.steps == 1, "steps unchanged")

	# miss halves (floor)
	for pair in [[7, 3], [3, 1], [1, 0], [12, 6], [24, 12], [0, 0]]:
		var m := ComboModel.new()
		_t = 0.0
		_earn(m, pair[0])
		m.on_miss()
		check(m.steps == pair[1], "miss: %d -> %d (got %d)" % [pair[0], pair[1], m.steps])
	# crash resets
	c = ComboModel.new()
	_t = 0.0
	_earn(c, 18)
	check(c.multiplier() == 5, "x5 before the crash")
	c.on_crash()
	check(c.steps == 0 and c.multiplier() == 1 and c.crashes == 1, "crash resets to 0 steps / x1")
	check(c.best_tier == 4 and c.best_steps == 18, "best tier / steps are remembered")

	# idle decay: one tier per 30 m without a credit
	c = ComboModel.new()
	_t = 0.0
	_earn(c, 13, 10.0)
	check(c.multiplier() == 4, "13 steps = x4")
	c.tick_travel(39.9)
	check(c.steps == 13, "29.9 m idle: nothing yet")
	c.tick_travel(40.0)
	check(c.steps == 7 and c.multiplier() == 3, "30 m idle: x4 -> start of x3 (7 steps)")
	c.tick_travel(70.0)
	check(c.steps == 3 and c.multiplier() == 2, "another 30 m: x3 -> start of x2")
	c.tick_travel(100.0)
	check(c.steps == 0, "another 30 m: x2 -> 0")
	c.tick_travel(1000.0)
	check(c.steps == 0, "stays at 0")
	c = ComboModel.new()
	_t = 0.0
	_earn(c, 2, 0.0)
	c.tick_travel(30.0)
	check(c.steps == 0, "x1 with 2 steps decays to 0 after the window")
	c = ComboModel.new()
	_t = 0.0
	_earn(c, 13, 0.0)
	c.tick_travel(95.0)    # a big jump applies each elapsed window in order
	check(c.steps == 0, "95 m gap = three windows: 13 -> 7 -> 3 -> 0 (got %d)" % c.steps)
	# a credit restarts the idle window
	c = ComboModel.new()
	_t = 0.0
	_earn(c, 13, 0.0)
	_earn(c, 1, 25.0)
	c.tick_travel(54.9)
	check(c.steps == 14, "credit at 25 m restarts the window (no decay at 54.9 m)")
	c.tick_travel(55.0)
	check(c.steps == 7, "decays 30 m after the last credit")


# ------------------------------------------------------------------ accuracy

func _test_accuracy() -> void:
	const R := AccuracyModel.Result
	var a := AccuracyModel.new()
	check(a.accuracy_permille() == 0 and a.fired == 0, "no shots -> 0 accuracy, no division error")
	# one spark damaging several obstacles = ONE hit
	var s1 := a.on_fire(-1)
	a.on_damage(s1)
	a.on_damage(s1)
	a.on_damage(s1)
	check(a.on_finish(s1) == R.HIT and a.hit == 1 and a.fired == 1, "a spark that damages 3 obstacles is one successful shot")
	check(a.on_finish(s1) == R.HIT and a.hit == 1, "finishing twice never double counts")
	a.on_damage(s1)
	check(a.hit == 1, "damage after the spark resolved is ignored")
	# plain miss
	var s2 := a.on_fire(-1)
	check(a.on_finish(s2) == R.MISS and a.miss == 1, "damaging nothing with no target = miss")
	check(a.on_finish(999) == R.NONE and a.fired == 2, "unknown spark ids are ignored")
	check(a.accuracy_permille() == 500, "1 hit / 2 shots = 500 permille")

	# VOID: target id captured at fire time, destroyed by a DIFFERENT spark after this one was fired
	a = AccuracyModel.new()
	var A := a.on_fire(5)
	var B := a.on_fire(5)
	a.on_damage(A)
	a.on_destroyed(5, A)
	check(a.on_finish(A) == R.HIT, "killer spark is a hit")
	check(a.on_finish(B) == R.VOID and a.void_count == 1, "second spark aimed at the destroyed target is void")
	check(a.valid_shots() == 1 and a.accuracy_permille() == 1000, "void shot is excluded from the denominator")
	check(a.miss == 0, "void is not also a miss")

	# NOT void: another obstacle was destroyed nearby, but this spark's own target was not
	a = AccuracyModel.new()
	A = a.on_fire(5)
	B = a.on_fire(7)
	a.on_damage(A)
	a.on_destroyed(5, A)
	a.on_finish(A)
	check(a.on_finish(B) == R.MISS, "an obstacle destroyed nearby never excuses a shot with a different target")
	# NOT void: no target captured
	a = AccuracyModel.new()
	A = a.on_fire(5)
	B = a.on_fire(-1)
	a.on_damage(A)
	a.on_destroyed(5, A)
	check(a.on_finish(B) == R.MISS, "no target id -> never void")
	# NOT void: the target was already dead when the spark was fired
	a = AccuracyModel.new()
	A = a.on_fire(5)
	a.on_damage(A)
	a.on_destroyed(5, A)
	B = a.on_fire(5)
	check(a.on_finish(B) == R.MISS, "target destroyed BEFORE the shot was fired -> miss")
	# NOT void: destroyed by the spark itself (it damaged something anyway = hit)
	a = AccuracyModel.new()
	A = a.on_fire(5)
	a.on_damage(A)
	a.on_destroyed(5, A)
	check(a.on_finish(A) == R.HIT, "own kill is a hit")
	# a spark that damaged something is a HIT even if its target was killed by another
	a = AccuracyModel.new()
	A = a.on_fire(5)
	B = a.on_fire(5)
	a.on_damage(A)
	a.on_destroyed(5, A)
	a.on_damage(B)     # B hit some other obstacle on its way
	check(a.on_finish(B) == R.HIT, "damaging anything beats void")
	# chain reaction victims attributed to the spark that detonated the mine
	a = AccuracyModel.new()
	A = a.on_fire(1)
	B = a.on_fire(9)
	a.on_damage(A)
	a.on_destroyed(1, A)
	a.on_destroyed(9, A)     # chain victim
	check(a.on_finish(B) == R.VOID, "a target destroyed by another spark's chain reaction makes this spark void")

	# void cap
	a = AccuracyModel.new()
	var killer := a.on_fire(100)
	a.on_damage(killer)
	var ids: Array[int] = []
	for i in 8:
		ids.append(a.on_fire(100))
	a.on_destroyed(100, killer)
	a.on_finish(killer)
	for id in ids:
		a.on_finish(id)
	check(a.void_count == StrategyTuning.VOID_CAP, "void shots are capped at %d" % StrategyTuning.VOID_CAP)
	check(a.void_overflow == 2 and a.miss == 2, "overflow void shots count as misses")

	# formula and rounding (floor)
	a = AccuracyModel.new()
	for i in 7:
		a.on_damage(a.on_fire(-1))
	a.hit = 0
	a = AccuracyModel.new()
	var plan := [R.HIT, R.HIT, R.HIT, R.HIT, R.HIT, R.HIT, R.HIT, R.MISS, R.MISS, R.MISS]
	for r in plan:
		var id := a.on_fire(-1)
		if r == R.HIT:
			a.on_damage(id)
		a.on_finish(id)
	check(a.accuracy_permille() == 700, "7 hits / 10 shots = 700")
	a = AccuracyModel.new()
	for r in [R.HIT, R.HIT, R.MISS]:
		var id2 := a.on_fire(-1)
		if r == R.HIT:
			a.on_damage(id2)
		a.on_finish(id2)
	check(a.accuracy_permille() == 666, "2/3 floors to 666")
	# finalize: sparks still in flight at the end resolve (as misses unless void/hit)
	a = AccuracyModel.new()
	A = a.on_fire(-1)
	B = a.on_fire(-1)
	a.on_damage(A)
	check(a.in_flight() == 2, "two sparks in flight")
	check(a.finalize() == 2 and a.in_flight() == 0 and a.hit == 1 and a.miss == 1, "finalize resolves in-flight sparks")
	check(a.resolved() == a.fired, "after finalize resolved == fired (formula = hit / (fired - void))")
	# determinism: the same event log gives identical counters
	var logs: Array = []
	for rep in 2:
		var d := AccuracyModel.new()
		var i1 := d.on_fire(3)
		var i2 := d.on_fire(3)
		var i3 := d.on_fire(-1)
		d.on_damage(i1)
		d.on_destroyed(3, i1)
		d.on_finish(i2)
		d.on_finish(i1)
		d.finalize()
		logs.append([d.fired, d.hit, d.miss, d.void_count, d.accuracy_permille()])
	check(logs[0] == logs[1], "same event log -> identical result")


# ------------------------------------------------------------------ recovery

func _test_recovery() -> void:
	var r := RecoveryModel.new()
	check(r.on_multiplier(2, 10.0) == 0, "x2 grants nothing")
	check(r.on_multiplier(3, 10.0) == 1, "x3 milestone: +1")
	check(r.on_multiplier(3, 20.0) == 0, "x3 again in the same segment: nothing")
	for i in 10:
		r.on_multiplier(1, 30.0)      # combo broken ...
		r.on_multiplier(3, 30.0 + i)  # ... and rebuilt, over and over
	check(r.skill_total == 1, "break + rebuild in the same segment never re-claims x3 (total %d)" % r.skill_total)
	check(r.on_multiplier(5, 50.0) == 2, "x5 milestone: +2 (x3 already claimed this segment)")
	check(r.on_multiplier(5, 60.0) == 0, "x5 again: nothing")
	check(r.on_multiplier(3, 99.9) == 0, "segment 0 ends at 100 m")
	check(r.on_multiplier(3, 100.0) == 1, "new segment: x3 claimable again")
	check(r.on_multiplier(5, 150.0) == 2, "new segment: x5 claimable again")
	check(r.skill_total == 6, "two segments x (1+2) = 6")
	# fresh run: jumping straight to x5 claims both milestones of that segment (max 3 per segment)
	r = RecoveryModel.new()
	check(r.on_multiplier(5, 5.0) == 3, "x5 in a fresh segment claims x3 and x5 = 3")
	check(r.on_multiplier(5, 6.0) == 0, "max 3 per segment")
	# cap over many segments
	r = RecoveryModel.new()
	var got: Array[int] = []
	for seg in 5:
		got.append(r.on_multiplier(5, seg * 100.0 + 1.0))
	check(got == [3, 3, 3, 3, 0], "milestones across segments are capped at 12 total: %s" % str(got))
	check(r.skill_total == 12 and r.remaining_skill() == 0, "cap reached")
	# the cap is shared by ALL skill sources
	r = RecoveryModel.new()
	check(r.grant_skill(&"obsidian_focus", 5) == 5, "grant 5")
	check(r.grant_skill(&"brass_safe", 5) == 5, "grant 5 more from another source")
	check(r.grant_skill(&"milestone", 5) == 2, "only 2 left of the shared cap of 12")
	check(r.grant_skill(&"obsidian_focus", 1) == 0, "nothing after the cap")
	check(r.skill_total == 12, "total never exceeds 12")
	var sum := 0
	for k in r.by_source:
		sum += r.by_source[k]
	check(sum == 12, "per-source ledger adds up to the total")
	check(r.grant_skill(&"x", 0) == 0 and r.grant_skill(&"x", -3) == 0, "zero or negative grants give nothing")
	# a milestone claimed while the cap is exhausted is spent: it cannot be claimed later
	r = RecoveryModel.new()
	r.grant_skill(&"a", 12)
	check(r.on_multiplier(3, 5.0) == 0, "no reward at the cap")
	check(r.on_multiplier(3, 6.0) == 0, "and the milestone stays claimed")


# ------------------------------------------------------------------ material rules

func _rules_kill(m: MaterialRules, uid: int, def_id: StringName, spark: int, now := 1.0, dist := 20.0, chain := false) -> Dictionary:
	m.on_hit(uid, now)
	return m.on_destroyed(uid, def_id, spark, now, dist, chain)


func _test_materials() -> void:
	# FROST: pierce enabler
	var m := MaterialRules.new()
	var k1 := _rules_kill(m, 1, &"frost_pane", 1)
	check(k1.valid and k1.step_index == 0 and k1.points == 10, "frost: base step, 10 points")
	var k2 := _rules_kill(m, 2, &"frost_pane", 1)
	check(k2.step_index == 1 and k2.points == 15, "frost then second kill by the same spark = pierce step, +5 points")
	var k3 := _rules_kill(m, 3, &"frost_pane", 1)
	check(k3.step_index == -1 and k3.points == 10, "a third kill by one spark earns no step")
	# pierce through frost into resin is allowed (resin is the terminator)
	m = MaterialRules.new()
	_rules_kill(m, 1, &"slider_gate", 7)
	var r2 := _rules_kill(m, 2, &"resin_wall", 7)
	check(r2.step_index == 1 and r2.points == 20, "frost -> resin pierce credited (15 + 5)")
	var r3 := _rules_kill(m, 3, &"frost_pane", 7)
	check(r3.step_index == -1, "nothing continues past resin")
	# RESIN first: terminates the chain
	m = MaterialRules.new()
	var rs := _rules_kill(m, 1, &"resin_wall", 8)
	var af := _rules_kill(m, 2, &"frost_pane", 8)
	check(rs.step_index == 0 and rs.points == 15, "resin: base step, 15 points")
	check(af.step_index == -1, "resin first: the next kill by that spark earns no pierce credit")
	# obsidian first: no pierce either
	m = MaterialRules.new()
	_rules_kill(m, 1, &"obsidian_slab", 9)
	check(_rules_kill(m, 2, &"frost_pane", 9).step_index == -1, "only frost enables pierce")
	# different sparks are independent
	m = MaterialRules.new()
	_rules_kill(m, 1, &"frost_pane", 1)
	check(_rules_kill(m, 2, &"frost_pane", 2).step_index == 0, "another spark starts its own chain")
	# duplicate events
	m = MaterialRules.new()
	var d1 := _rules_kill(m, 1, &"frost_pane", 1)
	var d2 := m.on_destroyed(1, &"frost_pane", 2, 1.0, 20.0)
	check(d1.valid and not d2.valid and d2.points == 0 and d2.step_index == -1 and d2.skill.is_empty(), "a second destroy event for the same obstacle is ignored")

	# OBSIDIAN: focus break
	m = MaterialRules.new()
	m.on_hit(10, 0.0)
	m.on_hit(10, 0.9)
	m.on_hit(10, 2.0)
	var o := m.on_destroyed(10, &"obsidian_slab", 1, 2.0, 15.0)
	check(o.skill.size() == 1 and o.skill[0].source == &"obsidian_focus" and o.skill[0].amount == 2, "obsidian: 3 hits within exactly 2.0 s = focus break +2")
	check(o.points == 30 and o.step_index == 0, "obsidian is worth 30 and 1 step")
	m = MaterialRules.new()
	m.on_hit(10, 0.0)
	m.on_hit(10, 1.0)
	m.on_hit(10, 2.01)
	check(m.on_destroyed(10, &"obsidian_slab", 1, 2.01, 15.0).skill.is_empty(), "obsidian: 2.01 s is too slow")
	m = MaterialRules.new()
	m.on_hit(10, 0.0)
	check(m.on_destroyed(10, &"obsidian_slab", 1, 0.0, 15.0).skill.is_empty(), "a single recorded hit is not a focus break")
	# focus reward only once even if destroy is reported twice (two projectiles)
	m = MaterialRules.new()
	m.on_hit(10, 0.0)
	m.on_hit(10, 0.5)
	var f1 := m.on_destroyed(10, &"obsidian_slab", 1, 0.5, 15.0)
	var f2 := m.on_destroyed(10, &"obsidian_slab", 2, 0.5, 15.0)
	check(f1.skill.size() == 1 and f2.skill.is_empty() and not f2.valid, "obsidian focus reward granted once")

	# BRASS: safe kill
	m = MaterialRules.new()
	check(_rules_kill(m, 1, &"brass_pendulum", 1, 1.0, 14.0).skill.size() == 1, "brass killed at 14.0 m = safe kill")
	m = MaterialRules.new()
	check(_rules_kill(m, 1, &"brass_pendulum", 1, 1.0, 13.99).skill.is_empty(), "brass at 13.99 m = no reward")
	m = MaterialRules.new()
	var b := _rules_kill(m, 1, &"brass_pendulum", 1, 1.0, 30.0)
	check(b.skill[0].source == &"brass_safe" and b.skill[0].amount == 1 and b.points == 25, "brass: +1 spark, 25 points")
	check(m.on_destroyed(1, &"brass_pendulum", 2, 1.0, 30.0).skill.is_empty(), "brass reward only once")

	# MINE: chain flag
	m = MaterialRules.new()
	check(_rules_kill(m, 1, &"ember_mine", 1, 1.0, 8.0).chain, "mine at 8.0 m detonates")
	m = MaterialRules.new()
	check(not _rules_kill(m, 1, &"ember_mine", 1, 1.0, 7.99).chain, "mine at 7.99 m does not")
	m = MaterialRules.new()
	var mc := _rules_kill(m, 1, &"ember_mine", 1, 1.0, 30.0, true)
	check(not mc.chain and mc.points == 10 and mc.step_index == -1, "a mine destroyed by a blast never detonates (no recursion), half points, no step")

	# CHAIN victims never earn rewards
	m = MaterialRules.new()
	var cv := _rules_kill(m, 1, &"brass_pendulum", 1, 1.0, 30.0, true)
	check(cv.skill.is_empty() and cv.step_index == -1 and cv.points == 12, "chain-destroyed brass: no refund, no step, half points")
	cv = _rules_kill(m, 2, &"frost_pane", 1, 1.0, 30.0, true)
	check(cv.points == 5, "chain-destroyed frost: 5 points")
	# a chain victim does not count as one of the detonating spark's kills (no pierce side effects)
	check(_rules_kill(m, 3, &"frost_pane", 1).step_index == 0, "chain victims do not use up the spark's step/pierce allowance")
	# unknown archetype
	m = MaterialRules.new()
	var u := m.on_destroyed(50, &"nonexistent", 1, 1.0, 10.0)
	check(u.valid and u.points == 0, "unknown archetype scores nothing but does not crash")


# ------------------------------------------------------------------ mine chain

func _cand(uid: int, role: StringName, pos: Vector3, alive := true) -> Dictionary:
	return {"uid": uid, "role": role, "pos": pos, "alive": alive}


func _test_mine_chain() -> void:
	var P := Vector3.ZERO
	var near := [_cand(1, &"frost", Vector3(1, 0, 0))]
	check(MineChain.victims(P, 7.99, near).is_empty(), "closer than 8 m: no blast")
	check(MineChain.victims(P, 8.0, near) == [1], "8 m or more: blast")
	# radius edge
	check(MineChain.victims(P, 20.0, [_cand(1, &"frost", Vector3(4.0, 0, 0))]) == [1], "victim exactly 4 m away is hit")
	check(MineChain.victims(P, 20.0, [_cand(1, &"frost", Vector3(4.01, 0, 0))]).is_empty(), "4.01 m is outside the blast")
	# limit 3 nearest, ties by uid
	var five := [_cand(5, &"frost", Vector3(3, 0, 0)), _cand(4, &"resin", Vector3(2, 0, 0)), _cand(3, &"brass", Vector3(1, 0, 0)),
		_cand(2, &"frost", Vector3(2, 0, 0)), _cand(1, &"frost", Vector3(0.5, 0, 0))]
	check(MineChain.victims(P, 20.0, five) == [1, 3, 2], "3 nearest victims, tie broken by uid: %s" % str(MineChain.victims(P, 20.0, five)))
	# protected / excluded
	var prot := [_cand(1, &"obsidian", Vector3(1, 0, 0)), _cand(2, &"pod", Vector3(0, 0, 0)), _cand(3, &"optional", Vector3(1, 1, 0)),
		_cand(4, &"frost", Vector3(1, 0, 0), false), _cand(5, &"other", Vector3(1, 0, 0))]
	check(MineChain.victims(P, 20.0, prot).is_empty(), "obsidian, seed pods, optional rewards, dead and unknown obstacles are never victims")
	check(MineChain.victims(P, 20.0, [_cand(2, &"pod", Vector3(0, 0, 0))]).is_empty(), "a seed pod at the blast centre survives")
	# nearby mines: valid victims, destroyed silently
	var two_mines := [_cand(7, &"mine", Vector3(3, 0, 0)), _cand(8, &"mine", Vector3(6, 0, 0)), _cand(9, &"frost", Vector3(1, 0, 0))]
	var vic := MineChain.victims(P, 20.0, two_mines)
	check(vic == [9, 7], "a mine inside the radius is a victim, one outside is not (no recursion): %s" % str(vic))
	var rules := MaterialRules.new()
	var res := rules.on_destroyed(7, &"ember_mine", 1, 1.0, 20.0, true)
	check(res.valid and not res.chain, "a mine hit by a blast does not detonate")
	# a whole row of mines 3 m apart: exactly one detonation, victims limited to the 3 nearest
	var row: Array = []
	for i in 6:
		row.append(_cand(20 + i, &"mine", Vector3(3.0 * (i + 1), 0, 0)))
	check(MineChain.victims(P, 20.0, row) == [20], "a row of mines: only the one within 4 m is caught, the rest are untouched")
	# determinism / no mutation of the candidate list
	var before := five.duplicate(true)
	MineChain.victims(P, 20.0, five)
	check(five == before, "victims() does not modify its input")
	check(MineChain.victims(P, 20.0, five) == MineChain.victims(P, 20.0, five), "deterministic")


# ------------------------------------------------------------------ reward ledger

func _test_ledger() -> void:
	var l := RewardLedger.new()
	check(l.claim(1, &"a") and not l.claim(1, &"a"), "a reward kind is claimable once per obstacle")
	check(l.claim(1, &"b") and l.claim(2, &"a"), "different kinds / obstacles are independent")
	check(l.has(1, &"a") and not l.has(3, &"a"), "has()")
	check(l.size() == 3, "ledger size")
	var m := MaterialRules.new()
	var total := 0
	for spark in 5:        # five projectiles all report the same obstacle's destruction
		var r := m.on_destroyed(77, &"brass_pendulum", spark + 1, 1.0, 40.0)
		if r.valid:
			total += r.points
			for s in r.skill:
				total += int(s.amount) * 1000
	check(total == 25 + 1000, "five projectiles on one brass pendulum: points once, refund once")


# ------------------------------------------------------------------ rating

func _test_rating() -> void:
	var S := RatingModel.stars
	check(S.call(false, 1000, 30, 5, 1000, 0) == 0, "not finished = 0 stars")
	check(S.call(true, 0, 0, 1, 0, 9) == 1, "finishing = 1 star")
	check(S.call(true, 549, 20, 3, 0, 0) == 1, "54.9% accuracy: 1 star")
	check(S.call(true, 550, 20, 3, 0, 0) == 2, "55.0% + x3: 2 stars")
	check(S.call(true, 550, 20, 2, 0, 0) == 1, "55.0% but only x2: 1 star")
	check(S.call(true, 550, 11, 3, 0, 0) == 1, "fewer than 12 valid shots can't earn 2 stars")
	check(S.call(true, 550, 12, 3, 0, 0) == 2, "12 valid shots is enough")
	check(S.call(true, 750, 12, 4, 250, 3) == 3, "3 stars at the exact thresholds")
	check(S.call(true, 749, 12, 4, 250, 3) == 2, "74.9%: 2 stars")
	check(S.call(true, 750, 12, 3, 250, 3) == 2, "best x3: 2 stars")
	check(S.call(true, 750, 12, 4, 249, 3) == 2, "efficiency 24.9%: 2 stars")
	check(S.call(true, 750, 12, 4, 250, 4) == 2, "4 crashes: 2 stars")
	check(S.call(true, 1000, 11, 5, 900, 0) == 1, "11 valid shots: never above 1 star")
	check(RatingModel.efficiency_permille(8, 25, 7) == 250, "efficiency = left * 1000 / (start + recovered)")
	check(RatingModel.efficiency_permille(0, 25, 0) == 0 and RatingModel.efficiency_permille(-3, 25, 0) == 0, "efficiency floors at 0")
	check(RatingModel.efficiency_permille(25, 25, 0) == 1000, "efficiency 100%")


# ------------------------------------------------------------------ interactions (several mechanics together)

func _kill(st: StrategyState, spark: int, uid: int, def_id: StringName, now: float, dist := 20.0, trav := 0.0,
		pos := Vector3.ZERO, cands: Array = []) -> Dictionary:
	st.on_damage(spark, uid, now)
	return st.on_destroyed(spark, uid, def_id, now, dist, trav, pos, cands)


func _c(uid: int, def_id: StringName, pos: Vector3) -> Dictionary:
	return {"uid": uid, "def_id": def_id, "role": StrategyTuning.role_of(def_id), "pos": pos, "alive": true}


func _test_interactions() -> void:
	# pierce + combo cooldown: the pierce bonus is exempt from the cooldown, the next spark is not
	var st := StrategyState.new()
	var s1 := st.on_fire(-1)
	_kill(st, s1, 1, &"frost_pane", 5.0)
	var pk := _kill(st, s1, 2, &"frost_pane", 5.0)
	check(pk.pierce and st.combo.steps == 2 and st.pierces == 1, "pierce spark = 2 steps in the same instant")
	var s2 := st.on_fire(-1)
	var nk := _kill(st, s2, 3, &"frost_pane", 5.1)
	check(nk.steps == 0 and st.combo.steps == 2, "the next spark 0.1 s later is inside the cooldown (no step)")
	check(nk.points == 10 * 1, "points are still awarded (x1) without a step")
	st.on_spark_finished(s1)
	st.on_spark_finished(s2)
	check(st.accuracy.hit == 2 and st.accuracy.miss == 0, "both sparks are hits")

	# mine chain + accuracy unchanged + pods safe
	st = StrategyState.new()
	var sp := st.on_fire(10)
	var s9 := st.on_fire(11)    # in flight, aimed at a future chain victim
	var cands := [_c(11, &"frost_pane", Vector3(1, 0, 0)), _c(12, &"resin_wall", Vector3(2, 0, 0)), _c(13, &"seed_pod", Vector3(0.5, 0, 0)),
		_c(14, &"obsidian_slab", Vector3(1, 1, 0)), _c(15, &"ember_mine", Vector3(3, 0, 0)), _c(16, &"brass_pendulum", Vector3(3.5, 0, 0)),
		_c(17, &"frost_pane", Vector3(9, 0, 0))]
	var mk := _kill(st, sp, 10, &"ember_mine", 3.0, 20.0, 0.0, Vector3.ZERO, cands)
	check(mk.victims == [11, 12, 15], "blast: 3 nearest eligible victims, never pod/obsidian/far: %s" % str(mk.victims))
	check(mk.steps == 1 and st.combo.steps == 1, "mine + victims earn exactly ONE step")
	check(mk.points == 20 + 5 + 7 + 10, "points = mine 20 + victims half (5 + 7 + 10)")
	st.on_spark_finished(sp)
	check(st.accuracy.fired == 2 and st.accuracy.hit == 1 and st.accuracy.miss == 0, "chain victims do not change shot counts (2 fired, 1 hit, 0 miss)")
	check(st.chain_blasts == 1 and st.chain_victims == 3, "one detonation, three victims")
	# a victim mine does not set off another blast, a later spark cannot re-score a victim
	var again := st.on_destroyed(sp, 15, &"ember_mine", 3.1, 20.0, 0.0, Vector3(3, 0, 0), cands)
	check(not again.valid and st.chain_blasts == 1, "chain-destroyed mine cannot be destroyed (or blast) again")
	check(st.on_spark_finished(s9) == AccuracyModel.Result.VOID, "a spark aimed at a chain victim is void")

	# void + combo: void never halves; a real miss does
	st = StrategyState.new()
	var a := st.on_fire(1)
	var b := st.on_fire(1)
	var c := st.on_fire(-1)
	for i in 3:
		st.combo.on_kill(100 + i, 0, 1.0 + i, 0.0)   # 3 steps = x2
	_kill(st, a, 1, &"frost_pane", 9.0)
	check(st.combo.steps == 4, "4 steps")
	st.on_spark_finished(b)
	check(st.combo.steps == 4 and st.accuracy.void_count == 1, "void shot does not touch the combo")
	st.on_spark_finished(c)
	check(st.combo.steps == 2 and st.accuracy.miss == 1, "a real miss halves it")

	# crash is not a spark: a spark aimed at a crashed-into obstacle is a plain miss
	st = StrategyState.new()
	var d1 := st.on_fire(7)
	st.on_crash(7, &"frost_pane")
	check(st.on_spark_finished(d1) == AccuracyModel.Result.MISS, "crash-destroyed target never makes a spark void")
	check(st.combo.crashes == 1, "crash counted")

	# crash during the obsidian focus window: no later reward for that slab, combo reset
	st = StrategyState.new()
	var o1 := st.on_fire(5)
	st.on_damage(o1, 5, 0.0)
	st.combo.on_kill(99, 0, 0.0, 0.0)
	st.on_crash(5, &"obsidian_slab")
	var late := st.on_destroyed(o1, 5, &"obsidian_slab", 0.5, 15.0, 0.0)
	check(not late.valid and late.sparks == 0 and st.points == 0, "slab removed by a crash: no focus reward, no points afterwards")
	check(st.combo.steps == 0, "crash reset the combo")

	# focus break gives sparks AND step; at the skill cap the sparks stop but step + points remain
	st = StrategyState.new()
	st.recovery.grant_skill(&"test", 12)
	var f1 := st.on_fire(5)
	st.on_damage(f1, 5, 0.0)
	st.on_damage(f1, 5, 0.5)
	var fb := _kill(st, f1, 5, &"obsidian_slab", 1.0)
	check(fb.sparks == 0 and fb.steps == 1 and fb.points == 30, "at the cap: no refund, step and points still awarded")
	check(st.recovery.skill_total == 12, "cap holds")

	# efficiency uses recovered sparks (pod rewards + skill) but accuracy ignores them
	st = StrategyState.new()
	st.on_ammo_reward(5)
	st.recovery.grant_skill(&"x", 2)
	var rs := st.finish_run(true, 14, 25)
	check(rs.efficiency_pm == 14000 / 32 and rs.fired == 0 and rs.accuracy_pm == 0, "recovered sparks shape efficiency, never the shot counts")
	check(rs.stars == 1, "0 valid shots: 1 star at most")


# ------------------------------------------------------------------ exploit tests

func _test_exploits() -> void:
	# spam-fire at one pane: 1 kill, 6 voids (cap), the rest are misses that halve the combo
	var st := StrategyState.new()
	var ids: Array[int] = []
	for i in 10:
		ids.append(st.on_fire(1))
	for i in 3:
		st.combo.on_kill(200 + i, 0, 1.0 + i, 0.0)       # a built-up x2 combo (3 steps)
	_kill(st, ids[0], 1, &"frost_pane", 10.0)
	for i in 10:
		st.on_spark_finished(ids[i])
	check(st.accuracy.void_count == 6 and st.accuracy.miss == 3 and st.accuracy.hit == 1, "spam at one pane: 1 hit, 6 void (cap), 3 misses")
	check(st.accuracy.accuracy_permille() == 250, "accuracy 1 / (10 - 6) = 25.0%")
	check(st.combo.steps < 4, "spam halved the combo instead of growing it (steps %d)" % st.combo.steps)

	# a deliberate 3-spark volley on one obsidian slab is not punished
	st = StrategyState.new()
	var v1 := st.on_fire(5)
	var v2 := st.on_fire(5)
	var v3 := st.on_fire(5)
	st.on_damage(v1, 5, 1.0)
	st.on_damage(v2, 5, 1.2)
	var vk := _kill(st, v3, 5, &"obsidian_slab", 1.4)
	for v in [v1, v2, v3]:
		st.on_spark_finished(v)
	check(st.accuracy.hit == 3 and st.accuracy.miss == 0 and st.accuracy.void_count == 0, "3-spark volley: 3 hits")
	check(st.combo.steps == 1 and vk.sparks == 2, "one step for the slab (not three) and one focus reward")
	# a 4th spark arriving after the slab broke is void, not a miss
	var v4 := st.on_fire(5)
	check(st.on_spark_finished(v4) == AccuracyModel.Result.MISS, "fired AFTER the slab was destroyed: plain miss (aim target was already dead)")
	st = StrategyState.new()
	v1 = st.on_fire(5)
	v2 = st.on_fire(5)
	v3 = st.on_fire(5)
	var v4b := st.on_fire(5)
	st.on_damage(v1, 5, 1.0)
	st.on_damage(v2, 5, 1.1)
	_kill(st, v3, 5, &"obsidian_slab", 1.2)
	st.on_spark_finished(v4b)
	check(st.accuracy.void_count == 1, "an in-flight 4th spark whose slab broke is void")

	# firing at the same pod again and again cannot repeat its reward or step
	st = StrategyState.new()
	var p1 := st.on_fire(9)
	var r1 := _kill(st, p1, 9, &"seed_pod", 2.0)
	var p2 := st.on_fire(9)
	var r2 := st.on_destroyed(p2, 9, &"seed_pod", 2.05, 20.0, 0.0)
	check(r1.valid and r1.steps == 1 and not r2.valid, "a pod is worth one step, once")
	check(st.points == 10, "pod points once")

	# the same segment milestone cannot be farmed by crash + rebuild
	st = StrategyState.new()
	var t := 0.0
	var uid := 1000
	var total_sparks := 0
	for cycle in 6:
		for i in 7:                         # 7 steps = x3
			t += 0.5
			uid += 1
			var sid := st.on_fire(-1)
			total_sparks += _kill(st, sid, uid, &"frost_pane", t, 20.0, 10.0).sparks
		st.on_crash(uid + 5000, &"frost_pane")
	check(total_sparks == 1, "6 break/rebuild cycles in one segment pay the x3 milestone once (got %d)" % total_sparks)

	# chain victims cannot be used to farm steps
	st = StrategyState.new()
	var cands: Array = []
	for i in 3:
		cands.append(_c(30 + i, &"frost_pane", Vector3(1 + i * 0.5, 0, 0)))
	var ms := st.on_fire(1)
	_kill(st, ms, 1, &"ember_mine", 4.0, 20.0, 0.0, Vector3.ZERO, cands)
	check(st.combo.steps == 1 and st.chain_victims == 3, "3 chain victims = still 1 step")

	# duplicate events from overlapping projectiles in one frame
	st = StrategyState.new()
	var q1 := st.on_fire(4)
	var q2 := st.on_fire(4)
	st.on_damage(q1, 4, 1.0)
	st.on_damage(q2, 4, 1.0)
	var k1 := st.on_destroyed(q1, 4, &"brass_pendulum", 1.0, 30.0, 0.0)
	var k2 := st.on_destroyed(q2, 4, &"brass_pendulum", 1.0, 30.0, 0.0)
	check(k1.valid and k1.sparks == 1 and not k2.valid and k2.sparks == 0, "two projectiles, one brass pendulum: one reward")
	st.on_spark_finished(q1)
	st.on_spark_finished(q2)
	check(st.accuracy.hit == 2, "both sparks did damage = two hits")

	# skill refunds from every source together never exceed the cap over a long run
	st = StrategyState.new()
	var uidn := 5000
	for seg in 8:
		for i in 18:
			uidn += 1
			var s := st.on_fire(-1)
			st.on_damage(s, uidn, seg * 100.0 + i)
			st.on_destroyed(s, uidn, &"frost_pane", seg * 100.0 + i * 0.5, 20.0, seg * 100.0 + 1.0 + i)
		for k in 3:
			uidn += 1
			var s2 := st.on_fire(-1)
			st.on_damage(s2, uidn, 1.0)
			st.on_destroyed(s2, uidn, &"brass_pendulum", seg * 100.0 + 60.0 + k, 40.0, seg * 100.0 + 60.0)
	check(st.recovery.skill_total <= StrategyTuning.SKILL_CAP, "combined skill refunds stay <= 12 (got %d)" % st.recovery.skill_total)
	check(st.recovery.skill_total == 12, "the cap is actually reached by a strong run (got %d)" % st.recovery.skill_total)


# ------------------------------------------------------------------ whole-state determinism

func _scripted_run(seed_: int) -> String:
	# an event log generated by a local seeded generator (test-side only); the models have no RNG
	var g := RandomNumberGenerator.new()
	g.seed = seed_
	var st := StrategyState.new()
	var defs: Array[StringName] = [&"frost_pane", &"resin_wall", &"obsidian_slab", &"brass_pendulum", &"ember_mine", &"seed_pod", &"prism_spinner", &"slider_gate"]
	var open: Array[int] = []
	var uid := 1
	var now := 0.0
	var trav := 0.0
	for step in 600:
		now += g.randf_range(0.05, 0.6)
		trav += g.randf_range(0.5, 6.0)
		st.tick(trav)
		var roll := g.randf()
		if roll < 0.5:
			var tgt := uid if g.randf() < 0.5 else -1
			open.append(st.on_fire(tgt))
		elif roll < 0.8 and not open.is_empty():
			var sid: int = open[g.randi() % open.size()]
			uid += 1
			var def: StringName = defs[g.randi() % defs.size()]
			st.on_damage(sid, uid, now)
			st.on_destroyed(sid, uid, def, now, g.randf_range(2.0, 40.0), trav, Vector3.ZERO, [_c(uid + 1, &"frost_pane", Vector3(1, 0, 0))])
		elif roll < 0.95 and not open.is_empty():
			var idx := g.randi() % open.size()
			st.on_spark_finished(open[idx])
			open.remove_at(idx)
		else:
			st.on_crash(uid + 100000 + step, &"frost_pane")
	var res := st.finish_run(true, 9, 25)
	return "%s|%s|%d|%d" % [st.snapshot(), str(res), st.recovery.skill_total, st.accuracy.accuracy_permille()]


func _test_state_determinism() -> void:
	for seed_ in [1, 2, 3, 42]:
		var a := _scripted_run(seed_)
		var b := _scripted_run(seed_)
		check(a == b, "seed %d: identical event log -> identical points/accuracy/stars" % seed_)
	check(_scripted_run(1) != _scripted_run(2), "different logs give different results (the check is not vacuous)")
	# invariants over many random logs
	for seed_ in range(10, 30):
		var g := RandomNumberGenerator.new()
		g.seed = seed_
		var st := StrategyState.new()
		var open: Array[int] = []
		var uid := 1
		var now := 0.0
		var trav := 0.0
		var last_points := 0
		var ok := true
		for step in 400:
			now += g.randf_range(0.02, 0.5)
			trav += g.randf_range(0.2, 5.0)
			st.tick(trav)
			var roll := g.randf()
			if roll < 0.5:
				open.append(st.on_fire(uid if g.randf() < 0.6 else -1))
			elif roll < 0.8 and not open.is_empty():
				uid += 1
				var sid: int = open[g.randi() % open.size()]
				st.on_damage(sid, uid, now)
				st.on_destroyed(sid, uid, [&"frost_pane", &"obsidian_slab", &"brass_pendulum", &"ember_mine", &"seed_pod"][g.randi() % 5], now, g.randf_range(0.0, 40.0), trav)
			elif roll < 0.95 and not open.is_empty():
				var i := g.randi() % open.size()
				st.on_spark_finished(open[i])
				open.remove_at(i)
			else:
				st.on_crash(uid + 100000 + step, &"frost_pane")
			ok = ok and st.points >= last_points and st.combo.steps >= 0 and st.combo.steps <= StrategyTuning.STEP_CAP \
				and st.recovery.skill_total <= StrategyTuning.SKILL_CAP and st.accuracy.void_count <= StrategyTuning.VOID_CAP \
				and st.accuracy.accuracy_permille() <= 1000 and st.accuracy.resolved() <= st.accuracy.fired
			last_points = st.points
		check(ok, "invariants hold for random event log %d (points monotonic, steps<=24, skill<=12, void<=6, accuracy<=100%%)" % seed_)


func _test_pacing_knobs() -> void:
	# G6 pacing knobs: the shipped profile is neutral except for the approved last-row margin
	var prev := Pacing.active
	Pacing.active = &"current"
	check(is_equal_approx(Pacing.last_margin(), 10.0), "shipped profile: last obstacle row 10 m before the end")
	check(is_equal_approx(Pacing.gap(15.0, -50.0), 15.0) and is_equal_approx(Pacing.gap(15.0, -450.0), 15.0), "shipped profile: row gaps unscaled in every chamber")
	check(is_equal_approx(Pacing.weight_mult(-300.0, &"_mine"), 1.0), "shipped profile: pattern weights unscaled")
	check(is_equal_approx(Pacing.resin_pod_chance(-100.0), 0.8) and is_equal_approx(Pacing.resin_pod_chance(-450.0), 0.8), "shipped profile: 80% of resin walls keep a pod behind them (the original value)")
	Pacing.profiles[&"_t"] = {"gap_scale": [1.0, 1.0, 1.0, 0.5], "last_margin": 25.0, "weight": [{}, {}, {}, {&"_mine": 2.0}], "resin_pod": [1.0, 1.0, 1.0, 0.5]}
	Pacing.active = &"_t"
	check(is_equal_approx(Pacing.gap(16.0, -450.0), 8.0) and is_equal_approx(Pacing.gap(16.0, -50.0), 16.0), "a profile can scale one chamber's row gap")
	check(is_equal_approx(Pacing.weight_mult(-450.0, &"_mine"), 2.0) and is_equal_approx(Pacing.weight_mult(-50.0, &"_mine"), 1.0), "a profile can weight one chamber's patterns")
	check(is_equal_approx(Pacing.resin_pod_chance(-450.0), 0.4) and is_equal_approx(Pacing.resin_pod_chance(-50.0), 0.8), "a profile can change the reward-behind-resin chance per chamber")
	Pacing.profiles.erase(&"_t")
	Pacing.active = prev
