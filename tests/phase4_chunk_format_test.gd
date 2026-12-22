extends SceneTree
## Phase 4, Step 4: chunk format unit tests (pure data; no scene, no spawning).
## Run: Godot --headless --path . -s tests/phase4_chunk_format_test.gd
const Schema := preload("res://scripts/generation/chunk_schema.gd")
const Format := preload("res://scripts/generation/chunk_format.gd")
const Validator := preload("res://scripts/generation/chunk_validator.gd")
const Budgets := preload("res://scripts/generation/chunk_budgets.gd")
const Fx := preload("res://tests/phase4_chunk_fixtures.gd")
const Select := preload("res://scripts/generation/generator_select.gd")

var checks := 0
var failed := 0


func _check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failed += 1
		print("FAIL: ", what)


func _sev(res: Dictionary, code: String) -> String:
	for i in res.issues:
		if i.code == code:
			return i.severity
	return ""


func _has(res: Dictionary, code: String) -> bool:
	return code in Validator.codes(res.issues)


func _errs(res: Dictionary) -> String:
	return str(Validator.codes(Validator.errors(res.issues)))


func _initialize() -> void:
	_run()
	print("phase 4 chunk format tests: %d checks passed, %d failed" % [checks - failed, failed])
	print("PHASE4_CHUNK_FORMAT PASS" if failed == 0 else "PHASE4_CHUNK_FORMAT FAIL")
	quit(0 if failed == 0 else 1)


func _run() -> void:
	_t_schema_matches_game()
	_t_independence()
	_t_budget_data()
	_t_valid_chunks()
	_t_structure()
	_t_metadata()
	_t_geometry()
	_t_timing()
	_t_roles_and_budgets()
	_t_variants()
	_t_determinism()
	_t_sequences()
	_t_layout()
	_t_aggregate()
	_t_phase3_default()


# =========================================================================================
func _t_schema_matches_game() -> void:
	## The schema keeps its own copy of the facts it needs; here (and only here) it is compared
	## with the shipped definitions, so a drift fails a test without a runtime dependency.
	var tuning := load("res://scripts/strategy/strategy_tuning.gd")
	var spawner := load("res://scripts/obstacles/obstacle_spawner.gd")
	var unlock_expect := {"frost_pane": 0.0, "pulse_bloom": 30.0, "resin_wall": 40.0, "prism_spinner": 55.0,
		"slider_gate": 70.0, "obsidian_slab": 130.0, "ember_mine": 170.0, "brass_pendulum": 230.0, "seed_pod": 0.0}
	var cat_names := {0: "mandatory", 1: "optional", 2: "hazard", 3: "collectible"}
	var motion_names := {0: "static", 1: "slide", 2: "swing", 3: "rotate", 4: "pulse", 5: "bob"}
	var shape_names := {0: "slab", 1: "sphere"}
	var defs := ObstacleDefs.all()
	_check(defs.size() == Schema.ARCHETYPES.size(), "archetype count matches ObstacleDefs (%d)" % defs.size())
	for d in defs:
		var id := String(d.id)
		_check(Schema.ARCHETYPES.has(id), "archetype known: " + id)
		if not Schema.ARCHETYPES.has(id):
			continue
		var a: Dictionary = Schema.ARCHETYPES[id]
		_check(a.cat == cat_names[d.category], id + " category")
		_check(a.shape == shape_names[d.shape], id + " shape")
		_check(a.motion == motion_names[d.motion], id + " motion")
		_check(is_equal_approx(a.hx, d.half.x) and is_equal_approx(a.hy, d.half.y), id + " half extents")
		_check(is_equal_approx(a.thick, d.thickness) or a.shape == "sphere", id + " thickness")
		_check(a.hp == d.hp, id + " hp")
		_check(a.tints == d.tints, id + " tints")
		_check(is_equal_approx(a.amp, d.amp) and is_equal_approx(a.rope, d.rope), id + " amp / rope")
		_check(a.reward == d.reward_ammo, id + " reward ammo")
		_check(a.points == tuning.points_of(d.id), id + " base points")
		_check(is_equal_approx(a.unlock, unlock_expect[id]), id + " unlock distance")
		_check(a.hp >= 1, id + " is destroyable (hp >= 1)")
		_check(a.cat in a.cats, id + " default category is allowed")
	# unlock distances also come from the Phase 3 pattern table
	var pattern_unlocks := {}
	for p in spawner.PATTERNS:
		pattern_unlocks[String(p.fn)] = p.unlock
	_check(pattern_unlocks["_obsidian"] == Schema.ARCHETYPES.obsidian_slab.unlock, "obsidian unlock = Phase 3 pattern")
	_check(pattern_unlocks["_mine"] == Schema.ARCHETYPES.ember_mine.unlock, "mine unlock = Phase 3 pattern")
	_check(pattern_unlocks["_pendulum"] == Schema.ARCHETYPES.brass_pendulum.unlock, "pendulum unlock = Phase 3 pattern")
	_check(pattern_unlocks["_slider"] == Schema.ARCHETYPES.slider_gate.unlock, "slider unlock = Phase 3 pattern")
	_check(pattern_unlocks["_resin_gate"] == Schema.ARCHETYPES.resin_wall.unlock, "resin unlock = Phase 3 pattern")
	# level constants
	_check(Schema.TUNNEL_HALF_W * 2.0 == Config.TUNNEL_W and Schema.TUNNEL_HALF_H * 2.0 == Config.TUNNEL_H, "tunnel size")
	_check(Schema.LEVEL_LENGTH == Config.LEVEL_LENGTH, "level length")
	_check(Schema.CHAMBER_LEN == EnvironmentArt.ZONE_LEN and Schema.CHAMBER_COUNT == EnvironmentArt.ZONES.size(), "chambers")
	_check(Schema.BASE_SPEED == Config.BASE_SPEED and Schema.MAX_SPEED == Config.MAX_SPEED, "speed limits")
	# The planner models fairness with its own 30-spark budget. The game now starts a run with Config.START_BALLS (10),
	# a deliberate difficulty choice, so the two are no longer tied together.
	_check(Schema.START_SPARKS == 30, "planner start sparks budget")
	_check(Schema.SPARK_RANGE == Config.BALL_RANGE, "spark range")
	_check(Schema.ARCHETYPES.seed_pod.reward == Config.CRYSTAL_BONUS, "pod reward")
	_check(Schema.FINISH_MARGIN == Pacing.PROFILES[&"current"].last_margin, "finish margin = approved pacing margin")
	_check(Schema.speed_at(0.0) == 8.0 and Schema.speed_at(500.0) == 18.0 and Schema.speed_at(2000.0) == 20.0, "speed model")
	_check(Schema.chamber_of(0.0) == 0 and Schema.chamber_of(124.9) == 0 and Schema.chamber_of(125.0) == 1 and Schema.chamber_of(499.0) == 3, "chamber_of")
	_check(Schema.MIN_WINDOW_S == 0.25, "provisional reaction threshold is 0.25 s")


