extends SceneTree
## Testes da lógica. Rodar com:
##   godot --headless --path . -s tests/test_board.gd -- [quantidade_de_seeds]

var failures := 0


func check(cond: bool, msg: String) -> void:
	if not cond:
		failures += 1
		printerr("FALHOU: ", msg)


func replay_solution(b: Board) -> bool:
	for p in b.solution:
		if not b.remove_pair(p[0], p[1]):
			return false
	return b.is_won()


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var count := 300 if args.is_empty() else int(args[0])
	var layout := Layouts.turtle()
	check(layout.size() == 144, "Tartaruga deve ter 144 posições, tem %d" % layout.size())

	var unique := {}
	for s in layout:
		unique[s] = true
	check(unique.size() == 144, "posições repetidas no layout")

	var b := Board.new()
	b.setup(layout)

	var start := Time.get_ticks_msec()
	for s in count:
		check(b.new_game(s), "seed %d: gerador não encontrou tabuleiro" % s)
		var counts := {}
		for k in b.kinds:
			counts[Tiles.group(k)] = counts.get(Tiles.group(k), 0) + 1
		var ok_counts := true
		for g in counts:
			if counts[g] != 4:
				ok_counts = false
		check(ok_counts and counts.size() == 36, "seed %d: contagem de faces errada" % s)
		check(replay_solution(b), "seed %d: solução registrada não resolve" % s)
	var gen_ms := Time.get_ticks_msec() - start

	# Determinismo.
	b.new_game(42)
	var first := b.kinds.duplicate()
	b.new_game(42)
	check(first == b.kinds, "mesmo seed deve gerar o mesmo tabuleiro")

	# Embaralhar no meio da partida continua solucionável.
	var shuffled_ok := 0
	for s in 50:
		b.new_game(1000 + s)
		for k in 30:
			var p: Array = b.solution[k]
			b.remove_pair(p[0], p[1])
		if b.shuffle_remaining():
			check(b.remaining() == 84, "seed %d: embaralhar mudou o número de peças" % s)
			check(replay_solution(b), "seed %d: tabuleiro embaralhado sem solução" % s)
			shuffled_ok += 1
	check(shuffled_ok == 50, "embaralhar falhou em %d de 50" % (50 - shuffled_ok))

	# Desfazer.
	b.new_game(7)
	var p0: Array = b.solution[0]
	b.remove_pair(p0[0], p0[1])
	check(b.remaining() == 142, "remover par")
	b.undo()
	check(b.remaining() == 144 and b.history.is_empty(), "desfazer")

	# Peça coberta não pode sair; dica sempre válida no início.
	b.new_game(9)
	var top := layout.find(Vector3i(13, 7, 4))
	check(b.is_free(top), "peça do topo começa livre")
	check(not b.is_free(layout.find(Vector3i(12, 6, 3))), "peça sob o topo começa bloqueada")
	var h := b.hint()
	check(h.size() == 2 and b.can_pair(h[0], h[1]), "dica válida")

	print("%d seeds geradas em %d ms (%.1f ms/seed)" % [count, gen_ms, float(gen_ms) / count])
	if failures == 0:
		print("OK: todos os testes passaram")
	else:
		printerr("%d falhas" % failures)
	quit(1 if failures > 0 else 0)
