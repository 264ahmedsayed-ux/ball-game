extends SceneTree
##   godot --headless --path . -s experiments/frost_break/refined/fracture_refined_test.gd
const Fracture := preload("res://experiments/frost_break/refined/fracture_mesh.gd")
const Base := preload("res://experiments/frost_break/fracture_mesh.gd")
const PaneBreak := preload("res://experiments/frost_break/refined/pane_break.gd")
var passed := 0
var failed := 0


func _check(ok: bool, what: String) -> void:
	passed += int(ok)
	failed += int(not ok)
	if not ok:
		print("FAIL " + what)


## Fraction of sample points covered by exactly one piece (an area sum alone would hide overlaps).
func _coverage(list: Array, half: float, rng: RandomNumberGenerator) -> float:
	var good := 0
	for i in 500:
		var p := Vector2(rng.randf_range(-half, half), rng.randf_range(-half, half))
		var n := 0
		for poly in list:
			n += int(Geometry2D.is_point_in_polygon(p, poly))
		good += int(n == 1)
	return good / 500.0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var w := PaneBreak.PANE
	var worst := 0.0
	var cover := 1.0
	var counts: Array[int] = []
	var small := 0
	var total_pieces := 0
	var rng := RandomNumberGenerator.new()
	for s in 300:
		rng.seed = s
		var impact := Vector2(rng.randf_range(-0.9, 0.9), rng.randf_range(-0.9, 0.9))
		var pieces := Fracture.pieces(w, w, impact, s)
		var total := 0.0
		var inside := true
		for p in pieces:
			total += Base.area(p)
			total_pieces += 1
			small += int(Base.area(p) < 0.02)
			for v in p:
				inside = inside and absf(v.x) <= w / 2 + 0.001 and absf(v.y) <= w / 2 + 0.001
		worst = maxf(worst, absf(total - w * w) / (w * w))
		cover = minf(cover, _coverage(pieces, w / 2, rng))
		counts.append(pieces.size())
		_check(inside, "seed %d: inside the pane" % s)
		_check(pieces == Fracture.pieces(w, w, impact, s), "seed %d: same seed, same pieces" % s)
	var small_share := float(small) / total_pieces
	_check(worst < 0.02, "area sum (worst error %.3f%%)" % (worst * 100.0))
	_check(cover > 0.97, "points covered exactly once, worst seed %.1f%%" % (cover * 100.0))
	_check(small_share < 0.06, "very small large-pieces: %.1f%%" % (100.0 * small_share))
	_check(Fracture.pieces(w, w, Vector2.ZERO, 1) != Fracture.pieces(w, w, Vector2.ZERO, 2), "different seeds differ")
	var p := PaneBreak.new()
	root.add_child(p)
	p.setup()
	var tri := 0
	var most := 0
	for k in p.meshes:
		var st: Dictionary = p.meshes[k]
		tri = maxi(tri, st.triangles)
		most = maxi(most, st.large - st.split + st.children + st.splinters)
		_check(st.glints == st.large + st.children, "one glint per fragment")
	_check(p.meshes.size() == 18 and tri < 1600, "18 meshes, max %d triangles" % tri)
	var nodes := p.get_child_count()
	for i in 40:
		p.spawn(Vector3(0, 0, -10), Vector3(0.2, 0.1, -10), Color.WHITE)
	_check(p.live_panes() == PaneBreak.POOL and p.recycled == 40 - PaneBreak.POOL, "pool capped, oldest reused")
	_check(p.get_child_count() == nodes, "no nodes created while breaking")
	for i in 200:
		p.step(0.02, 0.0)
	_check(p.live_panes() == 0, "all released after their life")
	p.spawn(Vector3(0, 0, -5), Vector3(0.5, 0, -5), Color.WHITE, 1)
	var mirrored: Dictionary = p.slots.filter(func(s): return s.live)[0]
	_check(mirrored.mi.scale.x == -1.0 and mirrored.mat.get_shader_parameter("impact").x < 0.0, "mirrored: impact is flipped into mesh space")
	p.step(0.01, -7.0)
	_check(p.live_panes() == 0, "released once behind the camera")
	counts.sort()
	print("large pieces %d..%d (median %d), small share %.1f%%, max fragments per break %d, max triangles %d, mesh build %.0f ms, worst coverage %.1f%%" % [
		counts[0], counts[-1], counts[counts.size() / 2], 100.0 * small_share, most, tri, p.build_ms, cover * 100.0])
	print("refined fracture tests: %d passed, %d failed  REFINED_FRACTURE %s" % [passed, failed, "PASS" if failed == 0 else "FAIL"])
	quit(1 if failed else 0)
