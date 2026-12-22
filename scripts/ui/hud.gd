class_name Hud
extends CanvasLayer
## Landscape heads-up display, composed for a wide screen (not a rotated portrait one):
##   top-left   ammo arc (the resource you manage)
##   top-centre journey track (distance to the finish)
##   top-right  pause button
##   centre     short feedback flashes (+5 / -10 / COMBO)
## Everything is anchored, so it follows any aspect ratio (phones 20:9, tablets 4:3),
## and offset by the device safe area (notches, rounded corners).

signal pause_pressed

const EDGE := 24.0   # base distance from the screen edge, in design units

const TEAL := Color(0.35, 1.0, 0.85)
const AMBER := Color(1.0, 0.7, 0.25)
const CRIMSON := Color(1.0, 0.25, 0.2)
const CREAM := Color(0.97, 0.93, 0.85)

var root: Control
var ammo: AmmoGauge
var track: JourneyTrack
var pause_btn: Button
var flash_label: Label
var debug_label: Label
var debug_text := ""
var tap_fx: TapFx
var banner: Banner
var combo: ComboMeter
var shield: ShieldIndicator
var rush_ind: ShieldIndicator
var slow_ind: ShieldIndicator
var streak_meter: StreakMeter
var lives_meter: LivesMeter
var shield_tint: ColorRect   # full-screen teal filter while the shield is up
var feed: PopupFeed
var msg_timer := 0.0


func _ready() -> void:
	root = Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	tap_fx = TapFx.new()
	tap_fx.set_anchors_preset(Control.PRESET_FULL_RECT)
	tap_fx.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(tap_fx)

	shield_tint = ColorRect.new()
	shield_tint.set_anchors_preset(Control.PRESET_FULL_RECT)
	shield_tint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shield_tint.color = Color(TEAL.r, TEAL.g, TEAL.b, 0.0)
	shield_tint.visible = false
	root.add_child(shield_tint)

	ammo = AmmoGauge.new()
	ammo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(ammo)

	track = JourneyTrack.new()
	track.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(track)

	pause_btn = PauseButton.new()
	pause_btn.pressed.connect(func(): pause_pressed.emit())
	root.add_child(pause_btn)

	combo = ComboMeter.new()
	combo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(combo)

	lives_meter = LivesMeter.new()
	lives_meter.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(lives_meter)

	streak_meter = StreakMeter.new()
	streak_meter.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(streak_meter)

	shield = ShieldIndicator.new()
	shield.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(shield)
	rush_ind = ShieldIndicator.new()
	rush_ind.label = "RUSH"
	rush_ind.col = AMBER
	rush_ind.duration = Config.POWERUP_DURATION
	rush_ind.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(rush_ind)
	slow_ind = ShieldIndicator.new()
	slow_ind.label = "SLOW TIME"
	slow_ind.col = Color(0.45, 0.72, 1.0)
	slow_ind.duration = Config.POWERUP_DURATION
	slow_ind.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(slow_ind)

	feed = PopupFeed.new()
	feed.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(feed)

	banner = Banner.new()
	banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(banner)

	flash_label = _label(56, CREAM)
	flash_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root.add_child(flash_label)

	# The debug overlay (text = one draw call per glyph) exists only in debug builds and is OFF by
	# default: F3 toggles it. Release builds never create it.
	if OS.is_debug_build():
		debug_label = _label(20, Color(1, 1, 1, 0.75))
		debug_label.visible = false
		root.add_child(debug_label)

	get_viewport().size_changed.connect(_layout)
	_layout()


func _label(size: int, color: Color) -> Label:
	var l := Label.new()
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", Color(0.03, 0.02, 0.1, 0.95))
	l.add_theme_constant_override("outline_size", 10)
	return l


## Safe-area insets (left, top, right, bottom) converted to viewport units. Zero off-mobile.
func safe_insets() -> Vector4:
	if not OS.has_feature("mobile"):
		return Vector4.ZERO
	var win := Vector2(DisplayServer.window_get_size())
	var safe := DisplayServer.get_display_safe_area()
	if win.x <= 0.0 or win.y <= 0.0 or safe.size.x <= 0:
		return Vector4.ZERO
	var vp := get_viewport().get_visible_rect().size
	var sx := vp.x / win.x
	var sy := vp.y / win.y
	return Vector4(
		maxf(0.0, safe.position.x * sx), maxf(0.0, safe.position.y * sy),
		maxf(0.0, (win.x - safe.end.x) * sx), maxf(0.0, (win.y - safe.end.y) * sy))


