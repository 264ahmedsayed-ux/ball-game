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
## The run starts this many metres in (used when a saved pause is restored).
static var start_distance := 0.0
## Tests and tools set this before adding the node to start without the menu.
var autostart := false
## Tests set a fixed seed (>= 0) for reproducible runs; -1 means random.
var fixed_seed := -1
## Level generator to use (see GeneratorSelect). Release builds always end up on Phase 3.
var generator_version := GeneratorSelect.DEFAULT
var state := State.MENU
## Endless mode: no finish gate, a new level every Config.LEVEL_LENGTH metres (new colours, faster, denser,
## higher-tempo music). Tests that need the original single 500 m level set this to false before add_child.
var endless := true
## Endless mode lives (see LivesModel). Off (the game as shipped): running out of sparks ends the run.
var lives_on := false
## Endless mode: hand-built rooms per level (the chunk planner) instead of random rows.
var rooms := true
## Mirrors Config.TEST_HARMLESS_OBSTACLES; tests that check crash rules set this to false.
var obstacles_harmless := Config.TEST_HARMLESS_OBSTACLES
## Max ammo mode: sparks never run out (held at Config.MAX_AMMO). Debug key M toggles it.
var max_ammo := Config.TEST_MAX_AMMO
## Timed power-ups picked up in the level: RUSH (unlimited sparks) and SLOW TIME, 10 s each (see PowerupModel).
var powerups := PowerupModel.new()
var level := 0
var _slow_music := false
var persist_run := false   # real play (not a test): pausing / closing saves the run, the next launch restores it
var run_seed := 0
var _resumed_from_save := false
var checkpoint := 0.0   # distance of the last checkpoint reached this run (0 = none yet)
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
var streak := StreakModel.new()       # multi-ball: consecutive volleys that hit -> 2/3/4 balls per tap
var _volley_of := {}                  # spark id -> volley id (one volley = the balls of one tap)
var _volleys := {}                    # volley id -> {pending, hit, missed}
var _next_volley := 1
var lives := LivesModel.new()         # endless mode: running out of sparks costs a life
var ads: RewardedAds                  # game over: watch an ad for one more life (tests set a fake before add_child)
var ad_continues := 0                 # reward ads used in this run (see Config.MAX_AD_CONTINUES)
var _ad_open := false
var _after_ad: StringName = &""       # what the player chose at game over; done when the full-screen ad closes
var coach: Coach                      # in-game lessons for new players
var lessons_on := false               # real play turns it on; tests set it themselves
var _over_lines: Array = []
var shield := ShieldModel.new()       # absorbs one crash; granted when the combo reaches SHIELD_COMBO_MULT
var _debug_timer := 0.0

