class_name UiGeo
extends RefCounted
## Cheap HUD geometry. Godot's canvas renderer issues roughly ONE DRAW CALL PER GLYPH and one or
## more per line segment (anti-aliased lines cost 18 each: tests/hud_probe.gd measured it), which
## is why the Phase 1 HUD cost 137 draws. Here a whole widget is built into one vertex-coloured
## triangle mesh and drawn with a single draw_mesh() = 1 draw call, with self-made anti-aliasing
## (a feathered, alpha-faded edge) and a tiny stroke font for the digits and letters the HUD needs.
## Meshes are rebuilt only when the value they show changes.

## Stroke font on a 2 x 4 grid (y down). Each glyph is a list of polylines.
const GLYPHS := {
	"0": [[[0, 0], [2, 0], [2, 4], [0, 4], [0, 0]]],
	"1": [[[0.3, 0.9], [1, 0], [1, 4]]],
	"2": [[[0, 0], [2, 0], [2, 2], [0, 2], [0, 4], [2, 4]]],
	"3": [[[0, 0], [2, 0], [2, 4], [0, 4]], [[0.5, 2], [2, 2]]],
	"4": [[[0, 0], [0, 2], [2, 2]], [[2, 0], [2, 4]]],
	"5": [[[2, 0], [0, 0], [0, 2], [2, 2], [2, 4], [0, 4]]],
	"6": [[[2, 0], [0, 0], [0, 4], [2, 4], [2, 2], [0, 2]]],
	"7": [[[0, 0], [2, 0], [0.8, 4]]],
	"8": [[[0, 0], [2, 0], [2, 4], [0, 4], [0, 0]], [[0, 2], [2, 2]]],
	"9": [[[2, 2], [0, 2], [0, 0], [2, 0], [2, 4], [0, 4]]],
	"/": [[[0, 4], [2, 0]]],
	"+": [[[0, 2], [2, 2]], [[1, 1], [1, 3]]],
	"-": [[[0, 2], [2, 2]]],
	"m": [[[0, 4], [0, 1.6], [2, 1.6], [2, 4]], [[1, 1.6], [1, 4]]],
	"S": [[[2, 0], [0, 0], [0, 2], [2, 2], [2, 4], [0, 4]]],
	"P": [[[0, 4], [0, 0], [2, 0], [2, 2], [0, 2]]],
	"A": [[[0, 4], [0, 0], [2, 0], [2, 4]], [[0, 2], [2, 2]]],
	"R": [[[0, 4], [0, 0], [2, 0], [2, 2], [0, 2]], [[0.9, 2], [2, 4]]],
	"K": [[[0, 0], [0, 4]], [[2, 0], [0, 2], [2, 4]]],
	"C": [[[2, 0], [0, 0], [0, 4], [2, 4]]],
	"O": [[[0, 0], [2, 0], [2, 4], [0, 4], [0, 0]]],
	"M": [[[0, 4], [0, 0], [1, 1.6], [2, 0], [2, 4]]],
	"B": [[[0, 4], [0, 0], [2, 0], [2, 4], [0, 4]], [[0, 2], [2, 2]]],
	"!": [[[1, 0], [1, 2.6]], [[1, 3.7], [1, 4]]],
	"X": [[[0, 0], [2, 4]], [[2, 0], [0, 4]]],
	".": [[[1, 3.5], [1, 4]]],
	"E": [[[2, 0], [0, 0], [0, 4], [2, 4]], [[0, 2], [1.5, 2]]],
	"H": [[[0, 0], [0, 4]], [[2, 0], [2, 4]], [[0, 2], [2, 2]]],
	"L": [[[0, 0], [0, 4], [2, 4]]],
	"T": [[[0, 0], [2, 0]], [[1, 0], [1, 4]]],
	"F": [[[2, 0], [0, 0], [0, 4]], [[0, 2], [1.5, 2]]],
	"I": [[[0.2, 0], [1.8, 0]], [[1, 0], [1, 4]], [[0.2, 4], [1.8, 4]]],
	"D": [[[0, 0], [1.4, 0], [2, 0.8], [2, 3.2], [1.4, 4], [0, 4], [0, 0]]],
	"G": [[[2, 0], [0, 0], [0, 4], [2, 4], [2, 2], [1, 2]]],
	"Y": [[[0, 0], [1, 2], [2, 0]], [[1, 2], [1, 4]]],
	"N": [[[0, 4], [0, 0], [2, 4], [2, 0]]],
	"V": [[[0, 0], [1, 4], [2, 0]]],
	"U": [[[0, 0], [0, 4], [2, 4], [2, 0]]],
	"W": [[[0, 0], [0.5, 4], [1, 1.8], [1.5, 4], [2, 0]]],
}
const GLYPH_W := 2.0
const GLYPH_GAP := 1.25

var verts := PackedVector2Array()
var cols := PackedColorArray()
var idx := PackedInt32Array()


func clear() -> void:
	verts.clear()
	cols.clear()
	idx.clear()


func tri(a: Vector2, b: Vector2, c: Vector2, ca: Color, cb: Color = Color(), cc: Color = Color()) -> void:
	var i := verts.size()
	verts.append(a)
	verts.append(b)
	verts.append(c)
	cols.append(ca)
	cols.append(ca if cb == Color() else cb)
	cols.append(ca if cc == Color() else cc)
	idx.append(i)
	idx.append(i + 1)
	idx.append(i + 2)


