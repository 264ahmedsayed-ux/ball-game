class_name AccuracyModel
extends RefCounted
## Accuracy: every fired spark is counted exactly once and resolves to HIT, MISS or VOID.
##  HIT  - it damaged or destroyed >= 1 obstacle (one hit however many obstacles it damaged).
##  VOID - it damaged nothing AND the target id captured at fire time was destroyed by a DIFFERENT
##         spark (or that spark's chain reaction) after this spark was fired. Capped per run.
##         A camera crash is not a spark: it never makes a shot void.
##  MISS - everything else that damaged nothing. Wall/floor bounces are not hits.
## accuracy_permille = hit * 1000 / max(1, resolved - void), resolved = hit + miss + void
## (equals fired - void once finalize() has resolved the sparks still in flight).

enum Result { NONE, HIT, MISS, VOID }

var fired := 0
var hit := 0
var miss := 0
var void_count := 0
var void_overflow := 0     # would-be void shots beyond the cap (counted as misses)

var _next_id := 1
var _seq := 0
var _sparks := {}          # id -> {target, fire_seq, damaged, result}
var _destroyed := {}       # uid -> {seq, by}


## Allocates and returns the spark id. target_id = aim-snap obstacle uid captured at fire time, or -1.
func on_fire(target_id: int) -> int:
	var id := _next_id
	_next_id += 1
	_seq += 1
	fired += 1
	_sparks[id] = {"target": target_id, "fire_seq": _seq, "damaged": false, "result": Result.NONE}
	return id


func on_damage(spark_id: int) -> void:
	var s: Dictionary = _sparks.get(spark_id, {})
	if s.is_empty() or s.result != Result.NONE:
		return
	s.damaged = true


## An obstacle was destroyed because of spark_id (directly or through its chain reaction).
func on_destroyed(uid: int, spark_id: int) -> void:
	if _destroyed.has(uid):
		return
	_seq += 1
	_destroyed[uid] = {"seq": _seq, "by": spark_id}


## The spark's life ended (expired, spent, out of range, run ended). Idempotent.
func on_finish(spark_id: int) -> Result:
	var s: Dictionary = _sparks.get(spark_id, {})
	if s.is_empty():
		return Result.NONE
	if s.result != Result.NONE:
		return s.result
	var r := Result.MISS
	if s.damaged:
		r = Result.HIT
		hit += 1
	else:
		var d: Dictionary = _destroyed.get(s.target, {}) if s.target >= 0 else {}
		if not d.is_empty() and d.by >= 0 and d.by != spark_id and d.seq > s.fire_seq:
			if void_count < StrategyTuning.VOID_CAP:
				r = Result.VOID
				void_count += 1
			else:
				void_overflow += 1
				miss += 1
		else:
			miss += 1
	s.result = r
	return r


## Resolve everything still in flight (end of run). Returns the number resolved.
func finalize() -> int:
	var n := 0
	for id in _sparks.keys():
		if _sparks[id].result == Result.NONE:
			on_finish(id)
			n += 1
	return n


func resolved() -> int:
	return hit + miss + void_count


func valid_shots() -> int:
	return resolved() - void_count


func accuracy_permille() -> int:
	return (hit * 1000) / maxi(1, valid_shots())


func unresolved_ids() -> Array:
	var out: Array = []
	for id in _sparks:
		if _sparks[id].result == Result.NONE:
			out.append(id)
	return out


func in_flight() -> int:
	return fired - resolved()
