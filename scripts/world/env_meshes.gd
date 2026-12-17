class_name EnvMeshes
extends RefCounted
## Procedural low-poly meshes for the Star-Lantern environment (all original, built from code).
## Vertex colour contract (read by env_object.gdshader):
##   COLOR.r = emissive mask (lantern glass / glowing parts)
##   COLOR.g = "faces the sky" bonus (lit top surfaces)
##   COLOR.b = 0 (spare)
## Meshes are flat shaded (unshared vertices) and unit sized unless noted; instances scale them.

const GLOW := Color(1.0, 0.0, 0.0)
const TOP := Color(0.0, 1.0, 0.0)
const BODY := Color(0.0, 0.0, 0.0)


static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, col: Color) -> void:
	st.set_color(col)
	st.add_vertex(a)
	st.set_color(col)
	st.add_vertex(b)
	st.set_color(col)
	st.add_vertex(c)


static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, col: Color) -> void:
	_tri(st, a, b, c, col)
	_tri(st, a, c, d, col)


## Regular n-gon frustum between two rings (side faces + optional caps).
static func _frustum(st: SurfaceTool, n: int, r0: float, r1: float, y0: float, y1: float, col: Color,
		top_col := Color(0, 0, 0), caps := true, twist := 0.0) -> void:
	for i in n:
		var a0 := TAU * i / n
		var a1 := TAU * (i + 1) / n
		var p0 := Vector3(cos(a0) * r0, y0, sin(a0) * r0)
		var p1 := Vector3(cos(a1) * r0, y0, sin(a1) * r0)
		var q0 := Vector3(cos(a0 + twist) * r1, y1, sin(a0 + twist) * r1)
		var q1 := Vector3(cos(a1 + twist) * r1, y1, sin(a1 + twist) * r1)
		_quad(st, p1, p0, q0, q1, col)
		if caps:
			_tri(st, Vector3(0, y1, 0), q1, q0, top_col if top_col != Color(0, 0, 0) else col)


static func _octa(st: SurfaceTool, c: Vector3, r: float, col: Color, sy := 1.4) -> void:
	var t := c + Vector3(0, r * sy, 0)
	var b := c - Vector3(0, r * sy, 0)
	var e := [c + Vector3(r, 0, 0), c + Vector3(0, 0, r), c + Vector3(-r, 0, 0), c + Vector3(0, 0, -r)]
	for i in 4:
		var p: Vector3 = e[i]
		var q: Vector3 = e[(i + 1) % 4]
		_tri(st, t, q, p, col)
		_tri(st, b, p, q, col)


static func _box(st: SurfaceTool, c: Vector3, s: Vector3, col: Color) -> void:
	var h := s * 0.5
	var v := [
		c + Vector3(-h.x, -h.y, -h.z), c + Vector3(h.x, -h.y, -h.z), c + Vector3(h.x, h.y, -h.z), c + Vector3(-h.x, h.y, -h.z),
		c + Vector3(-h.x, -h.y, h.z), c + Vector3(h.x, -h.y, h.z), c + Vector3(h.x, h.y, h.z), c + Vector3(-h.x, h.y, h.z)]
	_quad(st, v[4], v[5], v[6], v[7], col)
	_quad(st, v[1], v[0], v[3], v[2], col)
	_quad(st, v[0], v[4], v[7], v[3], col)
	_quad(st, v[5], v[1], v[2], v[6], col)
	_quad(st, v[3], v[7], v[6], v[2], col + TOP)
	_quad(st, v[0], v[1], v[5], v[4], col)


static func _finish(st: SurfaceTool) -> ArrayMesh:
	st.generate_normals()
	return st.commit()


