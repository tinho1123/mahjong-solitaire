class_name Settings
extends RefCounted
## Preferências do jogador, salvas em user://config.cfg.

const PATH := "user://config.cfg"
const KEYS := ["tile_set", "table", "show_numbers", "dim_blocked", "sound", "music", "timer", "layout",
	"tutorial_done", "quality", "auto_low", "lang", "large_tiles", "big_text", "vibrate", "theme_v",
	"notify", "notify_asked"]

var tile_set := "festival"
var table := "festival"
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
var lang := ""
var large_tiles := false
var big_text := false
var vibrate := true
## Versão do visual: na troca para o Festival (2), todos passam a usá-lo.
var theme_v := 0
## Lembrete diário (notificação local) e se já perguntamos ao jogador.
var notify := false
var notify_asked := false


func high_quality() -> bool:
	if quality == "auto":
		return not auto_low
	return quality == "alta"


func to_dict() -> Dictionary:
	var d := {}
	for k in KEYS:
		d[k] = get(k)
	return d


func from_dict(d: Dictionary) -> void:
	for k in KEYS:
		if d.has(k) and typeof(d[k]) == typeof(get(k)):
			set(k, d[k])


func load_file() -> void:
	var cf := ConfigFile.new()
	if cf.load(PATH) == OK:
		from_dict(cf.get_value("ajustes", "tudo", {}))
		# Formato antigo (até a versão 0.3).
		for section in ["visual", "audio", "game"]:
			if cf.has_section(section):
				for k in cf.get_section_keys(section):
					if KEYS.has(k) and typeof(cf.get_value(section, k)) == typeof(get(k)):
						set(k, cf.get_value(section, k))
	if theme_v < 2:
		tile_set = "festival"
		table = "festival"
		theme_v = 2
	if lang == "":
		lang = I18n.detect()
	I18n.lang = lang


func save_file() -> void:
	var cf := ConfigFile.new()
	cf.set_value("ajustes", "tudo", to_dict())
	cf.save(PATH)
