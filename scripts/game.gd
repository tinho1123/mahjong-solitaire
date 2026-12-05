extends Node2D
## Tela principal: partida, menus, desafios, calendário, conquistas,
## recompensas e ajustes. Todos os textos passam por I18n.

const SAVE_PATH := "user://partida.json"
const SHUFFLES_PER_GAME := 3
const COMBO_WINDOW := 3.0
const ACCENT := Color(0.97, 0.78, 0.33)
const TEXT := Color(0.96, 0.94, 0.86)
const QUIET := Color(0.75, 0.78, 0.72)
const GOOD := Color(0.55, 0.9, 0.55)
const MEDAL_COLORS := [Color(0, 0, 0, 0), Color(0.8, 0.5, 0.25), Color(0.8, 0.82, 0.88), Color(1.0, 0.8, 0.3)]

const PERF_SAMPLE_SECONDS := 8.0
const PERF_MIN_FPS := 42.0

var settings := Settings.new()
var stats := Stats.new()
var board := Board.new()
var view := BoardView3D.new()
var sfx := Sfx.new()

# Partida atual
var mode := "livre"          # livre | nivel | diario
var layout_id := "tartaruga"
var level := 0
var challenge := {}          # {date, k, type} no modo diário
var seconds := 0.0
var score := 0
var combo := 0
var last_pair_time := -100.0
var hints_used := 0
var undos_used := 0
var shuffles_left := SHUFFLES_PER_GAME
var finished := false
var has_game := false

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
var _btn_menu: Button
var _btn_hint: Button
var _btn_undo: Button
var _btn_shuffle: Button
var _panel: PanelContainer
var _panel_title: Label
var _panel_body: VBoxContainer
var _save_timer := 0.0
var _tutorial_step := 0
var _toasts := 0
var _cal_year := 0
var _cal_month := 0


func _ready() -> void:
	settings.load_file()
	stats.load_file()
	add_child(sfx)
	sfx.sound_on = settings.sound
	add_child(view)
	view.dim_blocked = settings.dim_blocked
	view.large_tiles = settings.large_tiles
	view.set_quality(settings.high_quality())
	view.pair_removed.connect(_on_pair_removed)
	view.selection_changed.connect(func():
		sfx.play("select")
		_buzz(12))
	view.blocked_tap.connect(func():
		sfx.play("invalid")
		_buzz(50))
	_build_ui()
	get_viewport().size_changed.connect(_layout)
	await view.apply_theme(settings.tile_set, settings.table, settings.show_numbers)
	_update_music()
	if not _load():
		_setup_game("livre", settings.layout, 0, {}, randi())
		has_game = false
	_layout()
	_show_home()


# ---------- Utilidades ----------

func _buzz(ms: int) -> void:
	if settings.vibrate:
		Input.vibrate_handheld(ms)


func _fs(size: int) -> int:
	return int(size * (1.22 if settings.big_text else 1.0))


func _update_music() -> void:
	var track := 1 if settings.table in ["noite", "templo"] else 0
	sfx.set_music(settings.music, track)


func _ctype() -> String:
	return challenge.get("type", "") if mode == "diario" else ""


func _golden_mode() -> bool:
	return _ctype() == "dourado"


func _no_aids() -> bool:
	return _ctype() == "sem_ajuda"


func _time_limit() -> float:
	return Stats.TIMED_MINUTES * 60.0 if _ctype() == "tempo" else 0.0


# ---------- Partida ----------

func _setup_game(new_mode: String, new_layout: String, new_level: int, ch: Dictionary, game_seed: int,
		difficulty := -1.0) -> void:
	mode = new_mode
	layout_id = new_layout
	level = new_level
	challenge = ch
	board.setup(Layouts.get_slots(layout_id))
	if difficulty >= 0.0:
		board.new_game_with_difficulty(game_seed, difficulty)
	else:
		board.new_game(game_seed)
	if _golden_mode():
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


func _start(new_mode: String, new_layout: String, new_level := 0, ch := {}, game_seed := -1,
		difficulty := -1.0) -> void:
	if game_seed < 0:
		game_seed = randi()
	if difficulty >= 0.0:
		_message(I18n.t("preparing"), I18n.t("preparing_text"), [])
		await get_tree().process_frame
		await get_tree().process_frame
	_setup_game(new_mode, new_layout, new_level, ch, game_seed, difficulty)
	has_game = true
	_perf_time = 0.0
	_perf_frames = 0
	stats.played += 1
	stats.save_file()
	if new_mode == "livre":
		settings.layout = new_layout
		settings.save_file()
	_close_panel()
	_layout()
	view.play_entry()
	sfx.play("shuffle")
	_save()
	if not settings.tutorial_done:
		_show_tutorial()


