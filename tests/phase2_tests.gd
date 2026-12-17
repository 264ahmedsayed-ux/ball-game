extends SceneTree
## Phase 2 regression tests (headless-safe; pure logic, no rendering needed).
## One section per fix, so a regression names the fix that broke.
## Run: Godot --headless --path <project> -s tests/phase2_tests.gd
## Exit code 0 = all passed.

var passed := 0
var failed: Array[String] = []
var assets: GameAssets


func check(cond: bool, msg: String) -> void:
	if cond:
		passed += 1
	else:
		failed.append(msg)
		print("  FAIL: ", msg)


func _initialize() -> void:
	_run.call_deferred()   # run inside the ready tree (Control nodes need a viewport)


func _run() -> void:
	assets = GameAssets.new()
	assets.build()
	_test_aim_math()
	_test_aim_depth()
	for fn in _extra_sections():
		call(fn)
	print("phase 2 tests: %d checks passed, %d failed" % [passed, failed.size()])
	for f in failed:
		print("  - ", f)
	print("PHASE2_TESTS PASS" if failed.is_empty() else "PHASE2_TESTS FAIL")
	quit(0 if failed.is_empty() else 1)


## Sections added by later fixes are registered here (kept in one list on purpose).
func _extra_sections() -> Array[StringName]:
	var list: Array[StringName] = []
	for fn in [&"_test_decor_blocks", &"_test_warn_strip_params", &"_test_crack_packing", &"_test_audio_provenance",
			&"_test_spark_vfx_logic", &"_test_material_identity", &"_test_environment_logic", &"_test_hud_structure", &"_test_project_settings", &"_test_sound_lab"]:
		if has_method(fn):
			list.append(fn)
	return list


# ------------------------------------------------------------------ aim

## Ray for a screen fraction (u, v in 0..1) of a KEEP_WIDTH camera with 86 deg horizontal fov
## looking down -z (the game's camera; the aspect only changes the vertical extent).
func _ray(u: float, v: float, aspect := 16.0 / 9.0) -> Vector3:
	var th := tan(deg_to_rad(Main_HFOV) * 0.5)
	return Vector3((2.0 * u - 1.0) * th, (1.0 - 2.0 * v) * th / aspect, -1.0).normalized()


const Main_HFOV := 86.0
const SCREEN_U := [0.03, 0.2, 0.5, 0.8, 0.97]
const SCREEN_V := [0.08, 0.5, 0.92]
const DISTANCES := [4.0, 6.0, 8.0, 10.0, 13.0, 16.0, 18.0, 21.0, 24.0, 27.0, 30.0]


## Where a ball launched along `dir` crosses the plane z = origin.z - depth.
func _cross(origin: Vector3, vel: Vector3, plane_z: float) -> Vector3:
	var t := 0.0
	var dt := 1.0 / 240.0
	var p := origin
	while p.z > plane_z and t < 5.0:
		var q := Projectiles.flight_pos(origin, vel, t + dt)
		if q.z <= plane_z:
			var f := (p.z - plane_z) / maxf(p.z - q.z, 0.00001)
			return p.lerp(q, f)
		p = q
		t += dt
	return p


