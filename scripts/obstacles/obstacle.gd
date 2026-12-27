class_name Obstacle
extends RefCounted
## Runtime state of one obstacle: pose over time (motion), hit points and hit tests.
## It knows nothing about rendering; ObstacleField writes its pose into batches.

var def: ObstacleDef
var category: int          # may differ from def.category (e.g. off-path frost panes)
var hp := 1
var max_hp := 1
var z := 0.0
var base := Vector2.ZERO   # rest position (SWING: the anchor point)
var phase := 0.0
var tint := 0

# current pose
var pos := Vector2.ZERO
var rot := 0.0
var scl := 1.0
var spin := 0.0            # pods: y-rotation
var tilt := 0.0            # pods: z-wobble
var pulse := 0.0           # 0..1 shader pulse (warning / breathing)
var flash := 0.0           # 0..1 white hit flash, decays

# batch handles (-1 = none)
var h_main := -1
var h_warn := -1
var h_rope := -1

# Fracture origins in slab-local space (-0.5..0.5 of the slab size); x < -1 = unused.
# At most two are kept (older first); the shader draws a natural fracture from each.
var crack_a := Vector2(-9.0, -9.0)
var crack_b := Vector2(-9.0, -9.0)

# physical state (SPRING, DROP, BOUNCE)
var dz := 0.0              # current offset along the lane from `z` (the sort key never moves)
var lean := 0.0            # x-rotation
var vel := Vector3.ZERO
var _off := Vector3.ZERO   # SPRING: displacement from the hanging position

const SPRING_K := 5.0          # 1/s^2
const SPRING_DAMP := 0.5       # 1/s
const SPRING_PUSH := 0.09      # share of the ball's velocity passed on by a hit
const SPRING_SIDE := 7.0        # m/s sideways for a hit at the edge
const DROP_G := 26.0
const DROP_HOLD := 1.1         # s raised, then falls
const DROP_REST := 0.7         # s on the deck
const DROP_RISE := 1.3         # s to be winched up
const DROP_BOUNCE := 0.32      # speed kept per bounce
const PIECE_HOP := 5.2         # least upward speed after a floor bounce, so pieces never stop

var _warn_phase := 0.0
var _static_written := false


func _init(d: ObstacleDef, x: float, y: float, z_: float, ph := 0.0, tn := 0, cat := -1) -> void:
	def = d
	category = d.category if cat < 0 else cat
	hp = d.hp
	max_hp = d.hp
	base = Vector2(x, y)
	pos = base
	z = z_
	phase = ph
	tint = tn
	_warn_phase = ph


## 0 = intact .. 1 = one hit from breaking (max-hp objects: 3 hp -> 0, 0.33, 0.67).
func damage_ratio() -> float:
	return 1.0 - float(hp) / float(max_hp)


## Remembers where a ball struck (world x, y) so cracks can radiate from that point.
func record_hit(wx: float, wy: float) -> void:
	var dx := wx - pos.x
	var dy := wy - pos.y
	var c := cos(rot)
	var s := sin(rot)
	var l := Vector2(dx * c + dy * s, -dx * s + dy * c)
	l.x = clampf(l.x / (def.half.x * 2.0 * scl), -0.5, 0.5)
	l.y = clampf(l.y / (def.half.y * 2.0 * scl), -0.5, 0.5)
	if crack_a.x < -1.0:
		crack_a = l
	else:
		crack_b = l


static func _pack_one(v: Vector2) -> Vector2i:
	if v.x < -1.0:
		return Vector2i(63, 63)
	return Vector2i(roundi((v.x + 0.5) * 62.0), roundi((v.y + 0.5) * 62.0))


## The two fracture origins packed into one float for the shader (6 bits per coordinate,
## 63 = unused). A damaged obstacle with no recorded hit still gets a plausible origin.
func crack_pack() -> float:
	var a := crack_a
	if a.x < -1.0 and hp < max_hp:
		a = Vector2(sin(z * 1.3) * 0.25, cos(z * 0.9) * 0.25)
	var pa := _pack_one(a)
	var pb := _pack_one(crack_b)
	return float(((pa.x * 64 + pa.y) * 64 + pb.x) * 64 + pb.y)


## Depth at which the obstacle really is right now.
func z_now() -> float:
	return z + dz


## A ball or a blast pushes the obstacle (only bodies that can move react).
func kick(impulse: Vector3, hit_pos: Vector3) -> void:
	if def.motion == ObstacleDef.Motion.SPRING:
		# hit left of centre -> swings right; a dead-centre hit still pushes it to one side
		var arm := clampf((pos.x - hit_pos.x) / def.half.x, -1.0, 1.0)
		var away := signf(arm) if absf(arm) > 0.02 else (1.0 if sin(phase) >= 0.0 else -1.0)
		vel += impulse * SPRING_PUSH + Vector3(away * SPRING_SIDE * maxf(absf(arm), 0.6), 0.0, 0.0)


