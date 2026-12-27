class_name GameAssets
extends RefCounted
## Shared meshes and materials, built once. Prism Drift palette: a dark indigo
## star-lantern interior lit by warm ember light. Colour carries meaning:
##   amber / obsidian = must break      crimson + pulsing = danger
##   violet / pink    = optional reward  teal               = ammo pod

const SOLID_SHADER: Shader = preload("res://shaders/prism_solid.gdshader")
const OBSIDIAN_SHADER: Shader = preload("res://shaders/obsidian.gdshader")
const BRASS_SHADER: Shader = preload("res://shaders/brass.gdshader")
const FROST_SHADER: Shader = preload("res://shaders/frost.gdshader")
const RESIN_SHADER: Shader = preload("res://shaders/resin.gdshader")
const SPARK_CORE_SHADER: Shader = preload("res://shaders/spark_core.gdshader")
const FRAG_HOT_SHADER: Shader = preload("res://shaders/frag_hot.gdshader")
const FX_ADD_SHADER: Shader = preload("res://shaders/fx_add.gdshader")
const EMBER_MINE_SHADER: Shader = preload("res://shaders/ember_mine.gdshader")
const FX_MIX_SHADER: Shader = preload("res://shaders/fx_mix.gdshader")
const KINETIC_SHADER: Shader = preload("res://shaders/kinetic.gdshader")
const LOOP_TUBE_SHADER: Shader = preload("res://shaders/loop_tube.gdshader")
const SHADOW_CASTER_SHADER: Shader = preload("res://shaders/shadow_caster.gdshader")

# Warning strip tuning (checked by tests)
const WARN_ALPHA := 0.42
const WARN_EMIT_BASE := 0.1
const WARN_EMIT_PULSE := 0.55
const WARN_FADE_NEAR := 2.5   # m: invisible closer than this
const WARN_FADE_FAR := 11.0   # m: fully visible beyond this

const ENV_SHADERS := {
	"object": preload("res://shaders/env_object.gdshader"),
	"orb": preload("res://shaders/env_orb.gdshader"),
	"ribbon": preload("res://shaders/env_ribbon.gdshader"),
	"wave": preload("res://shaders/env_wave.gdshader"),
	"deck": preload("res://shaders/env_deck.gdshader"),
	"deck_light": preload("res://shaders/env_deck_light.gdshader"),
	"veil": preload("res://shaders/env_veil.gdshader"),
	"clouds": preload("res://shaders/env_clouds.gdshader"),
	"sky": preload("res://shaders/env_sky.gdshader"),
}

# Star-Lantern scenery: kind -> Mesh / ShaderMaterial (see EnvironmentArt)
var env_meshes := {}
var env_mats := {}
var env_reactive: Array[ShaderMaterial] = []   # materials that mirror the current chamber palette (fake reflections)

# Environment
var wall_mat: StandardMaterial3D
var floor_mat: StandardMaterial3D
var block_mat: StandardMaterial3D

# Projectile ("ember spark")
var ball_mesh: SphereMesh
var ball_mat: ShaderMaterial          # glowing energy core (spark_core.gdshader)
var fx_quad: QuadMesh                 # unit quad shared by all billboard effects
var fx_add_mat: ShaderMaterial        # additive: glows, sparks, comet trails, shock rings
var fx_mix_mat: ShaderMaterial        # alpha: mist / dust puffs

# Obstacle visuals: mesh kind -> Mesh, visual key -> ShaderMaterial
var meshes := {}
var solid_mats := {}
var shadow_caster_mat: ShaderMaterial   # shadow pass of see-through obstacles
var glass_tints: Array[Color] = []   # frost pane tint variants (per-instance colour)

# Rings
var ring_mesh: ArrayMesh
var ring_mat: ShaderMaterial

# Pods and fragments
var crystal_mat: StandardMaterial3D   # pod material (also its fragments)
var glass_mats: Array = []            # frost fragment materials, one per tint
var frag_styles := {}                 # style key -> {mat, mesh, ref, smin, smax, lmin, lmax, speed}


func build() -> void:
	_build_environment_mats()
	_build_env_art()
	_build_projectile()
	_build_meshes()
	_build_solids()
	_build_fragment_styles()