func _place(c: Control, anchor_x: float, anchor_y: float, size: Vector2, off: Vector2) -> void:
	c.anchor_left = anchor_x
	c.anchor_right = anchor_x
	c.anchor_top = anchor_y
	c.anchor_bottom = anchor_y
	# offset is measured from the anchored edge; size grows away from that edge
	var left := off.x - size.x * anchor_x
	var top := off.y - size.y * anchor_y
	c.offset_left = left
	c.offset_top = top
	c.offset_right = left + size.x
	c.offset_bottom = top + size.y


func _layout() -> void:
	var ins := safe_insets()
	_place(ammo, 0.0, 0.0, Vector2(250, 118), Vector2(EDGE + ins.x, EDGE * 0.5 + ins.y))
	_place(pause_btn, 1.0, 0.0, Vector2(84, 84), Vector2(-(EDGE + ins.z), EDGE + ins.y))
	_place(track, 0.5, 0.0, Vector2(460, 64), Vector2(0, EDGE + ins.y))
	_place(combo, 0.0, 0.0, Vector2(250, 78), Vector2(EDGE + ins.x, EDGE * 0.5 + 150.0 + ins.y))
	_place(shield, 0.0, 0.0, Vector2(250, 56), Vector2(EDGE + ins.x, EDGE * 0.5 + 238.0 + ins.y))
	_place(lives_meter, 1.0, 1.0, Vector2(140, 44), Vector2(-(EDGE + ins.z), -(EDGE * 0.5 + ins.w)))
	_place(rush_ind, 0.0, 0.0, Vector2(250, 56), Vector2(EDGE + ins.x, EDGE * 0.5 + 366.0 + ins.y))
	_place(slow_ind, 0.0, 0.0, Vector2(250, 56), Vector2(EDGE + ins.x, EDGE * 0.5 + 420.0 + ins.y))
	_place(streak_meter, 0.0, 0.0, Vector2(250, 64), Vector2(EDGE + ins.x, EDGE * 0.5 + 296.0 + ins.y))
	_place(feed, 1.0, 0.0, Vector2(300, 220), Vector2(-(EDGE + ins.z), 120.0 + ins.y))
	_place(banner, 0.5, 0.0, Vector2(900, 90), Vector2(0, 110 + ins.y))
	_place(flash_label, 0.5, 0.0, Vector2(700, 80), Vector2(0, 120 + ins.y))
	if debug_label != null:
		_place(debug_label, 0.0, 1.0, Vector2(760, 30), Vector2(EDGE + ins.x, -(EDGE * 0.5 + ins.w)))


## True if a viewport-space point is over an interactive HUD element (don't fire there).
func blocks(pos: Vector2) -> bool:
	return pause_btn.visible and pause_btn.get_global_rect().grow(14.0).has_point(pos)


func flash(text: String) -> void:
	flash_label.text = text
	msg_timer = 0.6


## Chamber banner: the flash label, shown longer (a name, not a +5).
func announce(text: String) -> void:
	banner.show_text(text)


## Strategy layer read-out: multiplier, progress to the next tier, points.
func set_combo(steps: int, points: int) -> void:
	combo.set_values(steps, points)


## Timed power-ups: a draining ring each while RUSH / SLOW TIME last (seconds left, 0 = off).
func set_powerups(rush_left: float, slow_left: float) -> void:
	rush_ind.set_state(1 if rush_left > 0.0 else 0, rush_left)
	slow_ind.set_state(1 if slow_left > 0.0 else 0, slow_left)


## Shield read-out: a ring that drains with the remaining time. Hidden while there is no shield.
func set_shield(hits_left: int, time_left: float) -> void:
	shield.set_state(hits_left, time_left)
	var on := hits_left > 0
	shield_tint.visible = on
	if on:
		# soft teal wash; pulses faster and fades in when the shield is about to run out
		var f := clampf(time_left / Config.SHIELD_DURATION, 0.0, 1.0)
		var a := 0.09
		if f < 0.3:
			a = 0.04 + 0.05 * (0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.012))
		shield_tint.color.a = a


## Lives left (hearts as crimson diamonds, spent ones dim). Pass 0 to hide them (campaign / lives off).
func set_lives(n: int) -> void:
	lives_meter.set_lives(n)