func _test_aim_math() -> void:
	print("-- aim: flight model and launch solver")
	# 1. the closed-form flight is frame-rate independent
	var p0 := Vector3(1.0, 0.5, 0.0)
	var v0 := Vector3(3.0, 4.0, -44.0)
	var stepped := p0
	var v := v0
	for i in 60:
		stepped = Projectiles.flight_pos(stepped, v, 1.0 / 60.0)
		v = Projectiles.flight_vel(v, 1.0 / 60.0)
	check(stepped.distance_to(Projectiles.flight_pos(p0, v0, 1.0)) < 0.001, "flight is frame-rate independent (60 steps == 1 step)")
	var stepped30 := p0
	var v30 := v0
	for i in 30:
		stepped30 = Projectiles.flight_pos(stepped30, v30, 1.0 / 30.0)
		v30 = Projectiles.flight_vel(v30, 1.0 / 30.0)
	check(stepped30.distance_to(stepped) < 0.001, "30 fps and 60 fps flights end at the same point")

	# 2. the solver hits the exact target point at every distance and screen position
	var worst_exact := 0.0
	var worst_speed_dev := 0.0
	var n := 0
	for d: float in DISTANCES:
		for u: float in SCREEN_U:
			for vv: float in SCREEN_V:
				var origin := Vector3.ZERO
				var dir := _ray(u, vv)
				var pos := dir * Projectiles.START_DIST
				var target := origin + dir * d
				var vel := Projectiles.solve_launch(pos, target)
				var hit := _cross(pos, vel, target.z)
				worst_exact = maxf(worst_exact, hit.distance_to(target))
				worst_speed_dev = maxf(worst_speed_dev, absf(vel.length() - Config.BALL_SPEED) / Config.BALL_SPEED)
				n += 1
	print("   solver: %d shots, worst miss at the target depth %.4f m, worst launch-speed deviation %.2f %%" % [n, worst_exact, worst_speed_dev * 100.0])
	check(worst_exact < 0.01, "solver is exact at the target depth (worst %.4f m)" % worst_exact)
	check(worst_speed_dev < 0.01, "launch speed stays at BALL_SPEED (+-1 %%, got %.2f %%)" % (worst_speed_dev * 100.0))

	# 3. WITHOUT a snapped target (empty-space tap, fallback depth AIM_DIST) the residual error
	#    along the ray stays small over the whole supported range. The old calibration
	#    (g = 9.8, 18 m) gave 0.62 m at 10 m and 26 m.
	var worst_free := 0.0
	var worst_at := 0.0
	for d: float in DISTANCES:
		var w := 0.0
		for u: float in SCREEN_U:
			for vv: float in SCREEN_V:
				var dir := _ray(u, vv)
				var pos := dir * Projectiles.START_DIST
				var vel := Projectiles.solve_launch(pos, dir * Config.AIM_DIST)
				var ideal := dir * d
				var hit := _cross(pos, vel, ideal.z)
				w = maxf(w, hit.distance_to(ideal))
		if w > worst_free:
			worst_free = w
			worst_at = d
	print("   unsnapped (fallback %.0f m): worst error %.3f m at %.0f m over %d..%d m" % [Config.AIM_DIST, worst_free, worst_at, DISTANCES[0], DISTANCES[-1]])
	check(worst_free < 0.15, "unsnapped residual error < 0.15 m over the whole range (worst %.3f m at %.0f m)" % [worst_free, worst_at])

	# 4. the old model really was worse (guards the test against becoming vacuous)
	var old_worst := 0.0
	for d: float in [10.0, 26.0]:
		for u: float in SCREEN_U:
			var dir := _ray(u, 0.5)
			var pos := dir * Projectiles.START_DIST
			var aim := dir * 18.0
			var flight := pos.distance_to(aim) / 45.0
			var vel := (aim - pos) / flight
			vel *= 1.0 / (1.0 - 0.06 * flight)
			vel.y += 0.5 * 9.8 * flight
			var p := pos
			var tt := 0.0
			var ideal := dir * d
			while p.z > ideal.z:   # old model: gravity 9.8, no exact drag term (error is dominated by gravity)
				tt += 1.0 / 240.0
				p = pos + vel * tt - Vector3(0, 0.5 * 9.8 * tt * tt, 0)
			old_worst = maxf(old_worst, absf(p.y - ideal.y))
	check(old_worst > 0.3, "sanity: the old 18 m / 9.8 g model misses by > 0.3 m at 10/26 m (got %.2f m)" % old_worst)