var cam: Camera3D
var rng := RandomNumberGenerator.new()          # gameplay/cosmetic randomness (shake, fragments, ...)
var level_rng := RandomNumberGenerator.new()    # level generation ONLY: a seed always gives the same level
var assets: GameAssets
var sfx: Sfx
var music: Music
var world: World
var field: ObstacleField
var fragments: Fragments
var fx: Fx
var environment: Environment
var _announced_zone := -1
var projectiles: Projectiles
var loop: Hyperloop            # endless mode only (null in the campaign)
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
	persist_run = fixed_seed < 0 and not autostart and not skip_menu
	var saved := SavedGame.load_game() if persist_run else {}
	if not saved.is_empty():
		rng.seed = int(saved.seed)   # same seed = the same rooms ahead (a seed may be negative: never test it with >= 0)
	elif fixed_seed >= 0:
		rng.seed = fixed_seed
	else:
		rng.randomize()
	run_seed = rng.seed
	level_rng.seed = rng.randi()   # level generation gets its own stream (see level_rng)
	EnvironmentArt.endless = endless
	_setup_environment()
	assets = GameAssets.new()
	assets.build()

	sfx = Sfx.new()
	add_child(sfx)
	music = Music.new()
	add_child(music)

	world = World.new()
	add_child(world)
	world.endless = endless
	world.use_rooms = endless and rooms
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

	if endless:
		loop = Hyperloop.new()
		add_child(loop)
		loop.setup(field, assets, fx, run_seed)

	hud = Hud.new()
	add_child(hud)
	hud.set_endless(endless)
	hud.set_lives(lives.lives if (endless and lives_on) else 0)
	hud.pause_pressed.connect(pause_game)

	menus = MenuLayer.new()
	add_child(menus)
	menus.action.connect(_on_menu_action)

	var real_play := fixed_seed < 0 and not autostart   # tests get no ads and no lessons
	lessons_on = lessons_on or real_play
	coach = Coach.new(self)
	add_child(coach)

	if ads == null:
		ads = AdmobAds.new() if real_play and AdmobAds.available() else RewardedAds.new()
	add_child(ads)
	ads.ready_changed.connect(_on_ad_ready_changed)
	ads.finished.connect(_on_ad_finished)
	ads.break_ad_closed.connect(_on_break_ad_closed)

	if not saved.is_empty():
		start_distance = float(saved.distance)
	if start_distance > 0.0:
		_apply_start_distance()
	_play_intro()
	# Show the first rows behind the menu, then wait for Play (or start at once).
	world.update(cam.position.z, 0.0, 0.0)
	if skip_menu or autostart:
		skip_menu = false
		state = State.PLAYING
		_start_music()
	elif not saved.is_empty():
		_restore_saved(saved)
	else:
		menus.best_text = _best_text()
		menus.show_menu(&"main")


## The logo animation, once per launch and only in real play (never in tests or after a restart).
func _play_intro() -> void:
	if not persist_run or StartupIntro.shown:
		return
	StartupIntro.shown = true
	add_child(StartupIntro.new(sfx))


## Back to the pause the player left: same seed, same place, same sparks / lives / points, game paused.
func _restore_saved(saved: Dictionary) -> void:
	start_distance = 0.0
	balls_left = int(saved.balls)
	lives.lives = int(saved.lives)
	strategy.points = int(saved.points)
	ad_continues = int(saved.get("ad_continues", 0))   # older saves do not have it
	hud.set_lives(lives.lives if (endless and lives_on) else 0)
	_resumed_from_save = true
	state = State.PAUSED
	get_tree().paused = true
	menus.show_menu(&"pause", [_distance_text(), "Sparks left: %d" % balls_left])


func _save_run() -> void:
	if not persist_run or score <= 0:
		return
	_record_run()   # a run you leave (pause / close) still counts for the records
	SavedGame.save({"seed": run_seed, "distance": -cam.position.z, "balls": balls_left, "lives": lives.lives,
		"points": strategy.points, "ad_continues": ad_continues})


## Continue from a checkpoint: put the camera there and make every streaming system start from that distance.
func _apply_start_distance() -> void:
	var d := start_distance
	cam.position.z = -d
	score = int(d)
	checkpoint = d
	if endless:
		level = LevelModel.level_of(d)
	world.next_obstacle_z = -d - 30.0
	if world.rooms != null:
		world.rooms.start_at(d)
	world.next_ring_z = -d
	world.env_art.next_seg_z = -d
	world.env_art.apply_palette(EnvironmentArt.palette_at(-d))
	_announced_zone = EnvironmentArt.zone_index(-d)   # no banner flash at the continue point


## Applies the saved settings: sound on/off and graphics quality (High = everything, Medium = no shadows and a
## slightly lower render resolution, Low = also no glow and a lower resolution).
func _apply_settings() -> void:
	GameSettings.load_settings()
	AudioServer.set_bus_mute(AudioServer.get_bus_index(&"Master"), GameSettings.muted)
	var q := GameSettings.quality
	if light != null:
		light.shadow_enabled = q == GameSettings.Quality.HIGH and not OS.has_feature("mobile")
		if world != null:
			world.set_shadows(light.shadow_enabled)
	if environment != null:
		environment.glow_enabled = q != GameSettings.Quality.LOW
	get_viewport().scaling_3d_scale = GameSettings.RENDER_SCALE[q]


