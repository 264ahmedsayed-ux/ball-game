class_name EnvironmentArt
extends Node3D
## The Star-Lantern world around the flight lane. Everything is batched (MultiMesh) and streamed:
##   islands   floating rock islands with ruins
##   spires    tall lantern spires rising from the abyss
##   arches    broken stone arches that straddle the lane
##   hoops     huge thin circular gates (the lane is the axis)
##   hangs     hanging lanterns above the lane
##   orbs      suspended energy formations (helixes, halo rings) animated on the GPU
##   ribbons   glowing energy ribbons
## plus a cloud sea far below and three giant backdrop silhouettes that approach slowly.
## The level is split into four visual "chambers" (palette + composition) that blend smoothly.
## Placement is a pure function of (level seed, segment index): it never touches the gameplay RNG
## and never intrudes on the flight lane (see lane_clearance / the unit tests).

const SEG := 30.0
const ZONE_LEN := Config.LEVEL_LENGTH / 4.0
const BLEND := 30.0

## Zone palettes. top/horizon/nebula/lantern drive the sky, fog/ambient/light the lighting,
## body/lit/accent the architecture, deck the floor.
const ZONES := [
	{ # 0 - Ember Hall: a dusk-violet vault lit by amber lanterns (amber is the accent, not the atmosphere)
		"name": "Ember Hall",
		"top": Color(0.035, 0.03, 0.11), "horizon": Color(0.27, 0.13, 0.25), "nebula": Color(0.85, 0.34, 0.4), "lantern": Color(1.0, 0.62, 0.26),
		"fog": Color(0.075, 0.06, 0.15), "ambient": Color(0.17, 0.15, 0.28), "light": Color(1.0, 0.84, 0.72),
		"body": Color(0.065, 0.05, 0.12), "lit": Color(0.36, 0.30, 0.46), "accent": Color(1.0, 0.62, 0.24), "deck": Color(0.04, 0.03, 0.08),
		"cloud": Color(0.10, 0.07, 0.19), "cloud_glow": Color(0.72, 0.32, 0.45), "veil": Color(0.55, 0.42, 0.95),
		"w": {"island": 0.6, "spire": 1.0, "arch": 0.5, "hang": 8.0, "orb": 1.4, "ribbon": 1.2, "hoop": 0.0, "wave": 0.0, "tower": 0.0, "shaft": 0.0},
	},
	{ # 1 - Tide Gallery: teal and sea-blue, wide islands and arches, ribbons
		"name": "Tide Gallery",
		"top": Color(0.02, 0.05, 0.13), "horizon": Color(0.07, 0.24, 0.34), "nebula": Color(0.2, 0.75, 0.9), "lantern": Color(0.4, 1.0, 0.9),
		"fog": Color(0.06, 0.15, 0.24), "ambient": Color(0.12, 0.22, 0.34), "light": Color(0.7, 0.95, 1.0),
		"body": Color(0.04, 0.09, 0.15), "lit": Color(0.2, 0.46, 0.55), "accent": Color(0.3, 0.95, 0.85), "deck": Color(0.03, 0.06, 0.11),
		"cloud": Color(0.05, 0.16, 0.26), "cloud_glow": Color(0.3, 0.85, 0.9), "veil": Color(0.3, 0.95, 0.85),
		"w": {"island": 3.4, "spire": 0.1, "arch": 1.2, "hang": 0.6, "orb": 1.4, "ribbon": 3.2, "hoop": 0.3, "wave": 11.0, "tower": 0.0, "shaft": 0.0},
	},
	{ # 2 - Spindle Vault: deep indigo-blue with hot magenta spindles (tall spires, many gates)
		"name": "Spindle Vault",
		"top": Color(0.03, 0.03, 0.16), "horizon": Color(0.12, 0.15, 0.48), "nebula": Color(1.0, 0.35, 0.8), "lantern": Color(1.0, 0.45, 0.85),
		"fog": Color(0.05, 0.07, 0.25), "ambient": Color(0.14, 0.17, 0.38), "light": Color(0.85, 0.9, 1.0),
		"body": Color(0.045, 0.06, 0.19), "lit": Color(0.28, 0.36, 0.72), "accent": Color(1.0, 0.4, 0.85), "deck": Color(0.03, 0.035, 0.11),
		"cloud": Color(0.06, 0.09, 0.28), "cloud_glow": Color(0.9, 0.4, 0.9), "veil": Color(0.45, 0.58, 1.0),
		"w": {"island": 1.0, "spire": 3.2, "arch": 0.7, "hang": 3.0, "orb": 2.2, "ribbon": 1.6, "hoop": 1.6, "wave": 0.0, "tower": 0.0, "shaft": 0.0},
	},
	{ # 3 - Hollow Spire: pale gold and white-blue, giant broken arches, sparse and vast
		"name": "Hollow Spire",
		"top": Color(0.05, 0.07, 0.18), "horizon": Color(0.5, 0.4, 0.36), "nebula": Color(1.0, 0.86, 0.55), "lantern": Color(1.0, 0.9, 0.62),
		"fog": Color(0.28, 0.23, 0.26), "ambient": Color(0.3, 0.26, 0.36), "light": Color(1.0, 0.92, 0.78),
		"body": Color(0.11, 0.09, 0.17), "lit": Color(0.62, 0.52, 0.5), "accent": Color(1.0, 0.88, 0.58), "deck": Color(0.07, 0.06, 0.1),
		"cloud": Color(0.26, 0.2, 0.28), "cloud_glow": Color(1.0, 0.85, 0.6), "veil": Color(1.0, 0.88, 0.58),
		"w": {"island": 0.5, "spire": 0.6, "arch": 2.0, "hang": 0.3, "orb": 0.8, "ribbon": 0.3, "hoop": 0.6, "wave": 0.0, "tower": 2.6, "shaft": 3.5},
	},
]

