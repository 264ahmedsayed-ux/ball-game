class_name Config
extends RefCounted
## Central tuning constants. Phase 0: values are identical to the original prototype.

const TUNNEL_W := 14.0         # wide: landscape shows ~2.3x more width than height
const TUNNEL_H := 6.0
const CELL := 2.0
const START_BALLS := 10   # sparks at the start of a run and after losing a life (was 30)
const CRYSTAL_BONUS := 5
const HIT_PENALTY := 5    # sparks lost per crash into a standard pane / wall / gate (was 8; obsidian, mines and pendulums keep their own)
const BASE_SPEED := 8.0
const MAX_SPEED := 20.0
const BALL_SPEED := 45.0      # initial speed of a ball when thrown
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
const ENV_CLOUDS := true   

const SHIELD_DURATION := 10.0;
const SHIELD_HITS := 1
const SHIELD_COMBO_MULT := 3   # combo multiplier that grants a shield

	 # far-below cloud sea (cheap: one transparent quad)

# TESTING SWITCH: while true, flying into an obstacle costs nothing (no ammo loss, no slowdown, no combo
# reset, no shake); the pane still smashes. Set to false to get the normal game back.
const TEST_HARMLESS_OBSTACLES := false

# MAX AMMO: sparks never run out, they are held at MAX_AMMO. RUSH MODE (main menu) turns it on as a game mode
# (crashes then cost lives, not sparks). This switch / `max_ammo` on main / key M in a debug run toggle only the
# unlimited sparks, for testing.
const TEST_MAX_AMMO := false
const MAX_AMMO := 99

# Batched MultiMeshes live in world space all along the run, so their culling box must cover every z the
# run can reach (endless mode has no end). A too-short box silently hides everything past its far edge.
const WORLD_CULL_AABB := AABB(Vector3(-60, -60, -1000000), Vector3(120, 120, 1000100))

# Streak multi-ball: every tap that hits keeps the streak, a tap whose balls all miss (or a crash) resets it.
# STREAK_TIERS[i] = streak needed for i+2 balls per tap. A tap always costs one spark however many balls fly.
const STREAK_TIERS := [10, 25, 50]
const VOLLEY_SPREAD_PX := 34.0    # horizontal spacing between the balls of one tap (screen pixels)

# Lives (endless mode): running out of sparks costs a life; with lives left you get a fresh set of sparks and a
# short shield and keep flying. Out of lives = game over (CONTINUE from the last checkpoint still works).
const LIVES_START := 3
const LIFE_GRACE_SHIELD := 4.0    # seconds of shield after losing a life

# Timed power-ups found in the level (shoot the crystal): RUSH = unlimited sparks, SLOW TIME = the whole game runs at
# SLOW_TIME_SCALE of normal speed (music a little lower too). Both last POWERUP_DURATION real seconds.
const POWERUP_DURATION := 10.0
const POWERUP_CHANCE := 0.06   # per seed pod in endless mode: chance it is a RUSH crystal, and the same for SLOW TIME
const SLOW_TIME_SCALE := 0.6
const SLOW_MUSIC_PITCH := 0.85

# Checkpoints: the start of every chamber (room). After running out of sparks you can continue from the last one.
const CHECKPOINT_STEP := 125.0

# Endless mode: a level is LEVEL_LENGTH metres (one pass through the four chambers).
const LEVEL_UP_SPARKS := 5        # ammo bonus when a new level starts
const ENDLESS_BASE_SPEED := 7.0   # starting speed in endless mode (the campaign keeps BASE_SPEED)
const ENDLESS_SPEED_RAMP := 0.01  # extra m/s gained per metre flown (campaign: 0.02)
const LEVEL_SPEED_STEP := 1.0     # extra top speed (m/s) per level
const ENDLESS_MAX_SPEED := 24.0   # hard cap on top speed (the room planner validated reaction windows up to ~20 m/s)
const LEVEL_HUE_STEP := 0.19      # palette hue rotation per level (0..1 = full colour wheel)
const LEVEL_GAP_STEP := 0.06      # rows get this much closer per level
const LEVEL_GAP_MIN := 0.6        # ...but never below this fraction of the normal spacing
const MUSIC_BPM_BASE := 120       # tempo of level 0
const MUSIC_BPM_STEP := 12        # tempo added per level
const MUSIC_LEVELS := 8           # tempo tiers rendered by tools/make_music.py (last one repeats)
