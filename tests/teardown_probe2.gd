extends SceneTree
## Windowed: which harness action leaves a FileAccess instance alive at exit?  modes: none | png | report | both
func _initialize() -> void:
	DisplayServer.window_set_size(Vector2i(640, 360))
	_run.call_deferred()

func _run() -> void:
	var mode := OS.get_cmdline_user_args()[0]
	await process_frame
	await process_frame
	if mode == "png" or mode == "both":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("C:/Users/Ahmed/AppData/Local/Temp/claude/s/302693995161/scratchpad/td.png")
	if mode == "report" or mode == "both":
		var f := FileAccess.open("C:/Users/Ahmed/AppData/Local/Temp/claude/s/302693995161/scratchpad/td.txt", FileAccess.WRITE)
		f.store_string("x")
		f.close()
	quit()
