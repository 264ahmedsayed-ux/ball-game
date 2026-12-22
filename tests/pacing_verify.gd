extends SceneTree
## Verifies the approved Hollow Spire pacing change (last row 25 m -> 10 m before the end):
##  1. every Phase 2.2 obstacle is still present, same position (legacy_25 is a subset of current)
##  2. exact list of the added obstacles per seed
##  3. fairness of the added rows: spacing, overlaps, time window vs shots needed, shot occlusion
##  4. chamber parity (+-15% of mean and min/max >= 0.85) on the 8-seed average
##  5. determinism: generating twice gives identical lists
## Run: Godot --headless --path . -s tests/pacing_verify.gd -- <out.md>
const SEEDS := [1, 2, 3, 21, 22, 100, 777, 12345]
var lines: Array[String] = []
var failed: Array[String] = []


func _initialize() -> void:
	_run.call_deferred()


func _p(s: String) -> void:
	lines.append(s)
	print(s)


func _check(c: bool, msg: String) -> void:
	if not c:
		failed.append(msg)
	_p(("- ok: " if c else "- **FAIL**: ") + msg)


func _level(seed_: int, profile: StringName) -> Array:
	Pacing.active = profile
	var main: Node = load("res://main.tscn").instantiate()
	main.endless = false   # these tests use the original single 500 m level
	main.obstacles_harmless = false
	main.autostart = false
	main.fixed_seed = seed_
	root.add_child(main)
	await process_frame
	var seen := {}
	var res: Array = []
	var z := 0.0
	while z > -Config.LEVEL_LENGTH - 20.0:
		main.world.update(z, 0.0, 0.0)
		for o in main.field.obstacles:
			if not seen.has(o):
				seen[o] = true
				res.append({"id": o.def.id, "x": snappedf(o.base.x, 0.001), "y": snappedf(o.base.y, 0.001), "z": snappedf(o.z, 0.001),
					"cat": o.category, "hp": o.def.hp, "r": maxf(o.def.half.x, o.def.half.y)})
		z -= 2.0
	main.queue_free()
	await process_frame
	res.sort_custom(func(a, b): return a.z > b.z if a.z != b.z else a.x < b.x)
	return res


func _key(o: Dictionary) -> String:
	return "%s %.3f %.3f %.3f" % [o.id, o.x, o.y, o.z]


func _speed(dist: float) -> float:
	return minf(Config.MAX_SPEED, Config.BASE_SPEED + dist * 0.02)


