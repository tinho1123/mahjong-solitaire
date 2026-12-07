class_name Notifier
extends RefCounted
## Lembrete diário com notificação local do Android (plugin JadeNotify em
## android-plugin/). Sem o plugin (PC, testes), tudo vira nada.
##
## Ao ir para o fundo, agenda um lembrete para o próximo horário bom:
##   - hoje às 19h, se os desafios de hoje não terminaram e ainda é cedo;
##   - senão, amanhã às 10h ("os desafios de hoje chegaram").
## Ao voltar para o jogo, cancela.

const ID_DAILY := 7101
const MORNING_HOUR := 10
const EVENING_HOUR := 19

var _plugin: Object = null


func _init() -> void:
	if Engine.has_singleton("JadeNotify"):
		_plugin = Engine.get_singleton("JadeNotify")


func available() -> bool:
	return _plugin != null


func has_permission() -> bool:
	return _plugin != null and bool(_plugin.call("hasPermission"))


func request_permission() -> void:
	if _plugin != null:
		_plugin.call("requestPermission")


## Segundos até a próxima hora cheia `hour` (hoje ou amanhã).
static func seconds_until(hour: int, now: Dictionary) -> int:
	var secs_now: int = int(now["hour"]) * 3600 + int(now["minute"]) * 60 + int(now["second"])
	var target := hour * 3600
	return target - secs_now if target > secs_now else 86400 - secs_now + target


## Escolhe quando e o que avisar. Devolve [segundos, chave_do_titulo, chave_do_texto].
static func plan(now: Dictionary, today_done: int, streak: int) -> Array:
	if today_done < 3 and int(now["hour"]) < EVENING_HOUR - 1:
		var key := "notif_streak_text_fmt" if streak > 0 else "notif_evening_text"
		return [seconds_until(EVENING_HOUR, now), "notif_evening_title", key]
	return [seconds_until(MORNING_HOUR, now), "notif_morning_title", "notif_morning_text"]


func schedule(today_done: int, streak: int) -> void:
	if _plugin == null:
		return
	var p := plan(Time.get_datetime_dict_from_system(), today_done, streak)
	var body := I18n.t(p[2], [streak]) if p[2].ends_with("_fmt") else I18n.t(p[2])
	_plugin.call("schedule", ID_DAILY, I18n.t(p[1]), body, int(p[0]))


func cancel() -> void:
	if _plugin != null:
		_plugin.call("cancel", ID_DAILY)
