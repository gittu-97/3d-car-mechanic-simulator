extends Node
## Makes the pictures that are worked out from the game itself. Nothing is downloaded. Needs a window (not --headless):
## godot --path . res://tests/bake/bake.tscn -- [imposters] [sky] [skylight] [trims] [--look=<folder for PNGs>]
## Run "skylight" again whenever buildings change (suite_graphics reminds you), "imposters" when trees do.

const LEVELS: Array[float] = [0.42, 0.72, 1.0]  ## cloud cover of the three skies

var _look := ""


func _ready() -> void:
	Settings.persist = false
	SaveGame.path = ""
	var wanted := OS.get_cmdline_user_args()
	for arg in wanted:
		if arg.begins_with("--look="):
			_look = arg.trim_prefix("--look=")
	if "imposters" in wanted:
		await _imposters()
	if "sky" in wanted:
		await _sky()
	if "trims" in wanted:
		await _trims()
	if "skylight" in wanted:
		await _sky_light()
	get_tree().quit()


func _save(texture: Resource, path: String) -> void:
	print("%s: error %d" % [path, ResourceSaver.save(texture, path, ResourceSaver.FLAG_COMPRESS)])


func _note(image: Image, title: String) -> void:
	if _look != "":
		image.save_png(_look.path_join(title + ".png"))


## Renders one flat shader and returns the picture.
func _paint(shader: String, size: Vector2i, values: Dictionary, precise := true) -> Image:
	var view := SubViewport.new()
	view.size = size
	view.use_hdr_2d = precise
	view.render_target_update_mode = SubViewport.UPDATE_ONCE
	var rect := ColorRect.new()
	rect.size = size
	var material := ShaderMaterial.new()
	material.shader = load(shader)
	for key: StringName in values:
		material.set_shader_parameter(key, values[key])
	rect.material = material
	view.add_child(rect)
	add_child(view)
	await RenderingServer.frame_post_draw
	var image := view.get_texture().get_image()
	view.queue_free()
	return image


func _imposters() -> void:
	const FINE := Imposters.TILE * 2
	var view := SubViewport.new()
	view.size = Vector2i(FINE, FINE)
	view.own_world_3d = true
	view.transparent_bg = true
	view.msaa_3d = Viewport.MSAA_8X
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(view)
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.far = 40.0
	view.add_child(camera)
	var plant := MeshInstance3D.new()
	view.add_child(plant)
	var shapes := [Greenery.leafy_tree(1.0), Greenery.leafy_tree(0.5), Greenery.conifer_mesh()]
	var tints := [Color(1.0, 1.0, 0.9), Color(1.0, 1.0, 0.9), Color(1.15, 1.2, 1.0)]
	for directions: bool in [false, true]:
		var atlas := Image.create_empty(Imposters.TILE * Imposters.FRAMES, Imposters.TILE * shapes.size(), false, Image.FORMAT_RGBA8)
		for kind in shapes.size():
			plant.mesh = shapes[kind]
			for i in 2:
				var material := ShaderMaterial.new()
				material.shader = load("res://tests/bake/plant.gdshader")
				material.set_shader_parameter(&"directions", directions)
				material.set_shader_parameter(&"bark", i == 1)
				material.set_shader_parameter(&"leaves", Surfaces.picture("bark" if i == 1 else ("needles" if kind == 2 else "leaves")))
				material.set_shader_parameter(&"tint", Vector3(tints[kind].r, tints[kind].g, tints[kind].b))
				plant.set_surface_override_material(i, material)
			var box: Vector4 = Imposters.SIZES[kind]
			print("%s of %s" % [plant.mesh.get_aabb(), box])
			camera.keep_aspect = Camera3D.KEEP_HEIGHT
			camera.size = box.y
			plant.scale = Vector3.ONE
			for k in Imposters.FRAMES:
				# Square pictures: the plant is stretched sideways to fill them
				var angle := k * TAU / Imposters.FRAMES
				var out := Vector3(sin(angle), 0, cos(angle))
				camera.transform = Transform3D(Basis(Vector3(out.z, 0, -out.x) * (box.x / box.y), Vector3.UP, out), Vector3(0, box.z + box.y * 0.5, 0) + out * 15.0).orthonormalized()
				camera.size = box.y
				var stretch := Basis(Vector3(out.z, 0, -out.x), Vector3.UP, out)
				plant.basis = stretch * Basis.from_scale(Vector3(box.y / box.x, 1, 1)) * stretch.inverse()
				await RenderingServer.frame_post_draw
				await RenderingServer.frame_post_draw
				var image := view.get_texture().get_image()
				image.convert(Image.FORMAT_RGBA8)
				image.fix_alpha_edges()
				image.resize(Imposters.TILE, Imposters.TILE, Image.INTERPOLATE_BILINEAR)
				atlas.blit_rect(image, Rect2i(0, 0, Imposters.TILE, Imposters.TILE), Vector2i(k, kind) * Imposters.TILE)
		_note(atlas, "imposters_%s" % directions)
		if directions:
			atlas.convert(Image.FORMAT_RGB8)
		atlas.generate_mipmaps()
		atlas.compress(Image.COMPRESS_S3TC, Image.COMPRESS_SOURCE_GENERIC if directions else Image.COMPRESS_SOURCE_SRGB)
		_save(ImageTexture.create_from_image(atlas), Imposters.FOLDER + ("trees_n.res" if directions else "trees.res"))
	view.queue_free()