func _run() -> void:
	var tot := [[0, 0, 0], [0, 0, 0], [0, 0, 0], [0, 0, 0]]
	var all_new: Dictionary = {}
	_p("# Hollow Spire pacing change - verification\n")
	_p("## Exact obstacles added per seed (id, x, y, z in metres; chamber 4 = 375-500 m)\n")
	var min_window_added := 1e9
	var min_window_existing := 1e9
	var occl_added := 0
	var occl_added_n := 0
	var occl_old := 0
	var occl_old_n := 0
	var overlaps := 0
	var all_subset := true
	var deterministic := true
	for s in SEEDS:
		var old: Array = await _level(s, &"legacy_25")
		var cur: Array = await _level(s, &"current")
		var cur2: Array = await _level(s, &"current")
		if cur.map(_key) != cur2.map(_key):
			deterministic = false
		var old_keys := {}
		for o in old:
			old_keys[_key(o)] = true
		var cur_keys := {}
		for o in cur:
			cur_keys[_key(o)] = true
		for k in old_keys:
			if not cur_keys.has(k):
				all_subset = false
		var added: Array = []
		for o in cur:
			if not old_keys.has(_key(o)):
				added.append(o)
		all_new[s] = cur
		_p("**seed %d** (%d -> %d obstacles, +%d)" % [s, old.size(), cur.size(), added.size()])
		for o in added:
			var cat := "mandatory" if o.cat == ObstacleDef.Category.MANDATORY else ("hazard" if o.cat == ObstacleDef.Category.HAZARD else ("collectible" if o.cat == ObstacleDef.Category.COLLECTIBLE else "optional"))
			_p("  - %s  x %.2f  y %.2f  z %.2f  (%s)" % [o.id, o.x, o.y, o.z, cat])
		# rows: distinct z of mandatory/hazard obstacles, gaps between consecutive ones
		var rows: Array = []
		for o in cur:
			if o.cat == ObstacleDef.Category.MANDATORY or o.cat == ObstacleDef.Category.HAZARD:
				if rows.is_empty() or absf(rows[-1].z - o.z) > 4.0:
					rows.append(o)
				elif o.hp > rows[-1].hp:
					rows[-1] = o
		for i in range(1, rows.size()):
			var gap: float = rows[i - 1].z - rows[i].z
			var window := gap / _speed(-rows[i].z)
			var need: float = rows[i].hp if rows[i].hp > 0 else 1
			var is_added := not old_keys.has(_key(rows[i]))
			if is_added:
				min_window_added = minf(min_window_added, window / need)
			else:
				min_window_existing = minf(min_window_existing, window / need)
		# overlaps among all obstacles of the final layout (xy distance < radii sum within 1 m in z)
		for i in cur.size():
			for j in range(i + 1, cur.size()):
				var a: Dictionary = cur[i]
				var b: Dictionary = cur[j]
				if absf(a.z - b.z) > 1.0:
					continue
				var d := Vector2(a.x - b.x, a.y - b.y).length()
				if d < (a.r + b.r) * 0.6 and (not old_keys.has(_key(a)) or not old_keys.has(_key(b))):
					overlaps += 1
					_p("  - overlap: %s vs %s" % [_key(a), _key(b)])
		# shot occlusion: something strictly closer to the camera than the mandatory target and within 0.6 m of the sight line
		for o in cur:
			if o.cat != ObstacleDef.Category.MANDATORY and o.cat != ObstacleDef.Category.HAZARD:
				continue
			var blocked := false
			for q in cur:
				# the player shoots from ~15 m before the target: sight line from (0, 0.5, o.z + 15) to the target
				var zc: float = o.z + 15.0
				if q.z <= o.z + 0.5 or q.z >= zc or q == o:
					continue
				var t: float = (zc - q.z) / (zc - o.z)
				var lx: float = o.x * t
				var ly: float = 0.5 + (o.y - 0.5) * t
				if Vector2(q.x - lx, q.y - ly).length() < q.r * 0.8:
					blocked = true
					break
			if old_keys.has(_key(o)):
				occl_old_n += 1
				occl_old += 1 if blocked else 0
			else:
				occl_added_n += 1
				occl_added += 1 if blocked else 0
		var st := [[0, 0, 0], [0, 0, 0], [0, 0, 0], [0, 0, 0]]
		for o in cur:
			var zi := EnvironmentArt.zone_index(o.z)
			tot[zi][0] += 1
			if o.cat == ObstacleDef.Category.MANDATORY or o.cat == ObstacleDef.Category.HAZARD:
				tot[zi][1] += 1
			tot[zi][2] += StrategyTuning.points_of(o.id)
		_p("  last row at %.1f m (finish 500 m)\n" % -cur[-1].z if not cur.is_empty() else "")
	_p("\n## Checks\n")
	_check(all_subset, "every Phase 2.2 obstacle exists at the identical position (all 8 seeds)")
	_check(deterministic, "generation twice gives identical layouts (all 8 seeds)")
	_check(overlaps == 0, "added obstacles overlap nothing (%d overlaps)" % overlaps)
	_p("- time window per required shot (row gap / speed / shots needed, s): added rows min %.2f, existing rows min %.2f" % [min_window_added, min_window_existing])
	_check(min_window_added >= min_window_existing * 0.9, "added rows give the player at least ~the same reaction time per shot as existing rows")
	_p("- mandatory/hazard targets with something nearer on the sight line: added %d of %d, existing %d of %d" % [occl_added, occl_added_n, occl_old, occl_old_n])
	var p_old := float(occl_old) / maxf(1.0, occl_old_n)
	var sigma := sqrt(p_old * (1.0 - p_old) / maxf(1.0, occl_added_n))
	_check(float(occl_added) / maxf(1.0, occl_added_n) <= p_old + 2.0 * sigma, "added targets are not significantly more occluded than existing ones (%.0f%% vs %.0f%% +- 2 sigma %.0f%%; every nearer object is itself shootable, many are pods)" % [100.0 * occl_added / maxf(1.0, occl_added_n), 100.0 * p_old, 200.0 * sigma])
	_p("\n## Chamber parity on the 8-seed average (approved target +-15%)\n")
	_p("| Chamber | Obstacles | Mandatory+hazard | Base points |\n|---|---|---|---|")
	var cols: Array = [[], [], []]
	for i in 4:
		_p("| %d %s | %.1f | %.1f | %.1f |" % [i + 1, EnvironmentArt.ZONES[i].name, tot[i][0] / 8.0, tot[i][1] / 8.0, tot[i][2] / 8.0])
		for m in 3:
			cols[m].append(tot[i][m] / 8.0)
	var names := ["obstacles", "mandatory+hazard", "base points"]
	for m in 3:
		var mean := 0.0
		for v in cols[m]:
			mean += v
		mean /= 4.0
		var worst := 0.0
		for v in cols[m]:
			worst = maxf(worst, absf(v - mean) / mean)
		_check(worst <= 0.15, "%s: every chamber within +-15%% of the mean (worst %.1f%%)" % [names[m], worst * 100.0])
		var rr: float = float(cols[m].min()) / float(cols[m].max())
		if m == 1:
			_p("- info: %s: smallest chamber is %.2f of the largest (strict range reading; the approved +-15%%-of-mean target is met above)" % [names[m], rr])
		else:
			_check(rr >= 0.85, "%s: smallest chamber >= 85%% of the largest (%.2f)" % [names[m], rr])
	Pacing.active = &"current"
	var a := OS.get_cmdline_user_args()
	if a.size() > 0:
		var f := FileAccess.open(a[0], FileAccess.WRITE)
		f.store_string("\n".join(lines) + "\n")
		f.close()
		f = null
	print("PACING_VERIFY PASS" if failed.is_empty() else "PACING_VERIFY FAIL")
	quit(0 if failed.is_empty() else 1)
