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
	# Todos os layouts: 144 posições únicas, sem sobreposição na mesma
	# camada, peças de cima apoiadas, e gerador sempre solucionável.
	var all_layouts: Array = Layouts.all_ids().duplicate()
	for ev in Events.LIST:
		for lid in ev["layouts"]:
			check(not Layouts.all_ids().has(lid), "%s (evento) fora do jogo livre" % lid)
			all_layouts.append(lid)
	for id in all_layouts:
		var slots := Layouts.get_slots(id)
		check(slots.size() == 144, "%s deve ter 144 posições, tem %d" % [id, slots.size()])
		for i in slots.size():
			var a := slots[i]
			var supported := a.z == 0
			for j in slots.size():
				if i == j:
					continue
				var c := slots[j]
				var overlap: bool = abs(a.x - c.x) < 2 and abs(a.y - c.y) < 2
				if overlap and a.z == c.z:
					check(false, "%s: peças sobrepostas em %s e %s" % [id, a, c])
				if overlap and c.z == a.z - 1:
					supported = true
			check(supported, "%s: peça flutuando em %s" % [id, a])
		var lb := Board.new()
		lb.setup(slots)
		var t0 := Time.get_ticks_msec()
		for s in count:
			check(lb.new_game(s), "%s seed %d: gerador falhou" % [id, s])
			check(replay_solution(lb), "%s seed %d: sem solução" % [id, s])
		print("%-10s %d seeds em %d ms" % [id, count, Time.get_ticks_msec() - t0])

	var layout := Layouts.turtle()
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

	# Refazer.
	b.new_game(11)
	var q0: Array = b.solution[0]
	var q1: Array = b.solution[1]
	b.remove_pair(q0[0], q0[1])
	b.remove_pair(q1[0], q1[1])
	b.undo()
	b.undo()
	check(b.remaining() == 144 and b.redo_stack.size() == 2, "desfazer duas vezes")
	b.redo()
	check(b.remaining() == 142 and b.redo_stack.size() == 1, "refazer")
	var free_now := b.free_matching_pairs()
	b.remove_pair(free_now[0][0], free_now[0][1])
	check(b.redo_stack.is_empty(), "jogada nova limpa o refazer")

	# Peças douradas: 4 pares que pertencem à solução.
	b.new_game(20261205)
	b.mark_golden(4)
	check(b.golden_total() == 8 and b.golden_remaining() == 8, "8 peças douradas")
	var golden_ok := true
	for i in b.size():
		if b.golden[i] == 1:
			var found := false
			for p in b.solution:
				if (p[0] == i or p[1] == i) and b.golden[p[0]] == 1 and b.golden[p[1]] == 1:
					found = true
			golden_ok = golden_ok and found
	check(golden_ok, "douradas formam pares da solução")

	# Dificuldade: fácil deve ter taxa de vitória aleatória >= difícil.
	var t1 := Time.get_ticks_msec()
	b.new_game_with_difficulty(500, 0.0)
	var easy := b.playout_win_rate(30, 1)
	b.new_game_with_difficulty(500, 1.0)
	var hard := b.playout_win_rate(30, 1)
	print("dificuldade: fácil %.2f, difícil %.2f (%d ms)" % [easy, hard, Time.get_ticks_msec() - t1])
	check(easy >= hard, "fácil deve vencer mais em jogadas aleatórias")

	# Desafios diários: 3 por dia, determinísticos, tipos distintos.
	var c1 := Stats.challenges_for("2026-12-05")
	var c2 := Stats.challenges_for("2026-12-05")
	check(c1.size() == 3 and c1 == c2, "3 desafios determinísticos por dia")
	var types := {}
	for c in c1:
		types[c["type"]] = true
		check(Layouts.all_ids().has(c["layout"]), "layout do desafio existe")
	check(types.size() == 3, "tipos de desafio distintos")
	check(Stats.days_in_month(2026, 2) == 28 and Stats.days_in_month(2028, 2) == 29 and Stats.days_in_month(2026, 12) == 31, "dias no mês")

	# Estatísticas, sequência, medalha e backup.
	var st := Stats.new()
	var today := Stats.today()
	st.record_daily(today, 0, 3)
	st.record_daily(Stats._day_offset(today, -1), 1, 2)
	check(st.current_streak() == 2, "sequência de 2 dias")
	check(st.day_count(today) == 1, "contagem do dia")
	st.record_level(1, 3)
	st.record_win("tartaruga", 120.0)
	check(st.total_stars() == 8, "estrelas: níveis + desafios = 8, deu %d" % st.total_stars())
	var got := st.check_achievements({"clean_win": true})
	check(got.has("first") and got.has("clean"), "conquistas básicas")
	var cfg := Settings.new()
	cfg.tile_set = "osso"
	cfg.lang = "es"
	var code := st.export_code(cfg)
	var st2 := Stats.new()
	var cfg2 := Settings.new()
	check(st2.import_code(code, cfg2), "importar backup")
	check(st2.total_stars() == 8 and st2.won == 1 and cfg2.tile_set == "osso" and cfg2.lang == "es", "backup preserva dados")
	check(not st2.import_code("lixo", cfg2), "backup inválido é recusado")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Stats.PATH))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Settings.PATH))

	# Monetização: carteira, compras, passe e regras de anúncio.
	var sh := Shop.new()
	sh.install_day = "2000-01-01"
	sh.grant("pack_small")
	check(sh.hints == 15 and sh.shuffles == 5, "pacote pequeno entrega dicas e embaralhamentos")
	check(sh.spend("hints") and sh.hints == 14, "gastar dica da carteira")
	check(not sh.owns("remove_ads") and not sh.ads_removed(), "sem compra, com anúncios")
	sh.games_since_ad = 5
	check(not sh.should_interstitial(2), "sem tela cheia antes de 5 vitórias")
	check(sh.should_interstitial(10), "tela cheia liberada depois das regras")
	sh.games_since_ad = 1
	check(not sh.should_interstitial(10), "no máximo 1 a cada 3 partidas")
	sh.games_since_ad = 5
	sh.last_rewarded = Shop.now()
	check(not sh.should_interstitial(10), "nada de tela cheia logo após recompensa")
	sh.last_rewarded = 0
	sh.install_day = Stats.today()
	check(not sh.should_interstitial(10), "nada de tela cheia no primeiro dia")
	sh.install_day = "2000-01-01"
	sh.grant("remove_ads")
	check(sh.ads_removed() and not sh.should_interstitial(10), "remover anúncios tira a tela cheia")
	var sp := Shop.new()
	sp.grant("lantern_pass")
	check(sp.pass_active() and sp.ads_removed(), "passe ativo tira anúncios")
	check(sp.hints == Shop.PASS_DAILY_HINTS and not sp.claim_pass_bonus(), "bônus do passe só 1 vez por dia")
	check(Themes.is_unlocked(Themes.TILE_SETS, "lanterna", 0, sp) and not Themes.is_unlocked(Themes.TILE_SETS, "lanterna", 999, sh), "peças do passe exigem passe")
	check(not Themes.is_unlocked(Themes.TABLES, "imperial", 999, null), "tema pago não sai com estrelas")
	var st3 := Stats.new()
	var code3 := st3.export_code(Settings.new(), sp.to_dict())
	var st4 := Stats.new()
	check(st4.import_code(code3, Settings.new()) and int(st4.last_import_extra.get("hints", 0)) == Shop.PASS_DAILY_HINTS, "backup leva a carteira")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Shop.PATH))
	sh.free()
	sp.free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Stats.PATH))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Settings.PATH))

	# Presente diário, lembrete e registro de erros.
	var sg := Shop.new()
	check(sg.claim_daily_gift() and sg.hints == 1 and not sg.claim_daily_gift(), "presente diário 1 vez por dia")
	sg.free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Shop.PATH))
	var pm := Notifier.plan({"hour": 8, "minute": 0, "second": 0}, 0, 0)
	check(pm[0] == 11 * 3600 and pm[1] == "notif_evening_title", "lembrete das 19h se os desafios estão pendentes")
	var pn := Notifier.plan({"hour": 21, "minute": 30, "second": 0}, 0, 4)
	check(pn[0] == 12 * 3600 + 1800 and pn[1] == "notif_morning_title", "lembrete das 10h do dia seguinte")
	var pd := Notifier.plan({"hour": 9, "minute": 0, "second": 0}, 3, 4)
	check(pd[0] == 3600, "desafios feitos: lembrete só de manhã")
	ErrorLog.clear()
	ErrorLog.write("teste")
	check(ErrorLog.count() == 1 and ErrorLog.report().contains("teste"), "registro de erros grava e relata")
	ErrorLog.clear()

	# Tabuleiro da partida guiada: pequeno, fora da lista e sempre com solução.
	var tb := Board.new()
	tb.setup(Layouts.get_slots("tutorial"))
	check(tb.size() == 24 and not Layouts.all_ids().has("tutorial"), "tabuleiro do guia: 24 peças, fora do jogo livre")
	check(tb.new_game(4242) and replay_solution(tb), "tabuleiro do guia tem solução")

	# Eventos: datas, edição na virada do ano, fases e recompensa.
	check(Events.active({"year": 2026, "month": 12, "day": 14}).is_empty(), "natal ainda não começou em 14/12")
	var ev1 := Events.active({"year": 2026, "month": 12, "day": 24})
	check(ev1.get("edition", "") == "natal-2026", "natal ativo em 24/12")
	var ev2 := Events.active({"year": 2027, "month": 1, "day": 3})
	check(ev2.get("edition", "") == "natal-2026", "natal de janeiro é a edição do ano anterior")
	check(Events.days_left(ev2, {"year": 2027, "month": 1, "day": 3}) == 4, "faltam 4 dias em 3/1")
	check(Events.days_left(ev1, {"year": 2026, "month": 12, "day": 24}) == 14, "faltam 14 dias em 24/12")
	check(Events.active({"year": 2027, "month": 1, "day": 7}).is_empty(), "natal some em 7/1")
	check(Events.stage(ev1, 0)["seed"] == Events.stage(ev1, 0)["seed"] and Events.stage(ev1, 2)["type"] == "dourado", "fases fixas por edição")
	var se := Stats.new()
	for k in Events.STAGES:
		se.record_event("natal-2026", k, 2)
	check(se.event_count("natal-2026") == Events.STAGES and se.total_stars() == 20, "fases do evento contam estrelas")
	check(Themes.TABLES["natal"]["product"] == "event_natal", "cenário de Natal é recompensa do evento")

	# Textos: as 3 línguas têm as mesmas chaves.
	for l in I18n.LANGS:
		for k in I18n.STRINGS["pt"]:
			check(I18n.STRINGS[l].has(k), "tradução faltando: %s.%s" % [l, k])

	print("%d seeds geradas em %d ms (%.1f ms/seed)" % [count, gen_ms, float(gen_ms) / count])
	if failures == 0:
		print("OK: todos os testes passaram")
	else:
		printerr("%d falhas" % failures)
	quit(1 if failures > 0 else 0)
