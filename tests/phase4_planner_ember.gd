extends SceneTree
const P := preload("res://scripts/generation/chunk_planner.gd")
const B := preload("res://scripts/generation/chunk_budgets.gd")
const ENF := ["total", "mandatory_hazard", "base_points", "required_shots", "pods"]
var rows: Array = []
func _initialize() -> void:
	var cfg: Dictionary = P.check_config({}).config
	var chunks: Array = P.pool()
	var ss := {"expanded": 0, "joins_checked": 0, "join_rejects": 0, "local_rejects": 0, "why": {}}
	var root := {"ids": [], "chunks": [], "placed": [], "counts": [], "end": 30.0, "pressure_run": 0, "cum": P._empty_cum(), "rank": 0.0, "sig": 17, "uses": {}}
	_dfs(root, 0, chunks, cfg, ss, 3)
	print("legal Ember prefixes: ", rows.size())
	var ok := 0
	var best := []
	for r in rows:
		var mx := 0.0
		for m in ENF:
			mx = maxf(mx, absf(B.deviation(float(r.cum[0][m]), B.target(0, m))))
		r["mx"] = mx
		if mx <= 0.15: ok += 1
	rows.sort_custom(func(a, b): return a.mx < b.mx)
	print("within +-15% on all five enforced metrics (single seed): ", ok)
	for i in rows.size():
		var r = rows[i]
		var d := ""
		for m in ENF: d += " %s %+.0f%%" % [m.substr(0, 4), B.deviation(float(r.cum[0][m]), B.target(0, m)) * 100.0]
		print("  maxdev %.1f%% " % (r.mx * 100.0), r.ids, d)
	# distribution of Ember pods and base points over all legal prefixes
	var pods := {}
	for r in rows: pods[int(r.cum[0].pods)] = int(pods.get(int(r.cum[0].pods), 0)) + 1
	print("Ember pods histogram (legal prefixes): ", pods)
	quit()
func _dfs(st: Dictionary, depth: int, chunks: Array, cfg: Dictionary, ss: Dictionary, max_depth: int) -> void:
	if float(st.end) >= 125.0:
		rows.append({"ids": st.ids, "cum": st.cum})
		return
	if depth >= max_depth: return
	for ci in chunks.size():
		var ch: Dictionary = P._extend(st, chunks[ci], ci, 1, cfg, ss)
		if not ch.is_empty():
			_dfs(ch, depth + 1, chunks, cfg, ss, max_depth)
