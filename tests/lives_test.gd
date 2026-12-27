extends SceneTree
## Lives: LivesModel rules, and in the real game running out of sparks costs a life (fresh sparks + short
## shield) until the last one ends the run. Run: Godot --headless --path . -s tests/lives_test.gd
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
	var m := LivesModel.new()
	_check(m.lives == Config.LIVES_START and not m.is_out(), "starts with %d lives" % Config.LIVES_START)
	_check(m.lose() and m.lives == Config.LIVES_START - 1, "losing a life keeps the run going while lives remain")
	m.add()
	_check(m.lives == Config.LIVES_START, "an extra life can be added")
	for i in Config.LIVES_START - 1:
		m.lose()
	_check(m.lives == 1 and not m.is_out(), "one life left")
	_check(not m.lose() and m.is_out() and m.lives == 0, "the last life ends the run")

	var main: Node = load("res://main.tscn").instantiate()
	main.autostart = true
	main.fixed_seed = 4
	main.lives_on = true   # switched off in the shipped game
	main.obstacles_harmless = true
	root.add_child(main)
	main.set_process(false)
	await process_frame
	for i in 5:
		main._process(0.05)
	var n: int = Config.LIVES_START
	for k in n - 1:
		main.balls_left = 0
		main._process(0.05)
		_check(main.state == main.State.PLAYING, "life %d lost: still playing" % (k + 1))
		_check(main.balls_left == Config.START_BALLS, "fresh sparks after losing a life")
		_check(main.shield.hits_left > 0, "short shield after losing a life")
		_check(main.lives.lives == n - 1 - k, "lives left: %d" % main.lives.lives)
	main.balls_left = 0
	main._process(0.05)
	_check(main.state == main.State.OVER and main.lives.lives == 0, "the last life ends the run")
	main.queue_free()
	await process_frame

	var off: Node = load("res://main.tscn").instantiate()
	off.autostart = true
	off.fixed_seed = 4
	root.add_child(off)
	off.set_process(false)
	await process_frame
	for i in 5:
		off._process(0.05)
	off.balls_left = 0
	off._process(0.05)
	_check(off.state == off.State.OVER, "lives are off by default: the first time you run dry ends the run")
	off.queue_free()
	await process_frame
	print("LIVES %s: %d checks passed, %d failed" % ["PASS" if failed == 0 else "FAIL", passed, failed])
	quit(0 if failed == 0 else 1)
