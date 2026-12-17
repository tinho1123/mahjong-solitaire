class_name Shop
extends Node
## Monetização do Jade Lantern: carteira de dicas e embaralhamentos,
## compras (remover anúncios, pacotes, temas premium, Passe da Lanterna)
## e anúncios (com recompensa e de tela cheia).
##
## O modo vem de ProjectSettings "jade/monetization/mode":
##   off     -> sem nada disso: dicas ilimitadas, como antes.
##   preview -> tudo funciona com anúncios e compras DE TESTE (nada é cobrado
##              e nenhum SDK é chamado). É o modo das APKs do GitHub.
##   live    -> AdMob e Google Play Billing reais (só na versão da loja).
##
## Regras para não perder jogadores:
##   - Anúncio com recompensa só quando o jogador toca no botão.
##   - Tela cheia só entre partidas, nunca no primeiro dia nem nas
##     primeiras 5 vitórias, no máximo 1 a cada 3 partidas e 4 minutos,
##     e nunca logo depois de um anúncio com recompensa.
##   - "Remover anúncios" e o Passe tiram a tela cheia; a recompensa fica.

signal changed

const PATH := "user://loja.cfg"
const FREE_HINTS_PER_GAME := 3
const REWARDED_PER_DAY := 15
const AD_HINTS := 2
const AD_SHUFFLES := 1
const AD_EXTRA_SECONDS := 120

const INTERSTITIAL_MIN_WINS := 5
const INTERSTITIAL_EVERY_GAMES := 3
const INTERSTITIAL_MIN_SECONDS := 240
const INTERSTITIAL_AFTER_REWARDED := 120

const PASS_DAYS := 30
const PASS_DAILY_HINTS := 5
const PASS_DAILY_SHUFFLES := 2
const DAILY_GIFT_HINTS := 1

## kind: once (não consumível), consumable ou subscription.
const PRODUCTS := {
	"lantern_pass": {"kind": "subscription", "brl": "R$ 9,90", "usd": "US$ 2.99"},
	"remove_ads": {"kind": "once", "brl": "R$ 14,90", "usd": "US$ 3.99"},
	"pack_small": {"kind": "consumable", "brl": "R$ 4,90", "usd": "US$ 0.99", "hints": 15, "shuffles": 5},
	"pack_big": {"kind": "consumable", "brl": "R$ 12,90", "usd": "US$ 2.99", "hints": 60, "shuffles": 20},
	"theme_imperial": {"kind": "once", "brl": "R$ 7,90", "usd": "US$ 1.99"},
	"theme_sakura": {"kind": "once", "brl": "R$ 7,90", "usd": "US$ 1.99"},
}
const PRODUCT_IDS := ["lantern_pass", "remove_ads", "pack_small", "pack_big", "theme_imperial", "theme_sakura"]

# Carteira e histórico (salvos em user://loja.cfg e no código de backup).
var hints := 0
var shuffles := 0
var owned := {}               # produto -> true
var pass_until := 0           # unix
var pass_claim := ""          # último dia em que o bônus do passe foi entregue
var install_day := ""
var games_since_ad := 0
var last_interstitial := 0
var last_rewarded := 0
var rewarded_day := ""
var rewarded_count := 0
var gift_day := ""

var _layer: CanvasLayer
var _busy := false


static func mode() -> String:
	var m: String = ProjectSettings.get_setting("jade/monetization/mode", "preview")
	return m if m in ["off", "preview", "live"] else "preview"


static func enabled() -> bool:
	return mode() != "off"


func _ready() -> void:
	_layer = CanvasLayer.new()
	_layer.layer = 50
	add_child(_layer)
	load_file()
	if install_day == "":
		install_day = Stats.today()
		save_file()


# ---------- Persistência ----------

func to_dict() -> Dictionary:
	return {
		"hints": hints, "shuffles": shuffles, "owned": owned, "pass_until": pass_until,
		"pass_claim": pass_claim, "install_day": install_day, "games_since_ad": games_since_ad,
		"last_interstitial": last_interstitial, "last_rewarded": last_rewarded,
		"rewarded_day": rewarded_day, "rewarded_count": rewarded_count, "gift_day": gift_day,
	}


func from_dict(d: Dictionary) -> void:
	hints = int(d.get("hints", 0))
	shuffles = int(d.get("shuffles", 0))
	owned = d.get("owned", {})
	pass_until = int(d.get("pass_until", 0))
	pass_claim = str(d.get("pass_claim", ""))
	install_day = str(d.get("install_day", ""))
	games_since_ad = int(d.get("games_since_ad", 0))
	last_interstitial = int(d.get("last_interstitial", 0))
	last_rewarded = int(d.get("last_rewarded", 0))
	rewarded_day = str(d.get("rewarded_day", ""))
	rewarded_count = int(d.get("rewarded_count", 0))
	gift_day = str(d.get("gift_day", ""))


