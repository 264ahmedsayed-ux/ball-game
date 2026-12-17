extends SceneTree
## Phase 3 windowed tests: HUD draw-call budget with the combo meter and popups ACTIVE, pixel checks of the
## new widgets, and screenshots (combo tiers, popups, end screens).
## Run (NOT headless): Godot --path . -s tests/phase3_visual_tests.gd -- [output_dir]
var main: Node
var out_dir := ""
var passed := 0
var failed: Array[String] = []


func check(cond: bool, msg: String) -> void:
	if cond:
		passed += 1
		print("  ok   ", msg)
	else:
		failed.append(msg)
		print("  FAIL ", msg)


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out_dir = args[0]
	DisplayServer.window_set_size(Vector2i(1280, 720))
	main = load("res://main.tscn").instantiate()
	main.autostart = true
	main.fixed_seed = 7
	root.add_child(main)
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _grab(name := "") -> Image:
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	if out_dir != "" and name != "":
		img.save_png(out_dir.path_join(name + ".png"))
	return img


func _bright(img: Image, r: Rect2i) -> int:
	var n := 0
	for y in range(r.position.y, mini(r.end.y, img.get_height()), 2):
		for x in range(r.position.x, mini(r.end.x, img.get_width()), 2):
			var c := img.get_pixel(x, y)
			if c.r + c.g + c.b > 2.2:
				n += 1
	return n


func _diff(a: Image, b: Image, r: Rect2i) -> int:
	var n := 0
	for y in range(r.position.y, mini(r.end.y, a.get_height()), 2):
		for x in range(r.position.x, mini(r.end.x, a.get_width()), 2):
			var ca := a.get_pixel(x, y)
			var cb := b.get_pixel(x, y)
			if absf(ca.r - cb.r) + absf(ca.g - cb.g) + absf(ca.b - cb.b) > 0.3:
				n += 1
	return n


func _draws() -> int:
	return int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))


func _run() -> void:
	await _frames(5)
	main.set_process(false)
	for o in main.field.obstacles.duplicate():
		main.field.remove(o)
	var h: Hud = main.hud
	h.flash("")
	main.hud.banner.t = 0.0

	print("-- combo meter pixels (difference against the same frame without the widget)")
	var meter := Rect2i(Vector2i(20, 168), Vector2i(250, 80))
	h.set_combo(0, 0)
	h.combo.visible = false
	await _frames(3)
	var base := await _grab()
	h.combo.visible = true
	await _frames(3)
	var img0 := await _grab("hud_combo_x1")
	var d0 := _diff(img0, base, meter)
	h.set_combo(13, 1240)
	await _frames(3)
	var img4 := await _grab("hud_combo_x4")
	var d4 := _diff(img4, base, meter)
	check(d0 > 40, "the combo meter is visible at x1 (%d changed px)" % d0)
	check(d4 > d0 * 1.1, "x4 draws a fuller meter than x1 (%d vs %d)" % [d4, d0])
	# the meter does not collide with the ammo gauge: no pixel of the gauge area changes
	var gauge := Rect2i(Vector2i(20, 20), Vector2i(250, 140))
	check(_diff(img4, base, gauge) < 30, "the combo meter does not overlap the ammo gauge (%d changed px)" % _diff(img4, base, gauge))
	h.set_combo(20, 3300)
	await _frames(3)
	await _grab("hud_combo_x5")

	print("-- popups")
	h.feed.visible = false
	await _frames(3)
	var base2 := await _grab()
	h.feed.visible = true
	h.popup("+30 X4", Hud.AMBER)
	h.popup("PIERCE", Hud.TEAL)
	h.popup("+2 SPARKS", Hud.TEAL)
	await _frames(3)
	var imgp := await _grab("hud_popups")
	var feed := Rect2i(Vector2i(960, 110), Vector2i(300, 140))
	check(_diff(imgp, base2, feed) > 60, "popups are visible at the top right (%d changed px)" % _diff(imgp, base2, feed))
	check(h.feed.items.size() == 3, "three popups alive")
	await _frames(100)    # > 1.3 s at 60 fps
	check(h.feed.items.is_empty(), "popups expire")

	print("-- HUD draw calls with everything active")
	h.set_combo(13, 1240)
	h.popup("+30 X4", Hud.AMBER)
	h.popup("CHAIN X3", Hud.AMBER)
	h.announce("TIDE GALLERY")
	h.flash("+5")
	await _frames(3)
	var total := _draws()
	h.visible = false
	await _frames(3)
	var without := _draws()
	h.visible = true
	await _frames(2)
	var hud_draws := total - without
	print("   total %d, without HUD %d -> HUD %d (budget <= 6 for widgets; +3 for the flash label glyphs)" % [total, without, hud_draws])
	check(hud_draws <= 12, "worst case HUD (all widgets + banner + flash label glyphs at once) <= 12 draws, the Phase 2 limit (%d)" % hud_draws)
	h.flash("")
	h.announce("")
	h.banner.t = 0.0
	await _frames(100)
	h.set_combo(13, 1240)
	h.popup("+30 X4", Hud.AMBER)
	await _frames(3)
	var t2 := _draws()
	h.visible = false
	await _frames(3)
	var w2 := _draws()
	h.visible = true
	await _frames(2)
	check(t2 - w2 <= 6, "widgets only (combo + popup + ammo + track + pause) cost <= 6 draws (%d)" % (t2 - w2))

	print("-- end screens")
	var st: StrategyState = main.strategy
	st.points = 1240
	main.balls_left = 11
	main._win()
	await _frames(12)
	await _grab("end_complete")
	check(main.menus.info.text.find("STARS") >= 0 and main.menus.info.text.find("Accuracy") >= 0, "end screen shows stars and accuracy")
	print("phase 3 visual tests: %d checks passed, %d failed" % [passed, failed.size()])
	for f in failed:
		print("  - ", f)
	print("PHASE3_VISUAL PASS" if failed.is_empty() else "PHASE3_VISUAL FAIL")
	quit(0 if failed.is_empty() else 1)
