extends SceneTree
## Fingerprints the COMPLETE generated level (obstacles + scenery plan) for a fixed set of seeds.
## Phase 3 baseline: any change to these hashes means a seeded layout changed (must be reported).
## Record:  Godot --headless --path . -s tests/layout_fingerprint.gd -- --write
## Phase 2.2 check: ... -s tests/layout_fingerprint.gd -- --legacy   (legacy_25 profile must reproduce the Phase 2.2 hashes exactly)
## Compare: Godot --headless --path . -s tests/layout_fingerprint.gd            (reads tests/baseline_layouts.txt)
const SEEDS := [1, 2, 3, 21, 22, 100, 777, 12345]
const FILE_CURRENT := "res://tests/baseline_layouts.txt"
const FILE_LEGACY := "res://tests/baseline_layouts_phase2_2.txt"   # --legacy: Phase 2.2 layouts (pacing profile legacy_25)
var FILE := FILE_CURRENT


func _initialize() -> void:
	if OS.get_cmdline_user_args().has("--legacy"):
		Pacing.active = &"legacy_25"
		FILE = FILE_LEGACY
	_run.call_deferred()


func _fingerprint(seed_: int) -> String:
	var main: Node = load("res://main.tscn").instantiate()
	main.endless = false   # these tests use the original single 500 m level
	main.obstacles_harmless = false
	main.autostart = false
	main.fixed_seed = seed_
	root.add_child(main)
	await process_frame
	var seen := {}
	var lines: Array[String] = []
	var z := 0.0
	while z > -Config.LEVEL_LENGTH - 20.0:
		main.world.update(z, 0.0, 0.0)
		for o in main.field.obstacles:
			if not seen.has(o):
				seen[o] = true
				lines.append("%s %.3f %.3f %.3f %d" % [o.def.id, o.base.x, o.base.y, o.z, o.tint])
		z -= 2.0
	lines.sort()
	var art: EnvironmentArt = main.world.env_art
	var h := ("\n".join(lines)).md5_text()
	var res := "seed %d obstacles %d hash %s scenery_seed %d placed %d" % [seed_, lines.size(), h, art.seed_value, art.placed_total]
	main.queue_free()
	await process_frame
	return res


func _run() -> void:
	var out: Array[String] = []
	for s in SEEDS:
		out.append(await _fingerprint(s))
		print(out[-1])
	var write := OS.get_cmdline_user_args().has("--write")
	if write:
		var f := FileAccess.open(FILE, FileAccess.WRITE)
		f.store_string("\n".join(out) + "\n")
		f.close()
		f = null
		print("baseline written: ", FILE)
		quit(0)
		return
	var base := FileAccess.get_file_as_string(FILE).strip_edges().split("\n")
	var bad := 0
	for i in out.size():
		# Gameplay layout = obstacle count + hash + scenery seed. The decorative scenery count ("placed") is
		# reported but not compared: Phase 3 deliberately adds chamber scenery (Tide waves, Spire towers/shafts).
		var cut := out[i].find(" placed ")
		var cur := out[i].substr(0, cut)
		var old: String = base[i].substr(0, base[i].find(" placed ")) if i < base.size() else ""
		if cur != old:
			bad += 1
			print("  LAYOUT CHANGED: ", out[i], "   (baseline: ", base[i] if i < base.size() else "none", ")")
	print("LAYOUT_FINGERPRINT %s (%d of %d seeds changed)" % ["PASS" if bad == 0 else "FAIL", bad, out.size()])
	quit(bad)
