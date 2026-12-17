extends SceneTree
## Headless unit tests for the obstacle system:
##   defs sanity, hit detection, damage states, InstanceBatch pooling, ObstacleField
##   batching/queries/culling, spawner fairness and solvability.
## Run: Godot --headless --path <project> -s tests/unit_tests.gd
## Exit code 0 = all passed.

const C := ObstacleDef.Category
const SH := ObstacleDef.Shape

var passed := 0
var failed: Array[String] = []
var assets: GameAssets
var field: ObstacleField
var skipped := 0
# Headless uses a dummy RenderingServer that stores no MultiMesh data, so read-back checks
# only mean something with a real renderer. Run windowed (no --headless) to include them.
var has_gpu := DisplayServer.get_name() != "headless"


func check(cond: bool, msg: String) -> void:
	if cond:
		passed += 1
	else:
		failed.append(msg)
		print("  FAIL: ", msg)


func _initialize() -> void:
	assets = GameAssets.new()
	assets.build()
	_test_defs()
	_test_hit_detection()
	_test_damage_states()
	_test_batch_pooling()
	_test_field_batching()
	_test_field_queries()
	_test_spawner_fairness()
	print("renderer: %s%s" % [DisplayServer.get_name(), "" if has_gpu else "  (MultiMesh read-back checks SKIPPED: %d)" % skipped])
	print("unit tests: %d checks passed, %d failed" % [passed, failed.size()])
	for f in failed:
		print("  - ", f)
	print("UNIT_TESTS PASS" if failed.is_empty() else "UNIT_TESTS FAIL")
	quit(0 if failed.is_empty() else 1)


func _new_field() -> ObstacleField:
	var f := ObstacleField.new()
	f.setup(assets)
	root.add_child(f)
	return f


# ------------------------------------------------------------------ defs

func _test_defs() -> void:
	print("-- defs")
	var defs := ObstacleDefs.all()
	check(defs.size() >= 9, "at least 9 obstacle archetypes (got %d)" % defs.size())
	var cats := {}
	for d: ObstacleDef in defs:
		cats[d.category] = true
		check(d.purpose != "", "%s documents its gameplay purpose" % d.id)
		check(d.hp >= 1, "%s hp >= 1" % d.id)
		check(assets.meshes.has(d.mesh_kind), "%s mesh kind '%s' exists" % [d.id, d.mesh_kind])
		check(d.visual == &"pod" or assets.solid_mats.has(d.visual), "%s visual '%s' has a material" % [d.id, d.visual])
		check(assets.frag_styles.has(d.frag_style) or assets.frag_styles.has(String(d.frag_style) + "0"), "%s fragment style '%s' exists" % [d.id, d.frag_style])
		check(d.frag_n > 0, "%s has fragments" % d.id)
		if d.category == C.HAZARD:
			check(d.warn, "%s hazard shows a warning indicator" % d.id)
			check(d.penalty > 0, "%s hazard has a penalty" % d.id)
			check(d.hp <= 3, "%s hazard can be destroyed (hp %d)" % [d.id, d.hp])
		if d.category == C.MANDATORY:
			check(d.hp <= 3, "%s mandatory obstacle is breakable (hp %d)" % [d.id, d.hp])
		if d.category == C.OPTIONAL or d.category == C.COLLECTIBLE:
			check(d.reward_ammo > 0, "%s reward obstacle pays ammo" % d.id)
	for c in [C.MANDATORY, C.OPTIONAL, C.HAZARD, C.COLLECTIBLE]:
		check(cats.has(c), "category %d has at least one archetype" % c)
	# distinct purposes: no two archetypes share a purpose text
	var seen := {}
	for d: ObstacleDef in defs:
		check(not seen.has(d.purpose), "%s has a unique purpose" % d.id)
		seen[d.purpose] = true
	# motion coverage required by the brief
	var motions := {}
	for d: ObstacleDef in defs:
		motions[d.motion] = true
	for m in [ObstacleDef.Motion.SLIDE, ObstacleDef.Motion.SWING, ObstacleDef.Motion.ROTATE, ObstacleDef.Motion.PULSE]:
		check(motions.has(m), "motion type %d is used by some archetype" % m)


# ------------------------------------------------------------------ hit detection

func _obs(id: StringName, x := 0.0, y := 0.0, z := -10.0) -> Obstacle:
	return Obstacle.new(ObstacleDefs.get_def(id), x, y, z)


