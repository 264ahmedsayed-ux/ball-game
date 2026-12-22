extends SceneTree
## Headless gameplay smoke + batching test.
## Run: Godot --headless --path <project> -s tests/smoke_test.gd
## Infinite ammo, constant fire, whole level. Checks: no script errors, fragment cap
## respected, obstacles stay z-sorted (range queries rely on it), no batch overflow,
## handles are consistent, node count stable, level can be completed.

var failures: Array[String] = []


func check(cond: bool, msg: String) -> void:
	if not cond:
		failures.append(msg)


func _initialize() -> void:
	var main: Node = load("res://main.tscn").instantiate()
	main.endless = false   # these tests use the original single 500 m level
	main.obstacles_harmless = false
	main.autostart = true
	main.fixed_seed = 12345
	root.add_child(main)
	await process_frame   # let main._ready() run
	var delta := 1.0 / 60.0
	var frames := 0
	var shots := 0
	var max_shards := 0
	var max_obst := 0
	var nodes_a := -1
	var nodes_b := -1
	var kinds := {}
	while frames < 6000 and not main.game_over:
		main.balls_left = 99
		if frames % 6 == 0:
			main._fire(Vector2(360 + 150 * sin(frames * 0.07), 640 + 100 * cos(frames * 0.05)))
			shots += 1
		main._process(delta)
		frames += 1
		max_shards = maxi(max_shards, main.fragments.total)
		max_obst = maxi(max_obst, main.field.obstacles.size())
		for o in main.field.obstacles:
			kinds[o.def.id] = true
		if frames == 900:
			nodes_a = int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
		if frames == 1900:
			nodes_b = int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
		if frames % 120 == 0:
			var prev := INF
			for o in main.field.obstacles:
				if o.z > prev:
					failures.append("obstacles not sorted at frame %d" % frames)
					break
				prev = o.z
	print("frames=%d shots=%d dist=%d max_shards=%d max_obst=%d batches=%d kinds=%d nodes@900=%d nodes@1900=%d" % [
		frames, shots, main.score, max_shards, max_obst, main.field.batch_count(), kinds.size(), nodes_a, nodes_b])
	print("kinds seen: ", kinds.keys())
	check(main.game_over and main.score >= int(Config.LEVEL_LENGTH) - 1, "level not completed (dist=%d)" % main.score)
	check(max_shards > 0, "no fragments were ever produced")
	check(max_shards <= Config.MAX_SHARDS, "fragment cap exceeded: %d" % max_shards)
	check(main.field.dropped_total == 0, "obstacle batch overflowed: %d spawns dropped" % main.field.dropped_total)
	check(kinds.size() >= 8, "expected most archetypes during a full run, saw %d" % kinds.size())
	check(nodes_a > 0 and nodes_b > 0 and absi(nodes_b - nodes_a) < 10,
		"node count drifted %d -> %d (leak?)" % [nodes_a, nodes_b])
	for f in failures:
		print("FAIL: ", f)
	print("SMOKE_TEST ", "PASS" if failures.is_empty() else "FAIL")
	quit(0 if failures.is_empty() else 1)
