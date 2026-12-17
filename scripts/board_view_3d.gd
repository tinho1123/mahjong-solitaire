class_name BoardView3D
extends Node3D
## Tabuleiro em 3D. Todas as peças são desenhadas por um único MultiMesh
## (3 chamadas de desenho no total), com as faces num atlas de textura.
## Também cuida da mesa, partículas do cenário, câmera e animações.

signal pair_removed(a: int, b: int)
signal selection_changed
signal blocked_tap
signal textures_ready

const TILE_W := 1.0
const TILE_D := 1.32
const TILE_H := 0.62
const GAP := 0.035
const LIFT := 0.22
const PITCH_DEG := 52.0
const FACE_TEX := Vector2i(256, 336)
const ATLAS_COLS := 7
const ATLAS_ROWS := 6
const MAX_ZOOM := 2.6
const TAP_SLOP := 14.0
var HIDDEN := Transform3D(Basis().scaled(Vector3(0.001, 0.001, 0.001)), Vector3(0, -50, 0))

const STATE_NORMAL := 0
const STATE_SELECTED := 1
const STATE_HINT := 2
const STATE_DIM := 3
const STATE_GOLD := 4
const TINTS := [Color(1, 1, 1), Color(1.0, 0.9, 0.72), Color(0.82, 0.97, 0.95), Color(0.62, 0.64, 0.72), Color(1.0, 0.8, 0.4)]
const GOLD_BODY := Color(0.96, 0.74, 0.26)

const FACE_SHADER := """
shader_type spatial;
render_mode cull_disabled;
uniform sampler2D atlas : source_color, filter_linear_mipmap_anisotropic;
uniform vec2 grid = vec2(7.0, 6.0);
uniform float rough = 0.3;
uniform vec3 glow_a : source_color = vec3(1.0, 0.62, 0.25);
uniform vec3 glow_b : source_color = vec3(0.18, 0.77, 0.71);
varying vec4 inst;
varying vec3 tint;
void vertex() {
	inst = INSTANCE_CUSTOM;
	tint = COLOR.rgb;
}
void fragment() {
	vec2 uv = UV * 0.98 + 0.01;
	ALBEDO = texture(atlas, (inst.xy + uv) / grid).rgb * tint;
	ROUGHNESS = rough;
	vec3 gc = inst.w > 1.5 ? glow_b : glow_a;
	EMISSION = inst.w > 0.5 ? gc * 0.22 : vec3(0.0);
}
"""

const BODY_SHADER := """
shader_type spatial;
render_mode cull_disabled;
uniform vec3 base_color : source_color = vec3(0.9);
uniform vec3 gold_color : source_color = vec3(0.96, 0.74, 0.26);
uniform float rough = 0.3;
uniform bool use_gold = true;
uniform float glow_strength = 1.6;
uniform vec3 glow_a : source_color = vec3(1.0, 0.55, 0.18);
uniform vec3 glow_b : source_color = vec3(0.18, 0.77, 0.71);
varying vec4 inst;
varying vec3 tint;
void vertex() {
	inst = INSTANCE_CUSTOM;
	tint = COLOR.rgb;
}
void fragment() {
	float g = use_gold ? inst.z : 0.0;
	ALBEDO = mix(base_color, gold_color, g) * tint;
	METALLIC = g * 0.55;
	ROUGHNESS = mix(rough, 0.28, g);
	vec3 gc = inst.w > 1.5 ? glow_b : glow_a;
	EMISSION = inst.w > 0.5 ? gc * glow_strength : vec3(0.0);
}
"""