func _source(path: String) -> String:
	var f := FileAccess.open(path, FileAccess.READ)
	return f.get_as_text() if f != null else ""


func _t_independence() -> void:
	var forbidden := ["ObstacleSpawner", "Pacing", "ObstacleField", "ObstacleDefs", "ObstacleDef", "StrategyTuning", "EnvironmentArt",
		"Config.", "World", "Node", "get_tree", "res://scripts/world", "res://scripts/obstacles", "res://scripts/core",
		"res://scripts/strategy", "randomize"]
	for f in ["chunk_schema", "chunk_budgets", "chunk_format", "chunk_validator"]:
		var src := _source("res://scripts/generation/%s.gd" % f)
		_check(src.length() > 500, f + " readable")
		var code := ""
		for line in src.split("\n"):
			if not line.strip_edges().begins_with("#"):
				code += line + "\n"
		var hit := ""
		for w in forbidden:
			if code.contains(w):
				hit = w
		_check(hit == "", "%s does not reference Phase 3 / scene code (%s)" % [f, hit])
		for line in code.split("\n"):
			if line.contains("preload("):
				_check(line.contains("res://scripts/generation/chunk_"), f + " preloads only chunk files: " + line.strip_edges())
	# the global random functions are never used (only private generators)
	var fmt := _source("res://scripts/generation/chunk_format.gd")
	_check(not fmt.contains("randi()") or fmt.contains("rng.randi()"), "no global randi()")


func _t_budget_data() -> void:
	var proposal := [[29.5, 6.6, 337.5, 4.9], [29.3, 7.9, 359.4, 7.4], [28.9, 8.5, 376.2, 6.5], [26.8, 7.5, 336.9, 5.9]]
	for c in 4:
		_check(absf(Budgets.target(c, "total") - proposal[c][0]) <= 0.051, "chamber %d total target ~ approved figure" % c)
		_check(absf(Budgets.target(c, "mandatory_hazard") - proposal[c][1]) <= 0.051, "chamber %d mandatory+hazard" % c)
		_check(absf(Budgets.target(c, "base_points") - proposal[c][2]) <= 0.051, "chamber %d base points" % c)
		_check(absf(Budgets.target(c, "pods") - proposal[c][3]) <= 0.051, "chamber %d pods" % c)
		_check(Budgets.FILLER_CAP[c] == ceili(1.5 * Budgets.target(c, "filler")), "chamber %d filler cap = ceil(1.5 x mean)" % c)
	_check(Budgets.TOLERANCE == 0.15 and Budgets.SEED_COUNT == 8, "+-15% on 8 seeds")
	_check(Budgets.ENFORCED == ["total", "mandatory_hazard", "base_points", "required_shots", "pods"], "enforced metrics")
	# recompute the targets from the Phase 3 measurement table itself, when it is available
	var path := ProjectSettings.globalize_path("res://").path_join("../phase4_measurement/TABLES.md")
	var text := _source(path)
	if text == "":
		print("note: TABLES.md not found, measurement cross-check skipped")
		return
	var re := RegEx.new()
	re.compile("\\| (\\d+) \\| ([1-4]) \\| (\\d+) \\| (\\d+) \\| (\\d+) \\| (\\d+) \\| (\\d+) \\| (\\d+) \\| (\\d+)/(\\d+)/(\\d+) \\|")
	var per := {}
	for m in re.search_all(text):
		var seed_id := int(m.get_string(1))
		var c := int(m.get_string(2)) - 1
		if not per.has(seed_id):
			per[seed_id] = [{}, {}, {}, {}]
		per[seed_id][c] = {"total": int(m.get_string(3)), "mandatory_hazard": int(m.get_string(4)) + int(m.get_string(5)),
			"optional": int(m.get_string(6)), "pods": int(m.get_string(7)), "required_shots": int(m.get_string(8)),
			"base_points": int(m.get_string(9)) + int(m.get_string(10)) + int(m.get_string(11))}
	_check(per.size() == 8, "measurement table has 8 seeds")
	var seeds: Array = []
	for k in per:
		var chambers: Array = []
		for c in 4:
			var s: Dictionary = per[k][c].duplicate()
			s["filler"] = Budgets.target(c, "filler")
			chambers.append(s)
		seeds.append(chambers)
	var agg := Budgets.aggregate(seeds)
	_check(agg.ok, "Phase 3 measured data satisfies its own budgets: " + str(agg.issues))
	for c in 4:
		for m in Budgets.ENFORCED:
			_check(absf(agg.chambers[c].metrics[m].mean - Budgets.target(c, m)) < 1e-9, "target %d/%s equals the recomputed Phase 3 mean" % [c, m])


# =========================================================================================
func _t_valid_chunks() -> void:
	for c in Fx.all_valid():
		var r := Validator.validate_chunk(c)
		_check(r.ok, "valid fixture %s: %s %s" % [c.id, _errs(r), r.issues.map(func(i): return i.msg)])
		_check(Validator.errors(r.issues).is_empty(), c.id + " has no error issues")
		_check(r.hash.length() == 64, c.id + " has a SHA-256")
	var op := Validator.validate_chunk(Fx.opener())
	_check(op.stats.total == 5 and op.stats.mandatory == 2 and op.stats.filler == 2 and op.stats.pods == 1, "opener stats")
	_check(op.stats.required_shots == 2 and op.stats.base_points == 50, "opener shots / points")
	_check(absf(op.stats.ammo_delta_85 - (5.0 - 2.0 / 0.85)) < 0.002, "opener ammo delta, 85% shooter")
	var pr := Validator.validate_chunk(Fx.pressure())
	_check(pr.stats.required_shots == 5 and pr.stats.base_points == 30 + 15 + 10 + 20 + 10, "pressure stats (obsidian = 3 shots)")
	var se := Validator.validate_chunk(Fx.set_piece())
	_check(se.stats.hazard == 3 and se.stats.required_shots == 4, "set piece stats (pendulum = 2 shots)")
	# boundary lengths are legal, just outside is not
	for L in [24.0, 60.0]:
		var r := Validator.validate_chunk(Fx.plain(L))
		_check(not _has(r, "length_range"), "length %.0f is legal" % L)
		_check(r.ok, "plain %.0f chunk fully valid: %s" % [L, _errs(r)])
	for L in [23.9, 60.1]:
		_check(_has(Validator.validate_chunk(Fx.plain(L)), "length_range"), "length %.1f is illegal" % L)


