extends SceneTree
## Step 6 study helper: fairness metrics of planner layouts (local speed and 18 m/s stress mode).
const P := preload("res://scripts/generation/chunk_planner.gd")
const V := preload("res://scripts/generation/chunk_validator.gd")
const S := preload("res://scripts/generation/chunk_schema.gd")
const F := preload("res://scripts/generation/chunk_format.gd")
const Seeds := preload("res://tests/phase4_planner_seeds.gd")
func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var cfg = JSON.parse_string(args[0]) if args.size() > 0 else {}
	var seeds: Array = Seeds.tuning()
	if args.size() > 1 and args[1] == "held":
		seeds = Seeds.held_out()
	elif args.size() > 1 and args[1] == "fresh":
		seeds = Seeds.fresh()
	elif args.size() > 1 and args[1] == "fresh2":
		seeds = Seeds.fresh2()
	elif args.size() > 1 and args[1] == "fresh3":
		seeds = Seeds.fresh3()
	elif args.size() > 1 and args[1] == "fresh4":
		seeds = Seeds.fresh4()
	var cand: bool = args.size() > 2 and args[2] == "cand"
	var min_local := INF
	var min_stress := INF
	var stress_under := 0
	var tight_max := 0
	var shots30_max := 0
	var filler_wall_max := 0
	var warn_counts := {}
	var windows_total := 0
	var under05 := 0
	for sd in seeds:
		var r: Dictionary = P.plan_candidate(int(sd), cfg) if cand else P.plan(int(sd), cfg)
		if not r.ok:
			print("PLAN FAILED ", sd)
			continue
		for w in r.warnings:
			warn_counts[w.code] = int(warn_counts.get(w.code, 0)) + 1
		var loc := V.validate_layout(r.placed)
		var st := V.validate_layout(r.placed, {"speed": "max"})
		min_local = minf(min_local, loc.min_window)
		min_stress = minf(min_stress, st.min_window)
		for w in st.windows:
			if float(w.window) < S.MIN_WINDOW_S - 1e-6:
				stress_under += 1
		var run := 0
		for w in loc.windows:
			windows_total += 1
			if float(w.window) < S.TIGHT_WINDOW_S:
				under05 += 1
				run += 1
				tight_max = maxi(tight_max, run)
			else:
				run = 0
		var groups := V.threat_groups(r.placed)
		var j := 0
		var tot := 0
		for k in groups.size():
			tot += int(groups[k].shots)
			while float(groups[k].z) - float(groups[j].z) >= S.SPARK_RANGE:
				tot -= int(groups[j].shots)
				j += 1
			shots30_max = maxi(shots30_max, tot)
		var fz := {}
		for o in r.placed:
			if o.archetype == "frost_pane" and o.category == "optional":
				var key := int(round(float(o.z) * 2.0))
				fz[key] = int(fz.get(key, 0)) + 1
		for k in fz:
			filler_wall_max = maxi(filler_wall_max, int(fz[k]))
	print("layouts ", seeds.size())
	print("min reaction window local speed: %.3f s; at flat 18 m/s: %.3f s; windows under 0.25 s at 18 m/s: %d" % [min_local, min_stress, stress_under])
	print("windows total %d, under 0.5 s: %d (%.1f%%); max consecutive tight windows: %d (limit 2); max required shots in any 30 m: %d (limit 6); max filler on one wall: %d (limit 8)" % [windows_total, under05, under05 * 100.0 / windows_total, tight_max, shots30_max, filler_wall_max])
	print("warnings across plans: ", str(warn_counts))
	quit()
