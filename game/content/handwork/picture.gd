extends RefCounted
# A picture the game takes of a good moment, through its own camera and without anything written over it. It lands in her
# postcards like the ones she takes herself (ui/postcards.gd), with a small version beside it.
# Returns the postcard's row; `file` stays empty where nothing is drawn (headless). `kept` gets the picture itself, to show it.
static func take(host: Node, from: Vector3, to: Vector3, fov: float, place: String, extra := {}, kept := []) -> Dictionary:
	var meta := {}
	var ix := host.get_node_or_null("/root/Interact")
	var ex = ix.get("explore") if ix else null
	if ex and ex.has_method("when"): meta = ex.when()
	var frame: Dictionary = ex.spots.default_frame if ex and ex.get("spots") else {}
	meta.merge({"place": place, "grade": "Natural", "frame": str(frame.get("id", "")), "frame_name": str(frame.get("name", "")), "subjects": [],
		"photo_target": {}, "x": snappedf(to.x, .1), "z": snappedf(to.z, .1), "file": "", "thumb": ""}, true)
	meta.merge(extra, true)
	if DisplayServer.get_name() != "headless":
		var img := await _look(host, from, to, fov)
		if img and not img.is_empty():
			DirAccess.make_dir_recursive_absolute("user://postcards")
			var stamp: String = Time.get_datetime_string_from_system().replace(":", "").replace("-", "") + "_%03d" % (Time.get_ticks_msec() % 1000)
			var path := "user://postcards/postcard_%s.png" % stamp
			var done := []
			var task := WorkerThreadPool.add_task(_store.bind(img, path, done), false, "moment picture")
			while not WorkerThreadPool.is_task_completed(task): await host.get_tree().process_frame
			WorkerThreadPool.wait_for_task_completion(task)
			if not done.is_empty(): meta.file = path
			kept.append(img)
			if done.size() > 1: meta.thumb = done[1]
	if ex and ex.has_method("journal") and meta.file != "": ex.journal().postcards.append(meta)
	if ex and ex.has_method("commit"): ex.commit()
	return meta

# Drawn larger than it is kept and with the edges of the running game, so that no new shaders are needed for it.
static func _look(host: Node, from: Vector3, to: Vector3, fov: float) -> Image:
	var main_view := host.get_viewport()
	var view := SubViewport.new()
	view.name = "MomentPicture"
	view.size = Vector2i(1600, 1000)
	view.world_3d = main_view.world_3d
	view.msaa_3d = main_view.msaa_3d
	view.screen_space_aa = main_view.screen_space_aa
	view.positional_shadow_atlas_size = main_view.positional_shadow_atlas_size
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var lens := Camera3D.new()
	lens.fov = fov
	lens.far = 1500.0
	view.add_child(lens)
	host.add_child(view)
	lens.look_at_from_position(from, to, Vector3.UP)
	lens.current = true
	for i in 2: await RenderingServer.frame_post_draw
	var img := view.get_texture().get_image()
	view.queue_free()
	return img

# Off the main thread: writing a picture takes longer than a frame.
static func _store(img: Image, path: String, done: Array):
	img.resize(1280, 800, Image.INTERPOLATE_LANCZOS)
	if img.save_png(path) != OK: return
	done.append(path)
	var small: Image = img.duplicate()
	small.resize(384, 240, Image.INTERPOLATE_LANCZOS)
	var thumb := path.get_basename() + "_thumb.png"
	if small.save_png(thumb) == OK: done.append(thumb)
