extends SceneTree
## Phase 4 Step 5: STUDY of the first 24 chunks (report generator, not a pass/fail test).
## Prints, for the library in scripts/generation/chunk_library.gd:
##   A  per-chunk table (role, size, composition, shots, rewards, reaction windows, budget shares)
##   B  1,000 deterministic variants per chunk (geometry, timing, stress mode at 18 m/s)
##   C  variety analysis
##   D  reference sequences (hand-ordered complete layouts) x 8 level seeds: validator, fairness, budgets
##   E  85% bot on those complete layouts (ammunition starvation and completion reported separately)
## Nothing here chooses chunks (that is the Step 6 planner) and nothing touches the running game: the bot
## only READS the shipped strategy models (StrategyState, ObstacleDefs) exactly as tests/phase3_bot.gd does.
## Run: Godot --headless --path . -s tests/phase4_library_study.gd
const Lib := preload("res://scripts/generation/chunk_library.gd")
const V := preload("res://scripts/generation/chunk_validator.gd")
const F := preload("res://scripts/generation/chunk_format.gd")
const S := preload("res://scripts/generation/chunk_schema.gd")
const B := preload("res://scripts/generation/chunk_budgets.gd")

const SEEDS := [1, 2, 3, 21, 22, 100, 777, 12345]
const VARIANTS := 1000
const BOT_RUNS_PER_LAYOUT := 5
const SKILLS := [1.0, 0.85, 0.7]
const SHORT := {"frost_pane": "pane", "resin_wall": "resin", "obsidian_slab": "obs", "slider_gate": "slider",
	"prism_spinner": "spin", "pulse_bloom": "bloom", "ember_mine": "mine", "brass_pendulum": "pend", "seed_pod": "pod"}
const ARCH_ORDER := ["frost_pane", "resin_wall", "obsidian_slab", "slider_gate", "prism_spinner", "pulse_bloom",
	"ember_mine", "brass_pendulum", "seed_pod"]
const ROLE_ORDER := ["opener", "breather", "reward", "pressure", "set_piece"]


func _initialize() -> void:
	_run.call_deferred()


func _p(s := "") -> void:
	print(s)


func _fmt(v: float, d := 2) -> String:
	if is_inf(v):
		return "n/a"
	return ("%." + str(d) + "f") % v


func _chunks() -> Array:
	var out: Array = []
	for c in Lib.all():
		out.append(c)
	return out


func _run() -> void:
	var chunks := _chunks()
	_p("PHASE4 LIBRARY STUDY  library_version=%d  chunks=%d" % [Lib.LIBRARY_VERSION, chunks.size()])
	_a_table(chunks)
	_b_variants(chunks)
	_c_variety(chunks)
	var layouts := _d_sequences()
	_d4_capacity(chunks)
	_e_bot(layouts)
	_p("STUDY DONE")
	quit()


# ------------------------------------------------------------------------------------------------
# A. per-chunk table
# ------------------------------------------------------------------------------------------------
static func composition(n: Dictionary) -> Dictionary:
	var c := {}
	for o in n.obstacles:
		var key: String = SHORT[o.archetype]
		if o.archetype == "frost_pane":
			key = "pane" if o.category == "mandatory" else "fill"
		c[key] = int(c.get(key, 0)) + 1
	return c


static func comp_text(n: Dictionary) -> String:
	var c := composition(n)
	var order := ["pane", "resin", "obs", "slider", "mine", "pend", "fill", "spin", "bloom", "pod"]
	var parts: Array = []
	for k in order:
		if c.has(k):
			parts.append("%d %s" % [c[k], k])
	return ", ".join(PackedStringArray(parts))


static func refund_potential(n: Dictionary) -> Dictionary:
	var pods := 0
	var spin := 0
	var bloom := 0
	for o in n.obstacles:
		match o.archetype:
			"seed_pod": pods += 1
			"prism_spinner": spin += 1
			"pulse_bloom": bloom += 1
	return {"pods": pods, "spinners": spin, "blooms": bloom, "sparks": pods * 5 + spin * 3 + bloom * 2}


## [min window, tight windows, groups] of the chunk alone at a constant speed.
static func chunk_windows(n: Dictionary, speed: float) -> Dictionary:
	var groups := V.threat_groups(n.obstacles)
	var ws := V.windows(groups, func(_z): return speed)
	var mn := INF
	var tight := 0
	var run := 0
	var max_run := 0
	for w in ws:
		mn = minf(mn, float(w.window))
		if float(w.window) < S.TIGHT_WINDOW_S:
			tight += 1
			run += 1
			max_run = maxi(max_run, run)
		else:
			run = 0
	var peak := 0
	var j := 0
	var total := 0
	for i in groups.size():
		total += int(groups[i].shots)
		while float(groups[i].z) - float(groups[j].z) >= S.SPARK_RANGE:
			total -= int(groups[j].shots)
			j += 1
		peak = maxi(peak, total)
	return {"min": mn, "tight": tight, "max_run": max_run, "groups": groups.size(), "peak30": peak}


