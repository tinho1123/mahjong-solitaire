extends Node2D
## Tela principal: partida, menu inicial, modos de jogo e configurações.

const SAVE_PATH := "user://partida.json"
const SHUFFLES_PER_GAME := 3
const COMBO_WINDOW := 3.0
const ACCENT := Color(0.97, 0.78, 0.33)
const TEXT := Color(0.96, 0.94, 0.86)
const QUIET := Color(0.75, 0.78, 0.72)

var settings := Settings.new()
var stats := Stats.new()
var board := Board.new()
var view := BoardView3D.new()
var sfx := Sfx.new()

# Partida atual
var mode := "livre"          # livre | nivel | diario
var layout_id := "tartaruga"
var level := 0
var daily_date := ""
var seconds := 0.0
var score := 0
var combo := 0
var last_pair_time := -100.0
var hints_used := 0
var undos_used := 0
var shuffles_left := SHUFFLES_PER_GAME
var finished := false
var has_game := false
var golden_mode := false

# Medição de desempenho para a qualidade automática.
const PERF_SAMPLE_SECONDS := 8.0
const PERF_MIN_FPS := 42.0
var _perf_time := 0.0
var _perf_frames := 0

var _layer: CanvasLayer
var _root: Control
var _top: PanelContainer
var _bottom: PanelContainer
var _lbl_mode: Label
var _lbl_tiles: Label
var _lbl_time: Label
var _lbl_score: Label
var _btn_shuffle: Button
var _panel: PanelContainer
var _panel_title: Label
var _panel_body: VBoxContainer
var _save_timer := 0.0
var _tutorial_step := 0


func _ready() -> void:
	settings.load_file()
	stats.load_file()
	add_child(sfx)
	sfx.sound_on = settings.sound
	add_child(view)
	view.dim_blocked = settings.dim_blocked
	view.set_quality(settings.high_quality())
	view.pair_removed.connect(_on_pair_removed)
	view.selection_changed.connect(func(): sfx.play("select"))
	view.blocked_tap.connect(func(): sfx.play("invalid"))
	_build_ui()
	get_viewport().size_changed.connect(_layout)
	await view.apply_theme(settings.tile_set, settings.table, settings.show_numbers)
	sfx.set_music(settings.music)
	if not _load():
		_setup_game("livre", settings.layout, 0, "", randi())
		has_game = false
	_layout()
	_show_home()


# ---------- Partida ----------

func _setup_game(new_mode: String, new_layout: String, new_level: int, date: String, game_seed: int,
		difficulty := -1.0, golden := false) -> void:
	mode = new_mode
	layout_id = new_layout
	level = new_level
	daily_date = date
	golden_mode = golden
	board.setup(Layouts.get_slots(layout_id))
	if difficulty >= 0.0:
		board.new_game_with_difficulty(game_seed, difficulty)
	else:
		board.new_game(game_seed)
	if golden:
		board.mark_golden(4)
	seconds = 0.0
	score = 0
	combo = 0
	last_pair_time = -100.0
	hints_used = 0
	undos_used = 0
	shuffles_left = SHUFFLES_PER_GAME
	finished = false
	view.set_board(board)
	_refresh()


func _start(new_mode: String, new_layout: String, new_level := 0, date := "", game_seed := -1,
		difficulty := -1.0, golden := false) -> void:
	if game_seed < 0:
		game_seed = randi()
	if difficulty >= 0.0:
		_message("Preparando...", "Montando o tabuleiro do nível.", [])
		await get_tree().process_frame
		await get_tree().process_frame
	_setup_game(new_mode, new_layout, new_level, date, game_seed, difficulty, golden)
	_perf_time = 0.0
	_perf_frames = 0
	has_game = true
	stats.played += 1
	stats.save_file()
	if new_mode == "livre":
		settings.layout = new_layout
		settings.save_file()
	_close_panel()
	_layout()
	_save()
	if not settings.tutorial_done:
		_show_tutorial()


func _start_daily() -> void:
	var d := Stats.today()
	_start("diario", Stats.daily_layout(d), 0, d, Stats.daily_seed(d), -1.0, Stats.daily_golden(d))


