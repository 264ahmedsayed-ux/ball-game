class_name Fx
extends Node3D
## Pooled billboard effects: sparks, glows, shock rings (additive) and soft puffs (alpha).
## Two MultiMeshes (= two draw calls) hold every effect particle of the game; particles are
## plain data in packed arrays (no nodes are created or freed while playing). When a pool is
## full, new particles are dropped (`dropped` counts them), so the cost is bounded.
##
## Shader contract (fx_add / fx_mix): transform origin = position, basis column 0 = streak axis,
## COLOR = tint, INSTANCE_CUSTOM = (age 0..1, kind, size, seed).

enum Kind { GLOW = 0, STREAK = 1, COMET = 2, RING = 3 }

const ADD_CAP := 384
const MIX_CAP := 96

class Pool:
	var mm: MultiMesh
	var node: MultiMeshInstance3D
	var cap := 0
	var count := 0
	var dropped := 0
	var pos := PackedVector3Array()
	var vel := PackedVector3Array()
	var life := PackedFloat32Array()
	var age := PackedFloat32Array()
	var kind := PackedFloat32Array()
	var size0 := PackedFloat32Array()
	var size1 := PackedFloat32Array()    # end size (STREAK: streak length)
	var grav := PackedFloat32Array()
	var drag := PackedFloat32Array()
	var col := PackedColorArray()
	var seed := PackedFloat32Array()

var rng: RandomNumberGenerator
var add_pool: Pool
var mix_pool: Pool


func setup(r: RandomNumberGenerator, a: GameAssets) -> void:
	# Cosmetics get their OWN random stream (seeded once from the game's): visual effects must never
	# change what the level generator produces.
	rng = RandomNumberGenerator.new()
	rng.seed = r.randi()
	add_pool = _make_pool(a.fx_quad, a.fx_add_mat, ADD_CAP)
	mix_pool = _make_pool(a.fx_quad, a.fx_mix_mat, MIX_CAP)


func _make_pool(mesh: Mesh, mat: Material, cap: int) -> Pool:
	var p := Pool.new()
	p.cap = cap
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = cap
	mm.visible_instance_count = 0
	p.mm = mm
	p.pos.resize(cap)
	p.vel.resize(cap)
	p.life.resize(cap)
	p.age.resize(cap)
	p.kind.resize(cap)
	p.size0.resize(cap)
	p.size1.resize(cap)
	p.grav.resize(cap)
	p.drag.resize(cap)
	p.seed.resize(cap)
	p.col.resize(cap)
	var n := MultiMeshInstance3D.new()
	n.multimesh = mm
	n.material_override = mat
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.custom_aabb = AABB(Vector3(-60, -60, -1500), Vector3(120, 120, 1600))
	add_child(n)
	p.node = n
	return p


func live_count() -> int:
	return add_pool.count + mix_pool.count


func clear() -> void:
	for p in [add_pool, mix_pool]:
		p.count = 0
		p.mm.visible_instance_count = 0


## Low-level emit. Returns false (and counts a drop) when the pool is full.
func emit(pool: Pool, kind: int, p: Vector3, v: Vector3, c: Color, s0: float, s1: float,
		life: float, grav := 0.0, drag := 0.0) -> bool:
	if pool.count >= pool.cap:
		pool.dropped += 1
		return false
	var i := pool.count
	pool.count += 1
	pool.pos[i] = p
	pool.vel[i] = v
	pool.col[i] = c
	pool.kind[i] = kind
	pool.size0[i] = s0
	pool.size1[i] = s1
	pool.life[i] = maxf(life, 0.01)
	pool.age[i] = 0.0
	pool.grav[i] = grav
	pool.drag[i] = drag
	pool.seed[i] = rng.randf()
	return true


func glow(p: Vector3, v: Vector3, c: Color, size: float, life: float, grav := 0.0, drag := 1.5, end_size := -1.0) -> bool:
	return emit(add_pool, Kind.GLOW, p, v, c, size, size * 0.4 if end_size < 0.0 else end_size, life, grav, drag)


## A spark: a thin bright line stretched along its velocity.
func streak(p: Vector3, v: Vector3, c: Color, width: float, length: float, life: float, grav := 9.0) -> bool:
	return emit(add_pool, Kind.STREAK, p, v, c, width, length, life, grav, 0.4)


