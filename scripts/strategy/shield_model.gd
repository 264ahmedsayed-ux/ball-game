# scripts/strategy/shield_model.gd
class_name ShieldModel
extends RefCounted

var hits_left := 0
var time_left := 0.0

func activate() -> void:
	hits_left = Config.SHIELD_HITS
	time_left = Config.SHIELD_DURATION

func absorb_hit() -> bool:   # true = الدرع حمى اللاعب
	if hits_left > 0:
		hits_left -= 1
		return true
	return false

func tick(delta: float) -> void:
	time_left = max(0.0, time_left - delta)
	if time_left == 0.0: hits_left = 0
