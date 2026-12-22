extends SceneTree
## Wall ricochet -> glass: a spark that bounces off a tunnel wall must hit (or miss) a pane exactly as it would
## with tiny time steps, whatever the frame rate. Compares 60 fps steps against 480 fps steps for many shots.
## Run: Godot --headless --path . -s tests/bounce_test.gd
var hit_log: Array = []


func _initialize() -> void:
	_run.call_deferred()


func _on_hit(o: Obstacle, _vel: Vector3, pos: Vector3) -> void:
	hit_log.append(pos)


func _shoot(main: Node, spec: Dictionary, dt: float) -> bool:
	var proj: Projectiles = main.projectiles
	var pane: Obstacle = main.field.spawn(&"frost_pane", spec.px, spec.py, spec.pz)
	var b: Dictionary = proj.fire(main.cam, Vector2(500, 300))
	b.id = 0
	b.pos = Vector3(spec.sx, spec.sy, 0.0)
	b.vel = spec.vel
	hit_log.clear()
	var guard := 0
	while proj.balls.has(b) and guard < 5000:
		proj.step(dt, main.cam)
		guard += 1
	var hit := not hit_log.is_empty()
	main.field.remove(pane)
	return hit


## Flies a ball with no obstacles and returns [bounce_z_list, path] so a pane can be placed after the first bounce.
func _path(main: Node, spec: Dictionary, dt: float) -> Array:
	var proj: Projectiles = main.projectiles
	var b: Dictionary = proj.fire(main.cam, Vector2(500, 300))
	b.id = 0
	b.pos = Vector3(spec.sx, spec.sy, 0.0)
	b.vel = spec.vel
	var path: Array = []
	var guard := 0
	while proj.balls.has(b) and guard < 5000:
		proj.step(dt, main.cam)
		if proj.balls.has(b):
			path.append(b.pos)
		guard += 1
	return path


func _run() -> void:
	var main: Node = load("res://main.tscn").instantiate()
	main.autostart = true
	main.fixed_seed = 11
	main.obstacles_harmless = true
	root.add_child(main)
	main.set_process(false)
	await process_frame
	main.projectiles.obstacle_hit.disconnect(main._on_ball_hit_obstacle)
	main.projectiles.spark_finished.disconnect(main._on_spark_finished)
	main.projectiles.obstacle_hit.connect(_on_hit)
	var half_w := Config.TUNNEL_W / 2.0 - Config.BALL_R
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var total := 0
	var missed_coarse := 0
	var missed_30 := 0
	var missed_20 := 0
	var missed_fine := 0
	for n in 300:
		var side := 1.0 if rng.randf() < 0.5 else -1.0
		var vx := side * rng.randf_range(8.0, 24.0)
		var vel := Vector3(vx, rng.randf_range(-4.0, 4.0), -sqrt(maxf(Config.BALL_SPEED * Config.BALL_SPEED - vx * vx, 100.0)))
		var spec := {"sx": rng.randf_range(-3.0, 3.0), "sy": rng.randf_range(-1.5, 1.5), "vel": vel}
		var path := _path(main, spec, 1.0 / 480.0)
		# first wall bounce, then a pane 3..12 m further along the path
		var bi := -1
		for i in path.size():
			if absf((path[i] as Vector3).x) >= half_w - 0.002:
				bi = i
				break
		if bi < 0:
			continue
		var want_z: float = (path[bi] as Vector3).z - rng.randf_range(3.0, 12.0)
		var pi := -1
		for i in range(bi, path.size()):
			if (path[i] as Vector3).z <= want_z:
				pi = i
				break
		if pi < 0:
			continue
		var at: Vector3 = path[pi]
		spec["px"] = at.x
		spec["py"] = at.y
		spec["pz"] = at.z
		total += 1
		if not _shoot(main, spec, 1.0 / 480.0):
			missed_fine += 1
		if not _shoot(main, spec, 1.0 / 60.0):
			missed_coarse += 1
		if not _shoot(main, spec, 1.0 / 30.0):
			missed_30 += 1
		if not _shoot(main, spec, 1.0 / 20.0):
			missed_20 += 1
	print("ricochet shots: %d. A pane sits exactly on the ball's path after its first wall bounce. Missed: %d at 480 fps, %d at 60 fps, %d at 30 fps, %d at 20 fps" % [total, missed_fine, missed_coarse, missed_30, missed_20])
	var ok := total > 100 and missed_coarse <= int(total * 0.02) and missed_30 <= int(total * 0.05)
	print("BOUNCE %s" % ("PASS" if ok else "FAIL"))
	quit(0 if ok else 1)
