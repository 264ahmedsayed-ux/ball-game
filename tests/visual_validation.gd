extends SceneTree
## Windowed (real GPU renderer) LANDSCAPE gameplay validation with screenshots and
## integrity checks. Plays a whole level in real time with scripted aiming that sends
## REAL touch events (projected through the camera, window coordinates).
## Run (NOT headless):  Godot --path <project> -s tests/visual_validation.gd -- <output_dir>
## Writes PNGs and visual_report.txt into <output_dir>.
##
## Checks, every ~30 frames during play:
##   * obstacle list z-sorted, every handle live, batch live counts == obstacles per batch
##   * nothing left behind the camera, everything inside the tunnel
##   * fragment cap respected; fragment MultiMesh visible count == simulated count
##   * ball batch count == live balls
##   * debug overlay text equals the real counters
## and at the end: pooling proof (many obstacles served by few slots), fps statistics.

var out_dir := "."
var main: Node
var frame := 0
var started := false
var lines: Array[String] = []
var issues: Array[String] = []

var seen_obstacles := {}        # instance id -> true (every distinct Obstacle ever alive)
var seen_slots := {}            # "batch:handle" -> true (distinct pool slots ever used)
var hits_by_cat := {}
var hits_by_id := {}
var chips := 0
var kills := 0
var shot_timer := 0.0
var max_draws_info := ""
var max_draws_playing := 0   # busiest frame while PLAYING (menus excluded)
var fps_samples: Array[float] = []
var fps_gameplay: Array[float] = []   # same, without the frames around screenshot captures (those stall by ~140 ms)
var max_frags := 0
var max_obst := 0
var max_balls := 0
var overlay_ok := 0
var overlay_bad := 0
var shots_sent := 0
var shots_fired := 0
var caps_done := {}
var fixed_dt := false
var level_done := false
var wait_after_end := 0
var cap_frames: Array[int] = []
var hitches: Array = []   # [frame, ms, near_screenshot]
var first_seen_frame := {}


func log_line(s: String) -> void:
	lines.append(s)
	print(s)


func issue(s: String) -> void:
	if issues.size() < 40:
		issues.append(s)
		log_line("ISSUE: " + s)


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out_dir = args[0]
	DisplayServer.window_set_size(Vector2i(1280, 720))
	main = load("res://main.tscn").instantiate()
	main.fixed_seed = 31337
	main.endless = false   # this script plays one whole 500 m level and checks its end screen
	root.add_child(main)


func _capture(name: String) -> void:
	if caps_done.has(name):
		return
	caps_done[name] = true
	cap_frames.append(frame)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out_dir.path_join(name + ".png"))
	log_line("  screenshot %s (frame %d)" % [name, frame])


func _on_hit(o: Obstacle, _imp: Vector3, _pos: Vector3) -> void:
	hits_by_cat[o.category] = hits_by_cat.get(o.category, 0) + 1
	hits_by_id[o.def.id] = hits_by_id.get(o.def.id, 0) + 1
	var destroyed: bool = o.hp <= 0   # main (connected first) already applied the hit
	if o.def.id == &"obsidian_slab" and not destroyed:
		_capture_soon("v04_obsidian_damaged", 4)
	if destroyed:
		kills += 1
		match o.def.id:
			&"frost_pane": _capture_soon("v03_frost_break", 6)
			&"resin_wall": _capture_soon("v05_resin_break", 6)
			&"seed_pod": _capture_soon("v06_pod_collect", 6)
			&"ember_mine": _capture_soon("v07_mine_break", 6)
			&"brass_pendulum": _capture_soon("v08_pendulum_break", 6)
			&"prism_spinner": _capture_soon("v09_spinner_break", 6)
			&"pulse_bloom": _capture_soon("v10_bloom_break", 6)
			&"slider_gate": _capture_soon("v11_slider_break", 6)
			&"obsidian_slab": _capture_soon("v12_obsidian_break", 6)


var _pending: Array = []   # [frame, name]


func _capture_soon(name: String, after: int) -> void:
	if caps_done.has(name):
		return
	for p in _pending:
		if p[1] == name:
			return
	_pending.append([frame + after, name])


func _process(delta: float) -> bool:
	frame += 1
	if frame == 3 and not started:
		started = true
		_begin()
	if not started or frame < 4:
		return false
	for p in _pending.duplicate():
		if frame >= p[0]:
			_pending.erase(p)
			_capture(p[1])
	if main.state == main.State.PLAYING:
		_play(delta)
	elif main.state == main.State.OVER:
		wait_after_end += 1
		if wait_after_end == 20:
			await _capture("v14_level_end")
			_finish()
	return false


func _begin() -> void:
	log_line("adapter=%s  method=%s" % [RenderingServer.get_video_adapter_name(), ProjectSettings.get_setting("rendering/renderer/rendering_method")])
	log_line("window=%s viewport=%s" % [DisplayServer.window_get_size(), root.get_visible_rect().size])
	main.projectiles.obstacle_hit.connect(_on_hit)
	_menu_then_play()


