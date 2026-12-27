class_name ObstacleDefs
extends RefCounted
## Registry of every obstacle archetype of the "Prism Drift" set.
##
## Colour language: amber / obsidian = must break, crimson + pulse = danger,
## violet / pink = optional reward, teal = ammo.

const C := ObstacleDef.Category
const S := ObstacleDef.Shape
const M := ObstacleDef.Motion

static var _defs := {}


static func get_def(id: StringName) -> ObstacleDef:
	if _defs.is_empty():
		_build()
	return _defs[id]


## The original set (the campaign, the chunk library and the tests are built on exactly these).
static func all() -> Array:
	if _defs.is_empty():
		_build()
	return _defs.values().filter(func(d): return not d.extra and not d.special and d.powerup == &"")


## Power-up crystals (RUSH, SLOW TIME): collectibles that start a timed power-up when shot.
static func powerups() -> Array:
	if _defs.is_empty():
		_build()
	return _defs.values().filter(func(d): return d.powerup != &"")


## Endless-mode obstacles that unlock on higher levels (see LevelModel.EXTRAS).
static func extras() -> Array:
	if _defs.is_empty():
		_build()
	return _defs.values().filter(func(d): return d.extra)


static func _add(id: StringName, props: Dictionary) -> void:
	_defs[id] = ObstacleDef.new(id, props)


