class_name KineticMeshes
extends RefCounted
## Procedural meshes of the physics obstacles and the hyperloop (all original, built from code, flat shaded).
## Obstacle meshes are unit sized (radius 0.5, or a unit cube for slabs); instances scale them.
## Vertex colour contract (read by kinetic.gdshader): r = glow mask, g = accent metal, b = turns around Y by itself.
## The shader draws both sides and fixes the normals, so triangle winding does not matter here.

const BODY := Color(0, 0, 0)
const GLOW := Color(1, 0, 0)
const ACCENT := Color(0, 1, 0)
const GLOW_SPIN := Color(1, 0, 1)
const ACCENT_SPIN := Color(0, 1, 1)


static func _begin() -> SurfaceTool:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	return st


static func _done(st: SurfaceTool) -> ArrayMesh:
	st.generate_normals()
	return st.commit()


static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, col: Color) -> void:
	for v in [a, b, c]:
		st.set_color(col)
		st.add_vertex(v)


static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, col: Color) -> void:
	_tri(st, a, b, c, col)
	_tri(st, a, c, d, col)


## Revolves a profile of [radius, y, colour of the band that starts here] around Y.
static func _lathe(st: SurfaceTool, profile: Array, n: int, xf := Transform3D.IDENTITY) -> void:
	for k in profile.size() - 1:
		var r0: float = profile[k][0]
		var y0: float = profile[k][1]
		var r1: float = profile[k + 1][0]
		var y1: float = profile[k + 1][1]
		for i in n:
			var a0 := TAU * i / n
			var a1 := TAU * (i + 1) / n
			var p0 := xf * Vector3(cos(a0) * r0, y0, sin(a0) * r0)
			var p1 := xf * Vector3(cos(a1) * r0, y0, sin(a1) * r0)
			var q0 := xf * Vector3(cos(a0) * r1, y1, sin(a0) * r1)
			var q1 := xf * Vector3(cos(a1) * r1, y1, sin(a1) * r1)
			if r0 > 0.0001:
				_tri(st, p0, p1, q1, profile[k][2])
			if r1 > 0.0001:
				_tri(st, p0, q1, q0, profile[k][2])


## Square-section hoop of radius `r` around Y.
static func _hoop(st: SurfaceTool, r: float, w: float, h: float, n: int, col: Color, xf := Transform3D.IDENTITY) -> void:
	_lathe(st, [[r - w, -h, col], [r + w, -h, col], [r + w, h, col], [r - w, h, col], [r - w, -h, col]], n, xf)


static func _box(st: SurfaceTool, c: Vector3, s: Vector3, col: Color) -> void:
	var h := s * 0.5
	for axis in 3:
		for side in [-1.0, 1.0]:
			var n := Vector3.ZERO
			n[axis] = side * h[axis]
			var u := Vector3.ZERO
			u[(axis + 1) % 3] = h[(axis + 1) % 3]
			var v := Vector3.ZERO
			v[(axis + 2) % 3] = h[(axis + 2) % 3]
			_quad(st, c + n - u - v, c + n + u - v, c + n + u + v, c + n - u + v, col)


## Mirror Gem: a brilliant-cut crystal in a glowing belt.
static func gem() -> ArrayMesh:
	var st := _begin()
	_lathe(st, [[0.0, 0.5, BODY], [0.2, 0.42, BODY], [0.4, 0.14, BODY], [0.42, 0.05, GLOW], [0.42, -0.05, BODY], [0.0, -0.54, BODY]], 8)
	_hoop(st, 0.475, 0.025, 0.028, 24, ACCENT)
	for i in 4:
		var a := TAU * i / 4.0 + PI / 8.0
		_box(st, Vector3(cos(a) * 0.475, 0.0, sin(a) * 0.475), Vector3(0.1, 0.16, 0.1), ACCENT)
	return _done(st)


