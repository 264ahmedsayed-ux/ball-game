extends SceneTree
## Phase 4 Step 5: tests for the first 24 chunks (scripts/generation/chunk_library.gd).
## Run: Godot --headless --path . -s tests/phase4_library_test.gd
## The library is ISOLATED: these checks also prove nothing in the game loads it and that Phase 3 is untouched.
const Lib := preload("res://scripts/generation/chunk_library.gd")
const V := preload("res://scripts/generation/chunk_validator.gd")
const F := preload("res://scripts/generation/chunk_format.gd")
const S := preload("res://scripts/generation/chunk_schema.gd")
const B := preload("res://scripts/generation/chunk_budgets.gd")
const Sel := preload("res://scripts/generation/generator_select.gd")

const FINGERPRINT := "res://tests/phase4_library_fingerprint.txt"
const SEQUENCES := "res://tests/phase4_reference_sequences.json"
const LEVEL_SEEDS := [1, 2, 3, 21, 22, 100, 777, 12345]
const VARIANTS := 1000
const FORBIDDEN := ["ObstacleSpawner", "Pacing", "ObstacleField", "ObstacleDefs", "World", "Config", "EnvironmentArt",
	"StrategyTuning", "get_tree", "Node", "randi(", "randf(", "randomize"]

var checks := 0
var failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(cond: bool, msg: String) -> void:
	checks += 1
	if not cond:
		failed += 1
		print("  FAIL ", msg)


func _band_ok(d: int, chambers: Array) -> bool:
	for c in chambers:
		var b: Array = B.DIFFICULTY_BAND[int(c)]
		if d < b[0] or d > b[1]:
			return false
	return true


func _run() -> void:
	var chunks: Array = Lib.all()
	_test_identity(chunks)
	_test_validity(chunks)
	_test_design_rules(chunks)
	_test_coverage(chunks)
	_test_fingerprint(chunks)
	_test_variants(chunks)
	_test_sequences()
	_test_isolation()
	print("phase 4 library tests: %d checks passed, %d failed" % [checks - failed, failed])
	print("PHASE4_LIBRARY PASS" if failed == 0 else "PHASE4_LIBRARY FAIL")
	quit(failed)


# ---- exactly 24 real, unique chunks -----------------------------------------------------------
func _test_identity(chunks: Array) -> void:
	print("-- identity")
	_check(chunks.size() == 24, "exactly 24 chunks (%d)" % chunks.size())
	_check(Lib.CHUNK_COUNT == 24, "CHUNK_COUNT constant is 24")
	_check(Lib.LIBRARY_VERSION == 1, "library version 1")
	var ids := {}
	var hashes := {}
	for c in chunks:
		_check(not ids.has(c.id), "unique id " + str(c.id))
		ids[c.id] = true
		_check(not String(c.id).begins_with("fx_"), "%s is not a test fixture" % c.id)
		hashes[V.validate_chunk(c).hash] = true
	_check(hashes.size() == 24, "24 distinct content hashes")
	_check(Lib.ids().size() == 24 and Lib.get_chunk("ember_chicane").id == "ember_chicane", "lookup helpers")
	_check(Lib.get_chunk("nope").is_empty(), "unknown id gives an empty chunk")
	var a: Array = Lib.all()
	a[0].obstacles.clear()
	_check(Lib.all()[0].obstacles.size() > 0, "all() returns deep copies")


# ---- every chunk is validator-compatible ------------------------------------------------------
func _test_validity(chunks: Array) -> void:
	print("-- validate_chunk")
	for c in chunks:
		var r := V.validate_chunk(c)
		_check(r.ok, "%s valid (%s)" % [c.id, str(V.codes(r.issues))])
		_check(r.issues.is_empty(), "%s has no warnings or errors" % c.id)
		var st: Dictionary = r.stats
		for k in S.DECLARED_KEYS:
			_check(absf(float(c.declared[k]) - float(st[k])) <= 0.01, "%s declared.%s matches content" % [c.id, k])
		_check(absi(int(c.difficulty) - int(r.rating)) <= S.DIFFICULTY_TOLERANCE, "%s declared difficulty within 1 of rating" % c.id)
		# JSON round trip keeps the hash
		var back := F.from_json(F.to_json(c))
		_check(back.ok and V.validate_chunk(back.chunk).hash == r.hash, "%s JSON round trip keeps the hash" % c.id)
		# obstacle order and tag order do not change the hash
		var shuffled: Dictionary = c.duplicate(true)
		shuffled.obstacles.reverse()
		shuffled.tags.reverse()
		_check(V.validate_chunk(shuffled).hash == r.hash, "%s hash independent of list order" % c.id)