## Floating rock island, radius ~1 (x/z), top at y = 0, underside hanging to y = -1.7,
## with a small ruin (arch + columns + lanterns) on top (up to y = +0.75).
static func island(seed_: int) -> ArrayMesh:
	var r := RandomNumberGenerator.new()
	r.seed = seed_
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 9
	var ring0: Array[Vector3] = []
	var ring1: Array[Vector3] = []
	for i in n:
		var a := TAU * i / n + r.randf_range(-0.12, 0.12)
		ring0.append(Vector3(cos(a), 0.0, sin(a)) * r.randf_range(0.82, 1.1))
		ring1.append(Vector3(cos(a), -0.6 + r.randf_range(-0.12, 0.1), sin(a)) * r.randf_range(0.5, 0.72))
	var apex := Vector3(r.randf_range(-0.12, 0.12), -1.7, r.randf_range(-0.12, 0.12))
	for i in n:
		var j := (i + 1) % n
		_quad(st, ring0[j], ring0[i], ring1[i], ring1[j], BODY)
		_tri(st, ring1[j], ring1[i], apex, BODY)
		_tri(st, Vector3(0, 0.0, 0), ring0[i], ring0[j], TOP)
	# the ruin: three columns, a lintel across the first, and glowing lanterns on top (same surface)
	var cols := [Vector3(-0.42, 0, 0.1), Vector3(0.22, 0, -0.3), Vector3(0.3, 0, 0.32)]
	for k in 3:
		var c: Vector3 = cols[k]
		var h := 0.55 + 0.15 * (k % 2)
		_box(st, c + Vector3(0, h * 0.5, 0), Vector3(0.12, h, 0.12), BODY)
		if k == 0:
			_box(st, Vector3(c.x + 0.35, h + 0.04, c.z - 0.1), Vector3(0.95, 0.09, 0.14), BODY)
		_octa(st, c + Vector3(0, h + 0.14, 0), 0.05, GLOW)
	return _finish(st)


## Tall lantern spire: base, glowing lantern bulb, slender neck and a finial. Height 1, half-width ~0.1.
static func spire() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_frustum(st, 8, 0.1, 0.07, 0.0, 0.34, BODY, BODY)
	_frustum(st, 8, 0.115, 0.115, 0.34, 0.37, BODY, BODY)     # collar
	_octa(st, Vector3(0, 0.45, 0), 0.085, GLOW, 1.15)          # the lantern
	_frustum(st, 8, 0.115, 0.115, 0.53, 0.56, BODY, BODY)
	_frustum(st, 8, 0.05, 0.022, 0.56, 0.86, BODY, BODY)
	_octa(st, Vector3(0, 0.9, 0), 0.03, GLOW, 1.6)
	_frustum(st, 6, 0.012, 0.0, 0.93, 1.0, BODY, BODY, false)
	# two spiralling side lanterns
	_octa(st, Vector3(0.16, 0.22, 0), 0.03, GLOW, 1.3)
	_octa(st, Vector3(-0.16, 0.27, 0), 0.03, GLOW, 1.3)
	return _finish(st)


## A broken half ring (arch): R = 1, tube 0.035, spans 190 deg with a gap near one end.
static func arch() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs := 20
	var sides := 5
	var a_from := -0.1
	var a_to := PI + 0.1
	for i in segs:
		if i == 13 or i == 14:
			continue   # the break
		var a0 := lerpf(a_from, a_to, float(i) / segs)
		var a1 := lerpf(a_from, a_to, float(i + 1) / segs)
		var taper0 := 1.0 - 0.55 * float(i) / segs
		var taper1 := 1.0 - 0.55 * float(i + 1) / segs
		for s in sides:
			var t0 := TAU * s / sides
			var t1 := TAU * (s + 1) / sides
			var p00 := _ring_pt(a0, t0, 0.04 * taper0)
			var p01 := _ring_pt(a0, t1, 0.04 * taper0)
			var p10 := _ring_pt(a1, t0, 0.04 * taper1)
			var p11 := _ring_pt(a1, t1, 0.04 * taper1)
			_quad(st, p00, p01, p11, p10, BODY)
	_octa(st, Vector3(cos(PI * 0.5), sin(PI * 0.5) + 0.07, 0), 0.03, GLOW, 1.4)   # keystone lantern
	return _finish(st)


static func _ring_pt(a: float, t: float, tube: float) -> Vector3:
	# point on a torus tube: centre on the unit circle in the xy plane, tube section in the radial/z plane
	var c := Vector3(cos(a), sin(a), 0.0)
	return c + c * (cos(t) * tube) + Vector3(0, 0, sin(t) * tube)


## A full thin ring in the xy plane (R = 1) - the "celestial hoop". Tube radius is relative to R.
static func hoop(tube := 0.012, segs := 64) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var sides := 4
	for i in segs:
		var a0 := TAU * i / segs
		var a1 := TAU * (i + 1) / segs
		for s in sides:
			var t0 := TAU * s / sides + PI * 0.25
			var t1 := TAU * (s + 1) / sides + PI * 0.25
			_quad(st, _ring_pt(a0, t0, tube), _ring_pt(a0, t1, tube), _ring_pt(a1, t1, tube), _ring_pt(a1, t0, tube), GLOW)
	return _finish(st)