## Streak multi-ball read-out: streak count, balls per tap and progress to the next step.
func set_streak(streak: int, balls: int, to_next: int) -> void:
	streak_meter.set_values(streak, balls, to_next)


## Floating score popup ("+30 X3"); several can be alive, all drawn in one mesh.
func popup(text: String, col: Color = CREAM) -> void:
	feed.add(text, col)


func show_tap(pos: Vector2) -> void:
	tap_fx.add(pos)


func set_debug(text: String) -> void:
	debug_text = text
	if debug_label != null and debug_label.visible:
		debug_label.text = text


func _unhandled_key_input(event: InputEvent) -> void:
	if debug_label != null and event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F3:
		debug_label.visible = not debug_label.visible
		debug_label.text = debug_text


## Endless mode: the track shows progress through the current level instead of the whole run.
func set_endless(on: bool) -> void:
	track.endless = on
	track._dirty = true
	track.queue_redraw()


func show_stats(balls_left: int, distance: int) -> void:
	ammo.set_value(balls_left)
	track.set_progress(distance)


func refresh(delta: float, balls_left: int, distance: int) -> void:
	show_stats(balls_left, distance)
	if msg_timer > 0.0:
		msg_timer -= delta
		if msg_timer <= 0.0:
			flash_label.text = ""


# ------------------------------------------------------------------ custom widgets
# Every widget is ONE mesh (UiGeo) drawn with ONE draw call, rebuilt only when its value changes.

## Ammo as a gauge arc: it drains as you fire and warms from teal to amber to crimson.
class AmmoGauge extends Control:
	var value := Config.START_BALLS
	var _shown := float(Config.START_BALLS)
	var _t := 0.0
	var _geo := UiGeo.new()
	var _mesh := ArrayMesh.new()
	var _dirty := true
	var rebuilds := 0

	func set_value(v: int) -> void:
		if v != value:
			value = v
			_dirty = true
			queue_redraw()

	func _process(delta: float) -> void:
		_t += delta
		var target := float(value)
		if absf(_shown - target) > 0.01:
			_shown = lerpf(_shown, target, minf(delta * 12.0, 1.0))
			_dirty = true
			queue_redraw()
		elif value <= 5:
			_dirty = true
			queue_redraw()   # low-ammo pulse

	func _draw() -> void:
		if _dirty:
			_rebuild()
		draw_mesh(_mesh, null)

	func _rebuild() -> void:
		_dirty = false
		rebuilds += 1
		var cap := float(maxi(Config.START_BALLS, value))
		var ratio := clampf(_shown / cap, 0.0, 1.0)
		var col := Hud.TEAL
		if ratio < 0.4:
			col = Hud.AMBER
		if ratio < 0.2:
			col = Hud.CRIMSON.lerp(Hud.AMBER, 0.5 + 0.5 * sin(_t * 9.0))
		var c := Vector2(size.x * 0.5, size.y - 18.0)
		var r := 80.0
		var a0 := PI * 0.8
		var a1 := PI * 2.2
		_geo.clear()
		_geo.arc(c, r, a0, a1, 14.0, Color(1, 1, 1, 0.12), 48, 1.5, true)
		if ratio > 0.0:
			_geo.arc(c, r, a0, a0 + (a1 - a0) * ratio, 14.0, col, 48, 1.5, true)
		var ol := Color(0.03, 0.02, 0.1, 0.95)
		_geo.outlined_text(str(value), c + Vector2(0, -40), 44.0, 5.0, Hud.CREAM, ol, 1.8)
		_geo.outlined_text("SPARKS", c + Vector2(0, 18), 15.0, 2.2, Color(1, 1, 1, 0.8), ol, 1.1)
		_geo.build(_mesh)


