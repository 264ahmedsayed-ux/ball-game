extends SceneTree
const P := preload("res://scripts/generation/chunk_planner.gd")
const F := preload("res://scripts/generation/chunk_format.gd")
func _initialize() -> void:
	var out := {}
	for n in P.candidate_pool():
		var s := F.stats(n.obstacles)
		out[n.id] = {"role": n.role, "len": n.length, "diff": n.difficulty, "shots": s.required_shots, "pods": s.pods, "chambers": n.chambers, "unlock": n.unlock_m,
			"points": s.base_points, "mh": s.mandatory_hazard, "filler": s.filler, "total": s.total, "optional": s.optional}
	print("M\t", JSON.stringify(out))
	quit()
