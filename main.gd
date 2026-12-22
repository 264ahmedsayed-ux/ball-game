extends Node3D
## Prism Drift (working title: Glass Rush) - orchestrator.
## Wires the modules together and owns game state.
## Modules: scripts/core (Config, GameAssets, InstanceBatch), scripts/world (World, RingField),
## scripts/obstacles (defs, Obstacle, ObstacleField, spawner), scripts/entities (Projectiles,
## Fragments), scripts/audio (Sfx), scripts/ui (Hud).

const MAX_DELTA := 0.05
const BASE_HFOV := 86.0   # horizontal field of view; constant across aspect ratios (KEEP_WIDTH)
const GeneratorSelect := preload("res://scripts/generation/generator_select.gd")

enum State { MENU, PLAYING, PAUSED, OVER }

## Set by Restart so the game starts immediately after the scene reloads.
static var skip_menu := false
## Tests and tools set this before adding the node to start without the menu.
var autostart := false
## Tests set a fixed seed (>= 0) for reproducible runs; -1 means random.
var fixed_seed := -1
## Level generator to use (see GeneratorSelect). Release builds always end up on Phase 3.
var generator_version := GeneratorSelect.DEFAULT
var state := State.MENU
var game_over: bool:
	get: return state == State.OVER

var t_total := 0.0
var speed_mul := 1.0
var trauma := 0.0              # camera shake amount 0..1
var travelled := 0.0
var speed := Config.BASE_SPEED
var balls_left := Config.START_BALLS
var score := 0
var strategy := StrategyState.new()   # Phase 3: combo / accuracy / recovery / material rules (pure logic)
var shield := ShieldModel.new()       # absorbs one crash; granted when the combo reaches SHIELD_COMBO_MULT
var _debug_timer := 0.0

var cam: Camera3D
var rng := RandomNumberGenerator.new()          # gameplay/cosmetic randomness (shake, fragments, ...)
var level_rng := RandomNumberGenerator.new()    # level generation ONLY: a seed always gives the same level
var assets: GameAssets
var sfx: Sfx
var world: World
var field: ObstacleField
var fragments: Fragments
var fx: Fx
var environment: Environment
var _announced_zone := -1
var projectiles: Projectiles
var hud: Hud
var menus: MenuLayer
var light: DirectionalLight3D


## Refused generator selection: say so in the window. Nothing else is built (no fallback to Phase 3).
func _show_generator_problem(text: String) -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var bg := ColorRect.new()
	bg.color = Color(0.05, 0.05, 0.08)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(bg)
	var label := Label.new()
	label.name = "GeneratorProblem"
	label.text = text
	label.add_theme_font_size_override("font_size", 36)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(label)


func _ready() -> void:
	generator_version = GeneratorSelect.resolve(generator_version, OS.get_cmdline_user_args(), OS.is_debug_build())
	var generator_problem := GeneratorSelect.problem(generator_version)
	if generator_problem != "":
		push_error(generator_problem)
		_show_generator_problem(generator_problem)
		set_process(false)
		set_process_unhandled_input(false)
		return
	if fixed_seed >= 0:
		rng.seed = fixed_seed
	else:
		rng.randomize()
	level_rng.seed = rng.randi()   # level generation gets its own stream (see level_rng)
	_setup_environment()
	assets = GameAssets.new()
	assets.build()

	sfx = Sfx.new()
	add_child(sfx)

	world = World.new()
	add_child(world)
	world.setup(assets, level_rng, generator_version)
	field = world.field
	_install_sky()

	fx = Fx.new()
	add_child(fx)
	fx.setup(rng, assets)

	fragments = Fragments.new()
	add_child(fragments)
	fragments.setup(assets, sfx, rng, fx)

	projectiles = Projectiles.new()
	add_child(projectiles)
	projectiles.setup(field, assets, rng, fx)
	projectiles.obstacle_hit.connect(_on_ball_hit_obstacle)
	projectiles.spark_finished.connect(_on_spark_finished)

	hud = Hud.new()
	add_child(hud)
	hud.pause_pressed.connect(pause_game)

	menus = MenuLayer.new()
	add_child(menus)
	menus.action.connect(_on_menu_action)

	# Show the first rows behind the menu, then wait for Play (or start at once).
	world.update(cam.position.z, 0.0, 0.0)
	if skip_menu or autostart:
		skip_menu = false
		state = State.PLAYING
	else:
		menus.show_menu(&"main")


func _install_sky() -> void:
	var sky := Sky.new()
	sky.sky_material = assets.env_mats["sky"]
	sky.radiance_size = Sky.RADIANCE_SIZE_32
	environment.sky = sky
	environment.background_mode = Environment.BG_SKY
	world.env_art.bind(environment, light)


