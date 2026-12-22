extends "res://coop/snapshot.gd"
# A postcard of her on a bench, by the same small second camera that takes the two in a trishaw. It goes into her journal and is
# held up in the middle of the screen.
const PRINT := preload("res://content/print_card.gd")

func of_her(p: Node3D, from: Transform3D, words: String, canvas: CanvasLayer):
	if busy: return
	busy = true
	var meta := _about(p)
	meta.title = words
	if DisplayServer.get_name() != "headless":
		_set_up(p)
		_lens.fov = 46.0
		_lens.global_transform = from
		_lens.reset_physics_interpolation()
		var night: float = get_node("/root/Main").env.night
		_light.light_energy = 1.3 * night
		_light.visible = night > .1
		await get_tree().process_frame
		var passing := _passing(from.origin, p.global_position + Vector3.UP)
		for mesh: GeometryInstance3D in passing: mesh.layers = UNSEEN
		_view.render_target_update_mode = SubViewport.UPDATE_ONCE
		await _handed_over()
		_light.visible = false
		for mesh in passing:
			if is_instance_valid(mesh): mesh.layers = passing[mesh]
	get_node("/root/Main").content.photos += 1      # the shutter (audio/audio.gd), and whoever counts pictures
	if _view:
		_flash(canvas, canvas.get_viewport().get_visible_rect())
		await _fetch()
		if _image and not _image.is_empty(): await _keep(meta)
	var explore: Node = _explore()
	if explore and (meta.file != "" or _view == null):
		explore.journal().postcards.append(meta)
		explore.commit()
		if _view: PRINT.hold_up(canvas, _image, words + "  ·  " + explore.clock_text(get_node("/root/Main").env.hour), 3.8)
	_image = null
	_small = null
	busy = false
