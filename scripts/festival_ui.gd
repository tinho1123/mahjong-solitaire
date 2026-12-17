class_name FestivalUI
extends RefCounted
## Identidade visual "Festival das Lanternas": cores, fontes, painéis de
## vidro, botão laranja luminoso e texturas geradas por código.

const NIGHT_TOP := Color(0.027, 0.043, 0.133)
const NIGHT_MID := Color(0.071, 0.102, 0.275)
const NIGHT_PURPLE := Color(0.165, 0.118, 0.31)
const NIGHT_BOTTOM := Color(0.231, 0.122, 0.247)
const ORANGE := Color(1.0, 0.478, 0.184)
const ORANGE_LIGHT := Color(1.0, 0.702, 0.278)
const ORANGE_DARK := Color(0.886, 0.333, 0.106)
const ORANGE_LIP := Color(0.659, 0.227, 0.055)
const GOLD := Color(1.0, 0.82, 0.4)
const TEAL := Color(0.18, 0.769, 0.714)
const LILAC := Color(0.788, 0.655, 1.0)
const TEXT := Color(0.957, 0.945, 1.0)
const MUTED := Color(0.725, 0.702, 0.878)
const PANEL := Color(0.055, 0.075, 0.2, 0.94)

static var _fonts := {}
static var _cache := {}


static func font(weight := "Bold", spacing := 0) -> Font:
	var key := "%s/%d" % [weight, spacing]
	if _fonts.has(key):
		return _fonts[key]
	var base: FontFile = load("res://assets/fonts/Poppins-%s.ttf" % weight)
	base.fallbacks = [ThemeDB.fallback_font]
	var f: Font = base
	if spacing != 0:
		var v := FontVariation.new()
		v.base_font = base
		v.spacing_glyph = spacing
		f = v
	_fonts[key] = f
	return f


static func cjk() -> Font:
	return load("res://assets/fonts/tiles_cjk.otf")


static func icon(name: String) -> Texture2D:
	return load("res://assets/icons/%s.svg" % name)


static func glass(radius := 22, alpha := 0.07, border := 0.14) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(1, 1, 1, alpha)
	sb.border_color = Color(1, 1, 1, border)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(radius)
	sb.shadow_color = Color(0, 0, 0, 0.3)
	sb.shadow_size = 10
	sb.shadow_offset = Vector2(0, 6)
	sb.content_margin_left = 16
	sb.content_margin_right = 16
	sb.content_margin_top = 10
	sb.content_margin_bottom = 10
	sb.anti_aliasing = true
	return sb


static func panel_box() -> StyleBoxFlat:
	var sb := glass(28, 0.0, 0.16)
	sb.bg_color = PANEL
	sb.shadow_color = Color(0, 0, 0, 0.55)
	sb.shadow_size = 30
	sb.content_margin_left = 26
	sb.content_margin_right = 26
	sb.content_margin_top = 26
	sb.content_margin_bottom = 26
	return sb


## Pílula com gradiente vertical, "lábio" mais escuro embaixo e brilho em
## volta, desenhada pixel a pixel uma única vez e reaproveitada.
static func pill_texture(top: Color, mid: Color, bottom: Color, lip: Color, glow: Color, h := 66) -> ImageTexture:
	var key := "%s%s%s%d" % [top, bottom, glow, h]
	if _cache.has(key):
		return _cache[key]
	var pad := 22
	var lip_h := 6
	var w := h * 3
	var img := Image.create_empty(w + pad * 2, h + lip_h + pad * 2, false, Image.FORMAT_RGBA8)
	var r := h / 2.0
	for y in img.get_height():
		for x in img.get_width():
			var px := x - pad
			var py := y - pad
			var cx: float = clamp(px, r, w - r)
			var d_body := Vector2(px - cx, py - r).length() - r
			var d_lip := Vector2(px - cx, py - r - lip_h).length() - r
			var c := Color(0, 0, 0, 0)
			if d_body > 0.0:
				var g: float = exp(-pow(max(d_body, 0.0) / 10.0, 2.0)) * glow.a
				c = Color(glow.r, glow.g, glow.b, g)
			if d_lip <= 0.0 and d_body > 0.0:
				c = lip
			if d_body <= 0.0:
				var t := py / float(h)
				var col: Color = top.lerp(mid, t / 0.55) if t < 0.55 else mid.lerp(bottom, (t - 0.55) / 0.45)
				if py < 3:
					col = col.lightened(0.25)
				c = col
			var edge: float = clamp(0.5 - d_body, 0.0, 1.0)
			if d_body > -1.0 and d_body < 1.0:
				c = c.lerp(Color(c.r, c.g, c.b, c.a), edge)
			img.set_pixel(x, y, c)
	var tex := ImageTexture.create_from_image(img)
	_cache[key] = tex
	return tex


static func pill_box(kind := "primary") -> StyleBoxTexture:
	var tex: ImageTexture
	match kind:
		"pressed":
			tex = pill_texture(ORANGE_LIGHT.darkened(0.15), ORANGE.darkened(0.15), ORANGE_DARK.darkened(0.15), ORANGE_LIP, Color(1.0, 0.48, 0.18, 0.35))
		"disabled":
			tex = pill_texture(Color(0.4, 0.38, 0.5), Color(0.33, 0.31, 0.43), Color(0.28, 0.26, 0.38), Color(0.2, 0.18, 0.3), Color(0, 0, 0, 0))
		_:
			tex = pill_texture(ORANGE_LIGHT, ORANGE, ORANGE_DARK, ORANGE_LIP, Color(1.0, 0.48, 0.18, 0.7))
	var sb := StyleBoxTexture.new()
	sb.texture = tex
	var r := 33
	sb.texture_margin_left = 22 + r
	sb.texture_margin_right = 22 + r
	sb.texture_margin_top = 22 + r
	sb.texture_margin_bottom = 22 + 6 + r - 1
	sb.expand_margin_left = 22
	sb.expand_margin_right = 22
	sb.expand_margin_top = 22
	sb.expand_margin_bottom = 22 + 6
	sb.content_margin_left = 20
	sb.content_margin_right = 20
	sb.content_margin_top = 8
	sb.content_margin_bottom = 14
	return sb


