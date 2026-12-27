extends SceneTree
## WINDOWED automated test of the candidate playtest environment (real window, real renderer, real input events).
## AUTOMATED TEST, NOT HUMAN PLAYTESTING: a simple aimer sends mouse-click events through the normal input path.
## Run (NOT headless):  Godot --path . -s candidate_playtest/tests/cp_windowed_test.gd
const CP := preload("res://candidate_playtest/candidate_playtest.gd")
const CAND := "res://candidate_playtest/candidate_playtest.tscn"
const BASE := "res://candidate_playtest/phase3_baseline.tscn"
const OUT := "res://candidate_playtest/evidence/"
const TEST_LOG_DIR := "user://candidate_runs_test_windowed"
const SHOT_AT := [[60.0, "1_ember"], [190.0, "2_tide"], [310.0, "3_spindle"], [430.0, "4_spire"]]

var passed := 0
var failed := 0
var report: Array = []
var _shots_fired := {}     # uid -> last fire time
var _last_fire := 0.0


func _check(c: bool, msg: String) -> void:
	if c:
		passed += 1
	else:
		failed += 1
	print("  ", "ok  " if c else "FAIL", " ", msg)
	report.append(("ok   " if c else "FAIL ") + msg)


func _initialize() -> void:
	DisplayServer.window_set_size(Vector2i(1280, 720))
	CP.test_skip_args = true
	CP.log_dir = TEST_LOG_DIR
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


## The game is paused while the frame is captured, so a slow or hidden window cannot let the run advance past the shot.
func _shot(name: String) -> Image:
	var was_paused := paused
	paused = true
	await RenderingServer.frame_post_draw
	var img: Image = root.get_texture().get_image()
	img.save_png(ProjectSettings.globalize_path(OUT + name + ".png"))
	paused = was_paused
	return img


func _banner_pixels_ok(img: Image, candidate := true) -> bool:
	var c: Color = img.get_pixel(640, img.get_height() - 38)
	if candidate:
		return c.r + c.b > 2.0 * c.g + 0.30     # magenta strip
	return c.g > c.r + 0.05 and c.g > c.b          # green strip


func _wrapper() -> Node:
	return current_scene


func _load(scene: String, seed_: int, skip_menu := true) -> Node:
	CP.seed_value = seed_
	CP.logging_enabled = true
	(load("res://main.gd") as GDScript).set("skip_menu", skip_menu)
	change_scene_to_file(scene)
	await _frames(4)
	return current_scene


func _click(sp: Vector2) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = true
	ev.position = sp
	ev.global_position = sp
	Input.parse_input_event(ev)
	var up := InputEventMouseButton.new()
	up.button_index = MOUSE_BUTTON_LEFT
	up.pressed = false
	up.position = sp
	up.global_position = sp
	Input.parse_input_event(up)


## Simple aimer: shoots the nearest breakable thing ahead (and pods / reward blooms), at most once per 0.7 s per target.
func _aim_and_fire(w: Node) -> void:
	var m = w.main
	if m == null or m.state != 1:
		return
	var now := Time.get_ticks_msec() / 1000.0
	if now - _last_fire < 0.22:
		return
	var cz: float = m.cam.position.z
	var best = null
	for o in m.field.obstacles:
		var d: float = cz - float(o.z)
		var cat: int = int(o.category)
		var wanted := cat == 0 or cat == 2 or (cat == 3) or (cat == 1 and int(o.def.reward_ammo) > 0)
		if not wanted or d < 5.0 or d > (30.0 if cat <= 2 else 20.0):
			continue
		if _shots_fired.has(o.get_instance_id()) and now - float(_shots_fired[o.get_instance_id()]) < 0.7:
			continue
		if best == null or d < cz - float(best.z):
			best = o
	if best == null:
		return
	var sp: Vector2 = m.cam.unproject_position(Vector3(best.pos.x, best.pos.y, best.z))
	if sp.x < 4 or sp.y < 4 or sp.x > 1276 or sp.y > 716 or m.hud.blocks(sp):
		return
	_shots_fired[best.get_instance_id()] = now
	_last_fire = now
	_click(sp)


