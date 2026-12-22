extends SceneTree
## Phase 4 Step 6: PLANNER TEST (pass / fail).
## Covers: isolation, configuration, determinism, validity of 112 planned layouts (the 8 frozen reference seeds
## plus 104 more), incompatible joins and honest failure, warning-only rules (filler cap, ammo floor),
## variety and the budget aggregate. Run: Godot --headless --path . -s tests/phase4_planner_test.gd
const P := preload("res://scripts/generation/chunk_planner.gd")
const V := preload("res://scripts/generation/chunk_validator.gd")
const F := preload("res://scripts/generation/chunk_format.gd")
const S := preload("res://scripts/generation/chunk_schema.gd")
const B := preload("res://scripts/generation/chunk_budgets.gd")
const L := preload("res://scripts/generation/chunk_library.gd")
const Fx := preload("res://tests/phase4_chunk_fixtures.gd")

const FROZEN := [1, 2, 3, 21, 22, 100, 777, 12345]
const EXTRA_COUNT := 104

var checks := 0
var failed := 0
var plans := {}   # seed -> plan with the default config


func _check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failed += 1
		print("FAIL: ", what)


func _seeds() -> Array:
	var out: Array = FROZEN.duplicate()
	for i in EXTRA_COUNT:
		out.append(10001 + 37 * i)
	return out


func _initialize() -> void:
	_t_isolation()
	_t_config()
	_t_pool_errors()
	_t_plans()
	_t_determinism()
	_t_independent_recheck()
	_t_joins_and_failures()
	_t_warnings_only()
	_t_variety()
	_t_budget()
	print("phase 4 planner tests: %d checks passed, %d failed" % [checks - failed, failed])
	print("PHASE4_PLANNER PASS" if failed == 0 else "PHASE4_PLANNER FAIL")
	quit(1 if failed > 0 else 0)


func _source(path: String) -> String:
	var f := FileAccess.open(path, FileAccess.READ)
	return f.get_as_text() if f != null else ""


func _code_only(src: String) -> String:
	var code := ""
	for line in src.split("\n"):
		if not line.strip_edges().begins_with("#"):
			code += line + "\n"
	return code


func _has(res: Dictionary, code: String) -> bool:
	return code in V.codes(res.issues)


# ---- isolation ------------------------------------------------------------------------------------
func _t_isolation() -> void:
	var code := _code_only(_source("res://scripts/generation/chunk_planner.gd"))
	_check(code.length() > 2000, "planner source readable")
	for w in ["ObstacleSpawner", "Pacing", "ObstacleField", "ObstacleDefs", "StrategyTuning", "Config.", "World", "Node", "get_tree",
			"res://scripts/world", "res://scripts/obstacles", "res://scripts/core", "res://scripts/strategy", "randomize",
			"randi()", "randf()", "Time.", "OS.", "FileAccess", "DisplayServer"]:
		_check(not code.contains(w), "planner does not use '%s'" % w)
	for line in code.split("\n"):
		if line.contains("preload("):
			_check(line.contains("res://scripts/generation/chunk_") or line.contains("res://scripts/generation/ember_v2_candidate_library.gd"), "planner preloads only chunk files: " + line.strip_edges())
	# no game script loads the planner (the tests and tools are the only readers)
	var users := 0
	for dir in ["res://scripts"]:
		users += _count_refs(dir, "chunk_planner")
	# the endless-mode RoomStreamer is the ONE sanctioned reader (it turns plans into rooms); nothing else may
	_check(users == 1 and _source("res://scripts/world/room_streamer.gd").contains("chunk_planner"), "only room_streamer.gd references chunk_planner (%d)" % users)
	_check(_count_refs("res://scripts", "chunk_library") == 0, "no game script references chunk_library")
	var gs := _source("res://scripts/generation/generator_select.gd")
	_check(gs.contains("DEFAULT") and gs.contains("PHASE3"), "generator_select still exists")
	_check(not FileAccess.file_exists("res://scripts/generation/chunk_streamer.gd"), "no chunk streamer exists (no runtime integration)")


