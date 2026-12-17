extends RefCounted
## Phase 4, Step 6: CHUNK PLANNER (isolated).
##
## Pure and deterministic. Inputs are exactly: the level seed, a config dictionary (which carries the
## generator version and the library version) and the library data. Nothing is read from the clock, the
## global RNG, the scene tree, the spawner or Phase 3. It is NOT connected to the game and Phase 3 stays the
## default generator (see generator_select.gd).
##
## What it does: beam search over legal chunk sequences from FIRST_ROW_M, scored against the per-chamber
## budget targets (chunk_budgets.gd), with a seeded jitter so different seeds give different sequences.
## Every candidate must pass the sequence rules (unlock distance, chamber compatibility, difficulty band,
## repeat gap, difficulty step, pressure run, first chunk an opener, last obstacle <= 490 m) and a
## local join check (geometry across the seam, reaction windows over the previous chunk plus the candidate).
## The finished sequence is then validated as one assembled layout by ChunkValidator.validate_sequence.
##
## Rules it never breaks: it does not edit, drop or reshape a chunk. The only per-level change to a chunk
## is the format's own seeded variation (mirror, lane offset, seeded tints/phases), which the validator
## already checks. If no legal, valid sequence exists the plan FAILS with evidence; nothing is relaxed.

const Schema := preload("res://scripts/generation/chunk_schema.gd")
const Format := preload("res://scripts/generation/chunk_format.gd")
const Budgets := preload("res://scripts/generation/chunk_budgets.gd")
const Validator := preload("res://scripts/generation/chunk_validator.gd")
const Library := preload("res://scripts/generation/chunk_library.gd")
const CandidateLib := preload("res://scripts/generation/ember_v2_candidate_library.gd")

const PLANNER_VERSION := 2
## Version 1 (Step 6) plans are reproduced by generator_version = 1 (it implies affinity = 0, band = 0.12, no Spire rule).
const SUPPORTED_VERSIONS: Array = [1, 2]

## Defaults of every tunable. Changing a default changes plans: bump PLANNER_VERSION.
const DEFAULTS := {
	"generator_version": PLANNER_VERSION,
	"library_version": 1,
	"beam_width": 12,         # states kept per 12 m of progress
	"min_end": 484.0,         # a sequence is complete once it reaches this distance (metres)
	"noise": 0.40,            # seeded jitter added to the ranking (variety); 0 = pure budget greedy
	"repeat_penalty": 0.05,   # ranking penalty per earlier use of the same chunk id in the level
	"max_chunks": 16,         # search depth limit
	"final_checks": 24,       # complete candidates tried against the full validator, best first
	"reported_weight": 0.05,  # weight of the reported-only metrics (optional, filler) in the budget cost
	"band": 0.10,             # enforced metrics are pushed to within this fraction of target (hinge penalty beyond it)
	"band_weight": 20.0,      # weight of the hinge penalty relative to the plain squared deviation
	"affinity": 0.25,         # per-level random preference for/against each chunk (variety across levels), 0 = off
	"spire_relief_pref": 0.0, # SOFT preference (ranking bonus) for one relief chunk in the Hollow Spire, 0 = off; never forces it
	"shots_weight": 1.0,      # weight of the required_shots metric in the budget cost (1 = same as every other metric)
	"opener_affinity": 0.0,   # extra per-level random preference among the openers (opener variety), 0 = off
	"min_spire_relief": 0,    # require at least this many relief chunks (breather, or reward with <= 2 shots) in the Hollow Spire
	"escalations": 3,         # if the beam dies, retry with 2x, 4x .. the beam width (rules never relax)
}

## Populated metres of each chamber (Ember starts at FIRST_ROW_M, Spire ends FINISH_MARGIN before the finish).
const POP_LO: Array = [30.0, 125.0, 250.0, 375.0]
const POP_HI: Array = [125.0, 250.0, 375.0, 490.0]
const METRICS: Array = ["total", "mandatory_hazard", "base_points", "required_shots", "pods", "optional", "filler"]
const BUCKET_M := 12.0
const REPORTED_METRICS: Array = ["optional", "filler"]

static var _pool_cache: Array = []


