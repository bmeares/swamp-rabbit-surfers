extends SceneTree
## Standalone geometry checks. With a display and --out=/path, also render
## the theatre in the game lighting without building or loading a city.
## godot --headless --path game -s ../tools/check_greenville_theatre.gd
const DEST := "res://world/market/"
const SITE := Transform3D(Basis(Vector3.UP, -.42242), Vector3(-24.885,25.481,-1199.188))
var camera := Camera3D.new()
var model := MeshInstance3D.new()
var env
var errors := 0
var out := ""

func _initialize():
	run.call_deferred()

func check(ok: bool, text: String):
	if not ok:
		errors += 1
		push_error("THEATRE " + text)

func inspect(id: String, distant: bool) -> ArrayMesh:
	var mesh := load(DEST + id + ".res") as ArrayMesh
	if mesh == null or mesh.get_surface_count() != 1:
		check(false,id + " must be one ArrayMesh surface")
		return null
	var mat := mesh.surface_get_material(0) as ShaderMaterial
	if not mat or not mat.shader or mat.shader.resource_path != DEST+"theatre.gdshader":
		check(false,id+" material")
		return null
	check(mat.next_pass == null,id+" extra material pass")
	var atlas := mat.get_shader_parameter("playbills") as Texture2D
	check(atlas != null and atlas.get_width() == (256 if distant else 1024),id+" missing artwork")
	var bounds := mesh.get_aabb()
	check(bounds.position.distance_to(Vector3(-13.76,-.55,-36.83)) < .001 and
			bounds.end.distance_to(Vector3(13.76,22.22,36.83)) < .001,id+" envelope "+str(bounds))
	var arrays := mesh.surface_get_arrays(0)
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var art: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV2]
	var count := indices.size()/3
	check(count > 0 and count < (2500 if distant else 40000),id+" triangle budget")
	var reversed := 0
	var flat := 0
	var title := 0
	for i in range(0,indices.size(),3):
		var a := indices[i]
		var b := indices[i+1]
		var c := indices[i+2]
		var n := (points[c]-points[a]).cross(points[b]-points[a])
		if n.length_squared() < 1.e-14 or not n.is_finite(): flat += 1
		if n.dot(normals[a]+normals[b]+normals[c]) <= 0.:
			reversed += 1
			if reversed < 4: print("WINDING ",points[a]," ",points[b]," ",points[c])
		if uv[a].y == 7.:
			title += 1
			check(n.z > 0. and (points[a].x > 0.) == (art[a].x > .25),id+" mirrored name")
	check(flat == 0 and reversed == 0, "%s has %d flat and %d reversed triangles" % [id,flat,reversed])
	check(title == 2,id+" lit name")
	var faces := mesh.get_faces()
	for i in 4:
		var tread := Vector3(.63,.10+i*.15,36.63-i*.4)
		check(crosses(faces,tread,Vector3.UP*.007),id+" missing tread at "+str(tread))
	for side: float in [-1.,1.]:
		for x: float in [1.524,3.048,6.096,7.62,10.668,12.192]:
			var column := Vector3(x*side,2.,34.79)
			check(crosses(faces,column,Vector3.BACK*.013),id+" column at "+str(column))
	for x: float in [-1.24,0.,1.24]:
		check(not crosses(faces,Vector3(x,2.,33.54),Vector3.BACK*3.31),id+" blocked approach")
	check(crosses(faces,Vector3(.283,2.,30.07),Vector3.BACK*.023),id+" missing recessed glass")
	for p in points:
		if p.z > 30.23 and absf(p.x) < 1.365 and p.y > .62 and p.y < 3.26:
			check(false,id+" central aisle obstructed at "+str(p))
			break
	print("THEATRE ",id," ",count," triangles ",points.size()," vertices ",bounds)
	return mesh

func crosses(faces: PackedVector3Array, center: Vector3, radius: Vector3) -> bool:
	var a := center - radius
	var b := center + radius
	for i in range(0,faces.size(),3):
		if Geometry3D.segment_intersects_triangle(a,b,faces[i],faces[i+1],faces[i+2]) != null:
			return true
	return false

func photo(key: String, eye: Vector3, target: Vector3, fov: float, hour: float):
	env.set_hour(hour)
	camera.fov = fov
	camera.look_at_from_position(SITE*eye, SITE*target)
	camera.reset_physics_interpolation()
	for i in 3: await process_frame
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	check(image.save_png(out.path_join(key + ".png")) == OK,key+" capture")
	print("THEATRE ",key," ",image.get_size())

func run():
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="): out = arg.trim_prefix("--out=")
	var detailed := inspect("theatre",false)
	var distant := inspect("theatre_far",true)
	if not out.is_empty() and detailed and distant and DisplayServer.get_name() != "headless":
		DirAccess.make_dir_recursive_absolute(out)
		root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
		root.size = Vector2i(1280,800)
		if root.has_node("Events"): root.get_node("Events").set_process(false)
		env = load("res://world/env.gd").new()
		root.add_child(env)
		env.apply("High")
		env.load_state({"hour":15.3,"season":"spring","frozen":true})
		root.add_child(camera)
		camera.far = 500.
		camera.near = .04
		var ground := MeshInstance3D.new()
		var floor_mesh := PlaneMesh.new()
		floor_mesh.size = Vector2(280,280)
		ground.mesh = floor_mesh
		var color := StandardMaterial3D.new()
		color.albedo_color = Color("9ca366")
		ground.material_override = color
		ground.transform = SITE.translated_local(Vector3(0,-.07,0))
		root.add_child(ground)
		model.mesh = detailed
		model.transform = SITE
		root.add_child(model)
		var rider := Vector3(0,2,53)
		var aim := Vector3(0,4.86,34.42)
		await photo("entry",rider,aim,56.,15.3)
		await photo("night",rider,aim,56.,21.75)
		await photo("rider",rider,Vector3(0,2.,30),63.,18.12)
		await photo("front",Vector3(15,2.14,47.5),Vector3(2.3,4.1,32.3),55.,10.3)
		await photo("doors",Vector3(-.51,2.25,35.92),Vector3(0,2.26,30.04),62.,16.25)
		await photo("lobby",Vector3(4.4,2.11,33.01),Vector3(0,2.29,30.04),62.,21.3)
		await photo("box-office",Vector3(15.39,2.15,28.29),Vector3(10.64,2.14,26.11),61.,10.55)
		await photo("side",Vector3(31,2.1,18),Vector3(12,4.65,0),61.,10.55)
		await photo("rear",Vector3(-19,2.45,-58),Vector3(0,6.5,-34),49.,18.3)
		await photo("west",Vector3(-27.2,2.06,-27.5),Vector3(-12.3,4.08,-11.),57.,21.13)
		await photo("aerial",Vector3(-36,61,37),Vector3(0,6,0),56.,16.85)
		var far_eye := Vector3(-21,2.4,87)
		await photo("approach",far_eye,Vector3(0,6.5,30),44.,16.8)
		model.mesh = distant
		await photo("distance",far_eye,Vector3(0,6.5,30),44.,16.8)
		await photo("switch",Vector3(0,2,139),Vector3(0,6.5,30),51.,15.3)
		await photo("evening",Vector3(14,2.52,103),Vector3(0,6.5,30),53.,21.75)
	if not camera.is_inside_tree(): camera.free()
	if not model.is_inside_tree(): model.free()
	print("THEATRE DONE errors=",errors)
	quit(1 if errors else 0)

