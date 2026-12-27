class_name Projectiles
extends Node3D
## Thrown balls: spawning, ballistic flight, wall bounces and hit detection.
## All balls draw through one InstanceBatch. Obstacles are found with a z-range query on
## the z-sorted ObstacleField; slabs use a swept plane-crossing test (a fast ball cannot
## tunnel through glass), spheres a segment-vs-sphere test.
## Game consequences are reported through `obstacle_hit`; the ball's own physics
## response (slowdown / deflection / being used up) is decided here from the result.

signal obstacle_hit(obstacle: Obstacle, impulse: Vector3, hit_pos: Vector3)
## A spark's life ended (expired, spent, out of range). `spark_id` is the id given by the strategy layer (-1 = none).
signal spark_finished(spark_id: int)

const BALL_CAP := 48
## Physics start: this far along the tap ray (so aim accuracy never depends on a muzzle offset).
const START_DIST := 0.6
## VISUAL ONLY: the glow/trail begin this far below the ray (camera space) and converge onto the
## physical path within ~0.3 s, so the spark appears to leave from below and its comet trail is
## visible from the first frame instead of being foreshortened straight down the view ray.
const VISUAL_DROP := Vector3(0.0, -0.9, 0.0)
const VISUAL_SETTLE := 5.0
const RICOCHET_KEEP := 0.92      # speed kept when bouncing off a mirror
const MAX_RICOCHETS := 4
const PULL_MAX_SPEED := 60.0     # a gravity well cannot sling a ball faster than this

var field: ObstacleField
var assets: GameAssets
var rng: RandomNumberGenerator
var balls: Array = []     # {h, pos, vel, life}
var batch: InstanceBatch  # the glowing cores (one MultiMesh)
var _wells: Array[Obstacle] = []
var spark: EmberSpark     # comet trails, embers and the warm light


func setup(f: ObstacleField, a: GameAssets, r: RandomNumberGenerator, fx: Fx = null) -> void:
	field = f
	assets = a
	rng = r
	batch = InstanceBatch.new()
	add_child(batch)
	batch.setup(a.ball_mesh, a.ball_mat, BALL_CAP, false, true, false)
	if fx == null:   # headless tools / tests that build Projectiles alone
		fx = Fx.new()
		add_child(fx)
		fx.setup(r, a)
	spark = EmberSpark.new()
	add_child(spark)
	spark.setup(a, fx, r, BALL_CAP)


func is_empty() -> bool:
	return balls.is_empty()


## ---- flight model (closed form, so it is frame-rate independent and exactly solvable) ----
## dv/dt = -k v + g  ->  v(t) = vt + (v0 - vt) e^-kt,   p(t) = p0 + vt t + (v0 - vt)(1 - e^-kt)/k
static func terminal_velocity() -> Vector3:
	return Vector3(0.0, -Config.SPARK_GRAVITY / Config.SPARK_DRAG, 0.0)


static func flight_pos(p0: Vector3, v0: Vector3, t: float) -> Vector3:
	var k := Config.SPARK_DRAG
	var vt := terminal_velocity()
	return p0 + vt * t + (v0 - vt) * ((1.0 - exp(-k * t)) / k)


static func flight_vel(v0: Vector3, t: float) -> Vector3:
	var vt := terminal_velocity()
	return vt + (v0 - vt) * exp(-Config.SPARK_DRAG * t)


## Launch velocity (speed ~ BALL_SPEED) with which a ball starting at `p0` passes EXACTLY
## through `target` under gravity and drag.
static func solve_launch(p0: Vector3, target: Vector3) -> Vector3:
	var k := Config.SPARK_DRAG
	var vt := terminal_velocity()
	var d := target - p0
	var T := maxf(d.length() / Config.BALL_SPEED, 0.01)
	var v0 := d / T
	for i in 8:
		v0 = vt + (d - vt * T) * (k / (1.0 - exp(-k * T)))
		T *= v0.length() / Config.BALL_SPEED   # too fast -> take a little longer
	return v0