func quad(a: Vector2, b: Vector2, c: Vector2, d: Vector2, col: Color) -> void:
	tri(a, b, c, col)
	tri(a, c, d, col)


func rect(r: Rect2, col: Color) -> void:
	quad(r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y), col)


## A thick segment as a rectangle, extended by half a width at both ends (square joins hide gaps).
func segment(p0: Vector2, p1: Vector2, width: float, col: Color, extend := true) -> void:
	var d := p1 - p0
	var l := d.length()
	if l < 0.0001:
		return
	d /= l
	var n := Vector2(-d.y, d.x) * (width * 0.5)
	var e := d * (width * 0.5 if extend else 0.0)
	quad(p0 - e + n, p1 + e + n, p1 + e - n, p0 - e - n, col)


## Filled disc / diamond with a feathered edge (alpha ramps to 0 over `feather` pixels).
func disc(c: Vector2, r: float, col: Color, segs := 20, feather := 1.4) -> void:
	var edge := Color(col.r, col.g, col.b, 0.0)
	for i in segs:
		var a0 := TAU * i / segs
		var a1 := TAU * (i + 1) / segs
		var u0 := Vector2(cos(a0), sin(a0))
		var u1 := Vector2(cos(a1), sin(a1))
		tri(c, c + u0 * r, c + u1 * r, col)
		if feather > 0.0:
			var o0 := c + u0 * (r + feather)
			var o1 := c + u1 * (r + feather)
			tri(c + u0 * r, o0, o1, col, edge, edge)
			tri(c + u0 * r, o1, c + u1 * r, col, edge, col)


func diamond(c: Vector2, r: float, col: Color) -> void:
	tri(c + Vector2(0, -r), c + Vector2(r * 0.9, 0), c + Vector2(0, r), col)
	tri(c + Vector2(0, -r), c + Vector2(0, r), c + Vector2(-r * 0.9, 0), col)


## Arc band (centre line radius r, thickness w) with feathered edges and optional round caps.
func arc(c: Vector2, r: float, a0: float, a1: float, w: float, col: Color, segs := 48, feather := 1.5, caps := false) -> void:
	var edge := Color(col.r, col.g, col.b, 0.0)
	var n := maxi(2, int(ceil(float(segs) * absf(a1 - a0) / TAU)))
	var ro := r + w * 0.5
	var ri := r - w * 0.5
	for i in n:
		var t0 := lerpf(a0, a1, float(i) / n)
		var t1 := lerpf(a0, a1, float(i + 1) / n)
		var u0 := Vector2(cos(t0), sin(t0))
		var u1 := Vector2(cos(t1), sin(t1))
		quad(c + u0 * ri, c + u0 * ro, c + u1 * ro, c + u1 * ri, col)
		if feather > 0.0:
			tri(c + u0 * ro, c + u0 * (ro + feather), c + u1 * (ro + feather), col, edge, edge)
			tri(c + u0 * ro, c + u1 * (ro + feather), c + u1 * ro, col, edge, col)
			tri(c + u0 * ri, c + u1 * (ri - feather), c + u0 * (ri - feather), col, edge, edge)
			tri(c + u0 * ri, c + u1 * ri, c + u1 * (ri - feather), col, col, edge)
	if caps:
		disc(c + Vector2(cos(a0), sin(a0)) * r, w * 0.5, col, 14, feather)
		disc(c + Vector2(cos(a1), sin(a1)) * r, w * 0.5, col, 14, feather)


## Width of a string in pixels for a glyph height `h`.
static func text_width(text: String, h: float) -> float:
	var u := h / 4.0
	var w := 0.0
	for i in text.length():
		w += (GLYPH_W + GLYPH_GAP) * u if text[i] != " " else 1.6 * u
	return maxf(w - GLYPH_GAP * u, 0.0)


## Stroke text. `pos` is the top-left (align 0), top-centre (1) or top-right (2) of the line.
## `thick` is the stroke width in pixels; unknown characters are skipped.
func text(s: String, pos: Vector2, h: float, thick: float, col: Color, align := 1) -> void:
	var u := h / 4.0
	var x := pos.x
	var tw := text_width(s, h)
	if align == 1:
		x -= tw * 0.5
	elif align == 2:
		x -= tw
	for i in s.length():
		var ch := s[i]
		if ch == " ":
			x += 1.6 * u
			continue
		if GLYPHS.has(ch):
			for stroke: Array in GLYPHS[ch]:
				for k in range(stroke.size() - 1):
					var p0 := Vector2(x + stroke[k][0] * u, pos.y + stroke[k][1] * u)
					var p1 := Vector2(x + stroke[k + 1][0] * u, pos.y + stroke[k + 1][1] * u)
					segment(p0, p1, thick, col)
		x += (GLYPH_W + GLYPH_GAP) * u


## Text with a dark outline: the same strokes, drawn fatter underneath.
func outlined_text(s: String, pos: Vector2, h: float, thick: float, col: Color, outline: Color, outline_w := 3.5, align := 1) -> void:
	text(s, pos, h, thick + outline_w * 2.0, outline, align)
	text(s, pos, h, thick, col, align)


func build(into: ArrayMesh) -> void:
	into.clear_surfaces()
	if verts.is_empty():
		return
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_COLOR] = cols
	arr[Mesh.ARRAY_INDEX] = idx
	into.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
