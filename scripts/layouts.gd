class_name Layouts
extends RefCounted
## Layouts de tabuleiro. Coordenadas em meias-peças: cada peça ocupa
## [x, x+2) x [y, y+2) na sua camada z. Todos têm 144 posições.

const IDS := ["tartaruga", "piramide", "fortaleza", "cruz", "colinas"]
const NAMES := {
	"tartaruga": "Tartaruga",
	"piramide": "Pirâmide",
	"fortaleza": "Fortaleza",
	"cruz": "Cruz",
	"colinas": "Duas Colinas",
}


static func get_slots(id: String) -> Array[Vector3i]:
	match id:
		"piramide":
			return pyramid()
		"fortaleza":
			return fortress()
		"cruz":
			return cross()
		"colinas":
			return two_hills()
	return turtle()


static func display_name(id: String) -> String:
	return NAMES.get(id, id)


## Adiciona um retângulo de peças (colunas e linhas em peças inteiras).
static func _rect(slots: Array[Vector3i], c0: int, c1: int, r0: int, r1: int, z: int) -> void:
	for r in range(r0, r1 + 1):
		for c in range(c0, c1 + 1):
			slots.append(Vector3i(c * 2, r * 2, z))


## Layout clássico "Tartaruga" com 5 camadas.
static func turtle() -> Array[Vector3i]:
	var slots: Array[Vector3i] = []
	var rows := [
		[1, 12], [3, 10], [2, 11], [1, 12],
		[1, 12], [2, 11], [3, 10], [1, 12],
	]
	for r in rows.size():
		for c in range(rows[r][0], rows[r][1] + 1):
			slots.append(Vector3i(c * 2, r * 2, 0))
	slots.append(Vector3i(0, 7, 0))
	slots.append(Vector3i(26, 7, 0))
	slots.append(Vector3i(28, 7, 0))
	_rect(slots, 4, 9, 1, 6, 1)
	_rect(slots, 5, 8, 2, 5, 2)
	_rect(slots, 6, 7, 3, 4, 3)
	slots.append(Vector3i(13, 7, 4))
	return slots


## Pirâmide: 9x8, 7x6, 5x4, 3x2 e 2x2 no topo.
static func pyramid() -> Array[Vector3i]:
	var slots: Array[Vector3i] = []
	_rect(slots, 0, 8, 0, 7, 0)
	_rect(slots, 1, 7, 1, 6, 1)
	_rect(slots, 2, 6, 2, 5, 2)
	_rect(slots, 3, 5, 3, 4, 3)
	for y in [6, 8]:
		for x in [7, 9]:
			slots.append(Vector3i(x, y, 4))
	return slots


## Fortaleza: muralha 14x6, alas laterais, torres e portão.
static func fortress() -> Array[Vector3i]:
	var slots: Array[Vector3i] = []
	_rect(slots, 0, 13, 0, 5, 0)
	_rect(slots, 0, 2, 0, 5, 1)
	_rect(slots, 11, 13, 0, 5, 1)
	for c in range(5, 9):
		slots.append(Vector3i(c * 2, 5, 1))
	_rect(slots, 0, 1, 0, 1, 2)
	_rect(slots, 0, 1, 4, 5, 2)
	_rect(slots, 12, 13, 0, 1, 2)
	_rect(slots, 12, 13, 4, 5, 2)
	for p in [Vector2i(1, 1), Vector2i(1, 9), Vector2i(25, 1), Vector2i(25, 9)]:
		slots.append(Vector3i(p.x, p.y, 3))
	return slots


## Cruz: braços largos com o centro em quatro camadas.
static func cross() -> Array[Vector3i]:
	var slots: Array[Vector3i] = []
	_rect(slots, 5, 8, 0, 11, 0)
	_rect(slots, 1, 4, 4, 7, 0)
	_rect(slots, 9, 12, 4, 7, 0)
	_rect(slots, 0, 0, 5, 6, 0)
	_rect(slots, 13, 13, 5, 6, 0)
	_rect(slots, 6, 7, 1, 3, 1)
	_rect(slots, 6, 7, 8, 10, 1)
	_rect(slots, 2, 4, 5, 6, 1)
	_rect(slots, 9, 11, 5, 6, 1)
	_rect(slots, 5, 8, 4, 7, 1)
	_rect(slots, 5, 8, 4, 7, 2)
	_rect(slots, 6, 7, 5, 6, 3)
	return slots


## Duas Colinas: duas pirâmides ligadas por uma ponte.
static func two_hills() -> Array[Vector3i]:
	var slots: Array[Vector3i] = []
	_rect(slots, 0, 5, 0, 5, 0)
	_rect(slots, 6, 7, 0, 5, 0)
	_rect(slots, 8, 13, 0, 5, 0)
	_rect(slots, 0, 13, 6, 6, 0)
	_rect(slots, 1, 4, 1, 4, 1)
	_rect(slots, 9, 12, 1, 4, 1)
	_rect(slots, 6, 7, 2, 3, 1)
	_rect(slots, 2, 3, 2, 3, 2)
	_rect(slots, 10, 11, 2, 3, 2)
	slots.append(Vector3i(5, 5, 3))
	slots.append(Vector3i(21, 5, 3))
	return slots
