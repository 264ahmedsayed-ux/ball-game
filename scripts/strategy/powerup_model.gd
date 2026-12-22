class_name PowerupModel
extends RefCounted
## Timed power-ups picked up in the level (pure logic, no scene):
##   RUSH       unlimited sparks: taps cost nothing while it lasts.
##   SLOW TIME  the whole game runs at Config.SLOW_TIME_SCALE while it lasts.
## Each lasts Config.POWERUP_DURATION seconds of REAL time; picking up the same one again restarts its timer.

const RUSH := &"rush"
const SLOW := &"slow"

var rush_left := 0.0
var slow_left := 0.0


func activate(kind: StringName, duration: float = Config.POWERUP_DURATION) -> void:
	match kind:
		RUSH: rush_left = duration
		SLOW: slow_left = duration


func tick(delta: float) -> void:
	rush_left = maxf(0.0, rush_left - delta)
	slow_left = maxf(0.0, slow_left - delta)


func rush_on() -> bool:
	return rush_left > 0.0


func slow_on() -> bool:
	return slow_left > 0.0


func left(kind: StringName) -> float:
	return rush_left if kind == RUSH else slow_left
