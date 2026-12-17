extends SceneTree
## Isolated desktop performance run (windowed, vsync as configured). Plays the scripted level (same aiming as
## memory_probe), records every frame's time and draw calls, buckets by distance travelled.
## Run it with nothing else running: Godot --path . -s tests/perf_isolated.gd -- <out.txt> [seed]
var main: Node
var frame := 0
var out := ""
var last_us := 0
var times := PackedFloat32Array()
var buckets := {"early (0-150 m)": [0, 150], "middle (150-350 m)": [150, 350], "late (350-500 m)": [350, 500]}
var bdraws := {}
var bmax := {}
var bframes := {}
var peak := 0
var peak_at := 0.0
var lines: Array[String] = []


func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	out = a[0] if a.size() > 0 else ""
	DisplayServer.window_set_size(Vector2i(1280, 720))
	main = load("res://main.tscn").instantiate()
	main.autostart = true
	main.fixed_seed = int(a[1]) if a.size() > 1 else 4242
	root.add_child(main)
	for k in buckets:
		bdraws[k] = 0
		bmax[k] = 0
		bframes[k] = 0


func _process(_d: float) -> bool:
	frame += 1
	var now := Time.get_ticks_usec()
	main.balls_left = 99
	if frame % 6 == 0:
		var cam: Camera3D = main.cam
		for o in main.field.obstacles:
			if o.z < cam.position.z - 6.0:
				main._fire(cam.unproject_position(Vector3(o.pos.x, o.pos.y, o.z)))
				break
	if frame > 120 and last_us > 0 and not main.menus.is_open():
		times.append((now - last_us) / 1000.0)
		var d := int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
		var t: float = main.travelled
		if d > peak:
			peak = d
			peak_at = t
		for k in buckets:
			if t >= buckets[k][0] and t < buckets[k][1]:
				bdraws[k] += d
				bmax[k] = maxi(bmax[k], d)
				bframes[k] += 1
	last_us = now
	if frame >= 3200 or main.menus.is_open() and frame > 600:
		_report()
		quit()
	return false


func _report() -> void:
	var mb := 1.0 / 1048576.0
	var s := times.duplicate()
	s.sort()
	var n := s.size()
	var sum := 0.0
	for v in s:
		sum += v
	var worst := maxi(1, n / 100)
	var worst_sum := 0.0
	for i in worst:
		worst_sum += s[n - 1 - i]
	_p("frames measured %d (travelled %.0f m)" % [n, main.travelled])
	_p("avg fps %.1f | median frame %.2f ms | p99 frame %.2f ms -> 1%% low (p99) %.1f fps | mean of worst 1%% %.1f fps (%.1f ms) | max frame %.1f ms" % [
		1000.0 * n / sum, s[n / 2], s[int(n * 0.99)], 1000.0 / s[int(n * 0.99)], 1000.0 * worst / worst_sum, worst_sum / worst, s[n - 1]])
	var over := 0
	for v in s:
		if v > 25.0:
			over += 1
	_p("frames slower than 25 ms: %d (%.2f%%)" % [over, 100.0 * over / n])
	for k in buckets:
		_p("draws %-20s avg %.1f  max %d  (%d frames)" % [k, float(bdraws[k]) / maxf(1.0, bframes[k]), bmax[k], bframes[k]])
	_p("peak gameplay draws %d at %.0f m" % [peak, peak_at])
	_p("static mem %.1f MB | video mem %.1f MB | objects %d | nodes %d | orphans %d" % [
		Performance.get_monitor(Performance.MEMORY_STATIC) * mb, Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) * mb,
		int(Performance.get_monitor(Performance.OBJECT_COUNT)), int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)),
		int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))])
	if out != "":
		var f := FileAccess.open(out, FileAccess.WRITE)
		f.store_string("\n".join(lines) + "\n")
		f.close()
		f = null


func _p(s: String) -> void:
	lines.append(s)
	print(s)
