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
	var center := Vector3(pos.x, pos.y, z)
	var ab := b - a
	var len2 := ab.length_squared()
	var t := 0.0 if len2 < 0.00001 else clampf((center - a).dot(ab) / len2, 0.0, 1.0)
	var p := a + ab * t
	if p.distance_to(center) < current_radius() + r:
		return p
	return null
