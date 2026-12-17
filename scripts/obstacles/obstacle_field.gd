class_name ObstacleField
extends Node3D
## Owns every live obstacle: spawning into shared batches, animation, z-sorted range
## queries for collisions, and cleanup. Rendering is one MultiMesh batch per visual key
## (one draw call each), so gameplay objects never own scene nodes.

const BATCH_CAP := 160
const SMALL_CAP := 24

var assets: GameAssets
var obstacles: Array[Obstacle] = []   # sorted by z, descending (nearest the camera first)
var spawned_total := 0
var dropped_total := 0                # spawns skipped because a batch was full
var _batches := {}                    # visual key -> InstanceBatch
var _query: Array[Obstacle] = []
var _hit_buf: Array[Obstacle] = []
var _time := 0.0


func setup(a: GameAssets) -> void:
	assets = a


func batch_count() -> int:
	return _batches.size()


func _batch(key: StringName, mesh: Mesh, mat: Material, cap: int) -> InstanceBatch:
	if _batches.has(key):
		return _batches[key]
	var b := InstanceBatch.new()
	add_child(b)
	b.setup(mesh, mat, cap, true, true, false)
	_batches[key] = b
	return b


func _main_batch(d: ObstacleDef) -> InstanceBatch:
	var mat: Material = assets.crystal_mat if d.visual == &"pod" else assets.solid_mats[d.visual]
	return _batch(d.visual, assets.meshes[d.mesh_kind], mat, BATCH_CAP)


## Creates an obstacle. Returns null if its batch is full (counted in dropped_total).
func spawn(def_id: StringName, x: float, y: float, z: float, phase := 0.0, tint := 0, category := -1) -> Obstacle:
	var d := ObstacleDefs.get_def(def_id)
	var mb := _main_batch(d)
	var o := Obstacle.new(d, x, y, z, phase, tint, category)
	o.h_main = mb.alloc()
	if o.h_main < 0:
		dropped_total += 1
		return null
	if d.warn:
		var wb := _batch(&"warn", assets.meshes[&"box"], assets.solid_mats[&"warn"], SMALL_CAP)
		o.h_warn = wb.alloc()
	if d.motion == ObstacleDef.Motion.SWING:
		var rb := _batch(&"rope", assets.meshes[&"box"], assets.solid_mats[&"rope"], SMALL_CAP)
		o.h_rope = rb.alloc()
	_insert_sorted(o)
	o.update(_time, 0.0, z + 30.0)
	_write(o)
	spawned_total += 1
	return o


func _insert_sorted(o: Obstacle) -> void:
	var lo := 0
	var hi := obstacles.size()
	while lo < hi:
		var mid := (lo + hi) >> 1
		if obstacles[mid].z >= o.z:
			lo = mid + 1
		else:
			hi = mid
	obstacles.insert(lo, o)


func remove(o: Obstacle) -> void:
	var i := obstacles.find(o)
	if i < 0:
		return
	obstacles.remove_at(i)
	_release_handles(o)


func _release_handles(o: Obstacle) -> void:
	var d := o.def
	_batches[d.visual].release(o.h_main)
	if o.h_warn >= 0:
		_batches[&"warn"].release(o.h_warn)
	if o.h_rope >= 0:
		_batches[&"rope"].release(o.h_rope)
	o.h_main = -1
	o.h_warn = -1
	o.h_rope = -1


## Animates everything and releases obstacles that are behind the camera.
func update(cam_z: float, t: float, dt: float) -> void:
	_time = t
	while not obstacles.is_empty() and obstacles[0].z > cam_z + 4.0:
		var gone: Obstacle = obstacles.pop_front()
		_release_handles(gone)
	for o in obstacles:
		if o.update(t, dt, cam_z):
			_write(o)


