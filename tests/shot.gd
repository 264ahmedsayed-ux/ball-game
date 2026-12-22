extends SceneTree
## Quick visual iteration tool (windowed, real renderer).
## Godot --path <project> -s tests/shot.gd -- <out_dir> <scenario> [<scenario> ...]
## Scenarios: obsidian, haz, mats, play, play2, env, spark, break_<style>
var out_dir := "."
var main: Node
var scenarios: Array[String] = []
const DT := 1.0 / 60.0
var live := false
var proj_live := false
var t := 0.0


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	out_dir = args[0]
	for i in range(1, args.size()):
		scenarios.append(args[i])
	DisplayServer.window_set_size(Vector2i(1280, 720))
	main = load("res://main.tscn").instantiate()
	main.autostart = true
	main.fixed_seed = 7
	root.add_child(main)
	_run.call_deferred()


func _process(_d: float) -> bool:
	if live:
		t += DT
		main.field.update(main.cam.position.z, t, DT)
		main.fragments.step(DT)
		if "fx" in main and main.fx != null:
			main.fx.step(DT)
		if proj_live:
			main.projectiles.step(DT, main.cam)
	return false


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _cap(name: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out_dir.path_join(name + ".png"))
	print("saved ", name)


func _clear() -> void:
	for o in main.field.obstacles.duplicate():
		main.field.remove(o)


func _sp(id: StringName, x: float, y: float, z: float, ph := 0.0, tint := 0) -> Obstacle:
	return main.field.spawn(id, x, y, z, ph, tint)


func _hit(o: Obstacle, lx: float, ly: float) -> void:
	# a real ball hit at slab-local fraction (lx, ly)
	var wp := Vector3(o.pos.x + lx * o.def.half.x * 2.0, o.pos.y + ly * o.def.half.y * 2.0, o.z)
	main.field.hit(o, wp)


func _run() -> void:
	await _frames(3)
	main.set_process(false)
	main.menus.hide_menu()
	for z in range(-5, -90, -5):
		main.world.rings.spawn(float(z))
	live = true
	await _frames(4)
	for sc in scenarios:
		await call("_sc_" + sc)
	quit(0)


func _sc_obsidian() -> void:
	_clear()
	for k in 3:
		var o := _sp(&"obsidian_slab", (k - 1) * 4.6, 0.0, -13.0)
		if k >= 1:
			_hit(o, 0.12, -0.08)
		if k >= 2:
			_hit(o, -0.22, 0.15)
	await _frames(20)
	await _cap("obsidian_states")
	_clear()
	var o2 := _sp(&"obsidian_slab", 0.0, 0.0, -7.0)
	_hit(o2, 0.1, 0.1)
	_hit(o2, -0.2, -0.1)
	await _frames(30)
	await _cap("obsidian_close")


func _sc_haz() -> void:
	_clear()
	_sp(&"ember_mine", 0.0, 0.0, -13.0)
	_sp(&"brass_pendulum", 0.0, Config.TUNNEL_H / 2.0 - 0.1, -8.0)
	await _frames(40)
	await _cap("haz_a")
	_clear()
	var b := _sp(&"brass_pendulum", 0.0, Config.TUNNEL_H / 2.0 - 0.1, -6.0)
	_hit(b, 0.1, 0.0)
	await _frames(30)
	await _cap("brass_close")


func _sc_mats() -> void:
	_clear()
	_sp(&"frost_pane", -5.0, 0.0, -9.0, 0.0, 0)
	_sp(&"frost_pane", -2.2, 0.0, -9.0, 0.0, 1)
	_sp(&"resin_wall", 2.5, 0.0, -9.0)
	var o := _sp(&"obsidian_slab", 0.0, 0.0, -16.0)
	_hit(o, 0.1, 0.1)
	_sp(&"brass_pendulum", -4.0, Config.TUNNEL_H / 2.0 - 0.1, -12.0)
	await _frames(30)
	await _cap("mats")


func _sc_env() -> void:
	_clear()
	await _frames(10)
	await _cap("env")


func _sc_soundlab() -> void:
	main.menus.show_menu(&"main")
	await _frames(5)
	await _cap("menu_main")
	main.menus.show_menu(&"settings")
	await _frames(5)
	await _cap("settings")
	main.menus.hide_menu()


func _sc_close() -> void:
	# close-up destruction of each material, a few frames after the break
	main.hud.flash("")
	main.hud.msg_timer = 0.0
	for id in [&"brass_pendulum", &"frost_pane", &"resin_wall", &"obsidian_slab"]:
		_clear()
		var o := _sp(id, 0.0, 0.3 if id != &"brass_pendulum" else 1.0, -6.0)
		await _frames(3)
		var hit := Vector3(o.pos.x, o.pos.y, o.z)
		main.fragments.shatter(o, Vector3(0, 0, -25), hit)
		main.field.remove(o)
		for k in [4, 10, 22]:
			await _frames(k if k == 4 else (6 if k == 10 else 12))
			await _cap("close_%s_%d" % [id, k])


func _sc_mine() -> void:
	_clear()
	_sp(&"ember_mine", -2.2, 0.3, -7.0)
	_sp(&"ember_mine", 2.0, -0.4, -12.0)
	await _frames(30)
	await _cap("mine_a")
	_clear()
	_sp(&"ember_mine", 0.0, 0.0, -4.0)
	await _frames(40)
	await _cap("mine_close")


