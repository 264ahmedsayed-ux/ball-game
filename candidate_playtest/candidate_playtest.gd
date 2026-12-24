extends Node
## CANDIDATE PLAYTEST ENVIRONMENT (Phase 4, Step 6.2). ISOLATED: nothing in the game references this file.
##
## Plays the real game (main.tscn: camera, controls, collision, projectiles, HUD, pause, restart, win, lose) with a level
## from the Ember Library Version 2 CANDIDATE planner instead of the Phase 3 rows. Production files are not modified:
## after main.tscn has built itself, this wrapper (a) switches Phase 3 row streaming off through World's public
## `generator_version` field, (b) clears the rows Phase 3 spawned for the menu and (c) spawns the planned obstacles through
## the game's own ObstacleField.spawn(). A human then plays it with the normal controls.
##
## mode "candidate" (candidate_playtest.tscn): candidate planner level for the chosen seed.
## mode "phase3"    (phase3_baseline.tscn):    the unchanged Phase 3 generator with the same fixed seed, same banner and logging,
##                                              so a baseline run can be compared with a candidate run.
##
## Launch (window, not headless):
##   Godot --path <project> res://candidate_playtest/candidate_playtest.tscn -- --seed=21
## Without --seed a seed picker is shown. F2 returns to the picker. Restart (pause menu) reloads the same seed.
##
## Logging is READ-ONLY: it samples a few public counters once per frame, buffers events in memory and writes the
## files (user://candidate_runs/) only when a run ends or is left. It never calls into the game.

const Planner := preload("res://scripts/generation/chunk_planner.gd")
const Schema := preload("res://scripts/generation/chunk_schema.gd")
const GeneratorSelect := preload("res://scripts/generation/generator_select.gd")
const MAIN_SCENE := "res://main.tscn"

const CHAMBER_NAMES := ["EMBER", "TIDE", "SPINDLE", "SPIRE"]
const CATS := {"mandatory": 0, "optional": 1, "hazard": 2, "collectible": 3}
## Recommended seeds (see docs/PLAYTEST_PROTOCOL.md for what each one contains).
const RECOMMENDED_SEEDS := [1, 2, 3, 21, 22, 100, 777, 12345, 3131940, 3372889]
const STATE_PLAYING := 1
const STATE_OVER := 3

@export var mode := "candidate"   # "candidate" | "phase3"

## Persist across reload_current_scene (Restart / change seed): static variables live with the script, not the scene.
static var seed_value := -1
static var args_applied := false
static var attempt_counter := 0
## Test knobs (defaults are the shipping behaviour).
static var log_dir := "user://candidate_runs"
static var logging_enabled := true
static var test_prefill := 0          # spawn this many extra frost panes first, to force a full batch (spawn-integrity test)
static var test_skip_args := false    # tests: ignore the command line

var main: Node = null
var plan: Dictionary = {}
var integrity: Dictionary = {}
var refused := false
var problems: Array = []

var _layer: CanvasLayer
var _banner_bg: ColorRect
var _banner_label: Label
var _banner_text := ""
var _frame := 0
var _planned_ids := {}
var _violation := ""
# --- run log (memory only until the run ends)
var _started := false
var _finalized := false
var _t0_msec := 0
var _last_dist := 0.0
var _cur_chamber := -1
var _last_fired := 0
var _last_hit := 0
var _last_miss := 0
var _last_crashes := 0
var _chambers: Array = []
var _crash_events: Array = []
var _attempt := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if not args_applied and not test_skip_args:
		args_applied = true
		for a in OS.get_cmdline_user_args():
			if a.begins_with("--seed="):
				var v := String(a).trim_prefix("--seed=")
				if v.is_valid_int() and int(v) >= 0:
					seed_value = int(v)
	if seed_value < 0:
		_show_picker()
		return
	_start_run()


# ------------------------------------------------------------------ seed picker

