extends SceneTree
## Windowed LANDSCAPE (1280x720) gallery: places each obstacle archetype in front of a frozen camera and
## saves screenshots (look, damage states, warnings, motion, per-material breaking).
## Run (NOT headless): Godot --path <project> -s tests/obstacle_gallery.gd -- <output_dir>

var out_dir := "."
var main: Node
var frame := 0
var t := 0.0
var live := false      # animate obstacles/fragments each frame once the gallery runs
var started := false
const DT := 1.0 / 60.0


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out_dir = args[0]
	DisplayServer.window_set_size(Vector2i(1280, 720))
	main = load("res://main.tscn").instantiate()
	main.autostart = true   # no menu in front of the gallery
	main.fixed_seed = 7
	root.add_child(main)


func _process(_delta: float) -> bool:
	frame += 1
	if frame == 3 and not started:
		started = true
		_run()
	if live:
		t += DT
		main.field.update(0.0, t, DT)
		main.fragments.step(DT)
	return false


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _capture(name: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out_dir.path_join(name + ".png"))
	print("saved ", name)


func _clear() -> void:
	for o in main.field.obstacles.duplicate():
		main.field.remove(o)


func _sp(id: StringName, x: float, y: float, z: float, ph := 0.0, tint := 0) -> Obstacle:
	return main.field.spawn(id, x, y, z, ph, tint)


func _run() -> void:
	main.set_process(false)   # freeze the game; this script drives animation instead
	main.menus.hide_menu()
	await _frames(2)
	await _capture("g00_gameplay_empty_hud")
	for z in range(-5, -70, -5):
		main.world.rings.spawn(float(z))
	live = true
	await _frames(5)

	# 1. mandatory glass + resin
	_sp(&"frost_pane", -4.0, 0.0, -8.0, 0.0, 0)
	_sp(&"frost_pane", 0.0, 0.0, -8.0, 0.0, 1)
	_sp(&"frost_pane", 4.0, 0.0, -8.0, 0.0, 2)
	_sp(&"resin_wall", 0.0, 0.0, -16.0)
	await _frames(20)
	await _capture("g01_frost_resin")
	_clear()

	# 2. obsidian damage states (hp 3 / 2 / 1)
	for k in 3:
		var o := _sp(&"obsidian_slab", (k - 1) * 4.6, 0.0, -17.0)
		o.hp = 3 - k
		main.field.refresh(o)
	await _frames(20)
	await _capture("g02_obsidian_states")
	_clear()

	# 3. optional rewards + pod
	_sp(&"prism_spinner", -4.0, 0.0, -9.0)
	_sp(&"pulse_bloom", 4.0, 1.2, -9.0)
	_sp(&"pulse_bloom", 4.6, -1.2, -12.0, 1.5)
	_sp(&"seed_pod", 0.0, 0.0, -7.0)
	_sp(&"seed_pod", -1.8, 1.0, -11.0)
	await _frames(30)
	await _capture("g03_optional_a")
	await _frames(25)
	await _capture("g03_optional_b")
	_clear()

	# 4. hazards with warnings
	_sp(&"ember_mine", 0.0, 0.0, -13.0)
	_sp(&"brass_pendulum", 0.0, Config.TUNNEL_H / 2.0 - 0.1, -8.0)
	await _frames(40)
	await _capture("g04_hazards_a")
	await _frames(35)
	await _capture("g04_hazards_b")
	_clear()

	# 5. slider gate at two moments
	_sp(&"slider_gate", 0.0, 0.0, -10.0)
	await _frames(10)
	await _capture("g05_slider_a")
	await _frames(40)
	await _capture("g05_slider_b")
	_clear()

	# 6. per-material breaking (each frame set is 12 frames after the break)
	var cases := [[&"resin_wall", "resin"], [&"obsidian_slab", "obsidian"], [&"brass_pendulum", "brass"],
		[&"ember_mine", "ember"], [&"prism_spinner", "prism"], [&"pulse_bloom", "bloom"], [&"frost_pane", "frost"]]
	for c in cases:
		var y := 0.0
		if c[0] == &"brass_pendulum":
			y = Config.TUNNEL_H / 2.0 - 0.1
		var o := _sp(c[0], 0.0, y, -10.0)
		await _frames(3)
		main.fragments.shatter(o, Vector3(0, 0, -30), Vector3(o.pos.x, o.pos.y, o.z))
		main.field.remove(o)
		await _frames(12)
		await _capture("g06_break_" + c[1])
		await _frames(120)
	print("GALLERY DONE")
	quit(0)