## Endless mode (set by main.gd): the four chambers repeat forever and every level (4 chambers) rotates
## the hue of the whole palette (see LevelModel). Off = the original single 500 m campaign level.
static var endless := false

const CAPS := {"island": 28, "spire": 28, "arch": 16, "hoop": 8, "hang": 48, "orb": 640, "ribbon": 44, "wave": 80, "tower": 14}
## Items are never placed within this distance of the lane box (|x| <= 7, |y| <= 3).
const LANE_MARGIN := 2.0

var assets: GameAssets
var seed_value := 0
var env: Environment
var light: DirectionalLight3D
var batches := {}          # kind -> InstanceBatch
var segments: Array = []   # {z, items: [[kind, handle], ...]}
var next_seg_z := 0.0
var placed_total := 0
var clouds: MeshInstance3D
var backdrop := []         # {kind, h, base: Vector3, scale, basis}
var _palette := {}
var _pal_timer := 0.0
var current_zone := 0


func setup(a: GameAssets, rng: RandomNumberGenerator) -> void:
	assets = a
	seed_value = rng.randi()   # one draw; scenery never uses the gameplay stream again
	for kind in CAPS:
		var b := InstanceBatch.new()
		add_child(b)
		var mesh: Mesh = assets.env_meshes[kind]
		var mat: Material = assets.env_mats[kind]
		b.setup(mesh, mat, CAPS[kind], false, true, false)
		batches[kind] = b
	clouds = MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(320, 320)
	clouds.mesh = pm
	clouds.material_override = assets.env_mats["clouds"]
	clouds.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	clouds.position = Vector3(0, -17.0, 0)
	clouds.visible = Config.ENV_CLOUDS
	add_child(clouds)
	_make_backdrop()
	next_seg_z = 0.0
	_palette = palette_at(0.0)
	apply_palette(_palette)


func bind(e: Environment, l: DirectionalLight3D) -> void:
	env = e
	light = l
	apply_palette(_palette)


# ------------------------------------------------------------------ palettes

static func zone_index(z: float) -> int:
	if endless:
		return posmod(int(floorf(maxf(-z, 0.0) / ZONE_LEN)), ZONES.size())
	return clampi(int(floorf(-z / ZONE_LEN)), 0, ZONES.size() - 1)