func _show_picker() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 100
	add_child(layer)
	var bg := ColorRect.new()
	bg.color = Color(0.04, 0.02, 0.10) if mode == "candidate" else Color(0.02, 0.08, 0.05)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(bg)
	var holder := CenterContainer.new()
	holder.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(holder)
	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(900, 0)
	box.add_theme_constant_override("separation", 12)
	holder.add_child(box)
	box.add_child(_label(_title_text(), 30, Color(1.0, 0.45, 0.9) if mode == "candidate" else Color(0.5, 1.0, 0.6)))
	box.add_child(_label("Full runs only. Normal controls: tap / click to fire, Esc to pause. F2 = change seed.\n"
		+ "Restart (pause menu) replays the SAME seed. Same seed = same level, every time.", 18, Color(0.9, 0.9, 0.95)))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	box.add_child(row)
	var edit := LineEdit.new()
	edit.name = "SeedEdit"
	edit.placeholder_text = "seed (a whole number >= 0)"
	edit.custom_minimum_size = Vector2(360, 48)
	edit.add_theme_font_size_override("font_size", 24)
	row.add_child(edit)
	var start := Button.new()
	start.name = "StartButton"
	start.text = "Start run"
	start.custom_minimum_size = Vector2(180, 48)
	start.add_theme_font_size_override("font_size", 24)
	row.add_child(start)
	var msg := _label("", 18, Color(1.0, 0.5, 0.5))
	box.add_child(msg)
	var go := func() -> void:
		var t := edit.text.strip_edges()
		if not t.is_valid_int() or int(t) < 0:
			msg.text = "Enter a whole number, 0 or more."
			return
		seed_value = int(t)
		get_tree().reload_current_scene()
	start.pressed.connect(go)
	edit.text_submitted.connect(func(_t: String) -> void: go.call())
	box.add_child(_label("Recommended seeds:", 20, Color(1, 1, 1)))
	var grid := GridContainer.new()
	grid.columns = 5
	grid.add_theme_constant_override("h_separation", 8)
	box.add_child(grid)
	for s in RECOMMENDED_SEEDS:
		var b := Button.new()
		b.text = str(s)
		b.custom_minimum_size = Vector2(160, 44)
		b.add_theme_font_size_override("font_size", 22)
		b.pressed.connect(func() -> void:
			seed_value = int(s)
			get_tree().reload_current_scene())
		grid.add_child(b)
	box.add_child(_label("Run logs are written to:\n" + ProjectSettings.globalize_path(log_dir), 16, Color(0.7, 0.75, 0.85)))
	var quit := Button.new()
	quit.text = "Quit"
	quit.custom_minimum_size = Vector2(120, 40)
	quit.pressed.connect(func() -> void: get_tree().quit())
	box.add_child(quit)
	DisplayServer.window_set_title(_title_text())
	edit.grab_focus()


func _title_text() -> String:
	if mode == "candidate":
		return "CANDIDATE TEST - Ember Library V2 (NOT the Phase 3 game)"
	return "PHASE 3 BASELINE (production generator, fixed seed)"


