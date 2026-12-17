extends RefCounted
## Phase 4 chunk format, Step 4: VALIDATOR.
##
## Pure functions over plain data. Three levels:
##   validate_chunk(chunk)                 one chunk in isolation (authoring check)
##   validate_layout(placed, opts)         any flat list of placed obstacles (geometry + timing)
##   validate_sequence(chunks, seed, opts) an ordered run of chunks assembled with a level seed
## Every result is {ok: bool, issues: [{code, severity, msg, ...}], ...}. "error" issues make ok false;
## "warning" issues never do. Issue codes are stable strings (listed in the Step 4 report).
##
## Step 6 policy: filler_cap and ammo_floor are WARNINGS (approved decisions); they never reject.
##
## Interpretation notes (approved constraints are in chunk_schema.gd / chunk_budgets.gd):
##  * Reaction window of a threat group = gap to the previous path-blocking threat group (metres)
##    / speed (m/s) / shots needed for the group. It must be >= 0.25 s (provisional, approved).
##  * Speed is the highest REACHABLE speed at that place: a chunk checked alone uses the speed at the end
##    of the latest chamber it may appear in; a placed layout uses the speed at the group's own distance
##    (speed = 8 + 0.02 x distance, the only speed there is at that distance), or a flat stress speed.
##  * The +-15 percent budget tolerance is NOT applied here; it belongs to ChunkBudgets.aggregate and
##    works on eight-seed averages.

const Schema := preload("res://scripts/generation/chunk_schema.gd")
const Format := preload("res://scripts/generation/chunk_format.gd")
const Budgets := preload("res://scripts/generation/chunk_budgets.gd")


static func _issue(code: String, msg: String, extra: Dictionary = {}) -> Dictionary:
	var d := {"code": code, "severity": "error", "msg": msg}
	d.merge(extra)
	return d


static func _warn(code: String, msg: String, extra: Dictionary = {}) -> Dictionary:
	var d := _issue(code, msg, extra)
	d.severity = "warning"
	return d


static func errors(issues: Array) -> Array:
	return issues.filter(func(i): return i.severity == "error")


static func codes(issues: Array) -> Array:
	var out: Array = []
	for i in issues:
		if i.code not in out:
			out.append(i.code)
	out.sort()
	return out


# ---- structure ----------------------------------------------------------------------------
static func _is_num(v) -> bool:
	return (typeof(v) == TYPE_INT) or (typeof(v) == TYPE_FLOAT and is_finite(v))


static func _is_int(v) -> bool:
	return typeof(v) == TYPE_INT or (typeof(v) == TYPE_FLOAT and is_finite(v) and v == floorf(v))


