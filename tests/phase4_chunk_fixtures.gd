extends RefCounted
## Phase 4 Step 4: TEST FIXTURES for the chunk format. These are NOT gameplay chunks and are not part
## of any library: they exist to exercise the validator (ids start with "fx_"). The first 24 real chunks
## are authored in Step 5, after approval.

const Schema := preload("res://scripts/generation/chunk_schema.gd")
const Format := preload("res://scripts/generation/chunk_format.gd")


static func ob(arch: String, x: float, y: float, z: float, extra: Dictionary = {}) -> Dictionary:
	var d := {"archetype": arch, "x": x, "y": y, "z": z}
	d.merge(extra)
	return d


static func pane(x: float, y: float, z: float, cat := "mandatory", tint := 0) -> Dictionary:
	return ob("frost_pane", x, y, z, {"category": cat, "tint": tint})


static func pod(x: float, y: float, z: float) -> Dictionary:
	return ob("seed_pod", x, y, z, {"phase": -1.0})


## Builds a chunk; `declared` is filled from the content so a fixture starts out consistent.
static func make(id: String, role: String, difficulty: int, length: float, unlock: float, chambers: Array,
		obstacles: Array, opts: Dictionary = {}) -> Dictionary:
	var st := Format.stats(Format.normalize({
		"format_version": 1, "id": id, "length": length, "role": role, "difficulty": difficulty, "unlock_m": unlock,
		"chambers": chambers, "tags": [], "entry_clearance": 6.0, "exit_clearance": 6.0, "mirrorable": false,
		"lane_offset_max": 0.0, "obstacles": obstacles, "declared": _zero_declared()}).obstacles)
	var declared := {}
	for k in Schema.DECLARED_KEYS:
		declared[k] = st[k]
	return {
		"format_version": 1, "id": id, "length": length, "role": role, "difficulty": difficulty,
		"unlock_m": unlock, "chambers": chambers, "tags": opts.get("tags", []),
		"entry_clearance": opts.get("entry", 6.0), "exit_clearance": opts.get("exit", 6.0),
		"mirrorable": opts.get("mirror", false), "lane_offset_max": opts.get("lane", 0.0),
		"obstacles": obstacles, "declared": declared,
	}


static func _zero_declared() -> Dictionary:
	var d := {}
	for k in Schema.DECLARED_KEYS:
		d[k] = 0
	return d


## Same chunk, different id (declared metadata is unchanged).
static func renamed(chunk: Dictionary, id: String) -> Dictionary:
	var c: Dictionary = chunk.duplicate(true)
	c.id = id
	return c


## Re-computes `declared` after a test edited the obstacles.
static func redeclared(chunk: Dictionary) -> Dictionary:
	var c: Dictionary = chunk.duplicate(true)
	var n := Format.normalize({
		"format_version": 1, "id": c.id, "length": c.length, "role": c.role, "difficulty": c.difficulty,
		"unlock_m": c.unlock_m, "chambers": c.chambers, "tags": c.tags, "entry_clearance": c.entry_clearance,
		"exit_clearance": c.exit_clearance, "mirrorable": c.mirrorable, "lane_offset_max": c.lane_offset_max,
		"obstacles": c.obstacles, "declared": _zero_declared()})
	var st := Format.stats(n.obstacles)
	for k in Schema.DECLARED_KEYS:
		c.declared[k] = st[k]
	return c


# ---- five valid fixtures, one per role ------------------------------------------------------
static func opener() -> Dictionary:
	return make("fx_opener_two_panes", "opener", 2, 30.0, 0.0, [0, 1], [
		pane(0.0, 0.0, 10.0), pane(0.0, 0.0, 22.0),
		pane(-4.5, 0.5, 10.0, "optional", -1), pane(4.5, -0.5, 10.0, "optional", -1),
		pod(3.0, 1.0, 16.0)],
		{"tags": ["intro", "wall"], "mirror": true, "lane": 1.0})


static func pressure() -> Dictionary:
	return make("fx_pressure_obsidian_resin_gate", "pressure", 4, 48.0, 130.0, [2, 3], [
		ob("obsidian_slab", 0.0, 0.0, 8.0), pane(-4.6, 0.5, 8.0, "optional"), pane(4.6, -0.5, 8.0, "optional"),
		ob("resin_wall", 0.0, 0.0, 22.0), pod(0.4, 0.5, 25.5),
		ob("slider_gate", 0.0, 0.0, 36.0, {"phase": 1.5})],
		{"tags": ["armoured", "gate", "mixed"], "mirror": true, "lane": 1.0})


static func breather() -> Dictionary:
	return make("fx_breather_pods", "breather", 1, 36.0, 0.0, [0, 1, 2, 3], [
		pod(-3.0, 1.0, 10.0), pod(3.0, -1.0, 16.0), pane(0.0, 0.0, 18.0), pod(0.5, 0.0, 26.0)],
		{"tags": ["breather", "pod"], "entry": 8.0, "exit": 8.0, "mirror": true, "lane": 0.5})


static func reward() -> Dictionary:
	return make("fx_reward_flank", "reward", 2, 40.0, 55.0, [0, 1, 2, 3], [
		pane(0.0, 0.0, 14.0), ob("prism_spinner", -4.2, 0.8, 14.0, {"phase": -1.0}),
		ob("pulse_bloom", 4.5, -1.0, 20.0, {"phase": 1.0}), pod(0.0, 1.5, 28.0)],
		{"tags": ["flank", "reward"], "mirror": true, "lane": 0.5})


static func set_piece() -> Dictionary:
	return make("fx_set_piece_mine_pendulum", "set_piece", 4, 54.0, 230.0, [2, 3], [
		ob("ember_mine", 0.0, 0.0, 10.0), pane(-5.0, 0.0, 10.0, "optional"), pane(5.0, 0.0, 10.0, "optional"),
		ob("brass_pendulum", 0.0, 2.9, 24.0, {"phase": 0.5}), pod(2.0, -1.0, 32.0),
		ob("ember_mine", 0.0, 0.0, 40.0)],
		{"tags": ["hazard", "moving", "armoured"], "entry": 8.0, "exit": 8.0, "mirror": true, "lane": 1.0})


static func all_valid() -> Array:
	return [opener(), pressure(), breather(), reward(), set_piece()]


## Three 9-shot obsidian runs: used to drain ammo past the floor.
static func ammo_drain(id: String) -> Dictionary:
	return make(id, "pressure", 5, 60.0, 130.0, [3], [
		ob("obsidian_slab", 0.0, 0.0, 10.0), ob("obsidian_slab", 0.0, 0.0, 30.0), ob("obsidian_slab", 0.0, 0.0, 50.0)],
		{"entry": 8.0, "exit": 8.0})


## A tiny single-pane chunk of any legal length (boundary tests).
static func plain(length: float, id := "fx_plain") -> Dictionary:
	return make(id, "breather", 1, length, 0.0, [0, 1, 2, 3], [pane(0.0, 0.0, length * 0.5)],
		{"entry": 4.0, "exit": 4.0})


## Panes in a row along z, `gap` metres apart, starting at z0 (windows tests).
static func pane_line(count: int, gap: float, z0: float, chambers: Array, length: float = 60.0) -> Dictionary:
	var obs: Array = []
	for i in count:
		obs.append(pane(0.0, 0.0, z0 + gap * i))
	return make("fx_line", "pressure", 3, length, 0.0, chambers, obs, {"entry": 4.0, "exit": 4.0})