func _menu_then_play() -> void:
	await get_process_frame()
	await _capture("v01_main_menu")
	# press the real PLAY button
	var btn: Button = main.menus.buttons_box.get_child(0)
	log_line("menu: first button is '%s'" % btn.text)
	btn.pressed.emit()
	await get_process_frame()
	if main.state != main.State.PLAYING:
		issue("pressing PLAY did not start the game (state %d)" % main.state)


func get_process_frame() -> Signal:
	return process_frame


func _target() -> Variant:
	var cam: Camera3D = main.cam
	var best: Obstacle = null
	var best_score := 1e9
	for o in main.field.obstacles:
		var ahead: float = cam.position.z - o.z
		if ahead < 6.0 or ahead > 26.0:
			continue
		# priority: things that block the path or hurt, then rewards
		var pri := 0.0
		if o.category == ObstacleDef.Category.MANDATORY and absf(o.pos.x) < 1.6:
			pri = 0.0
		elif o.category == ObstacleDef.Category.HAZARD:
			pri = 0.0
		elif o.category == ObstacleDef.Category.COLLECTIBLE or o.category == ObstacleDef.Category.OPTIONAL:
			pri = 30.0
		else:
			pri = 60.0
		var sc := pri + ahead
		if sc < best_score:
			best_score = sc
			best = o
	return best


func _play(delta: float) -> void:
	var cam: Camera3D = main.cam
	if main.balls_left < 6:
		main.balls_left = 14   # keep the run alive so the whole level gets exercised
	shot_timer -= delta
	if shot_timer <= 0.0:
		var o: Variant = _target()
		if o != null:
			var vp_pos := cam.unproject_position(Vector3(o.pos.x, o.pos.y, o.z))
			var ev := InputEventScreenTouch.new()
			ev.index = 0
			ev.pressed = true
			ev.position = root.get_final_transform() * vp_pos
			var before: int = main.balls_left
			Input.parse_input_event(ev)
			shots_sent += 1
			shot_timer = 0.14
			# the event is processed next frame; count fired balls through the counter instead
			_pending_count_check = before
	# per-frame bookkeeping
	fps_samples.append(1.0 / maxf(delta, 0.0001))
	var near_cap := false
	for cf in cap_frames:
		if frame - cf >= 0 and frame - cf <= 2:
			near_cap = true
	if not near_cap and frame > 5:
		fps_gameplay.append(1.0 / maxf(delta, 0.0001))
	var dr := int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	if dr > max_draws_playing and not main.menus.root.visible and main.travelled > 5.0:   # skip the frames right after the menu closes
		max_draws_playing = dr
		max_draws_info = "flash='%s' banner=%.1f popups=%d frags=%d obst=%d balls=%d menu=%s travelled=%.1f frame=%d objects=%d hudvis=%s" % [main.hud.flash_label.text, main.hud.banner.t,
			main.hud.feed.items.size(), main.fragments.total, main.field.obstacles.size(), main.projectiles.balls.size(), str(main.menus.root.visible), main.travelled, Engine.get_frames_drawn(), int(Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)), str(main.hud.visible)]
	if delta > 0.04:
		var near := false
		for cf in cap_frames:
			if frame - cf >= 0 and frame - cf <= 2:
				near = true
		var fresh := []
		for o in main.field.obstacles:
			if not first_seen_frame.has(o.def.id):
				fresh.append(String(o.def.id))
		hitches.append([frame, int(delta * 1000.0), near, fresh])
	max_frags = maxi(max_frags, main.fragments.total)
	max_obst = maxi(max_obst, main.field.obstacles.size())
	max_balls = maxi(max_balls, main.projectiles.balls.size())
	for o in main.field.obstacles:
		seen_obstacles[o.get_instance_id()] = true
		if not first_seen_frame.has(o.def.id):
			first_seen_frame[o.def.id] = frame
		seen_slots["%s:%d" % [o.def.visual, o.h_main]] = true
	# milestone screenshots by distance / content
	var dist: int = main.score
	if dist >= 4:
		_capture_soon("v02_gameplay_start", 0)
	if dist >= 100:
		_capture_soon("v13_gameplay_mid", 0)
	if dist >= 260:
		_capture_soon("v15_gameplay_late", 0)
	if frame % 30 == 0:
		_integrity()
	if main.score >= 500 and not level_done:
		level_done = true


var _pending_count_check := -1