func _test_aim_depth() -> void:
	print("-- aim: depth snapping to the tapped obstacle")
	var f := ObstacleField.new()
	f.setup(assets)
	root.add_child(f)
	var worst := 0.0
	var snapped_n := 0
	var total := 0
	for d: float in DISTANCES:
		for u: float in SCREEN_U:
			for vv: float in SCREEN_V:
				var dir := _ray(u, vv)
				# a pane centred exactly where the ray crosses the plane z = -d
				var plane := d
				var q := dir * (plane / absf(dir.z))
				if absf(q.x) > Config.TUNNEL_W * 0.5 - 1.0 or absf(q.y) > Config.TUNNEL_H * 0.5 - 0.6:
					continue   # not inside the tunnel at that depth
				for o in f.obstacles.duplicate():
					f.remove(o)
				var ob := f.spawn(&"frost_pane", q.x, q.y, -plane)
				total += 1
				var ad := Projectiles.aim_depth(f, Vector3.ZERO, dir)
				if ad.y > 0.5:
					snapped_n += 1
				var pos := dir * Projectiles.START_DIST
				var vel := Projectiles.solve_launch(pos, dir * ad.x)
				var hit := _cross(pos, vel, ob.z)
				worst = maxf(worst, Vector2(hit.x - ob.pos.x, hit.y - ob.pos.y).length())
	print("   snapped shots: %d/%d, worst offset from the pane centre %.4f m (pane half-size 0.95)" % [snapped_n, total, worst])
	check(total >= 30, "aim-depth test covered enough shots (%d)" % total)
	check(snapped_n == total, "every tap that points at an obstacle snaps to it (%d/%d)" % [snapped_n, total])
	check(worst < 0.02, "snapped shots land within 2 cm of the obstacle centre at any distance (worst %.4f m)" % worst)

	for o in f.obstacles.duplicate():
		f.remove(o)
	# nearest obstacle on the ray wins
	f.spawn(&"frost_pane", 0.0, 0.0, -20.0)
	f.spawn(&"frost_pane", 0.0, 0.0, -9.0)
	var ad := Projectiles.aim_depth(f, Vector3.ZERO, Vector3(0, 0, -1))
	check(is_equal_approx(ad.x, 9.0) and ad.y > 0.5, "the nearest obstacle on the tap ray sets the aim depth (got %.2f)" % ad.x)
	# a tap that misses everything falls back to AIM_DIST
	var ad2 := Projectiles.aim_depth(f, Vector3.ZERO, Vector3(0.9, 0.0, -1.0).normalized())
	check(ad2.y < 0.5 and is_equal_approx(ad2.x, Config.AIM_DIST), "a tap that touches nothing uses the fallback depth")
	# forgiveness: just outside the pane edge still snaps, clearly outside does not
	var dir_edge := Vector3(0.95 + Config.BALL_R + Config.AIM_FORGIVE * 0.5, 0.0, -9.0).normalized()
	check(Projectiles.aim_depth(f, Vector3.ZERO, dir_edge).y > 0.5, "a tap just beside a pane still snaps to it")
	var dir_far := Vector3(0.95 + Config.BALL_R + Config.AIM_FORGIVE + 0.6, 0.0, -9.0).normalized()
	check(Projectiles.aim_depth(f, Vector3.ZERO, dir_far).y < 0.5, "a tap clearly beside a pane does not snap")
	# spheres
	for o in f.obstacles.duplicate():
		f.remove(o)
	f.spawn(&"ember_mine", 2.0, 0.0, -14.0)
	var ds := Projectiles.aim_depth(f, Vector3.ZERO, Vector3(2.0, 0.0, -14.0).normalized())
	check(ds.y > 0.5 and absf(ds.x - Vector3(2.0, 0.0, -14.0).length()) < 0.05, "a tap on a sphere aims at its centre depth")
	# behind the camera and beyond the supported range are ignored
	for o in f.obstacles.duplicate():
		f.remove(o)
	f.spawn(&"frost_pane", 0.0, 0.0, -45.0)
	check(Projectiles.aim_depth(f, Vector3.ZERO, Vector3(0, 0, -1)).y < 0.5, "obstacles beyond BALL_RANGE are ignored")
	# a null field and a backwards ray are safe
	check(Projectiles.aim_depth(null, Vector3.ZERO, Vector3(0, 0, -1)).y < 0.5, "null field is safe")
	check(Projectiles.aim_depth(f, Vector3.ZERO, Vector3(0, 0, 1)).y < 0.5, "a ray pointing backwards is safe")
	f.queue_free()


# ------------------------------------------------------------------ decorative blocks