func _start_level(n: int) -> void:
	_start("nivel", Stats.level_layout(n), n, "", Stats.level_seed(n), Stats.level_difficulty(n))


func _process(delta: float) -> void:
	if finished or not has_game or _panel.visible:
		return
	_measure_performance(delta)
	seconds += delta
	if settings.timer:
		_lbl_time.text = "Tempo  %s" % _fmt_time(seconds)
	_save_timer += delta
	if _save_timer > 5.0:
		_save_timer = 0.0
		_save()


## Nas primeiras jogadas, mede o FPS. No modo automático, se o aparelho
## não aguentar, desliga sombras e antisserrilhado uma única vez.
func _measure_performance(delta: float) -> void:
	if settings.quality != "auto" or settings.auto_low or _perf_time >= PERF_SAMPLE_SECONDS:
		return
	_perf_time += delta
	_perf_frames += 1
	if _perf_time >= PERF_SAMPLE_SECONDS:
		var fps := _perf_frames / _perf_time
		if fps < PERF_MIN_FPS:
			settings.auto_low = true
			settings.save_file()
			view.set_quality(false)
			_toast("Gráficos ajustados para deixar o jogo mais fluido")


func _on_pair_removed(a: int, b: int) -> void:
	sfx.play("match")
	if seconds - last_pair_time <= COMBO_WINDOW:
		combo += 1
	else:
		combo = 0
	last_pair_time = seconds
	var gained: int = 10 + min(combo, 10) * 5
	var golden_hit := board.golden[a] == 1 or board.golden[b] == 1
	if golden_hit:
		gained += 50
	score += gained
	var where := (view.screen_pos(a) + view.screen_pos(b)) / 2.0
	var text := "+%d" % gained
	if combo > 0:
		text += "  Combo x%d" % (combo + 1)
	_float_text(text, where, Color(1.0, 0.85, 0.35) if golden_hit or combo > 0 else TEXT)
	_refresh()
	if board.is_won() or (golden_mode and board.golden_remaining() == 0):
		_win()
	elif not board.has_moves():
		_stuck()
	_save()


func _stars() -> int:
	var aids := hints_used + undos_used + (SHUFFLES_PER_GAME - shuffles_left)
	return 3 if aids == 0 else 2 if aids <= 3 else 1


func _win() -> void:
	finished = true
	var bonus := 0
	if settings.timer:
		bonus = int(max(0.0, 900.0 - seconds))
		score += bonus
	var stars := _stars()
	if not golden_mode:
		stats.record_win(layout_id, seconds)
	else:
		stats.won += 1
	var title := "Você venceu!"
	var actions: Array = []
	match mode:
		"nivel":
			stats.record_level(level, stars)
			title = "Nível %d concluído!" % level
			if level < Stats.LEVEL_COUNT:
				actions.append(["Próximo nível", _start_level.bind(level + 1)])
			actions.append(["Níveis", _show_levels])
		"diario":
			stats.record_daily(daily_date, stars)
			title = "Desafio do dia concluído!"
			if golden_mode:
				title = "Peças douradas encontradas!"
			actions.append(["Menu", _show_home])
		_:
			actions.append(["Jogar de novo", _start.bind("livre", layout_id)])
			actions.append(["Menu", _show_home])
	stats.save_file()
	_refresh()
	sfx.play("win")
	_confetti()
	var lines := ["★".repeat(stars) + "☆".repeat(3 - stars), "%d pontos · %s" % [score, _fmt_time(seconds)]]
	if bonus > 0:
		lines.append("Bônus de tempo: %d" % bonus)
	if mode == "diario":
		lines.append("Sequência: %d dia(s)" % stats.current_streak())
	_message(title, "\n".join(lines), actions)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH))
	has_game = false


func _stuck() -> void:
	if shuffles_left > 0:
		_message("Sem jogadas", "Não há pares livres. Embaralhar mantém o jogo solucionável.",
			[["Embaralhar", _on_shuffle], ["Desfazer", _on_undo]])
	else:
		_message("Fim de jogo", "Não há pares livres e os embaralhamentos acabaram.",
			[["Desfazer", _on_undo], ["Reiniciar", _restart], ["Menu", _show_home]])