## Blended palette at camera z (moving toward -z): the last BLEND metres of a chamber fade
## into the next one.
static func palette_at(z: float) -> Dictionary:
	var d := maxf(-z, 0.0)
	if endless:
		return _endless_palette_at(d)
	var i := clampi(int(floorf(d / ZONE_LEN)), 0, ZONES.size() - 1)
	var into := d - i * ZONE_LEN
	var w := 0.0
	if i < ZONES.size() - 1 and into > ZONE_LEN - BLEND:
		w = smoothstep(0.0, 1.0, (into - (ZONE_LEN - BLEND)) / BLEND)
	var a: Dictionary = ZONES[i]
	if w <= 0.0:
		return a
	var b: Dictionary = ZONES[i + 1]
	var out := {"name": a.name}
	for k in a:
		if k == "name" or k == "w":
			continue
		out[k] = (a[k] as Color).lerp(b[k], w)
	out["w"] = a.w
	return out


## Endless variant of palette_at: chamber k uses zone k % 4 on level k / 4 (hue-rotated per level),
## and the last BLEND metres of every chamber fade into the next one, across level boundaries too.
static func _endless_palette_at(d: float) -> Dictionary:
	var n := ZONES.size()
	var k := int(floorf(d / ZONE_LEN))
	var into := d - k * ZONE_LEN
	var a := LevelModel.shift_palette(ZONES[k % n], LevelModel.hue_shift(k / n))
	var w := 0.0
	if into > ZONE_LEN - BLEND:
		w = smoothstep(0.0, 1.0, (into - (ZONE_LEN - BLEND)) / BLEND)
	if w <= 0.0:
		return a
	var b := LevelModel.shift_palette(ZONES[(k + 1) % n], LevelModel.hue_shift((k + 1) / n))
	var out := {"name": a.name}
	for key in a:
		if key == "name" or key == "w":
			continue
		out[key] = (a[key] as Color).lerp(b[key], w)
	out["w"] = a.w
	return out


func apply_palette(p: Dictionary) -> void:
	if assets == null:
		return
	var m: Dictionary = assets.env_mats
	for k in ["island", "spire", "arch", "hoop", "hang", "tower"]:
		var mat: ShaderMaterial = m[k]
		mat.set_shader_parameter("body_color", p.body)
		mat.set_shader_parameter("lit_color", p.lit)
		mat.set_shader_parameter("accent", p.accent)
	var pylon: ShaderMaterial = m["pylon"]
	pylon.set_shader_parameter("body_color", p.body)
	pylon.set_shader_parameter("lit_color", p.lit)
	pylon.set_shader_parameter("accent", p.accent)
	(m["orb"] as ShaderMaterial).set_shader_parameter("accent", p.accent)
	(m["ribbon"] as ShaderMaterial).set_shader_parameter("accent", p.accent)
	(m["wave"] as ShaderMaterial).set_shader_parameter("accent", p.accent)
	var deck: ShaderMaterial = m["deck"]
	deck.set_shader_parameter("accent", p.accent)
	deck.set_shader_parameter("deck_color", p.deck)
	(m["deck_light"] as ShaderMaterial).set_shader_parameter("film_color", p.lit)
	(m["veil"] as ShaderMaterial).set_shader_parameter("accent", p.veil)
	var cl: ShaderMaterial = m["clouds"]
	cl.set_shader_parameter("cloud_color", p.cloud)
	cl.set_shader_parameter("glow_color", p.cloud_glow)
	var sky: ShaderMaterial = m["sky"]
	sky.set_shader_parameter("top_color", p.top)
	sky.set_shader_parameter("horizon_color", p.horizon)
	sky.set_shader_parameter("nebula_color", p.nebula)
	sky.set_shader_parameter("lantern_color", p.lantern)
	for rm in assets.env_reactive:
		rm.set_shader_parameter("env_top", p.top.lightened(0.15))
		rm.set_shader_parameter("env_horizon", p.horizon.lightened(0.1))
		rm.set_shader_parameter("env_ground", p.cloud)
		rm.set_shader_parameter("env_accent", p.accent)
	if env != null:
		env.fog_light_color = p.fog
		env.ambient_light_color = p.ambient
	if light != null:
		light.light_color = p.light


# ------------------------------------------------------------------ streaming