static func ceiling_use(st: Dictionary, length: float, chambers: Array) -> Dictionary:
	var worst := 0.0
	var which := ""
	for m in B.CEILING_METRICS:
		var best := 0.0
		for c in chambers:
			best = maxf(best, B.share(int(c), m, length) * B.CHUNK_SHARE_CEILING)
		best = maxf(best, 3.0 if m == "required_shots" else 1.0)
		var u := float(st[m]) / best
		if u > worst:
			worst = u
			which = m
	return {"use": worst, "metric": which}


func _a_table(chunks: Array) -> void:
	_p()
	_p("## A. PER-CHUNK TABLE")
	_p("id | role | len | chambers | unlock | diff(decl/rated) | composition | mand | haz | opt | filler | pods | req shots | pts | ammo d85 | refund sparks (pods/spin/bloom)")
	var rows := {}
	for c in chunks:
		var r := V.validate_chunk(c)
		var n: Dictionary = r.normalized
		var st: Dictionary = r.stats
		var rf := refund_potential(n)
		rows[c.id] = r
		_p("%s | %s | %s | %s | %s | %d/%d | %s | %d | %d | %d | %d | %d | %d | %d | %s | %d (%d/%d/%d)" % [
			n.id, n.role, _fmt(n.length, 0), str(n.chambers), _fmt(n.unlock_m, 0), n.difficulty, r.rating, comp_text(n),
			st.mandatory, st.hazard, st.optional, st.filler, st.pods, st.required_shots, st.base_points, _fmt(st.ammo_delta_85, 2),
			rf.sparks, rf.pods, rf.spinners, rf.blooms])
	_p()
	_p("### A2 reaction windows (seconds per required shot) and clearances")
	_p("id | validator speed m/s | min window | tight(<0.5) | max tight run | peak shots/30m | groups | min window @18 stress | entry gap m | exit gap m | min window per allowed chamber end speed")
	for c in chunks:
		var n: Dictionary = rows[c.id].normalized
		var vmax := S.max_speed_for_chambers(n.chambers)
		var w := chunk_windows(n, vmax)
		var w18 := chunk_windows(n, 18.0)
		var groups := V.threat_groups(n.obstacles)
		var entry: float = groups[0].z if groups.size() > 0 else 0.0
		var exit_gap: float = n.length - float(groups[-1].z) if groups.size() > 0 else 0.0
		var per: Array = []
		for ch in n.chambers:
			var wc := chunk_windows(n, S.speed_at((int(ch) + 1) * S.CHAMBER_LEN))
			per.append("c%d:%s" % [ch, _fmt(wc.min, 3)])
		_p("%s | %s | %s | %d | %d | %d | %d | %s | %s | %s | %s" % [n.id, _fmt(vmax, 1), _fmt(w.min, 3), w.tight, w.max_run,
			w.peak30, w.groups, _fmt(w18.min, 3), _fmt(entry, 1), _fmt(exit_gap, 1), " ".join(PackedStringArray(per))])
	_p()
	_p("### A3 budget contribution: density vs chamber budget (1.00 = exactly the Phase 3 8-seed mean per metre) and share of the chamber budget")
	_p("id | chamber | total x (share%) | mand+haz x (share%) | points x (share%) | shots x (share%) | pods x (share%) | filler share of chamber cap% | max chunk-ceiling use")
	for c in chunks:
		var n: Dictionary = rows[c.id].normalized
		var st: Dictionary = rows[c.id].stats
		var cu := ceiling_use(st, n.length, n.chambers)
		for ch in n.chambers:
			var cells: Array = []
			for m in ["total", "mandatory_hazard", "base_points", "required_shots", "pods"]:
				var tgt := B.target(int(ch), m)
				var dens: float = (float(st[m]) / float(n.length)) / (tgt / S.CHAMBER_LEN)
				var share: float = float(st[m]) / tgt * 100.0
				cells.append("%s (%s%%)" % [_fmt(dens, 2), _fmt(share, 0)])
			_p("%s | %s | %s | %s%% | %s" % [n.id, B.CHAMBER_NAMES[int(ch)], " | ".join(PackedStringArray(cells)),
				_fmt(float(st.filler) / float(B.FILLER_CAP[int(ch)]) * 100.0, 0), _fmt(cu.use, 2) + " (" + cu.metric + ")"])
	_p()
	_p("### A4 validate_chunk verdicts")
	var bad := 0
	for c in chunks:
		var r: Dictionary = rows[c.id]
		var ec := V.codes(V.errors(r.issues))
		var wc2 := V.codes(r.issues.filter(func(i): return i.severity == "warning"))
		if not r.ok:
			bad += 1
		_p("%s | %s | errors=%s warnings=%s | hash=%s" % [c.id, "VALID" if r.ok else "INVALID", str(ec), str(wc2), r.hash.substr(0, 16)])
	_p("validate_chunk: %d of %d valid" % [chunks.size() - bad, chunks.size()])