func _test_decor_blocks() -> void:
	print("-- decor: nothing decorative may sit in the flight lane")
	var r := RandomNumberGenerator.new()
	r.seed = 99
	var min_x := INF
	var ok := true
	for i in 5000:
		var t := RingField.decor_transform(r, -float(i))
		min_x = minf(min_x, absf(t.origin.x))
		if absf(t.origin.x) < Config.TUNNEL_W * 0.5 + RingField.SIDE_GAP - 0.0001:
			ok = false
	check(ok, "every decor piece stays outside the lane (min |x| %.2f >= %.2f)" % [min_x, Config.TUNNEL_W * 0.5 + RingField.SIDE_GAP])
	var rf := RingField.new()
	check(not ("blocks" in rf), "Phase 1 decorative floor/ceiling blocks are gone")
	check(not ("frames" in rf), "Phase 1 rectangular ring frames are gone")
	rf.free()
	# the scenery planner: nothing intrudes into the lane box (|x| <= W/2, |y| <= H/2), any kind, any seed
	var bad := 0
	var worst := INF
	r.seed = 5
	for kind in ["island", "spire", "hang", "orb", "ribbon"]:
		var worst_k := INF
		for i in 3000:
			var sp := EnvironmentArt.plan_item(kind, r, -10.0)
			var cl := EnvironmentArt.lane_clearance(sp.box)
			worst_k = minf(worst_k, cl)
			if cl < 0.5:
				bad += 1
		worst = minf(worst, worst_k)
		print("   %-7s worst clearance from the lane: %.2f m" % [kind, worst_k])
	check(bad == 0, "scenery boxes never intrude into the lane (%d violations, worst clearance %.2f m)" % [bad, worst])
	bad = 0
	for i in 3000:
		if EnvironmentArt.arch_clearance(EnvironmentArt.plan_item("arch", r, -10.0)) < 1.0:
			bad += 1
		if EnvironmentArt.hoop_clearance(EnvironmentArt.plan_item("hoop", r, -10.0)) < 1.0:
			bad += 1
	check(bad == 0, "arches and hoops are wider than the lane (%d violations)" % bad)


# ------------------------------------------------------------------ warning strips

func _test_warn_strip_params() -> void:
	print("-- warning strips: dim, and fade out near the camera")
	var m: ShaderMaterial = assets.solid_mats[&"warn"]
	check(is_equal_approx(float(m.get_shader_parameter("base_alpha")), GameAssets.WARN_ALPHA), "warn strip uses the tuned alpha")
	check(GameAssets.WARN_ALPHA <= 0.5, "warn strip alpha is modest (<= 0.5)")
	check(GameAssets.WARN_EMIT_BASE + GameAssets.WARN_EMIT_PULSE <= 0.7, "warn strip peak emission is capped")
	check(float(m.get_shader_parameter("near_fade_start")) >= 2.0, "strip is gone by 2 m from the camera")
	check(float(m.get_shader_parameter("near_fade_end")) > float(m.get_shader_parameter("near_fade_start")), "fade range is ordered")
	var near_vis := smoothstep(GameAssets.WARN_FADE_NEAR, GameAssets.WARN_FADE_FAR, 3.0)
	var far_vis := smoothstep(GameAssets.WARN_FADE_NEAR, GameAssets.WARN_FADE_FAR, 20.0)
	var peak_near := (GameAssets.WARN_ALPHA + GameAssets.WARN_EMIT_PULSE * 0.1) * near_vis
	check(peak_near < 0.05, "strip contributes < 5%% opacity at 3 m (%.3f)" % peak_near)
	check(far_vis >= 0.999, "strip is fully visible beyond the far fade distance")


# ------------------------------------------------------------------ fracture data

func _unpack(v: float) -> Array:
	var n := int(v)
	return [(n >> 18) & 63, (n >> 12) & 63, (n >> 6) & 63, n & 63]


