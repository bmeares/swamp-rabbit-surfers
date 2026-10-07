# Read-only exact-camera City street triangle ownership at the accepted West McDowell pose.
# Run on a frozen source with -- --report=/absolute/path.json.
extends SceneTree

const EYE_XZ := Vector2(-2952.0,-680.0)
const TARGET_XZ := Vector2(-3140.0,-658.0)
const PIXELS := [Vector2(400,690),Vector2(600,690),Vector2(1000,650),Vector2(900,650),
	Vector2(700,530),Vector2(600,530),Vector2(700,470),Vector2(600,470)]

func _ray_triangle(origin: Vector3, dir: Vector3, a: Vector3, b: Vector3, c: Vector3) -> float:
	var e1 := b-a
	var e2 := c-a
	var cross := dir.cross(e2)
	var det := e1.dot(cross)
	if absf(det) < 0.000001:
		return INF
	var inv := 1.0/det
	var t := origin-a
	var u := t.dot(cross)*inv
	if u < 0.0 or u > 1.0:
		return INF
	var q := t.cross(e1)
	var v := dir.dot(q)*inv
	if v < 0.0 or u+v > 1.0:
		return INF
	var distance := e2.dot(q)*inv
	return distance if distance > 0.01 else INF

func _initialize() -> void:
	var world: Node3D = load("res://world/world_builder.gd").new()
	root.add_child(world)
	await process_frame
	var eye := Vector3(EYE_XZ.x,world.ground_y(EYE_XZ)+1.7,EYE_XZ.y)
	var target := Vector3(TARGET_XZ.x,world.ground_y(TARGET_XZ)+1.5,TARGET_XZ.y)
	world.stream([EYE_XZ],-1)
	world.terrain.stream(EYE_XZ)
	world.terrain.cam.global_position = eye
	world.update_colliders([eye])
	for frame in 600:
		await process_frame
		if frame > 30 and world.stream_pending() == 0:
			break
	for frame in 5:
		await physics_frame
	var forward := (target-eye).normalized()
	var right := forward.cross(Vector3.UP).normalized()
	var up := right.cross(forward).normalized()
	var scale := tan(deg_to_rad(65.0)*0.5)/360.0
	var meshes := []
	for node in world.find_children("*","MeshInstance3D",true,false):
		var mesh: MeshInstance3D = node
		if mesh.mesh != null and mesh.is_visible_in_tree() and world.kind_of(str(mesh.name)) == "streets":
			meshes.append(mesh)
	var rows := []
	for pixel: Vector2 in PIXELS:
		var dir := (forward+right*((pixel.x+0.5-640.0)*scale)+up*((360.0-pixel.y-0.5)*scale)).normalized()
		var layers := []
		for mesh: MeshInstance3D in meshes:
			var inv := mesh.global_transform.affine_inverse()
			var local_eye := inv*eye
			var local_dir := inv.basis*dir
			if not mesh.mesh.get_aabb().intersects_ray(local_eye,local_dir):
				continue
			var faces: PackedVector3Array = mesh.mesh.get_faces()
			var arrays: Array = mesh.mesh.surface_get_arrays(0)
			var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR] if arrays[Mesh.ARRAY_COLOR] is PackedColorArray else PackedColorArray()
			var uv2s: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV2] if arrays[Mesh.ARRAY_TEX_UV2] is PackedVector2Array else PackedVector2Array()
			var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] is PackedInt32Array else PackedInt32Array()
			for i in range(0,faces.size()-2,3):
				var distance := _ray_triangle(local_eye,local_dir,faces[i],faces[i+1],faces[i+2])
				if not is_finite(distance):
					continue
				var ia: int = indices[i] if not indices.is_empty() else i
				var kind_i := roundi(colors[ia].a*255.0) if ia < colors.size() else -1
				var a: Vector3 = mesh.global_transform*faces[i]
				var b: Vector3 = mesh.global_transform*faces[i+1]
				var c: Vector3 = mesh.global_transform*faces[i+2]
				layers.append({"mesh":str(mesh.get_path()),"triangle":i/3,
					"kind":world.STREET_KINDS[kind_i] if kind_i >= 0 and kind_i < world.STREET_KINDS.size() else "unknown",
					"world_hit":eye+dir*distance,"distance_m":distance,"vertices":[a,b,c],
					"cross_y":(b-a).cross(c-a).y,"uv2":uv2s[ia] if ia < uv2s.size() else Vector2.INF})
		layers.sort_custom(func(a,b): return a.distance_m < b.distance_m)
		rows.append({"pixel":pixel,"street_layers":layers.slice(0,8),"street_layer_count":layers.size()})
	var result := {"camera_eye":eye,"camera_target":target,"fov_deg":65.0,
		"image_px":[1280,720],"rows":rows,"built_tiles":world._built.size(),
		"builder_sha256":FileAccess.get_sha256("res://world/world_builder.gd"),
		"terrain_sha256":FileAccess.get_sha256("res://world/terrain.gd")}
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--report="):
			var f := FileAccess.open(arg.trim_prefix("--report="),FileAccess.WRITE)
			if f: f.store_string(JSON.stringify(result,"\t"))
	print("MCDOWELL_PIXEL_PROBE rows=%d meshes=%d" % [rows.size(),meshes.size()])
	quit(0)
