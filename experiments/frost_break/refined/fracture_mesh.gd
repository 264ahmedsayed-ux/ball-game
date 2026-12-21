extends RefCounted
## EXPERIMENT (Step 6.3 refinement): irregular fracture of a flat rectangular pane. Same inputs -> same pieces.
## 1. 6-8 spokes of very uneven spacing; convex wedges from the impact point.
## 2. One tilted crack per wedge, then recursive splits down to a per-piece random size.
## 3. Shared crack edges get one kink (both neighbours compute the same point, so the pane still tiles).
## 4. Secondary fragments are 2-3 irregular parts of a piece. Floor glint quads travel with each piece.
## Motion is evaluated by pane_break.gdshader. Kinds: 0 whole, 1 child, 2 splinter, 3/4 glint of 0/1.

const Base := preload("res://experiments/frost_break/fracture_mesh.gd")
const CRACK_TIME := 0.07
const NEVER := 99.0
const SPLINTERS := 12
const SNAP := 0.0005
const MIN_AREA := 0.025     # m^2: splits never create anything smaller


static func _split(poly: PackedVector2Array, through: Vector2, n: Vector2) -> Array:
	return [Base._clip(poly, n, through.dot(n)), Base._clip(poly, -n, -through.dot(n))]


static func compactness(poly: PackedVector2Array) -> float:
	var per := 0.0
	for i in poly.size():
		per += poly[i].distance_to(poly[(i + 1) % poly.size()])
	return 4.0 * PI * Base.area(poly) / maxf(per * per, 0.000001)


static func _ok(p: PackedVector2Array, min_area: float) -> bool:
	return p.size() >= 3 and Base.area(p) >= min_area and compactness(p) > 0.2


## Cuts across the longest direction until the piece is small enough.
static func _subdivide(poly: PackedVector2Array, max_area: float, rng: RandomNumberGenerator, out: Array, depth: int) -> void:
	if Base.area(poly) <= max_area or depth >= 3:
		out.append(poly)
		return
	var u := Vector2.RIGHT
	var length := 0.0
	for a in poly:
		for b in poly:
			if a.distance_to(b) > length:
				length = a.distance_to(b)
				u = (b - a) / length
	for attempt in 5:
		var through := Base.centroid(poly) + u * rng.randf_range(-0.18, 0.18) * length
		var halves := _split(poly, through, u.rotated(rng.randf_range(-0.6, 0.6)))
		if _ok(halves[0], MIN_AREA) and _ok(halves[1], MIN_AREA):
			for half in halves:
				_subdivide(half, max_area * rng.randf_range(0.8, 1.3), rng, out, depth + 1)
			return
	out.append(poly)


## Straight convex pieces covering the pane exactly once.
static func _straight(w: float, h: float, impact: Vector2, rng: RandomNumberGenerator) -> Array:
	var rect := PackedVector2Array([Vector2(-w, -h) * 0.5, Vector2(w, -h) * 0.5, Vector2(w, h) * 0.5, Vector2(-w, h) * 0.5])
	var spokes := rng.randi_range(6, 8)
	var weights: Array[float] = []
	var total := 0.0
	for i in spokes:
		weights.append(rng.randf_range(0.45, 1.7))
		total += weights[i]
	var angles: Array[float] = [rng.randf() * TAU]
	for i in spokes:
		angles.append(angles[i] + weights[i] / total * TAU)
	var out: Array = []
	for i in spokes:
		var d0 := Vector2.from_angle(angles[i])
		var d1 := Vector2.from_angle(angles[i + 1])
		var n0 := Vector2(d0.y, -d0.x)
		var n1 := Vector2(-d1.y, d1.x)
		var wedge := Base._clip(Base._clip(rect, n0, impact.dot(n0)), n1, impact.dot(n1))
		if wedge.size() < 3 or Base.area(wedge) < 0.0004:
			continue
		var bis := Vector2.from_angle((angles[i] + angles[i + 1]) * 0.5)
		var cut := _split(wedge, impact + bis * rng.randf_range(0.2, 0.72), bis.rotated(rng.randf_range(-0.55, 0.55)))
		if _ok(cut[0], 0.012) and _ok(cut[1], MIN_AREA):
			out.append(cut[0])
			_subdivide(cut[1], rng.randf_range(0.16, 0.55), rng, out, 0)
		else:
			_subdivide(wedge, rng.randf_range(0.16, 0.55), rng, out, 0)
	return out


static func _on_border(a: Vector2, b: Vector2, half: Vector2) -> bool:
	return (absf(absf(a.x) - half.x) < 0.001 and absf(a.x - b.x) < 0.001) \
		or (absf(absf(a.y) - half.y) < 0.001 and absf(a.y - b.y) < 0.001)


