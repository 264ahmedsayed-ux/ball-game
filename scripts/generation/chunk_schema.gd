extends RefCounted
## Phase 4 chunk format, Step 4: SCHEMA (pure data + pure geometry).
##
## Independent of the Phase 3 generator: this file does not reference ObstacleSpawner, Pacing,
## ObstacleField, World or any scene node. It carries its OWN copy of the archetype facts it needs;
## tests/phase4_chunk_format_test.gd cross-checks that copy against the shipped definitions, so a
## drift is caught without creating a runtime dependency.
##
## Coordinates. A chunk is a slice of the tunnel. Each obstacle has
##   x  lateral metres   (tunnel half width 7)
##   y  vertical metres  (tunnel half height 3)
##   z  DISTANCE AHEAD of the chunk start, in metres (>= 0). Phase 3 world z is -(start + z).
## All numbers are quantised (see q()) so hashes do not depend on float noise.

const FORMAT_VERSION := 1

# ---- chunk-level limits ------------------------------------------------------------------
const LENGTH_MIN := 24.0
const LENGTH_MAX := 60.0
const DIFFICULTY_MIN := 1
const DIFFICULTY_MAX := 5
const MAX_OBSTACLES_PER_CHUNK := 40      # format limit (provisional); keeps batches far from their caps
const MAX_FILLER_PER_WALL := 8           # optional frost panes sharing one z (provisional, see budgets)
const CLEARANCE_MIN := 4.0               # metres with no mandatory/hazard at each end of a chunk (provisional)
const LANE_OFFSET_MAX_LIMIT := 2.0       # largest lane_offset_max a chunk may declare
const LANE_STEP := 0.25                  # lane offsets are multiples of this

# ---- level geometry (copied constants, cross-checked by tests) ---------------------------
const LEVEL_LENGTH := 500.0
const CHAMBER_LEN := 125.0
const CHAMBER_COUNT := 4
const FIRST_ROW_M := 30.0                # the planner covers 30 m ..
const FINISH_MARGIN := 10.0              # .. up to 10 m before the finish
const TUNNEL_HALF_W := 7.0
const TUNNEL_HALF_H := 3.0
const PATH_HALF_W := 1.0                 # camera lane: anything overlapping |x|<1, |y|<1 blocks the path
const PATH_HALF_H := 1.0

# ---- speed and reaction model ------------------------------------------------------------
const BASE_SPEED := 8.0
const SPEED_PER_M := 0.02                # speed = BASE_SPEED + distance * SPEED_PER_M, capped
const MAX_SPEED := 20.0
const MIN_WINDOW_S := 0.25               # PROVISIONAL design constraint (approved), not proof of human fairness
const WINDOW_EPS := 1e-6
const GROUP_Z := 0.5                     # path threats this close in z are ONE group (shots add up)

# ---- fairness of mandatory sequences (provisional, to be calibrated in Step 5) ----------
const TIGHT_WINDOW_S := 0.5              # a window under this is "tight"
const MAX_TIGHT_RUN := 2                 # at most this many tight windows in a row
const MAX_SHOTS_PER_30M := 6             # Phase 3 measured peak in any 30 m (one spark range)
const SPARK_RANGE := 30.0

# ---- ammo model (85% shooter, threats and pods only) --------------------------------------
const START_SPARKS := 30
const SHOOTER_ACCURACY := 0.85
const AMMO_FLOOR := 12.0

# ---- sequence rules -----------------------------------------------------------------------
const MIN_REPEAT_GAP := 3                # a chunk id may not recur within this many chunks
const MAX_PRESSURE_RUN := 2              # pressure / set_piece chunks in a row before a breather
const MAX_DIFFICULTY_STEP := 2           # difficulty change between neighbouring chunks
const BREATHER_MAX_SHOTS := 2
const BREATHER_MAX_DIFFICULTY := 2
const OPENER_MAX_DIFFICULTY := 2
const SET_PIECE_MIN_DIFFICULTY := 3
const PRESSURE_MIN_DIFFICULTY := 2
const DIFFICULTY_TOLERANCE := 1          # declared difficulty may differ from the content rating by this much

# ---- vocabulary ---------------------------------------------------------------------------
const ROLES: Array[String] = ["opener", "pressure", "breather", "reward", "set_piece"]
const CAT_MANDATORY := "mandatory"
const CAT_OPTIONAL := "optional"
const CAT_HAZARD := "hazard"
const CAT_COLLECTIBLE := "collectible"
const CATEGORIES: Array[String] = ["mandatory", "optional", "hazard", "collectible"]
const TAGS: Array[String] = ["wall", "lane", "flank", "moving", "armoured", "hazard", "reward", "pod", "breather", "intro", "gate", "mixed"]