func _start_challenge(date: String, k: int) -> void:
	var c: Dictionary = Stats.challenges_for(date)[k]
	_start("diario", c["layout"], 0, {"date": date, "k": k, "type": c["type"]}, c["seed"])


func _start_level(n: int) -> void:
	_start("nivel", Stats.level_layout(n), n, {}, Stats.level_seed(n), Stats.level_difficulty(n))


func _process(delta: float) -> void:
	if finished or not has_game or _panel.visible:
		return
	_measure_performance(delta)
	seconds += delta
	var limit := _time_limit()
	if limit > 0.0:
		_lbl_time.text = I18n.t("left_fmt", [_fmt_time(max(0.0, limit - seconds))])
		if seconds >= limit:
			_time_up()
	elif settings.timer:
		_lbl_time.text = I18n.t("time_fmt", [_fmt_time(seconds)])
	_save_timer += delta
	if _save_timer > 5.0:
		_save_timer = 0.0
		_save()


## Nas primeiras jogadas, mede o FPS. No modo automático, se o aparelho
## não aguentar, reduz a qualidade gráfica uma única vez.
func _measure_performance(delta: float) -> void:
	if settings.quality != "auto" or settings.auto_low or _perf_time >= PERF_SAMPLE_SECONDS:
		return
	_perf_time += delta
	_perf_frames += 1
	if _perf_time >= PERF_SAMPLE_SECONDS and _perf_frames / _perf_time < PERF_MIN_FPS:
		settings.auto_low = true
		settings.save_file()
		view.set_quality(false)
		_toast(I18n.t("quality_lowered"))


func _on_pair_removed(a: int, b: int) -> void:
	sfx.play("match")
	_buzz(30)
	if seconds - last_pair_time <= COMBO_WINDOW:
		combo += 1
	else:
		combo = 0
	last_pair_time = seconds
	stats.max_combo = max(stats.max_combo, combo + 1)
	var gained: int = 10 + min(combo, 10) * 5
	var golden_hit := board.golden[a] == 1 or board.golden[b] == 1
	if golden_hit:
		gained += 50
	score += gained
	var where := (view.screen_pos(a) + view.screen_pos(b)) / 2.0
	var text := "+%d" % gained
	if combo > 0:
		text += "  " + I18n.t("combo_fmt", [combo + 1])
	if combo >= 2:
		view.camera_shake(0.18 + 0.03 * min(combo, 6))
	_float_text(text, where, ACCENT if golden_hit or combo > 0 else TEXT)
	_refresh()
	if board.is_won() or (_golden_mode() and board.golden_remaining() == 0):
		_win()
	elif not board.has_moves():
		_stuck()
	_save()


func _stars() -> int:
	var aids := hints_used + undos_used + (SHUFFLES_PER_GAME - shuffles_left)
	return 3 if aids == 0 else 2 if aids <= 3 else 1


