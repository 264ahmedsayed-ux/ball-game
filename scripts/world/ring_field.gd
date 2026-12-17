class_name RingField
extends Node3D
## Lantern pylons that stand beside the flight deck and mark the pace of the run.
## (Phase 1 had rectangular ring frames and decorative wall blocks here; the frames were replaced by
## the circular hoops in EnvironmentArt, and the blocks - which could sit on the floor of the lane and
## look like obstacles - are gone. Pylons never stand inside the lane: see decor_transform.)
## One batch, one draw call; placement uses its own RNG so scenery never touches level generation.

const CAP := 40
const RING_CAP := CAP
const SIDE_GAP := 0.4        # min distance of a pylon's axis from the lane edge

var assets: GameAssets
var rng: RandomNumberGenerator       # kept for API compatibility; unused for placement
var pylons: InstanceBatch
var items: Array = []   # {z, h}, nearest first (spawn z decreases)
var _seed := 0


func setup(a: GameAssets, r: RandomNumberGenerator) -> void:
	assets = a
	rng = r
	_seed = 0x5EED
	pylons = InstanceBatch.new()
	add_child(pylons)
	pylons.setup(assets.env_meshes["pylon"], assets.env_mats["pylon"], CAP, false, true, false)


## Pure placement function (tests sample it): a pylon on one side of the deck, outside the lane box.
## Returns a Transform3D; `|origin.x| >= TUNNEL_W/2 + SIDE_GAP` always.
static func decor_transform(r: RandomNumberGenerator, z: float) -> Transform3D:
	var side := -1.0 if r.randi() % 2 == 0 else 1.0
	var h := r.randf_range(2.4, 5.5)
	var x := side * (Config.TUNNEL_W * 0.5 + SIDE_GAP + r.randf_range(0.0, 3.5))
	var y := -Config.TUNNEL_H * 0.5 + r.randf_range(-0.3, 0.2)
	return Transform3D(Basis(Vector3.UP, r.randf() * TAU).scaled(Vector3.ONE * h), Vector3(x, y, z - r.randf_range(0.0, 4.0)))


func spawn(z: float) -> void:
	var r := RandomNumberGenerator.new()
	r.seed = hash(Vector2i(_seed, int(round(-z))))
	if r.randf() < 0.25:
		return
	var h := pylons.alloc()
	if h < 0:
		return
	pylons.set_xform(h, decor_transform(r, z))
	pylons.set_custom(h, Color(r.randf(), r.randf_range(0.85, 1.15), 0.0, 1.0))
	items.append({"z": z, "h": h})


## Release pylons that are behind the camera.
func cull(cam_z: float) -> void:
	while not items.is_empty() and items[0].z > cam_z + 8.0:
		var it: Dictionary = items.pop_front()
		pylons.release(it.h)
