class_name GameSettings
extends RefCounted
## Player settings (sound on/off, graphics quality, lessons already learned), saved to user://settings.cfg. Pure data + load/save;
## main.gd applies them to the engine (audio bus, shadows, glow, render scale).

enum Quality { HIGH, MEDIUM, LOW }
const PATH := "user://settings.cfg"
const QUALITY_NAMES := ["HIGH", "MEDIUM", "LOW"]
## 3D render scale per quality level (1.0 = full resolution).
const RENDER_SCALE := [1.0, 0.85, 0.7]

static var muted := false
static var quality: int = Quality.HIGH
static var lessons: Array[StringName] = []   # in-game lessons the player has had (see Coach)
static var _loaded := false


static func load_settings() -> void:
	if _loaded:
		return
	_loaded = true
	var cf := ConfigFile.new()
	if cf.load(PATH) != OK:
		return
	muted = bool(cf.get_value("audio", "muted", false))
	quality = clampi(int(cf.get_value("graphics", "quality", Quality.HIGH)), 0, Quality.LOW)
	lessons.assign(cf.get_value("help", "lessons", []))


static func save_settings() -> void:
	var cf := ConfigFile.new()
	cf.set_value("audio", "muted", muted)
	cf.set_value("graphics", "quality", quality)
	cf.set_value("help", "lessons", lessons)
	cf.save(PATH)


static func toggle_mute() -> void:
	muted = not muted
	save_settings()


static func learn(id: StringName) -> void:
	if not lessons.has(id):
		lessons.append(id)
		save_settings()


## HOW TO PLAY: every lesson is shown again.
static func forget_lessons() -> void:
	lessons.clear()
	save_settings()


## High -> Medium -> Low -> High.
static func cycle_quality() -> void:
	quality = (quality + 1) % QUALITY_NAMES.size()
	save_settings()


static func quality_name() -> String:
	return QUALITY_NAMES[quality]