func _test_hit_detection() -> void:
	print("-- hit detection")
	# axis-aligned slab: frost pane half 0.95
	var p := _obs(&"frost_pane", 2.0, 1.0)
	check(p.touches_point(2.0, 1.0, 0.0), "slab: centre hits")
	check(p.touches_point(2.9, 1.0, 0.0), "slab: inside right edge")
	check(not p.touches_point(3.0, 1.0, 0.0), "slab: just outside right edge")
	check(p.touches_point(3.0, 1.0, 0.2), "slab: ball radius grows the shape")
	check(not p.touches_point(2.0, 2.1, 0.0), "slab: above misses")
	check(p.touches_point(2.94, 1.94, 0.0), "slab: inside corner")
	check(not p.touches_point(3.1, 2.1, 0.0), "slab: outside corner misses")
	# rotated bar (prism spinner half 1.25 x 0.2)
	var s := _obs(&"prism_spinner")
	s.rot = 0.0
	check(s.touches_point(1.2, 0.0, 0.0), "bar 0deg: reaches along x")
	check(not s.touches_point(0.0, 0.6, 0.0), "bar 0deg: thin in y")
	s.rot = PI * 0.5
	check(s.touches_point(0.0, 1.2, 0.0), "bar 90deg: reaches along y")
	check(not s.touches_point(0.6, 0.0, 0.0), "bar 90deg: thin in x")
	s.rot = PI * 0.25
	check(s.touches_point(0.8, 0.8, 0.0), "bar 45deg: reaches along the diagonal")
	check(not s.touches_point(0.8, -0.8, 0.0), "bar 45deg: misses the other diagonal")
	# sphere (pulse bloom) honours the pulsing scale
	var b := _obs(&"pulse_bloom", -1.0, 0.0)
	b.scl = 1.0
	var r0 := b.current_radius()
	check(b.touches_point(-1.0 + r0 - 0.01, 0.0, 0.0), "sphere: inside radius")
	check(not b.touches_point(-1.0 + r0 + 0.05, 0.0, 0.0), "sphere: outside radius")
	b.scl = 1.3
	check(b.touches_point(-1.0 + r0 * 1.3 - 0.02, 0.0, 0.0), "sphere: grows with pulse scale")
	# segment vs sphere
	var m := _obs(&"ember_mine", 0.0, 0.0, -10.0)
	m.scl = 1.0
	check(m.segment_hit_sphere(Vector3(0, 0, -8), Vector3(0, 0, -12), 0.2) != null, "segment: straight through")
	check(m.segment_hit_sphere(Vector3(0.3, 0, -8), Vector3(0.3, 0, -12), 0.2) != null, "segment: off-centre within radius")
	check(m.segment_hit_sphere(Vector3(3, 0, -8), Vector3(3, 0, -12), 0.2) == null, "segment: far miss")
	check(m.segment_hit_sphere(Vector3(0, 0, -5), Vector3(0, 0, -8), 0.2) == null, "segment: stops short")
	check(m.segment_hit_sphere(Vector3(0, 0, -8), Vector3(0, 0, -8.0), 0.2) == null, "segment: zero length far away")
	# a fast ball must not tunnel through a thin sphere: segment covers the whole step
	check(m.segment_hit_sphere(Vector3(0, 0, -9.9 + 1.5), Vector3(0, 0, -10.1 - 1.5), 0.2) != null, "segment: long step does not tunnel")
	# every archetype: the centre point is inside its own shape (unless it has a hole by design)
	for d: ObstacleDef in ObstacleDefs.all():
		var o := Obstacle.new(d, 0.0, 0.0, -5.0)
		if d.motion == ObstacleDef.Motion.STATIC or d.motion == ObstacleDef.Motion.BOB:
			check(o.touches_point(0.0, 0.0, 0.0), "%s contains its own centre" % d.id)


