class_name Pacing
extends RefCounted
## Data-driven chamber pacing (Phase 3, G6). The ACTIVE profile `current` is the approved one;
## `legacy_25` reproduces the Phase 2.2 layouts (baseline_layouts.txt). Other profiles are PROPOSALS.
##  gap_scale[chamber]  multiplies the row spacing (same single random draw, so only z positions move)
##  last_margin         rows stop this many metres before the finish gate
##  weight[chamber]     {pattern fn name: multiplier} on the spawner's pattern weights
##  resin_pod[chamber]  multiplier on the chance (0.8) that a seed pod waits behind a resin wall (G6 "reward behind resin")

const PROFILES := {
	# Approved at Checkpoint 2: rows run to 10 m before the end (was 25), which gives chamber 4 its full length.
	&"current": {"gap_scale": [1.0, 1.0, 1.0, 1.0], "last_margin": 10.0, "weight": [{}, {}, {}, {}], "resin_pod": [1.0, 1.0, 1.0, 1.0]},
	&"legacy_25": {"gap_scale": [1.0, 1.0, 1.0, 1.0], "last_margin": 25.0, "weight": [{}, {}, {}, {}], "resin_pod": [1.0, 1.0, 1.0, 1.0]},
}
## Proposed profiles live in the study tool until approved (see tests/pacing_study.gd).
static var profiles := PROFILES.duplicate(true)
static var active: StringName = &"current"


static func _p() -> Dictionary:
	return profiles[active]


static func gap(base_gap: float, z: float) -> float:
	return base_gap * float(_p().gap_scale[EnvironmentArt.zone_index(z)])


static func last_margin() -> float:
	return float(_p().last_margin)


static func weight_mult(z: float, fn: StringName) -> float:
	return float(_p().weight[EnvironmentArt.zone_index(z)].get(fn, 1.0))


static func resin_pod_chance(z: float) -> float:
	return clampf(0.8 * float(_p().get("resin_pod", [1.0, 1.0, 1.0, 1.0])[EnvironmentArt.zone_index(z)]), 0.0, 1.0)
