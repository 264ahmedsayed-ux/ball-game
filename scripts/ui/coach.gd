class_name Coach
extends CanvasLayer
## Teaches new players inside the run. When something is met for the first time the run freezes, the real thing is
## ringed and one short text explains it. TARGET lessons (glass, pod, crystals) go on when the player taps the ringed
## thing; the others point at a HUD read-out and go on with any tap. Each lesson is shown once (GameSettings.lessons).

const NEAR := 6.0            # a target lesson starts between these distances (m) in front of the camera
const FAR := 22.0
const GAP := 1.0             # seconds of normal play between two lessons, to see what the last one did
const MIN_SHOW := 0.45       # a tap this soon was meant for the game, not for the lesson
const MARGIN := 40.0

## The first three come in this order; the rest wait until their subject turns up.
const INTRO: Array[StringName] = [&"glass", &"sparks", &"lives"]
const LATER: Array[StringName] = [&"pod", &"rush", &"slow", &"shield", &"streak"]

var game: Node3D             # main.gd
var lesson: StringName = &""
var target: Obstacle = null
var _shown := 0.0
var _gap := 0.0
var _nudge := 0.0            # > 0: the player tapped beside the target, the ring jumps

var canvas: Control
var panel: PanelContainer
var title: Label
var body: Label
var hint: Label
var skip_btn: Button


func _init(g: Node3D) -> void:
	game = g


func _ready() -> void:
	layer = 5   # above the HUD, below the menus
	visible = false
	canvas = Control.new()
	canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	canvas.draw.connect(_draw_marker)
	add_child(canvas)

	panel = PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_theme_stylebox_override("panel", MenuLayer._box(Color(0.05, 0.04, 0.13, 0.94), Color(0.7, 0.5, 1.0, 0.7), 3, 20, 22))
	canvas.add_child(panel)
	var box := VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(box)
	title = _label(box, 40, Hud.AMBER)
	body = _label(box, 28, Hud.CREAM)
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.custom_minimum_size = Vector2(560, 0)
	hint = _label(box, 22, Hud.TEAL)

	skip_btn = Button.new()
	skip_btn.text = "SKIP LESSONS"
	skip_btn.focus_mode = Control.FOCUS_NONE
	skip_btn.add_theme_font_size_override("font_size", 24)
	skip_btn.add_theme_stylebox_override("normal", MenuLayer._box(Color(0.13, 0.10, 0.27, 0.95), Color(Hud.CREAM, 0.5), 2, 12, 14))
	skip_btn.pressed.connect(skip_all)
	canvas.add_child(skip_btn)


func _label(parent: Node, font_size: int, col: Color) -> Label:
	var l := Label.new()
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", col)
	parent.add_child(l)
	return l


static func text_of(id: StringName) -> Array:
	match id:
		&"glass": return ["TAP THE GLASS", "You fly forward by yourself. Break what blocks you before you hit it."]
		&"sparks": return ["YOUR SPARKS", "Every tap costs 1 spark. Crashing costs more. No sparks left ends the run."]
		&"lives": return ["YOUR LIVES", "Out of sparks costs a life and gives you %d new sparks. You have %d lives." % [Config.START_BALLS, Config.LIVES_START]]
		&"pod": return ["TAP THE POD", "It gives you %d sparks back." % Config.CRYSTAL_BONUS]
		&"rush": return ["TAP THE RUSH CRYSTAL", "Unlimited sparks for %d seconds." % int(Config.POWERUP_DURATION)]
		&"slow": return ["TAP THE SLOW TIME CRYSTAL", "Everything slows down for %d seconds." % int(Config.POWERUP_DURATION)]
		&"shield": return ["YOU HAVE A SHIELD", "It blocks one crash. An X%d combo gives you a new one." % Config.SHIELD_COMBO_MULT]
		&"streak": return ["MORE BALLS PER TAP", "Keep hitting without a miss and every tap throws more balls, still for 1 spark."]
	return ["", ""]


## Called every frame of play. True = a lesson is on screen and the run must stand still.
func update(delta: float) -> bool:
	if lesson != &"":
		_shown += delta
		_nudge = maxf(0.0, _nudge - delta)
		_layout()   # the wrapped text only knows its height a frame after it is set
		canvas.queue_redraw()
		return true
	_gap = maxf(0.0, _gap - delta)
	if _gap > 0.0:
		return false
	for id in INTRO:
		if id == &"lives" and not (game.endless and game.lives_on):
			continue
		if not GameSettings.lessons.has(id):
			return _try(id)   # the introduction keeps its order
	for id in LATER:
		if not GameSettings.lessons.has(id) and _try(id):
			return true
	return false


func _try(id: StringName) -> bool:
	target = null
	match id:
		&"glass", &"pod", &"rush", &"slow":
			target = _find(id)
			if target == null or game.balls_left <= 0:
				return false
		&"shield":
			if game.shield.hits_left <= 0:
				return false
		&"streak":
			if game.streak.balls_per_tap() < 2:
				return false
	_open(id)
	return true