func _test_damage_states() -> void:
	print("-- multi-hit damage states")
	var o := _obs(&"obsidian_slab")
	check(o.hp == 3 and o.max_hp == 3, "obsidian starts with 3 hp")
	check(is_equal_approx(o.damage_ratio(), 0.0), "state 0 is undamaged")
	check(not o.take_hit(), "hit 1 does not destroy")
	check(is_equal_approx(o.damage_ratio(), 1.0 / 3.0), "state 1 = 0.33")
	check(o.flash > 0.9, "hit sets the white flash")
	check(not o.take_hit(), "hit 2 does not destroy")
	check(is_equal_approx(o.damage_ratio(), 2.0 / 3.0), "state 2 = 0.67")
	check(o.take_hit(), "hit 3 destroys")
	var f := _obs(&"frost_pane")
	check(f.take_hit(), "single-hit pane breaks on the first hit")
	var pend := _obs(&"brass_pendulum")
	check(pend.max_hp == 2 and not pend.take_hit() and pend.take_hit(), "pendulum takes exactly 2 hits")
	# motion stays inside its declared range over a full cycle
	var sl := _obs(&"slider_gate")
	var lo := 1e9
	var hi := -1e9
	for k in 400:
		sl.update(k * 0.05, 0.05, 0.0)
		lo = minf(lo, sl.pos.x)
		hi = maxf(hi, sl.pos.x)
	check(lo >= -sl.def.amp - 0.001 and hi <= sl.def.amp + 0.001, "slider stays within +-amp")
	check(hi - lo > sl.def.amp * 1.8, "slider covers its range")
	var pe := _obs(&"brass_pendulum", 0.0, 2.9)
	for k in 400:
		pe.update(k * 0.05, 0.05, 0.0)
		check(absf(pe.pos.distance_to(pe.base) - pe.def.rope) < 0.001, "pendulum bob stays on its rope")
		if k > 5:
			break
	var bl := _obs(&"pulse_bloom")
	for k in 200:
		bl.update(k * 0.05, 0.05, 0.0)
		check(bl.scl > 0.5 and bl.scl < 1.6, "bloom pulse scale in range")
		if k > 3:
			break


# ------------------------------------------------------------------ InstanceBatch

func _test_batch_pooling() -> void:
	print("-- InstanceBatch pooling")
	var b := InstanceBatch.new()
	root.add_child(b)
	var mesh := BoxMesh.new()
	b.setup(mesh, StandardMaterial3D.new(), 32, true, true, false)
	var hs := []
	for i in 32:
		var h := b.alloc()
		check(h >= 0, "alloc %d succeeds" % i)
		hs.append(h)
		b.set_xform(h, Transform3D(Basis.IDENTITY, Vector3(h, 0, 0)))
		b.set_color(h, Color(h / 32.0, 0, 0))
		b.set_custom(h, Color(h, 0, 0, 0))
	check(b.count == 32 and b.multimesh.visible_instance_count == 32, "count and visible_instance_count match when full")
	check(b.alloc() == -1, "alloc on a full batch returns -1")
	var handles := {}
	for h in hs:
		handles[h] = true
	check(handles.size() == 32, "all handles are unique")

	# release in the middle: swap-remove must keep every other handle's data intact
	b.release(hs[5])
	b.release(hs[0])
	b.release(hs[30])
	check(b.count == 29 and b.multimesh.visible_instance_count == 29, "count after 3 releases")
	check(not b.is_live(hs[5]) and not b.is_live(hs[0]) and not b.is_live(hs[30]), "released handles are dead")
	var ok := true
	for h in hs:
		if not b.is_live(h):
			continue
		if absf(b.get_xform(h).origin.x - h) > 0.001:
			ok = false
		if absf(b.multimesh.get_instance_color(b._slot_of[h]).r - h / 32.0) > 0.01:
			ok = false
		if absf(b.multimesh.get_instance_custom_data(b._slot_of[h]).r - h) > 0.001:
			ok = false
	if has_gpu:
		check(ok, "surviving instances keep transform, colour and custom data after compaction")
	else:
		skipped += 1
	b.release(hs[5])   # double release must be a no-op
	check(b.count == 29, "double release is ignored")
	b.release(-1)
	b.release(999)
	check(b.count == 29, "invalid handles are ignored")

	# recycled handles are reused: churn never exceeds capacity or leaks slots
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var live: Array = []
	for h in hs:
		if b.is_live(h):
			live.append(h)
	var max_handle := 0
	for step in 5000:
		if live.size() > 0 and (rng.randf() < 0.5 or live.size() >= 32):
			var k := rng.randi() % live.size()
			b.release(live[k])
			live.remove_at(k)
		else:
			var h := b.alloc()
			if h >= 0:
				live.append(h)
				max_handle = maxi(max_handle, h)
				b.set_xform(h, Transform3D(Basis.IDENTITY, Vector3(h, 0, 0)))
	check(max_handle < 32, "handles stay below capacity under churn (max %d)" % max_handle)
	check(b.count == live.size(), "count equals live handles after churn")
	var ok2 := true
	for h in live:
		if not b.is_live(h) or absf(b.get_xform(h).origin.x - h) > 0.001:
			ok2 = false
	if has_gpu:
		check(ok2, "every live handle still maps to its own data after 5000 random ops")
	else:
		skipped += 1
	var slots := {}
	for h in live:
		slots[b._slot_of[h]] = true
	check(slots.size() == live.size(), "live handles occupy distinct slots")
	var contiguous := true
	for s in slots:
		if s >= b.count:
			contiguous = false
	check(contiguous, "live slots are contiguous [0, count)")


