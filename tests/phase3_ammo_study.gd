extends SceneTree
## Controlled ammunition-balance comparison (NO balance values are changed by this file).
## Same 8 seeded levels, same bot model, same trial seeds for every variant.
## Bot model: each spark hits what it aims at with probability p; up to need+2 attempts per mandatory obstacle,
## then the camera crashes into it (penalty). Out of sparks = run over.
## Run: Godot --headless --path . -s tests/phase3_ammo_study.gd -- <out.md>
const SEEDS := [1, 2, 3, 21, 22, 100, 777, 12345]
const TRIALS := 30
const BOTS := [0.70, 0.85, 0.95, 1.00]
const VARIANTS := [
	{"id": "A", "name": "25 sparks, current penalties", "start": 25, "pen": 1.0},
	{"id": "B", "name": "30 sparks, current penalties", "start": 30, "pen": 1.0},
	{"id": "C", "name": "25 sparks, penalties x0.6 (10->6, 12->7, 15->9)", "start": 25, "pen": 0.6},
	{"id": "D", "name": "EXTRA hybrid: 30 sparks, penalties x0.75 (10->8, 12->9, 15->11)", "start": 30, "pen": 0.75},
]
var out := ""
var lines: Array[String] = []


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
	var res: Array = []
	var z := 0.0
	while z > -Config.LEVEL_LENGTH - 20.0:
		main.world.update(z, 0.0, 0.0)
		for o in main.field.obstacles:
			if not seen.has(o):
				seen[o] = true
				res.append({"id": o.def.id, "pos": Vector3(o.base.x, o.base.y, o.z), "uid": res.size() + 1, "cat": o.category})
		z -= 2.0
	main.queue_free()
	await process_frame
	res.sort_custom(func(a, b): return a.pos.z > b.pos.z)
	return res


# Phase 2.2 crash penalties. The shipped defs now carry variant D (x0.75), so the study scales from these originals.
const ORIG_PENALTY := {&"obsidian_slab": 12, &"ember_mine": 15}


func _penalty(def: ObstacleDef, scale: float) -> int:
	return maxi(1, int(roundf(ORIG_PENALTY.get(def.id, 10) * scale)))


func _sim(level: Array, p: float, trial_seed: int, start: int, pen: float, forced: int) -> Dictionary:
	var g := RandomNumberGenerator.new()
	g.seed = trial_seed
	var st := StrategyState.new()
	var sparks := start
	var alive := {}
	for o in level:
		alive[o.uid] = true
	var finished := true
	var end_dist := Config.LEVEL_LENGTH
	var end_id := &""
	var forced_left := forced
	for o in level:
		if not alive[o.uid]:
			continue
		var d := -float(o.pos.z)
		var def := ObstacleDefs.get_def(o.id)
		var now := d / 12.0
		st.tick(d)
		var cat: int = o.cat   # the INSTANCE category (off-path frost panes are OPTIONAL, def.category says MANDATORY)
		var must := cat == ObstacleDef.Category.MANDATORY or cat == ObstacleDef.Category.HAZARD
		var engage := true
		if cat == ObstacleDef.Category.COLLECTIBLE:
			engage = g.randf() < p
		elif cat == ObstacleDef.Category.OPTIONAL:
			engage = g.randf() < p * 0.6
		if must and forced_left > 0 and d > 60.0:
			forced_left -= 1
			engage = false      # a deliberate mistake: the player does not shoot this one
		if not engage:
			if must:
				sparks = maxi(0, sparks - _penalty(def, pen))
				st.on_crash(o.uid, o.id)
				alive[o.uid] = false
				if sparks <= 0:
					finished = false
					end_dist = d
					end_id = o.id
					break
			continue
		var need := def.hp
		var hits := 0
		var attempts := 0
		var max_attempts := need + 2 if must else need + 1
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
					var r := st.on_destroyed(sid, o.uid, o.id, t, 28.0, d, o.pos, cands)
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
			end_id = o.id
			break
		if hits < need and must:
			sparks = maxi(0, sparks - _penalty(def, pen))
			st.on_crash(o.uid, o.id)
			alive[o.uid] = false
			if sparks <= 0:
				finished = false
				end_dist = d
				break
	var r2 := st.finish_run(finished, sparks, start)
	r2["finished"] = finished
	r2["left"] = sparks
	r2["end_dist"] = end_dist
	r2["end_id"] = end_id
	return r2


func _agg(levels: Dictionary, v: Dictionary, p: float, forced: int) -> Dictionary:
	var runs := 0
	var fin := 0
	var stars := [0, 0, 0, 0]
	var left_f := 0.0
	var crashes := 0.0
	var acc := 0.0
	var per_level := {}
	var endd := 0.0
	var dead := 0
	var deaths := {}
	var death_seed := {}
	for s in SEEDS:
		var f_level := 0
		for t in TRIALS:
			var r := _sim(levels[s], p, s * 100003 + t * 7919 + int(p * 1000.0), v.start, v.pen, forced)
			runs += 1
			crashes += r.crashes
			acc += r.accuracy_pm
			stars[r.stars] += 1
			if r.finished:
				fin += 1
				f_level += 1
				left_f += r.left
			else:
				endd += r.end_dist
				dead += 1
				deaths[r.end_id] = int(deaths.get(r.end_id, 0)) + 1
				death_seed[s] = float(death_seed.get(s, 0.0)) + r.end_dist
		per_level[s] = f_level
	return {"runs": runs, "fin": fin, "stars": stars, "left": left_f / maxf(1.0, fin), "crashes": crashes / runs,
		"acc": acc / runs / 10.0, "per_level": per_level, "end_dead": endd / maxf(1.0, dead), "deaths": deaths}


