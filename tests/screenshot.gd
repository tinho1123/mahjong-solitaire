extends SceneTree
## Passa pelas telas principais e salva screenshots em /tmp/shots.
## Uso: xvfb-run godot --path . --rendering-driver opengl3 -s tests/screenshot.gd -- LARGURA ALTURA

var tag := ""
var scene: Node


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var w := 720 if args.size() < 2 else int(args[0])
	var h := 1280 if args.size() < 2 else int(args[1])
	tag = "%dx%d" % [w, h]
	DirAccess.make_dir_recursive_absolute("/tmp/shots")
	for f in ["user://partida.json", "user://config.cfg", "user://stats.cfg", "user://loja.cfg"]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(f))
	# Configuração fixa: português e qualidade alta, para comparar imagens.
	var cfg := Settings.new()
	cfg.lang = "pt"
	cfg.quality = "alta"
	cfg.save_file()
	root.size = Vector2i(w, h)
	scene = load("res://scenes/main.tscn").instantiate()
	root.add_child(scene)
	await _frames(15)
	_shot("01_menu")

	# Primeira partida guiada (o primeiro "jogar" sempre abre o guia).
	scene._start("livre", "tartaruga")
	await _frames(45)
	_shot("02_guia_1")
	var gv: BoardView3D = scene.view
	gv.tap(scene._guide_target)
	await _frames(10)
	_shot("02_guia_2")
	gv.tap(scene._guide_target)
	await _frames(20)
	_shot("02_guia_3")
	scene._guide_next()
	await _frames(10)
	_shot("02_guia_4")
	scene._on_hint()
	await _frames(10)
	_shot("02_guia_5")
	scene._guide_next()
	var gb: Board = scene.board
	for guard in 30:
		var hp := gb.hint()
		if hp.is_empty():
			break
		gv.selected = -1
		gv.tap(hp[0])
		gv.tap(hp[1])
		await _frames(2)
	await _frames(40)
	_shot("02_guia_fim")
	scene._start("livre", "tartaruga")
	await _frames(40)

	var b: Board = scene.board
	var v: BoardView3D = scene.view
	for k in 6:
		var p: Array = b.solution[k]
		v.tap(p[0])
		v.tap(p[1])
	await _frames(4)
	_shot("03_jogando_combo")

	await _panel("_show_settings", "04_ajustes")
	await _panel("_show_daily", "05_desafios", [Stats.today()])
	scene.stats.record_daily(Stats.today(), 0, 3)
	scene.stats.record_daily(Stats._day_offset(Stats.today(), -2), 1, 2)
	await _panel("_show_calendar", "06_calendario", [0, 0])
	scene.stats.won = 1
	scene.stats.check_achievements({"clean_win": true})
	await _panel("_show_achievements", "07_conquistas")
	await _panel("_show_rewards", "08_recompensas")
	await _panel("_show_backup", "09_backup")
	scene._do_export()
	await _frames(2)
	_shot("09b_backup_exportado")
	await _panel("_show_layouts", "10_layouts")

	var themes := [["madeira", "jardim", true], ["obsidiana", "templo", false], ["contraste", "noite", false], ["rubi", "terracota", false]]
	var layouts := ["coracao", "arena", "ampulheta", "pilares"]
	for i in themes.size():
		var t: Array = themes[i]
		await v.apply_theme(t[0], t[1], t[2])
		scene.settings.table = t[1]
		scene._apply_hud_theme()
		scene._start("livre", layouts[i])
		await _frames(60)
		_shot("11_tema_%s_%s" % [t[0], t[1]])

	await v.apply_theme("jade", "feltro", false)
	scene.settings.table = "feltro"
	scene._apply_hud_theme()
	var day := "2026-12-05"
	var list := Stats.challenges_for(day)
	for k in 3:
		scene._start_challenge(day, k)
		await _frames(50)
		_shot("12_desafio_%s" % list[k]["type"])

	scene._start_level(60)
	await _frames(70)
	_shot("13_nivel60")

	for lang in ["en", "es"]:
		I18n.lang = lang
		scene.settings.lang = lang
		scene._refresh()
		scene._show_home()
		await _frames(3)
		_shot("14_menu_%s" % lang)
	I18n.lang = "pt"
	scene.settings.lang = "pt"

	scene.settings.big_text = true
	scene.settings.large_tiles = true
	v.large_tiles = true
	scene._apply_hud_theme()
	scene._start("livre", "tartaruga")
	await _frames(60)
	_shot("15_acessibilidade")

	var bd: Board = scene.board
	for k in bd.solution.size():
		var p: Array = bd.solution[k]
		v.selected = -1
		v.tap(p[0])
		v.tap(p[1])
	await _frames(45)
	_shot("16_vitoria")

	# Monetização (modo teste).
	await _panel("_show_shop", "17_loja")
	scene._start_level(2)
	await _frames(30)
	scene.free_hints_left = 0
	scene._refresh()
	await _panel("_offer_hints", "18_sem_dicas")
	scene._close_panel()
	scene.shop.show_rewarded()
	await _frames(20)
	_shot("19_anuncio_teste")
	for c in scene.shop._layer.get_children():
		c.queue_free()
	scene.shop._busy = false
	await _frames(5)
	var bl: Board = scene.board
	for k in bl.solution.size():
		var p: Array = bl.solution[k]
		v.selected = -1
		v.tap(p[0])
		v.tap(p[1])
	await _frames(45)
	_shot("20_vitoria_nivel")

	scene._start("zen", "tartaruga")
	await _frames(40)
	_shot("21_zen")
	await _panel("_show_errors", "22_relatorio_erros")

	# Evento de Natal (se estiver nas datas).
	if not Events.active().is_empty():
		scene._show_home()
		await _frames(20)
		_shot("23_home_evento")
		await _panel("_show_event", "24_evento")
		for k in 5:
			scene.stats.record_event(Events.active()["edition"], k, 3)
		scene._start_event(5)
		await _frames(90)
		_shot("25_evento_fase")
		scene._start_event(3)
		await _frames(90)
		_shot("26_evento_boneco")
	quit()


func _panel(method: String, name: String, args := []) -> void:
	scene.callv(method, args)
	await _frames(3)
	_shot(name)


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _shot(name: String) -> void:
	root.get_texture().get_image().save_png("/tmp/shots/%s_%s.png" % [tag, name])
	print("salvo ", name)