# ---- authoring rules (role, band, unlock, archetypes) -----------------------------------------
func _test_design_rules(chunks: Array) -> void:
	print("-- design rules")
	var roles := {}
	var arch_chunks := {}
	for c in chunks:
		roles[c.role] = int(roles.get(c.role, 0)) + 1
		_check(_band_ok(int(c.difficulty), c.chambers), "%s difficulty %d inside the band of EVERY allowed chamber" % [c.id, c.difficulty])
		var top := 0.0
		var kinds := {}
		for o in c.obstacles:
			top = maxf(top, float(S.archetype(o.archetype).unlock))
			kinds[o.archetype] = true
		for k in kinds:
			arch_chunks[k] = int(arch_chunks.get(k, 0)) + 1
		_check(is_equal_approx(float(c.unlock_m), top) or float(c.unlock_m) == 30.0 and top <= 30.0, "%s unlock_m equals its newest archetype unlock (%s vs %s)" % [c.id, c.unlock_m, top])
		_check(c.chambers.size() >= 1 and c.length >= 30.0 and c.length <= 60.0, "%s size sane" % c.id)
		_check(c.entry_clearance >= 6.0 and c.exit_clearance >= 6.0, "%s keeps at least 6 m clearance at both ends" % c.id)
		_check(c.mirrorable and c.lane_offset_max > 0.0, "%s uses seeded mirroring and lane offsets" % c.id)
		_check(c.tags.size() >= 2, "%s has at least two tags" % c.id)
	_check(roles.get("opener", 0) == 3 and roles.get("breather", 0) == 3 and roles.get("reward", 0) == 4
		and roles.get("pressure", 0) == 8 and roles.get("set_piece", 0) == 6, "role mix 3 / 3 / 4 / 8 / 6 (%s)" % str(roles))
	for a in S.ARCHETYPES:
		_check(int(arch_chunks.get(a, 0)) >= 2, "archetype %s appears in at least 2 chunks (%d)" % [a, int(arch_chunks.get(a, 0))])
	# openers can start the level (first row is 30 m): no hazard, unlock <= 30
	for c in chunks:
		if c.role == "opener":
			_check(float(c.unlock_m) <= S.FIRST_ROW_M and 0 in c.chambers, "%s can be the first chunk" % c.id)
	# variety: no two chunks share the same complete composition, and the threat patterns differ widely
	var sigs := {}
	var full := {}
	for c in chunks:
		sigs[_signature(c)] = true
		full[_signature(c) + "|" + _composition(c)] = true
	_check(full.size() == 24, "all 24 chunks have a different threat pattern + composition (%d)" % full.size())
	_check(sigs.size() >= 12, "at least 12 distinct threat-archetype sequences (%d)" % sigs.size())


func _composition(c: Dictionary) -> String:
	var counts := {}
	for o in c.obstacles:
		var cat := String(o.get("category", S.archetype(o.archetype).cat))
		var k := "%s:%s" % [o.archetype, cat]
		counts[k] = int(counts.get(k, 0)) + 1
	var keys := counts.keys()
	keys.sort()
	return ",".join(PackedStringArray(keys.map(func(k): return "%s=%d" % [k, counts[k]])))


func _signature(c: Dictionary) -> String:
	var parts: Array = []
	var ts: Array = []
	for o in c.obstacles:
		var cat := String(o.get("category", S.archetype(o.archetype).cat))
		if cat == "mandatory" or cat == "hazard":
			ts.append(o)
	ts.sort_custom(func(a, b): return float(a.z) < float(b.z))
	for o in ts:
		parts.append(String(o.archetype))
	return ",".join(PackedStringArray(parts))


