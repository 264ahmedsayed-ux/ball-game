class_name ObstacleDef
extends RefCounted
## Static, data-driven description of one obstacle archetype. Gameplay (category, hp,
## penalty, reward), motion, hit shape and look (visual key / fragment style) are all
## data, so new archetypes need no new code paths.

enum Category { MANDATORY, OPTIONAL, HAZARD, COLLECTIBLE }
## SLAB: a thin oriented rectangle in a z-plane (swept test as the ball crosses the plane).
## SPHERE: a 3D ball (segment-vs-sphere test).
enum Shape { SLAB, SPHERE }
## SPRING: hangs on a rope and is knocked away by hits. DROP: falls under gravity, bounces, is winched back up.
## BOUNCE: a loose body under gravity that rebounds off the lane. SPIN: turns on the spot.
enum Motion { STATIC, SLIDE, SWING, ROTATE, PULSE, BOB, SPRING, DROP, BOUNCE, SPIN }

var id: StringName
var category: int = Category.MANDATORY
var shape: int = Shape.SLAB
var motion: int = Motion.STATIC
var visual: StringName = &"frost"       # key of the shared batch / material
var mesh_kind: StringName = &"box"      # box | sphere | pod
var hp := 1
var half := Vector2(1.0, 1.0)           # SLAB half extents; SPHERE radius = half.x
var thickness := 0.12
var amp := 0.0                          # SLIDE distance / SWING angle (rad) / PULSE fraction
var speed := 0.0                        # motion angular speed (rad/s)
var rope := 0.0                         # SWING / SPRING: pendulum length
var ricochet := false                   # balls bounce off instead of being used up
var pull := 0.0                         # gravity well: acceleration (m/s^2) on balls at its centre, 0 at pull_radius
var pull_radius := 0.0
var split_into: StringName = &""       # breaking it releases split_n of these
var split_n := 0
var penalty := 10                       # balls lost if the camera hits it
var reward_ammo := 0                    # balls gained when destroyed
var slowdown := 0.6                     # ball speed kept after breaking through a SLAB
var warn := false                       # pulsing glow + floor warning strip
var frag_style: StringName = &"frost"
var frag_n := 5                         # fragments per axis (SLAB) / burst size basis (SPHERE)
var tints := 1                          # number of tint variants (frost panes)
var purpose := ""                       # one-line design intent (also checked by tests)
var powerup: StringName = &""          # "rush" / "slow": shooting this collectible starts that timed power-up
var extra := false                      # endless-mode obstacle that only appears on higher levels (see LevelModel.EXTRAS)
var special := false                    # never placed by the level plans: hive pieces, the hyperloop switch


func _init(p_id: StringName, props: Dictionary) -> void:
	id = p_id
	for k in props:
		set(k, props[k])


func is_moving() -> bool:
	return motion != Motion.STATIC


func radius() -> float:
	return half.x