## Gravity Well: a black core with a tilted, turning accretion disc and two orbit rings.
static func well() -> ArrayMesh:
	var st := _begin()
	var core := []
	for i in 11:
		var t := PI * i / 10.0
		core.append([sin(t) * 0.42, cos(t) * 0.42, BODY])
	_lathe(st, core, 16)
	_hoop(st, 0.47, 0.018, 0.012, 32, GLOW)
	# the disc: alternating bright and dark arcs so its rotation is visible
	for ring in 3:
		var r0 := 0.6 + 0.17 * ring
		var r1 := r0 + 0.12
		var n := 36
		for i in n:
			if (i + ring * 2) % 6 == 5:
				continue
			var a0 := TAU * i / n
			var a1 := TAU * (i + 1) / n
			var col := GLOW_SPIN if (i / 3 + ring) % 2 == 0 else ACCENT_SPIN
			_quad(st, Vector3(cos(a0) * r0, 0, sin(a0) * r0), Vector3(cos(a1) * r0, 0, sin(a1) * r0),
				Vector3(cos(a1) * r1, 0.0, sin(a1) * r1), Vector3(cos(a0) * r1, 0.0, sin(a0) * r1), col)
	_hoop(st, 1.25, 0.014, 0.014, 40, ACCENT, Transform3D(Basis(Vector3.RIGHT, 0.5)))
	return _done(st)


## Spring Bell: a heavy lathed bell with a glowing band and a clapper. The crown is at the top.
static func bell() -> ArrayMesh:
	var st := _begin()
	_lathe(st, [[0.0, 0.42, BODY], [0.13, 0.4, BODY], [0.23, 0.3, BODY], [0.27, 0.12, GLOW], [0.29, 0.05, BODY],
		[0.33, -0.12, BODY], [0.42, -0.27, ACCENT], [0.5, -0.36, ACCENT], [0.48, -0.41, BODY], [0.38, -0.34, BODY], [0.0, 0.2, BODY]], 20)
	_hoop(st, 0.075, 0.022, 0.03, 12, ACCENT, Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0, 0.48, 0)))
	_lathe(st, [[0.0, -0.32, GLOW], [0.09, -0.38, GLOW], [0.09, -0.46, GLOW], [0.0, -0.52, GLOW]], 10)
	return _done(st)


## Crusher: a steel block in a unit cube, with glowing seams and a row of teeth underneath.
static func crusher() -> ArrayMesh:
	var st := _begin()
	_box(st, Vector3(0, 0.12, 0), Vector3(0.92, 0.56, 0.86), BODY)
	_box(st, Vector3(0, 0.44, 0), Vector3(1.0, 0.12, 1.0), ACCENT)
	_box(st, Vector3(0, -0.2, 0), Vector3(1.0, 0.12, 1.0), ACCENT)
	for x in [-0.44, 0.44]:
		_box(st, Vector3(x, 0.12, 0), Vector3(0.12, 0.56, 0.96), ACCENT)
	# a glowing down arrow on the front and back faces: it says where the danger goes
	for z in [-0.45, 0.45]:
		for s in [-1.0, 1.0]:
			for k in 2:
				var y := 0.27 - k * 0.17
				_quad(st, Vector3(0, y - 0.12, z), Vector3(s * 0.24, y + 0.04, z), Vector3(s * 0.24, y + 0.11, z), Vector3(0, y - 0.05, z), GLOW)
	for i in 6:
		var x0 := -0.5 + i / 6.0
		var x1 := x0 + 1.0 / 6.0
		var tip := Vector3((x0 + x1) * 0.5, -0.5, 0)
		var c := [Vector3(x0, -0.26, -0.45), Vector3(x1, -0.26, -0.45), Vector3(x1, -0.26, 0.45), Vector3(x0, -0.26, 0.45)]
		for k in 4:
			_tri(st, c[k], c[(k + 1) % 4], tip, BODY if k % 2 == 1 else ACCENT)
	return _done(st)


