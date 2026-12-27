class_name StrategyTuning
extends RefCounted
## Phase 3 strategy layer: ALL tuning values in one place (initial values from the approved proposal v2).
## Do not change a value without reporting the test evidence and the proposed replacement.
## Distances are metres of camera travel; times are game seconds. Nothing here uses randomness.

# --- combo ---
const TIER_STEPS: Array[int] = [0, 3, 7, 12, 18]   # steps needed for x1, x2, x3, x4, x5
const STEP_CAP := 24
const STEP_COOLDOWN := 0.35      # min game seconds between credited steps (pierce bonus exempt)
const IDLE_WINDOW_M := 30.0      # metres of travel without a step before dropping one tier

# --- accuracy ---
const VOID_CAP := 6              # void shots per run; further ones count as misses

# --- spark recovery ---
const SEGMENT_M := 100.0
const MILESTONE_REWARD := {3: 1, 5: 2}   # multiplier reached -> sparks, once per 100 m segment each
const SKILL_CAP := 12                    # ALL skill-based refunds of a run combined

# --- materials ---
const OBSIDIAN_FOCUS_WINDOW := 2.0       # all hits (first to killing blow) within this many seconds
const OBSIDIAN_FOCUS_REWARD := 2
const BRASS_SAFE_DIST := 14.0            # killed this far ahead of the camera (or more)
const BRASS_SAFE_REWARD := 1
const MINE_CHAIN_MIN_DIST := 8.0
const MINE_RADIUS := 4.0
const MINE_MAX_VICTIMS := 3
const PIERCE_BONUS_POINTS := 5

# --- stars ---
const STAR2_ACCURACY_PM := 550
const STAR3_ACCURACY_PM := 750
const STAR_MIN_VALID_SHOTS := 12
const STAR2_MULT := 3                    # best multiplier x3
const STAR3_MULT := 4
const STAR3_EFFICIENCY_PM := 250
const STAR3_MAX_CRASHES := 3

## Obstacle archetype id -> material role.
const ROLE := {
	&"frost_pane": &"frost", &"slider_gate": &"frost", &"resin_wall": &"resin", &"obsidian_slab": &"obsidian",
	&"brass_pendulum": &"brass", &"ember_mine": &"mine", &"prism_spinner": &"optional",
	&"pulse_bloom": &"optional", &"seed_pod": &"pod",
	# endless-mode extras reuse the material rules of the family they belong to
	&"windmill": &"brass", &"drift_mine": &"mine", &"shutter_gate": &"frost", &"pulse_core": &"obsidian",
	&"heavy_pendulum": &"brass",
	&"mirror_gem": &"frost", &"hive": &"resin", &"gravity_well": &"optional", &"spring_bell": &"brass", &"crusher": &"obsidian",
	&"hive_piece": &"optional", &"loop_switch": &"pod",
	&"rush_crystal": &"pod", &"slow_crystal": &"pod",
}
const BASE_POINTS := {
	&"frost_pane": 10, &"slider_gate": 10, &"resin_wall": 15, &"obsidian_slab": 30, &"brass_pendulum": 25,
	&"ember_mine": 20, &"prism_spinner": 20, &"pulse_bloom": 15, &"seed_pod": 10,
	&"windmill": 30, &"drift_mine": 30, &"shutter_gate": 20, &"pulse_core": 40, &"heavy_pendulum": 35,
	&"mirror_gem": 25, &"hive": 20, &"gravity_well": 30, &"spring_bell": 35, &"crusher": 35,
	&"hive_piece": 10, &"loop_switch": 20,
	&"rush_crystal": 10, &"slow_crystal": 10,
}


static func role_of(def_id: StringName) -> StringName:
	return ROLE.get(def_id, &"other")


static func points_of(def_id: StringName) -> int:
	return int(BASE_POINTS.get(def_id, 0))


## Multiplier tier index (0 = x1 .. 4 = x5) for a step count.
static func tier_of(steps: int) -> int:
	var t := 0
	for i in TIER_STEPS.size():
		if steps >= TIER_STEPS[i]:
			t = i
	return t