func _setup_environment() -> void:
	var env := Environment.new()
	environment = env
	# The sky is a shader (EnvironmentArt supplies it once the assets exist); colours are per-chamber.
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.05, 0.04, 0.13)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.26, 0.14, 0.22)
	env.ambient_light_energy = 1.0
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	env.fog_enabled = true
	env.fog_light_color = Color(0.20, 0.09, 0.12)
	env.fog_density = 0.014
	env.glow_enabled = true
	env.glow_intensity = 0.9
	env.glow_bloom = 0.1
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	light = DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-55, -30, 0)
	light.light_color = Color(1.0, 0.82, 0.66)
	light.light_energy = 0.8
	# Real-time shadows are the single costliest effect here; skip them on phones/tablets.
	light.shadow_enabled = not OS.has_feature("mobile")
	light.shadow_blur = 1.5
	light.directional_shadow_max_distance = 45.0
	add_child(light)

	cam = Camera3D.new()
	# Landscape: keep the HORIZONTAL fov constant so a wide phone, a 16:9 screen and a 4:3
	# tablet all see the same width of tunnel (taller screens just see a bit more height).
	cam.keep_aspect = Camera3D.KEEP_WIDTH
	cam.fov = BASE_HFOV
	cam.far = 200.0
	add_child(cam)


# ---------------------------------------------------------------- input

func _unhandled_input(event: InputEvent) -> void:
	# Debug builds only: press H to grant the shield (for testing without chasing a x3 combo).
	if OS.is_debug_build() and event is InputEventKey and event.pressed and not event.echo \
			and event.keycode == KEY_H and state == State.PLAYING:
		shield.activate()
		hud.popup("SHIELD UP", Hud.TEAL)
		return
	if event.is_action_pressed("ui_cancel"):
		if state == State.PLAYING:
			pause_game()
		return
	# Every finger fires: touch events are handled directly (multi-touch), and the mouse
	# events Godot emulates from touch are ignored so a tap never fires twice.
	var pos := Vector2.ZERO
	if event is InputEventScreenTouch and event.pressed:
		pos = event.position
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT \
			and event.device != InputEvent.DEVICE_ID_EMULATION:
		pos = event.position
	else:
		return
	if state != State.PLAYING or hud.blocks(pos):
		return
	hud.show_tap(pos)
	_fire(pos)


func _fire(screen_pos: Vector2) -> void:
	if balls_left <= 0:
		return
	balls_left -= 1
	sfx.play(sfx.snd_throw, -4.0, rng.randf_range(0.95, 1.08))
	var ball := projectiles.fire(cam, screen_pos)
	if not ball.is_empty():
		var tgt: Obstacle = projectiles.last_target
		ball.id = strategy.on_fire(tgt.get_instance_id() if tgt != null else -1)


# ---------------------------------------------------------------- loop

func _process(delta: float) -> void:
	# A long hitch (alt-tab, GC, thermal throttle) must not teleport the camera or balls.
	delta = minf(delta, MAX_DELTA)
	t_total += delta
	_update_debug(delta)
	fragments.step(delta)
	fx.step(delta)
	_update_camera_feel(delta)
	if state != State.PLAYING:
		return

	var prev_z := cam.position.z
	# Momentum: after a crash you lose speed and accelerate back smoothly.
	speed_mul = move_toward(speed_mul, 1.0, delta * 0.7)
	speed = minf(Config.MAX_SPEED, Config.BASE_SPEED + score * 0.02) * speed_mul
	cam.position.z -= speed * delta
	travelled += speed * delta
	score = int(-cam.position.z)

	strategy.tick(travelled)
	var had_shield := shield.hits_left > 0
	shield.tick(delta)
	if had_shield and shield.hits_left == 0:
		hud.popup("SHIELD EXPIRED", Hud.CREAM)
	hud.set_combo(strategy.combo.steps, strategy.points)
	hud.set_shield(shield.hits_left, shield.time_left)
	_check_camera_hits(prev_z)
	projectiles.step(delta, cam)
	world.update(cam.position.z, delta, t_total)
	if world.env_art.current_zone != _announced_zone and state == State.PLAYING:
		_announced_zone = world.env_art.current_zone
		hud.announce(String(EnvironmentArt.ZONES[_announced_zone].name).to_upper())
	hud.refresh(delta, balls_left, score)

	if -cam.position.z >= Config.LEVEL_LENGTH:
		_win()
	elif balls_left <= 0 and projectiles.is_empty():
		_end_game()


