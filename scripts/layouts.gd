class_name Layouts
extends RefCounted
## Layouts de tabuleiro. Coordenadas em meias-peças: cada peça ocupa
## [x, x+2) x [y, y+2) na sua camada z. Todos têm 144 posições.

const BUILTIN := ["tartaruga", "piramide", "fortaleza", "cruz", "colinas", "diamante", "torres", "escada", "borboleta"]
const EXTRA_PATH := "res://assets/layouts.json"
const NAMES := {
	"tartaruga": "Tartaruga",
	"piramide": "Pirâmide",
	"fortaleza": "Fortaleza",
	"cruz": "Cruz",
	"colinas": "Duas Colinas",
	"diamante": "Diamante",
	"torres": "Torres",
	"escada": "Escada",
	"borboleta": "Borboleta",
}


## Todos os ids: os 9 em código + os do assets/layouts.json (sem os de evento).
static var IDS: Array = []
static var _extra := {}


static func _ensure_loaded() -> void:
	if not IDS.is_empty():
		return
	IDS = BUILTIN.duplicate()
	var f := FileAccess.open(EXTRA_PATH, FileAccess.READ)
	if f == null:
		return
	var data = JSON.parse_string(f.get_as_text())
	if typeof(data) != TYPE_DICTIONARY:
		return
	for id in data:
		_extra[id] = data[id]
		if not data[id].has("event"):
			IDS.append(id)


static func all_ids() -> Array:
	_ensure_loaded()
	return IDS


static func get_slots(id: String) -> Array[Vector3i]:
	_ensure_loaded()
	if _extra.has(id):
		var out: Array[Vector3i] = []
		for p in _extra[id]["slots"]:
			out.append(Vector3i(int(p[0]), int(p[1]), int(p[2])))
		return out
	match id:
		"piramide":
			return pyramid()
		"fortaleza":
			return fortress()
		"cruz":
			return cross()
		"colinas":
			return two_hills()
		"diamante":
			return diamond()
		"torres":
			return towers()
		"escada":
			return stairs()
		"borboleta":
			return butterfly()
	return turtle()


static func display_name(id: String) -> String:
	_ensure_loaded()
	if _extra.has(id):
		var names: Dictionary = _extra[id]["name"]
		return names.get(I18n.lang, names.get("pt", id))
	return I18n.t("layout_" + id)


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


## Linhas centralizadas na coluna 7 (larguras pares).
static func _centered_rows(slots: Array[Vector3i], first_row: int, widths: Array, z: int) -> void:
	for k in widths.size():
		var w: int = widths[k]
		if w > 0:
			_rect(slots, 7 - w / 2, 7 + w / 2 - 1, first_row + k, first_row + k, z)


## Diamante: losango em quatro camadas, com pontas laterais.
static func diamond() -> Array[Vector3i]:
	var slots: Array[Vector3i] = []
	_centered_rows(slots, 0, [2, 4, 6, 8, 10, 12, 12, 10, 8, 6, 4, 2], 0)
	_rect(slots, 0, 0, 5, 6, 0)
	_rect(slots, 13, 13, 5, 6, 0)
	_centered_rows(slots, 2, [2, 4, 6, 8, 8, 6, 4, 2], 1)
	_centered_rows(slots, 4, [2, 4, 4, 2], 2)
	_centered_rows(slots, 5, [2, 2], 3)
	return slots


## Torres: quatro torres ligadas por muralhas.
static func towers() -> Array[Vector3i]:
	var slots: Array[Vector3i] = []
	for origin in [Vector2i(0, 0), Vector2i(7, 0), Vector2i(0, 6), Vector2i(7, 6)]:
		_rect(slots, origin.x, origin.x + 3, origin.y, origin.y + 3, 0)
		var hx: int = origin.x * 2
		var hy: int = origin.y * 2
		for dy in [1, 3, 5]:
			for dx in [1, 3, 5]:
				slots.append(Vector3i(hx + dx, hy + dy, 1))
		for dy in [2, 4]:
			for dx in [2, 4]:
				slots.append(Vector3i(hx + dx, hy + dy, 2))
		slots.append(Vector3i(hx + 3, hy + 3, 3))
	_rect(slots, 4, 6, 1, 2, 0)
	_rect(slots, 4, 6, 7, 8, 0)
	_rect(slots, 1, 2, 4, 5, 0)
	_rect(slots, 8, 9, 4, 5, 0)
	for y in [8, 10]:
		for x in [9, 11]:
			slots.append(Vector3i(x, y, 0))
	return slots


## Escada: três degraus subindo para a direita.
static func stairs() -> Array[Vector3i]:
	var slots: Array[Vector3i] = []
	_rect(slots, 0, 11, 0, 5, 0)
	_rect(slots, 4, 11, 0, 5, 1)
	_rect(slots, 8, 11, 0, 5, 2)
	return slots


## Borboleta: asas em triângulo e corpo alto no meio.
static func butterfly() -> Array[Vector3i]:
	var slots: Array[Vector3i] = []
	_rect(slots, 6, 7, 0, 9, 0)
	var wing := [5, 4, 3, 2, 1, 1, 2, 3, 4, 5]
	var wing_top := [3, 2, 1, 0, 0, 0, 0, 1, 2, 3]
	for r in wing.size():
		var w: int = wing[r]
		_rect(slots, 6 - w, 5, r, r, 0)
		_rect(slots, 8, 7 + w, r, r, 0)
		var t: int = wing_top[r]
		if t > 0:
			_rect(slots, 6 - t, 5, r, r, 1)
			_rect(slots, 8, 7 + t, r, r, 1)
	_rect(slots, 6, 7, 1, 8, 1)
	_rect(slots, 6, 7, 2, 7, 2)
	_rect(slots, 6, 7, 3, 6, 3)
	_rect(slots, 6, 7, 4, 5, 4)
	return slots