## Height above the lowest point for a body dropped from `h`: raised, falls, bounces twice, rests, is lifted.
static func drop_height(h: float, time: float) -> float:
	var fall := sqrt(2.0 * h / DROP_G)
	var b1 := 2.0 * fall * DROP_BOUNCE
	var b2 := b1 * DROP_BOUNCE
	var u := fposmod(time, DROP_HOLD + fall + b1 + b2 + DROP_REST + DROP_RISE)
	if u < DROP_HOLD:
		return h
	u -= DROP_HOLD
	if u < fall:
		return h - 0.5 * DROP_G * u * u
	u -= fall
	for b in [b1, b2]:
		if u < b:
			return 0.5 * DROP_G * u * (b - u)
		u -= b
	if u < DROP_REST:
		return 0.0
	return h * smoothstep(0.0, 1.0, (u - DROP_REST) / DROP_RISE)


func _update_spring(t: float, dt: float) -> void:
	vel += (-_off * SPRING_K - vel * SPRING_DAMP) * dt
	_off += vel * dt
	_off.y = 0.0
	_off = _off.limit_length(def.rope * 0.8)
	var side := _off.x + def.amp * sin(def.speed * t + phase)
	side = clampf(side, -def.rope * 0.85, def.rope * 0.85)
	var down := sqrt(maxf(def.rope * def.rope - side * side - _off.z * _off.z, 0.05))
	pos = base + Vector2(side, -down)
	dz = _off.z
	rot = atan2(side, down)
	lean = -atan2(_off.z, down)


func _update_bounce(dt: float) -> void:
	var r := def.half.x
	vel.y -= Config.GRAVITY * dt
	pos += Vector2(vel.x, vel.y) * dt
	var lim := Vector2(Config.TUNNEL_W * 0.5 - r, Config.TUNNEL_H * 0.5 - r)
	if absf(pos.x) > lim.x:
		pos.x = clampf(pos.x, -lim.x, lim.x)
		vel.x = -signf(pos.x) * absf(vel.x) * 0.9
	if pos.y < -lim.y:
		pos.y = -lim.y
		vel.y = maxf(absf(vel.y) * 0.85, PIECE_HOP)
	elif pos.y > lim.y:
		pos.y = lim.y
		vel.y = -absf(vel.y) * 0.85


## Applies one hit. Returns true if the obstacle is now destroyed.
func take_hit() -> bool:
	hp -= 1
	flash = 1.0
	return hp <= 0


## Advances the pose. Returns true if anything the renderer shows has changed.
func update(t: float, dt: float, cam_z: float) -> bool:
	var changed := false
	match def.motion:
		ObstacleDef.Motion.SLIDE:
			pos.x = base.x + def.amp * sin(def.speed * t + phase)
			changed = true
		ObstacleDef.Motion.SWING:
			var th := def.amp * sin(def.speed * t + phase)
			pos = base + Vector2(sin(th), -cos(th)) * def.rope
			rot = th
			changed = true
		ObstacleDef.Motion.ROTATE:
			rot = def.speed * t + phase
			changed = true
		ObstacleDef.Motion.PULSE:
			scl = 1.0 + def.amp * sin(def.speed * t + phase)
			pulse = 0.5 + 0.5 * sin(def.speed * t + phase)
			changed = true
		ObstacleDef.Motion.BOB:
			pos.y = base.y + sin(t * 1.3 + phase) * 0.18
			spin = t * 1.6
			tilt = sin(t * 1.7 + phase) * 0.25
			changed = true
		ObstacleDef.Motion.SPIN:
			spin = def.speed * t + phase
			changed = true
		ObstacleDef.Motion.SPRING:
			_update_spring(t, dt)
			changed = true
		ObstacleDef.Motion.DROP:
			pos.y = base.y + drop_height(def.amp, t + phase)
			changed = true
		ObstacleDef.Motion.BOUNCE:
			_update_bounce(dt)
			spin = t * 3.0 + phase
			lean = t * 2.1
			changed = true
	if def.warn:
		# Warning pulse speeds up as the obstacle approaches.
		var closeness := clampf(1.0 - (cam_z - z) / 45.0, 0.0, 1.0)
		_warn_phase += (3.0 + 9.0 * closeness) * dt
		pulse = 0.5 + 0.5 * sin(_warn_phase)
		changed = true
	if flash > 0.0:
		flash = maxf(0.0, flash - dt * 4.0)
		changed = true
	if not _static_written:
		_static_written = true
		changed = true
	return changed


func current_radius() -> float:
	return def.half.x * scl


## True if the point (x, y) lies inside the obstacle's shape grown by r.
func touches_point(x: float, y: float, r: float) -> bool:
	if def.shape == ObstacleDef.Shape.SPHERE:
		return Vector2(x - pos.x, y - pos.y).length() < current_radius() + r
	var dx := x - pos.x
	var dy := y - pos.y
	var c := cos(rot)
	var s := sin(rot)
	var lx := dx * c + dy * s        # rotate into the obstacle's frame
	var ly := -dx * s + dy * c
	return absf(lx) <= def.half.x * scl + r and absf(ly) <= def.half.y * scl + r


## Segment-vs-sphere for SPHERE obstacles. Returns the closest point on the segment
## or null if it misses.
func segment_hit_sphere(a: Vector3, b: Vector3, r: float) -> Variant:
	var center := Vector3(pos.x, pos.y, z_now())
	var ab := b - a
	var len2 := ab.length_squared()
	var t := 0.0 if len2 < 0.00001 else clampf((center - a).dot(ab) / len2, 0.0, 1.0)
	var p := a + ab * t
	if p.distance_to(center) < current_radius() + r:
		return p
	return null
