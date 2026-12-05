extends SceneTree
## Mede o tempo médio de quadro com qualidade alta e baixa.
## Uso: xvfb-run godot --path . --rendering-driver opengl3 -s tests/perf.gd -- LARGURA ALTURA

func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var w := 720 if args.size() < 2 else int(args[0])
	var h := 1280 if args.size() < 2 else int(args[1])
	for f in ["user://partida.json", "user://config.cfg", "user://stats.cfg"]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(f))
	root.size = Vector2i(w, h)
	var t_start := Time.get_ticks_msec()
	var scene: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(scene)
	await _frames(3)
	print("abertura até o menu: %d ms" % (Time.get_ticks_msec() - t_start))
	scene.settings.tutorial_done = true
	scene._start("livre", "tartaruga")
	scene._close_panel()
	Engine.max_fps = 0
	for high in [true, false]:
		scene.view.set_quality(high)
		await _frames(20)
		var t0 := Time.get_ticks_usec()
		var n := 120
		for i in n:
			if i % 20 == 0:
				var p: Array = scene.board.free_matching_pairs()
				if not p.is_empty():
					scene.view.tap(p[0][0])
					scene.view.tap(p[0][1])
			await process_frame
		var ms := (Time.get_ticks_usec() - t0) / 1000.0 / n
		print("qualidade %s: %.1f ms por quadro (%.0f fps)" % ["alta" if high else "baixa", ms, 1000.0 / ms])
	quit()

func _frames(n: int) -> void:
	for i in n:
		await process_frame
