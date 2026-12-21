extends SceneTree
## Same procedure as experiments/tests/bench.gd, three variants, all capped at 60 fps with vsync off.
##   godot --disable-vsync --path . -s experiments/frost_break/refined/bench_refined.gd -- <out.json> <old|previous|refined> <reps>
const COUNTS := [1, 4, 8, 16]
const WINDOW_S := 2.2
const VARIANTS := ["old", "previous", "refined"]
var scene: Node
var which := 0
var results := {}


func _initialize() -> void:
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	DisplayServer.window_set_size(Vector2i(1280, 720))
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_ALWAYS_ON_TOP, true)
	Engine.max_fps = 60
	_run.call_deferred()


func _mon(m: int) -> float:
	return Performance.get_monitor(m)


func _sample(seconds: float) -> Dictionary:
	var ms := PackedFloat32Array()
	var draws := 0
	var frags := 0
	var bodies := 0
	var gpu := 0.0
	var drawn0 := Engine.get_frames_drawn()
	var start := Time.get_ticks_usec()
	var last := start
	while Time.get_ticks_usec() - start < seconds * 1e6:
		await process_frame
		var now := Time.get_ticks_usec()
		ms.append((now - last) / 1000.0)
		last = now
		draws = maxi(draws, int(_mon(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)))
		frags = maxi(frags, scene.live_pieces(which))
		bodies = maxi(bodies, int(_mon(Performance.PHYSICS_3D_ACTIVE_OBJECTS)))
		gpu = maxf(gpu, RenderingServer.viewport_get_measured_render_time_gpu(root.get_viewport_rid()))
	return {"ms": Array(ms), "draws": draws, "frags": frags, "bodies": bodies, "gpu_ms": gpu,
		"undrawn": maxi(0, ms.size() - (Engine.get_frames_drawn() - drawn0))}


func _run() -> void:
	var a := OS.get_cmdline_user_args()
	which = VARIANTS.find(a[1])
	var reps := int(a[2])
	scene = load("res://experiments/frost_break/refined/compare_refined.tscn").instantiate()
	root.add_child(scene)
	scene.interactive = false
	scene.show = which
	scene.distance = 12.0
	RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), true)
	scene.reset_panes(1)
	await _sample(1.5)
	scene.break_all()
	var first: Dictionary = await _sample(WINDOW_S)
	results["first_break_worst_ms"] = first.ms.max()
	var rejected := 0
	for n in COUNTS:
		var all := {"ms": [], "idle_ms": [], "draws": 0, "idle_draws": 0, "frags": 0, "bodies": 0, "gpu_ms": 0.0}
		var good := 0
		var tries := 0
		while good < reps and tries < reps * 3:     # a rep with undrawn frames is thrown away and repeated
			tries += 1
			if DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_MINIMIZED:
				DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
			scene.clear_breaks()
			scene.reset_panes(n)
			await _sample(0.4)
			var idle: Dictionary = await _sample(0.4)
			scene.break_all()
			var s: Dictionary = await _sample(WINDOW_S)
			if s.undrawn > 2 or idle.undrawn > 2:
				rejected += 1
				await _sample(2.5)
				continue
			good += 1
			all.ms.append_array(s.ms)
			all.idle_ms.append_array(idle.ms)
			all.idle_draws = maxi(all.idle_draws, idle.draws)
			for k in ["draws", "frags", "bodies", "gpu_ms"]:
				all[k] = maxf(all[k], s[k])
			await _sample(2.5)
		all["good_reps"] = good
		results[str(n)] = all
	results["rejected_reps"] = rejected
	results["first_break_undrawn"] = first.undrawn
	var f := FileAccess.open(a[0], FileAccess.WRITE)
	f.store_string(JSON.stringify(results))
	f.close()
	f = null
	quit()
