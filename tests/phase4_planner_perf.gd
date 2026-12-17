extends SceneTree
## Step 6.1: where does planning time go? Micro-benchmarks of the primitives the search calls, scaled by the
## counts of one real plan. usage: godot --headless --path . -s tests/phase4_planner_perf.gd
const P := preload("res://scripts/generation/chunk_planner.gd")
const V := preload("res://scripts/generation/chunk_validator.gd")
const F := preload("res://scripts/generation/chunk_format.gd")
const S := preload("res://scripts/generation/chunk_schema.gd")


func _bench(label: String, n: int, f: Callable) -> float:
	var t := Time.get_ticks_usec()
	for i in n:
		f.call()
	var per := float(Time.get_ticks_usec() - t) / float(n)
	print("  %-34s %8.1f us per call" % [label, per])
	return per


func _initialize() -> void:
	var t0 := Time.get_ticks_msec()
	var r := P.plan(1)
	var total := Time.get_ticks_msec() - t0
	var ss: Dictionary = r.search
	print("plan(1): %d ms; expansions %d, joins computed %d, cache hits %d, local rejects %d, complete candidates %d" % [total, ss.expanded, ss.joins_checked, ss.cache_hits, ss.local_rejects, ss.complete])
	var chunks: Array = r.chunks
	var placed: Array = r.placed
	var n: Dictionary = chunks[5]
	var seam: Array = placed.filter(func(o): return float(o.z) > 200.0 and float(o.z) < 208.0)
	var tail: Array = placed.filter(func(o): return float(o.z) > 200.0 and float(o.z) < 300.0)
	print("benchmarks (seam %d obstacles, tail %d obstacles):" % [seam.size(), tail.size()])
	var inst := _bench("Format.instantiate (1 chunk)", 400, func(): F.instantiate(n, 200.0, F.no_variation()))
	var geo := _bench("Validator.geometry_issues (seam)", 400, func(): V.geometry_issues(seam, "join "))
	var tim := _bench("Validator.timing_issues (tail)", 400, func(): V.timing_issues(tail, func(z): return S.speed_at(z), "join"))
	var sta := _bench("Format.stats (1 chunk)", 400, func(): F.stats(n.obstacles))
	var cost := _bench("planner cost + state copy", 400, func(): P._cost([{"total": 3.0, "mandatory_hazard": 1.0, "base_points": 3.0, "required_shots": 1.0, "pods": 1.0, "optional": 1.0, "filler": 1.0}, {"total": 3.0, "mandatory_hazard": 1.0, "base_points": 3.0, "required_shots": 1.0, "pods": 1.0, "optional": 1.0, "filler": 1.0}, {"total": 3.0, "mandatory_hazard": 1.0, "base_points": 3.0, "required_shots": 1.0, "pods": 1.0, "optional": 1.0, "filler": 1.0}, {"total": 3.0, "mandatory_hazard": 1.0, "base_points": 3.0, "required_shots": 1.0, "pods": 1.0, "optional": 1.0, "filler": 1.0}], false, r.config, 260.0))
	var full := _bench("Validator.validate_sequence (final)", 5, func(): V.validate_sequence(chunks, 1))
	var join_total := float(ss.joins_checked) * (geo + tim) / 1000.0
	var inst_total := float(ss.expanded + ss.local_rejects) * inst * 0.4 / 1000.0
	print("estimated per plan: joins %.0f ms, instantiate (uncached share) %.0f ms, final validation %.0f ms, measured total %d ms" % [join_total, inst_total, full / 1000.0, total])
	quit()