# ---- config ---------------------------------------------------------------------------------
## Validates a config. Returns {ok, errors: [{code,msg}], config} with defaults filled in.
static func check_config(config, lib_version: int = 1) -> Dictionary:
	var errs: Array = []
	var cfg: Dictionary = DEFAULTS.duplicate(true)
	cfg.library_version = lib_version
	if typeof(config) != TYPE_DICTIONARY:
		errs.append({"code": "config_type", "msg": "config must be a Dictionary"})
		return {"ok": false, "errors": errs, "config": cfg}
	if config.get("generator_version", PLANNER_VERSION) == 1:
		cfg.generator_version = 1
		cfg.affinity = 0.0
		cfg.band = 0.12
	for k in config.keys():
		if not DEFAULTS.has(k):
			errs.append({"code": "config_unknown_key", "msg": "unknown config key '%s'" % str(k)})
			continue
		var want := typeof(DEFAULTS[k])
		var got := typeof(config[k])
		var numeric_ok := (want == TYPE_INT or want == TYPE_FLOAT) and (got == TYPE_INT or got == TYPE_FLOAT)
		if got != want and not numeric_ok:
			errs.append({"code": "config_type", "msg": "config '%s' has the wrong type" % str(k)})
			continue
		if (got == TYPE_FLOAT) and not is_finite(config[k]):
			errs.append({"code": "config_range", "msg": "config '%s' is not finite" % str(k)})
			continue
		cfg[k] = config[k]
	if not errs.is_empty():
		return {"ok": false, "errors": errs, "config": cfg}
	if int(cfg.generator_version) not in SUPPORTED_VERSIONS:
		errs.append({"code": "generator_version", "msg": "generator_version %s is not supported (planner supports %s)" % [str(cfg.generator_version), str(SUPPORTED_VERSIONS)]})
	if int(cfg.library_version) != lib_version:
		errs.append({"code": "library_version", "msg": "library_version %s does not match the library (%d)" % [str(cfg.library_version), lib_version]})
	if int(cfg.beam_width) < 1 or int(cfg.beam_width) > 64:
		errs.append({"code": "config_range", "msg": "beam_width must be 1..64"})
	if float(cfg.min_end) < Schema.FIRST_ROW_M + 100.0 or float(cfg.min_end) > Schema.LEVEL_LENGTH - Schema.FINISH_MARGIN:
		errs.append({"code": "config_range", "msg": "min_end must be %.0f..%.0f" % [Schema.FIRST_ROW_M + 100.0, Schema.LEVEL_LENGTH - Schema.FINISH_MARGIN]})
	if float(cfg.noise) < 0.0 or float(cfg.noise) > 5.0:
		errs.append({"code": "config_range", "msg": "noise must be 0..5"})
	if float(cfg.repeat_penalty) < 0.0 or float(cfg.repeat_penalty) > 5.0:
		errs.append({"code": "config_range", "msg": "repeat_penalty must be 0..5"})
	if int(cfg.max_chunks) < 4 or int(cfg.max_chunks) > 32:
		errs.append({"code": "config_range", "msg": "max_chunks must be 4..32"})
	if float(cfg.reported_weight) < 0.0 or float(cfg.reported_weight) > 5.0:
		errs.append({"code": "config_range", "msg": "reported_weight must be 0..5"})
	if float(cfg.band) < 0.0 or float(cfg.band) > 1.0:
		errs.append({"code": "config_range", "msg": "band must be 0..1"})
	if float(cfg.band_weight) < 0.0 or float(cfg.band_weight) > 1000.0:
		errs.append({"code": "config_range", "msg": "band_weight must be 0..1000"})
	if float(cfg.spire_relief_pref) < 0.0 or float(cfg.spire_relief_pref) > 3.0:
		errs.append({"code": "config_range", "msg": "spire_relief_pref must be 0..3"})
	if float(cfg.shots_weight) < 0.5 or float(cfg.shots_weight) > 4.0:
		errs.append({"code": "config_range", "msg": "shots_weight must be 0.5..4"})
	if float(cfg.opener_affinity) < 0.0 or float(cfg.opener_affinity) > 2.0:
		errs.append({"code": "config_range", "msg": "opener_affinity must be 0..2"})
	if int(cfg.min_spire_relief) < 0 or int(cfg.min_spire_relief) > 3:
		errs.append({"code": "config_range", "msg": "min_spire_relief must be 0..3"})
	if float(cfg.affinity) < 0.0 or float(cfg.affinity) > 5.0:
		errs.append({"code": "config_range", "msg": "affinity must be 0..5"})
	if int(cfg.escalations) < 0 or int(cfg.escalations) > 4:
		errs.append({"code": "config_range", "msg": "escalations must be 0..4"})
	if int(cfg.final_checks) < 1 or int(cfg.final_checks) > 256:
		errs.append({"code": "config_range", "msg": "final_checks must be 1..256"})
	return {"ok": errs.is_empty(), "errors": errs, "config": cfg}


