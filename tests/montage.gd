extends SceneTree
## Tiles 4 images into a 2x2 montage. Run: Godot --headless -s tests/montage.gd -- a b c d out
func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	var m := Image.create(1280, 720, false, Image.FORMAT_RGB8)
	for i in 4:
		var im := Image.load_from_file(a[i])
		im.convert(Image.FORMAT_RGB8)
		im.resize(640, 360, Image.INTERPOLATE_LANCZOS)
		m.blit_rect(im, Rect2i(0, 0, 640, 360), Vector2i((i % 2) * 640, (i / 2) * 360))
	m.save_png(a[4])
	quit()