## Shape and type of the raw data. A chunk that fails this is not normalised or checked further.
static func structure_issues(chunk) -> Array:
	var out: Array = []
	if typeof(chunk) != TYPE_DICTIONARY:
		return [_issue("bad_type", "a chunk must be a Dictionary")]
	for k in Schema.CHUNK_KEYS:
		if not chunk.has(k):
			out.append(_issue("missing_key", "missing key '%s'" % k, {"key": k}))
	for k in chunk:
		if String(k) not in Schema.CHUNK_KEYS:
			out.append(_issue("unknown_key", "unknown key '%s'" % k, {"key": String(k)}))
	if not out.is_empty():
		return out
	for k in ["length", "unlock_m", "entry_clearance", "exit_clearance", "lane_offset_max"]:
		if not _is_num(chunk[k]):
			out.append(_issue("bad_type", "'%s' must be a finite number" % k, {"key": k}))
	for k in ["format_version", "difficulty"]:
		if not _is_int(chunk[k]):
			out.append(_issue("bad_type", "'%s' must be an integer" % k, {"key": k}))
	for k in ["id", "role"]:
		if typeof(chunk[k]) != TYPE_STRING:
			out.append(_issue("bad_type", "'%s' must be a string" % k, {"key": k}))
	if typeof(chunk.mirrorable) != TYPE_BOOL:
		out.append(_issue("bad_type", "'mirrorable' must be a bool", {"key": "mirrorable"}))
	if typeof(chunk.chambers) != TYPE_ARRAY or not (chunk.chambers as Array).all(func(c): return _is_int(c)):
		out.append(_issue("bad_type", "'chambers' must be an Array of integers", {"key": "chambers"}))
	if typeof(chunk.tags) != TYPE_ARRAY or not (chunk.tags as Array).all(func(t): return typeof(t) == TYPE_STRING):
		out.append(_issue("bad_type", "'tags' must be an Array of strings", {"key": "tags"}))
	if typeof(chunk.declared) != TYPE_DICTIONARY:
		out.append(_issue("bad_type", "'declared' must be a Dictionary", {"key": "declared"}))
	else:
		for k in Schema.DECLARED_KEYS:
			if not chunk.declared.has(k):
				out.append(_issue("missing_key", "declared is missing '%s'" % k, {"key": "declared." + k}))
			elif not _is_num(chunk.declared[k]):
				out.append(_issue("bad_type", "declared.%s must be a finite number" % k, {"key": "declared." + k}))
		for k in chunk.declared:
			if String(k) not in Schema.DECLARED_KEYS:
				out.append(_issue("unknown_key", "unknown declared key '%s'" % k, {"key": "declared." + String(k)}))
	if typeof(chunk.obstacles) != TYPE_ARRAY:
		out.append(_issue("bad_type", "'obstacles' must be an Array", {"key": "obstacles"}))
	else:
		for i in (chunk.obstacles as Array).size():
			out.append_array(_obstacle_structure(chunk.obstacles[i], i))
	return out


static func _obstacle_structure(o, i: int) -> Array:
	var out: Array = []
	if typeof(o) != TYPE_DICTIONARY:
		return [_issue("bad_type", "obstacle %d must be a Dictionary" % i, {"index": i})]
	for k in ["archetype", "x", "y", "z"]:
		if not o.has(k):
			out.append(_issue("missing_key", "obstacle %d is missing '%s'" % [i, k], {"index": i, "key": k}))
	for k in o:
		if String(k) not in Schema.OBSTACLE_KEYS:
			out.append(_issue("unknown_key", "obstacle %d has unknown key '%s'" % [i, k], {"index": i, "key": String(k)}))
	if not out.is_empty():
		return out
	if typeof(o.archetype) != TYPE_STRING:
		out.append(_issue("bad_type", "obstacle %d archetype must be a string" % i, {"index": i}))
	for k in ["x", "y", "z"]:
		if not _is_num(o[k]):
			out.append(_issue("bad_type", "obstacle %d %s must be a finite number" % [i, k], {"index": i}))
	if o.has("category") and typeof(o.category) != TYPE_STRING:
		out.append(_issue("bad_type", "obstacle %d category must be a string" % i, {"index": i}))
	if o.has("phase") and not _is_num(o.phase):
		out.append(_issue("bad_type", "obstacle %d phase must be a finite number" % i, {"index": i}))
	if o.has("tint") and not _is_int(o.tint):
		out.append(_issue("bad_type", "obstacle %d tint must be an integer" % i, {"index": i}))
	if o.has("lane_locked") and typeof(o.lane_locked) != TYPE_BOOL:
		out.append(_issue("bad_type", "obstacle %d lane_locked must be a bool" % i, {"index": i}))
	return out