func _install_sky() -> void:
	var sky := Sky.new()
	sky.sky_material = assets.env_mats["sky"]
	sky.radiance_size = Sky.RADIANCE_SIZE_32
	environment.sky = sky
	environment.background_mode = Environment.BG_SKY
	world.env_art.bind(environment, light)
	world.set_shadows(light.shadow_enabled)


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
	# One shadow map for the whole lane: a single extra pass, sharp enough at this distance.
	light.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	light.directional_shadow_max_distance = 60.0
	add_child(light)
	_apply_settings()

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
	# Debug builds only: press M to toggle max ammo mode.
	if OS.is_debug_build() and event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_M:
		max_ammo = not max_ammo
		if max_ammo:
			balls_left = Config.MAX_AMMO
		hud.popup("MAX AMMO ON" if max_ammo else "MAX AMMO OFF", Hud.AMBER)
		return
	# Debug builds only: press L to jump to the start of the next level (endless mode).
	if OS.is_debug_build() and endless and event is InputEventKey and event.pressed and not event.echo \
			and event.keycode == KEY_L and state == State.PLAYING:
		cam.position.z = -(level + 1) * Config.LEVEL_LENGTH - 1.0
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
	if coach.lesson != &"":
		if coach.blocks(pos):
			return
		hud.show_tap(pos)
		pos = coach.tap(pos)
		if pos == Vector2.INF:
			return
	else:
		hud.show_tap(pos)
	_fire(pos)


func _fire(screen_pos: Vector2) -> void:
	if max_ammo:
		balls_left = Config.MAX_AMMO
	if balls_left <= 0 or (loop != null and loop.inside(cam.position.z)):
		return
	if not (max_ammo or powerups.rush_on()):   # RUSH: unlimited sparks
		balls_left -= 1   # a tap costs ONE spark however many balls fly
	sfx.play(sfx.snd_throw, -4.0, rng.randf_range(0.95, 1.08))
	var n := streak.balls_per_tap()
	var vid := _next_volley
	_next_volley += 1
	var vol := {"pending": 0, "hit": false, "missed": false}
	for i in n:
		var off := (i - (n - 1) * 0.5) * Config.VOLLEY_SPREAD_PX
		var ball := projectiles.fire(cam, screen_pos + Vector2(off, 0.0))
		if ball.is_empty():
			continue
		var tgt: Obstacle = projectiles.last_target
		ball.id = strategy.on_fire(tgt.get_instance_id() if tgt != null else -1)
		_volley_of[ball.id] = vid
		vol.pending += 1
	if vol.pending > 0:
		_volleys[vid] = vol


# ---------------------------------------------------------------- loop

