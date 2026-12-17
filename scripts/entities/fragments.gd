class_name Fragments
extends Node3D
## Fragment spawning and simulation for broken obstacles.
## One Batch (MultiMesh, one draw call) per fragment style/material; live fragments are
## contiguous in parallel packed arrays (swap-remove). No nodes are created or freed
## while playing. Each material breaks differently: frost = fine fast shards,
## resin = slow chunky lumps, obsidian = heavy dark chunks, ember = short bright sparks...

class Batch:
	var mm: MultiMesh
	var count := 0
	var pos := PackedVector3Array()
	var vel := PackedVector3Array()
	var spin := PackedVector3Array()
	var rot := PackedVector3Array()
	var life := PackedFloat32Array()
	var scl := PackedFloat32Array()   # visual size factor
	var rad := PackedFloat32Array()   # floor/wall collision radius
	var life0 := PackedFloat32Array() # initial life (heat = remaining / initial)
	var grav := 1.0                   # x Config.GRAVITY
	var bounce := 0.35                # floor restitution
	var fric := 5.0                   # sliding friction (1/s)
	var hot := false                  # per-instance heat glow
	var squash := false               # flattens when it comes to rest (sticky resin)
	var flat := PackedFloat32Array()  # 0..1 squash amount per fragment
	var age := PackedFloat32Array()   # seconds since the fragment was created (pop-in)
	var landed := PackedByteArray()   # 0 = will glint on its first floor impact, 1 = glinted, 2 = no glint
	var glint := Color(0, 0, 0, 0)    # first-bounce glint colour (a = 0: none); readability aid for brass / frost
	var mark := Color(0, 0, 0, 0)     # soft ground mark left where it lands

var assets: GameAssets
var sfx: Sfx
var fx: Fx
var rng: RandomNumberGenerator
var batches: Array[Batch] = []
var total := 0                        # live fragments across all batches
var _by_style := {}                   # style key -> Batch
var _glint_ctr := 0


func setup(a: GameAssets, s: Sfx, r: RandomNumberGenerator, f: Fx = null) -> void:
	assets = a
	sfx = s
	rng = r
	fx = f
	for key in assets.frag_styles:
		var st: Dictionary = assets.frag_styles[key]
		_make_batch(key, st)


func _make_batch(key: String, st: Dictionary) -> void:
	var mesh: Mesh = st.mesh
	var mat: Material = st.mat
	var cap := Config.MAX_SHARDS
	var b := Batch.new()
	b.grav = st.grav
	b.bounce = st.bounce
	b.fric = st.fric
	b.hot = st.hot
	b.squash = st.get("squash", false)
	b.glint = st.get("glint", Color(0, 0, 0, 0))
	b.mark = st.get("mark", Color(0, 0, 0, 0))
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = b.hot
	mm.mesh = mesh
	mm.instance_count = cap
	mm.visible_instance_count = 0
	b.mm = mm
	b.pos.resize(cap)
	b.vel.resize(cap)
	b.spin.resize(cap)
	b.rot.resize(cap)
	b.life.resize(cap)
	b.scl.resize(cap)
	b.rad.resize(cap)
	b.life0.resize(cap)
	b.flat.resize(cap)
	b.age.resize(cap)
	b.landed.resize(cap)
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Fragments live in world space all along the level, so never cull the batch.
	mmi.custom_aabb = AABB(Vector3(-60, -60, -1500), Vector3(120, 120, 1600))
	add_child(mmi)
	batches.append(b)
	_by_style[key] = b


## Picks one of a style's shape variants (resin lump / splat / teardrop, obsidian wedge / splinter / plate).
func _variant(key: String) -> String:
	var st: Dictionary = assets.frag_styles[key]
	if st.has("variants"):
		var list: Array = st.variants
		return list[rng.randi() % list.size()]
	return key


func _style_key(o: Obstacle) -> String:
	if o.def.frag_style == &"frost":
		return "frost%d" % (o.tint % assets.glass_tints.size())
	return String(o.def.frag_style)


