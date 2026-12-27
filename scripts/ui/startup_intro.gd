class_name StartupIntro
extends CanvasLayer
## The logo animation shown once when the game starts (replaces the engine's opening screen). About three seconds:
## a spark lights up, the glass ring assembles around it, the spark bursts out through the side, the name follows it.
## A tap, click or key skips it. The boot image shows the same small spark, so the change-over is not visible.

signal finished

const LENGTH := 3.3
const BURST := 1.25            # the spark hits the glass
const FADE := 0.5
const SPARK_START := 0.09      # spark radius (mark space) on the boot image

static var shown := false      # once per launch, not every time the main menu is opened

var t := 0.0
var sfx: Sfx
var canvas: Control
var _cues := []                # [time, stream, volume, pitch]


func _init(s: Sfx = null) -> void:
	sfx = s


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 50
	canvas = Control.new()
	canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	canvas.mouse_filter = Control.MOUSE_FILTER_STOP
	canvas.draw.connect(_draw_frame)
	add_child(canvas)
	if sfx != null:
		sfx.process_mode = Node.PROCESS_MODE_ALWAYS   # a saved run comes back paused; the intro is heard anyway
		for i in 5:
			_cues.append([0.42 + i * 0.12, sfx.snd_streak[i * 2], -14.0, 1.0])
		_cues.append([BURST - 0.12, sfx.snd_throw, -4.0, 0.8])
		_cues.append([BURST, sfx.snd_break["frost"], -1.0, 0.85])
		_cues.append([BURST + 0.45, sfx.snd_combo_up, -8.0, 0.8])


func _process(delta: float) -> void:
	advance(minf(delta, 0.05))   # the first frames after loading can be long


func advance(delta: float) -> void:
	t += delta
	while not _cues.is_empty() and t >= _cues[0][0]:
		var c: Array = _cues.pop_front()
		sfx.play(c[1], c[2], c[3])
	if t >= LENGTH:
		_done()
		return
	canvas.modulate.a = 1.0 - smoothstep(LENGTH - FADE * 0.5, LENGTH, t)
	canvas.queue_redraw()


func _input(event: InputEvent) -> void:
	if (event is InputEventScreenTouch or event is InputEventMouseButton or event is InputEventKey) and event.is_pressed():
		get_viewport().set_input_as_handled()
		if t > 0.15:
			_cues.clear()
			t = maxf(t, LENGTH - FADE)


func _done() -> void:
	set_process(false)
	if sfx != null:
		sfx.process_mode = Node.PROCESS_MODE_INHERIT
	finished.emit()
	queue_free()


static func _span(x: float, a: float, b: float) -> float:
	return clampf((x - a) / (b - a), 0.0, 1.0)


static func _out(x: float) -> float:
	return 1.0 - pow(1.0 - x, 3.0)


## Overshoots a little before settling.
static func _back(x: float) -> float:
	var u := x - 1.0
	return 1.0 + 2.2 * u * u * u + 1.2 * u * u


func _draw_frame() -> void:
	# the logo first sinks into the background colour, then the background clears: it never mixes with the menu
	var sink := smoothstep(LENGTH - FADE, LENGTH - FADE * 0.5, t)
	if sink < 1.0:
		draw_at(canvas, canvas.size, t)
	canvas.draw_rect(Rect2(Vector2.ZERO, canvas.size), Color(LogoArt.BG, sink))


