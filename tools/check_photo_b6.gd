extends SceneTree
## Check the real Free Play rider, including restored layer masks on a direct exit.
var errors := 0

func _initialize():
	run.call_deferred()

func check(value: bool, message: String):
	if not value:
		print("PHOTO_B6 FAIL ",message)
		errors += 1

func run():
	load("res://world/env.gd").save_quality("Basic")
	var main = load("res://main.tscn").instantiate()
	main.SAVE = "user://visibility-check.json"
	root.add_child(main)
	current_scene = main
	await process_frame
	main.save.free_play = true
	main.save.new_slot = true
	await main.begin(false)
	for i in 12: await process_frame
	var p: Node3D = main.me()
	var photo = root.get_node("Interact").explore.photo
	var original := {}
	for mesh in p.find_children("*","GeometryInstance3D",true,false):
		original[mesh] = mesh.layers
	check(not original.is_empty(),"player has a rendered model")
	if photo.enter():
		photo._set_hide_player(true)
		check(p.visible,"hiding never disables the gameplay rider")
		for mesh in original:
			check((mesh.layers & photo.cam.cull_mask) == 0,"hidden from the postcard camera")
		photo._set_hide_player(false)
		for mesh in original:
			check(mesh.layers == original[mesh],"showing restores the mesh")
		photo._set_hide_player(true)
		photo.exit(true)
		for mesh in original:
			check(mesh.layers == original[mesh],"exiting restores the mesh")
	else:
		check(false,"camera opened")
	main.queue_free()
	for i in 6: await process_frame
	print("PHOTO_B6 ",original.size()," meshes, ",errors," errors")
	quit(1 if errors else 0)
