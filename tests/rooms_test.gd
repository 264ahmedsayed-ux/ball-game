extends SceneTree
## Room levels (endless mode): per-level plans are deterministic, the real game streams exactly the planned
## obstacles at the planned places, the prefetch thread joins cleanly, and continuing from a checkpoint skips
## the rooms behind it.   Run: Godot --headless --path . -s tests/rooms_test.gd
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


func _new_main(seed_: int) -> Node:
	var main: Node = load("res://main.tscn").instantiate()
	main.autostart = true
	main.fixed_seed = seed_
	main.obstacles_harmless = true
	root.add_child(main)
	main.set_process(false)
	return main


func _run() -> void:
	var L := Config.LEVEL_LENGTH
	# --- planning is pure
	var a := RoomStreamer.plan_level(1234, 0)
	var b := RoomStreamer.plan_level(1234, 0)
	var c := RoomStreamer.plan_level(1234, 1)
	_check(a.ok and b.ok and c.ok, "levels 0 and 1 can be planned")
	_check(a.layout_hash == b.layout_hash, "same seed and level -> the same rooms")
	_check(a.layout_hash != c.layout_hash, "the next level has different rooms")
	var sorted := true
	for i in range(1, a.placed.size()):
		if float(a.placed[i].z) < float(a.placed[i - 1].z):
			sorted = false
	_check(sorted and a.placed.size() > 40, "plan is sorted by distance (%d obstacles in %d rooms)" % [a.placed.size(), a.ids.size()])

	# --- the real game streams the plan
	var main := _new_main(9)
	await process_frame
	_check(main.world.rooms != null, "endless mode uses the room streamer")
	var rs: RoomStreamer = main.world.rooms
	var base_seed := rs.base_seed
	var plan0 := RoomStreamer.plan_level(base_seed, 0)
	for i in 5:
		main._process(0.05)
	var first: Dictionary = plan0.placed[0]
	var found := false
	for o in main.field.obstacles:
		if o.def.id == StringName(first.archetype) and absf(o.z + float(first.z)) < 0.01 and absf(o.pos.x - float(first.x)) < 0.01:
			found = true
	_check(found, "the first room's first obstacle is where the plan says (%s at %.1f m)" % [first.archetype, float(first.z)])
	var steps := 0
	while main.score < int(2.3 * L) and steps < 6000:
		main.balls_left = 30
		main._process(0.05)
		steps += 1
	_check(main.level == 2 and main.state == main.State.PLAYING, "flew through two level changes with rooms (%d m)" % main.score)
	_check(rs.spawned >= plan0.placed.size(), "every obstacle of level 0 was streamed (%d >= %d)" % [rs.spawned, plan0.placed.size()])
	var plan1 := RoomStreamer.plan_level(base_seed, 1)
	_check(rs.spawned >= plan0.placed.size() + plan1.placed.size(), "level 1 rooms were streamed too (%d spawned)" % rs.spawned)
	_check(main.world.next_obstacle_z < -2.0 * L, "row positions kept advancing")
	main.queue_free()
	await process_frame
	await process_frame

	# --- continuing from a checkpoint skips the rooms behind it
	var script: GDScript = load("res://main.gd")
	script.start_distance = 1.5 * L
	var cont := _new_main(9)
	await process_frame
	for i in 10:
		cont._process(0.05)
	var behind := 0
	for o in cont.field.obstacles:
		if o.z > cont.cam.position.z + 6.0:
			behind += 1
	_check(behind == 0 and cont.field.obstacles.size() > 5, "continue: rooms stream from %d m, nothing behind (%d obstacles)" % [int(1.5 * L), cont.field.obstacles.size()])
	_check(cont.level == 1, "continue: level follows the checkpoint")
	cont.queue_free()
	await process_frame
	script.start_distance = 0.0

	# --- rooms off: the random rows still work in endless mode
	var rows: Node = load("res://main.tscn").instantiate()
	rows.autostart = true
	rows.fixed_seed = 9
	rows.rooms = false   # must be set before the node enters the tree
	root.add_child(rows)
	rows.set_process(false)
	await process_frame
	for i in 5:
		rows._process(0.05)
	_check(rows.world.rooms == null and rows.field.obstacles.size() > 5, "rooms = false keeps the random-row generator (%d obstacles)" % rows.field.obstacles.size())
	rows.queue_free()
	await process_frame

	print("ROOMS %s: %d checks passed, %d failed" % ["PASS" if failed == 0 else "FAIL", passed, failed])
	quit(0 if failed == 0 else 1)
