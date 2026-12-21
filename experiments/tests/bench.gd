extends SceneTree
## Windowed A/B benchmark, vsync off. Both sides break the SAME panes in the SAME frame.
##   godot --path . -s experiments/tests/bench.gd -- <out.json> <old|new> <reps>
const COUNTS := [1, 4, 8, 16]
const WINDOW_S := 2.2
var scene: Node
var out := ""
var use_new := false
var reps := 6
var results := {}


func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	out = a[0]
	use_new = a[1] == "new"
	reps = int(a[2])
	DisplayServer.window_set_size(Vector2i(1280, 720))
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	_run.call_deferred()


func _mon(m: int) -> float:
	return Performance.get_monitor(m)


## Frames for `seconds` of wall time.
func _sample(seconds: float) -> Dictionary:
	var ms := PackedFloat32Array()
	var draws := 0
	var frags := 0
	var bodies := 0
	var gpu := 0.0
	var start := Time.get_ticks_usec()
	var last := start
	while Time.get_ticks_usec() - start < seconds * 1e6:
		await process_frame
		var now := Time.get_ticks_usec()
		ms.append((now - last) / 1000.0)
		last = now
		draws = maxi(draws, int(_mon(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)))
		frags = maxi(frags, scene.breaker.live_pieces() if use_new else scene.main.fragments.total)
		bodies = maxi(bodies, int(_mon(Performance.PHYSICS_3D_ACTIVE_OBJECTS)))
		gpu = maxf(gpu, RenderingServer.viewport_get_measured_render_time_gpu(root.get_viewport_rid()))
	return {"ms": Array(ms), "draws": draws, "frags": frags, "bodies": bodies, "gpu_ms": gpu}


func _run() -> void:
	scene = load("res://experiments/frost_break/compare.tscn").instantiate()
	root.add_child(scene)
	scene.interactive = false
	scene.mode = 1 if use_new else 0
	scene.distance = 12.0
	RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), true)
	scene.reset_panes(1)
	await _sample(1.5)
	# the very first break of the process (shader / pipeline warm-up), reported separately
	scene.break_all()
	var first: Dictionary = await _sample(WINDOW_S)
	results["first_break_worst_ms"] = first.ms.max()
	for n in COUNTS:
		var all := {"ms": [], "idle_ms": [], "draws": 0, "idle_draws": 0, "frags": 0, "bodies": 0, "gpu_ms": 0.0, "call_ms": []}
		for r in reps:
			scene.breaker.clear()
			scene.reset_panes(n)
			await _sample(0.4)
			var idle: Dictionary = await _sample(0.4)
			var t0 := Time.get_ticks_usec()
			scene.break_all()
			all.call_ms.append((Time.get_ticks_usec() - t0) / 1000.0)
			var s: Dictionary = await _sample(WINDOW_S)
			all.ms.append_array(s.ms)
			all.idle_ms.append_array(idle.ms)
			all.idle_draws = maxi(all.idle_draws, idle.draws)
			for k in ["draws", "frags", "bodies", "gpu_ms"]:
				all[k] = maxf(all[k], s[k])
			await _sample(2.5)     # everything from this break has expired
		results[str(n)] = all
	results["static_mb"] = _mon(Performance.MEMORY_STATIC) / 1048576.0
	results["video_mb"] = _mon(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0
	results["buffer_mb"] = _mon(Performance.RENDER_BUFFER_MEM_USED) / 1048576.0
	results["mesh_build_ms"] = scene.breaker.build_ms
	results["recycled"] = scene.breaker.recycled
	results["evictable_cap"] = Config.MAX_SHARDS
	results["adapter"] = RenderingServer.get_video_adapter_name()
	var f := FileAccess.open(out, FileAccess.WRITE)
	f.store_string(JSON.stringify(results))
	f.close()
	f = null
	quit()
