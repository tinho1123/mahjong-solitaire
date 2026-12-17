extends Node2D
## Tela principal: partida, menus, desafios, calendário, conquistas,
## recompensas e ajustes. Todos os textos passam por I18n.

const SAVE_PATH := "user://partida.json"
const SHUFFLES_PER_GAME := 3
const COMBO_WINDOW := 3.0
const ACCENT := FestivalUI.GOLD
const TEXT := FestivalUI.TEXT
const QUIET := FestivalUI.MUTED
const GOOD := FestivalUI.TEAL
const MEDAL_COLORS := [Color(0, 0, 0, 0), Color(0.8, 0.5, 0.25), Color(0.8, 0.82, 0.88), Color(1.0, 0.8, 0.3)]

const PERF_SAMPLE_SECONDS := 8.0
const PERF_MIN_FPS := 42.0

var settings := Settings.new()
var stats := Stats.new()
var board := Board.new()
var view := BoardView3D.new()
var sfx := Sfx.new()
var shop := Shop.new()
var notifier := Notifier.new()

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
var free_hints_left := Shop.FREE_HINTS_PER_GAME
var extra_shuffles_used := 0  # embaralhamentos da carteira ou de anúncio
var bonus_time := 0.0         # tempo extra ganho com anúncio
var time_ad_used := false
var finished := false
var has_game := false

var _perf_time := 0.0
var _perf_frames := 0
var _layer: CanvasLayer
var _root: Control
var _top: Control
var _bottom: Control
var _lbl_mode: Label
var _lbl_tiles: Label
var _lbl_time: Label
var _lbl_score: Label
var _cap_level: Label
var _lbl_level: Label
var _cap_time: Label
var _time_col: Control
var _combo_row: Control
var _combo_label: Label
var _combo_sub: Label
var _combo_bar: ProgressBar
var _btn_menu: Button
var _btn_hint: Button
var _btn_undo: Button
var _btn_shuffle: Button
var _badge_shuffle: Label
var _badge_hint: Label
var _power_labels: Array = []
var _dim: ColorRect
var _home: Control
var _home_sky: NightSky
var _home_body: Control
var _home_timer: Label
var _best_combo := 0
var _victory: Control
var _panel: PanelContainer
var _panel_title: Label
var _panel_body: VBoxContainer
var _save_timer := 0.0
var _tutorial_step := 0
var _toasts := 0
var _cal_year := 0
var _cal_month := 0


func _ready() -> void:
	ErrorLog.start()
	settings.load_file()
	stats.load_file()
	add_child(sfx)
	add_child(shop)
	shop.changed.connect(_refresh)
	_check_premium_themes()
	sfx.sound_on = settings.sound
	add_child(view)
	view.dim_blocked = settings.dim_blocked
	view.large_tiles = settings.large_tiles
	view.set_quality(settings.high_quality())
	view.pair_removed.connect(_on_pair_removed)
	view.selection_changed.connect(func():
		sfx.play("select")
		_buzz(12)
		if mode == "guia":
			_guide_event("select"))
	view.blocked_tap.connect(func():
		sfx.play("invalid")
		_buzz(50))
	_build_ui()
	get_viewport().size_changed.connect(_layout)
	await _apply_theme()
	_update_music()
	if not _load():
		_setup_game("livre", settings.layout, 0, {}, randi())
		has_game = false
	await _apply_theme(false)
	_layout()
	_show_home()


# ---------- Utilidades ----------

func _buzz(ms: int) -> void:
	if settings.vibrate:
		Input.vibrate_handheld(ms)


func _fs(size: int) -> int:
	return int(size * (1.22 if settings.big_text else 1.0))


func _update_music() -> void:
	var track := 1 if settings.table in ["noite", "templo"] or mode == "zen" else 0
	sfx.set_music(settings.music, track)


func _ctype() -> String:
	return challenge.get("type", "") if mode == "diario" or mode == "evento" else ""


func _golden_mode() -> bool:
	return _ctype() == "dourado"


func _no_aids() -> bool:
	return _ctype() == "sem_ajuda"


func _time_limit() -> float:
	return Stats.TIMED_MINUTES * 60.0 + bonus_time if _ctype() == "tempo" else 0.0


## Ajudas usadas na partida (contam para as estrelas).
func _aids() -> int:
	return hints_used + undos_used + (SHUFFLES_PER_GAME - shuffles_left) + extra_shuffles_used


## Dicas e embaralhamentos limitados só quando a monetização está ligada.
func _limited() -> bool:
	return Shop.enabled()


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
	free_hints_left = Shop.FREE_HINTS_PER_GAME
	extra_shuffles_used = 0
	bonus_time = 0.0
	time_ad_used = false
	finished = false
	_best_combo = 0
	view.set_board(board)
	_refresh()


func _start(new_mode: String, new_layout: String, new_level := 0, ch := {}, game_seed := -1,
		difficulty := -1.0) -> void:
	if not settings.tutorial_done and new_mode != "guia":
		_start_guided()
		return
	if new_mode != "guia" and _coach != null:
		_coach.hide_coach()
	if game_seed < 0:
		game_seed = randi()
	if difficulty >= 0.0:
		_message(I18n.t("preparing"), I18n.t("preparing_text"), [])
		await get_tree().process_frame
		await get_tree().process_frame
	_setup_game(new_mode, new_layout, new_level, ch, game_seed, difficulty)
	has_game = true
	_update_music()
	await _apply_theme(false)
	_perf_time = 0.0
	_perf_frames = 0
	stats.played += 1
	stats.save_file()
	if new_mode == "livre" or new_mode == "zen":
		settings.layout = new_layout
		settings.save_file()
	_close_panel()
	_layout()
	view.play_entry()
	sfx.play("shuffle")
	_save()
	if mode == "guia":
		_guide_begin()


func _start_challenge(date: String, k: int) -> void:
	var c: Dictionary = Stats.challenges_for(date)[k]
	_start("diario", c["layout"], 0, {"date": date, "k": k, "type": c["type"]}, c["seed"])


func _start_level(n: int) -> void:
	_start("nivel", Stats.level_layout(n), n, {}, Stats.level_seed(n), Stats.level_difficulty(n))


func _process(delta: float) -> void:
	_update_combo_bar()
	if _home.visible and Engine.get_process_frames() % 30 == 0:
		_update_home_timer()
	if finished or not has_game or _panel.visible or _home.visible:
		return
	_measure_performance(delta)
	seconds += delta
	var limit := _time_limit()
	if limit > 0.0:
		_lbl_time.text = _fmt_time(max(0.0, limit - seconds))
		if seconds >= limit:
			_time_up()
	elif settings.timer:
		_lbl_time.text = _fmt_time(seconds)
	_save_timer += delta
	if _save_timer > 5.0:
		_save_timer = 0.0
		_save()


## A barra do combo esvazia durante a janela de 3 s para o próximo par.
func _update_combo_bar() -> void:
	if _combo_bar == null:
		return
	var left := COMBO_WINDOW - (seconds - last_pair_time)
	var active := combo > 0 and left > 0.0 and has_game and not finished and mode != "zen"
	_combo_label.visible = active
	_combo_bar.visible = active
	_combo_sub.visible = true
	if active:
		_combo_label.text = I18n.t("combo_bar_fmt", [combo + 1])
		_combo_sub.text = I18n.t("per_pair_fmt", [10 + min(combo + 1, 10) * 5])
		_combo_bar.value = left / COMBO_WINDOW * 100.0
	elif board.size() > 0 and has_game:
		_combo_sub.text = "%s · %s" % [_mode_text(), I18n.t("pairs_free_fmt", [board.free_matching_pairs().size()])] if Engine.get_process_frames() % 20 == 0 or _combo_sub.text == "" else _combo_sub.text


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
	if mode == "guia":
		_guide_event("pair")
	if seconds - last_pair_time <= COMBO_WINDOW:
		combo += 1
	else:
		combo = 0
	last_pair_time = seconds
	stats.max_combo = max(stats.max_combo, combo + 1)
	_best_combo = max(_best_combo, combo + 1)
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
	if mode != "zen":
		_float_text(text, where, ACCENT if golden_hit or combo > 0 else TEXT)
	_refresh()
	if board.is_won() or (_golden_mode() and board.golden_remaining() == 0):
		_win()
	elif not board.has_moves():
		_stuck()
	_save()


func _stars() -> int:
	if mode == "zen" or mode == "guia":
		return 3
	var aids := _aids()
	return 3 if aids == 0 else 2 if aids <= 3 else 1