func _label(text: String, size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(880, 0)
	return l


# ------------------------------------------------------------------ run setup

func _start_run() -> void:
	attempt_counter += 1
	_attempt = attempt_counter
	problems = []
	if mode == "candidate":
		plan = Planner.plan_candidate(seed_value)
		if not plan.ok:
			_refuse(["the candidate planner could not make a level for seed %d: %s" % [seed_value, str(plan.error)]])
			return
	var packed: PackedScene = load(MAIN_SCENE)
	main = packed.instantiate()
	main.fixed_seed = seed_value        # reproducible scenery / cosmetic randomness; the level itself is fixed by the plan
	main.process_mode = Node.PROCESS_MODE_PAUSABLE   # as in the real game: this wrapper is ALWAYS, the game must still pause
	main.endless = false                 # both playtest modes are the single 500 m level: no endless room streaming
	add_child(main)                      # main._ready runs here (Phase 3 builds its world and first rows)
	integrity = {"mode": mode, "seed": seed_value, "production_generator": int(main.generator_version),
		"phase3_expected": int(GeneratorSelect.PHASE3)}
	if mode == "candidate":
		_setup_candidate()
	else:
		if int(main.generator_version) != GeneratorSelect.PHASE3:
			problems.append("the production generator is not Phase 3 (version %d)" % int(main.generator_version))
		integrity["ok"] = problems.is_empty()
	if not problems.is_empty():
		_refuse(problems)
		return
	_build_banner()
	DisplayServer.window_set_title(_title_text() + "  |  seed %d" % seed_value)
	_chambers = []
	for c in 4:
		_chambers.append({"name": CHAMBER_NAMES[c], "fired": 0, "hit": 0, "miss": 0, "crashes": 0, "sparks_on_entry": -1, "entered_at_m": -1.0})
	_update_banner(true)
	print("playtest: mode=%s seed=%d layout=%s spawn_hash=%s attempt=%d" % [mode, seed_value, str(plan.get("layout_hash", "n/a")).substr(0, 12), str(integrity.get("spawn_hash", "n/a")).substr(0, 12), _attempt])


func _setup_candidate() -> void:
	var field = main.field
	var dropped_before: int = int(field.dropped_total)
	if int(main.generator_version) != GeneratorSelect.PHASE3:
		problems.append("the production generator is not Phase 3 (version %d); the wrapper only builds on the unmodified Phase 3 game" % int(main.generator_version))
		return
	# (a) Phase 3 row streaming off (World only spawns rows while generator_version == PHASE3)
	main.world.generator_version = 0
	# (b) remove the rows Phase 3 spawned behind the menu
	for o in field.obstacles.duplicate():
		field.remove(o)
	for i in test_prefill:
		field.spawn(&"frost_pane", 0.0, 0.0, -900.0 - float(i), 0.0, 0, 1)
	# (c) the planned obstacles, through the game's own field
	var spawned: Array = []
	for e in plan.placed:
		var cat: int = int(CATS.get(str(e.get("category", "")), -1))
		var o = field.spawn(StringName(e.archetype), float(e.x), float(e.y), -float(e.z), float(e.phase), maxi(0, int(e.tint)), cat)
		if o == null:
			problems.append("obstacle '%s' of chunk '%s' (x %.2f, y %.2f, z %.2f) was dropped by the game's field (its batch is full)" % [
				str(e.archetype), str(e.get("chunk", "?")), float(e.x), float(e.y), float(e.z)])
		else:
			spawned.append(o)
	var dropped: int = int(field.dropped_total) - dropped_before
	if dropped != 0 and problems.is_empty():
		problems.append("the game's field reports %d dropped spawns" % dropped)
	problems.append_array(verify_spawn(plan.placed, spawned, field.obstacles, test_prefill))
	integrity["planned"] = plan.placed.size()
	integrity["spawned"] = spawned.size()
	integrity["dropped"] = dropped
	integrity["phase3_spawning_off"] = int(main.world.generator_version) != GeneratorSelect.PHASE3
	integrity["layout_hash"] = str(plan.layout_hash)
	integrity["plan_hash"] = str(plan.plan_hash)
	integrity["spawn_hash"] = spawn_hash(spawned)
	integrity["ok"] = problems.is_empty()
	_planned_ids = {}
	for o in spawned:
		_planned_ids[o.get_instance_id()] = true
	if not integrity.phase3_spawning_off:
		problems.append("Phase 3 spawning could not be switched off")
		integrity["ok"] = false


## Pure check (unit-tested). Returns one exact sentence per problem; empty = the spawned set is exactly the plan.
static func verify_spawn(placed: Array, spawned: Array, field_obstacles: Array, extra_allowed := 0) -> Array:
	var out: Array = []
	if spawned.size() != placed.size():
		out.append("%d obstacles were planned but %d were spawned (%d missing)" % [placed.size(), spawned.size(), placed.size() - spawned.size()])
	var seen := {}
	for o in field_obstacles:
		var id: int = o.get_instance_id()
		seen[id] = int(seen.get(id, 0)) + 1
	for id in seen:
		if int(seen[id]) > 1:
			out.append("an obstacle (instance %d) is in the field %d times (duplicate)" % [id, seen[id]])
	var spawned_ids := {}
	for o in spawned:
		spawned_ids[o.get_instance_id()] = true
	for o in spawned:
		if not seen.has(o.get_instance_id()):
			out.append("a spawned obstacle (%s at z %.2f) is not in the field (missing)" % [str(o.def.id), float(o.z)])
	var extras := 0
	for id in seen:
		if not spawned_ids.has(id):
			extras += 1
	if extras != extra_allowed:
		out.append("%d unplanned obstacles are in the field (expected %d)" % [extras, extra_allowed])
	var n := mini(placed.size(), spawned.size())
	for i in n:
		var e: Dictionary = placed[i]
		var o = spawned[i]
		if str(o.def.id) != str(e.archetype) or absf(float(o.z) + float(e.z)) > 0.01 or absf(float(o.base.x) - float(e.x)) > 0.01 or absf(float(o.base.y) - float(e.y)) > 0.01:
			out.append("planned obstacle %d (%s, chunk %s) was spawned differently (%s at z %.2f)" % [i, str(e.archetype), str(e.get("chunk", "?")), str(o.def.id), float(o.z)])
			break
	return out


## Order-independent fingerprint of what the game's field actually holds.
static func spawn_hash(spawned: Array) -> String:
	var lines: Array = []
	for o in spawned:
		lines.append("%s|%.3f|%.3f|%.3f|%.3f|%d|%d" % [str(o.def.id), float(o.base.x), float(o.base.y), float(o.z), float(o.phase), int(o.tint), int(o.category)])
	lines.sort()
	return "\n".join(PackedStringArray(lines)).sha256_text()


func _refuse(list: Array) -> void:
	refused = true
	problems = list.duplicate()
	if main != null and is_instance_valid(main):
		remove_child(main)
		main.free()
		main = null
	var layer := CanvasLayer.new()
	layer.layer = 100
	add_child(layer)
	var bg := ColorRect.new()
	bg.color = Color(0.25, 0.02, 0.04)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(bg)
	var text := "RUN REFUSED - the candidate level did not pass the spawn-integrity check (seed %d)\n\n" % seed_value
	for p in list.slice(0, 6):
		text += "- %s\n" % str(p)
	if list.size() > 6:
		text += "- ... and %d more (all are written to the console)\n" % (list.size() - 6)
	text += "\nNothing was played. Press F2 to choose another seed."
	var l := _label(text, 24, Color(1, 0.85, 0.85))
	l.set_anchors_preset(Control.PRESET_FULL_RECT)
	l.offset_left = 60
	l.offset_top = 60
	l.offset_right = -60
	layer.add_child(l)
	push_error("candidate playtest refused:\n  " + "\n  ".join(PackedStringArray(list)))
	DisplayServer.window_set_title("CANDIDATE TEST - RUN REFUSED")


# ------------------------------------------------------------------ banner (always visible, ignores the mouse)

func _build_banner() -> void:
	_layer = CanvasLayer.new()
	_layer.layer = 128
	_layer.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_layer)
	_banner_bg = ColorRect.new()
	_banner_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_banner_bg.anchor_left = 0.0
	_banner_bg.anchor_right = 1.0
	_banner_bg.anchor_top = 1.0
	_banner_bg.anchor_bottom = 1.0
	_banner_bg.offset_top = -50.0
	_banner_bg.offset_bottom = 0.0
	_layer.add_child(_banner_bg)
	_banner_label = Label.new()
	_banner_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_banner_label.set_anchors_preset(Control.PRESET_FULL_RECT)
	_banner_label.offset_left = 10.0
	_banner_label.add_theme_font_size_override("font_size", 15)
	_banner_label.add_theme_color_override("font_color", Color(1, 1, 1))
	_banner_bg.add_child(_banner_label)