## Each material has its own break voice (synthesized, see tools/make_sounds_phase2.py).
func _break_sound(style: StringName) -> void:
	var stream: AudioStream = sfx.snd_break.get(String(style), null)
	if stream == null:
		stream = sfx.snd_glass
	var pitch := rng.randf_range(0.94, 1.06)
	sfx.play(stream, -2.0, pitch)


## Breaks an obstacle into fragments around the impact point. Close pieces get most of
## the ball's momentum; far pieces just crack loose and fall. The caller removes the
## obstacle from the field.
func shatter(o: Obstacle, impulse: Vector3, hit: Vector3) -> void:
	var d := o.def
	_break_sound(d.frag_style)
	if fx != null:
		_material_fx(o, impulse, hit)
	var key := _style_key(o)
	var st: Dictionary = assets.frag_styles[key]
	var b: Batch = _by_style[key]
	if d.shape == ObstacleDef.Shape.SPHERE:
		_burst(b, st, o, impulse, 28 if d.mesh_kind == &"pod" else d.frag_n * d.frag_n)
		return
	var nx := d.frag_n
	var ny := maxi(1, roundi(nx * d.half.y / d.half.x))
	var w := 2.0 * d.half.x * o.scl
	var h := 2.0 * d.half.y * o.scl
	var cell := minf(w / nx, h / ny) if ny > 1 else w / nx
	var c := cos(o.rot)
	var s := sin(o.rot)
	for gx in nx:
		for gy in ny:
			var lx := ((gx + 0.5) / nx - 0.5) * w
			var ly := ((gy + 0.5) / ny - 0.5) * h
			var off := Vector2(lx * c - ly * s, lx * s + ly * c)
			var piece_pos := Vector3(o.pos.x + off.x, o.pos.y + off.y, o.z) \
				+ Vector3(rng.randf_range(-0.05, 0.05), rng.randf_range(-0.05, 0.05), 0)
			var radial := Vector3(piece_pos.x - hit.x, piece_pos.y - hit.y, 0.0)
			var dist := radial.length()
			var fall := 1.0 / (1.0 + dist * 1.1)
			var dir := radial.normalized() if dist > 0.01 else Vector3.UP
			var vkey := _variant(key)
			var vst: Dictionary = assets.frag_styles[vkey]
			var pscale: float = rng.randf_range(st.smin, st.smax) * cell / st.ref
			var sp: float = st.speed
			var v := impulse * (0.05 + 0.35 * fall) * sp + dir * (1.2 + 4.5 * fall) * sp \
				+ Vector3(rng.randf_range(-0.8, 0.8), rng.randf_range(0.0, 1.5), rng.randf_range(-0.8, 0.8))
			var spin := Vector3(rng.randf_range(-9, 9), rng.randf_range(-9, 9), rng.randf_range(-9, 9)) * (0.4 + fall)
			_add(_by_style[vkey], piece_pos, _rand_rot(), v, spin, rng.randf_range(st.lmin, st.lmax), pscale, vst.ref * pscale * 0.25)


## Radial burst for round objects (mines, blooms, pods).
func _burst(b: Batch, st: Dictionary, o: Obstacle, impulse: Vector3, n: int) -> void:
	var is_pod := o.def.mesh_kind == &"pod"
	var cell := 0.34 if is_pod else o.current_radius() * 0.9
	var center := Vector3(o.pos.x, o.pos.y, o.z)
	for i in n:
		var off := Vector3(rng.randf_range(-0.3, 0.3), rng.randf_range(-0.4, 0.4), rng.randf_range(-0.2, 0.2))
		var dir := off.normalized() if off.length() > 0.01 else Vector3.UP
		var pscale: float = 1.0 if is_pod else rng.randf_range(st.smin, st.smax) * cell / st.ref
		var v: Vector3 = dir * rng.randf_range(2.0, 5.0) * st.speed + impulse * 0.12 \
			+ Vector3(0, rng.randf_range(0.5, 3.0), 0)
		var spin := Vector3(rng.randf_range(-9, 9), rng.randf_range(-9, 9), rng.randf_range(-9, 9))
		_add(b, center + off, _rand_rot(), v, spin, rng.randf_range(st.lmin, st.lmax), pscale,
			0.1 if is_pod else st.ref * pscale * 0.25)


