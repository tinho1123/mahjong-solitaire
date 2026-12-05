class_name Stats
extends RefCounted
## Estatísticas e progresso, salvos em user://stats.cfg.

const PATH := "user://stats.cfg"
const LEVEL_COUNT := 100

var played := 0
var won := 0
var best_time := {}          # layout -> segundos
var daily_done := {}         # "AAAA-MM-DD" -> estrelas
var best_streak := 0
var level_stars := {}        # nível (int) -> estrelas


func load_file() -> void:
	var cf := ConfigFile.new()
	if cf.load(PATH) != OK:
		return
	played = cf.get_value("geral", "played", 0)
	won = cf.get_value("geral", "won", 0)
	best_time = cf.get_value("geral", "best_time", {})
	daily_done = cf.get_value("diario", "done", {})
	best_streak = cf.get_value("diario", "best_streak", 0)
	level_stars = cf.get_value("niveis", "stars", {})


func save_file() -> void:
	var cf := ConfigFile.new()
	cf.set_value("geral", "played", played)
	cf.set_value("geral", "won", won)
	cf.set_value("geral", "best_time", best_time)
	cf.set_value("diario", "done", daily_done)
	cf.set_value("diario", "best_streak", best_streak)
	cf.set_value("niveis", "stars", level_stars)
	cf.save(PATH)


static func today() -> String:
	return Time.get_date_string_from_system()


static func _day_offset(date: String, days: int) -> String:
	var unix := Time.get_unix_time_from_datetime_string(date + "T12:00:00")
	return Time.get_date_string_from_unix_time(unix + days * 86400)


## Dias seguidos de desafio diário concluído, terminando hoje ou ontem.
func current_streak() -> int:
	var d := today()
	if not daily_done.has(d):
		d = _day_offset(d, -1)
	var n := 0
	while daily_done.has(d):
		n += 1
		d = _day_offset(d, -1)
	return n


func record_win(layout: String, seconds: float) -> void:
	won += 1
	if not best_time.has(layout) or seconds < best_time[layout]:
		best_time[layout] = seconds


func record_daily(date: String, stars: int) -> void:
	daily_done[date] = max(stars, daily_done.get(date, 0))
	best_streak = max(best_streak, current_streak())


func record_level(level: int, stars: int) -> void:
	level_stars[level] = max(stars, level_stars.get(level, 0))


func highest_unlocked_level() -> int:
	var n := 1
	while level_stars.has(n) and n < LEVEL_COUNT:
		n += 1
	return n


func total_stars() -> int:
	var t := 0
	for k in level_stars:
		t += level_stars[k]
	return t


## Seed e layout do desafio de uma data.
static func daily_seed(date: String) -> int:
	return int(date.replace("-", ""))


static func _day_number(date: String) -> int:
	return int(Time.get_unix_time_from_datetime_string(date + "T12:00:00") / 86400)


static func daily_layout(date: String) -> String:
	return Layouts.IDS[_day_number(date) % Layouts.IDS.size()]


## Dias ímpares: Peças Douradas; pares: Clássico.
static func daily_golden(date: String) -> bool:
	return _day_number(date) % 2 == 1


static func level_seed(level: int) -> int:
	return 100003 * level + 17


## Layouts do mais fácil ao mais difícil; novos entram a cada 12 níveis.
const LEVEL_LAYOUTS := ["escada", "piramide", "diamante", "tartaruga", "colinas", "borboleta", "cruz", "torres", "fortaleza"]


static func level_layout(level: int) -> String:
	var pool: int = min(LEVEL_LAYOUTS.size(), 3 + (level - 1) / 12)
	return LEVEL_LAYOUTS[(level - 1) % pool]


## 0 no nível 1, 1 no nível 100.
static func level_difficulty(level: int) -> float:
	return float(level - 1) / float(LEVEL_COUNT - 1)
