extends SceneTree
## godot --headless --path game -s ../tools/check_falls_cottage.gd
## With a display add -- --out=/path for matched day and night views.
const SITE = preload("res://world/falls_cottage.gd")
class District:
	extends Node3D
	var seats := []
	var collision_count := 0
class Land:
	extends Node
	var img: Image
	var origin := Vector2(-9052.,-14932.)
	var px := 4.

var errors:=0
var count:=0
var camera:Camera3D
var env
var output:=""

func _initialize():
	test.call_deferred()

func check(ok: bool,label: String):
	count+=1
	if not ok:
		push_error(label)
		errors+=1

func inspect(view: MeshInstance3D,limit: int):
	var mesh:=view.mesh as ArrayMesh
	check(mesh and mesh.get_surface_count()==1,"one indexed surface")
	if not mesh: return
	var m:=mesh.surface_get_material(0) as ShaderMaterial
	check(m and m.shader and m.next_pass==null,"one material")
	var data:=mesh.surface_get_arrays(0)
	var v: PackedVector3Array=data[Mesh.ARRAY_VERTEX]
	var n: PackedVector3Array=data[Mesh.ARRAY_NORMAL]
	var ix: PackedInt32Array=data[Mesh.ARRAY_INDEX]
	check(ix.size()>0 and ix.size()/3<limit and v.size()<65536,"geometry budget")
	var bad:=0
	for i in range(0,ix.size(),3):
		var a:=ix[i]
		var b:=ix[i+1]
		var c:=ix[i+2]
		var normal:=(v[c]-v[a]).cross(v[b]-v[a])
		if not normal.is_finite() or normal.dot(n[a]+n[b]+n[c])<=0.:
			if bad<3: print("Invalid winding ",v[a]," ",v[b]," ",v[c])
			bad+=1
	check(bad==0,"invalid triangles %d"%bad)
	print(view.name," ",ix.size()/3," triangles, ",v.size()," vertices")

func cast(a: Vector3,b: Vector3) -> Dictionary:
	return root.world_3d.direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(SITE.FRAME*a,SITE.FRAME*b))

func test():
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="): output=arg.trim_prefix("--out=")
	var district:=District.new()
	root.add_child(district)
	SITE.install(district)
	SITE.seating(district)
	check(district.collision_count==1 and district.seats.size()==10,"installation")
	var model:=district.get_node("FallsCottage")
	inspect(model.get_node("Cottage"),48000)
	inspect(model.get_node("Cottage_far"),3000)
	for p in [Vector2(-119.5,91.5),Vector2(-111.5,101.5),SITE.CENTER]:
		check(SITE.clear(p),"tree clearance")
	check(not SITE.clear(Vector2(-103.1,99.3)),"GIS junction")
	await physics_frame
	await physics_frame
	for pair in [
		[Vector3(0,9.41,-8.15),Vector3(0,9.41,-3.32)],
		[Vector3(-6.772,9.41,-2.83),Vector3(-6.772,12.68,3.52)],
		[Vector3(6.85,9.41,-2.83),Vector3(6.85,8.24,6.04)],
		[Vector3(5.39,8.24,8.07),Vector3(8.55,7.94,8.07)]]:
		for k in 21:
			var p: Vector3=pair[0].lerp(pair[1],k/20.)
			var hit:=cast(p+Vector3.UP*.4,p-Vector3.UP*.4)
			check(not hit.is_empty() and absf(hit.position.y-p.y)<.115,"access "+str(p))
	for row in district.seats:
		var hip:Vector3=SITE.FRAME.affine_inverse()*row[0]
		var hit:=cast(hip+Vector3.UP*.3,hip-Vector3.UP)
		check(not hit.is_empty() and absf(hip.y-hit.position.y-.55)<.03,"chair floor")
		var f:=-Vector3.BACK.rotated(Vector3.UP,row[1]-SITE.YAW)
		check(not cast(hip,f*.81+hip).is_empty(),"chair faces table")
	check(not cast(Vector3(0,10.4,-4.),Vector3(0,10.4,-2.)).is_empty(),"front door")
	if not output.is_empty() and DisplayServer.get_name()!="headless":
		await pictures()
		env.queue_free()
		camera.queue_free()
		await process_frame
	district.queue_free()
	await process_frame
	print("COTTAGE ",count," checks, ",errors," failures")
	quit(int(errors>0))

func shot(tag: String,a: Vector3,b: Vector3,fov: float,hour: float):
	env.set_hour(hour)
	camera.look_at_from_position(SITE.FRAME*a,SITE.FRAME*b)
	camera.fov=fov
	camera.reset_physics_interpolation()
	for i in 3:await process_frame
	await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png(output.path_join(tag+".png"))==OK,"save "+tag)

func pictures():
	DirAccess.make_dir_recursive_absolute(output)
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	root.size=Vector2i(1080,675)
	if root.has_node("Events"): root.get_node("Events").set_process(false)
	env=load("res://world/env.gd").new()
	root.add_child(env)
	env.apply("High")
	env.load_state({"hour":14.4,"season":"spring","frozen":true})
	camera=Camera3D.new()
	root.add_child(camera)
	camera.make_current()
	var land:=Land.new()
	var meta:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://data/heightmap_4m.json"))
	var h:=FileAccess.get_file_as_bytes("res://data/heightmap_4m.bin").decompress(int(meta.bytes),FileAccess.COMPRESSION_DEFLATE)
	land.img=Image.create_from_data(meta.cols,meta.rows,false,Image.FORMAT_RH,h)
	SITE.grade(land)
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for x in range(-160,-60,4):
		for z in range(52,148,4):
			for d in [Vector2.ZERO,Vector2(4,0),Vector2(4,4),Vector2.ZERO,Vector2(4,4),Vector2(0,4)]:
				var p:Vector2=Vector2(x,z)+d
				var t:=Vector2i((p-land.origin)/land.px)
				st.add_vertex(Vector3(p.x,land.img.get_pixelv(t).r,p.y))
	st.generate_normals()
	var lawn:=MeshInstance3D.new()
	lawn.mesh=st.commit()
	var mat:=StandardMaterial3D.new()
	mat.albedo_color=Color("8daa57")
	lawn.material_override=mat
	root.add_child(lawn)
	land.free()
	for night in [false,true]:
		var id:="-night" if night else "-day"
		await shot("street"+id,Vector3(-3.5,11.64,-15.5),Vector3(0.,12.26,-2.55),45.,21.52 if night else 14.35)
		await shot("path"+id,Vector3(14.,8.24,9.16),Vector3(.6,11.35,1.2),48.,21.52 if night else 11.75)
		await shot("park"+id,Vector3(5.25,7.16,21.4),Vector3(.4,11.41,4.32),39.,21.52 if night else 12.75)
		await shot("table"+id,Vector3(6.,9.8,9.34),Vector3(.85,9.83,7.26),55.,21.52 if night else 12.75)
