extends SceneTree
## Does a seed with many optional frost panes (seed 100) look/cost worse than an average seed?
## For each seed the frozen level is sampled from the camera every 10 m. Per sample: obstacles within the 30 m
## ball range, optional filler panes on screen, how much of the nearest mandatory/hazard target's screen rectangle is
## covered by nearer obstacles, and the real renderer's draw calls / primitives. Also saves screenshots of the densest
## frost-wall window of seed 100 and of two other seeds. Windowed.
## Run: Godot --path . -s tests/clutter_study.gd -- <out_dir>
const SEEDS := [1, 2, 3, 21, 22, 100, 777, 12345]
var main: Node
var out_dir := ""
var lines: Array[String] = []


func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	out_dir = a[0] if a.size() > 0 else ""
	DisplayServer.window_set_size(Vector2i(1280, 720))
	_run.call_deferred()


func _p(s: String) -> void:
	lines.append(s)
	print(s)


func _rect(cam: Camera3D, o: Obstacle) -> Rect2:
	var hx: float = o.def.half.x * o.scl
	var hy: float = o.def.half.y * o.scl
	var r := Rect2()
	var first := true
	for sx in [-1.0, 1.0]:
		for sy in [-1.0, 1.0]:
			var p := Vector3(o.pos.x + sx * hx, o.pos.y + sy * hy, o.z)
			if cam.is_position_behind(p):
				return Rect2()
			var v := cam.unproject_position(p)
			if first:
				r = Rect2(v, Vector2.ZERO)
				first = false
			else:
				r = r.expand(v)
	return r


func _run() -> void:
	var table: Array = []
	var densest := {}
	for s in SEEDS:
		main = load("res://main.tscn").instantiate()
		main.autostart = true
		main.fixed_seed = s
		root.add_child(main)
		for i in 5:
			await process_frame
		main.set_process(false)
		main.hud.visible = false
		var cam: Camera3D = main.cam
		var vp := Rect2(Vector2.ZERO, root.get_visible_rect().size)
		var win_sum := 0.0
		var win_max := 0
		var fill_sum := 0.0
		var fill_max := 0
		var occ_sum := 0.0
		var occ_n := 0
		var occ_bad := 0
		var dr_max := 0
		var prim_max := 0
		var n_samp := 0
		var best_fill := -1
		var best_z := 0.0
		var z := -30.0
		while z > -Config.LEVEL_LENGTH + 20.0:
			cam.position.z = z
			main.world.update(z, 0.1, 0.0)
			for i in 3:
				await process_frame
			var ahead := 0
			var filler := 0
			var nearest_must: Obstacle = null
			for o in main.field.obstacles:
				var d: float = z - o.z
				if d < 2.0 or d > 30.0:
					continue
				ahead += 1
				if o.category == ObstacleDef.Category.OPTIONAL and o.def.id == &"frost_pane" and vp.intersects(_rect(cam, o)):
					filler += 1
				if (o.category == ObstacleDef.Category.MANDATORY or o.category == ObstacleDef.Category.HAZARD) and (nearest_must == null or o.z > nearest_must.z):
					nearest_must = o
			if nearest_must != null:
				var tr := _rect(cam, nearest_must)
				var area := tr.get_area()
				if area > 1.0:
					var covered := 0.0
					for o in main.field.obstacles:
						if o == nearest_must or o.z <= nearest_must.z or z - o.z < 2.0:
							continue
						var c := tr.intersection(_rect(cam, o))
						covered = maxf(covered, c.get_area() / area)
					occ_sum += covered
					occ_n += 1
					if covered >= 0.25:
						occ_bad += 1
			win_sum += ahead
			win_max = maxi(win_max, ahead)
			fill_sum += filler
			if filler > fill_max:
				fill_max = filler
			if filler > best_fill:
				best_fill = filler
				best_z = z
				if out_dir != "" and s in [100, 2, 1, 777]:
					await RenderingServer.frame_post_draw
					root.get_texture().get_image().save_png(out_dir.path_join("seed%d_densest_frost_window.png" % s))
			if out_dir != "" and s in [100, 2, 1, 777] and absf(z + 250.0) < 5.1:
				await RenderingServer.frame_post_draw
				root.get_texture().get_image().save_png(out_dir.path_join("seed%d_z250.png" % s))
			dr_max = maxi(dr_max, int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)))
			prim_max = maxi(prim_max, int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)))
			n_samp += 1
			z -= 10.0
		table.append([s, win_sum / n_samp, win_max, fill_sum / n_samp, fill_max, 100.0 * occ_bad / maxf(1.0, occ_n), 100.0 * occ_sum / maxf(1.0, occ_n), dr_max, prim_max])
		densest[s] = [best_z, best_fill]
		main.queue_free()
		for i in 3:
			await process_frame
	_p("# Frost filler clutter study (camera sampled every 10 m, 30 m ahead window, frozen level)\n")
	_p("| Seed | Obstacles in 30 m window avg / max | Filler panes on screen avg / max | Nearest mandatory target >=25% covered by a nearer obstacle (% of samples) | Mean covered fraction % | Max draws | Max primitives |")
	_p("|---|---|---|---|---|---|---|")
	for r in table:
		_p("| %d | %.1f / %d | %.1f / %d | %.0f%% | %.1f%% | %d | %d |" % r)
	_p("\nDensest filler window per seed (z, filler panes on screen): " + str(densest))
	if out_dir != "":
		var f := FileAccess.open(out_dir.path_join("clutter_study.md"), FileAccess.WRITE)
		f.store_string("\n".join(lines) + "\n")
		f.close()
		f = null
	quit()
