extends SceneTree
## Max ammo mode: sparks never run out. Run: Godot --headless --path . -s tests/max_ammo_test.gd
var failed := 0
var passed := 0


func _check(cond: bool, msg: String) -> void:
	if cond:
		passed += 1
	else:
		failed += 1
		print("  FAIL: ", msg)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var main: Node = load("res://main.tscn").instantiate()
	main.autostart = true
	main.fixed_seed = 3
	main.obstacles_harmless = false
	main.max_ammo = true
	root.add_child(main)
	main.set_process(false)
	await process_frame
	for i in 5:
		main._process(0.05)
	_check(main.balls_left == Config.MAX_AMMO, "starts full (%d)" % main.balls_left)
	for i in 60:
		main._fire(Vector2(300 + i * 5, 280))
	_check(main.balls_left == Config.MAX_AMMO, "firing 60 taps costs nothing (%d)" % main.balls_left)
	main.balls_left = 0
	main._process(0.05)
	_check(main.balls_left == Config.MAX_AMMO and main.state == main.State.PLAYING, "an empty tank is refilled, no game over")
	main.max_ammo = false
	main.balls_left = 10
	main._fire(Vector2(400, 280))
	_check(main.balls_left == 9, "with the mode off a tap costs one spark again")
	main.queue_free()
	await process_frame
	print("MAX_AMMO %s: %d checks passed, %d failed" % ["PASS" if failed == 0 else "FAIL", passed, failed])
	quit(0 if failed == 0 else 1)
