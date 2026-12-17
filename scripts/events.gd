class_name Events
extends RefCounted
## Eventos de temporada, sem servidor: cada evento tem datas fixas no ano,
## tabuleiros próprios e uma recompensa exclusiva (peças e cenário) para
## quem completar todas as fases. Depois da data, o evento some sozinho e
## a recompensa ganha fica para sempre.

const STAGES := 10

## start/end: [mês, dia]. Se end < start, o evento atravessa o ano.
const LIST := [
	{
		"id": "natal",
		"start": [12, 15], "end": [1, 6],
		"layouts": ["arvore", "estrela", "sino", "boneco", "presente"],
		"table": "natal", "tile_set": "neve",
		"reward": "event_natal",
		"golden": [2, 5, 8],
	},
]


static func _md(d: Dictionary) -> int:
	return int(d["month"]) * 100 + int(d["day"])


static func _in_range(md: int, ev: Dictionary) -> bool:
	var a: int = ev["start"][0] * 100 + ev["start"][1]
	var b: int = ev["end"][0] * 100 + ev["end"][1]
	return md >= a and md <= b if a <= b else md >= a or md <= b


## Evento ativo na data (dicionário de Time.get_date_dict...), ou {}.
static func active(date := {}) -> Dictionary:
	var d: Dictionary = date if not date.is_empty() else Time.get_date_dict_from_system()
	for ev in LIST:
		if _in_range(_md(d), ev):
			var out: Dictionary = ev.duplicate()
			# Edição: o ano em que o evento começou (natal de jan/2027 = edição 2026).
			var year := int(d["year"])
			if ev["end"][0] < ev["start"][0] and _md(d) <= ev["end"][0] * 100 + ev["end"][1]:
				year -= 1
			out["edition"] = "%s-%d" % [ev["id"], year]
			out["end_year"] = year + (1 if ev["end"][0] < ev["start"][0] else 0)
			return out
	return {}


## Dias que faltam até o fim do evento (contando o último dia).
static func days_left(ev: Dictionary, date := {}) -> int:
	var d: Dictionary = date if not date.is_empty() else Time.get_date_dict_from_system()
	var now := Time.get_unix_time_from_datetime_dict({"year": d["year"], "month": d["month"], "day": d["day"]})
	var end := Time.get_unix_time_from_datetime_dict({"year": ev["end_year"], "month": ev["end"][0], "day": ev["end"][1]})
	return int((end - now) / 86400) + 1


## Fase k (0..9): tabuleiro, semente, dificuldade e tipo.
static func stage(ev: Dictionary, k: int) -> Dictionary:
	var layouts: Array = ev["layouts"]
	return {
		"layout": layouts[k % layouts.size()],
		"seed": hash("%s#%d" % [ev["edition"], k]) & 0x7fffffff,
		"difficulty": 0.25 + 0.06 * k,
		"type": "dourado" if k in ev["golden"] else "classico",
	}