func _win() -> void:
	finished = true
	if mode == "guia":
		_guide_finish()
		return
	var stars_before := stats.total_stars()
	var bonus := 0
	if settings.timer or _time_limit() > 0.0:
		bonus = int(max(0.0, 900.0 - seconds))
		score += bonus
	var stars := _stars()
	var aids := _aids()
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
		"evento":
			var ed: String = challenge["edition"]
			var ek: int = int(challenge["k"])
			stats.record_event(ed, ek, stars)
			title = I18n.t("event_stage_done_fmt", [ek + 1])
			var ev := Events.active()
			if stats.event_count(ed) >= Events.STAGES and not shop.owns(challenge.get("reward", "event_natal")):
				shop.owned[challenge.get("reward", "event_natal")] = true
				shop.save_file()
				_toast(I18n.t("event_reward_got"))
			if ek + 1 < Events.STAGES and not ev.is_empty() and ev["edition"] == ed:
				actions.append([I18n.t("event_next_fmt", [ek + 2]), _start_event.bind(ek + 1)])
			actions.append([I18n.t("event_title"), _show_event])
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
		"zen":
			title = I18n.t("zen_done")
			actions.append([I18n.t("play_again"), _start.bind("zen", _next_zen_layout())])
			actions.append([I18n.t("menu"), _show_home])
		_:
			actions.append([I18n.t("play_again"), _start.bind("livre", layout_id)])
			actions.append([I18n.t("menu"), _show_home])
	var new_ach := stats.check_achievements(ctx)
	stats.save_file()
	shop.note_game_finished()
	for a in actions:
		a[1] = _with_break.bind(a[1])
	_refresh()
	sfx.play("win")
	_buzz(180)
	_confetti()
	view.victory_orbit()
	var subtitle := Layouts.display_name(layout_id)
	match mode:
		"nivel":
			subtitle = I18n.t("win_sub_level_fmt", [level])
		"diario":
			subtitle = "%s · %s" % [I18n.t("ch_" + _ctype_key()), Layouts.display_name(layout_id)]
		"evento":
			subtitle = "%s · %s" % [I18n.t("event_title"), Layouts.display_name(layout_id)]
	if aids == 0:
		subtitle += " " + I18n.t("win_sub_noaid")
	var unlocked := _announce_unlocks(stars_before, stats.total_stars())
	var reward_title := ""
	var reward_sub := I18n.t("reward_stars_fmt", [stats.total_stars() - stars_before, stats.total_stars()])
	if not unlocked.is_empty():
		reward_title = I18n.t("unlocked_fmt", [unlocked[0]])
	elif not new_ach.is_empty():
		reward_title = I18n.t("achievement_fmt", [I18n.t("ach_" + new_ach[0])])
		new_ach = new_ach.slice(1)
	elif stats.total_stars() > stars_before:
		reward_title = I18n.t("stars_total_fmt", [stats.total_stars()])
	if mode == "diario":
		reward_sub += " · " + I18n.t("streak_fmt", [stats.current_streak()])
	var gained := stats.total_stars() - stars_before
	var ad_bonus: Array = []
	if Shop.enabled() and gained > 0:
		ad_bonus = [I18n.t("ad_double_fmt", [gained]), _double_stars.bind(gained)]
	_show_victory(stars, subtitle, actions, reward_title, reward_sub, ad_bonus)
	for id in new_ach:
		_toast(I18n.t("achievement_fmt", [I18n.t("ach_" + id)]))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH))
	has_game = false


func _announce_unlocks(before: int, after: int) -> Array:
	var names: Array = []
	for id in Themes.TILE_SET_IDS:
		var need: int = Themes.TILE_SETS[id]["stars"]
		if need > before and need <= after:
			names.append(Themes.tile_set_name(id))
	for id in Themes.TABLE_IDS:
		var need: int = Themes.TABLES[id]["stars"]
		if need > before and need <= after:
			names.append(Themes.table_name(id))
	for k in range(1, names.size()):
		_toast(I18n.t("unlocked_fmt", [names[k]]))
	return names


func _time_up() -> void:
	finished = true
	shop.note_game_finished()
	var actions: Array = [[I18n.t("restart"), _restart], [I18n.t("menu"), _show_home]]
	if Shop.enabled() and not time_ad_used and shop.can_reward():
		actions.push_front([I18n.t("ad_time_fmt", [Shop.AD_EXTRA_SECONDS / 60]), _ad_extra_time])
	_message(I18n.t("time_up"), I18n.t("time_up_text"), actions)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH))
	has_game = false


func _stuck() -> void:
	if mode == "zen":
		_toast(I18n.t("zen_auto_shuffle"))
		_do_shuffle(false, true)
		return
	if not _no_aids() and shuffles_left <= 0 and _limited():
		var opts: Array = []
		if shop.shuffles > 0:
			opts.append([I18n.t("use_saved_shuffle_fmt", [shop.shuffles]), _on_shuffle])
		elif shop.can_reward():
			opts.append([I18n.t("ad_shuffle"), _ad_shuffle])
		if not opts.is_empty():
			opts.append([I18n.t("undo"), _on_undo])
			opts.append([I18n.t("restart"), _restart])
			_message(I18n.t("no_moves"), I18n.t("no_moves_text"), opts)
			return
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
		"evento":
			_start_event(int(challenge["k"]))
		_:
			_start("livre", layout_id)


func _on_hint() -> void:
	if not has_game or _no_aids():
		return
	var p := board.hint()
	if p.is_empty():
		_stuck()
		return
	if mode == "guia":
		hints_used += 1
		sfx.play("select")
		view.show_hint(p)
		_guide_event("hint")
		return
	if _limited():
		if free_hints_left > 0:
			free_hints_left -= 1
		elif not shop.spend("hints"):
			_offer_hints()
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
	if not has_game or _no_aids():
		return
	var from_wallet := false
	if shuffles_left <= 0:
		if not _limited():
			return
		if shop.shuffles <= 0:
			_offer_shuffles()
			return
		from_wallet = true
	_do_shuffle(from_wallet)


func _do_shuffle(from_wallet: bool, free := false) -> void:
	if board.shuffle_remaining():
		if free or from_wallet:
			extra_shuffles_used += 1
			if from_wallet:
				shop.spend("shuffles")
		else:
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
	if finished or not has_game or mode == "guia":
		return
	var data := {
		"mode": mode, "layout": layout_id, "level": level, "challenge": challenge,
		"seed": board.seed_used,
		"kinds": Array(board.kinds), "present": Array(board.present),
		"history": board.history, "redo": board.redo_stack, "golden": Array(board.golden),
		"seconds": seconds, "score": score,
		"hints": hints_used, "undos": undos_used, "shuffles_left": shuffles_left,
		"free_hints": free_hints_left, "extra_shuffles": extra_shuffles_used,
		"bonus_time": bonus_time, "time_ad": time_ad_used,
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
	free_hints_left = int(data.get("free_hints", Shop.FREE_HINTS_PER_GAME))
	extra_shuffles_used = int(data.get("extra_shuffles", 0))
	bonus_time = float(data.get("bonus_time", 0.0))
	time_ad_used = bool(data.get("time_ad", false))
	finished = false
	view.set_board(board)
	_refresh()
	has_game = not board.is_won()
	return has_game


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_WM_CLOSE_REQUEST \
			or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_save()
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_WM_CLOSE_REQUEST:
		ErrorLog.stop()
		if settings.notify:
			notifier.schedule(stats.day_count(Stats.today()), stats.current_streak())
	elif what == NOTIFICATION_APPLICATION_RESUMED:
		ErrorLog.resume()
		notifier.cancel()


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
	_btn_menu.tooltip_text = I18n.t("menu")
	match mode:
		"nivel":
			_cap_level.text = I18n.t("hud_level")
			_lbl_level.text = str(level)
		"diario":
			_cap_level.text = I18n.t("hud_daily")
			_lbl_level.text = "%d/3" % (int(challenge.get("k", 0)) + 1)
		"zen":
			_cap_level.text = I18n.t("hud_mode")
			_lbl_level.text = I18n.t("zen")
		"guia":
			_cap_level.text = I18n.t("hud_mode")
			_lbl_level.text = I18n.t("guide_short")
		"evento":
			_cap_level.text = I18n.t("hud_event")
			_lbl_level.text = "%d/%d" % [int(challenge.get("k", 0)) + 1, Events.STAGES]
		_:
			_cap_level.text = I18n.t("hud_mode")
			_lbl_level.text = I18n.t("hud_free")
	_lbl_tiles.text = str(board.remaining())
	_lbl_score.text = _fmt_points(score)
	_lbl_score.get_parent().visible = mode != "zen"
	var psep := _lbl_score.get_parent().get_parent().get_node_or_null("PointsSep")
	if psep:
		psep.visible = mode != "zen"
	var limit := _time_limit()
	_time_col.visible = (settings.timer or limit > 0.0) and mode != "zen"
	var tsep := _time_col.get_parent().get_node_or_null("TimeSep")
	if tsep:
		tsep.visible = _time_col.visible
	_cap_time.text = I18n.t("hud_left") if limit > 0.0 else I18n.t("hud_time")
	_lbl_time.text = _fmt_time(max(0.0, limit - seconds)) if limit > 0.0 else _fmt_time(seconds)
	_lbl_mode.text = _mode_text()
	_combo_sub.text = "%s · %s" % [_mode_text(), I18n.t("pairs_free_fmt", [board.free_matching_pairs().size()])] if has_game else ""
	var locked := _no_aids()
	var names := [I18n.t("hint"), I18n.t("undo"), I18n.t("shuffle")]
	for k in 3:
		_power_labels[k].text = names[k]
	var sh_count := shuffles_left + (shop.shuffles if _limited() else 0)
	_badge_shuffle.text = str(sh_count) if sh_count > 0 else "+"
	_badge_shuffle.visible = not locked and (shuffles_left > 0 or _limited())
	var h_count := free_hints_left + shop.hints
	_badge_hint.text = str(h_count) if h_count > 0 else "+"
	_badge_hint.visible = not locked and _limited()
	_btn_hint.disabled = locked
	_btn_undo.disabled = locked
	_btn_shuffle.disabled = locked or (shuffles_left <= 0 and not _limited())


func _fmt_points(n: int) -> String:
	var s := str(n)
	var out := ""
	while s.length() > 3:
		out = "." + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return s + out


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
	return FestivalUI.make_theme(1.22 if settings.big_text else 1.0)


func _apply_hud_theme() -> void:
	_root.theme = _make_theme()
	_panel.add_theme_stylebox_override("panel", FestivalUI.panel_box())
	_panel_title.add_theme_font_size_override("font_size", _fs(38))
	_layout()
	if _home != null and _home.visible:
		_show_home()


func _button(text: String, cb: Callable, parent: Control, height := 76, primary := false) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, _fs(height))
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if primary:
		b.theme_type_variation = "PrimaryButton"
		b.custom_minimum_size.y = _fs(66)
	b.pressed.connect(cb)
	parent.add_child(b)
	return b


