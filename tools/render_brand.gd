extends SceneTree
## Renderiza ícone e tela de abertura com as peças 3D do próprio jogo.
## Uso: xvfb-run godot --path . --rendering-driver opengl3 -s tools/render_brand.gd

const OUT := "res://assets/brand/"
const BG_CENTER := Color(0.16, 0.2, 0.47)
const BG_EDGE := Color(0.027, 0.043, 0.133)
const SPLASH_BG := Color(0.027, 0.043, 0.133)

var faces := {}


func _init() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	await _render_faces([31, 32, 9, -1])

	# Peças sobre fundo transparente (frente do ícone adaptativo).
	var tiles := await _render_tiles(Vector2i(1024, 1024), 0.0)
	var fg := tiles.duplicate()
	_save(fg, "icon_foreground.png", 432)

	# Fundo do ícone adaptativo: gradiente radial verde.
	var bg := _radial(Vector2i(1024, 1024), BG_CENTER, BG_EDGE)
	_save(bg, "icon_background.png", 432)

	# Ícone completo: fundo + peças um pouco menores, cantos arredondados.
	var tiles_small := await _render_tiles(Vector2i(1024, 1024), -0.14)
	var full := bg.duplicate()
	full.blend_rect(tiles_small, Rect2i(Vector2i.ZERO, tiles_small.get_size()), Vector2i.ZERO)
	_round_corners(full, 180)
	_save(full, "icon.png", 512)
	_save(full, "icon_192.png", 192)

	# Tela de abertura: peças + nome do jogo, fundo transparente
	# (a cor de fundo vem de boot_splash/bg_color).
	var splash := await _render_splash(Vector2i(900, 1100))
	_save(splash, "splash.png", 0)
	print("pronto")
	quit()


func _save(img: Image, name: String, size: int) -> void:
	var out := img.duplicate()
	if size > 0:
		out.resize(size, size, Image.INTERPOLATE_LANCZOS)
	out.save_png(ProjectSettings.globalize_path(OUT + name))
	print("salvo ", name)


func _radial(size: Vector2i, inner: Color, outer: Color) -> Image:
	var img := Image.create_empty(size.x, size.y, false, Image.FORMAT_RGBA8)
	var c := Vector2(size) / 2.0
	var r := c.length()
	for y in size.y:
		for x in size.x:
			var t: float = clamp(Vector2(x, y).distance_to(c * Vector2(1, 0.8)) / r, 0.0, 1.0)
			img.set_pixel(x, y, inner.lerp(outer, t * t * 1.2))
	return img


func _round_corners(img: Image, radius: int) -> void:
	var w := img.get_width()
	var h := img.get_height()
	for y in h:
		for x in w:
			var cx: int = clamp(x, radius, w - 1 - radius)
			var cy: int = clamp(y, radius, h - 1 - radius)
			var d := Vector2(x - cx, y - cy).length()
			if d > radius:
				img.set_pixel(x, y, Color(0, 0, 0, 0))
			elif d > radius - 1.5:
				var c := img.get_pixel(x, y)
				c.a *= clamp(radius - d, 0.0, 1.0)
				img.set_pixel(x, y, c)


func _render_faces(kinds: Array) -> void:
	var painter := TilePainter.new()
	var script := load("res://scripts/face_canvas.gd")
	var vps := {}
	for k in kinds:
		if k == -1:
			faces[k] = await _glyph_face("燈", Color(1.0, 0.3, 0.24))
			continue
		var vp := SubViewport.new()
		vp.size = Vector2i(256, 336)
		vp.render_target_update_mode = SubViewport.UPDATE_ONCE
		var canvas := Node2D.new()
		canvas.set_script(script)
		canvas.kind = k
		canvas.size = Vector2(256, 336)
		canvas.painter = painter
		canvas.bg = Themes.tile_set("festival")["face"]
		vp.add_child(canvas)
		root.add_child(vp)
		vps[k] = vp
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	for k in vps:
		var img: Image = vps[k].get_texture().get_image()
		img.generate_mipmaps()
		faces[k] = ImageTexture.create_from_image(img)
		vps[k].queue_free()


func _glyph_face(glyph: String, color: Color) -> Texture2D:
	var vp := SubViewport.new()
	vp.size = Vector2i(256, 336)
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	var bg := ColorRect.new()
	bg.color = Themes.tile_set("festival")["face"]
	bg.size = Vector2(256, 336)
	vp.add_child(bg)
	var l := Label.new()
	l.text = glyph
	l.size = Vector2(256, 320)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_font_override("font", load("res://assets/fonts/tiles_cjk.otf"))
	l.add_theme_font_size_override("font_size", 190)
	l.add_theme_color_override("font_color", color)
	vp.add_child(l)
	root.add_child(vp)
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var img := vp.get_texture().get_image()
	img.generate_mipmaps()
	vp.queue_free()
	return ImageTexture.create_from_image(img)


