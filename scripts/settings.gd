class_name Settings
extends RefCounted
## Preferências do jogador, salvas em user://config.cfg.

const PATH := "user://config.cfg"

var tile_set := "jade"
var table := "feltro"
var show_numbers := false
var dim_blocked := true
var sound := true
var music := false
var timer := false
var layout := "tartaruga"
var tutorial_done := false
## "auto", "alta" ou "baixa". No automático, auto_low guarda se já
## detectamos que o aparelho precisa da qualidade baixa.
var quality := "auto"
var auto_low := false


func high_quality() -> bool:
	if quality == "auto":
		return not auto_low
	return quality == "alta"


func load_file() -> void:
	var cf := ConfigFile.new()
	if cf.load(PATH) != OK:
		return
	tile_set = cf.get_value("visual", "tile_set", tile_set)
	table = cf.get_value("visual", "table", table)
	show_numbers = cf.get_value("visual", "show_numbers", show_numbers)
	dim_blocked = cf.get_value("visual", "dim_blocked", dim_blocked)
	sound = cf.get_value("audio", "sound", sound)
	music = cf.get_value("audio", "music", music)
	timer = cf.get_value("game", "timer", timer)
	layout = cf.get_value("game", "layout", layout)
	tutorial_done = cf.get_value("game", "tutorial_done", tutorial_done)
	quality = cf.get_value("visual", "quality", quality)
	auto_low = cf.get_value("visual", "auto_low", auto_low)


func save_file() -> void:
	var cf := ConfigFile.new()
	cf.set_value("visual", "tile_set", tile_set)
	cf.set_value("visual", "table", table)
	cf.set_value("visual", "show_numbers", show_numbers)
	cf.set_value("visual", "dim_blocked", dim_blocked)
	cf.set_value("audio", "sound", sound)
	cf.set_value("audio", "music", music)
	cf.set_value("game", "timer", timer)
	cf.set_value("game", "layout", layout)
	cf.set_value("game", "tutorial_done", tutorial_done)
	cf.set_value("visual", "quality", quality)
	cf.set_value("visual", "auto_low", auto_low)
	cf.save(PATH)