func _caption(text: String, parent: Control, color := QUIET, size := 13) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_override("font", FestivalUI.font("SemiBold", 1))
	l.add_theme_font_size_override("font_size", _fs(size))
	l.add_theme_color_override("font_color", color)
	parent.add_child(l)
	return l


func _value(text: String, parent: Control, color := TEXT, size := 22) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_override("font", FestivalUI.font("ExtraBold"))
	l.add_theme_font_size_override("font_size", _fs(size))
	l.add_theme_color_override("font_color", color)
	parent.add_child(l)
	return l


func _icon(name: String, color: Color, size := 28) -> TextureRect:
	var t := TextureRect.new()
	t.texture = FestivalUI.icon(name)
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.custom_minimum_size = Vector2(size, size)
	t.modulate = color
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return t


func _glass_panel(radius := 22, alpha := 0.07) -> PanelContainer:
	var pc := PanelContainer.new()
	pc.add_theme_stylebox_override("panel", FestivalUI.glass(radius, alpha))
	return pc


## Botão de poder: quadrado de vidro com ícone colorido, nome embaixo.
func _power_button(icon_name: String, color: Color, cb: Callable, parent: Control) -> Button:
	var col := VBoxContainer.new()
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_theme_constant_override("separation", 6)
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(col)
	var b := Button.new()
	b.custom_minimum_size = Vector2(_fs(66), _fs(66))
	b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	b.icon = FestivalUI.icon(icon_name)
	b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.expand_icon = true
	b.add_theme_color_override("icon_normal_color", color)
	b.add_theme_color_override("icon_hover_color", color)
	b.add_theme_color_override("icon_pressed_color", color.darkened(0.2))
	b.add_theme_color_override("icon_disabled_color", Color(color, 0.3))
	b.add_theme_constant_override("icon_max_width", _fs(30))
	for k in ["normal", "hover", "pressed", "disabled"]:
		var sb := FestivalUI.glass(20, {"normal": 0.08, "hover": 0.13, "pressed": 0.04, "disabled": 0.03}[k])
		sb.content_margin_left = 16
		sb.content_margin_right = 16
		b.add_theme_stylebox_override(k, sb)
	b.pressed.connect(cb)
	col.add_child(b)
	var l := Label.new()
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_override("font", FestivalUI.font("Bold"))
	l.add_theme_font_size_override("font_size", _fs(15))
	l.add_theme_color_override("font_color", Color(0.9, 0.886, 1.0))
	col.add_child(l)
	_power_labels.append(l)
	return b


func _badge(parent: Control) -> Label:
	var l := Label.new()
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_font_override("font", FestivalUI.font("Black"))
	l.add_theme_font_size_override("font_size", _fs(14))
	var sb := StyleBoxFlat.new()
	sb.bg_color = FestivalUI.ORANGE
	sb.set_corner_radius_all(13)
	sb.shadow_color = Color(1.0, 0.48, 0.18, 0.8)
	sb.shadow_size = 8
	sb.content_margin_left = 7
	sb.content_margin_right = 7
	l.add_theme_stylebox_override("normal", sb)
	l.custom_minimum_size = Vector2(26, 26)
	l.position = Vector2(_fs(66) - 18, -8)
	parent.add_child(l)
	return l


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

	# Barra superior: pausa + cápsula de vidro com nível, peças, tempo e pontos.
	_top = Control.new()
	_top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_top)
	var top_row := HBoxContainer.new()
	top_row.add_theme_constant_override("separation", 10)
	top_row.name = "TopRow"
	_top.add_child(top_row)
	_btn_menu = Button.new()
	_btn_menu.icon = FestivalUI.icon("pause")
	_btn_menu.expand_icon = true
	_btn_menu.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_btn_menu.add_theme_constant_override("icon_max_width", 22)
	_btn_menu.custom_minimum_size = Vector2(64, 64)
	for k in ["normal", "hover", "pressed"]:
		var sb := FestivalUI.glass(18, {"normal": 0.08, "hover": 0.13, "pressed": 0.04}[k])
		sb.content_margin_left = 14
		sb.content_margin_right = 14
		_btn_menu.add_theme_stylebox_override(k, sb)
	_btn_menu.pressed.connect(_show_home)
	top_row.add_child(_btn_menu)
	var pill := _glass_panel(18)
	pill.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_row.add_child(pill)
	var cols := HBoxContainer.new()
	cols.alignment = BoxContainer.ALIGNMENT_CENTER
	cols.add_theme_constant_override("separation", 0)
	pill.add_child(cols)
	var stat_cols: Array = []
	for k in 4:
		if k > 0:
			var sep := ColorRect.new()
			sep.color = Color(1, 1, 1, 0.15)
			sep.custom_minimum_size = Vector2(1, 26)
			sep.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			cols.add_child(sep)
			if k == 2:
				sep.name = "TimeSep"
			elif k == 3:
				sep.name = "PointsSep"
		var c := VBoxContainer.new()
		c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		c.add_theme_constant_override("separation", -4)
		cols.add_child(c)
		stat_cols.append(c)
	_cap_level = _caption("", stat_cols[0], QUIET, 13)
	_lbl_level = _value("", stat_cols[0], TEXT, 24)
	_caption(I18n.t("hud_tiles"), stat_cols[1], QUIET, 13).name = "CapTiles"
	_lbl_tiles = _value("", stat_cols[1], TEXT, 24)
	_time_col = stat_cols[2]
	_cap_time = _caption("", stat_cols[2], QUIET, 13)
	_lbl_time = _value("", stat_cols[2], TEXT, 24)
	_caption(I18n.t("hud_points"), stat_cols[3], QUIET, 13).name = "CapPoints"
	_lbl_score = _value("", stat_cols[3], ACCENT, 24)

	# Linha do combo: nome, bônus e barra que esvazia.
	_combo_row = VBoxContainer.new()
	_combo_row.add_theme_constant_override("separation", 4)
	_combo_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_top.add_child(_combo_row)
	var crow := HBoxContainer.new()
	_combo_row.add_child(crow)
	_combo_label = Label.new()
	_combo_label.add_theme_font_override("font", FestivalUI.font("Black"))
	_combo_label.add_theme_font_size_override("font_size", _fs(22))
	_combo_label.add_theme_color_override("font_color", FestivalUI.ORANGE_LIGHT)
	_combo_label.add_theme_color_override("font_shadow_color", Color(1.0, 0.45, 0.15, 0.6))
	_combo_label.add_theme_constant_override("shadow_outline_size", 10)
	_combo_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	crow.add_child(_combo_label)
	_combo_sub = Label.new()
	_combo_sub.add_theme_font_override("font", FestivalUI.font("SemiBold"))
	_combo_sub.add_theme_font_size_override("font_size", _fs(14))
	_combo_sub.add_theme_color_override("font_color", QUIET)
	_combo_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_combo_sub.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	crow.add_child(_combo_sub)
	_combo_bar = ProgressBar.new()
	_combo_bar.show_percentage = false
	_combo_bar.custom_minimum_size = Vector2(0, 8)
	_combo_row.add_child(_combo_bar)
	_lbl_mode = Label.new()

	# Botões de poder.
	_bottom = HBoxContainer.new()
	_bottom.add_theme_constant_override("separation", 10)
	_root.add_child(_bottom)
	_btn_hint = _power_button("bulb", FestivalUI.GOLD, _on_hint, _bottom)
	_btn_undo = _power_button("undo", FestivalUI.TEAL, _on_undo, _bottom)
	_btn_shuffle = _power_button("shuffle", FestivalUI.LILAC, _on_shuffle, _bottom)
	_badge_shuffle = _badge(_btn_shuffle)
	_badge_hint = _badge(_btn_hint)

	_home = Control.new()
	_home.set_anchors_preset(Control.PRESET_FULL_RECT)
	_home.visible = false
	_root.add_child(_home)
	_home_sky = NightSky.new()
	_home_sky.set_anchors_preset(Control.PRESET_FULL_RECT)
	_home.add_child(_home_sky)

	_victory = Control.new()
	_victory.set_anchors_preset(Control.PRESET_FULL_RECT)
	_victory.visible = false
	_root.add_child(_victory)

	_dim = ColorRect.new()
	_dim.color = Color(0.02, 0.03, 0.1, 0.6)
	_dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_dim.visible = false
	_root.add_child(_dim)

	_panel = PanelContainer.new()
	_root.add_child(_panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 16)
	_panel.add_child(box)
	_panel_title = Label.new()
	_panel_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_panel_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_panel_title.add_theme_font_override("font", FestivalUI.font("Black"))
	_panel_title.add_theme_color_override("font_color", Color.WHITE)
	_panel_title.add_theme_color_override("font_shadow_color", Color(1.0, 0.55, 0.2, 0.55))
	_panel_title.add_theme_constant_override("shadow_outline_size", 14)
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
	_dim.visible = not _home.visible
	_victory.visible = false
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
	_dim.visible = false
	_home.visible = false
	_victory.visible = false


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
	for k in actions.size():
		_button(actions[k][0], actions[k][1], body, 76, k == 0)