# ------------------------------------------------------------------ ObstacleField

func _test_field_batching() -> void:
	print("-- ObstacleField batching")
	field = _new_field()
	var ids: Array[StringName] = []
	for d: ObstacleDef in ObstacleDefs.all():
		ids.append(d.id)
	var spawned: Array[Obstacle] = []
	for i in ids.size() * 4:
		var o := field.spawn(ids[i % ids.size()], randf_range(-5, 5), randf_range(-2, 2), -10.0 - i * 3.0)
		check(o != null, "spawn %s" % ids[i % ids.size()])
		if o != null:
			spawned.append(o)
	# batches are shared per visual key: far fewer than obstacles
	check(field.batch_count() <= 12, "obstacles share batches (%d batches for %d obstacles)" % [field.batch_count(), spawned.size()])
	# sorted by z descending (nearest first)
	var sorted_ok := true
	for i in range(1, field.obstacles.size()):
		if field.obstacles[i].z > field.obstacles[i - 1].z:
			sorted_ok = false
	check(sorted_ok, "obstacles are z-sorted")
	# every obstacle has a live handle; batch live counts match the obstacles using them
	var per_visual := {}
	for o in field.obstacles:
		check(field._batches[o.def.visual].is_live(o.h_main), "%s has a live main handle" % o.def.id)
		per_visual[o.def.visual] = per_visual.get(o.def.visual, 0) + 1
		if o.def.warn:
			check(o.h_warn >= 0, "%s has a warning strip" % o.def.id)
		if o.def.motion == ObstacleDef.Motion.SWING:
			check(o.h_rope >= 0, "%s has a rope" % o.def.id)
	for key in per_visual:
		check(field._batches[key].count == per_visual[key], "batch '%s' live count %d == obstacles %d" % [key, field._batches[key].count, per_visual[key]])
	# rendered transform equals the obstacle's pose
	var pose_ok := true
	for o in field.obstacles:
		var org: Vector3 = field._batches[o.def.visual].get_xform(o.h_main).origin
		if absf(org.x - o.pos.x) > 0.01 or absf(org.y - o.pos.y) > 0.01 or absf(org.z - o.z) > 0.01:
			pose_ok = false
	if has_gpu:
		check(pose_ok, "batch transforms match obstacle poses")
	else:
		skipped += 1
	# remove returns handles to the pool
	var before: int = field._batches[&"frost"].count
	var victim: Obstacle = null
	for o in field.obstacles:
		if o.def.visual == &"frost":
			victim = o
			break
	field.remove(victim)
	check(field._batches[&"frost"].count == before - 1, "remove frees the batch slot")
	check(victim.h_main == -1, "removed obstacle has no handle")
	field.remove(victim)   # idempotent
	check(field._batches[&"frost"].count == before - 1, "double remove is ignored")
	# overfilling a batch drops spawns instead of crashing
	var f2 := _new_field()
	var dropped_seen := false
	for i in ObstacleField.BATCH_CAP + 10:
		if f2.spawn(&"frost_pane", 0.0, 0.0, -10.0 - i) == null:
			dropped_seen = true
	check(dropped_seen and f2.dropped_total == 10, "a full batch drops spawns and counts them (%d)" % f2.dropped_total)
	check(f2.obstacles.size() == ObstacleField.BATCH_CAP, "no more than the capacity is alive")
	# churn: spawn/cull cycle never leaks
	var f3 := _new_field()
	var cam_z := 0.0
	for step in 400:
		cam_z -= 1.5
		f3.spawn(&"frost_pane", 0.0, 0.0, cam_z - 40.0)
		f3.spawn(&"brass_pendulum", 0.0, 2.9, cam_z - 45.0)
		f3.update(cam_z, step * 0.05, 0.05)
	check(f3.dropped_total == 0, "long run with culling never fills a batch")
	check(f3.obstacles.size() < 80, "culling keeps the live set small (%d)" % f3.obstacles.size())
	var frost_alive := 0
	for o in f3.obstacles:
		if o.def.id == &"frost_pane":
			frost_alive += 1
	check(f3._batches[&"frost"].count == frost_alive, "batch count follows the live set after culling (%d)" % frost_alive)