func banner_text() -> String:
	var dist := 0.0
	if main != null and is_instance_valid(main):
		dist = maxf(0.0, -main.cam.position.z)
	var ch := clampi(Schema.chamber_of(minf(dist + 0.01, 499.0)), 0, 3) if dist >= 30.0 else 0
	var head := ""
	if mode == "candidate":
		head = "CANDIDATE TEST - NOT THE PHASE 3 GAME | Ember Library V2 (%d chunks), generator v2 (chunk planner) | seed %d | layout %s" % [
			Planner.candidate_pool().size(), seed_value, str(plan.get("layout_hash", "")).substr(0, 12)]
	else:
		head = "PHASE 3 BASELINE | production generator (Phase 3) | fixed seed %d" % seed_value
	var live := "chamber %s | %d m | attempt %d | F2: change seed | pause menu > Restart: same seed | logs: user://candidate_runs" % [CHAMBER_NAMES[ch], int(dist), _attempt]
	if _violation != "":
		live = "!!! %s !!!" % _violation
	return head + "\n" + live


func _update_banner(force := false) -> void:
	if _banner_label == null:
		return
	var t := banner_text()
	if force or t != _banner_text:
		_banner_text = t
		_banner_label.text = t
		var col := Color(0.55, 0.04, 0.45, 0.86) if mode == "candidate" else Color(0.04, 0.38, 0.16, 0.86)
		if _violation != "":
			col = Color(0.75, 0.02, 0.02, 0.92)
		_banner_bg.color = col


