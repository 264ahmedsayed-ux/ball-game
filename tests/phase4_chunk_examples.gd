extends SceneTree
## Prints example chunk definitions (valid and invalid) with the validator's verdict. Documentation aid.
const Fx := preload("res://tests/phase4_chunk_fixtures.gd")
const V := preload("res://scripts/generation/chunk_validator.gd")
const F := preload("res://scripts/generation/chunk_format.gd")

func _show(title: String, c: Dictionary) -> void:
	var r := V.validate_chunk(c)
	print("=== ", title, " -> ", "VALID" if r.ok else "INVALID", "  codes=", V.codes(r.issues))
	for i in r.issues:
		print("    [", i.severity, "] ", i.code, ": ", i.msg)

func _initialize() -> void:
	print("##### VALID EXAMPLE (full JSON)")
	print(F.to_json(Fx.pressure()))
	_show("pressure fixture", Fx.pressure())
	for c in [Fx.opener(), Fx.breather(), Fx.reward(), Fx.set_piece()]:
		_show(c.id, c)
	print("##### INVALID EXAMPLES")
	var c: Dictionary
	c = Fx.pressure(); c.obstacles.append(Fx.pane(1.0, 0.0, 8.0, "optional")); _show("overlap + optional in lane (pane x=1.0 on the obsidian)", Fx.redeclared(c))
	c = Fx.pane_line(2, 2.6, 10.0, [0]); _show("two panes 2.6 m apart in chamber 0: 0.248 s", c)
	c = Fx.pane_line(4, 4.2, 8.0, [0]); _show("three 0.4 s windows in a row", c)
	c = Fx.pressure(); c.declared.required_shots = 4; _show("declared metadata lies", c)
	c = Fx.pressure(); c.unlock_m = 100.0; _show("obsidian before its unlock", c)
	c = Fx.opener(); c.obstacles[2].x = 6.4; _show("optional pane through the tunnel wall", Fx.redeclared(c))
	c = Fx.opener(); c.lane_offset_max = 2.0; _show("lane offset pushes a pane through the wall", c)
	c = Fx.opener(); c.erase("difficulty"); _show("missing key", c)
	c = Fx.breather(); c.obstacles.append(Fx.ob("ember_mine", 0.0, 0.0, 20.0)); _show("breather with a hazard", Fx.redeclared(c))
	var seq := V.validate_sequence([Fx.opener(), Fx.ammo_drain("fx_d1"), Fx.ammo_drain("fx_d2")], 21)
	print("=== sequence opener + 2 ammo drains -> ", "VALID" if seq.ok else "INVALID", " codes=", V.codes(seq.issues), " min_ammo=", seq.min_ammo)
	quit()
