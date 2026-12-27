class_name Hyperloop
extends Node3D
## One hyperloop per endless level: a gate stands at one side of the lane with a glowing core in it. Shooting the
## core opens the tube: the camera is pulled into the gate, rushes LENGTH metres ahead and is put back on the lane.
## Leave the core alone and the flight simply passes the gate.
##
## Everything the ride does is a function of the camera's z, so it does not depend on the frame rate.

const LENGTH := 150.0          # metres of tube
const RADIUS := 2.4
const SIDE_X := 4.0            # tube centre, left or right of the camera path
const TOP_SPEED := 80.0        # m/s in the middle of the tube
const STEER_IN := 22.0         # metres before the gate where the camera starts to move over
const STEER_OUT := 20.0        # metres after the exit until it is back on the lane
const MIN_OPEN := 12.0         # the core must be hit at least this far ahead
const LANDING := 45.0          # metres kept empty after the exit
const FIRST := 170.0           # earliest / latest gate position inside a level
const LAST := 290.0
const STUB := 10.0             # metres of tube shown behind a closed gate
const SPARK_EVERY := 25.0      # one spark per this many metres of ride

var field: ObstacleField
var fx: Fx
var run_seed := 0
var level := -1                # level of the current gate
var gate_z := 0.0
var side := 1.0
var open := false
var announced := false
var _gate: MeshInstance3D
var _tube: MeshInstance3D
var _mat: ShaderMaterial
var _grow := 0.0
var _sparks := 0


## Where the gate of a level stands (pure): {"at": metres from the run's start, "side": -1 / 1}.
static func plan(seed_: int, lv: int) -> Dictionary:
	var h := posmod(hash(Vector3i(seed_, lv, 90210)), 1000003)
	return {"at": lv * Config.LEVEL_LENGTH + FIRST + (LAST - FIRST) * float(h % 1000) / 999.0,
		"side": 1.0 if (h / 1000) % 2 == 0 else -1.0}


func setup(f: ObstacleField, a: GameAssets, fx_: Fx, seed_: int) -> void:
	field = f
	fx = fx_
	run_seed = seed_
	_gate = MeshInstance3D.new()
	_gate.mesh = KineticMeshes.loop_gate(RADIUS)
	_gate.material_override = a.solid_mats[&"loop"]
	add_child(_gate)
	_mat = ShaderMaterial.new()
	_mat.shader = GameAssets.LOOP_TUBE_SHADER
	_tube = MeshInstance3D.new()
	_tube.mesh = KineticMeshes.loop_tube(RADIUS, LENGTH)
	_tube.material_override = _mat
	_tube.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_tube)
	visible = false


func exit_z() -> float:
	return gate_z - LENGTH


## Metres travelled inside the tube (negative = still before the gate).
func ridden(cam_z: float) -> float:
	return gate_z - cam_z


func inside(cam_z: float) -> bool:
	return open and cam_z <= gate_z and cam_z > exit_z()


## The camera is off the lane: moving in, riding or moving out.
func off_lane(cam_z: float) -> bool:
	return open and cam_z < gate_z + STEER_IN and cam_z > exit_z() - STEER_OUT


func camera_x(cam_z: float) -> float:
	if not off_lane(cam_z):
		return 0.0
	var into := smoothstep(-STEER_IN, -1.0, ridden(cam_z))
	var out := smoothstep(0.0, STEER_OUT, exit_z() - cam_z)
	return side * SIDE_X * into * (1.0 - out)


## 0..1: how much of the extra speed applies here. It is back to zero before the exit.
func boost(cam_z: float) -> float:
	if not inside(cam_z):
		return 0.0
	var s := ridden(cam_z)
	return smoothstep(-6.0, 25.0, s) * (1.0 - smoothstep(LENGTH - 40.0, LENGTH - 4.0, s))


## The core was shot. Returns false if the gate is already too close to turn into.
func try_open(cam_z: float) -> bool:
	if open or level < 0 or cam_z - gate_z < MIN_OPEN:
		return false
	open = true
	_sparks = 0
	for o in field.keep_out(gate_z + STEER_IN * 0.75, exit_z() - LANDING, -INF, INF):
		if o.def.id != &"loop_switch":
			fx.glow(Vector3(o.pos.x, o.pos.y, o.z), Vector3.ZERO, Color(0.35, 0.8, 1.0), 0.6, 0.35, 0.0, 0.0, 1.8)
	for i in 3:
		fx.ring(Vector3(side * SIDE_X, 0.0, gate_z + 0.6), Color(0.35, 0.8, 1.0), 0.8, 4.0 + i, 0.4 + 0.15 * i)
	return true


## Sparks earned since the last call (one per SPARK_EVERY metres of ride).
func take_sparks(cam_z: float) -> int:
	if not open:
		return 0
	var due := int(clampf(ridden(cam_z), 0.0, LENGTH) / SPARK_EVERY)
	var n := due - _sparks
	_sparks = maxi(_sparks, due)
	return maxi(n, 0)


## Call before the obstacles are streamed: places the next gate in time and removes the one behind.
func update(cam_z: float, delta: float) -> void:
	if level >= 0:
		var end := exit_z() - STEER_OUT if open else gate_z - STUB
		if cam_z < end - 3.0:
			level = -1
			open = false
			visible = false
	if level < 0:
		_place_next(cam_z)
	if level >= 0:
		_grow = move_toward(_grow, 1.0 if open else 0.0, delta * 2.2)
		var shown := lerpf(STUB / LENGTH, 1.0, smoothstep(0.0, 1.0, _grow))
		if ridden(cam_z) > -STEER_IN and open:
			shown = 1.0   # never see the tube still growing from inside
		_tube.scale.z = shown
		_mat.set_shader_parameter("stretch", shown)


func _place_next(cam_z: float) -> void:
	var lv := LevelModel.level_of(-cam_z)
	for l in [lv, lv + 1]:
		var p := plan(run_seed, l)
		var ahead := float(p.at) + cam_z
		if ahead < 40.0 or ahead > Config.VIEW_DIST + 12.0:
			continue
		level = l
		gate_z = -float(p.at)
		side = p.side
		open = false
		announced = false
		_grow = 0.0
		position = Vector3(side * SIDE_X, 0.0, gate_z)
		visible = true
		# room for the gate itself and a clear view of its core; the rest of the lane keeps its obstacles
		var x := side * SIDE_X
		field.keep_out(gate_z + 18.0, gate_z - STUB - 2.0, x - RADIUS - 0.6, x + RADIUS + 0.6)
		field.spawn(&"loop_switch", x, 0.0, gate_z + 0.4)
		return