func _find_button(n: Node, text: String) -> Button:
	if n is Button and String((n as Button).text).to_lower().contains(text):
		return n
	for c in n.get_children():
		var r := _find_button(c, text)
		if r != null:
			return r
	return null


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	_clear_logs()
	print("renderer: ", RenderingServer.get_video_adapter_name())
	report.append("renderer: " + RenderingServer.get_video_adapter_name() + "  window " + str(DisplayServer.window_get_size()))

	# ---- 1. the seed picker (no seed given)
	CP.seed_value = -1
	change_scene_to_file(CAND)
	await _frames(6)
	var edit = current_scene.find_child("SeedEdit", true, false)
	_check(edit != null and current_scene.find_child("StartButton", true, false) != null, "picker shows a seed field and a start button")
	await _shot("01_picker")
	var view := Rect2(Vector2.ZERO, current_scene.get_viewport().get_visible_rect().size)
	var outside: Array = []
	var controls := 0
	for node in current_scene.find_children("*", "Control", true, false):
		if node is Button or node is LineEdit or node is Label:
			controls += 1
			if not view.encloses((node as Control).get_global_rect()):
				outside.append(str(node.get("text")).substr(0, 30))
	_check(controls >= 12 and outside.is_empty(), "every picker control is fully on screen (%d controls, outside: %s)" % [controls, str(outside)])

	# ---- 2. attempt 1: play a little, pause, check the banner, press Restart on the real pause menu
	var w: Node = await _load(CAND, 21)
	var first_spawn: String = str(w.integrity.spawn_hash)
	var first_layout: String = str(w.integrity.layout_hash)
	_check(w.integrity.ok and not w.refused and w.main != null, "candidate run builds, integrity ok (planned %d, spawned %d, dropped %d)" % [w.integrity.planned, w.integrity.spawned, w.integrity.dropped])
	_check(w.main.state == 1 and w.main.balls_left == Config.START_BALLS, "run starts immediately with the configured sparks, state PLAYING")
	_check(int(w.main.world.generator_version) == 0, "Phase 3 row spawning is off")
	var t_end := Time.get_ticks_msec() + 9000
	while Time.get_ticks_msec() < t_end and w.main.state == 1:
		_aim_and_fire(w)
		await process_frame
	var img := await _shot("02_candidate_gameplay_start")
	_check(_banner_pixels_ok(img), "banner pixels (magenta) visible during gameplay")
	_check(w.main.strategy.accuracy.fired > 0, "real input events fired shots (%d fired, %d hit)" % [w.main.strategy.accuracy.fired, w.main.strategy.accuracy.hit])
	_check(w._banner_label.visible and w._banner_label.text.contains("seed 21") and w._banner_label.text.contains("CANDIDATE TEST"), "banner text: %s" % w._banner_label.text.replace("\n", "  //  ").substr(0, 150))
	# pause with the real Escape key
	var esc := InputEventKey.new()
	esc.keycode = KEY_ESCAPE
	esc.physical_keycode = KEY_ESCAPE
	esc.pressed = true
	Input.parse_input_event(esc)
	await _frames(8)
	_check(w.main.state == 2 and paused, "Escape pauses the real game (state %d)" % w.main.state)
	img = await _shot("03_candidate_paused")
	_check(_banner_pixels_ok(img), "banner still visible on the pause menu")
	var attempt1: int = w._attempt
	var id1: int = w.get_instance_id()
	var rb: Button = _find_button(w.main.menus, "restart")
	_check(rb != null, "the pause menu has a Restart button")
	if rb != null:
		rb.pressed.emit()
	await _frames(8)
	var w2: Node = current_scene
	_check(w2.get_instance_id() != id1 and w2.main != null and CP.seed_value == 21, "Restart reloaded the candidate scene with the same seed")
	_check(str(w2.integrity.spawn_hash) == first_spawn and str(w2.integrity.layout_hash) == first_layout, "restart gives the identical spawned obstacle list and layout hash")
	_check(w2.main.state == 1 and w2.main.balls_left == Config.START_BALLS and absf(w2.main.cam.position.z) < 5.0, "restart: PLAYING again, configured sparks, back at the start")
	_check(w2._attempt == attempt1 + 1, "attempt counter advanced (%d)" % w2._attempt)
	var abandoned: int = _logs_with_outcome("abandoned")
	_check(abandoned >= 1, "the first attempt was logged as abandoned (%d)" % abandoned)

	# ---- 3. coverage run: the test harness keeps the sparks topped up ONLY so the automated aimer reaches all four chambers
	_shots_fired.clear()
	var next_shot := 0
	var t_limit := Time.get_ticks_msec() + 150000
	while w2.main.state != 3 and Time.get_ticks_msec() < t_limit:
		if w2.main.state == 1:
			if w2.main.balls_left < 12:
				w2.main.balls_left = 20          # HARNESS ONLY (coverage run), never in the human environment
			_aim_and_fire(w2)
			var dist: float = -w2.main.cam.position.z
			if next_shot < SHOT_AT.size() and dist >= SHOT_AT[next_shot][0]:
				var im: Image = await _shot("04_candidate_chamber_" + SHOT_AT[next_shot][1])
				_check(_banner_pixels_ok(im) and w2._banner_label.text.contains(CP.CHAMBER_NAMES[next_shot]), "chamber %s at %d m: banner shows the chamber and is visible" % [CP.CHAMBER_NAMES[next_shot], int(dist)])
				next_shot += 1
		await process_frame
	_check(next_shot == 4, "the run passed through all four chambers (%d screenshots)" % next_shot)
	_check(w2.main.state == 3, "the run reached its end (state %d, %d m)" % [w2.main.state, int(-w2.main.cam.position.z)])
	await _frames(20)
	img = await _shot("05_candidate_end_screen")
	_check(_banner_pixels_ok(img), "banner visible on the end screen")
	var win: bool = -w2.main.cam.position.z >= 499.5
	_check(win, "coverage run outcome: win (harness sparks)")
	var rec: Dictionary = _last_log()
	_check(str(rec.get("layout_hash", "")) == first_layout and rec.get("outcome", "") in ["win", "lose"] and rec.get("per_chamber", []).size() == 4, "the finished run was logged with the layout hash and 4 chamber records (%s)" % str(rec.get("outcome", "?")))
	report.append("coverage run log: " + JSON.stringify({"outcome": rec.get("outcome"), "distance_m": rec.get("distance_m"), "shots": rec.get("shots_fired"), "hits": rec.get("hits"), "crashes": rec.get("crashes"), "sparks_left": rec.get("sparks_left")}))

	# ---- 4. honest automated run: no top-up, no cheating; whatever happens is recorded
	_shots_fired.clear()
	var w3: Node = await _load(CAND, 21)
	_check(str(w3.integrity.spawn_hash) == first_spawn, "third build of seed 21 has the same spawn hash")
	var t_lim := Time.get_ticks_msec() + 150000
	while w3.main.state != 3 and Time.get_ticks_msec() < t_lim:
		_aim_and_fire(w3)
		await process_frame
	_check(w3.main.state == 3, "honest automated run ended by itself (%d m, %d sparks left)" % [int(-w3.main.cam.position.z), w3.main.balls_left])
	await _frames(20)
	await _shot("06_candidate_honest_run_end")
	var rec3: Dictionary = _last_log()
	report.append("honest automated run log: " + JSON.stringify({"outcome": rec3.get("outcome"), "distance_m": rec3.get("distance_m"), "shots": rec3.get("shots_fired"), "hits": rec3.get("hits"), "misses": rec3.get("misses"), "crashes": rec3.get("crashes"), "sparks_left": rec3.get("sparks_left")}))
	_check(rec3.has("crash_events") and rec3.has("per_chamber"), "honest run log has crash events and chamber records (%d crashes)" % rec3.get("crashes", -1))

	# ---- 5. Phase 3 baseline scene (same seed, production generator)
	var wb: Node = await _load(BASE, 21)
	await _frames(90)
	var ib: Image = await _shot("07_phase3_baseline")
	_check(_banner_pixels_ok(ib, false) and int(wb.main.world.generator_version) == 1, "baseline: green banner and production Phase 3 generator")
	_check(wb.main.field.obstacles.size() > 0, "baseline: Phase 3 rows are being spawned (%d obstacles)" % wb.main.field.obstacles.size())

	# ---- 6. refused run (forced full batch)
	CP.test_prefill = 160
	var wr: Node = await _load(CAND, 21)
	await _frames(6)
	await _shot("08_run_refused")
	_check(wr.refused and wr.main == null and wr.problems.size() > 0, "a forced dropped obstacle refuses the run (%s)" % String(wr.problems[0]).substr(0, 90))
	CP.test_prefill = 0

	_clear_logs()
	var f := FileAccess.open(ProjectSettings.globalize_path(OUT + "windowed_test_report.txt"), FileAccess.WRITE)
	f.store_string("\n".join(PackedStringArray(report)) + "\n%d checks passed, %d failed\n" % [passed, failed])
	f.close()
	print("candidate playtest windowed tests (automated input): %d checks passed, %d failed" % [passed, failed])
	print("CANDIDATE_PLAYTEST_WINDOWED " + ("PASS" if failed == 0 else "FAIL"))
	quit(1 if failed > 0 else 0)


func _clear_logs() -> void:
	if DirAccess.dir_exists_absolute(TEST_LOG_DIR):
		for f in DirAccess.get_files_at(TEST_LOG_DIR):
			DirAccess.remove_absolute(TEST_LOG_DIR + "/" + f)


func _read_json(path: String) -> Dictionary:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {}
	var d = JSON.parse_string(f.get_as_text())
	f.close()
	return d if typeof(d) == TYPE_DICTIONARY else {}


func _logs_with_outcome(outcome: String) -> int:
	var n := 0
	for f in DirAccess.get_files_at(TEST_LOG_DIR):
		if f.ends_with(".json") and _read_json(TEST_LOG_DIR + "/" + f).get("outcome", "") == outcome:
			n += 1
	return n


func _last_log() -> Dictionary:
	var names: Array = []
	for f in DirAccess.get_files_at(TEST_LOG_DIR):
		if f.ends_with(".json"):
			names.append(f)
	names.sort()
	# newest finished (not abandoned) record
	for i in range(names.size() - 1, -1, -1):
		var d := _read_json(TEST_LOG_DIR + "/" + names[i])
		if d.get("outcome", "") != "abandoned":
			return d
	return {}
