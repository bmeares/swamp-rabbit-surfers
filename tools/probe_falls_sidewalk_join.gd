# Read-only full-width contact inventory for the City/Falls sidewalk join.
# Run from game/ with -- --report=/absolute/path.json.
extends SceneTree

const JOIN := Vector2(65.563984,73.976398)
const OUT := Vector2(83.8,75.8)
const BEND := Vector2(62.5,67.0)
const END := Vector2(58.6,60.8)

func _mesh_height_at(mesh: MeshInstance3D, p: Vector2) -> float:
	var highest := -INF
	var faces: PackedVector3Array = mesh.mesh.get_faces()
	for i in range(0,faces.size()-2,3):
		var a: Vector3 = mesh.global_transform*faces[i]
		var b: Vector3 = mesh.global_transform*faces[i+1]
		var c: Vector3 = mesh.global_transform*faces[i+2]
		var aa := Vector2(a.x,a.z)
		var bb := Vector2(b.x,b.z)
		var cc := Vector2(c.x,c.z)
		var area := (bb-aa).cross(cc-aa)
		if absf(area) < 0.0000001:
			continue
		var wb := (p-aa).cross(cc-aa)/area
		var wc := (bb-aa).cross(p-aa)/area
		if wb < -0.0000001 or wc < -0.0000001 or wb+wc > 1.0000001:
			continue
		highest = maxf(highest,a.y*(1.0-wb-wc)+b.y*wb+c.y*wc)
	return highest

func _mesh_face_at(mesh: MeshInstance3D, p: Vector2) -> Dictionary:
	var highest := -INF
	var normal_y := NAN
	var faces: PackedVector3Array = mesh.mesh.get_faces()
	for i in range(0,faces.size()-2,3):
		var a: Vector3 = mesh.global_transform*faces[i]
		var b: Vector3 = mesh.global_transform*faces[i+1]
		var c: Vector3 = mesh.global_transform*faces[i+2]
		var aa := Vector2(a.x,a.z)
		var bb := Vector2(b.x,b.z)
		var cc := Vector2(c.x,c.z)
		var area := (bb-aa).cross(cc-aa)
		if absf(area) < 0.0000001:
			continue
		var wb := (p-aa).cross(cc-aa)/area
		var wc := (bb-aa).cross(p-aa)/area
		if wb < -0.0000001 or wc < -0.0000001 or wb+wc > 1.0000001:
			continue
		var y := a.y*(1.0-wb-wc)+b.y*wb+c.y*wc
		if y > highest:
			highest = y
			var normal := (b-a).cross(c-a)
			normal_y = normal.normalized().y if normal.is_finite() and normal.length_squared() > 0.000000000001 else NAN
	return {"y":highest,"normal_y":normal_y}

func _mesh_faces_at(mesh: MeshInstance3D, p: Vector2) -> Array:
	var hits := []
	var faces: PackedVector3Array = mesh.mesh.get_faces()
	for i in range(0,faces.size()-2,3):
		var a: Vector3 = mesh.global_transform*faces[i]
		var b: Vector3 = mesh.global_transform*faces[i+1]
		var c: Vector3 = mesh.global_transform*faces[i+2]
		var aa := Vector2(a.x,a.z)
		var bb := Vector2(b.x,b.z)
		var cc := Vector2(c.x,c.z)
		var area := (bb-aa).cross(cc-aa)
		if absf(area) < 0.0000001:
			continue
		var wb := (p-aa).cross(cc-aa)/area
		var wc := (bb-aa).cross(p-aa)/area
		if wb < -0.0000001 or wc < -0.0000001 or wb+wc > 1.0000001:
			continue
		hits.append({"triangle":i/3,"y":a.y*(1.0-wb-wc)+b.y*wb+c.y*wc})
	return hits

func _faces_face_at(faces: PackedVector3Array, xf: Transform3D, p: Vector2) -> Dictionary:
	var highest := -INF
	var normal_y := NAN
	for i in range(0,faces.size()-2,3):
		var a: Vector3 = xf*faces[i]
		var b: Vector3 = xf*faces[i+1]
		var c: Vector3 = xf*faces[i+2]
		if not a.is_finite() or not b.is_finite() or not c.is_finite():
			continue
		var aa := Vector2(a.x,a.z)
		var bb := Vector2(b.x,b.z)
		var cc := Vector2(c.x,c.z)
		var area := (bb-aa).cross(cc-aa)
		if absf(area) < 0.0000001:
			continue
		var wb := (p-aa).cross(cc-aa)/area
		var wc := (bb-aa).cross(p-aa)/area
		if wb < -0.0000001 or wc < -0.0000001 or wb+wc > 1.0000001:
			continue
		var y := a.y*(1.0-wb-wc)+b.y*wb+c.y*wc
		if y > highest:
			highest = y
			var normal := (b-a).cross(c-a)
			normal_y = normal.normalized().y if normal.is_finite() and normal.length_squared() > 0.000000000001 else NAN
	return {"y":highest,"normal_y":normal_y}

