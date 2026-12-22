extends SceneTree
## godot --headless --path game -s ../tools/check_huguenot.gd
## With a display and -- --out=/path, also photograph the mill at grade.
const MILL = preload("res://world/huguenot.gd")

class Site:
	extends Node3D
	var collision_count := 0

var failures := 0
var tests := 0
var output := ""
var camera: Camera3D
var env
var shape: ConcavePolygonShape3D

func _initialize():
	run.call_deferred()

func check(ok: bool,label: String):
	tests += 1
	if not ok:
		push_error("HUGUENOT "+label)
		failures += 1

func inspect(view: MeshInstance3D,limit: int):
	var mesh := view.mesh as ArrayMesh
	check(mesh!=null and mesh.get_surface_count()==1,str(view.name)+" one surface")
	if not mesh: return
	var mat := mesh.surface_get_material(0) as ShaderMaterial
	check(mat and mat.shader and not mat.next_pass,str(view.name)+" material")
	if view.name=="Mill":
		var atlas: Texture2D = mat.get_shader_parameter("signs")
		check(atlas and atlas.get_size()==Vector2(1024,1024),"plaque artwork")
	var arrays := mesh.surface_get_arrays(0)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var corners: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var faces := corners.size()/3
	check(faces>0 and faces<limit,str(view.name)+" triangle budget")
	check(points.size()<65536,str(view.name)+" 16-bit indices")
	var flat := 0
	var inward := 0
	var glass := 0
	var artwork := 0
	for i in range(0,corners.size(),3):
		var a := corners[i]
		var b := corners[i+1]
		var c := corners[i+2]
		var n := (points[c]-points[a]).cross(points[b]-points[a])
		if not n.is_finite() or n.length_squared()<1.e-14: flat += 1
		if n.dot(normals[a]+normals[b]+normals[c])<=0.:
			inward += 1
			if inward<3: print("HUGUENOT winding ",points[a]," ",points[b]," ",points[c])
		if uv[a].y==9.: glass += 1
		if uv[a].y==6.: artwork += 1
	check(flat==0 and inward==0,"%s %d degenerates, %d inward" % [view.name,flat,inward])
	if view.name!="Mill_walk":
		check(glass>130 and (artwork>=10 if view.name=="Mill" else artwork==0),"sashes and inscriptions")
		check(mesh.get_aabb().end.y>=28.29 and mesh.get_aabb().end.y<=29.,"cupola elevation")
	print("HUGUENOT ",view.name," ",faces," triangles, ",points.size()," vertices")

func cast(a: Vector3,b: Vector3) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(MILL.FRAME*a,MILL.FRAME*b)
	return root.world_3d.direct_space_state.intersect_ray(query)

func entrance(door: Vector3,out: Vector3):
	var nearest := cast(door+out*2.2,door-out*.31)
	check(not nearest.is_empty() and nearest.position.distance_to(MILL.FRAME*door)<.01,
		"entrance at "+str(door))
	for distance: float in [.33,.62,1.13,1.51,2.03]:
		var point := door+out*distance
		var floor_hit := cast(point+Vector3.UP*4.,point-Vector3.UP*3.)
		check(not floor_hit.is_empty() and absf(door.y-1.2-floor_hit.position.y)<.55,
			"approach at "+str(point))

