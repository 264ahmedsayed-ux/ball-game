extends SceneTree
## One process = one first break. "cold" gives the frost shader source a unique literal, so neither Godot's
## shader/pipeline cache nor the driver cache can already hold it.
##   godot --path . -s experiments/frost_break/refined/cold_start.gd -- <v1|v2> <warm|nowarm> <cold|cached>
const V1 := "res://experiments/frost_break/pane_break.gd"
const V2 := "res://experiments/frost_break/refined/pane_break.gd"


func _initialize() -> void:
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	DisplayServer.window_set_size(Vector2i(1280, 720))
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_ALWAYS_ON_TOP, true)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 60
	_run.call_deferred()


func _worst(seconds: float) -> float:
	var worst := 0.0
	var start := Time.get_ticks_usec()
	var last := start
	while Time.get_ticks_usec() - start < seconds * 1e6:
		await process_frame
		var now := Time.get_ticks_usec()
		worst = maxf(worst, (now - last) / 1000.0)
		last = now
	return worst


func _run() -> void:
	var a := OS.get_cmdline_user_args()
	var script: GDScript = load(V2 if a[0] == "v2" else V1)
	if a[2] == "cold":
		var shader: Shader = script.SHADER
		var salt := float(Time.get_ticks_usec() % 100000 + randi() % 100000) * 1e-9
		assert(shader.code.contains("ALPHA = "))
		shader.code = shader.code.replace("ALPHA = ", "ALPHA = %.10f + " % salt)
	var main: Node = load("res://main.tscn").instantiate()
	main.fixed_seed = 4242
	root.add_child(main)
	main.menus.hide_menu()
	main.hud.visible = false
	for o in main.field.obstacles.duplicate():
		main.field.remove(o)
	var breaker = script.new()
	root.add_child(breaker)
	breaker.setup()
	await _worst(1.5)     # game shaders settle; nothing of the frost break has been drawn
	var warm := 0.0
	if a[1] == "warm":
		breaker.warm_up(main.cam)
		warm = await _worst(0.6)
	var idle: float = await _worst(0.5)
	var c := Vector3(0, 0, main.cam.position.z - 10.0)
	breaker.spawn(c, c + Vector3(0.18, 0.12, 0.06), Color(0.45, 0.85, 1.0))
	var drawn0 := Engine.get_frames_drawn()
	var frames := 0
	var t0 := Time.get_ticks_usec()
	var last := t0
	var worst := 0.0
	while Time.get_ticks_usec() - t0 < 1.0e6:
		await process_frame
		var now := Time.get_ticks_usec()
		breaker.step((now - last) / 1.0e6, main.cam.position.z)
		worst = maxf(worst, (now - last) / 1000.0)
		last = now
		frames += 1
	var undrawn := maxi(0, frames - (Engine.get_frames_drawn() - drawn0))
	print("COLD %s %s %s warmup_worst_ms=%.1f idle_worst_ms=%.1f first_break_worst_ms=%.1f undrawn=%d" % [a[0], a[1], a[2], warm, idle, worst, undrawn])
	quit()
