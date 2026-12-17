class_name FragMeshes
extends RefCounted
## Procedural fragment geometry (all original, built from code). Several shapes per material so a
## break never looks like one repeated object. All meshes are about 0.26 m across (style `ref`).

static func _h(seed_: int, i: int) -> float:
	# deterministic hash -> 0..1
	return fposmod(sin(float(seed_) * 12.9898 + float(i) * 78.233) * 43758.5453, 1.0)


## Smooth lumpy blob (resin): a lat/long sphere with noise displacement and smooth normals.
## `radii` = x/y/z half-extents, `lump` = relative surface wobble, `drip` pulls the bottom into a point.
static func blob(seed_: int, radii: Vector3, lump := 0.18, drip := 0.0, lat := 8, lon := 12) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var pts := {}
	var get_pt := func(i: int, j: int) -> Vector3:
		var key := Vector2i(i, j % lon if i > 0 and i < lat else 0)
		if pts.has(key):
			return pts[key]
		var t := PI * float(i) / lat
		var a := TAU * float(j % lon) / lon
		var d := Vector3(sin(t) * cos(a), cos(t), sin(t) * sin(a))
		var w := 1.0 + lump * (_h(seed_, i * 31 + (j % lon)) * 2.0 - 1.0)
		var p := d * w
		if drip > 0.0 and d.y < 0.0:
			var k := -d.y
			p.x *= 1.0 - drip * k
			p.z *= 1.0 - drip * k
			p.y -= drip * k * 0.9
		p = Vector3(p.x * radii.x, p.y * radii.y, p.z * radii.z)
		pts[key] = p
		return p
	for i in lat:
		for j in lon:
			var p00: Vector3 = get_pt.call(i, j)
			var p01: Vector3 = get_pt.call(i, j + 1)
			var p10: Vector3 = get_pt.call(i + 1, j)
			var p11: Vector3 = get_pt.call(i + 1, j + 1)
			if i > 0:
				st.add_vertex(p00)
				st.add_vertex(p10)
				st.add_vertex(p01)
			if i < lat - 1:
				st.add_vertex(p01)
				st.add_vertex(p10)
				st.add_vertex(p11)
	st.index()
	st.generate_normals()
	return st.commit()


## Sharp faceted shard (obsidian): an irregular bipyramid, flat shaded. `size` = x/y/z extents.
static func shard(seed_: int, size: Vector3, n := 5, skew := 0.25) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var top := Vector3(size.x * skew * (_h(seed_, 1) - 0.5), size.y * (0.5 + 0.12 * _h(seed_, 2)), size.z * skew * (_h(seed_, 3) - 0.5))
	var bot := Vector3(size.x * skew * (_h(seed_, 4) - 0.5), -size.y * (0.5 + 0.12 * _h(seed_, 5)), size.z * skew * (_h(seed_, 6) - 0.5))
	var ring: Array[Vector3] = []
	for k in n:
		var a := TAU * (float(k) + 0.35 * (_h(seed_, 10 + k) - 0.5)) / n
		var r := 0.42 + 0.14 * _h(seed_, 20 + k)
		ring.append(Vector3(cos(a) * size.x * r, size.y * 0.12 * (_h(seed_, 30 + k) - 0.5), sin(a) * size.z * r))
	for k in n:
		var a: Vector3 = ring[k]
		var b: Vector3 = ring[(k + 1) % n]
		st.add_vertex(top)
		st.add_vertex(b)
		st.add_vertex(a)
		st.add_vertex(bot)
		st.add_vertex(a)
		st.add_vertex(b)
	st.generate_normals()
	return st.commit()


## Bevelled slab (brass plates / strips): flat bottom, chamfered top, slightly irregular corners.
static func plate(seed_: int, size: Vector3, bevel := 0.035, warp := 0.12) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hx := size.x * 0.5
	var hz := size.z * 0.5
	var hy := size.y * 0.5
	var bot: Array[Vector3] = []
	var top: Array[Vector3] = []
	var sx := [-1.0, 1.0, 1.0, -1.0]
	var sz := [-1.0, -1.0, 1.0, 1.0]
	for k in 4:
		var jx := 1.0 + warp * (_h(seed_, k) - 0.5)
		var jz := 1.0 + warp * (_h(seed_, k + 8) - 0.5)
		bot.append(Vector3(sx[k] * hx * jx, -hy, sz[k] * hz * jz))
		top.append(Vector3(sx[k] * (hx * jx - bevel), hy, sz[k] * (hz * jz - bevel)))
	for k in 4:
		var n := (k + 1) % 4
		st.add_vertex(bot[k])
		st.add_vertex(top[k])
		st.add_vertex(top[n])
		st.add_vertex(bot[k])
		st.add_vertex(top[n])
		st.add_vertex(bot[n])
	st.add_vertex(top[0])
	st.add_vertex(top[2])
	st.add_vertex(top[1])
	st.add_vertex(top[0])
	st.add_vertex(top[3])
	st.add_vertex(top[2])
	st.add_vertex(bot[0])
	st.add_vertex(bot[1])
	st.add_vertex(bot[2])
	st.add_vertex(bot[0])
	st.add_vertex(bot[2])
	st.add_vertex(bot[3])
	st.generate_normals()
	return st.commit()


## Hex bolt / rivet: a short hexagonal prism with a chamfered head.
static func bolt(r := 0.05, h := 0.12) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 6
	for i in n:
		var a0 := TAU * i / n
		var a1 := TAU * (i + 1) / n
		var b0 := Vector3(cos(a0) * r, -h * 0.5, sin(a0) * r)
		var b1 := Vector3(cos(a1) * r, -h * 0.5, sin(a1) * r)
		var m0 := Vector3(cos(a0) * r, h * 0.3, sin(a0) * r)
		var m1 := Vector3(cos(a1) * r, h * 0.3, sin(a1) * r)
		var t0 := Vector3(cos(a0) * r * 0.7, h * 0.5, sin(a0) * r * 0.7)
		var t1 := Vector3(cos(a1) * r * 0.7, h * 0.5, sin(a1) * r * 0.7)
		for v in [b0, m1, m0, b0, b1, m1, m0, m1, t1, m0, t1, t0]:
			st.add_vertex(v)
		for v in [Vector3(0, h * 0.5, 0), t1, t0, Vector3(0, -h * 0.5, 0), b0, b1]:
			st.add_vertex(v)
	st.generate_normals()
	return st.commit()
