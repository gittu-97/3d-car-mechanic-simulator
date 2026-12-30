extends SceneTree
## Packs the pictures of tools/build_city.py into assets/city: all walls in one texture with layers,
## so that a whole street is drawn at once.
##   godot --path . -s tools/build_city.gd -- <work folder>     (not headless: that keeps no pictures)

const SIZES := {"a": 1024, "b": 512}  ## colour, relief


func _init() -> void:
	var folder := OS.get_cmdline_user_args()[0]
	var names := FileAccess.get_file_as_string(folder.path_join("layers.txt")).split("\n", false)
	for tag: String in SIZES:
		var layers: Array[Image] = []
		for title in names:
			var image := Image.load_from_file(folder.path_join("%s_%s.png" % [title.strip_edges(), tag]))
			if image == null:
				quit(1)
				return
			if image.get_width() != SIZES[tag]:
				image.resize(SIZES[tag], SIZES[tag], Image.INTERPOLATE_LANCZOS)
			image.generate_mipmaps()
			image.compress(Image.COMPRESS_S3TC, Image.COMPRESS_SOURCE_SRGB if tag == "a" else Image.COMPRESS_SOURCE_GENERIC)
			layers.append(image)
		var texture := Texture2DArray.new()
		texture.create_from_images(layers)
		var error := ResourceSaver.save(texture, "res://assets/city/walls_%s.res" % tag, ResourceSaver.FLAG_COMPRESS)
		print("walls_%s: %d layers, error %d" % [tag, texture.get_layers(), error])
	quit()