## A thin track from start to finish with a marker for how far you have come.
class JourneyTrack extends Control:
	var distance := 0
	var endless := false
	var _geo := UiGeo.new()
	var _mesh := ArrayMesh.new()
	var _dirty := true
	var rebuilds := 0

	func set_progress(d: int) -> void:
		if d != distance:
			distance = d
			_dirty = true
			queue_redraw()

	func _draw() -> void:
		if _dirty:
			_rebuild()
		draw_mesh(_mesh, null)

	func _rebuild() -> void:
		_dirty = false
		rebuilds += 1
		var pad := 12.0
		var y := size.y - 14.0
		var x0 := pad
		var x1 := size.x - pad
		var in_level := fposmod(float(distance), Config.LEVEL_LENGTH) if endless else float(distance)
		var p := clampf(in_level / Config.LEVEL_LENGTH, 0.0, 1.0)
		var xm := lerpf(x0, x1, p)
		_geo.clear()
		_geo.rect(Rect2(x0, y - 3.0, x1 - x0, 6.0), Color(1, 1, 1, 0.18))
		_geo.rect(Rect2(x0, y - 3.0, xm - x0, 6.0), Hud.AMBER)
		_geo.disc(Vector2(x1, y), 8.0, Color(1.0, 0.85, 0.3, 0.9))   # the finish gate
		_geo.diamond(Vector2(xm, y), 11.0, Hud.CREAM)
		var txt := "%d / %d m" % [mini(distance, int(Config.LEVEL_LENGTH)), int(Config.LEVEL_LENGTH)]
		if endless:
			txt = "LEVEL %d   %d m" % [LevelModel.level_of(distance) + 1, distance]
		_geo.outlined_text(txt, Vector2(size.x * 0.5, 2.0), 22.0, 3.0, Hud.CREAM, Color(0.03, 0.02, 0.1, 0.95), 1.6)
		_geo.build(_mesh)


## Small expanding ring where you tapped: confirms the shot and where it was aimed.
class TapFx extends Control:
	var taps: Array = []   # {pos, t}
	var _geo := UiGeo.new()
	var _mesh := ArrayMesh.new()

	func add(pos: Vector2) -> void:
		taps.append({"pos": pos, "t": 0.0})
		if taps.size() > 8:
			taps.pop_front()

	func _process(delta: float) -> void:
		if taps.is_empty():
			return
		for k in range(taps.size() - 1, -1, -1):
			taps[k].t += delta
			if taps[k].t > 0.3:
				taps.remove_at(k)
		queue_redraw()

	func _draw() -> void:
		if taps.is_empty():
			return
		_geo.clear()
		for tp in taps:
			var k: float = tp.t / 0.3
			_geo.arc(tp.pos, 14.0 + 46.0 * k, 0.0, TAU, 3.0, Color(1.0, 0.8, 0.4, 0.8 * (1.0 - k)), 28, 1.2)
		_geo.build(_mesh)
		draw_mesh(_mesh, null)


## The pause button: a round plate and two bars, one mesh (the Button supplies input only).
class PauseButton extends Button:
	var _geo := UiGeo.new()
	var _mesh := ArrayMesh.new()

	func _init() -> void:
		text = ""
		flat = true
		focus_mode = Control.FOCUS_NONE
		custom_minimum_size = Vector2(84, 84)
		for st in ["normal", "hover", "pressed", "focus", "disabled"]:
			add_theme_stylebox_override(st, StyleBoxEmpty.new())

	func _draw() -> void:
		var c := size * 0.5
		var plate := Color(0.07, 0.05, 0.16, 0.95 if button_pressed else 0.7)
		_geo.clear()
		_geo.disc(c, 42.0, Hud.AMBER.darkened(0.0) * Color(1, 1, 1, 0.8), 36)
		_geo.disc(c, 39.0, plate, 36, 0.0)
		_geo.rect(Rect2(c.x - 14.0, c.y - 15.0, 9.0, 30.0), Hud.CREAM)
		_geo.rect(Rect2(c.x + 5.0, c.y - 15.0, 9.0, 30.0), Hud.CREAM)
		_geo.build(_mesh)
		draw_mesh(_mesh, null)


## Chamber name banner: stroke text in ONE mesh (the flash Label would cost one draw per glyph).
class Banner extends Control:
	var text := ""
	var t := 0.0
	var _geo := UiGeo.new()
	var _mesh := ArrayMesh.new()
	const DURATION := 2.4

	func show_text(s: String) -> void:
		text = s
		t = DURATION
		queue_redraw()

	func _process(delta: float) -> void:
		if t > 0.0:
			t -= delta
			queue_redraw()

	func _draw() -> void:
		if t <= 0.0:
			return
		var a := clampf(minf(t, DURATION - t) * 3.0, 0.0, 1.0)   # fade in and out
		_geo.clear()
		_geo.outlined_text(text, Vector2(size.x * 0.5, 8.0), 52.0, 6.0, Color(Hud.CREAM.r, Hud.CREAM.g, Hud.CREAM.b, a), Color(0.03, 0.02, 0.1, 0.9 * a), 3.0)
		_geo.build(_mesh)
		draw_mesh(_mesh, null)


