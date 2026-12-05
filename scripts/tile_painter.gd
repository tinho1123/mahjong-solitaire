class_name TilePainter
extends RefCounted
## Desenha as faces das peças por código (sem imagens), em qualquer tamanho.

const INK := Color(0.12, 0.12, 0.14)
const RED := Color(0.75, 0.13, 0.13)
const GREEN := Color(0.07, 0.5, 0.27)
const BLUE := Color(0.12, 0.33, 0.66)

const CJK_NUMBERS := ["一", "二", "三", "四", "五", "六", "七", "八", "九"]
const WIND_CHARS := ["東", "南", "西", "北"]
const FLOWER_CHARS := ["梅", "蘭", "菊", "竹"]
const SEASON_CHARS := ["春", "夏", "秋", "冬"]
const FLOWER_COLORS := [Color(0.85, 0.3, 0.5), Color(0.5, 0.3, 0.7), Color(0.9, 0.55, 0.1), Color(0.2, 0.55, 0.3)]
const SEASON_COLORS := [Color(0.2, 0.6, 0.3), Color(0.8, 0.25, 0.2), Color(0.85, 0.5, 0.1), Color(0.2, 0.45, 0.75)]

## Posições normalizadas para 1 a 9 símbolos.
const PATTERNS := [
	[Vector2(0.5, 0.5)],
	[Vector2(0.5, 0.27), Vector2(0.5, 0.73)],
	[Vector2(0.24, 0.2), Vector2(0.5, 0.5), Vector2(0.76, 0.8)],
	[Vector2(0.3, 0.27), Vector2(0.7, 0.27), Vector2(0.3, 0.73), Vector2(0.7, 0.73)],
	[Vector2(0.27, 0.22), Vector2(0.73, 0.22), Vector2(0.5, 0.5), Vector2(0.27, 0.78), Vector2(0.73, 0.78)],
	[Vector2(0.3, 0.18), Vector2(0.7, 0.18), Vector2(0.3, 0.5), Vector2(0.7, 0.5), Vector2(0.3, 0.82), Vector2(0.7, 0.82)],
	[Vector2(0.22, 0.13), Vector2(0.5, 0.25), Vector2(0.78, 0.37), Vector2(0.3, 0.62), Vector2(0.7, 0.62), Vector2(0.3, 0.86), Vector2(0.7, 0.86)],
	[Vector2(0.3, 0.13), Vector2(0.7, 0.13), Vector2(0.3, 0.38), Vector2(0.7, 0.38), Vector2(0.3, 0.62), Vector2(0.7, 0.62), Vector2(0.3, 0.87), Vector2(0.7, 0.87)],
	[Vector2(0.22, 0.18), Vector2(0.5, 0.18), Vector2(0.78, 0.18), Vector2(0.22, 0.5), Vector2(0.5, 0.5), Vector2(0.78, 0.5), Vector2(0.22, 0.82), Vector2(0.5, 0.82), Vector2(0.78, 0.82)],
]

var font: Font


func _init() -> void:
	font = load("res://assets/fonts/tiles_cjk.otf")


func _glyph(ci: CanvasItem, text: String, center: Vector2, size: int, color: Color) -> void:
	var s := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size)
	var asc := font.get_ascent(size)
	var desc := font.get_descent(size)
	var pos := Vector2(center.x - s.x / 2.0, center.y + (asc - desc) / 2.0 - size * 0.06)
	ci.draw_string(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)


const INDEX_LABELS := ["L", "S", "O", "N", "Vm", "Vd", "Br"]


## Etiqueta curta para o modo "números nas peças".
static func index_label(kind: int) -> String:
	if kind < Tiles.WINDS:
		return str(kind % 9 + 1)
	if kind < Tiles.FLOWERS:
		return INDEX_LABELS[kind - Tiles.WINDS]
	return ""


func paint(ci: CanvasItem, kind: int, r: Rect2, show_index := false) -> void:
	_paint_face(ci, kind, r)
	var label := index_label(kind)
	if show_index and label != "":
		var f := ThemeDB.fallback_font
		var size := int(r.size.x * 0.3)
		var pos := r.position + Vector2(-r.size.x * 0.04, size * 0.78)
		ci.draw_string_outline(f, pos, label, HORIZONTAL_ALIGNMENT_LEFT, -1, size, int(size * 0.28), Color(1, 1, 1, 0.95))
		ci.draw_string(f, pos, label, HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color(0.15, 0.15, 0.2))