## Fundo vertical da noite (azul profundo -> roxo).
static func night_texture() -> GradientTexture2D:
	if _cache.has("night"):
		return _cache["night"]
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.45, 0.75, 1.0])
	g.colors = PackedColorArray([NIGHT_TOP, NIGHT_MID, NIGHT_PURPLE, NIGHT_BOTTOM])
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill_from = Vector2(0, 0)
	t.fill_to = Vector2(0, 1)
	t.width = 4
	t.height = 256
	_cache["night"] = t
	return t


## Textura radial suave para brilhos (lanternas, auréolas).
static func glow_texture() -> GradientTexture2D:
	if _cache.has("glow"):
		return _cache["glow"]
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.35, 1.0])
	g.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.45), Color(1, 1, 1, 0)])
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(0.5, 0.0)
	t.width = 128
	t.height = 128
	_cache["glow"] = t
	return t


## Anel em arco-íris com brilho, para o medalhão da vitória.
static func rainbow_ring(size := 256) -> ImageTexture:
	if _cache.has("ring"):
		return _cache["ring"]
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.2, 0.4, 0.6, 0.8, 1.0])
	g.colors = PackedColorArray([GOLD, ORANGE, Color(1.0, 0.31, 0.545), Color(0.557, 0.267, 1.0), TEAL, GOLD])
	var img := Image.create_empty(size, size, false, Image.FORMAT_RGBA8)
	var c := size / 2.0
	var outer := c * 0.86
	var inner := c * 0.72
	for y in size:
		for x in size:
			var v := Vector2(x - c, y - c)
			var d := v.length()
			var col := g.sample(fposmod(v.angle() / TAU + 0.25, 1.0))
			var a := 0.0
			if d <= outer and d >= inner:
				a = clamp(min(outer - d, d - inner), 0.0, 1.0)
			elif d > outer:
				a = exp(-pow((d - outer) / (c * 0.08), 2.0)) * 0.6
			img.set_pixel(x, y, Color(col.r, col.g, col.b, a))
	var tex := ImageTexture.create_from_image(img)
	_cache["ring"] = tex
	return tex


static func make_theme(scale := 1.0) -> Theme:
	var t := Theme.new()
	t.default_font = font("SemiBold")
	t.default_font_size = int(24 * scale)
	var normal := glass(18)
	var hover := glass(18, 0.12)
	var pressed := glass(18, 0.04)
	var disabled := glass(18, 0.03, 0.06)
	for sb in [normal, hover, pressed, disabled]:
		sb.content_margin_top = 12
		sb.content_margin_bottom = 12
	t.set_stylebox("normal", "Button", normal)
	t.set_stylebox("hover", "Button", hover)
	t.set_stylebox("pressed", "Button", pressed)
	t.set_stylebox("disabled", "Button", disabled)
	t.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	for k in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		t.set_color(k, "Button", TEXT)
	t.set_color("font_disabled_color", "Button", Color(TEXT, 0.35))
	t.set_color("icon_normal_color", "Button", TEXT)
	t.set_constant("h_separation", "Button", 10)
	t.set_font("font", "Button", font("Bold"))
	t.set_color("font_color", "Label", TEXT)
	# Botão principal: pílula laranja luminosa.
	t.set_type_variation("PrimaryButton", "Button")
	t.set_stylebox("normal", "PrimaryButton", pill_box())
	t.set_stylebox("hover", "PrimaryButton", pill_box())
	t.set_stylebox("pressed", "PrimaryButton", pill_box("pressed"))
	t.set_stylebox("disabled", "PrimaryButton", pill_box("disabled"))
	t.set_font("font", "PrimaryButton", font("Black"))
	t.set_font_size("font_size", "PrimaryButton", int(26 * scale))
	# Barra de progresso (combo).
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(1, 1, 1, 0.1)
	bg.set_corner_radius_all(5)
	var fill := StyleBoxFlat.new()
	fill.bg_color = ORANGE
	fill.set_corner_radius_all(5)
	fill.shadow_color = Color(1.0, 0.55, 0.2, 0.8)
	fill.shadow_size = 8
	t.set_stylebox("background", "ProgressBar", bg)
	t.set_stylebox("fill", "ProgressBar", fill)
	t.set_constant("outline_size", "ProgressBar", 0)
	# Barra de rolagem fina.
	var grab := StyleBoxFlat.new()
	grab.bg_color = Color(1, 1, 1, 0.25)
	grab.set_corner_radius_all(4)
	grab.content_margin_left = 3
	grab.content_margin_right = 3
	t.set_stylebox("grabber", "VScrollBar", grab)
	t.set_stylebox("grabber_highlight", "VScrollBar", grab)
	t.set_stylebox("grabber_pressed", "VScrollBar", grab)
	t.set_stylebox("scroll", "VScrollBar", StyleBoxEmpty.new())
	# Slider.
	var track := StyleBoxFlat.new()
	track.bg_color = Color(1, 1, 1, 0.15)
	track.set_corner_radius_all(4)
	track.content_margin_top = 4
	track.content_margin_bottom = 4
	var area := track.duplicate()
	area.bg_color = ORANGE
	t.set_stylebox("slider", "HSlider", track)
	t.set_stylebox("grabber_area", "HSlider", area)
	t.set_stylebox("grabber_area_highlight", "HSlider", area)
	return t
