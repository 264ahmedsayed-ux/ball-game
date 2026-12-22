extends SceneTree
## Calibration bots for the Phase 3 strategy layer. Replays the REAL generated levels of 8 seeds with
## scripted players of fixed skill p (probability that one spark hits what it is aimed at) and prints
## stars / accuracy / combo / ammunition, plus a per-chamber budget table. The bot's own randomness
## is a local seeded generator (test side only); the strategy models use none.
## Run: Godot --headless --path . -s tests/phase3_bot.gd
const SEEDS := [1, 2, 3, 21, 22, 100, 777, 12345]
const SKILLS := [1.0, 0.85, 0.7, 0.55, 0.4, 0.2]
var failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _level(seed_: int) -> Array:
	var main: Node = load("res://main.tscn").instantiate()
	main.endless = false   # these tests use the original single 500 m level
	main.obstacles_harmless = false
	main.autostart = false
	main.fixed_seed = seed_
	root.add_child(main)
	await process_frame
	var seen := {}
	var out: Array = []
	var z := 0.0
	while z > -Config.LEVEL_LENGTH - 20.0:
		main.world.update(z, 0.0, 0.0)
		for o in main.field.obstacles:
			if not seen.has(o):
				seen[o] = true
				out.append({"id": o.def.id, "pos": Vector3(o.base.x, o.base.y, o.z), "uid": out.size() + 1, "cat": o.category})
		z -= 2.0
	main.queue_free()
	await process_frame
	out.sort_custom(func(a, b): return a.pos.z > b.pos.z)
	return out


func _sim(level: Array, p: float, seed_: int) -> Dictionary:
	var g := RandomNumberGenerator.new()
	g.seed = seed_ * 7919 + int(p * 1000.0)
	var st := StrategyState.new()
	var sparks := Config.START_BALLS
	var alive := {}
	for o in level:
		alive[o.uid] = true
	var finished := true
	var end_dist := Config.LEVEL_LENGTH
	for o in level:
		if not alive[o.uid]:
			continue
		var d := -float(o.pos.z)
		var def := ObstacleDefs.get_def(o.id)
		var now := d / 12.0
		st.tick(d)
		var cat: int = o.cat   # instance category (see ObstacleSpawner: off-path frost panes are OPTIONAL)
		var engage := true
		if cat == ObstacleDef.Category.COLLECTIBLE:
			engage = g.randf() < p
		elif cat == ObstacleDef.Category.OPTIONAL:
			engage = g.randf() < p * 0.6
		if not engage:
			continue
		var need := def.hp
		var hits := 0
		var attempts := 0
		var must := cat == ObstacleDef.Category.MANDATORY or cat == ObstacleDef.Category.HAZARD
		var max_attempts := need + 2 if must else need + 1
		var dist_ahead := 28.0
		while hits < need and attempts < max_attempts:
			if sparks <= 0:
				break
			sparks -= 1
			attempts += 1
			var t := now + attempts * 0.3
			var sid := st.on_fire(o.uid)
			if g.randf() < p:
				st.on_damage(sid, o.uid, t)
				hits += 1
				if hits >= need:
					var cands: Array = []
					if o.id == &"ember_mine":
						for q in level:
							if q.uid != o.uid and alive[q.uid] and absf(q.pos.z - o.pos.z) <= StrategyTuning.MINE_RADIUS:
								cands.append({"uid": q.uid, "def_id": q.id, "role": StrategyTuning.role_of(q.id), "pos": q.pos, "alive": true})
					var r := st.on_destroyed(sid, o.uid, o.id, t, dist_ahead, d, o.pos, cands)
					sparks += r.sparks
					for v in r.victims:
						alive[v] = false
					if def.reward_ammo > 0:
						sparks += def.reward_ammo
						st.on_ammo_reward(def.reward_ammo)
					alive[o.uid] = false
			st.on_spark_finished(sid)
		if sparks <= 0 and hits < need:
			finished = false
			end_dist = d
			break
		if hits < need and must:
			sparks = maxi(0, sparks - def.penalty)    # crash
			st.on_crash(o.uid, o.id)
			alive[o.uid] = false
			if sparks <= 0:
				finished = false
				end_dist = d
				break
	var res := st.finish_run(finished, sparks, Config.START_BALLS)
	res["end_dist"] = end_dist
	res["sparks_left"] = sparks
	res["finished"] = finished
	return res


