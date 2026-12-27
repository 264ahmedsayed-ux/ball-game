extends SceneTree
## Endless mode in the real game: levels count up, the world keeps streaming with no finish gate, the
## palette changes per level, the campaign (endless = false) is untouched, and the music shuffle works.
## Run: Godot --headless --path . -s tests/endless_test.gd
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


func _hue(c: Color) -> float:
	return c.h


func _run() -> void:
	var L := Config.LEVEL_LENGTH
	var Z := EnvironmentArt.ZONE_LEN

	# --- palettes (static, no scene needed)
	EnvironmentArt.endless = false
	_check(EnvironmentArt.palette_at(-(L + 50.0)).name == EnvironmentArt.ZONES[3].name, "campaign: past 500 m stays in the last chamber")
	_check(EnvironmentArt.zone_index(-(L + 50.0)) == 3, "campaign: zone index clamps at 3")
	EnvironmentArt.endless = true
	_check(EnvironmentArt.zone_index(-(L + 10.0)) == 0, "endless: chamber 0 again after one level")
	_check(EnvironmentArt.zone_index(-(L + Z + 10.0)) == 1, "endless: then chamber 1")
	_check(EnvironmentArt.palette_at(-10.0).top == EnvironmentArt.ZONES[0].top, "endless: level 0 palette is the original")
	var p1 := EnvironmentArt.palette_at(-(L + 10.0))
	_check(p1.name == EnvironmentArt.ZONES[0].name, "endless: level 1 reuses the chamber names")
	_check(absf(fposmod(p1.accent.h - EnvironmentArt.ZONES[0].accent.h, 1.0) - LevelModel.hue_shift(1)) < 0.02, "endless: level 1 accent hue is rotated by the level shift")
	_check(p1.top != EnvironmentArt.palette_at(-10.0).top, "endless: level 1 looks different from level 0")
	var seam := EnvironmentArt.palette_at(-(L - 1.0))   # inside the blend into the next level
	_check(seam.has("top"), "endless: blending across a level boundary works")

	# --- the real game, endless
	var main: Node = load("res://main.tscn").instantiate()
	main.autostart = true
	main.fixed_seed = 7
	main.obstacles_harmless = false
	root.add_child(main)
	main.set_process(false)
	await process_frame
	_check(main.endless and main.level == 0, "main starts endless at level 0")
	var top_seen := 0.0
	var steps := 0
	while main.score < int(2.3 * L) and steps < 6000:
		main.balls_left = 30      # keep the run alive: this test is about levels, not survival
		main.shield.activate()    # and keep crashes from slowing the run down
		main._process(0.05)
		top_seen = maxf(top_seen, main.speed)
		steps += 1
	_check(main.score >= int(2.3 * L), "flew past 2 levels (%d m in %d steps)" % [main.score, steps])
	_check(main.state == main.State.PLAYING, "still playing after the campaign length (no win screen)")
	_check(main.level == 2, "level counter reached 2 (%d)" % main.level)
	_check(not main.world.finish_spawned and main.world.finish_gate == null, "no finish gate in endless mode")
	_check(main.world.next_obstacle_z < -L, "obstacle rows keep streaming past 500 m (%.0f)" % main.world.next_obstacle_z)
	_check(top_seen <= LevelModel.max_speed(2) + 0.01, "speed stays under the level cap (%.1f <= %.1f)" % [top_seen, LevelModel.max_speed(2)])
	_check(top_seen > LevelModel.max_speed(1), "speed keeps climbing in later levels (%.1f)" % top_seen)

	main.balls_left = 10
	main.score = int(3.1 * L)
	main._check_level_up()
	_check(main.level == 3 and main.balls_left == 10 + Config.LEVEL_UP_SPARKS, "level-up gives +%d sparks" % Config.LEVEL_UP_SPARKS)
	main._check_level_up()
	_check(main.balls_left == 10 + Config.LEVEL_UP_SPARKS, "the bonus is paid once per level")
	main.queue_free()
	await process_frame

	# --- the campaign is unchanged when endless is off
	var camp: Node = load("res://main.tscn").instantiate()
	camp.endless = false
	camp.autostart = true
	camp.fixed_seed = 7
	camp.obstacles_harmless = false
	root.add_child(camp)
	camp.set_process(false)
	await process_frame
	var n := 0
	while camp.state == camp.State.PLAYING and n < 6000:
		camp.balls_left = 30
		camp.shield.activate()
		camp._process(0.05)
		n += 1
	_check(camp.state == camp.State.OVER and camp.level == 0, "campaign still ends at the finish gate (%d steps)" % n)
	camp.queue_free()
	await process_frame
	EnvironmentArt.endless = false

	# --- music: every track loads, and the shuffle plays them all before repeating
	for file in Music.TRACKS:
		var path: String = "res://music/" + file
		var s: AudioStream = load(path) if ResourceLoader.exists(path) else null
		_check(s != null and s.get_length() >= Music.TRACKS[file][1] - 0.1, "%s loads and reaches its end point" % file)
	Music._bag.clear()
	Music._last = ""
	var m := Music.new()
	root.add_child(m)
	var order: Array[String] = []
	for i in Music.TRACKS.size() * 20:
		order.append(m._draw())
	var full := true
	var repeat := false
	for i in order.size():
		if i > 0 and order[i] == order[i - 1]:
			repeat = true
		if i % Music.TRACKS.size() == 0:
			var seen := {}
			for f in order.slice(i, i + Music.TRACKS.size()):
				seen[f] = true
			full = full and seen.size() == Music.TRACKS.size()
	_check(full, "each round of the shuffle plays all %d tracks" % Music.TRACKS.size())
	_check(not repeat, "no track plays twice in a row")
	_check(order.slice(0, 8) != order.slice(8, 16) or order.slice(8, 16) != order.slice(16, 24), "rounds are shuffled differently")
	m.start()
	var first := m.current
	_check(first != "" and m._players[m._front].playing, "music starts with a random track")
	m.start()
	_check(m.current == first, "starting again keeps the playing track")
	m._players[m._front].seek(Music.TRACKS[first][1] - 0.2)
	for i in 120:
		await process_frame
		if m.current != first:
			break
	_check(m.current != first and m._players[m._front].playing, "the end of a track leads into another one")
	m.stop()
	_check(m.current == "", "music stops")
	m.queue_free()

	print("ENDLESS %s: %d checks passed, %d failed" % ["PASS" if failed == 0 else "FAIL", passed, failed])
	quit(0 if failed == 0 else 1)
