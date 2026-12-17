extends SceneTree
## Finds frame hitches (> 30 ms) in a scripted run and reports what happened in that frame.
var main: Node
var frame := 0
var last_us := 0
var last_segs := 0
var last_kinds := 0


func _initialize() -> void:
	DisplayServer.window_set_size(Vector2i(1280, 720))
	main = load("res://main.tscn").instantiate()
	main.autostart = true
	main.fixed_seed = 4242
	root.add_child(main)


func _process(_d: float) -> bool:
	frame += 1
	var now := Time.get_ticks_usec()
	var ms := (now - last_us) / 1000.0
	last_us = now
	if frame < 3:
		return false
	main.balls_left = 99
	if frame % 6 == 0:
		var cam: Camera3D = main.cam
		for o in main.field.obstacles:
			if o.z < cam.position.z - 6.0:
				main._fire(cam.unproject_position(Vector3(o.pos.x, o.pos.y, o.z)))
				break
	var segs: int = main.world.env_art.placed_total
	var kinds: int = main.field.spawned_total
	if ms > 30.0:
		print("hitch f%d %.0f ms  z=%.0f  scenery placed +%d  obstacles spawned +%d  frags=%d fx=%d" % [frame, ms, main.cam.position.z, segs - last_segs, kinds - last_kinds, main.fragments.total, main.fx.live_count()])
	last_segs = segs
	last_kinds = kinds
	if frame >= 2500:
		quit()
	return false
