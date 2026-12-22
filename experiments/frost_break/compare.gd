extends Node3D
## EXPERIMENT (Step 6.3): side-by-side comparison of Frost glass destruction.
##   A  the production path, unchanged: Fragments.shatter() with its own effects
##   B  large-piece fracture + secondary fragmentation (pane_break.gd)
## The scene runs the real main.tscn (same camera, lighting, sky, projectile, sound) with no level,
## standing still. Nothing in the game loads this scene.
##   godot --path <project> res://experiments/frost_break/compare.tscn
## Keys: 1 = A only, 2 = B only, 3 = side by side, SPACE = break, M = 8 panes at once, S = slow motion,
##       D = pane distance 10 m / 18 m.   User args: --auto (scripted demo, then quit), --shots=<dir>

const PaneBreak := preload("res://experiments/frost_break/pane_break.gd")

enum Mode { OLD, NEW, SIDE }
const SEED := 4242
const RESPAWN_S := 2.4

var main: Node
var breaker: Node3D
var mode := Mode.SIDE
var distance := 10.0
var slow := false
var panes: Array = []           # {o, new}
var interactive := true         # false when a test or benchmark drives the scene
var _owner := {}                # obstacle uid -> use approach B
var _respawn := -1.0
var _label: Label
var _tags: Array[Label] = []
var _rng := RandomNumberGenerator.new()
var _script_t := 0.0
var _script_i := 0
var _auto := false
var _shot_dir := ""


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a == "--auto":
			_auto = true
		elif a.begins_with("--shots="):
			_shot_dir = a.trim_prefix("--shots=")
	_rng.seed = SEED
	main = load("res://main.tscn").instantiate()
	main.fixed_seed = SEED
	add_child(main)
	main.menus.hide_menu()
	main.hud.visible = false
	for o in main.field.obstacles.duplicate():
		main.field.remove(o)
	main.projectiles.obstacle_hit.disconnect(main._on_ball_hit_obstacle)
	main.projectiles.obstacle_hit.connect(_on_hit)
	breaker = PaneBreak.new()
	add_child(breaker)
	breaker.setup()
	_build_labels()
	if _auto or _shot_dir != "":
		interactive = false
	reset_panes()
	if _shot_dir != "":
		_take_shots.call_deferred()


func _build_labels() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	_label = Label.new()
	_label.position = Vector2(24, 16)
	_label.add_theme_font_size_override("font_size", 22)
	layer.add_child(_label)
	for text in ["A  CURRENT", "B  PROPOSED"]:
		var l := Label.new()
		l.text = text
		l.add_theme_font_size_override("font_size", 34)
		layer.add_child(l)
		_tags.append(l)


func _refresh_labels() -> void:
	_label.text = "Frost destruction experiment  |  distance %d m%s\n1 A   2 B   3 both   SPACE break   M eight panes   D distance   S slow" \
		% [int(distance), "  |  SLOW MOTION" if slow else ""]
	var w := get_viewport().get_visible_rect().size.x
	_tags[0].visible = mode != Mode.NEW
	_tags[1].visible = mode != Mode.OLD
	_tags[0].position = Vector2(w * (0.27 if mode == Mode.SIDE else 0.5) - 100, 110)
	_tags[1].position = Vector2(w * (0.73 if mode == Mode.SIDE else 0.5) - 110, 110)


## Positions are identical for A and B; side by side mirrors them left and right of the centre.
func reset_panes(count := 1) -> void:
	for p in panes:
		if p.o.h_main >= 0:
			main.field.remove(p.o)
	panes.clear()
	_owner.clear()
	var spots: Array = []
	if count == 1:
		spots = [Vector2.ZERO]
	else:
		for i in count:
			var cols := int(ceil(count / 2.0))
			spots.append(Vector2((i % cols - (cols - 1) * 0.5) * 2.1, -1.05 if i < cols else 1.05))
	for s in spots:
		if mode == Mode.SIDE and count == 1:
			_add_pane(Vector2(-distance * 0.3, 0.0), false)
			_add_pane(Vector2(distance * 0.3, 0.0), true)
		else:
			_add_pane(s, mode == Mode.NEW)
	_respawn = -1.0
	_refresh_labels()


func _add_pane(at: Vector2, use_new: bool) -> void:
	var o = main.field.spawn(&"frost_pane", at.x, at.y, main.cam.position.z - distance, 0.0, 0)
	if o == null:
		return
	panes.append({"o": o, "new": use_new})
	_owner[o.get_instance_id()] = use_new


## Fires a real Ember Spark at each pane (same aim offset for A and B).
func fire(offset := Vector2(0.18, 0.12)) -> void:
	for p in panes:
		if p.o.h_main >= 0:
			var at := Vector3(p.o.pos.x + offset.x, p.o.pos.y + offset.y, p.o.z)
			main.projectiles.fire(main.cam, main.cam.unproject_position(at))


## Breaks every pane in the same frame, without projectiles (benchmark and multi-pane test).
func break_all(offset := Vector2(0.18, 0.12)) -> void:
	for p in panes.duplicate():
		var o = p.o
		if o.h_main >= 0:
			var hit := Vector3(o.pos.x + offset.x, o.pos.y + offset.y, o.z)
			main.projectiles.spark.impact(hit, main.projectiles._impact_tint(o), 0.8)
			_on_hit(o, Vector3(0, 0, -Config.BALL_SPEED), hit)


