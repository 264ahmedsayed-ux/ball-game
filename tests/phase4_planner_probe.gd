extends SceneTree
const P := preload("res://scripts/generation/chunk_planner.gd")
const L := preload("res://scripts/generation/chunk_library.gd")
const B := preload("res://scripts/generation/chunk_budgets.gd")
func _initialize() -> void:
	var cfg := {"beam_width": 16, "reported_weight": 0.05, "noise": 0.0, "repeat_penalty": 0.0, "band": 0.10}
	var pool: Array = L.all().filter(func(c): return c.id != "ember_chicane")
	for sd in [1, 2, 3]:
		var a := P.plan(sd, cfg)
		var b := P.plan_with_chunks(sd, cfg, pool)
		print(sd, " full cost ", a.cost, " ", a.ids.slice(0, 4))
		print(sd, " nochicane cost ", b.cost, " ", b.ids.slice(0, 4))
		for r in [a, b]:
			var line := ""
			for c in 4:
				line += " | "
				for m in ["total", "mandatory_hazard", "base_points", "required_shots", "pods"]:
					line += "%+.0f " % (B.deviation(float(r.chamber_stats[c][m]), B.target(c, m)) * 100.0)
			print("   ", line)
	quit()
