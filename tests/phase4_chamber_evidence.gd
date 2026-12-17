extends SceneTree
## WINDOWED (real renderer) evidence study: renders layouts of the CANDIDATE planner (Ember Version 2 library) with the
## game's own obstacle renderer, flying a scripted camera through all four chambers with scripted auto-fire.
## ISOLATED: it only spawns obstacles into a main.tscn instance inside this test; no game script loads the planner.
## NOT a human playthrough and NOT an Android run.
## Run (NOT headless): Godot --path . -s tests/phase4_chamber_evidence.gd -- <out_dir> [seed ...]
const P := preload("res://scripts/generation/chunk_planner.gd")
const DT := 1.0 / 60.0
const CATS := {"mandatory": 0, "optional": 1, "hazard": 2, "collectible": 3}
const CHAMBERS := ["ember", "tide", "spindle", "spire"]
const SHOTS := [[60.0, 95.0], [175.0, 215.0], [290.0, 335.0], [405.0, 450.0]]  # camera distance for the 2 captures per chamber
var main: Node
var out_dir := ""
var report: Array = []
var failed := 0
var passed := 0


func _check(c: bool, msg: String) -> void:
	if c:
		passed += 1
	else:
		failed += 1
		print("FAIL: ", msg)
	print("  ", "ok  " if c else "FAIL", " ", msg)


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	out_dir = args[0]
	DirAccess.make_dir_recursive_absolute(out_dir)
	var seeds: Array = []
	for i in range(1, args.size()):
		seeds.append(int(args[i]))
	if seeds.is_empty():
		seeds = [21, 12345]
	DisplayServer.window_set_size(Vector2i(1280, 720))
	main = load("res://main.tscn").instantiate()
	main.autostart = true
	main.fixed_seed = 7
	root.add_child(main)
	_run.call_deferred(seeds)


func _run(seeds: Array) -> void:
	for i in 4:
		await process_frame
	main.set_process(false)
	main.menus.hide_menu()
	print("renderer: ", RenderingServer.get_video_adapter_name(), " | window ", DisplayServer.window_get_size())
	for sd in seeds:
		await _fly(int(sd))
	var f := FileAccess.open(out_dir.path_join("chamber_evidence_report.txt"), FileAccess.WRITE)
	f.store_string("\n".join(PackedStringArray(report)) + "\n%d checks passed, %d failed\n" % [passed, failed])
	f.close()
	print("phase 4 chamber evidence (windowed): %d checks passed, %d failed" % [passed, failed])
	print("PHASE4_CHAMBER_EVIDENCE " + ("PASS" if failed == 0 else "FAIL"))
	quit(1 if failed > 0 else 0)


func _fly(sd: int) -> void:
	var plan: Dictionary = P.plan_candidate(sd)
	_check(plan.ok, "candidate plan for seed %d" % sd)
	if not plan.ok:
		return
	for o in main.field.obstacles.duplicate():
		main.field.remove(o)
	var spawned := 0
	for e in plan.placed:
		var cat: int = int(CATS.get(str(e.get("category", "")), -1))
		var o = main.field.spawn(StringName(e.archetype), float(e.x), float(e.y), -float(e.z), float(e.phase), maxi(0, int(e.tint)), cat)
		if o != null:
			spawned += 1
	_check(spawned == plan.placed.size(), "seed %d: all %d planned obstacles were created by the game's own field (%d)" % [sd, plan.placed.size(), spawned])
	report.append("seed %d  plan %s  layout %s" % [sd, ",".join(PackedStringArray(plan.ids)), str(plan.layout_hash).substr(0, 12)])
	main.cam.position = Vector3(0, main.cam.position.y, -20.0)
	var t := 0.0
	var dist := 20.0
	var ci := 0
	var si := 0
	var fire_cd := 0.0
	var fired := 0
	var luma_by_shot: Array = []
	var fps_samples: Array = []
	var destroyed_before: int = main.field.obstacles.size()
	while ci < 4:
		var speed := 8.0 + 0.02 * dist
		dist += speed * DT
		t += DT
		main.cam.position.z = -dist
		main.world.update(main.cam.position.z, DT, t)
		main.field.update(main.cam.position.z, t, DT)
		main.fragments.step(DT)
		if "fx" in main and main.fx != null:
			main.fx.step(DT)
		main.projectiles.step(DT, main.cam)
		fire_cd -= DT
		if fire_cd <= 0.0:
			fire_cd = 0.28
			var best = null
			for o in main.field.obstacles:
				if int(o.def.category) == 0 and o.z < main.cam.position.z - 6.0 and o.z > main.cam.position.z - 38.0:
					if best == null or o.z > best.z:
						best = o
			if best != null:
				var sp: Vector2 = main.cam.unproject_position(Vector3(best.pos.x, best.pos.y, best.z))
				main.projectiles.fire(main.cam, sp)
				fired += 1
		await process_frame
		if Engine.get_process_frames() % 30 == 0:
			fps_samples.append(Engine.get_frames_per_second())
		if dist >= SHOTS[ci][si]:
			await RenderingServer.frame_post_draw
			var img: Image = root.get_texture().get_image()
			var name := "seed%d_%s_%d" % [sd, CHAMBERS[ci], si + 1]
			img.save_png(out_dir.path_join(name + ".png"))
			var small: Image = img.duplicate()
			small.resize(160, 90)
			var sum := 0.0
			var sum2 := 0.0
			for y in 90:
				for x in 160:
					var c: Color = small.get_pixel(x, y)
					var l: float = 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b
					sum += l
					sum2 += l * l
			var mean := sum / 14400.0
			var sd_l := sqrt(maxf(sum2 / 14400.0 - mean * mean, 0.0))
			luma_by_shot.append(mean)
			_check(mean > 0.03 and sd_l > 0.02, "%s: frame is not blank (mean luma %.3f, contrast sd %.3f)" % [name, mean, sd_l])
			var ahead := 0
			for o in main.field.obstacles:
				if o.z < main.cam.position.z and o.z > main.cam.position.z - 60.0:
					ahead += 1
			report.append("  %s: camera at %.0f m, %d obstacles within 60 m ahead, luma %.3f" % [name, dist, ahead, mean])
			si += 1
			if si >= 2:
				si = 0
				ci += 1
	var avg_fps := 0.0
	for v in fps_samples:
		avg_fps += float(v)
	avg_fps /= maxf(fps_samples.size(), 1)
	var alive: int = main.field.obstacles.size()
	_check(fired > 20, "seed %d: scripted auto-fire fired %d balls" % [sd, fired])
	_check(alive < destroyed_before, "seed %d: obstacles were destroyed / passed during the fly-through (%d -> %d alive)" % [sd, destroyed_before, alive])
	report.append("  seed %d: %d balls fired, %d obstacles at start, %d left, average %.0f fps (windowed, desktop GPU)" % [sd, fired, destroyed_before, alive, avg_fps])