# ---- shared geometry ----------------------------------------------------------------------
## Bounds, path rules and overlaps for a list of obstacles with known archetypes.
static func geometry_issues(obs: Array, label: String = "") -> Array:
	var out: Array = []
	for i in obs.size():
		var o: Dictionary = obs[i]
		var a := Schema.archetype(String(o.archetype))
		if a.is_empty():
			continue
		if not Schema.in_tunnel(o):
			out.append(_issue("out_of_bounds", "%s#%d %s leaves the tunnel at x=%.2f y=%.2f" % [label, i, o.archetype, o.x, o.y],
				{"index": i}))
		var cat := Schema.effective_category(o)
		var blocks := Schema.blocks_path(o)
		if (cat == Schema.CAT_MANDATORY or cat == Schema.CAT_HAZARD) and not blocks:
			out.append(_issue("threat_off_path", "%s#%d %s is %s but never touches the camera lane" % [label, i, o.archetype, cat],
				{"index": i}))
		if cat == Schema.CAT_OPTIONAL and blocks:
			out.append(_issue("optional_blocks_path", "%s#%d optional %s blocks the camera lane" % [label, i, o.archetype],
				{"index": i}))
	# overlaps: sweep along z (sorted copy of indices), the deepest extent is under 1 m
	var idx: Array = range(obs.size())
	idx.sort_custom(func(p, q): return float(obs[p].z) < float(obs[q].z))
	for ai in idx.size():
		var a_o: Dictionary = obs[idx[ai]]
		if Schema.archetype(String(a_o.archetype)).is_empty():
			continue
		for bi in range(ai + 1, idx.size()):
			var b_o: Dictionary = obs[idx[bi]]
			if float(b_o.z) - float(a_o.z) >= 2.0:
				break
			if Schema.archetype(String(b_o.archetype)).is_empty():
				continue
			if Schema.overlaps(a_o, b_o):
				out.append(_issue("overlap", "%s#%d %s overlaps #%d %s (full travel considered)" % [label, idx[ai], a_o.archetype, idx[bi], b_o.archetype],
					{"a": idx[ai], "b": idx[bi]}))
	# filler wall cap: optional frost panes sharing one z
	var fillers: Array = []
	for o in obs:
		if String(o.archetype) == "frost_pane" and Schema.effective_category(o) == Schema.CAT_OPTIONAL:
			fillers.append(float(o.z))
	fillers.sort()
	var start := 0
	for end in fillers.size():
		while fillers[end] - fillers[start] > Schema.GROUP_Z:
			start += 1
		if end - start + 1 > Schema.MAX_FILLER_PER_WALL:
			out.append(_issue("filler_wall_cap", "%s more than %d filler panes in one wall near z=%.1f" % [label, Schema.MAX_FILLER_PER_WALL, fillers[end]],
				{"z": fillers[end]}))
			break
	return out


# ---- shared timing ------------------------------------------------------------------------
## Path-blocking threats grouped by z: [{z, shots, count}] sorted by z. Obstacles within GROUP_Z of the
## first member of a group belong to it.
static func threat_groups(obs: Array) -> Array:
	var ts: Array = []
	for o in obs:
		if Schema.is_threat(o) and not Schema.archetype(String(o.archetype)).is_empty() and Schema.blocks_path(o):
			ts.append(o)
	ts.sort_custom(func(a, b): return float(a.z) < float(b.z))
	var groups: Array = []
	for o in ts:
		var z := float(o.z)
		var hp := Schema.hp_of(o)
		if not groups.is_empty() and z - float(groups[-1].z) <= Schema.GROUP_Z:
			groups[-1].shots += hp
			groups[-1].count += 1
		else:
			groups.append({"z": z, "shots": hp, "count": 1})
	return groups


## Windows (seconds per required shot) for groups 1..n-1. `speed_of` maps a distance to a speed.
static func windows(groups: Array, speed_of: Callable) -> Array:
	var out: Array = []
	for i in range(1, groups.size()):
		var gap := float(groups[i].z) - float(groups[i - 1].z)
		var speed: float = speed_of.call(float(groups[i].z))
		out.append({"group": i, "z": groups[i].z, "gap": gap, "shots": groups[i].shots, "speed": speed,
			"window": gap / speed / float(groups[i].shots)})
	return out