static func config_text(cfg: Dictionary) -> String:
	return JSON.stringify(cfg, "", true)


# ---- library pool ---------------------------------------------------------------------------
## Normalised, individually validated library chunks (cached; pure function of the library data).
static func pool() -> Array:
	if not _pool_cache.is_empty():
		return _pool_cache
	var out: Array = []
	for raw in Library.all():
		var v := Validator.validate_chunk(raw)
		if not v.ok:
			return []
		out.append(v.normalized)
	_pool_cache = out
	return out


# ---- plan -----------------------------------------------------------------------------------
static func _fail(code: String, msg: String, extra: Dictionary = {}) -> Dictionary:
	var r := {"ok": false, "error": {"code": code, "msg": msg}, "ids": [], "placed": [], "layout_hash": "",
		"plan_hash": "", "warnings": [], "search": {}}
	r.merge(extra)
	return r


## Well-mixed deterministic value in [0, 1) from a string (sha256), for preferences that must not correlate across seeds.
static func _hash_unit(text: String) -> float:
	return float(("0x" + text.sha256_text().substr(0, 7)).hex_to_int()) / 268435456.0


static func _jitter(level_seed: int, sig: int, k: int) -> float:
	return float(Format.mix(Format.mix(level_seed, sig), 7919 + k) % 10007) / 10007.0


## Plans a level from the shipped library.
static func plan(level_seed: int, config = {}) -> Dictionary:
	return _plan(level_seed, config, pool(), true)


## Plans from an explicit list of raw chunks (tests and studies; the library is not consulted).
## Every chunk must pass validate_chunk and ids must be unique, otherwise the plan fails (nothing is repaired).
## ISOLATED STUDY ENTRY (Step 6.1 follow-up): plans from the Ember Version 2 CANDIDATE library (25 chunks).
## The default pool and plan() are untouched; nothing selects this unless a study calls it.
static func plan_candidate(level_seed: int, config = {}) -> Dictionary:
	return _plan(level_seed, candidate_config(config), candidate_pool(), true, 2)


## Approved CANDIDATE defaults (Phase 4 Step 6.1 only; the runtime/game default is untouched and the plain DEFAULTS stay 0):
##   spire_relief_pref 0.5  - a SOFT ranking bonus for one Spire relief chunk (never filters)
##   opener_affinity   0.5  - a modest per-level preference among the openers
## An explicit value in the config (including 0.0) overrides each of them.
const CANDIDATE_SPIRE_RELIEF_PREF := 0.5
const CANDIDATE_OPENER_AFFINITY := 0.5


static func candidate_config(config) -> Variant:
	if typeof(config) != TYPE_DICTIONARY:
		return config
	var c: Dictionary = (config as Dictionary).duplicate()
	if not c.has("spire_relief_pref"):
		c["spire_relief_pref"] = CANDIDATE_SPIRE_RELIEF_PREF
	if not c.has("opener_affinity"):
		c["opener_affinity"] = CANDIDATE_OPENER_AFFINITY
	return c


static var _candidate_cache: Array = []


static func candidate_pool() -> Array:
	if not _candidate_cache.is_empty():
		return _candidate_cache
	var out: Array = []
	for raw in CandidateLib.all():
		var v := Validator.validate_chunk(raw)
		if not v.ok:
			return []
		out.append(v.normalized)
	_candidate_cache = out
	return out