## Dados vindos de um código de backup. Na versão da loja, compras e passe
## voltam pelo Google Play (Restaurar compras), não pelo código.
func import_backup(d: Dictionary) -> void:
	if d.is_empty():
		return
	hints = max(hints, int(d.get("hints", 0)))
	shuffles = max(shuffles, int(d.get("shuffles", 0)))
	for k in d.get("owned", {}):
		if mode() != "live" or str(k).begins_with("event_"):
			owned[k] = true
	if mode() != "live":
		pass_until = max(pass_until, int(d.get("pass_until", 0)))
	if str(d.get("install_day", "")) != "":
		install_day = str(d["install_day"])
	save_file()


func load_file() -> void:
	var cf := ConfigFile.new()
	if cf.load(PATH) == OK:
		from_dict(cf.get_value("loja", "tudo", {}))


func save_file() -> void:
	var cf := ConfigFile.new()
	cf.set_value("loja", "tudo", to_dict())
	cf.save(PATH)
	changed.emit()


# ---------- Estado ----------

static func now() -> int:
	return int(Time.get_unix_time_from_system())


func pass_active() -> bool:
	return pass_until > now()


func owns(product: String) -> bool:
	if product == "lantern_pass":
		return pass_active()
	return owned.has(product)


func ads_removed() -> bool:
	return owns("remove_ads") or pass_active()


func price(product: String) -> String:
	var p: Dictionary = PRODUCTS[product]
	return p["brl"] if I18n.lang == "pt" else p["usd"]


func rewarded_left() -> int:
	if rewarded_day != Stats.today():
		return REWARDED_PER_DAY
	return max(0, REWARDED_PER_DAY - rewarded_count)


func can_reward() -> bool:
	return enabled() and rewarded_left() > 0 and not _busy


## Bônus diário do passe. Devolve true se entregou agora.
func claim_pass_bonus() -> bool:
	if not pass_active() or pass_claim == Stats.today():
		return false
	pass_claim = Stats.today()
	hints += PASS_DAILY_HINTS
	shuffles += PASS_DAILY_SHUFFLES
	save_file()
	return true


## Presente diário para todos: 1 dica por abrir o jogo. Devolve true se entregou.
func claim_daily_gift() -> bool:
	if gift_day == Stats.today():
		return false
	gift_day = Stats.today()
	hints += DAILY_GIFT_HINTS
	save_file()
	return true


func spend(what: String) -> bool:
	if what == "hints" and hints > 0:
		hints -= 1
	elif what == "shuffles" and shuffles > 0:
		shuffles -= 1
	else:
		return false
	save_file()
	return true


# ---------- Anúncios ----------

## Chamado ao terminar uma partida (vitória, derrota ou tempo esgotado).
func note_game_finished() -> void:
	games_since_ad += 1
	save_file()


func should_interstitial(wins: int) -> bool:
	if not enabled() or ads_removed() or _busy:
		return false
	if wins < INTERSTITIAL_MIN_WINS or install_day == Stats.today():
		return false
	if games_since_ad < INTERSTITIAL_EVERY_GAMES:
		return false
	var t := now()
	return t - last_interstitial >= INTERSTITIAL_MIN_SECONDS and t - last_rewarded >= INTERSTITIAL_AFTER_REWARDED


func show_interstitial() -> void:
	games_since_ad = 0
	last_interstitial = now()
	save_file()
	await _show_ad(false)


## Mostra um anúncio com recompensa. Devolve true se o jogador assistiu até o fim.
func show_rewarded() -> bool:
	if not can_reward():
		return false
	var ok: bool = await _show_ad(true)
	if ok:
		if rewarded_day != Stats.today():
			rewarded_day = Stats.today()
			rewarded_count = 0
		rewarded_count += 1
		last_rewarded = now()
		save_file()
	return ok


func _show_ad(rewarded: bool) -> bool:
	_busy = true
	var ok := false
	match mode():
		"preview":
			ok = await _preview_ad(rewarded)
		"live":
			ok = await _live_ad(rewarded)
	_busy = false
	return ok


## Versão da loja: entra aqui o plugin do AdMob (com a tela de consentimento
## UMP). Até o plugin ser instalado, nenhum anúncio é exibido.
func _live_ad(_rewarded: bool) -> bool:
	if not Engine.has_singleton("PoingGodotAdMob"):
		push_warning("AdMob ainda não instalado nesta versão.")
		return false
	await get_tree().process_frame
	return false


# ---------- Compras ----------

## Compra um produto. Devolve true se a compra foi concluída.
func purchase(product: String) -> bool:
	if not enabled() or _busy or not PRODUCTS.has(product):
		return false
	var p: Dictionary = PRODUCTS[product]
	if p["kind"] == "once" and owned.has(product):
		return true
	_busy = true
	var ok := false
	match mode():
		"preview":
			ok = await _dialog(I18n.t("shop_test_buy_title"),
				I18n.t("shop_test_buy_fmt", [I18n.t("prod_" + product), price(product)]),
				I18n.t("shop_confirm"), I18n.t("shop_cancel"))
		"live":
			ok = await _live_purchase(product)
	_busy = false
	if ok:
		grant(product)
	return ok