func _t_structure() -> void:
	var base := Fx.opener()
	_check(_has(Validator.validate_chunk(42), "bad_type"), "not a Dictionary")
	_check(_has(Validator.validate_chunk([]), "bad_type"), "array is not a chunk")
	for k in Schema.CHUNK_KEYS:
		var c: Dictionary = base.duplicate(true)
		c.erase(k)
		_check(_has(Validator.validate_chunk(c), "missing_key"), "missing key " + k)
	var c1: Dictionary = base.duplicate(true)
	c1["extra"] = 1
	_check(_has(Validator.validate_chunk(c1), "unknown_key"), "unknown chunk key")
	var c2: Dictionary = base.duplicate(true)
	c2.length = "30"
	_check(_has(Validator.validate_chunk(c2), "bad_type"), "length as string")
	var c3: Dictionary = base.duplicate(true)
	c3.length = NAN
	_check(_has(Validator.validate_chunk(c3), "bad_type"), "NaN length")
	var c4: Dictionary = base.duplicate(true)
	c4.obstacles[0].erase("z")
	_check(_has(Validator.validate_chunk(c4), "missing_key"), "obstacle without z")
	var c5: Dictionary = base.duplicate(true)
	c5.obstacles[0]["color"] = "red"
	_check(_has(Validator.validate_chunk(c5), "unknown_key"), "unknown obstacle key")
	var c6: Dictionary = base.duplicate(true)
	c6.declared.erase("pods")
	_check(_has(Validator.validate_chunk(c6), "missing_key"), "declared without pods")
	var c7: Dictionary = base.duplicate(true)
	c7.obstacles[0].x = INF
	_check(_has(Validator.validate_chunk(c7), "bad_type"), "infinite x")
	var c8: Dictionary = base.duplicate(true)
	c8.difficulty = 2.5
	_check(_has(Validator.validate_chunk(c8), "bad_type"), "fractional difficulty")
	var c9: Dictionary = base.duplicate(true)
	c9.obstacles = "none"
	_check(_has(Validator.validate_chunk(c9), "bad_type"), "obstacles not an array")
	var c10: Dictionary = base.duplicate(true)
	c10.chambers = ["a"]
	_check(_has(Validator.validate_chunk(c10), "bad_type"), "chambers not integers")
	# integral floats (JSON) are accepted
	var c11: Dictionary = base.duplicate(true)
	c11.difficulty = 2.0
	c11.format_version = 1.0
	_check(Validator.validate_chunk(c11).ok, "integral floats accepted (JSON numbers)")


func _t_metadata() -> void:
	var base := Fx.pressure()
	var m := func(key: String, value) -> Dictionary:
		var c: Dictionary = base.duplicate(true)
		c[key] = value
		return Validator.validate_chunk(c)
	_check(_has(m.call("format_version", 2), "bad_version"), "bad version")
	_check(_has(m.call("id", "Bad-Id"), "bad_id"), "bad id characters")
	_check(_has(m.call("id", ""), "bad_id"), "empty id")
	_check(_has(m.call("role", "boss"), "bad_role"), "unknown role")
	_check(_has(m.call("difficulty", 0), "difficulty_range"), "difficulty 0")
	_check(_has(m.call("difficulty", 6), "difficulty_range"), "difficulty 6")
	_check(_has(m.call("chambers", []), "bad_chambers"), "no chambers")
	_check(_has(m.call("chambers", [4]), "bad_chambers"), "chamber 4")
	_check(_has(m.call("chambers", [2, 2]), "bad_chambers"), "duplicate chamber")
	_check(_has(m.call("tags", ["nonsense"]), "bad_tag"), "unknown tag")
	_check(_has(m.call("tags", ["wall", "wall"]), "bad_tag"), "duplicate tag")
	_check(_has(m.call("unlock_m", 100.0), "unlock_too_early"), "obsidian before its unlock")
	_check(not _has(m.call("unlock_m", 130.0), "unlock_too_early"), "unlock exactly at the archetype unlock is fine")
	_check(_has(m.call("unlock_m", 600.0), "chamber_unreachable"), "chamber ends before unlock")
	_check(_has(m.call("unlock_m", -5.0), "bad_unlock"), "negative unlock")
	_check(_has(m.call("obstacles", []), "empty_chunk"), "empty chunk")
	# declared metadata must tell the truth
	var c: Dictionary = base.duplicate(true)
	c.declared.required_shots = 4
	_check(_has(Validator.validate_chunk(c), "declared_mismatch"), "declared shots wrong")
	c = base.duplicate(true)
	c.declared.base_points = 0
	_check(_has(Validator.validate_chunk(c), "declared_mismatch"), "declared points wrong")
	c = base.duplicate(true)
	c.declared.ammo_delta_85 = 3.0
	_check(_has(Validator.validate_chunk(c), "declared_mismatch"), "declared ammo delta wrong")
	# difficulty must agree with the content within one step: 5 shots / 48 m rates 5
	_check(not _has(m.call("difficulty", 4), "difficulty_mismatch"), "declared 4, rated 5: allowed")
	_check(_has(m.call("difficulty", 3), "difficulty_mismatch"), "declared 3, rated 5: too far")
	_check(Format.rated_difficulty(3, 100.0) == 1 and Format.rated_difficulty(4, 100.0) == 2 and Format.rated_difficulty(6, 100.0) == 3
		and Format.rated_difficulty(8, 100.0) == 4 and Format.rated_difficulty(10, 100.0) == 5, "rating band edges")


