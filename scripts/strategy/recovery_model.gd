class_name RecoveryModel
extends RefCounted
## Skill-based spark recovery with hard limits.
##  * Combo milestones (x3 -> +1, x5 -> +2): each can be claimed ONCE PER 100 m SEGMENT, no matter how
##    often the combo is broken and rebuilt in that segment.
##  * ALL skill sources combined (milestones, obsidian focus, brass safe kill) <= SKILL_CAP per run.
## Pod / optional rewards are level-placed and finite; they are not handled (or capped) here.

var skill_total := 0
var by_source := {}              # source -> sparks granted
var _milestones := {}            # "segment:mult" -> true


## Returns the sparks actually granted (0 once the cap is reached).
func grant_skill(source: StringName, amount: int) -> int:
	var g := clampi(StrategyTuning.SKILL_CAP - skill_total, 0, maxi(amount, 0))
	if g > 0:
		skill_total += g
		by_source[source] = int(by_source.get(source, 0)) + g
	return g


func remaining_skill() -> int:
	return StrategyTuning.SKILL_CAP - skill_total


## Call whenever the multiplier may have risen. Returns the sparks granted for milestones newly claimed.
func on_multiplier(mult: int, travelled: float) -> int:
	var seg := int(floorf(maxf(travelled, 0.0) / StrategyTuning.SEGMENT_M))
	var granted := 0
	for m in [3, 5]:
		if mult >= m:
			var key := "%d:%d" % [seg, m]
			if not _milestones.has(key):
				_milestones[key] = true      # claimed even if the cap swallows the reward: no re-claim
				granted += grant_skill(&"milestone", int(StrategyTuning.MILESTONE_REWARD[m]))
	return granted