static func timing_issues(obs: Array, speed_of: Callable, label: String = "") -> Array:
	var out: Array = []
	var groups := threat_groups(obs)
	var ws := windows(groups, speed_of)
	var run := 0
	for w in ws:
		if float(w.window) < Schema.MIN_WINDOW_S - Schema.WINDOW_EPS:
			out.append(_issue("reaction_window", "%s threat at z=%.1f: %.3f s per shot (gap %.2f m, %d shots, %.1f m/s) is under %.2f s" % [
				label, w.z, w.window, w.gap, w.shots, w.speed, Schema.MIN_WINDOW_S], {"z": w.z, "window": w.window}))
		if float(w.window) < Schema.TIGHT_WINDOW_S:
			run += 1
			if run == Schema.MAX_TIGHT_RUN + 1:
				out.append(_issue("tight_run", "%s more than %d consecutive windows under %.1f s ending at z=%.1f" % [
					label, Schema.MAX_TIGHT_RUN, Schema.TIGHT_WINDOW_S, w.z], {"z": w.z}))
		else:
			run = 0
	# spark-range density: shots needed in any 30 m
	var j := 0
	var total := 0
	for i in groups.size():
		total += int(groups[i].shots)
		while float(groups[i].z) - float(groups[j].z) >= Schema.SPARK_RANGE:
			total -= int(groups[j].shots)
			j += 1
		if total > Schema.MAX_SHOTS_PER_30M:
			out.append(_issue("shot_density", "%s %d required shots within %.0f m ending at z=%.1f (max %d)" % [
				label, total, Schema.SPARK_RANGE, groups[i].z, Schema.MAX_SHOTS_PER_30M], {"z": groups[i].z}))
			break
	return out


