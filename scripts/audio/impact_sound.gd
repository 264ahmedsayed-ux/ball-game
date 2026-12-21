extends Node
## EXPERIMENT (Phase 4 Step 6.3, experiment 1): plays the existing impact_spark sound on a real
## projectile-obstacle impact. OFF by default, so the game sounds exactly as before.
##   debug builds:  godot --path <project> -- --impact-sound=on     or press F8 while playing
## It listens to Projectiles.obstacle_hit (main.gd is untouched) and uses its OWN player, so it
## never takes a voice from the shared Sfx pool and cannot cut off another sound.

const ARG := "--impact-sound="
const TOGGLE_KEY := KEY_F8
const VOLUME_DB := 0.0   # the Sound Lab "EMBER IMPACT" button: sfx.play(snd_impact) with defaults
const PITCH := 1.0
const POLYPHONY := 3     # impacts in quick succession may overlap

## Static so the choice survives Restart (which reloads the scene).
static var enabled := false
static var _args_read := false

var played := 0          # sounds started (tests)
var suppressed := 0      # duplicate callbacks ignored (tests)
var player: AudioStreamPlayer
var _projectiles: Node
var _heard := {}         # "spark:obstacle" -> true, one sound per pair
var _last_frame := -1    # several impacts in one frame share one sound (identical copies only get louder)


static func read_args(args: PackedStringArray, debug_build: bool) -> void:
	if not debug_build:
		return
	for a in args:
		if a == ARG + "on":
			enabled = true
		elif a == ARG + "off":
			enabled = false


func setup(stream: AudioStream, projectiles: Node) -> void:
	if not _args_read:
		_args_read = true
		read_args(OS.get_cmdline_user_args(), OS.is_debug_build())
	player = AudioStreamPlayer.new()
	player.stream = stream
	player.volume_db = VOLUME_DB
	player.pitch_scale = PITCH
	player.max_polyphony = POLYPHONY
	add_child(player)
	_projectiles = projectiles
	projectiles.obstacle_hit.connect(_on_obstacle_hit)


func _on_obstacle_hit(o: RefCounted, _impulse: Vector3, _hit_pos: Vector3) -> void:
	if enabled:
		on_impact(_projectiles.last_hit_id, o.get_instance_id(), Engine.get_process_frames())


## Returns true if a sound was started.
func on_impact(spark_id: int, obstacle_uid: int, frame: int) -> bool:
	var key := "%d:%d" % [spark_id, obstacle_uid]
	if _heard.has(key):
		suppressed += 1
		return false
	_heard[key] = true
	if frame == _last_frame:
		suppressed += 1
		return false
	_last_frame = frame
	played += 1
	if player.stream != null:
		player.play()
	return true


func _unhandled_key_input(event: InputEvent) -> void:
	if not OS.is_debug_build():
		return
	var k := event as InputEventKey
	if k != null and k.pressed and not k.echo and k.keycode == TOGGLE_KEY:
		enabled = not enabled
		print("impact sound: %s" % ("ON" if enabled else "OFF"))