func _t_geometry() -> void:
	var one := func(obs: Array, extra: Dictionary = {}) -> Dictionary:
		var c := Fx.make("fx_geo", "pressure", 2, 40.0, 130.0, [2, 3], obs, extra)
		return Validator.validate_chunk(c)
	# unknown archetype / category / tint / phase / z range
	_check(_has(one.call([Fx.ob("laser_wall", 0.0, 0.0, 10.0)]), "unknown_archetype"), "unknown archetype")
	_check(_has(one.call([Fx.ob("resin_wall", 0.0, 0.0, 10.0, {"category": "optional"})]), "bad_category"), "resin cannot be optional")
	_check(_has(one.call([Fx.ob("seed_pod", 3.0, 0.0, 10.0, {"category": "mandatory"})]), "bad_category"), "pod cannot be mandatory")
	_check(not _has(one.call([Fx.pane(0.0, 0.0, 10.0, "optional")]), "bad_category"), "frost pane may be optional")
	_check(_has(one.call([Fx.pane(0.0, 0.0, 10.0, "mandatory", 3)]), "bad_tint"), "tint 3 (frost has 0-2)")
	_check(not _has(one.call([Fx.pane(0.0, 0.0, 10.0, "mandatory", 2)]), "bad_tint"), "tint 2 is the last valid tint")
	_check(not _has(one.call([Fx.pane(0.0, 0.0, 10.0, "mandatory", -1)]), "bad_tint"), "tint -1 = seeded, allowed for frost")
	_check(_has(one.call([Fx.ob("resin_wall", 0.0, 0.0, 10.0, {"tint": -1})]), "bad_tint"), "seeded tint needs several tints")
	_check(_has(one.call([Fx.ob("seed_pod", 3.0, 0.0, 10.0, {"phase": 7.0})]), "bad_phase"), "phase 7")
	_check(not _has(one.call([Fx.pod(3.0, 0.0, 10.0)]), "bad_phase"), "phase -1 = seeded, allowed")
	_check(_has(one.call([Fx.pane(0.0, 0.0, -0.5)]), "z_range"), "z before the chunk")
	_check(_has(one.call([Fx.pane(0.0, 0.0, 40.5)]), "z_range"), "z after the chunk")
	_check(not _has(one.call([Fx.pane(0.0, 0.0, 40.0)]), "z_range"), "z at the very end is inside")
	# tunnel bounds: x = 6.05 puts a pane edge exactly on the wall (7.0)
	_check(not _has(one.call([Fx.pane(6.05, 0.0, 10.0, "optional")]), "out_of_bounds"), "pane edge exactly on the wall")
	_check(_has(one.call([Fx.pane(6.2, 0.0, 10.0, "optional")]), "out_of_bounds"), "pane through the wall")
	_check(_has(one.call([Fx.pane(0.0, 2.2, 10.0, "optional")]), "out_of_bounds"), "pane through the ceiling")
	_check(_has(one.call([Fx.ob("slider_gate", 1.0, 0.0, 10.0)]), "out_of_bounds"), "slider sweeps through the wall")
	_check(not _has(one.call([Fx.ob("slider_gate", 0.0, 0.0, 10.0)]), "out_of_bounds"), "centred slider fits")
	# path rules
	_check(_has(one.call([Fx.pane(3.0, 0.0, 10.0, "mandatory")]), "threat_off_path"), "mandatory pane beside the lane")
	_check(_has(one.call([Fx.pane(0.5, 0.0, 10.0, "optional")]), "optional_blocks_path"), "optional pane in the lane")
	_check(_has(one.call([Fx.pane(1.9, 0.0, 10.0, "optional")]), "optional_blocks_path"), "optional pane overlapping the lane edge")
	_check(not _has(one.call([Fx.pane(1.95, 0.0, 10.0, "optional")]), "optional_blocks_path"), "optional pane touching the lane edge")
	_check(not _has(one.call([Fx.pod(0.0, 0.0, 10.0)]), "optional_blocks_path"), "a pod may float in the lane")
	# overlaps
	_check(_has(one.call([Fx.pane(0.0, 0.0, 10.0), Fx.pane(1.0, 0.0, 10.0, "optional")]), "overlap"), "two panes overlap")
	_check(not _has(one.call([Fx.pane(0.0, 0.0, 10.0), Fx.pane(0.0, 1.9, 10.0)]), "overlap"), "panes touching edge to edge")
	_check(_has(one.call([Fx.pane(0.0, 0.0, 10.0), Fx.pane(0.0, 1.8, 10.0)]), "overlap"), "panes overlapping by 0.1")
	_check(_has(one.call([Fx.pane(0.0, 0.0, 10.0), Fx.pane(0.0, 0.0, 10.1)]), "overlap"), "same spot, 0.1 m apart in z")
	_check(not _has(one.call([Fx.pane(0.0, 0.0, 10.0), Fx.pane(0.0, 0.0, 12.0)]), "overlap"), "same spot, 2 m apart in z")
	# motion-swept: the slider's full travel reaches x = 6.3, a static box at x = 4 is far from its rest pose
	_check(_has(one.call([Fx.ob("slider_gate", 0.0, 0.0, 10.0), Fx.pane(4.0, 0.0, 10.0, "optional")]), "overlap"), "slider travel hits a neighbour")
	_check(not _has(one.call([Fx.ob("slider_gate", 0.0, 0.0, 10.0), Fx.pane(4.0, 0.0, 12.0, "optional")]), "overlap"), "same neighbour 2 m deeper is clear")
	_check(_has(one.call([Fx.ob("brass_pendulum", 0.0, 2.9, 10.0), Fx.pane(3.0, 0.0, 10.0, "optional")]), "overlap"), "pendulum swing hits a neighbour")
	_check(_has(one.call([Fx.ob("prism_spinner", -4.0, 0.0, 10.0), Fx.ob("pulse_bloom", -5.0, 0.0, 10.0)]), "overlap"), "spinner circle hits bloom")
	# filler per wall: 7 along y=2 plus 2 at y=0 is 9, 8 is the cap
	var wall: Array = []
	for x in [-6.0, -4.0, -2.0, 0.0, 2.0, 4.0, 6.0]:
		wall.append(Fx.pane(x, 2.0, 10.0, "optional"))
	var eight := wall.duplicate()
	eight.append(Fx.pane(-2.0, 0.0, 10.0, "optional"))
	var nine := eight.duplicate()
	nine.append(Fx.pane(2.0, 0.0, 10.0, "optional"))
	_check(not _has(one.call(eight), "filler_wall_cap"), "8 filler panes in one wall are allowed")
	_check(_has(one.call(nine), "filler_wall_cap"), "9 filler panes in one wall are not")
	var many: Array = []
	for i in 41:
		many.append(Fx.pod(-6.0 + (i % 7) * 2.0, 0.0, 1.0 + float(i / 7) * 3.0))
	_check(_has(one.call(many), "too_many_obstacles"), "41 obstacles in a chunk")


