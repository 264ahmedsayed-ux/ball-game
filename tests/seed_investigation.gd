extends SceneTree
## Why does seed 100 have 133 obstacles (average ~111) and why does the 85% bot never finish it?
## Per seed: composition, filler vs mandatory, distribution by distance, expected ammo budget curve,
## pod opportunities, hardest consecutive combinations. Read-only analysis of the generated levels.
## Run: Godot --headless --path . -s tests/seed_investigation.gd -- <out.md>
const SEEDS := [1, 2, 3, 21, 22, 100, 777, 12345]
const P := 0.85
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
				res.append({"id": o.def.id, "x": o.base.x, "y": o.base.y, "z": o.z, "cat": o.category, "hp": maxi(1, o.def.hp), "pen": o.def.penalty})
		z -= 2.0
	main.queue_free()
	await process_frame
	res.sort_custom(func(a, b): return a.z > b.z)
	return res


func _run() -> void:
	var rows_out := []
	var detail := {}
	for s in SEEDS:
		var lv: Array = await _level(s)
		# group into rows (z within 4.5 m)
		var rows: Array = []
		for o in lv:
			if rows.is_empty() or rows[-1].z - o.z > 4.5:
				rows.append({"z": o.z, "items": [o]})
			else:
				rows[-1].items.append(o)
		var c := {"total": lv.size(), "rows": rows.size(), "mand": 0, "haz": 0, "filler_panes": 0, "spinner": 0, "bloom": 0, "pods": 0, "wall_rows": 0, "need_shots": 0, "pen_sum": 0}
		for o in lv:
			match o.cat:
				ObstacleDef.Category.MANDATORY: c.mand += 1
				ObstacleDef.Category.HAZARD: c.haz += 1
				ObstacleDef.Category.COLLECTIBLE:
					if o.id == &"seed_pod":
						c.pods += 1
				_:
					if o.id == &"frost_pane":
						c.filler_panes += 1
					elif o.id == &"prism_spinner":
						c.spinner += 1
					elif o.id == &"pulse_bloom":
						c.bloom += 1
			if o.cat == ObstacleDef.Category.MANDATORY or o.cat == ObstacleDef.Category.HAZARD:
				c.need_shots += o.hp
		for r in rows:
			var panes := 0
			for o in r.items:
				if o.id == &"frost_pane":
					panes += 1
			if panes >= 3:
				c.wall_rows += 1
		# running ammo budget for a P-accurate shooter that shoots every mandatory/hazard thing, and every pod it can
		var budget := float(Config.START_BALLS)
		var min_budget := 1e9
		var min_at := 0.0
		var cum := []
		for r in rows:
			for o in r.items:
				if o.cat == ObstacleDef.Category.MANDATORY or o.cat == ObstacleDef.Category.HAZARD:
					budget -= o.hp / P
				elif o.id == &"seed_pod":
					budget += Config.CRYSTAL_BONUS * P - 1.0   # one aimed shot, hit with prob P, +5
			if budget < min_budget:
				min_budget = budget
				min_at = -r.z
			cum.append([-r.z, budget])
		c["min_budget"] = min_budget
		c["min_at"] = min_at
		c["end_budget"] = budget
		# hard rows: obsidian / mine / pendulum / slider
		var hard := []
		for i in rows.size():
			var heavy := 0
			for o in rows[i].items:
				if o.id in [&"obsidian_slab", &"ember_mine", &"brass_pendulum", &"slider_gate", &"resin_wall"]:
					heavy += o.hp
			hard.append(heavy)
		var best_run := 0
		for i in rows.size() - 2:
			best_run = maxi(best_run, hard[i] + hard[i + 1] + hard[i + 2])
		c["hardest_3rows_shots"] = best_run
		var bins := [0, 0, 0, 0, 0]
		var binm := [0, 0, 0, 0, 0]
		for o in lv:
			var b := clampi(int(-o.z / 100.0), 0, 4)
			bins[b] += 1
			if o.cat == ObstacleDef.Category.MANDATORY or o.cat == ObstacleDef.Category.HAZARD:
				binm[b] += 1
		c["bins"] = bins
		c["binm"] = binm
		var gaps := []
		for i in range(1, rows.size()):
			gaps.append(rows[i - 1].z - rows[i].z)
		c["avg_gap"] = (rows[0].z - rows[-1].z) / maxf(1.0, rows.size() - 1)
		detail[s] = c
	_p("# Seed 100 investigation (generated levels, current pacing profile)\n")
	_p("Row = one pattern slot (spawner rolls one of 9 patterns every 12-18 m). Expected-ammo model: an %d%% shooter needs hp/%.2f sparks per mandatory/hazard obstacle, spends 1 spark per pod shot and gets +5 with probability %.2f; starting sparks %d.\n" % [int(P * 100), P, P, Config.START_BALLS])
	_p("| Seed | Obstacles | Rows | Avg row gap | Mandatory | Hazard | Optional frost filler | Spinners | Blooms | Pods | Frost-wall rows | Shots needed (mand+haz hp) | Lowest expected sparks (at m) | Expected sparks at finish | Heaviest 3 rows (shots) |")
	_p("|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|")
	for s in SEEDS:
		var c: Dictionary = detail[s]
		_p("| %d | %d | %d | %.1f | %d | %d | %d | %d | %d | %d | %d | %d | %.1f (%d m) | %.1f | %d |" % [s, c.total, c.rows, c.avg_gap, c.mand, c.haz, c.filler_panes, c.spinner, c.bloom, c.pods, c.wall_rows, c.need_shots, c.min_budget, c.min_at, c.end_budget, c.hardest_3rows_shots])
	_p("\nObstacles per 100 m (mandatory+hazard in brackets):\n")
	_p("| Seed | 0-100 | 100-200 | 200-300 | 300-400 | 400-500 |\n|---|---|---|---|---|---|")
	for s in SEEDS:
		var c: Dictionary = detail[s]
		var row := "| %d |" % s
		for i in 5:
			row += " %d (%d) |" % [c.bins[i], c.binm[i]]
		_p(row)
	var mean_total := 0.0
	var mean_need := 0.0
	for s in SEEDS:
		mean_total += detail[s].total / 8.0
		mean_need += detail[s].need_shots / 8.0
	_p("\nMean obstacles %.1f, mean shots needed %.1f." % [mean_total, mean_need])
	var a := OS.get_cmdline_user_args()
	if a.size() > 0:
		var f := FileAccess.open(a[0], FileAccess.WRITE)
		f.store_string("\n".join(lines) + "\n")
		f.close()
		f = null
	quit()