# ------------------------------------------------------------------------------------------------
# B. 1,000 deterministic variants per chunk
# ------------------------------------------------------------------------------------------------
static func valid_starts(n: Dictionary) -> Array:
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


func _b_variants(chunks: Array) -> void:
	_p()
	_p("## B. %d DETERMINISTIC VARIANTS PER CHUNK (level seed = 9000 + 7919 k, chunk index = k mod 13, start = a valid placement)" % VARIANTS)
	_p("id | valid starts | variants | mirrored | distinct layouts | geometry/timing errors | variants with overlap | with out_of_bounds | with optional_blocks_path | with reaction_window (placed, local speed) | stress 18 m/s: variants with window<0.25 | stress min window | lane offsets used")
	var tot_err := 0
	var tot_stress := 0
	var tot := 0
	for c in chunks:
		var n: Dictionary = V.validate_chunk(c).normalized
		var starts := valid_starts(n)
		var hashes := {}
		var mirrored := 0
		var errs := 0
		var ov := 0
		var oob := 0
		var opt := 0
		var rw := 0
		var stress_n := 0
		var stress_min := INF
		var offsets := {}
		for k in VARIANTS:
			var v := F.variation(9000 + 7919 * k, k % 13, n)
			var start: float = starts[(k * 37 + k % 13) % starts.size()]
			var placed := F.instantiate(n, start, v)
			var lay := V.validate_layout(placed)
			var codes := V.codes(lay.issues)
			if not lay.ok:
				errs += 1
			ov += 1 if "overlap" in codes else 0
			oob += 1 if "out_of_bounds" in codes else 0
			opt += 1 if "optional_blocks_path" in codes else 0
			rw += 1 if "reaction_window" in codes else 0
			if v.mirror:
				mirrored += 1
			offsets[v.lane_offset] = true
			hashes[F.layout_hash(placed)] = true
			var st := V.validate_layout(placed, {"speed": "max"})
			stress_min = minf(stress_min, float(st.min_window))
			if "reaction_window" in V.codes(st.issues):
				stress_n += 1
		tot += VARIANTS
		tot_err += errs
		tot_stress += stress_n
		_p("%s | %d | %d | %d | %d | %d | %d | %d | %d | %d | %d | %s | %d" % [n.id, starts.size(), VARIANTS, mirrored, hashes.size(),
			errs, ov, oob, opt, rw, stress_n, _fmt(stress_min, 3), offsets.size()])
	_p("variants checked: %d, with validator errors: %d, with stress-mode (18 m/s) window < 0.25 s: %d" % [tot, tot_err, tot_stress])


# ------------------------------------------------------------------------------------------------
# C. variety analysis
# ------------------------------------------------------------------------------------------------
static func threat_signature(n: Dictionary) -> String:
	var ts: Array = []
	for o in n.obstacles:
		if S.is_threat(o):
			ts.append(o)
	ts.sort_custom(func(a, b): return float(a.z) < float(b.z))
	var parts: Array = []
	for o in ts:
		var side := "C"
		if float(o.x) < -0.5:
			side = "L"
		elif float(o.x) > 0.5:
			side = "R"
		parts.append("%s%s" % [SHORT[o.archetype], side])
	return " > ".join(PackedStringArray(parts))


static func feature_vector(n: Dictionary) -> Array:
	var c := composition(n)
	var v: Array = []
	for k in ["pane", "resin", "obs", "slider", "mine", "pend", "fill", "spin", "bloom", "pod"]:
		v.append(float(c.get(k, 0)))
	var st := F.stats(n.obstacles)
	var groups := V.threat_groups(n.obstacles)
	var gap := 0.0
	for i in range(1, groups.size()):
		gap += float(groups[i].z) - float(groups[i - 1].z)
	gap = gap / maxf(1.0, float(groups.size() - 1))
	var ys := {}
	var xs_abs := 0.0
	for o in n.obstacles:
		ys[snappedf(float(o.y), 1.0)] = true
		xs_abs += absf(float(o.x))
	v.append(float(st.required_shots))
	v.append(float(groups.size()))
	v.append(float(n.length) / 10.0)
	v.append(gap / 10.0)
	v.append(float(ys.size()))
	v.append(xs_abs / float(n.obstacles.size()))
	return v


