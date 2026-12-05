extends SceneTree
## Abre o jogo, faz algumas jogadas e salva screenshots em /tmp/shots.
## Uso: xvfb-run godot --path . --rendering-driver opengl3 -s tests/screenshot.gd -- LARGURA ALTURA

func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var w := 720 if args.size() < 2 else int(args[0])
	var h := 1280 if args.size() < 2 else int(args[1])
	DirAccess.make_dir_recursive_absolute("/tmp/shots")
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://partida.json"))
	root.size = Vector2i(w, h)
	var scene: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(scene)
	await _frames(5)
	_shot("%dx%d_inicio" % [w, h])
	var b: Board = scene.board
	var v: BoardView = scene.view
	for k in 6:
		var p: Array = b.solution[k]
		v.tap(p[0])
		v.tap(p[1])
	await _frames(30)
	var free_pair := b.free_matching_pairs()
	if not free_pair.is_empty():
		v.tap(free_pair[0][0])
	scene._on_hint()
	await _frames(3)
	_shot("%dx%d_jogando" % [w, h])
	v._zoom_at(Vector2(w, h) / 2.0, 2.0)
	await _frames(3)
	_shot("%dx%d_zoom" % [w, h])
	v.reset_zoom()
	for k in range(6, b.solution.size()):
		var p: Array = b.solution[k]
		v.selected = -1
		v.tap(p[0])
		v.tap(p[1])
	await _frames(30)
	_shot("%dx%d_vitoria" % [w, h])
	quit()

func _frames(n: int) -> void:
	for i in n:
		await process_frame

func _shot(name: String) -> void:
	root.get_texture().get_image().save_png("/tmp/shots/%s.png" % name)
	print("salvo ", name)