func _restart() -> void:
	match mode:
		"nivel":
			_start_level(level)
		"diario":
			_start_daily()
		_:
			_start("livre", layout_id)


func _on_hint() -> void:
	if not has_game:
		return
	var p := board.hint()
	if p.is_empty():
		_stuck()
		return
	hints_used += 1
	sfx.play("select")
	view.show_hint(p)


func _on_undo() -> void:
	_close_panel()
	if board.undo().is_empty():
		return
	sfx.play("undo")
	undos_used += 1
	finished = false
	has_game = true
	score = max(0, score - 10)
	combo = 0
	view.clear_marks()
	_refresh()
	_save()


func _on_shuffle() -> void:
	_close_panel()
	if shuffles_left <= 0 or not has_game:
		return
	if board.shuffle_remaining():
		shuffles_left -= 1
		sfx.play("shuffle")
		view.clear_marks()
		_refresh()
		_save()
		if not board.has_moves():
			_stuck()
	else:
		_message("Sem solução", "As peças restantes não têm solução. Desfaça algumas jogadas ou reinicie.",
			[["Desfazer", _on_undo], ["Reiniciar", _restart]])


# ---------- Persistência ----------

func _save() -> void:
	if finished or not has_game:
		return
	var data := {
		"mode": mode, "layout": layout_id, "level": level, "date": daily_date,
		"seed": board.seed_used,
		"kinds": Array(board.kinds), "present": Array(board.present),
		"history": board.history, "redo": board.redo_stack,
		"golden": Array(board.golden), "golden_mode": golden_mode,
		"seconds": seconds, "score": score,
		"hints": hints_used, "undos": undos_used, "shuffles_left": shuffles_left,
	}
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(data))


func _load() -> bool:
	if not FileAccess.file_exists(SAVE_PATH):
		return false
	var data = JSON.parse_string(FileAccess.get_file_as_string(SAVE_PATH))
	if typeof(data) != TYPE_DICTIONARY or not data.has("layout"):
		return false
	if not Layouts.IDS.has(data["layout"]):
		return false
	mode = data["mode"]
	layout_id = data["layout"]
	level = int(data["level"])
	daily_date = data["date"]
	board.setup(Layouts.get_slots(layout_id))
	if data["kinds"].size() != board.size():
		return false
	board.seed_used = int(data["seed"])
	board.kinds = PackedInt32Array(data["kinds"])
	board.present = PackedByteArray(data["present"])
	board.history = []
	for p in data["history"]:
		board.history.append([int(p[0]), int(p[1])])
	board.redo_stack = []
	for p in data.get("redo", []):
		board.redo_stack.append([int(p[0]), int(p[1])])
	golden_mode = data.get("golden_mode", false)
	var g: Array = data.get("golden", [])
	if g.size() == board.size():
		board.golden = PackedByteArray(g)
	seconds = float(data["seconds"])
	score = int(data["score"])
	hints_used = int(data["hints"])
	undos_used = int(data["undos"])
	shuffles_left = int(data["shuffles_left"])
	finished = false
	view.set_board(board)
	_refresh()
	has_game = not board.is_won()
	return has_game


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_WM_CLOSE_REQUEST \
			or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_save()


# ---------- HUD ----------

func _mode_text() -> String:
	match mode:
		"nivel":
			return "Nível %d" % level
		"diario":
			if golden_mode:
				return "Peças Douradas · faltam %d de %d" % [board.golden_remaining(), board.golden_total()]
			return "Desafio do dia"
	return Layouts.display_name(layout_id)


func _refresh() -> void:
	if _lbl_tiles == null:
		return
	_lbl_mode.text = _mode_text()
	_lbl_tiles.text = "Peças %d" % board.remaining()
	_lbl_score.text = "Pontos %d" % score
	_lbl_time.visible = settings.timer
	_lbl_time.text = "Tempo %s" % _fmt_time(seconds)
	_btn_shuffle.text = "Embaralhar (%d)" % shuffles_left
	_btn_shuffle.disabled = shuffles_left <= 0


