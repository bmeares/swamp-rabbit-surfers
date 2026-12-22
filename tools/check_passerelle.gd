extends SceneTree
## godot --headless --path game -s ../tools/check_passerelle.gd
## With a display, add -- --out=/path for rider, night and menu views.
const SITE = preload("res://world/passerelle.gd")
class District:
	extends Node3D
	var collision_count := 0

var errors := 0
var env
var lens: Camera3D
var out := ""

func _initialize():
	run.call_deferred()

func check(ok: bool, what: String):
	if not ok:
		push_error("PASSERELLE "+what)
		errors += 1

func inspect(view: MeshInstance3D, far: bool):
	var mesh := view.mesh as ArrayMesh
	check(mesh!=null and mesh.get_surface_count()==1,str(view.name)+" surface")
	if not mesh: return
	var mat := mesh.surface_get_material(0) as ShaderMaterial
	check(mat and mat.shader and mat.shader.resource_path==SITE.MESH+".gdshader" and not mat.next_pass,"opaque material")
	var atlas := mat.get_shader_parameter("signs") as Texture2D
	check(atlas and atlas.get_width()==(256 if far else 1024),"menu artwork")
	var arrays := mesh.surface_get_arrays(0)
	var pos: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var ix: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var count := ix.size()/3
	check(count>0 and count<(3400 if far else 46000) and pos.size()<65536,"mesh budget")
	var bad := 0
	var signs := 0
	for i in range(0,ix.size(),3):
		var a := pos[ix[i]]
		var area := (pos[ix[i+1]]-a).cross(pos[ix[i+2]]-a)
		if not area.is_finite() or area.length_squared()<1.e-15: bad+=1
		if uv[ix[i]].y==6.: signs+=1
	check(bad==0,"invalid triangles "+str(bad))
	check(signs>20,"missing signs")
	print("PASSERELLE ",view.name," triangles ",count," vertices ",pos.size())

func ray(a: Vector3,b: Vector3) -> Dictionary:
	var probe := PhysicsRayQueryParameters3D.create(a+SITE.BASE,b+SITE.BASE)
	return root.world_3d.direct_space_state.intersect_ray(probe)

func access():
	for z in [4.36,5.1,5.86,6.43]:
		check(ray(Vector3(-9.98,.48,z),Vector3(-3.72,.48,z)).is_empty(),"west approach "+str(z))
	for x in [-4.7,-4.,-3.3]:
		check(ray(Vector3(x,1.19,7.14),Vector3(x,1.19,.16)).is_empty(),"door approach")
		var wall := ray(Vector3(x,1.19,.31),Vector3(x,1.19,-.22))
		check(not wall.is_empty() and absf(wall.position.z-SITE.BASE.z)<.01,"door collision")
	for point: Vector3 in [SITE.DOOR-SITE.BASE,Vector3(-9.34,0.,5.33),Vector3(8.,0.,-.54),Vector3(1.76,0.,4.04)]:
		var floor_hit := ray(point+Vector3.UP*.26,point-Vector3.UP*.21)
		check(not floor_hit.is_empty() and absf(floor_hit.position.y-SITE.FLOOR)<.006,"floor "+str(point))
	check(SITE.clear(Vector2(-54.18,49.18)) and not SITE.clear(Vector2(-71.24,74.44)),"site bounds")
	check(SITE.SEATS.size()==18,"seat count")
	for i in SITE.TABLES.size():
		var mid: Vector3 = SITE.TABLES[i]
		for j in 2:
			var seat: Array = SITE.SEATS[i*2+j]
			var dir := Vector3.FORWARD.rotated(Vector3.UP,seat[1])
			check((seat[0]+dir*.856).distance_to(SITE.BASE+mid+Vector3.UP*.523)<.001,"seat orientation")
			var hip: Vector3 = seat[0]-SITE.BASE
			check(not ray(hip+Vector3.UP*.36,hip-Vector3.UP*.16).is_empty(),"chair "+str(hip))

func photo(label: String, eye: Vector3, aim: Vector3, hour: float, fov: float):
	env.set_hour(hour)
	lens.fov = fov
	lens.look_at_from_position(SITE.BASE+eye,SITE.BASE+aim)
	lens.reset_physics_interpolation()
	for i in 3: await process_frame
	await RenderingServer.frame_post_draw
	var shot := root.get_texture().get_image()
	check(shot.save_png(out.path_join(label+".png"))==OK,label)
	print("PASSERELLE photo ",label)

func run():
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="): out=arg.trim_prefix("--out=")
	var district := District.new()
	root.add_child(district)
	SITE.install(district)
	await physics_frame
	await physics_frame
	check(district.collision_count==1,"collision registration")
	var model := district.get_node("PasserelleBistro")
	var front: MeshInstance3D = model.get_node("Bistro")
	var distant: MeshInstance3D = model.get_node("BistroFar")
	inspect(front,false)
	inspect(distant,true)
	check(front.visibility_range_end==distant.visibility_range_begin,"LOD handoff")
	check(front.mesh.get_aabb().get_center().distance_to(distant.mesh.get_aabb().get_center())<.12,"LOD centres")
	access()
	if not out.is_empty() and DisplayServer.get_name()!="headless":
		DirAccess.make_dir_recursive_absolute(out)
		root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
		root.size = Vector2i(1080,675)
		if root.has_node("Events"): root.get_node("Events").set_process(false)
		env = load("res://world/env.gd").new()
		root.add_child(env)
		env.apply("High")
		env.load_state({"hour":15.3,"season":"spring","frozen":true})
		lens = Camera3D.new()
		root.add_child(lens)
		lens.near = .04
		lens.far = 420.
		var grass := MeshInstance3D.new()
		var plane := PlaneMesh.new()
		plane.size = Vector2(240.,240.)
		grass.mesh = plane
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color("99a567")
		grass.material_override = mat
		grass.position = SITE.BASE-Vector3.UP*.123
		root.add_child(grass)
		await photo("rider",Vector3(-7.6,2.05,16.33),Vector3(-.7,2.67,.25),14.3,54.)
		await photo("night",Vector3(-8.9,1.846,14.29),Vector3(-1.48,2.42,.55),21.17,56.)
		await photo("menu",Vector3(-4.36,1.748,3.17),Vector3(-5.014,1.446,0.),14.3,56.)
		await photo("patio",Vector3(-3.62,1.822,4.368),Vector3(3.48,1.491,2.98),16.8,61.)
		await photo("above",Vector3(-20.,17.,23.),Vector3(0.,2.,-3.),13.17,51.)
		grass.queue_free()
		lens.queue_free()
		env.queue_free()
	district.queue_free()
	await process_frame
	await process_frame
	print("PASSERELLE errors=",errors)
	quit(int(errors>0))