## Combo multiplier + progress bar to the next tier + points. One mesh, rebuilt only when a value changes.
class ComboMeter extends Control:
	var steps := 0
	var points := 0
	var _geo := UiGeo.new()
	var _mesh := ArrayMesh.new()
	var _dirty := true
	var rebuilds := 0
	const TIER_COLORS := [Color(0.7, 0.8, 0.9), Color(0.4, 0.9, 0.85), Color(0.5, 0.8, 1.0), Color(1.0, 0.75, 0.3), Color(1.0, 0.45, 0.35)]

	func set_values(s: int, p: int) -> void:
		if s != steps or p != points:
			steps = s
			points = p
			_dirty = true
			queue_redraw()

	func _draw() -> void:
		if _dirty:
			_rebuild()
		draw_mesh(_mesh, null)

	func _rebuild() -> void:
		_dirty = false
		rebuilds += 1
		var tier := StrategyTuning.tier_of(steps)
		var col: Color = TIER_COLORS[tier]
		var ol := Color(0.03, 0.02, 0.1, 0.95)
		_geo.clear()
		_geo.outlined_text("X%d" % (tier + 1), Vector2(16.0, 2.0), 34.0, 4.5, col, ol, 1.8, 0)
		_geo.outlined_text("%d PTS" % points, Vector2(size.x - 14.0, 12.0), 18.0, 2.6, Color(1, 1, 1, 0.9), ol, 1.2, 2)
		# progress to the next multiplier (full at x5)
		var x0 := 16.0
		var w := size.x - 32.0
		var y := 56.0
		var frac := 1.0
		if tier < StrategyTuning.TIER_STEPS.size() - 1:
			var a: int = StrategyTuning.TIER_STEPS[tier]
			var b: int = StrategyTuning.TIER_STEPS[tier + 1]
			frac = float(steps - a) / float(b - a)
		_geo.rect(Rect2(x0, y, w, 7.0), Color(1, 1, 1, 0.16))
		_geo.rect(Rect2(x0, y, w * clampf(frac, 0.0, 1.0), 7.0), col)
		_geo.build(_mesh)


## Lives: one diamond per life; the ones already spent stay as dim outlines. Hidden when there are no lives to show.
class LivesMeter extends Control:
	var lives := 0
	var shown := false
	var _geo := UiGeo.new()
	var _mesh := ArrayMesh.new()

	## Pass 0 to hide (campaign / lives off).
	func set_lives(n: int) -> void:
		if n == lives and shown == (n > 0 or shown):
			return
		lives = n
		shown = shown or n > 0
		queue_redraw()

	## A heart (two lobes and a point), centred on c, about 2r wide.
	func _heart(c: Vector2, r: float, col: Color) -> void:
		_geo.disc(c + Vector2(-r * 0.5, -r * 0.25), r * 0.55, col)
		_geo.disc(c + Vector2(r * 0.5, -r * 0.25), r * 0.55, col)
		_geo.tri(c + Vector2(-r * 0.98, -r * 0.05), c + Vector2(r * 0.98, -r * 0.05), c + Vector2(0.0, r * 1.05), col)

	func _draw() -> void:
		if not shown:
			return
		_geo.clear()
		var ol := Color(0.03, 0.02, 0.1, 0.95)
		var col := Hud.CRIMSON if lives > 0 else Color(1, 1, 1, 0.3)
		_heart(Vector2(size.x - 92.0, size.y * 0.5 + 1.0), 17.0, ol)   # outline
		_heart(Vector2(size.x - 92.0, size.y * 0.5 + 1.0), 14.0, col)
		_geo.outlined_text("X%d" % lives, Vector2(size.x - 4.0, size.y * 0.5 - 15.0), 30.0, 4.0, Hud.CREAM, ol, 1.8, 2)
		_geo.build(_mesh)
		draw_mesh(_mesh, null)


