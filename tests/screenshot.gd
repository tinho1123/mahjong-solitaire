extends SceneTree
## Abre o jogo, passa pelas telas principais e salva screenshots em /tmp/shots.
## Uso: xvfb-run godot --path . --rendering-driver opengl3 -s tests/screenshot.gd -- LARGURA ALTURA

var tag := ""


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var w := 720 if args.size() < 2 else int(args[0])
	var h := 1280 if args.size() < 2 else int(args[1])
	tag = "%dx%d" % [w, h]
	DirAccess.make_dir_recursive_absolute("/tmp/shots")
	for f in ["user://partida.json", "user://config.cfg", "user://stats.cfg"]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(f))
	root.size = Vector2i(w, h)
	var scene: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(scene)
	await _frames(15)
	_shot("1_menu")

	scene._start("livre", "tartaruga")
	await _frames(5)
	_shot("2_tutorial")
	scene._close_panel()
	scene.settings.tutorial_done = true

	var b: Board = scene.board
	var v: BoardView3D = scene.view
	for k in 6:
		var p: Array = b.solution[k]
		v.tap(p[0])
		v.tap(p[1])
	await _frames(30)
	var pairs := b.free_matching_pairs()
	if not pairs.is_empty():
		v.tap(pairs[0][0])
	await _frames(3)
	_shot("3_jogando")

	scene._show_settings()
	await _frames(3)
	_shot("4_ajustes")

	scene.settings.tile_set = "madeira"
	scene.settings.table = "noite"
	scene.settings.show_numbers = true
	scene.settings.timer = true
	await v.apply_theme("madeira", "noite", true)
	scene._apply_hud_theme()
	scene._close_panel()
	scene._refresh()
	await _frames(5)
	_shot("5_madeira_noite")

	scene.settings.tile_set = "osso"
	scene.settings.table = "terracota"
	scene.settings.show_numbers = false
	await v.apply_theme("osso", "terracota", false)
	scene._apply_hud_theme()
	scene._start("livre", "piramide")
	await _frames(5)
	_shot("6_osso_piramide")

	for id in ["fortaleza", "cruz", "colinas"]:
		scene._start("livre", id)
		await _frames(5)
		_shot("7_" + id)

	scene._show_levels()
	await _frames(3)
	_shot("8_niveis")

	scene._start_daily()
	var bd: Board = scene.board
	for k in bd.solution.size():
		var p: Array = bd.solution[k]
		v.selected = -1
		v.tap(p[0])
		v.tap(p[1])
	await _frames(40)
	_shot("9_vitoria_diario")
	quit()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _shot(name: String) -> void:
	root.get_texture().get_image().save_png("/tmp/shots/%s_%s.png" % [tag, name])
	print("salvo ", name)