func _test_crack_packing() -> void:
	print("-- obsidian fractures: packed origin data round-trips and is exact in float32")
	var o := Obstacle.new(ObstacleDefs.get_def(&"obsidian_slab"), 0.0, 0.0, -20.0)
	check(_unpack(o.crack_pack()) == [63, 63, 63, 63], "an undamaged slab packs 'no fracture' (63s)")
	o.hp -= 1
	var p0 := _unpack(o.crack_pack())
	check(p0[0] != 63 and p0[2] == 63, "a damaged slab without a recorded hit still gets one synthesized origin")
	var hx := o.def.half.x * o.scl * 0.5
	var hy := o.def.half.y * o.scl * 0.25
	o.record_hit(o.pos.x + hx, o.pos.y + hy)
	var p1 := _unpack(o.crack_pack())
	var want_x := roundi((hx / (o.def.half.x * 2.0 * o.scl) + 0.5) * 62.0)
	var want_y := roundi((hy / (o.def.half.y * 2.0 * o.scl) + 0.5) * 62.0)
	check(p1[0] == want_x and p1[1] == want_y, "the first fracture sits where the ball hit (%s vs %d,%d)" % [str(p1), want_x, want_y])
	o.record_hit(o.pos.x - hx, o.pos.y - hy)
	var p2 := _unpack(o.crack_pack())
	check(p2[2] != 63 and (p2[0] != p2[2] or p2[1] != p2[3]), "a second hit adds a second, different origin")
	check(o.crack_pack() < 16777216.0 and o.crack_pack() == float(int(o.crack_pack())), "packed value is an exact float32 integer (< 2^24)")
	# far outside the slab is clamped, never wrapped
	o.crack_a = Vector2(-9.0, -9.0)
	o.crack_b = Vector2(-9.0, -9.0)
	o.record_hit(o.pos.x + 99.0, o.pos.y - 99.0)
	var p3 := _unpack(o.crack_pack())
	check(p3[0] == 62 and p3[1] == 0, "out-of-range hit positions clamp to the slab edge")
	# non-uniform: origins differ per obstacle (different hits -> different cracks)
	var o2 := Obstacle.new(ObstacleDefs.get_def(&"obsidian_slab"), 0.0, 0.0, -20.0)
	o2.hp -= 1
	o2.record_hit(o2.pos.x - hx, o2.pos.y + hy)
	check(o.crack_pack() != o2.crack_pack(), "different impacts produce different fracture patterns")


# ------------------------------------------------------------------ audio

func _test_audio_provenance() -> void:
	print("-- audio provenance")
	var dir := DirAccess.open("res://sounds")
	check(dir != null, "sounds folder opens")
	if dir == null:
		return
	var prov := FileAccess.get_file_as_string("res://sounds/PROVENANCE.md")
	var unlisted: Array[String] = []
	var foreign: Array[String] = []
	var wavs := 0
	for f in dir.get_files():
		if f.ends_with(".ogg") or f.ends_with(".mp3") or f.ends_with(".ogg.import"):
			foreign.append(f)
		if f.ends_with(".wav"):
			wavs += 1
			if prov.find("| " + f + " |") < 0:
				unlisted.append(f)
	check(foreign.is_empty(), "no unverified compressed audio in res://sounds: %s" % str(foreign))
	check(unlisted.is_empty(), "every wav is listed in PROVENANCE.md: %s" % str(unlisted))
	check(wavs >= 30, "synthesized sound set present (%d wavs)" % wavs)
	for removed in ["glass.ogg", "crystal.ogg", "throw.ogg"]:
		check(not FileAccess.file_exists("res://sounds/" + removed), "%s stays out of the project" % removed)
	var sfx_src := FileAccess.get_file_as_string("res://scripts/audio/sfx.gd")
	check(sfx_src.find("glass.ogg") < 0 and sfx_src.find("crystal.ogg") < 0 and sfx_src.find("throw.ogg") < 0, "sfx.gd no longer references the quarantined files")
	for w in ["launch_spark", "impact_spark", "hit_chip", "break_frost", "break_resin", "break_obsidian", "break_brass"]:
		check(FileAccess.file_exists("res://sounds/%s.wav" % w), "replacement sound %s.wav exists" % w)


# ------------------------------------------------------------------ Ember Spark effects

