extends SceneTree
## Windowed landscape validation across aspect ratios, in the real renderer.
## Run (NOT headless): Godot --path <project> -s tests/landscape_validation.gd -- <output_dir>
## For every window size it checks and screenshots: main menu, gameplay + HUD, pause and end
## screens, HUD/menu rects inside the viewport, constant horizontal FOV, and aiming accuracy
## using REAL input events (touch and mouse) through the whole input chain.

const SIZES := [
	["16x9", Vector2i(1280, 720)],
	["20x9", Vector2i(1600, 720)],
	["4x3", Vector2i(960, 720)],
	["16x10", Vector2i(1152, 720)],
	["21x9", Vector2i(1680, 720)],
]

var out_dir := "."
var main: Node
var lines: Array[String] = []
var issues: Array[String] = []
var frame := 0
var started := false
var last_hit_err := -1.0
var hit_count := 0
var half_widths := {}


func log_line(s: String) -> void:
	lines.append(s)
	print(s)


func issue(s: String) -> void:
	issues.append(s)
	log_line("ISSUE: " + s)


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out_dir = args[0]
	main = load("res://main.tscn").instantiate()
	root.add_child(main)


func _process(_delta: float) -> bool:
	frame += 1
	if frame == 3 and not started:
		started = true
		_run()
	return false


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _capture(name: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out_dir.path_join(name + ".png"))


func _vp() -> Vector2:
	return root.get_visible_rect().size


func _rect_ok(name: String, r: Rect2, label: String) -> void:
	var vp := Rect2(Vector2.ZERO, _vp())
	if not vp.encloses(r):
		issue("%s: %s %s is outside the viewport %s" % [name, label, r, vp])


func _run() -> void:
	log_line("adapter=%s" % RenderingServer.get_video_adapter_name())
	log_line("project: viewport=%dx%d orientation=%s stretch=%s/%s" % [
		ProjectSettings.get_setting("display/window/size/viewport_width"),
		ProjectSettings.get_setting("display/window/size/viewport_height"),
		ProjectSettings.get_setting("display/window/handheld/orientation"),
		ProjectSettings.get_setting("display/window/stretch/mode"),
		ProjectSettings.get_setting("display/window/stretch/aspect")])
	main.set_process(false)
	await _frames(4)
	for entry in SIZES:
		await _test_size(entry[0], entry[1])
	_finish()


func _test_size(tag: String, size: Vector2i) -> void:
	DisplayServer.window_set_size(size)
	await _frames(30)
	var win := DisplayServer.window_get_size()
	var vp := _vp()
	log_line("== %s: requested %s, window %s, viewport %.0fx%.0f (aspect %.2f), content scale %.3f" % [
		tag, size, win, vp.x, vp.y, vp.x / vp.y, root.get_final_transform().x.x])
	if win.x < size.x or win.y < size.y:
		log_line("   (window was clamped by the OS; results use the actual size)")

	# --- main menu
	main.state = main.State.MENU
	main.menus.show_menu(&"main")
	await _frames(4)
	_rect_ok(tag, main.menus.panel.get_global_rect(), "menu panel")
	for b in main.menus.buttons_box.get_children():
		_rect_ok(tag, b.get_global_rect(), "menu button")
		if b.get_global_rect().size.y < 72.0:
			issue("%s: menu button too small for touch (%s)" % [tag, b.get_global_rect().size])
	await _capture("l_%s_1_menu" % tag)
	main.menus.hide_menu()
	main.state = main.State.PLAYING

	# --- gameplay + HUD, running for real for a moment
	main.set_process(true)
	main.balls_left = 18
	for i in 100:
		if i % 9 == 0:
			main._fire(Vector2(vp.x * (0.3 + 0.4 * ((i / 9) % 3) / 2.0), vp.y * 0.5))
		await process_frame
	main.hud.flash("+5")
	await _frames(2)
	await _capture("l_%s_2_play" % tag)
	main.set_process(false)
	var ins: Vector4 = main.hud.safe_insets()
	for pair in [["ammo", main.hud.ammo], ["track", main.hud.track], ["pause button", main.hud.pause_btn]]:
		_rect_ok(tag, pair[1].get_global_rect(), "HUD " + pair[0])
	var a: Rect2 = main.hud.ammo.get_global_rect()
	var t: Rect2 = main.hud.track.get_global_rect()
	var p: Rect2 = main.hud.pause_btn.get_global_rect()
	if a.intersects(t) or t.intersects(p) or a.intersects(p):
		issue("%s: HUD elements overlap (ammo %s track %s pause %s)" % [tag, a, t, p])
	if p.size.x < 72.0 or p.size.y < 72.0:
		issue("%s: pause button too small (%s)" % [tag, p.size])

	# --- constant horizontal FOV: visible half-width 18 m ahead must match across aspects
	var c: Camera3D = main.cam
	var left_pt: Vector3 = c.project_position(Vector2(0, vp.y * 0.5), 18.0)
	var right_pt: Vector3 = c.project_position(Vector2(vp.x, vp.y * 0.5), 18.0)
	var half_w := (right_pt.x - left_pt.x) * 0.5
	half_widths[tag] = half_w / (18.0 * tan(deg_to_rad(c.fov) * 0.5))   # normalised by the live fov
	log_line("   visible width at 18 m: %.2f m (vertical fov %.1f deg)" % [half_w * 2.0, _vfov(c, vp)])

	# --- pause + end screens
	main.state = main.State.PLAYING
	main.pause_game()
	await _frames(4)
	_rect_ok(tag, main.menus.panel.get_global_rect(), "pause panel")
	await _capture("l_%s_3_pause" % tag)
	main.resume_game()
	main._end_game()
	await _frames(4)
	_rect_ok(tag, main.menus.panel.get_global_rect(), "end panel")
	await _capture("l_%s_4_over" % tag)
	main.menus.hide_menu()
	main.state = main.State.PLAYING

	# --- aiming accuracy with real input events
	await _aim_test(tag)