const TABLE_SHADER := """
shader_type spatial;
uniform vec3 center_color : source_color = vec3(0.1, 0.3, 0.2);
uniform vec3 edge_color : source_color = vec3(0.02, 0.08, 0.05);
uniform int pattern = 0;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
void fragment() {
	vec2 uv = UV;
	float d = distance(uv, vec2(0.5));
	vec3 base = mix(center_color, edge_color, smoothstep(0.0, 0.42, d));
	float n = texture(noise_tex, uv * 24.0).r;
	float f = 1.0;
	float rough = 1.0;
	if (pattern == 0) {
		f = 0.93 + 0.14 * n;
	} else if (pattern == 1) {
		float n2 = texture(noise_tex, vec2(uv.x * 3.0, uv.y * 40.0)).r;
		float grain = sin(uv.x * 900.0 + n2 * 14.0) * 0.5 + 0.5;
		float fy = fract(uv.y * 46.0);
		float plank = smoothstep(0.0, 0.035, fy) * smoothstep(1.0, 0.965, fy);
		f = (0.8 + 0.2 * grain) * (0.7 + 0.3 * plank);
		rough = 0.55;
	} else if (pattern == 2) {
		float r = sin(length((uv - 0.5) * vec2(1.0, 1.25)) * 900.0 + n * 7.0) * 0.5 + 0.5;
		f = 0.88 + 0.12 * r;
	} else {
		vec2 g = fract(uv * 36.0);
		float e = min(min(g.x, 1.0 - g.x), min(g.y, 1.0 - g.y));
		f = (0.84 + 0.16 * n) * mix(0.65, 1.0, smoothstep(0.0, 0.05, e));
	}
	ALBEDO = base * f;
	ROUGHNESS = rough;
}
"""

var board: Board
var dim_blocked := true
var selected := -1
var hint_pair: Array = []
var zoom := 1.0
var high_quality := true
var large_tiles := false

var _camera := Camera3D.new()
var _sun: DirectionalLight3D
var _env: Environment
var _table_mat := ShaderMaterial.new()
var _face_mat := ShaderMaterial.new()
var _body_mat := ShaderMaterial.new()
var _back_mat := ShaderMaterial.new()
var _mm := MultiMesh.new()
var _mmi := MultiMeshInstance3D.new()
var _mesh_high: ArrayMesh
var _mesh_low: ArrayMesh
var _atlas: ImageTexture
var _face_bg := Color()
var _show_index := false
var _layout_slots: Array[Vector3i] = []
var _scene_fx: Node3D
var _scene_kind := ""

var _center := Vector3.ZERO
var _bounds := AABB()
var _target := Vector3.ZERO
var _distance := 20.0
var _yaw := 0.0
var _base_target := Vector3.ZERO
var _base_distance := 20.0
var _area := Rect2()

# Animações por peça: i -> {kind, t, delay}
var _anims := {}
var _cam_shake := 0.0
var _orbit := -1.0

var _touches := {}
var _press_pos := Vector2.ZERO
var _dragged := false
var _pinch_dist := 0.0


func _ready() -> void:
	_build_world()
	_mesh_high = TileMesh.build(TILE_W - GAP, TILE_D - GAP, TILE_H, 0.16, 0.09, 0.05, TILE_H * 0.42, 6, 4)
	_mesh_low = TileMesh.build(TILE_W - GAP, TILE_D - GAP, TILE_H, 0.16, 0.09, 0.05, TILE_H * 0.42, 2, 1)
	for m in [_face_mat, _body_mat, _back_mat]:
		m.shader = Shader.new()
	_face_mat.shader.code = FACE_SHADER
	_body_mat.shader.code = BODY_SHADER
	_back_mat.shader.code = BODY_SHADER
	_back_mat.set_shader_parameter("use_gold", false)
	_body_mat.set_shader_parameter("gold_color", GOLD_BODY)
	_face_mat.set_shader_parameter("grid", Vector2(ATLAS_COLS, ATLAS_ROWS))
	_mm.transform_format = MultiMesh.TRANSFORM_3D
	_mm.use_colors = true
	_mm.use_custom_data = true
	# Área fixa: sem isso o Godot pode descartar o MultiMesh inteiro como
	# fora da câmera quando as instâncias mudam.
	_mm.custom_aabb = AABB(Vector3(-40, -60, -40), Vector3(80, 80, 80))
	_mmi.multimesh = _mm
	add_child(_mmi)
	_apply_mesh()
	textures_ready.emit()


func _apply_mesh() -> void:
	var count := _mm.instance_count
	var mesh := _mesh_high if high_quality else _mesh_low
	mesh.surface_set_material(TileMesh.SURF_BACK, _back_mat)
	mesh.surface_set_material(TileMesh.SURF_BODY, _body_mat)
	mesh.surface_set_material(TileMesh.SURF_FACE, _face_mat)
	# Trocar a malha zera as instâncias: guarda e restaura.
	var saved := []
	for i in count:
		saved.append([_mm.get_instance_transform(i), _mm.get_instance_color(i), _mm.get_instance_custom_data(i)])
	_mm.instance_count = 0
	_mm.mesh = mesh
	_mm.instance_count = count
	for i in count:
		_mm.set_instance_transform(i, saved[i][0])
		_mm.set_instance_color(i, saved[i][1])
		_mm.set_instance_custom_data(i, saved[i][2])


