extends SceneTree
## Step 6.1 study: how many genuinely different valid sequences does the planner find for ONE level seed?
## usage: -- '<config json>' <seed count (tuning seeds)> <candidates per seed>
const P := preload("res://scripts/generation/chunk_planner.gd")
const B := preload("res://scripts/generation/chunk_budgets.gd")
const Seeds := preload("res://tests/phase4_planner_seeds.gd")
const ENF := ["total", "mandatory_hazard", "base_points", "required_shots", "pods"]


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var cfg = JSON.parse_string(args[0]) if args.size() > 0 else {}
	var count := int(args[1]) if args.size() > 1 else 16
	var per := int(args[2]) if args.size() > 2 else 24
	var seeds: Array = Seeds.tuning().slice(0, count)
	var tot_valid := 0
	var tot_cand := 0
	var tot_inband := 0
	var distinct_sum := 0
	var diff3 := 0
	var sim_sum := 0.0
	var sim_n := 0
	var jac_sum := 0.0
	var worst_sum := 0.0
	for sd in seeds:
		var alts := P.alternatives(int(sd), cfg, per)
		var valid: Array = alts.filter(func(a): return a.valid)
		tot_cand += alts.size()
		tot_valid += valid.size()
		var seen := {}
		var inband := 0
		for a in valid:
			seen[",".join(PackedStringArray(a.ids))] = true
			var worst := 0.0
			for c in 4:
				for m in ENF:
					worst = maxf(worst, absf(B.deviation(float(a.chamber_stats[c][m]), B.target(c, m))))
			if worst <= 0.20:
				inband += 1
		tot_inband += inband
		distinct_sum += seen.size()
		for i in valid.size():
			for j in range(i + 1, valid.size()):
				var x: Array = valid[i].ids
				var y: Array = valid[j].ids
				var eq := 0
				for k in mini(x.size(), y.size()):
					eq += 1 if x[k] == y[k] else 0
				sim_sum += float(eq) / float(mini(x.size(), y.size()))
				var common := 0
				for id in x:
					common += 1 if id in y else 0
				jac_sum += float(common) / float(x.size() + y.size() - common)
				sim_n += 1
				if mini(x.size(), y.size()) - eq >= 3:
					diff3 += 1
	print("config ", JSON.stringify(cfg), " seeds ", seeds.size(), " candidates asked per seed ", per)
	print("complete candidates examined %d, fully valid %d (%.1f%%); distinct valid sequences per seed: %.1f; candidates with every enforced metric within 20%% of target per seed: %.1f" % [
		tot_cand, tot_valid, 100.0 * tot_valid / maxf(tot_cand, 1), float(distinct_sum) / seeds.size(), float(tot_inband) / seeds.size()])
	print("within one seed, pairs of valid alternatives: mean same-position similarity %.2f, mean chunk-set Jaccard %.2f, pairs differing in >= 3 positions: %.0f%%" % [sim_sum / maxf(sim_n, 1), jac_sum / maxf(sim_n, 1), 100.0 * diff3 / maxf(sim_n, 1)])
	quit()