func _face_quality(faces: PackedVector3Array) -> Dictionary:
	var nonfinite := 0
	var first := []
	for i in faces.size():
		if not faces[i].is_finite():
			nonfinite += 1
			if first.size() < 8: first.append({"index":i,"value":str(faces[i])})
	return {"vertices":faces.size(),"nonfinite_vertices":nonfinite,"first_nonfinite":first}

func _initialize() -> void:
	var world: Node3D = load("res://world/world_builder.gd").new()
	root.add_child(world)
	await process_frame
	world.stream([JOIN],-1)
	world.terrain.stream(JOIN)
	world.terrain.cam.global_position = Vector3(JOIN.x,10.0,JOIN.y)
	for frame in 600:
		await process_frame
		if frame > 30 and world.stream_pending() == 0:
			break
	world.update_colliders([Vector3(JOIN.x,10.0,JOIN.y)])
	for frame in 5:
		await physics_frame
	var nearby := []
	for node in world.find_children("*","MeshInstance3D",true,false):
		var m: MeshInstance3D = node
		if m.mesh == null:
			continue
		if not (str(m.name).begins_with("streets") or str(m.name) == "gis_walk_walks"):
			continue
		var centre: Vector3 = m.global_transform*m.mesh.get_aabb().get_center()
		if str(m.name) == "gis_walk_walks" or Vector2(centre.x,centre.z).distance_to(JOIN) < 100.0:
			nearby.append(m)
	var walk_mesh: MeshInstance3D = null
	for mesh in nearby:
		if mesh.name == "gis_walk_walks":
			walk_mesh = mesh
	var body_diag := {}
	var plan: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/falls_district.json"))
	var link_pts := []
	for path in plan.paths:
		if path.id == "sidewalk_4090_falls_link":
			for q in path.pts:
				link_pts.append(Vector2(q[0],q[1]))
			break
	var walk_bodies := world.find_children("walk_walk_collision","StaticBody3D",true,false)
	var walk_shape: ConcavePolygonShape3D = null
	var walk_xf := Transform3D.IDENTITY
	if not walk_bodies.is_empty():
		var body: StaticBody3D = walk_bodies[0]
		var shape_node: CollisionShape3D = body.get_child(0)
		var shape: ConcavePolygonShape3D = shape_node.shape
		walk_shape = shape
		walk_xf = body.global_transform
		body_diag = {"name":str(body.get_path()),"layer":body.collision_layer,
			"mask":body.collision_mask,"shape_disabled":shape_node.disabled,
			"shape_faces":shape.get_faces().size()/3,"backface_collision":shape.backface_collision,
			"body_transform":str(body.global_transform),"body_rid":str(body.get_rid()),
			"shape_rid":str(shape.get_rid()),"shape_quality":_face_quality(shape.get_faces())}
	if walk_mesh != null:
		body_diag["render_quality"] = _face_quality(walk_mesh.mesh.get_faces())
		body_diag["render_transform"] = str(walk_mesh.global_transform)
	var direct := []
	if walk_mesh != null and link_pts.size() >= 46:
		for p in [link_pts[10],link_pts[20],link_pts[30],link_pts[45]]:
			var face := _mesh_face_at(walk_mesh,p)
			var shape_face := _faces_face_at(walk_shape.get_faces(),walk_xf,p) if walk_shape != null else {}
			var rays := []
			if is_finite(face.y):
				for back in [false,true]:
					var query := PhysicsRayQueryParameters3D.create(
						Vector3(p.x,face.y+0.2,p.y),Vector3(p.x,face.y-0.01,p.y))
					query.hit_back_faces = back
					var hit: Dictionary = root.get_world_3d().direct_space_state.intersect_ray(query)
					rays.append({"backfaces":back,"owner":str(hit.collider.name) if hit.get("collider") is Node else "none",
						"hit_y":hit.position.y if hit else null})
			direct.append({"xz":p,"render":face,"shape_face":shape_face,"short_rays":rays})
	var rows := []
	var routes := [
		["city",JOIN,OUT,[0.0,0.25,0.5,0.75,1.0,1.25,1.5,2.0],[-0.6,-0.3,0.0,0.3,0.6]]]
	for route in routes:
		var a: Vector2 = route[1]
		var b: Vector2 = route[2]
		var dir := (b-a).normalized()
		var side := dir.orthogonal()
		for along in route[3]:
			for across in route[4]:
				var p := a+dir*float(along)+side*float(across)
				var layers := []
				for mesh in nearby:
					var h := _mesh_height_at(mesh,p)
					if is_finite(h):
						layers.append({"mesh":str(mesh.name),"y":h})
				layers.sort_custom(func(x,y): return x.y > y.y)
				var hit: Dictionary = root.get_world_3d().direct_space_state.intersect_ray(
					PhysicsRayQueryParameters3D.create(Vector3(p.x,20.0,p.y),Vector3(p.x,-30.0,p.y)))
				var owner := str(hit.collider.name) if hit.get("collider") is Node else "none"
				rows.append({"route":route[0],"along_m":along,"across_m":across,"xz":p,
					"render_layers":layers.slice(0,3),"first_hit_owner":owner,
					"first_hit_y":hit.position.y if hit else null,
					"surface_y":world.surface_y(p),"falls_y":world.falls_y(p)})
	var distance_along := 0.0
	for i in link_pts.size():
		var centre: Vector2 = link_pts[i]
		if i > 0:
			distance_along += link_pts[i-1].distance_to(centre)
		var before: Vector2 = link_pts[maxi(0,i-1)]
		var after: Vector2 = link_pts[mini(link_pts.size()-1,i+1)]
		var tangent := (after-before).normalized()
		var side := tangent.orthogonal()
		var across_values := [-0.6,0.0,0.6]
		if i == 4:  # exact transformed Falls boundary, both sidewalk edges
			across_values = [-0.7,-0.6,0.0,0.6,0.7]
		elif i >= 16:  # widened 3.1 m authored trail, including gis_22_0 end
			across_values = [-1.2,-0.6,0.0,0.6,1.2]
		for across in across_values:
			var p: Vector2 = centre+side*float(across)
			var layers := []
			for mesh in nearby:
				var h := _mesh_height_at(mesh,p)
				if is_finite(h):
					layers.append({"mesh":str(mesh.name),"y":h})
			layers.sort_custom(func(x,y): return x.y > y.y)
			var hit: Dictionary = root.get_world_3d().direct_space_state.intersect_ray(
				PhysicsRayQueryParameters3D.create(Vector3(p.x,20.0,p.y),Vector3(p.x,-30.0,p.y)))
			rows.append({"route":"spur_polyline","point_index":i,"along_m":distance_along,"across_m":across,"xz":p,
				"render_layers":layers.slice(0,3),
				"first_hit_owner":str(hit.collider.name) if hit.get("collider") is Node else "none",
				"first_hit_y":hit.position.y if hit else null,
				"surface_y":world.surface_y(p),"falls_y":world.falls_y(p)})
	var edge_controls := []
	if link_pts.size() >= 2:
		var city_dir := (OUT-JOIN).normalized()
		var end_dir: Vector2 = (link_pts[-1]-link_pts[-2]).normalized()
		var end_side := end_dir.orthogonal()
		for control in [["crossing",JOIN,city_dir],["endpoint_outer",link_pts[-1]+end_side*1.2,end_dir],
			["gis_overlap_mid",END+end_dir*0.3,end_dir]]:
			for shift in [-0.01,-0.001,0.0,0.001,0.01]:
				var p: Vector2 = control[1]+control[2]*float(shift)
				var layers := []
				for mesh in nearby:
					var h := _mesh_height_at(mesh,p)
					if is_finite(h): layers.append({"mesh":str(mesh.name),"y":h})
				layers.sort_custom(func(x,y): return x.y > y.y)
				var hit: Dictionary = root.get_world_3d().direct_space_state.intersect_ray(
					PhysicsRayQueryParameters3D.create(Vector3(p.x,20.0,p.y),Vector3(p.x,-30.0,p.y)))
				edge_controls.append({"site":control[0],"shift_m":shift,"xz":p,"render_layers":layers.slice(0,3),
					"authored_faces":_mesh_faces_at(walk_mesh,p) if walk_mesh != null else [],
					"first_hit_owner":str(hit.collider.name) if hit.get("collider") is Node else "none",
					"first_hit_y":hit.position.y if hit else null})
	var boundary_vertices := {}
	for mesh in nearby:
		if not str(mesh.name).begins_with("streets"):
			continue
		var arrays: Array = mesh.mesh.surface_get_arrays(0)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
		for vi in verts.size():
			if world.STREET_KINDS[roundi(colors[vi].a*255.0)] != "sidewalk":
				continue
			var p: Vector3 = mesh.global_transform*verts[vi]
			var local: Vector3 = world.falls.affine_inverse()*Vector3(p.x,0.0,p.z)
			if absf(local.x+62.0) > 0.01 or absf(local.z-29.9437) > 3.5:
				continue
			var key := "%d,%d,%d" % [roundi(p.x*1000),roundi(p.y*1000),roundi(p.z*1000)]
			boundary_vertices[key] = {"world":p,"local_xz":Vector2(local.x,local.z),"mesh":str(mesh.name),
				"surface_y":world.surface_y(Vector2(p.x,p.z))}
	var city_edge: Array = boundary_vertices.values()
	city_edge.sort_custom(func(a,b): return a.local_xz.y < b.local_xz.y)
	var out := {"builder_sha256":FileAccess.get_sha256("res://world/world_builder.gd"),
		"falls_sha256":FileAccess.get_sha256("res://world/falls_district.gd"),
		"plan_sha256":FileAccess.get_sha256("res://data/falls_district.json"),
		"walk_body":body_diag,"direct":direct,"rows":rows,"edge_controls":edge_controls,
		"city_boundary_vertices":city_edge}
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--report="):
			var f := FileAccess.open(arg.trim_prefix("--report="),FileAccess.WRITE)
			if f: f.store_string(JSON.stringify(out,"\t"))
	print("FALLS_SIDEWALK_JOIN rows=%d meshes=%d" % [rows.size(),nearby.size()])
	quit(0)