# ---- one chunk ----------------------------------------------------------------------------
## Authoring check of one chunk. Returns {ok, issues, stats, rating, normalized, hash}.
static func validate_chunk(chunk) -> Dictionary:
	var res := {"ok": false, "issues": [], "stats": {}, "rating": 0, "normalized": {}, "hash": ""}
	var si := structure_issues(chunk)
	if not si.is_empty():
		res.issues = si
		return res
	var n := Format.normalize(chunk)
	var issues: Array = []
	res.normalized = n
	res.hash = Format.chunk_text(n).sha256_text()

	if n.format_version != Schema.FORMAT_VERSION:
		issues.append(_issue("bad_version", "format_version %d, expected %d" % [n.format_version, Schema.FORMAT_VERSION]))
	var re := RegEx.new()
	re.compile("^[a-z][a-z0-9_]*$")
	if re.search(n.id) == null:
		issues.append(_issue("bad_id", "id '%s' must be lower_snake_case" % n.id))
	if n.length < Schema.LENGTH_MIN - 1e-9 or n.length > Schema.LENGTH_MAX + 1e-9:
		issues.append(_issue("length_range", "length %.1f outside %.0f-%.0f m" % [n.length, Schema.LENGTH_MIN, Schema.LENGTH_MAX]))
	if n.role not in Schema.ROLES:
		issues.append(_issue("bad_role", "unknown role '%s'" % n.role))
	if n.difficulty < Schema.DIFFICULTY_MIN or n.difficulty > Schema.DIFFICULTY_MAX:
		issues.append(_issue("difficulty_range", "difficulty %d outside 1-5" % n.difficulty))
	var chambers_ok: bool = not n.chambers.is_empty()
	for i in n.chambers.size():
		var c: int = n.chambers[i]
		if c < 0 or c >= Schema.CHAMBER_COUNT or (i > 0 and c == n.chambers[i - 1]):
			chambers_ok = false
	if not chambers_ok:
		issues.append(_issue("bad_chambers", "chambers must be a non-empty set of distinct values 0-3"))
	var tags_ok := true
	for i in n.tags.size():
		if n.tags[i] not in Schema.TAGS or (i > 0 and n.tags[i] == n.tags[i - 1]):
			tags_ok = false
	if not tags_ok:
		issues.append(_issue("bad_tag", "tags must be distinct and from the allowed vocabulary"))

	# obstacles: per-item checks
	var obs: Array = n.obstacles
	if obs.is_empty():
		issues.append(_issue("empty_chunk", "a chunk needs at least one obstacle"))
	if obs.size() > Schema.MAX_OBSTACLES_PER_CHUNK:
		issues.append(_issue("too_many_obstacles", "%d obstacles, limit %d" % [obs.size(), Schema.MAX_OBSTACLES_PER_CHUNK]))
	var known: Array = []
	var highest_unlock := 0.0
	for i in obs.size():
		var o: Dictionary = obs[i]
		var a := Schema.archetype(o.archetype)
		if a.is_empty():
			issues.append(_issue("unknown_archetype", "obstacle #%d: unknown archetype '%s'" % [i, o.archetype], {"index": i}))
			continue
		known.append(o)
		highest_unlock = maxf(highest_unlock, float(a.unlock))
		if o.category not in a.cats:
			issues.append(_issue("bad_category", "obstacle #%d: %s cannot be '%s'" % [i, o.archetype, o.category], {"index": i}))
		if o.tint < -1 or o.tint >= int(a.tints) or (o.tint == -1 and int(a.tints) < 2):
			issues.append(_issue("bad_tint", "obstacle #%d: tint %d invalid for %s (%d tints, -1 = seeded)" % [i, o.tint, o.archetype, a.tints], {"index": i}))
		if o.phase != -1.0 and (o.phase < 0.0 or o.phase > TAU + 1e-9):
			issues.append(_issue("bad_phase", "obstacle #%d: phase %.3f must be -1 (seeded) or 0..2pi" % [i, o.phase], {"index": i}))
		if o.z < -1e-9 or o.z > n.length + 1e-9:
			issues.append(_issue("z_range", "obstacle #%d: z=%.2f outside 0..%.1f" % [i, o.z, n.length], {"index": i}))
	if n.unlock_m < 0.0:
		issues.append(_issue("bad_unlock", "unlock_m must be >= 0"))
	if n.unlock_m < highest_unlock - 1e-9:
		issues.append(_issue("unlock_too_early", "unlock_m %.0f is before the unlock of its newest archetype (%.0f m)" % [n.unlock_m, highest_unlock]))
	if chambers_ok:
		for c in n.chambers:
			if (int(c) + 1) * Schema.CHAMBER_LEN <= n.unlock_m:
				issues.append(_issue("chamber_unreachable", "chamber %d ends before unlock_m %.0f" % [c, n.unlock_m]))

	# geometry on what could be resolved
	var geo := geometry_issues(known, "obstacle ")
	issues.append_array(geo)

	# stats, declared metadata, rating, role rules
	var st := Format.stats(known)
	res.stats = st
	res.rating = Format.rated_difficulty(int(st.required_shots), maxf(n.length, 1.0))
	for k in Schema.DECLARED_KEYS:
		if absf(float(n.declared[k]) - float(st[k])) > 0.01:
			issues.append(_issue("declared_mismatch", "declared.%s = %s but the content gives %s" % [k, Format.fmt(n.declared[k]), Format.fmt(float(st[k]))], {"key": k}))
	if absi(n.difficulty - res.rating) > Schema.DIFFICULTY_TOLERANCE:
		issues.append(_issue("difficulty_mismatch", "difficulty %d but the content (%d shots in %.0f m) rates %d" % [n.difficulty, st.required_shots, n.length, res.rating]))
	issues.append_array(_role_issues(n, st))

	# clearance and lane offset
	if n.entry_clearance < Schema.CLEARANCE_MIN - 1e-9 or n.exit_clearance < Schema.CLEARANCE_MIN - 1e-9:
		issues.append(_issue("clearance_min", "entry/exit clearance must be at least %.1f m" % Schema.CLEARANCE_MIN))
	if n.entry_clearance + n.exit_clearance >= n.length:
		issues.append(_issue("clearance_min", "entry + exit clearance leave no room inside the chunk"))
	for o in known:
		if Schema.is_threat(o):
			if o.z < n.entry_clearance - 1e-9:
				issues.append(_issue("clearance_violated", "%s at z=%.1f is inside the entry clearance (%.1f m)" % [o.archetype, o.z, n.entry_clearance]))
			if o.z > n.length - n.exit_clearance + 1e-9:
				issues.append(_issue("clearance_violated", "%s at z=%.1f is inside the exit clearance (%.1f m)" % [o.archetype, o.z, n.exit_clearance]))
	if n.lane_offset_max < 0.0 or n.lane_offset_max > Schema.LANE_OFFSET_MAX_LIMIT + 1e-9 \
			or absf(n.lane_offset_max / Schema.LANE_STEP - roundf(n.lane_offset_max / Schema.LANE_STEP)) > 1e-6:
		issues.append(_issue("bad_lane_offset", "lane_offset_max must be a multiple of %.2f in 0..%.1f" % [Schema.LANE_STEP, Schema.LANE_OFFSET_MAX_LIMIT]))
	elif n.lane_offset_max > 0.0:
		var any_free := false
		for o in known:
			any_free = any_free or not o.lane_locked
		if not any_free:
			issues.append(_warn("lane_offset_unused", "lane_offset_max > 0 but every obstacle is lane-locked"))

	# budgets
	if chambers_ok:
		for v in Budgets.chunk_ceiling_violations(st, n.length, n.chambers):
			issues.append(_issue("budget_ceiling", "%s = %s exceeds the chunk ceiling %s" % [v.metric, Format.fmt(v.value), Format.fmt(v.ceiling)], v))
		var cap := 0
		for c in n.chambers:
			cap = maxi(cap, Budgets.FILLER_CAP[int(c)])
		if int(st.filler) > cap:
			issues.append(_warn("filler_cap", "%d filler panes exceed the largest chamber cap (%d) of its chambers" % [st.filler, cap]))

	# timing, at the highest speed reachable in the latest allowed chamber
	if chambers_ok:
		var vmax := Schema.max_speed_for_chambers(n.chambers)
		issues.append_array(timing_issues(known, func(_z): return vmax, "chunk"))

	# seeded variants (mirror, lane offsets) must stay valid
	var base_geometry_clean := geo.is_empty() and known.size() == obs.size()
	if base_geometry_clean and n.lane_offset_max >= 0.0 and chambers_ok:
		for v in _variants(n):
			var placed := Format.instantiate(n, 0.0, v)
			var g := geometry_issues(placed, "variant ")
			if not g.is_empty():
				issues.append(_issue("variant_invalid", "mirror=%s lane_offset=%.2f breaks the layout: %s" % [v.mirror, v.lane_offset, g[0].msg], {"variation": v}))
				break

	res.issues = issues
	res.ok = errors(issues).is_empty()
	return res