func _win() -> void:
	finished = true
	var stars_before := stats.total_stars()
	var bonus := 0
	if settings.timer or _time_limit() > 0.0:
		bonus = int(max(0.0, 900.0 - seconds))
		score += bonus
	var stars := _stars()
	var aids := hints_used + undos_used + (SHUFFLES_PER_GAME - shuffles_left)
	var ctx := {"clean_win": aids == 0, "fast_win": seconds < 300.0 and board.is_won()}
	stats.record_win(layout_id, seconds)
	var title := I18n.t("you_won")
	var actions: Array = []
	match mode:
		"nivel":
			stats.record_level(level, stars)
			title = I18n.t("level_done_fmt", [level])
			if level < Stats.LEVEL_COUNT:
				actions.append([I18n.t("next_level"), _start_level.bind(level + 1)])
			actions.append([I18n.t("levels"), _show_levels])
		"diario":
			var date: String = challenge["date"]
			stats.record_daily(date, challenge["k"], stars)
			title = I18n.t("challenge_done")
			ctx["golden_win"] = _golden_mode()
			ctx["triple"] = stats.day_count(date) == 3
			var parts := date.split("-")
			ctx["medal"] = stats.month_medal(int(parts[0]), int(parts[1])) > 0
			actions.append([I18n.t("daily"), _show_daily.bind(date)])
			actions.append([I18n.t("menu"), _show_home])
		_:
			actions.append([I18n.t("play_again"), _start.bind("livre", layout_id)])
			actions.append([I18n.t("menu"), _show_home])
	var new_ach := stats.check_achievements(ctx)
	stats.save_file()
	_refresh()
	sfx.play("win")
	_buzz(180)
	_confetti()
	view.victory_orbit()
	var lines := ["★".repeat(stars) + "☆".repeat(3 - stars), I18n.t("points_time_fmt", [score, _fmt_time(seconds)])]
	if bonus > 0:
		lines.append(I18n.t("time_bonus_fmt", [bonus]))
	if mode == "diario":
		lines.append(I18n.t("streak_fmt", [stats.current_streak()]))
	_message(title, "\n".join(lines), actions)
	for id in new_ach:
		_toast(I18n.t("achievement_fmt", [I18n.t("ach_" + id)]))
	_announce_unlocks(stars_before, stats.total_stars())
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH))
	has_game = false


func _announce_unlocks(before: int, after: int) -> void:
	for id in Themes.TILE_SET_IDS:
		var need: int = Themes.TILE_SETS[id]["stars"]
		if need > before and need <= after:
			_toast(I18n.t("unlocked_fmt", [Themes.tile_set_name(id)]))
	for id in Themes.TABLE_IDS:
		var need: int = Themes.TABLES[id]["stars"]
		if need > before and need <= after:
			_toast(I18n.t("unlocked_fmt", [Themes.table_name(id)]))


func _time_up() -> void:
	finished = true
	_message(I18n.t("time_up"), I18n.t("time_up_text"),
		[[I18n.t("restart"), _restart], [I18n.t("menu"), _show_home]])
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH))
	has_game = false


func _stuck() -> void:
	if shuffles_left > 0 and not _no_aids():
		_message(I18n.t("no_moves"), I18n.t("no_moves_text"),
			[[I18n.t("shuffle"), _on_shuffle], [I18n.t("undo"), _on_undo]])
	else:
		var actions: Array = [[I18n.t("restart"), _restart], [I18n.t("menu"), _show_home]]
		if not _no_aids():
			actions.push_front([I18n.t("undo"), _on_undo])
		_message(I18n.t("game_over"), I18n.t("game_over_text"), actions)


func _restart() -> void:
	match mode:
		"nivel":
			_start_level(level)
		"diario":
			_start_challenge(challenge["date"], challenge["k"])
		_:
			_start("livre", layout_id)


func _on_hint() -> void:
	if not has_game or _no_aids():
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
	if _no_aids() or board.undo().is_empty():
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
	if shuffles_left <= 0 or not has_game or _no_aids():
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
		_message(I18n.t("no_solution"), I18n.t("no_solution_text"),
			[[I18n.t("undo"), _on_undo], [I18n.t("restart"), _restart]])


# ---------- Persistência ----------

