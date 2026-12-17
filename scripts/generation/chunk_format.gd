extends RefCounted
## Phase 4 chunk format, Step 4: NORMALISATION, STATISTICS, HASHING, SEEDED VARIATION.
##
## Everything here is a pure function of its arguments: no scene nodes, no global state, no engine
## randomness other than a private RandomNumberGenerator that is seeded explicitly for each call.
## This file does not choose chunks and does not spawn anything (that is the planner / streamer, Step 6).
##
## A chunk is plain data (Dictionary / Array / String / number / bool), so it can live in a .gd
## library or be stored as JSON; to_json / from_json round-trip to the same hash.

const Schema := preload("res://scripts/generation/chunk_schema.gd")

const MOD := 2147483647   # 2^31 - 1: all mixing stays far below the 64-bit integer limit


# ---- normalisation ------------------------------------------------------------------------
## Canonical deep copy: defaults filled, numbers quantised, lists sorted. Call only on a chunk that
## passed the structural check (ChunkValidator.structure_issues).
static func normalize(chunk: Dictionary) -> Dictionary:
	var out := {
		"format_version": int(chunk.format_version),
		"id": String(chunk.id),
		"length": Schema.q(float(chunk.length)),
		"role": String(chunk.role),
		"difficulty": int(chunk.difficulty),
		"unlock_m": Schema.q(float(chunk.unlock_m)),
		"chambers": _sorted_ints(chunk.chambers),
		"tags": _sorted_strings(chunk.tags),
		"entry_clearance": Schema.q(float(chunk.entry_clearance)),
		"exit_clearance": Schema.q(float(chunk.exit_clearance)),
		"mirrorable": bool(chunk.mirrorable),
		"lane_offset_max": Schema.q(float(chunk.lane_offset_max)),
		"obstacles": [],
		"declared": {},
	}
	for k in Schema.DECLARED_KEYS:
		out.declared[k] = Schema.q(float(chunk.declared[k]))
	var obs: Array = []
	for raw in chunk.obstacles:
		obs.append(_normalize_obstacle(raw))
	obs.sort_custom(_obstacle_less)
	out.obstacles = obs
	return out


static func _normalize_obstacle(raw: Dictionary) -> Dictionary:
	var arch := String(raw.archetype)
	var a := Schema.archetype(arch)
	var cat := String(raw.get("category", a.get("cat", "")))
	var locked: bool
	if raw.has("lane_locked"):
		locked = bool(raw.lane_locked)
	else:
		locked = cat == Schema.CAT_MANDATORY or cat == Schema.CAT_HAZARD
	return {
		"archetype": arch,
		"x": Schema.q(float(raw.x)),
		"y": Schema.q(float(raw.y)),
		"z": Schema.q(float(raw.z)),
		"category": cat,
		"phase": Schema.q(float(raw.get("phase", 0.0))),
		"tint": int(raw.get("tint", 0)),
		"lane_locked": locked,
	}


static func _obstacle_less(a: Dictionary, b: Dictionary) -> bool:
	if a.z != b.z: return a.z < b.z
	if a.x != b.x: return a.x < b.x
	if a.y != b.y: return a.y < b.y
	if a.archetype != b.archetype: return a.archetype < b.archetype
	if a.category != b.category: return a.category < b.category
	if a.phase != b.phase: return a.phase < b.phase
	return a.tint < b.tint


static func _sorted_ints(v: Array) -> Array:
	var out: Array = []
	for e in v:
		out.append(int(e))
	out.sort()
	return out


static func _sorted_strings(v: Array) -> Array:
	var out: Array = []
	for e in v:
		out.append(String(e))
	out.sort()
	return out


