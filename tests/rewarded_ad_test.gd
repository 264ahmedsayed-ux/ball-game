extends SceneTree
## Ads at game over. Reward ad: offered whenever one is loaded, goes on with the same run. Full-screen ad: after every
## finished game, before TRY AGAIN / MAIN MENU take effect.
## Uses a fake ad. Run: Godot --headless --path . -s tests/rewarded_ad_test.gd
var failed := 0
var passed := 0


class FakeAds extends RewardedAds:
	var loaded := true
	var shown := 0
	var break_loaded := false
	var breaks := 0

	func is_ready() -> bool:
		return loaded

	func show_ad() -> void:
		shown += 1

	func break_ad_ready() -> bool:
		return break_loaded

	func show_break_ad() -> void:
		breaks += 1

	func set_loaded(on: bool) -> void:
		loaded = on
		ready_changed.emit()


func _check(cond: bool, msg: String) -> void:
	if cond:
		passed += 1
	else:
		failed += 1
		print("  FAIL: ", msg)


func _initialize() -> void:
	_run.call_deferred()


func _new_main(ads: RewardedAds) -> Node:
	var main: Node = load("res://main.tscn").instantiate()
	main.autostart = true
	main.fixed_seed = 4
	main.obstacles_harmless = true
	main.ads = ads
	root.add_child(main)
	main.set_process(false)
	return main


func _run_dry(main: Node) -> void:
	main.balls_left = 0
	main._process(0.05)


func _offered(main: Node) -> bool:
	return main.menus.buttons_box.get_children().any(func(b): return b.text.begins_with("WATCH AD"))


func _run() -> void:
	var ads := FakeAds.new()
	var main := _new_main(ads)
	await process_frame
	for i in 5:
		main._process(0.05)
	_run_dry(main)
	_check(main.game_over and _offered(main), "out of sparks ends the run at once: the ad is offered")

	ads.set_loaded(false)
	_check(not _offered(main), "no loaded ad: no button")
	ads.set_loaded(true)
	_check(_offered(main), "the button appears when an ad finishes loading")

	main._on_menu_action(&"watch_ad")
	main._on_menu_action(&"watch_ad")
	main._on_menu_action(&"restart")
	_check(ads.shown == 1 and main.game_over, "taps are ignored while the ad is open")
	ads.finished.emit(false)
	_check(main.game_over and main.balls_left == 0 and _offered(main), "closing the ad early gives nothing")

	var z: float = main.cam.position.z
	var points: int = main.strategy.points
	main._on_menu_action(&"watch_ad")
	ads.finished.emit(true)
	ads.finished.emit(true)
	_check(main.state == main.State.PLAYING and not main.menus.is_open(), "watching it plays on")
	_check(main.balls_left == Config.START_BALLS and main.shield.hits_left > 0, "fresh sparks and a short shield")
	_check(main.cam.position.z == z and main.strategy.points == points, "same place and points")
	main._process(0.05)
	_check(main.state == main.State.PLAYING and main.cam.position.z < z, "the run moves on")

	_run_dry(main)
	_check(main.game_over and _offered(main), "the ad is offered again at the next game over")
	main._on_menu_action(&"watch_ad")
	ads.finished.emit(true)
	_check(ads.shown == 3 and main.state == main.State.PLAYING and main.balls_left == Config.START_BALLS, "and goes on again")
	_run_dry(main)
	_check(main.game_over and not _offered(main), "after %d ads there is only TRY AGAIN" % Config.MAX_AD_CONTINUES)
	main._on_menu_action(&"watch_ad")
	_check(ads.shown == 3 and main.game_over, "and a third one cannot be opened")
	main.state = main.State.PLAYING
	main.menus.hide_menu()

	ads.break_loaded = true
	main.pause_game()
	paused = false
	_check(ads.breaks == 0, "no full-screen ad during a run")
	main.state = main.State.PLAYING
	_run_dry(main)
	main._on_menu_action(&"restart")
	main._on_menu_action(&"menu")
	_check(ads.breaks == 1 and main._after_ad == &"restart", "TRY AGAIN after a game shows one full-screen ad first")
	main._after_ad = &""   # (a scene reload is not possible in this test)
	main._ad_open = false
	main._on_menu_action(&"menu")
	_check(ads.breaks == 2 and main._after_ad == &"menu", "MAIN MENU too")
	main.queue_free()
	await process_frame

	var plain := _new_main(null)
	await process_frame
	plain.lives.lives = 1
	_run_dry(plain)
	_check(plain.game_over and not _offered(plain), "without the AdMob plugin there is no ad button")
	plain.queue_free()
	await process_frame
	_check(RewardedAds.unit_id() == RewardedAds.TEST_UNIT, "debug builds use Google's test ad")
	print("REWARDED_AD %s: %d checks passed, %d failed" % ["PASS" if failed == 0 else "FAIL", passed, failed])
	quit(0 if failed == 0 else 1)