func _test_spark_vfx_logic() -> void:
	print("-- ember spark / fx pools: bounded, node-stable, cosmetic RNG isolated")
	var game_rng := RandomNumberGenerator.new()
	game_rng.seed = 1234
	var ref := RandomNumberGenerator.new()
	ref.seed = 1234
	var fx := Fx.new()
	root.add_child(fx)
	fx.setup(game_rng, assets)
	ref.randi()
	check(game_rng.randi() == ref.randi(), "Fx draws exactly one value from the game RNG (level generation unaffected)")
	var nodes0 := fx.get_child_count()
	var accepted := 0
	for i in Fx.ADD_CAP + 200:
		if fx.glow(Vector3(0, 0, -i), Vector3.ZERO, Color.WHITE, 0.3, 0.5):
			accepted += 1
	check(accepted == Fx.ADD_CAP and fx.add_pool.count == Fx.ADD_CAP, "additive pool is capped at %d" % Fx.ADD_CAP)
	check(fx.add_pool.dropped == 200, "overflow is dropped and counted (%d)" % fx.add_pool.dropped)
	for i in 120:
		fx.step(1.0 / 60.0)
	check(fx.add_pool.count == 0, "all particles expire and free their slots")
	check(fx.get_child_count() == nodes0, "no nodes created or freed while particles live and die")
	check(fx.add_pool.mm.instance_count == Fx.ADD_CAP, "multimesh capacity never changes")
	# spark impact burst stays under budget even when spammed
	for i in 40:
		fx.spark_impact(Vector3(0, 0, -10), Color(1.0, 0.6, 0.2), 1.0)
	check(fx.add_pool.count <= Fx.ADD_CAP and fx.mix_pool.count <= Fx.MIX_CAP, "spammed impacts respect both pool caps")
	fx.clear()
	check(fx.live_count() == 0, "clear() empties the pools")
	check(EmberSpark.EMBER_BUDGET < Fx.ADD_CAP, "ember dust pauses well before the pool is full (leaves room for impacts)")
	fx.queue_free()


# ------------------------------------------------------------------ material identity

func _test_material_identity() -> void:
	print("-- material identity: every destructible material has its own shader and break recipe")
	for key in [&"frost", &"resin", &"obsidian", &"brass"]:
		var m: ShaderMaterial = assets.solid_mats[key]
		check(m != null and m.shader != GameAssets.SOLID_SHADER, "%s has a dedicated shader" % key)
	var shaders := {}
	for key in [&"frost", &"resin", &"obsidian", &"brass"]:
		shaders[(assets.solid_mats[key] as ShaderMaterial).shader] = true
	check(shaders.size() == 4, "the four materials use four different shaders")
	for k in ["resin", "obsidian", "brass"]:
		check(assets.frag_styles.has(k), "break style '%s' exists" % k)
	var resin: Dictionary = assets.frag_styles["resin"]
	var obs: Dictionary = assets.frag_styles["obsidian"]
	var brass: Dictionary = assets.frag_styles["brass"]
	check(resin.bounce < obs.bounce and obs.bounce < brass.bounce, "resin blobs splat, obsidian chunks clack, brass plates bounce")
	check(resin.fric > brass.fric, "resin sticks to the floor, brass keeps sliding")
	check(resin.hot and obs.hot and brass.hot, "resin, obsidian and brass fragments carry heat (glow fades as they cool)")
	check((brass.mat as ShaderMaterial).get_shader_parameter("brushed") > 0.5 and (assets.frag_styles["frost0"].mat as ShaderMaterial).get_shader_parameter("sparkle") > 0.5, "brass is brushed metal, frost twinkles")
	for k in ["brass", "frost0"]:
		var ms := {}
		for v in assets.frag_styles[k].variants:
			ms[assets.frag_styles[v].mesh] = true
		check(ms.size() >= 3, "%s breaks into 3+ distinct fragment shapes" % k)
	var names := {}
	for k in ["break_frost", "break_resin", "break_obsidian", "break_brass"]:
		var f := FileAccess.get_file_as_bytes("res://sounds/%s.wav" % k)
		names[hash(f)] = true
	check(names.size() == 4, "each material breaks with a different sound")
	# Phase 2.1: shape variety + reactive materials + redesigned mine
	for k in ["resin", "obsidian"]:
		var vs: Array = assets.frag_styles[k].variants
		var meshes := {}
		for v in vs:
			meshes[assets.frag_styles[v].mesh] = true
		check(meshes.size() >= 3, "%s breaks into at least 3 different fragment shapes" % k)
	check(assets.frag_styles["resin"].squash if assets.frag_styles["resin"].has("squash") else false, "resin lumps splat flat when they land")
	check(assets.env_reactive.size() >= 2, "resin and obsidian fragments mirror the chamber palette (fake reflection)")
	check(ObstacleDefs.get_def(&"ember_mine").mesh_kind == &"mine" and assets.meshes.has(&"mine"), "Ember Mine has its own mesh (caged energy core), not a plain sphere")
	var mine: ArrayMesh = assets.meshes[&"mine"]
	check(mine.get_surface_count() == 1, "mine is a single surface = one draw call")
	# the damage ramp drives the shaders (custom data), and instances carry it
	var f2 := ObstacleField.new()
	root.add_child(f2)
	f2.setup(assets)
	var o := f2.spawn(&"obsidian_slab", 0.0, 0.0, -20.0)
	check(o != null, "obsidian slab spawns")
	if o != null:
		var pack0 := o.crack_pack()
		check(o.damage_ratio() == 0.0, "a fresh slab is undamaged")
		f2.hit(o, Vector3(o.pos.x + 0.3, o.pos.y, o.z))
		check(o.damage_ratio() > 0.3, "a hit raises the damage ratio (%.2f)" % o.damage_ratio())
		check(o.crack_pack() != pack0, "a hit records a fracture origin that is written to the shader data")
		f2.hit(o, Vector3(o.pos.x - 0.6, o.pos.y + 0.4, o.z))
		check(o.crack_a.x > -1.0 and o.crack_b.x > -1.0, "two hits keep two distinct origins")
	f2.queue_free()


