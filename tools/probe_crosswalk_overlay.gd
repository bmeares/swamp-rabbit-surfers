# Read-only P15 surface-order inventory at the fixed Main/Court comparison pose.
# Run from game/ with -- --report=/absolute/path.json on a frozen source.
extends SceneTree

const CENTER := Vector2(149.2, -461.6)
const EYE_XZ := Vector2(171.2, -461.6)
const RADIUS_M := 35.0
const MAX_SITES := 160

func _xz(v: Vector3) -> Vector2:
	return Vector2(v.x, v.z)

func _height_at(face: Dictionary, p: Vector2) -> float:
	var a: Vector3 = face.vertices[0]
	var b: Vector3 = face.vertices[1]
	var c: Vector3 = face.vertices[2]
	var aa := _xz(a)
	var bb := _xz(b)
	var cc := _xz(c)
	var area := (bb-aa).cross(cc-aa)
	if absf(area) < 0.0000001:
		return NAN
	var wb := (p-aa).cross(cc-aa)/area
	var wc := (bb-aa).cross(p-aa)/area
	if wb < -0.000001 or wc < -0.000001 or wb+wc > 1.000001:
		return NAN
	return a.y*(1.0-wb-wc)+b.y*wb+c.y*wc

func _initialize() -> void:
	var world: Node3D = load("res://world/world_builder.gd").new()
	root.add_child(world)
	await process_frame
	var eye := Vector3(EYE_XZ.x, world.ground_y(EYE_XZ)+32.0, EYE_XZ.y)
	var target := Vector3(CENTER.x, world.ground_y(CENTER)+0.2, CENTER.y)
	world.stream([CENTER], -1)
	world.terrain.stream(CENTER)
	world.terrain.cam.global_position = eye
	for frame in 600:
		await process_frame
		if frame > 30 and world.stream_pending() == 0:
			break
	world.update_colliders([eye])
	world.terrain.t3d.get_collision().update(true)
	for frame in 5:
		await physics_frame
	var faces := []
	var kinds := {}
	for node in world.find_children("*", "MeshInstance3D", true, false):
		var mesh: MeshInstance3D = node
		if mesh.mesh == null or not str(mesh.name).begins_with("streets"):
			continue
		var center: Vector3 = mesh.global_transform * mesh.mesh.get_aabb().get_center()
		if _xz(center).distance_to(CENTER) > 130.0:
			continue
		var vertices: PackedVector3Array = mesh.mesh.get_faces()
		var arrays: Array = mesh.mesh.surface_get_arrays(0)
		var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] is PackedInt32Array else PackedInt32Array()
		for i in range(0, vertices.size()-2, 3):
			var a: Vector3 = mesh.global_transform * vertices[i]
			var b: Vector3 = mesh.global_transform * vertices[i+1]
			var c: Vector3 = mesh.global_transform * vertices[i+2]
			var midpoint := (_xz(a)+_xz(b)+_xz(c))/3.0
			if midpoint.distance_to(CENTER) > RADIUS_M:
				continue
			var color_index: int = indices[i] if not indices.is_empty() else i
			var kind_index: int = roundi(colors[color_index].a*255.0) if color_index < colors.size() else -1
			var kind: String = world.STREET_KINDS[kind_index] if kind_index >= 0 and kind_index < world.STREET_KINDS.size() else "unknown"
			faces.append({"mesh":str(mesh.name), "triangle":i/3, "kind":kind, "vertices":[a,b,c], "midpoint":midpoint})
			kinds[kind] = int(kinds.get(kind, 0))+1
	var candidates := []
	for face: Dictionary in faces:
		if face.kind in ["crosswalk", "crosswalk_brick"]:
			candidates.append(face)
	var sites := []
	var stride := maxi(1, ceili(float(candidates.size())/float(MAX_SITES)))
	for ci in range(0, candidates.size(), stride):
		var crosswalk: Dictionary = candidates[ci]
		var p: Vector2 = crosswalk.midpoint
		var layers := []
		for face: Dictionary in faces:
			var y := _height_at(face, p)
			if is_finite(y):
				layers.append({"kind":face.kind,"mesh":face.mesh,"triangle":face.triangle,"y":y})
		layers.sort_custom(func(a,b): return a.y > b.y)
		var cross_y := _height_at(crosswalk, p)
		var highest_other := -INF
		for layer: Dictionary in layers:
			if layer.kind not in ["crosswalk", "crosswalk_brick"]:
				highest_other = maxf(highest_other, layer.y)
		var query := PhysicsRayQueryParameters3D.create(Vector3(p.x,cross_y+3.0,p.y),Vector3(p.x,cross_y-2.0,p.y))
		var hit: Dictionary = root.get_world_3d().direct_space_state.intersect_ray(query)
		sites.append({"xz":p,"crosswalk_kind":crosswalk.kind,"crosswalk_mesh":crosswalk.mesh,
			"crosswalk_triangle":crosswalk.triangle,"crosswalk_y":cross_y,
			"highest_non_crosswalk_y":highest_other if is_finite(highest_other) else null,
			"overlap_delta_m":highest_other-cross_y if is_finite(highest_other) else null,
			"top_layers":layers.slice(0,6),
			"first_hit_owner":str(hit.collider.name) if hit.get("collider") is Node else "none",
			"first_hit_y":hit.position.y if hit else null})
	var buried_1mm := 0
	var buried_5mm := 0
	for site: Dictionary in sites:
		if site.overlap_delta_m is float and site.overlap_delta_m > 0.001:
			buried_1mm += 1
		if site.overlap_delta_m is float and site.overlap_delta_m > 0.005:
			buried_5mm += 1
	var result := {"pose":{"eye":eye,"target":target,"fov_deg":50.0,"image_px":[1280,720],"season":"fall","time":12.5},
		"center":CENTER,"radius_m":RADIUS_M,"candidate_crosswalk_faces":candidates.size(),
		"sampled_sites":sites.size(),"buried_gt_1mm":buried_1mm,"buried_gt_5mm":buried_5mm,
		"nearby_face_kinds":kinds,"sites":sites,"builder_sha256":FileAccess.get_sha256("res://world/world_builder.gd")}
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--report="):
			var file := FileAccess.open(arg.trim_prefix("--report="),FileAccess.WRITE)
			if file: file.store_string(JSON.stringify(result,"\t"))
	print("CROSSWALK_OVERLAY candidates=%d sampled=%d buried_1mm=%d buried_5mm=%d" % [
		candidates.size(), sites.size(), buried_1mm, buried_5mm])
	quit(0)
