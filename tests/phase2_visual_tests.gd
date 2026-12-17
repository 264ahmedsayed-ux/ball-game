extends SceneTree
## Phase 2 windowed regression tests: they render real frames and analyse the pixels.
## Run (NOT headless): Godot --path . -s tests/phase2_visual_tests.gd -- [output_dir]
## Covers: undamaged obsidian visibility, natural progressive fractures (growth, location, variety),
## warning strips near the camera, HUD draw calls, scenery vs lane readability.

var main: Node
var out_dir := ""
var passed := 0
var failed: Array[String] = []
const DT := 1.0 / 60.0
var live := false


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


func _process(_d: float) -> bool:
	if live:
		main.field.update(main.cam.position.z, 1.0, DT)
		main.fragments.step(DT)
		main.fx.step(DT)
	return false


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _grab(name := "") -> Image:
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	if out_dir != "" and name != "":
		img.save_png(out_dir.path_join(name + ".png"))
	return img


func _clear() -> void:
	for o in main.field.obstacles.duplicate():
		main.field.remove(o)


func _screen_rect(cx: float, cy: float, z: float, hx: float, hy: float) -> Rect2i:
	var cam: Camera3D = main.cam
	var a := cam.unproject_position(Vector3(cx - hx, cy + hy, z))
	var b := cam.unproject_position(Vector3(cx + hx, cy - hy, z))
	var r := Rect2(a, b - a).abs()
	var vp := Vector2(root.get_visible_rect().size)
	var img_scale := Vector2(root.get_texture().get_size()) / vp
	return Rect2i(Vector2i(r.position * img_scale), Vector2i(r.size * img_scale))


func _luma(c: Color) -> float:
	return 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b


func _mean_luma(img: Image, r: Rect2i) -> float:
	var s := 0.0
	var n := 0
	for y in range(maxi(r.position.y, 0), mini(r.end.y, img.get_height()), 2):
		for x in range(maxi(r.position.x, 0), mini(r.end.x, img.get_width()), 2):
			s += _luma(img.get_pixel(x, y))
			n += 1
	return s / maxf(n, 1.0)


## "Crack" pixels: hot amber/orange light (heat in the fractures) inside the slab rectangle.
func _crack_pixels(img: Image, r: Rect2i) -> Array:
	var n := 0
	var sx := 0.0
	var sy := 0.0
	for y in range(maxi(r.position.y, 0), mini(r.end.y, img.get_height())):
		for x in range(maxi(r.position.x, 0), mini(r.end.x, img.get_width())):
			var c := img.get_pixel(x, y)
			if c.r > 0.55 and c.r > c.b * 1.6 and c.g > 0.18 and c.g < c.r * 0.95:
				n += 1
				sx += x
				sy += y
	if n == 0:
		return [0, Vector2.ZERO]
	return [n, Vector2(sx / n, sy / n)]


## Centroid of the hot pixels that are new in `img` compared with `ref` (the growth of the fractures).
func _new_crack_centroid(img: Image, ref: Image, r: Rect2i) -> Vector2:
	var n := 0
	var sum := Vector2.ZERO
	for y in range(maxi(r.position.y, 0), mini(r.end.y, img.get_height())):
		for x in range(maxi(r.position.x, 0), mini(r.end.x, img.get_width())):
			var c := img.get_pixel(x, y)
			var d := ref.get_pixel(x, y)
			if c.r > 0.55 and c.r > c.b * 1.6 and d.r < 0.4:
				n += 1
				sum += Vector2(x, y)
	return sum / float(n) if n > 0 else Vector2(r.get_center())


func _slab(x: float, z: float) -> Obstacle:
	return main.field.spawn(&"obsidian_slab", x, 0.0, z)


func _hit(o: Obstacle, lx: float, ly: float) -> void:
	main.field.hit(o, Vector3(o.pos.x + lx * o.def.half.x * 2.0, o.pos.y + ly * o.def.half.y * 2.0, o.z))


func _run() -> void:
	await _frames(3)
	main.set_process(false)
	main.menus.hide_menu()
	live = true
	await _frames(6)
	await _test_obsidian()
	await _test_warn_strip()
	await _test_hud_draws()
	print("phase 2 visual tests: %d checks passed, %d failed" % [passed, failed.size()])
	for f in failed:
		print("  - ", f)
	print("PHASE2_VISUAL PASS" if failed.is_empty() else "PHASE2_VISUAL FAIL")
	quit(0 if failed.is_empty() else 1)


