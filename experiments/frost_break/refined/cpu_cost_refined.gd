extends SceneTree
## CPU time of one break and of the per-frame update, timed directly, plus GPU buffer memory per breaker.
##   godot --path . -s experiments/frost_break/refined/cpu_cost_refined.gd
const Previous := preload("res://experiments/frost_break/pane_break.gd")
const Refined := preload("res://experiments/frost_break/refined/pane_break.gd")


func _initialize() -> void:
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _run() -> void:
	var scene: Node = load("res://experiments/frost_break/refined/compare_refined.tscn").instantiate()
	scene.interactive = false
	root.add_child(scene)
	await _frames(30)
	for script in [Previous, Refined]:
		var before := Performance.get_monitor(Performance.RENDER_BUFFER_MEM_USED)
		var extra = script.new()
		root.add_child(extra)
		extra.setup()
		await _frames(10)
		print("MEM %s meshes: %.2f MB of GPU buffers, built in %.0f ms" % ["B" if script == Previous else "C",
			(Performance.get_monitor(Performance.RENDER_BUFFER_MEM_USED) - before) / 1048576.0, extra.build_ms])
	scene.set_process(false)
	scene.main.set_process(false)
	for which in 3:
		for n in [1, 4, 8, 16]:
			var call_us: Array = []
			var step_us: Array = []
			for rep in 10:
				scene.show = which
				scene.distance = 12.0
				scene.clear_breaks()
				scene.reset_panes(n)
				var t0 := Time.get_ticks_usec()
				scene.break_all()
				call_us.append(Time.get_ticks_usec() - t0)
				for f in 420:     # 2 s measured, then drain
					var t1 := Time.get_ticks_usec()
					scene.main.fragments.step(1.0 / 60.0)
					scene.previous.step(1.0 / 60.0, 0.0)
					scene.refined.step(1.0 / 60.0, 0.0)
					scene.main.fx.step(1.0 / 60.0)
					if f < 120:
						step_us.append(Time.get_ticks_usec() - t1)
			step_us.sort()
			var total := 0.0
			for v in step_us:
				total += v
			var calls := 0.0
			for v in call_us:
				calls += v
			print("CPU %s %d break %.2f update %.2f p99 %.2f" % [["A", "B", "C"][which], n, calls / call_us.size() / 1000.0,
				total / step_us.size() / 1000.0, step_us[int(step_us.size() * 0.99)] / 1000.0])
	quit()
