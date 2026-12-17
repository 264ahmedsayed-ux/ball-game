extends SceneTree
## Windowed memory / object-count probe over a scripted full-speed run (NOT headless).
## Run: Godot --path . -s tests/memory_probe.gd -- <out.txt>
## NOTE: desktop numbers (GPU memory is the driver's view). Says nothing about a phone.
var main: Node
var frame := 0
var lines: Array[String] = []
var out := ""


func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	if a.size() > 0:
		out = a[0]
	DisplayServer.window_set_size(Vector2i(1280, 720))
	main = load("res://main.tscn").instantiate()
	main.autostart = true
	main.fixed_seed = 4242
	root.add_child(main)


func _snap(tag: String) -> void:
	var mb := 1.0 / 1048576.0
	var s := "%-12s frame %4d | static mem %6.1f MB | video mem %6.1f MB (tex %5.1f, buf %5.1f) | objects %6d | nodes %4d | orphans %d | draws %3d | fps %d" % [
		tag, frame, Performance.get_monitor(Performance.MEMORY_STATIC) * mb,
		Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) * mb,
		Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) * mb,
		Performance.get_monitor(Performance.RENDER_BUFFER_MEM_USED) * mb,
		int(Performance.get_monitor(Performance.OBJECT_COUNT)), int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)),
		int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)),
		int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)), Engine.get_frames_per_second()]
	lines.append(s)
	print(s)


func _process(_d: float) -> bool:
	frame += 1
	main.balls_left = 99
	if frame % 6 == 0:
		var cam: Camera3D = main.cam
		for o in main.field.obstacles:
			if o.z < cam.position.z - 6.0:
				main._fire(cam.unproject_position(Vector3(o.pos.x, o.pos.y, o.z)))
				break
	if frame in [60, 600, 1200, 1800, 2300]:
		_snap("run")
	if frame >= 2300:
		if out != "":
			var f := FileAccess.open(out, FileAccess.WRITE)
			f.store_string("\n".join(lines))
			f.close()
			f = null
		quit()
	return false
