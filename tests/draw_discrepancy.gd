extends SceneTree
## Why does the memory probe report more draws than the dedicated draw-call probe?
## Same scene/seed/aiming as memory_probe; samples the live frame at 700 and 2300, then freezes the
## world (what drawcall_probe does) and attributes the draws by hiding one category at a time.
## Run (windowed): Godot --path . -s tests/draw_discrepancy.gd
var main: Node
var frame := 0
var busy := false


func _initialize() -> void:
	DisplayServer.window_set_size(Vector2i(1280, 720))
	main = load("res://main.tscn").instantiate()
	main.autostart = true
	main.fixed_seed = 4242
	root.add_child(main)


func _draws() -> int:
	return int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))


func _process(_d: float) -> bool:
	if busy:
		return false
	frame += 1
	main.balls_left = 99
	if frame % 6 == 0:
		var cam: Camera3D = main.cam
		for o in main.field.obstacles:
			if o.z < cam.position.z - 6.0:
				main._fire(cam.unproject_position(Vector3(o.pos.x, o.pos.y, o.z)))
				break
	if frame in [700, 2300]:
		busy = true
		_probe.call_deferred()
	return false


func _settle() -> void:
	for i in 4:
		await process_frame


func _probe() -> void:
	var live := _draws()
	var trav: float = main.travelled
	var menu: bool = main.menus.is_open()
	var frags: int = main.fragments.total
	var fxlive: int = main.fx.live_count()
	var banner: float = main.hud.banner.t if "t" in main.hud.banner else -1.0
	var obst: int = main.field.obstacles.size()
	var balls: int = main.projectiles.balls.size() if "balls" in main.projectiles else -1
	main.set_process(false)
	await _settle()
	var frozen := _draws()
	print("--- frame %d: travelled %.0f m (chamber %d), live draws %d, after freeze %d | fragments %d, fx particles %d, obstacles %d, balls %d, menu open %s" % [frame, trav, EnvironmentArt.zone_index(-trav) + 1, live, frozen, frags, fxlive, obst, balls, str(menu)])
	var art = main.world.env_art
	var live_env := []
	for k in art.batches:
		if (art.batches[k] as InstanceBatch).count > 0:
			live_env.append(k)
	var live_frag := 0
	for b in main.fragments.batches:
		if b.count > 0:
			live_frag += 1
	print("    non-empty scenery pools (%d): %s | non-empty fragment batches: %d" % [live_env.size(), str(live_env), live_frag])
	var cats := {"scenery": art, "world": main.world,"hud": main.hud, "fragments": main.fragments, "fx": main.fx, "projectiles": main.projectiles}
	for k in cats:
		var n: Node = cats[k]
		var was: bool = n.visible if "visible" in n else true
		if "visible" in n:
			n.visible = false
		await _settle()
		print("    hide %-12s -> %d draws (contributes %d)" % [k, _draws(), frozen - _draws()])
		if "visible" in n:
			n.visible = was
		await _settle()
	main.set_process(true)
	busy = false
	if frame >= 2300:
		quit()