## Qualidade gráfica: baixa desliga sombras e antisserrilhado, usa peças
## com menos polígonos e renderiza o 3D a 80% da resolução.
func set_quality(high: bool) -> void:
	high_quality = high
	if _sun:
		_sun.shadow_enabled = high
	var vp := get_viewport()
	vp.msaa_3d = Viewport.MSAA_2X if high else Viewport.MSAA_DISABLED
	vp.scaling_3d_scale = 1.0 if high else 0.8
	if _mesh_high:
		_apply_mesh()
	if _scene_kind != "":
		var k := _scene_kind
		_scene_kind = ""
		_set_scene_fx(k)


func _build_world() -> void:
	_env = Environment.new()
	_env.background_mode = Environment.BG_COLOR
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_env.ambient_light_color = Color(0.92, 0.95, 1.0)
	_env.ambient_light_energy = 0.32
	_env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	_env.tonemap_exposure = 0.95
	_env.glow_enabled = true
	_env.glow_intensity = 0.9
	_env.glow_bloom = 0.05
	_env.glow_hdr_threshold = 0.95
	_env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	var we := WorldEnvironment.new()
	we.environment = _env
	add_child(we)

	_sun = DirectionalLight3D.new()
	_sun.rotation_degrees = Vector3(-48, -28, 0)
	_sun.light_energy = 0.95
	_sun.light_color = Color(1.0, 0.97, 0.9)
	_sun.shadow_enabled = true
	_sun.shadow_blur = 1.5
	_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	_sun.directional_shadow_max_distance = 40.0
	add_child(_sun)

	var noise := FastNoiseLite.new()
	noise.frequency = 0.02
	var ntex := NoiseTexture2D.new()
	ntex.noise = noise
	ntex.seamless = true
	ntex.generate_mipmaps = true
	ntex.width = 256
	ntex.height = 256
	_table_mat.shader = Shader.new()
	_table_mat.shader.code = TABLE_SHADER
	_table_mat.set_shader_parameter("noise_tex", ntex)
	var plane := PlaneMesh.new()
	plane.size = Vector2(70, 70)
	var table := MeshInstance3D.new()
	table.mesh = plane
	table.material_override = _table_mat
	table.position.y = -0.002
	table.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(table)

	_camera.fov = 40.0
	_camera.current = true
	add_child(_camera)


## Aplica conjunto de peças, mesa e números. Recria o atlas se preciso.
func apply_theme(tile_set_id: String, table_id: String, numbers: bool) -> void:
	var ts := Themes.tile_set(tile_set_id)
	var tb := Themes.table(table_id)
	_back_mat.set_shader_parameter("base_color", ts["back"])
	_back_mat.set_shader_parameter("rough", 0.35)
	_body_mat.set_shader_parameter("base_color", ts["body"])
	_body_mat.set_shader_parameter("rough", ts["roughness"])
	_face_mat.set_shader_parameter("rough", ts["roughness"])
	_table_mat.set_shader_parameter("center_color", tb["center"])
	_table_mat.set_shader_parameter("edge_color", tb["edge"])
	_table_mat.set_shader_parameter("pattern", tb["pattern"])
	_env.background_color = tb["edge"]
	var want_index: bool = numbers or ts.get("contrast", false)
	if _atlas == null or ts["face"] != _face_bg or want_index != _show_index:
		_face_bg = ts["face"]
		_show_index = want_index
		await _render_atlas()
		_face_mat.set_shader_parameter("atlas", _atlas)
	_set_scene_fx(tb["particles"])
	refresh()


