class_name BoardView
extends Node2D
## Desenha o tabuleiro e trata os toques nas peças.

signal pair_removed(a: int, b: int)
signal selection_changed

const FACE := Color(0.98, 0.96, 0.9)
const FACE_SELECTED := Color(1.0, 0.89, 0.45)
const FACE_HINT := Color(0.62, 0.86, 1.0)
const EDGE := Color(0.78, 0.7, 0.52)
const EDGE_DARK := Color(0.5, 0.43, 0.3)
const ASPECT := 1.32
const DEPTH_RATIO := 0.13

var board: Board
var dim_blocked := true
var selected := -1
var hint_pair: Array = []

var tile_w := 40.0
var tile_h := 52.8
var depth := 5.0
var origin := Vector2.ZERO

var _painter := TilePainter.new()
var _order: Array = []
var _fading := {}
var _shake := {}
var _face_box := StyleBoxFlat.new()
var _edge_box := StyleBoxFlat.new()


func set_board(b: Board) -> void:
	board = b
	_order.clear()
	for i in board.size():
		_order.append(i)
	_order.sort_custom(func(a, c):
		var sa := board.slots[a]
		var sc := board.slots[c]
		if sa.z != sc.z:
			return sa.z < sc.z
		return sa.x + sa.y < sc.x + sc.y)
	clear_marks()


func clear_marks() -> void:
	selected = -1
	hint_pair = []
	_fading.clear()
	_shake.clear()
	queue_redraw()


## Ajusta o tamanho das peças para caber no retângulo dado.
func fit(area: Rect2) -> void:
	var max_x := 0
	var max_y := 0
	var max_z := 0
	for s in board.slots:
		max_x = max(max_x, s.x + 2)
		max_y = max(max_y, s.y + 2)
		max_z = max(max_z, s.z)
	var cols := max_x / 2.0
	var rows := max_y / 2.0
	var extra := DEPTH_RATIO * (max_z + 1)
	var by_w := area.size.x / (cols + extra)
	var by_h := area.size.y / (rows * ASPECT + extra)
	tile_w = min(by_w, by_h)
	tile_h = tile_w * ASPECT
	depth = tile_w * DEPTH_RATIO
	var total := Vector2(cols * tile_w, rows * tile_h)
	origin = area.get_center() - total / 2.0 + Vector2(depth, depth) * max_z / 2.0
	var radius := int(max(2.0, tile_w * 0.12))
	_face_box.set_corner_radius_all(radius)
	_edge_box.set_corner_radius_all(radius)
	_face_box.border_color = Color(0.85, 0.8, 0.68)
	_face_box.set_border_width_all(max(1, int(tile_w * 0.025)))
	queue_redraw()


func tile_rect(i: int) -> Rect2:
	var s := board.slots[i]
	var p := origin + Vector2(s.x / 2.0 * tile_w, s.y / 2.0 * tile_h) - Vector2(depth, depth) * s.z
	return Rect2(p, Vector2(tile_w, tile_h))


func _process(delta: float) -> void:
	if _fading.is_empty() and _shake.is_empty():
		return
	for k in _fading.keys():
		_fading[k] -= delta * 4.0
		if _fading[k] <= 0.0:
			_fading.erase(k)
	for k in _shake.keys():
		_shake[k] -= delta * 3.0
		if _shake[k] <= 0.0:
			_shake.erase(k)
	queue_redraw()


func _draw() -> void:
	if board == null:
		return
	for i in _order:
		var alpha := 1.0
		if board.present[i] == 0:
			if not _fading.has(i):
				continue
			alpha = _fading[i]
		_draw_tile(i, alpha)