func _tile(kind: int, pos: Vector3, rot_deg: Vector3) -> MeshInstance3D:
	var ts := Themes.tile_set("festival")
	var mi := MeshInstance3D.new()
	mi.mesh = TileMesh.build(0.97, 1.29, 0.62, 0.16, 0.09, 0.05, 0.26, 8, 6)
	var back := StandardMaterial3D.new()
	back.albedo_color = ts["back"]
	back.roughness = 0.35
	var body := StandardMaterial3D.new()
	body.albedo_color = ts["body"]
	body.roughness = 0.3
	var face := StandardMaterial3D.new()
	face.albedo_texture = faces[kind]
	face.roughness = 0.3
	face.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	for m in [back, body, face]:
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
	mi.set_surface_override_material(0, back)
	mi.set_surface_override_material(1, body)
	mi.set_surface_override_material(2, face)
	# Deita a face para a câmera (+y da peça vira +z).
	mi.basis = Basis.from_euler(rot_deg * PI / 180.0) * Basis(Vector3.RIGHT, PI / 2.0)
	mi.position = pos
	return mi


func _scene(vp: SubViewport, zoom_out: float) -> void:
	vp.own_world_3d = true
	vp.transparent_bg = true
	vp.msaa_3d = Viewport.MSAA_8X
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(1, 1, 1)
	env.ambient_light_energy = 0.45
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new()
	we.environment = env
	vp.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-30, -35, 0)
	sun.light_energy = 1.1
	vp.add_child(sun)
	var cam := Camera3D.new()
	cam.fov = 30.0 * (1.0 + zoom_out)
	cam.position = Vector3(0, 0.35, 6.2)
	vp.add_child(cam)
	cam.look_at(Vector3(0, 0.05, 0), Vector3.UP)
	vp.add_child(_tile(32, Vector3(-0.78, 0.22, -0.45), Vector3(0, 24, 10)))
	vp.add_child(_tile(9, Vector3(0.78, 0.22, -0.45), Vector3(0, -24, -10)))
	vp.add_child(_tile(-1, Vector3(0, -0.05, 0.35), Vector3(-4, 0, 0)))
	var halo := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(5.2, 5.2)
	var hm := StandardMaterial3D.new()
	hm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	hm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	hm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	var g := Gradient.new()
	g.set_color(0, Color(1.0, 0.55, 0.2, 0.9))
	g.set_color(1, Color(1.0, 0.4, 0.1, 0.0))
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(0.5, 0.0)
	hm.albedo_texture = gt
	q.material = hm
	halo.mesh = q
	halo.position = Vector3(0, 0.1, -1.4)
	vp.add_child(halo)
	var warm := OmniLight3D.new()
	warm.position = Vector3(0, -0.2, 1.6)
	warm.light_color = Color(1.0, 0.6, 0.25)
	warm.light_energy = 0.5
	warm.omni_range = 3.5
	vp.add_child(warm)


func _render_tiles(size: Vector2i, zoom_out: float) -> Image:
	var vp := SubViewport.new()
	vp.size = size
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	_scene(vp, zoom_out)
	for i in 4:
		await RenderingServer.frame_post_draw
	var img := vp.get_texture().get_image()
	img.convert(Image.FORMAT_RGBA8)
	vp.queue_free()
	return img


func _render_splash(size: Vector2i) -> Image:
	var vp := SubViewport.new()
	vp.size = size
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	_scene(vp, 0.35)
	var title := Label.new()
	title.text = "Jade Lantern"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 104)
	title.add_theme_font_override("font", load("res://assets/fonts/Poppins-Black.ttf"))
	title.add_theme_color_override("font_color", Color.WHITE)
	title.add_theme_color_override("font_shadow_color", Color(1.0, 0.55, 0.2, 0.9))
	title.add_theme_constant_override("shadow_outline_size", 16)
	title.position = Vector2(0, size.y - 230)
	title.size = Vector2(size.x, 120)
	vp.add_child(title)
	var sub := Label.new()
	sub.text = "MAHJONG SOLITAIRE"
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.add_theme_font_size_override("font_size", 38)
	var subf := FontVariation.new()
	subf.base_font = load("res://assets/fonts/Poppins-SemiBold.ttf")
	subf.spacing_glyph = 8
	sub.add_theme_font_override("font", subf)
	sub.add_theme_color_override("font_color", Color(1.0, 0.82, 0.4))
	sub.position = Vector2(0, size.y - 110)
	sub.size = Vector2(size.x, 60)
	vp.add_child(sub)
	for i in 4:
		await RenderingServer.frame_post_draw
	var img := vp.get_texture().get_image()
	img.convert(Image.FORMAT_RGBA8)
	vp.queue_free()
	return img