func ring(p: Vector3, c: Color, s0: float, s1: float, life: float) -> bool:
	return emit(add_pool, Kind.RING, p, Vector3.ZERO, c, s0, s1, life)


func puff(p: Vector3, v: Vector3, c: Color, s0: float, s1: float, life: float, grav := 0.0, drag := 2.0) -> bool:
	return emit(mix_pool, Kind.GLOW, p, v, c, s0, s1, life, grav, drag)


# ---------------------------------------------------------------- canned effects

## The Ember Spark hitting something: flash, shock ring, a fan of sparks thrown back toward
## the camera and a few slowly cooling embers. `tint` shifts the warm palette per material.
func spark_impact(p: Vector3, tint := Color(1.0, 0.55, 0.15), strength := 1.0) -> void:
	glow(p, Vector3.ZERO, Color(1.0, 0.8, 0.5), 1.5 * strength, 0.12, 0.0, 0.0, 0.5)
	ring(p, tint, 0.3, 1.5 * strength, 0.24)
	var n := int(10.0 * strength)
	for i in n:
		var dir := Vector3(rng.randf_range(-1.0, 1.0), rng.randf_range(-0.6, 1.0), rng.randf_range(0.3, 1.2)).normalized()
		var sp := rng.randf_range(4.0, 11.0) * strength
		streak(p, dir * sp, tint.lerp(Color(1, 0.9, 0.6), rng.randf() * 0.5), 0.05, rng.randf_range(0.25, 0.5), rng.randf_range(0.25, 0.5), 7.0)
	for i in 3:
		var dir2 := Vector3(rng.randf_range(-1.0, 1.0), rng.randf_range(0.0, 1.0), rng.randf_range(0.0, 1.0))
		glow(p, dir2 * rng.randf_range(1.0, 3.0), Color(1.0, 0.35, 0.08), rng.randf_range(0.14, 0.24), rng.randf_range(0.5, 0.9), -0.6, 2.0)


# ---------------------------------------------------------------- simulation

func step(delta: float) -> void:
	_step_pool(add_pool, delta)
	_step_pool(mix_pool, delta)


func _step_pool(pl: Pool, dt: float) -> void:
	var i := 0
	while i < pl.count:
		var a := pl.age[i] + dt
		if a >= pl.life[i]:
			_kill(pl, i)
			continue
		var v := pl.vel[i]
		v.y -= pl.grav[i] * dt
		v *= maxf(0.0, 1.0 - pl.drag[i] * dt)
		var p := pl.pos[i] + v * dt
		pl.vel[i] = v
		pl.pos[i] = p
		pl.age[i] = a
		var t := a / pl.life[i]
		var k := int(pl.kind[i])
		var s: float
		var basis := Basis.IDENTITY
		if k == Kind.STREAK:
			var dir := v.normalized() if v.length() > 0.001 else Vector3.UP
			basis = Basis(dir * pl.size1[i] * (1.0 - 0.6 * t), Vector3.UP, Vector3.BACK)
			s = pl.size0[i] * (1.0 - t)
		else:
			s = lerpf(pl.size0[i], pl.size1[i], sqrt(t))
		pl.mm.set_instance_transform(i, Transform3D(basis, p))
		pl.mm.set_instance_color(i, pl.col[i])
		pl.mm.set_instance_custom_data(i, Color(t, pl.kind[i], s, pl.seed[i]))
		i += 1
	pl.mm.visible_instance_count = pl.count


func _kill(pl: Pool, i: int) -> void:
	var last := pl.count - 1
	if i != last:
		pl.pos[i] = pl.pos[last]
		pl.vel[i] = pl.vel[last]
		pl.col[i] = pl.col[last]
		pl.kind[i] = pl.kind[last]
		pl.size0[i] = pl.size0[last]
		pl.size1[i] = pl.size1[last]
		pl.life[i] = pl.life[last]
		pl.age[i] = pl.age[last]
		pl.grav[i] = pl.grav[last]
		pl.drag[i] = pl.drag[last]
		pl.seed[i] = pl.seed[last]
	pl.count = last
