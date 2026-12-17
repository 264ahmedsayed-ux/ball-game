extends RefCounted
## Step 6.1: the seed sets. TUNING seeds may be used to choose planner settings. HELD_OUT seeds must NOT be looked at
## until the settings are frozen (they are evaluated once, by phase4_planner_dump.gd with the set name "held").
const FROZEN: Array = [1, 2, 3, 21, 22, 100, 777, 12345]


static func tuning() -> Array:
	var out: Array = FROZEN.duplicate()
	for i in 104:
		out.append(10001 + 37 * i)
	return out


static func tune_small() -> Array:
	return tuning().slice(0, 56)


static func held_out() -> Array:
	var out: Array = []
	for i in 128:
		out.append(500009 + 7919 * i)
	return out


## FRESH independent set (Ember v2 candidate follow-up): never examined or used for tuning before the candidate
## settings were frozen. The earlier held_out() set stays recorded as already-seen (its Spindle block miss is a known failure).
static func fresh() -> Array:
	var out: Array = []
	for i in 128:
		out.append(900007 + 6151 * i)
	return out


## FRESH2 (shot-weight comparison) and FRESH3 (opener confirmation): independent sets, never used for tuning or inspected before
## the settings they evaluate were frozen.
static func fresh2() -> Array:
	var out: Array = []
	for i in 128:
		out.append(1300003 + 4513 * i)
	return out


static func fresh3() -> Array:
	var out: Array = []
	for i in 128:
		out.append(2100011 + 3571 * i)
	return out


## FRESH4 (final opener_affinity comparison 0 / 0.5 / 1.0): never used or inspected before the run.
static func fresh4() -> Array:
	var out: Array = []
	for i in 128:
		out.append(3100007 + 2903 * i)
	return out
