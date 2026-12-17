extends SceneTree
## Follow-up study: why is ember_split_walls the opener so often? TUNING seeds only.
const P := preload("res://scripts/generation/chunk_planner.gd")
const Seeds := preload("res://tests/phase4_planner_seeds.gd")


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var cfg = JSON.parse_string(args[0]) if args.size() > 0 else {}
	var by := {}
	var first_count := {}
	var n := 0
	for sd in Seeds.tuning().slice(0, 40):
		var alts := P.alternatives(int(sd), cfg, 64, true)
		if alts.is_empty():
			continue
		n += 1
		var best := {}
		var cnt := {}
		for a in alts:
			var o: String = a.ids[0]
			cnt[o] = int(cnt.get(o, 0)) + 1
			if not best.has(o):
				best[o] = float(a.rank)
		var top: String = alts[0].ids[0]
		first_count[top] = int(first_count.get(top, 0)) + 1
		for o in cnt:
			if not by.has(o):
				by[o] = {"cands": 0, "best_gap": 0.0, "seeds_with": 0, "cost": 0.0}
			by[o].cands += cnt[o]
			by[o].seeds_with += 1
			by[o].best_gap += best[o] - float(alts[0].rank)
			by[o].cost += float(alts[0].cost)
	print("openers, 40 tuning seeds, 64 complete candidates per seed (candidate library, config %s)" % JSON.stringify(cfg))
	for o in by:
		print("  %-20s top pick in %2d seeds | share of the 64 candidates %.0f%% | seeds with at least one candidate %d | mean rank gap of its best candidate to the winner %.3f" % [
			o, int(first_count.get(o, 0)), 100.0 * by[o].cands / (64.0 * n), by[o].seeds_with, by[o].best_gap / by[o].seeds_with])
	quit()
