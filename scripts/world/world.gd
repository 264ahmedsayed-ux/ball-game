class_name World
extends Node3D
## Tunnel walls, ring frames, the obstacle field and the finish gate.
## Level streaming: rows of obstacles and rings are spawned ahead of the camera and
## released behind it; all repeated visuals live in shared batches.

const GeneratorSelect := preload("res://scripts/generation/generator_select.gd")

var assets: GameAssets
var rng: RandomNumberGenerator
var generator_version := GeneratorSelect.DEFAULT

var walls: Node3D
var field: ObstacleField
var rings: RingField
var spawner: ObstacleSpawner
var env_art: EnvironmentArt
var deck: MeshInstance3D
var deck_light: MeshInstance3D   # lit film that makes shadows readable on the dark deck
var veils: MeshInstance3D

var next_obstacle_z := -30.0
var next_ring_z := 0.0
var finish_spawned := false
var endless := false   # set by main.gd: rows and rings stream forever, there is no finish gate
var use_rooms := false # set by main.gd (endless only): hand-built rooms per level instead of random rows
var rooms: RoomStreamer
var finish_gate: Node3D

static var _unit_box: BoxMesh


func setup(a: GameAssets, r: RandomNumberGenerator, version := GeneratorSelect.DEFAULT) -> void:
	assets = a
	rng = r
	generator_version = version
	_setup_walls()
	field = ObstacleField.new()
	add_child(field)
	field.setup(a)
	rings = RingField.new()
	add_child(rings)
	rings.setup(a, r)
	env_art = EnvironmentArt.new()
	add_child(env_art)
	env_art.setup(a, r)
	spawner = ObstacleSpawner.new(field, r)
	spawner.powerups = endless
	if use_rooms:
		rooms = RoomStreamer.new()
		rooms.setup(field, r.randi())


## Boxes share one unit mesh and are sized with node scale (walls, finish gate).
static func make_box(size: Vector3, pos: Vector3, mat: Material, parent: Node3D, cast := false) -> MeshInstance3D:
	if _unit_box == null:
		_unit_box = BoxMesh.new()
		_unit_box.size = Vector3.ONE
	var mi := MeshInstance3D.new()
	mi.mesh = _unit_box
	mi.scale = size
	mi.material_override = mat
	mi.position = pos
	if not cast:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


## The lane is bounded by a glass deck and curtains of light (no solid walls or ceiling), so the
## floating architecture stays visible all around. Balls still bounce at the same planes.
func _setup_walls() -> void:
	walls = Node3D.new()
	add_child(walls)
	var L := 160.0
	var W := Config.TUNNEL_W
	var H := Config.TUNNEL_H
	var pm := PlaneMesh.new()
	pm.size = Vector2(W + 0.4, L)
	deck = MeshInstance3D.new()
	deck.mesh = pm
	deck.material_override = assets.env_mats["deck"]
	deck.position = Vector3(0, -H / 2.0, 0)
	deck.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	(assets.env_mats["deck"] as ShaderMaterial).set_shader_parameter("half_width", W * 0.5)
	walls.add_child(deck)
	deck_light = MeshInstance3D.new()
	deck_light.mesh = pm
	deck_light.material_override = assets.env_mats["deck_light"]
	deck_light.position = Vector3(0, -H / 2.0 + 0.01, 0)
	deck_light.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	deck_light.visible = false
	walls.add_child(deck_light)
	veils = MeshInstance3D.new()
	veils.mesh = _build_veil_mesh(L, W, H)
	veils.material_override = assets.env_mats["veil"]
	veils.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	walls.add_child(veils)


## Two side curtains (UV.x = 0) and a ceiling curtain (UV.x = 1) as one mesh / one draw.
static func _build_veil_mesh(L: float, W: float, H: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var z0 := -L * 0.5
	var z1 := L * 0.5
	var quads := [
		[Vector3(-W * 0.5, -H * 0.5, z0), Vector3(-W * 0.5, H * 0.5, z0), Vector3(-W * 0.5, H * 0.5, z1), Vector3(-W * 0.5, -H * 0.5, z1), 0.0],
		[Vector3(W * 0.5, -H * 0.5, z0), Vector3(W * 0.5, H * 0.5, z0), Vector3(W * 0.5, H * 0.5, z1), Vector3(W * 0.5, -H * 0.5, z1), 0.0],
		[Vector3(-W * 0.5, H * 0.5, z0), Vector3(W * 0.5, H * 0.5, z0), Vector3(W * 0.5, H * 0.5, z1), Vector3(-W * 0.5, H * 0.5, z1), 1.0],
	]
	for q in quads:
		var uv := Vector2(q[4], 0.0)
		for i in [0, 1, 2, 0, 2, 3]:
			st.set_uv(uv)
			st.add_vertex(q[i])
	return st.commit()


## Shows the deck film only while the key light casts shadows.
func set_shadows(on: bool) -> void:
	deck_light.visible = on


func _exit_tree() -> void:
	if rooms != null:
		rooms.shutdown()


func update(cam_z: float, delta: float, t_total: float) -> void:
	walls.position.z = cam_z - 60.0
	env_art.update(cam_z, delta)

	var last_obstacle_z := -INF if endless else -(Config.LEVEL_LENGTH - Pacing.last_margin())
	if generator_version == GeneratorSelect.PHASE3:   # no other generator exists yet: no obstacle rows
		if rooms != null:
			rooms.update(cam_z)
		while next_obstacle_z > cam_z - Config.VIEW_DIST and next_obstacle_z > last_obstacle_z:
			if rooms == null or not rooms.covers(next_obstacle_z):   # a level without a room plan keeps the random rows
				spawner.spawn_row(next_obstacle_z)
			var gap := Pacing.gap(rng.randf_range(12.0, 18.0), next_obstacle_z)
			if endless:
				gap *= LevelModel.gap_scale(LevelModel.level_of(-next_obstacle_z))   # denser every level
			next_obstacle_z -= gap
	while next_ring_z > cam_z - Config.VIEW_DIST and (endless or next_ring_z >= -Config.LEVEL_LENGTH):
		rings.spawn(next_ring_z)
		next_ring_z -= Config.RING_STEP
	if not endless and not finish_spawned and cam_z - Config.VIEW_DIST < -Config.LEVEL_LENGTH:
		finish_spawned = true
		_spawn_finish(-Config.LEVEL_LENGTH)

	field.update(cam_z, t_total, delta)
	rings.cull(cam_z)
	if finish_gate != null and finish_gate.position.z > cam_z + 5.0:
		finish_gate.queue_free()
		finish_gate = null


## A thick golden gate marking the end of the level (spawns once, not batched).
func _spawn_finish(z: float) -> void:
	var W := Config.TUNNEL_W
	var H := Config.TUNNEL_H
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(1.0, 0.85, 0.3)
	m.emission_enabled = true
	m.emission = Color(1.0, 0.75, 0.2)
	m.emission_energy_multiplier = 2.0
	var r := Node3D.new()
	r.position = Vector3(0, 0, z)
	var t := 0.5
	make_box(Vector3(W, t, t), Vector3(0, -H / 2.0, 0), m, r)
	make_box(Vector3(W, t, t), Vector3(0, H / 2.0, 0), m, r)
	make_box(Vector3(t, H, t), Vector3(-W / 2.0, 0, 0), m, r)
	make_box(Vector3(t, H, t), Vector3(W / 2.0, 0, 0), m, r)
	add_child(r)
	finish_gate = r