const CHUNK_KEYS: Array[String] = ["format_version", "id", "length", "role", "difficulty", "unlock_m", "chambers",
	"tags", "entry_clearance", "exit_clearance", "mirrorable", "lane_offset_max", "obstacles", "declared"]
const OBSTACLE_KEYS: Array[String] = ["archetype", "x", "y", "z", "category", "phase", "tint", "lane_locked"]
const DECLARED_KEYS: Array[String] = ["total", "mandatory", "hazard", "optional", "filler", "pods",
	"required_shots", "base_points", "ammo_delta_85"]

## Archetype facts. motion: static | slide | swing | rotate | pulse | bob. shape: slab | sphere.
## Gameplay numbers (hp, points, reward, unlock) mirror the shipped values; a test enforces it.
const ARCHETYPES := {
	"frost_pane": {"cat": "mandatory", "cats": ["mandatory", "optional"], "shape": "slab", "motion": "static",
		"hx": 0.95, "hy": 0.95, "thick": 0.12, "hp": 1, "points": 10, "reward": 0, "tints": 3, "unlock": 0.0,
		"amp": 0.0, "rope": 0.0},
	"resin_wall": {"cat": "mandatory", "cats": ["mandatory"], "shape": "slab", "motion": "static",
		"hx": 2.5, "hy": 2.0, "thick": 0.3, "hp": 1, "points": 15, "reward": 0, "tints": 1, "unlock": 40.0,
		"amp": 0.0, "rope": 0.0},
	"obsidian_slab": {"cat": "mandatory", "cats": ["mandatory"], "shape": "slab", "motion": "static",
		"hx": 2.1, "hy": 1.9, "thick": 0.4, "hp": 3, "points": 30, "reward": 0, "tints": 1, "unlock": 130.0,
		"amp": 0.0, "rope": 0.0},
	"slider_gate": {"cat": "mandatory", "cats": ["mandatory"], "shape": "slab", "motion": "slide",
		"hx": 1.3, "hy": 2.0, "thick": 0.15, "hp": 1, "points": 10, "reward": 0, "tints": 1, "unlock": 70.0,
		"amp": 5.0, "rope": 0.0},
	"prism_spinner": {"cat": "optional", "cats": ["optional"], "shape": "slab", "motion": "rotate",
		"hx": 1.25, "hy": 0.2, "thick": 0.2, "hp": 1, "points": 20, "reward": 3, "tints": 1, "unlock": 55.0,
		"amp": 0.0, "rope": 0.0},
	"pulse_bloom": {"cat": "optional", "cats": ["optional"], "shape": "sphere", "motion": "pulse",
		"hx": 0.5, "hy": 0.5, "thick": 0.0, "hp": 1, "points": 15, "reward": 2, "tints": 1, "unlock": 30.0,
		"amp": 0.45, "rope": 0.0},
	"ember_mine": {"cat": "hazard", "cats": ["hazard"], "shape": "sphere", "motion": "pulse",
		"hx": 0.75, "hy": 0.75, "thick": 0.0, "hp": 1, "points": 20, "reward": 0, "tints": 1, "unlock": 170.0,
		"amp": 0.12, "rope": 0.0},
	"brass_pendulum": {"cat": "hazard", "cats": ["hazard"], "shape": "slab", "motion": "swing",
		"hx": 0.85, "hy": 0.85, "thick": 0.5, "hp": 2, "points": 25, "reward": 0, "tints": 1, "unlock": 230.0,
		"amp": 0.85, "rope": 2.8},
	"seed_pod": {"cat": "collectible", "cats": ["collectible"], "shape": "sphere", "motion": "bob",
		"hx": 0.6, "hy": 0.6, "thick": 0.0, "hp": 1, "points": 10, "reward": 5, "tints": 1, "unlock": 0.0,
		"amp": 0.0, "rope": 0.0},
}
const BOB_AMPLITUDE := 0.18


# ---- helpers ------------------------------------------------------------------------------
static func q(v: float) -> float:
	## Quantise to 1/1000 so equal data always gives equal text, hashes and comparisons.
	return snappedf(v, 0.001)


static func archetype(id: String) -> Dictionary:
	return ARCHETYPES.get(id, {})


