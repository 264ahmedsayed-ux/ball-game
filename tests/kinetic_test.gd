extends SceneTree
## Physics obstacles and the hyperloop. Run: Godot --headless --path . -s tests/kinetic_test.gd
const DT := 1.0 / 60.0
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


func _game(seed_: int) -> Node:
	var g: Node = load("res://main.tscn").instantiate()
	g.autostart = true
	g.fixed_seed = seed_
	root.add_child(g)
	g.set_process(false)
	return g


func _clear(g: Node) -> void:
	for o in g.field.obstacles.duplicate():
		g.field.remove(o)


## Fires one straight ball from `from` with velocity `v` and steps until it is gone. Returns its last position and lowest z.
func _shoot(g: Node, from: Vector3, v: Vector3, steps := 60) -> Dictionary:
	g.projectiles.balls.clear()
	g.balls_left = 50
	g.projectiles.fire(g.cam, Vector2(576, 324))
	var b: Dictionary = g.projectiles.balls[0]
	b.pos = from
	b.vel = v
	b.off = Vector3.ZERO
	var out := {"max_vz": -INF, "pos": from, "x_at_end": from.x}
	for i in steps:
		if g.projectiles.balls.is_empty():
			break
		g.projectiles.step(DT, g.cam)
		if not g.projectiles.balls.is_empty():
			out.max_vz = maxf(out.max_vz, g.projectiles.balls[0].vel.z)
			out.pos = g.projectiles.balls[0].pos
	return out


