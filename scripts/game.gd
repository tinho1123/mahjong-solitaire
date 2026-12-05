extends Node2D
## Tela da partida: tabuleiro, barra superior, botões e mensagens.

const SAVE_PATH := "user://partida.json"
const SHUFFLES_PER_GAME := 3
const COMBO_WINDOW := 3.0
const BG := Color(0.07, 0.24, 0.17)
const PANEL := Color(0.04, 0.16, 0.11, 0.92)
const ACCENT := Color(0.95, 0.75, 0.3)

var board := Board.new()
var view := BoardView.new()

var seconds := 0.0
var score := 0
var combo := 0
var last_pair_time := -100.0
var hints_used := 0
var undos_used := 0
var shuffles_left := SHUFFLES_PER_GAME
var finished := false

var _lbl_tiles: Label
var _lbl_time: Label
var _lbl_score: Label
var _btn_shuffle: Button
var _top: PanelContainer
var _bottom: PanelContainer
var _overlay: PanelContainer
var _overlay_title: Label
var _overlay_text: Label
var _overlay_buttons: HBoxContainer
var _save_timer := 0.0


func _ready() -> void:
	RenderingServer.set_default_clear_color(BG)
	board.setup(Layouts.turtle())
	add_child(view)
	view.pair_removed.connect(_on_pair_removed)
	_build_ui()
	get_viewport().size_changed.connect(_layout)
	if not _load():
		_new_game()
	_layout()


# ---------- Partida ----------

func _new_game() -> void:
	board.new_game(randi())
	seconds = 0.0
	score = 0
	combo = 0
	last_pair_time = -100.0
	hints_used = 0
	undos_used = 0
	shuffles_left = SHUFFLES_PER_GAME
	finished = false
	view.set_board(board)
	_hide_overlay()
	_refresh()
	_save()


func _process(delta: float) -> void:
	if finished or _overlay.visible:
		return
	seconds += delta
	_lbl_time.text = "Tempo  %s" % _fmt_time(seconds)
	_save_timer += delta
	if _save_timer > 5.0:
		_save_timer = 0.0
		_save()


func _on_pair_removed(_a: int, _b: int) -> void:
	if seconds - last_pair_time <= COMBO_WINDOW:
		combo += 1
	else:
		combo = 0
	last_pair_time = seconds
	score += 10 + min(combo, 10) * 5
	_refresh()
	if board.is_won():
		_win()
	elif not board.has_moves():
		_stuck()
	_save()


func _win() -> void:
	finished = true
	var time_bonus := int(max(0.0, 900.0 - seconds))
	score += time_bonus
	var aids := hints_used + undos_used + (SHUFFLES_PER_GAME - shuffles_left)
	var stars := 3 if aids == 0 else 2 if aids <= 3 else 1
	_refresh()
	_show_overlay("Você venceu!", "%s\nTempo %s · %d pontos\nBônus de tempo: %d" % [
		"★".repeat(stars) + "☆".repeat(3 - stars), _fmt_time(seconds), score, time_bonus],
		[["Novo jogo", _new_game]])
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH))


func _stuck() -> void:
	if shuffles_left > 0:
		_show_overlay("Sem jogadas", "Não há pares livres.\nEmbaralhar mantém o jogo solucionável.",
			[["Embaralhar", _on_shuffle], ["Desfazer", _on_undo], ["Novo jogo", _new_game]])
	else:
		_show_overlay("Fim de jogo", "Não há pares livres e os embaralhamentos acabaram.",
			[["Desfazer", _on_undo], ["Novo jogo", _new_game]])


func _on_hint() -> void:
	_hide_overlay()
	var p := board.hint()
	if p.is_empty():
		_stuck()
		return
	hints_used += 1
	view.show_hint(p)


func _on_undo() -> void:
	_hide_overlay()
	if board.undo().is_empty():
		return
	undos_used += 1
	finished = false
	score = max(0, score - 10)
	combo = 0
	view.clear_marks()
	_refresh()
	_save()


