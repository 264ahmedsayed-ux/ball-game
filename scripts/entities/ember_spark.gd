class_name EmberSpark
extends Node3D
## Visual side of the Ember Spark projectile (the physics stays in Projectiles):
##   core    - bright swirling energy ball (spark_core.gdshader, one MultiMesh in Projectiles)
##   comet   - procedural flickering comet tail + soft halo (one MultiMesh here, 2 instances/ball)
##   embers  - a controlled drip of glowing dust and tiny sparks (pooled in Fx)
##   light   - ONE warm OmniLight3D that follows the lead spark (and flashes on impact)
## Total cost: 3 draw calls for any number of sparks, one light, no per-ball nodes.

const EMIT_INTERVAL := 0.024          # seconds between ember emissions per spark
const EMBER_BUDGET := 150             # live additive particles above which dust emission pauses
const TAIL_SECONDS := 0.04            # tail length = speed * this (45 m/s -> 1.8 m)

var fx: Fx
var rng: RandomNumberGenerator
var comets: InstanceBatch
var light: OmniLight3D
var emitted_total := 0                # embers/sparks emitted so far (tests)
var _flash := 0.0
var _flash_pos := Vector3.ZERO


func setup(a: GameAssets, f: Fx, r: RandomNumberGenerator, ball_cap: int) -> void:
	fx = f
	rng = f.rng   # cosmetic random stream (see Fx.setup)
	comets = InstanceBatch.new()
	add_child(comets)
	comets.setup(a.fx_quad, a.fx_add_mat, ball_cap * 2, true, true, false)
	light = OmniLight3D.new()
	light.light_color = Color(1.0, 0.62, 0.28)
	light.omni_range = 8.0
	light.omni_attenuation = 1.3
	light.light_energy = 0.0
	light.shadow_enabled = false
	light.visible = false
	add_child(light)


## Gives a new ball its comet + halo instances. A full batch only means no trail for that ball.
func attach(b: Dictionary) -> void:
	b["hc"] = comets.alloc()
	b["hh"] = comets.alloc()
	b["age"] = 0.0
	b["emit"] = rng.randf() * EMIT_INTERVAL
	b["seed"] = rng.randf()


func detach(b: Dictionary) -> void:
	comets.release(b.get("hc", -1))
	comets.release(b.get("hh", -1))
	b["hc"] = -1
	b["hh"] = -1


## Per-ball, per-frame: tail, halo, ember emission. `pos` is the VISUAL position (physics
## position plus the decaying launch offset, see Projectiles.VISUAL_DROP).
func update_ball(b: Dictionary, delta: float, pos: Vector3) -> void:
	b.age += delta
	var vel: Vector3 = b.vel
	# the tail follows the visual motion: physical velocity plus the closing launch offset
	vel += (b.off as Vector3) * (-Projectiles.VISUAL_SETTLE * exp(-b.age * Projectiles.VISUAL_SETTLE))
	var speed := vel.length()
	var grow := 1.0 - exp(-b.age * 14.0)                  # smooth birth: the tail unrolls
	var tail := clampf(speed * TAIL_SECONDS, 0.3, 2.4) * grow
	var dir := vel / maxf(speed, 0.001)
	var flick := 0.9 + 0.1 * sin(b.age * 40.0 + b.seed * 6.0)
	if b.hc >= 0:
		comets.set_xform(b.hc, Transform3D(Basis(dir * tail, Vector3.UP, Vector3.BACK), pos))
		comets.set_color(b.hc, Color(1, 1, 1, 1))
		comets.set_custom(b.hc, Color(0.0, float(Fx.Kind.COMET), 0.9 * grow, b.seed))
	if b.hh >= 0:
		comets.set_xform(b.hh, Transform3D(Basis.IDENTITY, pos))
		comets.set_color(b.hh, Color(1.0, 0.5, 0.14, 0.8 * flick))
		comets.set_custom(b.hh, Color(0.0, float(Fx.Kind.GLOW), 1.25 * grow * flick, b.seed))
	b.emit -= delta
	while b.emit <= 0.0:
		b.emit += EMIT_INTERVAL
		if fx.add_pool.count >= EMBER_BUDGET:
			continue   # controlled emission: the dust never crowds out impacts
		emitted_total += 1
		var back := -dir * speed * 0.03
		var jitter := Vector3(rng.randf_range(-0.5, 0.5), rng.randf_range(-0.2, 0.7), rng.randf_range(-0.5, 0.5))
		var start := pos - dir * rng.randf_range(0.0, tail * 0.6)
		fx.glow(start, back + jitter, Color(1.0, 0.5, 0.12, 1.0), rng.randf_range(0.2, 0.34), rng.randf_range(0.45, 0.75), -1.2, 1.6, 0.04)
		if emitted_total % 3 == 0:
			var sd := (jitter * 2.0 - dir * 3.0).normalized()
			fx.streak(start, sd * rng.randf_range(2.0, 5.0), Color(1.0, 0.7, 0.3, 1.0), 0.035, 0.22, rng.randf_range(0.2, 0.35), 8.0)


## The spark hit something (or a wall): flash + burst + a short pulse of warm light.
func impact(pos: Vector3, tint := Color(1.0, 0.55, 0.15), strength := 1.0) -> void:
	fx.spark_impact(pos, tint, strength)
	_flash = 1.0
	_flash_pos = pos


## Positions the single light: on the lead spark while any fly, otherwise on the last impact.
func finish_frame(balls: Array, delta: float) -> void:
	_flash = maxf(0.0, _flash - delta * 7.0)
	var e := 0.0
	var at := _flash_pos
	if not balls.is_empty():
		var lead: Dictionary = balls[0]
		for b in balls:
			if b.pos.z < lead.pos.z:
				lead = b
		at = lead.pos
		e = 1.5 + 0.35 * sin(lead.age * 31.0 + lead.seed * 5.0)
	e += 2.2 * _flash
	light.light_energy = e
	light.visible = e > 0.02
	light.global_position = at + Vector3(0.0, 0.0, 0.6)
