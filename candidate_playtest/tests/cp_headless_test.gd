extends SceneTree
## Headless tests for the candidate playtest environment (Step 6.2). Automated tests, NOT human playtesting.
## Run: Godot --headless --path . -s candidate_playtest/tests/cp_headless_test.gd
const CP := preload("res://candidate_playtest/candidate_playtest.gd")
const Planner := preload("res://scripts/generation/chunk_planner.gd")
const DT := 1.0 / 60.0
const TEST_LOG_DIR := "user://candidate_runs_test"

var passed := 0
var failed := 0


func _check(c: bool, msg: String) -> void:
	if c:
		passed += 1
	else:
		failed += 1
		print("FAIL: ", msg)


func _initialize() -> void:
	CP.test_skip_args = true
	CP.log_dir = TEST_LOG_DIR
	_run.call_deferred()


func _run() -> void:
	await _test_determinism()
	await _test_phase3_disabled()
	await _test_normal_main_is_phase3()
	await _test_spawn_integrity()
	await _test_logging_is_read_only()
	await _test_phase3_baseline_mode()
	_test_production_untouched()
	print("candidate playtest headless tests: %d checks passed, %d failed" % [passed, failed])
	print("CANDIDATE_PLAYTEST_HEADLESS " + ("PASS" if failed == 0 else "FAIL"))
	quit(1 if failed > 0 else 0)


func _make(scene: String, seed_: int, logging := true, prefill := 0) -> Node:
	CP.seed_value = seed_
	CP.logging_enabled = logging
	CP.test_prefill = prefill
	var w: Node = (load(scene) as PackedScene).instantiate()
	root.add_child(w)
	await process_frame        # _ready of a node added from _initialize runs on the next frame
	w.set_process(false)       # the tests step the game and the wrapper by hand (deterministic)
	if w.main != null:
		w.main.set_process(false)
		w.main.t_total = 0.0
	return w


func _drop(w: Node) -> void:
	root.remove_child(w)
	w.free()


func _step(w: Node, frames: int, fire_every := 0) -> void:
	for i in frames:
		if fire_every > 0 and i % fire_every == 0 and w.main.state == 1:
			w.main._fire(Vector2(640.0, 330.0))
		w.main._process(DT)
		w._process(DT)


const CAND := "res://candidate_playtest/candidate_playtest.tscn"
const BASE := "res://candidate_playtest/phase3_baseline.tscn"


func _test_determinism() -> void:
	print("-- determinism")
	var hashes := {}
	for sd in [1, 21, 777]:
		var a := await _make(CAND, sd)
		var b := await _make(CAND, sd)
		var ia: Dictionary = a.integrity
		var ib: Dictionary = b.integrity
		_check(ia.ok and ib.ok and not a.refused, "seed %d: integrity passes" % sd)
		_check(ia.spawn_hash == ib.spawn_hash and ia.layout_hash == ib.layout_hash and ia.plan_hash == ib.plan_hash, "seed %d: identical spawn / layout / plan hash on a second build" % sd)
		var pl: Dictionary = Planner.plan_candidate(sd)
		_check(ia.layout_hash == pl.layout_hash and ia.plan_hash == pl.plan_hash, "seed %d: hashes equal the planner's own result" % sd)
		_check(ia.planned == ia.spawned and a.main.field.obstacles.size() == ia.planned and ia.dropped == 0, "seed %d: all %d planned obstacles are in the game field, none dropped" % [sd, ia.planned])
		_check(a.plan.ids == b.plan.ids and JSON.stringify(a.plan.config) == JSON.stringify(b.plan.config), "seed %d: same chunk ids and candidate configuration" % sd)
		_check(a.plan.config.spire_relief_pref == 0.5 and a.plan.config.opener_affinity == 0.5 and int(a.plan.config.library_version) == 2, "seed %d: candidate config is spire 0.5, opener 0.5, library 2" % sd)
		hashes[sd] = ia.spawn_hash
		var bt: String = a.banner_text()
		_check(bt.contains("CANDIDATE TEST - NOT THE PHASE 3 GAME") and bt.contains("seed %d" % sd) and bt.contains("Library V2") and bt.contains("generator v2"), "seed %d: banner states candidate, seed, generator and library version" % sd)
		_drop(a)
		_drop(b)
	_check(hashes[1] != hashes[21] and hashes[21] != hashes[777], "different seeds give different levels")


