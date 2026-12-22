# Deterministic native geometry review. Isolate XDG_DATA_HOME; use a real display.
extends SceneTree
var out := "res://../build/geometry-review/before"
var only := PackedStringArray()
func _initialize(): call_deferred("run")
func run():
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="): out=arg.trim_prefix("--out=")
		if arg.begins_with("--only="): only=arg.trim_prefix("--only=").split(",")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out))
	root.size=Vector2i(1280,800)
	var world: Node3D=load("res://world/world_builder.gd").new()
	world.force_quality="Low"
	root.add_child(world)
	print("REVIEW_WORLD_READY")
	var env:=WorldEnvironment.new()
	env.environment=Environment.new()
	env.environment.background_mode=Environment.BG_COLOR
	env.environment.background_color=Color("95bad2")
	env.environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color=Color.WHITE
	env.environment.ambient_light_energy=.7
	root.add_child(env)
	var sun:=DirectionalLight3D.new()
	sun.rotation_degrees=Vector3(-55,-35,0)
	sun.light_energy=1.2
	root.add_child(sun)
	var camera:=Camera3D.new()
	camera.far=2500
	camera.fov=65
	root.add_child(camera)
	camera.make_current()
	var views=[
		["chamber",Vector3(94,31,-354),Vector3(132,34,-339)],
		["chamber_roof",Vector3(94,70,-354),Vector3(132,54,-339)],
		["judson",Vector3(116,32,-354),Vector3(84,24,-356)],
		["court_square",Vector3(180,100,-320),Vector3(75,36,-365)],
		["hotel",Vector3(145,90,-350),Vector3(78,65,-395)],
		["poinsett_plaza",Vector3(142,90,-494),Vector3(90,60,-447)],
		["wells_fargo",Vector3(183,80,-454),Vector3(225,43,-501)],
		["one_city_curb",Vector3(245,23,-710),Vector3(225,22,-710)],
		["one_city_plaza",Vector3(175,45,-695),Vector3(155,22,-721)],
		["one_city_curb_context",Vector3(270,90,-710),Vector3(190,22,-719)],
		["scouts",Vector3(178,24,-594.5),Vector3(181.55,22,-605.37)],
	]

	for view in views:
		if not only.is_empty() and view[0] not in only: continue
		if view[0] == "chamber": print("CHAMBER_CATALOG_ADMITTED ",world.dt_list.any(func(b): return b.slug == "dt_p0132_m0339")," skip=",world.dt_skip.get("dt_p0132_m0339","none"))
		if view[0] == "one_city_curb":
			view[1].y=world.ground_y(Vector2(view[1].x,view[1].z),false,false)+1.7
			view[2].y=world.ground_y(Vector2(view[2].x,view[2].z),false,false)+1.5
		camera.position=view[1]
		camera.look_at(view[2])
		var at:=Vector2(view[2].x,view[2].z)
		world.terrain.cam.position=camera.position
		world.terrain.stream(at)
		world.stream([at],-1)
		for frame in 8:
			world.stream([at],30)
			await process_frame
		if view[0] == "chamber":
			for mesh in world.find_children("*","MeshInstance3D",true,false):
				if "chamber" in mesh.name or "dt_p0132_m0339" in mesh.name: print("CHAMBER_MESH ",mesh.get_path()," bounds=",mesh.global_transform*mesh.mesh.get_aabb()," visible=",mesh.is_visible_in_tree())
		if view[0] == "hotel":
			print("HERO_CATALOG ",world.dt_hero_skins.get("dt_p0088_m0416",[]))
			for label in world.find_children("*","Label3D",true,false):
				if "Poinsett" in label.name: print("HOTEL_LABEL ",label.get_path()," ",label.global_position)
			var region:=AABB(Vector3(35,30,-453),Vector3(100,50,100))
			for mesh: MeshInstance3D in world.find_children("*","MeshInstance3D",true,false):
				if mesh.mesh == null: continue
				var bounds: AABB=mesh.global_transform*mesh.mesh.get_aabb()
				if not bounds.intersects(region): continue
				var mat=mesh.material_override
				print("HOTEL_REGION_MESH ",mesh.get_path()," bounds=",bounds," shader=",mat.shader.resource_path if mat is ShaderMaterial else str(mat))
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(out.path_join(view[0]+".png"))
		print("GEOMETRY_VIEW ",view[0])
		if view[0] == "judson" and "--probe-court" in OS.get_cmdline_user_args():
			world.set_process(false)
			world.set_physics_process(false)
			var mats=[]
			var region:=Rect2(103,-362,20,30)
			for mesh in world.find_children("*","MeshInstance3D",true,false):
				var mat=mesh.material_override
				if not mat is ShaderMaterial or mat.shader.resource_path != "res://world/road.gdshader": continue
				if mat not in mats: mats.append(mat)
				var bounds: AABB=mesh.global_transform*mesh.mesh.get_aabb()
				if not Rect2(Vector2(bounds.position.x,bounds.position.z),Vector2(bounds.size.x,bounds.size.z)).intersects(region): continue
				for surface in mesh.mesh.get_surface_count():
					var arr=mesh.mesh.surface_get_arrays(surface)
					var vertices: PackedVector3Array=arr[Mesh.ARRAY_VERTEX]
					var colors: PackedColorArray=arr[Mesh.ARRAY_COLOR]
					var indices: PackedInt32Array=arr[Mesh.ARRAY_INDEX] if arr[Mesh.ARRAY_INDEX] != null else PackedInt32Array(range(vertices.size()))
					var counts={}
					for j in range(0,indices.size(),3):
						var center=mesh.global_transform*((vertices[indices[j]]+vertices[indices[j+1]]+vertices[indices[j+2]])/3.0)
						if not region.has_point(Vector2(center.x,center.z)): continue
						var code=roundi(colors[indices[j]].r*255.0)
						counts[code]=counts.get(code,0)+1
					print("COURT_PARKING_MODES ",mesh.get_path()," ",counts)
			var debug_shader:=Shader.new()
			debug_shader.code=FileAccess.get_file_as_string("res://world/road.gdshader").replace("shader_type spatial;","shader_type spatial;\nuniform int diagnostic_hide_mode=-1;").replace("int mode = int(look.r);","int mode = int(look.r);\nif(mode == diagnostic_hide_mode){discard;}")
			for mat in mats: mat.shader=debug_shader
			for hide in [6,3,5]:
				for mat in mats: mat.set_shader_parameter("diagnostic_hide_mode",hide)
				for frame in 3: await process_frame
				await RenderingServer.frame_post_draw
				root.get_texture().get_image().save_png(out.path_join("judson_hide_mode_"+str(hide)+".png"))
				print("COURT_PROBE_HIDE_MODE ",hide)

		if view[0] == "hotel" and "--toggle-hotel" in OS.get_cmdline_user_args():
			var meshes=world.find_children("*","MeshInstance3D",true,false)
			for scenario in ["no_procedural","no_far_field","only_hotel"]:
				var changed=[]
				for mesh in meshes:
					var path=String(mesh.get_path())
					var hide=(scenario == "no_procedural" and ("/tile_" in path and "/buildings_" in path or "/buildings_far_" in path)) or (scenario == "no_far_field" and "/far_field/" in path) or (scenario == "only_hotel" and not ("dt_p0088_m0416" in path or "hero_facade_westin_poinsett" in path))
					if is_instance_valid(mesh) and hide and mesh.visible:
						mesh.visible=false
						changed.append(mesh)
				for frame in 3: await process_frame
				await RenderingServer.frame_post_draw
				root.get_texture().get_image().save_png(out.path_join("hotel_"+scenario+".png"))
				for mesh in changed:
					if is_instance_valid(mesh): mesh.visible=true
				print("HOTEL_TOGGLE ",scenario)
			var specs=world._bspecs.get(Vector2i(0,-2),{})
			if specs is Dictionary:
				for i in specs.h.size():
					if specs.h[i] < 35: continue
					var fp: PackedVector2Array=specs.pts.slice(specs.off[i],specs.off[i+1])
					print("TALL_OSM_BOX h=",specs.h[i]," fp=",fp)

	quit()