## Depth (metres along the tap ray) at which the shot should cross the ray: the nearest
## obstacle the ray passes through (within AIM_FORGIVE), otherwise AIM_DIST. Aiming at the
## thing you tapped makes the shot exact at ANY distance; empty-space taps use a mid-range
## depth that keeps the residual gravity error small over the whole supported range.
## Returns Vector2(depth, 1.0 if snapped to an obstacle else 0.0).
## `out` (optional) receives the snapped obstacle as out[0] (strategy layer: target id captured at fire time).
static func aim_depth(f: ObstacleField, origin: Vector3, dir: Vector3, out: Array = []) -> Vector2:
	var best := INF
	var best_o: Obstacle = null
	if f != null and dir.z < -0.01:
		var reach := Config.BALL_RANGE + 4.0
		for o in f.between(origin.z - 1.0, origin.z - reach, ObstacleField.REACH):
			var t := INF
			if o.def.shape == ObstacleDef.Shape.SLAB:
				t = (o.z - origin.z) / dir.z
				if t >= 1.0:
					var q := origin + dir * t
					if not o.touches_point(q.x, q.y, Config.BALL_R + Config.AIM_FORGIVE):
						t = INF
			else:
				var c := Vector3(o.pos.x, o.pos.y, o.z_now())
				var tc := (c - origin).dot(dir)
				if tc >= 1.0 and (origin + dir * tc).distance_to(c) < o.current_radius() + Config.BALL_R + Config.AIM_FORGIVE:
					t = tc
			if t >= 1.0 and t < best and t <= reach:
				best = t
				best_o = o
	if best < INF:
		out.append(best_o)
		return Vector2(best, 1.0)
	return Vector2(Config.AIM_DIST, 0.0)


var last_aim := Vector2(Config.AIM_DIST, 0.0)   # (depth, snapped) of the latest shot (tests, debug)
var last_target: Obstacle = null                # obstacle the latest shot snapped to (null = none)
var last_hit_id := -1                           # spark id of the ball that caused the current obstacle_hit


## Launches a ball through the point you tapped. The launch velocity is solved so the ball
## passes exactly through the world point at the aim depth along the tap ray (see
## aim_depth), compensating gravity and drag in closed form.
## Returns the new ball (so the caller can tag it with a spark id), or {} when the pool is full.
func fire(cam: Camera3D, screen_pos: Vector2) -> Dictionary:
	var h := batch.alloc()
	if h < 0:
		return {}
	var origin := cam.project_ray_origin(screen_pos)
	var dir := cam.project_ray_normal(screen_pos)
	var pos := origin + dir * START_DIST
	var tgt: Array = []
	last_aim = aim_depth(field, origin, dir, tgt)
	last_target = tgt[0] if not tgt.is_empty() else null
	var vel := solve_launch(pos, origin + dir * last_aim.x)
	var b := {"h": h, "pos": pos, "vel": vel, "life": 3.0, "off": cam.global_transform.basis * VISUAL_DROP, "id": -1}
	spark.attach(b)
	batch.set_xform(h, Transform3D(Basis.from_scale(Vector3.ONE * 0.2), pos))
	batch.set_custom(h, Color(0.2, b.seed, 0, 0))
	balls.append(b)
	return b


## Speed change a gravity well gives a ball at `p` in `dt` seconds: strongest at the centre, zero at its rim.
static func well_pull(o: Obstacle, p: Vector3, dt: float) -> Vector3:
	var to := Vector3(o.pos.x, o.pos.y, o.z_now()) - p
	var d := to.length()
	if d < 0.05 or d >= o.def.pull_radius:
		return Vector3.ZERO
	return to / d * o.def.pull * (1.0 - d / o.def.pull_radius) * dt


## Where a ball moving p0 -> p1 first touches the obstacle's sphere, as the outward surface normal.
static func contact_normal(o: Obstacle, p0: Vector3, p1: Vector3, r: float) -> Vector3:
	var c := Vector3(o.pos.x, o.pos.y, o.z_now())
	var f := p0 - c
	var d := p1 - p0
	var a := d.length_squared()
	var b := f.dot(d)
	var disc := b * b - a * (f.length_squared() - r * r)
	var t := clampf((-b - sqrt(disc)) / a, 0.0, 1.0) if a > 0.000001 and disc >= 0.0 else 0.0
	var n := f + d * t
	return n.normalized() if n.length() > 0.001 else Vector3.BACK


