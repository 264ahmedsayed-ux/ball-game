extends SceneTree
## Stills of the comparison scene (running the scene directly with --shots stalled now and then).
##   godot --path . --fixed-fps 60 -s experiments/frost_break/refined/capture.gd -- --shots=<dir>
var _start := 0


func _initialize() -> void:
	_start = Time.get_ticks_msec()
	root.add_child(load("res://experiments/frost_break/refined/compare_refined.tscn").instantiate())


func _process(_delta: float) -> bool:
	return Time.get_ticks_msec() - _start > 300000     # safety stop; the scene quits itself when done