func update(cam_z: float, delta: float) -> void:
	current_zone = zone_index(cam_z)
	_pal_timer += delta
	if _pal_timer >= 0.05:
		_pal_timer = 0.0
		_palette = palette_at(cam_z)
		apply_palette(_palette)
	while next_seg_z > cam_z - Config.VIEW_DIST - 30.0 and (endless or next_seg_z > -Config.LEVEL_LENGTH - 120.0):
		_spawn_segment(next_seg_z)
		next_seg_z -= SEG
	while not segments.is_empty() and segments[0].z > cam_z + 34.0:
		_release_segment(segments.pop_front())
	clouds.position.z = cam_z
	_move_backdrop(cam_z)


func _release_segment(seg: Dictionary) -> void:
	for it in seg.items:
		batches[it[0]].release(it[1])


func _spawn_segment(z0: float) -> void:
	var idx := int(round(-z0 / SEG))
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector2i(seed_value, idx))
	var seg := {"z": z0, "items": []}
	var zone: Dictionary = ZONES[zone_index(z0 - SEG * 0.5)]
	var w: Dictionary = zone.w
	for kind in ["island", "spire", "arch", "hang", "orb", "ribbon", "hoop", "wave", "tower", "shaft"]:
		var n := _count(rng, float(w[kind]) * (SEG / 30.0))
		if kind == "hoop":
			n = 1 if rng.randf() < float(w[kind]) * 0.5 else 0
		for i in n:
			var spec := plan_item(kind, rng, z0 - rng.randf() * SEG)
			_instantiate(seg, kind, spec, rng)
	segments.append(seg)


static func _count(rng: RandomNumberGenerator, mean: float) -> int:
	var n := int(floorf(mean))
	if rng.randf() < mean - n:
		n += 1
	return n


