extends SceneTree
## Helper of build_photos.py: reads and writes picture files, which Python cannot do by itself.
##   godot --headless --path . -s tools/pictures.gd -- jobs.json
## A job is [from, to, size]. ".raw" files hold plain RGBA bytes, square.

func _init() -> void:
	var jobs: Array = JSON.parse_string(FileAccess.get_file_as_string(OS.get_cmdline_user_args()[0]))
	var id := WorkerThreadPool.add_group_task(func(i: int) -> void: _do(jobs[i][0], jobs[i][1], int(jobs[i][2])), jobs.size(), 4)
	WorkerThreadPool.wait_for_group_task_completion(id)
	quit()


func _do(from: String, to: String, size: int) -> void:
	var image: Image
	if from.ends_with(".raw"):
		image = Image.create_from_data(size, size, false, Image.FORMAT_RGBA8, FileAccess.get_file_as_bytes(from))
	else:
		image = Image.load_from_file(from)
		image.convert(Image.FORMAT_RGBA8)
		if image.get_width() != size or image.get_height() != size:
			image.resize(size, size, Image.INTERPOLATE_LANCZOS)
	if to.ends_with(".raw"):
		FileAccess.open(to, FileAccess.WRITE).store_buffer(image.get_data())
	elif to.ends_with(".jpg"):
		image.convert(Image.FORMAT_RGB8)
		image.save_jpg(to, 0.93)
	else:
		image.save_png(to)
