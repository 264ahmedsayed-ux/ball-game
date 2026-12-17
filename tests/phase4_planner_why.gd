extends SceneTree
## Step 6.1 diagnostic: why is each chunk rejected during the search? usage: -- '<config json>' <count of tuning seeds>
const P := preload("res://scripts/generation/chunk_planner.gd")
func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var cfg = JSON.parse_string(args[0]) if args.size() > 0 else {}
	var count := int(args[1]) if args.size() > 1 else 24
	var seeds: Array = [1, 2, 3, 21, 22, 100, 777, 12345]
	for i in 104:
		seeds.append(10001 + 37 * i)
	seeds = seeds.slice(0, count)
	var why := {}
	var chosen := {}
	for sd in seeds:
		var r := P.plan(int(sd), cfg)
		if not r.ok:
			continue
		for id in r.ids:
			chosen[id] = int(chosen.get(id, 0)) + 1
		for id in r.search.why:
			if not why.has(id):
				why[id] = {}
			for k in r.search.why[id]:
				why[id][k] = int(why[id].get(k, 0)) + int(r.search.why[id][k])
	print("seeds ", seeds.size())
	print("chunk | chosen | legal expansions | opener_slot unlock chamber band repeat step pressure_run last_obstacle join")
	for id in P.pool().map(func(n): return n.id):
		var w: Dictionary = why.get(id, {})
		print("%s | %d | %d | %d %d %d %d %d %d %d %d %d" % [id, int(chosen.get(id, 0)), int(w.get("legal", 0)), int(w.get("opener_slot", 0)), int(w.get("unlock", 0)), int(w.get("chamber", 0)),
			int(w.get("band", 0)), int(w.get("repeat", 0)), int(w.get("step", 0)), int(w.get("pressure_run", 0)), int(w.get("last_obstacle", 0)), int(w.get("join", 0))])
	quit()