## The extreme and middle seeded variants a chunk must survive.
static func _variants(n: Dictionary) -> Array:
	var out: Array = []
	var lane := float(n.lane_offset_max)
	var offsets: Array = [0.0]
	if lane > 0.0:
		offsets = [-lane, Format.snap_lane(-lane / 2.0), 0.0, Format.snap_lane(lane / 2.0), lane]
	for m in ([false, true] if n.mirrorable else [false]):
		for off in offsets:
			out.append({"mirror": m, "lane_offset": off, "detail_seed": 12345})
	return out


static func _role_issues(n: Dictionary, st: Dictionary) -> Array:
	var out: Array = []
	var shots := int(st.required_shots)
	match n.role:
		"breather":
			if int(st.hazard) > 0 or shots > Schema.BREATHER_MAX_SHOTS or n.difficulty > Schema.BREATHER_MAX_DIFFICULTY:
				out.append(_issue("role_rule", "a breather has no hazard, at most %d required shots and difficulty <= %d" % [Schema.BREATHER_MAX_SHOTS, Schema.BREATHER_MAX_DIFFICULTY]))
		"opener":
			if int(st.hazard) > 0 or n.difficulty > Schema.OPENER_MAX_DIFFICULTY:
				out.append(_issue("role_rule", "an opener has no hazard and difficulty <= %d" % Schema.OPENER_MAX_DIFFICULTY))
		"pressure":
			if n.difficulty < Schema.PRESSURE_MIN_DIFFICULTY or int(st.mandatory_hazard) == 0:
				out.append(_issue("role_rule", "pressure needs difficulty >= %d and at least one mandatory/hazard obstacle" % Schema.PRESSURE_MIN_DIFFICULTY))
		"set_piece":
			if n.difficulty < Schema.SET_PIECE_MIN_DIFFICULTY or int(st.mandatory_hazard) == 0:
				out.append(_issue("role_rule", "a set piece needs difficulty >= %d and at least one mandatory/hazard obstacle" % Schema.SET_PIECE_MIN_DIFFICULTY))
		"reward":
			var rewards := int(st.pods) + int(st.ammo_optional)
			if rewards == 0:
				out.append(_issue("reward_missing", "a reward chunk needs a pod or an optional obstacle that refunds ammo"))
	return out


