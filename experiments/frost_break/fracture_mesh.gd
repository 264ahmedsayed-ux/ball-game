extends RefCounted
## EXPERIMENT (Step 6.3, experiment 2): original procedural fracture of a flat rectangular pane.
## Pure functions: same inputs -> same pieces. Pane-local metres, origin at the pane centre.
##
## 1. Spokes radiate from the impact point; each wedge clipped to the pane is a convex polygon.
## 2. One or two straight "ring" cracks cut each wedge. The result tiles the pane exactly.
## 3. Most large pieces get triangular children (secondary fragmentation), plus tiny splinters.
## All motion is baked into vertex attributes and evaluated by pane_break.gdshader.

const GRAVITY := 8.8
const RESTITUTION := 0.28
const CRACK_TIME := 0.07     # s: cracks run to the edges before anything moves
const NEVER := 99.0


static func _clip(poly: PackedVector2Array, n: Vector2, d: float) -> PackedVector2Array:
	# keep the side dot(q, n) <= d
	var out := PackedVector2Array()
	for i in poly.size():
		var a := poly[i]
		var b := poly[(i + 1) % poly.size()]
		var da := a.dot(n) - d
		var db := b.dot(n) - d
		if da <= 0.0:
			out.append(a)
		if (da < 0.0 and db > 0.0) or (da > 0.0 and db < 0.0):
			out.append(a.lerp(b, da / (da - db)))
	return out


static func area(poly: PackedVector2Array) -> float:
	var s := 0.0
	for i in poly.size():
		s += poly[i].cross(poly[(i + 1) % poly.size()])
	return absf(s) * 0.5


static func centroid(poly: PackedVector2Array) -> Vector2:
	var c := Vector2.ZERO
	for p in poly:
		c += p
	return c / maxf(1.0, poly.size())


## The large pieces: convex polygons covering the w x h pane exactly once.
static func pieces(w: float, h: float, impact: Vector2, seed_: int) -> Array[PackedVector2Array]:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_
	var rect := PackedVector2Array([Vector2(-w, -h) * 0.5, Vector2(w, -h) * 0.5, Vector2(w, h) * 0.5, Vector2(-w, h) * 0.5])
	var spokes := 8
	var base := rng.randf() * TAU
	var angles: Array[float] = []
	for i in spokes:
		angles.append(base + (i + rng.randf_range(-0.28, 0.28)) * TAU / spokes)
	var out: Array[PackedVector2Array] = []
	for i in spokes:
		var a0 := angles[i]
		var a1 := angles[(i + 1) % spokes] + (TAU if i == spokes - 1 else 0.0)
		var d0 := Vector2.from_angle(a0)
		var d1 := Vector2.from_angle(a1)
		var n0 := Vector2(d0.y, -d0.x)     # dot(q - p, n0) <= 0 : left of spoke 0
		var n1 := Vector2(-d1.y, d1.x)     # dot(q - p, n1) <= 0 : right of spoke 1
		var wedge := _clip(_clip(rect, n0, impact.dot(n0)), n1, impact.dot(n1))
		if wedge.size() < 3 or area(wedge) < 0.0004:
			continue
		var bis := Vector2.from_angle((a0 + a1) * 0.5)
		var ring := rng.randf_range(0.30, 0.52) * minf(w, h) * 0.5 + 0.08
		var inner := _clip(wedge, bis, impact.dot(bis) + ring)
		var outer := _clip(wedge, -bis, -(impact.dot(bis) + ring))
		if inner.size() >= 3 and area(inner) > 0.0004:
			out.append(inner)
		if outer.size() < 3 or area(outer) <= 0.0004:
			continue
		if area(outer) > w * h * 0.11:
			var ring2 := ring + rng.randf_range(0.30, 0.55)
			var mid := _clip(outer, bis, impact.dot(bis) + ring2)
			var far := _clip(outer, -bis, -(impact.dot(bis) + ring2))
			for p in [mid, far]:
				if p.size() >= 3 and area(p) > 0.0004:
					out.append(p)
		else:
			out.append(outer)
	return out


## Seconds after release at which a pivot at height y0 (above the floor) lands.
static func land_time(y0: float, vy: float) -> float:
	return (vy + sqrt(vy * vy + 2.0 * GRAVITY * maxf(y0, 0.0))) / GRAVITY