func _test_phase3_disabled() -> void:
	print("-- Phase 3 spawning stays disabled in the wrapper")
	var w := await _make(CAND, 21)
	var planned: Dictionary = w._planned_ids.duplicate()
	var z0: float = w.main.world.next_obstacle_z
	w.main.state = 1
	_step(w, 1800)
	_check(int(w.main.world.generator_version) == 0, "world.generator_version stays 0 while playing")
	_check(w.main.world.next_obstacle_z == z0, "Phase 3 never advanced its row cursor (%.1f)" % z0)
	var extra := 0
	for o in w.main.field.obstacles:
		if not planned.has(o.get_instance_id()):
			extra += 1
	_check(extra == 0, "after %d simulated frames every obstacle in the field is a planned one (%d unplanned)" % [1800, extra])
	_check(-w.main.cam.position.z > 30.0, "the game advanced (%.0f m, state %d)" % [-w.main.cam.position.z, w.main.state])
	_check(w._violation == "", "no integrity violation raised")
	# pause behaves as in the real game: the game (and its effects) stop, the wrapper's banner / F2 keep working
	paused = true
	var frozen: bool = not w.main.can_process() and not w.main.fragments.can_process() and not w.main.fx.can_process() and not w.main.world.can_process()
	var alive: bool = w.can_process()
	paused = false
	_check(frozen and alive, "pausing freezes the whole game like production, while the wrapper stays active")
	# the guard itself: an unplanned obstacle is detected within 60 frames
	w.main.field.spawn(&"frost_pane", 0.0, 0.0, -300.0, 0.0, 0, 1)
	_step(w, 61)
	_check(w._violation != "" and w.banner_text().contains("UNPLANNED"), "an unplanned obstacle is flagged on the banner")
	_drop(w)


func _phase3_signature(frames: int, seed_: int) -> Array:
	var m: Node = (load("res://main.tscn") as PackedScene).instantiate()
	m.fixed_seed = seed_
	root.add_child(m)
	await process_frame
	m.set_process(false)
	m.t_total = 0.0
	m.state = 1
	for i in frames:
		m._process(DT)
	var out := [int(m.generator_version), m.field.obstacles.size(), float(m.world.next_obstacle_z), CP.spawn_hash(m.field.obstacles)]
	root.remove_child(m)
	m.free()
	return out


func _test_normal_main_is_phase3() -> void:
	print("-- normal main.tscn is still Phase 3")
	var a := await _phase3_signature(900, 7)
	var b := await _phase3_signature(900, 7)
	_check(a[0] == 1, "main.tscn generator version is Phase 3 (1)")
	_check(int(a[1]) > 0 and float(a[2]) < -100.0, "Phase 3 rows are spawned and the cursor advances (%d obstacles, cursor %.0f)" % [a[1], a[2]])
	_check(a == b, "Phase 3 with the same seed is deterministic (same obstacle set)")
	var c := await _phase3_signature(900, 8)
	_check(a[3] != c[3], "Phase 3 with another seed differs")


func _test_spawn_integrity() -> void:
	print("-- spawn integrity refuses bad runs")
	var w := await _make(CAND, 21)
	var field = w.main.field
	var obs: Array = field.obstacles.duplicate()
	var placed: Array = w.plan.placed
	_check(CP.verify_spawn(placed, obs, field.obstacles).is_empty(), "verify_spawn accepts the exact plan")
	var missing := CP.verify_spawn(placed, obs.slice(1), field.obstacles)
	_check(not missing.is_empty() and String(missing[0]).contains("missing"), "a missing obstacle is reported: %s" % (missing[0] if not missing.is_empty() else ""))
	var dup_field: Array = field.obstacles.duplicate()
	dup_field.append(obs[0])
	var dup := CP.verify_spawn(placed, obs, dup_field)
	_check(dup.any(func(s): return String(s).contains("duplicate")), "a duplicated obstacle is reported")
	var extra_field: Array = field.obstacles.duplicate()
	var stray = field.spawn(&"frost_pane", 1.0, 1.0, -400.0, 0.0, 0, 1)
	extra_field = field.obstacles.duplicate()
	var extra := CP.verify_spawn(placed, obs, extra_field)
	_check(extra.any(func(s): return String(s).contains("unplanned")), "an unplanned obstacle is reported")
	field.remove(stray)
	var moved: Array = placed.duplicate(true)
	moved[3].z = float(moved[3].z) + 1.5
	var mv := CP.verify_spawn(moved, obs, field.obstacles)
	_check(mv.any(func(s): return String(s).contains("spawned differently")), "a displaced obstacle is reported")
	_drop(w)
	# integration: a full batch makes the game's field drop planned obstacles -> the run is refused with the exact reason
	var r := await _make(CAND, 21, true, 160)
	_check(r.refused and r.main == null, "a dropped obstacle refuses the run (nothing is played)")
	_check(r.problems.size() > 0 and String(r.problems[0]).contains("dropped"), "the refusal names the problem: %s" % (String(r.problems[0]).substr(0, 110) if r.problems.size() > 0 else "-"))
	_drop(r)
	CP.test_prefill = 0


