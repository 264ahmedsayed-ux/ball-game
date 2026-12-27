extends SceneTree
## Settings: mute toggle and graphics High/Medium/Low are applied to the engine and the menu shows them.
## Run: Godot --headless --path . -s tests/settings_test.gd   (restores the player's saved settings afterwards)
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


func _labels(main: Node) -> Array:
	var out: Array = []
	for b in main.menus.buttons_box.get_children():
		out.append(b.text)
	return out


func _press(main: Node, act: StringName) -> void:
	main._on_menu_action(act)


func _run() -> void:
	GameSettings.load_settings()
	var saved_mute := GameSettings.muted
	var saved_q := GameSettings.quality
	GameSettings.muted = false
	GameSettings.quality = GameSettings.Quality.HIGH
	var main: Node = load("res://main.tscn").instantiate()
	main.fixed_seed = 2
	root.add_child(main)
	main.set_process(false)
	await process_frame
	var bus := AudioServer.get_bus_index(&"Master")
	_check(not AudioServer.is_bus_mute(bus) and main.environment.glow_enabled and is_equal_approx(main.get_viewport().scaling_3d_scale, 1.0), "high quality, sound on at the start")
	_check(main.light.shadow_enabled and main.world.deck_light.visible, "high: shadows and the deck film are on")
	_press(main, &"settings")
	_check(_labels(main) == ["SOUND: ON", "GRAPHICS: HIGH", "HOW TO PLAY", "LICENCES", "BACK"], "settings menu: %s" % [_labels(main)])
	_press(main, &"set_sound")
	_check(AudioServer.is_bus_mute(bus) and _labels(main)[0] == "SOUND: OFF", "mute silences the master bus")
	_press(main, &"set_sound")
	_check(not AudioServer.is_bus_mute(bus), "unmute")
	_press(main, &"set_gfx")
	_check(_labels(main)[1] == "GRAPHICS: MEDIUM" and not main.light.shadow_enabled and main.environment.glow_enabled and main.get_viewport().scaling_3d_scale < 1.0, "medium: no shadows, glow kept, lower resolution")
	_check(not main.world.deck_light.visible, "medium: the deck film is off with the shadows")
	_press(main, &"set_gfx")
	_check(_labels(main)[1] == "GRAPHICS: LOW" and not main.environment.glow_enabled and main.get_viewport().scaling_3d_scale < 0.85, "low: no glow, lowest resolution")
	_press(main, &"set_gfx")
	_check(_labels(main)[1] == "GRAPHICS: HIGH" and is_equal_approx(main.get_viewport().scaling_3d_scale, 1.0), "high again")
	_check(main.light.shadow_enabled and main.world.deck_light.visible, "high again: shadows are back")
	_press(main, &"settings_back")
	_check("PLAY" in _labels(main) and "SETTINGS" in _labels(main) and not ("SOUND LAB" in _labels(main)), "BACK returns to the main menu, no Sound Lab")
	main.queue_free()
	await process_frame
	GameSettings.muted = saved_mute
	GameSettings.quality = saved_q
	GameSettings.save_settings()
	AudioServer.set_bus_mute(bus, saved_mute)
	print("SETTINGS %s: %d checks passed, %d failed" % ["PASS" if failed == 0 else "FAIL", passed, failed])
	quit(0 if failed == 0 else 1)
