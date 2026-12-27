extends SceneTree
## Step 6.1 checks: planner version 2 (affinity, band 0.10, optional Spire relief rule, memoised search).
const P := preload("res://scripts/generation/chunk_planner.gd")
const Lib := preload("res://scripts/generation/chunk_library.gd")
const Cand := preload("res://scripts/generation/ember_v2_candidate_library.gd")
const V := preload("res://scripts/generation/chunk_validator.gd")
const V1_LAYOUTS := {1: "abd8a746025bb591e981d5cd294d3fe68433b29aafc511adc1ac13e472250c4a", 2: "9649d7a7f46cd969d05bd9e823edbef5db55d17fb1a3f871584972cd0fb235c4",
	3: "b0c65d6a42649fa99973f696c29d7ad4e5aad1d7e939070ef4564d7a6db11c4e", 21: "a922a0a219bfd4e55a51e06212a192e5207a0036abe69ee6e5fd187fb49fa9f4",
	22: "e4e4835ae8be43bd3f988c595a1d7e9d1430bb3adc9998571f167fb7fb0fffec", 100: "d2f4a70a837b6c1a1518ffad4e3d57d45810c8ae42b88b63e483d52fd1fdfafc",
	777: "317d5bcfe7ff63d442347e4b325ebef7099590a1fe959b7b864c41adaf2dafb6", 12345: "87b0aff5dae49a4a88c9533ccd54d5328ec1a031b803e9d4c98f5e8cfeb7356d"}
var ok := 0
var bad := 0


func _t(c: bool, msg: String) -> void:
	if c:
		ok += 1
	else:
		bad += 1
		print("FAIL: ", msg)


func _initialize() -> void:
	_t(P.PLANNER_VERSION == 2 and Lib.LIBRARY_VERSION == 1 and Lib.all().size() == 24, "versions and library size")
	_t(P.check_config({}).config.affinity == 0.25 and P.check_config({}).config.band == 0.10, "v2 defaults")
	var v1: Dictionary = P.check_config({"generator_version": 1}).config
	_t(v1.affinity == 0.0 and v1.band == 0.12 and int(v1.min_spire_relief) == 0, "generator_version 1 restores the Step 6 settings")
	_t(not P.check_config({"generator_version": 3}).ok, "unsupported version rejected")
	_t(not P.check_config({"min_spire_relief": 9}).ok and not P.check_config({"affinity": 9.0}).ok, "range checks")
	for sd in V1_LAYOUTS:
		var r: Dictionary = P.plan(int(sd), {"generator_version": 1})
		_t(r.ok and r.layout_hash == V1_LAYOUTS[sd], "v1 reproduces the Step 6 layout for seed %d" % sd)
	for sd in [1, 777, 10001, 500009]:
		var a: Dictionary = P.plan(sd)
		var b: Dictionary = P.plan(sd)
		_t(a.ok and a.plan_hash == b.plan_hash and a.layout_hash == b.layout_hash, "v2 deterministic seed %d" % sd)
	var distinct := {}
	for sd in [1, 2, 3, 21, 22, 100, 777, 12345]:
		distinct[",".join(PackedStringArray(P.plan(sd).ids))] = true
	_t(distinct.size() == 8, "8 frozen seeds give 8 different sequences")
	for sd in [3, 10593, 10778]:
		var r: Dictionary = P.plan(sd, {"min_spire_relief": 1})
		_t(r.ok and P._spire_relief(r.chunks) >= 1, "min_spire_relief gives a Spire relief chunk (seed %d)" % sd)
	var alts := P.alternatives(21, {}, 8)
	var seen := {}
	var all_valid := true
	for a in alts:
		seen[",".join(PackedStringArray(a.ids))] = true
		all_valid = all_valid and a.valid
	_t(alts.size() == 8 and seen.size() == 8 and all_valid, "alternatives(): 8 distinct fully valid sequences")
	_t(alts[0].ids == P.plan(21).ids, "the first valid alternative is what plan() returns")
	_candidate_tests()
	print("phase 4 planner v2 tests: %d checks passed, %d failed" % [ok, bad])
	print("PHASE4_PLANNER_V2 " + ("PASS" if bad == 0 else "FAIL"))
	quit(1 if bad > 0 else 0)


## Deep equality by value. The two libraries write whole numbers differently (6.0 / 6), which JSON text keeps apart.
func _same(a: Variant, b: Variant) -> bool:
	if a is Dictionary and b is Dictionary:
		if a.size() != b.size():
			return false
		for k in a:
			if not b.has(k) or not _same(a[k], b[k]):
				return false
		return true
	if a is Array and b is Array:
		if a.size() != b.size():
			return false
		for i in a.size():
			if not _same(a[i], b[i]):
				return false
		return true
	if (a is int or a is float) and (b is int or b is float):
		return float(a) == float(b)
	return typeof(a) == typeof(b) and a == b