func _p(s: String) -> void:
	lines.append(s)
	print(s)


func _run() -> void:
	var prof := OS.get_cmdline_user_args()
	if prof.size() > 1:
		Pacing.active = StringName(prof[1])
		print("pacing profile: ", Pacing.active)
	# Variant D must equal what the game now ships
	var ok := Config.START_BALLS == 30
	for id in [&"frost_pane", &"resin_wall", &"obsidian_slab", &"ember_mine", &"brass_pendulum", &"slider_gate"]:
		var def: ObstacleDef = ObstacleDefs.get_def(id)
		if def != null and def.penalty != _penalty(def, 0.75):
			ok = false
			print("MISMATCH ", id, " ", def.penalty)
	print("variant D matches the shipped values: ", ok)
	var args := OS.get_cmdline_user_args()
	out = args[0] if args.size() > 0 else ""
	var levels := {}
	for s in SEEDS:
		levels[s] = await _level(s)
	_p("# Ammunition balance comparison (bots, identical seeds, %d trials x 8 levels per cell)" % TRIALS)
	_p("Bot model: p = chance one spark hits its aim; crash = penalty; no values were changed by this study. Desktop model, not a human, not Android.\n")
	var results := {}
	for v in VARIANTS:
		results[v.id] = {}
		for p in BOTS:
			results[v.id][p] = _agg(levels, v, p, 0)
	_p("## 1. Overall (completion %, mean sparks left when finished, mean crashes, mean accuracy, stars 0/1/2/3 as % of runs)")
	_p("| Variant | Bot | Completion | Sparks left (finishers) | Crashes/run | Accuracy | Stars 0/1/2/3 % |")
	_p("|---|---|---|---|---|---|---|")
	for v in VARIANTS:
		for p in BOTS:
			var r: Dictionary = results[v.id][p]
			var st: Array = r.stars
			_p("| %s | %d%% | %.0f%% | %.1f | %.1f | %.1f%% | %d/%d/%d/%d |" % [v.id, int(p * 100.0), 100.0 * r.fin / r.runs, r.left, r.crashes, r.acc,
				roundi(100.0 * st[0] / r.runs), roundi(100.0 * st[1] / r.runs), roundi(100.0 * st[2] / r.runs), roundi(100.0 * st[3] / r.runs)])
	_p("\nVariants: " + "; ".join(VARIANTS.map(func(v): return "**%s** = %s" % [v.id, v.name])))
	_p("\n## 2. Completion rate per level (seed), %% of %d trials" % TRIALS)
	for p in [0.70, 0.85, 0.95]:
		_p("\n**%d%% bot**" % int(p * 100.0))
		_p("| Variant | " + " | ".join(SEEDS.map(func(s): return "seed %d" % s)) + " |")
		_p("|---|" + "---|".repeat(SEEDS.size()))
		for v in VARIANTS:
			var r: Dictionary = results[v.id][p]
			_p("| %s | " % v.id + " | ".join(SEEDS.map(func(s): return "%d%%" % roundi(100.0 * r.per_level[s] / TRIALS))) + " |")
	_p("\n## 3. Recovering from mistakes (95%% bot that deliberately skips the first 1 or 2 mandatory obstacles after 60 m, so it crashes into them)")
	_p("| Variant | Mistakes | Completion | Sparks left (finishers) | Stars 0/1/2/3 % |")
	_p("|---|---|---|---|---|")
	for v in VARIANTS:
		for k in [0, 1, 2]:
			var r: Dictionary = _agg(levels, v, 0.95, k)
			var st: Array = r.stars
			_p("| %s | %d | %.0f%% | %.1f | %d/%d/%d/%d |" % [v.id, k, 100.0 * r.fin / r.runs, r.left, roundi(100.0 * st[0] / r.runs), roundi(100.0 * st[1] / r.runs), roundi(100.0 * st[2] / r.runs), roundi(100.0 * st[3] / r.runs)])
	_p("\n## 4. Where failing runs end (mean metre at which the 85%% and 70%% bots run out)")
	for v in VARIANTS:
		_p("- %s: 85%% bot dies at %.0f m, 70%% bot at %.0f m (finishers excluded)" % [v.id, results[v.id][0.85].end_dead, results[v.id][0.70].end_dead])
	_p("\n## 5. What the run is doing when it runs out of sparks (variant A, share of failed runs by obstacle type)")
	for p in [0.70, 0.85]:
		var d: Dictionary = results["A"][p].deaths
		var tot := 0
		for k in d:
			tot += d[k]
		var keys: Array = d.keys()
		keys.sort_custom(func(a, b): return d[a] > d[b])
		_p("- %d%% bot: " % int(p * 100.0) + ", ".join(keys.map(func(k): return "%s %d%%" % [k, roundi(100.0 * d[k] / maxf(1.0, tot))])))
	if out != "":
		var f := FileAccess.open(out, FileAccess.WRITE)
		f.store_string("\n".join(lines) + "\n")
		f.close()
		f = null
	quit(0)
