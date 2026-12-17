class_name MineChain
extends RefCounted
## Mine chain reaction (pure). Rules:
##  * only a mine destroyed >= 8 m ahead of the camera detonates;
##  * the blast destroys at most 3 victims within 4 m, nearest first (ties broken by uid);
##  * NEVER victims: obsidian, seed pods, optional rewards (spinner/bloom), anything already destroyed;
##  * other MINES in the radius ARE valid victims but are destroyed silently: a mine destroyed by a blast
##    never detonates, so there is exactly ONE detonation per shot (no recursion);
##  * victims earn half base points, no steps, no ammo, no accuracy change.
## Candidates: Array of Dictionary {uid:int, role:StringName, pos:Vector3, alive:bool}.

static func victims(mine_pos: Vector3, dist_ahead: float, candidates: Array) -> Array:
	if dist_ahead < StrategyTuning.MINE_CHAIN_MIN_DIST:
		return []
	var cand: Array = []
	for c in candidates:
		if not c.alive:
			continue
		var role: StringName = c.role
		if role == &"obsidian" or role == &"pod" or role == &"optional" or role == &"other":
			continue
		var d := (c.pos as Vector3).distance_to(mine_pos)
		if d <= StrategyTuning.MINE_RADIUS:
			cand.append({"uid": c.uid, "d": d})
	cand.sort_custom(func(a, b): return a.d < b.d or (a.d == b.d and a.uid < b.uid))
	var out: Array = []
	for i in mini(cand.size(), StrategyTuning.MINE_MAX_VICTIMS):
		out.append(cand[i].uid)
	return out
