class_name SavedGame
extends RefCounted
## The paused run, saved to disk when you pause or close the game, so the next launch comes back to that pause.
## Plain data: the level seed (same seed = same rooms ahead), distance, sparks, lives and points.

const PATH := "user://saved_game.cfg"


static func save(d: Dictionary) -> void:
	var cf := ConfigFile.new()
	for k in d:
		cf.set_value("run", String(k), d[k])
	cf.save(PATH)


## Empty when there is no (valid) save.
static func load_game() -> Dictionary:
	var cf := ConfigFile.new()
	if cf.load(PATH) != OK or not cf.has_section("run"):
		return {}
	var d := {}
	for k in cf.get_section_keys("run"):
		d[k] = cf.get_value("run", k)
	for need in ["seed", "distance", "balls", "lives", "points"]:
		if not d.has(need):
			return {}
	if float(d.distance) <= 0.0:
		return {}
	return d


static func clear() -> void:
	if FileAccess.file_exists(PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
