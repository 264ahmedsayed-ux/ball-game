extends SceneTree
## Generator version switch (Phase 4, Step 3).
## Run: Godot --headless --path . -s tests/phase4_switch_test.gd
## With "-- --generator=chunk" (or an unknown name) it checks that the argument is honoured.
## The expected push_error lines in the output come from the refused selections.
const Select := preload("res://scripts/generation/generator_select.gd")

var checks := 0
var failed := 0


func _check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failed += 1
		print("FAIL: ", what)


func _make(version: int) -> Node:
	var main: Node = load("res://main.tscn").instantiate()
	main.endless = false   # these tests use the original single 500 m level
	main.obstacles_harmless = false
	main.autostart = true
	main.fixed_seed = 21
	if version >= 0:   # -1 = leave the default alone
		main.generator_version = version
	root.add_child(main)
	await process_frame
	await process_frame
	return main


func _visible_message(main: Node) -> String:
	var l := main.find_child("GeneratorProblem", true, false)
	return l.text if l is Label else ""


func _drop(main: Node) -> void:
	main.queue_free()
	await process_frame


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var none := PackedStringArray()
	var chunk_arg := PackedStringArray(["--generator=chunk"])
	var bad_arg := PackedStringArray(["--generator=banana"])
	_check(Select.DEFAULT == Select.PHASE3, "default is Phase 3")
	_check(Select.resolve(Select.DEFAULT, none, true) == Select.PHASE3, "debug, nothing requested")
	_check(Select.resolve(Select.CHUNK, none, true) == Select.CHUNK, "debug, variable selects chunk")
	_check(Select.resolve(Select.PHASE3, chunk_arg, true) == Select.CHUNK, "debug, argument selects chunk")
	_check(Select.resolve(Select.CHUNK, PackedStringArray(["--generator=phase3"]), true) == Select.PHASE3, "debug, argument selects phase3")
	_check(Select.problem(Select.resolve(Select.PHASE3, bad_arg, true)) != "", "unknown name is a problem")
	_check(Select.problem(99) != "" and Select.problem(0) != "", "unknown version is a problem")
	_check(Select.problem(Select.PHASE3) == "", "Phase 3 has no problem")
	_check(Select.problem(Select.CHUNK).contains("not implemented"), "chunk says not implemented")
	# release logic: the flag OS.is_debug_build() would pass in a release export
	for requested in [Select.PHASE3, Select.CHUNK, 0, 99]:
		for args in [none, chunk_arg, bad_arg]:
			_check(Select.resolve(requested, args, false) == Select.PHASE3, "release: %d %s" % [requested, args])

	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		var forced: Node = await _make(-1)
		if "--generator=phase3" in args:
			_check(forced.generator_version == Select.PHASE3 and forced.world != null, "argument phase3 honoured, level built")
		else:
			_check(forced.generator_version != Select.PHASE3, "argument honoured, not replaced by Phase 3")
			_check(forced.world == null and not forced.is_processing(), "refused: no level, not running")
			_check(_visible_message(forced) != "", "refused: message shown in the window")
		await _drop(forced)
	else:
		for version in [-1, Select.PHASE3]:
			var ok: Node = await _make(version)
			_check(ok.generator_version == Select.PHASE3, "Phase 3 selected")
			_check(ok.world != null and ok.world.generator_version == Select.PHASE3, "world runs Phase 3")
			_check(ok.field != null and ok.field.obstacles.size() > 0, "Phase 3 built obstacles")
			_check(_visible_message(ok) == "", "Phase 3: no refusal message")
			await _drop(ok)
		for version in [Select.CHUNK, 99]:
			var bad: Node = await _make(version)
			_check(bad.generator_version == version, "selection kept, no silent fallback")
			_check(bad.world == null and not bad.is_processing(), "refused: no level, not running")
			_check(_visible_message(bad) == Select.problem(version), "refused: window shows the reason")
			if version == Select.CHUNK:
				_check(_visible_message(bad) == "Phase 4 Chunk Generator is not implemented yet.", "chunk: exact on-screen text")
			await _drop(bad)
		# a World driven directly with the chunk version must not produce Phase 3 rows either
		var assets := GameAssets.new()
		assets.build()
		var world := World.new()
		root.add_child(world)
		var rng := RandomNumberGenerator.new()
		rng.seed = 21
		world.setup(assets, rng, Select.CHUNK)
		world.update(-100.0, 0.0, 0.0)
		_check(world.field.obstacles.is_empty(), "World with chunk version spawns no rows")
		world.queue_free()
		await process_frame

	_check(int(ProjectSettings.get_setting("display/window/handheld/orientation")) == 4, "orientation unchanged (sensor landscape)")
	_check(int(ProjectSettings.get_setting("display/window/size/viewport_width")) > int(ProjectSettings.get_setting("display/window/size/viewport_height")), "viewport is landscape")

	print("phase 4 switch test: %d checks, %d failed" % [checks, failed])
	print("PHASE4_SWITCH PASS" if failed == 0 else "PHASE4_SWITCH FAIL")
	quit(0 if failed == 0 else 1)