func _c_variety(chunks: Array) -> void:
	_p()
	_p("## C. VARIETY ANALYSIS")
	var norms: Array = []
	for c in chunks:
		norms.append(V.validate_chunk(c).normalized)
	_p("### C1 archetype usage (chunks containing it / total instances)")
	for a in ARCH_ORDER:
		var nc := 0
		var ni := 0
		for n in norms:
			var k := 0
			for o in n.obstacles:
				if o.archetype == a:
					k += 1
			ni += k
			nc += 1 if k > 0 else 0
		_p("%s | %d chunks | %d instances" % [a, nc, ni])
	_p("### C2 threat signatures (ordered mandatory/hazard obstacles with side L/C/R)")
	var seen := {}
	for n in norms:
		var sig := threat_signature(n)
		_p("%s | %s | %s" % [n.id, n.role, sig])
		seen[sig] = int(seen.get(sig, 0)) + 1
	var distinct_arch := {}
	for n in norms:
		var parts: Array = []
		for o in n.obstacles:
			if S.is_threat(o):
				parts.append(SHORT[o.archetype])
		var sorted_parts := parts.duplicate()
		sorted_parts.sort()
		distinct_arch[",".join(PackedStringArray(sorted_parts))] = true
	_p("distinct full threat signatures: %d of %d; distinct threat archetype multisets: %d" % [seen.size(), norms.size(), distinct_arch.size()])
	_p("### C3 feature distance (min-max normalised features; 0 = identical)")
	var fv: Array = []
	for n in norms:
		fv.append(feature_vector(n))
	var dims: int = fv[0].size()
	var mx: Array = []
	var mn: Array = []
	for d in dims:
		var hi := -INF
		var lo := INF
		for v in fv:
			hi = maxf(hi, float(v[d]))
			lo = minf(lo, float(v[d]))
		mx.append(hi)
		mn.append(lo)
	var pairs: Array = []
	var nearest: Array = []
	for i in norms.size():
		var best := INF
		var who := ""
		for j in norms.size():
			if i == j:
				continue
			var s := 0.0
			for d in dims:
				var span: float = maxf(float(mx[d]) - float(mn[d]), 1e-9)
				var diff: float = (float(fv[i][d]) - float(fv[j][d])) / span
				s += diff * diff
			var dist := sqrt(s / dims)
			if j > i:
				pairs.append({"a": norms[i].id, "b": norms[j].id, "d": dist})
			if dist < best:
				best = dist
				who = norms[j].id
		nearest.append({"id": norms[i].id, "who": who, "d": best})
	pairs.sort_custom(func(p, q): return p.d < q.d)
	_p("closest 8 pairs:")
	for i in 8:
		_p("  %s <-> %s : %s" % [pairs[i].a, pairs[i].b, _fmt(pairs[i].d, 3)])
	var mean_d := 0.0
	for p in pairs:
		mean_d += p.d
	_p("mean pairwise distance: %s; min: %s; max: %s" % [_fmt(mean_d / pairs.size(), 3), _fmt(pairs[0].d, 3), _fmt(pairs[-1].d, 3)])
	nearest.sort_custom(func(p, q): return p.d < q.d)
	_p("most similar chunk to each (lowest 6): " + "; ".join(PackedStringArray(nearest.slice(0, 6).map(func(e): return "%s~%s %s" % [e.id, e.who, _fmt(e.d, 3)]))))
	_p("### C4 distributions")
	var by_role := {}
	var by_diff := {}
	var by_ch := [0, 0, 0, 0]
	var by_len := {}
	for n in norms:
		by_role[n.role] = int(by_role.get(n.role, 0)) + 1
		by_diff[n.difficulty] = int(by_diff.get(n.difficulty, 0)) + 1
		for c in n.chambers:
			by_ch[int(c)] += 1
		by_len[n.length] = int(by_len.get(n.length, 0)) + 1
	_p("roles: " + str(by_role))
	_p("difficulty: " + str(by_diff))
	_p("chunks allowed per chamber (Ember, Tide, Spindle, Spire): " + str(by_ch))
	_p("distinct lengths: %d (%s)" % [by_len.size(), str(by_len.keys())])
	for ch in 4:
		var role_cnt := {}
		for n in norms:
			if ch in n.chambers:
				role_cnt[n.role] = int(role_cnt.get(n.role, 0)) + 1
		_p("  %s: %s" % [B.CHAMBER_NAMES[ch], str(role_cnt)])
	var spatial := {"centre lane": 0, "alternating sides": 0, "double (same-z pair)": 0, "overhead/below arch": 0}
	for n in norms:
		var groups := V.threat_groups(n.obstacles)
		for g in groups:
			if int(g.count) > 1:
				spatial["double (same-z pair)"] += 1
		var ys_off := false
		for o in n.obstacles:
			if absf(float(o.y)) >= 1.9 and o.archetype == "frost_pane":
				ys_off = true
		if ys_off:
			spatial["overhead/below arch"] += 1
		var sides := {}
		for o in n.obstacles:
			if S.is_threat(o):
				sides[snappedf(float(o.x), 1.0)] = true
		if sides.size() > 1:
			spatial["alternating sides"] += 1
		else:
			spatial["centre lane"] += 1
	_p("spatial devices (chunks / groups): " + str(spatial))


