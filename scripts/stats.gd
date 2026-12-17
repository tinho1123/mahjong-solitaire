class_name Stats
extends RefCounted
## Estatísticas, progresso, desafios diários, conquistas e backup.
## Salvo em user://stats.cfg.

const PATH := "user://stats.cfg"
const LEVEL_COUNT := 100
const CHALLENGE_TYPES := ["classico", "dourado", "tempo", "sem_ajuda"]
const TIMED_MINUTES := 10
const BACKUP_PREFIX := "MJ1:"

const ACHIEVEMENTS := ["first", "wins10", "wins50", "clean", "fast", "combo5", "streak3", "streak7",
	"streak30", "triple", "golden", "level10", "level50", "level100", "explorer", "medal"]

var played := 0
var won := 0
var best_time := {}          # layout -> segundos
var daily_done := {}         # "AAAA-MM-DD#k" -> estrelas
var best_streak := 0
var level_stars := {}        # nível (int) -> estrelas
var achievements := {}       # id -> true
var max_combo := 0
var layouts_won := {}        # layout -> true
var bonus_stars := 0         # estrelas extras (dobradas com anúncio)
var event_stars := {}        # "natal-2026#k" -> estrelas da fase do evento
var last_import_extra := {}  # dados da loja vindos do último backup importado


func load_file() -> void:
	var cf := ConfigFile.new()
	if cf.load(PATH) != OK:
		return
	_from_dict(cf.get_value("dados", "tudo", {}))
	# Formato antigo (até a versão 0.3).
	if cf.has_section("geral"):
		played = cf.get_value("geral", "played", played)
		won = cf.get_value("geral", "won", won)
		best_time = cf.get_value("geral", "best_time", best_time)
		var old: Dictionary = cf.get_value("diario", "done", {})
		for d in old:
			var key: String = d if "#" in d else d + "#0"
			daily_done[key] = old[d]
		best_streak = cf.get_value("diario", "best_streak", best_streak)
		level_stars = cf.get_value("niveis", "stars", level_stars)


func save_file() -> void:
	var cf := ConfigFile.new()
	cf.set_value("dados", "tudo", to_dict())
	cf.save(PATH)


func to_dict() -> Dictionary:
	return {
		"played": played, "won": won, "best_time": best_time, "daily_done": daily_done,
		"best_streak": best_streak, "level_stars": level_stars, "achievements": achievements,
		"max_combo": max_combo, "layouts_won": layouts_won, "bonus_stars": bonus_stars, "event_stars": event_stars,
	}


func _from_dict(d: Dictionary) -> void:
	played = int(d.get("played", 0))
	won = int(d.get("won", 0))
	best_time = d.get("best_time", {})
	daily_done = d.get("daily_done", {})
	best_streak = int(d.get("best_streak", 0))
	level_stars = {}
	var ls: Dictionary = d.get("level_stars", {})
	for k in ls:
		level_stars[int(k)] = int(ls[k])
	achievements = d.get("achievements", {})
	max_combo = int(d.get("max_combo", 0))
	layouts_won = d.get("layouts_won", {})
	bonus_stars = int(d.get("bonus_stars", 0))
	event_stars = d.get("event_stars", {})


# ---------- Datas ----------

static func today() -> String:
	return Time.get_date_string_from_system()


static func _unix(date: String) -> int:
	return Time.get_unix_time_from_datetime_string(date + "T12:00:00")


static func _day_offset(date: String, days: int) -> String:
	return Time.get_date_string_from_unix_time(_unix(date) + days * 86400)


static func _day_number(date: String) -> int:
	return int(_unix(date) / 86400)


static func days_in_month(year: int, month: int) -> int:
	var next := "%04d-%02d-01" % [year + (1 if month == 12 else 0), 1 if month == 12 else month + 1]
	return int(Time.get_datetime_dict_from_unix_time(_unix(next) - 86400)["day"])


static func weekday(date: String) -> int:
	return int(Time.get_datetime_dict_from_unix_time(_unix(date))["weekday"])


# ---------- Desafios diários ----------

## Os 3 desafios de uma data: [{type, layout, seed}].
static func challenges_for(date: String) -> Array:
	var day := _day_number(date)
	var skip := day % CHALLENGE_TYPES.size()
	var ids := Layouts.all_ids()
	var out: Array = []
	var k := 0
	for t in CHALLENGE_TYPES.size():
		if t == skip:
			continue
		out.append({
			"type": CHALLENGE_TYPES[t],
			"layout": ids[(day * 3 + k * 7) % ids.size()],
			"seed": int(date.replace("-", "")) * 10 + k,
		})
		k += 1
	return out


func challenge_stars(date: String, k: int) -> int:
	return int(daily_done.get("%s#%d" % [date, k], 0))


func day_count(date: String) -> int:
	var n := 0
	for k in 3:
		if daily_done.has("%s#%d" % [date, k]):
			n += 1
	return n


func current_streak() -> int:
	var d := today()
	if day_count(d) == 0:
		d = _day_offset(d, -1)
	var n := 0
	while day_count(d) > 0:
		n += 1
		d = _day_offset(d, -1)
	return n