## Streak meter: "STREAK 12  x2" with a bar filling toward the next ball-count step. Hidden at streak 0.
class StreakMeter extends Control:
	var streak := 0
	var balls := 1
	var to_next := 0
	var _geo := UiGeo.new()
	var _mesh := ArrayMesh.new()
	var rebuilds := 0

	func set_values(s: int, b: int, n: int) -> void:
		if s != streak or b != balls or n != to_next:
			streak = s
			balls = b
			to_next = n
			queue_redraw()

	func _draw() -> void:
		if streak <= 0:
			return
		rebuilds += 1
		var ol := Color(0.03, 0.02, 0.1, 0.95)
		var col := Hud.CREAM if balls == 1 else Hud.TEAL
		_geo.clear()
		_geo.outlined_text("STREAK %d" % streak, Vector2(16.0, 2.0), 24.0, 3.2, col, ol, 1.6, 0)
		if balls > 1:
			_geo.outlined_text("X%d" % balls, Vector2(size.x - 14.0, 0.0), 30.0, 4.0, Hud.AMBER, ol, 1.8, 2)
		var frac := 1.0
		if to_next > 0:
			var prev := 0
			for t in Config.STREAK_TIERS:
				if streak >= int(t):
					prev = int(t)
			var nxt := streak + to_next
			frac = float(streak - prev) / float(nxt - prev)
		_geo.rect(Rect2(16.0, 40.0, size.x - 32.0, 7.0), Color(1, 1, 1, 0.16))
		_geo.rect(Rect2(16.0, 40.0, (size.x - 32.0) * clampf(frac, 0.0, 1.0), 7.0), col)
		_geo.build(_mesh)
		draw_mesh(_mesh, null)


## Shield indicator: teal ring that drains as the shield's time runs out, blinks when nearly gone.
class ShieldIndicator extends Control:
	var label := "SHIELD"
	var col := Hud.TEAL
	var duration := Config.SHIELD_DURATION
	var active := false
	var frac := 0.0
	var _t := 0.0
	var _geo := UiGeo.new()
	var _mesh := ArrayMesh.new()
	var rebuilds := 0

	func set_state(hits_left: int, time_left: float) -> void:
		var on := hits_left > 0
		var f := clampf(time_left / duration, 0.0, 1.0) if on else 0.0
		if on != active or absf(f - frac) > 0.004:
			active = on
			frac = f
			queue_redraw()

	func _process(delta: float) -> void:
		_t += delta
		if active and frac < 0.3:
			queue_redraw()   # low-time blink

	func _draw() -> void:
		if not active:
			return
		rebuilds += 1
		var alpha := 1.0
		if frac < 0.3:
			alpha = 0.55 + 0.45 * sin(_t * 12.0)
		var col := self.col
		col.a = alpha
		var ol := Color(0.03, 0.02, 0.1, 0.95)
		var c := Vector2(30.0, 28.0)
		_geo.clear()
		_geo.arc(c, 20.0, -PI * 0.5, PI * 1.5, 7.0, Color(1, 1, 1, 0.14), 40, 1.5, false)
		_geo.arc(c, 20.0, -PI * 0.5, -PI * 0.5 + TAU * frac, 7.0, col, 40, 1.5, false)
		_geo.disc(c, 8.0, Color(col.r, col.g, col.b, 0.35 * alpha))
		_geo.outlined_text(label, Vector2(66.0, 12.0), 26.0, 3.4, col, ol, 1.6, 0)
		_geo.build(_mesh)
		draw_mesh(_mesh, null)


## Short-lived score popups, newest at the top, floating up and fading. One mesh for all of them.
class PopupFeed extends Control:
	const LIFE := 1.3
	const MAX := 5
	var items: Array[Dictionary] = []     # {text, col, age}
	var _geo := UiGeo.new()
	var _mesh := ArrayMesh.new()
	var rebuilds := 0

	func add(text: String, col: Color) -> void:
		items.push_front({"text": text, "col": col, "age": 0.0})
		while items.size() > MAX:
			items.pop_back()
		queue_redraw()

	func _process(delta: float) -> void:
		if items.is_empty():
			return
		for it in items:
			it.age += delta
		while not items.is_empty() and items[-1].age >= LIFE:
			items.pop_back()
		queue_redraw()

	func _draw() -> void:
		if items.is_empty():
			return
		rebuilds += 1
		_geo.clear()
		var ol := Color(0.03, 0.02, 0.1, 0.9)
		for i in items.size():
			var it: Dictionary = items[i]
			var a := clampf((LIFE - it.age) * 3.0, 0.0, 1.0)
			var col: Color = it.col
			col.a = a
			var o := ol
			o.a = 0.9 * a
			_geo.outlined_text(it.text, Vector2(size.x, 4.0 + i * 36.0 - it.age * 14.0), 24.0, 3.2, col, o, 1.4, 2)
		_geo.build(_mesh)
		draw_mesh(_mesh, null)