func _vfov(c: Camera3D, vp: Vector2) -> float:
	var top: Vector3 = c.project_position(Vector2(vp.x * 0.5, 0), 18.0)
	var bot: Vector3 = c.project_position(Vector2(vp.x * 0.5, vp.y), 18.0)
	return rad_to_deg(2.0 * atan(absf(top.y - bot.y) * 0.5 / 18.0))


func _on_hit(o: Obstacle, _imp: Vector3, hit_pos: Vector3) -> void:
	hit_count += 1
	last_hit_err = Vector2(hit_pos.x - o.pos.x, hit_pos.y - o.pos.y).length()


func _fire_event(win_pos: Vector2, touch: bool) -> void:
	if touch:
		var ev := InputEventScreenTouch.new()
		ev.index = 0
		ev.pressed = true
		ev.position = win_pos
		Input.parse_input_event(ev)
	else:
		var ev2 := InputEventMouseButton.new()
		ev2.button_index = MOUSE_BUTTON_LEFT
		ev2.pressed = true
		ev2.position = win_pos
		ev2.global_position = win_pos
		Input.parse_input_event(ev2)


func _clear_balls() -> void:
	for b in main.projectiles.balls.duplicate():
		main.projectiles.balls.erase(b)
		main.projectiles.batch.release(b.h)


## Taps a world point through the real input chain and measures where the ball lands.
## `moving` = true lets the camera fly forward during the flight (the real game situation).
func _shoot_at(tag: String, tg: Vector3, touch: bool, moving: bool) -> float:
	var field: ObstacleField = main.field
	var o := field.spawn(&"frost_pane", tg.x, tg.y, tg.z, 0.0, 0, ObstacleDef.Category.OPTIONAL)
	if o == null:
		issue("%s: could not spawn aim target" % tag)
		return -1.0
	main.balls_left = 99
	var vp_pos: Vector2 = main.cam.unproject_position(tg)
	var win_pos: Vector2 = root.get_final_transform() * vp_pos   # viewport -> window pixels
	var before: int = main.balls_left
	hit_count = 0
	last_hit_err = -1.0
	_fire_event(win_pos, touch)
	await process_frame
	var err := -1.0
	if main.balls_left != before - 1:
		issue("%s: input at window %s did not fire exactly one ball (%d -> %d)" % [tag, win_pos, before, main.balls_left])
	else:
		for f in 90:
			if moving:
				main._process(1.0 / 60.0)   # real game step: camera advances, balls fly
			else:
				main.projectiles.step(1.0 / 60.0, main.cam)
			if hit_count > 0:
				break
		err = last_hit_err if hit_count > 0 else -1.0
	field.remove(o)
	_clear_balls()
	return err


