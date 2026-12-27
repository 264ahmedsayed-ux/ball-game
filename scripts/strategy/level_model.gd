class_name LevelModel
extends RefCounted
## Endless mode rules (pure logic, no scene): which level a distance belongs to and what that level
## changes. Level 0 is the original campaign level, so nothing differs until the first level-up.

static func level_of(distance: float) -> int:
	return maxi(0, int(floorf(distance / Config.LEVEL_LENGTH)))


## Endless-mode obstacles and the first level (0-based; the HUD shows level + 1) they can appear on. Each one
## takes the place of an original obstacle of the same family: with `chance` on its first level, then +CHANCE_PER_LEVEL
## for every level after (the originals are rare in the rooms, so later levels lean more on the new types).
const CHANCE_PER_LEVEL := 0.1
const EXTRAS := {
	&"windmill": {"level": 1, "replaces": &"resin_wall", "chance": 0.5},
	&"drift_mine": {"level": 2, "replaces": &"ember_mine", "chance": 0.6},
	&"shutter_gate": {"level": 3, "replaces": &"slider_gate", "chance": 0.6},
	&"pulse_core": {"level": 4, "replaces": &"obsidian_slab", "chance": 0.6},
	&"heavy_pendulum": {"level": 5, "replaces": &"brass_pendulum", "chance": 0.7},
	# physics extras; "grow" replaces CHANCE_PER_LEVEL for originals that are everywhere in the rooms
	&"mirror_gem": {"level": 0, "replaces": &"frost_pane", "chance": 0.06, "grow": 0.01},
	&"hive": {"level": 0, "replaces": &"resin_wall", "chance": 0.4, "grow": 0.05},
	&"gravity_well": {"level": 0, "replaces": &"pulse_bloom", "chance": 0.2, "grow": 0.02},
	&"crusher": {"level": 1, "replaces": &"obsidian_slab", "chance": 0.85},
	&"spring_bell": {"level": 0, "replaces": &"brass_pendulum", "chance": 0.6},
}


## The archetype to actually build for a planned one on `level`: u in [0,1) is a deterministic random value, so the
## same seed always gives the same level. Extras of the same original share the range; if their chances add up to more than 1
## they are scaled down together, so none of them pushes another out.
static func swap_archetype(archetype: StringName, level: int, u: float) -> StringName:
	var ids: Array[StringName] = []
	var chances: Array[float] = []
	var total := 0.0
	for id in EXTRAS:
		var e: Dictionary = EXTRAS[id]
		if e.replaces == archetype and level >= int(e.level):
			var c := minf(1.0, float(e.chance) + float(e.get("grow", CHANCE_PER_LEVEL)) * float(level - int(e.level)))
			ids.append(id)
			chances.append(c)
			total += c
	var acc := 0.0
	for i in ids.size():
		acc += chances[i] / maxf(total, 1.0)
		if u < acc:
			return ids[i]
	return archetype


## Endless mode: a seed pod may turn into a power-up crystal. u in [0,1) is deterministic per pod.
static func swap_powerup(archetype: StringName, u: float) -> StringName:
	if archetype != &"seed_pod":
		return archetype
	if u < Config.POWERUP_CHANCE:
		return &"rush_crystal"
	if u < 2.0 * Config.POWERUP_CHANCE:
		return &"slow_crystal"
	return archetype


## Distance of the last checkpoint at or before `distance` (0 = none yet): the start of the current chamber.
static func checkpoint_at(distance: float) -> float:
	return floorf(maxf(distance, 0.0) / Config.CHECKPOINT_STEP) * Config.CHECKPOINT_STEP


## Highest flight speed on a level: what the ramp reaches at its end, up to the cap.
static func max_speed(level: int) -> float:
	return minf(Config.ENDLESS_BASE_SPEED + (level + 1) * Config.LEVEL_SPEED_STEP, Config.ENDLESS_MAX_SPEED)


## Row spacing multiplier: obstacles get denser every level, down to a floor.
static func gap_scale(level: int) -> float:
	return maxf(Config.LEVEL_GAP_MIN, 1.0 - level * Config.LEVEL_GAP_STEP)


## Hue rotation (0..1) applied to the whole environment palette on a level.
static func hue_shift(level: int) -> float:
	return fposmod(level * Config.LEVEL_HUE_STEP, 1.0)


## Rotates the hue of every Color value in a palette dictionary (non-colour entries are kept).
static func shift_palette(p: Dictionary, hue: float) -> Dictionary:
	if hue == 0.0:
		return p
	var out := {}
	for k in p:
		var v = p[k]
		if v is Color:
			var c: Color = v
			c.h = fposmod(c.h + hue, 1.0)
			out[k] = c
		else:
			out[k] = v
	return out