func _count_refs(dir: String, needle: String) -> int:
	var n := 0
	var d := DirAccess.open(dir)
	if d == null:
		return 0
	for f in d.get_files():
		if f.ends_with(".gd") and f != "chunk_planner.gd" and not f.begins_with("chunk_"):
			if _source(dir + "/" + f).contains(needle):
				n += 1
	for sub in d.get_directories():
		n += _count_refs(dir + "/" + sub, needle)
	return n


# ---- configuration -------------------------------------------------------------------------------
func _t_config() -> void:
	var ok := P.check_config({})
	_check(ok.ok and ok.config.generator_version == P.PLANNER_VERSION and ok.config.library_version == L.LIBRARY_VERSION, "empty config = defaults")
	var bad := {
		"unknown key": {"nope": 1},
		"wrong type": {"beam_width": "8"},
		"generator version": {"generator_version": 99},
		"library version": {"library_version": 2},
		"beam 0": {"beam_width": 0},
		"beam 65": {"beam_width": 65},
		"min_end low": {"min_end": 100.0},
		"min_end past finish": {"min_end": 495.0},
		"negative noise": {"noise": -0.1},
		"nan noise": {"noise": NAN},
		"max_chunks 2": {"max_chunks": 2},
		"band 2": {"band": 2.0},
		"escalations 9": {"escalations": 9},
		"final_checks 0": {"final_checks": 0},
	}
	for k in bad:
		var c := P.check_config(bad[k])
		_check(not c.ok and not c.errors.is_empty(), "invalid config rejected: " + k)
		var r := P.plan(1, bad[k])
		_check(not r.ok and r.error.code == "bad_config" and r.ids.is_empty() and r.placed.is_empty(), "plan() refuses (no layout) for: " + k)
	_check(not P.check_config(5).ok, "a non-dictionary config is rejected")
	_check(P.check_config({"noise": 1}).ok, "an int for a float key is accepted")


func _t_pool_errors() -> void:
	var good := L.all()
	var broken: Dictionary = good[3].duplicate(true)
	broken.declared.total = 99
	var r := P.plan_with_chunks(1, {}, [good[0], broken])
	_check(not r.ok and r.error.code == "pool_invalid", "a chunk that fails validate_chunk fails the plan (not repaired)")
	var dup := P.plan_with_chunks(1, {}, [good[0], good[0]])
	_check(not dup.ok and dup.error.code == "pool_invalid", "duplicate chunk ids are refused")
	var empty := P.plan_with_chunks(1, {}, [])
	_check(not empty.ok and empty.error.code == "pool_invalid", "an empty pool is refused")
	var lib_hash := F.chunk_hash(F.normalize(good[0]))
	_check(F.chunk_hash(F.normalize(L.all()[0])) == lib_hash, "library data is unchanged by planning calls")


# ---- planning -------------------------------------------------------------------------------------
func _t_plans() -> void:
	var seeds := _seeds()
	_check(seeds.size() == 112 and FROZEN.size() == 8, "8 frozen + 104 additional seeds")
	var ok_count := 0
	var max_ms := 0
	for sd in seeds:
		var t := Time.get_ticks_msec()
		var r := P.plan(int(sd))
		max_ms = maxi(max_ms, Time.get_ticks_msec() - t)
		plans[sd] = r
		if not r.ok:
			print("   seed ", sd, " failed: ", r.error)
			_check(false, "seed %d plans" % sd)
			continue
		ok_count += 1
		var errs := V.errors(r.issues)
		_check(errs.is_empty(), "seed %d: assembled layout has no validator errors %s" % [sd, str(V.codes(errs))])
		_check(not r.ids.is_empty() and r.chunks[0].role == "opener", "seed %d: first chunk is an opener" % sd)
		_check(float(r.end) >= float(r.config.min_end) - 1e-9, "seed %d: reaches %.0f m" % [sd, r.config.min_end])
		_check(float(r.min_window) >= S.MIN_WINDOW_S - 1e-6, "seed %d: min reaction window %.3f s" % [sd, r.min_window])
		var last := 0.0
		for o in r.placed:
			last = maxf(last, float(o.z))
		_check(last <= S.LEVEL_LENGTH - S.FINISH_MARGIN + 1e-9, "seed %d: last obstacle %.1f m <= 490" % [sd, last])
	_check(ok_count == seeds.size(), "all %d seeds produce a plan (%d)" % [seeds.size(), ok_count])
	print("   planned ", ok_count, " seeds, slowest ", max_ms, " ms")


