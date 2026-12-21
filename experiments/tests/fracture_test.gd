extends SceneTree
##   godot --headless --path . -s experiments/tests/fracture_test.gd
const Fracture := preload("res://experiments/frost_break/fracture_mesh.gd")
const PaneBreak := preload("res://experiments/frost_break/pane_break.gd")
var passed := 0
var failed := 0


func _check(ok: bool, what: String) -> void:
	passed += int(ok)
	failed += int(not ok)
	if not ok:
		print("FAIL " + what)


func _initialize() -> void:
	var w := PaneBreak.PANE
	var worst := 0.0
	var lo := 999
	var hi := 0
	for s in 200:
		var rng := RandomNumberGenerator.new()
		rng.seed = s
		var impact := Vector2(rng.randf_range(-0.9, 0.9), rng.randf_range(-0.9, 0.9))
		var pieces := Fracture.pieces(w, w, impact, s)
		var total := 0.0
		var inside := true
		for p in pieces:
			total += Fracture.area(p)
			for v in p:
				inside = inside and absf(v.x) <= w / 2 + 0.001 and absf(v.y) <= w / 2 + 0.001
		worst = maxf(worst, absf(total - w * w) / (w * w))
		lo = mini(lo, pieces.size())
		hi = maxi(hi, pieces.size())
		_check(inside, "seed %d: pieces stay inside the pane" % s)
		_check(pieces == Fracture.pieces(w, w, impact, s), "seed %d: deterministic" % s)
	_check(worst < 0.02, "pieces tile the pane (worst area error %.3f%%)" % (worst * 100.0))
	var p := PaneBreak.new()
	root.add_child(p)
	p.setup()
	var tri := 0
	var ch := 0
	for k in p.meshes:
		tri = maxi(tri, p.meshes[k].triangles)
		ch = maxi(ch, p.meshes[k].large - p.meshes[k].split + p.meshes[k].children + p.meshes[k].splinters)
	_check(p.meshes.size() == 18 and tri < 1500, "18 meshes, max %d triangles" % tri)
	var nodes := p.get_child_count()
	for i in 40:
		p.spawn(Vector3(0, 0, -10), Vector3(0.2, 0.1, -10), Color.WHITE)
	_check(p.live_panes() == PaneBreak.POOL and p.recycled == 40 - PaneBreak.POOL, "pool is capped at %d, oldest reused" % PaneBreak.POOL)
	_check(p.get_child_count() == nodes, "no nodes created while breaking")
	for i in 200:
		p.step(0.02, 0.0)
	_check(p.live_panes() == 0, "all panes released after their life")
	p.spawn(Vector3(0, 0, -5), Vector3(0, 0, -5), Color.WHITE)
	p.step(0.01, -7.0)
	_check(p.live_panes() == 0, "released once behind the camera")
	print("large pieces %d..%d, max pieces per break %d, max triangles %d, mesh build %.0f ms" % [lo, hi, ch, tri, p.build_ms])
	print("fracture tests: %d passed, %d failed  FRACTURE %s" % [passed, failed, "PASS" if failed == 0 else "FAIL"])
	quit(1 if failed else 0)