static func speed_at(distance: float) -> float:
	return minf(MAX_SPEED, BASE_SPEED + maxf(distance, 0.0) * SPEED_PER_M)


static func chamber_of(distance: float) -> int:
	return clampi(int(floorf(distance / CHAMBER_LEN)), 0, CHAMBER_COUNT - 1)


## Highest speed reachable inside the latest chamber a chunk is allowed in (end of that chamber).
static func max_speed_for_chambers(chambers: Array) -> float:
	var top := 0
	for c in chambers:
		top = maxi(top, int(c))
	return speed_at((top + 1) * CHAMBER_LEN)


static func effective_category(o: Dictionary) -> String:
	var a := archetype(String(o.get("archetype", "")))
	return String(o.get("category", a.get("cat", "")))


static func hp_of(o: Dictionary) -> int:
	return int(archetype(String(o.get("archetype", ""))).get("hp", 0))


## Full-travel 2D envelope (x, y plane) of an obstacle: every pose it can take, whatever its phase.
## Conservative for rotating and swinging slabs (their bounding circle / rotated box).
static func envelope(o: Dictionary) -> Rect2:
	var a := archetype(String(o.archetype))
	var x := float(o.x)
	var y := float(o.y)
	var hx: float = a.hx
	var hy: float = a.hy
	var amp: float = a.amp
	match String(a.motion):
		"static":
			return Rect2(x - hx, y - hy, hx * 2.0, hy * 2.0)
		"slide":
			return Rect2(x - hx - amp, y - hy, (hx + amp) * 2.0, hy * 2.0)
		"swing":
			var rope: float = a.rope
			var rx := hx * cos(amp) + hy * sin(amp)      # rotated box, widest tilt
			var ry := hx * sin(amp) + hy * cos(amp)
			var cx := rope * sin(amp)                     # weight centre travels +-cx
			var y_lo := y - rope - ry                     # lowest: hanging straight down
			var y_hi := y - rope * cos(amp) + ry          # highest: at the ends of the swing
			return Rect2(x - cx - rx, y_lo, (cx + rx) * 2.0, y_hi - y_lo)
		"rotate":
			var r := sqrt(hx * hx + hy * hy)
			return Rect2(x - r, y - r, r * 2.0, r * 2.0)
		"pulse":
			var rp := hx * (1.0 + amp)
			return Rect2(x - rp, y - rp, rp * 2.0, rp * 2.0)
		"bob":
			return Rect2(x - hx, y - hy - BOB_AMPLITUDE, hx * 2.0, hy * 2.0 + BOB_AMPLITUDE * 2.0)
	return Rect2(x, y, 0.0, 0.0)


## Half extent along z (the obstacle's depth).
static func z_extent(o: Dictionary) -> float:
	var a := archetype(String(o.archetype))
	if String(a.shape) == "sphere":
		var r: float = a.hx
		if String(a.motion) == "pulse":
			r *= 1.0 + float(a.amp)
		return r
	return float(a.thick) * 0.5


static func path_rect() -> Rect2:
	return Rect2(-PATH_HALF_W, -PATH_HALF_H, PATH_HALF_W * 2.0, PATH_HALF_H * 2.0)


static func blocks_path(o: Dictionary) -> bool:
	return rects_overlap(envelope(o), path_rect())


static func tunnel_rect() -> Rect2:
	return Rect2(-TUNNEL_HALF_W, -TUNNEL_HALF_H, TUNNEL_HALF_W * 2.0, TUNNEL_HALF_H * 2.0)


static func in_tunnel(o: Dictionary) -> bool:
	var e := envelope(o)
	var t := tunnel_rect()
	var eps := 1e-6
	return e.position.x >= t.position.x - eps and e.position.y >= t.position.y - eps \
		and e.end.x <= t.end.x + eps and e.end.y <= t.end.y + eps


static func overlaps(a: Dictionary, b: Dictionary) -> bool:
	if absf(float(a.z) - float(b.z)) >= z_extent(a) + z_extent(b):
		return false
	return rects_overlap(envelope(a), envelope(b))


static func is_threat(o: Dictionary) -> bool:
	var c := effective_category(o)
	return c == CAT_MANDATORY or c == CAT_HAZARD


## Positive-area overlap: rectangles that only touch (or overlap by under 0.1 mm) do not overlap.
static func rects_overlap(a: Rect2, b: Rect2) -> bool:
	const E := 1e-4
	return a.position.x < b.end.x - E and b.position.x < a.end.x - E \
		and a.position.y < b.end.y - E and b.position.y < a.end.y - E