func _test_obsidian() -> void:
	print("-- obsidian: visible when undamaged, natural fractures that grow from the impact points")
	_clear()
	var z := -9.0
	var slab := _slab(0.0, z)
	await _frames(40)
	var img0 := await _grab("p2_obs_0")
	var rc := _screen_rect(0.0, 0.0, z, 2.1, 1.9)
	var inner := rc.grow(-int(rc.size.x * 0.12))
	var ring_l := Rect2i(rc.position.x - int(rc.size.x * 0.25), rc.position.y, int(rc.size.x * 0.2), rc.size.y)
	var lum_in := _mean_luma(img0, inner)
	var lum_bg := _mean_luma(img0, ring_l)
	var c_in := Vector3(0, 0, 0)
	var n := 0
	for y in range(inner.position.y, inner.end.y, 3):
		for x in range(inner.position.x, inner.end.x, 3):
			var c := img0.get_pixel(x, y)
			c_in += Vector3(c.r, c.g, c.b)
			n += 1
	c_in /= float(n)
	var cb := Vector3(0, 0, 0)
	n = 0
	for y in range(ring_l.position.y, ring_l.end.y, 3):
		for x in range(ring_l.position.x, ring_l.end.x, 3):
			var c := img0.get_pixel(x, y)
			cb += Vector3(c.r, c.g, c.b)
			n += 1
	cb /= float(n)
	var cd := (c_in - cb).length()
	print("   slab luma %.3f  background luma %.3f  colour distance %.3f" % [lum_in, lum_bg, cd])
	check(cd > 0.05 or absf(lum_in - lum_bg) > 0.04, "undamaged obsidian is distinguishable from the scenery behind it")
	var base := _crack_pixels(img0, inner)
	# one hit near the upper right
	_hit(slab, 0.2, 0.15)
	await _frames(40)
	var img1 := await _grab("p2_obs_1")
	var c1 := _crack_pixels(img1, rc)
	_hit(slab, -0.22, -0.12)
	await _frames(40)
	var img2 := await _grab("p2_obs_2")
	var c2 := _crack_pixels(img2, rc)
	print("   crack pixels: undamaged %d, 1 hit %d, 2 hits %d" % [base[0], c1[0], c2[0]])
	check(c1[0] > base[0] + 40, "the first hit opens visible fractures")
	check(c2[0] > c1[0] * 1.15, "a second hit makes the fracture network larger (%d -> %d)" % [c1[0], c2[0]])
	# location: centroid of the first hit's cracks leans toward the impact point (upper right)
	var centre := Vector2(rc.get_center())
	var cen1 := _new_crack_centroid(img1, img0, rc)
	check(cen1.x > centre.x + 8.0 and cen1.y < centre.y, "the new fractures appear on the impact side (upper right; centroid %s vs slab centre %s)" % [str(cen1.round()), str(centre.round())])
	# variety: two slabs hit at different points do not produce the same pattern
	_clear()
	var a := _slab(-2.6, z)
	var b := _slab(2.6, z)
	_hit(a, 0.25, 0.2)
	_hit(b, -0.25, -0.2)
	await _frames(40)
	var img3 := await _grab("p2_obs_pair")
	var ra := _screen_rect(-2.6, 0.0, z, 2.1, 1.9)
	var rb := _screen_rect(2.6, 0.0, z, 2.1, 1.9)
	var ca := _crack_pixels(img3, ra)
	var cb2 := _crack_pixels(img3, rb)
	var rel_a: Vector2 = (ca[1] - Vector2(ra.get_center())) / Vector2(ra.size)
	var rel_b: Vector2 = (cb2[1] - Vector2(rb.get_center())) / Vector2(rb.size)
	check(rel_a.distance_to(rel_b) > 0.03, "fracture patterns differ with the impact point (%s vs %s)" % [str(rel_a), str(rel_b)])
	_clear()


func _test_warn_strip() -> void:
	print("-- warning strip: does not blind the player near the camera")
	_clear()
	await _frames(20)
	var z: float = main.cam.position.z - 4.0
	var floor_rect := _screen_rect(0.0, -Config.TUNNEL_H * 0.5, z, 2.0, 0.0)
	floor_rect = Rect2i(floor_rect.position.x, floor_rect.position.y - 14, floor_rect.size.x, 40)
	var before := await _grab("p2_warn_before")
	var l0 := _mean_luma(before, floor_rect)
	var o: Obstacle = main.field.spawn(&"ember_mine", 0.0, 2.0, z)   # a hazard with a floor strip, kept high so it does not cover the floor patch
	var wanted_warn: bool = o != null and o.h_warn >= 0
	await _frames(10)
	var after := await _grab("p2_warn_after")
	var l1 := _mean_luma(after, floor_rect)
	print("   floor luma at 4 m: without strip %.3f, with strip %.3f (delta %.3f), strip spawned=%s" % [l0, l1, l1 - l0, str(wanted_warn)])
	check(wanted_warn, "hazard spawned with a floor warning strip")
	check(absf(l1 - l0) < 0.06, "strip adds < 0.06 luminance at 4 m")
	# far strips remain readable
	_clear()
	await _frames(5)
	var zf: float = main.cam.position.z - 22.0
	var fr := _screen_rect(0.0, -Config.TUNNEL_H * 0.5, zf, 2.0, 0.0)
	fr = Rect2i(fr.position.x, fr.position.y - 4, fr.size.x, 10)
	var f0 := _mean_luma(await _grab(), fr)
	var o2: Obstacle = main.field.spawn(&"ember_mine", 0.0, 2.0, zf)
	await _frames(10)
	var f1 := _mean_luma(await _grab("p2_warn_far"), fr)
	print("   floor luma at 22 m: without %.3f, with %.3f (delta %.3f)" % [f0, f1, f1 - f0])
	check(o2 != null and f1 - f0 > 0.004, "the strip is still visible at 22 m")
	_clear()


func _test_hud_draws() -> void:
	print("-- HUD draw calls")
	_clear()
	await _frames(6)
	var h = main.hud
	var total := int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	h.visible = false
	main.hud.get_child(0).visible = false
	await _frames(4)
	var without := int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	h.visible = true
	main.hud.get_child(0).visible = true
	await _frames(2)
	var hud_draws := total - without
	print("   total draws %d, without HUD %d -> HUD %d (Phase 1: 137 incl. a 64-draw debug label)" % [total, without, hud_draws])
	check(hud_draws <= 12, "HUD costs <= 12 draw calls (was 137)")
	check(h.debug_label == null or not h.debug_label.visible, "debug overlay is off by default")
