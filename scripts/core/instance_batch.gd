class_name InstanceBatch
extends MultiMeshInstance3D
## A fixed-capacity MultiMesh that hands out stable handles. Many objects share one
## draw call. Live instances stay contiguous (swap-remove), so visible_instance_count
## is just `count`; callers keep their handle even when their slot moves.
## Capacity is fixed on purpose: changing instance_count at runtime resets the buffer.

var count := 0
var capacity := 0
var _slot_of := PackedInt32Array()     # handle -> slot (-1 = free)
var _handle_of := PackedInt32Array()   # slot -> handle
var _free := PackedInt32Array()        # recycled handles
var _next := 0
var _colors := false
var _custom := false


func setup(mesh: Mesh, mat: Material, cap: int, colors := false, custom := false, shadows := false) -> void:
	capacity = cap
	_colors = colors
	_custom = custom
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = colors
	mm.use_custom_data = custom
	mm.mesh = mesh
	mm.instance_count = cap
	mm.visible_instance_count = 0
	multimesh = mm
	material_override = mat
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Instances live in world space all along the level: never frustum-cull the batch itself.
	custom_aabb = Config.WORLD_CULL_AABB
	_slot_of.resize(cap)
	_slot_of.fill(-1)
	_handle_of.resize(cap)


## Casts shadows through an invisible twin that draws the same instances with `mat`, for batches whose
## own material is transparent.
func add_shadow_twin(mat: Material) -> void:
	var twin := MultiMeshInstance3D.new()
	twin.multimesh = multimesh
	twin.material_override = mat
	twin.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	twin.custom_aabb = custom_aabb
	add_child(twin)


## Returns a handle, or -1 if the batch is full.
func alloc() -> int:
	if count >= capacity:
		return -1
	var h: int
	if _free.size() > 0:
		h = _free[_free.size() - 1]
		_free.resize(_free.size() - 1)
	else:
		h = _next
		_next += 1
	_slot_of[h] = count
	_handle_of[count] = h
	count += 1
	multimesh.visible_instance_count = count
	return h


func release(h: int) -> void:
	if h < 0 or h >= capacity or _slot_of[h] < 0:
		return
	var slot := _slot_of[h]
	var last := count - 1
	if slot != last:
		var mm := multimesh
		mm.set_instance_transform(slot, mm.get_instance_transform(last))
		if _colors:
			mm.set_instance_color(slot, mm.get_instance_color(last))
		if _custom:
			mm.set_instance_custom_data(slot, mm.get_instance_custom_data(last))
		var moved := _handle_of[last]
		_slot_of[moved] = slot
		_handle_of[slot] = moved
	_slot_of[h] = -1
	_free.append(h)
	count = last
	multimesh.visible_instance_count = count


func is_live(h: int) -> bool:
	return h >= 0 and h < capacity and _slot_of[h] >= 0


func set_xform(h: int, t: Transform3D) -> void:
	multimesh.set_instance_transform(_slot_of[h], t)


func set_color(h: int, c: Color) -> void:
	multimesh.set_instance_color(_slot_of[h], c)


func set_custom(h: int, c: Color) -> void:
	multimesh.set_instance_custom_data(_slot_of[h], c)


func get_xform(h: int) -> Transform3D:
	return multimesh.get_instance_transform(_slot_of[h])