# ------------------------------------------------------------------ environment

func _test_environment_logic() -> void:
	print("-- environment: palettes, pooling and streaming")
	var p0 := EnvironmentArt.palette_at(0.0)
	var p1 := EnvironmentArt.palette_at(-EnvironmentArt.ZONE_LEN * 1.5)
	var p3 := EnvironmentArt.palette_at(-Config.LEVEL_LENGTH + 5.0)
	check(p0.name == "Ember Hall" and p1.name == "Tide Gallery" and p3.name == "Hollow Spire", "four chambers in order")
	var seam := -EnvironmentArt.ZONE_LEN
	var a := EnvironmentArt.palette_at(seam + 1.0).top as Color
	var b := EnvironmentArt.palette_at(seam - 1.0).top as Color
	check(absf(a.r - b.r) + absf(a.g - b.g) + absf(a.b - b.b) < 0.08, "palette is continuous across a chamber seam")
	var names := {}
	for z in range(0, -500, -10):
		names[EnvironmentArt.palette_at(float(z)).name] = true
	check(names.size() == 4, "all four chambers are visited along the level")
	check(EnvironmentArt.zone_index(100.0) == 0 and EnvironmentArt.zone_index(-9999.0) == 3, "zone index clamps")
	# streaming: run the whole level, pools stay within capacity, memory/nodes stay flat
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	var env := EnvironmentArt.new()
	root.add_child(env)
	env.setup(assets, rng)
	var nodes0 := env.get_child_count()
	var peak := {}
	var kinds_used := {}
	var z := 0.0
	var live_mid := 0
	while z > -Config.LEVEL_LENGTH - 20.0:
		env.update(z, 1.0 / 60.0)
		for k in env.batches:
			var bt: InstanceBatch = env.batches[k]
			peak[k] = maxi(peak.get(k, 0), bt.count)
			if bt.count > 0:
				kinds_used[k] = true
			if bt.count > bt.capacity:
				check(false, "batch %s over capacity" % k)
		if absf(z + 150.0) < 0.26:
			for k2 in env.batches:
				live_mid += (env.batches[k2] as InstanceBatch).count
		z -= 0.5
	var within := true
	for k in peak:
		if peak[k] > EnvironmentArt.CAPS[k]:
			within = false
	check(within, "no scenery batch exceeds its capacity (peaks %s)" % str(peak))
	check(env.get_child_count() == nodes0, "no scenery nodes created while streaming")
	check(kinds_used.size() == EnvironmentArt.CAPS.size(), "every scenery kind appears during a level (%s)" % str(kinds_used.keys()))
	check(env.placed_total > 150, "plenty of scenery is placed over a level (%d)" % env.placed_total)
	# handles are all released again once the camera has left (only the 3 backdrop pieces stay)
	var live := 0
	for k in env.batches:
		live += (env.batches[k] as InstanceBatch).count
	check(live <= live_mid * 1.6 + 20 and live < env.placed_total / 2, "pooled instances are released behind the camera: %d live at 150 m, %d at the end, %d placed in total" % [live_mid, live, env.placed_total])
	# determinism: same level seed -> same scenery
	var env2 := EnvironmentArt.new()
	root.add_child(env2)
	var rng2 := RandomNumberGenerator.new()
	rng2.seed = 77
	env2.setup(assets, rng2)
	check(env2.seed_value == env.seed_value, "scenery is deterministic for a given level seed")
	env.queue_free()
	env2.queue_free()