## Same event, same sounds, same camera trauma for both; only the destruction differs.
func _on_hit(o, impulse: Vector3, hit: Vector3) -> void:
	if o.h_main < 0 or not _owner.has(o.get_instance_id()):
		return
	main.field.hit(o, hit)
	if _owner[o.get_instance_id()]:
		_break_new(o, hit)
	else:
		main.fragments.shatter(o, impulse, hit)
	main.field.remove(o)
	main.trauma = minf(1.0, main.trauma + 0.12)
	_respawn = RESPAWN_S


func _break_new(o, hit: Vector3) -> void:
	var c := Vector3(o.pos.x, o.pos.y, o.z)
	main.sfx.play(main.sfx.snd_break["frost"], -2.0, _rng.randf_range(0.94, 1.06))
	breaker.spawn(c, hit, main.assets.glass_tints[o.tint])
	var fx = main.fx
	var front := hit + Vector3(0, 0, 0.12)
	fx.glow(front, Vector3.ZERO, Color(0.9, 0.98, 1.0), 1.3, 0.1, 0.0, 0.0, 0.3)
	fx.ring(front, Color(0.65, 0.92, 1.0), 0.15, 1.5, 0.22)
	for i in 4:
		fx.puff(c + Vector3(_rng.randf_range(-0.6, 0.6), _rng.randf_range(-0.6, 0.6), 0.0),
			Vector3(_rng.randf_range(-0.6, 0.6), _rng.randf_range(0.0, 0.7), _rng.randf_range(-0.6, 0.5)),
			Color(0.72, 0.9, 1.0, 0.32), 0.45, 1.4, _rng.randf_range(0.6, 0.9), -0.2, 2.5)
	for i in 10:
		var v := Vector3(_rng.randf_range(-1, 1), _rng.randf_range(-0.5, 1), _rng.randf_range(-0.2, 1)).normalized() * _rng.randf_range(2.0, 6.0)
		fx.streak(front, v, Color(0.75, 0.95, 1.0), 0.03, _rng.randf_range(0.15, 0.3), _rng.randf_range(0.2, 0.45), 6.0)


func _process(delta: float) -> void:
	delta = minf(delta, 0.05)
	main.projectiles.step(delta, main.cam)
	main.field.update(main.cam.position.z, main.t_total, delta)
	breaker.step(delta, main.cam.position.z)
	if _auto:
		_run_demo(delta)
	elif interactive and _respawn > 0.0:
		_respawn -= delta
		if _respawn <= 0.0:
			reset_panes()


func _unhandled_key_input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if k == null or not k.pressed or k.echo:
		return
	match k.keycode:
		KEY_1, KEY_2, KEY_3:
			mode = [Mode.OLD, Mode.NEW, Mode.SIDE][k.keycode - KEY_1]
			reset_panes()
		KEY_SPACE:
			if panes.all(func(p): return p.o.h_main < 0):
				reset_panes()
			fire()
		KEY_M:
			if mode == Mode.SIDE:
				mode = Mode.NEW
			reset_panes(8)
			break_all()
		KEY_D:
			distance = 18.0 if distance < 14.0 else 10.0
			reset_panes()
		KEY_S:
			slow = not slow
			Engine.time_scale = 0.2 if slow else 1.0
			_refresh_labels()


## Scripted demo for --write-movie captures: normal speed, slow motion, 18 m, eight panes each.
func _run_demo(delta: float) -> void:
	const STEPS := [
		[0.3, "reset", Mode.SIDE, 10.0, 1.0, 1], [0.8, "fire"], [3.0, "reset", Mode.SIDE, 10.0, 0.2, 1], [3.1, "fire"],
		[3.7, "reset", Mode.SIDE, 18.0, 1.0, 1], [4.2, "fire"], [6.3, "reset", Mode.OLD, 12.0, 1.0, 8], [6.7, "all"],
		[8.8, "reset", Mode.NEW, 12.0, 1.0, 8], [9.2, "all"], [11.4, "end"]]
	_script_t += delta          # game time: the slow-motion section lasts longer in the video
	while _script_i < STEPS.size() and _script_t >= STEPS[_script_i][0]:
		var s: Array = STEPS[_script_i]
		_script_i += 1
		match s[1]:
			"reset":
				mode = s[2]
				distance = s[3]
				slow = s[4] < 1.0
				Engine.time_scale = s[4]
				breaker.clear()
				reset_panes(s[5])
			"fire": fire()
			"all": break_all()
			"end": get_tree().quit()


## Stills at fixed game times after the break (run with --fixed-fps 60).
func _take_shots() -> void:
	DirAccess.make_dir_recursive_absolute(_shot_dir)
	for setup in [[10.0, 1, Mode.SIDE], [18.0, 1, Mode.SIDE], [12.0, 8, Mode.OLD], [12.0, 8, Mode.NEW]]:
		distance = setup[0]
		mode = setup[2]
		breaker.clear()
		reset_panes(setup[1])
		for i in 90:     # let the previous break finish
			await get_tree().process_frame
		var frame := 0
		var shots := {0: "0_intact", 2: "1_t033ms", 4: "2_t067ms", 9: "3_t150ms", 21: "4_t350ms", 48: "5_t800ms", 90: "6_t1500ms"}
		while frame <= 90:
			if shots.has(frame):
				await RenderingServer.frame_post_draw
				var tag := "side" if mode == Mode.SIDE else ("multi_old" if mode == Mode.OLD else "multi_new")
				get_viewport().get_texture().get_image().save_png("%s/%s_%dm_%s.png" % [_shot_dir, tag, int(distance), shots[frame]])
			if frame == 1:
				break_all()
			await get_tree().process_frame
			frame += 1
	get_tree().quit()
