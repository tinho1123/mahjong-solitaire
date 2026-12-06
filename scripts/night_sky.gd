class_name NightSky
extends Control
## Céu noturno animado: gradiente, estrelas piscando e lanternas subindo.

var lantern_count := 9
var star_count := 60
var dim := 0.0          # 0 = céu cheio; >0 escurece (fundo de painéis)

var _stars: Array = []
var _lanterns: Array = []
var _glow: Texture2D
var _night: Texture2D
var _t := 0.0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_glow = FestivalUI.glow_texture()
	_night = FestivalUI.night_texture()
	_rng.seed = 7
	for i in star_count:
		_stars.append([Vector2(_rng.randf(), _rng.randf() * 0.7), _rng.randf_range(0.6, 2.2), _rng.randf() * TAU, _rng.randf_range(0.3, 0.9)])
	for i in lantern_count:
		_lanterns.append(_new_lantern(true))


func _new_lantern(anywhere: bool) -> Dictionary:
	var depth := _rng.randf_range(0.35, 1.0)
	return {
		"x": _rng.randf(),
		"y": _rng.randf_range(0.1, 1.05) if anywhere else 1.1,
		"speed": _rng.randf_range(0.012, 0.03) * depth,
		"size": lerp(12.0, 30.0, depth),
		"depth": depth,
		"sway": _rng.randf() * TAU,
		"flicker": _rng.randf() * TAU,
	}


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_t += delta
	for l in _lanterns:
		l["y"] -= l["speed"] * delta
		if l["y"] < -0.1:
			var n := _new_lantern(false)
			for k in n:
				l[k] = n[k]
	queue_redraw()


func _draw() -> void:
	var s := size
	draw_texture_rect(_night, Rect2(Vector2.ZERO, s), false)
	for st in _stars:
		var p: Vector2 = st[0] * s
		var a: float = st[3] * (0.6 + 0.4 * sin(_t * 1.5 + st[2]))
		draw_circle(p, st[1] * 0.6, Color(1, 1, 1, a))
	# Brilho alaranjado no horizonte.
	var hz := Rect2(Vector2(-s.x * 0.3, s.y * 0.72), Vector2(s.x * 1.6, s.y * 0.6))
	draw_texture_rect(_glow, hz, false, Color(1.0, 0.48, 0.18, 0.28))
	var sorted := _lanterns.duplicate()
	sorted.sort_custom(func(a, b): return a["depth"] < b["depth"])
	for l in sorted:
		var w: float = l["size"]
		var h := w * 1.3
		var p := Vector2(l["x"] * s.x + sin(_t * 0.6 + l["sway"]) * 10.0, l["y"] * s.y)
		var fl: float = 0.85 + 0.15 * sin(_t * 7.0 + l["flicker"])
		var alpha: float = lerp(0.45, 1.0, l["depth"])
		draw_texture_rect(_glow, Rect2(p - Vector2(w, h) * 1.6, Vector2(w, h) * 3.2), false, Color(1.0, 0.55, 0.2, 0.45 * alpha * fl))
		_draw_lantern(p, w, h, alpha * fl)
	if dim > 0.0:
		draw_rect(Rect2(Vector2.ZERO, s), Color(0.02, 0.03, 0.1, dim))


func _draw_lantern(c: Vector2, w: float, h: float, a: float) -> void:
	var pts := PackedVector2Array()
	var cols := PackedColorArray()
	var n := 20
	for i in n:
		var ang := TAU * i / n
		var bulge := 1.0 - 0.18 * pow(abs(sin(ang)), 6.0)
		pts.append(c + Vector2(cos(ang) * w * 0.5 * bulge, sin(ang) * h * 0.5))
		var k: float = 0.5 + 0.5 * sin(ang + PI)
		cols.append(Color(1.0, lerp(0.85, 0.45, k), lerp(0.55, 0.15, k), a))
	draw_polygon(pts, cols)
	draw_circle(c - Vector2(w * 0.08, h * 0.1), w * 0.22, Color(1.0, 0.95, 0.75, a * 0.9))
	draw_rect(Rect2(c + Vector2(-w * 0.22, -h * 0.56), Vector2(w * 0.44, h * 0.08)), Color(0.5, 0.18, 0.05, a))
	draw_rect(Rect2(c + Vector2(-w * 0.22, h * 0.48), Vector2(w * 0.44, h * 0.08)), Color(0.5, 0.18, 0.05, a))
