class_name Records
extends RefCounted
## Highest records, saved to user://records.cfg: the longest distance and the most points, kept separately for
## the endless mode and the 500 m campaign. Only real play writes it (main.persist_run), never the tests.

const PATH := "user://records.cfg"
static var path := PATH   # tests point this at a scratch file


## {distance: int, points: int} (zeros when there is no record yet).
static func best(mode: String) -> Dictionary:
	var cf := ConfigFile.new()
	if cf.load(path) != OK:
		return {"distance": 0, "points": 0}
	return {"distance": int(cf.get_value(mode, "distance", 0)), "points": int(cf.get_value(mode, "points", 0))}


## Compares a finished (or interrupted) run with the record and saves any improvement.
## Returns {new_distance: bool, new_points: bool, best: {distance, points}}.
static func submit(mode: String, distance: int, points: int) -> Dictionary:
	var b := best(mode)
	var nd := distance > int(b.distance)
	var np := points > int(b.points)
	if nd or np:
		var cf := ConfigFile.new()
		cf.load(path)   # keep the other mode's record
		if nd:
			b.distance = distance
		if np:
			b.points = points
		cf.set_value(mode, "distance", b.distance)
		cf.set_value(mode, "points", b.points)
		cf.save(path)
	return {"new_distance": nd, "new_points": np, "best": b}


static func clear() -> void:
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
