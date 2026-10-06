extends SceneTree
var failures:=0
func check(ok:bool,label:String):
	print("WILDLIFE ","PASS " if ok else "FAIL ",label)
	if not ok:failures+=1
func _initialize():call_deferred("run")
func run():
	load("res://world/env.gd").save_quality("Basic")
	var host=load("res://main.tscn").instantiate();root.add_child(host);await process_frame
	host._offline();await process_frame;host.menus.hide_title();root.disable_3d=false
	var id:="q_world_reedy_field_notes"
	host.save.free_play=false;host.save.quests={id:{"step":1,"n":0}};host.save.tracked_world_mission=id
	host.content.set_physics_process(false)
	var world=host.world_missions
	world.set_process(false)
	var at:Vector3=host.content.place("story:world_cleveland_meadow")
	await host.teleport(at)
	var p=host.me();p.set_physics_process(false)
	world._sync_photo_subject()
	check(world.photo_subjects().size()==1,"directed bird available")
	var photo=root.get_node("Interact").explore.photo
	photo.ex.bind()
	host.save.quests["q_world_unity_wetlands"]={"step":0,"n":0}
	host.save.tracked_world_mission="q_world_unity_wetlands"
	check(world.photo_target().is_empty() and not photo._photo_objective().contains("Ready"),"untracked wildlife cannot promise a ready capture")
	host.save.quests.erase("q_world_unity_wetlands");host.save.tracked_world_mission=id
	world._sync_photo_subject()
	check(photo.enter(),"camera opens for bird assignment")
	photo.set_process(false)
	var bird:Node3D=world.photo_subjects()[0][1]
	var aim:Vector3=bird.global_position+Vector3.UP*.25
	photo.cam.global_position=aim+Vector3(0,1.2,5)
	photo.cam.look_at(aim+Vector3(0,5,15))
	check("cardinal" not in photo.framed_subjects(true),"bird behind camera rejected")
	var no_subject:Dictionary=await photo.save_postcard()
	check(host.save.quests[id].step==1,"saved landscape does not complete bird task")
	photo.cam.look_at(aim)
	print("PHOTO_DIAGNOSTIC player=",p.global_position," bird=",bird.global_position," camera=",photo.cam.global_position," current=",root.get_camera_3d()," worldvisible=",host.get_node("World").visible," cull=",photo.cam.cull_mask)
	check("cardinal" in photo.framed_subjects(true),"visible framed bird recognized")
	photo._refresh_chrome()
	if DisplayServer.get_name()!="headless":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://../build/b27-qa/wildlife-photo-before.png")
		photo.grade_rect.hide()
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://../build/b27-qa/wildlife-photo-no-grade.png")
		photo.grade_rect.show()
	var captured:Dictionary=await photo.save_postcard()
	check(host.save.quests[id].step==2,"actual saved bird photo advances exactly once")
	check(captured.get("subjects",[]).has("cardinal"),"saved postcard records framed species")
	check(captured.get("photo_target",{}).get("step",-1)==1,"capture tags original quest step")
	if DisplayServer.get_name()!="headless":check(FileAccess.file_exists(captured.get("file","")),"postcard image written")
	host.content.photo_captured(captured)
	check(host.save.quests[id].step==2,"replayed capture cannot complete next step")
	photo.exit(true);photo.set_process(true)
	check(p.visible,"bird photo leaves player visible")
	await host.teleport(host.content.place("story:world_cleveland_shade"))
	world._sync_photo_subject()
	check(photo.enter(),"camera opens for rabbit assignment")
	photo.set_process(false)
	var rabbit:Node3D=world.photo_subjects()[0][1]
	aim=rabbit.global_position+Vector3.UP*.25
	photo.cam.global_position=aim+Vector3(0,1.3,5)
	photo.cam.global_position.y=maxf(photo.cam.global_position.y,host.ground(Vector2(photo.cam.global_position.x,photo.cam.global_position.z)).y+1.5)
	photo.cam.look_at(aim)
	print("RABBIT_DIAGNOSTIC species=",world.photo_subjects()[0][0]," p=",p.position," rabbit=",rabbit.global_position," camera=",photo.cam.global_position," projected=",photo.cam.unproject_position(aim)," visible=",rabbit.is_visible_in_tree()," ray=",photo.cam.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(photo.cam.global_position,aim,1,[p.get_rid()])))
	photo._refresh_chrome()
	check("swamp_rabbit" in photo.framed_subjects(true),"directed rabbit visible and framed")
	if DisplayServer.get_name()!="headless":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://../build/b27-qa/rabbit-photo-framed.png")
	var rabbit_photo:Dictionary=await photo.save_postcard()
	check(host.save.quests[id].step==3 and rabbit_photo.get("subjects",[]).has("swamp_rabbit"),"actual saved rabbit photo advances to landmark task")
	photo.exit(true);photo.set_process(true)
	print("WILDLIFE COMPLETE failures=",failures)
	host.queue_free();await process_frame;quit(1 if failures else 0)
