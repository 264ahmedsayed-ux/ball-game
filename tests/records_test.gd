extends SceneTree
## Highest records: saved per mode, only ever raised, kept between launches, shown on the menus, and written only by
## real play (never by the test runs). Run: Godot --headless --path . -s tests/records_test.gd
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
	var real_path := Records.path
	Records.path = "user://records_test_scratch.cfg"
	Records.clear()
	_check(Records.best("endless") == {"distance": 0, "points": 0}, "no record at first")
	var r := Records.submit("endless", 420, 900)
	_check(r.new_distance and r.new_points and r.best == {"distance": 420, "points": 900}, "the first run sets both records")
	r = Records.submit("endless", 300, 1500)
	_check(not r.new_distance and r.new_points and Records.best("endless") == {"distance": 420, "points": 1500}, "records are raised separately and never lowered")
	r = Records.submit("endless", 100, 100)
	_check(not r.new_distance and not r.new_points and Records.best("endless").distance == 420, "a worse run changes nothing")
	Records.submit("campaign", 500, 300)
	_check(Records.best("campaign") == {"distance": 500, "points": 300} and Records.best("endless").distance == 420, "each mode keeps its own record")
	_check(Records.best("endless") == {"distance": 420, "points": 1500}, "the record is read back from the file (kept between launches)")

	# the real game: a finished run is saved and shown, a test run never writes
	var script: GDScript = load("res://main.gd")
	script.start_distance = 0.0
	var real: Node = load("res://main.tscn").instantiate()
	real.obstacles_harmless = true
	root.add_child(real)
	real.set_process(false)
	await process_frame
	_check(real.persist_run, "a normal launch records")
	real.menus.hide_menu()
	real.state = real.State.PLAYING
	for i in 30:
		real._process(0.05)
	real.strategy.points = 2000
	real.balls_left = 0
	real.lives.lives = 1
	real._process(0.05)   # out of sparks, last life: the run ends
	_check(real.state == real.State.OVER, "the run ended")
	var best := Records.best("endless")
	_check(int(best.points) == 2000 and int(best.distance) == 420, "points record 2000 saved, distance record 420 kept (%s)" % [best])
	var lines := ""
	for l in real.menus.info.text.split("\n"):
		lines += l + "|"
	_check(lines.contains("NEW RECORD"), "game over shows NEW RECORD (%s)" % lines)
	real.queue_free()
	await process_frame

	var test_run: Node = load("res://main.tscn").instantiate()
	test_run.autostart = true
	test_run.fixed_seed = 4
	root.add_child(test_run)
	test_run.set_process(false)
	await process_frame
	test_run.strategy.points = 99999
	test_run.balls_left = 0
	test_run.lives.lives = 1
	for i in 5:
		test_run._process(0.05)
	_check(Records.best("endless").points == 2000, "a test run (fixed seed) does not touch the records")
	test_run.queue_free()
	await process_frame

	# the main menu shows the best distance
	var menu_game: Node = load("res://main.tscn").instantiate()
	root.add_child(menu_game)
	menu_game.set_process(false)
	await process_frame
	_check(menu_game.menus.subtitle.text.contains("BEST") and menu_game.menus.subtitle.text.contains("420"), "main menu shows BEST 420 m (%s)" % menu_game.menus.subtitle.text.replace("\n", " / "))
	menu_game.queue_free()
	await process_frame

	Records.clear()
	Records.path = real_path
	print("RECORDS %s: %d checks passed, %d failed" % ["PASS" if failed == 0 else "FAIL", passed, failed])
	quit(0 if failed == 0 else 1)
