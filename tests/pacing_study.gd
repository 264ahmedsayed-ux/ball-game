extends SceneTree
## Chamber content parity study. Generates all 8 seeded levels under each pacing profile and reports
## per-chamber obstacles / mandatory+hazard / base points / pods, parity against the approved +/-15% target,
## and exactly how each seeded layout changes versus the shipped (`current`) profile.
## Nothing here changes the shipped generation: profiles other than `current` are proposals.
## Run: Godot --headless --path . -s tests/pacing_study.gd -- <out.md>
const SEEDS := [1, 2, 3, 21, 22, 100, 777, 12345]
var lines: Array[String] = []


func _initialize() -> void:
	_run.call_deferred()


func _p(s: String) -> void:
	lines.append(s)
	print(s)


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
				res.append({"id": o.def.id, "key": "%s %.3f %.3f %.3f" % [o.def.id, o.base.x, o.base.y, o.z], "z": o.z, "cat": o.category})
		z -= 2.0
	main.queue_free()
	await process_frame
	return res


func _stats(level: Array) -> Array:
	var st: Array = []
	for i in 4:
		st.append({"n": 0, "must": 0, "pts": 0, "pods": 0})
	for o in level:
		var zi := EnvironmentArt.zone_index(o.z)
		st[zi].n += 1
		if o.cat == ObstacleDef.Category.MANDATORY or o.cat == ObstacleDef.Category.HAZARD:
			st[zi].must += 1
		st[zi].pts += StrategyTuning.points_of(o.id)
		if o.id == &"seed_pod":
			st[zi].pods += 1
	return st


func _parity(vals: Array) -> Dictionary:
	var mean := 0.0
	for v in vals:
		mean += v
	mean /= vals.size()
	var mn: float = vals.min()
	var mx: float = vals.max()
	var worst := 0.0
	for v in vals:
		worst = maxf(worst, absf(v - mean) / mean)
	return {"mean": mean, "min_over_max": mn / mx, "worst_dev": worst, "ok_mean": worst <= 0.15, "ok_range": mn / mx >= 0.85}


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var out := args[0] if args.size() > 0 else ""
	var profiles := {
		&"current": Pacing.PROFILES[&"current"],
		&"A_end_rows": {"gap_scale": [1.0, 1.0, 1.0, 1.0], "last_margin": 10.0, "weight": [{}, {}, {}, {}]},
		&"B_end_rows+tighter_gaps": {"gap_scale": [1.0, 1.0, 1.0, 0.85], "last_margin": 10.0, "weight": [{}, {}, {}, {}]},
		&"C_B+hollow_spire_mix": {"gap_scale": [1.0, 1.0, 1.0, 0.85], "last_margin": 10.0,
			"weight": [{}, {}, {}, {&"_obsidian": 1.3, &"_pendulum": 1.2, &"_mine": 1.2, &"_bloom_cluster": 0.7}]},
		&"D_B+early_chamber_mix": {"gap_scale": [1.0, 1.0, 1.0, 0.85], "last_margin": 10.0,
			"weight": [{&"_frost_wall": 0.8}, {}, {}, {&"_obsidian": 1.3, &"_pendulum": 1.2}]},
	}
	Pacing.profiles = Pacing.PROFILES.duplicate(true)
	for k in profiles:
		Pacing.profiles[k] = profiles[k]
	var base_levels := {}
	var all := {}
	for pid in profiles:
		Pacing.active = pid
		all[pid] = {}
		for s in SEEDS:
			all[pid][s] = await _level(s)
	Pacing.active = &"current"
	_p("# Chamber pacing study (8 seeds; chamber sizes are averages per seed)")
	_p("Parity target (approved): every chamber within +/-15%. Two strictness levels are shown: **mean** = each chamber within 15%% of the 4-chamber mean; **range** = smallest chamber >= 85%% of the largest (the stricter reading of your 22%% / 18%% observation).\n")
	for pid in profiles:
		var tot := [[0, 0, 0, 0], [0, 0, 0, 0], [0, 0, 0, 0], [0, 0, 0, 0]]
		for s in SEEDS:
			var st := _stats(all[pid][s])
			for i in 4:
				tot[i][0] += st[i].n
				tot[i][1] += st[i].must
				tot[i][2] += st[i].pts
				tot[i][3] += st[i].pods
		_p("## Profile `%s`" % pid)
		_p("| Chamber | Obstacles | Mandatory+hazard | Base points | Pods |")
		_p("|---|---|---|---|---|")
		for i in 4:
			_p("| %d %s | %.1f | %.1f | %.1f | %.1f |" % [i + 1, EnvironmentArt.ZONES[i].name, tot[i][0] / 8.0, tot[i][1] / 8.0, tot[i][2] / 8.0, tot[i][3] / 8.0])
		var row := "Parity: "
		var all_ok := true
		for m in [[0, "obstacles"], [1, "mandatory"], [2, "points"]]:
			var pr := _parity([tot[0][m[0]], tot[1][m[0]], tot[2][m[0]], tot[3][m[0]]])
			row += "%s worst dev %.1f%% (mean %s) min/max %.2f (range %s);  " % [m[1], pr.worst_dev * 100.0, "OK" if pr.ok_mean else "FAIL", pr.min_over_max, "OK" if pr.ok_range else "FAIL"]
			all_ok = all_ok and pr.ok_mean and pr.ok_range
		_p(row)
		_p("**Meets parity on all three metrics, both readings: %s**" % ("YES" if all_ok else "no"))
		# per-seed spread of the weakest chamber vs strongest (shows seed-to-seed variance)
		var worst_seed := 9.0
		var best_seed := 0.0
		for s in SEEDS:
			var st := _stats(all[pid][s])
			var pts: Array = st.map(func(x): return float(x.pts))
			var r := float(pts.min()) / float(pts.max())
			worst_seed = minf(worst_seed, r)
			best_seed = maxf(best_seed, r)
		_p("Per-seed points min/max chamber ratio ranges %.2f - %.2f (single levels vary; parity is judged on the 8-seed average)." % [worst_seed, best_seed])
		if pid != &"current":
			_p("\nLayout change vs shipped, per seed (obstacles kept identical / removed / added, by chamber where they differ):")
			for s in SEEDS:
				var a: Dictionary = {}
				for o in all[&"current"][s]:
					a[o.key] = o.z
				var b: Dictionary = {}
				for o in all[pid][s]:
					b[o.key] = o.z
				var kept := 0
				var removed: Array = [0, 0, 0, 0]
				var added: Array = [0, 0, 0, 0]
				for k in a:
					if b.has(k):
						kept += 1
					else:
						removed[EnvironmentArt.zone_index(a[k])] += 1
				for k in b:
					if not a.has(k):
						added[EnvironmentArt.zone_index(b[k])] += 1
				_p("- seed %d: %d of %d shipped obstacles unchanged; removed per chamber %s, added per chamber %s" % [s, kept, a.size(), str(removed), str(added)])
		_p("")
	if out != "":
		var f := FileAccess.open(out, FileAccess.WRITE)
		f.store_string("\n".join(lines) + "\n")
		f.close()
		f = null
	quit(0)