## A few chips knocked off when an obstacle is damaged but not destroyed.
func chip(o: Obstacle, impulse: Vector3, hit: Vector3) -> void:
	var key := _style_key(o)
	var st: Dictionary = assets.frag_styles[key]
	var b: Batch = _by_style[key]
	for i in 6:
		var pscale: float = rng.randf_range(st.smin, st.smax) * 0.35 / st.ref
		var v := Vector3(rng.randf_range(-2.0, 2.0), rng.randf_range(0.5, 3.0), rng.randf_range(0.0, 3.0)) \
			+ impulse * 0.04
		var spin := Vector3(rng.randf_range(-9, 9), rng.randf_range(-9, 9), rng.randf_range(-9, 9))
		_add(b, hit, _rand_rot(), v, spin, rng.randf_range(st.lmin * 0.5, st.lmax * 0.6), pscale, st.ref * pscale * 0.25)
	sfx.play(sfx.snd_chip, -6.0, rng.randf_range(0.85, 1.15))
	if fx != null:
		_chip_fx(o, hit)


## Destruction feedback that is specific to each material (all pooled; bounded by Fx caps).
##   frost    cold mist + twinkling ice dust + a thin cyan shock ring
##   resin    sticky amber steam + a warm splat flash
##   obsidian red-hot sparks, dark dust and slowly cooling embers
##   brass    a bright shower of golden spark streaks + a sharp gold ring (a clang)
##   ember    a fireball: hot glows + dark smoke
func _material_fx(o: Obstacle, impulse: Vector3, hit: Vector3) -> void:
	var d := o.def
	var c := Vector3(o.pos.x, o.pos.y, o.z)
	var big := maxf(d.half.x, d.half.y) * o.scl
	var back := Vector3(0.0, 0.0, 1.0)   # toward the camera
	match d.frag_style:
		&"frost":
			fx.ring(c, Color(0.6, 0.9, 1.0), 0.4, big * 1.6, 0.3)
			for i in 6:
				fx.puff(c + _spread(big * 0.6), Vector3(fx.rng.randf_range(-1.0, 1.0), fx.rng.randf_range(0.0, 1.2), fx.rng.randf_range(0.2, 1.4)),
					Color(0.72, 0.9, 1.0, 0.5), big * 0.5, big * 1.6, fx.rng.randf_range(0.7, 1.1), -0.3, 2.5)
			for i in 14:
				var v := Vector3(fx.rng.randf_range(-1.0, 1.0), fx.rng.randf_range(-0.4, 1.0), fx.rng.randf_range(0.0, 1.0)).normalized() * fx.rng.randf_range(2.0, 6.0)
				fx.glow(c + _spread(big * 0.7), v, Color(0.7, 0.95, 1.0), fx.rng.randf_range(0.08, 0.15), fx.rng.randf_range(0.4, 0.8), 2.0, 1.2, 0.02)
		&"resin":
			fx.glow(c, Vector3.ZERO, Color(1.0, 0.6, 0.15), big * 1.6, 0.25, 0.0, 0.0, big * 2.4)
			for i in 5:
				fx.puff(c + _spread(big * 0.6), Vector3(fx.rng.randf_range(-0.8, 0.8), fx.rng.randf_range(0.2, 1.5), fx.rng.randf_range(0.2, 1.2)),
					Color(1.0, 0.55, 0.12, 0.45), big * 0.45, big * 1.3, fx.rng.randf_range(0.9, 1.4), -0.6, 2.0)
			for i in 8:
				fx.glow(c + _spread(big * 0.7), Vector3(fx.rng.randf_range(-2.0, 2.0), fx.rng.randf_range(0.0, 2.5), fx.rng.randf_range(0.0, 2.0)),
					Color(1.0, 0.6, 0.15), fx.rng.randf_range(0.1, 0.2), fx.rng.randf_range(0.6, 1.0), 4.0, 1.5, 0.03)
		&"obsidian":
			fx.ring(c, Color(1.0, 0.4, 0.1), 0.5, big * 1.4, 0.35)
			for i in 14:
				var v2 := Vector3(fx.rng.randf_range(-1.0, 1.0), fx.rng.randf_range(-0.3, 1.0), fx.rng.randf_range(0.2, 1.2)).normalized() * fx.rng.randf_range(3.0, 9.0)
				fx.streak(c + _spread(big * 0.6), v2, Color(1.0, 0.45, 0.1), 0.05, fx.rng.randf_range(0.3, 0.6), fx.rng.randf_range(0.35, 0.7), 8.0)
			for i in 5:
				fx.puff(c + _spread(big * 0.6), Vector3(fx.rng.randf_range(-1.0, 1.0), fx.rng.randf_range(0.0, 1.0), fx.rng.randf_range(0.3, 1.5)),
					Color(0.16, 0.1, 0.24, 0.6), big * 0.5, big * 1.5, fx.rng.randf_range(0.8, 1.2), 0.0, 2.0)
			for i in 6:
				fx.glow(c + _spread(big * 0.6), Vector3(fx.rng.randf_range(-1.5, 1.5), fx.rng.randf_range(0.5, 2.5), fx.rng.randf_range(0.0, 1.5)),
					Color(1.0, 0.3, 0.06), fx.rng.randf_range(0.12, 0.2), fx.rng.randf_range(0.9, 1.5), -0.8, 1.2, 0.03)
		&"brass":
			fx.glow(c, Vector3.ZERO, Color(1.0, 0.9, 0.6), big * 1.4, 0.1, 0.0, 0.0, big * 2.0)
			fx.ring(c, Color(1.0, 0.85, 0.4), 0.3, big * 2.2, 0.28)
			for i in 22:
				var v3 := Vector3(fx.rng.randf_range(-1.0, 1.0), fx.rng.randf_range(-0.4, 1.0), fx.rng.randf_range(0.2, 1.3)).normalized() * fx.rng.randf_range(4.0, 12.0)
				fx.streak(c + _spread(big * 0.4), v3, Color(1.0, 0.82, 0.38).lerp(Color(1, 1, 0.85), fx.rng.randf() * 0.6), 0.045, fx.rng.randf_range(0.3, 0.7), fx.rng.randf_range(0.3, 0.6), 9.0)
		&"ember":
			fx.glow(c, Vector3.ZERO, Color(1.0, 0.45, 0.1), big * 2.0, 0.3, 0.0, 0.0, big * 3.4)
			fx.ring(c, Color(1.0, 0.35, 0.08), 0.5, big * 2.6, 0.3)
			for i in 6:
				fx.glow(c + _spread(big * 0.5), Vector3(fx.rng.randf_range(-3.0, 3.0), fx.rng.randf_range(-1.0, 3.0), fx.rng.randf_range(-1.0, 3.0)),
					Color(1.0, 0.4, 0.08), big * fx.rng.randf_range(0.5, 0.9), fx.rng.randf_range(0.4, 0.8), 0.0, 1.5, 0.1)
			for i in 4:
				fx.puff(c + _spread(big * 0.5), Vector3(fx.rng.randf_range(-1.0, 1.0), fx.rng.randf_range(0.5, 2.0), fx.rng.randf_range(0.0, 2.0)),
					Color(0.1, 0.05, 0.05, 0.55), big * 0.6, big * 2.0, fx.rng.randf_range(0.9, 1.4), -0.8, 1.5)
		&"prism":
			fx.ring(c, Color(0.7, 0.5, 1.0), 0.3, big * 2.0, 0.3)
			for i in 10:
				fx.glow(c + _spread(big * 0.5), Vector3(fx.rng.randf_range(-3.0, 3.0), fx.rng.randf_range(-1.0, 3.0), fx.rng.randf_range(0.0, 3.0)),
					Color(0.75, 0.55, 1.0), fx.rng.randf_range(0.08, 0.16), fx.rng.randf_range(0.4, 0.8), 1.0, 1.0, 0.02)
		&"bloom":
			fx.ring(c, Color(1.0, 0.45, 0.8), 0.3, big * 2.6, 0.3)
			for i in 10:
				fx.glow(c + _spread(big * 0.5), Vector3(fx.rng.randf_range(-2.5, 2.5), fx.rng.randf_range(-1.0, 3.0), fx.rng.randf_range(0.0, 2.5)),
					Color(1.0, 0.5, 0.82), fx.rng.randf_range(0.1, 0.2), fx.rng.randf_range(0.5, 0.9), 0.5, 1.0, 0.02)
		&"pod":
			fx.ring(c, Color(0.35, 1.0, 0.8), 0.25, 1.6, 0.28)
			for i in 8:
				fx.glow(c + _spread(0.3), Vector3(fx.rng.randf_range(-2.5, 2.5), fx.rng.randf_range(0.0, 3.0), fx.rng.randf_range(0.0, 2.5)),
					Color(0.4, 1.0, 0.85), fx.rng.randf_range(0.08, 0.15), fx.rng.randf_range(0.5, 0.9), 0.5, 1.0, 0.02)


