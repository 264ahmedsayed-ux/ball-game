extends SceneTree
## Isolates the "RID allocations leaked at exit" warning.
## Modes (user arg): empty | main | main_free
##   empty     - quit immediately (engine + harness only)
##   main      - instantiate main.tscn, run 60 frames, quit with it still in the tree
##   main_free - same, but free main and wait a frame before quitting
## Run: Godot --path <project> -s tests/leak_probe.gd -- <mode>

var mode := "empty"
var main: Node
var frame := 0


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		mode = args[0]
	if mode != "empty":
		main = load("res://main.tscn").instantiate()
		root.add_child(main)


func _process(_delta: float) -> bool:
	frame += 1
	if mode == "empty" and frame == 5:
		quit(0)
	elif mode == "orphans" and frame == 5:
		# Detached MeshInstance3D nodes (as visual_validation.gd used for synthetic panes).
		for i in 3:
			MeshInstance3D.new()
		quit(0)
	elif mode == "orphans_freed" and frame == 5:
		for i in 3:
			MeshInstance3D.new().free()
		quit(0)
	elif mode == "main" and frame == 60:
		quit(0)
	elif mode == "main_free":
		if frame == 60:
			main.queue_free()
		elif frame == 63:
			quit(0)
	return false
