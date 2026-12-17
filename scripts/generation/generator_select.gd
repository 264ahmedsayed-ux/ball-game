extends RefCounted
## Level generator version switch (Phase 4, Step 3). Phase 3 is the default and the only
## generator that exists. CHUNK is reserved for the Phase 4 generator and is NOT implemented.

const PHASE3 := 1
const CHUNK := 2
const DEFAULT := PHASE3
const ARG := "--generator="   # debug builds only: godot ... -- --generator=phase3|chunk


## The version to use. Release builds always get Phase 3, whatever was requested.
static func resolve(requested: int, args: PackedStringArray, debug_build: bool) -> int:
	if not debug_build:
		return PHASE3
	var version := requested
	for a in args:
		if a.begins_with(ARG):
			match a.trim_prefix(ARG):
				"phase3": version = PHASE3
				"chunk": version = CHUNK
				_: version = 0   # unknown name: reported by problem(), never replaced
	return version


## Empty when the version can generate a level, otherwise why it cannot.
static func problem(version: int) -> String:
	if version == PHASE3:
		return ""
	if version == CHUNK:
		return "Phase 4 Chunk Generator is not implemented yet."
	return "Unknown level generator version. No level was built."
