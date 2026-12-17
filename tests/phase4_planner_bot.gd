extends SceneTree
## Phase 4 Step 6: BOT STUDY ON PLANNER-GENERATED SEQUENCES (report generator, not a pass/fail test).
## Plans every seed with chunk_planner.gd and replays the layout with the same bot model as tests/phase3_bot.gd
## (StrategyState, ObstacleDefs, StrategyTuning, Config.START_BALLS). It only READS those shipped models.
## usage: godot --headless --path . -s tests/phase4_planner_bot.gd -- '<planner config json>' frozen|extra|all
const P := preload("res://scripts/generation/chunk_planner.gd")
const S := preload("res://scripts/generation/chunk_schema.gd")
const FROZEN := [1, 2, 3, 21, 22, 100, 777, 12345]
const SKILLS := [1.0, 0.85, 0.7]
const BOT_RUNS := 3
const Seeds := preload("res://tests/phase4_planner_seeds.gd")


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var cfg = JSON.parse_string(args[0]) if args.size() > 0 else {}
	var which: String = args[1] if args.size() > 1 else "all"
	var seeds: Array = []
	var cand: bool = args.size() > 2 and args[2] == "cand"
	if which == "held":
		seeds = Seeds.held_out()
	elif which == "fresh":
		seeds = Seeds.fresh()
	elif which == "fresh2":
		seeds = Seeds.fresh2()
	elif which == "fresh3":
		seeds = Seeds.fresh3()
	elif which == "fresh4":
		seeds = Seeds.fresh4()
	elif which == "tune":
		seeds = Seeds.tuning()
	elif which != "extra":
		seeds.append_array(FROZEN)
	if which in ["all", "extra"]:
		for i in 104:
			seeds.append(10001 + 37 * i)
	var levels: Array = []
	var shots_total := 0
	for sd in seeds:
		var r: Dictionary = P.plan_candidate(int(sd), cfg) if cand else P.plan(int(sd), cfg)
		if r.ok:
			levels.append({"seed": sd, "level": to_level(r.placed)})
		else:
			print("PLAN FAILED seed ", sd, " ", r.error.code)
	print("planned ", levels.size(), " of ", seeds.size(), " seeds")
	print("skill | runs | completed % | starved % | crash-drained % | hit 0 sparks % | ever below 12 % | min sparks mean / p5 / lowest | sparks at finish mean / p5 | stars 0/1/2/3")
	for p in SKILLS:
		var runs := 0
		var completed := 0
		var starved := 0
		var drained := 0
		var zero := 0
		var below := 0
		var mins: Array = []
		var lefts: Array = []
		var stars := [0, 0, 0, 0]
		var bad := {}
		var ent := [0.0, 0.0, 0.0, 0.0]
		for li in levels.size():
			for b in BOT_RUNS:
				var r := sim(levels[li].level, p, 1000 * (li + 1) + b)
				runs += 1
				completed += 1 if r.finished else 0
				starved += 1 if r.reason == "starved" else 0
				drained += 1 if r.reason == "crash_drained" else 0
				zero += 1 if r.hit_zero else 0
				below += 1 if r.below_floor else 0
				mins.append(r.min_sparks)
				lefts.append(r.sparks_left)
				stars[r.stars] += 1
				for ch in 4:
					ent[ch] += float(r.entry[ch])
				if not r.finished:
					bad[levels[li].seed] = int(bad.get(levels[li].seed, 0)) + 1
		mins.sort()
		lefts.sort()
		var mm := 0.0
		for v in mins:
			mm += float(v)
		var lm := 0.0
		for v in lefts:
			lm += float(v)
		print("%.2f | %d | %.1f | %.1f | %.1f | %.1f | %.1f | %.1f / %d / %d | %.1f / %d | %s" % [p, runs, completed * 100.0 / runs, starved * 100.0 / runs,
			drained * 100.0 / runs, zero * 100.0 / runs, below * 100.0 / runs, mm / runs, mins[int(runs * 0.05)], mins[0], lm / runs, lefts[int(runs * 0.05)], str(stars)])
		print("   mean sparks on entering Ember / Tide / Spindle / Spire: %.1f / %.1f / %.1f / %.1f" % [ent[0] / runs, ent[1] / runs, ent[2] / runs, ent[3] / runs])
		if p < 1.0:
			print("   seeds with a failed run at skill ", p, ": ", bad.size(), " ", str(bad.keys().slice(0, 12)))
	quit()


static func _cat_of(c: String) -> int:
	match c:
		"mandatory": return ObstacleDef.Category.MANDATORY
		"hazard": return ObstacleDef.Category.HAZARD
		"collectible": return ObstacleDef.Category.COLLECTIBLE
	return ObstacleDef.Category.OPTIONAL


static func to_level(placed: Array) -> Array:
	var out: Array = []
	for o in placed:
		out.append({"id": StringName(o.archetype), "pos": Vector3(float(o.x), float(o.y), -float(o.z)), "uid": out.size() + 1,
			"cat": _cat_of(String(o.category))})
	out.sort_custom(func(a, b): return a.pos.z > b.pos.z)
	return out


## tests/phase3_bot.gd _sim, with run diagnostics added (min sparks, starvation, crashes).
static func sim(level: Array, p: float, seed_: int) -> Dictionary:
	var g := RandomNumberGenerator.new()
	g.seed = seed_ * 7919 + int(p * 1000.0)
	var st := StrategyState.new()
	var sparks := Config.START_BALLS
	var min_sparks := sparks
	var below_floor := false
	var hit_zero := false
	var alive := {}
	for o in level:
		alive[o.uid] = true
	var finished := true
	var end_dist := Config.LEVEL_LENGTH
	var reason := ""
	var crashes := 0
	var shots_fired := 0
	var entry := [-1, -1, -1, -1]
	for o in level:
		if not alive[o.uid]:
			continue
		var d := -float(o.pos.z)
		for ch in 4:
			if entry[ch] < 0 and d >= 125.0 * ch:
				entry[ch] = sparks
		var def := ObstacleDefs.get_def(o.id)
		var now := d / 12.0
		st.tick(d)
		var cat: int = o.cat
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
		var sid := 0
		while hits < need and attempts < max_attempts:
			if sparks <= 0:
				break
			sparks -= 1
			shots_fired += 1
			attempts += 1
			var t := now + attempts * 0.3
			sid = st.on_fire(o.uid)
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
			min_sparks = mini(min_sparks, sparks)
			if sparks <= 0:
				hit_zero = true
			if sparks < int(S.AMMO_FLOOR):
				below_floor = true
		if sparks <= 0 and hits < need:
			finished = false
			end_dist = d
			reason = "starved"
			break
		if hits < need and must:
			sparks = maxi(0, sparks - def.penalty)
			crashes += 1
			st.on_crash(o.uid, o.id)
			alive[o.uid] = false
			min_sparks = mini(min_sparks, sparks)
			if sparks < int(S.AMMO_FLOOR):
				below_floor = true
			if sparks <= 0:
				hit_zero = true
				finished = false
				end_dist = d
				reason = "crash_drained"
				break
	var res := st.finish_run(finished, sparks, Config.START_BALLS)
	res["end_dist"] = end_dist
	res["sparks_left"] = sparks
	res["finished"] = finished
	res["min_sparks"] = min_sparks
	res["below_floor"] = below_floor
	res["hit_zero"] = hit_zero
	res["reason"] = reason
	res["crashes_sim"] = crashes
	for ch in 4:
		if entry[ch] < 0:
			entry[ch] = sparks
	res["entry"] = entry
	res["shots_fired"] = shots_fired
	return res


