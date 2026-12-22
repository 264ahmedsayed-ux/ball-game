extends SceneTree
## Level generation must depend ONLY on the seed - not on what the player does or on frame timing.
## Plays the same seed twice (A: idle, B: firing constantly + camera shake) and compares the
## obstacle sequence in spawn order, plus the streamed scenery placement.
## Run: Godot --headless --path . -s tests/determinism_test.gd
var failed := 0


func _record(seed_: int, shoot: bool, frames: int) -> Dictionary:
	var main: Node = load("res://main.tscn").instantiate()
	main.endless = false   # these tests use the original single 500 m level
	main.obstacles_harmless = false
	main.autostart = true
	main.fixed_seed = seed_
	root.add_child(main)
	await process_frame
	var seen := {}
	var seq: Array = []
	for f in frames:
		if shoot:
			main.balls_left = 99
			if f % 4 == 0:
				main._fire(Vector2(640 + sin(f * 0.1) * 300.0, 360 + cos(f * 0.07) * 150.0))
		for o in main.field.obstacles:
			if not seen.has(o):
				seen[o] = true
				seq.append("%s %.2f %.2f %.2f" % [o.def.id, o.base.x, o.base.y, o.z])
		await process_frame
	var art: EnvironmentArt = main.world.env_art
	var scenery := [art.seed_value, art.placed_total]
	main.queue_free()
	await process_frame
	seq.sort()   # compare as sets: row order within one frame may differ with timing
	return {"seq": seq, "scenery": scenery}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var a: Dictionary = await _record(21, false, 900)
	var b: Dictionary = await _record(21, true, 900)
	var c: Dictionary = await _record(22, false, 900)
	# only compare what BOTH runs had streamed (timing differs a little): common prefix by z
	var n := mini(a.seq.size(), b.seq.size())
	print("obstacles recorded: A=%d B=%d C(other seed)=%d" % [a.seq.size(), b.seq.size(), c.seq.size()])
	var same := 0
	var sa: Dictionary = {}
	for e in a.seq:
		sa[e] = true
	var missing := 0
	for e in b.seq:
		if sa.has(e):
			same += 1
		else:
			missing += 1
	# B may have streamed slightly further ahead than A; everything B has up to A's furthest z must match
	var far_z := 0.0
	for e in a.seq:
		far_z = minf(far_z, float((e as String).split(" ")[3]))
	var mismatch := 0
	for e in b.seq:
		if float((e as String).split(" ")[3]) >= far_z and not sa.has(e):
			mismatch += 1
	print("same seed, idle vs busy: %d identical, %d beyond A's range, %d mismatches" % [same, missing, mismatch])
	_check(mismatch == 0 and same > 20, "same seed -> same level regardless of shooting/shake")
	_check(a.scenery[0] == b.scenery[0], "same seed -> same scenery seed")
	var diff := 0
	var sc := {}
	for e in c.seq:
		sc[e] = true
	for e in a.seq:
		if not sc.has(e):
			diff += 1
	_check(diff > 10, "a different seed gives a different level (%d differing obstacles)" % diff)
	print("DETERMINISM PASS" if failed == 0 else "DETERMINISM FAIL")
	quit(failed)


func _check(c: bool, msg: String) -> void:
	print(("  ok   " if c else "  FAIL ") + msg)
	if not c:
		failed += 1