func _sky() -> void:
	const SIZE := Vector2i(2048, 512)
	const TILE := Vector2i(128, 128)
	for index in 2:
		var layers: Array[Image] = []
		for k in LEVELS.size():
			var whole := Image.create_empty(SIZE.x, SIZE.y, false, Image.FORMAT_RGBAF)
			for y in range(0, SIZE.y, TILE.y):
				for x in range(0, SIZE.x, TILE.x):
					var part: Image = await _paint("res://tests/bake/clouds.gdshader", TILE, {&"tile": Vector4(x / float(SIZE.x), y / float(SIZE.y), TILE.x / float(SIZE.x), TILE.y / float(SIZE.y)),
							&"pass_index": index, &"cover": LEVELS[k], &"seed": 11.0 + k * 40.0})
					part.convert(Image.FORMAT_RGBAF)
					whole.blit_rect(part, Rect2i(Vector2i.ZERO, TILE), Vector2i(x, y))
			_note(whole, "sky_%d_%d" % [index, k])
			whole.convert(Image.FORMAT_RGBF if index == 0 else Image.FORMAT_RG8)
			if index == 0:
				whole.convert(Image.FORMAT_RGBH)
			whole.generate_mipmaps()
			if index == 0:
				whole.compress(Image.COMPRESS_BPTC, Image.COMPRESS_SOURCE_GENERIC)
			else:
				whole.compress_from_channels(Image.COMPRESS_S3TC, Image.USED_CHANNELS_RG)
			layers.append(whole)
			print("sky %d %d format %d" % [index, k, whole.get_format()])
		var texture := Texture2DArray.new()
		texture.create_from_images(layers)
		_save(texture, "res://assets/sky/clouds_%s.res" % ["light", "shape"][index])


func _trims() -> void:
	for index in 3:
		var image: Image = await _paint("res://tests/bake/trims.gdshader", Vector2i(1024, 1024), {&"pass_index": index}, false)
		image.convert(Image.FORMAT_RGB8)
		_note(image, "trims_%d" % index)
		image.generate_mipmaps()
		image.compress(Image.COMPRESS_S3TC, Image.COMPRESS_SOURCE_SRGB if index == 0 else Image.COMPRESS_SOURCE_GENERIC)
		_save(ImageTexture.create_from_image(image), "res://assets/city/trims%s.res" % ["", "_n", "_r"][index])


func _sky_light() -> void:
	const SIDE := 884
	var main: Node = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	var city: City = main.world.city
	var heights := Image.create_empty(SIDE, SIDE, false, Image.FORMAT_RF)
	for i in City.footprints.size():
		var area := City.footprints[i]
		# Towers get narrower; two thirds of their height count
		var high := city.heights[i] if city.heights[i] < 60.0 else city.heights[i] * 0.66
		heights.fill_rect(Rect2i(Rect2(area.position + Vector2.ONE * SIDE * 0.5, area.size)), Color(high, 0, 0))
	for building: Vector3 in [Vector3(0, 3.4, -22), Vector3(World.SHOP_X, 3.6, -22), Vector3(World.DEALER_X, 4.4, -27)]:
		var size := Vector2(17, 10) if building.x == World.DEALER_X else Vector2(12, 10)
		heights.fill_rect(Rect2i(Rect2(Vector2(building.x, building.z) - size * 0.5 + Vector2.ONE * SIDE * 0.5, size)), Color(building.y, 0, 0))
	var map := ImageTexture.create_from_image(heights)
	var first: Image = await _paint("res://tests/bake/sky_light.gdshader", Vector2i(SIDE, SIDE), {&"heights": map})
	var image: Image = await _paint("res://tests/bake/sky_light.gdshader", Vector2i(SIDE, SIDE), {&"heights": map, &"before": ImageTexture.create_from_image(first), &"pass_index": 1})
	image.convert(Image.FORMAT_RGBF)
	image.convert(Image.FORMAT_RGB8)
	_note(image, "sky_light")
	image.resize(884, 884)
	image.generate_mipmaps()
	image.compress(Image.COMPRESS_S3TC, Image.COMPRESS_SOURCE_GENERIC)
	var texture := ImageTexture.create_from_image(image)
	texture.set_meta(&"city", city.fingerprint())
	_save(texture, "res://assets/city/sky_light.res")
	main.queue_free()