# ------------------------------------------------------------------------------------------------
# D. reference sequences (hand-ordered), 8 level seeds each
# ------------------------------------------------------------------------------------------------
func _d_sequences() -> Array:
	_p()
	_p("## D. REFERENCE SEQUENCES (hand-ordered complete layouts, 8 sequences x 8 level seeds)")
	var txt := FileAccess.get_file_as_string("res://tests/phase4_reference_sequences.json")
	var seqs: Dictionary = JSON.parse_string(txt)
	var layouts: Array = []
	var by_code := {}
	var n_ok := 0
	var n_all := 0
	var worst_stress := INF
	var stress_bad := 0
	var per_seq_stats := []
	var min_win := INF
	var max_tight_run := 0
	var peak_shots := 0
	_p("sequence | seeds ok / 8 | end m | chunks | validator min window (local speed) | stress min window (18 m/s flat) | min ammo (validator model) | error codes | warning codes")
	for name in seqs:
		var ids: Array = seqs[name]
		var chunk_list: Array = []
		for id in ids:
			chunk_list.append(Lib.get_chunk(id))
		var ok := 0
		var codes_e := {}
		var codes_w := {}
		var smin := INF
		var stmin := INF
		var amin := INF
		var end_m := 0.0
		for seed_ in SEEDS:
			var r := V.validate_sequence(chunk_list, seed_)
			var rs := V.validate_sequence(chunk_list, seed_, {"speed": "max"})
			n_all += 1
			if r.ok:
				ok += 1
				n_ok += 1
			for i in r.issues:
				if i.severity == "error":
					codes_e[i.code] = int(codes_e.get(i.code, 0)) + 1
				else:
					codes_w[i.code] = int(codes_w.get(i.code, 0)) + 1
			smin = minf(smin, float(r.min_window))
			stmin = minf(stmin, float(rs.min_window))
			amin = minf(amin, float(r.min_ammo))
			if float(rs.min_window) < S.MIN_WINDOW_S - S.WINDOW_EPS:
				stress_bad += 1
			var last: Dictionary = r.entries[-1] if r.entries.size() > 0 else {}
			end_m = float(last.get("start", 0.0)) + float(last.get("length", 0.0))
			layouts.append({"seq": name, "seed": seed_, "placed": r.placed, "result": r, "ids": ids})
			# fairness metrics on the assembled layout
			var groups := V.threat_groups(r.placed)
			var j := 0
			var total := 0
			for gi in groups.size():
				total += int(groups[gi].shots)
				while float(groups[gi].z) - float(groups[j].z) >= S.SPARK_RANGE:
					total -= int(groups[j].shots)
					j += 1
				peak_shots = maxi(peak_shots, total)
			var ws := V.windows(groups, func(z): return S.speed_at(z))
			var run := 0
			for w in ws:
				if float(w.window) < S.TIGHT_WINDOW_S:
					run += 1
					max_tight_run = maxi(max_tight_run, run)
				else:
					run = 0
		min_win = minf(min_win, smin)
		worst_stress = minf(worst_stress, stmin)
		_p("%s | %d/8 | %s | %d | %s | %s | %s | %s | %s" % [name, ok, _fmt(end_m, 0), ids.size(), _fmt(smin, 3), _fmt(stmin, 3),
			_fmt(amin, 1), str(codes_e), str(codes_w)])
		var per_seed: Array = []
		per_seq_stats.append(layouts[layouts.size() - 8].result.chamber_stats)
	_p("complete layouts: %d, validator ok: %d, with errors: %d" % [n_all, n_ok, n_all - n_ok])
	_p("assembled-layout fairness: min window (local speed) %s s; max consecutive tight windows %d (limit %d); peak required shots in 30 m %d (limit %d)" % [
		_fmt(min_win, 3), max_tight_run, S.MAX_TIGHT_RUN, peak_shots, S.MAX_SHOTS_PER_30M])
	_p("stress 18 m/s flat: layouts with a window < 0.25 s: %d of %d; lowest %s s" % [stress_bad, n_all, _fmt(worst_stress, 3)])
	# Chunk usage across the 8 reference sequences
	var usage := {}
	for name in seqs:
		for id in seqs[name]:
			usage[id] = int(usage.get(id, 0)) + 1
	_p("chunks used by the reference sequences: %d of %d (uses: %s)" % [usage.size(), Lib.CHUNK_COUNT, str(usage)])
	# Budget preview: the 8 sequences (each with a different level seed) as an 8-"seed" aggregate
	var per_seed2: Array = []
	for i in 8:
		per_seed2.append(layouts[i * 8 + i].result.chamber_stats)
	var agg := B.aggregate(per_seed2)
	_p("### D2 budget PREVIEW (the 8 reference layouts stand in for 8 seeds; this is NOT the Step 6 planner result)")
	_p("chamber | metric | mean | Phase 3 target | deviation | within +-15%% | enforced | per-layout min / max")
	for ch in agg.chambers:
		for m in ch.metrics:
			var d: Dictionary = ch.metrics[m]
			_p("%s | %s | %s | %s | %s%% | %s | %s | %s / %s" % [ch.name, m, _fmt(d.mean, 2), _fmt(d.target, 2), _fmt(d.deviation * 100.0, 1),
				"yes" if d.ok else "NO", "enforced" if d.enforced else "reported", _fmt(d.min, 1), _fmt(d.max, 1)])
	_p("aggregate verdict (enforced metrics only): %s; issues: %s" % ["PASS" if agg.ok else "FAIL", str(agg.issues.map(func(i): return "%s ch%s %s mean %s target %s" % [i.code, i.get("chamber", "-"), i.get("metric", "-"), _fmt(float(i.get("mean", 0.0)), 2), _fmt(float(i.get("target", 0.0)), 2)]))])
	# content caps
	_p("### D3 content caps on the 8 reference layouts (warning thresholds): filler per chamber vs cap 20/16/13/15")
	for i in 8:
		var st: Array = layouts[i * 8 + i].result.chamber_stats
		var f_: Array = []
		for c in 4:
			var over := int(st[c].filler) > B.FILLER_CAP[c]
			f_.append("%d%s" % [st[c].filler, "!" if over else ""])
		var maxwall := 0
		var fz: Array = []
		for o in layouts[i * 8 + i].placed:
			if o.archetype == "frost_pane" and o.category == "optional":
				fz.append(float(o.z))
		fz.sort()
		var s0 := 0
		for e in fz.size():
			while fz[e] - fz[s0] > S.GROUP_Z:
				s0 += 1
			maxwall = maxi(maxwall, e - s0 + 1)
		_p("%s: filler per chamber %s; largest filler wall %d (limit %d)" % [layouts[i * 8 + i].seq, str(f_), maxwall, S.MAX_FILLER_PER_WALL])
	return layouts