func _aim_test(tag: String) -> void:
	var field: ObstacleField = main.field
	for o in field.obstacles.duplicate():
		field.remove(o)
	_clear_balls()
	main.projectiles.obstacle_hit.connect(_on_hit)
	var cz: float = main.cam.position.z
	# 1) static camera, 15 screen positions at the aim distance
	var hits := 0
	var worst := 0.0
	var n := 0
	for x in [-6.0, -3.0, 0.0, 3.0, 6.0]:
		for y in [-2.0, 0.0, 2.0]:
			var err: float = await _shoot_at(tag, Vector3(x, y, cz - Config.AIM_DIST), n % 2 == 0, false)
			n += 1
			if err >= 0.0:
				hits += 1
				worst = maxf(worst, err)
			else:
				issue("%s: static aim at (%.0f, %.0f) missed" % [tag, x, y])
	log_line("   aim (static camera, %.0f m): hit %d/%d, worst offset %.2f m (pane half-size 0.95)" % [Config.AIM_DIST, hits, n, worst])
	if worst > 0.15:
		issue("%s: static aim offset %.2f m exceeds 0.15 m" % [tag, worst])
	# 2) seven distances (6..30 m) x three screen columns, real input events: must hit dead centre
	var hits2 := 0
	var worst2 := 0.0
	var n2 := 0
	for d in [6.0, 10.0, 14.0, 18.0, 22.0, 26.0, 30.0]:
		for x in [-6.0, 0.0, 6.0]:
			var err2: float = await _shoot_at(tag, Vector3(x, (-1.5 if d < 14.0 else 1.0), cz - d), true, false)
			n2 += 1
			if err2 >= 0.0:
				hits2 += 1
				worst2 = maxf(worst2, err2)
			else:
				issue("%s: aim at %.0f m, x=%.0f missed" % [tag, d, x])
	log_line("   aim (6..30 m, 7 distances): hit %d/%d, worst offset %.2f m" % [hits2, n2, worst2])
	if worst2 > 0.15:
		issue("%s: aim offset %.2f m at some distance exceeds 0.15 m" % [tag, worst2])
	# 3) camera flying forward (real gameplay): the target is a fixed world point
	main.set_process(false)
	main.state = main.State.PLAYING
	var hits3 := 0
	var worst3 := 0.0
	var n3 := 0
	for x in [-6.0, -3.0, 3.0, 6.0]:
		var cz3: float = main.cam.position.z
		var err3: float = await _shoot_at(tag, Vector3(x, 1.0, cz3 - Config.AIM_DIST), false, true)
		n3 += 1
		if err3 >= 0.0:
			hits3 += 1
			worst3 = maxf(worst3, err3)
		else:
			issue("%s: aim while moving at x=%.0f missed" % [tag, x])
		for o in field.obstacles.duplicate():
			if absf(o.pos.x - x) < 0.01 and absf(o.pos.y - 1.0) < 0.01:
				field.remove(o)
	log_line("   aim (camera moving at %.1f m/s): hit %d/%d, worst offset %.2f m" % [main.speed, hits3, n3, worst3])
	main.projectiles.obstacle_hit.disconnect(_on_hit)
	for o in field.obstacles.duplicate():
		field.remove(o)


func _finish() -> void:
	var ref := -1.0
	for tag in half_widths:
		log_line('fov-normalised half-width %s = %.4f' % [tag, half_widths[tag]])
		if ref < 0.0:
			ref = half_widths[tag]
		elif absf(half_widths[tag] - ref) / ref > 0.02:
			issue("horizontal FOV is not constant across aspects: %s %.4f vs %.4f" % [tag, half_widths[tag], ref])
	log_line("== summary: %d issues ==" % issues.size())
	var f := FileAccess.open(out_dir.path_join("landscape_report.txt"), FileAccess.WRITE)
	f.store_string("\n".join(lines))
	f.close()
	f = null   # a closed FileAccess still held by a suspended coroutine is reported as leaked at exit
	main.queue_free()
	await process_frame
	quit(0 if issues.is_empty() else 1)
