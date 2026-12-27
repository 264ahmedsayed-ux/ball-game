extends SceneTree
## Extra obstacles on higher levels: they exist, unlock by level, replace the right originals deterministically,
## and really appear in the streamed game (rooms and random rows). Run: Godot --headless --path . -s tests/extras_test.gd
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


func _ids_in(main: Node) -> Dictionary:
	var d := {}
	for o in main.field.obstacles:
		d[o.def.id] = d.get(o.def.id, 0) + 1
	return d


func _run() -> void:
	_check(ObstacleDefs.extras().size() == 10 and ObstacleDefs.all().size() == 9, "10 extras, the original 9 untouched (%d / %d)" % [ObstacleDefs.extras().size(), ObstacleDefs.all().size()])
	_check(LevelModel.swap_archetype(&"ember_mine", 2, 0.65) == &"ember_mine" and LevelModel.swap_archetype(&"ember_mine", 3, 0.65) == &"drift_mine", "the chance to get an extra grows with every level")
	for d: ObstacleDef in ObstacleDefs.extras():
		_check(d.purpose != "" and LevelModel.EXTRAS.has(d.id) and StrategyTuning.role_of(d.id) != &"other" and StrategyTuning.points_of(d.id) > 0, "%s is fully described (role, points, purpose, unlock)" % d.id)
	# unlock by level
	_check(LevelModel.swap_archetype(&"resin_wall", 0, 0.0) == &"hive" and LevelModel.swap_archetype(&"resin_wall", 0, 0.9) == &"resin_wall", "level 1: hives but no windmill")
	_check(LevelModel.swap_archetype(&"resin_wall", 1, 0.0) == &"windmill" and LevelModel.swap_archetype(&"resin_wall", 1, 0.99) == &"resin_wall", "windmill from level 2, only sometimes")
	_check(LevelModel.swap_archetype(&"ember_mine", 1, 0.0) == &"ember_mine" and LevelModel.swap_archetype(&"ember_mine", 2, 0.0) == &"drift_mine", "drifting mine from level 3")
	_check(LevelModel.swap_archetype(&"slider_gate", 2, 0.0) == &"slider_gate" and LevelModel.swap_archetype(&"slider_gate", 3, 0.0) == &"shutter_gate", "shutter gate from level 4")
	_check(LevelModel.swap_archetype(&"obsidian_slab", 3, 0.0) == &"crusher" and LevelModel.swap_archetype(&"obsidian_slab", 4, 0.0) == &"pulse_core", "pulse core from level 5")
	_check(LevelModel.swap_archetype(&"brass_pendulum", 4, 0.0) == &"spring_bell" and LevelModel.swap_archetype(&"brass_pendulum", 5, 0.0) == &"heavy_pendulum", "heavy pendulum from level 6")
	_check(LevelModel.swap_archetype(&"frost_pane", 9, 0.5) == &"frost_pane" and LevelModel.swap_archetype(&"prism_spinner", 9, 0.0) == &"prism_spinner", "most panes stay panes, spinners are never replaced")
	_check(LevelModel.swap_archetype(&"resin_wall", 20, 0.1) == &"windmill" and LevelModel.swap_archetype(&"resin_wall", 20, 0.9) == &"hive", "extras of the same original share it on high levels")

	# the real game, rooms mode: fly to the end of level 6 with harmless obstacles and see what got built
	var main: Node = load("res://main.tscn").instantiate()
	main.autostart = true
	main.fixed_seed = 21
	main.obstacles_harmless = true
	root.add_child(main)
	main.set_process(false)
	await process_frame
	var seen := {}
	var steps := 0
	while main.score < int(9.0 * Config.LEVEL_LENGTH) and steps < 40000:
		main.balls_left = 10
		main._process(0.1)
		for k in _ids_in(main):
			seen[k] = true
		steps += 1
	# what the plans of levels 0..8 say should be built (same swap rule), and the game must have built exactly that
	var base_seed: int = main.world.rooms.base_seed
	var expected := {}
	for lv in 9:
		var placed: Array = RoomStreamer.plan_level(base_seed, lv).placed
		for i in placed.size():
			var u := float(posmod(hash(Vector3i(base_seed, lv, i)), 10007)) / 10007.0
			var id := LevelModel.swap_archetype(StringName(placed[i].archetype), lv, u)
			if LevelModel.EXTRAS.has(id):
				expected[id] = true
	_check(expected.size() >= 4, "the plans of 9 levels contain at least 4 kinds of extras (%s)" % [expected.keys()])
	for id in expected:
		_check(seen.has(id), "rooms: %s was planned and showed up (%d m)" % [id, main.score])
	for id in seen:
		_check(not LevelModel.EXTRAS.has(id) or expected.has(id), "rooms: %s only appears where the plan says" % id)
	_check(not seen.has(&"windmill") or main.score > Config.LEVEL_LENGTH, "sanity")
	main.queue_free()
	await process_frame

	# random rows (rooms off) also build them once the distance unlocks them (three seeds, just short of 2000 m minus the 110 m view distance,
	# where the pulse core unlocks)
	var seen_rows := {}
	for sd in [21, 22, 23]:
		var rows: Node = load("res://main.tscn").instantiate()
		rows.autostart = true
		rows.fixed_seed = sd
		rows.rooms = false
		rows.obstacles_harmless = true
		root.add_child(rows)
		rows.set_process(false)
		await process_frame
		steps = 0
		while rows.score < 1880 and steps < 40000:
			rows.balls_left = 10
			rows._process(0.1)
			for k in _ids_in(rows):
				seen_rows[k] = true
			steps += 1
		rows.queue_free()
		await process_frame
	_check(seen_rows.has(&"windmill") and seen_rows.has(&"drift_mine") and seen_rows.has(&"shutter_gate") and not seen_rows.has(&"pulse_core"), "rows: windmill, drift mine, shutters by level 4; core not yet (%s)" % [seen_rows.keys()])

	# a drifting mine / windmill really move and can be destroyed with the normal rules
	var t: Node = load("res://main.tscn").instantiate()
	t.autostart = true
	t.fixed_seed = 3
	root.add_child(t)
	t.set_process(false)
	await process_frame
	var w: Obstacle = t.field.spawn(&"windmill", 0.0, 0.0, -30.0)
	var m: Obstacle = t.field.spawn(&"drift_mine", 0.0, 0.0, -35.0)
	var r0 := w.rot
	var x0 := m.pos.x
	w.update(1.0, 0.016, 0.0)
	m.update(1.0, 0.016, 0.0)
	_check(w.rot != r0 and m.pos.x != x0, "windmill rotates and the drift mine slides")
	_check(not w.take_hit() and w.take_hit(), "windmill takes two hits")
	t.queue_free()
	await process_frame
	print("EXTRAS %s: %d checks passed, %d failed" % ["PASS" if failed == 0 else "FAIL", passed, failed])
	quit(0 if failed == 0 else 1)