func _test_field_queries() -> void:
	print("-- ObstacleField queries")
	var f := _new_field()
	var rng := RandomNumberGenerator.new()
	rng.seed = 99
	for i in 120:
		f.spawn(&"frost_pane", rng.randf_range(-5, 5), 0.0, -rng.randf_range(5.0, 300.0))
	var mismatches := 0
	for trial in 200:
		var a := -rng.randf_range(0.0, 300.0)
		var b := a - rng.randf_range(0.0, 40.0)
		var margin := rng.randf_range(0.0, 1.5)
		var fast: Array[Obstacle] = f.between(a, b, margin).duplicate()
		var brute := 0
		for o in f.obstacles:
			if o.z <= a + margin and o.z >= b - margin:
				brute += 1
		if brute != fast.size():
			mismatches += 1
	check(mismatches == 0, "between() equals brute force on 200 random ranges (%d mismatches)" % mismatches)
	# camera hits: only the plane crossing inside the shape counts
	var f2 := _new_field()
	f2.spawn(&"frost_pane", 0.0, 0.0, -10.0, 0.0, 0, C.MANDATORY)
	f2.spawn(&"frost_pane", 4.0, 0.0, -10.0, 0.0, 0, C.OPTIONAL)
	f2.spawn(&"seed_pod", 0.0, 0.0, -10.0)
	check(f2.camera_hits(-9.5, Vector3(0, 0, -10.5)).size() == 1, "camera crossing at x=0 hits only the centre pane (pods and off-path panes ignored)")
	check(f2.camera_hits(-9.5, Vector3(0, 3.0, -10.5)).size() == 0, "camera flying over the pane misses")
	check(f2.camera_hits(-10.5, Vector3(0, 0, -11.0)).size() == 0, "camera already past the plane does not hit")
	# update() culls what is behind the camera
	f2.update(-2.0, 0.0, 0.016)
	check(f2.obstacles.size() == 3, "nothing is culled while ahead of the camera")
	f2.update(-20.0, 0.0, 0.016)
	check(f2.obstacles.is_empty(), "everything behind the camera is released")


# ------------------------------------------------------------------ spawner fairness / solvability

## Does the obstacle block the camera path (x=0, y=0, radius .15) at any point of its motion cycle?
func _blocks_path(o: Obstacle) -> bool:
	var period := 12.0   # long enough to cover every motion's cycle for the speeds in use
	var t := 0.0
	while t < period:
		o.update(t, 0.05, 0.0)
		if o.touches_point(0.0, 0.0, 0.15):
			return true
		t += 0.05
	return false


