extends SceneTree
## Prints the chunk fingerprint file body (library version + one sha256 per chunk). Redirect into
## tests/phase4_library_fingerprint.txt ONLY for a deliberate library edit (and bump LIBRARY_VERSION).
const Lib := preload("res://scripts/generation/chunk_library.gd")
const V := preload("res://scripts/generation/chunk_validator.gd")
func _initialize() -> void:
	print("# library_version %d chunks %d" % [Lib.LIBRARY_VERSION, Lib.CHUNK_COUNT])
	for c in Lib.all():
		print("%s\t%s" % [c.id, V.validate_chunk(c).hash])
	quit()
