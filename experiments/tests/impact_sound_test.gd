extends SceneTree
## Real main.tscn, real projectiles. Run with --fixed-fps 60 so two runs are identical:
##   godot --headless --path . --fixed-fps 60 -s experiments/tests/impact_sound_test.gd
const Impact := preload("res://scripts/audio/impact_sound.gd")
var passed := 0
var failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	passed += int(ok)
	failed += int(not ok)
	print(("PASS " if ok else "FAIL ") + what)


func _play(on: bool) -> Dictionary:
	Impact.enabled = on
	var main: Node = load("res://main.tscn").instantiate()
	main.autostart = true
	main.fixed_seed = 4242
	root.add_child(main)
	main.set_process(false)     # stepped by hand with a fixed delta, so runs are repeatable
	await process_frame
	var node: Node = main.sfx.get_node_or_null("ImpactSound")
	var hits: Array = [0]
	var pairs := {}
	main.projectiles.obstacle_hit.connect(func(o, _v, _p):
		hits[0] += 1
		pairs["%d:%d" % [main.projectiles.last_hit_id, o.get_instance_id()]] = true)
	var trace := PackedStringArray()
	for frame in 1500:
		main.balls_left = 99
		if frame % 12 == 0:
			for o in main.field.obstacles:
				if o.z < main.cam.position.z - 6.0:
					main._fire(main.cam.unproject_position(Vector3(o.pos.x, o.pos.y, o.z)))
					break
		main._process(1.0 / 60.0)
		await process_frame
		var streams := PackedStringArray()
		for p in main.sfx.players:
			streams.append(p.stream.resource_path if p.stream != null else "-")
		trace.append("%d|%s|%s" % [main.sfx.player_idx, ",".join(streams), main.strategy.snapshot()])
	var out := {"node": node != null, "played": node.played if node != null else -1, "suppressed": node.suppressed if node != null else -1,
		"hits": hits[0], "pairs": pairs.size(), "trace": "\n".join(trace).sha256_text(), "lines": trace, "pool": main.sfx.players.size(),
		"stream": node.player.stream.resource_path if node != null else "", "db": node.player.volume_db, "pitch": node.player.pitch_scale}
	main.queue_free()
	await process_frame
	await process_frame
	return out


func _run() -> void:
	_check(Impact.enabled == false, "switch is OFF by default")
	Impact.read_args(PackedStringArray(["--impact-sound=on"]), false)
	_check(Impact.enabled == false, "release builds ignore the argument")
	Impact.read_args(PackedStringArray(["--impact-sound=on"]), true)
	_check(Impact.enabled, "debug argument turns it on")
	Impact.read_args(PackedStringArray(["--impact-sound=off"]), true)
	_check(not Impact.enabled, "debug argument turns it off")
	var off: Dictionary = await _play(false)
	var on: Dictionary = await _play(true)
	var again: Dictionary = await _play(false)
	for pair in [["off/off", off, again], ["off/on", off, on]]:
		var at := -1
		for i in pair[1].lines.size():
			if pair[1].lines[i] != pair[2].lines[i]:
				at = i
				break
		print(pair[0], " first differing frame ", at)
		if at >= 0:
			print("  ", pair[1].lines[at], "\n  ", pair[2].lines[at])
	_check(off.node and on.node, "the node is attached to the running game")
	_check(on.stream == "res://sounds/impact_spark.wav" and on.db == 0.0 and on.pitch == 1.0, "existing asset at the Sound Lab settings (0 dB, pitch 1)")
	_check(off.played == 0 and off.hits > 10, "OFF: %d real impacts, no sound" % off.hits)
	_check(on.played > 10 and on.played <= on.pairs, "ON: %d sounds for %d spark/obstacle impacts" % [on.played, on.pairs])
	_check(on.played + on.suppressed == on.hits, "every callback is either played once or suppressed")
	_check(off.trace == again.trace, "two OFF runs are identical (the comparison is meaningful)")
	_check(off.trace == on.trace and off.pool == 8, "shared sound pool and gameplay are frame-for-frame identical OFF vs ON")

	var n = Impact.new()
	root.add_child(n)
	var proj = Projectiles.new()     # only its signal is needed
	n.setup(load("res://sounds/impact_spark.wav"), proj)
	_check(n.on_impact(1, 10, 100) and not n.on_impact(1, 10, 100), "same pair twice in one frame: one sound")
	_check(not n.on_impact(1, 10, 101), "same pair in a later frame: still one sound")
	_check(n.on_impact(1, 11, 102) and not n.on_impact(2, 12, 102), "two impacts in one frame share one sound")
	proj.free()
	Impact.enabled = false
	print("impact sound tests: %d passed, %d failed  IMPACT_SOUND %s" % [passed, failed, "PASS" if failed == 0 else "FAIL"])
	quit(1 if failed else 0)
