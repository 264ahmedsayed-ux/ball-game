extends SceneTree
## Headless unit test for ShieldModel (pure logic).
## Run: Godot --headless --path <project> -s tests/shield_test.gd

var passed := 0
var failed := 0


func check(cond: bool, msg: String) -> void:
	if cond:
		passed += 1
	else:
		failed += 1
		print("  FAIL: ", msg)


func _initialize() -> void:
	var s := ShieldModel.new()
	check(not s.absorb_hit(), "inactive shield absorbs nothing")
	s.activate()
	check(s.hits_left == Config.SHIELD_HITS, "activate grants SHIELD_HITS")
	check(s.absorb_hit(), "first hit is absorbed")
	check(not s.absorb_hit(), "second hit is not absorbed")
	s.activate()
	s.tick(Config.SHIELD_DURATION + 0.1)
	check(s.hits_left == 0, "shield expires after SHIELD_DURATION")
	check(not s.absorb_hit(), "expired shield absorbs nothing")
	print("shield tests: %d checks passed, %d failed" % [passed, failed])
	quit(0 if failed == 0 else 1)