func _render_atlas() -> void:
	var painter := TilePainter.new()
	var viewports: Array[SubViewport] = []
	var script := load("res://scripts/face_canvas.gd")
	for k in Tiles.KIND_COUNT:
		var vp := SubViewport.new()
		vp.size = FACE_TEX
		vp.transparent_bg = false
		vp.render_target_update_mode = SubViewport.UPDATE_ONCE
		var canvas := Node2D.new()
		canvas.set_script(script)
		canvas.kind = k
		canvas.size = Vector2(FACE_TEX)
		canvas.painter = painter
		canvas.bg = _face_bg
		canvas.show_index = _show_index
		vp.add_child(canvas)
		add_child(vp)
		viewports.append(vp)
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var atlas := Image.create_empty(FACE_TEX.x * ATLAS_COLS, FACE_TEX.y * ATLAS_ROWS, false, Image.FORMAT_RGBA8)
	atlas.fill(_face_bg)
	for k in viewports.size():
		var img := viewports[k].get_texture().get_image()
		img.convert(Image.FORMAT_RGBA8)
		var cell := Vector2i(k % ATLAS_COLS, k / ATLAS_COLS)
		atlas.blit_rect(img, Rect2i(Vector2i.ZERO, FACE_TEX), cell * FACE_TEX)
		viewports[k].queue_free()
	atlas.generate_mipmaps()
	_atlas = ImageTexture.create_from_image(atlas)


# ---------- Partículas do cenário ----------

func _glow_mesh(size: Vector2, additive: bool) -> QuadMesh:
	var quad := QuadMesh.new()
	quad.size = size
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.vertex_color_use_as_albedo = true
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if additive:
		mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	var grad := Gradient.new()
	grad.set_color(0, Color(1, 1, 1, 1))
	grad.set_color(1, Color(1, 1, 1, 0))
	var tex := GradientTexture2D.new()
	tex.gradient = grad
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(0.5, 0.0)
	tex.width = 64
	tex.height = 64
	mat.albedo_texture = tex
	quad.material = mat
	return quad


func _fade_ramp(c: Color) -> Gradient:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.2, 0.8, 1.0])
	g.colors = PackedColorArray([Color(c, 0.0), c, c, Color(c, 0.0)])
	return g


func _set_scene_fx(kind: String) -> void:
	if kind == _scene_kind:
		return
	_scene_kind = kind
	if _scene_fx:
		_scene_fx.queue_free()
		_scene_fx = null
	if kind == "none":
		return
	_scene_fx = Node3D.new()
	add_child(_scene_fx)
	var p := CPUParticles3D.new()
	var k := 1.0 if high_quality else 0.4
	var span := Vector3(12, 0, 9)
	match kind:
		"fireflies":
			p.amount = int(40 * k)
			p.lifetime = 7.0
			p.mesh = _glow_mesh(Vector2(0.22, 0.22), true)
			p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
			p.emission_box_extents = Vector3(span.x, 1.2, span.z)
			p.position = Vector3(0, 1.8, 0)
			p.gravity = Vector3.ZERO
			p.direction = Vector3.UP
			p.spread = 180.0
			p.initial_velocity_min = 0.05
			p.initial_velocity_max = 0.35
			p.color_ramp = _fade_ramp(Color(0.85, 1.0, 0.45))
		"petals":
			p.amount = int(36 * k)
			p.lifetime = 11.0
			p.mesh = _glow_mesh(Vector2(0.22, 0.16), false)
			p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
			p.emission_box_extents = Vector3(span.x, 0.5, span.z)
			p.position = Vector3(0, 7.0, 0)
			p.gravity = Vector3(0.25, -0.6, 0)
			p.direction = Vector3(1, -0.2, 0.3)
			p.spread = 40.0
			p.initial_velocity_min = 0.1
			p.initial_velocity_max = 0.4
			p.angular_velocity_min = -90.0
			p.angular_velocity_max = 90.0
			p.color_ramp = _fade_ramp(Color(1.0, 0.72, 0.82))
		"snow":
			p.amount = int(70 * k)
			p.lifetime = 12.0
			p.mesh = _glow_mesh(Vector2(0.14, 0.14), true)
			p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
			p.emission_box_extents = Vector3(span.x * 1.2, 0.5, span.z * 1.2)
			p.position = Vector3(0, 8.0, 0)
			p.gravity = Vector3(0.05, -0.45, 0)
			p.direction = Vector3(0.2, -1, 0)
			p.spread = 25.0
			p.initial_velocity_min = 0.1
			p.initial_velocity_max = 0.3
			p.color_ramp = _fade_ramp(Color(0.95, 0.97, 1.0))
		"lanterns":
			p.amount = int(16 * k)
			p.lifetime = 16.0
			p.mesh = _glow_mesh(Vector2(0.5, 0.62), true)
			p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
			p.emission_box_extents = Vector3(span.x * 1.3, 1.5, 1.5)
			p.position = Vector3(0, 1.5, -span.z * 0.75)
			p.gravity = Vector3(0, 0.12, 0)
			p.direction = Vector3.UP
			p.spread = 15.0
			p.initial_velocity_min = 0.1
			p.initial_velocity_max = 0.3
			p.color_ramp = _fade_ramp(Color(1.0, 0.55, 0.2))
	p.preprocess = p.lifetime
	_scene_fx.add_child(p)