func _save() -> void:
	if finished or not has_game:
		return
	var data := {
		"mode": mode, "layout": layout_id, "level": level, "challenge": challenge,
		"seed": board.seed_used,
		"kinds": Array(board.kinds), "present": Array(board.present),
		"history": board.history, "redo": board.redo_stack, "golden": Array(board.golden),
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
	if not Layouts.all_ids().has(data["layout"]):
		return false
	mode = data["mode"]
	layout_id = data["layout"]
	level = int(data["level"])
	challenge = data.get("challenge", {})
	if challenge.has("k"):
		challenge["k"] = int(challenge["k"])
	if mode == "diario" and not challenge.has("type"):
		mode = "livre"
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
			return I18n.t("level_fmt", [level])
		"diario":
			if _golden_mode():
				return I18n.t("golden_hud_fmt", [board.golden_remaining(), board.golden_total()])
			return "%s · %s" % [I18n.t("ch_" + _ctype_key()), Layouts.display_name(layout_id)]
	return Layouts.display_name(layout_id)


func _ctype_key() -> String:
	return {"classico": "classic", "dourado": "golden", "tempo": "timed", "sem_ajuda": "noaid"}.get(_ctype(), "classic")


func _refresh() -> void:
	if _lbl_tiles == null:
		return
	_btn_menu.text = I18n.t("menu")
	_lbl_mode.text = _mode_text()
	_lbl_tiles.text = I18n.t("tiles_fmt", [board.remaining()])
	_lbl_score.text = I18n.t("points_fmt", [score])
	var limit := _time_limit()
	_lbl_time.visible = settings.timer or limit > 0.0
	if limit > 0.0:
		_lbl_time.text = I18n.t("left_fmt", [_fmt_time(max(0.0, limit - seconds))])
	else:
		_lbl_time.text = I18n.t("time_fmt", [_fmt_time(seconds)])
	var locked := _no_aids()
	_btn_hint.text = I18n.t("hint")
	_btn_undo.text = I18n.t("undo")
	_btn_shuffle.text = I18n.t("shuffle_fmt", [shuffles_left])
	_btn_hint.disabled = locked
	_btn_undo.disabled = locked
	_btn_shuffle.disabled = locked or shuffles_left <= 0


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
	t.default_font_size = _fs(26)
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
	_lbl_mode.add_theme_font_size_override("font_size", _fs(22))
	for l in [_lbl_tiles, _lbl_time, _lbl_score]:
		l.add_theme_font_size_override("font_size", _fs(24))
	_panel_title.add_theme_font_size_override("font_size", _fs(40))
	_layout()


func _button(text: String, cb: Callable, parent: Control, height := 76) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, _fs(height))
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.pressed.connect(cb)
	parent.add_child(b)
	return b


func _row(parent: Control) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	parent.add_child(row)
	return row


func _build_ui() -> void:
	_layer = CanvasLayer.new()
	add_child(_layer)
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer.add_child(_root)

	_top = PanelContainer.new()
	_root.add_child(_top)
	var top_row := HBoxContainer.new()
	top_row.add_theme_constant_override("separation", 18)
	_top.add_child(top_row)
	_btn_menu = Button.new()
	_btn_menu.custom_minimum_size = Vector2(110, 60)
	_btn_menu.pressed.connect(_show_home)
	top_row.add_child(_btn_menu)
	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.add_theme_constant_override("separation", 0)
	top_row.add_child(info)
	_lbl_mode = Label.new()
	_lbl_mode.add_theme_color_override("font_color", ACCENT)
	_lbl_mode.clip_text = true
	info.add_child(_lbl_mode)
	var stats_row := HBoxContainer.new()
	stats_row.add_theme_constant_override("separation", 22)
	info.add_child(stats_row)
	_lbl_tiles = Label.new()
	_lbl_time = Label.new()
	_lbl_score = Label.new()
	for l in [_lbl_tiles, _lbl_time, _lbl_score]:
		stats_row.add_child(l)

	_bottom = PanelContainer.new()
	_root.add_child(_bottom)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	_bottom.add_child(row)
	_btn_hint = _button("", _on_hint, row)
	_btn_undo = _button("", _on_undo, row)
	_btn_shuffle = _button("", _on_shuffle, row)

	_panel = PanelContainer.new()
	_root.add_child(_panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 16)
	_panel.add_child(box)
	_panel_title = Label.new()
	_panel_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_panel_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_panel_title.add_theme_color_override("font_color", ACCENT)
	box.add_child(_panel_title)
	_panel_body = VBoxContainer.new()
	_panel_body.add_theme_constant_override("separation", 12)
	box.add_child(_panel_body)
	_panel.visible = false
	_apply_hud_theme()


# ---------- Painéis ----------

func _text_width() -> float:
	return min(640.0, get_viewport_rect().size.x - 40.0) - 60.0


func _open_panel(title: String) -> VBoxContainer:
	_panel_title.text = title
	_panel_title.custom_minimum_size = Vector2(_text_width(), 0)
	for c in _panel_body.get_children():
		_panel_body.remove_child(c)
		c.queue_free()
	_panel.visible = true
	_center_panel.call_deferred()
	return _panel_body


## Corpo rolável para painéis longos.
func _scroll_body(parent: Control, fraction := 0.6) -> VBoxContainer:
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(_text_width(), get_viewport_rect().size.y * fraction)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	parent.add_child(scroll)
	var inner := VBoxContainer.new()
	inner.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	inner.add_theme_constant_override("separation", 10)
	scroll.add_child(inner)
	return inner


func _close_panel() -> void:
	_panel.visible = false