func _t_timing() -> void:
	# chamber 0 only: top speed 10.5 m/s. 2.625 m at 10.5 m/s with one shot = exactly 0.25 s.
	var line := func(gap: float) -> Dictionary:
		return Validator.validate_chunk(Fx.pane_line(2, gap, 10.0, [0]))
	_check(not _has(line.call(2.625), "reaction_window"), "window of exactly 0.25 s passes")
	_check(_has(line.call(2.6), "reaction_window"), "window of 0.2476 s fails")
	_check(not _has(line.call(2.7), "reaction_window"), "window of 0.257 s passes")
	# the same gap is judged at the speed of the LATEST allowed chamber
	var hi := Validator.validate_chunk(Fx.pane_line(2, 2.7, 10.0, [0, 3]))
	_check(_has(hi, "reaction_window"), "2.7 m is fine in chamber 0 but fails when the chunk may sit in chamber 3 (18 m/s)")
	# required shots divide the window: obsidian needs 3 shots
	var ob2 := Fx.make("fx_ob", "pressure", 3, 40.0, 130.0, [0], [Fx.pane(0.0, 0.0, 10.0), Fx.ob("obsidian_slab", 0.0, 0.0, 17.0)], {"entry": 4.0, "exit": 4.0})
	_check(_has(Validator.validate_chunk(ob2), "reaction_window"), "obsidian 7 m after a pane: 0.222 s per shot")
	ob2.obstacles[1].z = 18.0
	_check(not _has(Validator.validate_chunk(ob2), "reaction_window"), "obsidian 8 m after a pane: 0.254 s per shot")
	# same-z threats form one group and their shots add up
	var pair := Fx.make("fx_pair", "pressure", 3, 40.0, 40.0, [0], [Fx.pane(0.0, 0.0, 10.0), Fx.pane(0.0, 0.0, 14.0),
		Fx.pane(0.0, 0.0, 14.2)], {"entry": 4.0, "exit": 4.0})
	_check(_has(Validator.validate_chunk(pair), "reaction_window"), "two panes in one row: 4 m / 2 shots at 10.5 m/s = 0.19 s")
	# unfair sequences: tight windows (< 0.5 s) in a row. 4.2 m at 10.5 m/s = 0.4 s
	var tight3 := Validator.validate_chunk(Fx.pane_line(4, 4.2, 8.0, [0]))
	var tight2 := Validator.validate_chunk(Fx.pane_line(3, 4.2, 8.0, [0]))
	_check(_has(tight3, "tight_run"), "three tight windows in a row")
	_check(not _has(tight2, "tight_run"), "two tight windows in a row are the limit")
	_check(not _has(tight3, "reaction_window"), "0.4 s is tight but not below 0.25 s")
	# shots in one spark range: 6 allowed, 7 not
	var dense6 := Validator.validate_chunk(Fx.pane_line(6, 4.2, 8.0, [0]))
	var dense7 := Validator.validate_chunk(Fx.pane_line(7, 4.2, 8.0, [0]))
	_check(not _has(dense6, "shot_density"), "6 required shots within 30 m")
	_check(_has(dense7, "shot_density"), "7 required shots within 30 m")
	# clearance: threats may not sit in the entry / exit zone
	var cl := Fx.make("fx_clear", "breather", 1, 36.0, 0.0, [0], [Fx.pane(0.0, 0.0, 5.0)], {"entry": 6.0, "exit": 6.0})
	_check(_has(Validator.validate_chunk(cl), "clearance_violated"), "threat at 5 m inside a 6 m entry clearance")
	cl.obstacles[0].z = 6.0
	_check(not _has(Validator.validate_chunk(cl), "clearance_violated"), "threat exactly at the clearance edge")
	cl.obstacles[0].z = 30.5
	_check(_has(Validator.validate_chunk(cl), "clearance_violated"), "threat inside the exit clearance")
	cl.obstacles[0].z = 18.0
	cl.entry_clearance = 3.9
	_check(_has(Validator.validate_chunk(cl), "clearance_min"), "entry clearance under the minimum")
	cl.entry_clearance = 4.0
	cl.exit_clearance = 3.9
	_check(_has(Validator.validate_chunk(cl), "clearance_min"), "exit clearance under the minimum")
	cl.exit_clearance = 4.0
	_check(not _has(Validator.validate_chunk(cl), "clearance_min"), "clearance exactly at the minimum")
	var optional_in_zone := Fx.make("fx_oz", "breather", 1, 36.0, 0.0, [0], [Fx.pane(0.0, 0.0, 18.0), Fx.pod(3.0, 0.0, 1.0)])
	_check(not _has(Validator.validate_chunk(optional_in_zone), "clearance_violated"), "a pod may sit in a clearance zone")


func _t_roles_and_budgets() -> void:
	var haz := Fx.make("fx_b1", "breather", 1, 36.0, 170.0, [3], [Fx.ob("ember_mine", 0.0, 0.0, 18.0)])
	_check(_has(Validator.validate_chunk(haz), "role_rule"), "breather with a hazard")
	var heavy := Fx.make("fx_b2", "breather", 1, 36.0, 0.0, [0], [Fx.pane(0.0, 0.0, 12.0), Fx.pane(0.0, 0.0, 24.0), Fx.pane(0.0, 0.0, 30.0)], {})
	_check(_has(Validator.validate_chunk(heavy), "role_rule"), "breather with 3 required shots")
	var op := Fx.opener()
	op.difficulty = 3
	_check(_has(Validator.validate_chunk(op), "role_rule"), "opener difficulty 3")
	var pr := Fx.pressure()
	pr.difficulty = 1
	_check(_has(Validator.validate_chunk(pr), "role_rule"), "pressure difficulty 1")
	var sp := Fx.make("fx_sp", "set_piece", 3, 40.0, 0.0, [0], [Fx.pod(2.0, 0.0, 10.0)], {})
	_check(_has(Validator.validate_chunk(sp), "role_rule"), "set piece with nothing mandatory")
	var rw := Fx.make("fx_rw", "reward", 1, 36.0, 0.0, [0], [Fx.pane(0.0, 0.0, 18.0)], {})
	_check(_has(Validator.validate_chunk(rw), "reward_missing"), "reward chunk without a reward")
	# chunk budget ceilings: pods in a 60 m chunk that may only sit in chamber 3 (5.875 pods / 125 m x 2)
	var pods := func(n: int) -> Dictionary:
		var obs: Array = [Fx.pane(0.0, 0.0, 30.0)]
		for i in n:
			obs.append(Fx.pod(-5.0 + float(i) * 2.0, 1.5, 12.0 + 4.0 * i))
		return Validator.validate_chunk(Fx.make("fx_pods", "reward", 1, 60.0, 0.0, [3], obs, {"entry": 8.0, "exit": 8.0}))
	_check(not _has(pods.call(5), "budget_ceiling"), "5 pods stay under the ceiling (5.64)")
	_check(_has(pods.call(6), "budget_ceiling"), "6 pods exceed the ceiling (5.64)")
	_check(Budgets.chunk_ceiling_violations({"total": 1, "mandatory_hazard": 1, "base_points": 10, "required_shots": 3, "pods": 1}, 24.0, [0]).is_empty(), "a single obsidian always fits (minimum ceiling)")
	# filler cap per chamber: chamber 2 allows 13
	var filler := func(n: int) -> Dictionary:
		var obs: Array = [Fx.pane(0.0, 0.0, 30.0)]
		for i in n:
			obs.append(Fx.pane(-6.0 + float(i % 7) * 2.0, 2.0, 6.0 + 20.0 * float(i / 7), "optional"))
		return Validator.validate_chunk(Fx.make("fx_fill", "pressure", 2, 60.0, 0.0, [2], obs, {"entry": 4.0, "exit": 4.0}))
	_check(not _has(filler.call(13), "filler_cap"), "13 filler panes: at the chamber 2 cap")
	_check(_has(filler.call(14), "filler_cap"), "14 filler panes: over the chamber 2 cap")
	var f14: Dictionary = filler.call(14)
	_check(_sev(f14, "filler_cap") == "warning" and f14.ok, "Step 6: the filler cap is a warning and does not reject an otherwise valid chunk")
	# aggregates that are not chunk-level data are not applied here (tolerance is 8-seed only)
	_check(not _has(Validator.validate_chunk(Fx.opener()), "budget_average"), "no per-chunk +-15% rule")


