class_name Config
extends RefCounted
## Central tuning constants. Phase 0: values are identical to the original prototype.

const TUNNEL_W := 14.0         # wide: landscape shows ~2.3x more width than height
const TUNNEL_H := 6.0
const CELL := 2.0
const START_BALLS := 30   # Phase 3 (approved variant D; was 25)
const CRYSTAL_BONUS := 5
const HIT_PENALTY := 8    # Phase 3 (approved variant D: x0.75 of 10)
const BASE_SPEED := 8.0
const MAX_SPEED := 20.0
const BALL_SPEED := 45.0
const BALL_RANGE := 30.0       # a ball disappears this far ahead of the camera
const PANE_SLOWDOWN := 0.6     # speed kept after breaking a glass pane
const MIN_BALL_SPEED := 14.0   # slower than this and the ball is spent
const VIEW_DIST := 110.0
const LEVEL_LENGTH := 500.0    # meters to the finish line
const RING_STEP := 9.0
const MAX_SHARDS := 420
const GRAVITY := 9.8
const BALL_R := 0.2
const BOUNCE := 0.55           # energy kept when a ball hits a wall/floor
const AIM_DIST := 26.0         # fallback aim depth when the tap ray touches no obstacle
const AIM_FORGIVE := 0.2       # a tap this close to an obstacle's edge still snaps the aim depth to it
const SPARK_GRAVITY := 3.0     # an Ember Spark is an energy ball: it sags far less than a rock
const SPARK_DRAG := 0.12       # air drag, 1/s (exact exponential model, frame-rate independent)
const CRASH_SLOW := 0.3        # speed multiplier right after smashing into a pane
const ENV_CLOUDS := true        # far-below cloud sea (cheap: one transparent quad)

# Shield (granted at combo x3, absorbs one crash)
const SHIELD_DURATION := 10.0
const SHIELD_HITS := 1
const SHIELD_COMBO_MULT := 3   # combo multiplier that grants a shield
