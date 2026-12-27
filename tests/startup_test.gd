extends SceneTree
## Startup intro, licences page and branding files. Run: Godot --headless --path . -s tests/startup_test.gd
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


func _run() -> void:
	var st := {"done": 0}
	var a := StartupIntro.new()
	a.finished.connect(func(): st.done += 1)
	root.add_child(a)
	a.set_process(false)
	var n := 0
	while st.done == 0 and n < 1000:
		a.advance(1.0 / 60.0)
		n += 1
	_check(st.done == 1 and absf(n / 60.0 - StartupIntro.LENGTH) < 0.05, "the intro ends by itself (%.2f s)" % (n / 60.0))
	await process_frame
	_check(not is_instance_valid(a), "and removes itself")

	var b := StartupIntro.new()
	root.add_child(b)
	b.set_process(false)
	b.advance(0.5)
	var e := InputEventScreenTouch.new()
	e.pressed = true
	b._input(e)
	_check(b.t >= StartupIntro.LENGTH - StartupIntro.FADE, "a tap skips to the fade")
	b.queue_free()

	StartupIntro.shown = false
	var g: Node = load("res://main.tscn").instantiate()
	g.fixed_seed = 3   # a test run, not real play
	root.add_child(g)
	await process_frame
	_check(not StartupIntro.shown, "no intro in test runs")
	var m: MenuLayer = g.menus
	g._on_menu_action(&"settings")
	g._on_menu_action(&"licences")
	_check(m.kind == &"licences" and m.legal.visible, "settings opens the licences page")
	var t := m.legal.text
	_check(t.contains("Permission is hereby granted") and t.contains("Juan Linietsky") and t.contains("FreeType") and t.contains("Kenney"), "it holds the engine's and libraries' notices")
	g._on_menu_action(&"settings")
	_check(m.kind == &"settings" and not m.legal.visible, "BACK returns to settings")
	g._on_menu_action(&"settings_back")
	_check(m.kind == &"main" and m.title.text == "GLASS RUSH", "and from there to the main menu")
	g.queue_free()
	await process_frame

	for k in ["application/config/icon", "application/boot_splash/image", "application/config/windows_native_icon"]:
		_check(FileAccess.file_exists(String(ProjectSettings.get_setting(k))), "%s exists" % k)
	print("STARTUP %s: %d checks passed, %d failed" % ["PASS" if failed == 0 else "FAIL", passed, failed])
	quit(0 if failed == 0 else 1)