func _show_home() -> void:
	_save()
	_panel.visible = false
	_dim.visible = false
	_victory.visible = false
	_home.visible = true
	if _home_body != null:
		_home.remove_child(_home_body)
		_home_body.queue_free()
	var vp := get_viewport_rect().size
	var col_w: float = min(560.0, vp.x - 40.0)
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 14)
	_home.add_child(body)
	_fill(body, (vp.x - col_w) / 2.0, _safe_top() + 18, _safe_bottom() + 18)
	_home_body = body

	# Fichas do topo: estrelas e sequência.
	var chips := HBoxContainer.new()
	body.add_child(chips)
	chips.add_child(_chip("star", FestivalUI.GOLD, str(stats.total_stars())))
	var gap := Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	chips.add_child(gap)
	if Shop.enabled():
		chips.add_child(_chip_button("bag", FestivalUI.ORANGE, I18n.t("shop"), _show_shop))
		var gap2 := Control.new()
		gap2.custom_minimum_size = Vector2(10, 0)
		chips.add_child(gap2)
	chips.add_child(_chip("flame", FestivalUI.ORANGE, I18n.t("streak_fmt", [stats.current_streak()]).replace(I18n.t("streak_fmt", [0]).split(":")[0] + ": ", "")))

	var top_space := Control.new()
	top_space.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(top_space)

	# Logo: peça 燈 brilhando, título e subtítulo.
	var logo := Control.new()
	logo.custom_minimum_size = Vector2(0, _fs(150))
	body.add_child(logo)
	var cx := col_w / 2.0
	var halo := TextureRect.new()
	halo.texture = FestivalUI.glow_texture()
	halo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	halo.size = Vector2(260, 260)
	halo.position = Vector2(cx - 130, -50)
	halo.modulate = Color(1.0, 0.6, 0.25, 0.55)
	logo.add_child(halo)
	logo.add_child(_tile_card("燈", Color(1.0, 0.3, 0.24), Vector2(cx - 46, 8), Vector2(92, 124), FestivalUI.TEAL, -6.0))
	var title := Label.new()
	title.text = I18n.t("title")
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_override("font", FestivalUI.font("Black"))
	title.add_theme_font_size_override("font_size", _fs(54))
	title.add_theme_color_override("font_color", Color.WHITE)
	title.add_theme_color_override("font_shadow_color", Color(1.0, 0.6, 0.25, 0.55))
	title.add_theme_constant_override("shadow_outline_size", 22)
	body.add_child(title)
	var sub := Label.new()
	sub.text = I18n.t("subtitle").to_upper()
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.add_theme_font_override("font", FestivalUI.font("SemiBold", 5))
	sub.add_theme_font_size_override("font_size", _fs(17))
	sub.add_theme_color_override("font_color", FestivalUI.GOLD)
	body.add_child(sub)

	var mid_space := Control.new()
	mid_space.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(mid_space)

	# Evento de temporada (só durante as datas).
	var ev := Events.active()
	if not ev.is_empty():
		var eb := _button(I18n.t("event_home_fmt", [stats.event_count(ev["edition"]), Events.STAGES]), _show_event, body, 62)
		eb.clip_text = true
		eb.icon = FestivalUI.icon("star")
		eb.add_theme_constant_override("icon_max_width", 24)
		eb.add_theme_color_override("icon_normal_color", FestivalUI.GOLD)
		eb.add_theme_color_override("font_color", Color(1, 0.95, 0.9))
		for st in ["normal", "hover", "pressed"]:
			var sb := StyleBoxFlat.new()
			sb.bg_color = Color(0.55, 0.08, 0.12, 0.85) if st != "hover" else Color(0.65, 0.1, 0.14, 0.9)
			sb.border_color = Color(0.35, 0.85, 0.55, 0.9)
			sb.set_border_width_all(2)
			sb.set_corner_radius_all(22)
			sb.shadow_color = Color(1.0, 0.3, 0.2, 0.3)
			sb.shadow_size = 10
			sb.content_margin_left = 16
			sb.content_margin_right = 16
			eb.add_theme_stylebox_override(st, sb)

	# Cartão de vidro com os 3 desafios de hoje.
	var card := _glass_panel(24)
	card.get_theme_stylebox("panel").content_margin_top = 16
	card.get_theme_stylebox("panel").content_margin_bottom = 16
	body.add_child(card)
	var cbox := VBoxContainer.new()
	cbox.add_theme_constant_override("separation", 12)
	card.add_child(cbox)
	var head := HBoxContainer.new()
	cbox.add_child(head)
	var ht := Label.new()
	ht.text = I18n.t("today_challenges")
	ht.add_theme_font_override("font", FestivalUI.font("ExtraBold"))
	ht.add_theme_font_size_override("font_size", _fs(20))
	ht.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(ht)
	_home_timer = Label.new()
	_home_timer.add_theme_font_size_override("font_size", _fs(14))
	_home_timer.add_theme_color_override("font_color", QUIET)
	head.add_child(_home_timer)
	_update_home_timer()
	var grid := HBoxContainer.new()
	grid.add_theme_constant_override("separation", 10)
	cbox.add_child(grid)
	var today := Stats.today()
	var list := Stats.challenges_for(today)
	var icons := {"classico": ["tile", FestivalUI.TEAL], "dourado": ["tile", FestivalUI.GOLD], "tempo": ["clock", Color(1.0, 0.6, 0.35)], "sem_ajuda": ["check", FestivalUI.LILAC]}
	for k in list.size():
		var c: Dictionary = list[k]
		var key: String = {"classico": "classic", "dourado": "golden", "tempo": "timed", "sem_ajuda": "noaid"}[c["type"]]
		var done := stats.daily_done.has("%s#%d" % [today, k])
		var ic: Array = icons[c["type"]]
		grid.add_child(_challenge_chip("check" if done else ic[0], FestivalUI.TEAL if done else ic[1], I18n.t("ch_" + key), done, _start_challenge.bind(today, k)))

	var play_text := I18n.t("continue") if has_game else I18n.t("play_level_fmt", [stats.highest_unlocked_level()])
	_button(play_text, _on_home_play, body, 76, true)
	var row := _row(body)
	_button(I18n.t("free_game"), _show_layouts, row, 58)
	_button(I18n.t("zen"), _start.bind("zen", _next_zen_layout()), row, 58)
	_button(I18n.t("calendar"), _show_calendar.bind(0, 0), row, 58)

	var low_space := Control.new()
	low_space.custom_minimum_size = Vector2(0, 6)
	low_space.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(low_space)

	# Barra de navegação de vidro.
	var nav := _glass_panel(26)
	body.add_child(nav)
	var nrow := HBoxContainer.new()
	nav.add_child(nrow)
	var items := [["home", "nav_home", _show_home], ["levels", "nav_levels", _show_levels], ["trophy", "nav_trophies", _show_achievements], ["star", "nav_collection", _show_rewards], ["gear", "nav_settings", _show_settings]]
	for k in items.size():
		nrow.add_child(_nav_item(items[k][0], I18n.t(items[k][1]), items[k][2], k == 0))
	_refit(body, (vp.x - col_w) / 2.0, _safe_top() + 18, _safe_bottom() + 18)
	if shop.claim_pass_bonus():
		_toast(I18n.t("pass_bonus_fmt", [Shop.PASS_DAILY_HINTS, Shop.PASS_DAILY_SHUFFLES]))
	if Shop.enabled() and shop.claim_daily_gift():
		_toast(I18n.t("daily_gift_fmt", [Shop.DAILY_GIFT_HINTS]))
	if notifier.available() and not settings.notify_asked and stats.won >= 1:
		settings.notify_asked = true
		settings.save_file()
		_message(I18n.t("notify_ask_title"), I18n.t("notify_ask_text"),
			[[I18n.t("notify_yes"), _enable_notify], [I18n.t("notify_no"), _close_panel]])


func _on_home_play() -> void:
	if has_game:
		_close_panel()
	else:
		_start_level(stats.highest_unlocked_level())