func _label(text: String, parent: Control, color := TEXT, size := 26) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_color_override("font_color", color)
	l.add_theme_font_size_override("font_size", _fs(size))
	l.custom_minimum_size = Vector2(_text_width() - 20, 0)
	parent.add_child(l)
	return l


func _message(title: String, text: String, actions: Array) -> void:
	var body := _open_panel(title)
	_label(text, body)
	for a in actions:
		_button(a[0], a[1], body)


func _show_home() -> void:
	_save()
	var body := _open_panel(I18n.t("title"))
	_label(I18n.t("subtitle"), body, QUIET, 22)
	var today := Stats.today()
	var streak := stats.current_streak()
	if streak > 0:
		_label(I18n.t("streak_fmt", [streak]), body, QUIET, 22)
	if has_game:
		_button(I18n.t("continue_fmt", [_mode_text()]), _close_panel, body)
		if board.history.size() + board.redo_stack.size() > 0:
			_button(I18n.t("rewind"), _show_rewind, body, 60)
	_button(I18n.t("new_game"), _show_layouts, body)
	_button(I18n.t("daily_fmt", [stats.day_count(today)]), _show_daily.bind(today), body)
	_button(I18n.t("levels_fmt", [stats.level_stars.size(), Stats.LEVEL_COUNT]), _show_levels, body)
	var r1 := _row(body)
	_button(I18n.t("calendar"), _show_calendar.bind(0, 0), r1, 64)
	_button(I18n.t("achievements_fmt", [stats.achievements.size(), Stats.ACHIEVEMENTS.size()]), _show_achievements, r1, 64)
	var r2 := _row(body)
	_button(I18n.t("rewards"), _show_rewards, r2, 64)
	_button(I18n.t("stats"), _show_stats, r2, 64)
	_button(I18n.t("settings"), _show_settings, body, 64)


func _show_layouts() -> void:
	var body := _open_panel(I18n.t("choose_layout"))
	var list := _scroll_body(body, 0.55)
	for id in Layouts.all_ids():
		var t := Layouts.display_name(id)
		if stats.best_time.has(id):
			t = I18n.t("record_fmt", [t, _fmt_time(stats.best_time[id])])
		_button(t, _start.bind("livre", id), list, 68)
	_button(I18n.t("back"), _show_home, body, 60)


func _show_daily(date: String) -> void:
	var parts := date.split("-")
	var title := I18n.t("daily") if date == Stats.today() else I18n.t("day_fmt", [int(parts[2]), int(parts[1])])
	var body := _open_panel(title)
	var list := Stats.challenges_for(date)
	for k in list.size():
		var c: Dictionary = list[k]
		var key: String = {"classico": "classic", "dourado": "golden", "tempo": "timed", "sem_ajuda": "noaid"}[c["type"]]
		var stars := stats.challenge_stars(date, k)
		var done := "✓ " if stats.daily_done.has("%s#%d" % [date, k]) else ""
		var text := "%s%s · %s  %s" % [done, I18n.t("ch_" + key), Layouts.display_name(c["layout"]), "★".repeat(stars) + "☆".repeat(3 - stars)]
		_button(text, _start_challenge.bind(date, k), body, 70)
		var desc := I18n.t("ch_" + key + "_d", [Stats.TIMED_MINUTES]) if key == "timed" else I18n.t("ch_" + key + "_d")
		_label(desc, body, QUIET, 20)
	var r := _row(body)
	_button(I18n.t("calendar"), _show_calendar.bind(int(parts[0]), int(parts[1])), r, 60)
	_button(I18n.t("back"), _show_home, r, 60)