static func plan_with_chunks(level_seed: int, config, raw_chunks: Array) -> Dictionary:
	var chunks: Array = []
	var seen := {}
	for raw in raw_chunks:
		var v := Validator.validate_chunk(raw)
		if not v.ok:
			return _fail("pool_invalid", "chunk '%s' fails validate_chunk: %s" % [str(raw.get("id", "?")) if typeof(raw) == TYPE_DICTIONARY else "?",
				",".join(PackedStringArray(Validator.codes(Validator.errors(v.issues))))])
		if seen.has(v.normalized.id):
			return _fail("pool_invalid", "duplicate chunk id '%s'" % v.normalized.id)
		seen[v.normalized.id] = true
		chunks.append(v.normalized)
	return _plan(level_seed, config, chunks, false)


static func _plan(level_seed: int, config, chunks: Array, is_library: bool, lib_version: int = 1) -> Dictionary:
	var cc := check_config(config, lib_version)
	if not cc.ok:
		return _fail("bad_config", "invalid planner configuration: " + str(cc.errors[0].msg), {"config_errors": cc.errors})
	var cfg: Dictionary = cc.config
	if chunks.is_empty():
		return _fail("library_invalid" if is_library else "pool_invalid", "there are no valid chunks to plan from")

	var ss := _new_stats()
	var done := _search(level_seed, cfg, chunks, ss)
	if done.is_empty():
		return _fail("no_sequence", "no legal sequence%s reaches %.0f m (search ended at depth %d, %d attempts, beam up to %d)" % [
			" with the required Spire relief" if int(cfg.min_spire_relief) > 0 else "", float(cfg.min_end), ss.depth_reached, ss.attempts, ss.beam_used], {"search": ss})
	var tried := 0
	for d in done:
		if tried >= int(cfg.final_checks):
			break
		tried += 1
		var val := Validator.validate_sequence(d.chunks, level_seed)
		if val.ok:
			var warns: Array = val.issues.filter(func(i): return i.severity == "warning")
			var ids: Array = d.ids.duplicate()
			var plan_text := "%d|%d|%d|%s|%s|%s" % [int(cfg.generator_version), int(cfg.library_version), level_seed, config_text(cfg), ",".join(PackedStringArray(ids)), val.layout_hash]
			return {"ok": true, "level_seed": level_seed, "config": cfg, "ids": ids, "chunks": d.chunks, "entries": val.entries,
				"placed": val.placed, "layout_hash": val.layout_hash, "plan_hash": plan_text.sha256_text(),
				"warnings": warns, "issues": val.issues, "min_window": val.min_window, "min_ammo": val.min_ammo,
				"chamber_stats": val.chamber_stats, "cost": _cost(d.cum, true, cfg), "end": d.end, "search": ss}
		ss.final_rejected += 1
		for c in Validator.codes(Validator.errors(val.issues)):
			if c not in ss.final_reject_codes:
				ss.final_reject_codes.append(c)
	return _fail("no_valid_sequence", "%d complete sequences were found but none passed the full layout validation" % done.size(), {"search": ss})


## The best `count` DISTINCT complete sequences for one level, each fully validated (study / diagnostics).
## Returns [{ids, cost, valid, layout_hash, errors}] in selection order; the first valid one is what plan() returns.
static func alternatives(level_seed: int, config, count: int, candidate: bool = false) -> Array:
	var cc := check_config(candidate_config(config) if candidate else config, 2 if candidate else 1)
	var chunks := candidate_pool() if candidate else pool()
	if not cc.ok or chunks.is_empty():
		return []
	var cfg: Dictionary = cc.config
	var ss := _new_stats()
	var done := _search(level_seed, cfg, chunks, ss)
	var out: Array = []
	for d in done.slice(0, count):
		var val := Validator.validate_sequence(d.chunks, level_seed)
		out.append({"ids": d.ids.duplicate(), "cost": _cost(d.cum, true, cfg), "rank": d.final, "valid": val.ok,
			"layout_hash": val.layout_hash, "errors": Validator.codes(Validator.errors(val.issues)), "chamber_stats": val.chamber_stats})
	return out