# ------------------------------------------------------------------------------------------------
# D4. library capacity: can ANY legal mix reach the chamber budgets? (estimate, not a planner)
# ------------------------------------------------------------------------------------------------
func _d4_capacity(chunks: Array) -> void:
	_p()
	_p("### D4 library capacity per chamber (estimate; Ember is measured over its populated 95 m, 30-125 m)")
	_p("Per metre densities x100. 'cycle' = the best / worst legal rhythm of two pressure-or-set-piece chunks plus one relief chunk (breather or light reward). Reachable = the +-15% band around the Phase 3 mean overlaps [cycle-min, cycle-max].")
	_p("chamber | metric | Phase 3 target per 100 m | lowest chunk | highest chunk | cycle min | cycle max | reachable within +-15%")
	var info: Array = []
	for c in chunks:
		var r := V.validate_chunk(c)
		info.append({"n": r.normalized, "st": r.stats})
	for ch in 4:
		var eff: float = 95.0 if ch == 0 else 125.0
		var press: Array = []
		var relief: Array = []
		var allc: Array = []
		for it in info:
			if ch not in it.n.chambers:
				continue
			allc.append(it)
			if it.n.role == "pressure" or it.n.role == "set_piece":
				press.append(it)
			elif it.n.role == "breather" or (it.n.role == "reward" and int(it.st.required_shots) <= S.BREATHER_MAX_SHOTS):
				relief.append(it)
		for m in ["total", "mandatory_hazard", "base_points", "required_shots", "pods"]:
			var tgt: float = B.target(ch, m) / eff * 100.0
			var dens := func(it): return float(it.st[m]) / float(it.n.length) * 100.0
			var lo := INF
			var hi := -INF
			for it in allc:
				lo = minf(lo, dens.call(it))
				hi = maxf(hi, dens.call(it))
			var cyc_hi := _cycle(press, relief, m, true)
			var cyc_lo := _cycle(press, relief, m, false)
			var ok := cyc_hi >= tgt * 0.85 and cyc_lo <= tgt * 1.15
			_p("%s | %s | %s | %s | %s | %s | %s | %s" % [B.CHAMBER_NAMES[ch], m, _fmt(tgt, 2), _fmt(lo, 2), _fmt(hi, 2), _fmt(cyc_lo, 2), _fmt(cyc_hi, 2),
				"yes" if ok else "NO (target above what the library can reach)" if cyc_hi < tgt * 0.85 else "NO (target below what the library can reach)"])


