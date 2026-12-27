extends SceneTree
## Pause, close, come back: a real (non-test) run saves its state when paused or closed, and the next launch
## returns to that pause with the same place, sparks, lives and points. Run: Godot --headless --path . -s tests/saved_game_test.gd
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


func _new_real_main() -> Node:
	var main: Node = load("res://main.tscn").instantiate()   # no fixed seed, no autostart = a real launch
	main.obstacles_harmless = true
	root.add_child(main)
	main.set_process(false)
	return main


func _run() -> void:
	var backup := SavedGame.load_game()
	SavedGame.clear()
	GameSettings.load_settings()

	var a := _new_real_main()
	await process_frame
	_check(a.state == a.State.MENU and a.persist_run, "no save: the main menu shows")
	a.menus.hide_menu()
	a.state = a.State.PLAYING
	for i in 40:
		a._process(0.05)
	a.balls_left = 17
	a.lives.lives = 2
	a.strategy.points = 450
	a.ad_continues = 1
	a.pause_game()
	var dist: float = -a.cam.position.z
	var seed_: int = a.run_seed
	_check(not SavedGame.load_game().is_empty(), "pausing saves the run")
	a.get_tree().paused = false
	a.queue_free()
	await process_frame
	await process_frame

	var b := _new_real_main()
	await process_frame
	_check(b.state == b.State.PAUSED and b.get_tree().paused, "next launch comes back paused")
	_check(is_equal_approx(-b.cam.position.z, dist) and b.run_seed == seed_, "same place and same seed (%.0f m)" % dist)
	_check(b.balls_left == 17 and b.lives.lives == 2 and b.strategy.points == 450, "same sparks, lives and points")
	_check(b.ad_continues == 1, "closing the game does not give the used ad back")
	var labels: Array = []
	for x in b.menus.buttons_box.get_children():
		labels.append(x.text)
	_check("RESUME" in labels and not labels.any(func(t): return String(t).begins_with("CONTINUE")), "pause menu with RESUME, no CONTINUE FROM")
	b.resume_game()
	_check(b.state == b.State.PLAYING and not b.get_tree().paused, "RESUME plays on")
	b._process(0.05)
	b._notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)   # closing while playing saves too
	_check(not SavedGame.load_game().is_empty(), "closing mid-run saves")
	b._on_menu_action(&"menu")   # MAIN MENU forgets the save (it reloads the scene, so free quickly)
	_check(SavedGame.load_game().is_empty(), "MAIN MENU clears the save")
	await process_frame
	b.get_tree().paused = false
	b.queue_free()
	await process_frame
	await process_frame

	# tests (fixed seed) never write a save
	var t: Node = load("res://main.tscn").instantiate()
	t.autostart = true
	t.fixed_seed = 3
	root.add_child(t)
	t.set_process(false)
	await process_frame
	for i in 10:
		t._process(0.05)
	t.pause_game()
	_check(SavedGame.load_game().is_empty(), "test runs do not save")
	t.get_tree().paused = false
	t.queue_free()
	await process_frame

	if not backup.is_empty():
		SavedGame.save(backup)
	print("SAVED_GAME %s: %d checks passed, %d failed" % ["PASS" if failed == 0 else "FAIL", passed, failed])
	quit(0 if failed == 0 else 1)
