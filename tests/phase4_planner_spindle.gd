extends SceneTree
## Step 6.1 follow-up: is the Spindle required-shots shortfall structural? TUNING seeds only (never the held-out sets).
const P := preload("res://scripts/generation/chunk_planner.gd")
const Seeds := preload("res://tests/phase4_planner_seeds.gd")


func _initialize() -> void:
	var cfg := {"spire_relief_pref": 0.5}
	var pick := 0.0
	var best := 0.0
	var best_all_ok := 0.0
	var n := 0
	var total_valid := 0
	var reach11 := 0
	for sd in Seeds.tuning().slice(0, 24):
		var alts := P.alternatives(int(sd), cfg, 64, true)
		if alts.is_empty():
			continue
		n += 1
		pick += float(alts[0].chamber_stats[2].required_shots)
		var mx := 0.0
		for a in alts:
			if a.valid:
				total_valid += 1
				mx = maxf(mx, float(a.chamber_stats[2].required_shots))
		best += mx
		if mx >= 11.0:
			reach11 += 1
	print("24 tuning seeds, 64 candidates each (candidate library): planner pick Spindle shots mean %.2f; best candidate per seed mean %.2f (target 11.625); seeds with any candidate >= 11 shots: %d/%d; valid candidates %d" % [pick / n, best / n, reach11, n, total_valid])
	quit()