# ---- coverage of the four chambers ------------------------------------------------------------
func _test_coverage(chunks: Array) -> void:
	print("-- chamber coverage")
	var need := [8, 14, 14, 12]
	for ch in 4:
		var n := 0
		var roles := {}
		var relief := 0
		for c in chunks:
			if ch in c.chambers:
				n += 1
				roles[c.role] = true
				var st := F.stats(c.obstacles)
				if c.role == "breather" or (c.role == "reward" and int(st.required_shots) <= S.BREATHER_MAX_SHOTS):
					relief += 1
		_check(n >= int(need[ch]), "%s has %d chunks (need %d)" % [B.CHAMBER_NAMES[ch], n, need[ch]])
		_check(relief >= 2, "%s has at least 2 relief chunks (%d)" % [B.CHAMBER_NAMES[ch], relief])
		_check(roles.has("pressure") or roles.has("set_piece"), "%s has pressure content" % B.CHAMBER_NAMES[ch])
	var first := 0
	for c in chunks:
		if c.role == "opener":
			first += 1
	_check(first == 3, "three different level openers")
	# chunks that exist only for Hollow Spire
	var spire_only := 0
	for c in chunks:
		if c.chambers == [3]:
			spire_only += 1
	_check(spire_only == 2, "two Hollow-Spire-only set pieces")
	# every chamber boundary can be straddled by some chunk
	for pair in [[0, 1], [1, 2], [2, 3]]:
		var k := 0
		for c in chunks:
			if pair[0] in c.chambers and pair[1] in c.chambers:
				k += 1
		_check(k >= 4, "chambers %d and %d share at least 4 straddling chunks (%d)" % [pair[0], pair[1], k])


# ---- fingerprint (any edit to a chunk must be deliberate) --------------------------------------
func _test_fingerprint(chunks: Array) -> void:
	print("-- fingerprint")
	var txt := FileAccess.get_file_as_string(FINGERPRINT)
	_check(txt != "", "fingerprint file exists")
	var want := {}
	var version := -1
	for line in txt.replace("\r\n", "\n").split("\n"):   # Windows checkouts may use CRLF
		if line.begins_with("# library_version"):
			version = int(line.split(" ")[2])
		elif line != "" and not line.begins_with("#"):
			var p := line.split("\t")
			want[p[0]] = p[1]
	_check(version == Lib.LIBRARY_VERSION, "fingerprint file is for library version %d (file says %d)" % [Lib.LIBRARY_VERSION, version])
	_check(want.size() == 24, "fingerprint lists 24 chunks")
	for c in chunks:
		_check(want.get(c.id, "") == V.validate_chunk(c).hash, "%s hash matches the fingerprint" % c.id)


# ---- 1,000 deterministic variants per chunk ----------------------------------------------------
func _starts(n: Dictionary) -> Array:
	var out: Array = []
	var last := 0.0
	for o in n.obstacles:
		last = maxf(last, float(o.z))
	var s := maxf(S.FIRST_ROW_M, ceilf(float(n.unlock_m)))
	while s + last <= S.LEVEL_LENGTH - S.FINISH_MARGIN:
		var cs := S.chamber_of(s)
		var ce := S.chamber_of(minf(s + float(n.length), S.LEVEL_LENGTH) - 1e-6)
		if cs in n.chambers and ce in n.chambers:
			out.append(s)
		s += 1.0
	return out


func _test_variants(chunks: Array) -> void:
	print("-- %d deterministic variants per chunk" % VARIANTS)
	var bad := 0
	var total := 0
	for c in chunks:
		var n: Dictionary = V.validate_chunk(c).normalized
		var starts := _starts(n)
		_check(starts.size() >= 40, "%s has valid placements (%d)" % [c.id, starts.size()])
		var distinct := {}
		var mirrored := 0
		for k in VARIANTS:
			var v := F.variation(9000 + 7919 * k, k % 13, n)
			var start: float = starts[(k * 37 + k % 13) % starts.size()]
			var placed := F.instantiate(n, start, v)
			var lay := V.validate_layout(placed)
			total += 1
			if not lay.ok:
				bad += 1
				if bad <= 5:
					print("    variant failure: ", c.id, " k=", k, " ", V.codes(lay.issues))
			distinct[F.layout_hash(placed)] = true
			mirrored += 1 if v.mirror else 0
			if k < 3:
				# determinism: the same inputs give the same layout
				_check(F.layout_hash(F.instantiate(n, start, v)) == F.layout_hash(placed), "%s instantiate is deterministic" % c.id)
		_check(distinct.size() >= 990, "%s variants are almost all distinct (%d of %d)" % [c.id, distinct.size(), VARIANTS])
		_check(mirrored > 380 and mirrored < 560, "%s mirror rate about one half (%d)" % [c.id, mirrored])
	_check(bad == 0, "%d of %d variants have validator errors" % [bad, total])
	# the global random generator is never touched
	seed(777)
	var expect := randi()
	seed(777)
	for c in chunks:
		var n: Dictionary = V.validate_chunk(c).normalized
		F.instantiate(n, 100.0, F.variation(5, 1, n))
	_check(randi() == expect, "library use does not consume the global random generator")


