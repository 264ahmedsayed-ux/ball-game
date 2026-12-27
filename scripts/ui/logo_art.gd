class_name LogoArt
extends RefCounted
## The Glass Rush logo, drawn from code (original artwork): a hexagonal ring of cut glass that reads as a "G", whose bar is a
## spark bursting out through the side. The icons, the boot image and the startup intro are all drawn from this one file.
## Mark space: the hexagon has radius 1, y points down. Letter space: letters are 1 high.

const BG := Color(0.035, 0.025, 0.09)
const VIOLET := Color(0.45, 0.24, 0.95)
const ICE := Color(0.45, 0.95, 1.0)
const AMBER := Color(1.0, 0.66, 0.2)
const HOT := Color(1.0, 0.95, 0.8)
const R_IN := 0.6
const HEAD := Vector2(0.98, 0.03)      # where the spark ends up
const TAIL := Vector2(-0.3, 0.03)
const HEAD_R := 0.2

# ring pieces: corner index, from / to along that side (0..1), outer and inner facet colours
const PIECES := [
	[5, 0.0, 1.0, Color(0.62, 1.0, 1.0), Color(0.22, 0.72, 0.95)],      # upper left
	[0, 0.0, 0.42, Color(0.8, 1.0, 1.0), Color(0.35, 0.8, 1.0)],        # upper right, broken off
	[1, 0.72, 1.0, Color(0.5, 0.4, 1.0), Color(0.3, 0.18, 0.75)],       # right, below the spark
	[2, 0.0, 1.0, Color(0.42, 0.26, 0.92), Color(0.25, 0.12, 0.6)],     # lower right
	[3, 0.0, 1.0, Color(0.36, 0.36, 0.98), Color(0.2, 0.18, 0.68)],     # lower left
	[4, 0.0, 1.0, Color(0.36, 0.66, 1.0), Color(0.18, 0.36, 0.85)],     # left
]
# the broken corner: [polygon, colour]; it sits closed before the spark breaks it
const SHARDS := [
	[[Vector2(0.62, -0.80), Vector2(0.84, -0.80), Vector2(0.66, -0.60)], Color(0.75, 1.0, 1.0)],
	[[Vector2(0.80, -0.56), Vector2(1.04, -0.62), Vector2(1.0, -0.34), Vector2(0.84, -0.36)], Color(0.45, 0.85, 1.0)],
	[[Vector2(1.10, -0.84), Vector2(1.24, -0.88), Vector2(1.17, -0.70)], Color(0.6, 0.6, 1.0)],
]

const GLYPHS := {   # strokes on a 0..0.72 x 0..1 cell
	"G": [[Vector2(0.72, 0.09), Vector2(0.09, 0.09), Vector2(0.09, 0.91), Vector2(0.63, 0.91), Vector2(0.63, 0.5), Vector2(0.36, 0.5)]],
	"L": [[Vector2(0.09, 0.0), Vector2(0.09, 0.91), Vector2(0.68, 0.91)]],
	"A": [[Vector2(0.09, 1.0), Vector2(0.09, 0.32), Vector2(0.32, 0.09), Vector2(0.63, 0.09), Vector2(0.63, 1.0)], [Vector2(0.17, 0.62), Vector2(0.55, 0.62)]],
	"S": [[Vector2(0.72, 0.09), Vector2(0.09, 0.09), Vector2(0.09, 0.5), Vector2(0.63, 0.5), Vector2(0.63, 0.91), Vector2(0.0, 0.91)]],
	"R": [[Vector2(0.09, 1.0), Vector2(0.09, 0.09), Vector2(0.63, 0.09), Vector2(0.63, 0.47)], [Vector2(0.17, 0.55), Vector2(0.72, 0.55)], [Vector2(0.36, 0.62), Vector2(0.64, 1.0)]],
	"U": [[Vector2(0.09, 0.0), Vector2(0.09, 0.91), Vector2(0.63, 0.91), Vector2(0.63, 0.0)]],
	"H": [[Vector2(0.09, 0.0), Vector2(0.09, 1.0)], [Vector2(0.63, 0.0), Vector2(0.63, 1.0)], [Vector2(0.17, 0.5), Vector2(0.55, 0.5)]],
}
const ADVANCE := 0.9
const SKEW := 0.2

static var _glow: GradientTexture2D


static func corner(i: int, r: float) -> Vector2:
	var a := TAU * i / 6.0 - PI * 0.5
	return Vector2(cos(a), sin(a)) * r


## Two facets (outer, inner) of ring piece i as [polygon, colour] pairs. `whole` = before the corner is broken off.
static func piece(i: int, whole := false) -> Array:
	var p: Array = PIECES[i]
	var f: float = 0.0 if whole else p[1]
	var t: float = 1.0 if whole else p[2]
	var gap := 0.012
	var out := []
	var mid := (1.0 + R_IN) * 0.5
	for k in 2:
		var ro := 1.0 if k == 0 else mid
		var ri := mid if k == 0 else R_IN
		var a0 := corner(p[0], ro)
		var a1 := corner(p[0] + 1, ro)
		var b0 := corner(p[0], ri)
		var b1 := corner(p[0] + 1, ri)
		# broken ends are cut slanted, joints between pieces get a thin gap
		var slant_f := 0.12 if f > 0.0 else 0.0
		var slant_t := 0.12 if t < 1.0 else 0.0
		var ko := float(k)
		var poly := PackedVector2Array([
			a0.lerp(a1, f + gap - slant_f * ko * 0.5), a0.lerp(a1, t - gap + slant_t * (1.0 - ko * 0.5)),
			b0.lerp(b1, t - gap + slant_t * (0.5 - ko * 0.5)), b0.lerp(b1, f + gap - slant_f * (0.5 + ko * 0.5))])
		out.append([poly, p[3 + k]])
	return out