# ------------------------------------------------------------------ per-frame read-only sampling

func _process(_delta: float) -> void:
	if main == null or refused or not is_instance_valid(main):
		return
	_frame += 1
	if _frame % 6 == 0:
		_update_banner()
	if mode == "candidate" and _frame % 60 == 0 and _violation == "":
		for o in main.field.obstacles:
			if not _planned_ids.has(o.get_instance_id()):
				_violation = "UNPLANNED OBSTACLE IN THE FIELD - this level is not the candidate plan"
				_update_banner(true)
				break
	if not logging_enabled or _finalized:
		return
	var state: int = int(main.state)
	var dist: float = maxf(0.0, -main.cam.position.z)
	if state == STATE_PLAYING and not _started:
		_started = true
		_t0_msec = Time.get_ticks_msec()
		_last_dist = dist
		_last_fired = int(main.strategy.accuracy.fired)
		_last_hit = int(main.strategy.accuracy.hit)
		_last_miss = int(main.strategy.accuracy.miss)
		_last_crashes = int(main.strategy.combo.crashes)
	if not _started:
		return
	var ch := clampi(Schema.chamber_of(minf(dist + 0.01, 499.0)), 0, 3) if dist >= 30.0 else -1
	if ch != _cur_chamber and ch >= 0:
		_cur_chamber = ch
		_chambers[ch].sparks_on_entry = int(main.balls_left)
		_chambers[ch].entered_at_m = snappedf(dist, 0.1)
	var cc := maxi(_cur_chamber, 0)
	var fired: int = int(main.strategy.accuracy.fired)
	var hit: int = int(main.strategy.accuracy.hit)
	var miss: int = int(main.strategy.accuracy.miss)
	var crashes: int = int(main.strategy.combo.crashes)
	_chambers[cc].fired += fired - _last_fired
	_chambers[cc].hit += hit - _last_hit
	_chambers[cc].miss += miss - _last_miss
	if crashes > _last_crashes:
		for k in crashes - _last_crashes:
			_crash_events.append(_crash_event(dist, cc))
		_chambers[cc].crashes += crashes - _last_crashes
	_last_fired = fired
	_last_hit = hit
	_last_miss = miss
	_last_crashes = crashes
	_last_dist = dist
	if state == STATE_OVER:
		_finalize("win" if dist >= 499.5 else "lose")


## Nearest planned obstacle around the point where the crash was noticed (the crashed obstacle is already gone).
func _crash_event(dist: float, chamber: int) -> Dictionary:
	var ev := {"distance_m": snappedf(dist, 0.1), "chamber": CHAMBER_NAMES[chamber], "sparks_left": int(main.balls_left), "nearest_chunk": "", "nearest_obstacle": ""}
	if mode == "candidate":
		var best := 1e9
		for e in plan.placed:
			var dz := absf(float(e.z) - dist)
			if float(e.z) > _last_dist - 2.0 and float(e.z) < dist + 4.0 and dz < best and str(e.get("category", "")) in ["mandatory", "hazard"]:
				best = dz
				ev.nearest_chunk = str(e.get("chunk", ""))
				ev.nearest_obstacle = "%s z=%.1f x=%.1f" % [str(e.archetype), float(e.z), float(e.x)]
	return ev


