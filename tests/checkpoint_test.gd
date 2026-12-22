extends SceneTree
## Checkpoints in the real game: saved at every chamber start, CONTINUE restarts there with fresh sparks and
## the world streaming from that distance, the game-over menu offers the button only when one exists.
## Run: Godot --headless --path . -s tests/checkpoint_test.gd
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
	var script: GDScript = load("res://main.gd")
	script.start_distance = 0.0
	var C := Config.CHECKPOINT_STEP

	# --- saving checkpoints
	var main := _new_main(5)
	await process_frame
	_check(main.checkpoint == 0.0, "no checkpoint at the start")
	var steps := 0
	while main.score < int(C) + 20 and steps < 4000:
		main.balls_left = 30
		main._process(0.05)
		steps += 1
	_check(main.checkpoint == C, "first checkpoint saved after %d m (%.0f)" % [int(C), main.checkpoint])
	while main.score < int(2.0 * C) + 20 and steps < 8000:
		main.balls_left = 30
		main._process(0.05)
		steps += 1
	_check(main.checkpoint == 2.0 * C, "second checkpoint saved (%.0f)" % main.checkpoint)

	# --- the game-over menu has no CONTINUE button any more
	main.menus.show_menu(&"over", [])
	var labels: Array = []
	for b in main.menus.buttons_box.get_children():
		labels.append(b.text)
	_check(labels == ["TRY AGAIN", "MAIN MENU"], "game over offers only TRY AGAIN / MAIN MENU (%s)" % [labels])
	var saved: float = main.checkpoint
	main.queue_free()
	await process_frame

	# --- continuing
	script.start_distance = saved
	var cont := _new_main(5)
	await process_frame
	_check(is_equal_approx(cont.cam.position.z, -saved), "camera starts at the checkpoint (%.0f m)" % saved)
	_check(cont.score == int(saved) and cont.level == LevelModel.level_of(saved), "score and level follow the checkpoint")
	_check(cont.balls_left == Config.START_BALLS, "fresh sparks after continuing")
	for i in 40:
		cont._process(0.05)
	var ahead := 0
	var behind := 0
	for o in cont.field.obstacles:
		if o.z < cont.cam.position.z:
			ahead += 1
		else:
			behind += 1
	_check(ahead > 5, "obstacles stream ahead of the checkpoint (%d)" % ahead)
	_check(cont.world.next_ring_z < -saved and cont.world.env_art.next_seg_z < -saved, "rings and scenery stream from the checkpoint")
	_check(cont.state == cont.State.PLAYING and cont.checkpoint == saved, "playing, checkpoint kept")
	cont.queue_free()
	await process_frame
	script.start_distance = 0.0

	var fresh := _new_main(5)
	await process_frame
	_check(is_equal_approx(fresh.cam.position.z, 0.0), "a normal start is still at 0 m")
	fresh.queue_free()
	await process_frame

	print("CHECKPOINT %s: %d checks passed, %d failed" % ["PASS" if failed == 0 else "FAIL", passed, failed])
	quit(0 if failed == 0 else 1)