func _t_variants() -> void:
	# lane offset: a pane at x = 5.5 survives 0.5 (edge 6.95) but not 1.0 (edge 7.45)
	var mk := func(lane: float) -> Dictionary:
		var c := Fx.make("fx_lane", "breather", 1, 36.0, 0.0, [0], [Fx.pane(0.0, 0.0, 18.0), Fx.pane(5.5, 0.0, 18.0, "optional")],
			{"mirror": true, "lane": lane})
		return Validator.validate_chunk(c)
	_check(not _has(mk.call(0.5), "variant_invalid") and mk.call(0.5).ok, "lane offset 0.5 keeps the layout legal")
	_check(_has(mk.call(1.0), "variant_invalid"), "lane offset 1.0 pushes a pane through the wall")
	_check(_has(mk.call(2.25), "bad_lane_offset"), "lane_offset_max over the limit")
	_check(_has(mk.call(0.3), "bad_lane_offset"), "lane_offset_max not a multiple of 0.25")
	_check(not _has(mk.call(2.0), "bad_lane_offset"), "lane_offset_max = 2.0 is the limit")
	var locked := Fx.make("fx_lk", "breather", 1, 36.0, 0.0, [0], [Fx.pane(0.0, 0.0, 18.0)], {"lane": 1.0})
	var r := Validator.validate_chunk(locked)
	_check(_has(r, "lane_offset_unused") and r.ok, "unused lane offset is only a warning")
	# lane offset moves free obstacles only; mandatory ones stay on the path
	var n := Format.normalize(Fx.opener())
	var shifted := Format.instantiate(n, 100.0, {"mirror": false, "lane_offset": 1.0, "detail_seed": 3})
	for o in shifted:
		if o.lane_locked:
			_check(o.x == 0.0, "lane-locked obstacle stays at x = 0")
		else:
			_check(o.x != 0.0, "free obstacle moves")
	var mirrored := Format.instantiate(n, 100.0, {"mirror": true, "lane_offset": 0.0, "detail_seed": 3})
	var plain := Format.instantiate(n, 100.0, {"mirror": false, "lane_offset": 0.0, "detail_seed": 3})
	for i in plain.size():
		_check(is_equal_approx(mirrored[i].x, -plain[i].x) and mirrored[i].z == plain[i].z, "mirror negates x only (%d)" % i)
	_check(plain[0].z == 110.0, "start distance is added to z")
	# slider / swing phases flip with a mirror so the motion mirrors too
	var sp := Format.normalize(Fx.pressure())
	var m1 := Format.instantiate(sp, 0.0, {"mirror": true, "lane_offset": 0.0, "detail_seed": 1})
	var p1 := Format.instantiate(sp, 0.0, {"mirror": false, "lane_offset": 0.0, "detail_seed": 1})
	for i in p1.size():
		if p1[i].archetype == "slider_gate":
			_check(absf(fposmod(m1[i].phase - p1[i].phase, TAU) - PI) < 0.002, "slider phase shifts by pi when mirrored")


func _t_determinism() -> void:
	var c := Fx.pressure()
	var h := Format.chunk_hash(c)
	_check(h == Format.chunk_hash(c) and h == Format.chunk_hash(c.duplicate(true)), "same chunk, same hash")
	var shuffled: Dictionary = c.duplicate(true)
	shuffled.obstacles.reverse()
	_check(Format.chunk_hash(shuffled) == h, "obstacle order does not change the hash")
	var tag_order: Dictionary = c.duplicate(true)
	tag_order.tags.reverse()
	_check(Format.chunk_hash(tag_order) == h, "tag order does not change the hash")
	var moved: Dictionary = c.duplicate(true)
	moved.obstacles[0].z = float(moved.obstacles[0].z) + 0.01
	_check(Format.chunk_hash(moved) != h, "moving one obstacle by 1 cm changes the hash")
	var recat: Dictionary = c.duplicate(true)
	recat.difficulty = 3
	_check(Format.chunk_hash(recat) != h, "metadata is part of the hash")
	_check(Format.chunk_hash(Fx.opener()) != Format.chunk_hash(Fx.breather()), "different chunks, different hashes")
	var noise: Dictionary = c.duplicate(true)
	noise.obstacles[0].x = 0.0004
	var zero: Dictionary = c.duplicate(true)
	zero.obstacles[0].x = 0.0
	_check(Format.chunk_hash(noise) == Format.chunk_hash(zero), "values are quantised to 1 mm before hashing")
	_check(Format.fmt(-0.0) == "0.000" and Format.fmt(Schema.q(-0.0004)) == "0.000", "negative zero never reaches the text")
	# JSON round trip
	for f in Fx.all_valid():
		var text := Format.to_json(f)
		_check(text == Format.to_json(f), "JSON text is stable: " + f.id)
		var back := Format.from_json(text)
		_check(back.ok and Format.chunk_hash(back.chunk) == Format.chunk_hash(f), "JSON round trip keeps the hash: " + f.id)
		_check(Validator.validate_chunk(back.chunk).ok, "chunk loaded from JSON validates: " + f.id)
	_check(not Format.from_json("[1,2]").ok and not Format.from_json("{oops").ok, "bad JSON is rejected")
	# variation: a pure function of (seed, index, limits)
	var n := Format.normalize(Fx.opener())
	var n2 := Format.normalize(Fx.breather())      # also mirrorable, lane 0.5 vs 1.0
	var v := Format.variation(21, 3, n)
	_check(v == Format.variation(21, 3, n), "variation repeats")
	var order_a := [Format.variation(21, 0, n), Format.variation(21, 1, n), Format.variation(21, 2, n)]
	var order_b := [Format.variation(21, 2, n), Format.variation(21, 0, n), Format.variation(21, 1, n)]
	_check(order_a[0] == order_b[1] and order_a[1] == order_b[2] and order_a[2] == order_b[0], "variation does not depend on call order")
	var seen := {}
	var lanes := {}
	for s in [1, 2, 3, 21, 22, 100, 777, 12345]:
		var vv := Format.variation(s, 0, n)
		seen[vv.mirror] = true
		lanes[vv.lane_offset] = true
		_check(absf(vv.lane_offset) <= 1.0 + 1e-9 and absf(vv.lane_offset / 0.25 - roundf(vv.lane_offset / 0.25)) < 1e-9, "lane offset within limit and on the 0.25 grid (seed %d)" % s)
	_check(seen.size() == 2 and lanes.size() >= 3, "eight seeds give both mirror states and several lane offsets")
	var rigid := Format.normalize(Fx.make("fx_rigid", "breather", 1, 36.0, 0.0, [0], [Fx.pane(0.0, 0.0, 18.0)], {}))
	for s in 20:
		var vr := Format.variation(s, 0, rigid)
		_check(not vr.mirror and vr.lane_offset == 0.0, "a non-mirrorable chunk with no lane offset is never changed")
	_check(Format.variation(5, 0, n).detail_seed == Format.variation(5, 0, n2).detail_seed, "detail seed does not depend on chunk content")
	# global randomness is untouched
	seed(777)
	var expected := randi()
	seed(777)
	Format.instantiate_sequence([n, n2], 99)
	Format.variation(5, 1, n)
	_check(randi() == expected, "the global random generator is never used")
	# instantiate is repeatable, seeded tint/phase resolve inside their ranges
	var pl1 := Format.instantiate(n, 30.0, v)
	var pl2 := Format.instantiate(n, 30.0, v)
	_check(Format.layout_hash(pl1) == Format.layout_hash(pl2), "instantiate repeats")
	for o in pl1:
		_check(o.tint >= 0 and o.tint < int(Schema.archetype(o.archetype).tints), "seeded tint resolved in range")
		_check(o.phase >= 0.0 and o.phase < TAU + 0.001, "seeded phase resolved in range")
	var distinct := {}
	for ds in 30:
		distinct[Format.layout_hash(Format.instantiate(n, 30.0, {"mirror": false, "lane_offset": 0.0, "detail_seed": ds}))] = true
	_check(distinct.size() > 3, "different detail seeds give different tints / phases")
	# whole level assembly, eight seeds, repeated
	var chunks := [n, n2, Format.normalize(Fx.reward())]
	var hashes := {}
	for s in [1, 2, 3, 21, 22, 100, 777, 12345]:
		var a := Format.instantiate_sequence(chunks, s)
		var b := Format.instantiate_sequence(chunks, s)
		var ha := Format.layout_hash(a.placed)
		_check(ha == Format.layout_hash(b.placed) and a.end == b.end, "level assembly repeats (seed %d)" % s)
		hashes[ha] = true
		_check(a.entries[1].start == 60.0 and a.entries[2].start == 96.0 and a.end == 136.0, "chunks are laid end to end from 30 m")
	_check(hashes.size() >= 4, "different seeds give different layouts (%d of 8)" % hashes.size())
	# every seeded variant of every valid fixture is itself legal geometry
	var bad := 0
	for f in Fx.all_valid():
		var nn := Format.normalize(f)
		for s in 200:
			var placed := Format.instantiate(nn, 0.0, Format.variation(s, 7, nn))
			if not Validator.geometry_issues(placed, "seed ").is_empty():
				bad += 1
	_check(bad == 0, "1000 seeded variants (5 fixtures x 200 seeds): %d with geometry errors" % bad)