func _process(delta: float) -> void:
	# A long hitch (alt-tab, GC, thermal throttle) must not teleport the camera or balls.
	delta = minf(delta, MAX_DELTA)
	if state == State.PLAYING and lessons_on and not (loop != null and loop.inside(cam.position.z)) and coach.update(delta):
		fx.step(delta)
		return   # a lesson is on screen: the run stands still, power-up timers too
	powerups.tick(delta)   # power-up timers run in real time
	if powerups.slow_on():
		delta *= Config.SLOW_TIME_SCALE   # SLOW TIME power-up: every system sees slower time
	t_total += delta
	_update_debug(delta)
	fragments.step(delta)
	fx.step(delta)
	_update_camera_feel(delta)
	if state != State.PLAYING:
		return

	if max_ammo:
		balls_left = Config.MAX_AMMO   # refilled before the out-of-sparks check below
	var prev_z := cam.position.z
	# Momentum: after a crash you lose speed and accelerate back smoothly.
	speed_mul = move_toward(speed_mul, 1.0, delta * 0.7)
	if endless:
		# gentler than the campaign: lower start, slower climb, small top-speed gain per level
		speed = minf(LevelModel.max_speed(level), Config.ENDLESS_BASE_SPEED + score * Config.ENDLESS_SPEED_RAMP) * speed_mul
	else:
		speed = minf(Config.MAX_SPEED, Config.BASE_SPEED + score * 0.02) * speed_mul
	var riding := loop != null and loop.inside(cam.position.z)
	if riding:
		speed = lerpf(speed, Hyperloop.TOP_SPEED, loop.boost(cam.position.z))
	cam.position.z -= speed * delta
	if riding:
		cam.position.z = maxf(cam.position.z, loop.exit_z() - 0.5)   # a long frame must not overshoot the exit
	else:
		travelled += speed * delta   # the ride does not count as idle flight for the combo
	_update_loop(delta)
	score = int(-cam.position.z)

	if endless:
		_check_level_up()
	_check_checkpoint()
	strategy.tick(travelled)
	var had_shield := shield.hits_left > 0
	shield.tick(delta)
	if had_shield and shield.hits_left == 0:
		hud.popup("SHIELD EXPIRED", Hud.CREAM)
	hud.set_combo(strategy.combo.steps, strategy.points)
	hud.set_shield(shield.hits_left, shield.time_left)
	hud.set_powerups(powerups.rush_left, powerups.slow_left)
	if powerups.slow_on() != _slow_music:
		_slow_music = powerups.slow_on()
		music.set_pitch(Config.SLOW_MUSIC_PITCH if _slow_music else 1.0)
	if loop == null or not loop.off_lane(cam.position.z):
		_check_camera_hits(prev_z)
	projectiles.step(delta, cam)
	world.update(cam.position.z, delta, t_total)
	if world.env_art.current_zone != _announced_zone and state == State.PLAYING:
		_announced_zone = world.env_art.current_zone
		var zone_name := String(EnvironmentArt.ZONES[_announced_zone].name).to_upper()
		if endless and level > 0 and _announced_zone == 0:
			zone_name = "LEVEL %d  -  %s" % [level + 1, zone_name]
		hud.announce(zone_name)
	hud.refresh(delta, balls_left, score)

	if not endless and -cam.position.z >= Config.LEVEL_LENGTH:
		_win()
	elif balls_left <= 0 and projectiles.is_empty() and not riding:
		_out_of_sparks()


## Head bob, gentle sway, speed-dependent FOV and crash shake.
func _update_camera_feel(delta: float) -> void:
	var k := clampf((speed - Config.BASE_SPEED) / (Config.MAX_SPEED - Config.BASE_SPEED), 0.0, 1.0)
	var live := 1.0 if state == State.PLAYING else 0.0
	var target_fov := BASE_HFOV + 10.0 * k + 6.0 * (1.0 - speed_mul)
	if loop != null:
		target_fov += 22.0 * loop.boost(cam.position.z)
	cam.fov = lerpf(cam.fov, target_fov, minf(delta * 4.0, 1.0))
	trauma = maxf(0.0, trauma - delta * 1.4)
	var shake := trauma * trauma
	var bob := sin(travelled * 1.1) * 0.035 * live
	var sway := sin(travelled * 0.55) * 0.05 * live
	cam.h_offset = sway + rng.randf_range(-1.0, 1.0) * 0.35 * shake
	cam.v_offset = bob + rng.randf_range(-1.0, 1.0) * 0.35 * shake
	cam.rotation.z = sin(travelled * 0.37) * 0.012 * live + rng.randf_range(-1.0, 1.0) * 0.06 * shake


## Hyperloop: places gates, moves the camera over to the tube and back, pays out the ride's sparks.
func _update_loop(delta: float) -> void:
	if loop == null:
		return
	var z := cam.position.z
	loop.update(z, delta)
	cam.position.x = loop.camera_x(z)
	if loop.level >= 0 and not loop.announced and z - loop.gate_z < 80.0:
		loop.announced = true
		hud.popup("HYPERLOOP %s - SHOOT IT" % ("RIGHT" if loop.side > 0.0 else "LEFT"), Hud.TEAL)
	var n := loop.take_sparks(z)
	if n > 0:
		balls_left += n
		strategy.on_ammo_reward(n)
		hud.flash("+%d" % n)