## Pure placement: returns {pos, basis, scale, ...} for one item. Static and deterministic given the
## RNG, so tests can sample thousands of placements and check the lane stays clear.
static func plan_item(kind: String, rng: RandomNumberGenerator, z: float) -> Dictionary:
	var side := -1.0 if rng.randi() % 2 == 0 else 1.0
	var spec := {"kind": kind, "z": z, "side": side}
	match kind:
		"island":
			var s := rng.randf_range(3.5, 7.5)
			var sy := s * rng.randf_range(0.8, 1.2)
			var overhead := rng.randf() < 0.12
			var x: float
			var y: float
			if overhead:
				x = rng.randf_range(-24.0, 24.0)
				y = Config.TUNNEL_H * 0.5 + LANE_MARGIN + sy * 1.75 + rng.randf_range(4.0, 12.0)
			else:
				x = side * (s * 1.15 + Config.TUNNEL_W * 0.5 + LANE_MARGIN + 5.0 + rng.randf_range(0.0, 30.0))
				y = rng.randf_range(-14.0, 16.0)
			spec.pos = Vector3(x, y, z)
			spec.scale = Vector3(s, sy, s)
			spec.yaw = rng.randf() * TAU
			# conservative box: radius 1.1 s, from the apex (-1.75 sy) to the top of the ruins (+0.9 s)
			spec.box = AABB(Vector3(x - 1.15 * s, y - 1.75 * sy, z - 1.15 * s), Vector3(2.3 * s, 1.75 * sy + 0.9 * s, 2.3 * s))
		"spire":
			var h := rng.randf_range(26.0, 70.0)
			var x2 := side * (h * 0.14 + Config.TUNNEL_W * 0.5 + LANE_MARGIN + rng.randf_range(0.0, 36.0))
			var top := rng.randf_range(4.0, 30.0)
			spec.pos = Vector3(x2, top - h, z)
			spec.scale = Vector3(h, h, h)
			spec.yaw = rng.randf() * TAU
			spec.box = AABB(Vector3(x2 - 0.14 * h, top - h, z - 0.14 * h), Vector3(0.28 * h, 1.06 * h, 0.28 * h))
		"arch":
			var r := rng.randf_range(15.0, 34.0)
			var yaw := rng.randf_range(-0.3, 0.3)
			var cy := rng.randf_range(-5.5, -3.0)   # keeps the crown >= 4.5 m above the deck over the whole lane width
			spec.pos = Vector3(rng.randf_range(-3.0, 3.0), cy, z)
			spec.scale = Vector3.ONE * r
			spec.yaw = yaw
			spec.r = r
		"hoop":
			var r2 := rng.randf_range(24.0, 48.0)
			spec.pos = Vector3(0.0, rng.randf_range(-2.0, 2.0), z)
			spec.scale = Vector3.ONE * r2
			spec.tilt = Vector2(rng.randf_range(-0.18, 0.18), rng.randf_range(-0.18, 0.18))
			spec.r = r2
		"hang":
			var x3 := rng.randf_range(-15.0, 15.0)
			var sc := rng.randf_range(0.8, 1.7)
			var y3 := Config.TUNNEL_H * 0.5 + LANE_MARGIN + 0.7 * sc + rng.randf_range(0.3, 5.0)
			spec.pos = Vector3(x3, y3, z)
			spec.scale = Vector3.ONE * sc
			spec.box = AABB(Vector3(x3 - 0.4 * sc, y3 - 0.7 * sc, z - 0.4 * sc), Vector3(0.8 * sc, 5.9 * sc, 0.8 * sc))
		"orb":
			var helix := rng.randf() < 0.65
			var height := rng.randf_range(10.0, 26.0) if helix else 0.0
			var rmax := rng.randf_range(3.0, 7.0)
			var overhead2 := rng.randf() < 0.35
			var x4: float
			var yb: float
			if overhead2:
				x4 = rng.randf_range(-16.0, 16.0)
				yb = 3.0 + LANE_MARGIN + rmax * 0.3 + rng.randf_range(3.0, 10.0)
			else:
				x4 = side * (rmax + 9.0 + LANE_MARGIN + rng.randf_range(1.0, 24.0))
				yb = rng.randf_range(-16.0, 8.0)
			spec.pos = Vector3(x4, yb, z)
			spec.helix = helix
			spec.height = height
			spec.rmax = rmax
			spec.box = AABB(Vector3(x4 - rmax - 1.0, yb - 1.0, z - rmax - 1.0), Vector3(2.0 * rmax + 2.0, height + 2.0, 2.0 * rmax + 2.0))
		"ribbon":
			var len := rng.randf_range(5.0, 14.0)
			var overhead3 := rng.randf() < 0.4
			var x5: float
			var y5: float
			if overhead3:
				x5 = rng.randf_range(-18.0, 18.0)
				y5 = 3.0 + LANE_MARGIN + len * 0.2 + rng.randf_range(3.0, 12.0)
			else:
				x5 = side * (len + 9.0 + LANE_MARGIN + rng.randf_range(0.0, 20.0))
				y5 = rng.randf_range(-12.0, 14.0)
			spec.pos = Vector3(x5, y5, z)
			spec.scale = Vector3(len, 1.0, 1.0)
			spec.yaw = rng.randf_range(-0.6, 0.6) + (0.0 if rng.randf() < 0.5 else PI * 0.5)
			spec.box = AABB(Vector3(x5 - len - 0.5, y5 - 0.2 * len - 0.5, z - len - 0.5), Vector3(2.0 * len + 1.0, 0.25 * len + 1.0, 2.0 * len + 1.0))
		"wave":
			var wl := rng.randf_range(9.0, 22.0)        # half-length along x
			var wd := rng.randf_range(2.0, 4.5)         # depth (z scale)
			var wx := side * (wl * 0.5 + Config.TUNNEL_W * 0.5 + LANE_MARGIN + rng.randf_range(2.0, 22.0))
			var wy := rng.randf_range(-11.0, -6.0)
			spec.pos = Vector3(wx, wy, z)
			spec.scale = Vector3(wl, 1.0, wd)
			spec.yaw = rng.randf_range(-0.18, 0.18)
			spec.box = AABB(Vector3(wx - wl * 1.05, wy - 0.5, z - wd), Vector3(wl * 2.1, 1.5, wd * 2.0))
		"tower":
			var th := rng.randf_range(32.0, 64.0)
			var tx := side * (th * 0.12 + Config.TUNNEL_W * 0.5 + LANE_MARGIN + rng.randf_range(2.0, 26.0))
			var ttop := rng.randf_range(6.0, 26.0)
			spec.pos = Vector3(tx, ttop - th * 0.85, z)
			spec.scale = Vector3(th, th, th)
			spec.yaw = rng.randf() * TAU
			spec.box = AABB(Vector3(tx - 0.12 * th, ttop - th * 0.85, z - 0.12 * th), Vector3(0.24 * th, th * 1.0, 0.24 * th))
		"shaft":
			var sl := rng.randf_range(16.0, 34.0)       # half-length (vertical)
			var sx := side * (Config.TUNNEL_W * 0.5 + LANE_MARGIN + rng.randf_range(3.0, 30.0))
			var sy := rng.randf_range(-2.0, 12.0)
			spec.pos = Vector3(sx, sy, z)
			spec.scale = Vector3(sl, 2.5, 2.5)
			spec.tilt = rng.randf_range(-0.05, 0.05)
			spec.box = AABB(Vector3(sx - 2.0, sy - sl - 1.0, z - 2.0), Vector3(4.0, 2.0 * sl + 2.0, 4.0))
	return spec