## The large pieces, with kinked crack edges.
static func pieces(w: float, h: float, impact: Vector2, seed_: int) -> Array[PackedVector2Array]:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_
	var half := Vector2(w, h) * 0.5
	var polys: Array = []
	var verts := {}
	for p in _straight(w, h, impact, rng):
		var q := PackedVector2Array()
		for v in p:
			var s: Vector2 = v.snapped(Vector2(SNAP, SNAP))
			if q.is_empty() or q[-1] != s:
				q.append(s)
				verts[s] = true
		polys.append(q)
	var out: Array[PackedVector2Array] = []
	for poly in polys:
		var q := PackedVector2Array()
		for i in poly.size():
			var a: Vector2 = poly[i]
			var b: Vector2 = poly[(i + 1) % poly.size()]
			if a == b:
				continue
			# neighbours' corners lying on this edge (T junctions) become our vertices too
			var on: Array = []
			var e := b - a
			for v: Vector2 in verts:
				var t := (v - a).dot(e) / e.length_squared()
				if t > 0.001 and t < 0.999 and v.distance_to(a + e * t) < 0.0012:
					on.append([t, v])
			on.sort_custom(func(x, y): return x[0] < y[0])
			var chain: Array[Vector2] = [a]
			for o in on:
				chain.append(o[1])
			chain.append(b)
			for k in chain.size() - 1:
				var c := chain[k]
				var d := chain[k + 1]
				q.append(c)
				var length := c.distance_to(d)
				if length > 0.2 and not _on_border(c, d, half):
					var lo := c if (c.x < d.x or (c.x == d.x and c.y < d.y)) else d
					var hi := d if lo == c else c
					var r := RandomNumberGenerator.new()
					r.seed = hash([seed_, lo, hi])
					var mid := (lo + hi) * 0.5 + (hi - lo).orthogonal().normalized() * r.randf_range(-1.0, 1.0) * minf(0.04, 0.1 * length)
					q.append(mid.clamp(-half, half))
		out.append(q)
	return out


## Area-weighted centre (the fan hub; a plain vertex average drifts toward kinked edges).
static func mass_centre(poly: PackedVector2Array) -> Vector2:
	var sum := Vector2.ZERO
	var total := 0.0
	for i in poly.size():
		var a := poly[i]
		var b := poly[(i + 1) % poly.size()]
		var k := a.cross(b)
		sum += (a + b) * k
		total += k
	return sum / (3.0 * total) if absf(total) > 0.000001 else Base.centroid(poly)