## Flying into an obstacle costs ammo and speed and smashes it.
func _check_camera_hits(prev_z: float) -> void:
	for o in field.camera_hits(prev_z, cam.position):
		if obstacles_harmless:
			# TESTING: the obstacle's effects on the run are switched off (see Config.TEST_HARMLESS_OBSTACLES).
			# penalty / slowdown / combo reset / shake are skipped, the pane still shatters.
			fragments.shatter(o, Vector3(0, 0, -speed), Vector3(cam.position.x, cam.position.y, o.z))
			field.remove(o)
			continue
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
		_streak_changed(streak.on_crash())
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
		o.kick(impulse, hit_pos)
		trauma = minf(1.0, trauma + 0.08)
		return
	var d := o.def
	if d.powerup != &"":
		_activate_powerup(d.powerup)
	if d.reward_ammo > 0:
		balls_left += d.reward_ammo
		strategy.on_ammo_reward(d.reward_ammo)
		hud.flash("+%d" % d.reward_ammo)
	_score_destroyed(o, sid)
	fragments.shatter(o, impulse, hit_pos)
	if d.split_n > 0:
		field.split(o, impulse)
	field.remove(o)
	if d.id == &"loop_switch" and loop != null:
		if loop.try_open(cam.position.z):
			hud.popup("HYPERLOOP OPEN", Hud.TEAL)
			sfx.play(sfx.snd_combo_up, 0.0, 0.7)
			trauma = minf(1.0, trauma + 0.3)
		else:
			hud.popup("TOO LATE", Hud.CREAM)
	if d.category != ObstacleDef.Category.COLLECTIBLE:
		trauma = minf(1.0, trauma + 0.12)


## A power-up crystal was shot: RUSH (unlimited sparks) or SLOW TIME starts for Config.POWERUP_DURATION seconds.
func _activate_powerup(kind: StringName) -> void:
	powerups.activate(kind)
	if kind == PowerupModel.RUSH:
		hud.popup("RUSH  -  UNLIMITED SPARKS", Hud.AMBER)
	else:
		hud.popup("SLOW TIME", Hud.TEAL)
	sfx.play(sfx.snd_combo_up, -2.0)
	trauma = minf(1.0, trauma + 0.25)


## Strategy layer: points, combo steps, skill refunds, mine chain reaction (rules in scripts/strategy).
func _score_destroyed(o: Obstacle, sid: int) -> void:
	var cands: Array = []
	var mine_pos := Vector3(o.pos.x, o.pos.y, o.z)
	if StrategyTuning.role_of(o.def.id) == &"mine":   # ember_mine and the drifting mine both detonate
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


## "250 / 500 m" in the campaign, "Level 3  -  1240 m" in endless mode.
func _distance_text() -> String:
	if endless:
		return "Level %d  -  %d m" % [level + 1, score]
	return "%d / %d m" % [score, int(Config.LEVEL_LENGTH)]


## Reaching the start of a new chamber saves a checkpoint.
func _check_checkpoint() -> void:
	var c := LevelModel.checkpoint_at(float(score))
	if c > checkpoint:
		checkpoint = c
		hud.popup("CHECKPOINT  %d m" % int(c), Hud.CREAM)


func _start_music() -> void:
	music.set_pitch(Config.SLOW_MUSIC_PITCH if powerups.slow_on() else 1.0)
	music.start()


## Endless mode: crossing a level boundary refills a few sparks and switches to the next colour tier.
## (Palette, speed cap and row density follow `level` by themselves; see LevelModel.)
func _check_level_up() -> void:
	var now := LevelModel.level_of(score)
	if now <= level:
		return
	level = now
	balls_left += Config.LEVEL_UP_SPARKS
	hud.popup("LEVEL %d  +%d SPARKS" % [level + 1, Config.LEVEL_UP_SPARKS], Hud.AMBER)
	sfx.play(sfx.snd_combo_up, -3.0)
	trauma = minf(1.0, trauma + 0.35)


func _on_spark_finished(sid: int) -> void:
	var before := strategy.combo.tier()
	var r := strategy.on_spark_finished(sid)
	if strategy.combo.tier() < before:
		sfx.play(sfx.snd_combo_reset, -4.0)
	_resolve_volley(sid, r)