## Distance from a conservative bounding box to the lane box (|x| <= W/2, |y| <= H/2); negative =
## the box intrudes into the lane. (z is ignored: the lane runs the whole length of the level.)
static func lane_clearance(b: AABB) -> float:
	var hw := Config.TUNNEL_W * 0.5
	var hh := Config.TUNNEL_H * 0.5
	var dx := maxf(maxf(b.position.x - hw, -hw - b.end.x), 0.0)
	var dy := maxf(maxf(b.position.y - hh, -hh - b.end.y), 0.0)
	if dx == 0.0 and dy == 0.0:
		return -1.0
	return Vector2(dx, dy).length()


## Closest approach of an arch (half ring in its own plane, rotated by yaw) to the lane box, sampled.
static func arch_clearance(spec: Dictionary) -> float:
	var r: float = spec.r
	var best := INF
	var basis := Basis(Vector3.UP, spec.yaw)
	for i in 41:
		var a := lerpf(-0.1, PI + 0.1, float(i) / 40.0)
		var p: Vector3 = spec.pos + basis * Vector3(cos(a) * r, sin(a) * r, 0.0)
		# only the part of the curve that is near the lane's z span matters; distance to the lane box
		var hw := Config.TUNNEL_W * 0.5
		var hh := Config.TUNNEL_H * 0.5
		var dx := maxf(absf(p.x) - hw, 0.0)
		var dy := maxf(absf(p.y) - hh, 0.0)
		best = minf(best, Vector2(dx, dy).length() - r * 0.05)
	return best


## Closest approach of a hoop (full circle, tilted) to the lane axis box.
static func hoop_clearance(spec: Dictionary) -> float:
	var r: float = spec.r
	var best := INF
	var basis := Basis.from_euler(Vector3(spec.tilt.x, spec.tilt.y, 0.0))
	for i in 96:
		var a := TAU * i / 96.0
		var p: Vector3 = spec.pos + basis * Vector3(cos(a) * r, sin(a) * r, 0.0)
		var hw := Config.TUNNEL_W * 0.5
		var hh := Config.TUNNEL_H * 0.5
		# the camera passes through z = hoop z, so only points within a few metres of that plane
		# can touch the lane; with the tilt the nearest points still stay far away.
		var dx := maxf(absf(p.x) - hw, 0.0)
		var dy := maxf(absf(p.y) - hh, 0.0)
		best = minf(best, Vector2(dx, dy).length() - r * 0.012)
	return best


