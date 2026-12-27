extends SceneTree
## Chamber identity in GRAYSCALE (windowed, real renderer): each chamber is captured from three camera
## positions, converted to luminance only, and measured:
##   edge ratio  = mean |dI/dy| (horizontal edges) / mean |dI/dx| (vertical edges), side regions only
##   histogram   = L1 distance between the luminance histograms of two chambers
##   motifs      = scenery counted in the 150 m ahead of the camera
## Run: Godot --path . -s tests/phase3_identity_tests.gd -- <out_dir>
const NAMES := ["ember", "tide", "spindle", "spire"]
const CENTRES := [-62.0, -187.0, -312.0, -437.0]
const OFFS := [-24.0, 0.0, 24.0]
var main: Node
var out_dir := ""
var failed: Array[String] = []


func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	out_dir = a[0] if a.size() > 0 else ""
	DisplayServer.window_set_size(Vector2i(1280, 720))
	main = load("res://main.tscn").instantiate()
	main.autostart = true
	main.fixed_seed = 7
	main.endless = a.has("--endless")   # default: the 500 m level these identity rules were written for
	root.add_child(main)
	_run.call_deferred()


func _gray(img: Image) -> PackedFloat32Array:
	var w := img.get_width()
	var h := img.get_height()
	var out := PackedFloat32Array()
	out.resize(w * h)
	for y in h:
		for x in w:
			var c := img.get_pixel(x, y)
			out[y * w + x] = 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b
	return out


func _edges(g: PackedFloat32Array, w: int, h: int) -> Vector2:
	# side regions only (outer 30% each side), top 85% of the frame: the lane and the HUD strip are shared by all chambers
	var sx := 0.0
	var sy := 0.0
	var n := 0
	for y in range(2, int(h * 0.85), 2):
		for x in range(2, w - 2, 2):
			if x > w * 0.3 and x < w * 0.7:
				continue
			sx += absf(g[y * w + x + 1] - g[y * w + x - 1])
			sy += absf(g[(y + 1) * w + x] - g[(y - 1) * w + x])
			n += 1
	return Vector2(sx / n, sy / n)


func _hist(g: PackedFloat32Array) -> PackedFloat32Array:
	var hs := PackedFloat32Array()
	hs.resize(16)
	for v in g:
		hs[clampi(int(v * 16.0), 0, 15)] += 1.0
	for i in 16:
		hs[i] /= g.size()
	return hs


func _motifs(z: float) -> Dictionary:
	var art = main.world.env_art
	var cnt := {"wave": 0, "tower": 0, "shaft": 0}
	for kind in ["wave", "tower", "ribbon"]:
		var b: InstanceBatch = art.batches[kind]
		for h in b._slot_of.size():
			if b._slot_of[h] < 0:
				continue
			var t: Transform3D = b.get_xform(h)
			var ahead: float = z - t.origin.z
			if ahead < -10.0 or ahead > 150.0:
				continue
			if kind == "ribbon":
				if absf(t.basis.x.normalized().y) > 0.9:
					cnt["shaft"] += 1
			else:
				cnt[kind] += 1
	return cnt


func _run() -> void:
	for i in 5:
		await process_frame
	main.set_process(false)
	main.hud.visible = false
	for o in main.field.obstacles.duplicate():
		main.field.remove(o)
	var ratios: Array[float] = []
	var hists: Array = []
	var motifs: Array = []
	var shots: Array[String] = []
	for ci in 4:
		var rsum := 0.0
		var hsum := PackedFloat32Array()
		hsum.resize(16)
		var mot := {"wave": 0, "tower": 0, "shaft": 0}
		for off in OFFS:
			var z: float = CENTRES[ci] + off
			main.cam.position = Vector3(0, 0.5, z)
			main.cam.rotation = Vector3.ZERO
			for k in 3:
				main.world.update(z, 0.1, 0.0)
			if main.endless:   # rooms stream obstacles back in as the camera moves; only the environment is measured
				for o in main.field.obstacles.duplicate():
					main.field.remove(o)
			for i in 6:
				await process_frame
			await RenderingServer.frame_post_draw
			var img := root.get_texture().get_image()
			var g := _gray(img)
			var e := _edges(g, img.get_width(), img.get_height())
			rsum += e.y / maxf(e.x, 0.0001)
			var hh := _hist(g)
			for i in 16:
				hsum[i] += hh[i] / OFFS.size()
			var m := _motifs(z)
			for k in m:
				mot[k] = maxi(mot[k], m[k])
			if off == 0.0 and out_dir != "":
				# grayscale capture for the montage
				var gi := Image.create(img.get_width(), img.get_height(), false, Image.FORMAT_RGB8)
				for y in img.get_height():
					for x in img.get_width():
						var l := g[y * img.get_width() + x]
						gi.set_pixel(x, y, Color(l, l, l))
				var p := out_dir.path_join("gray_%s.png" % NAMES[ci])
				gi.save_png(p)
				img.save_png(out_dir.path_join("color_%s.png" % NAMES[ci]))
				shots.append(p)
		ratios.append(rsum / OFFS.size())
		hists.append(hsum)
		motifs.append(mot)
		print("%-8s H/V edge ratio %.2f   motifs in 150 m: %s" % [NAMES[ci], ratios[ci], str(mot)])
	var dist := func(a: PackedFloat32Array, b: PackedFloat32Array) -> float:
		var d := 0.0
		for i in 16:
			d += absf(a[i] - b[i])
		return d
	var tide_spire: float = dist.call(hists[1], hists[3])
	print("histogram distance tide-spire %.3f  tide-ember %.3f  spire-ember %.3f  spire-spindle %.3f" % [tide_spire, dist.call(hists[1], hists[0]), dist.call(hists[3], hists[0]), dist.call(hists[3], hists[2])])
	print("pairwise (informational): edge-ratio difference | histogram L1 distance")
	for i in 4:
		for j in range(i + 1, 4):
			print("  %-8s vs %-8s  %.2f | %.3f" % [NAMES[i], NAMES[j], absf(ratios[i] - ratios[j]), dist.call(hists[i], hists[j])])
	_check(ratios[1] >= 1.25, "Tide Gallery reads horizontal: H/V edge ratio >= 1.25 (%.2f)" % ratios[1])
	_check(ratios[3] <= 0.8, "Hollow Spire reads vertical: H/V edge ratio <= 0.8 (%.2f)" % ratios[3])
	_check(ratios[1] - ratios[3] >= 0.2, "Tide and Spire differ by >= 0.2 in edge ratio (%.2f)" % (ratios[1] - ratios[3]))
	_check(tide_spire >= 0.12, "Tide and Spire luminance histograms differ (L1 %.3f >= 0.12)" % tide_spire)
	_check(motifs[1]["wave"] >= 6, "Tide has >= 6 wave bands in a 150 m window (%d)" % motifs[1]["wave"])
	_check(motifs[3]["tower"] >= 4, "Spire has >= 4 ring towers in a 150 m window (%d)" % motifs[3]["tower"])
	_check(motifs[3]["shaft"] >= 3, "Spire has >= 3 light shafts in a 150 m window (%d)" % motifs[3]["shaft"])
	print("IDENTITY PASS" if failed.is_empty() else "IDENTITY FAIL")
	quit(0 if failed.is_empty() else 1)


func _check(c: bool, msg: String) -> void:
	if not c:
		failed.append(msg)
	print(("  ok   " if c else "  FAIL ") + msg)
