extends SceneTree
## Measures how readable break fragments are at normal gameplay distance (obstacle broken 12 m ahead,
## sampled 0.25 s after the break): projected size in screen pixels and luminance/colour contrast against
## the same frame WITHOUT fragments. Windowed. Run: Godot --path . -s tests/phase3_fragment_visibility.gd -- <out_dir> [--assert]
var main: Node
var out_dir := ""
var do_assert := false
var failed: Array[String] = []
const DT := 1.0 / 60.0
const STYLES := [[&"brass_pendulum", "brass"], [&"frost_pane", "frost"], [&"resin_wall", "resin"], [&"obsidian_slab", "obsidian"]]


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out_dir = args[0]
	do_assert = args.has("--assert")
	DisplayServer.window_set_size(Vector2i(1280, 720))
	main = load("res://main.tscn").instantiate()
	main.autostart = true
	main.fixed_seed = 7
	root.add_child(main)
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _sim(n: int) -> void:
	for i in n:
		main.fragments.step(DT)
		main.fx.step(DT)
		await process_frame


func _grab(name := "") -> Image:
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	if out_dir != "" and name != "":
		img.save_png(out_dir.path_join(name + ".png"))
	return img


func _luma(c: Color) -> float:
	return 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b


func _run() -> void:
	await _frames(5)
	main.set_process(false)
	main.hud.visible = false
	main.hud.banner.t = 0.0
	var cam: Camera3D = main.cam
	var img_scale := Vector2(root.get_texture().get_size()) / Vector2(root.get_visible_rect().size)
	print("style: live fragments / readable (>= 6 px AND luminance contrast >= 0.2 vs the same frame without fragments) at four moments after a break 12 m ahead")
	var report := {}
	for pair in STYLES:
		for o in main.field.obstacles.duplicate():
			main.field.remove(o)
		await _frames(3)
		var base := await _grab()
		var z: float = cam.position.z - 12.0
		var o: Obstacle = main.field.spawn(pair[0], 0.0, 0.3 if pair[0] != &"brass_pendulum" else 1.0, z)
		await _frames(2)
		main.fragments.shatter(o, Vector3(0, 0, -25.0), Vector3(o.pos.x, o.pos.y, o.z))
		main.field.remove(o)
		var line := "%-9s" % pair[1]
		var t_prev := 0
		for tf in [[15, "0.25s"], [27, "0.7s"], [42, "1.4s"], [48, "2.0s"]]:
			await _sim(tf[0] - t_prev)
			t_prev = tf[0]
			var img := await _grab("vis_%s_%s" % [pair[1], tf[1]])
			var readable := 0
			var total := 0
			var sizes: Array[float] = []
			for b in main.fragments.batches:
				for i in b.count:
					var p: Vector3 = b.pos[i]
					if cam.is_position_behind(p):
						continue
					total += 1
					var mesh_sz: float = b.mm.mesh.get_aabb().get_longest_axis_size()
					var world: float = mesh_sz * b.scl[i]
					var right := cam.global_transform.basis.x
					var px := cam.unproject_position(p + right * world * 0.5).distance_to(cam.unproject_position(p - right * world * 0.5))
					sizes.append(px)
					var sp := cam.unproject_position(p) * img_scale
					var x := clampi(int(sp.x), 2, img.get_width() - 3)
					var y := clampi(int(sp.y), 2, img.get_height() - 3)
					var best := 0.0
					for dy in range(-2, 3):
						for dx in range(-2, 3):
							best = maxf(best, absf(_luma(img.get_pixel(x + dx, y + dy)) - _luma(base.get_pixel(x + dx, y + dy))))
					if px >= 6.0 and best >= 0.2:
						readable += 1
			sizes.sort()
			line += " | %s: %2d live, %2d readable, median %4.1f px" % [tf[1], total, readable, sizes[sizes.size() / 2] if not sizes.is_empty() else 0.0]
			if tf[1] == "0.7s":
				report[pair[1]] = {"readable": readable, "total": total, "med": sizes[sizes.size() / 2] if not sizes.is_empty() else 0.0}
		print(line)
	if do_assert:
		for k in ["brass", "frost"]:
			var r: Dictionary = report[k]
			_check(r.readable >= 12, "%s: >= 12 readable fragments 0.7 s after the break (%d)" % [k, r.readable])
			_check(r.med >= 8.0, "%s: median projected size >= 8 px at 0.7 s (%.1f)" % [k, r.med])
		print("FRAGMENT_VISIBILITY PASS" if failed.is_empty() else "FRAGMENT_VISIBILITY FAIL")
	quit(0 if failed.is_empty() else 1)


func _check(c: bool, msg: String) -> void:
	if not c:
		failed.append(msg)
	print(("  ok   " if c else "  FAIL ") + msg)
