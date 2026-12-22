extends RefCounted
const Kit = preload("res://content/char_kit.gd")

# Decimate the *dressed* portrait. The same hair, suit and props now survive
# the distance transition. Compact the vertex streams as well as the indices,
# since every referenced vertex still has to be skinned by the GPU.
static func reduce(mesh: ArrayMesh, floor_count: int) -> ArrayMesh:
	var src := ImporterMesh.new()
	src.add_surface(Mesh.PRIMITIVE_TRIANGLES,mesh.surface_get_arrays(0))
	src.generate_lods(25.,60.,[])
	if src.get_surface_lod_count(0)==0: return mesh
	var chosen := 0
	for i in src.get_surface_lod_count(0):
		if src.get_surface_lod_indices(0,i).size()/3<floor_count: break
		chosen = i
	var indices := src.get_surface_lod_indices(0,chosen)
	var data := src.get_surface_arrays(0)
	var compact := {}
	for i in indices.size():
		var old := indices[i]
		if not compact.has(old): compact[old] = compact.size()
		indices[i] = compact[old]
	var reduced := []
	reduced.resize(Mesh.ARRAY_MAX)
	for slot in [Mesh.ARRAY_VERTEX,Mesh.ARRAY_NORMAL,Mesh.ARRAY_COLOR,Mesh.ARRAY_TEX_UV,Mesh.ARRAY_BONES,Mesh.ARRAY_WEIGHTS]:
		var stride := 4 if slot in [Mesh.ARRAY_BONES,Mesh.ARRAY_WEIGHTS] else 1
		var stream = data[slot].slice(0,0)
		stream.resize(compact.size()*stride)
		for old in compact:
			for i in stride: stream[compact[old]*stride+i] = data[slot][old*stride+i]
		reduced[slot] = stream
	reduced[Mesh.ARRAY_INDEX] = indices
	return Kit.mesh_of(reduced)

