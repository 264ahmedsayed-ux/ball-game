extends SceneTree
## Windowed draw-call probe for the current (batched) architecture.
## Plays ~600 frames with scripted aiming, freezes the world, then hides one category at
## a time and reports how many draw calls each contributes.
## Run (NOT headless): Godot --path <project> -s tests/drawcall_probe.gd -- [output_dir]
## NOTE: desktop GPU numbers. They say nothing about real mobile performance.

var main: Node
var frame := 0
var started := false
var out_dir := ""
var lines: Array[String] = []


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out_dir = args[0]
	DisplayServer.window_set_size(Vector2i(1280, 720))
	main = load("res://main.tscn").instantiate()
	main.autostart = true
	main.fixed_seed = 4242
	root.add_child(main)


func _process(_delta: float) -> bool:
	frame += 1
	if frame < 3 or started:
		return false
	main.balls_left = 99
	if frame % 6 == 0:
		_aim_at_nearest()
	if frame == 700:
		started = true
		_probe()
	return false


func _aim_at_nearest() -> void:
	var cam: Camera3D = main.cam
	for o in main.field.obstacles:
		if o.z < cam.position.z - 6.0:
			main._fire(cam.unproject_position(Vector3(o.pos.x, o.pos.y, o.z)))
			return
	main._fire(Vector2(640, 360))


func _draws() -> int:
	return int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))


func _settle() -> void:
	for i in 4:
		await process_frame


func out(s: String) -> void:
	lines.append(s)
	print(s)


func _measure(label: String, base: int, nodes: Array) -> void:
	var was := []
	for n in nodes:
		was.append(n.visible)
		n.visible = false
	await _settle()
	var d := _draws()
	for i in nodes.size():
		nodes[i].visible = was[i]
	await _settle()
	out("  %-34s nodes=%-3d draws -%d" % [label, nodes.size(), base - d])


func _probe() -> void:
	main.set_process(false)   # freeze so every measurement sees the identical scene
	await _settle()
	var base := _draws()
	out("== draw-call probe (windowed, %s) ==" % RenderingServer.get_video_adapter_name())
	out("total draws=%d objects=%d primitives=%d  obstacles=%d fragments=%d balls=%d" % [base,
		int(Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)),
		int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)),
		main.field.obstacles.size(), main.fragments.total, main.projectiles.balls.size()])
	out("obstacle batches (one draw call each while non-empty):")
	var keys: Array = main.field._batches.keys()
	keys.sort()
	for k in keys:
		var b: InstanceBatch = main.field._batches[k]
		await _measure("  field/%s (%d live)" % [k, b.count], base, [b])
	await _measure("ALL obstacle batches", base, main.field._batches.values())
	await _measure("lantern pylons (%d)" % main.world.rings.pylons.count, base, [main.world.rings.pylons])
	var env_batches: Array = main.world.env_art.batches.values()
	await _measure("scenery batches (%d placed)" % main.world.env_art.placed_total, base, env_batches)
	await _measure("balls (%d)" % main.projectiles.balls.size(), base, [main.projectiles.batch])
	var frag_nodes := []
	for c in main.fragments.get_children():
		frag_nodes.append(c)
	await _measure("fragment batches (%d live)" % main.fragments.total, base, frag_nodes)
	await _measure("tunnel walls", base, [main.world.walls])
	await _measure("HUD canvas (all)", base, [main.hud])
	var h = main.hud
	await _measure("  HUD ammo gauge", base, [h.ammo])
	await _measure("  HUD journey track", base, [h.track])
	await _measure("  HUD pause button", base, [h.pause_btn])
	await _measure("  HUD flash label", base, [h.flash_label])
	if h.debug_label != null:
		h.debug_label.visible = true
		h.set_debug("60 fps  frags 61  obst 27  balls 9  draws 169")
		h.debug_label.text = h.debug_text
		await _measure("  HUD debug label (F3, debug builds only, default OFF)", base, [h.debug_label])
		h.debug_label.visible = false
	await _measure("  HUD tap fx", base, [h.tap_fx])
	var shadows: bool = main.light.shadow_enabled
	main.light.shadow_enabled = false
	await _settle()
	out("  %-34s draws -%d (desktop only; disabled on mobile in code)" % ["directional shadow pass", base - _draws()])
	main.light.shadow_enabled = shadows
	await _settle()
	var nonempty := 0
	for k in keys:
		if main.field._batches[k].count > 0:
			nonempty += 1
	out("non-empty obstacle batches: %d of %d" % [nonempty, keys.size()])
	out("(for reference, the Phase-1 node-per-object build measured 276-343 draws, probe total 312)")
	if out_dir != "":
		var f := FileAccess.open(out_dir.path_join("drawcall_report.txt"), FileAccess.WRITE)
		f.store_string("\n".join(lines))
		f.close()
		f = null   # a closed FileAccess still held by a suspended coroutine is reported as leaked at exit
	quit(0)