func _on_shuffle() -> void:
	_hide_overlay()
	if shuffles_left <= 0:
		return
	if board.shuffle_remaining():
		shuffles_left -= 1
		view.clear_marks()
		_refresh()
		_save()
		if not board.has_moves():
			_stuck()
	else:
		_show_overlay("Sem solução", "As peças restantes não podem ser resolvidas.\nDesfaça algumas jogadas ou comece outro jogo.",
			[["Desfazer", _on_undo], ["Novo jogo", _new_game]])


func _on_new() -> void:
	if board.remaining() == board.size() or finished:
		_new_game()
		return
	_show_overlay("Novo jogo?", "A partida atual será perdida.",
		[["Começar", _new_game], ["Continuar", _hide_overlay]])


# ---------- Persistência ----------

func _save() -> void:
	if finished:
		return
	var data := {
		"seed": board.seed_used,
		"kinds": Array(board.kinds),
		"present": Array(board.present),
		"history": board.history,
		"seconds": seconds,
		"score": score,
		"hints": hints_used,
		"undos": undos_used,
		"shuffles_left": shuffles_left,
	}
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(data))


func _load() -> bool:
	if not FileAccess.file_exists(SAVE_PATH):
		return false
	var data = JSON.parse_string(FileAccess.get_file_as_string(SAVE_PATH))
	if typeof(data) != TYPE_DICTIONARY or data.get("kinds", []).size() != board.size():
		return false
	board.seed_used = int(data["seed"])
	board.kinds = PackedInt32Array(data["kinds"])
	board.present = PackedByteArray(data["present"])
	board.history = []
	for p in data["history"]:
		board.history.append([int(p[0]), int(p[1])])
	seconds = float(data["seconds"])
	score = int(data["score"])
	hints_used = int(data["hints"])
	undos_used = int(data["undos"])
	shuffles_left = int(data["shuffles_left"])
	view.set_board(board)
	_refresh()
	if board.is_won():
		return false
	if not board.has_moves():
		_stuck.call_deferred()
	return true


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_WM_CLOSE_REQUEST \
			or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_save()


# ---------- Interface ----------

func _refresh() -> void:
	_lbl_tiles.text = "Peças  %d" % board.remaining()
	_lbl_score.text = "Pontos  %d" % score
	_lbl_time.text = "Tempo  %s" % _fmt_time(seconds)
	_btn_shuffle.text = "Embaralhar (%d)" % shuffles_left
	_btn_shuffle.disabled = shuffles_left <= 0


func _fmt_time(t: float) -> String:
	var s := int(t)
	return "%02d:%02d" % [s / 60, s % 60]


func _panel_style(color: Color, radius: int) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = color
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = 16
	sb.content_margin_right = 16
	sb.content_margin_top = 12
	sb.content_margin_bottom = 12
	return sb


func _make_theme() -> Theme:
	var t := Theme.new()
	t.default_font_size = 26
	var normal := _panel_style(Color(0.13, 0.36, 0.26), 14)
	var hover := _panel_style(Color(0.17, 0.44, 0.32), 14)
	var pressed := _panel_style(Color(0.09, 0.28, 0.2), 14)
	var disabled := _panel_style(Color(0.1, 0.22, 0.17), 14)
	t.set_stylebox("normal", "Button", normal)
	t.set_stylebox("hover", "Button", hover)
	t.set_stylebox("pressed", "Button", pressed)
	t.set_stylebox("disabled", "Button", disabled)
	t.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	t.set_color("font_color", "Button", Color(0.96, 0.94, 0.86))
	t.set_color("font_disabled_color", "Button", Color(0.55, 0.6, 0.55))
	t.set_color("font_color", "Label", Color(0.96, 0.94, 0.86))
	return t


