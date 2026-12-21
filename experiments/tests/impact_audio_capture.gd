extends SceneTree
## Records real gameplay (with sound) using Movie Maker mode:
##   godot --path . --fixed-fps 60 --write-movie <out.avi> -s experiments/tests/impact_audio_capture.gd -- --impact-sound=on
var main: Node
var frame := 0


func _initialize() -> void:
	main = load("res://main.tscn").instantiate()
	main.autostart = true
	main.fixed_seed = 4242
	root.add_child(main)


func _process(_d: float) -> bool:
	frame += 1
	if frame % 30 == 0:     # two shots a second, a human pace
		for o in main.field.obstacles:
			if o.z < main.cam.position.z - 6.0:
				main._fire(main.cam.unproject_position(Vector3(o.pos.x, o.pos.y, o.z)))
				break
	if frame == 480:
		var n: Node = main.sfx.get_node("ImpactSound")
		print("impact sounds played: %d (suppressed %d)" % [n.played, n.suppressed])
		quit()
	return false
