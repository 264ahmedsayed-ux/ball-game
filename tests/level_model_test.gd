extends SceneTree
## Headless unit test for LevelModel (endless mode rules).
## Run: Godot --headless --path . -s tests/level_model_test.gd
var passed := 0
var failed := 0


func check(cond: bool, msg: String) -> void:
	if cond:
		passed += 1
	else:
		failed += 1
		print("  FAIL: ", msg)


func _initialize() -> void:
	var L := Config.LEVEL_LENGTH
	check(LevelModel.level_of(0.0) == 0, "distance 0 is level 0")
	check(LevelModel.level_of(L - 0.1) == 0, "just before the boundary is still level 0")
	check(LevelModel.level_of(L) == 1, "the boundary starts level 1")
	check(LevelModel.level_of(5.5 * L) == 5, "level 5 at 5.5 levels")
	check(LevelModel.level_of(-10.0) == 0, "negative distance clamps to level 0")
	check(is_equal_approx(LevelModel.max_speed(0), Config.MAX_SPEED), "level 0 keeps the original top speed")
	check(LevelModel.max_speed(1) > LevelModel.max_speed(0), "top speed rises with the level")
	check(LevelModel.max_speed(500) == Config.ENDLESS_MAX_SPEED, "top speed is capped")
	check(LevelModel.gap_scale(0) == 1.0, "level 0 keeps the original spacing")
	check(LevelModel.gap_scale(3) < LevelModel.gap_scale(1), "rows get denser")
	check(LevelModel.gap_scale(500) == Config.LEVEL_GAP_MIN, "spacing floor")
	check(LevelModel.hue_shift(0) == 0.0, "level 0 has no hue shift")
	check(LevelModel.hue_shift(1) != LevelModel.hue_shift(2), "each level has its own hue")
	check(LevelModel.hue_shift(50) >= 0.0 and LevelModel.hue_shift(50) < 1.0, "hue shift stays in 0..1")
	check(LevelModel.bpm(0) == Config.MUSIC_BPM_BASE, "level 0 plays the base tempo")
	check(LevelModel.bpm(1) > LevelModel.bpm(0), "tempo rises with the level")
	check(LevelModel.bpm(99) == LevelModel.bpm(Config.MUSIC_LEVELS - 1), "tempo tops out at the last tier")
	var pal := {"name": "x", "a": Color(0.9, 0.2, 0.2), "w": {"k": 1.0}}
	check(LevelModel.shift_palette(pal, 0.0) == pal, "zero shift returns the palette unchanged")
	var s := LevelModel.shift_palette(pal, 0.33)
	check(s.name == "x" and s.w == pal.w, "non-colour entries are kept")
	check(absf(fposmod(s.a.h - pal.a.h, 1.0) - 0.33) < 0.01, "colour hue rotated by the shift")
	check(is_equal_approx(s.a.s, pal.a.s) and is_equal_approx(s.a.v, pal.a.v), "saturation and value are kept")
	var C := Config.CHECKPOINT_STEP
	check(LevelModel.checkpoint_at(0.0) == 0.0 and LevelModel.checkpoint_at(C - 1.0) == 0.0, "no checkpoint before the first chamber ends")
	check(LevelModel.checkpoint_at(C) == C and LevelModel.checkpoint_at(2.5 * C) == 2.0 * C, "checkpoint = start of the current chamber")
	check(LevelModel.checkpoint_at(-5.0) == 0.0, "negative distance has no checkpoint")
	print("level model tests: %d checks passed, %d failed" % [passed, failed])
	quit(0 if failed == 0 else 1)