## A small material-coloured puff of chips when an obstacle is hurt but still standing.
func _chip_fx(o: Obstacle, hit: Vector3) -> void:
	var col := Color(1.0, 0.45, 0.1)
	match o.def.frag_style:
		&"brass": col = Color(1.0, 0.85, 0.4)
		&"frost": col = Color(0.7, 0.95, 1.0)
	for i in 6:
		var v := Vector3(fx.rng.randf_range(-1.0, 1.0), fx.rng.randf_range(0.0, 1.0), fx.rng.randf_range(0.3, 1.2)).normalized() * fx.rng.randf_range(2.0, 6.0)
		fx.streak(hit, v, col, 0.04, fx.rng.randf_range(0.2, 0.4), fx.rng.randf_range(0.25, 0.45), 8.0)
	fx.puff(hit, Vector3(0, 0.3, 0.8), Color(0.2, 0.14, 0.3, 0.5), 0.3, 1.0, 0.7, 0.0, 2.0)


func _spread(r: float) -> Vector3:
	return Vector3(fx.rng.randf_range(-r, r), fx.rng.randf_range(-r, r), fx.rng.randf_range(-0.2, 0.2))


func _rand_rot() -> Vector3:
	return Vector3(rng.randf() * TAU, rng.randf() * TAU, rng.randf() * TAU)