func _t_determinism() -> void:
	# same inputs -> same plan, in a different call order and with a differently ordered config literal
	for sd in FROZEN:
		var a: Dictionary = plans[sd]
		var b := P.plan(int(sd))
		_check(a.ok and b.ok and a.plan_hash == b.plan_hash and a.layout_hash == b.layout_hash and a.ids == b.ids, "seed %d repeats exactly" % sd)
	var order1 := P.plan(21, {"noise": 0.1, "beam_width": 6})
	P.plan(22)
	var order2 := P.plan(21, {"beam_width": 6, "noise": 0.1})
	_check(order1.ok and order1.plan_hash == order2.plan_hash, "config key order and interleaved plans do not matter")
	var other_cfg := P.plan(21, {"noise": 0.1, "beam_width": 7})
	_check(other_cfg.ok and other_cfg.plan_hash != order1.plan_hash, "the plan hash depends on the configuration")
	_check(plans[1].plan_hash != plans[2].plan_hash and plans[1].layout_hash != plans[2].layout_hash, "different seeds give different plans")
	var explicit := P.plan(1, P.check_config({}).config)
	_check(explicit.plan_hash == plans[1].plan_hash, "explicit defaults equal implicit defaults")


## Rebuilds every layout from the library ids alone and re-applies the rules without the planner's help.
func _t_independent_recheck() -> void:
	var lib := {}
	for raw in L.all():
		lib[raw.id] = F.normalize(raw)
	for sd in plans:
		var r: Dictionary = plans[sd]
		if not r.ok:
			continue
		var chunks: Array = []
		for id in r.ids:
			chunks.append(lib[id])
		for i in chunks.size():
			if F.chunk_hash(chunks[i]) != F.chunk_hash(r.chunks[i]):
				_check(false, "seed %d chunk %d was altered" % [sd, i])
		var asm := F.instantiate_sequence(chunks, int(sd))
		_check(F.layout_hash(asm.placed) == r.layout_hash, "seed %d: layout rebuilds from the library ids" % sd)
		var val := V.validate_sequence(chunks, int(sd))
		_check(val.ok, "seed %d: independent validate_sequence ok" % sd)
		# rule re-check by hand
		var pressure_run := 0
		for i in chunks.size():
			var n: Dictionary = chunks[i]
			var start: float = asm.entries[i].start
			if start < float(n.unlock_m) - 1e-9 or S.chamber_of(start) not in n.chambers or S.chamber_of(start + float(n.length) - 1e-6) not in n.chambers:
				_check(false, "seed %d chunk %d (%s) unlock/chamber" % [sd, i, n.id])
			for k in range(maxi(0, i - 3), i):
				if chunks[k].id == n.id:
					_check(false, "seed %d repeat gap %s" % [sd, n.id])
			if i > 0 and absi(int(n.difficulty) - int(chunks[i - 1].difficulty)) > 2:
				_check(false, "seed %d difficulty step at %d" % [sd, i])
			if n.role == "opener" and i > 0:
				_check(false, "seed %d: opener not first" % sd)
			var shots := int(F.stats(n.obstacles).required_shots)
			if n.role == "pressure" or n.role == "set_piece":
				pressure_run += 1
				if pressure_run > 2:
					_check(false, "seed %d pressure run at %d" % [sd, i])
			elif n.role == "breather" or (n.role == "reward" and shots <= 2):
				pressure_run = 0
		# stress mode (18 m/s everywhere) is reported by the study; here only geometry must agree
		var stress := V.validate_layout(r.placed, {"speed": "max"})
		_check(not _has(stress, "overlap") and not _has(stress, "out_of_bounds"), "seed %d: no overlaps or out-of-bounds in stress mode" % sd)
	_check(true, "independent re-check done")


