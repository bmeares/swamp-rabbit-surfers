extends SceneTree
## Validate the street festival, NOMA stage and Drive cast, or capture a
## low-angle lineup with -- --out=/path/to/directory.
const DIR="res://events/live/"
var camera:Camera3D
var out:=""
var group:Node3D
var checked:=0
var bad:=0

func _initialize(): run.call_deferred()
func check(test:bool,what:String):
	checked+=1
	if not test:
		print("CAST FAIL ",what)
		bad+=1

func run():
	for s in OS.get_cmdline_user_args():
		if s.begins_with("--out="): out=s.trim_prefix("--out=")
	for prefix in ["visitor","crowd_seat","person","kid","seated","drive","singer"]:
		var count:int={"person":6,"kid":2,"seated":6,"drive":10,"singer":3}.get(prefix,1)
		for k in count:
			var key:String=prefix+("_"+str(k) if count>1 else "")
			var mesh:ArrayMesh=load(DIR+key+".res")
			check(mesh!=null and mesh.get_surface_count()==1,key+" surface")
			if not mesh: continue
			var bb:=mesh.get_aabb()
			var seat:bool=prefix in ["seated","crowd_seat"]
			var bottom:= -.341 if seat else .0
			check(absf(bb.position.y-bottom)<.018,key+" footing "+str(bb.position.y))
			var height:=1.32 if prefix=="kid" or seat else 1.91
			check(absf(bb.end.y-height)<.29,key+" silhouette "+str(bb))
			var tris:=mesh.surface_get_array_index_len(0)/3
			check(tris>120 and tris<(940 if count==1 else 11500),key+" triangles "+str(tris))
			var arrays:=mesh.surface_get_arrays(0)
			check(arrays[Mesh.ARRAY_TEX_UV2].size()==arrays[Mesh.ARRAY_VERTEX].size(),key+" colour")
			if seat: check(bb.position.z< -.52 and bb.end.z<.425,key+" knees")
	print("CAST ",checked-bad,"/",checked," failures=",bad)
	if out!="": await studio()
	quit(0 if bad==0 else 1)

func studio():
	DirAccess.make_dir_recursive_absolute(out)
	camera=Camera3D.new()
	root.add_child(camera)
	camera.current=true
	var world:=Environment.new()
	world.background_mode=Environment.BG_COLOR
	world.background_color=Color("b6d6c9")
	world.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	world.ambient_light_color=Color("ffeddd")
	world.ambient_light_energy=.739
	root.world_3d.environment=world
	var sun:=DirectionalLight3D.new()
	root.add_child(sun)
	sun.light_energy=1.53
	sun.light_color=Color("fff1da")
	sun.rotation_degrees=Vector3(-46.,147.,0.)
	sun.shadow_enabled=true
	sun.directional_shadow_max_distance=20.
	var floor_mesh:=MeshInstance3D.new()
	floor_mesh.mesh=PlaneMesh.new()
	floor_mesh.mesh.size=Vector2(80,80)
	var mat:=StandardMaterial3D.new()
	mat.albedo_color=Color("87a765")
	floor_mesh.material_override=mat
	root.add_child(floor_mesh)
	group=Node3D.new()
	root.add_child(group)
	for row in [["drive",5],["drive",5,5],["person",6],["kid",2],["seated",6],["singer",3]]:
		for child in group.get_children(): child.free()
		for k in row[1]:
			var mi:=MeshInstance3D.new()
			mi.mesh=load(DIR+row[0]+"_"+str(k+(row[2] if row.size()>2 else 0))+".res")
			mi.position.x=((row[1]-1)*.5-k)*1.08
			if row[0]=="seated":mi.position.y=.369
			group.add_child(mi)
		var name:String=row[0]+("2" if row.size()>2 else "")
		var dist:=maxf(3.1,row[1]*1.037)
		await shot(name,Vector3(.01,1.335,-dist),Vector3(0,1,0),41)
		await shot(name+"_side",Vector3(dist*.548,1.381,-dist*.883),Vector3(0,1,0),45)
		if name=="drive":
			await shot("pitcher",Vector3(2.526,1.35,-1.824),Vector3(2.16,1.379,0),39)
			await shot("backs",Vector3(-.17,1.224,dist),Vector3(0,1,0),41)
		if name=="person":await shot("eyelevel",Vector3(-.774,1.671,-1.43),Vector3(-.231,1.421,0.),41)

func shot(tag:String,eye:Vector3,aim:Vector3,angle:float):
	camera.global_position=eye
	camera.look_at(aim)
	camera.fov=angle
	for i in 4:await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out.path_join(tag+".png"))