func _show_calendar(year: int, month: int) -> void:
	var now := Time.get_date_dict_from_system()
	if year == 0:
		year = now["year"]
		month = now["month"]
	_cal_year = year
	_cal_month = month
	var body := _open_panel(I18n.t("calendar"))
	var nav := _row(body)
	var prev := _button("<", _cal_step.bind(-1), nav, 60)
	prev.size_flags_horizontal = Control.SIZE_FILL
	prev.custom_minimum_size.x = 80
	var mlabel := _label(I18n.t("cal_month_fmt", [I18n.month_name(month), year]), nav, ACCENT, 26)
	mlabel.custom_minimum_size.x = 0
	mlabel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var is_current: bool = year == now["year"] and month == now["month"]
	var nxt := _button(">", _cal_step.bind(1), nav, 60)
	nxt.size_flags_horizontal = Control.SIZE_FILL
	nxt.custom_minimum_size.x = 80
	nxt.disabled = is_current
	var grid := GridContainer.new()
	grid.columns = 7
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 6)
	body.add_child(grid)
	var cell_w := (_text_width() - 36) / 7.0
	for wd in I18n.t("weekdays").split(","):
		var l := Label.new()
		l.text = wd
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.custom_minimum_size = Vector2(cell_w, 0)
		l.add_theme_color_override("font_color", QUIET)
		l.add_theme_font_size_override("font_size", _fs(20))
		grid.add_child(l)
	var first := "%04d-%02d-01" % [year, month]
	for i in Stats.weekday(first):
		grid.add_child(Control.new())
	var today := Stats.today()
	for day in range(1, Stats.days_in_month(year, month) + 1):
		var date := "%04d-%02d-%02d" % [year, month, day]
		var n := stats.day_count(date)
		var b := Button.new()
		b.text = "%d\n%s" % [day, "●".repeat(n) + "○".repeat(3 - n)]
		b.custom_minimum_size = Vector2(cell_w, _fs(70))
		b.add_theme_font_size_override("font_size", _fs(18))
		b.disabled = date > today
		if n == 3:
			b.add_theme_color_override("font_color", GOOD)
		b.pressed.connect(_show_daily.bind(date))
		grid.add_child(b)
	var done := stats.month_days_done(year, month)
	_label(I18n.t("cal_days_fmt", [done]), body, QUIET, 20)
	var medal := stats.month_medal(year, month)
	var mtext: String = [I18n.t("medal_none"), I18n.t("medal_bronze"), I18n.t("medal_silver"), I18n.t("medal_gold")][medal]
	_label(("● " if medal > 0 else "") + mtext, body, MEDAL_COLORS[medal] if medal > 0 else QUIET, 22)
	_button(I18n.t("back"), _show_home, body, 60)


func _cal_step(delta: int) -> void:
	var m := _cal_month + delta
	var y := _cal_year
	if m < 1:
		m = 12
		y -= 1
	elif m > 12:
		m = 1
		y += 1
	_show_calendar(y, m)


func _show_levels() -> void:
	var body := _open_panel(I18n.t("levels"))
	_label(I18n.t("stars_of_fmt", [stats.level_star_total(), Stats.LEVEL_COUNT * 3]), body, QUIET, 22)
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
		b.add_theme_font_size_override("font_size", _fs(22))
		b.disabled = n > unlocked
	_button(I18n.t("back"), _show_home, body, 60)
	(func(): scroll.scroll_vertical = max(0, (unlocked - 1) / 5 * 106 - 100)).call_deferred()


func _show_achievements() -> void:
	var body := _open_panel(I18n.t("achievements_fmt", [stats.achievements.size(), Stats.ACHIEVEMENTS.size()]))
	var list := _scroll_body(body, 0.58)
	for id in Stats.ACHIEVEMENTS:
		var got := stats.achievements.has(id)
		var l := _label(("✓ " if got else "○ ") + I18n.t("ach_" + id), list, GOOD if got else TEXT, 24)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		var d := _label(I18n.t("ach_" + id + "_d"), list, QUIET, 19)
		d.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_button(I18n.t("back"), _show_home, body, 60)


func _show_rewards() -> void:
	var body := _open_panel(I18n.t("rewards"))
	var total := stats.total_stars()
	_label(I18n.t("stars_total_fmt", [total]), body, ACCENT, 22)
	var list := _scroll_body(body, 0.55)
	for id in Themes.TILE_SET_IDS:
		var need: int = Themes.TILE_SETS[id]["stars"]
		var name := I18n.t("set_tiles_fmt", [Themes.tile_set_name(id)])
		var b := _button(name if need <= total else I18n.t("locked_fmt", [name, need]), _equip.bind("tile_set", id), list, 64)
		b.disabled = need > total
		if id == settings.tile_set:
			b.text = "✓ " + b.text
	for id in Themes.TABLE_IDS:
		var need: int = Themes.TABLES[id]["stars"]
		var name := I18n.t("set_table_fmt", [Themes.table_name(id)])
		var b := _button(name if need <= total else I18n.t("locked_fmt", [name, need]), _equip.bind("table", id), list, 64)
		b.disabled = need > total
		if id == settings.table:
			b.text = "✓ " + b.text
	_button(I18n.t("back"), _show_home, body, 60)