## Builds one break mesh. floor_local = floor height relative to the pane centre.
## Returns {mesh, large, children, splinters, triangles, life}.
static func build(w: float, h: float, thickness: float, impact: Vector2, floor_local: float, seed_: int) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_ * 7919 + 13
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 4:
		st.set_custom_format(i, SurfaceTool.CUSTOM_RGBA_FLOAT)
	var large := pieces(w, h, impact, seed_)
	var stats := {"large": large.size(), "children": 0, "split": 0, "splinters": 0, "triangles": 0, "life": 1.9}
	var half := Vector2(w, h) * 0.5
	for poly in large:
		var c := centroid(poly)
		var away := c - impact
		var dist := away.length()
		var fall := 1.0 / (1.0 + dist * 1.6)
		var dir := away / dist if dist > 0.01 else Vector2.UP
		var release := CRACK_TIME + dist * 0.07 + rng.randf_range(0.0, 0.03)
		var vel := Vector3(dir.x * (0.5 + 2.4 * fall), dir.y * (0.5 + 2.0 * fall) + rng.randf_range(0.1, 0.9),
			-(0.8 + 6.5 * fall) + rng.randf_range(-0.5, 0.9))
		var spin := rng.randf_range(2.0, 7.0) * (0.5 + fall)
		var sd := rng.randf()
		var breaks := rng.randf() < 0.7 and area(poly) > 0.04
		var split := NEVER
		if breaks:
			split = release + minf(land_time(c.y - floor_local - 0.03, vel.y), rng.randf_range(0.22, 0.48))
		_extrude(st, poly, thickness, c, Color(c.x, c.y, release, split), Color(vel.x, vel.y, vel.z, spin),
			Color(c.x, c.y, 0.0, sd), Color(0, 0, 0, 0), half, stats)
		if not breaks:
			continue
		stats.split += 1
		var hub := c + Vector2(rng.randf_range(-0.04, 0.04), rng.randf_range(-0.04, 0.04))
		for i in poly.size():
			var tri := PackedVector2Array([hub, poly[i], poly[(i + 1) % poly.size()]])
			if area(tri) < 0.0006:
				continue
			var cc := centroid(tri)
			var kick := (cc - hub).normalized() * rng.randf_range(0.5, 1.6)
			stats.children += 1
			_extrude(st, tri, thickness, cc, Color(c.x, c.y, release, split), Color(vel.x, vel.y, vel.z, spin),
				Color(cc.x, cc.y, 1.0, sd), Color(kick.x, kick.y + rng.randf_range(0.0, 1.0), rng.randf_range(-0.8, 0.8), 0.0), half, stats)
	# splinters: fine glass thrown from around the impact, mostly toward the sides and the player
	for i in 36:
		var at := impact + Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(0.0, 0.45)
		at = at.clamp(-half, half)
		var s := rng.randf_range(0.02, 0.055)
		var a := rng.randf() * TAU
		var tri := PackedVector2Array([at + Vector2.from_angle(a) * s * 1.7, at + Vector2.from_angle(a + 2.3) * s * 0.6,
			at + Vector2.from_angle(a - 2.3) * s * 0.6])
		var d := (at - impact).normalized()
		var vel := Vector3(d.x * rng.randf_range(1.0, 4.0), d.y * rng.randf_range(0.5, 2.5) + rng.randf_range(0.3, 2.2),
			rng.randf_range(-5.0, 2.5))
		stats.splinters += 1
		var c2 := centroid(tri)
		_extrude(st, tri, 0.02, c2, Color(c2.x, c2.y, CRACK_TIME * 0.4 + rng.randf() * 0.05, NEVER),
			Color(vel.x, vel.y, vel.z, rng.randf_range(8.0, 18.0)), Color(c2.x, c2.y, 2.0, rng.randf()), Color(0, 0, 0, 0), half, stats)
	stats["mesh"] = st.commit()
	return stats


## One convex prism: front, back and side walls. UV.x = distance to the nearest crack edge (metres).
static func _extrude(st: SurfaceTool, poly: PackedVector2Array, thickness: float, c: Vector2,
		c0: Color, c1: Color, c2: Color, c3: Color, half: Vector2, stats: Dictionary) -> void:
	var z := thickness * 0.5
	var mid := centroid(poly)
	var put := func(p: Vector2, depth: float, n: Vector3, edge: float) -> void:
		st.set_normal(n)
		st.set_uv(Vector2(edge, 0.0))
		st.set_custom(0, c0)
		st.set_custom(1, c1)
		st.set_custom(2, c2)
		st.set_custom(3, c3)
		st.add_vertex(Vector3(p.x, p.y, depth))
	for i in poly.size():
		var a := poly[i]
		var b := poly[(i + 1) % poly.size()]
		var e := b - a
		if e.length() < 0.0005:
			continue
		var border := (absf(absf(a.x) - half.x) < 0.001 and absf(a.x - b.x) < 0.001) \
			or (absf(absf(a.y) - half.y) < 0.001 and absf(a.y - b.y) < 0.001)
		var centre_edge := 9.0 if border else absf(e.normalized().cross(mid - a))
		var rim := 9.0 if border else 0.0
		var out_n := Vector2(e.y, -e.x).normalized()
		if out_n.dot((a + b) * 0.5 - mid) < 0.0:
			out_n = -out_n
		for face in [1.0, -1.0]:
			var n := Vector3(0, 0, face)
			put.call(mid, z * face, n, centre_edge)
			put.call(a, z * face, n, rim)
			put.call(b, z * face, n, rim)
			stats.triangles += 1
		var sn := Vector3(out_n.x, out_n.y, 0.0)
		put.call(a, z, sn, rim)
		put.call(a, -z, sn, rim)
		put.call(b, -z, sn, rim)
		put.call(a, z, sn, rim)
		put.call(b, -z, sn, rim)
		put.call(b, z, sn, rim)
		stats.triangles += 2
