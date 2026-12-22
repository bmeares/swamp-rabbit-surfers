extends SceneTree
## Real city residents and the street crowd with their own skeletons,
## materials and idle pose. Use a scratch XDG_DATA_HOME and -- --out=...
var out: String
var camera: Camera3D
var town
var cast := {}
var everyone := false

func _initialize():
	run.call_deferred()

func frame(tag: String, at: Vector3, target: Vector3, fov: float):
	camera.position=at
	camera.look_at(target)
	camera.fov=fov
	for j in 2: await process_frame
	await RenderingServer.frame_post_draw
	assert(root.get_texture().get_image().save_png(out.path_join(tag+".png")) == OK)

func lineup(tag: String, ids: Array):
	var holder:=Node3D.new()
	root.add_child(holder)
	for i in ids.size():
		var npc:Dictionary=cast[ids[i]] if ids[i] is String else ids[i]
		var resident:Node3D=town.npc_body(npc)
		assert(resident != null and resident.has_meta("kit"),npc.id)
		var actor:=Node3D.new()
		actor.position=Vector3((float(ids.size()-1)*.5-i)*.966,0.,0.)
		if i%3 == 2:actor.rotation.y=.39
		if i%3 == 0:actor.rotation.y=-.29
		holder.add_child(actor)
		actor.add_child(resident)
		if resident.has_meta("lod1"):actor.add_child(resident.get_meta("lod1"))
		var ap:AnimationPlayer=resident.get_meta("anim")
		if ap and ap.has_animation("idle"):
			ap.play("idle")
			ap.seek(i*.215,true)
			ap.pause()
		for mi:MeshInstance3D in resident.find_children("*","MeshInstance3D",true,false):
			if mi.mesh: print("LOOK ",tag," ",npc.id," ",mi.name," ",mi.mesh.surface_get_array_index_len(0)/3," ",mi.mesh.resource_path)
	await frame(tag,Vector3(.01,1.23,-6.22),Vector3(0,1.,0.),28)
	if tag == "bike":
		await frame("handlebar",Vector3(3.8,1.59,-.85),Vector3(.23,1.08,-.17),38)
		await frame("basket",Vector3(2.3,1.23,-3.1),Vector3(.24,1.0,-.14),39)
	if tag == "music":
		await frame("guitar",Vector3(-.4,1.40,-2.7),Vector3(0,1.12,-.04),39)
	if tag in ["city","town","trail"]:
		await frame(tag+"45",Vector3(.01,1.23,-45),Vector3(0,1.,0.),4.23)
		await frame(tag+"back",Vector3(-.14,1.34,6.65),Vector3(0,1.,0.),28)
		await frame(tag+"close",Vector3(.31,1.62,-1.55),Vector3(.0,1.53,.0),32)
	holder.free()

func run():
	for arg in OS.get_cmdline_user_args():
		if arg=="--everyone":everyone=true
		if arg.begins_with("--out="):out=arg.trim_prefix("--out=")
	if out.is_empty() or DisplayServer.get_name()=="headless":
		quit(2)
		return
	DirAccess.make_dir_recursive_absolute(out)
	town=load("res://content/content.gd")
	root.size=Vector2i(1280,800)
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	var env=load("res://world/env.gd").new()
	root.add_child(env)
	root.get_node("Crowd").hide()
	env.apply("High")
	env.load_state({"season":"spring","hour":14.4,"frozen":true})
	camera=Camera3D.new()
	camera.far=52.
	root.add_child(camera)
	var floor_mesh:=MeshInstance3D.new()
	var plane:=PlaneMesh.new()
	plane.size=Vector2(270,270)
	floor_mesh.mesh=plane
	var paper:=StandardMaterial3D.new()
	paper.albedo_color=Color("d6b495")
	floor_mesh.material_override=paper
	root.add_child(floor_mesh)
	var rows:Array=JSON.parse_string(FileAccess.get_file_as_string("res://data/content/npcs.json")).npcs
	var kids: Array=[]
	for n in rows:
		cast[n.id]=n
		if n.age_band in ["child","teen","senior"] and kids.size()<5:kids.append(n.id)
	await lineup("city",["knox_white","mary_mcgowan","shannon_lavrine","calin_owens","cameron_campbell"])
	await lineup("people",["ty_houck","steve_eager","tima_belge","shanna_raines","main_st_mike"])
	await lineup("town",["rosa_alvarado","dale_whitlock","priya_natarajan","june_okafor","marcus_bell"])
	await lineup("park",["lena_sorensen","walt_pruitt","tasha_grier","hollis_kemp","nico_vance"])
	await lineup("family",kids)
	var trail: Array=[]
	for i in 5:
		trail.append({"id":"run_%d"%i,"sex":"female" if i%2 else "male","body_type":"average",
				"age_band":["child","adult","adult","adult","senior"][i],
				"outfit_style":["casual","runner","casual","sundress","gardener"][i],
				"hair":["curls","ponytail","crop","bob","bun"][i],
				"face":["freckles","oval","beard","glasses","round"][i]})
	await lineup("trail",trail)
	await lineup("bike",["mary_mcgowan"])
	await lineup("music",["steve_eager"])
	if everyone:
		for start in range(10,47,5):
			await lineup("lineup"+str(start),rows.slice(start,mini(start+5,47)))
		await lineup("trades",["carla_ayers","ivy_rivera","mateo_rivera","abby_lusk","sofia_marsh"])
	quit()