static func _build() -> void:
	# --- MANDATORY: they block the flight path; break them or lose ammo. -------------
	_add(&"frost_pane", {
		"category": C.MANDATORY, "visual": &"frost", "half": Vector2(0.95, 0.95), "tints": 3,
		"frag_style": &"frost", "frag_n": 5, "penalty": Config.HIT_PENALTY,
		"purpose": "Baseline one-shot pane. Only the centre cell blocks the path."})
	_add(&"resin_wall", {
		"category": C.MANDATORY, "visual": &"resin", "half": Vector2(2.5, 2.0), "thickness": 0.3,
		"slowdown": 0.45, "frag_style": &"resin", "frag_n": 4, "penalty": Config.HIT_PENALTY,
		"purpose": "Wide amber wall: one clean shot, but it hides what lies behind."})
	_add(&"obsidian_slab", {
		"category": C.MANDATORY, "visual": &"obsidian", "half": Vector2(2.1, 1.9), "thickness": 0.4,
		"hp": 3, "slowdown": 0.4, "frag_style": &"obsidian", "frag_n": 4, "penalty": 9,
		"purpose": "Three hits with visible cracks: commit ammo early or pay for it."})
	_add(&"slider_gate", {
		"category": C.MANDATORY, "visual": &"gate", "half": Vector2(1.3, 2.0), "thickness": 0.15,
		"motion": M.SLIDE, "amp": 5.0, "speed": 1.3, "frag_style": &"frost", "frag_n": 5,
		"penalty": Config.HIT_PENALTY,
		"purpose": "Gate sliding across the lane: lead the shot, or wait for it to open."})

	# --- OPTIONAL: never block the path; destroying them is a skill reward. ----------
	_add(&"prism_spinner", {
		"category": C.OPTIONAL, "visual": &"prism", "half": Vector2(1.25, 0.2), "thickness": 0.2,
		"motion": M.ROTATE, "speed": 2.2, "reward_ammo": 3, "frag_style": &"prism", "frag_n": 5,
		"purpose": "Spinning bar off to the side: only the moving bar counts, so aim matters."})
	_add(&"pulse_bloom", {
		"category": C.OPTIONAL, "shape": S.SPHERE, "visual": &"bloom", "mesh_kind": &"sphere",
		"half": Vector2(0.5, 0.5), "motion": M.PULSE, "amp": 0.45, "speed": 3.0,
		"reward_ammo": 2, "frag_style": &"bloom", "frag_n": 4,
		"purpose": "Breathing bloom: small when contracted, so time the shot to its swell."})

	# --- HAZARD: dangerous if ignored. Crimson, pulsing, floor warning strip. ---------
	_add(&"ember_mine", {
		"category": C.HAZARD, "shape": S.SPHERE, "visual": &"ember", "mesh_kind": &"mine",
		"half": Vector2(0.75, 0.75), "motion": M.PULSE, "amp": 0.12, "speed": 4.0,
		"penalty": 11, "warn": true, "frag_style": &"ember", "frag_n": 4,
		"purpose": "Sits in the flight path and hurts a lot: shoot it early and cheaply."})
	_add(&"brass_pendulum", {
		"category": C.HAZARD, "visual": &"brass", "half": Vector2(0.85, 0.85), "thickness": 0.5,
		"motion": M.SWING, "amp": 0.85, "speed": 1.7, "rope": 2.8, "hp": 2, "slowdown": 0.5,
		"penalty": 8, "warn": true, "frag_style": &"brass", "frag_n": 4,
		"purpose": "Armoured swinging weight: a gamble to ignore, two hits to remove."})

	# --- EXTRAS: endless-mode obstacles for higher levels. Same data-driven system, new behaviours. -----
	_add(&"windmill", {"extra": true,
		"category": C.MANDATORY, "visual": &"gate", "half": Vector2(2.9, 0.32), "thickness": 0.3,
		"motion": M.ROTATE, "speed": 1.4, "hp": 2, "slowdown": 0.5, "penalty": 9,
		"frag_style": &"brass", "frag_n": 4,
		"purpose": "Level 2+: a big blade turning across the tunnel. Shoot it, or time the gap between sweeps."})
	_add(&"drift_mine", {"extra": true,
		"category": C.HAZARD, "shape": S.SPHERE, "visual": &"ember", "mesh_kind": &"mine",
		"half": Vector2(0.75, 0.75), "motion": M.SLIDE, "amp": 3.4, "speed": 1.2,
		"penalty": 11, "warn": true, "frag_style": &"ember", "frag_n": 4,
		"purpose": "Level 3+: an ember mine that drifts side to side, so it does not stay where you aimed."})
	_add(&"shutter_gate", {"extra": true,
		"category": C.MANDATORY, "visual": &"gate", "half": Vector2(1.0, 2.0), "thickness": 0.15,
		"motion": M.SLIDE, "amp": 5.6, "speed": 2.6, "penalty": Config.HIT_PENALTY,
		"frag_style": &"frost", "frag_n": 5,
		"purpose": "Level 4+: a fast gate. Shutters come in pairs sliding in opposite directions."})
	_add(&"pulse_core", {"extra": true,
		"category": C.HAZARD, "shape": S.SPHERE, "visual": &"ember", "mesh_kind": &"mine",
		"half": Vector2(1.1, 1.1), "motion": M.PULSE, "amp": 0.3, "speed": 2.4, "hp": 3,
		"penalty": 12, "warn": true, "frag_style": &"ember", "frag_n": 5,
		"purpose": "Level 5+: a big armoured core that swells and shrinks. Three hits to burst it."})
	_add(&"heavy_pendulum", {"extra": true,
		"category": C.HAZARD, "visual": &"brass", "half": Vector2(1.1, 1.1), "thickness": 0.6,
		"motion": M.SWING, "amp": 1.15, "speed": 2.3, "rope": 2.8, "hp": 3, "slowdown": 0.45,
		"penalty": 10, "warn": true, "frag_style": &"brass", "frag_n": 4,
		"purpose": "Level 6+: a faster, wider and tougher swinging weight."})

	# --- PHYSICS EXTRAS: each one follows its own physical rule. ------------------------------------
	_add(&"mirror_gem", {"extra": true,
		"category": C.MANDATORY, "shape": S.SPHERE, "visual": &"mirror", "mesh_kind": &"gem",
		"half": Vector2(0.8, 0.8), "motion": M.SPIN, "speed": 1.1, "ricochet": true,
		"penalty": Config.HIT_PENALTY, "frag_style": &"prism", "frag_n": 5,
		"purpose": "Mirror crystal: the ball ricochets off it, so one shot can also hit something beside it."})
	_add(&"hive", {"extra": true,
		"category": C.MANDATORY, "shape": S.SPHERE, "visual": &"hive", "mesh_kind": &"hive",
		"half": Vector2(0.85, 0.85), "motion": M.PULSE, "amp": 0.05, "speed": 3.2,
		"split_into": &"hive_piece", "split_n": 3, "penalty": Config.HIT_PENALTY, "frag_style": &"resin", "frag_n": 4,
		"purpose": "Splits into three pieces that bounce around the lane: break it early and hunt them down."})
	_add(&"gravity_well", {"extra": true,
		"category": C.OPTIONAL, "shape": S.SPHERE, "visual": &"well", "mesh_kind": &"well",
		"half": Vector2(0.6, 0.6), "motion": M.SPIN, "speed": 0.5, "hp": 2, "pull": 130.0, "pull_radius": 5.0,
		"reward_ammo": 3, "frag_style": &"bloom", "frag_n": 5,
		"purpose": "Bends the path of every ball that passes near it: aim wide of it, or let it pull the shot in."})
	_add(&"spring_bell", {"extra": true,
		"category": C.HAZARD, "shape": S.SPHERE, "visual": &"bell", "mesh_kind": &"bell",
		"half": Vector2(0.95, 0.95), "motion": M.SPRING, "amp": 0.5, "speed": 1.1, "rope": 2.4, "hp": 3,
		"penalty": 8, "warn": true, "frag_style": &"brass", "frag_n": 4,
		"purpose": "Heavy bell on a spring: every hit sends it swinging, so time the pass or break it."})
	_add(&"crusher", {"extra": true,
		"category": C.MANDATORY, "visual": &"crusher", "mesh_kind": &"crusher", "half": Vector2(1.7, 1.6), "thickness": 1.5,
		"motion": M.DROP, "amp": 3.4, "hp": 2, "slowdown": 0.45, "penalty": 9, "warn": true,
		"frag_style": &"obsidian", "frag_n": 4,
		"purpose": "Falls, bounces and is winched back up: pass while it is raised, or break it."})

	# --- SPECIALS: created by the game itself, never by a level plan. -------------------------------
	_add(&"hive_piece", {"special": true,
		"category": C.HAZARD, "shape": S.SPHERE, "visual": &"hive", "mesh_kind": &"hive",
		"half": Vector2(0.42, 0.42), "motion": M.BOUNCE, "penalty": 3, "reward_ammo": 1, "frag_style": &"resin", "frag_n": 3,
		"purpose": "Loose piece of a hive: bounces under gravity, gives one spark back when shot."})
	_add(&"loop_switch", {"special": true,
		"category": C.COLLECTIBLE, "shape": S.SPHERE, "visual": &"loop", "mesh_kind": &"loop_core",
		"half": Vector2(1.15, 1.15), "motion": M.SPIN, "speed": 2.2, "reward_ammo": 3, "frag_style": &"slow", "frag_n": 5,
		"purpose": "Core of the hyperloop gate: shoot it before you reach the gate to open the tube."})

	# --- POWER-UPS: shoot the crystal to start a 10 s power-up. -------------------------------------
	_add(&"rush_crystal", {"powerup": &"rush",
		"category": C.COLLECTIBLE, "shape": S.SPHERE, "visual": &"rush", "mesh_kind": &"sphere",
		"half": Vector2(0.6, 0.6), "motion": M.BOB, "frag_style": &"rush", "frag_n": 5,
		"purpose": "Amber crystal: shoot it for RUSH, ten seconds of unlimited sparks."})
	_add(&"slow_crystal", {"powerup": &"slow",
		"category": C.COLLECTIBLE, "shape": S.SPHERE, "visual": &"slow", "mesh_kind": &"sphere",
		"half": Vector2(0.6, 0.6), "motion": M.BOB, "frag_style": &"slow", "frag_n": 5,
		"purpose": "Blue crystal: shoot it for SLOW TIME, ten seconds with everything at 60% speed."})

	# --- COLLECTIBLE: refills ammo; rewards accurate aiming. -------------------------
	_add(&"seed_pod", {
		"category": C.COLLECTIBLE, "shape": S.SPHERE, "visual": &"pod", "mesh_kind": &"pod",
		"half": Vector2(0.6, 0.6), "motion": M.BOB, "reward_ammo": Config.CRYSTAL_BONUS,
		"frag_style": &"pod", "frag_n": 5,
		"purpose": "Floating pod: the ammo supply. Chasing one costs a shot."})
