# Read-only geometry inventory for the strict Main tile's residual raised-walk edges.
# Run from game/ with -- --report=/absolute/path.json.
extends SceneTree

const IDS := [
	"streets_s4x-18_1_-5_143_4", "streets_s4x-19_1_-5_958_5",
	"streets_s4x-19_1_-5_1464_4", "streets_s4x-20_1_-5_584_3",
	"streets_s4x-20_1_-5_585_4", "streets_s4x-20_1_-5_662_4",
	"streets_s4x-20_1_-5_688_3", "streets_s4x-20_1_-5_1080_4",
	"streets_s4x-20_1_-5_1121_3", "streets_s4x-20_1_-5_1122_4",
	"streets_s4x-20_1_-5_1249_4", "streets_s5x-17_1_-5_904_4",
	"streets_s6x-18_1_-5_1000_3", "streets_s6x-18_1_-5_1011_4",
	"streets_s6x-19_1_-5_1964_5", "streets_s7x-20_1_-5_1061_4",
	"streets_s7x-20_1_-5_1262_4", "streets_s7x-20_1_-5_1508_4"]

func _xz(v: Vector3) -> Vector2:
	return Vector2(v.x,v.z)

func _area2(tri: Array) -> float:
	return absf((_xz(tri[1])-_xz(tri[0])).cross(_xz(tri[2])-_xz(tri[0])))

func _valid_face(tri: Array) -> bool:
	var a := _xz(tri[0])
	var b := _xz(tri[1])
	var c := _xz(tri[2])
	var longest := maxf(a.distance_to(b),maxf(b.distance_to(c),c.distance_to(a)))
	return longest > 0.0 and _area2(tri) >= 0.0002 and _area2(tri)/longest >= 0.001

func _inside(p: Vector2, tri: Array) -> bool:
	var a := _xz(tri[0])
	var b := _xz(tri[1])
	var c := _xz(tri[2])
	var sign := signf((b-a).cross(c-a))
	return sign*(b-a).cross(p-a) >= -0.000001 and sign*(c-b).cross(p-b) >= -0.000001 and sign*(a-c).cross(p-c) >= -0.000001

func _plane_y(tri: Array, p: Vector2) -> float:
	var a := _xz(tri[0])
	var b := _xz(tri[1])
	var c := _xz(tri[2])
	var cr := (b-a).cross(c-a)
	if absf(cr) < 0.0000001:
		return NAN
	var wb := (p-a).cross(c-a)/cr
	var wc := (b-a).cross(p-a)/cr
	return tri[0].y*(1.0-wb-wc)+tri[1].y*wb+tri[2].y*wc

func _flip_candidate(world: Node3D, tri: Array, edge_no: int, other: Array, kind: String) -> Dictionary:
	var a: Vector3 = tri[edge_no]
	var b: Vector3 = tri[(edge_no+1)%3]
	var c: Vector3 = tri[(edge_no+2)%3]
	var ka: String = world._walk_vertex_key(a)
	var kb: String = world._walk_vertex_key(b)
	var kc: String = world._walk_vertex_key(c)
	var keys := []
	for q: Vector3 in other:
		keys.append(world._walk_vertex_key(q))
	var shared := []
	for key: String in [ka,kb,kc]:
		if key in keys:
			shared.append(key)
	var out := {"shared_exact_keys":shared.size(),"shared_boundary":ka in shared and kb in shared}
	if shared.size() != 2 or out.shared_boundary:
		return out
	var d: Vector3 = other[0]
	for q: Vector3 in other:
		if world._walk_vertex_key(q) not in shared:
			d = q
			break
	var pair1 := [a,b,d]
	var pair2 := [b,c,d] if ka in shared else [a,c,d]
	var edge := _xz(b)-_xz(a)
	var inward := Vector2(-edge.y,edge.x).normalized()
	if inward.dot(_xz(c)-(_xz(a)+_xz(b))*0.5) < 0.0:
		inward = -inward
	var inset := (_xz(a)+_xz(b))*0.5+inward*0.02
	var old_area := _area2(tri)+_area2(other)
	var area_error := absf(_area2(pair1)+_area2(pair2)-old_area)
	var mid1 := (_xz(pair1[0])+_xz(pair1[1])+_xz(pair1[2]))/3.0
	var mid2 := (_xz(pair2[0])+_xz(pair2[1])+_xz(pair2[2]))/3.0
	var lift: float = world.Y.sidewalk if kind == "sidewalk" else world.Y.main_walk
	var err1 := absf(_plane_y(pair1,mid1)-(world.surface_y(mid1)+lift))
	var err2 := absf(_plane_y(pair2,mid2)-(world.surface_y(mid2)+lift))
	out.merge({"partner_vertex":d,"inset_in_new_face":_inside(inset,pair1),
		"area_error_m2_twice":area_error,"area_limit_m2_twice":maxf(0.0002,old_area*0.0001),
		"valid_new_faces":[_valid_face(pair1),_valid_face(pair2)],
		"surface_plane_errors_m":[err1,err2],"surface_plane_limit_m":0.05})
	return out