# ---------- Tabuleiro ----------

func _slot_pos(i: int) -> Vector3:
	var s := board.slots[i]
	return Vector3(s.x / 2.0 * TILE_W + TILE_W / 2.0, s.z * TILE_H, s.y / 2.0 * TILE_D + TILE_D / 2.0) - _center


func set_board(b: Board) -> void:
	board = b
	if _layout_slots != board.slots:
		_layout_slots = board.slots.duplicate()
		var lo := Vector3(INF, 0, INF)
		var hi := Vector3(-INF, 0, -INF)
		for s in board.slots:
			lo.x = min(lo.x, s.x / 2.0 * TILE_W)
			lo.z = min(lo.z, s.y / 2.0 * TILE_D)
			hi.x = max(hi.x, s.x / 2.0 * TILE_W + TILE_W)
			hi.z = max(hi.z, s.y / 2.0 * TILE_D + TILE_D)
			hi.y = max(hi.y, (s.z + 1) * TILE_H)
		_center = Vector3((lo.x + hi.x) / 2.0, 0, (lo.z + hi.z) / 2.0)
		_bounds = AABB(Vector3(lo.x, 0, lo.z) - _center, Vector3(hi.x - lo.x, hi.y, hi.z - lo.z))
		_mm.instance_count = board.size()
		if _area.size.x > 0:
			_fit_camera()
	_orbit = -1.0
	_yaw = 0.0
	reset_zoom()
	clear_marks()


func clear_marks() -> void:
	selected = -1
	hint_pair = []
	_anims.clear()
	refresh()


func _state(i: int) -> int:
	if i == selected:
		return STATE_SELECTED
	if hint_pair.has(i):
		return STATE_HINT
	if dim_blocked and not board.is_free(i):
		return STATE_DIM
	return STATE_NORMAL


func _transform(i: int) -> Transform3D:
	var pos := _slot_pos(i)
	if i == selected:
		pos.y += LIFT
	var scale := 1.0
	if _anims.has(i):
		var a: Dictionary = _anims[i]
		var t: float = max(0.0, a["t"] - a.get("delay", 0.0))
		match a["kind"]:
			"remove":
				var k: float = min(1.0, t / 0.32)
				var e := k * k * k
				pos.y += 2.2 * e
				scale = lerp(1.0, 0.2, e)
			"shake":
				pos.x += sin(t * 60.0) * 0.08 * max(0.0, 1.0 - t / 0.25)
			"enter":
				var k: float = min(1.0, t / 0.45)
				var e := 1.0 - pow(1.0 - k, 3.0)
				pos.y += 7.0 * (1.0 - e)
	return Transform3D(Basis().scaled(Vector3(scale, scale, scale)), pos)


func _write(i: int) -> void:
	if board.present[i] == 0 and not (_anims.has(i) and _anims[i]["kind"] == "remove"):
		_mm.set_instance_transform(i, HIDDEN)
		return
	_mm.set_instance_transform(i, _transform(i))


## Atualiza posição, cor e dados de todas as peças.
func refresh() -> void:
	if board == null or _mm.instance_count != board.size():
		return
	var has_gold := board.golden.size() == board.size()
	for i in board.size():
		var state := _state(i)
		var gold := has_gold and board.golden[i] == 1
		var tint: Color = TINTS[state]
		if gold and state == STATE_NORMAL:
			tint = TINTS[STATE_GOLD]
		var kind := board.kinds[i]
		_mm.set_instance_color(i, tint)
		var glow := 1.0 if state == STATE_SELECTED else (2.0 if state == STATE_HINT else 0.0)
		_mm.set_instance_custom_data(i, Color(kind % ATLAS_COLS, kind / ATLAS_COLS, 1.0 if gold else 0.0, glow))
		_write(i)


