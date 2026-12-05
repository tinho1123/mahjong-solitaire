class_name Board
extends RefCounted
## Estado e regras do Mahjong Solitaire, sem nenhuma dependência de UI.
##
## Geração solucionável: com o tabuleiro cheio (sem faces), simulamos uma
## partida tirando pares de posições livres ao acaso. A ordem de remoção
## encontrada é uma solução; só então distribuímos as faces nesses pares.

var slots: Array[Vector3i] = []
var kinds := PackedInt32Array()
var present := PackedByteArray()
## Índices que cobrem cada posição (camada de cima, com sobreposição).
var above: Array = []
var left: Array = []
var right: Array = []
## Pilha de jogadas: [a, b] (índices das posições).
var history: Array = []
## Jogadas desfeitas que ainda podem ser refeitas.
var redo_stack: Array = []
## 1 nas posições com peça dourada (modo Peças Douradas).
var golden := PackedByteArray()
## Solução registrada pelo gerador (útil para testes e para depuração).
var solution: Array = []
var seed_used := 0

var _rng := RandomNumberGenerator.new()

const MAX_ATTEMPTS := 500


func setup(layout: Array[Vector3i]) -> void:
	slots = layout
	var n := slots.size()
	kinds.resize(n)
	present.resize(n)
	golden.resize(n)
	golden.fill(0)
	above.clear()
	left.clear()
	right.clear()
	for i in n:
		var s := slots[i]
		var up := PackedInt32Array()
		var l := PackedInt32Array()
		var r := PackedInt32Array()
		for j in n:
			if i == j:
				continue
			var t := slots[j]
			var dy: int = abs(t.y - s.y)
			if t.z == s.z + 1 and abs(t.x - s.x) < 2 and dy < 2:
				up.append(j)
			elif t.z == s.z and dy < 2:
				if t.x == s.x - 2:
					l.append(j)
				elif t.x == s.x + 2:
					r.append(j)
		above.append(up)
		left.append(l)
		right.append(r)


func size() -> int:
	return slots.size()


func remaining() -> int:
	var c := 0
	for p in present:
		c += p
	return c


func is_won() -> bool:
	return remaining() == 0


func is_free(i: int) -> bool:
	return present[i] == 1 and _free_in(i, present)


func _any_present(list: PackedInt32Array, occ: PackedByteArray) -> bool:
	for j in list:
		if occ[j] == 1:
			return true
	return false


func _free_in(i: int, occ: PackedByteArray) -> bool:
	if _any_present(above[i], occ):
		return false
	return not _any_present(left[i], occ) or not _any_present(right[i], occ)


## Simula remoções aleatórias de pares livres. Devolve a ordem de remoção
## ou [] se travar.
func _plan_removal(occ_in: PackedByteArray) -> Array:
	var occ := occ_in.duplicate()
	var count := 0
	for p in occ:
		count += p
	var plan: Array = []
	while count > 0:
		var free := PackedInt32Array()
		for i in occ.size():
			if occ[i] == 1 and _free_in(i, occ):
				free.append(i)
		if free.size() < 2:
			return []
		var a := free[_rng.randi_range(0, free.size() - 1)]
		var b := a
		while b == a:
			b = free[_rng.randi_range(0, free.size() - 1)]
		plan.append([a, b])
		occ[a] = 0
		occ[b] = 0
		count -= 2
	return plan


func _shuffle(arr: Array) -> void:
	for i in range(arr.size() - 1, 0, -1):
		var j := _rng.randi_range(0, i)
		var tmp = arr[i]
		arr[i] = arr[j]
		arr[j] = tmp


func _assign(plan: Array, pairs: Array) -> void:
	_shuffle(pairs)
	for k in plan.size():
		var p: Array = plan[k]
		var face: Array = pairs[k]
		if _rng.randi() % 2 == 0:
			kinds[p[0]] = face[0]
			kinds[p[1]] = face[1]
		else:
			kinds[p[0]] = face[1]
			kinds[p[1]] = face[0]


## Novo jogo. Mesmo seed => mesmo tabuleiro.
func new_game(game_seed: int) -> bool:
	seed_used = game_seed
	_rng.seed = game_seed
	var full := PackedByteArray()
	full.resize(size())
	full.fill(1)
	for attempt in MAX_ATTEMPTS:
		var plan := _plan_removal(full)
		if plan.is_empty():
			continue
		kinds.fill(-1)
		_assign(plan, Tiles.full_set_pairs())
		present = full.duplicate()
		history.clear()
		redo_stack.clear()
		golden.fill(0)
		solution = plan
		return true
	return false