func _fmt_time(t: float) -> String:
	var s := int(t)
	return "%02d:%02d" % [s / 60, s % 60]


func _box(color: Color, radius: int, margin := 14) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = color
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = margin + 4
	sb.content_margin_right = margin + 4
	sb.content_margin_top = margin
	sb.content_margin_bottom = margin
	return sb


func _make_theme() -> Theme:
	var tb := Themes.table(settings.table)
	var base: Color = tb["button"]
	var t := Theme.new()
	t.default_font_size = 26
	t.set_stylebox("normal", "Button", _box(base, 14, 10))
	t.set_stylebox("hover", "Button", _box(base.lightened(0.1), 14, 10))
	t.set_stylebox("pressed", "Button", _box(base.darkened(0.2), 14, 10))
	t.set_stylebox("disabled", "Button", _box(base.darkened(0.4), 14, 10))
	t.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	t.set_color("font_color", "Button", TEXT)
	t.set_color("font_hover_color", "Button", TEXT)
	t.set_color("font_pressed_color", "Button", TEXT)
	t.set_color("font_disabled_color", "Button", Color(TEXT, 0.4))
	t.set_color("font_color", "Label", TEXT)
	return t


func _apply_hud_theme() -> void:
	var tb := Themes.table(settings.table)
	_root.theme = _make_theme()
	_top.add_theme_stylebox_override("panel", _box(tb["panel"], 0))
	_bottom.add_theme_stylebox_override("panel", _box(tb["panel"], 0))
	_panel.add_theme_stylebox_override("panel", _box(Color(tb["panel"], 0.97), 26, 26))
	_layout()


func _button(text: String, cb: Callable, parent: Control, height := 76) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, height)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.pressed.connect(cb)
	parent.add_child(b)
	return b


func _build_ui() -> void:
	var layer := CanvasLayer.new()
	_layer = layer
	add_child(layer)
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_root)

	_top = PanelContainer.new()
	_root.add_child(_top)
	var top_row := HBoxContainer.new()
	top_row.add_theme_constant_override("separation", 18)
	_top.add_child(top_row)
	var menu := Button.new()
	menu.text = "Menu"
	menu.custom_minimum_size = Vector2(110, 60)
	menu.pressed.connect(_show_home)
	top_row.add_child(menu)
	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.add_theme_constant_override("separation", 0)
	top_row.add_child(info)
	_lbl_mode = Label.new()
	_lbl_mode.add_theme_color_override("font_color", ACCENT)
	_lbl_mode.add_theme_font_size_override("font_size", 22)
	info.add_child(_lbl_mode)
	var stats_row := HBoxContainer.new()
	stats_row.add_theme_constant_override("separation", 22)
	info.add_child(stats_row)
	_lbl_tiles = Label.new()
	_lbl_time = Label.new()
	_lbl_score = Label.new()
	for l in [_lbl_tiles, _lbl_time, _lbl_score]:
		l.add_theme_font_size_override("font_size", 24)
		stats_row.add_child(l)

	_bottom = PanelContainer.new()
	_root.add_child(_bottom)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	_bottom.add_child(row)
	_button("Dica", _on_hint, row)
	_button("Desfazer", _on_undo, row)
	_btn_shuffle = _button("Embaralhar", _on_shuffle, row)

	_panel = PanelContainer.new()
	_root.add_child(_panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 18)
	_panel.add_child(box)
	_panel_title = Label.new()
	_panel_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_panel_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_panel_title.add_theme_font_size_override("font_size", 42)
	_panel_title.add_theme_color_override("font_color", ACCENT)
	box.add_child(_panel_title)
	_panel_body = VBoxContainer.new()
	_panel_body.add_theme_constant_override("separation", 12)
	box.add_child(_panel_body)
	_panel.visible = false
	_apply_hud_theme()


# ---------- Painéis ----------

func _open_panel(title: String) -> VBoxContainer:
	_panel_title.text = title
	_panel_title.custom_minimum_size = Vector2(_text_width(), 0)
	for c in _panel_body.get_children():
		_panel_body.remove_child(c)
		c.queue_free()
	_panel.visible = true
	_center_panel.call_deferred()
	return _panel_body


