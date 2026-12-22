extends SceneTree
## Headless unit test for StreakModel.  Run: Godot --headless --path . -s tests/streak_model_test.gd
var passed := 0
var failed := 0


func check(cond: bool, msg: String) -> void:
	if cond:
		passed += 1
	else:
		failed += 1
		print("  FAIL: ", msg)


func _initialize() -> void:
	var t1: int = Config.STREAK_TIERS[0]
	var t2: int = Config.STREAK_TIERS[1]
	var t3: int = Config.STREAK_TIERS[2]
	check(StreakModel.balls_for(0) == 1 and StreakModel.balls_for(t1 - 1) == 1, "one ball below the first tier")
	check(StreakModel.balls_for(t1) == 2 and StreakModel.balls_for(t2 - 1) == 2, "two balls from the first tier")
	check(StreakModel.balls_for(t2) == 3 and StreakModel.balls_for(t3) == 4 and StreakModel.balls_for(9999) == 4, "three, then four balls")
	var s := StreakModel.new()
	var up := 0
	for i in t1:
		up += s.on_volley_hit()
	check(s.streak == t1 and s.balls_per_tap() == 2 and up == 1, "the first tier is reached after %d hits (reported once)" % t1)
	check(s.to_next() == t2 - t1, "distance to the next tier")
	check(s.on_volley_miss() == -1 and s.streak == 0 and s.balls_per_tap() == 1, "a miss resets the streak and drops the balls")
	check(s.on_volley_miss() == 0, "a miss at streak 0 changes nothing")
	for i in t2:
		s.on_volley_hit()
	check(s.balls_per_tap() == 3 and s.best == t2, "streak builds again, best is kept")
	check(s.on_crash() == -1 and s.streak == 0 and s.best == t2, "a crash resets the streak, not the best")
	check(s.resets == 2, "resets are counted (%d)" % s.resets)
	print("streak model tests: %d checks passed, %d failed" % [passed, failed])
	quit(0 if failed == 0 else 1)
