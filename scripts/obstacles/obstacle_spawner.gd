class_name ObstacleSpawner
extends RefCounted
## Phase 2 row generator: picks a hand-built "pattern" per row, with new archetypes
## unlocking as the player advances. Phase 4 replaces this with the full chunk/budget
## generator; patterns here already obey the fairness rules (every mandatory or
## hazardous obstacle can be destroyed, optional rewards never block the path).

const O := ObstacleDef.Category

# fn: method name, unlock: distance in metres, weight: relative frequency
const PATTERNS := [
	{"fn": &"_frost_wall", "unlock": 0.0, "weight": 4.0},
	{"fn": &"_bloom_cluster", "unlock": 30.0, "weight": 1.5},
	{"fn": &"_resin_gate", "unlock": 40.0, "weight": 3.0},
	{"fn": &"_flank_pair", "unlock": 55.0, "weight": 2.0},
	{"fn": &"_slider", "unlock": 70.0, "weight": 2.5},
	{"fn": &"_spinner_bonus", "unlock": 90.0, "weight": 2.0},
	{"fn": &"_obsidian", "unlock": 130.0, "weight": 3.0},
	{"fn": &"_mine", "unlock": 170.0, "weight": 2.5},
	{"fn": &"_pendulum", "unlock": 230.0, "weight": 2.5},
]

## Endless mode only (the 500 m campaign ends before these unlock): one new pattern per level from level 2 on.
## Kept apart from PATTERNS, which the values-lock test freezes.
const ENDLESS_PATTERNS := [
	{"fn": &"_windmill", "unlock": 500.0, "weight": 2.0},
	{"fn": &"_drift_mine", "unlock": 1000.0, "weight": 2.0},
	{"fn": &"_shutter_pair", "unlock": 1500.0, "weight": 2.0},
	{"fn": &"_pulse_core", "unlock": 2000.0, "weight": 2.0},
	{"fn": &"_heavy_pendulum", "unlock": 2500.0, "weight": 2.0},
]

var field: ObstacleField
var rng: RandomNumberGenerator
var powerups := false   # endless mode: some pods become RUSH / SLOW TIME crystals (extra rng draws, so never in the campaign)


func _init(f: ObstacleField, r: RandomNumberGenerator) -> void:
	field = f
	rng = r


func spawn_row(z: float) -> void:
	var dist := -z
	var total := 0.0
	var patterns: Array = PATTERNS + ENDLESS_PATTERNS
	for p in patterns:
		if dist >= p.unlock:
			total += p.weight * Pacing.weight_mult(z, p.fn)
	var roll := rng.randf() * total
	var chosen: StringName = PATTERNS[0].fn
	for p in patterns:
		if dist < p.unlock:
			continue
		roll -= p.weight * Pacing.weight_mult(z, p.fn)
		if roll <= 0.0:
			chosen = p.fn
			break
	call(chosen, z)
	if rng.randf() < 0.7:
		_pod(z + rng.randf_range(5.0, 8.0))


func _pod(z: float) -> void:
	var id := &"seed_pod"
	if powerups:
		id = LevelModel.swap_powerup(id, rng.randf())
	field.spawn(id, rng.randf_range(-Config.TUNNEL_W / 2.0 + 0.8, Config.TUNNEL_W / 2.0 - 0.8),
		rng.randf_range(-2.3, 2.3), z, rng.randf() * TAU)


func _rand_side() -> float:
	return -1.0 if rng.randi() % 2 == 0 else 1.0


## A grid of panes across the whole tunnel. Only the centre cell can touch the camera,
## so only it is mandatory; the rest are optional filler to shoot at.
func _frost_wall(z: float) -> void:
	var cols := int(Config.TUNNEL_W / Config.CELL)   # odd, so one column sits on the camera path
	var mid := cols / 2
	for row in 3:
		for col in cols:
			var center := (row == 1 and col == mid)
			if center:
				if rng.randf() < 0.1:
					continue
			elif rng.randf() > 0.3:
				continue
			field.spawn(&"frost_pane", (col - mid) * Config.CELL, (row - 1) * Config.CELL, z,
				0.0, rng.randi() % 3, O.MANDATORY if center else O.OPTIONAL)


