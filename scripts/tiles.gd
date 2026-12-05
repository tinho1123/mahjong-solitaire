class_name Tiles
extends RefCounted
## Tipos de peça. 42 faces:
##   0-8   Caracteres 1-9
##   9-17  Círculos 1-9
##   18-26 Bambus 1-9
##   27-30 Ventos (Leste, Sul, Oeste, Norte)
##   31-33 Dragões (Vermelho, Verde, Branco)
##   34-37 Flores (combinam entre si)
##   38-41 Estações (combinam entre si)

const CHARACTERS := 0
const CIRCLES := 9
const BAMBOO := 18
const WINDS := 27
const DRAGONS := 31
const FLOWERS := 34
const SEASONS := 38
const KIND_COUNT := 42


## Grupo de combinação: peças com o mesmo grupo formam par.
static func group(kind: int) -> int:
	if kind >= SEASONS:
		return SEASONS
	if kind >= FLOWERS:
		return FLOWERS
	return kind


static func matches(a: int, b: int) -> bool:
	return group(a) == group(b)


## Lista de pares de tipos para um jogo de 144 peças (72 pares).
static func full_set_pairs() -> Array:
	var pairs: Array = []
	for k in FLOWERS:
		pairs.append([k, k])
		pairs.append([k, k])
	pairs.append([FLOWERS, FLOWERS + 1])
	pairs.append([FLOWERS + 2, FLOWERS + 3])
	pairs.append([SEASONS, SEASONS + 1])
	pairs.append([SEASONS + 2, SEASONS + 3])
	return pairs