static func _cycle(press: Array, relief: Array, m: String, best: bool) -> float:
	var key := func(it): return float(it.st[m]) / float(it.n.length)
	var p2 := press.duplicate()
	var r2 := relief.duplicate()
	if best:
		p2.sort_custom(func(a, b): return key.call(a) > key.call(b))
		r2.sort_custom(func(a, b): return key.call(a) > key.call(b))
	else:
		p2.sort_custom(func(a, b): return key.call(a) < key.call(b))
		r2.sort_custom(func(a, b): return key.call(a) < key.call(b))
	var v := 0.0
	var l := 0.0
	for i in mini(2, p2.size()):
		v += float(p2[i].st[m])
		l += float(p2[i].n.length)
	if r2.size() > 0:
		v += float(r2[0].st[m])
		l += float(r2[0].n.length)
	return v / maxf(l, 1.0) * 100.0

# ------------------------------------------------------------------------------------------------
# E. 85% bot on complete layouts
# ------------------------------------------------------------------------------------------------
static func _cat_of(c: String) -> int:
	match c:
		"mandatory": return ObstacleDef.Category.MANDATORY
		"hazard": return ObstacleDef.Category.HAZARD
		"collectible": return ObstacleDef.Category.COLLECTIBLE
	return ObstacleDef.Category.OPTIONAL


static func to_level(placed: Array) -> Array:
	var out: Array = []
	for o in placed:
		out.append({"id": StringName(o.archetype), "pos": Vector3(float(o.x), float(o.y), -float(o.z)), "uid": out.size() + 1,
			"cat": _cat_of(String(o.category))})
	out.sort_custom(func(a, b): return a.pos.z > b.pos.z)
	return out


## tests/phase3_bot.gd _sim, with run diagnostics added (min sparks, starvation, crashes).
static func sim(level: Array, p: float, seed_: int) -> Dictionary:
	var g := RandomNumberGenerator.new()
	g.seed = seed_ * 7919 + int(p * 1000.0)
	var st := StrategyState.new()
	var sparks := Config.START_BALLS
	var min_sparks := sparks
	var below_floor := false
	var hit_zero := false
	var alive := {}
	for o in level:
		alive[o.uid] = true
	var finished := true
	var end_dist := Config.LEVEL_LENGTH
	var reason := ""
	var crashes := 0
	var shots_fired := 0
	for o in level:
		if not alive[o.uid]:
			continue
		var d := -float(o.pos.z)
		var def := ObstacleDefs.get_def(o.id)
		var now := d / 12.0
		st.tick(d)
		var cat: int = o.cat
		var engage := true
		if cat == ObstacleDef.Category.COLLECTIBLE:
			engage = g.randf() < p
		elif cat == ObstacleDef.Category.OPTIONAL:
			engage = g.randf() < p * 0.6
		if not engage:
			continue
		var need := def.hp
		var hits := 0
		var attempts := 0
		var must := cat == ObstacleDef.Category.MANDATORY or cat == ObstacleDef.Category.HAZARD
		var max_attempts := need + 2 if must else need + 1
		var dist_ahead := 28.0
		var sid := 0
		while hits < need and attempts < max_attempts:
			if sparks <= 0:
				break
			sparks -= 1
			shots_fired += 1
			attempts += 1
			var t := now + attempts * 0.3
			sid = st.on_fire(o.uid)
			if g.randf() < p:
				st.on_damage(sid, o.uid, t)
				hits += 1
				if hits >= need:
					var cands: Array = []
					if o.id == &"ember_mine":
						for q in level:
							if q.uid != o.uid and alive[q.uid] and absf(q.pos.z - o.pos.z) <= StrategyTuning.MINE_RADIUS:
								cands.append({"uid": q.uid, "def_id": q.id, "role": StrategyTuning.role_of(q.id), "pos": q.pos, "alive": true})
					var r := st.on_destroyed(sid, o.uid, o.id, t, dist_ahead, d, o.pos, cands)
					sparks += r.sparks
					for v in r.victims:
						alive[v] = false
					if def.reward_ammo > 0:
						sparks += def.reward_ammo
						st.on_ammo_reward(def.reward_ammo)
					alive[o.uid] = false
			st.on_spark_finished(sid)
			min_sparks = mini(min_sparks, sparks)
			if sparks <= 0:
				hit_zero = true
			if sparks < int(S.AMMO_FLOOR):
				below_floor = true
		if sparks <= 0 and hits < need:
			finished = false
			end_dist = d
			reason = "starved"
			break
		if hits < need and must:
			sparks = maxi(0, sparks - def.penalty)
			crashes += 1
			st.on_crash(o.uid, o.id)
			alive[o.uid] = false
			min_sparks = mini(min_sparks, sparks)
			if sparks < int(S.AMMO_FLOOR):
				below_floor = true
			if sparks <= 0:
				hit_zero = true
				finished = false
				end_dist = d
				reason = "crash_drained"
				break
	var res := st.finish_run(finished, sparks, Config.START_BALLS)
	res["end_dist"] = end_dist
	res["sparks_left"] = sparks
	res["finished"] = finished
	res["min_sparks"] = min_sparks
	res["below_floor"] = below_floor
	res["hit_zero"] = hit_zero
	res["reason"] = reason
	res["crashes_sim"] = crashes
	res["shots_fired"] = shots_fired
	return res