func site_checks(model: Node3D):
	var walk: MeshInstance3D = model.get_node("Mill_walk")
	var close: MeshInstance3D = model.get_node("Mill")
	var distant: MeshInstance3D = model.get_node("Mill_far")
	check(close.visibility_range_end==distant.visibility_range_begin and
		close.visibility_range_end_margin==distant.visibility_range_begin_margin,"matching LOD ranges")
	var bounds := close.mesh.get_aabb().merge(distant.mesh.get_aabb())
	check(close.custom_aabb==bounds and distant.custom_aabb==bounds,"matching LOD centres")
	var mesh_faces := walk.mesh.get_faces()
	var collision := shape.get_faces()
	check(collision.size()>mesh_faces.size(),"missing envelope")
	check(collision.slice(collision.size()-mesh_faces.size())==mesh_faces,"walk and contact must coincide")
	print("HUGUENOT ",collision.size()/3," collision triangles")
	for point: Vector3 in [Vector3(5.16,28.3,-1.15),Vector3(-43.1,15.1,-11.21),
			Vector3(-24.41,21.666,15.81),Vector3(-17.,17.457,3.12),Vector3(-37.,15.72,3.07),
			Vector3(-12.,16.14,24.)]:
		var hit := cast(point+Vector3.UP*2.,point-Vector3.UP*2.)
		check(not hit.is_empty() and absf(hit.position.y-point.y)<.26,"roof contact "+str(point))
	entrance(Vector3(-14.158,8.85,-3.34),Vector3.FORWARD)
	entrance(Vector3(-35.005,6.226,9.38),Vector3.BACK)
	entrance(Vector3(-24.672,5.877,23.8025),Vector3.LEFT)
	entrance(MILL.OFFICE*Vector3(0.,6.662,-4.76),MILL.OFFICE.basis*Vector3.FORWARD)
	# Verify the broad approach remains open between the handrails.
	for z: float in [-6.84,-6.23,-5.59]:
		check(cast(Vector3(-14.15,8.52,z),Vector3(-3.73,9.48,z)).is_empty(),"landing at "+str(z))
	# The poles, oak and courtyard maple are supplied by the city's layers.
	# A drivable path must keep them out of both main and side approaches.
	for q in [Vector2(-48.028,4.231),Vector2(-38.936,17.465),Vector2(-12.784,46.04),
			Vector2(-56.885,-22.217),Vector2(-29.89,23.96),Vector2(-34.438,20.985)]:
		var pos := Vector3(q.x,0.,q.y)
		for direction in [Vector3.ZERO,Vector3.BACK,Vector3.FORWARD,Vector3.RIGHT,Vector3.LEFT]:
			var p: Vector3 = pos+direction*.277
			check(cast(p+Vector3.UP*9.,p).is_empty(),"paved around tree or lamp "+str(q))
	var activity := Vector2.INF
	var landmarks: Array = JSON.parse_string(FileAccess.get_file_as_string("res://data/landmarks.json"))
	for lm in landmarks:
		if lm.id=="huguenot_mill": activity = Vector2(lm.x,lm.z)
	check(activity.is_finite(),"landmark present")
	# From Broad round the office, below the loading door and along the
	# Reedy. Sample the whole centre and two wheel lines, including turns.
	var near := INF
	var away := 0
	var last := Vector3.ZERO
	for i in range(1,MILL.WALK.size()):
		var start: Vector2 = MILL.WALK[i-1]
		var end: Vector2 = MILL.WALK[i]
		var side := start.direction_to(end).orthogonal()
		var steps := ceili(start.distance_to(end))
		for j in steps:
			for offset: float in [-1.,0.,1.]:
				var q := start.lerp(end,(j+.5)/steps)+side*offset
				var p := Vector3(q.x,0.,q.y)
				var result := cast(p+Vector3.UP*31.,p)
				if result.is_empty() or result.position.y>8.85:
					if away<4: print("HUGUENOT walkway obstruction ",q," ",result)
					away += 1
					continue
				if offset==0.:
					var current: Vector3 = result.position
					near = minf(near,Vector2(current.x,current.z).distance_to(activity))
					if last!=Vector3.ZERO:
						check(absf(last.y-current.y)<.34,"walk grade at "+str(q))
					last = current
	check(away==0,"%d walk samples missed the footway" % away)
	check(near<17.,"riverside walk outside architecture activity")
	print("HUGUENOT nearest activity approach %.2f m" % near)
	# Leave clear the entire approach to the Peace Center stair flight.
	for j in range(25,53,2):
		check(cast(Vector3(-5.,13.,j),Vector3(-5.,6.5,j)).is_empty(),"Peace stairs at "+str(j))