func _draw_tile(i: int, alpha: float) -> void:
	var r := tile_rect(i)
	if _shake.has(i):
		r.position.x += sin(_shake[i] * 40.0) * tile_w * 0.06 * _shake[i]
	var free := board.is_free(i)
	# Lateral (espessura) para baixo e para a direita.
	var side := Rect2(r.position + Vector2(depth, depth), r.size)
	_edge_box.bg_color = Color(EDGE_DARK, alpha)
	draw_style_box(_edge_box, side)
	_edge_box.bg_color = Color(EDGE, alpha)
	draw_style_box(_edge_box, Rect2(r.position + Vector2(depth, depth) * 0.55, r.size))
	# Face.
	var face := FACE
	if i == selected:
		face = FACE_SELECTED
	elif hint_pair.has(i):
		face = FACE_HINT
	_face_box.bg_color = Color(face, alpha)
	draw_style_box(_face_box, r)
	if alpha >= 1.0:
		_painter.paint(self, board.kinds[i], r.grow(-tile_w * 0.1))
	if dim_blocked and not free and board.present[i] == 1:
		_face_box.bg_color = Color(0.1, 0.12, 0.1, 0.28)
		draw_style_box(_face_box, r)


func tile_at(pos: Vector2) -> int:
	for k in range(_order.size() - 1, -1, -1):
		var i: int = _order[k]
		if board.present[i] == 1 and tile_rect(i).has_point(pos):
			return i
	return -1


const MAX_ZOOM := 2.6
const TAP_SLOP := 14.0

var zoom := 1.0
var _area := Rect2()
var _touches := {}
var _press_pos := Vector2.ZERO
var _dragged := false
var _pinch_dist := 0.0


func set_area(area: Rect2) -> void:
	_area = area
	fit(area)
	reset_zoom()


func reset_zoom() -> void:
	zoom = 1.0
	scale = Vector2.ONE
	position = Vector2.ZERO


func _zoom_at(screen_pos: Vector2, factor: float) -> void:
	var new_zoom: float = clamp(zoom * factor, 1.0, MAX_ZOOM)
	var local := (screen_pos - position) / zoom
	zoom = new_zoom
	scale = Vector2(zoom, zoom)
	position = screen_pos - local * zoom
	_clamp_pan()


func _clamp_pan() -> void:
	if zoom <= 1.0:
		position = Vector2.ZERO
		return
	# O tabuleiro (área * zoom) precisa continuar cobrindo a área visível.
	var min_pos := _area.end - _area.end * zoom
	var max_pos := _area.position - _area.position * zoom
	position.x = clamp(position.x, min_pos.x, max_pos.x)
	position.y = clamp(position.y, min_pos.y, max_pos.y)


func _unhandled_input(event: InputEvent) -> void:
	if board == null:
		return
	if event is InputEventScreenTouch:
		if event.pressed:
			_touches[event.index] = event.position
			if _touches.size() == 1:
				_press_pos = event.position
				_dragged = false
			elif _touches.size() == 2:
				_dragged = true
				var pts := _touches.values()
				_pinch_dist = pts[0].distance_to(pts[1])
		else:
			var was_single := _touches.size() == 1
			_touches.erase(event.index)
			if was_single and not _dragged and _area.has_point(event.position):
				var i := tile_at(to_local(event.position))
				if i >= 0:
					tap(i)
		get_viewport().set_input_as_handled()
	elif event is InputEventScreenDrag:
		_touches[event.index] = event.position
		if _touches.size() >= 2:
			var pts := _touches.values()
			var d: float = pts[0].distance_to(pts[1])
			if _pinch_dist > 0.0:
				_zoom_at((pts[0] + pts[1]) / 2.0, d / _pinch_dist)
			_pinch_dist = d
		elif event.position.distance_to(_press_pos) > TAP_SLOP or _dragged:
			_dragged = true
			if zoom > 1.0:
				position += event.relative
				_clamp_pan()
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			_zoom_at(event.position, 1.1)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_zoom_at(event.position, 1.0 / 1.1)


func tap(i: int) -> void:
	if not board.is_free(i):
		_shake[i] = 1.0
		queue_redraw()
		return
	if selected == -1:
		selected = i
	elif selected == i:
		selected = -1
	elif board.can_pair(selected, i):
		var a := selected
		board.remove_pair(a, i)
		_fading[a] = 1.0
		_fading[i] = 1.0
		selected = -1
		hint_pair = []
		pair_removed.emit(a, i)
	else:
		selected = i
	selection_changed.emit()
	queue_redraw()


func show_hint(pair: Array) -> void:
	selected = -1
	hint_pair = pair
	queue_redraw()