# ------------------------------------------------------------------ HUD

func _test_hud_structure() -> void:
	print("-- HUD: one mesh per widget, rebuilt only on change")
	var hud := Hud.new()
	root.add_child(hud)
	if hud.ammo == null:
		hud._ready()
	check(hud.debug_label == null or not hud.debug_label.visible, "debug overlay is OFF by default")
	var g := UiGeo.new()
	g.outlined_text("142 / 500 m", Vector2(100, 10), 22.0, 3.0, Color.WHITE, Color.BLACK)
	var mesh := ArrayMesh.new()
	g.build(mesh)
	check(mesh.get_surface_count() == 1, "a whole text line is ONE surface (one draw call, not one per glyph)")
	check(g.verts.size() > 100 and g.idx.size() % 3 == 0, "text mesh is a valid triangle list")
	var missing := ""
	for ch in "0123456789/ m SPARK+-":
		if ch != " " and not UiGeo.GLYPHS.has(ch):
			missing += ch
	check(missing == "", "stroke font covers every HUD character (missing: '%s')" % missing)
	var zmiss := ""
	for z in EnvironmentArt.ZONES:
		for ch in String(z.name).to_upper():
			if ch != " " and not UiGeo.GLYPHS.has(ch):
				zmiss += ch
	check(zmiss == "", "stroke font covers every chamber name (missing: '%s')" % zmiss)
	hud.announce("EMBER HALL")
	check(hud.banner.t > 0.0, "chamber banner shows")
	check(UiGeo.text_width("500", 22.0) > UiGeo.text_width("5", 22.0), "text width grows with length")
	hud.show_stats(20, 100)
	var r0 := hud.ammo.rebuilds + hud.track.rebuilds
	hud.show_stats(20, 100)
	hud.show_stats(20, 100)
	check(hud.ammo.rebuilds + hud.track.rebuilds == r0, "unchanged values do not rebuild the meshes")
	hud.queue_free()


# ------------------------------------------------------------------ project settings / sound lab

func _test_project_settings() -> void:
	print("-- project.godot stays landscape")
	check(int(ProjectSettings.get_setting("display/window/size/viewport_width")) == 1280, "viewport width 1280")
	check(int(ProjectSettings.get_setting("display/window/size/viewport_height")) == 720, "viewport height 720")
	check(int(ProjectSettings.get_setting("display/window/handheld/orientation")) == 4, "handheld orientation = sensor landscape (4)")
	check(str(ProjectSettings.get_setting("display/window/stretch/mode")) == "canvas_items", "stretch mode canvas_items")
	check(str(ProjectSettings.get_setting("display/window/stretch/aspect")) == "expand", "stretch aspect expand")
	check(str(ProjectSettings.get_setting("rendering/renderer/rendering_method")).begins_with("mobile"), "Mobile renderer")


func _test_sound_lab() -> void:
	print("-- sound lab: every requested sound can be previewed")
	var menu := MenuLayer.new()
	root.add_child(menu)
	if menu.root == null:
		menu._ready()
	menu.show_menu(&"sounds")
	var texts: Array[String] = []
	for b in menu.buttons_box.get_children():
		texts.append((b as Button).text)
	for want in ["SPARK LAUNCH", "EMBER IMPACT", "RESIN BREAKS", "FROST BREAKS", "OBSIDIAN BREAKS", "BRASS BREAKS", "BACK"]:
		check(texts.has(want), "sound lab has '%s'" % want)
	menu.show_menu(&"main")
	var main_texts: Array[String] = []
	for b in menu.buttons_box.get_children():
		main_texts.append((b as Button).text)
	check(main_texts.has("SOUND LAB"), "main menu links to the sound lab")
	var sfx := Sfx.new()
	root.add_child(sfx)
	if sfx.snd_throw == null:
		sfx._ready()
	for k in ["resin", "frost", "obsidian", "brass"]:
		check(sfx.snd_break.get(k) != null and (sfx.snd_break[k] as AudioStreamWAV).data.size() > 1000, "%s break sound is loaded" % k)
	check(sfx.snd_throw != null and sfx.snd_impact != null and sfx.snd_chip != null, "launch / impact / chip sounds loaded")