func _close_panel() -> void:
	_panel.visible = false


func _label(text: String, parent: Control, color := TEXT, size := 26) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_color_override("font_color", color)
	l.add_theme_font_size_override("font_size", size)
	l.custom_minimum_size = Vector2(_text_width(), 0)
	parent.add_child(l)
	return l


func _text_width() -> float:
	return min(620.0, get_viewport_rect().size.x - 40.0) - 60.0


func _message(title: String, text: String, actions: Array) -> void:
	var body := _open_panel(title)
	_label(text, body)
	for a in actions:
		_button(a[0], a[1], body)


func _show_home() -> void:
	_save()
	var body := _open_panel("Mahjong Solitaire")
	var today := Stats.today()
	var daily := "Desafio do dia ✓" if stats.daily_done.has(today) else "Desafio do dia"
	var streak := stats.current_streak()
	if streak > 0:
		_label("Sequência de desafios: %d dia(s)" % streak, body, QUIET, 22)
	if has_game:
		_button("Continuar · %s" % _mode_text(), _close_panel, body)
		if board.history.size() + board.redo_stack.size() > 0:
			_button("Voltar no tempo", _show_rewind, body, 64)
	_button("Novo jogo", _show_layouts, body)
	_button(daily, _start_daily, body)
	_button("Níveis · %d/%d" % [stats.level_stars.size(), Stats.LEVEL_COUNT], _show_levels, body)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	body.add_child(row)
	_button("Estatísticas", _show_stats, row)
	_button("Ajustes", _show_settings, row)


func _show_layouts() -> void:
	var body := _open_panel("Escolha o layout")
	for id in Layouts.IDS:
		var t := Layouts.display_name(id)
		if stats.best_time.has(id):
			t += " · recorde %s" % _fmt_time(stats.best_time[id])
		_button(t, _start.bind("livre", id), body)
	_button("Voltar", _show_home, body, 64)


func _show_levels() -> void:
	var body := _open_panel("Níveis")
	_label("%d estrelas de %d" % [stats.total_stars(), Stats.LEVEL_COUNT * 3], body, QUIET, 22)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(0, get_viewport_rect().size.y * 0.5)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body.add_child(scroll)
	var grid := GridContainer.new()
	grid.columns = 5
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	scroll.add_child(grid)
	var unlocked := stats.highest_unlocked_level()
	for n in range(1, Stats.LEVEL_COUNT + 1):
		var stars: int = stats.level_stars.get(n, 0)
		var text := "%d\n%s" % [n, "★".repeat(stars) + "☆".repeat(3 - stars)] if n <= unlocked else "%d\n—" % n
		var b := _button(text, _start_level.bind(n), grid, 96)
		b.add_theme_font_size_override("font_size", 22)
		b.disabled = n > unlocked
	_button("Voltar", _show_home, body, 64)
	(func(): scroll.scroll_vertical = max(0, (unlocked - 1) / 5 * 106 - 100)).call_deferred()


func _show_stats() -> void:
	var body := _open_panel("Estatísticas")
	var rate := 0 if stats.played == 0 else int(round(100.0 * stats.won / stats.played))
	var lines := [
		"Partidas: %d" % stats.played,
		"Vitórias: %d (%d%%)" % [stats.won, rate],
		"Desafios do dia: %d" % stats.daily_done.size(),
		"Sequência atual: %d · recorde: %d" % [stats.current_streak(), stats.best_streak],
		"Níveis concluídos: %d · estrelas: %d" % [stats.level_stars.size(), stats.total_stars()],
	]
	for id in Layouts.IDS:
		if stats.best_time.has(id):
			lines.append("Recorde %s: %s" % [Layouts.display_name(id), _fmt_time(stats.best_time[id])])
	_label("\n".join(lines), body)
	_button("Voltar", _show_home, body, 64)


func _onoff(v: bool) -> String:
	return "Ligado" if v else "Desligado"