func _equip(key: String, id: String) -> void:
	settings.set(key, id)
	settings.save_file()
	await view.apply_theme(settings.tile_set, settings.table, settings.show_numbers)
	if key == "table":
		_apply_hud_theme()
		_update_music()
	_show_rewards()


func _show_stats() -> void:
	var body := _open_panel(I18n.t("stats"))
	var rate := 0 if stats.played == 0 else int(round(100.0 * stats.won / stats.played))
	var lines := [
		I18n.t("st_played", [stats.played]),
		I18n.t("st_won", [stats.won, rate]),
		I18n.t("st_daily", [stats.daily_done.size()]),
		I18n.t("st_streak", [stats.current_streak(), stats.best_streak]),
		I18n.t("st_levels", [stats.level_stars.size(), stats.level_star_total()]),
	]
	for id in Layouts.all_ids():
		if stats.best_time.has(id):
			lines.append(I18n.t("st_record", [Layouts.display_name(id), _fmt_time(stats.best_time[id])]))
	var list := _scroll_body(body, 0.5)
	_label("\n".join(lines), list)
	_button(I18n.t("back"), _show_home, body, 60)


func _onoff(v: bool) -> String:
	return I18n.t("on") if v else I18n.t("off")


func _show_settings() -> void:
	var body := _open_panel(I18n.t("settings"))
	var list := _scroll_body(body, 0.62)
	var h := 66
	_button(I18n.t("set_lang_fmt", [I18n.LANG_NAMES[settings.lang]]), _cycle_lang, list, h)
	_button(I18n.t("set_tiles_fmt", [Themes.tile_set_name(settings.tile_set)]), _cycle_tile_set, list, h)
	_button(I18n.t("set_table_fmt", [Themes.table_name(settings.table)]), _cycle_table, list, h)
	_button(I18n.t("set_numbers_fmt", [_onoff(settings.show_numbers)]), _toggle.bind("show_numbers"), list, h)
	_button(I18n.t("set_dim_fmt", [_onoff(settings.dim_blocked)]), _toggle.bind("dim_blocked"), list, h)
	_button(I18n.t("set_large_fmt", [_onoff(settings.large_tiles)]), _toggle.bind("large_tiles"), list, h)
	_button(I18n.t("set_text_fmt", [_onoff(settings.big_text)]), _toggle.bind("big_text"), list, h)
	_button(I18n.t("set_vibrate_fmt", [_onoff(settings.vibrate)]), _toggle.bind("vibrate"), list, h)
	_button(I18n.t("set_sound_fmt", [_onoff(settings.sound)]), _toggle.bind("sound"), list, h)
	_button(I18n.t("set_music_fmt", [_onoff(settings.music)]), _toggle.bind("music"), list, h)
	_button(I18n.t("set_timer_fmt", [_onoff(settings.timer)]), _toggle.bind("timer"), list, h)
	var q := I18n.t({"alta": "q_high", "baixa": "q_low"}.get(settings.quality, "q_auto_low" if settings.auto_low else "q_auto_high"))
	_button(I18n.t("set_graphics_fmt", [q]), _cycle_quality, list, h)
	_button(I18n.t("backup"), _show_backup, list, h)
	_button(I18n.t("how_to_play"), _show_tutorial, list, h)
	_button(I18n.t("back"), _show_home, body, 60)


func _cycle_lang() -> void:
	settings.lang = Themes.next_id(I18n.LANGS, settings.lang)
	I18n.lang = settings.lang
	settings.save_file()
	_refresh()
	_show_settings()


func _cycle_tile_set() -> void:
	settings.tile_set = Themes.next_unlocked(Themes.TILE_SET_IDS, Themes.TILE_SETS, settings.tile_set, stats.total_stars())
	settings.save_file()
	await view.apply_theme(settings.tile_set, settings.table, settings.show_numbers)
	_show_settings()


func _cycle_table() -> void:
	settings.table = Themes.next_unlocked(Themes.TABLE_IDS, Themes.TABLES, settings.table, stats.total_stars())
	settings.save_file()
	await view.apply_theme(settings.tile_set, settings.table, settings.show_numbers)
	_apply_hud_theme()
	_update_music()
	_show_settings()


