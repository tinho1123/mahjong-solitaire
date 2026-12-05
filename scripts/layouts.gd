class_name Layouts
extends RefCounted
## Layouts de tabuleiro. Coordenadas em meias-peças: cada peça ocupa
## [x, x+2) x [y, y+2) na sua camada z.


## Layout clássico "Tartaruga" com 144 peças em 5 camadas.
static func turtle() -> Array[Vector3i]:
	var slots: Array[Vector3i] = []
	# Camada 0: linhas com larguras variadas (colunas em peças inteiras).
	var rows := [
		[1, 12], [3, 10], [2, 11], [1, 12],
		[1, 12], [2, 11], [3, 10], [1, 12],
	]
	for r in rows.size():
		for c in range(rows[r][0], rows[r][1] + 1):
			slots.append(Vector3i(c * 2, r * 2, 0))
	# Pontas da tartaruga (meio entre as linhas 3 e 4).
	slots.append(Vector3i(0, 7, 0))
	slots.append(Vector3i(26, 7, 0))
	slots.append(Vector3i(28, 7, 0))
	# Camada 1: 6x6.
	for r in range(1, 7):
		for c in range(4, 10):
			slots.append(Vector3i(c * 2, r * 2, 1))
	# Camada 2: 4x4.
	for r in range(2, 6):
		for c in range(5, 9):
			slots.append(Vector3i(c * 2, r * 2, 2))
	# Camada 3: 2x2.
	for r in range(3, 5):
		for c in range(6, 8):
			slots.append(Vector3i(c * 2, r * 2, 3))
	# Camada 4: peça do topo, centralizada sobre as 4 de baixo.
	slots.append(Vector3i(13, 7, 4))
	return slots