static func build(w: float, h: float, thickness: float, impact: Vector2, floor_local: float, seed_: int) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_ * 7919 + 13
	var large := pieces(w, h, impact, seed_)
	var stats := {"large": large.size(), "children": 0, "split": 0, "splinters": 0, "triangles": 0, "glints": 0, "life": 1.9}
	var half := Vector2(w, h) * 0.5
	var prisms: Array = []      # [poly, thickness, centre, [c0, c1, c2, c3]]
	var glints: Array = []      # [centre, size, [c0, c1, c2, c3]]
	for poly in large:
		var c := mass_centre(poly)
		var away := c - impact
		var dist := away.length()
		var fall := 1.0 / (1.0 + dist * 1.6)
		var dir := (away / dist if dist > 0.01 else Vector2.UP).rotated(rng.randf_range(-0.35, 0.35))
		var release := CRACK_TIME + dist * 0.07 + rng.randf_range(0.0, 0.05)
		var vel := Vector3(dir.x * (0.5 + 2.4 * fall), dir.y * (0.5 + 2.0 * fall) + rng.randf_range(0.1, 0.9),
			-(0.8 + 6.5 * fall) + rng.randf_range(-0.8, 1.2)) * rng.randf_range(0.75, 1.15)
		var spin := rng.randf_range(1.5, 6.0) * (0.5 + fall)
		var sd := rng.randf()
		var parts: Array = []
		if Base.area(poly) > 0.09 and rng.randf() < 0.55:
			var cut := _split(poly, c, Vector2.from_angle(rng.randf() * TAU))
			parts = [cut[0], cut[1]]
			if rng.randf() < 0.25:
				var big := 0 if Base.area(cut[0]) > Base.area(cut[1]) else 1
				var again := _split(parts[big], mass_centre(parts[big]), Vector2.from_angle(rng.randf() * TAU))
				parts[big] = again[0]
				parts.append(again[1])
			parts = parts.filter(func(p): return p.size() >= 3 and Base.area(p) > 0.012)
		var split := NEVER
		if parts.size() >= 2:
			split = release + minf(Base.land_time(c.y - floor_local - 0.03, vel.y), rng.randf_range(0.22, 0.55))
			stats.split += 1
		var c0 := Color(c.x, c.y, release, split)
		var c1 := Color(vel.x, vel.y, vel.z, spin)
		prisms.append([poly, thickness, c, [c0, c1, Color(c.x, c.y, 0.0, sd), Color(0, 0, 0, 0)]])
		glints.append([c, sqrt(Base.area(poly)), [c0, c1, Color(c.x, c.y, 3.0, sd), Color(0, 0, 0, 0)]])
		if split == NEVER:
			continue
		for part: PackedVector2Array in parts:
			var cc := mass_centre(part)
			var kick := (cc - c).normalized() * rng.randf_range(0.4, 1.4)
			var c3 := Color(kick.x, kick.y + rng.randf_range(0.0, 1.0), rng.randf_range(-0.8, 0.8), 0.0)
			stats.children += 1
			prisms.append([part, thickness, cc, [c0, c1, Color(cc.x, cc.y, 1.0, sd), c3]])
			glints.append([cc, sqrt(Base.area(part)), [c0, c1, Color(cc.x, cc.y, 4.0, sd), c3]])
	for i in SPLINTERS:
		var at := (impact + Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(0.0, 0.45)).clamp(-half, half)
		var s := rng.randf_range(0.025, 0.06)
		var a := rng.randf() * TAU
		var tri := PackedVector2Array([at + Vector2.from_angle(a) * s * 1.7, at + Vector2.from_angle(a + 2.3) * s * 0.6,
			at + Vector2.from_angle(a - 2.3) * s * 0.6])
		var d := (at - impact).normalized()
		var vel := Vector3(d.x * rng.randf_range(1.0, 4.0), d.y * rng.randf_range(0.5, 2.5) + rng.randf_range(0.3, 2.2),
			rng.randf_range(-5.0, 2.5))
		var c2 := Base.centroid(tri)
		stats.splinters += 1
		prisms.append([tri, 0.02, c2, [Color(c2.x, c2.y, CRACK_TIME * 0.4 + rng.randf() * 0.05, NEVER),
			Color(vel.x, vel.y, vel.z, rng.randf_range(8.0, 18.0)), Color(c2.x, c2.y, 2.0, rng.randf()), Color(0, 0, 0, 0)]])
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 4:
		st.set_custom_format(i, SurfaceTool.CUSTOM_RGBA_FLOAT)
	for g in glints:     # first in the index order, so pieces draw over them
		_glint(st, g[0], g[1], g[2], stats)
	for p in prisms:
		_extrude(st, p[0], p[1], p[2], p[3], half, stats)
	stats["mesh"] = st.commit()
	return stats


static func _put(st: SurfaceTool, pos: Vector3, n: Vector3, uv: Vector2, data: Array) -> void:
	st.set_normal(n)
	st.set_uv(uv)
	for i in 4:
		st.set_custom(i, data[i])
	st.add_vertex(pos)


## A soft floor reflection: stored upright around the piece centre, laid on the floor by the shader.
static func _glint(st: SurfaceTool, c: Vector2, size: float, data: Array, stats: Dictionary) -> void:
	var k := Vector2(size * 0.55, size * 1.25)
	for u: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		_put(st, Vector3(c.x + u.x * k.x, c.y + u.y * k.y, 0.0), Vector3.UP, u, data)
	stats.glints += 1
	stats.triangles += 2


## One prism: front, back, side walls. UV.x = distance to the crack edge, UV.y = 1 on side walls.
static func _extrude(st: SurfaceTool, poly: PackedVector2Array, thickness: float, c: Vector2,
		data: Array, half: Vector2, stats: Dictionary) -> void:
	var z := thickness * 0.5
	var mid := mass_centre(poly)
	for i in poly.size():
		var a := poly[i]
		var b := poly[(i + 1) % poly.size()]
		var e := b - a
		if e.length() < 0.0005:
			continue
		var border := _on_border(a, b, half)
		var centre_edge := 9.0 if border else absf(e.normalized().cross(mid - a))
		var rim := 9.0 if border else 0.0
		var out_n := Vector2(e.y, -e.x).normalized()
		if out_n.dot((a + b) * 0.5 - mid) < 0.0:
			out_n = -out_n
		for face in [1.0, -1.0]:
			var n := Vector3(0, 0, face)
			_put(st, Vector3(mid.x, mid.y, z * face), n, Vector2(centre_edge, 0), data)
			_put(st, Vector3(a.x, a.y, z * face), n, Vector2(rim, 0), data)
			_put(st, Vector3(b.x, b.y, z * face), n, Vector2(rim, 0), data)
			stats.triangles += 1
		var sn := Vector3(out_n.x, out_n.y, 0.0)
		for v in [[a, z], [a, -z], [b, -z], [a, z], [b, -z], [b, z]]:
			_put(st, Vector3(v[0].x, v[0].y, v[1]), sn, Vector2(rim, 1), data)
		stats.triangles += 2
