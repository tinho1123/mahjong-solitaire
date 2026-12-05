extends Node2D
## Desenha uma face de peça para virar textura (usado dentro de um SubViewport).

var bg := Color(0.985, 0.965, 0.91)
var show_index := false
var kind := 0
var size := Vector2(256, 336)
var painter: TilePainter


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), bg)
	painter.paint(self, kind, Rect2(Vector2.ZERO, size).grow(-size.x * 0.07), show_index)