func _update_home_timer() -> void:
	if _home_timer == null or not is_instance_valid(_home_timer):
		return
	var now := Time.get_datetime_dict_from_system()
	var left: int = 86400 - (now["hour"] * 3600 + now["minute"] * 60 + now["second"])
	_home_timer.text = I18n.t("new_in_fmt", ["%02d:%02d:%02d" % [left / 3600, (left / 60) % 60, left % 60]])


func _chip(icon_name: String, color: Color, text: String) -> PanelContainer:
	var p := _glass_panel(20)
	p.get_theme_stylebox("panel").content_margin_top = 6
	p.get_theme_stylebox("panel").content_margin_bottom = 6
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	p.add_child(h)
	h.add_child(_icon(icon_name, color, 20))
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", FestivalUI.font("ExtraBold"))
	l.add_theme_font_size_override("font_size", _fs(17))
	h.add_child(l)
	return p


func _challenge_chip(icon_name: String, color: Color, text: String, done: bool, cb: Callable) -> Button:
	var b := Button.new()
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.custom_minimum_size = Vector2(0, _fs(84))
	b.text = text
	b.icon = FestivalUI.icon(icon_name)
	b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
	b.add_theme_constant_override("icon_max_width", 24)
	b.add_theme_color_override("icon_normal_color", color)
	b.add_theme_color_override("icon_hover_color", color)
	b.add_theme_color_override("icon_pressed_color", color)
	b.add_theme_font_size_override("font_size", _fs(14))
	b.clip_text = true
	for k in ["normal", "hover", "pressed"]:
		var sb := FestivalUI.glass(16, 0.06 if k != "hover" else 0.1)
		sb.bg_color = Color(color, 0.16 if done else 0.08)
		sb.border_color = Color(color, 0.7 if done else 0.4)
		sb.shadow_size = 0
		sb.content_margin_left = 6
		sb.content_margin_right = 6
		b.add_theme_stylebox_override(k, sb)
	b.pressed.connect(cb)
	return b


func _nav_item(icon_name: String, text: String, cb: Callable, active: bool) -> Button:
	var b := Button.new()
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.custom_minimum_size = Vector2(0, _fs(58))
	b.text = text
	b.icon = FestivalUI.icon(icon_name)
	b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
	b.add_theme_constant_override("icon_max_width", 24)
	b.add_theme_font_size_override("font_size", _fs(12))
	var col := FestivalUI.GOLD if active else QUIET
	for k in ["font_color", "font_hover_color", "font_pressed_color"]:
		b.add_theme_color_override(k, col)
	for k in ["icon_normal_color", "icon_hover_color", "icon_pressed_color"]:
		b.add_theme_color_override(k, col)
	for k in ["normal", "hover", "pressed"]:
		b.add_theme_stylebox_override(k, StyleBoxEmpty.new())
	b.pressed.connect(cb)
	return b


## Peça desenhada em 2D (logo e medalhão): marfim, base colorida, brilho.
func _tile_card(glyph: String, glyph_color: Color, pos: Vector2, size: Vector2, base: Color, angle: float) -> Panel:
	var p := Panel.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(1.0, 0.985, 0.95)
	sb.set_corner_radius_all(int(size.x * 0.22))
	sb.border_color = base
	sb.border_width_bottom = int(size.x * 0.08)
	sb.shadow_color = Color(1.0, 0.82, 0.4, 0.55)
	sb.shadow_size = 26
	sb.anti_aliasing = true
	p.add_theme_stylebox_override("panel", sb)
	p.position = pos
	p.size = size
	p.pivot_offset = size / 2.0
	p.rotation_degrees = angle
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var l := Label.new()
	l.text = glyph
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_font_override("font", FestivalUI.cjk())
	l.add_theme_font_size_override("font_size", int(size.x * 0.62))
	l.add_theme_color_override("font_color", glyph_color)
	l.set_anchors_preset(Control.PRESET_FULL_RECT)
	l.offset_bottom = -size.x * 0.06
	p.add_child(l)
	return p


## Prende um contêiner à tela inteira com margens (lateral, topo, base).
func _fill(c: Control, side: float, top: float, bottom: float) -> void:
	if not is_instance_valid(c):
		return
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	c.offset_left = side
	c.offset_right = -side
	c.offset_top = top
	c.offset_bottom = -bottom


## Reaplica as âncoras por alguns quadros, até o layout dos textos assentar.
func _refit(c: Control, side: float, top: float, bottom: float) -> void:
	for i in 3:
		await get_tree().process_frame
		if not is_instance_valid(c):
			return
		_fill(c, side, top, bottom)


func _safe_top() -> float:
	var vp := get_viewport_rect().size
	var safe := DisplayServer.get_display_safe_area()
	var win := DisplayServer.window_get_size()
	if win.y > 0 and safe.size.y > 0:
		return clamp(safe.position.y * vp.y / float(win.y), 0.0, vp.y * 0.12)
	return 0.0


func _safe_bottom() -> float:
	var vp := get_viewport_rect().size
	var safe := DisplayServer.get_display_safe_area()
	var win := DisplayServer.window_get_size()
	if win.y > 0 and safe.size.y > 0:
		return clamp((win.y - safe.end.y) * vp.y / float(win.y), 0.0, vp.y * 0.12)
	return 0.0