func _instantiate(seg: Dictionary, kind: String, spec: Dictionary, rng: RandomNumberGenerator) -> void:
	var tone := rng.randf_range(0.8, 1.2)
	var seed_f := rng.randf()
	match kind:
		"island":
			_add(seg, kind, Transform3D(Basis(Vector3.UP, spec.yaw).scaled(spec.scale), spec.pos), Color(seed_f, tone, 0.35, 1.0))
		"spire":
			_add(seg, kind, Transform3D(Basis(Vector3.UP, spec.yaw).scaled(spec.scale), spec.pos), Color(seed_f, tone, 0.0, 1.0))
		"arch":
			_add(seg, kind, Transform3D(Basis(Vector3.UP, spec.yaw).scaled(spec.scale), spec.pos), Color(seed_f, tone, 0.0, 1.0))
		"hoop":
			var bs := Basis.from_euler(Vector3(spec.tilt.x, spec.tilt.y, 0.0)).scaled(spec.scale)
			_add(seg, kind, Transform3D(bs, spec.pos), Color(seed_f, 1.0, 0.0, 1.0))
		"hang":
			_add(seg, kind, Transform3D(Basis.IDENTITY.scaled(spec.scale), spec.pos), Color(seed_f, tone, 0.6, rng.randf()))
		"ribbon":
			var rb := Basis(Vector3.UP, spec.yaw).scaled(spec.scale)
			_add(seg, kind, Transform3D(rb, spec.pos), Color(seed_f, 1.0, 0.0, 0.0))
		"orb":
			_add_formation(seg, spec, rng)
		"wave":
			_add(seg, kind, Transform3D(Basis(Vector3.UP, spec.yaw).scaled(spec.scale), spec.pos), Color(seed_f, 1.0, 0.0, 0.0))
		"tower":
			_add(seg, kind, Transform3D(Basis(Vector3.UP, spec.yaw).scaled(spec.scale), spec.pos), Color(seed_f, tone, 0.0, 1.0))
		"shaft":
			var sb := Basis(Vector3.BACK, PI * 0.5 + spec.tilt) * Basis.from_scale(spec.scale)
			_add(seg, "ribbon", Transform3D(sb, spec.pos), Color(seed_f, 1.0, 0.0, 0.0))


func _add(seg: Dictionary, kind: String, t: Transform3D, custom: Color) -> bool:
	var b: InstanceBatch = batches[kind]
	var h := b.alloc()
	if h < 0:
		return false
	b.set_xform(h, t)
	b.set_custom(h, custom)
	seg.items.append([kind, h])
	placed_total += 1
	return true


## A suspended formation of orbs: a spindle-shaped helix or a halo ring.
func _add_formation(seg: Dictionary, spec: Dictionary, rng: RandomNumberGenerator) -> void:
	var n := 26 if spec.helix else 18
	var speed := rng.randf_range(0.25, 0.55) * (1.0 if rng.randf() < 0.5 else -1.0)
	for i in n:
		var u := float(i) / float(n - 1)
		var pos: Vector3 = spec.pos
		var radius: float
		var phase: float
		if spec.helix:
			pos.y += u * spec.height
			radius = spec.rmax * sin(PI * u) * 0.9 + 0.3
			phase = i * 0.62
		else:
			radius = spec.rmax
			phase = TAU * u
		var size := rng.randf_range(0.6, 1.25) * (1.7 if i == n / 2 and spec.helix else 1.0)
		if not _add(seg, "orb", Transform3D(Basis.IDENTITY, pos), Color(phase, radius, speed, size)):
			return


# ------------------------------------------------------------------ backdrop

## Three giant silhouettes that follow the camera at a fixed far offset (slowly approaching), so the
## vanishing point is never empty: a colossal spire, a broken arch and a vast hoop.
func _make_backdrop() -> void:
	var defs := [
		["spire", Vector3(-46.0, -70.0, -150.0), Vector3(190, 190, 190), 0.0],
		["arch", Vector3(30.0, -34.0, -170.0), Vector3(85, 85, 85), 0.35],
		["hoop", Vector3(8.0, 4.0, -185.0), Vector3(95, 95, 95), 0.0],
	]
	for d in defs:
		var b: InstanceBatch = batches[d[0]]
		var h := b.alloc()
		if h >= 0:
			b.set_custom(h, Color(0.37, 0.9, 0.0, 1.0))
			backdrop.append({"kind": d[0], "h": h, "base": d[1], "scale": d[2], "yaw": d[3]})


func _move_backdrop(cam_z: float) -> void:
	for d in backdrop:
		var b: InstanceBatch = batches[d.kind]
		var pos: Vector3 = d.base
		pos.z += cam_z * 0.955
		b.set_xform(d.h, Transform3D(Basis(Vector3.UP, d.yaw).scaled(d.scale), pos))