func _build_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = _make_theme()
	layer.add_child(root)

	_top = PanelContainer.new()
	_top.add_theme_stylebox_override("panel", _panel_style(PANEL, 0))
	_top.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	root.add_child(_top)
	var top_row := HBoxContainer.new()
	top_row.alignment = BoxContainer.ALIGNMENT_CENTER
	top_row.add_theme_constant_override("separation", 36)
	_top.add_child(top_row)
	_lbl_tiles = Label.new()
	_lbl_time = Label.new()
	_lbl_score = Label.new()
	for l in [_lbl_tiles, _lbl_time, _lbl_score]:
		top_row.add_child(l)

	_bottom = PanelContainer.new()
	_bottom.add_theme_stylebox_override("panel", _panel_style(PANEL, 0))
	_bottom.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_bottom.grow_vertical = Control.GROW_DIRECTION_BEGIN
	root.add_child(_bottom)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 10)
	_bottom.add_child(row)
	var buttons := [["Novo", _on_new], ["Dica", _on_hint], ["Desfazer", _on_undo], ["Embaralhar", _on_shuffle]]
	for spec in buttons:
		var b := Button.new()
		b.text = spec[0]
		b.custom_minimum_size = Vector2(0, 76)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(spec[1])
		row.add_child(b)
		if spec[0] == "Embaralhar":
			_btn_shuffle = b

	_overlay = PanelContainer.new()
	_overlay.add_theme_stylebox_override("panel", _panel_style(Color(0.05, 0.12, 0.09, 0.96), 24))
	_overlay.set_anchors_preset(Control.PRESET_TOP_LEFT)
	root.add_child(_overlay)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 22)
	_overlay.add_child(box)
	_overlay_title = Label.new()
	_overlay_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_overlay_title.add_theme_font_size_override("font_size", 44)
	_overlay_title.add_theme_color_override("font_color", ACCENT)
	box.add_child(_overlay_title)
	_overlay_text = Label.new()
	_overlay_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_overlay_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_overlay_text.custom_minimum_size = Vector2(520, 0)
	box.add_child(_overlay_text)
	_overlay_buttons = HBoxContainer.new()
	_overlay_buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	_overlay_buttons.add_theme_constant_override("separation", 12)
	box.add_child(_overlay_buttons)
	_overlay.visible = false


func _show_overlay(title: String, text: String, actions: Array) -> void:
	_overlay_title.text = title
	_overlay_text.text = text
	for c in _overlay_buttons.get_children():
		c.queue_free()
	for a in actions:
		var b := Button.new()
		b.text = a[0]
		b.custom_minimum_size = Vector2(150, 72)
		b.pressed.connect(a[1])
		_overlay_buttons.add_child(b)
	_overlay.visible = true
	_center_overlay.call_deferred()


func _center_overlay() -> void:
	_overlay.reset_size()
	_overlay.position = (get_viewport_rect().size - _overlay.size) / 2.0


func _hide_overlay() -> void:
	_overlay.visible = false


func _layout() -> void:
	var vp := get_viewport_rect().size
	var safe := DisplayServer.get_display_safe_area()
	var win := DisplayServer.window_get_size()
	var top_inset := 0.0
	var bottom_inset := 0.0
	if win.y > 0 and safe.size.y > 0:
		var k := vp.y / float(win.y)
		top_inset = safe.position.y * k
		bottom_inset = (win.y - safe.end.y) * k
	_top.get_theme_stylebox("panel").content_margin_top = 14 + top_inset
	_bottom.get_theme_stylebox("panel").content_margin_bottom = 14 + bottom_inset
	_top.reset_size()
	_bottom.reset_size()
	_top.position = Vector2.ZERO
	_top.size.x = vp.x
	_bottom.size.x = vp.x
	_bottom.position = Vector2(0, vp.y - _bottom.size.y)
	var margin := 14.0
	var area := Rect2(margin, _top.size.y + margin, vp.x - margin * 2, vp.y - _top.size.y - _bottom.size.y - margin * 2)
	view.set_area(area)
	if _overlay.visible:
		_center_overlay.call_deferred()
