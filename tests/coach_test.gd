extends SceneTree
## In-game lessons (Coach): the run freezes at the first glass, goes on when it is tapped, then sparks and lives;
## pods and power-ups when they turn up; each once; SKIP and HOW TO PLAY. Run: Godot --headless --path . -s tests/coach_test.gd
## (puts the player's settings back afterwards)
var failed := 0
var passed := 0
var main: Node


func _check(cond: bool, msg: String) -> void:
	if cond:
		passed += 1
	else:
		failed += 1
		print("  FAIL: ", msg)


func _initialize() -> void:
	_run.call_deferred()


func _tap(pos: Vector2) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = true
	e.position = pos
	main._unhandled_input(e)


func _step(seconds: float) -> void:
	for i in int(seconds / 0.05):
		main._process(0.05)


func _until_lesson(id: StringName, seconds := 30.0) -> bool:
	for i in int(seconds / 0.05):
		if main.coach.lesson == id:
			return true
		main.balls_left = maxi(main.balls_left, 5)
		main._process(0.05)
	return false


func _new_main(lessons: bool) -> void:
	main = load("res://main.tscn").instantiate()
	main.autostart = true
	main.fixed_seed = 4
	main.lessons_on = lessons
	main.lives_on = true   # so that the lives lesson is tested too
	root.add_child(main)
	main.set_process(false)


func _run() -> void:
	GameSettings.load_settings()
	var saved := GameSettings.lessons.duplicate()
	GameSettings.lessons.clear()

	_new_main(false)
	await process_frame
	_step(4.0)
	_check(main.coach.lesson == &"" and main.score > 10, "test runs get no lessons")
	main.queue_free()
	await process_frame

	_new_main(true)
	await process_frame
	_check(_until_lesson(&"glass"), "the first glass opens the first lesson")
	var c: Coach = main.coach
	var z: float = main.cam.position.z
	var balls: int = main.balls_left
	_step(1.0)
	_check(main.cam.position.z == z and c.visible, "the run stands still")
	await process_frame
	_step(0.05)
	_check(c.panel.size.y < 260.0 and not c.panel.get_rect().has_point(Vector2(c.marker().x, c.marker().y)), "the text box does not cover the glass")
	_tap(Vector2(4, 300))
	_check(c.lesson == &"glass" and main.balls_left == balls, "a tap beside the glass costs nothing")
	var glass := c.target
	var m := c.marker()
	_tap(Vector2(m.x + m.z * 0.8, m.y))
	_check(c.lesson == &"" and main.balls_left == balls - 1, "tapping the glass shoots")
	_step(0.9)
	_check(not main.field.obstacles.has(glass) and main.cam.position.z < z, "the glass breaks and the run goes on")

	_check(_until_lesson(&"sparks", 3.0), "then the sparks")
	_tap(Vector2(600, 300))
	_check(c.lesson == &"sparks", "a tap in the first moment is not taken for the lesson")
	_step(0.6)
	balls = main.balls_left
	_tap(Vector2(600, 300))
	_check(c.lesson == &"" and main.balls_left == balls, "any tap goes on and does not shoot")
	_check(_until_lesson(&"lives", 3.0), "then the lives")
	for id in Coach.LATER:   # the level's own pods must not start a lesson before the ones placed below
		GameSettings.learn(id)
	_step(0.6)
	_tap(Vector2(600, 300))
	_step(1.1)

	for pair in [[&"pod", &"seed_pod"], [&"rush", &"rush_crystal"], [&"slow", &"slow_crystal"]]:
		for id in Coach.LATER:   # one subject at a time
			if id != pair[0]:
				GameSettings.learn(id)
		GameSettings.lessons.erase(pair[0])
		for o in main.field.obstacles.duplicate():
			if o.z > main.cam.position.z - 40.0:
				main.field.remove(o)
		var o: Obstacle = main.field.spawn(pair[1], 0.5, main.cam.position.y, main.cam.position.z - 18.0)
		main.field.update(main.cam.position.z, main.t_total, 0.0)
		_check(o != null and _until_lesson(pair[0], 2.0) and c.target == o, "lesson: %s" % pair[0])
		_step(0.6)
		m = c.marker()
		_tap(Vector2(m.x, m.y))
		_step(1.1)
		_check(not main.field.obstacles.has(o), "%s: the shot hits" % pair[0])
	_check(main.powerups.slow_on(), "the crystal worked")

	GameSettings.lessons.erase(&"shield")
	main.shield.activate()
	_check(_until_lesson(&"shield", 2.0), "lesson: shield")
	var left: float = main.shield.time_left
	_step(0.6)
	_check(main.shield.time_left == left, "its timer waits for the lesson")
	_tap(Vector2(600, 300))
	_step(1.1)
	GameSettings.lessons.erase(&"streak")
	main.streak.streak = Config.STREAK_TIERS[0]
	_check(_until_lesson(&"streak", 2.0), "lesson: streak")
	_step(0.6)
	_tap(Vector2(600, 300))
	_step(3.0)
	_check(c.lesson == &"", "every lesson comes once")

	main.pause_game()
	main._on_menu_action(&"settings")
	main._on_menu_action(&"howto")
	_check(main.state == main.State.PLAYING and not paused and _until_lesson(&"glass"), "HOW TO PLAY from the pause gives the lessons in this run")
	c.skip_btn.pressed.emit()
	_step(5.0)
	_check(c.lesson == &"" and not c.visible, "SKIP LESSONS ends them all")
	var cf := ConfigFile.new()
	cf.load(GameSettings.PATH)
	_check(cf.get_value("help", "lessons", []).size() == Coach.INTRO.size() + Coach.LATER.size(), "and is remembered")
	main.queue_free()
	await process_frame

	GameSettings.lessons.assign(saved)
	GameSettings.save_settings()
	print("COACH %s: %d checks passed, %d failed" % ["PASS" if failed == 0 else "FAIL", passed, failed])
	quit(0 if failed == 0 else 1)