func _candidate_tests() -> void:
	print("-- ember v2 candidate")
	_t(Cand.CANDIDATE_VERSION == 2 and Cand.all().size() == 25 and Cand.CHUNK_COUNT == 25, "candidate has 25 chunks")
	var v1: Dictionary = {}
	for c in Lib.all():
		v1[c.id] = c
	var changed := []
	for c in Cand.all():
		var vv := V.validate_chunk(c)
		_t(vv.ok and V.errors(vv.issues).is_empty(), "candidate chunk %s validates" % c.id)
		if not v1.has(c.id):
			changed.append(c.id + " (new)")
		elif not _same(v1[c.id], c):
			changed.append(c.id)
	changed.sort()
	_t(changed == ["ember_split_walls", "ember_stagger_walls (new)"], "only the two approved Ember changes differ from Version 1 (%s)" % str(changed))
	var sw: Dictionary = Cand.get_chunk("ember_split_walls")
	_t(sw.obstacles.size() == Lib.get_chunk("ember_split_walls").obstacles.size() + 1 and sw.declared.required_shots == 3 and sw.declared.base_points == 130, "split_walls +1 mandatory pane")
	_t(_same(Cand.get_chunk("slider_gate_pair"), Lib.get_chunk("slider_gate_pair")), "slider_gate_pair unchanged")
	_t(Lib.LIBRARY_VERSION == 1 and Lib.all().size() == 24 and P.pool().size() == 24 and P.pool().filter(func(n): return n.id == "ember_stagger_walls").is_empty(), "Version 1 library and default pool are untouched")
	_t(P.candidate_pool().size() == 25, "candidate pool has 25 chunks")
	var distinct := {}
	for sd in [1, 2, 3, 21, 22, 100, 777, 12345, 500009, 900007]:
		var a: Dictionary = P.plan_candidate(sd, {"spire_relief_pref": 0.5})
		var b: Dictionary = P.plan_candidate(sd, {"spire_relief_pref": 0.5})
		_t(a.ok and b.ok and a.plan_hash == b.plan_hash and a.layout_hash == b.layout_hash and a.ids == b.ids, "candidate plan deterministic seed %d" % sd)
		_t(a.ok and a.config.library_version == 2, "candidate plan records library_version 2")
		var vs := V.validate_sequence(a.chunks, sd)
		_t(vs.ok and vs.layout_hash == a.layout_hash, "candidate plan passes the complete-layout validator seed %d" % sd)
		_t(P.plan(sd).plan_hash != a.plan_hash, "candidate and Version 1 plans are distinguishable")
		distinct[",".join(PackedStringArray(a.ids))] = true
	_t(distinct.size() >= 8, "candidate plans differ across seeds")
	var d0: Dictionary = P.plan(21)
	_t(d0.ok and not d0.ids.has("ember_stagger_walls") and d0.config.spire_relief_pref == 0.0, "default plan() never uses the candidate and the soft Spire preference is off by default")
	_t(not P.check_config({"spire_relief_pref": 5.0}).ok, "spire_relief_pref range check")
	# approved follow-up: candidate default is a SOFT 0.5 Spire preference; V1 default stays 0; new knobs are off / neutral
	var cd: Dictionary = P.plan_candidate(21)
	_t(cd.ok and cd.config.spire_relief_pref == 0.5, "candidate planner default spire_relief_pref = 0.5")
	_t(P.plan_candidate(21, {"spire_relief_pref": 0.0}).config.spire_relief_pref == 0.0, "explicit 0 overrides the candidate default")
	_t(cd.config.opener_affinity == 0.5 and cd.config.shots_weight == 1.0 and int(cd.config.min_spire_relief) == 0, "candidate defaults: opener_affinity 0.5, shots_weight 1.0, no hard Spire rule")
	_t(P.plan_candidate(21, {"opener_affinity": 0.0}).config.opener_affinity == 0.0, "explicit 0 overrides the candidate opener_affinity")
	_t(P.plan(21).config.opener_affinity == 0.0 and P.DEFAULTS.opener_affinity == 0.0 and P.DEFAULTS.spire_relief_pref == 0.0, "runtime / plain planner defaults stay 0")
	_t(P.plan(21).config.spire_relief_pref == 0.0 and P.check_config({}).config.shots_weight == 1.0 and P.check_config({}).config.opener_affinity == 0.0 and int(P.check_config({}).config.min_spire_relief) == 0, "V1 default pref 0, shots_weight 1, opener_affinity 0, no hard Spire rule")
	_t(not P.check_config({"shots_weight": 9.0}).ok and not P.check_config({"opener_affinity": 9.0}).ok, "shots_weight / opener_affinity range checks")
	# the soft preference never invalidates a plan: even a huge preference gives a fully valid layout
	var big: Dictionary = P.plan_candidate(3, {"spire_relief_pref": 3.0})
	_t(big.ok and V.validate_sequence(big.chunks, 3).ok, "soft preference at its maximum still yields a valid layout")
	_t(P.plan_candidate(21, {"opener_affinity": 1.0}).ok and P.plan_candidate(21, {"shots_weight": 1.5}).ok, "opener_affinity and shots_weight plans are valid")
	# isolation allowlist: the planner may preload chunk_*.gd files and EXACTLY ONE other file, the candidate data
	var extra := []
	for line in FileAccess.get_file_as_string("res://scripts/generation/chunk_planner.gd").split("\n"):
		if line.contains("preload(") and not line.contains("res://scripts/generation/chunk_"):
			extra.append(line.strip_edges())
	_t(extra.size() == 1 and String(extra[0]).contains("res://scripts/generation/ember_v2_candidate_library.gd"), "planner preloads exactly one non-chunk file: the candidate library (%s)" % str(extra))
	var users := []
	for dir in ["res://scripts/core", "res://scripts/world", "res://scripts/obstacles", "res://scripts/strategy"]:
		var d := DirAccess.open(dir)
		if d == null:
			continue
		for f in d.get_files():
			if f.ends_with(".gd") and FileAccess.get_file_as_string(dir.path_join(f)).contains("ember_v2_candidate"):
				users.append(f)
	_t(users.is_empty() and not FileAccess.get_file_as_string("res://main.gd").contains("ember_v2_candidate"), "no runtime script mentions the candidate library")