func _build_environment_mats() -> void:
	wall_mat = StandardMaterial3D.new()
	wall_mat.albedo_color = Color(0.17, 0.14, 0.32)
	wall_mat.roughness = 0.85
	floor_mat = StandardMaterial3D.new()
	floor_mat.albedo_color = Color(0.12, 0.10, 0.26)
	floor_mat.roughness = 0.35
	floor_mat.metallic = 0.3
	block_mat = StandardMaterial3D.new()
	block_mat.albedo_color = Color(0.26, 0.21, 0.44)
	block_mat.roughness = 0.9


func _build_env_art() -> void:
	env_meshes = {
		"island": EnvMeshes.island(7), "spire": EnvMeshes.spire(), "arch": EnvMeshes.arch(),
		"hoop": EnvMeshes.hoop(), "hang": EnvMeshes.hang_lantern(), "orb": EnvMeshes.orb(),
		"ribbon": EnvMeshes.ribbon(), "pylon": EnvMeshes.pylon(),
		"wave": EnvMeshes.wave(), "tower": EnvMeshes.ring_tower(),
	}
	for k in ["island", "spire", "arch", "hoop", "hang", "pylon", "tower"]:
		env_mats[k] = _material(ENV_SHADERS["object"])
	(env_mats["hang"] as ShaderMaterial).set_shader_parameter("hang_top", 5.0)
	for k in ["orb", "ribbon", "wave", "deck", "deck_light", "veil", "clouds", "sky"]:
		env_mats[k] = _material(ENV_SHADERS[k])


func _build_projectile() -> void:
	ball_mesh = SphereMesh.new()
	ball_mesh.radius = Config.BALL_R
	ball_mesh.height = Config.BALL_R * 2.0
	ball_mesh.radial_segments = 16
	ball_mesh.rings = 8
	ball_mat = _material(SPARK_CORE_SHADER)
	fx_quad = QuadMesh.new()
	fx_quad.size = Vector2.ONE
	fx_add_mat = _material(FX_ADD_SHADER)
	fx_mix_mat = _material(FX_MIX_SHADER)


func _build_meshes() -> void:
	var box := BoxMesh.new()
	box.size = Vector3.ONE
	meshes[&"box"] = box
	var sphere := SphereMesh.new()
	sphere.radius = 0.5
	sphere.height = 1.0
	sphere.radial_segments = 20
	sphere.rings = 10
	meshes[&"sphere"] = sphere
	meshes[&"pod"] = _build_pod_mesh()
	meshes[&"mine"] = EnvMeshes.mine()
	meshes[&"gem"] = KineticMeshes.gem()
	meshes[&"well"] = KineticMeshes.well()
	meshes[&"bell"] = KineticMeshes.bell()
	meshes[&"crusher"] = KineticMeshes.crusher()
	meshes[&"hive"] = KineticMeshes.hive()
	meshes[&"loop_core"] = KineticMeshes.loop_core()
	ring_mesh = _build_ring_mesh()


## Four beams forming one ring frame (a single mesh, so a ring is one instance).
func _build_ring_mesh() -> ArrayMesh:
	var box: BoxMesh = meshes[&"box"]
	var W := Config.TUNNEL_W
	var H := Config.TUNNEL_H
	var t := 0.15
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var beams := [
		[Vector3(W, t, t), Vector3(0, -H / 2.0, 0)],
		[Vector3(W, t, t), Vector3(0, H / 2.0, 0)],
		[Vector3(t, H, t), Vector3(-W / 2.0, 0, 0)],
		[Vector3(t, H, t), Vector3(W / 2.0, 0, 0)],
	]
	for b in beams:
		st.append_from(box, 0, Transform3D(Basis.from_scale(b[0]), b[1]))
	return st.commit()