## Head bob, gentle sway, speed-dependent FOV and crash shake.
func _update_camera_feel(delta: float) -> void:
	var k := clampf((speed - Config.BASE_SPEED) / (Config.MAX_SPEED - Config.BASE_SPEED), 0.0, 1.0)
	var live := 1.0 if state == State.PLAYING else 0.0
	var target_fov := BASE_HFOV + 10.0 * k + 6.0 * (1.0 - speed_mul)
	cam.fov = lerpf(cam.fov, target_fov, minf(delta * 4.0, 1.0))
	trauma = maxf(0.0, trauma - delta * 1.4)
	var shake := trauma * trauma
	var bob := sin(travelled * 1.1) * 0.035 * live
	var sway := sin(travelled * 0.55) * 0.05 * live
	cam.h_offset = sway + rng.randf_range(-1.0, 1.0) * 0.35 * shake
	cam.v_offset = bob + rng.randf_range(-1.0, 1.0) * 0.35 * shake
	cam.rotation.z = sin(travelled * 0.37) * 0.012 * live + rng.randf_range(-1.0, 1.0) * 0.06 * shake


## Flying into an obstacle costs ammo and speed and smashes it.
func _check_camera_hits(prev_z: float) -> void:
	for o in field.camera_hits(prev_z, cam.position):
		if shield.absorb_hit():
			# Shield soaks the crash: no ammo loss, no slowdown, no combo reset; the pane still shatters.
			hud.popup("SHIELD!", Hud.TEAL)
			sfx.play(sfx.snd_chip, -2.0)
			trauma = minf(1.0, trauma + 0.3)
			fragments.shatter(o, Vector3(0, 0, -speed), Vector3(cam.position.x, cam.position.y, o.z))
			field.remove(o)
			continue
		var penalty := o.def.penalty
		balls_left = maxi(0, balls_left - penalty)
		hud.flash("-%d" % penalty)
		sfx.play(sfx.snd_crash, -2.0)
		if strategy.combo.steps > 0:
			sfx.play(sfx.snd_combo_reset, -4.0)
		strategy.on_crash(o.get_instance_id(), o.def.id)
		trauma = minf(1.0, trauma + (0.9 if o.category == ObstacleDef.Category.HAZARD else 0.7))
		speed_mul = Config.CRASH_SLOW
		fragments.shatter(o, Vector3(0, 0, -speed), Vector3(cam.position.x, cam.position.y, o.z))
		field.remove(o)


# ---------------------------------------------------------------- hit handlers

func _on_ball_hit_obstacle(o: Obstacle, impulse: Vector3, hit_pos: Vector3) -> void:
	if o.h_main < 0:
		return   # already removed (mine blast / crash)
	var uid := o.get_instance_id()
	var sid := projectiles.last_hit_id
	strategy.on_damage(sid, uid, t_total)
	if not field.hit(o, hit_pos):
		# Damaged but standing: chips fly, the crack pattern grows (visual damage state).
		fragments.chip(o, impulse, hit_pos)
		trauma = minf(1.0, trauma + 0.08)
		return
	var d := o.def
	if d.reward_ammo > 0:
		balls_left += d.reward_ammo
		strategy.on_ammo_reward(d.reward_ammo)
		hud.flash("+%d" % d.reward_ammo)
	_score_destroyed(o, sid)
	fragments.shatter(o, impulse, hit_pos)
	field.remove(o)
	if d.category != ObstacleDef.Category.COLLECTIBLE:
		trauma = minf(1.0, trauma + 0.12)


## Strategy layer: points, combo steps, skill refunds, mine chain reaction (rules in scripts/strategy).
func _score_destroyed(o: Obstacle, sid: int) -> void:
	var cands: Array = []
	var mine_pos := Vector3(o.pos.x, o.pos.y, o.z)
	if o.def.id == &"ember_mine":
		for q in field.obstacles:
			if q != o:
				cands.append({"uid": q.get_instance_id(), "def_id": q.def.id, "role": StrategyTuning.role_of(q.def.id),
					"pos": Vector3(q.pos.x, q.pos.y, q.z), "alive": true})
	var tier_before := strategy.combo.tier()
	var r := strategy.on_destroyed(sid, o.get_instance_id(), o.def.id, t_total, cam.position.z - o.z, travelled, mine_pos, cands)
	if not r.valid:
		return
	if r.points > 0:
		hud.popup("+%d X%d" % [r.points, r.mult] if r.mult > 1 else "+%d" % r.points,
			Hud.CREAM if r.mult < 3 else Hud.AMBER)
	if strategy.combo.multiplier() >= Config.SHIELD_COMBO_MULT and shield.hits_left == 0:
		shield.activate()
		hud.popup("SHIELD UP", Hud.TEAL)
	if r.sparks > 0:
		balls_left += r.sparks
		hud.popup("+%d SPARKS" % r.sparks, Hud.TEAL)
		sfx.play(sfx.snd_combo_up, -3.0)
	elif r.steps > 0:
		var idx := mini(strategy.combo.steps - 1, sfx.snd_streak.size() - 1)
		if idx >= 0:
			sfx.play(sfx.snd_streak[idx], -8.0)
	if r.pierce:
		hud.popup("PIERCE", Hud.TEAL)
	if not r.victims.is_empty():
		for v in field.obstacles.duplicate():
			if r.victims.has(v.get_instance_id()):
				fragments.shatter(v, Vector3(0, 0, -6.0), Vector3(v.pos.x, v.pos.y, v.z))
				field.remove(v)
		trauma = minf(1.0, trauma + 0.3)
		hud.popup("CHAIN X%d" % r.victims.size(), Hud.AMBER)


