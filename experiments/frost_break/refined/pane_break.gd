extends Node3D
## EXPERIMENT (Step 6.3 refinement): pooled frost break, refined. Not used by the game.
## 18 meshes (9 impact zones x 2 variants), each also used mirrored: 36 looks for the same memory.
## Call warm_up() once while loading, so the first break does not wait for the pipeline to compile.

const Fracture := preload("res://experiments/frost_break/refined/fracture_mesh.gd")
const SHADER := preload("res://experiments/frost_break/refined/pane_break.gdshader")
const POOL := 16
const PANE := 1.9          # frost_pane size (obstacle_defs.gd half = 0.95)
const THICK := 0.12
const VARIANTS := 2
const BEHIND := 1.0        # released once the pane origin is this far behind the camera

var slots: Array = []      # {mi, mat, age, live, stats}
var meshes := {}           # Vector3i(zone x, zone y, variant) -> stats with mesh
var recycled := 0
var spawned := 0
var build_ms := 0.0
var _floor_local := -Config.TUNNEL_H / 2.0
var _next_variant := 0


## floor_local: floor height relative to the pane centre (panes of the centre row: -3).
func setup() -> void:
	var t0 := Time.get_ticks_usec()
	for zx in 3:
		for zy in 3:
			for v in VARIANTS:
				meshes[Vector3i(zx, zy, v)] = Fracture.build(PANE, PANE, THICK, zone_point(zx, zy), _floor_local, 100 + zx * 31 + zy * 7 + v * 101)
	build_ms = (Time.get_ticks_usec() - t0) / 1000.0
	for i in POOL:
		var mi := MeshInstance3D.new()
		var mat := ShaderMaterial.new()
		mat.shader = SHADER
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.custom_aabb = AABB(Vector3(-20, -10, -40), Vector3(40, 20, 50))
		mi.visible = false
		add_child(mi)
		slots.append({"mi": mi, "mat": mat, "age": 0.0, "live": false, "stats": {}})


static func zone_point(zx: int, zy: int) -> Vector2:
	return Vector2(zx - 1, zy - 1) * PANE * 0.31


static func zone_of(local: Vector2) -> Vector2i:
	var k := PANE * 0.31 * 0.5
	return Vector2i(0 if local.x < -k else (2 if local.x > k else 1), 0 if local.y < -k else (2 if local.y > k else 1))


## Draws one break mesh fully transparent in front of the camera for a few drawn frames (compiles the pipeline).
## Waits for the window to draw (up to max_wait_frames process frames, 30 s at 60 fps), then gives up quietly.
func warm_up(cam: Camera3D, frames := 4, max_wait_frames := 1800) -> void:
	var slot: Dictionary = slots[0]
	var mi: MeshInstance3D = slot.mi
	mi.mesh = meshes[Vector3i(1, 1, 0)].mesh
	mi.scale = Vector3.ONE
	mi.position = cam.global_position - cam.global_transform.basis.z * 6.0
	slot.mat.set_shader_parameter("age", 100.0)     # past its life: alpha 0
	slot.mat.set_shader_parameter("life", 1.9)
	mi.visible = true
	# count frames that were really drawn: a minimized or covered window draws nothing, and the
	# pipeline would then still be uncompiled at the first break
	var target := Engine.get_frames_drawn() + frames
	var waited := 0
	while Engine.get_frames_drawn() < target and waited < max_wait_frames:
		await get_tree().process_frame
		waited += 1
	if not slot.live:
		mi.visible = false


## centre = pane centre (world), hit = impact point (world). mirror: -1 = by turns, 0 / 1 = forced.
func spawn(centre: Vector3, hit: Vector3, tint: Color, mirror := -1) -> void:
	var flip := spawned % 4 >= 2 if mirror < 0 else mirror == 1
	var sx := -1.0 if flip else 1.0
	var z := zone_of(Vector2((hit.x - centre.x) * sx, hit.y - centre.y))     # in mesh space
	_next_variant = (_next_variant + 1) % VARIANTS
	var stats: Dictionary = meshes[Vector3i(z.x, z.y, _next_variant)]
	var slot: Dictionary = {}
	for s in slots:
		if not s.live:
			slot = s
			break
	if slot.is_empty():
		recycled += 1
		slot = slots[0]
		for s in slots:
			if s.age > slot.age:
				slot = s
	slot.live = true
	slot.age = 0.0
	slot.stats = stats
	spawned += 1
	var mi: MeshInstance3D = slot.mi
	mi.mesh = stats.mesh
	mi.scale = Vector3(sx, 1.0, 1.0)
	mi.position = centre
	mi.visible = true
	var mat: ShaderMaterial = slot.mat
	mat.set_shader_parameter("age", 0.0)
	mat.set_shader_parameter("life", stats.life)
	mat.set_shader_parameter("impact", zone_point(z.x, z.y))
	mat.set_shader_parameter("floor_local", -Config.TUNNEL_H / 2.0 - centre.y)
	mat.set_shader_parameter("tint", tint)


func step(delta: float, cam_z: float) -> void:
	for s in slots:
		if not s.live:
			continue
		s.age += delta
		if s.age >= s.stats.life or s.mi.position.z > cam_z + BEHIND:
			s.live = false
			s.mi.visible = false
		else:
			s.mat.set_shader_parameter("age", s.age)


func live_panes() -> int:
	return slots.filter(func(s): return s.live).size()


## Visible fragments now: large pieces (those that split are replaced by their children) and splinters.
func live_pieces() -> int:
	var n := 0
	for s in slots:
		if s.live:
			var st: Dictionary = s.stats
			n += int(st.large) if s.age < 0.3 else int(st.large) - int(st.split) + int(st.children)
			n += int(st.splinters)
	return n


func clear() -> void:
	for s in slots:
		s.live = false
		s.mi.visible = false