func _process(delta: float) -> void:
	if board == null:
		return
	if not _anims.is_empty():
		for i in _anims.keys():
			var a: Dictionary = _anims[i]
			a["t"] += delta
			var dur: float = {"remove": 0.32, "shake": 0.25, "enter": 0.45}[a["kind"]] + a.get("delay", 0.0)
			if a["t"] >= dur:
				_anims.erase(i)
			_write(i)
	if _cam_shake > 0.0 or _orbit >= 0.0:
		if _orbit >= 0.0:
			_orbit += delta
			var k: float = min(1.0, _orbit / 4.0)
			_yaw = 0.55 * (k * k * (3.0 - 2.0 * k))
		_cam_shake = max(0.0, _cam_shake - delta)
		_place_camera()


## Peças caem no lugar, das camadas de baixo para as de cima.
func play_entry() -> void:
	var order: Array = range(board.size())
	order.sort_custom(func(a, b):
		var sa := board.slots[a]
		var sb := board.slots[b]
		if sa.z != sb.z:
			return sa.z < sb.z
		return sa.y * 100 + sa.x < sb.y * 100 + sb.x)
	var n := order.size()
	for k in n:
		var i: int = order[k]
		if board.present[i] == 1:
			_anims[i] = {"kind": "enter", "t": 0.0, "delay": 0.9 * k / n}
			_write(i)


func camera_shake(strength := 0.25) -> void:
	_cam_shake = strength


func victory_orbit() -> void:
	_orbit = 0.0


func screen_pos(i: int) -> Vector2:
	return _camera.unproject_position(_slot_pos(i) + Vector3(0, TILE_H, 0))


func _sparkle(at: Vector3, gold: bool) -> void:
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.emitting = false
	p.amount = 18 if high_quality else 8
	p.lifetime = 0.6
	p.explosiveness = 0.95
	p.direction = Vector3.UP
	p.spread = 70.0
	p.initial_velocity_min = 1.8
	p.initial_velocity_max = 3.6
	p.gravity = Vector3(0, -6, 0)
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.2
	p.mesh = _glow_mesh(Vector2(0.16, 0.16), true)
	var c := Color(1.0, 0.82, 0.3) if gold else Color(1.0, 0.97, 0.85)
	var ramp := Gradient.new()
	ramp.set_color(0, c)
	ramp.set_color(1, Color(c, 0.0))
	p.color_ramp = ramp
	p.position = at
	add_child(p)
	p.emitting = true
	get_tree().create_timer(1.2).timeout.connect(p.queue_free)


func tap(i: int) -> void:
	if not board.is_free(i):
		_anims[i] = {"kind": "shake", "t": 0.0}
		blocked_tap.emit()
		return
	if selected == -1:
		selected = i
	elif selected == i:
		selected = -1
	elif board.can_pair(selected, i):
		var a := selected
		board.remove_pair(a, i)
		selected = -1
		hint_pair = []
		for k in [a, i]:
			_anims[k] = {"kind": "remove", "t": 0.0}
			_sparkle(_slot_pos(k) + Vector3(0, TILE_H, 0), board.golden.size() == board.size() and board.golden[k] == 1)
		pair_removed.emit(a, i)
	else:
		selected = i
	refresh()
	selection_changed.emit()


func show_hint(pair: Array) -> void:
	selected = -1
	hint_pair = pair
	refresh()


# ---------- Câmera ----------

func set_area(area: Rect2) -> void:
	_area = area
	if board == null or _mm.instance_count == 0:
		return
	_fit_camera()
	reset_zoom()


func _place_camera() -> void:
	var pitch := deg_to_rad(PITCH_DEG)
	var dir := Vector3(sin(_yaw) * cos(pitch), sin(pitch), cos(_yaw) * cos(pitch))
	var shake := Vector3.ZERO
	if _cam_shake > 0.0:
		var a := _cam_shake * 0.35
		shake = Vector3(randf_range(-a, a), randf_range(-a, a), 0)
	_camera.position = _target + dir * _distance + shake
	_camera.look_at(_target + shake, Vector3.UP)


func _screen_box() -> Rect2:
	var box := Rect2()
	for k in 8:
		var p := _camera.unproject_position(_bounds.get_endpoint(k))
		box = Rect2(p, Vector2.ZERO) if k == 0 else box.expand(p)
	return box