## A seed pod: a plump bulb with four leaning petals, merged into one mesh.
func _build_pod_mesh() -> ArrayMesh:
	var part := SphereMesh.new()
	part.radius = 0.5
	part.height = 1.0
	part.radial_segments = 10
	part.rings = 5
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.append_from(part, 0, Transform3D(Basis.from_scale(Vector3(0.55, 0.75, 0.55)), Vector3(0, -0.05, 0)))
	for k in 4:
		var a := k * PI / 2.0 + PI / 4.0
		var basis := Basis(Vector3.UP, -a) * Basis(Vector3.BACK, -0.55) * Basis.from_scale(Vector3(0.13, 0.52, 0.07))
		st.append_from(part, 0, Transform3D(basis, Vector3(cos(a) * 0.17, 0.42, sin(a) * 0.17)))
	return st.commit()


func _material(sh: Shader) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = sh
	return m


func _solid(p: Dictionary) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = SOLID_SHADER
	for k in p:
		m.set_shader_parameter(k, p[k])
	return m


func _kinetic(base: Color, accent: Color, glow: Color, energy: float, sheen: float, rim: float, rim_col: Color) -> ShaderMaterial:
	var m := _material(KINETIC_SHADER)
	m.set_shader_parameter("base_color", base)
	m.set_shader_parameter("accent_color", accent)
	m.set_shader_parameter("glow_color", glow)
	m.set_shader_parameter("glow_energy", energy)
	m.set_shader_parameter("sheen", sheen)
	m.set_shader_parameter("rim", rim)
	m.set_shader_parameter("rim_color", rim_col)
	return m


## Physics obstacles keep the colour language: amber = must break, crimson = danger, violet = optional reward.
func _build_kinetic_solids() -> void:
	solid_mats[&"mirror"] = _kinetic(Color(0.62, 0.72, 0.85), Color(0.95, 0.72, 0.3), Color(1.0, 0.62, 0.15), 1.7, 1.3, 0.6, Color(0.8, 0.95, 1.0))
	solid_mats[&"hive"] = _kinetic(Color(0.4, 0.2, 0.05), Color(0.95, 0.6, 0.16), Color(1.0, 0.5, 0.08), 1.8, 0.45, 0.4, Color(1.0, 0.7, 0.3))
	solid_mats[&"well"] = _kinetic(Color(0.01, 0.005, 0.03), Color(0.4, 0.22, 0.8), Color(0.75, 0.42, 1.0), 1.9, 0.12, 1.3, Color(0.7, 0.4, 1.0))
	solid_mats[&"bell"] = _kinetic(Color(0.55, 0.3, 0.12), Color(0.95, 0.66, 0.25), Color(1.0, 0.14, 0.08), 1.8, 0.7, 0.4, Color(1.0, 0.6, 0.3))
	solid_mats[&"bell"].set_shader_parameter("sky_color", Color(1.0, 0.72, 0.4))
	solid_mats[&"crusher"] = _kinetic(Color(0.07, 0.07, 0.09), Color(0.3, 0.31, 0.35), Color(1.0, 0.2, 0.06), 2.2, 0.4, 0.3, Color(0.8, 0.75, 0.9))
	solid_mats[&"crusher"].set_shader_parameter("sky_color", Color(0.45, 0.47, 0.55))
	solid_mats[&"loop"] = _kinetic(Color(0.12, 0.16, 0.24), Color(0.6, 0.72, 0.85), Color(0.25, 0.78, 1.0), 2.1, 0.7, 0.5, Color(0.4, 0.8, 1.0))