# ---- statistics ---------------------------------------------------------------------------
## Content totals of a list of obstacles (chunk-local or placed). Pure arithmetic on the archetype table.
static func stats(obstacles: Array) -> Dictionary:
	var s := {"total": 0, "mandatory": 0, "hazard": 0, "optional": 0, "filler": 0, "pods": 0,
		"mandatory_hazard": 0, "required_shots": 0, "base_points": 0,
		"points_threat": 0, "points_optional": 0, "points_pod": 0,
		"ammo_pods": 0, "ammo_optional": 0, "ammo_delta_85": 0.0}
	for o in obstacles:
		var a := Schema.archetype(String(o.archetype))
		if a.is_empty():
			continue
		var cat := Schema.effective_category(o)
		var pts: int = int(a.points)
		s.total += 1
		s.base_points += pts
		match cat:
			Schema.CAT_MANDATORY, Schema.CAT_HAZARD:
				s[cat] += 1
				s.mandatory_hazard += 1
				s.required_shots += int(a.hp)
				s.points_threat += pts
			Schema.CAT_OPTIONAL:
				s.optional += 1
				s.points_optional += pts
				s.ammo_optional += int(a.reward)
				if String(o.archetype) == "frost_pane":
					s.filler += 1
			Schema.CAT_COLLECTIBLE:
				s.pods += 1
				s.points_pod += pts
				s.ammo_pods += int(a.reward)
	s.ammo_delta_85 = Schema.q(float(s.ammo_pods) - float(s.required_shots) / Schema.SHOOTER_ACCURACY)
	return s


## Content rating 1-5 from required-shot density (shots per 100 m). PROVISIONAL bands; the declared
## difficulty must be within DIFFICULTY_TOLERANCE of this. Phase 3 averages: 5.3 / 8.3 / 9.3 / 8.3.
static func rated_difficulty(required_shots: int, length: float) -> int:
	var d := float(required_shots) * 100.0 / length
	if d < 4.0: return 1
	if d < 6.0: return 2
	if d < 8.0: return 3
	if d < 10.0: return 4
	return 5


# ---- hashing and text ---------------------------------------------------------------------
static func fmt(v: float) -> String:
	var s := "%.3f" % v
	return "0.000" if s == "-0.000" else s


## Canonical text of a normalised chunk. Order-independent for obstacles (they are sorted).
static func chunk_text(n: Dictionary) -> String:
	var lines: Array = []
	lines.append("chunk|%d|%s|%s|%s|%d|%s|%s|%s|%s|%s|%s|%d|%s" % [n.format_version, n.id, fmt(n.length), n.role,
		n.difficulty, fmt(n.unlock_m), ",".join(PackedStringArray(n.chambers.map(func(c): return str(c)))),
		",".join(PackedStringArray(n.tags)), fmt(n.entry_clearance), fmt(n.exit_clearance),
		"1" if n.mirrorable else "0", n.obstacles.size(), fmt(n.lane_offset_max)])
	var dk: Array = []
	for k in Schema.DECLARED_KEYS:
		dk.append("%s=%s" % [k, fmt(n.declared[k])])
	lines.append("declared|" + ",".join(PackedStringArray(dk)))
	for o in n.obstacles:
		lines.append("o|%s|%s|%s|%s|%s|%s|%d|%d" % [o.archetype, fmt(o.x), fmt(o.y), fmt(o.z), o.category,
			fmt(o.phase), o.tint, 1 if o.lane_locked else 0])
	return "\n".join(PackedStringArray(lines)) + "\n"


static func chunk_hash(chunk: Dictionary) -> String:
	return chunk_text(normalize(chunk)).sha256_text()


## Hash of a placed layout (the output of instantiate / instantiate_sequence).
static func layout_text(placed: Array) -> String:
	var rows: Array = placed.duplicate()
	rows.sort_custom(_obstacle_less)
	var lines: Array = []
	for o in rows:
		lines.append("p|%s|%s|%s|%s|%s|%s|%d" % [o.archetype, fmt(o.x), fmt(o.y), fmt(o.z), o.category,
			fmt(o.phase), o.tint])
	return "\n".join(PackedStringArray(lines)) + "\n"


