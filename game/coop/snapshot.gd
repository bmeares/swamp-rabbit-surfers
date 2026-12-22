extends Node
# The picture of the two in the trishaw, taken from the end of the passenger's own arm. It is drawn once by a second small
# camera and comes back from the graphics card a few frames later, so nobody's ride waits for it. It lands in her postcards
# (ui/postcards.gd) and is held up for a moment in the corner of whoever took it.
const FONTS := preload("res://ui/ui_fonts.gd")
const SIZE := Vector2i(1280, 800)
# m from the trishaw, forward is -Z. From this side both faces are in the picture: whoever pedals sits behind and higher.
const FROM := Vector3(1.70, 1.90, -2.50)
const TO := Vector3(0.0, 1.27, -.45)
const FOV := 44.0
const STAY := 3.4
const UNSEEN := 1 << 19      # this lens does not draw it, like the one of ui/photo_mode.gd
const IN_THE_WAY := .9       # m
var busy := false
var _view: SubViewport
var _lens: Camera3D
var _light: OmniLight3D      # the flash, once the lamps are lit
var _image: Image

func take(host: Node3D, canvas: CanvasLayer, room: Callable):
	if busy: return
	busy = true
	var meta := _about(host)
	if DisplayServer.get_name() != "headless":
		_set_up(host)
		var both: Array[RID] = [host.get_rid()]
		if is_instance_valid(host.carrying): both.append(host.carrying.get_rid())
		var free := host.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(host.to_global(TO), host.to_global(FROM), 1, both))
		var from: Vector3 = host.to_global(FROM) if free.is_empty() else (free.position as Vector3).lerp(host.to_global(TO), .12)
		_lens.look_at_from_position(from, host.to_global(TO), Vector3.UP)
		_lens.reset_physics_interpolation()       # it is here now, not on its way from the last picture
		var night: float = get_node("/root/Main").env.night
		_light.light_energy = 1.3 * night
		_light.visible = night > .1
		var passing := _passing(from, host.to_global(TO))
		for mesh: GeometryInstance3D in passing: mesh.layers = UNSEEN
		_view.render_target_update_mode = SubViewport.UPDATE_ONCE
		await _handed_over()
		_light.visible = false
		for mesh in passing:
			if is_instance_valid(mesh): mesh.layers = passing[mesh]
	var audio := get_node_or_null("/root/Audio")
	if audio: audio.play_event("photo_shutter")
	if _view:
		_flash(canvas, room.call())
		await _fetch()
		if _image and not _image.is_empty(): await _keep(meta)
	var explore: Node = _explore()
	if explore and (meta.file != "" or _view == null):
		explore.journal().postcards.append(meta)
		explore.commit()
		if _view: _hold_up(canvas, room.call())
	_image = null
	busy = false

# Until the frame with this picture has gone to be drawn: whatever is asked of the graphics card after that comes after it.
# frame_post_draw does not say so. Where a thread of its own does the drawing it may still tell of the frame before, and the
# print would be black, or the last one again.
func _handed_over():
	var drawn := Engine.get_frames_drawn()
	while Engine.get_frames_drawn() == drawn: await get_tree().process_frame

# Whoever happens to walk by between the lens and the two: in this one picture they are left out.
func _passing(from: Vector3, to: Vector3) -> Dictionary:
	var found := {}
	for a: Dictionary in get_node("/root/Crowd").near_list:
		if a.node == null: continue
		var on := Geometry2D.get_closest_point_to_segment(a.xz, Vector2(from.x, from.z), Vector2(to.x, to.z))
		if on.distance_to(a.xz) > IN_THE_WAY or absf(a.node.global_position.y - to.y) > 3.0: continue
		for mesh: GeometryInstance3D in a.node.find_children("*", "GeometryInstance3D", true, false): found[mesh] = mesh.layers
	return found

func _explore() -> Node:
	var interact := get_node_or_null("/root/Interact")
	return interact.get("explore") if interact else null

func _about(host: Node3D) -> Dictionary:
	var explore: Node = _explore()
	var meta: Dictionary = explore.when() if explore else {}
	meta.merge({"place": explore.place_name(host.global_position) if explore else "", "grade": "Natural", "frame": "none", "frame_name": "None", "subjects": [],
		"photo_target": {}, "x": snappedf(host.global_position.x, .1), "z": snappedf(host.global_position.z, .1), "file": "", "thumb": "", "title": "A ride for two"}, true)
	return meta

# Drawn with the same edges as the running picture: then the graphics card needs nothing new for it.
func _set_up(host: Node3D):
	if _view: return
	var main_view := host.get_viewport()
	_view = SubViewport.new()
	_view.size = SIZE
	_view.world_3d = main_view.find_world_3d()
	_view.msaa_3d = main_view.msaa_3d
	_view.screen_space_aa = main_view.screen_space_aa
	_view.positional_shadow_atlas_size = main_view.positional_shadow_atlas_size
	_view.mesh_lod_threshold = main_view.mesh_lod_threshold
	_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_lens = Camera3D.new()
	_lens.fov = FOV
	_lens.far = 900.0
	_lens.cull_mask &= ~UNSEEN
	_light = OmniLight3D.new()
	_light.omni_range = 9.0
	_light.omni_attenuation = .8
	_light.light_color = Color(1, .93, .83)
	_light.light_specular = .15
	_light.visible = false
	_lens.add_child(_light)
	_view.add_child(_lens)
	add_child(_view)
	_lens.current = true

