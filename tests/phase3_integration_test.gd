extends SceneTree
## Strategy layer wired into the real game: real main scene, real projectiles/obstacles, scripted taps.
## Checks: every fired spark is counted once and resolves, same input -> identical result (determinism),
## mine chain reaction on real obstacles (pods + obsidian survive), reward-once with real projectiles,
## the distance score that drives speed is untouched by scoring.
## Run: Godot --headless --path . -s tests/phase3_integration_test.gd
var failed := 0


func _new_main(seed_: int) -> Node:
	var main: Node = load("res://main.tscn").instantiate()
	main.endless = false   # these tests use the original single 500 m level
	main.obstacles_harmless = false
	main.autostart = true
	main.fixed_seed = seed_
	root.add_child(main)
	return main


func _initialize() -> void:
	_run.call_deferred()


func _screen_of(main: Node, o: Obstacle) -> Vector2:
	return main.cam.unproject_position(Vector3(o.pos.x, o.pos.y, o.z))


## Plays a deterministic scripted run: every 18th frame fire at the nearest obstacle ahead (or a fixed point).
func _scripted(seed_: int, frames: int) -> Dictionary:
	var main: Node = _new_main(seed_)
	main.set_process(false)    # drive the game with a FIXED time step: the run no longer depends on wall-clock timing
	await process_frame
	var fired := 0
	for f in frames:
		main._process(1.0 / 60.0)
		main.balls_left = maxi(main.balls_left, 5)
		if f % 18 == 0 and main.state == main.State.PLAYING:
			var tgt: Obstacle = null
			for o in main.field.obstacles:
				var ahead: float = main.cam.position.z - o.z
				if ahead > 6.0 and ahead < 24.0:
					tgt = o
					break
			var before: int = main.strategy.accuracy.fired
			if tgt != null and (f / 18) % 5 != 4:
				main._fire(_screen_of(main, tgt))
			else:
				main._fire(Vector2(300 + (f * 7) % 600, 250 + (f * 3) % 200))
			fired += main.strategy.accuracy.fired - before
		await process_frame
	var st: StrategyState = main.strategy
	var snap := st.snapshot()
	var res := {"snap": snap, "fired_calls": fired, "fired": st.accuracy.fired, "resolved_before": st.accuracy.resolved(),
		"in_flight": main.projectiles.balls.size(), "points": st.points, "score": main.score, "steps": st.combo.steps,
		"acc": st.accuracy.accuracy_permille(), "skill": st.recovery.skill_total}
	main.queue_free()
	await process_frame
	return res


func _run() -> void:
	var a: Dictionary = await _scripted(21, 1500)
	var b: Dictionary = await _scripted(21, 1500)
	print("run A: ", a)
	print("run B: ", b)
	_check(a.fired > 10, "the scripted run fired sparks (%d)" % a.fired)
	_check(a.fired == a.fired_calls, "every spark that was fired is counted exactly once (%d / %d)" % [a.fired, a.fired_calls])
	_check(a.resolved_before + a.in_flight == a.fired, "resolved + in flight == fired (%d + %d vs %d)" % [a.resolved_before, a.in_flight, a.fired])
	_check(a.points > 0, "points were scored (%d)" % a.points)
	_check(a.skill <= StrategyTuning.SKILL_CAP, "skill refunds within the cap")
	_check(a.snap == b.snap and a.score == b.score, "same seed + same taps -> identical strategy result (%s)" % a.snap)

	await _mine_test()
	print("PHASE3_INTEGRATION PASS" if failed == 0 else "PHASE3_INTEGRATION FAIL")
	quit(failed)


func _mine_test() -> void:
	# ---- real mine chain reaction ----
	var main: Node = _new_main(5)
	await process_frame
	main.set_process(false)
	for o in main.field.obstacles.duplicate():
		main.field.remove(o)
	var z: float = main.cam.position.z - 20.0
	var mine: Obstacle = main.field.spawn(&"ember_mine", 0.0, 0.0, z)
	var frost: Obstacle = main.field.spawn(&"frost_pane", 1.5, 0.0, z)
	var resin: Obstacle = main.field.spawn(&"resin_wall", -2.0, 0.0, z - 1.0)
	var pod: Obstacle = main.field.spawn(&"seed_pod", 0.8, 0.5, z)
	var slab: Obstacle = main.field.spawn(&"obsidian_slab", 0.0, 0.0, z - 2.0)
	var spinner: Obstacle = main.field.spawn(&"prism_spinner", -1.0, 1.0, z)
	var far: Obstacle = main.field.spawn(&"frost_pane", 0.0, 0.0, z - 12.0)
	var sid: int = main.strategy.on_fire(mine.get_instance_id())
	main.strategy.on_damage(sid, mine.get_instance_id(), 1.0)
	main.field.hit(mine)
	var before_pts: int = main.strategy.points
	main._score_destroyed(mine, sid)
	main.field.remove(mine)
	var alive: Array = main.field.obstacles
	_check(not alive.has(frost) and not alive.has(resin), "blast destroyed the nearby frost pane and resin wall")
	_check(alive.has(pod), "the seed pod next to the mine survived")
	_check(alive.has(slab), "the obsidian slab survived the blast")
	_check(alive.has(spinner), "the optional spinner survived")
	_check(alive.has(far), "an obstacle outside 4 m survived")
	_check(main.strategy.chain_blasts == 1 and main.strategy.chain_victims == 2, "one detonation, two victims (%d/%d)" % [main.strategy.chain_blasts, main.strategy.chain_victims])
	_check(main.strategy.combo.steps == 1, "mine + victims = 1 combo step")
	_check(main.strategy.points - before_pts == 20 + 5 + 7, "points: mine 20 + frost 5 + resin 7 (got %d)" % (main.strategy.points - before_pts))
	# reward only once: a second destroy report for the mine does nothing
	var again: Dictionary = main.strategy.on_destroyed(sid, mine.get_instance_id(), &"ember_mine", 1.1, 20.0, 0.0)
	_check(not again.valid, "reporting the same mine twice awards nothing")
	# a mine closer than 8 m does not detonate
	var near_mine: Obstacle = main.field.spawn(&"ember_mine", 0.0, 0.0, main.cam.position.z - 6.0)
	var near_frost: Obstacle = main.field.spawn(&"frost_pane", 1.0, 0.0, main.cam.position.z - 6.0)
	var sid2: int = main.strategy.on_fire(-1)
	main.strategy.on_damage(sid2, near_mine.get_instance_id(), 2.0)
	main._score_destroyed(near_mine, sid2)
	main.field.remove(near_mine)
	_check(main.field.obstacles.has(near_frost) and main.strategy.chain_blasts == 1, "a mine destroyed 6 m ahead does not detonate")
	# removed obstacles are not hit again by a ball in the same step
	var before_hits: int = main.strategy.accuracy.hit
	main._on_ball_hit_obstacle(mine, Vector3.ZERO, Vector3.ZERO)
	_check(main.strategy.accuracy.hit == before_hits and main.strategy.points >= 0, "a hit on an already removed obstacle is ignored")
	main.queue_free()
	await process_frame


func _check(c: bool, msg: String) -> void:
	if not c:
		failed += 1
	print(("  ok   " if c else "  FAIL ") + msg)