static func layout_hash(placed: Array) -> String:
	return layout_text(placed).sha256_text()


static func to_json(chunk: Dictionary) -> String:
	return JSON.stringify(normalize(chunk), "\t", true)


## Returns {ok, chunk, error}. JSON numbers arrive as floats; the structural check accepts integral floats.
static func from_json(text: String) -> Dictionary:
	var parsed = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY:
		return {"ok": false, "chunk": {}, "error": "not a JSON object"}
	return {"ok": true, "chunk": parsed, "error": ""}


# ---- seeded variation ---------------------------------------------------------------------
static func mix(a: int, b: int) -> int:
	return (posmod(a, MOD) * 48271 + posmod(b, MOD) * 69621 + 11) % MOD


static func snap_lane(v: float) -> float:
	return snappedf(v, Schema.LANE_STEP)


## Variation of chunk number `index` in a level with `level_seed`. Draws a FIXED number of values, so
## the result never depends on which chunk it is applied to, only on (seed, index) and the chunk's
## own limits. Works on a normalised chunk.
static func variation(level_seed: int, index: int, n: Dictionary) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = mix(mix(level_seed, index), 1013)
	var r_mirror := rng.randf()
	var r_lane := rng.randf()
	var detail := rng.randi() % MOD
	var lane_max := float(n.lane_offset_max)
	var lane := snap_lane((r_lane * 2.0 - 1.0) * lane_max) if lane_max > 0.0 else 0.0
	return {"mirror": bool(n.mirrorable) and r_mirror < 0.5, "lane_offset": lane, "detail_seed": detail}


## Identity variation (no mirror, no offset, detail seed 0): the chunk exactly as authored.
static func no_variation() -> Dictionary:
	return {"mirror": false, "lane_offset": 0.0, "detail_seed": 0}


## Places a normalised chunk at absolute distance `start` (metres from the level start).
## Returns placed obstacles with absolute z (distance), mirror / lane offset applied, and
## seeded tints (tint = -1) / phases (phase = -1) resolved from variation.detail_seed.
static func instantiate(n: Dictionary, start: float, v: Dictionary) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(v.detail_seed)
	var out: Array = []
	for o in n.obstacles:
		var a := Schema.archetype(o.archetype)
		var x: float = o.x
		if v.mirror:
			x = -x
		if not o.lane_locked:
			x += float(v.lane_offset)
		var tint: int = o.tint
		if tint < 0:
			tint = rng.randi() % maxi(int(a.tints), 1)
		var phase: float = o.phase
		if phase < 0.0:
			phase = rng.randf() * TAU
		if v.mirror and (String(a.motion) == "slide" or String(a.motion) == "swing"):
			phase += PI
		phase = Schema.q(fposmod(phase, TAU))
		out.append({
			"chunk": n.id, "archetype": o.archetype, "x": Schema.q(x), "y": o.y, "z": Schema.q(start + o.z),
			"category": o.category, "phase": phase, "tint": tint, "lane_locked": o.lane_locked,
		})
	return out


## Lays out an ORDERED list of normalised chunks back to back from `first_start`. This is data
## assembly only: the caller decides which chunks and in what order (selection is the planner's job).
## Returns {entries: [{id, start, length, variation}], placed: [...], end}.
static func instantiate_sequence(chunks: Array, level_seed: int, first_start: float = Schema.FIRST_ROW_M) -> Dictionary:
	var entries: Array = []
	var placed: Array = []
	var start := first_start
	for i in chunks.size():
		var n: Dictionary = chunks[i]
		var v := variation(level_seed, i, n)
		entries.append({"id": n.id, "start": start, "length": n.length, "variation": v})
		placed.append_array(instantiate(n, start, v))
		start = Schema.q(start + float(n.length))
	return {"entries": entries, "placed": placed, "end": start}
