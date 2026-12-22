extends SceneTree
## Streak multi-ball in the real game: balls per tap follow the streak, a tap costs one spark, a volley
## that hits keeps the streak, a volley that misses (or a crash) breaks it.
## Run: Godot --headless --path . -s tests/streak_integration_test.gd
var failed := 0
var passed := 0


func _check(cond: bool, msg: String) -> void:
	if cond:
		passed += 1
		print("  ok: ", msg)
	else:
		failed += 1
		print("  FAIL: ", msg)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var main: Node = load("res://main.tscn").instantiate()
	main.autostart = true
	main.endless = false
	main.fixed_seed = 11
	main.obstacles_harmless = false
	root.add_child(main)
	main.set_process(false)
	await process_frame
	for i in 5:
		main._process(1.0 / 60.0)

	# one ball per tap at streak 0
	main.balls_left = 30
	main._fire(Vector2(400, 300))
	_check(main.projectiles.balls.size() == 1 and main.balls_left == 29, "streak 0: one ball, one spark spent")
	main.projectiles.balls.clear()
	main.projectiles.batch.count = 0
	main.projectiles.batch.multimesh.visible_instance_count = 0

	# at the first tier a tap flies 2 balls but still costs one spark
	main.streak.streak = Config.STREAK_TIERS[0]
	var before: int = main.projectiles.balls.size()
	main.balls_left = 30
	main._fire(Vector2(400, 300))
	_check(main.projectiles.balls.size() - before == 2, "first tier: two balls per tap")
	_check(main.balls_left == 29, "a multi-ball tap still costs one spark")
	var ids: Array = []
	for b in main.projectiles.balls:
		ids.append(b.id)
	_check(ids.size() == 2 and ids[0] != ids[1] and ids[0] >= 0, "every ball has its own spark id")
	var xs: Array = []
	for b in main.projectiles.balls:
		xs.append(b.vel.x)
	_check(absf(xs[0] - xs[1]) > 0.1, "the two balls fly on different lines")

	# a volley where one ball hits and one misses keeps the streak
	var s0: int = main.streak.streak
	main.strategy.accuracy.on_damage(ids[0])
	main._on_spark_finished(ids[0])
	main._on_spark_finished(ids[1])
	_check(main.streak.streak == s0 + 1, "a volley with one hit keeps and extends the streak (%d)" % main.streak.streak)

	# a volley where everything misses breaks it
	main.projectiles.balls.clear()
	main.balls_left = 30
	main._fire(Vector2(400, 300))
	var ids2: Array = []
	for b in main.projectiles.balls:
		ids2.append(b.id)
	for id in ids2:
		main._on_spark_finished(id)
	_check(main.streak.streak == 0, "a volley whose balls all miss resets the streak")

	# crash resets it
	main.streak.streak = Config.STREAK_TIERS[0]
	var crashed := false
	for o in main.field.obstacles:
		if o.def.category != ObstacleDef.Category.COLLECTIBLE and o.def.penalty > 0:
			main.cam.position = Vector3(o.pos.x, o.pos.y, o.z - 0.05)
			main._check_camera_hits(o.z + 0.5)
			crashed = true
			break
	_check(crashed and main.streak.streak == 0, "crashing into an obstacle resets the streak")

	main.queue_free()
	await process_frame
	print("STREAK_INTEGRATION %s: %d checks passed, %d failed" % ["PASS" if failed == 0 else "FAIL", passed, failed])
	quit(0 if failed == 0 else 1)
