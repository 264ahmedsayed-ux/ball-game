extends SceneTree
## Warm-up started while the window draws nothing (minimized), then a cold first break once it is visible.
##   godot --disable-vsync --path . -s experiments/frost_break/refined/warm_hidden_test.gd
const PaneBreak := preload("res://experiments/frost_break/refined/pane_break.gd")


func _initialize() -> void:
	Engine.max_fps = 60
	_run.call_deferred()


func _worst(seconds: float, breaker = null, cam_z := 0.0) -> float:
	var worst := 0.0
	var start := Time.get_ticks_usec()
	var last := start
	while Time.get_ticks_usec() - start < seconds * 1e6:
		await process_frame
		var now := Time.get_ticks_usec()
		if breaker != null:
			breaker.step((now - last) / 1.0e6, cam_z)
		worst = maxf(worst, (now - last) / 1000.0)
		last = now
	return worst


func _run() -> void:
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	var shader: Shader = PaneBreak.SHADER
	var salt := float(Time.get_ticks_usec() % 100000 + randi() % 100000) * 1e-9
	shader.code = shader.code.replace("ALPHA = ", "ALPHA = %.10f + " % salt)
	var main: Node = load("res://main.tscn").instantiate()
	main.fixed_seed = 4242
	root.add_child(main)
	main.menus.hide_menu()
	var breaker = PaneBreak.new()
	root.add_child(breaker)
	breaker.setup()
	await _worst(1.5)
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_MINIMIZED)
	await _worst(0.5)
	breaker.warm_up(main.cam)
	await _worst(1.0)
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	await _worst(1.0)
	var drawn0 := Engine.get_frames_drawn()
	var c := Vector3(0, 0, main.cam.position.z - 10.0)
	breaker.spawn(c, c + Vector3(0.18, 0.12, 0.06), Color(0.45, 0.85, 1.0))
	var worst: float = await _worst(1.0, breaker, main.cam.position.z)
	print("HIDDEN_WARMUP first_break_worst_ms=%.1f drawn=%d" % [worst, Engine.get_frames_drawn() - drawn0])
	quit()
