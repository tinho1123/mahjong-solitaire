class_name Themes
extends RefCounted
## Conjuntos de peças e mesas.

const TILE_SET_IDS := ["jade", "osso", "madeira"]
const TILE_SETS := {
	"jade": {
		"name": "Marfim e jade",
		"face": Color(0.985, 0.965, 0.91),
		"body": Color(0.93, 0.89, 0.8),
		"back": Color(0.09, 0.47, 0.38),
		"roughness": 0.32,
	},
	"osso": {
		"name": "Osso",
		"face": Color(0.995, 0.985, 0.955),
		"body": Color(0.95, 0.92, 0.86),
		"back": Color(0.7, 0.55, 0.36),
		"roughness": 0.45,
	},
	"madeira": {
		"name": "Madeira",
		"face": Color(0.97, 0.92, 0.82),
		"body": Color(0.8, 0.6, 0.38),
		"back": Color(0.33, 0.19, 0.1),
		"roughness": 0.6,
	},
}

const TABLE_IDS := ["feltro", "noite", "terracota"]
const TABLES := {
	"feltro": {
		"name": "Feltro verde",
		"center": Color(0.075, 0.3, 0.2),
		"edge": Color(0.015, 0.075, 0.05),
		"panel": Color(0.04, 0.16, 0.11, 0.94),
		"button": Color(0.13, 0.36, 0.26),
	},
	"noite": {
		"name": "Noite azul",
		"center": Color(0.09, 0.17, 0.34),
		"edge": Color(0.015, 0.03, 0.08),
		"panel": Color(0.03, 0.06, 0.15, 0.94),
		"button": Color(0.14, 0.24, 0.45),
	},
	"terracota": {
		"name": "Terracota",
		"center": Color(0.4, 0.19, 0.11),
		"edge": Color(0.1, 0.04, 0.025),
		"panel": Color(0.16, 0.07, 0.04, 0.94),
		"button": Color(0.45, 0.22, 0.13),
	},
}


static func tile_set(id: String) -> Dictionary:
	return TILE_SETS.get(id, TILE_SETS["jade"])


static func table(id: String) -> Dictionary:
	return TABLES.get(id, TABLES["feltro"])


static func next_id(ids: Array, current: String) -> String:
	var i := ids.find(current)
	return ids[(i + 1) % ids.size()]