## Tela de vitória: medalhão com anel arco-íris, estrelas, resumo e recompensa.
func _show_victory(stars: int, subtitle: String, actions: Array, reward_title: String, reward_sub: String,
		bonus: Array = []) -> void:
	_panel.visible = false
	_dim.visible = false
	_home.visible = false
	for c in _victory.get_children():
		_victory.remove_child(c)
		c.queue_free()
	_victory.visible = true
	var vp := get_viewport_rect().size
	var sky := NightSky.new()
	sky.lantern_count = 12
	sky.set_anchors_preset(Control.PRESET_FULL_RECT)
	_victory.add_child(sky)
	var col_w: float = min(560.0, vp.x - 40.0)
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 14)
	_victory.add_child(body)
	_fill(body, (vp.x - col_w) / 2.0, _safe_top() + 24, _safe_bottom() + 24)
	var top_space := Control.new()
	top_space.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(top_space)

	var medal := Control.new()
	var md: int = _fs(230)
	medal.custom_minimum_size = Vector2(0, md)
	body.add_child(medal)
	var cx := col_w / 2.0
	var halo := TextureRect.new()
	halo.texture = FestivalUI.glow_texture()
	halo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	halo.size = Vector2(md * 1.6, md * 1.6)
	halo.position = Vector2(cx - md * 0.8, -md * 0.3)
	halo.modulate = Color(1.0, 0.62, 0.25, 0.6)
	medal.add_child(halo)
	var ring := TextureRect.new()
	ring.texture = FestivalUI.rainbow_ring()
	ring.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ring.size = Vector2(md, md)
	ring.position = Vector2(cx - md / 2.0, 0)
	ring.pivot_offset = ring.size / 2.0
	medal.add_child(ring)
	var spin := ring.create_tween().set_loops()
	spin.tween_property(ring, "rotation", TAU, 12.0).from(0.0)
	var disc := Panel.new()
	var dsb := StyleBoxFlat.new()
	dsb.bg_color = Color(0.12, 0.15, 0.4)
	dsb.set_corner_radius_all(int(md * 0.36))
	dsb.anti_aliasing = true
	disc.add_theme_stylebox_override("panel", dsb)
	disc.size = Vector2(md * 0.72, md * 0.72)
	disc.position = Vector2(cx - md * 0.36, md * 0.14)
	disc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	medal.add_child(disc)
	var card := _tile_card("勝", Color(1.0, 0.23, 0.19), Vector2(cx - md * 0.2, md * 0.24), Vector2(md * 0.4, md * 0.52), FestivalUI.GOLD, -4.0)
	medal.add_child(card)
	card.scale = Vector2(0.4, 0.4)
	create_tween().tween_property(card, "scale", Vector2.ONE, 0.5).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

	# Estrelas aparecem uma a uma.
	var srow := HBoxContainer.new()
	srow.alignment = BoxContainer.ALIGNMENT_CENTER
	srow.add_theme_constant_override("separation", 8)
	body.add_child(srow)
	for k in 3:
		var big := k == 1
		var sz: int = _fs(68 if big else 50)
		var holder := Control.new()
		holder.custom_minimum_size = Vector2(sz, sz)
		srow.add_child(holder)
		var st := _icon("star", FestivalUI.GOLD if k < stars else Color(1, 1, 1, 0.18), sz)
		st.size = Vector2(sz, sz)
		st.pivot_offset = st.size / 2.0
		st.scale = Vector2.ZERO
		holder.add_child(st)
		if k < stars:
			var gl := TextureRect.new()
			gl.texture = FestivalUI.glow_texture()
			gl.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			gl.size = Vector2(sz, sz) * 1.8
			gl.position = -Vector2(sz, sz) * 0.4
			gl.modulate = Color(1.0, 0.82, 0.4, 0.5)
			gl.mouse_filter = Control.MOUSE_FILTER_IGNORE
			holder.add_child(gl)
			holder.move_child(gl, 0)
		var tw := create_tween()
		tw.tween_interval(0.35 + 0.22 * k)
		tw.tween_property(st, "scale", Vector2.ONE, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

	var headline: String = [I18n.t("win_good"), I18n.t("win_good"), I18n.t("win_great"), I18n.t("win_perfect")][stars]
	var title := Label.new()
	title.text = headline
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_override("font", FestivalUI.font("Black"))
	title.add_theme_font_size_override("font_size", _fs(56))
	title.add_theme_color_override("font_color", Color.WHITE)
	title.add_theme_color_override("font_shadow_color", Color(1.0, 0.6, 0.25, 0.65))
	title.add_theme_constant_override("shadow_outline_size", 26)
	body.add_child(title)
	var sub := _caption(subtitle, body, QUIET, 17)
	sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sub.custom_minimum_size = Vector2(col_w, 0)

	var stats_row := HBoxContainer.new()
	stats_row.add_theme_constant_override("separation", 10)
	body.add_child(stats_row)
	var vals := [[I18n.t("stat_time"), _fmt_time(seconds), TEXT], [I18n.t("stat_points"), _fmt_points(score), FestivalUI.GOLD], [I18n.t("stat_combo"), "x%d" % max(1, _best_combo), TEXT]]
	for v in vals:
		var g := _glass_panel(18)
		g.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		stats_row.add_child(g)
		var vb := VBoxContainer.new()
		vb.add_theme_constant_override("separation", -2)
		g.add_child(vb)
		_caption(v[0], vb, QUIET, 12)
		_value(v[1], vb, v[2], 22)

	if reward_title != "":
		var rw := _glass_panel(20)
		var rsb: StyleBoxFlat = rw.get_theme_stylebox("panel")
		rsb.border_color = Color(1.0, 0.82, 0.4, 0.5)
		body.add_child(rw)
		var rh := HBoxContainer.new()
		rh.add_theme_constant_override("separation", 12)
		rw.add_child(rh)
		var badge := Panel.new()
		var bsb := StyleBoxFlat.new()
		bsb.bg_color = FestivalUI.ORANGE
		bsb.set_corner_radius_all(12)
		bsb.shadow_color = Color(1.0, 0.48, 0.18, 0.7)
		bsb.shadow_size = 10
		badge.add_theme_stylebox_override("panel", bsb)
		badge.custom_minimum_size = Vector2(44, 44)
		badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		rh.add_child(badge)
		var bi := _icon("star", Color.WHITE, 24)
		bi.position = Vector2(10, 10)
		bi.size = Vector2(24, 24)
		badge.add_child(bi)
		var rv := VBoxContainer.new()
		rv.add_theme_constant_override("separation", -2)
		rv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		rh.add_child(rv)
		var rt := Label.new()
		rt.text = reward_title
		rt.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		rt.custom_minimum_size = Vector2(col_w - 110, 0)
		rt.add_theme_font_override("font", FestivalUI.font("ExtraBold"))
		rt.add_theme_font_size_override("font_size", _fs(16))
		rv.add_child(rt)
		var rs := Label.new()
		rs.text = reward_sub
		rs.add_theme_font_size_override("font_size", _fs(13))
		rs.add_theme_color_override("font_color", QUIET)
		rv.add_child(rs)

	if not bonus.is_empty():
		var bb := _button(bonus[0], _noop, body, 58)
		bb.icon = FestivalUI.icon("ad")
		bb.add_theme_constant_override("icon_max_width", 24)
		bb.add_theme_color_override("icon_normal_color", FestivalUI.GOLD)
		bb.pressed.connect(_on_bonus_pressed.bind(bb, bonus[1]))

	var low := Control.new()
	low.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(low)
	var brow := HBoxContainer.new()
	brow.add_theme_constant_override("separation", 12)
	body.add_child(brow)
	var home := Button.new()
	home.icon = FestivalUI.icon("home")
	home.expand_icon = true
	home.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	home.add_theme_constant_override("icon_max_width", 26)
	home.custom_minimum_size = Vector2(_fs(66), _fs(66))
	for k in ["normal", "hover", "pressed"]:
		var hsb := FestivalUI.glass(33, {"normal": 0.08, "hover": 0.13, "pressed": 0.04}[k])
		hsb.content_margin_left = 18
		hsb.content_margin_right = 18
		home.add_theme_stylebox_override(k, hsb)
	home.pressed.connect(_show_home)
	brow.add_child(home)
	if not actions.is_empty():
		var main := _button(actions[0][0], actions[0][1], brow, 76, true)
		main.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_refit(body, (vp.x - col_w) / 2.0, _safe_top() + 24, _safe_bottom() + 24)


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
		if Themes.TILE_SETS[id].has("product"):
			continue
		var need: int = Themes.TILE_SETS[id]["stars"]
		var name := I18n.t("set_tiles_fmt", [Themes.tile_set_name(id)])
		var b := _button(name if need <= total else I18n.t("locked_fmt", [name, need]), _equip.bind("tile_set", id), list, 64)
		b.disabled = need > total
		if id == settings.tile_set:
			b.text = "✓ " + b.text
	for id in Themes.TABLE_IDS:
		if Themes.TABLES[id].has("product"):
			continue
		var need: int = Themes.TABLES[id]["stars"]
		var name := I18n.t("set_table_fmt", [Themes.table_name(id)])
		var b := _button(name if need <= total else I18n.t("locked_fmt", [name, need]), _equip.bind("table", id), list, 64)
		b.disabled = need > total
		if id == settings.table:
			b.text = "✓ " + b.text
	if Shop.enabled():
		_label(I18n.t("premium_title"), list, ACCENT, 20)
		_premium_buttons(list, "theme_imperial", "imperial", "imperial", "rewards")
		_premium_buttons(list, "theme_sakura", "sakura", "sakura", "rewards")
		_premium_buttons(list, "lantern_pass", "lanterna", "", "rewards")
	if shop.owns("event_natal"):
		_label(I18n.t("event_rewards_title"), list, ACCENT, 20)
		_premium_buttons(list, "event_natal", "neve", "natal", "rewards")
	_button(I18n.t("back"), _show_home, body, 60)


func _equip(key: String, id: String, back := "rewards") -> void:
	settings.set(key, id)
	settings.save_file()
	await _apply_theme()
	if key == "table":
		_apply_hud_theme()
		_update_music()
	if back == "shop":
		_show_shop()
	elif back == "event":
		_show_event()
	else:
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
	if notifier.available():
		_button(I18n.t("set_notify_fmt", [_onoff(settings.notify)]), _toggle_notify, list, h)
	var q := I18n.t({"alta": "q_high", "baixa": "q_low"}.get(settings.quality, "q_auto_low" if settings.auto_low else "q_auto_high"))
	_button(I18n.t("set_graphics_fmt", [q]), _cycle_quality, list, h)
	_button(I18n.t("backup"), _show_backup, list, h)
	if Shop.enabled():
		_button(I18n.t("shop"), _show_shop, list, h)
		_button(I18n.t("shop_restore"), _restore_purchases, list, h)
	_button(I18n.t("privacy"), _open_privacy, list, h)
	_button(I18n.t("error_report_fmt", [ErrorLog.count()]), _show_errors, list, h)
	_button(I18n.t("how_to_play"), _start_guided, list, h)
	_button(I18n.t("back"), _show_home, body, 60)


func _cycle_lang() -> void:
	settings.lang = Themes.next_id(I18n.LANGS, settings.lang)
	I18n.lang = settings.lang
	settings.save_file()
	_refresh()
	_show_settings()


func _cycle_tile_set() -> void:
	settings.tile_set = Themes.next_unlocked(Themes.TILE_SET_IDS, Themes.TILE_SETS, settings.tile_set, stats.total_stars(), shop)
	settings.save_file()
	await _apply_theme()
	_show_settings()


func _cycle_table() -> void:
	settings.table = Themes.next_unlocked(Themes.TABLE_IDS, Themes.TABLES, settings.table, stats.total_stars(), shop)
	settings.save_file()
	await _apply_theme()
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
			await _apply_theme()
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
	var code := stats.export_code(settings, shop.to_dict())
	_code_box.text = code
	DisplayServer.clipboard_set(code)
	_backup_status.text = I18n.t("export_done")


func _do_paste() -> void:
	_code_box.text = DisplayServer.clipboard_get()


func _do_import() -> void:
	if not stats.import_code(_code_box.text, settings):
		_backup_status.text = I18n.t("import_bad")
		return
	shop.import_backup(stats.last_import_extra)
	_check_premium_themes()
	I18n.lang = settings.lang
	_backup_status.text = I18n.t("import_ok")
	view.dim_blocked = settings.dim_blocked
	view.large_tiles = settings.large_tiles
	sfx.sound_on = settings.sound
	await _apply_theme()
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
	var top_inset := _safe_top()
	var bottom_inset := _safe_bottom()
	var margin := 16.0
	var row: Control = _top.get_node("TopRow")
	row.position = Vector2(margin, top_inset + 12)
	row.size = Vector2(vp.x - margin * 2, 64)
	_combo_row.position = Vector2(margin + 4, top_inset + 12 + 64 + 12)
	_combo_row.size = Vector2(vp.x - margin * 2 - 8, 40)
	_top.size = Vector2(vp.x, top_inset + 12 + 64 + 12 + 40)
	var bw: float = min(vp.x - margin * 2, 520.0)
	_bottom.size = Vector2(bw, _fs(66) + _fs(28))
	_bottom.position = Vector2((vp.x - bw) / 2.0, vp.y - bottom_inset - 18 - _bottom.size.y)
	var area := Rect2(10, _top.size.y + 8, vp.x - 20, _bottom.position.y - _top.size.y - 16)
	view.set_area(area)
	if _panel.visible:
		_center_panel.call_deferred()
	if _home.visible:
		_show_home.call_deferred()


# ---------- Monetização ----------

const PRIVACY_URL := "https://github.com/tinho1123/mahjong-solitaire/blob/main/docs/privacidade.md"

var _shop_from_game := false


func _noop() -> void:
	pass


## Pausa para anúncio de tela cheia (só quando as regras deixam) e segue.
func _with_break(cb: Callable) -> void:
	if shop.should_interstitial(stats.won):
		await shop.show_interstitial()
	cb.call()


func _on_bonus_pressed(bb: Button, cb: Callable) -> void:
	bb.disabled = true
	cb.call(bb)


func _double_stars(gained: int, bb: Button) -> void:
	var before := stats.total_stars()
	if not await shop.show_rewarded():
		bb.disabled = false
		return
	stats.bonus_stars += gained
	stats.save_file()
	bb.text = I18n.t("ad_doubled_fmt", [stats.total_stars()])
	_toast(I18n.t("ad_doubled_fmt", [stats.total_stars()]))
	var names := _announce_unlocks(before, stats.total_stars())
	if not names.is_empty():
		_toast(I18n.t("unlocked_fmt", [names[0]]))


func _offer_hints() -> void:
	var actions: Array = []
	if shop.can_reward():
		actions.append([I18n.t("ad_hints_fmt", [Shop.AD_HINTS]), _ad_hints])
	actions.append([I18n.t("shop"), _show_shop.bind(true)])
	actions.append([I18n.t("back"), _close_panel])
	_message(I18n.t("no_hints"), I18n.t("no_hints_text_fmt", [Shop.FREE_HINTS_PER_GAME]), actions)


func _offer_shuffles() -> void:
	var actions: Array = []
	if shop.can_reward():
		actions.append([I18n.t("ad_shuffle"), _ad_shuffle])
	actions.append([I18n.t("shop"), _show_shop.bind(true)])
	actions.append([I18n.t("back"), _close_panel])
	_message(I18n.t("no_shuffles"), I18n.t("no_shuffles_text"), actions)


func _ad_hints() -> void:
	_close_panel()
	if await shop.show_rewarded():
		shop.hints += Shop.AD_HINTS
		shop.save_file()
		_toast(I18n.t("got_hints_fmt", [Shop.AD_HINTS]))


func _ad_shuffle() -> void:
	_close_panel()
	if await shop.show_rewarded():
		_do_shuffle(false, true)


func _ad_extra_time() -> void:
	_close_panel()
	if await shop.show_rewarded():
		time_ad_used = true
		bonus_time += Shop.AD_EXTRA_SECONDS
		finished = false
		has_game = true
		_refresh()
		_save()
		_toast(I18n.t("got_time_fmt", [Shop.AD_EXTRA_SECONDS / 60]))
	else:
		_message(I18n.t("time_up"), I18n.t("time_up_text"),
			[[I18n.t("restart"), _restart], [I18n.t("menu"), _show_home]])


## Se um tema pago não está mais liberado (passe venceu), volta ao Festival.
func _check_premium_themes() -> void:
	var stars := stats.total_stars()
	var fix := false
	if Themes.TILE_SETS.has(settings.tile_set) and not Themes.is_unlocked(Themes.TILE_SETS, settings.tile_set, stars, shop):
		settings.tile_set = "festival"
		fix = true
	if Themes.TABLES.has(settings.table) and not Themes.is_unlocked(Themes.TABLES, settings.table, stars, shop):
		settings.table = "festival"
		fix = true
	if fix:
		settings.save_file()


func _chip_button(icon_name: String, color: Color, text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.icon = FestivalUI.icon(icon_name)
	b.add_theme_constant_override("icon_max_width", 20)
	b.add_theme_color_override("icon_normal_color", color)
	b.add_theme_color_override("icon_hover_color", color)
	b.add_theme_color_override("icon_pressed_color", color)
	b.add_theme_font_override("font", FestivalUI.font("ExtraBold"))
	b.add_theme_font_size_override("font_size", _fs(17))
	for k in ["normal", "hover", "pressed"]:
		var sb := FestivalUI.glass(20, {"normal": 0.07, "hover": 0.12, "pressed": 0.04}[k])
		sb.border_color = Color(1.0, 0.6, 0.3, 0.45)
		sb.content_margin_top = 6
		sb.content_margin_bottom = 6
		sb.content_margin_left = 14
		sb.content_margin_right = 14
		b.add_theme_stylebox_override(k, sb)
	b.pressed.connect(cb)
	return b


func _shop_card(parent: Control, title: String, desc: String, highlight := false) -> VBoxContainer:
	var card := _glass_panel(20, 0.1 if highlight else 0.07)
	if highlight:
		var sb: StyleBoxFlat = card.get_theme_stylebox("panel")
		sb.border_color = Color(1.0, 0.6, 0.3, 0.75)
		sb.set_border_width_all(2)
		sb.shadow_color = Color(1.0, 0.45, 0.15, 0.25)
		sb.shadow_size = 14
	parent.add_child(card)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	card.add_child(v)
	var t := Label.new()
	t.text = title
	t.add_theme_font_override("font", FestivalUI.font("ExtraBold"))
	t.add_theme_font_size_override("font_size", _fs(21))
	t.add_theme_color_override("font_color", FestivalUI.GOLD if highlight else TEXT)
	v.add_child(t)
	if desc != "":
		var d := Label.new()
		d.text = desc
		d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		d.custom_minimum_size = Vector2(_text_width() - 70, 0)
		d.add_theme_font_size_override("font_size", _fs(15))
		d.add_theme_color_override("font_color", QUIET)
		v.add_child(d)
	return v


func _show_shop(from_game := false) -> void:
	_shop_from_game = from_game
	var body := _open_panel(I18n.t("shop"))
	_label(I18n.t("wallet_fmt", [shop.hints, shop.shuffles]), body, ACCENT, 20)
	if Shop.mode() == "preview":
		_label(I18n.t("shop_preview_note"), body, QUIET, 14)
	var list := _scroll_body(body, 0.56)

	# Passe da Lanterna.
	var pc := _shop_card(list, I18n.t("prod_lantern_pass"),
		I18n.t("pass_desc_fmt", [Shop.PASS_DAILY_HINTS, Shop.PASS_DAILY_SHUFFLES]), true)
	if shop.pass_active():
		var d := Time.get_date_dict_from_unix_time(shop.pass_until)
		var pa := _button(I18n.t("pass_active_fmt", ["%02d/%02d" % [d["day"], d["month"]]]), _noop, pc, 56)
		pa.disabled = true
	else:
		_button(I18n.t("pass_buy_fmt", [shop.price("lantern_pass")]), _buy.bind("lantern_pass"), pc, 66, true)

	# Remover anúncios.
	var rc := _shop_card(list, I18n.t("prod_remove_ads"), I18n.t("remove_ads_desc"))
	if shop.owns("remove_ads"):
		var ow := _button(I18n.t("shop_owned"), _noop, rc, 56)
		ow.disabled = true
	else:
		_button(shop.price("remove_ads"), _buy.bind("remove_ads"), rc, 56)

	# Pacotes.
	for id in ["pack_small", "pack_big"]:
		var p: Dictionary = Shop.PRODUCTS[id]
		var title := I18n.t("prod_" + id)
		if id == "pack_big":
			title += "  ·  " + I18n.t("best_value")
		var c := _shop_card(list, title, I18n.t("pack_desc_fmt", [p["hints"], p["shuffles"]]))
		_button(shop.price(id), _buy.bind(id), c, 56)

	# Temas premium.
	for t in [["theme_imperial", "imperial"], ["theme_sakura", "sakura"]]:
		var c := _shop_card(list, I18n.t("prod_" + t[0]), I18n.t("theme_desc"))
		_premium_buttons(c, t[0], t[1], t[1], "shop")

	# Grátis com anúncio.
	if shop.can_reward():
		var fc := _shop_card(list, I18n.t("free_title"), I18n.t("free_left_fmt", [shop.rewarded_left()]))
		var fb := _button(I18n.t("ad_hints_fmt", [Shop.AD_HINTS]), _shop_ad_hints, fc, 56)
		fb.icon = FestivalUI.icon("ad")
		fb.add_theme_constant_override("icon_max_width", 22)

	_button(I18n.t("shop_restore"), _restore_purchases, list, 56)
	_button(I18n.t("back"), _close_panel if _shop_from_game else _show_home, body, 60)


func _shop_ad_hints() -> void:
	if await shop.show_rewarded():
		shop.hints += Shop.AD_HINTS
		shop.save_file()
		_toast(I18n.t("got_hints_fmt", [Shop.AD_HINTS]))
	_show_shop(_shop_from_game)


func _premium_buttons(parent: Control, product: String, tile_id: String, table_id: String, back: String) -> void:
	if not shop.owns(product):
		var label := I18n.t("prod_" + product)
		if product == "lantern_pass":
			label = I18n.t("set_tiles_fmt", [Themes.tile_set_name(tile_id)])
		var b := _button(I18n.t("buy_fmt", [label, shop.price(product)]), _buy.bind(product, back), parent, 56)
		b.icon = FestivalUI.icon("lock")
		b.add_theme_constant_override("icon_max_width", 20)
		return
	if tile_id != "":
		var bt := _button(I18n.t("set_tiles_fmt", [Themes.tile_set_name(tile_id)]), _equip.bind("tile_set", tile_id, back), parent, 56)
		if settings.tile_set == tile_id:
			bt.text = "✓ " + bt.text
	if table_id != "":
		var bb := _button(I18n.t("set_table_fmt", [Themes.table_name(table_id)]), _equip.bind("table", table_id, back), parent, 56)
		if settings.table == table_id:
			bb.text = "✓ " + bb.text


func _buy(product: String, back := "shop") -> void:
	if await shop.purchase(product):
		_toast(I18n.t("shop_thanks"))
		if product == "lantern_pass":
			_toast(I18n.t("pass_bonus_fmt", [Shop.PASS_DAILY_HINTS, Shop.PASS_DAILY_SHUFFLES]))
	if back == "rewards":
		_show_rewards()
	else:
		_show_shop(_shop_from_game)


func _restore_purchases() -> void:
	var n := shop.restore()
	_check_premium_themes()
	_toast(I18n.t("restored_fmt", [n]) if n > 0 else I18n.t("restored_none"))


func _open_privacy() -> void:
	OS.shell_open(PRIVACY_URL)

# ---------- Zen, lembrete diário e relatório de erros ----------

## Zen alterna entre os layouts já vencidos (ou os primeiros, no começo).
func _next_zen_layout() -> String:
	var ids: Array = Layouts.all_ids()
	var won: Array = ids.filter(func(id): return stats.layouts_won.has(id))
	var pool: Array = won if won.size() >= 3 else ids.slice(0, 5)
	return pool[randi() % pool.size()]


func _enable_notify() -> void:
	_close_panel()
	settings.notify = true
	settings.save_file()
	if not notifier.has_permission():
		notifier.request_permission()
	_toast(I18n.t("notify_on"))


func _toggle_notify() -> void:
	if settings.notify:
		settings.notify = false
		settings.save_file()
		notifier.cancel()
	else:
		_enable_notify()
	_show_settings()


func _show_errors() -> void:
	var body := _open_panel(I18n.t("error_report"))
	_label(I18n.t("error_report_text"), body, QUIET, 15)
	var list := _scroll_body(body, 0.42)
	var l := _label(ErrorLog.report(40), list, TEXT, 13)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_button(I18n.t("error_copy"), _copy_errors, body, 60, true)
	_button(I18n.t("error_clear"), _clear_errors, body, 56)
	_button(I18n.t("back"), _show_settings, body, 56)


func _copy_errors() -> void:
	DisplayServer.clipboard_set(ErrorLog.report(200))
	_toast(I18n.t("copied"))


func _clear_errors() -> void:
	ErrorLog.clear()
	_show_errors()


# ---------- Eventos de temporada ----------

var _shown_theme := ""


## Aplica peças e cenário; nas fases de evento, usa o cenário do evento.
func _apply_theme(force := true) -> void:
	var table := settings.table
	if mode == "evento" and challenge.has("table"):
		table = challenge["table"]
	var key := "%s|%s|%s" % [settings.tile_set, table, settings.show_numbers]
	if key == _shown_theme and not force:
		return
	_shown_theme = key
	await view.apply_theme(settings.tile_set, table, settings.show_numbers)


func _start_event(k: int) -> void:
	var ev := Events.active()
	if ev.is_empty():
		_show_home()
		return
	var st := Events.stage(ev, k)
	_start("evento", st["layout"], 0, {"edition": ev["edition"], "k": k, "type": st["type"],
		"table": ev["table"], "reward": ev["reward"]}, st["seed"], st["difficulty"])


func _show_event() -> void:
	var ev := Events.active()
	if ev.is_empty():
		_show_home()
		return
	var ed: String = ev["edition"]
	var body := _open_panel(I18n.t("event_title"))
	_label(I18n.t("event_sub_fmt", [stats.event_count(ed), Events.STAGES, Events.days_left(ev)]), body, ACCENT, 19)
	_label(I18n.t("event_reward_text"), body, QUIET, 15)
	var list := _scroll_body(body, 0.5)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	list.add_child(grid)
	for k in Events.STAGES:
		var st := Events.stage(ev, k)
		var open := k == 0 or stats.event_done(ed, k - 1)
		var stars: int = int(stats.event_stars.get("%s#%d" % [ed, k], 0))
		var line2 := "★".repeat(stars) + "☆".repeat(3 - stars) if open else "—"
		if st["type"] == "dourado" and open:
			line2 += "  " + I18n.t("ch_golden")
		var b := _button("%d · %s\n%s" % [k + 1, Layouts.display_name(st["layout"]), line2], _start_event.bind(k), grid, 84)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.add_theme_font_size_override("font_size", _fs(17))
		b.disabled = not open
		if not open:
			b.icon = FestivalUI.icon("lock")
			b.add_theme_constant_override("icon_max_width", 18)
	if shop.owns(ev["reward"]):
		_label(I18n.t("event_reward_got"), list, GOOD, 18)
		_premium_buttons(list, ev["reward"], ev["tile_set"], ev["table"], "event")
	_button(I18n.t("back"), _show_home, body, 60)


# ---------- Primeira partida guiada ----------

var _coach: Coach
var _guide_step := 0
var _guide_target := -1   # peça destacada (-1: nenhuma; -2: botão de dica)


func _start_guided() -> void:
	if _coach == null:
		_coach = Coach.new()
		_coach.target_provider = _guide_target_pos
		_coach.next_pressed.connect(_guide_next)
		_coach.skip_pressed.connect(_guide_skip)
		_root.add_child(_coach)
	_start("guia", "tutorial", 0, {}, 4242)


func _guide_begin() -> void:
	_guide_step = 1
	_guide_pick_first()


func _guide_tile_pos(i: int) -> Vector2:
	var cam := get_viewport().get_camera_3d()
	return cam.unproject_position(view.global_transform * (view._slot_pos(i) + Vector3(0, BoardView3D.TILE_H, 0)))


func _guide_target_pos() -> Variant:
	if _guide_target == -2:
		return _btn_hint.get_global_rect().get_center()
	if _guide_target >= 0 and board.present[_guide_target] == 1:
		return _guide_tile_pos(_guide_target)
	return null


func _guide_say(key: String, next_key := "") -> void:
	_coach.show_step(I18n.t(key), I18n.t("guide_skip"), I18n.t(next_key) if next_key != "" else "")


func _guide_pick_first() -> void:
	var p := board.hint()
	_guide_target = p[0] if not p.is_empty() else -1
	_guide_say("guide_1")


func _guide_event(what: String) -> void:
	if mode != "guia" or _coach == null or finished:
		return
	match _guide_step:
		1:
			if what == "select" and view.selected != -1:
				var sel := view.selected
				var match_i := -1
				for j in board.size():
					if board.present[j] == 1 and board.can_pair(sel, j):
						match_i = j
						break
				if match_i == -1:
					_guide_say("guide_no_pair")
					return
				_guide_step = 2
				_guide_target = match_i
				_guide_say("guide_2")
		2:
			if what == "pair":
				_guide_step = 3
				_guide_target = _guide_blocked_tile()
				_guide_say("guide_3", "guide_ok")
			elif what == "select" and view.selected == -1:
				_guide_step = 1
				_guide_pick_first()
		4:
			if what == "hint":
				_guide_step = 5
				_guide_target = -1
				_guide_say("guide_5", "guide_go")


func _guide_blocked_tile() -> int:
	for i in board.size():
		if board.present[i] == 1 and not board.is_free(i) and board.slots[i].z == 0:
			return i
	return -1


func _guide_next() -> void:
	match _guide_step:
		3:
			_guide_step = 4
			_guide_target = -2
			_guide_say("guide_4")
		5:
			_guide_step = 6
			_guide_target = -1
			_coach.hide_coach()


func _guide_skip() -> void:
	_coach.hide_coach()
	settings.tutorial_done = true
	settings.save_file()
	has_game = false
	_start_level(stats.highest_unlocked_level())


func _guide_finish() -> void:
	_coach.hide_coach()
	settings.tutorial_done = true
	settings.save_file()
	has_game = false
	_show_victory(3, I18n.t("guide_done_sub"), [[I18n.t("play_level_fmt", [stats.highest_unlocked_level()]), _start_level.bind(stats.highest_unlocked_level())]],
		I18n.t("guide_done"), I18n.t("guide_done_hint"))