static func _is_subject(id: StringName, d: ObstacleDef) -> bool:
	match id:
		&"glass": return d.category == ObstacleDef.Category.MANDATORY and d.shape == ObstacleDef.Shape.SLAB and d.hp == 1
		&"pod": return d.id == &"seed_pod"
	return d.powerup == id


## The nearest matching obstacle that is on screen and has nothing in front of it.
func _find(id: StringName) -> Obstacle:
	var cam: Camera3D = game.cam
	var area := canvas.get_viewport_rect().grow(-MARGIN)
	for o: Obstacle in game.field.between(cam.position.z - NEAR, cam.position.z - FAR):
		if not _is_subject(id, o.def):
			continue
		var p := _screen_pos(o)
		if not area.has_point(p) or game.hud.blocks(p):
			continue
		var seen: Array = []
		Projectiles.aim_depth(game.field, cam.project_ray_origin(p), cam.project_ray_normal(p), seen)
		if not seen.is_empty() and seen[0] == o:
			return o
	return null


func _screen_pos(o: Obstacle) -> Vector2:
	return game.cam.unproject_position(Vector3(o.pos.x, o.pos.y, o.z_now()))


func _open(id: StringName) -> void:
	lesson = id
	_shown = 0.0
	_nudge = 0.0
	var t := text_of(id)
	title.text = t[0]
	body.text = t[1]
	hint.text = "TAP TO CONTINUE"
	hint.visible = target == null
	visible = true
	_layout()
	canvas.queue_redraw()


## The text goes to the half of the screen the ring is not in.
func _layout() -> void:
	var vp := canvas.get_viewport_rect().size
	var ins: Vector4 = game.hud.safe_insets()
	body.size.x = body.custom_minimum_size.x   # wrap at the real width, or the box comes out as tall as the screen
	panel.reset_size()
	var sz := panel.get_combined_minimum_size()
	var low := marker().y < vp.y * 0.55
	panel.position = Vector2((vp.x - sz.x) * 0.5, vp.y - sz.y - MARGIN - ins.w if low else MARGIN + ins.y)
	skip_btn.reset_size()
	skip_btn.position = Vector2(24.0 + ins.x, vp.y - skip_btn.get_combined_minimum_size().y - 24.0 - ins.w)


## Centre (x, y) and radius (z) of the ring, in screen units.
func marker() -> Vector3:
	if target != null:
		var p := _screen_pos(target)
		var size := target.def.half.x if target.def.shape == ObstacleDef.Shape.SPHERE else maxf(target.def.half.x, target.def.half.y)
		var edge: Vector2 = game.cam.unproject_position(Vector3(target.pos.x + size, target.pos.y, target.z_now()))
		return Vector3(p.x, p.y, clampf(p.distance_to(edge) * 1.25, 60.0, 190.0))
	var c: Control = {&"sparks": game.hud.ammo, &"lives": game.hud.lives_meter, &"shield": game.hud.shield,
		&"streak": game.hud.streak_meter}[lesson]
	var r := c.get_global_rect()
	return Vector3(r.get_center().x, r.get_center().y, maxf(r.size.x, r.size.y) * 0.5 + 10.0)


## A tap while a lesson is open. Returns where to shoot, or Vector2.INF for no shot.
func tap(pos: Vector2) -> Vector2:
	if _shown < MIN_SHOW:
		return Vector2.INF
	if target == null:
		_close()
		return Vector2.INF
	var m := marker()
	var at := Vector2(m.x, m.y)
	if pos.distance_to(at) > m.z * 1.2:
		_nudge = 0.4
		return Vector2.INF
	_close()
	return at   # straight at the middle: the first shot of a new player always hits


func _close() -> void:
	GameSettings.learn(lesson)
	_end()


func skip_all() -> void:
	for id in INTRO + LATER:
		GameSettings.learn(id)
	_end()


func _end() -> void:
	lesson = &""
	target = null
	visible = false
	_gap = GAP


## True over the SKIP button: that touch is not a shot.
func blocks(pos: Vector2) -> bool:
	return lesson != &"" and skip_btn.get_global_rect().grow(10.0).has_point(pos)


func _draw_marker() -> void:
	if lesson == &"":
		return
	var m := marker()
	var c := Vector2(m.x, m.y)
	var beat := 0.5 + 0.5 * sin(_shown * 5.0)
	var r := m.z + beat * 6.0 + (sin(_nudge * 40.0) * 14.0 if _nudge > 0.0 else 0.0)
	var col := Hud.CRIMSON if _nudge > 0.0 else Hud.TEAL
	canvas.draw_arc(c, r + 1500.0, 0.0, TAU, 96, Color(0.02, 0.01, 0.07, 0.55), 3000.0)   # dim everything but the ring
	canvas.draw_arc(c, r, 0.0, TAU, 64, col, 6.0, true)
	if target != null:   # a tapping finger: ripples run out from the point to touch
		for i in 2:
			var k := fmod(_shown * 0.9 + i * 0.5, 1.0)
			canvas.draw_arc(c, 10.0 + k * m.z * 0.8, 0.0, TAU, 48, Color(Hud.CREAM, 1.0 - k), 5.0, true)
		canvas.draw_circle(c, 10.0 + beat * 3.0, Hud.CREAM)
