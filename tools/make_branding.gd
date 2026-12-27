extends SceneTree
## Renders the icons and the boot image from scripts/ui/logo_art.gd into branding/ (needs a window, not headless):
## Godot --path . -s tools/make_branding.gd      then: python tools/make_ico.py
const SS := 4   # drawn larger, then scaled down

func _initialize() -> void:
	_run.call_deferred()


func _shot(file: String, size: Vector2i, clear: bool, draw: Callable, ss := SS) -> void:
	var vp := SubViewport.new()
	vp.size = size * ss
	vp.transparent_bg = clear
	vp.disable_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var c := Control.new()
	c.size = vp.size
	c.draw.connect(func(): draw.call(c, Vector2(vp.size)))
	vp.add_child(c)
	root.add_child(vp)
	for i in 3:
		await process_frame
	await RenderingServer.frame_post_draw
	var img := vp.get_texture().get_image()
	if ss > 1:
		if clear:
			img.fix_alpha_edges()
		img.resize(size.x, size.y, Image.INTERPOLATE_LANCZOS)
	img.save_png("res://branding/" + file)
	print("wrote ", file)
	vp.queue_free()


func _back(c: Control, s: Vector2) -> void:
	c.draw_rect(Rect2(Vector2.ZERO, s), Color(0.06, 0.035, 0.17))
	LogoArt.draw_glow(c, s * Vector2(0.4, 0.45), s.x * 0.75, Color(LogoArt.VIOLET, 0.55))
	LogoArt.draw_glow(c, s * Vector2(0.78, 0.52), s.x * 0.5, Color(LogoArt.AMBER, 0.3))


func _mark(c: Control, s: Vector2, radius: float, mono := false) -> void:
	# the spark sticks out on the right: shift left to look centred
	LogoArt.draw_mark(c, Transform2D(0.0, Vector2.ONE * s.x * radius, 0.0, s * 0.5 + Vector2(-0.1, 0.03) * s.x * radius), 1.0, mono)


func _run() -> void:
	DirAccess.make_dir_recursive_absolute("res://branding")
	await process_frame
	await _shot("icon_square.png", Vector2i(1024, 1024), false, func(c, s): _back(c, s); _mark(c, s, 0.36), 2)
	await _shot("icon.png", Vector2i(512, 512), true, func(c, s):
		_back(c, s)
		_mark(c, s, 0.36))
	await _shot("android_background.png", Vector2i(432, 432), false, _back)
	await _shot("android_foreground.png", Vector2i(432, 432), true, func(c, s): _mark(c, s, 0.225))
	await _shot("android_monochrome.png", Vector2i(432, 432), true, func(c, s): _mark(c, s, 0.225, true))
	await _shot("android_icon.png", Vector2i(192, 192), false, func(c, s): _back(c, s); _mark(c, s, 0.36))
	await _shot("boot.png", Vector2i(1280, 720), false, func(c, s): StartupIntro.draw_at(c, s, 0.0), 2)
	await _shot("logo.png", Vector2i(1280, 720), false, func(c, s): StartupIntro.draw_at(c, s, 2.05), 2)
	quit()