func _sc_details() -> void:
	# For each chamber, frame real streamed scenery (orb formation, ribbon, island, spire, arch, lantern)
	var zs := [-20.0, -170.0, -295.0, -420.0]
	var kinds := ["orb", "ribbon", "island", "spire", "arch", "hang"]
	for i in zs.size():
		main.cam.position = Vector3(0, 0.5, zs[i])
		main.cam.rotation = Vector3.ZERO
		main.world.update(zs[i], 0.1, 0.0)
		_clear()
		await _frames(4)
		var art = main.world.env_art
		for kind in kinds:
			var best := Vector3.INF
			var bd := 1e9
			var b: InstanceBatch = art.batches[kind]
			for h in b._slot_of.size():
				if b._slot_of[h] < 0:
					continue
				var o: Vector3 = b.get_xform(h).origin
				var d: float = zs[i] - o.z   # metres ahead of the camera
				if kind == "orb" or kind == "ribbon":
					if d < 14.0 or d > 45.0 or absf(o.x) > 45.0:
						continue
				elif d < 22.0 or d > 70.0:
					continue
				var score := absf(d - 30.0)
				if score < bd:
					bd = score
					best = o
			if best == Vector3.INF:
				print("no ", kind, " in view at chamber ", i + 1)
				continue
			main.cam.look_at(best, Vector3.UP)
			await _frames(6)
			await _cap("detail_z%d_%s" % [i + 1, kind])
			main.cam.rotation = Vector3.ZERO
	main.cam.position = Vector3(0, 0, 0)


func _sc_zones() -> void:
	# one frame per chamber: the camera is moved down the level and the world streams around it
	var zs := [-20.0, -170.0, -295.0, -420.0]
	for i in zs.size():
		main.cam.position.z = zs[i]
		main.world.update(zs[i], 0.1, 0.0)
		_clear()   # the level rows that streamed in are replaced by a hand-placed set
		for k in 4:
			var xx: float = [-3.5, 2.5, -1.0, 3.5][k]
			var id: StringName = [&"frost_pane", &"obsidian_slab", &"resin_wall", &"frost_pane"][(i + k) % 4]
			_sp(id, xx, 0.0 if k != 3 else 1.0, zs[i] - 14.0 - k * 9.0)
		main.hud.announce(String(EnvironmentArt.ZONES[i].name).to_upper())   # what main.gd shows on entering the chamber
		await _frames(30)
		await _cap("zone%d" % (i + 1))
	main.cam.position.z = 0.0


func _sc_spark() -> void:
	_clear()
	_sp(&"frost_pane", 1.5, 0.3, -22.0, 0.0, 0)
	_sp(&"obsidian_slab", -3.5, 0.0, -30.0)
	main.balls_left = 99
	proj_live = true
	await _frames(2)
	main._fire(main.cam.unproject_position(Vector3(1.5, 0.3, -22.0)))
	await _frames(2)
	await _cap("spark_a_launch")
	await _frames(5)
	await _cap("spark_b_flight")
	await _frames(8)
	await _cap("spark_c_hit")
	await _frames(10)
	await _cap("spark_d_after")
	main._fire(main.cam.unproject_position(Vector3(-3.5, 0.0, -30.0)))
	main._fire(main.cam.unproject_position(Vector3(-1.0, 0.8, -30.0)))
	await _frames(6)
	await _cap("spark_e_two")
	proj_live = false


func _sc_nolight() -> void:
	_clear()
	_sp(&"frost_pane", 1.5, 0.3, -22.0, 0.0, 0)
	main.balls_left = 99
	proj_live = true
	main.projectiles.spark.light.shadow_enabled = false
	await _frames(2)
	main._fire(main.cam.unproject_position(Vector3(1.5, 0.3, -22.0)))
	await _frames(15)
	main.projectiles.spark.light.visible = false
	main.projectiles.spark.light.light_energy = 0.0
	main.projectiles.spark.set_process(false)
	await _cap("nolight_hit")
	proj_live = false


func _break_case(id: StringName, tag: String, shots: int, y := 0.0, x := 0.0, z := -13.0) -> void:
	_clear()
	main.fragments.total = main.fragments.total   # no-op, keeps linter quiet
	for b in main.fragments.batches:
		b.count = 0
	main.fragments.total = 0
	main.fx.clear()
	var o := _sp(id, x, y, z)
	main.balls_left = 99
	proj_live = true
	await _frames(2)
	for k in shots:
		main._fire(main.cam.unproject_position(Vector3(o.pos.x, o.pos.y, o.z)))
		var guard := 0
		while o.hp == o.max_hp - k and guard < 60:
			await _frames(1)
			guard += 1
		await _frames(4)
	await _frames(5)
	await _cap("break_%s_a" % tag)
	await _frames(14)
	await _cap("break_%s_b" % tag)
	proj_live = false


func _sc_breaks() -> void:
	await _break_case(&"frost_pane", "frost", 1)
	await _break_case(&"resin_wall", "resin", 1)
	await _break_case(&"obsidian_slab", "obsidian", 3)
	await _break_case(&"brass_pendulum", "brass", 2, Config.TUNNEL_H / 2.0 - 0.1)
	await _break_case(&"ember_mine", "ember", 1)