func _finalize(outcome: String) -> void:
	if _finalized or not _started:
		return
	_finalized = true
	var dist: float = maxf(0.0, -main.cam.position.z)
	var acc = main.strategy.accuracy
	var rec := {
		"timestamp": Time.get_datetime_string_from_system(false, true),
		"mode": mode, "seed": seed_value, "attempt": _attempt,
		"layout_hash": str(plan.get("layout_hash", "n/a")), "spawn_hash": str(integrity.get("spawn_hash", "n/a")),
		"plan_hash": str(plan.get("plan_hash", "n/a")),
		"generator": ("candidate planner v2 (Ember Library V2), config " + JSON.stringify(plan.get("config", {}))) if mode == "candidate" else "Phase 3 (production)",
		"outcome": outcome, "distance_m": snappedf(minf(dist, 500.0), 0.1),
		"duration_s": snappedf(float(Time.get_ticks_msec() - _t0_msec) / 1000.0, 0.1),
		"shots_fired": int(acc.fired), "hits": int(acc.hit), "misses": int(acc.miss), "void_shots": int(acc.void_count),
		"sparks_left": int(main.balls_left), "crashes": int(main.strategy.combo.crashes), "points": int(main.strategy.points),
		"chunk_ids": ",".join(PackedStringArray(plan.get("ids", []))) if mode == "candidate" else "",
		"per_chamber": _chambers, "crash_events": _crash_events,
		"integrity": integrity,
	}
	_write_log(rec)


func _write_log(rec: Dictionary) -> void:
	DirAccess.make_dir_recursive_absolute(log_dir)
	var stamp := String(rec.timestamp).replace(":", "").replace("-", "").replace("T", "_")
	var jf := FileAccess.open("%s/run_%s_%s_seed%d_a%d.json" % [log_dir, stamp, mode, seed_value, _attempt], FileAccess.WRITE)
	if jf != null:
		jf.store_string(JSON.stringify(rec, "  "))
		jf.close()
	var csv_path := "%s/runs.csv" % log_dir
	var is_new := not FileAccess.file_exists(csv_path)
	var cf := FileAccess.open(csv_path, FileAccess.READ_WRITE if not is_new else FileAccess.WRITE)
	if cf == null:
		return
	if not is_new:
		cf.seek_end()
	else:
		cf.store_line("timestamp,mode,seed,attempt,outcome,distance_m,duration_s,shots_fired,hits,misses,void_shots,sparks_left,crashes,points,layout_hash,spawn_hash,chunk_ids,crash_chunks,sparks_on_entry_ember,sparks_on_entry_tide,sparks_on_entry_spindle,sparks_on_entry_spire")
	var crash_chunks: Array = []
	for e in rec.crash_events:
		crash_chunks.append("%s@%sm" % [str(e.nearest_chunk), str(e.distance_m)])
	var pc: Array = rec.per_chamber
	cf.store_line(",".join(PackedStringArray([str(rec.timestamp), str(rec.mode), str(rec.seed), str(rec.attempt), str(rec.outcome), str(rec.distance_m), str(rec.duration_s),
		str(rec.shots_fired), str(rec.hits), str(rec.misses), str(rec.void_shots), str(rec.sparks_left), str(rec.crashes), str(rec.points),
		str(rec.layout_hash), str(rec.spawn_hash), "\"%s\"" % str(rec.chunk_ids), "\"%s\"" % ";".join(PackedStringArray(crash_chunks)),
		str(pc[0].sparks_on_entry), str(pc[1].sparks_on_entry), str(pc[2].sparks_on_entry), str(pc[3].sparks_on_entry)])))
	cf.close()


func _exit_tree() -> void:
	# Leaving mid-run (Restart, F2, closing the window): log it as an abandoned attempt.
	if main != null and is_instance_valid(main) and _started and not _finalized and logging_enabled:
		_finalize("abandoned")


func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F2:
		seed_value = -1
		get_tree().paused = false
		get_tree().reload_current_scene()
		get_viewport().set_input_as_handled()
