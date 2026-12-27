class_name Sfx
extends Node
## Sound loading, playback pool and synthesized fallbacks.
## Files in res://sounds/ win over synthesized sounds.

const MIX_RATE := 44100

var snd_glass: AudioStream      # generic fallback break (synthesized in code)
var snd_crystal: AudioStream    # generic fallback chime (synthesized in code)
var snd_throw: AudioStream      # spark launch
var snd_impact: AudioStream     # spark hits something
var snd_chip: AudioStream       # damaged but still standing
var snd_break := {}             # fragment style key -> AudioStream (one voice per material)
var snd_win: AudioStream
var snd_over: AudioStream
var snd_crash: AudioStream
var snd_combo_up: AudioStream
var snd_combo_reset: AudioStream
var snd_streak: Array[AudioStream] = []

var players: Array = []
var player_idx := 0
var rng := RandomNumberGenerator.new()


func _ready() -> void:
	rng.randomize()
	for i in 8:
		var p := AudioStreamPlayer.new()
		add_child(p)
		players.append(p)
	# The origin and licence of every file in res://sounds/ is recorded in sounds/PROVENANCE.md.
	snd_glass = _synth_glass()
	snd_crystal = _synth_crystal()
	snd_throw = _load_sound("res://sounds/launch_spark.wav")
	snd_impact = _load_sound("res://sounds/impact_spark.wav")
	snd_chip = _load_sound("res://sounds/hit_chip.wav")
	for style in ["frost", "resin", "obsidian", "brass", "prism", "bloom", "ember"]:
		snd_break[style] = _load_sound("res://sounds/break_%s.wav" % style)
	snd_break["pod"] = snd_break["prism"]
	snd_win = _load_sound("res://sounds/win.ogg")
	snd_over = _load_sound("res://sounds/gameover.ogg")
	snd_crash = _load_sound("res://sounds/crash.ogg")
	snd_combo_up = _load_sound("res://sounds/combo_up.ogg")
	snd_combo_reset = _load_sound("res://sounds/combo_reset.ogg")
	for i in 12:
		snd_streak.append(_load_sound("res://sounds/streak%d.ogg" % i))
	_attach_impact_sound.call_deferred()


## Experiment (Step 6.3): the impact sound listens to the projectiles, which main.gd creates after
## this node, hence the deferred call. Off by default; see scripts/audio/impact_sound.gd.
func _attach_impact_sound() -> void:
	var host := get_parent()
	var projectiles = host.get("projectiles") if host != null else null
	if projectiles is Projectiles and not has_node("ImpactSound"):
		var n := preload("res://scripts/audio/impact_sound.gd").new()
		n.name = "ImpactSound"
		add_child(n)
		n.setup(snd_impact, projectiles)


## Loads res://sounds/<name>.ogg, or <name>.wav if there is no .ogg.
## (Pass the full path; a .wav path is tried as given.)
func _load_sound(path: String) -> AudioStream:
	for candidate in [path, path.get_basename() + ".wav"]:
		if ResourceLoader.exists(candidate):
			return load(candidate) as AudioStream
	return null


func play(stream: AudioStream, volume_db: float = 0.0, pitch: float = 1.0) -> void:
	if stream == null or players.is_empty():
		return
	var p: AudioStreamPlayer = players[player_idx]
	player_idx = (player_idx + 1) % players.size()
	p.stream = stream
	p.volume_db = volume_db
	p.pitch_scale = pitch
	p.play()


func _to_wav(buf: PackedFloat32Array) -> AudioStreamWAV:
	var data := PackedByteArray()
	data.resize(buf.size() * 2)
	for i in buf.size():
		data.encode_s16(i * 2, int(clampf(buf[i], -1.0, 1.0) * 32767.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = MIX_RATE
	w.stereo = false
	w.data = data
	return w


## Ordinary window glass: sharp crack, dull pane ring, then a shower of small tinkles.
func _synth_glass() -> AudioStreamWAV:
	var buf := PackedFloat32Array()
	buf.resize(int(MIX_RATE * 0.9))
	_add_click(buf, 0.0, 1.0, 45.0)
	_add_click(buf, 0.012, 0.6, 60.0)
	for i in 6:
		_add_ring(buf, 0.0, rng.randf_range(700.0, 2600.0), rng.randf_range(0.08, 0.16), rng.randf_range(14.0, 28.0))
	for i in 26:
		var st := rng.randf_range(0.03, 0.6)
		_add_click(buf, st, rng.randf_range(0.08, 0.3), 220.0)
		_add_ring(buf, st, rng.randf_range(2500.0, 7000.0), rng.randf_range(0.05, 0.16), rng.randf_range(60.0, 130.0))
	return _to_wav(_normalize(buf, 0.9))


## Lead crystal: a lighter crack, then clear inharmonic partials that ring for a long time.
func _synth_crystal() -> AudioStreamWAV:
	var buf := PackedFloat32Array()
	buf.resize(int(MIX_RATE * 1.8))
	_add_click(buf, 0.0, 0.55, 80.0)
	var base := rng.randf_range(1900.0, 2300.0)
	var ratios: Array[float] = [1.0, 1.003, 2.32, 4.25, 6.63, 9.38]
	var decays: Array[float] = [2.6, 2.9, 3.6, 5.0, 7.0, 10.0]
	var amps: Array[float] = [0.3, 0.26, 0.2, 0.14, 0.09, 0.05]
	for k in ratios.size():
		_add_ring(buf, 0.0, base * ratios[k], amps[k], decays[k])
	for i in 45:
		var st := rng.randf_range(0.02, 1.1)
		_add_click(buf, st, rng.randf_range(0.03, 0.1), 300.0)
		_add_ring(buf, st, rng.randf_range(3500.0, 10000.0), rng.randf_range(0.04, 0.14), rng.randf_range(22.0, 50.0))
	return _to_wav(_normalize(buf, 0.85))


func _add_ring(buf: PackedFloat32Array, start: float, freq: float, amp: float, decay: float) -> void:
	var i0 := int(start * MIX_RATE)
	var count := mini(buf.size() - i0, int(6.0 / decay * MIX_RATE))
	for j in range(maxi(count, 0)):
		var t := float(j) / MIX_RATE
		buf[i0 + j] += sin(TAU * freq * t) * exp(-t * decay) * amp


func _add_click(buf: PackedFloat32Array, start: float, amp: float, decay: float) -> void:
	var i0 := int(start * MIX_RATE)
	var count := mini(buf.size() - i0, int(6.0 / decay * MIX_RATE))
	var prev := 0.0
	for j in range(maxi(count, 0)):
		var t := float(j) / MIX_RATE
		var noise := rng.randf_range(-1.0, 1.0)
		buf[i0 + j] += (noise - prev) * 0.5 * exp(-t * decay) * amp
		prev = noise


func _normalize(buf: PackedFloat32Array, target: float) -> PackedFloat32Array:
	var peak := 0.0001
	for v in buf:
		peak = maxf(peak, absf(v))
	var g := target / peak
	for i in buf.size():
		buf[i] *= g
	return buf