func _test_spawner_fairness() -> void:
	print("-- spawner fairness and solvability")
	var seeds := 40
	var rows_total := 0
	var worst_window_need := 0
	var worst_total_need := 0
	var min_income_ratio := 1e9
	var first_seen := {}   # archetype -> smallest distance it ever appeared at
	var overlap_bad := 0
	var bounds_bad := 0
	var opt_block_bad := 0
	var unbreakable := 0
	var min_gap := 1e9
	var unlocks := {}
	for p in ObstacleSpawner.PATTERNS:
		unlocks[p.fn] = p.unlock
	for sd in seeds:
		var f := _new_field()
		var rng := RandomNumberGenerator.new()
		rng.seed = 1000 + sd
		var sp := ObstacleSpawner.new(f, rng)
		# the same cadence as World: a row every 12..18 m
		var z := -30.0
		while -z < Config.LEVEL_LENGTH:
			sp.spawn_row(z)
			rows_total += 1
			z -= rng.randf_range(12.0, 18.0)
		var blockers: Array[Obstacle] = []
		var income := 0.0
		for o in f.obstacles:
			var d := o.def
			first_seen[d.id] = minf(first_seen.get(d.id, 1e9), -o.z)
			# inside the tunnel
			var ext_x := d.half.x if d.shape == SH.SPHERE else maxf(d.half.x, d.half.y)
			if absf(o.base.x) + (d.half.x if d.motion != ObstacleDef.Motion.ROTATE else d.half.x) > Config.TUNNEL_W / 2.0 + 0.01 and d.motion != ObstacleDef.Motion.SLIDE:
				bounds_bad += 1
			if absf(o.base.y) > Config.TUNNEL_H / 2.0 + 0.01:
				bounds_bad += 1
			var blocks := _blocks_path(Obstacle.new(d, o.base.x, o.base.y, o.z, o.phase))
			if o.category == C.OPTIONAL and blocks:
				opt_block_bad += 1
			if (o.category == C.MANDATORY or o.category == C.HAZARD) and blocks:
				blockers.append(o)
				if d.hp > 3:
					unbreakable += 1
			if o.category == C.MANDATORY and not blocks and d.id == &"frost_pane" and o.base.x == 0.0:
				pass
			income += float(d.reward_ammo) if (o.category == C.OPTIONAL or o.category == C.COLLECTIBLE) else 0.0
		# shots needed to clear the whole path, and the worst 100 m window
		var need_total := 0
		for o in blockers:
			need_total += o.def.hp
		worst_total_need = maxi(worst_total_need, need_total)
		for start in range(0, int(Config.LEVEL_LENGTH) - 100, 20):
			var need := 0
			for o in blockers:
				if -o.z >= start and -o.z < start + 100:
					need += o.def.hp
			worst_window_need = maxi(worst_window_need, need)
		# spacing between consecutive blockers (reaction time at base speed)
		blockers.sort_custom(func(a, b): return a.z > b.z)
		for i in range(1, blockers.size()):
			min_gap = minf(min_gap, blockers[i - 1].z - blockers[i].z)
		# overlaps between solid (non-pod) obstacles at nearly the same depth
		var solids: Array[Obstacle] = []
		for o in f.obstacles:
			if o.def.visual != &"pod" and o.def.motion == ObstacleDef.Motion.STATIC:
				solids.append(o)
		for i in solids.size():
			for j in range(i + 1, solids.size()):
				var a: Obstacle = solids[i]
				var b: Obstacle = solids[j]
				if absf(a.z - b.z) < 0.5 and absf(a.base.x - b.base.x) < (a.def.half.x + b.def.half.x) * 0.9 \
						and absf(a.base.y - b.base.y) < (a.def.half.y + b.def.half.y) * 0.9:
					overlap_bad += 1
		# solvability: perfect-aim ammo budget over the whole level. Start ammo + the reward
		# income of obstacles that cost one shot each must cover the shots the path needs.
		var budget := float(Config.START_BALLS) + income * 0.5   # assume only half the rewards are collected
		min_income_ratio = minf(min_income_ratio, budget / maxf(1.0, float(need_total)))
		f.queue_free()
	print("   rows=%d  worst whole-level need=%d shots  worst 100 m window=%d shots  min blocker gap=%.1f m" % [
		rows_total, worst_total_need, worst_window_need, min_gap])
	print("   min budget/need ratio (start ammo + 50%% of rewards) = %.2f" % min_income_ratio)
	check(unbreakable == 0, "every path-blocking obstacle is breakable (hp <= 3): %d violations" % unbreakable)
	check(opt_block_bad == 0, "optional rewards never block the centre path: %d violations" % opt_block_bad)
	check(bounds_bad == 0, "everything spawns inside the tunnel: %d violations" % bounds_bad)
	check(overlap_bad == 0, "no overlapping solid obstacles: %d violations" % overlap_bad)
	check(min_gap >= 8.0, "blockers are at least 8 m apart (%.1f m = %.1f s at base speed)" % [min_gap, min_gap / Config.BASE_SPEED])
	check(worst_window_need <= 40, "no 100 m window needs more than 40 shots (%d)" % worst_window_need)
	check(min_income_ratio >= 1.0, "level is solvable with perfect aim: budget/need >= 1.0 (worst %.2f)" % min_income_ratio)
	# unlock distances respected
	var unlock_for := {
		&"resin_wall": 40.0, &"slider_gate": 70.0, &"obsidian_slab": 130.0,
		&"ember_mine": 170.0, &"brass_pendulum": 230.0, &"prism_spinner": 55.0, &"pulse_bloom": 30.0}
	for id in unlock_for:
		check(first_seen.get(id, 1e9) >= unlock_for[id] - 3.01,   # a few patterns place extras up to 3 m ahead of the row
			"%s never appears before its unlock distance %.0f m (first %.0f m)" % [id, unlock_for[id], first_seen.get(id, 1e9)])
	for d: ObstacleDef in ObstacleDefs.all():
		check(first_seen.has(d.id), "%s appears somewhere in %d generated levels" % [d.id, seeds])