func _cycle_quality() -> void:
	settings.quality = Themes.next_id(["auto", "alta", "baixa"], settings.quality)
	if settings.quality == "auto":
		settings.auto_low = false
		_perf_time = 0.0
		_perf_frames = 0
	settings.save_file()
	view.set_quality(settings.high_quality())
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
		"large_tiles":
			view.large_tiles = settings.large_tiles
			view.reset_zoom()
		"big_text":
			_apply_hud_theme()
		"vibrate":
			_buzz(40)
		"sound":
			sfx.sound_on = settings.sound
		"music":
			_update_music()
		"timer":
			_refresh()
	_show_settings()


var _code_box: TextEdit
var _backup_status: Label


func _show_backup() -> void:
	var body := _open_panel(I18n.t("backup"))
	_code_box = TextEdit.new()
	_code_box.custom_minimum_size = Vector2(_text_width(), 160)
	_code_box.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	_code_box.placeholder_text = I18n.t("import_hint")
	_code_box.add_theme_font_size_override("font_size", 16)
	body.add_child(_code_box)
	_backup_status = _label("", body, QUIET, 20)
	_button(I18n.t("export"), _do_export, body, 64)
	var r := _row(body)
	_button(I18n.t("paste"), _do_paste, r, 64)
	_button(I18n.t("import"), _do_import, r, 64)
	_button(I18n.t("back"), _show_settings, body, 60)


func _do_export() -> void:
	var code := stats.export_code(settings)
	_code_box.text = code
	DisplayServer.clipboard_set(code)
	_backup_status.text = I18n.t("export_done")


func _do_paste() -> void:
	_code_box.text = DisplayServer.clipboard_get()


func _do_import() -> void:
	if not stats.import_code(_code_box.text, settings):
		_backup_status.text = I18n.t("import_bad")
		return
	I18n.lang = settings.lang
	_backup_status.text = I18n.t("import_ok")
	view.dim_blocked = settings.dim_blocked
	view.large_tiles = settings.large_tiles
	sfx.sound_on = settings.sound
	await view.apply_theme(settings.tile_set, settings.table, settings.show_numbers)
	_apply_hud_theme()
	_update_music()
	_refresh()


func _show_rewind() -> void:
	var body := _open_panel(I18n.t("rewind"))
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
		info.text = I18n.t("rewind_fmt", [board.history.size(), total, board.remaining()])
		view.clear_marks()
		_refresh()
	slider.value_changed.connect(update)
	update.call(slider.value)
	slider.editable = not _no_aids()
	_button(I18n.t("continue_here"), _finish_rewind, body)


func _finish_rewind() -> void:
	_close_panel()
	sfx.play("undo")
	_save()


func _show_tutorial() -> void:
	_tutorial_step = 0
	_tutorial_page()


func _tutorial_page() -> void:
	var n := _tutorial_step + 1
	var body := _open_panel(I18n.t("tut%d_t" % n))
	_label(I18n.t("tut%d" % n), body)
	_label(I18n.t("page_fmt", [n, 3]), body, QUIET, 20)
	_button(I18n.t("start") if n == 3 else I18n.t("next"), _tutorial_next, body)


func _tutorial_next() -> void:
	_tutorial_step += 1
	if _tutorial_step >= 3:
		settings.tutorial_done = true
		settings.save_file()
		_close_panel()
	else:
		_tutorial_page()


# ---------- Efeitos de interface ----------

func _toast(text: String) -> void:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size", _fs(22))
	l.add_theme_stylebox_override("normal", _box(Color(0, 0, 0, 0.78), 18, 12))
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var vp := get_viewport_rect().size
	l.custom_minimum_size = Vector2(min(560.0, vp.x - 60.0), 0)
	_root.add_child(l)
	l.reset_size()
	l.position = Vector2((vp.x - l.size.x) / 2.0, _top.size.y + 16 + _toasts * (l.size.y + 8))
	_toasts += 1
	var tw := create_tween()
	tw.tween_interval(3.2)
	tw.tween_property(l, "modulate:a", 0.0, 0.6)
	tw.tween_callback(func():
		l.queue_free()
		_toasts = max(0, _toasts - 1))


func _float_text(text: String, at: Vector2, color: Color) -> void:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", _fs(30))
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


# ---------- Layout da tela ----------

func _center_panel() -> void:
	var vp := get_viewport_rect().size
	_panel.custom_minimum_size = Vector2(min(640.0, vp.x - 40.0), 0)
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