## Lantern pylon, height 1 (scale uniformly): a hanging rock foot, a slender post and a glowing lantern.
static func pylon() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_frustum(st, 6, 0.1, 0.012, -0.1, -0.3, BODY, BODY, false)      # rock foot (inverted cone below y = 0)
	_frustum(st, 6, 0.1, 0.045, -0.1, 0.0, BODY, BODY, false)
	_frustum(st, 6, 0.045, 0.03, 0.0, 0.86, BODY, BODY)
	_frustum(st, 6, 0.07, 0.07, 0.8, 0.84, BODY, BODY)
	_octa(st, Vector3(0, 0.92, 0), 0.06, GLOW, 1.35)
	_frustum(st, 6, 0.014, 0.0, 0.99, 1.04, BODY, BODY, false)
	return _finish(st)


## Hanging lantern: origin at the lantern, a thin rope rising 5 m (unit = metres).
static func hang_lantern() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_box(st, Vector3(0, 2.7, 0), Vector3(0.03, 5.0, 0.03), BODY)
	_octa(st, Vector3.ZERO, 0.32, GLOW, 1.35)
	_frustum(st, 6, 0.1, 0.03, 0.45, 0.7, BODY, BODY, false)
	_box(st, Vector3(0, 0.45, 0), Vector3(0.28, 0.06, 0.28), BODY)
	_box(st, Vector3(0, -0.5, 0), Vector3(0.1, 0.12, 0.1), BODY)
	return _finish(st)


## A catenary-like ribbon strip from x = -1 to x = 1 (sagging), 0.02 wide, 12 segments.
static func ribbon() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 12
	for i in n:
		var x0 := lerpf(-1.0, 1.0, float(i) / n)
		var x1 := lerpf(-1.0, 1.0, float(i + 1) / n)
		var y0 := -0.18 * (1.0 - x0 * x0)
		var y1 := -0.18 * (1.0 - x1 * x1)
		var w := 0.11
		_quad(st, Vector3(x0, y0, -w), Vector3(x1, y1, -w), Vector3(x1, y1, w), Vector3(x0, y0, w), GLOW)
		_quad(st, Vector3(x0, y0 - w, 0), Vector3(x1, y1 - w, 0), Vector3(x1, y1 + w, 0), Vector3(x0, y0 + w, 0), GLOW)
	return _finish(st)


## Tide Gallery wave band: three stacked, progressively shorter flat strips (x in [-1, 1], z in [-0.5, 0.5]),
## so a single instance reads as a low, wide, layered swell. Rendered by env_wave.gdshader.
static func wave() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var layers := [[1.0, 0.5, 0.0], [0.78, 0.36, 0.05], [0.52, 0.22, 0.1]]
	for l in layers:
		var n := 10
		for i in n:
			var x0: float = lerpf(-l[0], l[0], float(i) / n)
			var x1: float = lerpf(-l[0], l[0], float(i + 1) / n)
			var y0: float = l[2] + 0.025 * sin(x0 * 6.0)
			var y1: float = l[2] + 0.025 * sin(x1 * 6.0)
			_quad(st, Vector3(x0, y0, -l[1]), Vector3(x1, y1, -l[1]), Vector3(x1, y1, l[1]), Vector3(x0, y0, l[1]), BODY)
	return _finish(st)


## Hollow Spire ring tower, height 1 (y 0..1), radius ~0.1: a stack of open rings held apart by four thin
## struts, a slim needle on top and a lantern. Strong vertical read; rings are thin so they stay secondary.
static func ring_tower() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings := 7
	for i in rings:
		var y := 0.06 + 0.09 * i
		var r := 0.085 + 0.012 * sin(float(i) * 1.1)
		_ring_flat(st, r, y, 0.0035, 12)
	for s in 4:
		var a := TAU * s / 4.0 + PI * 0.25
		var p := Vector3(cos(a), 0, sin(a)) * 0.085
		var t := Vector3(-sin(a), 0, cos(a)) * 0.006
		_quad(st, p - t, p + t, p + t + Vector3(0, 0.66, 0), p - t + Vector3(0, 0.66, 0), BODY)
	_frustum(st, 6, 0.012, 0.0, 0.66, 1.0, BODY, BODY, false)   # needle
	_octa(st, Vector3(0, 0.74, 0), 0.02, GLOW, 1.7)
	_frustum(st, 8, 0.1, 0.07, 0.0, 0.06, BODY, TOP)              # plinth
	return _finish(st)


static func _ring_flat(st: SurfaceTool, r: float, y: float, tube: float, n: int) -> void:
	for i in n:
		var a0 := TAU * i / n
		var a1 := TAU * (i + 1) / n
		var o0 := Vector3(cos(a0), 0, sin(a0))
		var o1 := Vector3(cos(a1), 0, sin(a1))
		_quad(st, o0 * (r - tube) + Vector3(0, y - tube, 0), o1 * (r - tube) + Vector3(0, y - tube, 0), o1 * (r + tube) + Vector3(0, y + tube, 0), o0 * (r + tube) + Vector3(0, y + tube, 0), BODY)
		_quad(st, o0 * (r - tube) + Vector3(0, y + tube, 0), o1 * (r - tube) + Vector3(0, y + tube, 0), o1 * (r + tube) + Vector3(0, y - tube, 0), o0 * (r + tube) + Vector3(0, y - tube, 0), TOP)


