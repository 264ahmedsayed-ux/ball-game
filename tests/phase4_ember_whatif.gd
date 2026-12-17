extends SceneTree
## Step 6.1 study: (a) the exact effect of each PROPOSED chunk change; (b) planner what-if with a modified pool.
## usage: -- effects      |      -- '<config json>' <variant base|p1|p2|p12|p123> <small|tune|held>
const P := preload("res://scripts/generation/chunk_planner.gd")
const V := preload("res://scripts/generation/chunk_validator.gd")
const F := preload("res://scripts/generation/chunk_format.gd")
const S := preload("res://scripts/generation/chunk_schema.gd")
const Prop := preload("res://tests/phase4_ember_proposals.gd")
const Lib := preload("res://scripts/generation/chunk_library.gd")
const Seeds := preload("res://tests/phase4_planner_seeds.gd")


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0 and args[0] == "effects":
		_effects()
	else:
		_whatif(args)
	quit()


func args_all() -> Array:
	return OS.get_cmdline_user_args()


func _line(label: String, c: Dictionary) -> void:
	var v := V.validate_chunk(c)
	var n: Dictionary = v.normalized if v.ok else F.normalize(c)
	var st := F.stats(n.obstacles)
	var groups := V.threat_groups(n.obstacles)
	var vmax := S.max_speed_for_chambers(n.chambers)
	var ws := V.windows(groups, func(_z): return vmax)
	var minw := INF
	for w in ws:
		minw = minf(minw, float(w.window))
	print("%s | len %.0f | %s d%d (rated %d) | chambers %s unlock %.0f | total %d mand %d opt %d filler %d pods %d | shots %d points %d | ammo85 %+.1f | min window at %.1f m/s: %.3f s | validate %s %s" % [
		label, n.length, n.role, n.difficulty, F.rated_difficulty(int(st.required_shots), float(n.length)), str(n.chambers), n.unlock_m,
		st.total, st.mandatory_hazard, st.optional, st.filler, st.pods, st.required_shots, st.base_points, st.ammo_delta_85, vmax, minw,
		"OK" if v.ok else "ERRORS", str(V.codes(V.errors(v.issues))) + str(V.codes(v.issues.filter(func(i): return i.severity == "warning")))])


func _effects() -> void:
	for pair in [["ember_split_walls", Prop.p1_split_walls()], ["slider_gate_pair", Prop.p3_slider_pair()]]:
		_line("BEFORE " + pair[0], Lib.get_chunk(pair[0]))
		_line("AFTER  " + pair[0], pair[1])
	_line("NEW    ember_stagger_walls", Prop.p2_stagger_walls())
	_line("(ref)  ember_resin_door", Lib.get_chunk("ember_resin_door"))
	if args_all().has("all_ember"):
		for c in Prop.pool("p12"):
			if 0 in c.chambers:
				_line("EMBER-CAPABLE", c)


func _whatif(args: Array) -> void:
	var cfg = JSON.parse_string(args[0]) if args.size() > 0 else {}
	var variant: String = args[1] if args.size() > 1 else "base"
	var which: String = args[2] if args.size() > 2 else "small"
	var seeds: Array = Seeds.tune_small() if which == "small" else (Seeds.tuning() if which == "tune" else Seeds.held_out())
	var pool: Array = Prop.pool(variant)
	for s in seeds:
		var t := Time.get_ticks_msec()
		var r := P.plan_with_chunks(int(s), cfg, pool)
		var row := {"seed": s, "ok": r.ok, "ms": Time.get_ticks_msec() - t, "ids": r.ids}
		if r.ok:
			row.cs = r.chamber_stats.map(func(c): return {"total": c.total, "mandatory_hazard": c.mandatory_hazard, "base_points": c.base_points,
				"required_shots": c.required_shots, "pods": c.pods, "optional": c.optional, "filler": c.filler})
			row.minw = r.min_window
			row.minammo = r.min_ammo
			row.warn = r.warnings.map(func(w): return w.code)
		else:
			row.err = r.error
		print("R\t", JSON.stringify(row))
