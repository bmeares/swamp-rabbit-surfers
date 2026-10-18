extends RefCounted
# First Story ride: draw the streets ahead while the loading art still covers
# the viewport. Camera and detail focus move; the rider and mission state stay put.
static func _detail_ready(world: Node, point: Vector2, radius: float) -> bool:
	for key: Vector2i in world.dt_tiles:
		if world._tile_dist(key,[point])>=64.0: continue
		var near: Array=world.dt_shown.get(key,[])
		if near.is_empty() or near[0]!="near": return false
		var detail: Node3D=world.dt_detail_shown.get(key)
		if radius<=0.0:
			if is_instance_valid(detail): return false
		elif not is_instance_valid(detail) or not detail.visible:
			return false
	return true

static func run(tree: SceneTree, main: Node, world: Node, camera: Camera3D):
	var save = main.get("save")
	if not save is Dictionary or not save.get("new_slot",false) or save.get("free_play",false): return
	var start := camera.global_transform
	var center: Vector2=world.detail_bubble_center
	var radius: float=world.detail_bubble_radius
	var processing: bool=main.is_processing()
	# Main normally follows the rider with the fine-detail bubble. Hold that
	# writer while the camera prepares both coarse and fine street views.
	main.set_process(false)
	for point: Vector2 in [Vector2(133,-600),Vector2(151,-563),Vector2(111,-361),Vector2(36,-210),Vector2(-40,49)]:
		var ground: Vector3=main.ground(point)
		camera.global_position=ground+Vector3.UP*3.0
		await tree.process_frame
		while world.ring_progress(point,64.0,true)<1.0:
			await tree.process_frame
		# At riding speed Main changes the detail radius from 150 to 80 m.
		# The previous flythrough only warmed the remote camera's coarse view;
		# fine city meshes were still centered on the stationary rider.
		for detail_radius in [0.0,80.0,150.0]:
			world.set_detail_bubble(point,detail_radius)
			while not _detail_ready(world,point,detail_radius):
				await tree.process_frame
			for heading in 8:
				camera.global_basis=Basis(Vector3.UP,heading*TAU/8.0)*Basis(Vector3.RIGHT,-.21)
				await tree.process_frame
				await tree.process_frame
				await RenderingServer.frame_post_draw
		print("WARMUP street ",point)
	camera.global_transform=start
	world.set_detail_bubble(center,radius)
	main.set_process(processing)
	await tree.process_frame