## Small low-poly orb (radius 0.5) for the energy formations.
static func orb() -> ArrayMesh:
	var m := SphereMesh.new()
	m.radius = 0.5
	m.height = 1.0
	m.radial_segments = 8
	m.rings = 4
	var arr := m.get_mesh_arrays()
	return ArrayMesh.new() if arr.is_empty() else _from_arrays(arr)


static func _from_arrays(arr: Array) -> ArrayMesh:
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return am


## Ember Mine (diameter 1, tips at radius 0.5): a white-hot energy core held in three crossed
## bands, with six long and eight short spikes. COLOR.r = glow mask (core 1, spike tips 0.7).
static func mine() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# core: a faceted sphere
	var lat := 6
	var lon := 10
	var rc := 0.2
	for i in lat:
		var t0 := PI * i / lat
		var t1 := PI * (i + 1) / lat
		for j in lon:
			var a0 := TAU * j / lon
			var a1 := TAU * (j + 1) / lon
			var p00 := Vector3(sin(t0) * cos(a0), cos(t0), sin(t0) * sin(a0)) * rc
			var p01 := Vector3(sin(t0) * cos(a1), cos(t0), sin(t0) * sin(a1)) * rc
			var p10 := Vector3(sin(t1) * cos(a0), cos(t1), sin(t1) * sin(a0)) * rc
			var p11 := Vector3(sin(t1) * cos(a1), cos(t1), sin(t1) * sin(a1)) * rc
			_quad(st, p00, p10, p11, p01, GLOW)
	# three crossed bands (square section)
	var segs := 20
	for plane in 3:
		for i in segs:
			var a0 := TAU * i / segs
			var a1 := TAU * (i + 1) / segs
			var r_in := 0.30
			var r_out := 0.36
			var h := 0.035
			var f := func(a: float, r: float, y: float) -> Vector3:
				var c := Vector3(cos(a) * r, y, sin(a) * r)
				if plane == 1:
					return Vector3(c.y, c.x, c.z)
				if plane == 2:
					return Vector3(c.x, c.z, c.y)
				return c
			_quad(st, f.call(a0, r_out, -h), f.call(a1, r_out, -h), f.call(a1, r_out, h), f.call(a0, r_out, h), BODY)
			_quad(st, f.call(a0, r_in, h), f.call(a1, r_in, h), f.call(a1, r_in, -h), f.call(a0, r_in, -h), BODY)
			_quad(st, f.call(a0, r_in, h), f.call(a0, r_out, h), f.call(a1, r_out, h), f.call(a1, r_in, h), BODY + TOP)
			_quad(st, f.call(a0, r_in, -h), f.call(a1, r_in, -h), f.call(a1, r_out, -h), f.call(a0, r_out, -h), BODY)
	# spikes
	var dirs: Array[Vector3] = [Vector3.RIGHT, Vector3.LEFT, Vector3.UP, Vector3.DOWN, Vector3.BACK, Vector3.FORWARD]
	for d in dirs:
		_spike(st, d, 0.3, 0.5, 0.055)
	for sx in [-1.0, 1.0]:
		for sy in [-1.0, 1.0]:
			for sz in [-1.0, 1.0]:
				_spike(st, Vector3(sx, sy, sz).normalized(), 0.3, 0.42, 0.04)
	return _finish(st)


static func _spike(st: SurfaceTool, dir: Vector3, r0: float, r1: float, w: float) -> void:
	var up := Vector3.UP if absf(dir.y) < 0.9 else Vector3.RIGHT
	var u := dir.cross(up).normalized()
	var v := dir.cross(u).normalized()
	var base: Array[Vector3] = []
	for k in 4:
		var a := TAU * k / 4.0 + PI * 0.25
		base.append(dir * r0 + (u * cos(a) + v * sin(a)) * w)
	var tip := dir * r1
	var tip_col := Color(0.75, 0.0, 0.0)
	for k in 4:
		var a: Vector3 = base[k]
		var b: Vector3 = base[(k + 1) % 4]
		st.set_color(BODY)
		st.add_vertex(b)
		st.set_color(BODY)
		st.add_vertex(a)
		st.set_color(tip_col)
		st.add_vertex(tip)