func _on_spark_finished(sid: int) -> void:
	var before := strategy.combo.tier()
	strategy.on_spark_finished(sid)
	if strategy.combo.tier() < before:
		sfx.play(sfx.snd_combo_reset, -4.0)


## Debug-build overlay: FPS, fragment/obstacle counts and draw calls (for on-device profiling).
func _update_debug(delta: float) -> void:
	if not OS.is_debug_build():
		return
	_debug_timer += delta
	if _debug_timer < 0.25:
		return
	_debug_timer = 0.0
	hud.set_debug("%d fps  frags %d  obst %d  balls %d  draws %d" % [
		Engine.get_frames_per_second(), fragments.total, field.obstacles.size(),
		projectiles.balls.size(),
		int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))])


# ---------------------------------------------------------------- state

func pause_game() -> void:
	if state != State.PLAYING:
		return
	state = State.PAUSED
	get_tree().paused = true
	menus.show_menu(&"pause", ["%d / %d m" % [score, int(Config.LEVEL_LENGTH)], "Sparks left: %d" % balls_left])


func resume_game() -> void:
	if state != State.PAUSED:
		return
	get_tree().paused = false
	menus.hide_menu()
	state = State.PLAYING


func _on_menu_action(act: StringName) -> void:
	match act:
		&"play":
			menus.hide_menu()
			state = State.PLAYING
		&"resume":
			resume_game()
		&"restart":
			_reload(true)
		&"menu":
			_reload(false)
		&"quit":
			get_tree().quit()
		&"sounds":
			menus.show_menu(&"sounds")
		&"snd_launch":
			sfx.play(sfx.snd_throw)
		&"snd_impact":
			sfx.play(sfx.snd_impact)
		&"snd_resin":
			sfx.play(sfx.snd_break["resin"])
		&"snd_frost":
			sfx.play(sfx.snd_break["frost"])
		&"snd_obsidian":
			sfx.play(sfx.snd_break["obsidian"])
		&"snd_brass":
			sfx.play(sfx.snd_break["brass"])
		&"snd_brass_hit":
			sfx.play(sfx.snd_chip)


func _reload(skip: bool) -> void:
	skip_menu = skip
	get_tree().paused = false
	get_tree().reload_current_scene()


func _notification(what: int) -> void:
	if not OS.has_feature("mobile"):
		return
	# Android: the back button pauses/resumes; leaving the app pauses automatically.
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		if state == State.PLAYING:
			pause_game()
		elif state == State.PAUSED:
			resume_game()
	elif what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		pause_game()


func _end_game() -> void:
	state = State.OVER
	hud.flash("")
	sfx.play(sfx.snd_over)
	var res := strategy.finish_run(false, balls_left, Config.START_BALLS)
	menus.show_menu(&"over", ["Reached %d / %d m" % [score, int(Config.LEVEL_LENGTH)]] + _summary_lines(res))


## End-of-run breakdown (session only: nothing is saved).
func _summary_lines(res: Dictionary) -> Array:
	return [
		"Points %d   Best combo X%d" % [res.points, res.best_mult],
		"Accuracy %d.%d%%  (%d hits / %d shots)" % [res.accuracy_pm / 10, res.accuracy_pm % 10, res.hit, res.valid_shots],
		"Sparks left %d   Skill refunds +%d   Crashes %d" % [balls_left, res.skill_recovered, res.crashes],
	]


func _win() -> void:
	state = State.OVER
	hud.show_stats(balls_left, int(Config.LEVEL_LENGTH))
	sfx.play(sfx.snd_win)
	var res := strategy.finish_run(true, balls_left, Config.START_BALLS)
	menus.show_menu(&"complete", ["%d m flown   -   %d / 3 STARS" % [int(Config.LEVEL_LENGTH), res.stars]] + _summary_lines(res))