func _show_settings() -> void:
	var body := _open_panel("Ajustes")
	_button("Peças: %s" % Themes.tile_set(settings.tile_set)["name"], _cycle_tile_set, body)
	_button("Mesa: %s" % Themes.table(settings.table)["name"], _cycle_table, body)
	_button("Números nas peças: %s" % _onoff(settings.show_numbers), _toggle.bind("show_numbers"), body)
	_button("Escurecer bloqueadas: %s" % _onoff(settings.dim_blocked), _toggle.bind("dim_blocked"), body)
	_button("Sons: %s" % _onoff(settings.sound), _toggle.bind("sound"), body)
	_button("Música: %s" % _onoff(settings.music), _toggle.bind("music"), body)
	_button("Cronômetro: %s" % _onoff(settings.timer), _toggle.bind("timer"), body)
	var q: String = {"auto": "Automático", "alta": "Alta", "baixa": "Baixa"}[settings.quality]
	if settings.quality == "auto":
		q += " (baixa)" if settings.auto_low else " (alta)"
	_button("Gráficos: %s" % q, _cycle_quality, body)
	_button("Como jogar", _show_tutorial, body, 64)
	_button("Voltar", _show_home, body, 64)


func _cycle_quality() -> void:
	settings.quality = Themes.next_id(["auto", "alta", "baixa"], settings.quality)
	if settings.quality == "auto":
		settings.auto_low = false
		_perf_time = 0.0
		_perf_frames = 0
	settings.save_file()
	view.set_quality(settings.high_quality())
	_show_settings()


func _show_rewind() -> void:
	var body := _open_panel("Voltar no tempo")
	var total := board.history.size() + board.redo_stack.size()
	var info := _label("", body)
	var slider := HSlider.new()
	slider.min_value = 0
	slider.max_value = total
	slider.step = 1
	slider.value = board.history.size()
	slider.custom_minimum_size = Vector2(_text_width(), 60)
	body.add_child(slider)
	var update := func(v: float):
		var target := int(v)
		var moved := false
		while board.history.size() > target:
			board.undo()
			moved = true
		while board.history.size() < target:
			board.redo()
		if moved:
			undos_used += 1
		info.text = "Jogada %d de %d · %d peças" % [board.history.size(), total, board.remaining()]
		view.clear_marks()
		_refresh()
	slider.value_changed.connect(update)
	update.call(slider.value)
	_button("Continuar daqui", _finish_rewind, body)


func _finish_rewind() -> void:
	_close_panel()
	sfx.play("undo")
	_save()


func _toast(text: String) -> void:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size", 22)
	l.add_theme_stylebox_override("normal", _box(Color(0, 0, 0, 0.75), 18, 12))
	var vp := get_viewport_rect().size
	l.custom_minimum_size = Vector2(min(560.0, vp.x - 60.0), 0)
	_root.add_child(l)
	l.reset_size()
	l.position = Vector2((vp.x - l.size.x) / 2.0, _top.size.y + 20)
	var tw := create_tween()
	tw.tween_interval(3.0)
	tw.tween_property(l, "modulate:a", 0.0, 0.6)
	tw.tween_callback(l.queue_free)


func _float_text(text: String, at: Vector2, color: Color) -> void:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", 30)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.7))
	l.add_theme_constant_override("outline_size", 8)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(l)
	l.reset_size()
	l.position = at - l.size / 2.0
	var tw := create_tween().set_parallel(true)
	tw.tween_property(l, "position:y", l.position.y - 90.0, 0.9).set_ease(Tween.EASE_OUT)
	tw.tween_property(l, "modulate:a", 0.0, 0.9).set_delay(0.3)
	tw.chain().tween_callback(l.queue_free)


