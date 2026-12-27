class_name MenuLayer
extends CanvasLayer
## Main menu, pause, game-over and level-complete screens, composed for landscape:
## a centred panel with the message on the left and the actions on the right.
## Built from containers, so it adapts to any aspect ratio. Runs while the tree is
## paused (process_mode = ALWAYS).

signal action(name: StringName)

var root: Control
var panel: PanelContainer
var title: Label
var subtitle: Label
var info: Label            # holds the text (tests / accessibility); drawn through info_img when baked
var info_img: TextureRect  # the end-screen summary baked ONCE into a texture: 1 draw instead of ~1 per glyph
var _bake_vp: SubViewport
var buttons_box: VBoxContainer
var legal: RichTextLabel   # scrolling text of the LICENCES page
var kind: StringName = &""
var best_text := ""                     # main.gd: "BEST  420 m", shown under the title of the main menu
var over_title := "OUT OF SPARKS"       # main.gd sets "OUT OF LIVES" when the lives ran out
var offer_ad := false                   # main.gd: game over shows WATCH AD (an ad is loaded)
var offer_privacy := false              # main.gd: settings show AD PRIVACY (where ad consent is required by law)
var return_kind: StringName = &"main"   # where SETTINGS -> BACK goes


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 10
	root = Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_STOP   # swallow input while a menu is open
	root.theme = _make_theme()
	root.visible = false
	add_child(root)

	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.01, 0.07, 0.6)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(center)

	panel = PanelContainer.new()
	center.add_child(panel)

	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 64)
	panel.add_child(hbox)

	var left := VBoxContainer.new()
	left.custom_minimum_size = Vector2(560, 0)
	left.alignment = BoxContainer.ALIGNMENT_CENTER
	left.add_theme_constant_override("separation", 14)
	hbox.add_child(left)

	title = Label.new()
	title.add_theme_font_size_override("font_size", 56)
	title.add_theme_color_override("font_color", Hud.AMBER)
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	left.add_child(title)

	subtitle = Label.new()
	subtitle.add_theme_font_size_override("font_size", 26)
	subtitle.add_theme_color_override("font_color", Color(0.75, 0.68, 1.0))
	subtitle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	left.add_child(subtitle)

	info = Label.new()
	info.add_theme_font_size_override("font_size", 32)
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	left.add_child(info)
	info_img = TextureRect.new()
	info_img.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	info_img.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	info_img.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	info_img.visible = false
	left.add_child(info_img)

	legal = RichTextLabel.new()
	legal.custom_minimum_size = Vector2(680, 430)
	legal.add_theme_font_size_override("normal_font_size", 20)
	legal.add_theme_color_override("default_color", Hud.CREAM)
	legal.visible = false
	legal.gui_input.connect(_drag_legal)
	left.add_child(legal)

	buttons_box = VBoxContainer.new()
	buttons_box.custom_minimum_size = Vector2(340, 0)
	buttons_box.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons_box.add_theme_constant_override("separation", 18)
	hbox.add_child(buttons_box)


static func _box(bg: Color, border: Color, bw: int, radius: int, margin := 0) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(bw)
	sb.set_corner_radius_all(radius)
	if margin > 0:
		sb.set_content_margin_all(margin)
	return sb


func _make_theme() -> Theme:
	var th := Theme.new()
	th.default_font_size = 32
	th.set_color("font_color", "Label", Hud.CREAM)
	var amber := Color(Hud.AMBER.r, Hud.AMBER.g, Hud.AMBER.b, 0.7)
	th.set_stylebox("panel", "PanelContainer", _box(Color(0.05, 0.04, 0.13, 0.92), Color(0.7, 0.5, 1.0, 0.55), 3, 24, 44))
	th.set_stylebox("normal", "Button", _box(Color(0.13, 0.10, 0.27, 0.95), amber, 3, 14, 12))
	th.set_stylebox("hover", "Button", _box(Color(0.2, 0.15, 0.38, 0.98), Hud.AMBER, 3, 14, 12))
	th.set_stylebox("pressed", "Button", _box(Color(0.55, 0.35, 0.1, 1.0), Hud.CREAM, 3, 14, 12))
	th.set_stylebox("focus", "Button", _box(Color(0, 0, 0, 0), Hud.CREAM, 4, 14))
	th.set_color("font_color", "Button", Hud.CREAM)
	th.set_color("font_hover_color", "Button", Color.WHITE)
	th.set_font_size("font_size", "Button", 34)
	return th


func is_open() -> bool:
	return root.visible


func blocks(_pos: Vector2) -> bool:
	return root.visible