func _build_solids() -> void:
	_build_kinetic_solids()
	glass_tints = [Color(0.45, 0.85, 1.0), Color(0.5, 1.0, 0.8), Color(0.72, 0.62, 1.0)]
	shadow_caster_mat = _material(SHADOW_CASTER_SHADER)
	# frost: pale glass, tint per instance
	solid_mats[&"frost"] = _material(FROST_SHADER)
	solid_mats[&"gate"] = _solid({"base_color": Color(0.35, 0.9, 1.0), "base_alpha": 0.55,
		"emit_color": Color(0.2, 0.8, 1.0), "emit_base": 0.7, "rim": 0.9, "roughness_v": 0.05})
	solid_mats[&"resin"] = _material(RESIN_SHADER)
	solid_mats[&"obsidian"] = _material(OBSIDIAN_SHADER)
	solid_mats[&"prism"] = _solid({"base_color": Color(0.7, 0.5, 1.0), "base_alpha": 0.85,
		"emit_color": Color(0.7, 0.45, 1.0), "emit_base": 1.2, "rim": 1.0, "roughness_v": 0.1})
	solid_mats[&"bloom"] = _solid({"base_color": Color(1.0, 0.45, 0.75), "base_alpha": 0.85,
		"emit_color": Color(1.0, 0.35, 0.7), "emit_base": 0.8, "emit_pulse": 0.9, "rim": 0.9, "roughness_v": 0.15})
	solid_mats[&"rush"] = _solid({"base_color": Color(1.0, 0.72, 0.12), "base_alpha": 0.9,
		"emit_color": Color(1.0, 0.6, 0.05), "emit_base": 1.3, "emit_pulse": 1.0, "rim": 1.0, "roughness_v": 0.1})
	solid_mats[&"slow"] = _solid({"base_color": Color(0.35, 0.65, 1.0), "base_alpha": 0.9,
		"emit_color": Color(0.2, 0.5, 1.0), "emit_base": 1.3, "emit_pulse": 1.0, "rim": 1.0, "roughness_v": 0.1})
	solid_mats[&"ember"] = _material(EMBER_MINE_SHADER)
	solid_mats[&"brass"] = _material(BRASS_SHADER)
	solid_mats[&"rope"] = _solid({"base_color": Color(0.5, 0.4, 0.22), "roughness_v": 0.7})
	# Floor warning strip: hatched, dimmer, and fades out when it gets close to the camera
	# (it used to be a full-width bright red band filling the bottom of the screen).
	solid_mats[&"warn"] = _solid({"base_color": Color(0.3, 0.02, 0.0), "base_alpha": WARN_ALPHA,
		"emit_color": Color(1.0, 0.1, 0.04), "emit_base": WARN_EMIT_BASE, "emit_pulse": WARN_EMIT_PULSE,
		"near_fade_start": WARN_FADE_NEAR, "near_fade_end": WARN_FADE_FAR, "stripes": 1.0})
	ring_mat = _solid({"base_color": Color.WHITE, "use_tint": 1.0, "tint_emission": 1.5, "roughness_v": 0.6})

	crystal_mat = _emissive(Color(0.4, 1.0, 0.85), Color(0.2, 1.0, 0.7), 1.1)
	crystal_mat.metallic = 0.3
	crystal_mat.roughness = 0.05