func _add(b: Batch, p: Vector3, r: Vector3, v: Vector3, s: Vector3, lf: float, sc: float, rd: float) -> void:
	if total >= Config.MAX_SHARDS:
		_evict_one()
	var i := b.count
	b.count += 1
	total += 1
	b.pos[i] = p
	b.rot[i] = r
	b.vel[i] = v
	b.spin[i] = s
	b.life[i] = lf
	b.life0[i] = lf
	b.scl[i] = sc
	b.rad[i] = rd
	b.flat[i] = 0.0
	b.age[i] = 0.0
	_glint_ctr += 1
	b.landed[i] = 0 if (b.glint.a > 0.0 and _glint_ctr % 3 != 0) else 2   # 2 of 3 fragments glint (bounded Fx load)


## Global cap: drop one fragment from the fullest batch.
func _evict_one() -> void:
	var best: Batch = batches[0]
	for b in batches:
		if b.count > best.count:
			best = b
	if best.count > 0:
		_kill(best, 0)


func _kill(b: Batch, i: int) -> void:
	var last := b.count - 1
	if i != last:
		b.pos[i] = b.pos[last]
		b.rot[i] = b.rot[last]
		b.vel[i] = b.vel[last]
		b.spin[i] = b.spin[last]
		b.life[i] = b.life[last]
		b.life0[i] = b.life0[last]
		b.scl[i] = b.scl[last]
		b.rad[i] = b.rad[last]
		b.flat[i] = b.flat[last]
		b.age[i] = b.age[last]
		b.landed[i] = b.landed[last]
	b.count = last
	total -= 1