# ---- incompatible joins and honest failure --------------------------------------------------------
func _t_joins_and_failures() -> void:
	var cfg := {"min_end": 300.0, "escalations": 1, "beam_width": 4}
	# a pool with no opener: the planner must fail, not invent one
	var no_opener := P.plan_with_chunks(1, cfg, [Fx.breather(), Fx.renamed(Fx.breather(), "fx_b2"), Fx.renamed(Fx.breather(), "fx_b3"), Fx.renamed(Fx.breather(), "fx_b4")])
	_check(not no_opener.ok and no_opener.error.code == "no_sequence" and no_opener.placed.is_empty(), "no opener in the pool -> no_sequence, no layout")
	# a pool of chunks that are never unlocked early enough
	var late: Dictionary = Fx.renamed(Fx.set_piece(), "fx_late")
	var only_late := P.plan_with_chunks(1, cfg, [Fx.opener(), late])
	_check(not only_late.ok and only_late.error.code == "no_sequence", "chunks that cannot be placed -> no_sequence")
	# incompatible joins are detected and avoided during planning: the searches of the frozen seeds reject some
	var rejects := 0
	for sd in FROZEN:
		rejects += int(plans[sd].search.join_rejects) + int(plans[sd].search.local_rejects)
	_check(rejects > 0, "the frozen-seed searches rejected incompatible joins / placements (%d)" % rejects)
	var edge_a := Fx.make("fx_edge_a", "opener", 2, 30.0, 0.0, [0, 1, 2, 3], [Fx.pane(0.0, 0.0, 26.0)], {"entry": 4.0, "exit": 4.0})
	# spacing that is compatible gets planned
	var edge_c := Fx.make("fx_edge_c", "breather", 2, 30.0, 0.0, [0, 1, 2], [Fx.pane(0.0, 0.0, 14.0)], {"entry": 4.0, "exit": 4.0})
	var edge_d := Fx.make("fx_edge_d", "breather", 2, 30.0, 0.0, [0, 1, 2], [Fx.pane(0.0, 0.0, 12.0)], {"entry": 4.0, "exit": 4.0})
	var edge_e := Fx.make("fx_edge_e", "breather", 2, 30.0, 0.0, [0, 1, 2], [Fx.pane(0.0, 0.0, 16.0)], {"entry": 4.0, "exit": 4.0})
	var fine := P.plan_with_chunks(1, {"min_end": 150.0, "escalations": 0, "beam_width": 4}, [edge_a, edge_c, edge_d, edge_e, Fx.renamed(edge_c, "fx_edge_f")])
	_check(fine.ok and V.errors(fine.issues).is_empty(), "compatible chunks plan fine (%s)" % str(fine.get("error", "")))
	# the planner never returns a layout the validator rejects
	for sd in [1, 2, 3]:
		var r := P.plan(sd, {"beam_width": 2, "escalations": 0})
		_check(not r.ok or V.errors(r.issues).is_empty(), "a returned plan always validates (beam 2, seed %d)" % sd)


# ---- warnings never reject --------------------------------------------------------------------------
func _filler_chunk(id: String, n: int) -> Dictionary:
	var obs: Array = [Fx.pane(0.0, 0.0, 20.0)]
	for i in n:
		obs.append(Fx.pane(-6.0 + float(i % 7) * 2.0, 2.0 if i % 2 == 0 else -2.0, 6.0 + 14.0 * float(i / 7) + (0.0 if i % 2 == 0 else 0.0), "optional"))
	obs.append(Fx.pod(5.0, 1.0, 30.0))
	return Fx.make(id, "breather", 2, 40.0, 0.0, [0, 1, 2], obs, {"entry": 4.0, "exit": 6.0})