## Ajusta distância e alvo para o tabuleiro caber na área livre da tela.
func _fit_camera() -> void:
	_yaw = 0.0
	_target = Vector3(0, TILE_H, 0)
	_distance = 22.0
	var fit_size := _area.size * 0.95
	for it in 24:
		_place_camera()
		var box := _screen_box()
		var ratio: float = max(box.size.x / fit_size.x, box.size.y / fit_size.y)
		_distance *= lerp(1.0, ratio, 0.85)
		_place_camera()
		box = _screen_box()
		var off := _area.get_center() - box.get_center()
		var per_px := 2.0 * _distance * tan(deg_to_rad(_camera.fov) / 2.0) / get_viewport().get_visible_rect().size.y
		_target -= _camera.global_transform.basis.x * off.x * per_px
		_target += Vector3(0, 0, -1) * off.y * per_px / sin(deg_to_rad(PITCH_DEG))
	_base_target = _target
	_base_distance = _distance
	_place_camera()


func reset_zoom() -> void:
	zoom = 1.0
	_target = _base_target
	_distance = _base_distance
	_place_camera()
	if large_tiles and _area.size.x > 0 and _area.size.y > _area.size.x:
		_zoom_at(_area.get_center(), 1.5)


func _zoom_at(screen_pos: Vector2, factor: float) -> void:
	var before = _ground_point(screen_pos)
	zoom = clamp(zoom * factor, 1.0, MAX_ZOOM)
	_distance = _base_distance / zoom
	_place_camera()
	var after = _ground_point(screen_pos)
	if before != null and after != null:
		_target += before - after
	_clamp_target()
	_place_camera()


func _pan(from: Vector2, delta_px: Vector2) -> void:
	var a = _ground_point(from)
	var b = _ground_point(from + delta_px)
	if a != null and b != null:
		_target -= b - a
	_clamp_target()
	_place_camera()


func _clamp_target() -> void:
	if zoom <= 1.0:
		_target = _base_target
		return
	var half := _bounds.size / 2.0 * (1.0 - 1.0 / zoom)
	_target.x = clamp(_target.x, _base_target.x - half.x, _base_target.x + half.x)
	_target.z = clamp(_target.z, _base_target.z - half.z, _base_target.z + half.z)


func _ground_point(screen_pos: Vector2):
	var plane := Plane(Vector3.UP, TILE_H)
	return plane.intersects_ray(_camera.project_ray_origin(screen_pos), _camera.project_ray_normal(screen_pos))


func tile_at(screen_pos: Vector2) -> int:
	var origin := _camera.project_ray_origin(screen_pos)
	var dir := _camera.project_ray_normal(screen_pos)
	var best := -1
	var best_t := INF
	var half := Vector3((TILE_W - GAP) / 2.0, 0, (TILE_D - GAP) / 2.0)
	for i in board.size():
		if board.present[i] == 0:
			continue
		var p := _slot_pos(i)
		if i == selected:
			p.y += LIFT
		var box := AABB(p - half, Vector3(half.x * 2.0, TILE_H, half.z * 2.0))
		var hit = box.intersects_ray(origin, dir)
		if hit != null:
			var t: float = (hit - origin).length()
			if t < best_t:
				best_t = t
				best = i
	return best


func _unhandled_input(event: InputEvent) -> void:
	if board == null:
		return
	if event is InputEventScreenTouch:
		if event.pressed:
			_touches[event.index] = event.position
			if _touches.size() == 1:
				_press_pos = event.position
				_dragged = false
			elif _touches.size() == 2:
				_dragged = true
				var pts := _touches.values()
				_pinch_dist = pts[0].distance_to(pts[1])
		else:
			var was_single := _touches.size() == 1
			_touches.erase(event.index)
			if was_single and not _dragged and _area.has_point(event.position):
				var i := tile_at(event.position)
				if i >= 0:
					tap(i)
		get_viewport().set_input_as_handled()
	elif event is InputEventScreenDrag:
		_touches[event.index] = event.position
		if _touches.size() >= 2:
			var pts := _touches.values()
			var d: float = pts[0].distance_to(pts[1])
			if _pinch_dist > 0.0:
				_zoom_at((pts[0] + pts[1]) / 2.0, d / _pinch_dist)
			_pinch_dist = d
		elif event.position.distance_to(_press_pos) > TAP_SLOP or _dragged:
			_dragged = true
			if zoom > 1.0:
				_pan(event.position - event.relative, event.relative)
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			_zoom_at(event.position, 1.1)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_zoom_at(event.position, 1.0 / 1.1)
