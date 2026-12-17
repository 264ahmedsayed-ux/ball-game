extends RefCounted
## Step 6.1: PROPOSED Ember library changes. NOT part of the library. Nothing loads this file except
## tests/phase4_ember_whatif.gd (a study). The shipped library (chunk_library.gd, version 1) is unchanged.
const Lib := preload("res://scripts/generation/chunk_library.gd")
const Fx := preload("res://tests/phase4_chunk_fixtures.gd")


static func _edit(id: String, extra_obstacles: Array, remove_idx: Array = []) -> Dictionary:
	var c: Dictionary = Lib.get_chunk(id)
	var obs: Array = []
	for i in c.obstacles.size():
		if i not in remove_idx:
			obs.append(c.obstacles[i])
	obs.append_array(extra_obstacles)
	c.obstacles = obs
	return c


## P1: ember_split_walls gets a third mandatory pane at z=31 so its Ember share no longer collapses when the
## following chunk starts at 110 m. Shots 2 -> 3, base points 120 -> 130.
static func p1_split_walls() -> Dictionary:
	var c := _edit("ember_split_walls", [{"archetype": "frost_pane", "x": 0.0, "y": 0.0, "z": 31.0, "category": "mandatory", "tint": -1}])
	return Fx.redeclared(c)


## P2: a NEW second Ember pressure chunk, 44 m, different order of threats from ember_resin_door (resin first).
static func p2_stagger_walls() -> Dictionary:
	var obs: Array = [
		{"archetype": "resin_wall", "x": 0.0, "y": 0.0, "z": 10.0},
		{"archetype": "frost_pane", "x": -4.5, "y": 0.0, "z": 10.0, "category": "optional", "tint": -1},
		{"archetype": "frost_pane", "x": 4.5, "y": 0.0, "z": 10.0, "category": "optional", "tint": -1},
		{"archetype": "prism_spinner", "x": -4.5, "y": 1.2, "z": 18.0, "phase": -1.0},
		{"archetype": "seed_pod", "x": 3.0, "y": 1.0, "z": 18.0, "phase": -1.0},
		{"archetype": "frost_pane", "x": 0.0, "y": 0.0, "z": 24.0, "category": "mandatory", "tint": -1},
		{"archetype": "frost_pane", "x": -3.5, "y": 0.0, "z": 24.0, "category": "optional", "tint": -1},
		{"archetype": "frost_pane", "x": 3.5, "y": 0.0, "z": 24.0, "category": "optional", "tint": -1},
		{"archetype": "frost_pane", "x": 0.0, "y": 2.0, "z": 24.0, "category": "optional", "tint": -1},
		{"archetype": "pulse_bloom", "x": 4.5, "y": -1.0, "z": 30.0, "phase": -1.0},
		{"archetype": "seed_pod", "x": -2.5, "y": -1.0, "z": 30.0, "phase": -1.0},
		{"archetype": "frost_pane", "x": 0.5, "y": 0.0, "z": 36.0, "category": "mandatory", "tint": -1},
		{"archetype": "frost_pane", "x": -4.0, "y": 0.0, "z": 36.0, "category": "optional", "tint": -1},
		{"archetype": "frost_pane", "x": 4.0, "y": 0.0, "z": 36.0, "category": "optional", "tint": -1},
	]
	return Fx.make("ember_stagger_walls", "pressure", 2, 44.0, 55.0, [0, 1], obs,
		{"tags": ["wall", "gate", "pod"], "entry": 6.0, "exit": 6.0, "mirror": true, "lane": 0.5})


## P3: slider_gate_pair gets a fourth required shot (a mandatory pane at z=33): shots 3 -> 4, so it can compete in
## Tide/Spindle. Declared difficulty 2 -> 3, chambers [0,1,2] -> [1,2].
static func p3_slider_pair() -> Dictionary:
	var c := _edit("slider_gate_pair", [{"archetype": "frost_pane", "x": 0.5, "y": 0.0, "z": 33.0, "category": "mandatory", "tint": -1}])
	c.difficulty = 3
	c.chambers = [1, 2]
	return Fx.redeclared(c)


## variant: "base" (24), "p1", "p2", "p12", "p123"
static func pool(variant: String) -> Array:
	var out: Array = []
	for c in Lib.all():
		if c.id == "ember_split_walls" and variant.contains("1"):
			out.append(p1_split_walls())
		elif c.id == "slider_gate_pair" and variant.contains("3"):
			out.append(p3_slider_pair())
		else:
			out.append(c)
	if variant.contains("2"):
		out.append(p2_stagger_walls())
	return out