func _emissive(albedo: Color, emission: Color, energy: float, alpha := false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = albedo
	if alpha:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.emission_enabled = true
	m.emission = emission
	m.emission_energy_multiplier = energy
	return m


func _build_fragment_styles() -> void:
	var shard := PrismMesh.new()      # thin triangular sliver
	shard.size = Vector3(0.4, 0.4, 0.03)
	var chunk := BoxMesh.new()        # solid lump
	chunk.size = Vector3(0.26, 0.26, 0.26)
	var spark := PrismMesh.new()      # small bright fleck
	spark.size = Vector3(0.1, 0.22, 0.08)
	var crystal_shard := PrismMesh.new()
	crystal_shard.size = Vector3(0.16, 0.34, 0.12)

	# Frost: the original fine glass shards, one batch per tint. smin/smax are fractions
	# of a grid cell; ref is the mesh's nominal size; speed scales the burst.
	for i in glass_tints.size():
		var c := glass_tints[i]
		var m := _material(FRAG_HOT_SHADER)
		m.set_shader_parameter("base_color", Color(c.r * 0.5 + 0.4, c.g * 0.5 + 0.45, c.b * 0.5 + 0.5, 0.64))
		m.set_shader_parameter("hot_energy", 0.0)
		m.set_shader_parameter("rough", 0.03)
		m.set_shader_parameter("metal", 0.0)
		m.set_shader_parameter("refl", 1.1)
		m.set_shader_parameter("facets", 1.0)
		m.set_shader_parameter("rim_tint", Color(c.r * 0.6 + 0.4, c.g * 0.6 + 0.4, 1.0))
		m.set_shader_parameter("inner_glow", 0.9)
		m.set_shader_parameter("inner_color", c)
		m.set_shader_parameter("sparkle", 2.4)
		env_reactive.append(m)
		glass_mats.append(m)
		var ice := {"grav": 0.9, "bounce": 0.3, "fric": 3.0, "glint": Color(0.8, 0.96, 1.0, 1.0), "mark": Color(0.45, 0.8, 1.0, 0.5)}
		frag_styles["frost%d" % i] = _style(m, FragMeshes.shard(21 + i, Vector3(0.1, 0.4, 0.05), 4, 0.3), 0.4, 0.78, 1.6, 2.6, 4.2, 1.0, ice)
		frag_styles["frost%d_b" % i] = _style(m, FragMeshes.shard(31 + i, Vector3(0.26, 0.3, 0.12), 6, 0.2), 0.4, 0.62, 1.3, 2.6, 4.2, 1.0, ice)
		frag_styles["frost%d_c" % i] = _style(m, FragMeshes.shard(41 + i, Vector3(0.3, 0.06, 0.24), 3, 0.2), 0.4, 0.7, 1.5, 2.6, 4.2, 1.0, ice)
		frag_styles["frost%d" % i]["variants"] = ["frost%d" % i, "frost%d" % i, "frost%d_b" % i, "frost%d_c" % i]
	# Resin: molten honey blobs. Heavy, sticky (no bounce, high friction), glowing while hot.
	var resin := _material(FRAG_HOT_SHADER)
	resin.set_shader_parameter("base_color", Color(0.95, 0.66, 0.16, 0.86))
	resin.set_shader_parameter("hot_color", Color(1.0, 0.62, 0.12))
	resin.set_shader_parameter("hot_energy", 1.1)
	resin.set_shader_parameter("core_glow", 0.35)
	resin.set_shader_parameter("rough", 0.06)
	resin.set_shader_parameter("metal", 0.0)
	resin.set_shader_parameter("refl", 0.9)
	resin.set_shader_parameter("inner_glow", 1.0)
	resin.set_shader_parameter("inner_color", Color(1.0, 0.72, 0.2))
	env_reactive.append(resin)
	var resin_phys := {"grav": 0.55, "bounce": 0.02, "fric": 14.0, "hot": true, "squash": true}
	var resin_meshes := {
		"resin": FragMeshes.blob(1, Vector3(0.13, 0.12, 0.13), 0.2),                 # round lump
		"resin_b": FragMeshes.blob(2, Vector3(0.17, 0.08, 0.15), 0.25),              # flat splat
		"resin_c": FragMeshes.blob(3, Vector3(0.09, 0.18, 0.09), 0.12, 0.8),         # teardrop
	}
	for k in resin_meshes:
		frag_styles[k] = _style(resin, resin_meshes[k], 0.26, 0.5, 0.95, 2.6, 4.2, 0.6, resin_phys)
	frag_styles["resin"]["variants"] = ["resin", "resin", "resin_b", "resin_c"]
	# Obsidian: heavy dark glass chunks that start red-hot and cool.
	var obs_frag := _material(FRAG_HOT_SHADER)
	obs_frag.set_shader_parameter("base_color", Color(0.04, 0.03, 0.09, 1.0))
	obs_frag.set_shader_parameter("refl", 1.0)
	obs_frag.set_shader_parameter("facets", 1.0)
	obs_frag.set_shader_parameter("rim_tint", Color(0.55, 0.4, 1.0))
	env_reactive.append(obs_frag)
	obs_frag.set_shader_parameter("hot_color", Color(1.0, 0.4, 0.06))
	obs_frag.set_shader_parameter("hot_energy", 2.6)
	obs_frag.set_shader_parameter("core_glow", 0.1)
	obs_frag.set_shader_parameter("rough", 0.08)
	obs_frag.set_shader_parameter("metal", 0.35)
	var obs_phys := {"grav": 1.25, "bounce": 0.22, "fric": 6.0, "hot": true}
	var obs_meshes := {
		"obsidian": FragMeshes.shard(11, Vector3(0.26, 0.3, 0.2), 5),               # wedge
		"obsidian_b": FragMeshes.shard(12, Vector3(0.12, 0.42, 0.12), 4, 0.4),      # splinter
		"obsidian_c": FragMeshes.shard(13, Vector3(0.36, 0.1, 0.28), 6, 0.1),       # flat plate
	}
	for k in obs_meshes:
		frag_styles[k] = _style(obs_frag, obs_meshes[k], 0.26, 0.45, 0.8, 2.8, 4.4, 0.8, obs_phys)
	frag_styles["obsidian"]["variants"] = ["obsidian", "obsidian", "obsidian_b", "obsidian_c"]
	# Brass: bright mirror-polished gold with brushed bands; fresh breaks glow at the edges; plates, strips and bolts.
	var brass := _material(FRAG_HOT_SHADER)
	brass.set_shader_parameter("base_color", Color(1.0, 0.82, 0.34, 1.0))
	brass.set_shader_parameter("hot_color", Color(1.0, 0.55, 0.12))
	brass.set_shader_parameter("hot_energy", 0.6)
	brass.set_shader_parameter("core_glow", 0.05)
	brass.set_shader_parameter("rough", 0.22)
	brass.set_shader_parameter("metal", 0.95)
	brass.set_shader_parameter("refl", 1.1)
	brass.set_shader_parameter("brushed", 1.0)
	env_reactive.append(brass)
	var brass_phys := {"grav": 1.1, "bounce": 0.55, "fric": 3.5, "hot": true, "glint": Color(1.0, 0.88, 0.45, 1.0), "mark": Color(1.0, 0.68, 0.25, 0.55)}
	var brass_meshes := {
		"brass": FragMeshes.plate(51, Vector3(0.3, 0.04, 0.22)),                   # plate
		"brass_b": FragMeshes.plate(52, Vector3(0.44, 0.035, 0.07), 0.015, 0.2),   # strip
		"brass_c": FragMeshes.bolt(),                                              # hex bolt
	}
	for k in brass_meshes:
		frag_styles[k] = _style(brass, brass_meshes[k], 0.26, 0.5, 1.0, 3.0, 4.6, 0.9, brass_phys)
	frag_styles["brass"]["variants"] = ["brass", "brass", "brass_b", "brass_c"]
	var ember := _emissive(Color(1.0, 0.3, 0.05), Color(1.0, 0.3, 0.05), 2.5)
	frag_styles["ember"] = _style(ember, spark, 0.22, 0.8, 1.6, 0.9, 1.6, 1.7)
	var prism := _emissive(Color(0.7, 0.5, 1.0, 0.85), Color(0.7, 0.45, 1.0), 1.4, true)
	frag_styles["prism"] = _style(prism, shard, 0.4, 0.5, 1.0, 1.8, 3.0, 1.2)
	var bloom := _emissive(Color(1.0, 0.45, 0.75, 0.85), Color(1.0, 0.35, 0.7), 1.6, true)
	frag_styles["bloom"] = _style(bloom, spark, 0.22, 0.9, 1.7, 1.2, 2.2, 1.4)
	var rush_f := _emissive(Color(1.0, 0.72, 0.12, 0.9), Color(1.0, 0.6, 0.05), 1.8, true)
	frag_styles["rush"] = _style(rush_f, spark, 0.22, 0.9, 1.7, 1.2, 2.2, 1.4)
	var slow_f := _emissive(Color(0.35, 0.65, 1.0, 0.9), Color(0.2, 0.5, 1.0), 1.8, true)
	frag_styles["slow"] = _style(slow_f, spark, 0.22, 0.9, 1.7, 1.2, 2.2, 1.4)
	frag_styles["pod"] = _style(crystal_mat, crystal_shard, 0.34, 1.0, 1.0, 2.0, 3.2, 1.0)


## extra: grav (x Config.GRAVITY), bounce (floor restitution), fric (sliding friction 1/s),
## hot (per-instance heat glow, see frag_hot.gdshader).
func _style(mat: Material, mesh: Mesh, ref: float, smin: float, smax: float, lmin: float, lmax: float, speed: float, extra := {}) -> Dictionary:
	var d := {"mat": mat, "mesh": mesh, "ref": ref, "smin": smin, "smax": smax,
		"lmin": lmin, "lmax": lmax, "speed": speed, "grav": 1.0, "bounce": 0.35, "fric": 5.0, "hot": false}
	for k in extra:
		d[k] = extra[k]
	return d