func _run() -> void:
	var levels := {}
	for s in SEEDS:
		levels[s] = await _level(s)
	print("levels: ", ", ".join(SEEDS.map(func(s): return "%d:%d obstacles" % [s, levels[s].size()])))
	print("skill | finished | stars(0/1/2/3) | accuracy | best x | sparks left | skill refunds | pod+opt ammo | avg end m")
	var summary := {}
	for p in SKILLS:
		var fin := 0
		var stars := [0, 0, 0, 0]
		var acc := 0.0
		var bm := 0.0
		var left := 0.0
		var skill := 0.0
		var ammo := 0.0
		var endd := 0.0
		for s in SEEDS:
			var r: Dictionary = _sim(levels[s], p, s)
			fin += 1 if r.finished else 0
			stars[r.stars] += 1
			acc += r.accuracy_pm
			bm += r.best_mult
			left += r.sparks_left
			skill += r.skill_recovered
			ammo += r.ammo_rewards
			endd += r.end_dist
		var n := float(SEEDS.size())
		print("%.2f  | %d/%d | %s | %5.1f%% | x%.1f | %4.1f | %4.1f | %4.1f | %5.0f" % [p, fin, SEEDS.size(), str(stars), acc / n / 10.0, bm / n, left / n, skill / n, ammo / n, endd / n])
		summary[p] = {"fin": fin, "stars": stars, "left": left / n}
	# per-chamber budget (obstacles by chamber, averaged over the seeds)
	print("chamber budget (average per seed): chamber | obstacles | mandatory+hazard | base points | pods")
	var tot := [[0, 0, 0, 0], [0, 0, 0, 0], [0, 0, 0, 0], [0, 0, 0, 0]]
	for s in SEEDS:
		for o in levels[s]:
			var zi := EnvironmentArt.zone_index(o.pos.z)
			var cat: int = o.cat
			tot[zi][0] += 1
			if cat == ObstacleDef.Category.MANDATORY or cat == ObstacleDef.Category.HAZARD:
				tot[zi][1] += 1
			tot[zi][2] += StrategyTuning.points_of(o.id)
			if o.id == &"seed_pod":
				tot[zi][3] += 1
	for i in 4:
		print("  %d %-14s | %5.1f | %5.1f | %6.1f | %4.1f" % [i + 1, EnvironmentArt.ZONES[i].name, tot[i][0] / 8.0, tot[i][1] / 8.0, tot[i][2] / 8.0, tot[i][3] / 8.0])
	# Hard checks: the rating must be ordered by skill and must not reward low skill.
	_check(summary[1.0].stars[3] >= 6, "perfect bot earns 3 stars on most seeds (%s)" % str(summary[1.0].stars))
	_check(summary[0.4].stars[2] + summary[0.4].stars[3] == 0, "40%% bot earns at most 1 star (%s)" % str(summary[0.4].stars))
	_check(summary[0.2].stars[2] + summary[0.2].stars[3] == 0, "20%% (spam-like) bot earns at most 1 star")
	var prev := 99.0
	var ordered := true
	for p in SKILLS:
		var score: float = summary[p].stars[1] + 2.0 * summary[p].stars[2] + 3.0 * summary[p].stars[3]
		ordered = ordered and score <= prev
		prev = score
	_check(ordered, "stars never increase as bot skill decreases")
	# Calibration FINDINGS from the approved expectations (reported, not enforced: they depend on the
	# bot model and on the existing, unchanged ammunition economy; see the checkpoint report).
	print("  FINDING 70%% bot: %d/8 finish, %.1f sparks left (expected: mostly 2+ stars, >= 3 sparks)" % [summary[0.7].fin, summary[0.7].left])
	print("  FINDING 85%% bot: %d/8 finish, %.1f sparks left" % [summary[0.85].fin, summary[0.85].left])
	print("PHASE3_BOT PASS" if failed == 0 else "PHASE3_BOT FAIL")
	quit(failed)


func _check(c: bool, msg: String) -> void:
	if not c:
		failed += 1
	print(("  ok   " if c else "  FAIL ") + msg)
