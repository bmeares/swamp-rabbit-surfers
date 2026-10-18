extends RefCounted
# Separate the rider's central body from limbs without changing any vertices,
# weights or materials. Per-camera layers hide the neck/back from its owner;
# other cameras and shadow passes retain the complete animated rider.
const CENTRAL := ["hips","spine","neck","head"]
static var _cache := {}

static func prepare(mi: MeshInstance3D) -> MeshInstance3D:
	if mi.has_meta("first_person_split") or mi.skin==null or not mi.mesh is ArrayMesh: return null
	var central := []
	for index in mi.skin.get_bind_count():
		if str(mi.skin.get_bind_name(index)) in CENTRAL: central.append(index)
	if central.is_empty(): return null
	var source: ArrayMesh=mi.mesh
	var key:=str(source.get_instance_id())+":"+str(central)
	if not _cache.has(key): _cache[key]=_split(source,central)
	var split: Array=_cache[key]
	if split.is_empty(): return null
	var materials := []
	for index in source.get_surface_count(): materials.append(mi.get_active_material(index))
	var cover:=mi.duplicate(0) as MeshInstance3D
	cover.name="first_person_cover"
	cover.mesh=split[1]
	for index in split[3].size(): cover.set_surface_override_material(index,materials[split[3][index]])
	mi.mesh=split[0]
	for index in split[2].size(): mi.set_surface_override_material(index,materials[split[2][index]])
	mi.set_meta("first_person_split",true)
	mi.get_parent().add_child(cover)
	return cover

static func _split(source: ArrayMesh, central: Array) -> Array:
	var limbs:=ArrayMesh.new()
	var cover:=ArrayMesh.new()
	var limb_surfaces:=[]
	var cover_surfaces:=[]
	for surface in source.get_surface_count():
		if source.surface_get_primitive_type(surface)!=Mesh.PRIMITIVE_TRIANGLES: return []
		var arrays:=source.surface_get_arrays(surface)
		var vertices: PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
		var bones: PackedInt32Array=arrays[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array=arrays[Mesh.ARRAY_WEIGHTS]
		if vertices.is_empty() or bones.is_empty() or weights.is_empty(): return []
		var stride:=bones.size()/vertices.size()
		var hidden:=PackedByteArray()
		hidden.resize(vertices.size())
		for vertex in vertices.size():
			var amount:=0.0
			for influence in stride:
				var at:=vertex*stride+influence
				if bones[at] in central: amount+=weights[at]
			hidden[vertex]=int(amount>=.75)
		var indices: PackedInt32Array=arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX]!=null else PackedInt32Array()
		if indices.is_empty():
			for vertex in vertices.size(): indices.append(vertex)
		var visible_indices:=PackedInt32Array()
		var hidden_indices:=PackedInt32Array()
		for triangle in range(0,indices.size(),3):
			var a:=indices[triangle]
			var b:=indices[triangle+1]
			var c:=indices[triangle+2]
			if hidden[a] and hidden[b] and hidden[c]: hidden_indices.append_array([a,b,c])
			else: visible_indices.append_array([a,b,c])
		var flags:=Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS if stride==8 else 0
		if not visible_indices.is_empty():
			var visible_arrays:=arrays.duplicate()
			visible_arrays[Mesh.ARRAY_INDEX]=visible_indices
			limbs.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,visible_arrays,[],{},flags)
			limb_surfaces.append(surface)
		if not hidden_indices.is_empty():
			var hidden_arrays:=arrays.duplicate()
			hidden_arrays[Mesh.ARRAY_INDEX]=hidden_indices
			cover.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,hidden_arrays,[],{},flags)
			cover_surfaces.append(surface)
	if cover.get_surface_count()==0: return []
	return [limbs,cover,limb_surfaces,cover_surfaces,source]