func _read_json(path: String) -> Dictionary:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {}
	var d = JSON.parse_string(f.get_as_text())
	f.close()
	return d if typeof(d) == TYPE_DICTIONARY else {}


func _run_arm(logging: bool) -> Dictionary:
	var w := await _make(CAND, 21, logging)
	w.main.state = 1
	var t_us := 0
	for i in 1500:
		if i % 40 == 5:
			w.main._fire(Vector2(640.0 + float((i * 37) % 300) - 150.0, 300.0))
		w.main._process(DT)
		var t := Time.get_ticks_usec()
		w._process(DT)
		t_us += Time.get_ticks_usec() - t
	var r := {"z": w.main.cam.position.z, "balls": w.main.balls_left, "score": w.main.score, "points": w.main.strategy.points,
		"fired": w.main.strategy.accuracy.fired, "hit": w.main.strategy.accuracy.hit, "crashes": w.main.strategy.combo.crashes,
		"obstacles": w.main.field.obstacles.size(), "us_per_frame": float(t_us) / 1500.0, "wrapper": w}
	return r


func _test_logging_is_read_only() -> void:
	print("-- logging is read-only and written only at the end")
	var da := DirAccess.open("user://")
	if da != null and DirAccess.dir_exists_absolute(TEST_LOG_DIR):
		for f in DirAccess.get_files_at(TEST_LOG_DIR):
			DirAccess.remove_absolute(TEST_LOG_DIR + "/" + f)
	var a := await _run_arm(true)
	var b := await _run_arm(false)
	_check(a.z == b.z and a.balls == b.balls and a.score == b.score and a.points == b.points and a.fired == b.fired and a.hit == b.hit and a.crashes == b.crashes and a.obstacles == b.obstacles,
		"logging on/off gives identical game state after 1500 frames (z %.2f, sparks %d, fired %d, hit %d, crashes %d)" % [a.z, a.balls, a.fired, a.hit, a.crashes])
	_check(a.fired > 5 and (a.crashes > 0 or a.balls < 30), "the arms exercised shots and crashes")
	print("   logger cost: %.1f us per frame (wrapper._process, desktop headless)" % a.us_per_frame)
	_check(a.us_per_frame < 400.0, "logger sampling is cheap (%.1f us per frame)" % a.us_per_frame)
	var w: Node = a.wrapper
	_check(w._crash_events.size() == int(a.crashes), "every crash was recorded (%d)" % w._crash_events.size())
	if not w._crash_events.is_empty():
		_check(String(w._crash_events[0].nearest_chunk) != "" and String(w._crash_events[0].chamber) != "", "a crash records chunk and chamber (%s)" % str(w._crash_events[0]))
	_check(w._finalized == (w.main.state == 3), "the log is finalised exactly when the run ends (state %d)" % w.main.state)
	w._finalize("test")   # no-op when the run already ended by itself
	var files := DirAccess.get_files_at(TEST_LOG_DIR)
	var js := ""
	for f in files:
		if f.ends_with(".json"):
			js = TEST_LOG_DIR + "/" + f
	_check(js != "" and files.has("runs.csv"), "finishing the run writes one JSON and one CSV row under user://")
	var rec := _read_json(js)
	for k in ["seed", "layout_hash", "spawn_hash", "outcome", "distance_m", "shots_fired", "hits", "misses", "sparks_left", "crashes", "chunk_ids", "per_chamber", "crash_events", "plan_hash", "mode"]:
		_check(rec.has(k), "log has '%s'" % k)
	_check(rec.get("layout_hash", "") == Planner.plan_candidate(21).layout_hash and int(rec.get("seed", -1)) == 21 and rec.get("per_chamber", []).size() == 4, "log layout hash and seed match the plan")
	var csv := FileAccess.open(TEST_LOG_DIR + "/runs.csv", FileAccess.READ)
	var header := csv.get_line()
	var row := csv.get_line()
	csv.close()
	_check(header.begins_with("timestamp,mode,seed") and row.contains(",candidate,21,") and row.contains(String(rec.get("layout_hash", "x"))), "CSV row carries the layout hash")
	_check(String(rec.get("outcome", "")) in ["win", "lose", "test"], "outcome recorded: %s" % rec.get("outcome", ""))
	_drop(w)
	_drop(b.wrapper)
	for f in DirAccess.get_files_at(TEST_LOG_DIR):
		DirAccess.remove_absolute(TEST_LOG_DIR + "/" + f)
	# mid-run: nothing is written while playing; leaving the run (restart / F2 / closing) logs an "abandoned" attempt
	var m := await _make(CAND, 22, true)
	m.main.state = 1
	_step(m, 120)
	_check(not DirAccess.dir_exists_absolute(TEST_LOG_DIR) or DirAccess.get_files_at(TEST_LOG_DIR).is_empty(), "no log file is written while the run is in progress")
	_drop(m)
	var abandoned := ""
	for f in DirAccess.get_files_at(TEST_LOG_DIR):
		if f.ends_with(".json"):
			abandoned = String(_read_json(TEST_LOG_DIR + "/" + f).get("outcome", ""))
	_check(abandoned == "abandoned", "leaving a run mid-way logs it as abandoned (%s)" % abandoned)
	for f in DirAccess.get_files_at(TEST_LOG_DIR):
		DirAccess.remove_absolute(TEST_LOG_DIR + "/" + f)
	DirAccess.remove_absolute(TEST_LOG_DIR)