## Applies one ball hit. Updates the visual damage state. Returns true if destroyed
## (the caller then spawns fragments and calls remove()).
func hit(o: Obstacle, hit_pos := Vector3.INF) -> bool:
	if hit_pos.is_finite():
		o.record_hit(hit_pos.x, hit_pos.y)
	var destroyed := o.take_hit()
	if not destroyed:
		_write(o)
	return destroyed


## Re-writes the obstacle's pose, e.g. after changing hp from a test or a cheat.
func refresh(o: Obstacle) -> void:
	_write(o)


func _write(o: Obstacle) -> void:
	var d := o.def
	var mb: InstanceBatch = _batches[d.visual]
	var basis: Basis
	if d.mesh_kind == &"pod":
		basis = Basis.from_euler(Vector3(0.0, o.spin, o.tilt))
	elif d.shape == ObstacleDef.Shape.SPHERE:
		var s := d.half.x * 2.0 * o.scl
		basis = Basis.from_scale(Vector3(s, s, s))
	else:
		basis = Basis(Vector3.BACK, o.rot) * Basis.from_scale(
			Vector3(d.half.x * 2.0 * o.scl, d.half.y * 2.0 * o.scl, d.thickness))
	mb.set_xform(o.h_main, Transform3D(basis, Vector3(o.pos.x, o.pos.y, o.z)))
	mb.set_color(o.h_main, assets.glass_tints[o.tint % assets.glass_tints.size()] if d.tints > 1 else Color.WHITE)
	mb.set_custom(o.h_main, Color(o.damage_ratio(), o.pulse, o.flash, o.crack_pack()))
	if o.h_warn >= 0:
		var wb: InstanceBatch = _batches[&"warn"]
		wb.set_xform(o.h_warn, Transform3D(
			Basis.from_scale(Vector3(Config.TUNNEL_W - 0.8, 0.03, 3.0)),
			Vector3(0.0, -Config.TUNNEL_H / 2.0 + 0.03, o.z + 2.5)))
		wb.set_color(o.h_warn, Color.WHITE)
		wb.set_custom(o.h_warn, Color(0.0, o.pulse, 0.0, 0.0))
	if o.h_rope >= 0:
		var rb: InstanceBatch = _batches[&"rope"]
		var d2 := o.pos - o.base
		var len := d2.length()
		var mid := o.base + d2 * 0.5
		rb.set_xform(o.h_rope, Transform3D(
			Basis(Vector3.BACK, o.rot) * Basis.from_scale(Vector3(0.07, len, 0.07)),
			Vector3(mid.x, mid.y, o.z)))
		rb.set_color(o.h_rope, Color.WHITE)
		rb.set_custom(o.h_rope, Color(0.0, 0.0, 0.0, 0.0))


# ---------------------------------------------------------------- queries

## Obstacles whose z lies in [z_lo - margin, z_hi + margin]. Binary search over the
## z-sorted array; the result is a shared buffer, valid until the next call.
func between(z_hi: float, z_lo: float, margin := 0.0) -> Array[Obstacle]:
	_query.clear()
	var top := z_hi + margin
	var bottom := z_lo - margin
	var lo := 0
	var hi := obstacles.size()
	while lo < hi:
		var mid := (lo + hi) >> 1
		if obstacles[mid].z > top:
			lo = mid + 1
		else:
			hi = mid
	var i := lo
	while i < obstacles.size() and obstacles[i].z >= bottom:
		_query.append(obstacles[i])
		i += 1
	return _query


## Non-collectible obstacles the camera flew into this frame.
func camera_hits(prev_z: float, cam: Vector3) -> Array[Obstacle]:
	_hit_buf.clear()
	for o in between(prev_z, cam.z, 0.0):
		if o.def.category == ObstacleDef.Category.COLLECTIBLE:
			continue
		if prev_z > o.z and cam.z <= o.z and o.touches_point(cam.x, cam.y, 0.15):
			_hit_buf.append(o)
	return _hit_buf


func count_by_category(cat: int) -> int:
	var n := 0
	for o in obstacles:
		if o.category == cat:
			n += 1
	return n
