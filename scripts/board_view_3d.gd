class_name BoardView3D
extends Node3D
## Tabuleiro em 3D: peças, mesa, luz, câmera, toque por raio, zoom e arrasto.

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
const MAX_ZOOM := 2.6
const TAP_SLOP := 14.0

const STATE_NORMAL := 0
const STATE_SELECTED := 1
const STATE_HINT := 2
const STATE_DIM := 3
const STATE_GOLD := 4
const TINTS := [Color(1, 1, 1), Color(1.0, 0.86, 0.5), Color(0.7, 0.88, 1.0), Color(0.74, 0.74, 0.72), Color(1.0, 0.8, 0.4)]
const GOLD_BODY := Color(0.96, 0.74, 0.26)

var board: Board
var dim_blocked := true
var selected := -1
var hint_pair: Array = []
var zoom := 1.0

var _camera := Camera3D.new()
var _sun: DirectionalLight3D
var _gold_mat := StandardMaterial3D.new()
var _gold_dim_mat := StandardMaterial3D.new()
var high_quality := true
var _tiles: Array[MeshInstance3D] = []
var _face_textures: Array[Texture2D] = []
var _face_mats := {}
var _body_mats: Array = []
var _back_mat := StandardMaterial3D.new()
var _mesh: ArrayMesh
var _mesh_high: ArrayMesh
var _mesh_low: ArrayMesh
var _env: Environment
var _gradient := Gradient.new()
var _face_bg := Color()
var _show_index := false
var _tile_set_id := ""
var _layout_slots: Array[Vector3i] = []
var _center := Vector3.ZERO
var _bounds := AABB()
var _target := Vector3.ZERO
var _distance := 20.0
var _base_target := Vector3.ZERO
var _base_distance := 20.0
var _area := Rect2()
var _removing := {}
var _touches := {}
var _press_pos := Vector2.ZERO
var _dragged := false
var _pinch_dist := 0.0


func _ready() -> void:
	_build_world()
	_mesh_high = TileMesh.build(TILE_W - GAP, TILE_D - GAP, TILE_H, 0.16, 0.09, 0.05, TILE_H * 0.42, 6, 4)
	_mesh_low = TileMesh.build(TILE_W - GAP, TILE_D - GAP, TILE_H, 0.16, 0.09, 0.05, TILE_H * 0.42, 2, 1)
	_mesh = _mesh_high if high_quality else _mesh_low
	_back_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	for t in TINTS:
		var m := StandardMaterial3D.new()
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		_body_mats.append(m)
	for gm in [_gold_mat, _gold_dim_mat]:
		gm.cull_mode = BaseMaterial3D.CULL_DISABLED
		gm.metallic = 0.55
		gm.roughness = 0.28
	_gold_mat.albedo_color = GOLD_BODY
	_gold_dim_mat.albedo_color = GOLD_BODY * TINTS[STATE_DIM]
	textures_ready.emit()


## Qualidade gráfica: baixa desliga sombras e antisserrilhado.
func set_quality(high: bool) -> void:
	high_quality = high
	if _sun:
		_sun.shadow_enabled = high
	var vp := get_viewport()
	vp.msaa_3d = Viewport.MSAA_2X if high else Viewport.MSAA_DISABLED
	vp.scaling_3d_scale = 1.0 if high else 0.8
	if _mesh_high:
		_mesh = _mesh_high if high else _mesh_low
		for mi in _tiles:
			mi.mesh = _mesh


## Aplica conjunto de peças, mesa e números. Recria as texturas se preciso.
func apply_theme(tile_set_id: String, table_id: String, numbers: bool) -> void:
	var ts := Themes.tile_set(tile_set_id)
	var tb := Themes.table(table_id)
	_back_mat.albedo_color = ts["back"]
	_back_mat.roughness = 0.35
	for k in TINTS.size():
		_body_mats[k].albedo_color = Color(ts["body"]) * TINTS[k]
		_body_mats[k].roughness = ts["roughness"]
	_gradient.set_color(0, tb["center"])
	_gradient.set_color(1, tb["edge"])
	_env.background_color = tb["edge"]
	if _face_textures.is_empty() or ts["face"] != _face_bg or numbers != _show_index:
		_face_bg = ts["face"]
		_show_index = numbers
		await _render_faces()
		_face_mats.clear()
	_tile_set_id = tile_set_id
	refresh()


func _build_world() -> void:
	var env := Environment.new()
	_env = env
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.03, 0.13, 0.09)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.92, 0.95, 1.0)
	env.ambient_light_energy = 0.32
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 0.95
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	var sun := DirectionalLight3D.new()
	_sun = sun
	sun.rotation_degrees = Vector3(-48, -28, 0)
	sun.light_energy = 0.95
	sun.light_color = Color(1.0, 0.97, 0.9)
	sun.shadow_enabled = true
	sun.shadow_blur = 1.5
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance = 40.0
	add_child(sun)

	# Mesa de feltro com vinheta (mais clara no centro).
	var tex := GradientTexture2D.new()
	tex.gradient = _gradient
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(0.5, 0.0)
	tex.width = 512
	tex.height = 512
	var felt := StandardMaterial3D.new()
	felt.albedo_texture = tex
	felt.roughness = 1.0
	var plane := PlaneMesh.new()
	plane.size = Vector2(70, 70)
	var table := MeshInstance3D.new()
	table.mesh = plane
	table.material_override = felt
	table.position.y = -0.002
	table.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(table)

	_camera.fov = 40.0
	_camera.current = true
	add_child(_camera)


func _render_faces() -> void:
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
	_face_textures.clear()
	for vp in viewports:
		var img := vp.get_texture().get_image()
		img.generate_mipmaps()
		_face_textures.append(ImageTexture.create_from_image(img))
		vp.queue_free()