func _run() -> void:
	# --- pure motion
	var h0 := Obstacle.drop_height(3.4, 0.0)
	var lowest := INF
	var highest := -INF
	var rest := 0
	for i in 600:
		var h := Obstacle.drop_height(3.4, i * 0.01)
		lowest = minf(lowest, h)
		highest = maxf(highest, h)
		if h == 0.0:
			rest += 1
	_check(h0 == 3.4 and lowest >= 0.0 and highest <= 3.4 and rest > 30, "crusher: raised, falls to the deck, never through it")
	var jump := 0.0
	for i in 6000:
		jump = maxf(jump, absf(Obstacle.drop_height(3.4, i * 0.001) - Obstacle.drop_height(3.4, (i + 1) * 0.001)))
	_check(jump < 0.02, "crusher height is continuous (%.4f)" % jump)

	var g := _game(5)
	await process_frame
	_clear(g)
	# --- crusher blocks the camera path only when it is down
	var c: Obstacle = g.field.spawn(&"crusher", 0.0, 0.0, -20.0, 0.0)
	c.update(0.0, 0.0, 0.0)
	_check(not c.touches_point(0.0, 0.0, 0.15), "raised crusher lets the camera pass")
	c.update(Obstacle.DROP_HOLD + 1.0, 0.0, 0.0)
	_check(c.touches_point(0.0, 0.0, 0.15) and is_equal_approx(c.pos.y - c.def.half.y, -Config.TUNNEL_H / 2.0) , "fallen crusher stands on the deck in the way (%.2f)" % c.pos.y)

	# --- mirror gem: the ball comes back / glances off instead of vanishing
	_clear(g)
	g.field.spawn(&"mirror_gem", 0.0, 0.0, -15.0)
	var r := _shoot(g, Vector3(0.0, 0.2, -8.0), Vector3(0, 0, -45), 12)
	_check(r.max_vz > 10.0, "a head-on ball bounces back off the gem (vz %.1f)" % r.max_vz)
	_clear(g)
	g.field.spawn(&"mirror_gem", 0.0, 0.0, -15.0)
	r = _shoot(g, Vector3(0.7, 0.2, -8.0), Vector3(0, 0, -45), 14)
	_check(r.pos.x > 1.5, "a glancing ball is deflected sideways (x %.2f)" % r.pos.x)
	_clear(g)
	var pane: Obstacle = g.field.spawn(&"frost_pane", 0.0, 0.0, -15.0)
	r = _shoot(g, Vector3(0.0, 0.2, -8.0), Vector3(0, 0, -45), 12)
	_check(r.max_vz < 0.0 and pane.h_main < 0, "ordinary panes still break and never send the ball back")

	# --- gravity well: bends a ball that passes beside it, leaves far ones alone
	_clear(g)
	var straight := _shoot(g, Vector3(0.0, 0.5, -5.0), Vector3(0, 0, -45), 30)
	g.field.spawn(&"gravity_well", 3.0, 0.5, -15.0)
	var bent := _shoot(g, Vector3(0.0, 0.5, -5.0), Vector3(0, 0, -45), 30)
	_check(bent.pos.x > straight.pos.x + 0.5, "the well bends the path (%.2f m vs %.2f m)" % [bent.pos.x, straight.pos.x])
	var far := _shoot(g, Vector3(-4.0, 0.5, -5.0), Vector3(0, 0, -45), 30)
	_check(absf(far.pos.x + 4.0) < 0.05, "outside its radius nothing changes (%.3f)" % far.pos.x)

	# --- spring bell: a hit sends it swinging, it calms down again
	_clear(g)
	var b: Obstacle = g.field.spawn(&"spring_bell", 0.0, 0.0, -20.0, 0.0)
	b.kick(Vector3(0, 0, -45), Vector3(-0.5, b.pos.y, -20.0))
	var far_x := 0.0
	var far_z := 0.0
	var t := 0.0
	for i in 90:
		t += DT
		b.update(t, DT, 0.0)
		far_x = maxf(far_x, b.pos.x)
		far_z = minf(far_z, b.dz)
	_check(far_x > 1.1 and far_z < -0.8 and far_z > -ObstacleField.REACH, "hit on the left -> swings right and back (x %.2f, z %.2f)" % [far_x, far_z])
	for i in 60 * 15:
		t += DT
		b.update(t, DT, 0.0)
	_check(absf(b.dz) < 0.05 and absf(b.pos.x) < 0.6, "the bell settles again")

	# --- hive: three pieces that keep bouncing inside the lane
	_clear(g)
	var hv: Obstacle = g.field.spawn(&"hive", 0.0, 0.0, -20.0)
	g._on_ball_hit_obstacle(hv, Vector3(0, 0, -45), Vector3(0, 0, -19))
	var pieces: Array = g.field.obstacles.filter(func(o): return o.def.id == &"hive_piece")
	_check(pieces.size() == 3 and hv.h_main < 0, "a hive splits into 3 pieces")
	var ok := true
	var top := -INF
	for i in 60 * 20:
		for p in pieces:
			p.update(i * DT, DT, 0.0)
			ok = ok and absf(p.pos.x) <= Config.TUNNEL_W / 2.0 and absf(p.pos.y) <= Config.TUNNEL_H / 2.0
			if i > 60 * 18:
				top = maxf(top, p.pos.y)
	_check(ok and top > -Config.TUNNEL_H / 2.0 + 0.8, "pieces stay in the lane and never stop bouncing (%.2f)" % top)
	var before: int = g.field.obstacles.size()
	g._on_ball_hit_obstacle(pieces[0], Vector3(0, 0, -45), Vector3.ZERO)
	_check(g.field.obstacles.size() == before - 1, "a piece does not split again")
	g.queue_free()
	await process_frame

	# --- hyperloop
	var pl_ok := true
	for sd in [1, 7, -99, 123456]:
		for lv in 6:
			var p := Hyperloop.plan(sd, lv)
			pl_ok = pl_ok and p == Hyperloop.plan(sd, lv) and LevelModel.level_of(p.at) == lv \
				and LevelModel.level_of(p.at + Hyperloop.LENGTH + Hyperloop.LANDING) == lv
	_check(pl_ok, "every level has one gate, always in the same place, with the whole ride inside the level")

	# not shot: the run just passes it
	var a := _game(11)
	a.obstacles_harmless = true
	await process_frame
	var seen := 0
	var last := -1
	for i in 4000:
		a.balls_left = 30
		a._process(0.05)
		if a.loop.level >= 0 and a.loop.level != last:
			last = a.loop.level
			seen += 1
		if a.score > 1000 or absf(a.cam.position.x) > 0.001:
			break
	_check(seen == 2 and a.score > 1000 and a.cam.position.x == 0.0, "an ignored gate changes nothing (%d gates, %d m)" % [seen, a.score])
	a.queue_free()
	await process_frame

	# shot: rides the tube, in small and in long frames
	for step in [1.0 / 60.0, 0.05]:
		var q := _game(11)
		q.obstacles_harmless = false
		await process_frame
		while q.loop.level < 0 or q.cam.position.z - q.loop.gate_z > 30.0:
			q.balls_left = 30
			q.speed_mul = 1.0
			q._process(0.05)
		var sw: Obstacle = null
		for o in q.field.obstacles:
			if o.def.id == &"loop_switch":
				sw = o
		_check(sw != null, "the gate has a core")
		q._on_ball_hit_obstacle(sw, Vector3(0, 0, -45), Vector3(sw.pos.x, 0, sw.z))
		_check(q.loop.open, "shooting the core opens the tube")
		var gate: float = q.loop.gate_z
		var out_z: float = q.loop.exit_z()
		var clean := true
		for o in q.field.obstacles:
			clean = clean and not (o.z < gate + 10.0 and o.z > out_z - 40.0)
		_check(clean, "no obstacles left inside the tube")
		var time := 0.0
		var peak := 0.0
		var in_tube := true
		var sparks0 := -1
		var crashes: int = q.strategy.combo.crashes
		while q.cam.position.z > out_z - Hyperloop.STEER_OUT - 5.0 and time < 30.0:
			var z0: float = q.cam.position.z
			q._process(step)
			if q.loop.inside(q.cam.position.z):
				time += step
				peak = maxf(peak, q.speed)
				if sparks0 < 0:
					sparks0 = q.balls_left
				in_tube = in_tube and absf(q.cam.position.x - q.loop.side * Hyperloop.SIDE_X) < 0.3
				q._fire(Vector2(500, 300))
			_check_quiet(z0 >= q.cam.position.z)
		_check(in_tube and peak > 70.0 and time < 5.0, "150 m in %.1f s, peak %.0f m/s, camera inside the tube (step %.3f)" % [time, peak, step])
		_check(q.balls_left == sparks0 + 6 or q.balls_left == sparks0 + 5, "the ride pays sparks and firing is off (%d -> %d)" % [sparks0, q.balls_left])
		_check(absf(q.cam.position.x) < 0.01 and q.speed < 40.0, "back on the lane at normal speed (x %.3f, %.0f m/s)" % [q.cam.position.x, q.speed])
		_check(q.strategy.combo.crashes == crashes, "no crash on the way in or out")
		for i in 40:
			q._process(0.05)
			q.balls_left = 30
		_check(q.state == q.State.PLAYING and q.field.obstacles.size() > 5, "the level goes on after the ride")
		q.queue_free()
		await process_frame

	print("KINETIC %s: %d checks passed, %d failed" % ["PASS" if failed == 0 else "FAIL", passed, failed])
	quit(0 if failed == 0 else 1)


func _check_quiet(c: bool) -> void:
	if not c:
		_check(false, "the camera never goes backwards")
