extends SceneTree
## RUSH and SLOW TIME power-up crystals: shoot one and it runs for 10 s (unlimited sparks / everything at 60% speed),
## then ends. They show up in the level and are not menu modes. Run: Godot --headless --path . -s tests/powerup_test.gd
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


func _new_main(seed_: int, rooms := true) -> Node:
	var main: Node = load("res://main.tscn").instantiate()
	main.autostart = true
	main.fixed_seed = seed_
	main.obstacles_harmless = true
	main.rooms = rooms
	root.add_child(main)
	main.set_process(false)
	return main


func _shoot_crystal(main: Node, id: StringName) -> void:
	var o: Obstacle = main.field.spawn(id, 0.0, 0.0, main.cam.position.z - 20.0)
	main._on_ball_hit_obstacle(o, Vector3.ZERO, Vector3(0, 0, o.z))


func _run() -> void:
	# --- model
	var m := PowerupModel.new()
	_check(not m.rush_on() and not m.slow_on(), "nothing active at the start")
	m.activate(PowerupModel.RUSH)
	_check(m.rush_on() and not m.slow_on() and m.rush_left == Config.POWERUP_DURATION, "RUSH lasts %.0f s" % Config.POWERUP_DURATION)
	m.tick(Config.POWERUP_DURATION - 0.1)
	_check(m.rush_on(), "still on just before the end")
	m.tick(0.2)
	_check(not m.rush_on() and m.rush_left == 0.0, "RUSH ends by itself")
	m.activate(PowerupModel.SLOW)
	m.tick(6.0)
	m.activate(PowerupModel.SLOW)
	_check(m.slow_left == Config.POWERUP_DURATION, "picking SLOW TIME again restarts its timer")

	# --- data
	_check(ObstacleDefs.powerups().size() == 2 and ObstacleDefs.all().size() == 9 and ObstacleDefs.extras().size() == 10, "two crystals, the original 9 and the 10 extras are separate sets")
	_check(LevelModel.swap_powerup(&"seed_pod", 0.0) == &"rush_crystal" and LevelModel.swap_powerup(&"seed_pod", Config.POWERUP_CHANCE + 0.001) == &"slow_crystal" and LevelModel.swap_powerup(&"seed_pod", 0.5) == &"seed_pod" and LevelModel.swap_powerup(&"frost_pane", 0.0) == &"frost_pane", "only some seed pods turn into crystals")

	# --- not a menu mode
	var menu_game: Node = load("res://main.tscn").instantiate()
	menu_game.fixed_seed = 5
	root.add_child(menu_game)
	menu_game.set_process(false)
	await process_frame
	var labels: Array = []
	for b in menu_game.menus.buttons_box.get_children():
		labels.append(b.text)
	_check(labels.slice(0, 2) == ["PLAY", "SETTINGS"] and not labels.has("RUSH MODE") and not labels.has("SLOW TIME"), "main menu has no Rush / Slow Time buttons (%s)" % [labels])
	menu_game.queue_free()
	await process_frame

	# --- RUSH in the game
	var main := _new_main(5)
	await process_frame
	for i in 5:
		main._process(1.0 / 60.0)
	main.balls_left = 10
	main._fire(Vector2(500, 300))
	_check(main.balls_left == 9, "without RUSH a tap costs a spark")
	_shoot_crystal(main, &"rush_crystal")
	_check(main.powerups.rush_on(), "shooting the amber crystal starts RUSH")
	for i in 15:
		main._fire(Vector2(400 + i * 8, 300))
	_check(main.balls_left == 9, "RUSH: 15 taps cost nothing (%d sparks)" % main.balls_left)
	main._process(1.0 / 60.0)
	_check(main.hud.rush_ind.active and not main.hud.slow_ind.active, "the HUD shows RUSH counting down")
	main.powerups.rush_left = 0.0
	main._fire(Vector2(500, 300))
	_check(main.balls_left == 8, "after RUSH ends taps cost sparks again")
	main.queue_free()
	await process_frame

	# --- SLOW TIME in the game
	var dist := []
	for slow_on in [false, true]:
		var g := _new_main(5)
		await process_frame
		if slow_on:
			_shoot_crystal(g, &"slow_crystal")
			_check(g.powerups.slow_on(), "shooting the blue crystal starts SLOW TIME")
		for i in 120:
			g.balls_left = 10
			g._process(1.0 / 60.0)
		dist.append(-g.cam.position.z)
		if slow_on:
			_check(g.hud.slow_ind.active and g._slow_music, "the HUD and the music follow SLOW TIME")
			g.powerups.slow_left = 0.0
			g._process(1.0 / 60.0)
			_check(not g.hud.slow_ind.active and not g._slow_music, "everything returns to normal when it ends")
		g.queue_free()
		await process_frame
	var ratio: float = dist[1] / dist[0]
	_check(ratio > 0.5 and ratio < 0.72, "in 2 s the tunnel passes at %.0f%% of normal speed" % (ratio * 100.0))

	# --- the crystals really show up in the endless levels (rooms and random rows)
	for rooms in [true, false]:
		var g := _new_main(8, rooms)
		await process_frame
		var seen := {}
		var steps := 0
		while g.score < int(3.2 * Config.LEVEL_LENGTH) and steps < 20000:
			g.balls_left = 10
			g._process(0.1)
			for o in g.field.obstacles:
				if o.def.powerup != &"":
					seen[o.def.powerup] = true
			steps += 1
		_check(seen.has(&"rush") and seen.has(&"slow"), "%s: both crystals appear within 3 levels (%s)" % ["rooms" if rooms else "rows", seen.keys()])
		g.queue_free()
		await process_frame
	print("POWERUP %s: %d checks passed, %d failed" % ["PASS" if failed == 0 else "FAIL", passed, failed])
	quit(0 if failed == 0 else 1)