static func _new_stats() -> Dictionary:
	return {"expanded": 0, "joins_checked": 0, "join_rejects": 0, "local_rejects": 0, "complete": 0, "cache_hits": 0,
		"final_rejected": 0, "final_reject_codes": [], "depth_reached": 0, "attempts": 0, "beam_used": 0, "why": {}}


## All complete candidates, best first (beam widened up to 4 times if the search dies; rules never relax).
static func _search(level_seed: int, cfg: Dictionary, chunks: Array, ss: Dictionary) -> Array:
	var done: Array = []
	var width := int(cfg.beam_width)
	for attempt in int(cfg.escalations) + 1:
		ss.attempts = attempt + 1
		ss.beam_used = width
		done = _beam(level_seed, cfg, chunks, width, ss)
		if int(cfg.min_spire_relief) > 0:
			done = done.filter(func(d): return _spire_relief(d.chunks) >= int(cfg.min_spire_relief))
		if not done.is_empty():
			break
		width = mini(64, width * 2)
	for k in ["_pc", "_jc", "_st", "_vc"]:
		ss.erase(k)
	ss.complete = done.size()
	for d in done:
		d.final = _cost(d.cum, true, cfg) + float(cfg.noise) * _jitter(level_seed, int(d.sig), 99) \
			+ float(cfg.repeat_penalty) * _repeat_total(d.uses) + float(d.get("bias", 0.0))
	done.sort_custom(func(a, b): return a.final < b.final or (a.final == b.final and a.sig < b.sig))
	return done


## Number of relief chunks (breather, or reward with <= 2 required shots) whose midpoint lies in the Hollow Spire.
static func _spire_relief(chunks: Array) -> int:
	var pos := Schema.FIRST_ROW_M
	var n := 0
	for c in chunks:
		var mid := pos + float(c.length) * 0.5
		if Schema.chamber_of(mid) == 3:
			if c.role == "breather" or (c.role == "reward" and int(Format.stats(c.obstacles).required_shots) <= Schema.BREATHER_MAX_SHOTS):
				n += 1
		pos += float(c.length)
	return n


# ---- search internals -----------------------------------------------------------------------
static func _empty_cum() -> Array:
	var out: Array = []
	for c in Schema.CHAMBER_COUNT:
		var d := {}
		for m in METRICS:
			d[m] = 0.0
		out.append(d)
	return out


static func _repeat_total(uses: Dictionary) -> float:
	var t := 0.0
	for k in uses:
		t += float(int(uses[k]) - 1) if int(uses[k]) > 1 else 0.0
	return t


## Squared relative deviation of the running totals from the targets, per chamber, prorated by how much of
## the chamber the prefix covers. With `final` every chamber counts as fully covered.
static func _cost(cum: Array, final: bool, cfg: Dictionary, end: float = 0.0) -> float:
	var total := 0.0
	for c in Schema.CHAMBER_COUNT:
		var f := 1.0
		if not final:
			f = clampf((end - POP_LO[c]) / (POP_HI[c] - POP_LO[c]), 0.0, 1.0)
			if f < 0.4:
				continue
		# a chamber that is only partly covered counts for less: one chunk more or less is a big step there
		var share := 1.0 if final else clampf((f - 0.4) / 0.6, 0.0, 1.0)
		for m in METRICS:
			var tgt := Budgets.target(c, m)
			var dev := (float(cum[c][m]) - tgt * f) / (tgt * maxf(f, 0.35))
			var reported: bool = m in REPORTED_METRICS
			var w := float(cfg.shots_weight) if m == "required_shots" else 1.0
			total += share * (float(cfg.reported_weight) if reported else w) * dev * dev
			if not reported and f >= 0.75:
				var over := maxf(0.0, absf(dev) - float(cfg.band))
				total += share * w * float(cfg.band_weight) * over * over
	return total


