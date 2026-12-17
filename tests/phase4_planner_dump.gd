extends SceneTree
## Step 6 study helper: plans a list of seeds with one config and prints one JSON line per seed.
## usage: godot --headless --path . -s tests/phase4_planner_dump.gd -- '<config json>' frozen|extra
const P := preload("res://scripts/generation/chunk_planner.gd")
const Seeds := preload("res://tests/phase4_planner_seeds.gd")


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var cfg = JSON.parse_string(args[0]) if args.size() > 0 else {}
	var which: String = args[1] if args.size() > 1 else "frozen"
	var cand: bool = args.size() > 2 and args[2] == "cand"
	var seeds: Array = []
	match which:
		"frozen": seeds = Seeds.FROZEN
		"extra": seeds = Seeds.tuning().slice(8)
		"tune": seeds = Seeds.tuning()
		"small": seeds = Seeds.tune_small()
		"held": seeds = Seeds.held_out()
		"fresh": seeds = Seeds.fresh()
		"fresh2": seeds = Seeds.fresh2()
		"fresh3": seeds = Seeds.fresh3()
		"fresh4": seeds = Seeds.fresh4()
	for s in seeds:
		var t := Time.get_ticks_msec()
		var r: Dictionary = P.plan_candidate(int(s), cfg) if cand else P.plan(int(s), cfg)
		var row := {"seed": s, "ok": r.ok, "ms": Time.get_ticks_msec() - t, "ids": r.ids, "hash": r.plan_hash, "layout": r.layout_hash}
		if r.ok:
			row.cs = r.chamber_stats.map(func(c): return {"total": c.total, "mandatory_hazard": c.mandatory_hazard, "base_points": c.base_points,
				"required_shots": c.required_shots, "pods": c.pods, "optional": c.optional, "filler": c.filler})
			row.minw = r.min_window
			row.minammo = r.min_ammo
			row.warn = r.warnings.map(func(w): return w.code)
			row.end = r.end
		else:
			row.err = r.error
			row.search = r.search
		print("R\t", JSON.stringify(row))
	quit()