func _paint_face(ci: CanvasItem, kind: int, r: Rect2) -> void:
	var w := r.size.x
	var h := r.size.y
	if kind < Tiles.CIRCLES:
		var n := kind - Tiles.CHARACTERS
		_glyph(ci, CJK_NUMBERS[n], Vector2(r.get_center().x, r.position.y + h * 0.28), int(w * 0.74), INK)
		_glyph(ci, "萬", Vector2(r.get_center().x, r.position.y + h * 0.73), int(w * 0.74), RED)
	elif kind < Tiles.BAMBOO:
		_paint_circles(ci, kind - Tiles.CIRCLES + 1, r)
	elif kind < Tiles.WINDS:
		_paint_bamboo(ci, kind - Tiles.BAMBOO + 1, r)
	elif kind < Tiles.DRAGONS:
		_glyph(ci, WIND_CHARS[kind - Tiles.WINDS], r.get_center(), int(w * 0.98), INK)
	elif kind == Tiles.DRAGONS:
		_glyph(ci, "中", r.get_center(), int(w * 1.0), RED)
	elif kind == Tiles.DRAGONS + 1:
		_glyph(ci, "發", r.get_center(), int(w * 1.0), GREEN)
	elif kind == Tiles.DRAGONS + 2:
		var inner := r.grow(-w * 0.06)
		ci.draw_rect(inner, BLUE, false, max(2.0, w * 0.09))
		ci.draw_rect(inner.grow(-w * 0.14), BLUE, false, max(1.0, w * 0.045))
	elif kind < Tiles.SEASONS:
		var i := kind - Tiles.FLOWERS
		_paint_bonus(ci, FLOWER_CHARS[i], FLOWER_COLORS[i], i + 1, r, true)
	else:
		var i := kind - Tiles.SEASONS
		_paint_bonus(ci, SEASON_CHARS[i], SEASON_COLORS[i], i + 1, r, false)


func _paint_circles(ci: CanvasItem, n: int, r: Rect2) -> void:
	var w := r.size.x
	var radius := w * (0.4 if n == 1 else 0.22 if n <= 4 else 0.18 if n <= 6 else 0.15)
	var colors := [BLUE, GREEN, RED]
	var i := 0
	for p in PATTERNS[n - 1]:
		var c := r.position + Vector2(p.x * w, p.y * r.size.y)
		var col: Color = RED if n == 1 else colors[i % 3]
		ci.draw_circle(c, radius, col)
		ci.draw_circle(c, radius * 0.72, Color(0.98, 0.96, 0.9))
		ci.draw_circle(c, radius * 0.45, col)
		i += 1


func _paint_bamboo(ci: CanvasItem, n: int, r: Rect2) -> void:
	var w := r.size.x
	var h := r.size.y
	if n == 1:
		var c := r.get_center()
		var stick := Rect2(c.x - w * 0.12, r.position.y + h * 0.1, w * 0.24, h * 0.8)
		ci.draw_rect(stick, GREEN)
		for k in 3:
			var y := stick.position.y + stick.size.y * (0.25 + 0.25 * k)
			ci.draw_line(Vector2(stick.position.x, y), Vector2(stick.end.x, y), Color(0.95, 0.95, 0.85), max(1.0, w * 0.03))
		ci.draw_circle(Vector2(c.x, stick.position.y), w * 0.12, RED)
		return
	var sw := w * (0.15 if n <= 6 else 0.12)
	var sh := h * (0.34 if n <= 2 else 0.25 if n <= 6 else 0.19)
	var i := 0
	for p in PATTERNS[n - 1]:
		var c := r.position + Vector2(p.x * w, p.y * h)
		var col := RED if (n == 5 or n == 9) and i == (n - 1) / 2 else GREEN
		var rect := Rect2(c.x - sw / 2, c.y - sh / 2, sw, sh)
		ci.draw_rect(rect, col)
		ci.draw_line(Vector2(rect.position.x, c.y), Vector2(rect.end.x, c.y), Color(0.95, 0.95, 0.85), max(1.0, w * 0.02))
		i += 1


func _paint_bonus(ci: CanvasItem, ch: String, col: Color, num: int, r: Rect2, flower: bool) -> void:
	var w := r.size.x
	var c := r.get_center() + Vector2(0, r.size.y * 0.06)
	if flower:
		for k in 5:
			var a := TAU * k / 5.0 - PI / 2
			ci.draw_circle(c + Vector2(cos(a), sin(a)) * w * 0.22, w * 0.15, Color(col, 0.25))
	else:
		ci.draw_circle(c, w * 0.36, Color(col, 0.18))
	_glyph(ci, ch, c, int(w * 0.78), col)
	ci.draw_string(font, r.position + Vector2(w * 0.08, r.size.y * 0.2), str(num), HORIZONTAL_ALIGNMENT_LEFT, -1, int(w * 0.24), col)