func _test_phase3_baseline_mode() -> void:
	print("-- Phase 3 baseline scene")
	var a := await _make(BASE, 21)
	_check(not a.refused and a.main != null and int(a.main.generator_version) == 1 and int(a.main.world.generator_version) == 1, "baseline mode keeps the production Phase 3 generator")
	_check(a.banner_text().contains("PHASE 3 BASELINE") and not a.banner_text().contains("CANDIDATE TEST"), "baseline banner says Phase 3 baseline")
	a.main.state = 1
	_step(a, 900)
	var sig_a := CP.spawn_hash(a.main.field.obstacles)
	var n_a: int = a.main.field.obstacles.size()
	_drop(a)
	var b := await _make(BASE, 21)
	b.main.state = 1
	_step(b, 900)
	_check(CP.spawn_hash(b.main.field.obstacles) == sig_a and n_a > 0, "baseline with the same seed reproduces the same Phase 3 level (%d obstacles)" % n_a)
	_drop(b)


func _test_production_untouched() -> void:
	print("-- production files")
	var f := FileAccess.open("res://candidate_playtest/manifest_before_step6_2.sha256", FileAccess.READ)
	var approved := _approved_changes()
	var changed: Array = []
	var n := 0
	while not f.eof_reached():
		var line := f.get_line()
		if line.strip_edges() == "":
			continue
		var h := line.substr(0, 64)
		var p := line.substr(66).strip_edges().trim_prefix("*").trim_prefix("./")
		n += 1
		if not _matches(p, h, approved):
			changed.append(p)
	f.close()
	_check(n > 200 and changed.is_empty(), "%d files outside candidate_playtest/ match the Step 6.2 manifest (ignoring line endings) or a reviewed change (%s)" % [n, str(changed.slice(0, 6))])
	_check(String(ProjectSettings.get_setting("application/run/main_scene")) == "res://main.tscn", "project main scene is still res://main.tscn")
	var bad: Array = []
	_scan("res://", bad)
	_check(bad.is_empty(), "no production file references the planner, candidate library or playtest folder (%s)" % str(bad))


## Unchanged since Step 6.2 (in either line-ending form), or exactly the reviewed content listed for this path.
func _matches(p: String, baseline: String, approved: Dictionary) -> bool:
	if not FileAccess.file_exists("res://" + p):
		return approved.get(p, "") == "REMOVED"
	var txt := FileAccess.get_file_as_bytes("res://" + p)
	if FileAccess.get_sha256("res://" + p) == baseline:
		return true
	var lf := PackedByteArray()
	for byte in txt:
		if byte != 13:
			lf.append(byte)
	if _sha(lf) == baseline:
		return true
	var crlf := PackedByteArray()
	for byte in lf:
		if byte == 10:
			crlf.append(13)
		crlf.append(byte)
	return _sha(crlf) == baseline or approved.get(p, "") == _sha(lf)


func _sha(data: PackedByteArray) -> String:
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	ctx.update(data)
	return ctx.finish().hex_encode()


func _approved_changes() -> Dictionary:
	var out := {}
	for line in FileAccess.get_file_as_string("res://candidate_playtest/approved_changes_since_step6_2.tsv").split("\n"):
		if line != "" and not line.begins_with("#"):
			var f := line.strip_edges().split("\t")
			out[f[0]] = f[1]
	return out


func _scan(dir: String, bad: Array) -> void:
	var d := DirAccess.open(dir)
	if d == null:
		return
	for file in d.get_files():
		if file.ends_with(".gd") or file.ends_with(".tscn") or file == "project.godot":
			var txt := FileAccess.get_file_as_string(dir.path_join(file))
			for w in ["chunk_planner", "ember_v2_candidate", "candidate_playtest"]:
				# endless mode rooms are the one approved runtime user of the planner (never of the candidate library)
				if w == "chunk_planner" and dir.path_join(file) == "res://scripts/world/room_streamer.gd":
					continue
				if txt.contains(w):
					bad.append(dir.path_join(file))
					break
	for sub in d.get_directories():
		var p := dir.path_join(sub)
		if sub in [".godot", "candidate_playtest", "tests"] or p == "res://scripts/generation":
			continue
		_scan(p, bad)