func _confetti() -> void:
	var vp := get_viewport_rect().size
	var p := CPUParticles2D.new()
	p.one_shot = true
	p.emitting = false
	p.amount = 160 if view.high_quality else 60
	p.lifetime = 3.2
	p.explosiveness = 0.85
	p.position = Vector2(vp.x / 2.0, -20)
	p.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	p.emission_rect_extents = Vector2(vp.x / 2.0, 10)
	p.direction = Vector2.DOWN
	p.spread = 25.0
	p.gravity = Vector2(0, 420)
	p.initial_velocity_min = 120.0
	p.initial_velocity_max = 420.0
	p.angular_velocity_min = -360.0
	p.angular_velocity_max = 360.0
	p.scale_amount_min = 9.0
	p.scale_amount_max = 16.0
	var rainbow := Gradient.new()
	rainbow.offsets = PackedFloat32Array([0.0, 0.2, 0.4, 0.6, 0.8, 1.0])
	rainbow.colors = PackedColorArray([Color(0.95, 0.3, 0.3), Color(1.0, 0.75, 0.2), Color(0.35, 0.85, 0.4),
		Color(0.3, 0.65, 1.0), Color(0.7, 0.4, 0.95), Color(1.0, 0.5, 0.8)])
	p.color_initial_ramp = rainbow
	_layer.add_child(p)
	_layer.move_child(p, 0)
	p.emitting = true
	get_tree().create_timer(4.0).timeout.connect(p.queue_free)


func _cycle_tile_set() -> void:
	settings.tile_set = Themes.next_id(Themes.TILE_SET_IDS, settings.tile_set)
	settings.save_file()
	await view.apply_theme(settings.tile_set, settings.table, settings.show_numbers)
	_show_settings()


func _cycle_table() -> void:
	settings.table = Themes.next_id(Themes.TABLE_IDS, settings.table)
	settings.save_file()
	await view.apply_theme(settings.tile_set, settings.table, settings.show_numbers)
	_apply_hud_theme()
	_show_settings()


func _toggle(key: String) -> void:
	settings.set(key, not settings.get(key))
	settings.save_file()
	match key:
		"show_numbers":
			await view.apply_theme(settings.tile_set, settings.table, settings.show_numbers)
		"dim_blocked":
			view.dim_blocked = settings.dim_blocked
			view.refresh()
		"sound":
			sfx.sound_on = settings.sound
		"music":
			sfx.set_music(settings.music)
		"timer":
			_refresh()
	_show_settings()


const TUTORIAL := [
	["Como jogar", "Toque em duas peças iguais para removê-las. O objetivo é limpar o tabuleiro."],
	["Peças livres", "Só saem peças livres: sem nada em cima e com o lado esquerdo ou direito vazio. As bloqueadas ficam mais escuras."],
	["Ajudas", "Dica mostra um par, Desfazer volta jogadas e Embaralhar troca as peças mantendo o jogo solucionável. Use dois dedos para ampliar."],
]


func _show_tutorial() -> void:
	_tutorial_step = 0
	_tutorial_page()


func _tutorial_page() -> void:
	var step: Array = TUTORIAL[_tutorial_step]
	var body := _open_panel(step[0])
	_label(step[1], body)
	_label("%d de %d" % [_tutorial_step + 1, TUTORIAL.size()], body, QUIET, 20)
	var last := _tutorial_step == TUTORIAL.size() - 1
	_button("Começar" if last else "Próximo", _tutorial_next, body)


func _tutorial_next() -> void:
	_tutorial_step += 1
	if _tutorial_step >= TUTORIAL.size():
		settings.tutorial_done = true
		settings.save_file()
		_close_panel()
	else:
		_tutorial_page()


# ---------- Layout da tela ----------

func _center_panel() -> void:
	var vp := get_viewport_rect().size
	_panel.custom_minimum_size = Vector2(min(620.0, vp.x - 40.0), 0)
	_panel.reset_size()
	_panel.position = (vp - _panel.size) / 2.0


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
	_top.get_theme_stylebox("panel").content_margin_top = 12 + top_inset
	_bottom.get_theme_stylebox("panel").content_margin_bottom = 14 + bottom_inset
	_top.reset_size()
	_bottom.reset_size()
	_top.position = Vector2.ZERO
	_top.size.x = vp.x
	_bottom.size.x = vp.x
	_bottom.position = Vector2(0, vp.y - _bottom.size.y)
	var margin := 10.0
	var area := Rect2(margin, _top.size.y + margin, vp.x - margin * 2, vp.y - _top.size.y - _bottom.size.y - margin * 2)
	view.set_area(area)
	if _panel.visible:
		_center_panel.call_deferred()
