extends SceneTree
## Locks the approved Phase 3 gameplay values. Any change to one of these constants fails this test, so a balance change
## cannot slip in silently (it must be reported with evidence and approved first).
## Run: Godot --headless --path . -s tests/phase3_values_lock.gd
var failed := 0
var passed := 0


func check(c: bool, msg: String) -> void:
	if c:
		passed += 1
	else:
		failed += 1
		print("  FAIL ", msg)


func _initialize() -> void:
	# ammo economy (Variant D, approved at Checkpoint 3)
	check(Config.START_BALLS == 10, "10 starting sparks")
	check(Config.CRYSTAL_BONUS == 5, "seed pod +5")
	var pen := {&"frost_pane": 5, &"slider_gate": 5, &"resin_wall": 5, &"obsidian_slab": 9, &"ember_mine": 11, &"brass_pendulum": 8}
	for id in pen:
		check(ObstacleDefs.get_def(id).penalty == pen[id], "%s crash penalty %d" % [id, pen[id]])
	check(Config.HIT_PENALTY == 5, "a standard crash costs 5 sparks (was 8)")
	var orig := {&"obsidian_slab": 12, &"ember_mine": 15, &"brass_pendulum": 10}   # the standard panes now use HIT_PENALTY 5
	for id in orig:
		check(ObstacleDefs.get_def(id).penalty == int(roundf(orig[id] * 0.75)), "%s penalty is exactly round(original x 0.75)" % id)
	check(ObstacleDefs.get_def(&"prism_spinner").reward_ammo == 3, "spinner +3")
	check(ObstacleDefs.get_def(&"pulse_bloom").reward_ammo == 2, "bloom +2")
	check(ObstacleDefs.get_def(&"seed_pod").reward_ammo == 5, "pod +5")
	# combo
	check(Array(StrategyTuning.TIER_STEPS) == [0, 3, 7, 12, 18], "combo tiers x1..x5 at 0/3/7/12/18 steps")
	check(StrategyTuning.STEP_CAP == 24, "step cap 24")
	check(is_equal_approx(StrategyTuning.STEP_COOLDOWN, 0.35), "step cooldown 0.35 s")
	check(is_equal_approx(StrategyTuning.IDLE_WINDOW_M, 30.0), "idle window 30 m (one tier)")
	check(StrategyTuning.PIERCE_BONUS_POINTS == 5, "pierce bonus 5 points")
	# accuracy
	check(StrategyTuning.VOID_CAP == 6, "void cap 6")
	# recovery
	check(is_equal_approx(StrategyTuning.SEGMENT_M, 100.0), "milestone segment 100 m")
	check(StrategyTuning.MILESTONE_REWARD == {3: 1, 5: 2}, "milestones x3 -> +1, x5 -> +2")
	check(StrategyTuning.SKILL_CAP == 12, "shared skill-refund cap 12")
	# materials
	check(is_equal_approx(StrategyTuning.OBSIDIAN_FOCUS_WINDOW, 2.0) and StrategyTuning.OBSIDIAN_FOCUS_REWARD == 2, "obsidian focus: 2.0 s window, +2")
	check(is_equal_approx(StrategyTuning.BRASS_SAFE_DIST, 14.0) and StrategyTuning.BRASS_SAFE_REWARD == 1, "brass safe kill: >=14 m, +1")
	check(is_equal_approx(StrategyTuning.MINE_CHAIN_MIN_DIST, 8.0) and is_equal_approx(StrategyTuning.MINE_RADIUS, 4.0) and StrategyTuning.MINE_MAX_VICTIMS == 3, "mine: >=8 m, radius 4 m, 3 victims")
	# stars
	check(StrategyTuning.STAR2_ACCURACY_PM == 550 and StrategyTuning.STAR3_ACCURACY_PM == 750, "star accuracy thresholds 55% / 75%")
	check(StrategyTuning.STAR_MIN_VALID_SHOTS == 12, "stars need >= 12 valid shots")
	check(StrategyTuning.STAR2_MULT == 3 and StrategyTuning.STAR3_MULT == 4, "stars: best multiplier x3 / x4")
	check(StrategyTuning.STAR3_EFFICIENCY_PM == 250 and StrategyTuning.STAR3_MAX_CRASHES == 3, "3 stars: efficiency >= 25%, <= 3 crashes")
	# base points
	var pts := {&"frost_pane": 10, &"slider_gate": 10, &"resin_wall": 15, &"obsidian_slab": 30, &"brass_pendulum": 25, &"ember_mine": 20, &"prism_spinner": 20, &"pulse_bloom": 15, &"seed_pod": 10}
	for id in pts:
		check(StrategyTuning.points_of(id) == pts[id], "%s base points %d" % [id, pts[id]])
	# distance score / speed (must be untouched)
	check(is_equal_approx(Config.BASE_SPEED, 8.0) and is_equal_approx(Config.MAX_SPEED, 20.0), "speed range 8..20 (score-driven, unchanged)")
	check(is_equal_approx(Config.LEVEL_LENGTH, 500.0), "level length 500 m")
	# approved pacing: only the last-row margin differs from Phase 2.2; everything else neutral
	Pacing.active = &"current"
	check(is_equal_approx(Pacing.last_margin(), 10.0), "last obstacle row 10 m before the end (approved)")
	for z in [-50.0, -200.0, -300.0, -450.0]:
		check(is_equal_approx(Pacing.gap(15.0, z), 15.0) and is_equal_approx(Pacing.weight_mult(z, &"_mine"), 1.0) and is_equal_approx(Pacing.resin_pod_chance(z), 0.8), "chamber at z=%d: gaps, pattern weights and reward chance are the Phase 2.2 values" % int(z))
	# spawner pattern table (unlock distances and weights)
	var want := [[&"_frost_wall", 0.0, 4.0], [&"_bloom_cluster", 30.0, 1.5], [&"_resin_gate", 40.0, 3.0], [&"_flank_pair", 55.0, 2.0], [&"_slider", 70.0, 2.5],
		[&"_spinner_bonus", 90.0, 2.0], [&"_obsidian", 130.0, 3.0], [&"_mine", 170.0, 2.5], [&"_pendulum", 230.0, 2.5]]
	var ok := ObstacleSpawner.PATTERNS.size() == want.size()
	for i in want.size():
		if ok:
			var p: Dictionary = ObstacleSpawner.PATTERNS[i]
			ok = p.fn == want[i][0] and is_equal_approx(p.unlock, want[i][1]) and is_equal_approx(p.weight, want[i][2])
	check(ok, "spawner pattern table (unlock distances and weights) unchanged")
	print("phase 3 values lock: %d checks passed, %d failed" % [passed, failed])
	print("PHASE3_VALUES_LOCK PASS" if failed == 0 else "PHASE3_VALUES_LOCK FAIL")
	quit(failed)