func _t_sequences() -> void:
	var good := [Fx.opener(), Fx.breather(), Fx.reward()]
	var r := Validator.validate_sequence(good, 21)
	_check(r.ok, "valid sequence opener-breather-reward: %s %s" % [_errs(r), r.issues.map(func(i): return i.msg)])
	_check(r.layout_hash == Validator.validate_sequence(good, 21).layout_hash, "sequence validation is deterministic")
	_check(r.min_ammo >= Schema.AMMO_FLOOR and r.chamber_stats.size() == 4, "ammo and chamber statistics reported")
	_check(r.min_window > 0.25, "windows across chunk joins measured (%.2f s)" % r.min_window)
	_check(_has(Validator.validate_sequence([], 1), "empty_sequence"), "empty sequence")
	var bad_chunk := Fx.breather()
	bad_chunk.length = 5.0
	_check(_has(Validator.validate_sequence([Fx.opener(), bad_chunk], 1), "chunk_invalid"), "an invalid chunk invalidates the sequence")
	_check(_has(Validator.validate_sequence([Fx.breather(), Fx.reward()], 1), "first_not_opener"), "level must start with an opener")
	_check(_has(Validator.validate_sequence([Fx.opener(), Fx.breather(), Fx.opener()], 1), "repeat_window"), "same chunk again within 3 chunks")
	var spaced := [Fx.opener(), Fx.breather(), Fx.renamed(Fx.breather(), "fx_b_2"), Fx.renamed(Fx.breather(), "fx_b_3"), Fx.opener()]
	_check(not _has(Validator.validate_sequence(spaced, 1), "repeat_window"), "same chunk after 3 others is allowed")
	_check(_has(Validator.validate_sequence([Fx.opener(), Fx.pressure()], 1), "not_unlocked"), "obsidian chunk at 60 m (unlock 130)")
	_check(_has(Validator.validate_sequence([Fx.opener(), Fx.pressure()], 1), "chamber_not_allowed"), "pressure chunk only allowed in chambers 2-3")
	_check(not _has(Validator.validate_sequence([Fx.opener(), Fx.pressure()], 1), "difficulty_jump"), "difficulty 2 -> 4 is a step of 2: allowed")
	var jump := Fx.renamed(Fx.pressure(), "fx_p_hi")
	_check(_has(Validator.validate_sequence([Fx.opener(), Fx.breather(), jump], 1), "difficulty_jump"), "difficulty 1 -> 4")
	_check(_has(Validator.validate_sequence([Fx.opener(), Fx.breather(), jump], 1), "difficulty_band"), "difficulty 4 in chamber 0 is outside its 1-2 band")
	# pressure run: three pressure / set piece chunks without a breather
	var p := func(id: String) -> Dictionary:
		return Fx.renamed(Fx.pressure(), id)
	var run3 := Validator.validate_sequence([Fx.opener(), p.call("fx_p1"), p.call("fx_p2"), p.call("fx_p3")], 1)
	_check(_has(run3, "pressure_run"), "three pressure chunks in a row")
	var run2 := Validator.validate_sequence([Fx.opener(), p.call("fx_p1"), p.call("fx_p2")], 1)
	_check(not _has(run2, "pressure_run"), "two pressure chunks in a row are allowed")
	var relieved := Validator.validate_sequence([Fx.opener(), p.call("fx_p1"), p.call("fx_p2"), Fx.breather(), p.call("fx_p3")], 1)
	_check(not _has(relieved, "pressure_run"), "a breather resets the pressure run")
	# ammo flow: two 9-shot runs drain 21 sparks (floor 12)
	var drain := Validator.validate_sequence([Fx.opener(), Fx.ammo_drain("fx_d1"), Fx.ammo_drain("fx_d2")], 1)
	_check(_has(drain, "ammo_floor") and drain.min_ammo < 12.0, "ammo falls below the floor (%.1f)" % drain.min_ammo)
	_check(_sev(drain, "ammo_floor") == "warning", "Step 6: the ammo floor is a warning, not an error")
	_check(not Validator.codes(Validator.errors(drain.issues)).has("ammo_floor"), "Step 6: ammo_floor never appears among the errors")
	# last obstacle must stay 10 m clear of the finish: 14 breathers run past 490 m
	var long: Array = [Fx.opener()]
	for i in 14:
		long.append(Fx.renamed(Fx.breather(), "fx_long_%d" % i))
	var lr := Validator.validate_sequence(long, 1)
	_check(_has(lr, "past_finish"), "obstacles beyond 490 m")
	# join check: two chunks that are fine alone but too close together
	var tight_a := Fx.make("fx_ja", "opener", 2, 30.0, 0.0, [0, 1, 2, 3], [Fx.pane(0.0, 0.0, 26.0)], {"entry": 4.0, "exit": 4.0})
	var tight_b := Fx.make("fx_jb", "pressure", 4, 30.0, 130.0, [1, 2, 3], [Fx.ob("obsidian_slab", 0.0, 0.0, 4.0), Fx.pane(0.0, 0.0, 4.4)], {"entry": 4.0, "exit": 4.0})
	_check(Validator.validate_chunk(tight_a).ok and not _has(Validator.validate_chunk(tight_b), "reaction_window"), "join fixtures are fine alone")
	var joined := Validator.validate_sequence([tight_a, tight_b], 1)
	_check(_has(joined, "reaction_window"), "8 m across a join to a 4-shot group (obsidian + pane in one row) = 0.215 s per shot")


