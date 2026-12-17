extends RefCounted
## Phase 4 chunk format, Step 4: BUDGETS.
##
## Per-chamber targets are the Phase 3 eight-seed means from phase4_measurement/TABLES.md, computed
## exactly from the per-seed table (the report rounds Tide Gallery obstacles to 29.2 and the proposal to
## 29.3; the exact mean is 29.25). They are DATA: changing one is a budget change and needs approval.
##
## Tolerance (approved): +-15 percent applies to the EIGHT-SEED AVERAGE of a chamber, never to a single
## seed. Per-seed values are reported (min / max / worst deviation) but never fail the check.

const Schema := preload("res://scripts/generation/chunk_schema.gd")

const TOLERANCE := 0.15
const SEED_COUNT := 8
const CHAMBER_NAMES: Array[String] = ["Ember Hall", "Tide Gallery", "Spindle Vault", "Hollow Spire"]

## Metrics that are ENFORCED on the eight-seed average.
const ENFORCED: Array[String] = ["total", "mandatory_hazard", "base_points", "required_shots", "pods"]
## Metrics that are measured and reported, with no tolerance gate (filler has a hard cap below).
const REPORTED: Array[String] = ["optional", "filler"]

const TARGETS: Array = [
	{"total": 29.5,   "mandatory_hazard": 6.625, "base_points": 337.5,   "required_shots": 6.625,  "pods": 4.875, "optional": 18.0,   "filler": 12.8},
	{"total": 29.25,  "mandatory_hazard": 7.875, "base_points": 359.375, "required_shots": 10.375, "pods": 7.375, "optional": 14.0,   "filler": 10.2},
	{"total": 28.875, "mandatory_hazard": 8.5,   "base_points": 376.25,  "required_shots": 11.625, "pods": 6.5,   "optional": 13.875, "filler": 8.4},
	{"total": 26.75,  "mandatory_hazard": 7.5,   "base_points": 336.875, "required_shots": 10.375, "pods": 5.875, "optional": 13.375, "filler": 9.8},
]

## Hard cap on filler panes (optional frost panes) in one chamber, any seed. PROPOSED: ceil(1.5 x the
## Phase 3 chamber mean). Phase 3 itself reached 23 / 23 / 31 / 20 (seed 100 rolled 73 over a level, KI-9).
const FILLER_CAP: Array[int] = [20, 16, 13, 15]

## Difficulty band of chunks allowed in each chamber (rising). PROPOSED, provisional until Step 5.
const DIFFICULTY_BAND: Array = [[1, 2], [1, 3], [2, 4], [3, 5]]

## A single chunk may carry at most this multiple of its length-proportional share of a chamber budget.
## PROPOSED: stops one chunk from spending a whole chamber's budget; the aggregate check does the fine work.
const CHUNK_SHARE_CEILING := 2.0
const CEILING_METRICS: Array[String] = ["total", "mandatory_hazard", "base_points", "required_shots", "pods"]


static func target(chamber: int, metric: String) -> float:
	return float(TARGETS[chamber][metric])


## Per-metre budget density of a chamber (target / 125 m).
static func share(chamber: int, metric: String, length: float) -> float:
	return target(chamber, metric) * length / Schema.CHAMBER_LEN


static func within_tolerance(value: float, tgt: float, tol: float = TOLERANCE) -> bool:
	return absf(value - tgt) <= tgt * tol + 1e-9


static func deviation(value: float, tgt: float) -> float:
	return (value - tgt) / tgt


## Chunk-level budget check. `chambers` is the set the chunk is allowed in; the ceiling is evaluated
## against every one of them and the MOST permissive target applies (a chunk is only wrong if it is
## too big for every chamber it could be placed in). Returns [] or a list of {metric, value, ceiling}.
static func chunk_ceiling_violations(stats: Dictionary, length: float, chambers: Array) -> Array:
	var out := []
	for m in CEILING_METRICS:
		var best := 0.0
		for c in chambers:
			best = maxf(best, share(int(c), m, length) * CHUNK_SHARE_CEILING)
		# a chunk always may hold at least one of anything: never ceil below the smallest meaningful unit
		best = maxf(best, 3.0 if m == "required_shots" else 1.0)
		if float(stats[m]) > best + 1e-9:
			out.append({"metric": m, "value": float(stats[m]), "ceiling": best})
	return out


## Eight-seed aggregate check. `per_seed` = Array (one entry per seed) of Array (one entry per chamber)
## of stats Dictionaries (as produced by ChunkFormat.stats). Returns:
##   {ok, seeds, chambers: [{chamber, metrics: {metric: {mean, target, deviation, ok, enforced, min, max, worst_seed_dev}}}], issues}
## Only the enforced metrics decide `ok`, and only on the MEAN.
static func aggregate(per_seed: Array, require_seeds: int = SEED_COUNT, tol: float = TOLERANCE) -> Dictionary:
	var result := {"ok": true, "seeds": per_seed.size(), "chambers": [], "issues": []}
	if per_seed.size() != require_seeds:
		result.ok = false
		result.issues.append({"code": "seed_count", "msg": "aggregate needs %d seeds, got %d" % [require_seeds, per_seed.size()]})
		return result
	for c in Schema.CHAMBER_COUNT:
		var entry := {"chamber": c, "name": CHAMBER_NAMES[c], "metrics": {}}
		for m in ENFORCED + REPORTED:
			var vals: Array = []
			for s in per_seed:
				if (s as Array).size() != Schema.CHAMBER_COUNT:
					result.ok = false
					result.issues.append({"code": "chamber_count", "msg": "each seed needs %d chambers" % Schema.CHAMBER_COUNT})
					return result
				vals.append(float(s[c][m]))
			var sum := 0.0
			var lo := INF
			var hi := -INF
			for v in vals:
				sum += v
				lo = minf(lo, v)
				hi = maxf(hi, v)
			var mean := sum / vals.size()
			var tgt := target(c, m)
			var enforced := m in ENFORCED
			var good := within_tolerance(mean, tgt, tol)
			var worst := 0.0
			for v in vals:
				worst = maxf(worst, absf(deviation(v, tgt)))
			entry.metrics[m] = {"mean": mean, "target": tgt, "deviation": deviation(mean, tgt), "ok": good,
				"enforced": enforced, "min": lo, "max": hi, "worst_seed_dev": worst}
			if enforced and not good:
				result.ok = false
				result.issues.append({"code": "budget_average", "chamber": c, "metric": m, "mean": mean, "target": tgt})
		result.chambers.append(entry)
	return result