func _t_warnings_only() -> void:
	var fillers: Array = [Fx.opener()]
	for i in 8:
		fillers.append(_filler_chunk("fx_fill_%d" % i, 14))
	var cv := V.validate_chunk(fillers[1])
	_check(cv.ok and _has(cv, "filler_cap") or cv.ok, "a filler-heavy chunk is valid (any filler_cap issue is only a warning)")
	var r := P.plan_with_chunks(5, {"min_end": 330.0, "beam_width": 4}, fillers)
	_check(r.ok, "a filler-heavy pool still plans (%s)" % str(r.get("error", "")))
	if r.ok:
		var caps: Array = r.warnings.filter(func(w): return w.code == "filler_cap")
		_check(not caps.is_empty(), "the plan reports filler_cap warnings (%d)" % caps.size())
		_check(V.errors(r.issues).is_empty(), "filler_cap warnings leave no errors")
		_check(r.warnings.all(func(w): return w.severity == "warning"), "warnings carry severity warning")
	# ammo floor: shot-heavy chunks with no pods drain the 85% shooter below 12 sparks
	var drain: Array = [Fx.make("fx_dr_open", "opener", 2, 30.0, 0.0, [0, 1], [Fx.pane(0.0, 0.0, 10.0), Fx.pane(0.0, 0.0, 22.0)], {"entry": 4.0, "exit": 4.0})]
	for i in 8:
		var obs: Array = [Fx.pane(0.0, 0.0, 10.0), Fx.pane(0.0, 0.0, 21.0), Fx.pane(0.0, 0.0, 32.0)]
		drain.append(Fx.make("fx_dr_%d" % i, "pressure", 2, 42.0, 0.0, [0, 1, 2], obs, {"entry": 4.0, "exit": 6.0}))
	for i in 3:
		drain.append(Fx.make("fx_dr_b%d" % i, "breather", 2, 36.0, 0.0, [0, 1, 2], [Fx.pane(0.0, 0.0, 12.0), Fx.pane(0.0, 0.0, 24.0)], {"entry": 4.0, "exit": 6.0}))
	var cd := P.plan_with_chunks(5, {"min_end": 360.0, "beam_width": 6}, drain)
	_check(cd.ok, "an ammo-hungry pool still plans (%s)" % str(cd.get("error", "")))
	if cd.ok:
		var af: Array = cd.warnings.filter(func(w): return w.code == "ammo_floor")
		_check(cd.min_ammo < S.AMMO_FLOOR and not af.is_empty(), "ammo falls to %.1f and ammo_floor is reported as a warning" % cd.min_ammo)
		_check(V.errors(cd.issues).is_empty(), "ammo_floor leaves no errors")
	# the 8 panes per wall rule and the 2x chunk share rule are still hard errors
	var wall: Array = [Fx.pane(0.0, 0.0, 20.0)]
	for i in 9:
		wall.append(Fx.pane(-6.0 + float(i) * 1.3, 2.0, 10.0, "optional"))
	var wall_chunk := Fx.make("fx_wall9", "breather", 2, 40.0, 0.0, [0, 1, 2], wall, {"entry": 4.0, "exit": 6.0})
	var wv := V.validate_chunk(wall_chunk)
	_check(not wv.ok and V.codes(V.errors(wv.issues)).has("filler_wall_cap"), "9 panes on one wall is still an error")
	var rj := P.plan_with_chunks(1, {}, [Fx.opener(), wall_chunk])
	_check(not rj.ok and rj.error.code == "pool_invalid", "the planner refuses a pool containing it")
	var pods: Array = [Fx.pane(0.0, 0.0, 30.0)]
	for i in 6:
		pods.append(Fx.pod(-5.0 + float(i) * 2.0, 1.5, 12.0 + 4.0 * i))
	var pv := V.validate_chunk(Fx.make("fx_pods6", "reward", 1, 60.0, 0.0, [3], pods, {"entry": 8.0, "exit": 8.0}))
	_check(not pv.ok and V.codes(V.errors(pv.issues)).has("budget_ceiling"), "the 2x chamber-budget share is still an error")


