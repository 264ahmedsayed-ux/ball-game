extends "res://experiments/frost_break/compare.gd"
## EXPERIMENT (Step 6.3 refinement): A production | B previous proposal | C refined.
##   godot --path <project> res://experiments/frost_break/refined/compare_refined.tscn
## Keys: 1 = A, 2 = B, 3 = C, 4 = all three, SPACE = break, M = 8 panes, D = 10 m / 18 m, S = slow motion.
## User args: --auto (scripted demo, then quit), --shots=<dir>
const Refined := preload("res://experiments/frost_break/refined/pane_break.gd")
const NAMES := ["A  CURRENT", "B  PREVIOUS", "C  REFINED"]
const ALL := 3

var refined: Node3D
var previous: Node3D
var show := ALL            # 0, 1, 2 or ALL


func _ready() -> void:
	super._ready()         # builds the game and breaker B
	previous = breaker
	refined = Refined.new()
	add_child(refined)
	refined.setup()
	refined.warm_up(main.cam)
	for t in _tags:
		t.queue_free()
	_tags.clear()
	for text in NAMES:
		var l := Label.new()
		l.text = text
		l.add_theme_font_size_override("font_size", 30)
		_label.get_parent().add_child(l)
		_tags.append(l)
	reset_panes()


## The base script asks for stills from its own _ready; ours run once the refined breaker exists.
func _take_shots() -> void:
	while refined == null:
		await get_tree().process_frame
	DirAccess.make_dir_recursive_absolute(_shot_dir)
	get_window().always_on_top = true     # a covered window draws nothing and the capture would wait forever
	for setup in [[10.0, 1, ALL], [14.0, 1, ALL], [18.0, 1, ALL], [12.0, 8, 0], [12.0, 8, 1], [12.0, 8, 2]]:
		distance = setup[0]
		show = setup[2]
		clear_breaks()
		reset_panes(setup[1])
		for i in 150:
			await get_tree().process_frame
		var frame := 0
		var shots := {0: "0_intact", 2: "1_t033ms", 4: "2_t067ms", 9: "3_t150ms", 21: "4_t350ms", 48: "5_t800ms", 75: "6_t1250ms"}
		while frame <= 75:
			if shots.has(frame):
				await RenderingServer.frame_post_draw
				var tag: String = "all" if show == ALL else "multi_" + ["a", "b", "c"][show]
				get_viewport().get_texture().get_image().save_png("%s/%s_%dm_%s.png" % [_shot_dir, tag, int(distance), shots[frame]])
				print("shot %s %dm %s" % [tag, int(distance), shots[frame]])
			if frame == 1:
				break_all()
			await get_tree().process_frame
			frame += 1
	get_tree().quit()


func _refresh_labels() -> void:
	if _tags.size() < 3:
		return
	_label.text = "Frost refinement experiment  |  distance %d m%s\n1 A   2 B   3 C   4 all   SPACE break   M eight panes   D distance   S slow" \
		% [int(distance), "  |  SLOW MOTION" if slow else ""]
	var w := get_viewport().get_visible_rect().size.x
	for i in 3:
		_tags[i].visible = show == ALL or show == i
		_tags[i].position = Vector2(w * ([0.17, 0.5, 0.83][i] if show == ALL else 0.5) - 90, 110)


func reset_panes(count := 1) -> void:
	for p in panes:
		if p.o.h_main >= 0:
			main.field.remove(p.o)
	panes.clear()
	_owner.clear()
	if count == 1 and show == ALL:
		for i in 3:
			_place(Vector2((i - 1) * distance * 0.4, 0.0), i)
	elif count == 1:
		_place(Vector2.ZERO, show)
	else:
		var cols := int(ceil(count / 2.0))
		for i in count:
			_place(Vector2((i % cols - (cols - 1) * 0.5) * 2.1, -1.05 if i < cols else 1.05), 2 if show == ALL else show)
	_respawn = -1.0
	_refresh_labels()


func _place(at: Vector2, which: int) -> void:
	var o = main.field.spawn(&"frost_pane", at.x, at.y, main.cam.position.z - distance, 0.0, 0)
	if o == null:
		return
	panes.append({"o": o, "which": which})
	_owner[o.get_instance_id()] = which


func _on_hit(o, impulse: Vector3, hit: Vector3) -> void:
	if o.h_main < 0 or not _owner.has(o.get_instance_id()):
		return
	var which: int = _owner[o.get_instance_id()]
	main.field.hit(o, hit)
	if which == 0:
		main.fragments.shatter(o, impulse, hit)
	else:
		breaker = previous if which == 1 else refined
		_break_new(o, hit)     # identical sound and effects for B and C
	main.field.remove(o)
	main.trauma = minf(1.0, main.trauma + 0.12)
	_respawn = RESPAWN_S


func live_pieces(which: int) -> int:
	return main.fragments.total if which == 0 else (previous if which == 1 else refined).live_pieces()


func clear_breaks() -> void:
	previous.clear()
	refined.clear()


func _process(delta: float) -> void:
	if refined == null:
		return
	super._process(delta)
	var other := refined if breaker == previous else previous
	other.step(minf(delta, 0.05), main.cam.position.z)


func _unhandled_key_input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if k != null and k.pressed and not k.echo and k.keycode >= KEY_1 and k.keycode <= KEY_4:
		show = k.keycode - KEY_1
		reset_panes()
	elif k != null and k.pressed and not k.echo and k.keycode == KEY_M:
		clear_breaks()
		reset_panes(8)
		break_all()
	else:
		super._unhandled_key_input(event)


func _run_demo(delta: float) -> void:
	const STEPS := [
		[0.3, "reset", 3, 10.0, 1.0, 1], [0.8, "fire"], [3.0, "reset", 3, 10.0, 0.2, 1], [3.1, "fire"],
		[3.7, "reset", 3, 18.0, 1.0, 1], [4.2, "fire"], [6.3, "reset", 1, 12.0, 1.0, 8], [6.7, "all"],
		[8.8, "reset", 2, 12.0, 1.0, 8], [9.2, "all"], [11.4, "end"]]
	_script_t += delta
	while _script_i < STEPS.size() and _script_t >= STEPS[_script_i][0]:
		var s: Array = STEPS[_script_i]
		_script_i += 1
		match s[1]:
			"reset":
				show = s[2]
				distance = s[3]
				slow = s[4] < 1.0
				Engine.time_scale = s[4]
				clear_breaks()
				reset_panes(s[5])
			"fire": fire()
			"all": break_all()
			"end": get_tree().quit()
