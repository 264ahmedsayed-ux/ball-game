class_name StreakModel
extends RefCounted
## Streak multi-ball (pure logic, no scene, no randomness).
## The streak counts consecutive VOLLEYS (one volley = the balls fired by one tap) that hit something.
##  * a volley that hits: streak + 1
##  * a volley whose balls all missed: streak resets to 0 (a "void" volley changes nothing)
##  * a crash into an obstacle: streak resets to 0
## balls_per_tap() grows with the streak at the thresholds in Config.STREAK_TIERS.

var streak := 0
var best := 0
var resets := 0


static func balls_for(s: int) -> int:
	var n := 1
	for t in Config.STREAK_TIERS:
		if s >= int(t):
			n += 1
	return n


func balls_per_tap() -> int:
	return balls_for(streak)


## Returns +1 if the number of balls per tap went up, -1 if it dropped, otherwise 0.
func on_volley_hit() -> int:
	var before := balls_per_tap()
	streak += 1
	best = maxi(best, streak)
	return signi(balls_per_tap() - before)


func on_volley_miss() -> int:
	return _reset()


func on_crash() -> int:
	return _reset()


func _reset() -> int:
	var before := balls_per_tap()
	if streak > 0:
		resets += 1
	streak = 0
	return signi(balls_per_tap() - before)


## Streak still needed for the next ball-count step (0 once at the top tier).
func to_next() -> int:
	for t in Config.STREAK_TIERS:
		if streak < int(t):
			return int(t) - streak
	return 0