func _integrity() -> void:
	var f: ObstacleField = main.field
	var cam_z: float = main.cam.position.z
	# sorted
	for i in range(1, f.obstacles.size()):
		if f.obstacles[i].z > f.obstacles[i - 1].z:
			issue("obstacles not z-sorted at frame %d" % frame)
			break
	# handles live + per-batch counts
	var per := {}
	for o in f.obstacles:
		per[o.def.visual] = per.get(o.def.visual, 0) + 1
		if not f._batches[o.def.visual].is_live(o.h_main):
			issue("%s has a dead handle at frame %d" % [o.def.id, frame])
		if o.z > cam_z + 4.5:
			issue("%s is %.1f m behind the camera and still alive" % [o.def.id, o.z - cam_z])
		if absf(o.pos.y) > Config.TUNNEL_H / 2.0 + 0.5:
			issue("%s outside the tunnel (y %.2f)" % [o.def.id, o.pos.y])
		if o.def.motion != ObstacleDef.Motion.SLIDE and absf(o.pos.x) > Config.TUNNEL_W / 2.0 + 0.5:
			issue("%s outside the tunnel (x %.2f)" % [o.def.id, o.pos.x])
	for k in per:
		if f._batches[k].count != per[k]:
			issue("batch %s count %d != obstacles %d" % [k, f._batches[k].count, per[k]])
	# fragments
	if main.fragments.total > Config.MAX_SHARDS:
		issue("fragment cap exceeded: %d" % main.fragments.total)
	# balls batch
	if main.projectiles.batch.count != main.projectiles.balls.size() and main.projectiles.balls.size() >= 0:
		issue("ball batch count %d != balls %d" % [main.projectiles.batch.count, main.projectiles.balls.size()])
	# overlay: force a refresh then compare with the real counters
	main._debug_timer = 1.0
	main._update_debug(0.0)
	var txt: String = main.hud.debug_text
	var want := "frags %d  obst %d  balls %d" % [main.fragments.total, f.obstacles.size(), main.projectiles.balls.size()]
	if txt.find(want) >= 0:
		overlay_ok += 1
	else:
		overlay_bad += 1
		issue("overlay '%s' != '%s'" % [txt, want])
	# fragment multimesh visible count equals the simulated count (checked after a flush)
	var mism := 0
	main.fragments.step(0.0)   # flush: spawns made after this frame's step() publish their count here
	for b in main.fragments.batches:
		if b.mm.visible_instance_count != b.count:
			mism += 1
	if mism > 0:
		issue("fragment batches out of sync: %d" % mism)


func _finish() -> void:
	main.projectiles.obstacle_hit.disconnect(_on_hit)
	fps_samples.sort()
	var n := fps_samples.size()
	var avg := 0.0
	for v in fps_samples:
		avg += v
	avg /= maxf(1.0, n)
	var low1 := fps_samples[int(n * 0.01)] if n > 0 else 0.0
	log_line("== results ==")
	log_line("level end state: score=%d balls_left=%d frames=%d" % [main.score, main.balls_left, frame])
	log_line("shots sent via real touch events: %d" % shots_sent)
	log_line("hits by category (0 mandatory,1 optional,2 hazard,3 collectible): %s" % str(hits_by_cat))
	log_line("hits by archetype: %s" % str(hits_by_id))
	log_line("destroyed: %d" % kills)
	log_line("max live: obstacles %d  fragments %d (cap %d)  balls %d" % [max_obst, max_frags, Config.MAX_SHARDS, max_balls])
	var cap_total := 0
	for k in main.field._batches:
		cap_total += main.field._batches[k].capacity
	log_line("pooling: %d distinct obstacles lived in only %d distinct batch slots (total batch capacity %d, %d batches)" % [
		seen_obstacles.size(), seen_slots.size(), cap_total, main.field.batch_count()])
	if seen_obstacles.size() <= seen_slots.size():
		issue("no slot reuse observed: %d obstacles vs %d slots" % [seen_obstacles.size(), seen_slots.size()])
	log_line("overlay checks: %d match, %d mismatch" % [overlay_ok, overlay_bad])
	log_line("fps (desktop RTX 4050, vsync-capped): avg %.1f  1%%-low %.1f  min %.1f" % [avg, low1, fps_samples[0] if n > 0 else 0.0])
	fps_gameplay.sort()
	var ng := fps_gameplay.size()
	log_line("fps excluding screenshot-capture frames: 1%%-low %.1f  min %.1f  (%d frames)" % [fps_gameplay[int(ng * 0.01)] if ng > 0 else 0.0, fps_gameplay[0] if ng > 0 else 0.0, ng])
	log_line("hitches > 40 ms: %d  %s" % [hitches.size(), str(hitches)])
	log_line("first frame each archetype was alive: %s" % str(first_seen_frame))
	log_line("draw calls: busiest gameplay frame %d (%s)" % [max_draws_playing, max_draws_info])
	log_line("draw calls last frame: %d" % int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)))
	log_line("spawned %d obstacles, dropped %d (batch full)" % [main.field.spawned_total, main.field.dropped_total])
	if main.field.dropped_total > 0:
		issue("%d obstacle spawns were dropped" % main.field.dropped_total)
	if hits_by_id.size() < 6:
		issue("only %d archetypes were hit during the run" % hits_by_id.size())
	log_line("== %d issues ==" % issues.size())
	var f := FileAccess.open(out_dir.path_join("visual_report.txt"), FileAccess.WRITE)
	f.store_string("\n".join(lines))
	f.close()
	f = null   # a closed FileAccess still held by a suspended coroutine is reported as leaked at exit
	main.queue_free()
	await process_frame
	quit(0 if issues.is_empty() else 1)
