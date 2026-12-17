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


static func all() -> Array:
	if _defs.is_empty():
		_build()
	return _defs.values()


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

	# --- COLLECTIBLE: refills ammo; rewards accurate aiming. -------------------------
	_add(&"seed_pod", {
		"category": C.COLLECTIBLE, "shape": S.SPHERE, "visual": &"pod", "mesh_kind": &"pod",
		"half": Vector2(0.6, 0.6), "motion": M.BOB, "reward_ammo": Config.CRYSTAL_BONUS,
		"frag_style": &"pod", "frag_n": 5,
		"purpose": "Floating pod: the ammo supply. Chasing one costs a shot."})
