extends SceneTree
## HUD draw-call experiments (windowed): which text/drawing strategy costs how many draw calls?
## Run: Godot --path . -s tests/hud_probe.gd

var variants := []
var cur: Node
var step := 0
var base := 0


func _initialize() -> void:
	DisplayServer.window_set_size(Vector2i(1280, 720))
	var mk := func(f: Callable) -> void: variants.append(f)
	mk.call(func(p: Control): pass)
	mk.call(func(p: Control): p.add_child(_label("142 / 500 m", 28, 0)))
	mk.call(func(p: Control): p.add_child(_label("142 / 500 m", 28, 8)))
	mk.call(func(p: Control): p.add_child(_label("142", 28, 0)))
	mk.call(func(p: Control): p.add_child(_label("1", 28, 0)))
	mk.call(func(p: Control): p.add_child(_label("SPARKS", 18, 0)))
	mk.call(func(p: Control): p.add_child(_Draw.new(0)))
	mk.call(func(p: Control): p.add_child(_Draw.new(1)))
	mk.call(func(p: Control): p.add_child(_Draw.new(2)))
	mk.call(func(p: Control): p.add_child(_Draw.new(3)))
	mk.call(func(p: Control): p.add_child(_Draw.new(4)))
	mk.call(func(p: Control): p.add_child(_ColorRect.new()))
	mk.call(func(p: Control): p.add_child(_Draw.new(5)))
	mk.call(func(p: Control): p.add_child(_Draw.new(6)))
	mk.call(func(p: Control): p.add_child(_Draw.new(7)))
	mk.call(func(p: Control): p.add_child(_Draw.new(8)))
	mk.call(func(p: Control): p.add_child(_Draw.new(9)))


func _label(t: String, size: int, outline: int) -> Label:
	var l := Label.new()
	l.text = t
	l.position = Vector2(100, 100)
	l.add_theme_font_size_override("font_size", size)
	if outline > 0:
		l.add_theme_color_override("font_outline_color", Color.BLACK)
		l.add_theme_constant_override("outline_size", outline)
	return l


class _ColorRect extends ColorRect:
	func _init() -> void:
		color = Color.RED
		position = Vector2(300, 300)
		size = Vector2(100, 40)


class _Draw extends Control:
	var kind := 0
	func _init(k: int) -> void:
		kind = k
		set_anchors_preset(Control.PRESET_FULL_RECT)
	func _pts() -> PackedVector2Array:
		var a := PackedVector2Array()
		for i in 40:
			a.append(Vector2(100 + i * 10, 100))
			a.append(Vector2(100 + i * 10 + 6, 140 + (i % 3) * 10))
		return a
	func _draw() -> void:
		var f := ThemeDB.fallback_font
		match kind:
			0: draw_arc(Vector2(200, 200), 80, 0, 4.0, 48, Color.WHITE, 14.0, true)
			1: draw_string(f, Vector2(100, 100), "142 / 500 m", HORIZONTAL_ALIGNMENT_LEFT, -1, 28, Color.WHITE)
			2: draw_line(Vector2(0, 0), Vector2(200, 0), Color.WHITE, 6.0, true)
			3: draw_circle(Vector2(100, 100), 8.0, Color.WHITE)
			5: draw_multiline(_pts(), Color.WHITE, 4.0, false)
			6: draw_multiline(_pts(), Color.WHITE, 4.0, true)
			7:
				draw_multiline(_pts(), Color.BLACK, 8.0, false)
				draw_multiline(_pts(), Color.WHITE, 4.0, false)
			8: draw_arc(Vector2(200, 200), 80, 0, 4.0, 48, Color.WHITE, 14.0, false)
			9: draw_polyline(_pts(), Color.WHITE, 4.0, false)
			4: draw_colored_polygon(PackedVector2Array([Vector2(0, -11), Vector2(10, 0), Vector2(0, 11)]), Color.WHITE)


func _process(_d: float) -> bool:
	step += 1
	if step % 5 != 0:
		return false
	var idx := step / 5 - 1
	var d := int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	if idx >= 1 and idx <= variants.size():
		print("variant %d: draws=%d" % [idx - 1, d])
	if cur != null:
		cur.queue_free()
	if idx >= variants.size():
		quit()
		return true
	cur = Control.new()
	cur.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(cur)
	variants[idx].call(cur)
	return false