func terrain():
	var ground = load("res://../tools/bake_huguenot.gd").graded_terrain()
	var patch := SurfaceTool.new()
	patch.begin(Mesh.PRIMITIVE_TRIANGLES)
	for x in range(-204,8,4):
		for z in range(-388,-100,4):
			var p := Vector2i(x,z)
			for off in [Vector2i.ZERO,Vector2i(4,0),Vector2i(4,4),Vector2i.ZERO,Vector2i(4,4),Vector2i(0,4)]:
				var q: Vector2i = p+off
				patch.add_vertex(Vector3(q.x,ground.height(q.x,q.y),q.y))
	ground.free()
	patch.generate_normals()
	var lawn := MeshInstance3D.new()
	lawn.mesh = patch.commit()
	var turf := StandardMaterial3D.new()
	turf.albedo_color = Color("94a959")
	lawn.material_override = turf
	root.add_child(lawn)

func photo(id: String,eye: Vector3,look: Vector3,fov: float,hour: float):
	env.set_hour(hour)
	camera.fov = fov
	camera.look_at_from_position(MILL.FRAME*eye,MILL.FRAME*look)
	camera.reset_physics_interpolation()
	for i in 4: await process_frame
	await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png(output.path_join(id+".png"))==OK,id)

func photos():
	DirAccess.make_dir_recursive_absolute(output)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.size = Vector2i(1280,800)
	if root.has_node("Events"): root.get_node("Events").set_process(false)
	env = load("res://world/env.gd").new()
	root.add_child(env)
	env.apply("High")
	env.load_state({"hour":16.27,"season":"spring","frozen":true})
	camera = Camera3D.new()
	root.add_child(camera)
	camera.far = 640.
	camera.near = .04
	terrain()
	await photo("mill",Vector3(-37.19,8.54,-30.51),Vector3(-14.48,13.01,.82),48.,16.55)
	await photo("tower",Vector3(-8.283,10.79,-22.93),Vector3(3.111,16.94,-1.804),47.,15.17)
	await photo("office-house",Vector3(-33.29,7.147,-28.021),Vector3(-43.267,10.053,-11.672),51.,15.81)
	await photo("office",Vector3(-37.84,8.092,-23.67),Vector3(-43.4,9.45,-11.8),49.,14.45)
	await photo("arches",Vector3(-38.81,7.429,-17.52),Vector3(-39.76,7.74,-14.),58.,16.14)
	await photo("loft",Vector3(-11.,9.723,-10.79),Vector3(-14.064,10.56,-3.33),54.,10.48)
	await photo("river",Vector3(-50.5,6.25,33.038),Vector3(-25.27,9.536,14.167),42.,16.11)
	await photo("riverwalk",Vector3(-34.4,5.37,25.37),Vector3(-24.866,8.9,20.657),56.,16.65)
	await photo("bank",Vector3(-30.02,5.17,33.71),Vector3(-21.724,7.88,36.143),60.,11.13)
	await photo("broad-dusk",Vector3(-23.72,9.66,-25.83),Vector3(-9.11,13.95,-1.74),53.,19.889)
	await photo("evening",Vector3(-18.43,9.674,-21.404),Vector3(-11.525,13.152,.247),51.,20.36)
	await photo("night",Vector3(-40.8,6.547,16.68),Vector3(-25.,9.153,18.28),56.,22.55)
	await photo("roof",Vector3(-46.28,45.31,47.91),Vector3(-21.918,9.98,8.594),62.,16.51)
	await photo("back",Vector3(24.406,13.28,35.519),Vector3(-17.026,9.589,11.069),48.,15.896)
	await photo("distance",Vector3(-36.7,18.5,-148.),Vector3(-18.32,12.6,3.51),23.,14.55)

func run():
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="): output = arg.trim_prefix("--out=")
	var district := Site.new()
	root.add_child(district)
	MILL.install(district)
	var model: Node3D = district.get_node("HuguenotMill")
	check(model.transform==MILL.FRAME and district.collision_count==1,"installation")
	check(model.get_child_count()==4,"one mesh per view, one walk and one collider")
	inspect(model.get_node("Mill"),36000)
	inspect(model.get_node("Mill_far"),1600)
	inspect(model.get_node("Mill_walk"),3500)
	shape = model.find_children("*","CollisionShape3D",true,false)[0].shape
	await physics_frame
	site_checks(model)
	if not output.is_empty() and DisplayServer.get_name()!="headless": await photos()
	print("HUGUENOT ",tests," checks, ",failures," failures")
	quit(int(failures>0))