func record_daily(date: String, k: int, stars: int) -> void:
	var key := "%s#%d" % [date, k]
	daily_done[key] = max(stars, int(daily_done.get(key, 0)))
	best_streak = max(best_streak, current_streak())


func month_days_done(year: int, month: int) -> int:
	var n := 0
	for day in range(1, days_in_month(year, month) + 1):
		if day_count("%04d-%02d-%02d" % [year, month, day]) > 0:
			n += 1
	return n


## 0 nenhuma, 1 bronze (10 dias), 2 prata (20), 3 ouro (todos os dias).
func month_medal(year: int, month: int) -> int:
	var n := month_days_done(year, month)
	if n >= days_in_month(year, month):
		return 3
	if n >= 20:
		return 2
	if n >= 10:
		return 1
	return 0


# ---------- Vitórias, níveis, estrelas ----------

func record_win(layout: String, seconds: float) -> void:
	won += 1
	layouts_won[layout] = true
	if not best_time.has(layout) or seconds < best_time[layout]:
		best_time[layout] = seconds


func record_level(level: int, stars: int) -> void:
	level_stars[level] = max(stars, level_stars.get(level, 0))


func highest_unlocked_level() -> int:
	var n := 1
	while level_stars.has(n) and n < LEVEL_COUNT:
		n += 1
	return n


func level_star_total() -> int:
	var t := 0
	for k in level_stars:
		t += level_stars[k]
	return t


## Estrelas para recompensas: níveis + desafios diários.
func total_stars() -> int:
	var t := level_star_total() + bonus_stars
	for k in event_stars:
		t += int(event_stars[k])
	for k in daily_done:
		t += int(daily_done[k])
	return t


## Guarda o melhor resultado da fase do evento.
func record_event(edition: String, k: int, stars: int) -> void:
	var key := "%s#%d" % [edition, k]
	event_stars[key] = max(int(event_stars.get(key, 0)), stars)


func event_done(edition: String, k: int) -> bool:
	return event_stars.has("%s#%d" % [edition, k])


func event_count(edition: String) -> int:
	var n := 0
	for k in Events.STAGES:
		if event_done(edition, k):
			n += 1
	return n


static func level_seed(level: int) -> int:
	return 100003 * level + 17


## Layouts do mais fácil ao mais difícil; novos entram a cada 8 níveis.
const LEVEL_LAYOUTS := ["escada", "plataforma", "piramide", "triangulo", "diamante", "xadrez", "tartaruga",
	"ampulheta", "olho", "colinas", "muralha", "coracao", "ponte", "borboleta", "zigue", "pilares", "cruz",
	"arena", "torres", "fortaleza"]


static func level_layout(level: int) -> String:
	var pool: int = min(LEVEL_LAYOUTS.size(), 3 + (level - 1) / 8)
	return LEVEL_LAYOUTS[(level - 1) % pool]


static func level_difficulty(level: int) -> float:
	return float(level - 1) / float(LEVEL_COUNT - 1)


# ---------- Conquistas ----------

## Marca as conquistas alcançadas; devolve as novas.
func check_achievements(ctx: Dictionary) -> Array:
	var got: Array = []
	var conds := {
		"first": won >= 1,
		"wins10": won >= 10,
		"wins50": won >= 50,
		"clean": ctx.get("clean_win", false),
		"fast": ctx.get("fast_win", false),
		"combo5": max_combo >= 5,
		"streak3": best_streak >= 3,
		"streak7": best_streak >= 7,
		"streak30": best_streak >= 30,
		"triple": ctx.get("triple", false),
		"golden": ctx.get("golden_win", false),
		"level10": level_stars.has(10),
		"level50": level_stars.has(50),
		"level100": level_stars.has(100),
		"explorer": layouts_won.size() >= 10,
		"medal": ctx.get("medal", false),
	}
	for id in ACHIEVEMENTS:
		if conds[id] and not achievements.has(id):
			achievements[id] = true
			got.append(id)
	return got


# ---------- Backup ----------

func export_code(settings: Settings, shop_data := {}) -> String:
	var data := {"v": 1, "stats": to_dict(), "settings": settings.to_dict(), "shop": shop_data}
	var raw := JSON.stringify(data).to_utf8_buffer()
	return BACKUP_PREFIX + Marshalls.raw_to_base64(raw.compress(FileAccess.COMPRESSION_GZIP))


func import_code(code: String, settings: Settings) -> bool:
	code = code.strip_edges()
	if not code.begins_with(BACKUP_PREFIX):
		return false
	var packed := Marshalls.base64_to_raw(code.substr(BACKUP_PREFIX.length()))
	if packed.is_empty():
		return false
	var raw := packed.decompress_dynamic(4 * 1024 * 1024, FileAccess.COMPRESSION_GZIP)
	var data = JSON.parse_string(raw.get_string_from_utf8())
	if typeof(data) != TYPE_DICTIONARY or not data.has("stats"):
		return false
	_from_dict(data["stats"])
	last_import_extra = data.get("shop", {})
	settings.from_dict(data.get("settings", {}))
	save_file()
	settings.save_file()
	return true
