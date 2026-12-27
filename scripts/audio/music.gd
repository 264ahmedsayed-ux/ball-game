class_name Music
extends Node
## Background music: a random shuffle of the tracks in res://music/ (origin and licence: music/README.md).
## Each track plays to its end and cross-fades into the next. Every track is heard once before any
## repeats, and never twice in a row, also across runs. A missing file is skipped (the game never
## depends on music).

const FADE := 1.0
const SILENT_DB := -45.0
const VOLUME_DB := -9.0

## file -> [gain in dB that evens out the loudness, second where the music ends (before its fade-out)]
const TRACKS := {
	"cyber_anxiety.ogg": [-0.7, 168.5],
	"imaginary_dystopia.ogg": [2.7, 186.3],
	"circuit_veil.mp3": [31.0, 67.5],
	"menace.ogg": [23.3, 41.3],
	"cyber_runner.ogg": [-0.9, 98.0],
	"fast_pulse.ogg": [-1.6, 110.2],
	"cyber_core.ogg": [1.9, 138.0],
	"hyperpulse_generator.ogg": [-1.7, 165.5],
}

# Static: a restart rebuilds the scene, and the shuffle must carry on from where it was.
static var _bag: Array[String] = []
static var _last := ""

var current := ""   # file name of the playing track, "" when stopped

var _players: Array[AudioStreamPlayer] = []
var _tweens: Array[Tween] = [null, null]
var _front := 0
var _rng := RandomNumberGenerator.new()   # own generator: music must not disturb the game's seeded ones


func _ready() -> void:
	_rng.randomize()
	for i in 2:
		var p := AudioStreamPlayer.new()
		p.volume_db = SILENT_DB
		add_child(p)
		_players.append(p)
	_preload_next()


func _process(_delta: float) -> void:
	if current == "":
		return
	var p := _players[_front]
	if not p.playing or p.get_playback_position() >= float(TRACKS[current][1]) - FADE:
		_play_next()


## Pitch of the music (1.0 = normal). Slow time mode lowers it a little.
func set_pitch(p: float) -> void:
	for pl in _players:
		pl.pitch_scale = p


## Starts a random track. Does nothing while music is already playing.
func start() -> void:
	if current == "":
		_play_next()


func stop() -> void:
	current = ""
	for i in _players.size():
		if _players[i].playing:
			_fade(i, SILENT_DB, true)


func _play_next() -> void:
	var old := _front
	current = ""
	for attempt in TRACKS.size():
		var file := _draw()
		var stream := _load(file)
		if stream == null:
			continue
		current = file
		_front = 1 - _front
		var fresh := _players[_front]
		fresh.stream = stream
		fresh.volume_db = SILENT_DB
		fresh.play()
		_fade(_front, VOLUME_DB + float(TRACKS[file][0]), false)
		break
	if _players[old].playing and old != _front:
		_fade(old, SILENT_DB, true)
	_preload_next()


## Takes the next track out of the shuffled bag.
func _draw() -> String:
	_fill_bag()
	_last = _bag.pop_back()
	return _last


func _fill_bag() -> void:
	if not _bag.is_empty():
		return
	_bag.assign(TRACKS.keys())
	for i in range(_bag.size() - 1, 0, -1):
		var j := _rng.randi_range(0, i)
		var t := _bag[i]
		_bag[i] = _bag[j]
		_bag[j] = t
	if _bag.back() == _last:   # the next one out must differ from the one just heard
		_bag.push_front(_bag.pop_back())


## Loads the upcoming track in the background so that changing track does not cause a hitch.
func _preload_next() -> void:
	_fill_bag()
	var path := _path(_bag.back())
	if ResourceLoader.exists(path):
		ResourceLoader.load_threaded_request(path)


func _load(file: String) -> AudioStream:
	var path := _path(file)
	if not ResourceLoader.exists(path):
		return null
	if ResourceLoader.load_threaded_get_status(path) != ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
		return ResourceLoader.load_threaded_get(path) as AudioStream
	return load(path) as AudioStream


func _path(file: String) -> String:
	return "res://music/" + file


func _fade(i: int, to_db: float, stop_after: bool) -> void:
	if _tweens[i] != null:
		_tweens[i].kill()
	var p := _players[i]
	var tw := create_tween()
	_tweens[i] = tw
	tw.tween_property(p, "volume_db", to_db, FADE)
	if stop_after:
		tw.tween_callback(p.stop)
