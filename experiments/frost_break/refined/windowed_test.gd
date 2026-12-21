extends SceneTree
## Real window: drives the comparison scene with key events and checks what happens.
##   godot --path . -s experiments/frost_break/refined/windowed_test.gd
var scene: Node
var passed := 0
var failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	passed += int(ok)
	failed += int(not ok)
	print(("PASS " if ok else "FAIL ") + what)


func _wait(seconds: float) -> void:
	var start := Time.get_ticks_msec()
	while Time.get_ticks_msec() - start < seconds * 1000.0:
		await process_frame


func _key(code: Key) -> void:
	var e := InputEventKey.new()
	e.keycode = code
	e.pressed = true
	Input.parse_input_event(e)
	await _wait(0.1)


func _run() -> void:
	scene = load("res://experiments/frost_break/refined/compare_refined.tscn").instantiate()
	root.add_child(scene)
	await _wait(1.5)
	_check(DisplayServer.get_name() != "headless", "running in a real window")
	_check(scene.panes.size() == 3, "three panes side by side")
	await _key(KEY_SPACE)
	await _wait(0.9)
	_check(scene.panes.all(func(p): return p.o.h_main < 0), "SPACE: three real projectiles break all three")
	_check(scene.previous.live_panes() == 1 and scene.refined.live_panes() == 1 and scene.main.fragments.total > 0, "each approach produced its own break")
	await _wait(2.6)
	_check(scene.refined.live_panes() == 0 and scene.previous.live_panes() == 0, "breaks expire")
	for i in 3:
		await _key([KEY_1, KEY_2, KEY_3][i])
		_check(scene.panes.size() == 1 and scene.panes[0].which == i, "key %d shows only %s" % [i + 1, "ABC"[i]])
	await _key(KEY_M)
	await _wait(0.3)
	_check(scene.refined.live_panes() == 8, "M: eight refined panes at once")
	await _key(KEY_D)
	_check(is_equal_approx(scene.distance, 18.0), "D: 18 m")
	await _key(KEY_S)
	_check(is_equal_approx(Engine.time_scale, 0.2), "S: slow motion")
	await _key(KEY_S)
	_check(is_equal_approx(Engine.time_scale, 1.0), "S again: normal speed")
	await _key(KEY_4)
	_check(scene.panes.size() == 3, "key 4: all three again")
	print("windowed test: %d passed, %d failed  FROST_WINDOWED %s" % [passed, failed, "PASS" if failed == 0 else "FAIL"])
	quit(1 if failed else 0)