## Redistribui as faces restantes mantendo o jogo solucionável.
## Devolve false se a forma atual não tiver solução possível.
func shuffle_remaining() -> bool:
	for attempt in MAX_ATTEMPTS:
		var plan := _plan_removal(present)
		if plan.is_empty():
			continue
		var by_group := {}
		for i in size():
			if present[i] == 1:
				var g := Tiles.group(kinds[i])
				if not by_group.has(g):
					by_group[g] = []
				by_group[g].append(kinds[i])
		var pairs: Array = []
		for g in by_group:
			var list: Array = by_group[g]
			_shuffle(list)
			for k in range(0, list.size(), 2):
				pairs.append([list[k], list[k + 1]])
		_assign(plan, pairs)
		history.clear()
		redo_stack.clear()
		solution = plan
		return true
	return false


func can_pair(a: int, b: int) -> bool:
	return a != b and is_free(a) and is_free(b) and Tiles.matches(kinds[a], kinds[b])


func remove_pair(a: int, b: int) -> bool:
	if not can_pair(a, b):
		return false
	present[a] = 0
	present[b] = 0
	history.append([a, b])
	redo_stack.clear()
	return true


func undo() -> Array:
	if history.is_empty():
		return []
	var last: Array = history.pop_back()
	present[last[0]] = 1
	present[last[1]] = 1
	redo_stack.append(last)
	return last


func redo() -> Array:
	if redo_stack.is_empty():
		return []
	var next: Array = redo_stack.pop_back()
	present[next[0]] = 0
	present[next[1]] = 0
	history.append(next)
	return next


## Marca `pairs` pares da solução como dourados, escolhidos entre os
## que saem na segunda metade (ficam mais escondidos).
func mark_golden(pairs: int) -> void:
	golden.fill(0)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_used * 31 + 7
	var candidates: Array = []
	for k in range(solution.size() / 2, solution.size()):
		candidates.append(k)
	for i in range(candidates.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp = candidates[i]
		candidates[i] = candidates[j]
		candidates[j] = tmp
	for k in min(pairs, candidates.size()):
		var p: Array = solution[candidates[k]]
		golden[p[0]] = 1
		golden[p[1]] = 1


func golden_total() -> int:
	var c := 0
	for g in golden:
		c += g
	return c


func golden_remaining() -> int:
	var c := 0
	for i in size():
		c += golden[i] * present[i]
	return c


## Fração de partidas aleatórias (pares livres escolhidos ao acaso) que
## terminam vencidas. Alta = tabuleiro fácil.
func playout_win_rate(trials: int, playout_seed: int) -> float:
	var saved := present.duplicate()
	var rng := RandomNumberGenerator.new()
	rng.seed = playout_seed
	var wins := 0
	for t in trials:
		present = saved.duplicate()
		while true:
			var pairs := free_matching_pairs()
			if pairs.is_empty():
				break
			var p: Array = pairs[rng.randi_range(0, pairs.size() - 1)]
			present[p[0]] = 0
			present[p[1]] = 0
		if remaining() == 0:
			wins += 1
	present = saved
	return float(wins) / trials


## Gera alguns candidatos e escolhe pela dificuldade (0 = mais fácil,
## 1 = mais difícil). Determinístico para o mesmo base_seed.
func new_game_with_difficulty(base_seed: int, difficulty: float, candidates := 6, trials := 10) -> void:
	var scored: Array = []
	for k in candidates:
		var sd := base_seed + k * 7919
		new_game(sd)
		scored.append([playout_win_rate(trials, sd), sd])
	scored.sort_custom(func(a, b): return a[0] > b[0] or (a[0] == b[0] and a[1] < b[1]))
	var idx := int(round(clamp(difficulty, 0.0, 1.0) * (candidates - 1)))
	new_game(scored[idx][1])


func free_matching_pairs() -> Array:
	var by_group := {}
	for i in size():
		if is_free(i):
			var g := Tiles.group(kinds[i])
			if not by_group.has(g):
				by_group[g] = []
			by_group[g].append(i)
	var pairs: Array = []
	for g in by_group:
		var list: Array = by_group[g]
		for x in list.size():
			for y in range(x + 1, list.size()):
				pairs.append([list[x], list[y]])
	return pairs


func has_moves() -> bool:
	return not free_matching_pairs().is_empty()


## Sugere o par que mais libera outras peças.
func hint() -> Array:
	var pairs := free_matching_pairs()
	if pairs.is_empty():
		return []
	var best: Array = pairs[0]
	var best_score := -1
	var before := 0
	for i in size():
		if is_free(i):
			before += 1
	for p in pairs:
		present[p[0]] = 0
		present[p[1]] = 0
		var after := 0
		for i in size():
			if is_free(i):
				after += 1
		present[p[0]] = 1
		present[p[1]] = 1
		var score := after - before
		if score > best_score:
			best_score = score
			best = p
	return best