# ---- a placed layout ----------------------------------------------------------------------
## Geometry and timing of a flat layout (absolute distances).
## opts: {speed: "local" (default) | "max"}  -- "max" evaluates every window at the level's top speed.
static func validate_layout(placed: Array, opts: Dictionary = {}) -> Dictionary:
	var issues: Array = []
	var mode: String = opts.get("speed", "local")
	var speed_of: Callable
	if mode == "max":
		var flat := Schema.speed_at(Schema.LEVEL_LENGTH)
		speed_of = func(_z): return flat
	else:
		speed_of = func(z): return Schema.speed_at(z)
	issues.append_array(geometry_issues(placed, "placed "))
	issues.append_array(timing_issues(placed, speed_of, "level"))
	var groups := threat_groups(placed)
	var ws := windows(groups, speed_of)
	var min_w := INF
	for w in ws:
		min_w = minf(min_w, float(w.window))
	return {"ok": errors(issues).is_empty(), "issues": issues, "min_window": min_w, "windows": ws}


# ---- a sequence of chunks -----------------------------------------------------------------
## Assembles `chunks` (raw or normalised dictionaries, in order) from FIRST_ROW_M with `level_seed` and
## checks the sequence rules, the whole layout and the ammo flow.
## Returns {ok, issues, entries, placed, layout_hash, chamber_stats[4], min_ammo, min_window}.
static func validate_sequence(chunks: Array, level_seed: int, opts: Dictionary = {}) -> Dictionary:
	var res := {"ok": false, "issues": [], "entries": [], "placed": [], "layout_hash": "", "chamber_stats": [],
		"min_ammo": 0.0, "min_window": INF}
	var issues: Array = []
	var norm: Array = []
	for i in chunks.size():
		var v := validate_chunk(chunks[i])
		if not v.ok:
			issues.append(_issue("chunk_invalid", "chunk %d (%s) fails validate_chunk: %s" % [i,
				chunks[i].get("id", "?") if typeof(chunks[i]) == TYPE_DICTIONARY else "?", ",".join(PackedStringArray(codes(errors(v.issues))))], {"index": i}))
		else:
			norm.append(v.normalized)
	if norm.size() != chunks.size() or chunks.is_empty():
		if chunks.is_empty():
			issues.append(_issue("empty_sequence", "a sequence needs at least one chunk"))
		res.issues = issues
		return res

	var asm := Format.instantiate_sequence(norm, level_seed)
	res.entries = asm.entries
	res.placed = asm.placed
	res.layout_hash = Format.layout_hash(asm.placed)

	var pressure_run := 0
	for i in norm.size():
		var n: Dictionary = norm[i]
		var e: Dictionary = asm.entries[i]
		var start: float = e.start
		var finish: float = start + float(n.length)
		if start < float(n.unlock_m) - 1e-9:
			issues.append(_issue("not_unlocked", "chunk %d (%s) starts at %.0f m, unlocks at %.0f m" % [i, n.id, start, n.unlock_m], {"index": i}))
		var c_start := Schema.chamber_of(start)
		var c_end := Schema.chamber_of(minf(finish, Schema.LEVEL_LENGTH) - 1e-6)
		if c_start not in n.chambers or c_end not in n.chambers:
			issues.append(_issue("chamber_not_allowed", "chunk %d (%s) spans chambers %d-%d, allowed %s" % [i, n.id, c_start, c_end, n.chambers], {"index": i}))
		var c_mid := Schema.chamber_of(start + float(n.length) * 0.5)
		var band: Array = Budgets.DIFFICULTY_BAND[c_mid]
		if n.difficulty < band[0] or n.difficulty > band[1]:
			issues.append(_issue("difficulty_band", "chunk %d (%s) difficulty %d outside chamber %d band %d-%d" % [i, n.id, n.difficulty, c_mid, band[0], band[1]], {"index": i}))
		for k in range(maxi(0, i - Schema.MIN_REPEAT_GAP), i):
			if norm[k].id == n.id:
				issues.append(_issue("repeat_window", "chunk %s repeats within %d chunks (positions %d and %d)" % [n.id, Schema.MIN_REPEAT_GAP, k, i], {"index": i}))
				break
		if i > 0 and absi(n.difficulty - int(norm[i - 1].difficulty)) > Schema.MAX_DIFFICULTY_STEP:
			issues.append(_issue("difficulty_jump", "difficulty jumps %d -> %d at chunk %d" % [norm[i - 1].difficulty, n.difficulty, i], {"index": i}))
		var st := Format.stats(n.obstacles)
		var relieves: bool = n.role == "breather" or (n.role == "reward" and int(st.required_shots) <= Schema.BREATHER_MAX_SHOTS)
		if n.role == "pressure" or n.role == "set_piece":
			pressure_run += 1
			if pressure_run > Schema.MAX_PRESSURE_RUN:
				issues.append(_issue("pressure_run", "more than %d pressure/set-piece chunks in a row at chunk %d" % [Schema.MAX_PRESSURE_RUN, i], {"index": i}))
		elif relieves:
			pressure_run = 0
	if norm[0].role != "opener":
		issues.append(_issue("first_not_opener", "the first chunk must have role opener, not %s" % norm[0].role))

	# last obstacle at least FINISH_MARGIN before the finish
	var last := 0.0
	for o in asm.placed:
		last = maxf(last, float(o.z))
	if last > Schema.LEVEL_LENGTH - Schema.FINISH_MARGIN + 1e-9:
		issues.append(_issue("past_finish", "last obstacle at %.1f m, must be <= %.0f m" % [last, Schema.LEVEL_LENGTH - Schema.FINISH_MARGIN]))

	# whole-layout geometry and timing (this is where chunk joins are checked)
	var lay := validate_layout(asm.placed, opts)
	issues.append_array(lay.issues)
	res.min_window = lay.min_window

	# per-chamber content and filler cap
	var per: Array = []
	for c in Schema.CHAMBER_COUNT:
		var in_c: Array = asm.placed.filter(func(o): return Schema.chamber_of(float(o.z)) == c)
		var s := Format.stats(in_c)
		per.append(s)
		if int(s.filler) > Budgets.FILLER_CAP[c]:
			issues.append(_warn("filler_cap", "chamber %d has %d filler panes, cap %d" % [c, s.filler, Budgets.FILLER_CAP[c]], {"chamber": c}))
	res.chamber_stats = per

	# ammo flow, 85% shooter, threats and pods only (threats first at equal z: conservative)
	var events: Array = []
	for o in asm.placed:
		var a := Schema.archetype(o.archetype)
		var cat := Schema.effective_category(o)
		if cat == Schema.CAT_MANDATORY or cat == Schema.CAT_HAZARD:
			events.append({"z": float(o.z), "order": 0, "d": -float(a.hp) / Schema.SHOOTER_ACCURACY})
		elif cat == Schema.CAT_COLLECTIBLE:
			events.append({"z": float(o.z), "order": 1, "d": float(a.reward)})
	events.sort_custom(func(p, q): return p.z < q.z or (p.z == q.z and p.order < q.order))
	var sparks := float(Schema.START_SPARKS)
	var low := sparks
	for ev in events:
		sparks += ev.d
		low = minf(low, sparks)
	res.min_ammo = low
	if low < Schema.AMMO_FLOOR - 1e-9:
		issues.append(_warn("ammo_floor", "expected sparks fall to %.1f (floor %.0f) for an 85%% shooter" % [low, Schema.AMMO_FLOOR]))

	res.issues = issues
	res.ok = errors(issues).is_empty()
	return res