## A volley (the balls of one tap) is decided when its last ball finishes: any HIT keeps the streak,
## otherwise a MISS breaks it; a volley that was only VOID changes nothing.
func _resolve_volley(sid: int, r: int) -> void:
	var vid: int = _volley_of.get(sid, -1)
	if vid < 0:
		return
	_volley_of.erase(sid)
	var vol: Dictionary = _volleys.get(vid, {})
	if vol.is_empty():
		return
	vol.pending -= 1
	if r == AccuracyModel.Result.HIT:
		vol.hit = true
	elif r == AccuracyModel.Result.MISS:
		vol.missed = true
	if vol.pending > 0:
		return
	_volleys.erase(vid)
	var d := 0
	if vol.hit:
		d = streak.on_volley_hit()
	elif vol.missed:
		d = streak.on_volley_miss()
	_streak_changed(d)


func _streak_changed(d: int) -> void:
	if d > 0:
		hud.popup("%d BALLS PER TAP" % streak.balls_per_tap(), Hud.TEAL)
		sfx.play(sfx.snd_combo_up, -3.0)
	elif d < 0:
		hud.popup("STREAK LOST", Hud.CRIMSON)
	hud.set_streak(streak.streak, streak.balls_per_tap(), streak.to_next())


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
	_save_run()
	menus.show_menu(&"pause", [_distance_text(), "Sparks left: %d" % balls_left])


func resume_game() -> void:
	if state != State.PAUSED:
		return
	get_tree().paused = false
	menus.hide_menu()
	state = State.PLAYING
	if _resumed_from_save:
		_resumed_from_save = false
		_start_music()


func _on_menu_action(act: StringName) -> void:
	if _ad_open:
		return   # the ad covers the menu: ignore taps until it closes
	if state == State.OVER and act in [&"restart", &"menu"] and ads.break_ad_ready():
		_ad_open = true
		_after_ad = act
		ads.show_break_ad()   # a full-screen ad after every game; without a loaded one the game just goes on
		return
	menus.offer_privacy = ads.has_privacy_options()
	match act:
		&"ad_privacy":
			ads.show_privacy_options()
		&"watch_ad":
			if _can_offer_ad():
				_ad_open = true
				ads.show_ad()
		&"play":
			menus.hide_menu()
			state = State.PLAYING
			_start_music()
		&"howto":   # the lessons are given in the run, so go there: start, resume or restart it
			GameSettings.forget_lessons()
			lessons_on = true
			match state:
				State.MENU: _on_menu_action(&"play")
				State.PAUSED: resume_game()
				State.OVER: _on_menu_action(&"restart")
		&"resume":
			resume_game()
		&"restart":
			_leave_run(true)
		&"menu":
			_leave_run(false)
		&"quit":
			get_tree().quit()
		&"settings":
			if menus.kind != &"settings" and menus.kind != &"licences":
				menus.return_kind = menus.kind
			menus.show_menu(&"settings")
		&"licences":
			menus.show_menu(&"licences")
		&"set_sound":
			GameSettings.toggle_mute()
			_apply_settings()
			menus.show_menu(&"settings")
		&"set_gfx":
			GameSettings.cycle_quality()
			_apply_settings()
			menus.show_menu(&"settings")
		&"settings_back":
			menus.show_menu(menus.return_kind)


## Forgets this run and starts a new one, or goes to the main menu.
func _leave_run(again: bool) -> void:
	SavedGame.clear()
	start_distance = 0.0
	_reload(again)


func _reload(skip: bool) -> void:
	skip_menu = skip
	get_tree().paused = false
	get_tree().reload_current_scene()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and (state == State.PLAYING or state == State.PAUSED):
		_save_run()   # closing the game mid-run keeps the run: the next launch returns to a pause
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


## Out of sparks: with lives left you lose one, get a fresh set of sparks and a short shield, and fly on.
func _out_of_sparks() -> void:
	if not (endless and lives_on) or not lives.lose():
		if endless and lives_on:
			hud.set_lives(lives.lives)
		_end_game()
		return
	_refill_for_new_life()
	_streak_changed(streak.on_crash())
	trauma = 1.0
	sfx.play(sfx.snd_crash, -2.0)
	hud.set_lives(lives.lives)
	hud.popup("LIFE LOST  -  %d LEFT" % lives.lives, Hud.CRIMSON)


