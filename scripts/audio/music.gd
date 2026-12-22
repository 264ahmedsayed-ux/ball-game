class_name Music
extends Node
## Looping background music with one track per tempo tier (LevelModel.music_tier). The tracks are
## synthesized by tools/make_music.py (res://music/music_<tier>.wav, same key, rising BPM). Switching
## tier cross-fades, so the new level's faster loop takes over without a cut. A missing file just means
## silence for that tier (the game never depends on it).

const FADE := 1.0
const SILENT_DB := -45.0
const VOLUME_DB := -9.0

var _players: Array[AudioStreamPlayer] = []
var _front := 0
var _tier := -1
var _cache := {}


func _ready() -> void:
	for i in 2:
		var p := AudioStreamPlayer.new()
		p.volume_db = SILENT_DB
		add_child(p)
		_players.append(p)


## Starts (or cross-fades to) the loop for this level. Calling it again for the same tier does nothing.
## Pitch of the music (1.0 = normal). Slow time mode lowers it a little.
func set_pitch(p: float) -> void:
	for pl in _players:
		pl.pitch_scale = p


func play_level(level: int) -> void:
	var tier := LevelModel.music_tier(level)
	if tier == _tier and _players[_front].playing:
		return
	var stream := _track(tier)
	if stream == null:
		return
	_tier = tier
	var old := _players[_front]
	_front = 1 - _front
	var fresh := _players[_front]
	fresh.stream = stream
	fresh.volume_db = SILENT_DB
	fresh.play()
	_fade(fresh, VOLUME_DB, false)
	if old.playing:
		_fade(old, SILENT_DB, true)


func stop() -> void:
	_tier = -1
	for p in _players:
		if p.playing:
			_fade(p, SILENT_DB, true)


func _fade(p: AudioStreamPlayer, to_db: float, stop_after: bool) -> void:
	var tw := create_tween()
	tw.tween_property(p, "volume_db", to_db, FADE)
	if stop_after:
		tw.tween_callback(p.stop)


func _track(tier: int) -> AudioStream:
	if _cache.has(tier):
		return _cache[tier]
	var path := "res://music/music_%d.wav" % tier
	var s: AudioStream = null
	if ResourceLoader.exists(path):
		var loaded := load(path) as AudioStreamWAV
		if loaded != null:
			s = loaded.duplicate() as AudioStreamWAV   # the imported resource is shared: loop on a copy
			(s as AudioStreamWAV).loop_mode = AudioStreamWAV.LOOP_FORWARD
			(s as AudioStreamWAV).loop_begin = 0
			# loop_end is in samples; the import may compress the data (QOA), so use the stream length
			(s as AudioStreamWAV).loop_end = int(round(loaded.get_length() * loaded.mix_rate))
	_cache[tier] = s
	return s
