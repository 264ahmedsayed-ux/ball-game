extends SceneTree
const P := preload("res://scripts/generation/chunk_planner.gd")
func _initialize() -> void:
	for s in [1, 2, 3, 21]:
		var t := Time.get_ticks_msec()
		var r := P.plan(s)
		print("seed ", s, " ok=", r.ok, " ms=", Time.get_ticks_msec()-t, " ", r.get("ids", []).size(), " ", JSON.stringify(r.search))
	quit()