func step(delta: float, cam: Camera3D) -> void:
	_wells.clear()
	if not balls.is_empty():
		for o in field.between(cam.position.z, cam.position.z - Config.BALL_RANGE, 5.0):
			if o.def.pull > 0.0:
				_wells.append(o)
	var ball_r := Config.BALL_R
	var half_w := Config.TUNNEL_W / 2.0 - ball_r
	var half_h := Config.TUNNEL_H / 2.0 - ball_r
	var i := balls.size() - 1
	while i >= 0:
		var b: Dictionary = balls[i]
		var p0: Vector3 = b.pos
		var vel: Vector3 = b.vel
		for w in _wells:
			if w.h_main >= 0:
				vel = (vel + well_pull(w, p0 + vel * delta * 0.5, delta)).limit_length(PULL_MAX_SPEED)
		# gravity + air drag, integrated exactly -> the same arc at any frame rate
		var p1 := flight_pos(p0, vel, delta)
		vel = flight_vel(vel, delta)

		# Bounces keep part of the energy and lose some speed along the surface (friction).
		if absf(p1.x) > half_w or p1.y < -half_h or p1.y > half_h:
			spark.impact(p1, Color(1.0, 0.5, 0.15), 0.35)   # a small scatter of sparks on every bounce
		if absf(p1.x) > half_w:
			vel.x = -vel.x * Config.BOUNCE
			vel.y *= 0.92
			vel.z *= 0.92
			p1.x = clampf(p1.x, -half_w, half_w)
		if p1.y < -half_h:
			vel.y = -vel.y * Config.BOUNCE
			vel.x *= 0.92
			vel.z *= 0.92
			p1.y = -half_h
		elif p1.y > half_h:
			vel.y = -vel.y * Config.BOUNCE
			p1.y = half_h

		var spent := false
		# `between` wants the larger z first; a ball that ricocheted may be flying back towards the camera
		for o in field.between(maxf(p0.z, p1.z), minf(p0.z, p1.z), ObstacleField.REACH):
			if o.h_main < 0:
				continue   # removed earlier in this step (e.g. by a mine blast): nothing left to hit
			var hit_pos := Vector3.ZERO
			if o.def.shape == ObstacleDef.Shape.SLAB:
				if o.z > p0.z or o.z < p1.z:
					continue   # the ball did not cross this obstacle's plane
				var t: float = (p0.z - o.z) / maxf(p0.z - p1.z, 0.0001)
				var hx: float = lerpf(p0.x, p1.x, t)
				var hy: float = lerpf(p0.y, p1.y, t)
				if not o.touches_point(hx, hy, ball_r):
					continue
				hit_pos = Vector3(hx, hy, o.z)
			else:
				var q: Variant = o.segment_hit_sphere(p0, p1, ball_r)
				if q == null:
					continue
				hit_pos = q
			last_hit_id = b.id
			obstacle_hit.emit(o, vel, hit_pos)
			spark.impact(hit_pos, _impact_tint(o), 1.0 if o.hp > 0 else 0.8)
			if o.def.ricochet and b.get("ricochets", 0) < MAX_RICOCHETS:
				b.ricochets = b.get("ricochets", 0) + 1
				var reach := o.current_radius() + ball_r
				var n := contact_normal(o, p0, p1, reach)
				if vel.dot(n) < 0.0:
					vel = vel.bounce(n) * RICOCHET_KEEP
				p1 = Vector3(o.pos.x, o.pos.y, o.z_now()) + n * (reach + 0.02)
				break
			if o.hp > 0 or o.def.shape == ObstacleDef.Shape.SPHERE:
				# Damaged-but-standing obstacles and round ones stop the ball.
				spent = true
				break
			# A slab that broke lets the ball through, slowed and slightly deflected.
			vel *= o.def.slowdown
			vel += Vector3(rng.randf_range(-1.5, 1.5), rng.randf_range(-1.0, 1.5), 0)

		b.vel = vel
		b.pos = p1
		# the core swells in over its first ~0.08 s (smooth birth) and breathes slightly in flight
		var sc := (0.2 + 0.8 * (1.0 - exp(-b.age * 22.0))) * (1.0 + 0.06 * sin(b.age * 33.0 + b.seed * 6.0))
		var vis_pos: Vector3 = p1 + (b.off as Vector3) * exp(-b.age * VISUAL_SETTLE)
		batch.set_xform(b.h, Transform3D(Basis.from_scale(Vector3.ONE * sc), vis_pos))
		batch.set_custom(b.h, Color(sc, b.seed, 0, 0))
		spark.update_ball(b, delta, vis_pos)
		b.life -= delta
		var ahead := cam.position.z - p1.z
		if spent or b.life <= 0.0 or ahead > Config.BALL_RANGE or ahead < -2.0 or vel.length() < Config.MIN_BALL_SPEED:
			balls.remove_at(i)
			spark.detach(b)
			batch.release(b.h)
			spark_finished.emit(b.id)
		i -= 1
	spark.finish_frame(balls, delta)


## Warm base colour, shifted per target material so each hit reads differently.
func _impact_tint(o: Obstacle) -> Color:
	match o.def.frag_style:
		&"frost": return Color(0.75, 0.92, 1.0)
		&"obsidian": return Color(1.0, 0.4, 0.1)
		&"brass": return Color(1.0, 0.82, 0.35)
		&"resin": return Color(1.0, 0.6, 0.15)
		&"prism", &"bloom": return Color(0.8, 0.65, 1.0)
	return Color(1.0, 0.55, 0.15)
