extends SceneTree
var failures := 0
func check(value: bool, message: String):
	print("CHURCH_FESTIVAL ", "PASS " if value else "FAIL ", message)
	if not value: failures += 1
func _initialize(): call_deferred("run")
func run():
	var world = load("res://world/world_builder.gd").new()
	var data = JSON.parse_string(FileAccess.get_file_as_string("res://data/path_grade.json"))
	for baked in data.bridges:
		if baked.key != "3409,185|4778,-3650": continue
		var profile: Dictionary = world._church_viaduct_profile(baked)
		check(absf(profile.y[0]-baked.y0)<0.001 and absf(profile.y[-1]-baked.y1)<0.001,"viaduct keeps both street joins")
		check(absf(profile.y[profile.y.size()/2]-(baked.y0+baked.y1)*0.5-6.0)<0.03,"continuous elevated crest")
		check(profile.hw == 8.5 and profile.walk_m-0.25 >= 2.74,"four lanes and 2.75 m clear sidewalks")
		var max_grade := 0.0
		for i in profile.y.size()-1:
			max_grade = maxf(max_grade,absf(profile.y[i+1]-profile.y[i])/float(profile.len)*(profile.y.size()-1))
		check(max_grade<0.075,"smooth driving grade %.4f" % max_grade)
		var centreline := PackedVector2Array([Vector2(340.9,18.5),Vector2(477.8,-365.0)])
		var rec := [centreline,8.5,PackedFloat32Array([0.0,centreline[0].distance_to(centreline[1])]),centreline[0].distance_to(centreline[1]),8.5,25.0,PackedFloat32Array(profile.y),float(profile.len)/(profile.y.size()-1),[],0,Vector2(3,3),0.9]
		world._osm_bridge_lines.append(rec)
		var pole := centreline[0].lerp(centreline[1],0.5)
		world._osm_bridge_grid[world._cell(pole)]=[0]
		check(world._lamp_fix(pole)==Vector2.INF,"ground streetlights cannot pierce overhead viaduct")
		for pier in profile.piers:
			var f: float = float(pier.u)/float(profile.len)*(profile.y.size()-1)
			var i := mini(int(f),profile.y.size()-2)
			check(absf(float(pier.top)-lerpf(profile.y[i],profile.y[i+1],f-i))<0.002,"pier touches revised slab at station %.1f" % pier.u)
	var strip := SurfaceTool.new();strip.begin(Mesh.PRIMITIVE_TRIANGLES)
	world._bridge_walk_strip_add(strip,Vector2.ZERO,Vector2(0,-4),Vector2.LEFT,10.0,2.75,3.0,3.2)
	strip.generate_normals()
	var strip_mesh: ArrayMesh=strip.commit()
	var vertices: PackedVector3Array=strip_mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array=strip_mesh.surface_get_arrays(0)[Mesh.ARRAY_NORMAL]
	var top_vertices:=0
	var endpoints_exact:=true
	for i in vertices.size():
		if normals[i].y<0.99: continue
		top_vertices+=1
		var required:=lerpf(3.1,3.3,-vertices[i].z/4.0)
		endpoints_exact=endpoints_exact and absf(vertices[i].y-required)<0.0001
	check(top_vertices==6 and endpoints_exact,"sidewalk top shares exact profile endpoints without overlapping end caps")
	var box := SurfaceTool.new();box.begin(Mesh.PRIMITIVE_TRIANGLES)
	world._bridge_box_add(box,Vector3.ZERO,Vector3.FORWARD,Vector3(2,2,2));box.generate_normals()
	var box_arrays: Array=box.commit().surface_get_arrays(0)
	var box_top:=0
	for i in box_arrays[Mesh.ARRAY_VERTEX].size():
		if box_arrays[Mesh.ARRAY_NORMAL][i].y>0.99 and absf(box_arrays[Mesh.ARRAY_VERTEX][i].y-1.0)<0.0001: box_top+=1
	check(box_top==6,"bridge boxes use outward clockwise top faces and flat concrete normals")
	world.free()
	var seasonal = JSON.parse_string(FileAccess.get_file_as_string("res://events/seasonal.json"))
	for event in seasonal.events:
		if event.id == "fall_for_greenville": check(event.decor.is_empty(),"food festival has no harvest decorations")
	var definitions = JSON.parse_string(FileAccess.get_file_as_string("res://data/content/events.json"))
	for event in definitions.events:
		if event.id != "fall_for_greenville": continue
		check(event.props.any(func(p): return p.kind=="food_tent") and event.props.any(func(p): return p.kind=="food_truck") and event.props.any(func(p): return p.kind=="stage" and p.count>=3),"food tents, trucks and several concert stages")
	# Exercise the real event generator and walker updates with a synthetic
	# street graph: move the camera between route ends and beyond its freeze
	# distance. Every CPU agent and shader extrapolation stays in one AABB.
	var events = load("res://events/events.gd").new()
	root.add_child(events)
	events.defs.test_festival={"place":{"main_st":["test_start","test_end"]},"crowd":{}}
	events._path_memo[str(["test_start","test_end"])]=PackedVector2Array([Vector2(0,0),Vector2(0,240)])
	events._lm.test_start=[Vector2(0,0),0.0]
	events._lm.test_end=[Vector2(0,240),0.0]
	events._place_festival_crowd("test_festival")
	var mm: MultiMesh = events.festival_crowds.test_festival.multimesh
	var camera:=Camera3D.new();root.add_child(camera);camera.make_current()
	var spawn: Array = events.festival_crowd_xforms.test_festival.duplicate()
	events._update_festival_walkers()
	check(spawn == events.festival_crowd_xforms.test_festival, "a walker starts on the same circuit as the first update")
	var covered := true
	for second in [0.0,4.0,120.0,300.0]:
		events._clock=second
		for eye in [Vector3(0,3,0),Vector3(0,3,240),Vector3(600,3,240)]:
			camera.position=eye
			events._update_festival_walkers()
			for xf in events.festival_crowd_xforms.test_festival:
				covered = covered and mm.custom_aabb.has_point(xf.origin) and mm.custom_aabb.has_point(xf.origin+Vector3(0,2.2,0))
	check(mm.instance_count>0 and covered,"crowd remains bounded while walking, freezing and resuming")
	# A frozen person stays in place when approached after a long absence.
	camera.position=Vector3(600,3,240)
	events._clock += 0.25
	events._update_festival_walkers()
	var frozen: Vector3=events.festival_crowd_xforms.test_festival[0].origin
	for i in 80:
		events._clock += 0.25
		events._update_festival_walkers()
	camera.position=frozen+Vector3(0,3,0)
	events._clock += 0.25
	events._update_festival_walkers()
	var resumed: Vector3=events.festival_crowd_xforms.test_festival[0].origin
	check(frozen.distance_to(resumed)<1.0,"frozen festival walker resumes without teleporting")
	events.free();camera.free()
	quit(1 if failures else 0)