func _refill_for_new_life() -> void:
	balls_left = Config.START_BALLS
	shield.activate()
	shield.time_left = Config.LIFE_GRACE_SHIELD


## The reward ad is offered at game over, Config.MAX_AD_CONTINUES times per run, as long as one is loaded.
func _can_offer_ad() -> bool:
	return state == State.OVER and endless and (not lives_on or lives.is_out()) \
		and ad_continues < Config.MAX_AD_CONTINUES and ads.is_ready()


func _show_over_menu() -> void:
	menus.offer_ad = _can_offer_ad()
	menus.show_menu(&"over", _over_lines)


func _on_ad_ready_changed() -> void:
	if state == State.OVER and menus.kind == &"over" and not _ad_open and menus.offer_ad != _can_offer_ad():
		_show_over_menu()


func _on_break_ad_closed() -> void:
	if _after_ad == &"":
		return
	var act := _after_ad
	_after_ad = &""
	_leave_run(act == &"restart")   # not through the menu action: that would show the next ad


## Watched to the end: the same run goes on with fresh sparks (and one life, with lives on). Closed early or failed: back to the game-over screen.
func _on_ad_finished(earned: bool) -> void:
	if not _ad_open:
		return
	_ad_open = false
	if not earned:
		_show_over_menu()
		return
	ad_continues += 1
	if lives_on:
		lives.add()
		hud.set_lives(lives.lives)
	_refill_for_new_life()
	menus.hide_menu()
	state = State.PLAYING
	_start_music()
	hud.popup("+%d SPARKS" % Config.START_BALLS, Hud.TEAL)


func _end_game() -> void:
	state = State.OVER
	SavedGame.clear()
	var rec := _record_run()
	menus.over_title = "OUT OF LIVES" if (lives.is_out() and endless and lives_on) else "OUT OF SPARKS"
	music.stop()
	hud.flash("")
	sfx.play(sfx.snd_over)
	var res := strategy.finish_run(false, balls_left, Config.START_BALLS)
	_over_lines = ["Reached " + _distance_text()] + _record_lines(rec) + _summary_lines(res)
	_show_over_menu()


## Saves the highest record (longest distance, most points) when this is real play. {} for test runs.
func _record_run() -> Dictionary:
	if not persist_run:
		return {}
	return Records.submit("endless" if endless else "campaign", score, strategy.points)


func _record_lines(rec: Dictionary) -> Array:
	if rec.is_empty():
		return []
	if rec.new_distance or rec.new_points:
		return ["NEW RECORD!   %d m   %d pts" % [rec.best.distance, rec.best.points]]
	return ["Best   %d m   %d pts" % [rec.best.distance, rec.best.points]]


func _best_text() -> String:
	if not persist_run:
		return ""
	var b := Records.best("endless" if endless else "campaign")
	return "BEST  %d m   %d pts" % [b.distance, b.points] if int(b.distance) > 0 else ""


## End-of-run breakdown (session only: nothing is saved).
func _summary_lines(res: Dictionary) -> Array:
	return [
		"Points %d   Best combo X%d" % [res.points, res.best_mult],
		"Accuracy %d.%d%%  (%d hits / %d shots)" % [res.accuracy_pm / 10, res.accuracy_pm % 10, res.hit, res.valid_shots],
		"Sparks left %d   Skill refunds +%d   Crashes %d" % [balls_left, res.skill_recovered, res.crashes],
	]


func _win() -> void:
	state = State.OVER
	SavedGame.clear()
	var rec := _record_run()
	hud.show_stats(balls_left, int(Config.LEVEL_LENGTH))
	sfx.play(sfx.snd_win)
	var res := strategy.finish_run(true, balls_left, Config.START_BALLS)
	menus.show_menu(&"complete", ["%d m flown   -   %d / 3 STARS" % [int(Config.LEVEL_LENGTH), res.stars]] + _record_lines(rec) + _summary_lines(res))
