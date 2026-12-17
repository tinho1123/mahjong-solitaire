class_name Themes
extends RefCounted
## Conjuntos de peças e mesas (cenários). "stars" = estrelas para desbloquear.

## "product": liberado por compra (ou pelo Passe da Lanterna), não por estrelas.
const TILE_SET_IDS := ["festival", "jade", "osso", "contraste", "madeira", "rubi", "obsidiana", "lanterna", "imperial", "sakura", "neve"]
const TILE_SETS := {
	"festival": {"face": Color(1.0, 0.99, 0.965), "body": Color(0.96, 0.93, 0.86), "back": Color(0.16, 0.72, 0.67), "roughness": 0.28, "stars": 0},
	"jade": {"face": Color(0.985, 0.965, 0.91), "body": Color(0.93, 0.89, 0.8), "back": Color(0.09, 0.47, 0.38), "roughness": 0.32, "stars": 0},
	"osso": {"face": Color(0.995, 0.985, 0.955), "body": Color(0.95, 0.92, 0.86), "back": Color(0.7, 0.55, 0.36), "roughness": 0.45, "stars": 0},
	"contraste": {"face": Color(1, 1, 1), "body": Color(0.86, 0.86, 0.86), "back": Color(0.05, 0.05, 0.08), "roughness": 0.5, "stars": 0, "contrast": true},
	"madeira": {"face": Color(0.97, 0.92, 0.82), "body": Color(0.8, 0.6, 0.38), "back": Color(0.33, 0.19, 0.1), "roughness": 0.6, "stars": 30},
	"rubi": {"face": Color(0.99, 0.96, 0.92), "body": Color(0.95, 0.9, 0.84), "back": Color(0.62, 0.06, 0.12), "roughness": 0.3, "stars": 80},
	"obsidiana": {"face": Color(0.96, 0.95, 0.92), "body": Color(0.16, 0.16, 0.19), "back": Color(0.05, 0.05, 0.06), "roughness": 0.2, "stars": 150},
	"lanterna": {"face": Color(1.0, 0.975, 0.92), "body": Color(0.98, 0.86, 0.6), "back": Color(0.95, 0.42, 0.12), "roughness": 0.22, "stars": 0, "product": "lantern_pass"},
	"imperial": {"face": Color(0.99, 0.96, 0.88), "body": Color(0.86, 0.68, 0.3), "back": Color(0.07, 0.06, 0.08), "roughness": 0.18, "stars": 0, "product": "theme_imperial"},
	"neve": {"face": Color(1.0, 1.0, 1.0), "body": Color(0.86, 0.92, 1.0), "back": Color(0.72, 0.1, 0.14), "roughness": 0.25, "stars": 0, "product": "event_natal"},
	"sakura": {"face": Color(1.0, 0.975, 0.975), "body": Color(0.97, 0.88, 0.9), "back": Color(0.86, 0.42, 0.56), "roughness": 0.3, "stars": 0, "product": "theme_sakura"},
}

## pattern: 0 feltro, 1 madeira, 2 areia, 3 pedra
## particles: none, fireflies, petals, lanterns
const TABLE_IDS := ["festival", "feltro", "noite", "terracota", "jardim", "templo", "imperial", "sakura", "natal"]
const TABLES := {
	"festival": {"center": Color(0.14, 0.19, 0.43), "edge": Color(0.03, 0.043, 0.14), "panel": Color(0.055, 0.075, 0.2, 0.94), "button": Color(0.14, 0.2, 0.45), "pattern": 0, "particles": "lanterns", "stars": 0},
	"feltro": {"center": Color(0.075, 0.3, 0.2), "edge": Color(0.015, 0.075, 0.05), "panel": Color(0.04, 0.16, 0.11, 0.94), "button": Color(0.13, 0.36, 0.26), "pattern": 0, "particles": "none", "stars": 0},
	"noite": {"center": Color(0.09, 0.17, 0.34), "edge": Color(0.015, 0.03, 0.08), "panel": Color(0.03, 0.06, 0.15, 0.94), "button": Color(0.14, 0.24, 0.45), "pattern": 0, "particles": "fireflies", "stars": 0},
	"terracota": {"center": Color(0.42, 0.21, 0.13), "edge": Color(0.1, 0.04, 0.025), "panel": Color(0.16, 0.07, 0.04, 0.94), "button": Color(0.45, 0.22, 0.13), "pattern": 3, "particles": "none", "stars": 20},
	"jardim": {"center": Color(0.66, 0.6, 0.47), "edge": Color(0.2, 0.2, 0.15), "panel": Color(0.16, 0.18, 0.13, 0.94), "button": Color(0.33, 0.4, 0.28), "pattern": 2, "particles": "petals", "stars": 60},
	"templo": {"center": Color(0.36, 0.12, 0.07), "edge": Color(0.06, 0.02, 0.015), "panel": Color(0.14, 0.04, 0.03, 0.94), "button": Color(0.5, 0.14, 0.08), "pattern": 1, "particles": "lanterns", "stars": 120},
	"imperial": {"center": Color(0.22, 0.05, 0.06), "edge": Color(0.04, 0.01, 0.015), "panel": Color(0.1, 0.03, 0.03, 0.94), "button": Color(0.45, 0.12, 0.1), "pattern": 3, "particles": "fireflies", "stars": 0, "product": "theme_imperial"},
	"natal": {"center": Color(0.07, 0.24, 0.17), "edge": Color(0.01, 0.05, 0.04), "panel": Color(0.04, 0.1, 0.08, 0.94), "button": Color(0.55, 0.1, 0.12), "pattern": 2, "particles": "snow", "stars": 0, "product": "event_natal"},
	"sakura": {"center": Color(0.93, 0.78, 0.8), "edge": Color(0.45, 0.28, 0.36), "panel": Color(0.24, 0.12, 0.18, 0.94), "button": Color(0.55, 0.28, 0.4), "pattern": 2, "particles": "petals", "stars": 0, "product": "theme_sakura"},
}


static func tile_set(id: String) -> Dictionary:
	return TILE_SETS.get(id, TILE_SETS["festival"])


static func table(id: String) -> Dictionary:
	return TABLES.get(id, TABLES["festival"])


static func tile_set_name(id: String) -> String:
	return I18n.t("ts_" + id)


static func table_name(id: String) -> String:
	return I18n.t("tb_" + id)


static func next_id(ids: Array, current: String) -> String:
	var i := ids.find(current)
	return ids[(i + 1) % ids.size()]


## Liberado por estrelas ou por compra (shop pode ser null).
static func is_unlocked(defs: Dictionary, id: String, stars: int, shop: Shop) -> bool:
	var d: Dictionary = defs[id]
	if d.has("product"):
		return shop != null and shop.owns(d["product"])
	return d["stars"] <= stars


## Próximo item desbloqueado (pula os bloqueados).
static func next_unlocked(ids: Array, defs: Dictionary, current: String, stars: int, shop: Shop = null) -> String:
	var i := ids.find(current)
	for k in range(1, ids.size() + 1):
		var id: String = ids[(i + k) % ids.size()]
		if is_unlocked(defs, id, stars, shop):
			return id
	return current