# ---- complete layouts from the hand-ordered reference sequences ---------------------------------
func _test_sequences() -> void:
	print("-- reference sequences (complete layouts)")
	var seqs: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SEQUENCES))
	_check(seqs.size() == 8, "8 reference sequences")
	var used := {}
	var hashes := {}
	for name in seqs:
		var list: Array = []
		for id in seqs[name]:
			used[id] = true
			var c := Lib.get_chunk(id)
			_check(not c.is_empty(), "%s: chunk %s exists" % [name, id])
			list.append(c)
		var first_hash := ""
		for seed_ in LEVEL_SEEDS:
			var r := V.validate_sequence(list, seed_)
			_check(r.ok, "%s seed %d: valid complete layout (%s)" % [name, seed_, str(V.codes(V.errors(r.issues)))])
			_check(float(r.min_window) >= S.MIN_WINDOW_S, "%s seed %d: every window >= 0.25 s (%.3f)" % [name, seed_, r.min_window])
			var stress := V.validate_sequence(list, seed_, {"speed": "max"})
			_check(float(stress.min_window) >= S.MIN_WINDOW_S, "%s seed %d: 18 m/s stress >= 0.25 s (%.3f)" % [name, seed_, stress.min_window])
			var again := V.validate_sequence(list, seed_)
			_check(again.layout_hash == r.layout_hash, "%s seed %d: layout hash is stable" % [name, seed_])
			hashes[r.layout_hash] = true
			if first_hash == "":
				first_hash = r.layout_hash
	_check(used.size() == 24, "the reference sequences use all 24 chunks (%d)" % used.size())
	_check(hashes.size() == 64, "64 different assembled layouts (%d)" % hashes.size())


# ---- isolation: nothing loads the library, Phase 3 stays the default ----------------------------
func _code_lines(path: String) -> Array:
	var out: Array = []
	for line in FileAccess.get_file_as_string(path).split("\n"):
		var t := String(line).strip_edges()
		if t == "" or t.begins_with("#"):
			continue
		out.append(t)
	return out


func _scan_dir(dir: String, hits: Array) -> void:
	var d := DirAccess.open(dir)
	if d == null:
		return
	for f in d.get_files():
		if f.ends_with(".gd") and not dir.begins_with("res://tests"):
			var txt := FileAccess.get_file_as_string(dir.path_join(f))
			if txt.contains("chunk_library"):
				hits.append(dir.path_join(f))
	for sub in d.get_directories():
		if sub != ".godot":
			_scan_dir(dir.path_join(sub), hits)


func _test_isolation() -> void:
	print("-- isolation")
	for line in _code_lines("res://scripts/generation/chunk_library.gd"):
		for w in FORBIDDEN:
			_check(not String(line).contains(w), "library code has no '%s' (%s)" % [w, String(line).substr(0, 40)])
		_check(not String(line).begins_with("const") or not String(line).contains("preload"), "library has no preload")
	var hits: Array = []
	_scan_dir("res://scripts", hits)
	_check(FileAccess.get_file_as_string("res://main.gd").find("chunk_library") < 0, "main.gd does not mention the library")
	# Step 6 (approved): the isolated planner is the only script that may load the library.
	var other: Array = hits.filter(func(h): return not String(h).ends_with("/chunk_planner.gd"))
	_check(other.is_empty(), "no game script loads the library except the isolated planner (%s)" % str(other))
	_check(Sel.DEFAULT == Sel.PHASE3, "Phase 3 is still the default generator")
	_check(Sel.problem(Sel.CHUNK) != "", "the chunk generator is still reported as not implemented")
	_check(Sel.resolve(Sel.CHUNK, PackedStringArray(), false) == Sel.PHASE3, "release builds ignore the chunk request")