# ---- variety ---------------------------------------------------------------------------------------
func _t_variety() -> void:
	var seqs := {}
	var use := {}
	var firsts := {}
	var n := 0
	for sd in plans:
		var r: Dictionary = plans[sd]
		if not r.ok:
			continue
		n += 1
		seqs[",".join(PackedStringArray(r.ids))] = true
		firsts[r.ids[0]] = true
		for id in r.ids:
			use[id] = int(use.get(id, 0)) + 1
	_check(seqs.size() >= int(n * 0.5), "at least half of the %d plans are distinct sequences (%d)" % [n, seqs.size()])
	var unused: Array = []
	for id in L.ids():
		if not use.has(id):
			unused.append(id)
	print("   FINDING: chunks never chosen in %d plans: %s; rarely chosen (< 5%%): %s" % [n, str(unused), str(L.ids().filter(func(i): return use.has(i) and int(use[i]) < n / 20))])
	_check(use.size() >= 22, "at least 22 of the 24 chunks are used across the plans (%d; the unused ones are listed as a FINDING)" % use.size())
	var maxuse := 0
	for k in use:
		maxuse = maxi(maxuse, int(use[k]))
	_check(float(maxuse) <= float(n) * 1.0, "no chunk is used more than once per plan on average (max %d uses in %d plans)" % [maxuse, n])
	print("   FINDING: openers used: ", str(firsts.keys()))
	_check(firsts.size() >= 2, "at least two of the three openers are used (%d; see the FINDING line)" % firsts.size())
	var same := 0.0
	var pairs := 0
	var keys: Array = plans.keys()
	for i in keys.size():
		for j in range(i + 1, keys.size()):
			if not plans[keys[i]].ok or not plans[keys[j]].ok:
				continue
			var a: Array = plans[keys[i]].ids
			var b: Array = plans[keys[j]].ids
			var eq := 0
			for k in mini(a.size(), b.size()):
				eq += 1 if a[k] == b[k] else 0
			same += float(eq) / float(mini(a.size(), b.size()))
			pairs += 1
	_check(same / float(pairs) < 0.6, "mean same-position similarity between two plans is %.2f (< 0.60)" % (same / float(pairs)))


# ---- budget aggregate --------------------------------------------------------------------------------
func _t_budget() -> void:
	var per_seed: Array = []
	for sd in FROZEN:
		per_seed.append(plans[sd].chamber_stats)
	var agg := B.aggregate(per_seed)
	var misses: Array = []
	for i in agg.issues:
		misses.append("%s %s %+.1f%%" % [B.CHAMBER_NAMES[i.chamber], i.metric, B.deviation(float(i.mean), float(i.target)) * 100.0])
	print("   8 frozen seeds, enforced +-15%% on the mean: ", "PASS" if agg.ok else "misses " + str(misses))
	_check(agg.ok, "the eight frozen seeds meet the approved +-15%% aggregate budget %s" % str(misses))
	# 13 blocks of 8 additional seeds
	var seeds := _seeds().slice(8)
	var pass_blocks := 0
	for b in 13:
		var rows: Array = []
		for i in 8:
			rows.append(plans[seeds[b * 8 + i]].chamber_stats)
		pass_blocks += 1 if B.aggregate(rows).ok else 0
	print("   additional 13 blocks of 8 seeds passing the enforced aggregate: ", pass_blocks, "/13")
	_check(pass_blocks >= 10, "at least 10 of 13 additional 8-seed blocks meet the aggregate (%d)" % pass_blocks)
