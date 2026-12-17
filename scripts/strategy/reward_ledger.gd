class_name RewardLedger
extends RefCounted
## "Every obstacle awards each kind of reward at most once." Keyed by obstacle uid + kind.
## Multiple projectiles, overlapping events and chain reactions all go through claim(), so a
## reward can never be duplicated.

var _claimed := {}   # "uid:kind" -> true


func claim(uid: int, kind: StringName) -> bool:
	var k := "%d:%s" % [uid, kind]
	if _claimed.has(k):
		return false
	_claimed[k] = true
	return true


func has(uid: int, kind: StringName) -> bool:
	return _claimed.has("%d:%s" % [uid, kind])


func size() -> int:
	return _claimed.size()