# --- back from the graphics card, without waiting for it ----------------------------------------------------------------------
var _here := false
func _fetch():
	_here = false
	if RenderingServer.get_rendering_device() == null:       # the browser draws in another way
		_image = _view.get_texture().get_image()
		return
	RenderingServer.call_on_render_thread(_ask.bind(_view.get_texture().get_rid()))
	for i in 90:
		if _here: return
		await get_tree().process_frame

func _ask(texture: RID):     # on the drawing thread
	var card := RenderingServer.get_rendering_device()
	var raw := RenderingServer.texture_get_rd_texture(texture)
	if not raw.is_valid() or card.texture_get_data_async(raw, 0, _arrived) != OK: _develop.call_deferred(PackedByteArray())

func _arrived(bytes: PackedByteArray):     # on the drawing thread
	_develop.call_deferred(bytes)

func _develop(bytes: PackedByteArray):
	_image = Image.create_from_data(SIZE.x, SIZE.y, false, Image.FORMAT_RGBA8, bytes) if bytes.size() == SIZE.x * SIZE.y * 4 else null
	_here = true

# --- on paper ---------------------------------------------------------------------------------------------------------------------
var _small: Image
func _keep(meta: Dictionary):
	DirAccess.make_dir_recursive_absolute("user://postcards")
	var stamp: String = Time.get_datetime_string_from_system().replace(":", "").replace("-", "") + "_%03d" % (Time.get_ticks_msec() % 1000)
	var path := "user://postcards/postcard_%s.png" % stamp
	var done := []
	var task := WorkerThreadPool.add_task(_store.bind(_image, path, done), false, "a ride for two")
	while not WorkerThreadPool.is_task_completed(task): await get_tree().process_frame
	WorkerThreadPool.wait_for_task_completion(task)
	if done.is_empty(): return
	meta.file = path
	meta.thumb = done[0]
	_small = done[1]

static func _store(image: Image, path: String, done: Array):     # writing a picture takes longer than a frame
	image.convert(Image.FORMAT_RGB8)
	if image.save_png(path) != OK: return
	var small: Image = image.duplicate()
	small.resize(384, 240, Image.INTERPOLATE_LANCZOS)
	var thumb := path.get_basename() + "_thumb.png"
	done.append(thumb if small.save_png(thumb) == OK else "")
	done.append(small)

func _flash(canvas: CanvasLayer, room: Rect2):
	var light := ColorRect.new()
	light.color = Color(1, .98, .93, .75)
	light.position = room.position
	light.size = room.size
	light.mouse_filter = Control.MOUSE_FILTER_IGNORE
	canvas.add_child(light)
	var fade := light.create_tween()
	fade.tween_property(light, "color:a", 0.0, .35)
	fade.tween_callback(light.queue_free)

func _hold_up(canvas: CanvasLayer, room: Rect2):
	var wide := minf(300.0, room.size.x * .42)
	var paper := Panel.new()
	var skin := StyleBoxFlat.new()
	skin.bg_color = Color("fbf4e4")
	skin.set_corner_radius_all(5)
	skin.shadow_color = Color(.12, .07, .03, .4)
	skin.shadow_size = 12
	skin.shadow_offset = Vector2(0, 5)
	paper.add_theme_stylebox_override("panel", skin)
	paper.mouse_filter = Control.MOUSE_FILTER_IGNORE
	paper.size = Vector2(wide, wide * .74)
	var photo := TextureRect.new()
	photo.texture = ImageTexture.create_from_image(_small)
	photo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	photo.stretch_mode = TextureRect.STRETCH_SCALE
	photo.position = Vector2.ONE * wide * .045
	photo.size = Vector2(wide * .91, wide * .91 * .625)
	photo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	paper.add_child(photo)
	var words := Label.new()
	words.text = "A ride for two"
	words.add_theme_font_override("font", FONTS.bold())
	words.add_theme_font_size_override("font_size", int(wide * .062))
	words.add_theme_color_override("font_color", Color("5a3a22"))
	words.position = Vector2(wide * .05, wide * .625)
	paper.add_child(words)
	canvas.add_child(paper)
	_small = null
	paper.pivot_offset = paper.size * .5
	# In his own half the two of them ride on the right, over his card. In a picture for everybody his card is on the left, and
	# the news of the day come down to the middle of the right edge.
	var half := room.size.x < canvas.get_viewport().get_visible_rect().size.x
	var there := Vector2(room.position.x + 22.0 if half else room.end.x - wide - 22.0, room.end.y - paper.size.y - (100.0 if half else 36.0))
	paper.position = there + Vector2(0, paper.size.y * .7)
	paper.rotation = .12
	paper.modulate.a = 0.0
	var way := paper.create_tween()
	way.set_parallel(true)
	way.tween_property(paper, "position", there, .45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	way.tween_property(paper, "rotation", .035, .45)
	way.tween_property(paper, "modulate:a", 1.0, .2)
	way.chain().tween_interval(STAY)
	way.chain().tween_property(paper, "modulate:a", 0.0, .4)
	way.chain().tween_callback(paper.queue_free)
