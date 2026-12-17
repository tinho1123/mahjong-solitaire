class_name Coach
extends Control
## Camada da partida guiada: escurece a tela em volta do alvo, desenha um
## anel pulsante e mostra um balão com o texto do passo. Os toques passam
## para o tabuleiro; só os botões do balão capturam o toque.

signal next_pressed
signal skip_pressed

## Devolve a posição na tela do alvo (Vector2) ou null.
var target_provider: Callable
var radius := 46.0

var _bubble: PanelContainer
var _text: Label
var _next: Button
var _skip: Button
var _t := 0.0
var _shade: ColorRect

const SHADE := """
shader_type canvas_item;
uniform vec2 rect_size = vec2(720.0, 1280.0);
uniform vec2 hole = vec2(-9999.0);
uniform float radius = 60.0;
uniform float alpha = 0.55;
void fragment() {
	float d = distance(UV * rect_size, hole);
	float a = smoothstep(radius, radius + 40.0, d) * alpha;
	COLOR = vec4(0.01, 0.02, 0.06, a);
}
"""


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_shade = ColorRect.new()
	_shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_shade.show_behind_parent = true
	var sh := Shader.new()
	sh.code = SHADE
	var mat := ShaderMaterial.new()
	mat.shader = sh
	_shade.material = mat
	add_child(_shade)
	_bubble = PanelContainer.new()
	_bubble.add_theme_stylebox_override("panel", FestivalUI.panel_box())
	_bubble.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_bubble)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	_bubble.add_child(v)
	_text = Label.new()
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_text.add_theme_font_override("font", FestivalUI.font("Bold"))
	_text.add_theme_color_override("font_color", FestivalUI.TEXT)
	v.add_child(_text)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	v.add_child(row)
	_skip = Button.new()
	_skip.flat = true
	_skip.add_theme_color_override("font_color", FestivalUI.MUTED)
	_skip.pressed.connect(func(): skip_pressed.emit())
	row.add_child(_skip)
	var gap := Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(gap)
	_next = Button.new()
	_next.theme_type_variation = "PrimaryButton"
	_next.pressed.connect(func(): next_pressed.emit())
	row.add_child(_next)
	visible = false


## Mostra um passo. next_text vazio = sem botão (o passo avança pela ação).
func show_step(text: String, skip_text: String, next_text := "") -> void:
	_text.text = text
	_skip.text = skip_text
	_next.text = next_text
	_next.visible = next_text != ""
	visible = true
	_place()
	queue_redraw()


func hide_coach() -> void:
	visible = false


func _target() -> Variant:
	return target_provider.call() if target_provider.is_valid() else null


func _process(delta: float) -> void:
	if not visible:
		return
	_t += delta
	_place()
	queue_redraw()


func _place() -> void:
	var vp := get_viewport_rect().size
	var w: float = min(560.0, vp.x - 40.0)
	var fs := int(clamp(vp.y / 1280.0 * 22.0, 17.0, 24.0))
	_text.add_theme_font_size_override("font_size", fs)
	_text.custom_minimum_size = Vector2(w - 48, 0)
	_skip.add_theme_font_size_override("font_size", fs - 3)
	_next.add_theme_font_size_override("font_size", fs - 1)
	_next.custom_minimum_size = Vector2(0, fs * 2.4)
	_bubble.custom_minimum_size = Vector2(w, 0)
	_bubble.reset_size()
	var target = _target()
	var y := vp.y * 0.16
	if target is Vector2 and target.y < vp.y * 0.5:
		y = vp.y * 0.62
	_bubble.position = Vector2((vp.x - w) / 2.0, y)


func _draw() -> void:
	var target = _target()
	var mat: ShaderMaterial = _shade.material
	mat.set_shader_parameter("rect_size", size)
	if not (target is Vector2):
		mat.set_shader_parameter("hole", Vector2(-9999, -9999))
		mat.set_shader_parameter("alpha", 0.3)
		return
	mat.set_shader_parameter("hole", target - global_position)
	mat.set_shader_parameter("radius", radius * 1.2)
	mat.set_shader_parameter("alpha", 0.55)
	var pulse := 0.5 + 0.5 * sin(_t * 5.0)
	draw_arc(target, radius + 6.0 + pulse * 8.0, 0, TAU, 48, Color(1.0, 0.62, 0.25, 0.35 + 0.4 * (1.0 - pulse)), 10.0, true)
	draw_arc(target, radius, 0, TAU, 48, Color(1.0, 0.8, 0.45), 4.0, true)
