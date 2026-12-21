extends SceneTree
## CPU time of the per-frame update and of one break, A vs B, timed directly (independent of vsync),
## plus the GPU buffer memory the B meshes add.   godot --path . -s experiments/tests/cpu_cost.gd
const PaneBreak := preload("res://experiments/frost_break/pane_break.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var scene: Node = load("res://experiments/frost_break/compare.tscn").instantiate()
	scene.interactive = false
	root.add_child(scene)
	for i in 30:
		await process_frame
	var mem0 := Performance.get_monitor(Performance.RENDER_BUFFER_MEM_USED)
	var extra := PaneBreak.new()
	root.add_child(extra)
	extra.setup()
	for i in 10:
		await process_frame
	print("B meshes: %.2f MB of GPU buffers, built in %.0f ms" % [(Performance.get_monitor(Performance.RENDER_BUFFER_MEM_USED) - mem0) / 1048576.0, extra.build_ms])
	scene.set_process(false)
	scene.main.set_process(false)
	for use_new in [false, true]:
		for n in [1, 4, 8, 16]:
			var call_us: Array = []
			var step_us: Array = []
			for rep in 10:
				scene.mode = 1 if use_new else 0
				scene.distance = 12.0
				scene.breaker.clear()
				scene.reset_panes(n)
				var t0 := Time.get_ticks_usec()
				scene.break_all()
				call_us.append(Time.get_ticks_usec() - t0)
				for f in 120:     # two seconds of game time
					var t1 := Time.get_ticks_usec()
					scene.main.fragments.step(1.0 / 60.0)
					scene.breaker.step(1.0 / 60.0, 0.0)
					scene.main.fx.step(1.0 / 60.0)
					step_us.append(Time.get_ticks_usec() - t1)
				for f in 300:     # drain
					scene.main.fragments.step(1.0 / 60.0)
					scene.breaker.step(1.0 / 60.0, 0.0)
					scene.main.fx.step(1.0 / 60.0)
			step_us.sort()
			var sum := 0.0
			for v in step_us:
				sum += v
			var c := 0.0
			for v in call_us:
				c += v
			print("%s panes %2d: break call avg %.2f ms | update per frame avg %.2f ms  p99 %.2f ms" % [
				"B" if use_new else "A", n, c / call_us.size() / 1000.0, sum / step_us.size() / 1000.0, step_us[int(step_us.size() * 0.99)] / 1000.0])
	quit()