## The whole animation as a function of time, so any moment can be drawn (tests, screenshots, boot image at 0).
static func draw_at(ci: CanvasItem, size: Vector2, time: float) -> void:
	ci.draw_rect(Rect2(Vector2.ZERO, size), LogoArt.BG)
	var centre := size * 0.5
	var unit := minf(size.y * 0.2, size.x * 0.115)    # radius of the hexagon
	var slide := smoothstep(0.0, 1.0, _span(time, BURST + 0.12, BURST + 0.62))
	var burst := _span(time, BURST, BURST + 0.5)
	var shake := (1.0 - _span(time, BURST, BURST + 0.35)) if time >= BURST else 0.0
	var mark := centre + Vector2(-2.05 * unit * slide, 0.0)
	mark += Vector2(sin(time * 90.0), cos(time * 77.0)) * shake * unit * 0.05
	var xf := Transform2D(0.0, Vector2(unit, unit), 0.0, mark)

	# background light: violet while it builds, warm after the burst
	var amb := smoothstep(0.0, 1.0, _span(time, 0.2, 1.1))
	LogoArt.draw_glow(ci, centre, size.x * 0.5, Color(LogoArt.VIOLET, 0.2 * amb))
	if burst > 0.0:
		LogoArt.draw_glow(ci, xf * LogoArt.HEAD, unit * 7.0, Color(LogoArt.AMBER, 0.26 * (1.0 - burst * 0.6)))

	# speed lines after the burst
	if time > BURST:
		for i in 14:
			var h := fposmod(sin(i * 12.9898) * 43758.5453, 1.0)
			var h2 := fposmod(sin(i * 78.233) * 24634.6345, 1.0)
			var k := _out(_span(time, BURST + h * 0.12, BURST + 0.55 + h * 0.3))
			var y := centre.y + (h2 - 0.5) * unit * 4.4
			var x := centre.x + lerpf(-0.2, 1.3, k) * size.x * 0.6
			ci.draw_line(Vector2(x - unit * (1.5 + h * 2.0), y), Vector2(x, y), Color(LogoArt.ICE if i % 3 else LogoArt.AMBER, 0.35 * (1.0 - k)), maxf(1.0, unit * 0.02), true)

	# ring pieces fly in one after another
	for i in LogoArt.PIECES.size():
		var k := _span(time, 0.3 + i * 0.12, 0.72 + i * 0.12)
		if k <= 0.0:
			continue
		var dir := (LogoArt.corner(LogoArt.PIECES[i][0], 1.0) + LogoArt.corner(LogoArt.PIECES[i][0] + 1, 1.0)).normalized()
		var off := dir * (1.0 - _back(k)) * 3.2
		var turn := Transform2D((1.0 - _out(k)) * (2.0 if i % 2 else -2.0), off)
		var hot := 1.0 - _span(time, 0.66 + i * 0.12, 0.95 + i * 0.12)
		LogoArt.draw_piece(ci, i, xf * turn, smoothstep(0.0, 0.4, k), time < BURST, Color(1, 1, 1, 0.75 * hot))
	if time >= BURST:
		LogoArt.draw_shards(ci, xf, _out(burst))
		# extra splinters that fly off and vanish
		for i in 12:
			var h := fposmod(sin(i * 39.425) * 43758.5453, 1.0)
			var a := lerpf(-1.25, 0.75, float(i) / 11.0)
			var fly := _out(_span(time, BURST, BURST + 0.7))
			var p := Vector2(0.9, -0.1) + Vector2(cos(a), sin(a)) * fly * (1.2 + h * 2.4)
			var s := (0.05 + 0.09 * h) * (1.0 - fly * 0.5)
			var tri := PackedVector2Array([Vector2(-s, s * 0.6), Vector2(s, 0.0), Vector2(-s * 0.4, -s)])
			LogoArt.poly(ci, tri, xf * Transform2D(h * 6.0 + fly * 5.0, p), Color(LogoArt.ICE, (1.0 - fly) * 0.9))
		var ring := _out(_span(time, BURST, BURST + 0.45))
		if ring < 1.0:
			ci.draw_arc(xf * Vector2(0.9, 0.0), unit * (0.3 + ring * 2.6), 0.0, TAU, 64, Color(1.0, 0.85, 0.6, (1.0 - ring) * 0.8), unit * 0.07 * (1.0 - ring) + 1.0, true)

	# the spark: lights up, pulls back, shoots out
	var grow := _out(_span(time, 0.0, 0.5))
	var pull := smoothstep(0.0, 1.0, _span(time, BURST - 0.4, BURST - 0.12))
	var shoot := pow(_span(time, BURST - 0.1, BURST + 0.06), 2.0)
	var head := Vector2(lerpf(-0.3 * pull, LogoArt.HEAD.x, shoot), LogoArt.HEAD.y * grow)
	var tail := Vector2(lerpf(head.x, LogoArt.TAIL.x, shoot), head.y)
	var r := lerpf(SPARK_START, LogoArt.HEAD_R, grow) * (1.0 - 0.25 * pull * (1.0 - shoot)) * (1.0 + 0.04 * sin(time * 9.0) * grow)
	LogoArt.draw_spark(ci, xf, tail, head, r, 1.0 + shake)

	# the name, letter by letter
	var h := unit * 0.92
	var x0 := centre.x - 0.5 * unit
	var idx := 0
	for row in 2:
		var word: String = ["GLASS", "RUSH"][row]
		for c in word.length():
			var k := _span(time, BURST + 0.3 + idx * 0.045, BURST + 0.62 + idx * 0.045)
			idx += 1
			if k <= 0.0:
				continue
			var at := Vector2(x0 + (1.0 - _out(k)) * unit * 1.1, centre.y + (-1.08 if row == 0 else 0.1) * h)
			var lx := Transform2D(0.0, Vector2(h, h), 0.0, at)
			var u := float(c) / 4.0
			var col := LogoArt.ICE.lerp(Color(0.85, 0.97, 1.0), 1.0 - u) if row == 0 else LogoArt.HOT.lerp(LogoArt.AMBER, 0.35 + u * 0.65)
			var gleam := 1.0 - minf(absf(_span(time, 2.15, 2.75) * 1.5 - 0.2 - u) * 5.0, 1.0)
			col = col.lerp(Color.WHITE, maxf(1.0 - k, gleam * 0.9))
			for p in LogoArt.letter(word[c], c * LogoArt.ADVANCE):
				LogoArt.poly(ci, p, lx, Color(col, _out(k)))
	# white flash of the break
	if shake > 0.0:
		ci.draw_rect(Rect2(Vector2.ZERO, size), Color(1.0, 0.95, 0.85, 0.4 * shake * shake))