## Beam search by DISTANCE: states that cover about the same distance compete with each other (their prorated budget
## costs are comparable), `beam` of them survive per BUCKET_M metres of progress.
static func _beam(level_seed: int, cfg: Dictionary, chunks: Array, beam: int, ss: Dictionary) -> Array:
	var root := {"ids": [], "chunks": [], "last_placed": [], "end": Schema.FIRST_ROW_M,
		"pressure_run": 0, "cum": _empty_cum(), "rank": 0.0, "sig": 17, "uses": {}}
	var pending := {int(Schema.FIRST_ROW_M / BUCKET_M): [root]}
	var done: Array = []
	var last_bucket := int(Schema.LEVEL_LENGTH / BUCKET_M)
	for bucket in range(int(Schema.FIRST_ROW_M / BUCKET_M), last_bucket + 1):
		if not pending.has(bucket):
			continue
		var states: Array = pending[bucket]
		pending.erase(bucket)
		states.sort_custom(func(a, b): return a.rank < b.rank or (a.rank == b.rank and a.sig < b.sig))
		for st in states.slice(0, beam):
			if st.ids.size() >= int(cfg.max_chunks):
				continue
			ss.depth_reached = maxi(int(ss.depth_reached), st.ids.size() + 1)
			for ci in chunks.size():
				var ch := _extend(st, chunks[ci], ci, level_seed, cfg, ss)
				if ch.is_empty():
					continue
				if float(ch.end) >= float(cfg.min_end) - 1e-9:
					done.append(ch)
				else:
					var key := int(float(ch.end) / BUCKET_M)
					if not pending.has(key):
						pending[key] = []
					pending[key].append(ch)
	return done


static func _no(ss: Dictionary, n: Dictionary, reason: String) -> Dictionary:
	var w: Dictionary = ss.why
	if not w.has(n.id):
		w[n.id] = {}
	w[n.id][reason] = int(w[n.id].get(reason, 0)) + 1
	return {}