## Amber wall that must be broken; a pod behind it can be taken with the same shot.
func _resin_gate(z: float) -> void:
	field.spawn(&"resin_wall", 0.0, 0.0, z)
	if rng.randf() < Pacing.resin_pod_chance(z):   # 0.8 with the shipped profiles
		field.spawn(&"seed_pod", rng.randf_range(-1.2, 1.2), rng.randf_range(-1.4, 1.4), z - 3.5, rng.randf() * TAU)


func _obsidian(z: float) -> void:
	field.spawn(&"obsidian_slab", 0.0, 0.0, z)
	for s in [-1.0, 1.0]:
		if rng.randf() < 0.6:
			field.spawn(&"frost_pane", s * rng.randf_range(3.6, 5.6), rng.randf_range(-1.0, 1.0), z, 0.0, rng.randi() % 3, O.OPTIONAL)


func _slider(z: float) -> void:
	field.spawn(&"slider_gate", 0.0, 0.0, z, rng.randf() * TAU)


## One mandatory pane keeps the lane closed; a rotating reward hangs off to the side.
func _spinner_bonus(z: float) -> void:
	field.spawn(&"frost_pane", 0.0, 0.0, z, 0.0, rng.randi() % 3, O.MANDATORY)
	field.spawn(&"prism_spinner", _rand_side() * rng.randf_range(3.4, 5.2), rng.randf_range(-1.4, 1.4), z, rng.randf() * TAU)


func _bloom_cluster(z: float) -> void:
	field.spawn(&"frost_pane", 0.0, 0.0, z, 0.0, rng.randi() % 3, O.MANDATORY)
	for i in 2:
		field.spawn(&"pulse_bloom", _rand_side() * rng.randf_range(2.2, 6.2), rng.randf_range(-2.0, 2.0),
			z + rng.randf_range(-3.0, 3.0), rng.randf() * TAU)


## Landscape composition: rewards on BOTH flanks plus a mandatory pane in the centre, so
## the player must prioritise a side (or spend ammo on both) while the lane stays closed.
func _flank_pair(z: float) -> void:
	field.spawn(&"frost_pane", 0.0, 0.0, z, 0.0, rng.randi() % 3, O.MANDATORY)
	field.spawn(&"prism_spinner", -rng.randf_range(3.6, 5.4), rng.randf_range(-1.4, 1.4), z, rng.randf() * TAU)
	field.spawn(&"pulse_bloom", rng.randf_range(3.2, 6.0), rng.randf_range(-1.8, 1.8),
		z + rng.randf_range(-4.0, 0.0), rng.randf() * TAU)


func _mine(z: float) -> void:
	field.spawn(&"ember_mine", 0.0, 0.0, z, rng.randf() * TAU)
	if rng.randf() < 0.5:
		field.spawn(&"frost_pane", _rand_side() * rng.randf_range(3.6, 5.6), rng.randf_range(-1.0, 1.0), z, 0.0, rng.randi() % 3, O.OPTIONAL)


func _pendulum(z: float) -> void:
	field.spawn(&"brass_pendulum", 0.0, Config.TUNNEL_H / 2.0 - 0.1, z, rng.randf() * TAU)


func _windmill(z: float) -> void:
	field.spawn(&"windmill", 0.0, 0.0, z, rng.randf() * TAU)
	if rng.randf() < 0.5:
		field.spawn(&"frost_pane", _rand_side() * rng.randf_range(4.0, 5.6), rng.randf_range(-1.0, 1.0), z, 0.0, rng.randi() % 3, O.OPTIONAL)


func _drift_mine(z: float) -> void:
	field.spawn(&"drift_mine", 0.0, 0.0, z, rng.randf() * TAU)


## Two fast gates a few metres apart sliding in opposite directions.
func _shutter_pair(z: float) -> void:
	var ph := rng.randf() * TAU
	field.spawn(&"shutter_gate", 0.0, 0.0, z, ph)
	field.spawn(&"shutter_gate", 0.0, 0.0, z - 4.0, ph + PI)


func _pulse_core(z: float) -> void:
	field.spawn(&"pulse_core", 0.0, 0.0, z, rng.randf() * TAU)


func _heavy_pendulum(z: float) -> void:
	field.spawn(&"heavy_pendulum", 0.0, Config.TUNNEL_H / 2.0 - 0.1, z, rng.randf() * TAU)