func _t_layout() -> void:
	var mk := func(arch: String, x: float, y: float, z: float, cat := "") -> Dictionary:
		var o := {"archetype": arch, "x": x, "y": y, "z": z, "category": cat if cat != "" else Schema.ARCHETYPES[arch].cat}
		return o
	var ok_layout: Array = [mk.call("frost_pane", 0.0, 0.0, 100.0), mk.call("frost_pane", 0.0, 0.0, 130.0)]
	_check(Validator.validate_layout(ok_layout).ok, "plain layout is valid")
	# local speed vs flat stress speed: 4.4 m at z=480 -> 17.6 m/s local = 0.25 s; at 18 m/s it is 0.244 s
	var edge: Array = [mk.call("frost_pane", 0.0, 0.0, 470.0), mk.call("frost_pane", 0.0, 0.0, 474.4)]
	_check(Validator.validate_layout(edge).ok, "local speed (17.5 m/s): 4.4 m = 0.252 s")
	_check(not Validator.validate_layout(edge, {"speed": "max"}).ok, "flat 18 m/s stress: 4.4 m = 0.244 s fails")
	var overlap: Array = [mk.call("frost_pane", 0.0, 0.0, 100.0), mk.call("frost_pane", 0.5, 0.0, 100.0, "optional")]
	_check(_has(Validator.validate_layout(overlap), "overlap"), "overlap across any layout")
	_check(Validator.validate_layout([]).ok, "an empty layout has no issues")


func _t_aggregate() -> void:
	var build := func(scale: Callable) -> Array:
		var seeds: Array = []
		for s in 8:
			var chambers: Array = []
			for c in 4:
				var d := {}
				for m in Budgets.ENFORCED + Budgets.REPORTED:
					d[m] = Budgets.target(c, m) * float(scale.call(s, c, m))
				chambers.append(d)
			seeds.append(chambers)
		return seeds
	var exact := Budgets.aggregate(build.call(func(_s, _c, _m): return 1.0))
	_check(exact.ok and exact.issues.is_empty(), "targets pass exactly")
	_check(Budgets.aggregate(build.call(func(_s, _c, _m): return 1.15)).ok, "+15.0% on the average passes")
	_check(Budgets.aggregate(build.call(func(_s, _c, _m): return 0.85)).ok, "-15.0% on the average passes")
	var over := Budgets.aggregate(build.call(func(_s, _c, _m): return 1.151))
	_check(not over.ok and over.issues.size() == 20, "+15.1%% fails every enforced metric (%d issues)" % over.issues.size())
	_check(not Budgets.aggregate(build.call(func(_s, _c, _m): return 0.849)).ok, "-15.1% fails")
	# single seeds may be far off as long as the average holds
	var spread := Budgets.aggregate(build.call(func(s, _c, _m): return 1.5 if s % 2 == 0 else 0.5))
	_check(spread.ok, "seeds at +-50% with a correct average pass")
	_check(absf(spread.chambers[0].metrics.total.worst_seed_dev - 0.5) < 1e-9, "per-seed spread is reported (worst 50%)")
	_check(spread.chambers[0].metrics.total.min < spread.chambers[0].metrics.total.max, "per-seed min / max reported")
	var skew := Budgets.aggregate(build.call(func(s, _c, _m): return 1.32 if s < 4 else 1.0))
	_check(not skew.ok, "an average of +16% fails")
	# only the failing chamber / metric is reported
	var one := Budgets.aggregate(build.call(func(_s, c, m): return 1.3 if (c == 2 and m == "pods") else 1.0))
	_check(not one.ok and one.issues.size() == 1 and one.issues[0].chamber == 2 and one.issues[0].metric == "pods", "one chamber, one metric")
	# reported metrics never fail
	var rep := Budgets.aggregate(build.call(func(_s, _c, m): return 3.0 if m == "optional" or m == "filler" else 1.0))
	_check(rep.ok, "optional and filler are reported, not gated")
	_check(not rep.chambers[0].metrics.optional.enforced and rep.chambers[0].metrics.total.enforced, "enforced flags")
	# wrong number of seeds
	var seven: Array = build.call(func(_s, _c, _m): return 1.0)
	seven.pop_back()
	var r7 := Budgets.aggregate(seven)
	_check(not r7.ok and r7.issues[0].code == "seed_count", "seven seeds are not an eight-seed average")
	_check(Budgets.aggregate(seven, 7).ok, "a different seed count can be requested explicitly")
	_check(Budgets.within_tolerance(115.0, 100.0) and not Budgets.within_tolerance(115.01, 100.0), "tolerance helper")
	_check(Budgets.within_tolerance(85.0, 100.0) and not Budgets.within_tolerance(84.99, 100.0), "tolerance helper, low side")


func _t_phase3_default() -> void:
	_check(Select.DEFAULT == Select.PHASE3, "Phase 3 is still the default generator")
	_check(Select.problem(Select.CHUNK).contains("not implemented"), "the chunk generator is still not implemented (no spawning)")
	# Step 5 (approved) adds the isolated 24-chunk library; it is data only and is tested by phase4_library_test.gd.
	_check(FileAccess.file_exists("res://scripts/generation/chunk_library.gd"), "the isolated Step 5 chunk library exists")
	# Step 6 (approved) adds the isolated planner (tested by phase4_planner_test.gd); there is still no streamer / runtime integration.
	_check(FileAccess.file_exists("res://scripts/generation/chunk_planner.gd"), "the isolated Step 6 planner exists")
	_check(not FileAccess.file_exists("res://scripts/generation/chunk_streamer.gd"), "no streamer exists (no runtime integration)")