## Hive: twelve raised pentagonal plates around a molten core (also used, smaller, for its pieces).
static func hive() -> ArrayMesh:
	var st := _begin()
	var core := []
	for i in 9:
		var t := PI * i / 8.0
		core.append([sin(t) * 0.38, cos(t) * 0.38, GLOW])
	_lathe(st, core, 14)
	var g := (1.0 + sqrt(5.0)) * 0.5
	for s in [-1.0, 1.0]:
		for q in [-1.0, 1.0]:
			for d: Vector3 in [Vector3(0, s, q * g), Vector3(s, q * g, 0), Vector3(q * g, 0, s)]:
				var n := d.normalized()
				var u := n.cross(Vector3.UP if absf(n.y) < 0.9 else Vector3.RIGHT).normalized()
				var v := n.cross(u)
				for k in 5:
					var a0 := TAU * k / 5.0
					var a1 := TAU * (k + 1) / 5.0
					var e0 := u * cos(a0) + v * sin(a0)
					var e1 := u * cos(a1) + v * sin(a1)
					_tri(st, n * 0.5, n * 0.47 + e0 * 0.15, n * 0.47 + e1 * 0.15, ACCENT)
					_quad(st, n * 0.47 + e0 * 0.15, n * 0.47 + e1 * 0.15, n * 0.36 + e1 * 0.23, n * 0.36 + e0 * 0.23, BODY)
	return _done(st)


## Hyperloop switch: a glowing core inside three crossed hoops.
static func loop_core() -> ArrayMesh:
	var st := _begin()
	var core := []
	for i in 9:
		var t := PI * i / 8.0
		core.append([sin(t) * 0.26, cos(t) * 0.26, GLOW])
	_lathe(st, core, 14)
	_hoop(st, 0.46, 0.03, 0.04, 28, ACCENT)
	_hoop(st, 0.46, 0.03, 0.04, 28, ACCENT, Transform3D(Basis(Vector3.RIGHT, PI * 0.5)))
	_hoop(st, 0.38, 0.015, 0.02, 28, GLOW, Transform3D(Basis(Vector3.BACK, PI * 0.5)))
	return _done(st)


## Hyperloop gate (world size, axis along Z): two steel hoops, a light ring and eight clamps.
static func loop_gate(r: float) -> ArrayMesh:
	var st := _begin()
	var turn := Basis(Vector3.RIGHT, PI * 0.5)   # lathe axis Y -> Z
	_hoop(st, r, 0.16, 0.3, 40, BODY, Transform3D(turn))
	_hoop(st, r - 0.18, 0.03, 0.34, 40, GLOW, Transform3D(turn))
	_hoop(st, r + 0.02, 0.1, 0.12, 40, ACCENT, Transform3D(turn, Vector3(0, 0, 0.5)))
	for i in 8:
		var a := TAU * (i + 0.5) / 8.0
		var b := Basis(Vector3.BACK, a)
		var part := _begin()
		_box(part, Vector3.ZERO, Vector3(0.5, 0.42, 0.95), ACCENT)
		_box(part, Vector3(-0.27, 0, 0.1), Vector3(0.06, 0.14, 0.8), GLOW)
		st.append_from(part.commit(), 0, Transform3D(b, b * Vector3(r, 0, 0)))
	return _done(st)


## Hyperloop tube (world size): from z = 0 to z = -length. UV = (around 0..1, metres along).
static func loop_tube(r: float, length: float) -> ArrayMesh:
	var st := _begin()
	var n := 32
	var steps := int(length / 10.0)
	for k in steps:
		var z0 := -length * k / steps
		var z1 := -length * (k + 1) / steps
		for i in n:
			var pts := []
			for c in [[i, z0], [i + 1, z0], [i + 1, z1], [i, z1]]:
				var a := TAU * float(c[0]) / n - PI * 0.5   # u = 0 at the bottom
				pts.append([Vector3(cos(a) * r, sin(a) * r, c[1]), Vector2(float(c[0]) / n, -c[1])])
			for j in [0, 1, 2, 0, 2, 3]:
				st.set_uv(pts[j][1])
				st.add_vertex(pts[j][0])
	return st.commit()