func grant(product: String) -> void:
	var p: Dictionary = PRODUCTS[product]
	match p["kind"]:
		"consumable":
			hints += int(p.get("hints", 0))
			shuffles += int(p.get("shuffles", 0))
		"subscription":
			pass_until = max(pass_until, now()) + PASS_DAYS * 86400
			claim_pass_bonus()
		_:
			owned[product] = true
	save_file()


## Versão da loja: entra aqui o Google Play Billing (consultar compras,
## confirmar, consumir pacotes e renovar o passe).
func _live_purchase(_product: String) -> bool:
	if not Engine.has_singleton("GodotGooglePlayBilling"):
		push_warning("Google Play Billing ainda não instalado nesta versão.")
		return false
	await get_tree().process_frame
	return false


## Restaurar compras: na loja, consulta o Google Play. Devolve quantas achou.
func restore() -> int:
	if mode() != "live":
		return owned.size() + (1 if pass_active() else 0)
	return 0


# ---------- Telas próprias (por cima de tudo) ----------

func _overlay() -> Control:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_STOP
	root.theme = FestivalUI.make_theme()
	_layer.add_child(root)
	var bg := ColorRect.new()
	bg.color = Color(0.01, 0.015, 0.05, 0.94)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(bg)
	return root


func _card(root: Control) -> VBoxContainer:
	var vp := get_viewport().get_visible_rect().size
	var w: float = min(560.0, vp.x - 48.0)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", FestivalUI.panel_box())
	panel.custom_minimum_size = Vector2(w, 0)
	root.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 16)
	panel.add_child(box)
	_center.call_deferred(panel)
	return box


func _center(panel: Control) -> void:
	if not is_instance_valid(panel):
		return
	var vp := get_viewport().get_visible_rect().size
	panel.reset_size()
	panel.position = (vp - panel.size) / 2.0


func _text(parent: Control, text: String, size := 20, color := FestivalUI.TEXT, weight := "") -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(min(500.0, get_viewport().get_visible_rect().size.x - 100.0), 0)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	if weight != "":
		l.add_theme_font_override("font", FestivalUI.font(weight))
	parent.add_child(l)
	return l


func _btn(parent: Control, text: String, primary: bool) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, 66 if primary else 58)
	if primary:
		b.theme_type_variation = "PrimaryButton"
	parent.add_child(b)
	return b


## Anúncio de teste: mostra onde o anúncio real vai aparecer.
func _preview_ad(rewarded: bool) -> bool:
	var root := _overlay()
	var box := _card(root)
	_text(box, I18n.t("ad_test_title"), 16, FestivalUI.GOLD, "ExtraBold")
	_text(box, I18n.t("ad_test_rewarded") if rewarded else I18n.t("ad_test_break"), 24, FestivalUI.TEXT, "ExtraBold")
	_text(box, I18n.t("ad_test_note"), 15, FestivalUI.MUTED)
	var count := _text(box, "", 18, FestivalUI.TEXT)
	var close := _btn(box, I18n.t("ad_close"), false)
	var state := {"done": false, "closed": false}
	close.pressed.connect(func(): state["closed"] = true)
	var total := 5 if rewarded else 3
	for s in range(total, 0, -1):
		if not is_instance_valid(count):
			return false
		count.text = (I18n.t("ad_reward_in_fmt", [s]) if rewarded else I18n.t("ad_skip_in_fmt", [s]))
		close.disabled = not rewarded
		var t := 0.0
		while t < 1.0 and not state["closed"]:
			await get_tree().process_frame
			t += get_process_delta_time()
		if state["closed"] or not is_instance_valid(count):
			break
	if not is_instance_valid(count):
		return false
	if not state["closed"]:
		state["done"] = true
		count.text = I18n.t("ad_reward_ready") if rewarded else ""
		close.text = I18n.t("ad_get_reward") if rewarded else I18n.t("ad_close")
		close.theme_type_variation = "PrimaryButton"
		close.disabled = false
		await close.pressed
	root.queue_free()
	return state["done"]


## Caixa de confirmação simples. Devolve true no botão principal.
func _dialog(title: String, text: String, yes: String, no: String) -> bool:
	var root := _overlay()
	var box := _card(root)
	_text(box, title, 28, FestivalUI.TEXT, "Black")
	_text(box, text, 18, FestivalUI.MUTED)
	var b_yes := _btn(box, yes, true)
	var b_no := _btn(box, no, false)
	var answer := {"v": false, "set": false}
	b_yes.pressed.connect(func():
		answer["v"] = true
		answer["set"] = true)
	b_no.pressed.connect(func(): answer["set"] = true)
	while not answer["set"]:
		await get_tree().process_frame
	root.queue_free()
	return answer["v"]