func _e_bot(layouts: Array) -> void:
	_p()
	_p("## E. BOT ON COMPLETE LAYOUTS (%d layouts x %d bot seeds = %d runs per skill)" % [layouts.size(), BOT_RUNS_PER_LAYOUT, layouts.size() * BOT_RUNS_PER_LAYOUT])
	_p("Definitions: completion = reached the finish. starvation = at least one required shot could not be fired because sparks were 0 (run ends), or sparks were drained to 0 by crash penalties. 'hit 0' = sparks reached 0 at any moment. below-12 = sparks fell under the old floor at some point (info only).")
	_p("skill | runs | completed % | starved (no ammo to shoot) % | crash-drained % | hit 0 sparks % | ever below 12 % | min sparks: mean / p5 / lowest | sparks at finish: mean / p5 | accuracy % | stars 0/1/2/3")
	var levels: Array = []
	for l in layouts:
		levels.append(to_level(l.placed))
	var worst_layouts := {}
	for p in SKILLS:
		var runs := 0
		var completed := 0
		var starved := 0
		var drained := 0
		var zero := 0
		var below := 0
		var mins: Array = []
		var lefts: Array = []
		var acc := 0.0
		var stars := [0, 0, 0, 0]
		for li in levels.size():
			for b in BOT_RUNS_PER_LAYOUT:
				var r := sim(levels[li], p, 1000 * (li + 1) + b)
				runs += 1
				completed += 1 if r.finished else 0
				starved += 1 if r.reason == "starved" else 0
				drained += 1 if r.reason == "crash_drained" else 0
				zero += 1 if r.hit_zero else 0
				below += 1 if r.below_floor else 0
				mins.append(r.min_sparks)
				lefts.append(r.sparks_left)
				acc += float(r.accuracy_pm)
				stars[r.stars] += 1
				if p == 0.85 and not r.finished:
					var key := "%s/seed %d" % [layouts[li].seq, layouts[li].seed]
					worst_layouts[key] = int(worst_layouts.get(key, 0)) + 1
		mins.sort()
		lefts.sort()
		var mm := 0.0
		for v in mins:
			mm += float(v)
		var lm := 0.0
		for v in lefts:
			lm += float(v)
		_p("%.2f | %d | %s | %s | %s | %s | %s | %s / %d / %d | %s / %d | %s | %s" % [p, runs, _fmt(completed * 100.0 / runs, 1), _fmt(starved * 100.0 / runs, 1),
			_fmt(drained * 100.0 / runs, 1), _fmt(zero * 100.0 / runs, 1), _fmt(below * 100.0 / runs, 1), _fmt(mm / runs, 1),
			mins[int(runs * 0.05)], mins[0], _fmt(lm / runs, 1), lefts[int(runs * 0.05)], _fmt(acc / runs / 10.0, 1), str(stars)])
	_p("85%% bot: layouts with any failed run: %d  %s" % [worst_layouts.size(), str(worst_layouts)])
	# per-sequence breakdown at 85%
	_p("per sequence at 85%: sequence | completed % | mean min sparks | mean sparks at finish | mean required shots | mean pod+reward sparks collected")
	var names := {}
	for l in layouts:
		names[l.seq] = true
	for name in names:
		var runs2 := 0
		var comp := 0
		var msum := 0.0
		var lsum := 0.0
		var rsum := 0.0
		var asum := 0.0
		for li in levels.size():
			if layouts[li].seq != name:
				continue
			var shots := 0
			for o in layouts[li].placed:
				if o.category == "mandatory" or o.category == "hazard":
					shots += int(ObstacleDefs.get_def(StringName(o.archetype)).hp)
			for b in BOT_RUNS_PER_LAYOUT:
				var r := sim(levels[li], 0.85, 1000 * (li + 1) + b)
				runs2 += 1
				comp += 1 if r.finished else 0
				msum += r.min_sparks
				lsum += r.sparks_left
				rsum += shots
				asum += float(r.ammo_rewards) + float(r.skill_recovered)
		_p("  %s | %s | %s | %s | %s | %s" % [name, _fmt(comp * 100.0 / runs2, 1), _fmt(msum / runs2, 1), _fmt(lsum / runs2, 1), _fmt(rsum / runs2, 1), _fmt(asum / runs2, 1)])
