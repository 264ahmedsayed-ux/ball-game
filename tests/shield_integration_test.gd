extends SceneTree
## Shield wired into the real game: crash with / without a shield, expiry, and grant from the combo.
## Run: Godot --headless --path . -s tests/shield_integration_test.gd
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


func _new_main() -> Node:
	var main: Node = load("res://main.tscn").instantiate()
	main.autostart = true
	main.fixed_seed = 21
	main.obstacles_harmless = false
	root.add_child(main)
	return main


## First crashable obstacle ahead; moves the camera just through it and runs the crash check.
func _crash(main: Node) -> bool:
	for o in main.field.obstacles:
		if o.def.category == ObstacleDef.Category.COLLECTIBLE or o.def.penalty <= 0:
			continue
		main.cam.position = Vector3(o.pos.x, o.pos.y, o.z - 0.05)
		main._check_camera_hits(o.z + 0.5)
		return true
	return false


func _run() -> void:
	var main: Node = _new_main()
	main.set_process(false)
	await process_frame
	for i in 5:
		main._process(1.0 / 60.0)
	main.balls_left = 30

	# 1. no shield: a crash costs ammo
	var before: int = main.balls_left
	_check(_crash(main), "found an obstacle to crash into")
	_check(main.balls_left < before, "no shield: crash costs ammo (%d -> %d)" % [before, main.balls_left])

	# 2. shield up: crash is free, shield is used up
	main.balls_left = 30
	main.shield.activate()
	var speed_mul_before: float = main.speed_mul
	_check(_crash(main), "found a second obstacle")
	_check(main.balls_left == 30, "shield: crash costs no ammo (%d)" % main.balls_left)
	_check(main.shield.hits_left == 0, "shield is consumed by the crash")
	_check(main.speed_mul >= speed_mul_before - 0.0001 or main.speed_mul > Config.CRASH_SLOW, "shield: no crash slowdown")

	# 3. the shield is gone: next crash costs ammo again
	_check(_crash(main), "found a third obstacle")
	_check(main.balls_left < 30, "after the shield is used, crashes cost ammo again (%d)" % main.balls_left)

	# 4. expiry through the real loop
	main.shield.activate()
	for i in int((Config.SHIELD_DURATION + 1.0) * 60.0):
		main.shield.tick(1.0 / 60.0)
	_check(main.shield.hits_left == 0, "shield expires after SHIELD_DURATION")

	# 5. grant from the combo: force the combo to the threshold, then score a kill
	var granted := false
	main.shield.hits_left = 0
	main.strategy.combo.steps = StrategyTuning.STEP_CAP
	for o in main.field.obstacles:
		if o.def.category != ObstacleDef.Category.COLLECTIBLE:
			main.t_total += 10.0
			main._score_destroyed(o, 999)
			granted = main.shield.hits_left > 0
			break
	_check(main.strategy.combo.multiplier() >= Config.SHIELD_COMBO_MULT, "combo reached the shield multiplier (x%d)" % main.strategy.combo.multiplier())
	_check(granted, "reaching combo x%d grants the shield" % Config.SHIELD_COMBO_MULT)

	main.queue_free()
	await process_frame
	print("SHIELD_INTEGRATION %s: %d checks passed, %d failed" % ["PASS" if failed == 0 else "FAIL", passed, failed])
	quit(0 if failed == 0 else 1)
