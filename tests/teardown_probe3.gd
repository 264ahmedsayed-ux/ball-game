extends SceneTree
## Windowed: play N frames (firing every 6th) then quit; reports whether the engine says objects leaked.
var main: Node
var frame := 0
var n := 0
func _initialize() -> void:
	n = int(OS.get_cmdline_user_args()[0])
	DisplayServer.window_set_size(Vector2i(640, 360))
	main = load("res://main.tscn").instantiate()
	main.autostart = true
	main.fixed_seed = 3
	root.add_child(main)
func _process(_d: float) -> bool:
	frame += 1
	main.balls_left = 99
	if frame % 6 == 0:
		main._fire(Vector2(320, 180))
	if frame >= n:
		if "--free" in OS.get_cmdline_user_args():
			main.queue_free()
		quit()
	return false