static func glow_tex() -> GradientTexture2D:
	if _glow == null:
		var g := Gradient.new()
		g.offsets = PackedFloat32Array([0.0, 0.25, 0.55, 1.0])
		g.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.42), Color(1, 1, 1, 0.1), Color(1, 1, 1, 0)])
		_glow = GradientTexture2D.new()
		_glow.gradient = g
		_glow.fill = GradientTexture2D.FILL_RADIAL
		_glow.fill_from = Vector2(0.5, 0.5)
		_glow.fill_to = Vector2(1.0, 0.5)
		_glow.width = 256
		_glow.height = 256
	return _glow


static func draw_glow(ci: CanvasItem, at: Vector2, r: float, col: Color) -> void:
	ci.draw_texture_rect(glow_tex(), Rect2(at - Vector2(r, r), Vector2(r, r) * 2.0), false, col)


static func poly(ci: CanvasItem, pts: PackedVector2Array, xf: Transform2D, col: Color) -> void:
	if col.a <= 0.003:
		return
	var q := xf * pts
	ci.draw_colored_polygon(q, col)
	q.append(q[0])
	ci.draw_polyline(q, col, 1.0, true)   # smooth edges


static func draw_piece(ci: CanvasItem, i: int, xf: Transform2D, alpha := 1.0, whole := false, tint := Color(0, 0, 0, 0)) -> void:
	for f in piece(i, whole):
		var c: Color = f[1]
		c = c.lerp(Color(tint, 1.0), tint.a)
		c.a = alpha
		poly(ci, f[0], xf, c)


## k: 0 = still closed .. 1 = final position (and beyond, flying on)
static func draw_shards(ci: CanvasItem, xf: Transform2D, k: float, alpha := 1.0, mono := false) -> void:
	for i in SHARDS.size():
		var pts := PackedVector2Array(SHARDS[i][0])
		var c := Vector2.ZERO
		for p in pts:
			c += p / pts.size()
		var move := Transform2D((k - 1.0) * (1.4 + i), c + (c - Vector2(0.5, 0.0)) * (k - 1.0) * 0.8) * Transform2D(0.0, -c)
		var col: Color = Color.WHITE if mono else SHARDS[i][1]
		col.a = alpha
		poly(ci, pts, xf * move, col)


## The spark and its tail between two points of mark space.
static func draw_spark(ci: CanvasItem, xf: Transform2D, tail: Vector2, head: Vector2, r: float, glow := 1.0, mono := false) -> void:
	var s := xf.get_scale().x
	if not mono:
		draw_glow(ci, xf * head, s * r * 5.0, Color(AMBER, 0.55 * glow))
	var len := head.distance_to(tail)
	if len > 0.02:
		var d := (head - tail) / len
		var n := d.orthogonal()
		for k in 3:
			var w: float = r * [0.98, 0.72, 0.4][k]
			var from: Vector2 = tail.lerp(head, [0.0, 0.22, 0.5][k])
			var col: Color = Color.WHITE if mono else [Color(1.0, 0.36, 0.1), AMBER, HOT][k]
			poly(ci, PackedVector2Array([from, head + n * w, head - n * w]), xf, col)
	ci.draw_circle(xf * head, s * r, Color.WHITE if mono else AMBER, true, -1.0, true)
	if not mono:
		ci.draw_circle(xf * head, s * r * 0.72, HOT, true, -1.0, true)


static func draw_mark(ci: CanvasItem, xf: Transform2D, glow := 1.0, mono := false) -> void:
	for i in PIECES.size():
		draw_piece(ci, i, xf, 1.0, false, Color.WHITE if mono else Color(0, 0, 0, 0))
	draw_shards(ci, xf, 1.0, 1.0, mono)
	draw_spark(ci, xf, TAIL, HEAD, HEAD_R, glow, mono)


## Polygons of one letter, slanted, with a thin crack running through the whole word (x = position in the word).
static func letter(ch: String, x: float) -> Array[PackedVector2Array]:
	var out: Array[PackedVector2Array] = []
	var cut := PackedVector2Array([Vector2(-1.0, 0.80), Vector2(8.0, 0.02), Vector2(8.0, 0.055), Vector2(-1.0, 0.835)])
	for stroke in GLYPHS[ch]:
		for p in Geometry2D.offset_polyline(PackedVector2Array(stroke), 0.09, Geometry2D.JOIN_MITER, Geometry2D.END_BUTT):
			var q := PackedVector2Array()
			for v in p:
				q.append(Vector2(v.x + x + (1.0 - v.y) * SKEW, v.y))
			out.append_array(Geometry2D.clip_polygons(q, cut))
	return out


static func word_width(w: String) -> float:
	return (w.length() - 1) * ADVANCE + 0.72 + SKEW