static func _extend(st: Dictionary, n: Dictionary, ci: int, level_seed: int, cfg: Dictionary, ss: Dictionary) -> Dictionary:
	var depth: int = st.ids.size()
	# --- cheap local rules (the same ones validate_sequence enforces)
	var is_first := depth == 0
	if (n.role == "opener") != is_first:
		return _no(ss, n, "opener_slot")
	var start: float = st.end
	if start < float(n.unlock_m) - 1e-9:
		return _no(ss, n, "unlock")
	var finish := start + float(n.length)
	var c_start := Schema.chamber_of(start)
	var c_end := Schema.chamber_of(minf(finish, Schema.LEVEL_LENGTH) - 1e-6)
	if c_start not in n.chambers or c_end not in n.chambers:
		return _no(ss, n, "chamber")
	var band: Array = Budgets.DIFFICULTY_BAND[Schema.chamber_of(start + float(n.length) * 0.5)]
	if n.difficulty < band[0] or n.difficulty > band[1]:
		return _no(ss, n, "band")
	var k: int = st.ids.size()
	for j in range(maxi(0, k - Schema.MIN_REPEAT_GAP), k):
		if st.ids[j] == n.id:
			return _no(ss, n, "repeat")
	if k > 0 and absi(int(n.difficulty) - int(st.chunks[k - 1].difficulty)) > Schema.MAX_DIFFICULTY_STEP:
		return _no(ss, n, "step")
	if not ss.has("_pc"):
		ss["_pc"] = {}
		ss["_jc"] = {}
		ss["_st"] = {}
		ss["_vc"] = {}
	if not ss._st.has(ci):
		ss._st[ci] = int(Format.stats(n.obstacles).required_shots)
	var shots: int = ss._st[ci]
	var run: int = st.pressure_run
	if n.role == "pressure" or n.role == "set_piece":
		run += 1
		if run > Schema.MAX_PRESSURE_RUN:
			return _no(ss, n, "pressure_run")
	elif n.role == "breather" or (n.role == "reward" and shots <= Schema.BREATHER_MAX_SHOTS):
		run = 0
	# --- placement with the format's own seeded variation
	var vkey := k * 64 + ci
	if not ss._vc.has(vkey):
		ss._vc[vkey] = Format.variation(level_seed, k, n)
	var v: Dictionary = ss._vc[vkey]
	var key := "%d|%.2f|%d|%.3f|%d" % [ci, start, 1 if v.mirror else 0, v.lane_offset, v.detail_seed]
	var entry: Dictionary
	if ss._pc.has(key):
		entry = ss._pc[key]
		ss.cache_hits += 1
	else:
		var pl := Format.instantiate(n, start, v)
		var last_z := 0.0
		var buckets: Array = [[], [], [], []]
		for o in pl:
			last_z = maxf(last_z, float(o.z))
			buckets[Schema.chamber_of(float(o.z))].append(o)
		var add: Array = []
		for c in Schema.CHAMBER_COUNT:
			var d := {}
			if buckets[c].is_empty():
				for m in METRICS:
					d[m] = 0.0
			else:
				var bs := Format.stats(buckets[c])
				for m in METRICS:
					d[m] = float(bs[m])
			add.append(d)
		entry = {"placed": pl, "last": last_z, "add": add}
		ss._pc[key] = entry
	var placed: Array = entry.placed
	if float(entry.last) > Schema.LEVEL_LENGTH - Schema.FINISH_MARGIN + 1e-9:
		ss.local_rejects += 1
		return _no(ss, n, "last_obstacle")
	# --- join check: geometry across the boundary, reaction windows over the previous chunk + candidate.
	# (Everything inside one chunk was validated with the chunk; the full layout is re-validated at the end.)
	# The result depends only on the previous chunk's placement and the candidate's, so it is memoised per plan.
	var jkey: String = String(st.get("last_key", "")) + ">" + key
	var bad := false
	if ss._jc.has(jkey):
		bad = ss._jc[jkey]
		ss.cache_hits += 1
	else:
		var prev: Array = st.last_placed
		var seam: Array = []
		for o in prev:
			if float(o.z) >= start - 4.0:
				seam.append(o)
		for o in placed:
			if float(o.z) <= start + 4.0:
				seam.append(o)
		var tail: Array = prev.duplicate()
		tail.append_array(placed)
		ss.joins_checked += 1
		bad = not Validator.errors(Validator.geometry_issues(seam, "join ")).is_empty()
		if not bad:
			bad = not Validator.errors(Validator.timing_issues(tail, func(z): return Schema.speed_at(z), "join")).is_empty()
		ss._jc[jkey] = bad
	if bad:
		ss.join_rejects += 1
		return _no(ss, n, "join")
	ss.expanded += 1
	_no(ss, n, "legal")
	# --- state
	var cum: Array = []
	for c in Schema.CHAMBER_COUNT:
		var d: Dictionary = (st.cum[c] as Dictionary).duplicate()
		for m in METRICS:
			d[m] = float(d[m]) + float(entry.add[c][m])
		cum.append(d)
	var uses: Dictionary = (st.uses as Dictionary).duplicate()
	uses[n.id] = int(uses.get(n.id, 0)) + 1
	var sig := Format.mix(int(st.sig), ci + 1)
	var ids: Array = st.ids.duplicate()
	ids.append(n.id)
	var chs: Array = st.chunks.duplicate()
	chs.append(n)
	var end := Schema.q(start + float(n.length))
	var bias: float = float(st.get("bias", 0.0)) + float(cfg.affinity) * (_jitter(level_seed, 7 + ci, 31) * 2.0 - 1.0)
	if depth == 0:
		bias += float(cfg.opener_affinity) * (_hash_unit("opener|%d|%s" % [level_seed, n.id]) * 2.0 - 1.0)
	var spire_n: int = int(st.get("spire_n", 0))
	if Schema.chamber_of(start + float(n.length) * 0.5) == 3:
		if spire_n == 0 and (n.role == "breather" or (n.role == "reward" and shots <= Schema.BREATHER_MAX_SHOTS)):
			bias -= float(cfg.spire_relief_pref)
		spire_n += 1
	var rank := _cost(cum, false, cfg, end) + float(cfg.noise) * _jitter(level_seed, sig, depth) \
		+ float(cfg.repeat_penalty) * _repeat_total(uses) + bias
	return {"ids": ids, "chunks": chs, "last_placed": placed, "end": end, "pressure_run": run,
		"cum": cum, "rank": rank, "sig": sig, "uses": uses, "bias": bias, "last_key": key, "spire_n": spire_n}