## First floor impact of a brass / frost fragment: a short glint where it hits and a soft ground mark in
## its own colour. Pooled Fx only (no new draw type); at most 2 of 3 fragments do it.
func _landing_fx(b: Batch, p: Vector3, floor_pos_y: float) -> void:
	fx.glow(p, Vector3(0, 0.6, 0), b.glint, 0.5, 0.28, 0.0, 2.0, 0.1)
	if b.mark.a > 0.0:
		fx.glow(Vector3(p.x, floor_pos_y + 0.03, p.z), Vector3.ZERO, b.mark, 0.45, 1.1, 0.0, 0.0, 0.95)


## Fragments fall under gravity, bounce on the floor and walls, slide to a stop and fade out.
func step(delta: float) -> void:
	var floor_y := -Config.TUNNEL_H / 2.0
	var half_w := Config.TUNNEL_W / 2.0
	var drag := 1.0 - 0.3 * delta
	var spin_slide := maxf(0.0, 1.0 - 6.0 * delta)
	for b in batches:
		var slide := maxf(0.0, 1.0 - b.fric * delta)
		var i := 0
		while i < b.count:
			var vel := b.vel[i]
			var spin := b.spin[i]
			var r := b.rad[i]
			vel.y -= Config.GRAVITY * b.grav * delta
			vel *= drag
			var p := b.pos[i] + vel * delta
			if p.y < floor_y + r:
				p.y = floor_y + r
				if vel.y < 0.0:
					if b.landed[i] == 0 and fx != null:
						b.landed[i] = 1
						_landing_fx(b, p, p.y - r)
					vel.y = -vel.y * b.bounce
				if vel.y < 0.8:
					vel.y = 0.0
					vel.x *= slide   # sliding friction
					vel.z *= slide
					spin *= spin_slide
				else:
					vel.x *= 0.8
					vel.z *= 0.8
					spin *= 0.6
			if absf(p.x) > half_w - r:
				p.x = clampf(p.x, -half_w + r, half_w - r)
				vel.x = -vel.x * 0.4
			var lf := b.life[i] - delta
			if lf <= 0.0:
				_kill(b, i)   # the last fragment now sits at i; process it next iteration
				continue
			var rot := b.rot[i] + spin * delta
			b.vel[i] = vel
			b.spin[i] = spin
			b.pos[i] = p
			b.rot[i] = rot
			b.life[i] = lf
			var s := b.scl[i]
			if lf < 0.5:
				s *= maxf(lf / 0.5, 0.01)
			# pop-in: fragments burst out slightly small and overshoot (ease-out-back), so the break "pops"
			var age := b.age[i] + delta
			b.age[i] = age
			if age < 0.14:
				var k := age / 0.14
				s *= 0.35 + 0.65 * (1.0 + 2.2 * pow(k - 1.0, 3.0) + 1.2 * pow(k - 1.0, 2.0))
			var sc := Vector3(s, s, s)
			if b.squash:
				# sticky resin: flies stretched, splats flat when it lands, then sits as a puddle lump
				var grounded := p.y <= floor_y + r + 0.02 and vel.y == 0.0
				var fl := b.flat[i]
				fl = move_toward(fl, 1.0 if grounded else 0.0, delta * 6.0)
				b.flat[i] = fl
				var stretch := clampf(vel.length() * 0.05, 0.0, 0.35) * (1.0 - fl)
				sc = Vector3(s * (1.0 - 0.15 * stretch + 0.3 * fl), s * (1.0 + stretch - 0.5 * fl), s * (1.0 - 0.15 * stretch + 0.3 * fl))
			b.mm.set_instance_transform(i, Transform3D(Basis.from_euler(rot).scaled(sc), p))
			if b.hot:
				var heat := clampf(lf / maxf(b.life0[i], 0.01), 0.0, 1.0)
				b.mm.set_instance_color(i, Color(1.0, 1.0, 1.0, heat * heat))
			i += 1
		b.mm.visible_instance_count = b.count
