class_name RoomStreamer
extends RefCounted
## Endless mode "rooms": every level is a hand-built sequence of rooms (the Phase 4 chunks) chosen by the
## chunk planner from a per-level seed, instead of random rows. The planner is pure data, so the NEXT level
## is planned on a worker thread while you play (about 0.4 s of work) and is ready before you need it.
## If a level cannot be planned, `covers()` says so and the world falls back to the random-row generator.
##
## Chunk z is "metres ahead of the level start"; world z is -(level * LEVEL_LENGTH + z).

const Planner := preload("res://scripts/generation/chunk_planner.gd")
const PREFETCH_AT := 0.2        # start planning the next level this far (fraction) into the current one

# Godot 4.3 is not safe when two threads run the planner at once (script errors, then a crash), so planning
# is serialised here: whoever asks second waits.
static var _plan_lock := Mutex.new()

var field: ObstacleField
var base_seed := 0
var spawned := 0
var _plans := {}                # level -> {ok: bool, placed: Array (sorted by z)}
var _thread: Thread
var _thread_level := -1
var _stream_level := 0
var _idx := 0
var _category := {
	"mandatory": ObstacleDef.Category.MANDATORY, "optional": ObstacleDef.Category.OPTIONAL,
	"hazard": ObstacleDef.Category.HAZARD, "collectible": ObstacleDef.Category.COLLECTIBLE,
}


func setup(f: ObstacleField, seed_: int) -> void:
	field = f
	base_seed = seed_


static func level_seed(base: int, level: int) -> int:
	return posmod(hash(Vector2i(base, level)), 2147483647)


## Plans one level (pure: same base seed + level always gives the same rooms).
static func plan_level(base: int, level: int) -> Dictionary:
	_plan_lock.lock()
	var r: Dictionary = Planner.plan(level_seed(base, level), {})
	_plan_lock.unlock()
	if not r.get("ok", false):
		return {"ok": false, "placed": []}
	var placed: Array = (r.placed as Array).duplicate()
	placed.sort_custom(func(a, b): return float(a.z) < float(b.z))
	return {"ok": true, "placed": placed, "layout_hash": r.layout_hash, "ids": r.ids}


## Continue from a checkpoint: start streaming at this distance (earlier rooms are skipped).
func start_at(distance: float) -> void:
	_stream_level = LevelModel.level_of(distance)
	var plan := _get_plan(_stream_level)
	_idx = 0
	var placed: Array = plan.placed
	while _idx < placed.size() and _stream_level * Config.LEVEL_LENGTH + float(placed[_idx].z) < distance + 5.0:
		_idx += 1


## True if this world z belongs to a level that has a room plan (otherwise use the random rows).
func covers(z: float) -> bool:
	return _get_plan(LevelModel.level_of(-z)).ok


func update(cam_z: float) -> void:
	var dist := -cam_z
	_prefetch(dist)
	var ahead := dist + Config.VIEW_DIST
	while true:
		var plan := _get_plan(_stream_level)
		var base := _stream_level * Config.LEVEL_LENGTH
		var placed: Array = plan.placed
		while _idx < placed.size() and base + float(placed[_idx].z) <= ahead:
			_spawn(placed[_idx], base, _stream_level, _idx)
			_idx += 1
		if _idx >= placed.size() and ahead >= base + Config.LEVEL_LENGTH:
			_stream_level += 1
			_idx = 0
			continue
		break


func _spawn(p: Dictionary, base: float, level: int, index: int) -> void:
	var u := float(posmod(hash(Vector3i(base_seed, level, index)), 10007)) / 10007.0
	var id := LevelModel.swap_archetype(StringName(p.archetype), level, u)
	var u2 := float(posmod(hash(Vector3i(base_seed, level + 7919, index)), 10007)) / 10007.0
	id = LevelModel.swap_powerup(id, u2)
	field.spawn(id, float(p.x), float(p.y), -(base + float(p.z)), float(p.phase), int(p.tint),
		_category[String(p.category)])
	spawned += 1


## Starts planning the next level on a worker thread once the player is well into the current one.
func _prefetch(dist: float) -> void:
	var level := LevelModel.level_of(dist)
	var next := level + 1
	if _plans.has(next) or _thread != null:
		return
	if dist - level * Config.LEVEL_LENGTH < PREFETCH_AT * Config.LEVEL_LENGTH:
		return
	_thread_level = next
	_thread = Thread.new()
	_thread.start(plan_level.bind(base_seed, next))


func _get_plan(level: int) -> Dictionary:
	if _plans.has(level):
		return _plans[level]
	if _thread != null:
		var done: Dictionary = _thread.wait_to_finish()   # blocks only if it is not finished yet
		_plans[_thread_level] = done
		_thread = null
		if _plans.has(level):
			return _plans[level]
	_plans[level] = plan_level(base_seed, level)
	# older levels are never needed again
	for l in _plans.keys():
		if l < level - 1:
			_plans.erase(l)
	return _plans[level]


## Must be called before the owner goes away: a started thread has to be joined.
func shutdown() -> void:
	if _thread != null:
		_thread.wait_to_finish()
		_thread = null