## kind: main | pause | over | complete. lines: info text lines.
func show_menu(menu_kind: StringName, lines: Array = []) -> void:
	kind = menu_kind
	subtitle.text = ""
	var buttons: Array = []   # [action, text]
	match menu_kind:
		&"main":
			title.text = "GLASS RUSH"
			subtitle.text = "Glide through the star-lantern. Break what blocks you. Spend every spark wisely."
			if best_text != "":
				subtitle.text += "\n" + best_text
			buttons = [[&"play", "PLAY"], [&"settings", "SETTINGS"]]
			if not OS.has_feature("mobile") and not OS.has_feature("web"):
				buttons.append([&"quit", "QUIT"])
		&"settings":
			title.text = "SETTINGS"
			subtitle.text = "Tap a button to change it. Lower graphics run faster on slow devices."
			buttons = [[&"set_sound", "SOUND: " + ("OFF" if GameSettings.muted else "ON")],
				[&"set_gfx", "GRAPHICS: " + GameSettings.quality_name()],
				[&"howto", "HOW TO PLAY"], [&"licences", "LICENCES"], [&"settings_back", "BACK"]]
			if offer_privacy:
				buttons.insert(4, [&"ad_privacy", "AD PRIVACY"])
		&"licences":
			title.text = "LICENCES"
			buttons = [[&"settings", "BACK"]]
			if legal.text == "":
				legal.text = licence_text()
		&"pause":
			title.text = "PAUSED"
			buttons = [[&"resume", "RESUME"], [&"restart", "RESTART"], [&"settings", "SETTINGS"], [&"menu", "MAIN MENU"]]
		&"over":
			title.text = over_title
			buttons = [[&"restart", "TRY AGAIN"], [&"menu", "MAIN MENU"]]
			if offer_ad:
				buttons.push_front([&"watch_ad", "WATCH AD: GO ON"])
		&"complete":
			title.text = "CHAMBER CLEARED"
			buttons = [[&"restart", "PLAY AGAIN"], [&"menu", "MAIN MENU"]]
	legal.visible = menu_kind == &"licences"
	info.text = "\n".join(lines)
	info.visible = not lines.is_empty()
	info_img.visible = false
	if _bake_vp != null:
		_bake_vp.queue_free()
		_bake_vp = null
	if lines.size() >= 3:
		_bake_info.call_deferred()   # long summaries: render once into a texture (see below)
	for c in buttons_box.get_children():
		buttons_box.remove_child(c)
		c.queue_free()
	var first: Button = null
	for b in buttons:
		var btn := Button.new()
		btn.text = b[1]
		btn.add_theme_font_size_override("font_size", 34 if buttons.size() < 6 else 26)
		btn.custom_minimum_size = Vector2(340, 84 if buttons.size() < 6 else 56)
		var act: StringName = b[0]
		btn.pressed.connect(func(): action.emit(act))
		buttons_box.add_child(btn)
		if first == null:
			first = btn
	root.visible = true
	if first != null:
		first.grab_focus()


## Glyph text costs about one draw call per character, so the multi-line end-screen summary (~150 glyphs) is
## rendered once into a SubViewport (supersampled 2x) and shown as a single textured rect. The Label stays
## in the tree (hidden) as the source of truth. If anything is not ready the live Label simply stays visible.
func _bake_info() -> void:
	if not is_inside_tree() or not root.visible:
		return
	var width := 560.0
	var lb := Label.new()
	lb.theme = root.theme
	lb.add_theme_font_size_override("font_size", 32)
	lb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lb.custom_minimum_size = Vector2(width, 0)
	lb.text = info.text
	lb.scale = Vector2(2, 2)
	var vp := SubViewport.new()
	vp.transparent_bg = true
	vp.disable_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	vp.add_child(lb)
	add_child(vp)
	await get_tree().process_frame
	if not is_instance_valid(vp) or not root.visible:
		vp.queue_free()
		return
	var sz := lb.get_combined_minimum_size()
	vp.size = Vector2i(ceili(sz.x * 2.0), ceili(sz.y * 2.0))
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	_bake_vp = vp
	await get_tree().process_frame
	await get_tree().process_frame
	if not is_instance_valid(vp) or vp != _bake_vp or not root.visible:
		return
	info_img.texture = vp.get_texture()
	info_img.custom_minimum_size = sz
	info_img.visible = true
	info.visible = false


## Notices that must travel with the game: the engine's licence and those of the libraries inside it.
static func licence_text() -> String:
	var t := PackedStringArray()
	t.append("GLASS RUSH\n")
	t.append("Sound effects: Kenney (www.kenney.nl), CC0. Music: CC0 tracks from OpenGameArt.\n")
	t.append("This game uses Godot Engine, available under the following licence:\n")
	t.append(Engine.get_license_text())
	t.append("\nLIBRARIES INSIDE THE ENGINE\n")
	for c in Engine.get_copyright_info():
		for part in c.parts:
			t.append("%s\n    (c) %s\n    Licence: %s" % [c.name, "\n    (c) ".join(part.copyright), part.license])
	t.append("\nLICENCE TEXTS\n")
	var texts := Engine.get_license_info()
	for k in texts:
		t.append("---- %s ----\n%s\n" % [k, texts[k]])
	return "\n".join(t)


## Finger scrolling (the wheel and the scroll bar work by themselves).
func _drag_legal(event: InputEvent) -> void:
	if event is InputEventScreenDrag:
		legal.get_v_scroll_bar().value -= event.relative.y


func hide_menu() -> void:
	root.visible = false
	kind = &""


func _unhandled_input(event: InputEvent) -> void:
	if root.visible and kind == &"pause" and event.is_action_pressed("ui_cancel"):
		action.emit(&"resume")
		get_viewport().set_input_as_handled()