func _face_mat(kind: int, state: int) -> StandardMaterial3D:
	var key := kind * 8 + state
	if not _face_mats.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_texture = _face_textures[kind]
		m.albedo_color = TINTS[state]
		m.roughness = Themes.tile_set(_tile_set_id)["roughness"]
		m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		_face_mats[key] = m
	return _face_mats[key]


# ---------- Tabuleiro ----------

func _slot_pos(i: int) -> Vector3:
	var s := board.slots[i]
	return Vector3(s.x / 2.0 * TILE_W + TILE_W / 2.0, s.z * TILE_H, s.y / 2.0 * TILE_D + TILE_D / 2.0) - _center


func set_board(b: Board) -> void:
	board = b
	if _layout_slots != board.slots:
		_layout_slots = board.slots.duplicate()
		for mi in _tiles:
			mi.queue_free()
		_tiles.clear()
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
		for i in board.size():
			var mi := MeshInstance3D.new()
			mi.mesh = _mesh
			mi.set_surface_override_material(TileMesh.SURF_BACK, _back_mat)
			add_child(mi)
			_tiles.append(mi)
		if _area.size.x > 0:
			_fit_camera()
			reset_zoom()
	clear_marks()


func clear_marks() -> void:
	selected = -1
	hint_pair = []
	_removing.clear()
	refresh()


## Atualiza posição, visibilidade e cores de todas as peças.
func refresh() -> void:
	if board == null:
		return
	for i in board.size():
		var mi := _tiles[i]
		if board.present[i] == 0:
			if not _removing.has(i):
				mi.visible = false
			continue
		mi.visible = true
		mi.scale = Vector3.ONE
		var state := STATE_NORMAL
		if i == selected:
			state = STATE_SELECTED
		elif hint_pair.has(i):
			state = STATE_HINT
		elif dim_blocked and not board.is_free(i):
			state = STATE_DIM
		var pos := _slot_pos(i)
		if state == STATE_SELECTED:
			pos.y += LIFT
		mi.position = pos
		var is_gold := board.golden.size() == board.size() and board.golden[i] == 1
		var body: Material = _body_mats[state]
		var face_state := state
		if is_gold:
			body = _gold_dim_mat if state == STATE_DIM else _gold_mat
			if state == STATE_NORMAL:
				face_state = STATE_GOLD
		mi.set_surface_override_material(TileMesh.SURF_BODY, body)
		mi.set_surface_override_material(TileMesh.SURF_FACE, _face_mat(board.kinds[i], face_state))


## Posição na tela do topo de uma peça (para efeitos de interface).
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
	var quad := QuadMesh.new()
	quad.size = Vector2(0.12, 0.12)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.vertex_color_use_as_albedo = true
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	quad.material = mat
	p.mesh = quad
	var ramp := Gradient.new()
	var c := Color(1.0, 0.82, 0.3) if gold else Color(1.0, 0.97, 0.85)
	ramp.set_color(0, c)
	ramp.set_color(1, Color(c, 0.0))
	p.color_ramp = ramp
	p.position = at
	add_child(p)
	p.emitting = true
	get_tree().create_timer(1.2).timeout.connect(p.queue_free)


func _animate_removal(i: int) -> void:
	_removing[i] = true
	var mi := _tiles[i]
	_sparkle(mi.position + Vector3(0, TILE_H, 0), board.golden[i] == 1)
	var tw := create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	tw.tween_property(mi, "position:y", mi.position.y + 2.2, 0.32)
	tw.tween_property(mi, "scale", Vector3(0.2, 0.2, 0.2), 0.32)
	tw.chain().tween_callback(func():
		_removing.erase(i)
		if board.present[i] == 0:
			mi.visible = false
		mi.scale = Vector3.ONE)


func _shake(i: int) -> void:
	var mi := _tiles[i]
	var x := _slot_pos(i).x
	var tw := create_tween()
	for k in 4:
		tw.tween_property(mi, "position:x", x + (0.08 if k % 2 == 0 else -0.08), 0.04)
	tw.tween_property(mi, "position:x", x, 0.04)


func tap(i: int) -> void:
	if not board.is_free(i):
		_shake(i)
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
		_animate_removal(a)
		_animate_removal(i)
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
	if board == null or _tiles.is_empty():
		return
	_fit_camera()
	reset_zoom()


func _place_camera() -> void:
	var pitch := deg_to_rad(PITCH_DEG)
	var dir := Vector3(0, sin(pitch), cos(pitch))
	_camera.position = _target + dir * _distance
	_camera.look_at(_target, Vector3.UP)


func _screen_box() -> Rect2:
	var box := Rect2()
	var first := true
	for k in 8:
		var p := _camera.unproject_position(_bounds.get_endpoint(k))
		if first:
			box = Rect2(p, Vector2.ZERO)
			first = false
		else:
			box = box.expand(p)
	return box


## Ajusta distância e alvo para o tabuleiro caber na área livre da tela.
func _fit_camera() -> void:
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
		var right := _camera.global_transform.basis.x
		var fwd := Vector3(0, 0, -1)
		_target -= right * off.x * per_px
		_target += fwd * off.y * per_px / sin(deg_to_rad(PITCH_DEG))
	_base_target = _target
	_base_distance = _distance
	_place_camera()


func reset_zoom() -> void:
	zoom = 1.0
	_target = _base_target
	_distance = _base_distance
	_place_camera()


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


func _pan(delta_px: Vector2) -> void:
	var a = _ground_point(_press_pos)
	var b = _ground_point(_press_pos + delta_px)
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
		var p := _tiles[i].position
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
				_press_pos = event.position - event.relative
				_pan(event.relative)
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			_zoom_at(event.position, 1.1)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_zoom_at(event.position, 1.0 / 1.1)