func _initialize() -> void:
	var ids: Array = IDS.duplicate()
	var site_by_id := {}
	var kind_by_id := {}
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--ids-report="):
			var source: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(arg.trim_prefix("--ids-report=")))
			ids.clear()
			for offender: Dictionary in source.get("offenders",[]):
				var id: String = str(offender.get("id",""))
				if id != "" and not site_by_id.has(id):
					ids.append(id)
					site_by_id[id] = Vector2(float(offender.x),float(offender.z))
					kind_by_id[id] = str(offender.type)
	var world: Node3D = load("res://world/world_builder.gd").new()
	root.add_child(world)
	await process_frame
	var key := Vector2i(1,-5)
	if not world._built.has(key):
		world._build_tile(key)
	await physics_frame
	var tile: Node3D = world.tiles[key]
	var by_name := {}
	for node in tile.get_children():
		if node is MeshInstance3D and node.mesh != null:
			by_name[str(node.name)] = node
	var side_faces := PackedVector3Array()
	if by_name.has("kerb_faces") and by_name["kerb_faces"].mesh != null:
		side_faces = by_name["kerb_faces"].mesh.get_faces()
	var rows := []
	for id in ids:
		var parts: PackedStringArray = id.split("_")
		var side := int(parts[-1])-3
		var tri_no := int(parts[-2])
		var name := "_".join(parts.slice(0,parts.size()-2))
		if not by_name.has(name):
			rows.append({"id":id,"error":"mesh_not_built"})
			continue
		var node: MeshInstance3D = by_name[name]
		var faces: PackedVector3Array = node.mesh.get_faces()
		if tri_no*3+2 >= faces.size():
			rows.append({"id":id,"error":"triangle_out_of_range"})
			continue
		var tri := [node.global_transform*faces[tri_no*3],node.global_transform*faces[tri_no*3+1],
			node.global_transform*faces[tri_no*3+2]]
		var a: Vector3 = tri[side]
		var b: Vector3 = tri[(side+1)%3]
		var c: Vector3 = tri[(side+2)%3]
		var p := Vector2(a.x,a.z)
		var q := Vector2(b.x,b.z)
		var mid := (p+q)*0.5
		var related := []
		for other_name in by_name:
			if not other_name.begins_with("streets"):
				continue
			var other: MeshInstance3D = by_name[other_name]
			var ov: PackedVector3Array = other.mesh.get_faces()
			var other_arrays: Array = other.mesh.surface_get_arrays(0)
			var other_colors: PackedColorArray = other_arrays[Mesh.ARRAY_COLOR]
			var other_indices: PackedInt32Array = other_arrays[Mesh.ARRAY_INDEX] if other_arrays[Mesh.ARRAY_INDEX] is PackedInt32Array else PackedInt32Array()
			for oi in ov.size()/3:
				if other_name == name and oi == tri_no:
					continue
				var ot := [other.global_transform*ov[oi*3],other.global_transform*ov[oi*3+1],other.global_transform*ov[oi*3+2]]
				for edge in 3:
					var x := Vector2(ot[edge].x,ot[edge].z)
					var y := Vector2(ot[(edge+1)%3].x,ot[(edge+1)%3].z)
					if mid.distance_to(Geometry2D.get_closest_point_to_segment(mid,x,y)) > 0.03:
						continue
					if absf((ot[edge].y+ot[(edge+1)%3].y)*0.5-(a.y+b.y)*0.5) > 0.05:
						continue
					var color_index: int = other_indices[oi*3] if not other_indices.is_empty() else oi*3
					var kind_index: int = roundi(other_colors[color_index].a*255.0) if color_index < other_colors.size() else -1
					related.append({"mesh":other_name,"tri":oi,"edge":edge,"kind":
						world.STREET_KINDS[kind_index] if kind_index >= 0 and kind_index < world.STREET_KINDS.size() else "unknown",
						"a":ot[edge],"b":ot[(edge+1)%3]})
					if related.size() >= 12:
						break
				if related.size() >= 12:
					break
			if related.size() >= 12:
				break
		var sides := []
		var adjacent_faces := []
		for other_name in by_name:
			if not other_name.begins_with("streets"):
				continue
			var other: MeshInstance3D = by_name[other_name]
			var ov: PackedVector3Array = other.mesh.get_faces()
			var other_arrays: Array = other.mesh.surface_get_arrays(0)
			var other_colors: PackedColorArray = other_arrays[Mesh.ARRAY_COLOR]
			var other_indices: PackedInt32Array = other_arrays[Mesh.ARRAY_INDEX] if other_arrays[Mesh.ARRAY_INDEX] is PackedInt32Array else PackedInt32Array()
			for oi in ov.size()/3:
				if other_name == name and oi == tri_no:
					continue
				var ot := [other.global_transform*ov[oi*3],other.global_transform*ov[oi*3+1],
					other.global_transform*ov[oi*3+2]]
				var matches := 0
				for target_v: Vector3 in tri:
					for other_v: Vector3 in ot:
						if target_v.distance_to(other_v) <= 0.0015:
							matches += 1
							break
				if matches < 2:
					continue
				var color_index: int = other_indices[oi*3] if not other_indices.is_empty() else oi*3
				var kind_index: int = roundi(other_colors[color_index].a*255.0) if color_index < other_colors.size() else -1
				adjacent_faces.append({"mesh":other_name,"tri":oi,"kind":
					world.STREET_KINDS[kind_index] if kind_index >= 0 and kind_index < world.STREET_KINDS.size() else "unknown",
					"vertices":ot})
		for si in side_faces.size()/3:
			var sv := [side_faces[si*3],side_faces[si*3+1],side_faces[si*3+2]]
			var closest := INF
			for edge in 3:
				var sp := Vector2(sv[edge].x,sv[edge].z)
				var sq := Vector2(sv[(edge+1)%3].x,sv[(edge+1)%3].z)
				closest = minf(closest,mid.distance_to(Geometry2D.get_closest_point_to_segment(mid,sp,sq)))
			if closest <= 0.03:
				sides.append({"tri":si,"xz_distance_m":closest,"vertices":sv})
				if sides.size() >= 12:
					break
		var flip_checks := []
		for adjacent: Dictionary in adjacent_faces:
			if adjacent.kind == kind_by_id.get(id,adjacent.kind):
				var check: Dictionary = _flip_candidate(world,tri,side,adjacent.vertices,adjacent.kind)
				check["partner_mesh"] = adjacent.mesh
				check["partner_tri"] = adjacent.tri
				flip_checks.append(check)
		rows.append({"id":id,"site_xz":site_by_id.get(id,mid),"triangle":tri,"edge_length_m":p.distance_to(q),
			"edge_a":a,"edge_b":b,"opposite":c,"nearby_top_edges":related,
			"adjacent_faces":adjacent_faces,"nearby_side_faces":sides,"flip_checks":flip_checks})
	var out := {"builder_sha256":FileAccess.get_sha256("res://world/world_builder.gd"),
		"tile":"1,-5","rows":rows}
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--report="):
			var f := FileAccess.open(arg.trim_prefix("--report="),FileAccess.WRITE)
			if f: f.store_string(JSON.stringify(out,"\t"))
	print("WALK_EDGE_PROBE rows=%d side_faces=%d" % [rows.size(),side_faces.size()/3])
	quit(0)
