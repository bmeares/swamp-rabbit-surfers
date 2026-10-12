extends SceneTree
func _initialize(): call_deferred("run")
func run():
	for child in root.get_children(): child.set_process(false); child.set_physics_process(false)
	root.mode=Window.MODE_WINDOWED; root.size=Vector2i(1280,800)
	var force:=""
	var out:="/tmp/srs-text-focus"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="): out=arg.trim_prefix("--out=")
		if arg.begins_with("--force="): force=arg.trim_prefix("--force=")
	DirAccess.make_dir_recursive_absolute(out)
	var holder:=Node3D.new(); root.add_child(holder)
	var env:=WorldEnvironment.new(); env.environment=Environment.new(); env.environment.background_mode=Environment.BG_COLOR
	env.environment.background_color=Color("a9c9df"); env.environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color=Color.WHITE; env.environment.ambient_light_energy=0.65; holder.add_child(env)
	var sun:=DirectionalLight3D.new(); sun.light_energy=1.5; sun.rotation_degrees=Vector3(-40,-25,0); holder.add_child(sun)
	var cam:=Camera3D.new(); cam.fov=40; cam.far=2000; holder.add_child(cam); cam.make_current()
	var w=load("res://world/world_builder.gd").new(); w._dt_load()
	var b={}; var key:=Vector2i.ZERO
	for k in w.dt_tiles:
		for row in w.dt_tiles[k].b:
			if row.slug=="dt_p0088_m0416": b=row; key=k
	w.dt_tiles[key].b=[b]
	for mode in ["before_blur","after_focus"]:
		var detailed: bool=false
		var settings: Node=load("res://world/env.gd").new()
		env.camera_attributes=settings.world_env.camera_attributes.duplicate()
		settings.free()
		if mode=="before_blur":
			env.camera_attributes.dof_blur_far_enabled=true
			env.camera_attributes.dof_blur_amount=.04
		w.detail_bubble_active=detailed
		var building:=Node3D.new(); holder.add_child(building)
		if mode=="far": w._dt_far_add(key,building,0)
		else: w._dt_add(key,building,0)
		if detailed:
			for mesh in building.find_children("*","MeshInstance3D",true,false):
				if mesh.name.ends_with("_lod1"): mesh.visibility_range_begin=w.DT_NEAR
			w._dt_detail(key,building)
		if force!="":
			for mesh in building.find_children("*","MeshInstance3D",true,false):
				if str(mesh.name).begins_with("buildings_dt_"):
					mesh.visible=str(mesh.name).ends_with("_lod1") if force=="lod1" else not str(mesh.name).ends_with("_lod1")
					mesh.visibility_range_begin=0; mesh.visibility_range_end=0
		var sign: Node3D=building.find_child("Poinsett_Hotel_rooftop_neon",true,false)
		if sign==null: push_error("Actual Poinsett rooftop label missing"); quit(1); return
		for distance in [80,40]:
			root.mode=Window.MODE_WINDOWED; root.size=Vector2i(1280,800)
			cam.position=sign.global_position+Vector3(-distance,-2,0)
			cam.look_at(sign.global_position)
			var snapshot: Image
			var stable_frames:=0
			# macOS can report the new viewport size before the swapchain texture
			# finishes resizing. Capture only after five correctly sized frames.
			for i in 120:
				await process_frame
				await RenderingServer.frame_post_draw
				snapshot=root.get_texture().get_image()
				stable_frames=stable_frames+1 if snapshot.get_size()==Vector2i(1280,800) else 0
				if stable_frames>=5: break
				if stable_frames==0: root.size=Vector2i(1280,800)
			if stable_frames<5: push_error("Poinsett capture viewport did not settle"); quit(1); return
			var file: String=out+"/"+mode+"_%03d.png"%distance
			snapshot.save_png(file)
			print("TEXT_FOCUS_CAPTURE ",file," camera=",cam.position," viewport=",root.size)
		building.free()
	w.free(); holder.free(); quit()
