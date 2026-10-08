# South Main Street has a road level above the trail cut. Give only elevated
# carriageway triangles their rendered contact surface; ordinary draped roads
# continue to share Terrain3D collision.
extends RefCounted
const DISTRICT := Rect2(-160, -180, 340, 290)
# b40 HITCH2: the faces are computed from the mesh's surface arrays without a GPU read-back (the commit's arrays, a
# worker for pump commits) and kept on the mesh as meta RAISED, which the tile cache saves with the street mesh; a
# cached street then only builds its shape (install() was 8-17 ms on the Deck for every cached street in the district:
# surface_get_arrays read the mesh back from the GPU, then a GDScript loop over every triangle).
const RAISED := &"raised_faces"
const LIFTED_KINDS := ["main_st", "crosswalk", "crosswalk_brick", "junction", "plaza", "court_brick"]

static func touches(box: AABB) -> bool:
	return DISTRICT.intersects(Rect2(Vector2(box.position.x, box.position.z), Vector2(box.size.x, box.size.z)))

# The elevated carriageway triangles of one surface's arrays. Pure apart from terrain._base_height (an Image read):
# safe on a worker thread.
static func collect(arrays: Array, world) -> PackedVector3Array:
	var faces := PackedVector3Array()
	if arrays.size() != Mesh.ARRAY_MAX or not arrays[Mesh.ARRAY_VERTEX] is PackedVector3Array:
		return faces
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR] if arrays[Mesh.ARRAY_COLOR] is PackedColorArray else PackedColorArray()
	if colors.size() != vertices.size():
		return faces
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] is PackedInt32Array else PackedInt32Array()
	var kinds: Array = world.STREET_KINDS
	var lifted := {}  # kind index -> lifted kind
	for ki in kinds.size():
		if String(kinds[ki]).begins_with("roads_") or kinds[ki] in LIFTED_KINDS:
			lifted[ki] = true
	var terrain = world.terrain
	var count := indices.size() if not indices.is_empty() else vertices.size()
	for i in range(0,count-2,3):
		var a: int = indices[i] if not indices.is_empty() else i
		if not lifted.has(clampi(roundi(colors[a].a*255),0,kinds.size()-1)): continue
		var b: int = indices[i+1] if not indices.is_empty() else i+1
		var c: int = indices[i+2] if not indices.is_empty() else i+2
		var centre := (vertices[a]+vertices[b]+vertices[c])/3.0
		if not DISTRICT.has_point(Vector2(centre.x,centre.z)): continue
		if centre.y-terrain._base_height(centre.x,centre.z) <= .25: continue
		if (vertices[b]-vertices[a]).cross(vertices[c]-vertices[a]).length_squared() < .00000001: continue
		faces.append_array(PackedVector3Array([vertices[a],vertices[b],vertices[c]]))
	return faces

static func install(visual: MeshInstance3D, world: Node3D):
	var mesh: Mesh = visual.mesh
	var faces: PackedVector3Array
	if mesh.has_meta(RAISED):  # a worker (pump commit) or the tile cache made them
		faces = mesh.get_meta(RAISED)
	else:
		if not touches(mesh.get_aabb()):
			mesh.set_meta(RAISED, PackedVector3Array())
			return
		faces = PackedVector3Array()
		var commit_arrays = mesh.get_meta(&"srs_arrays") if mesh.has_meta(&"srs_arrays") else null  # world_builder.SRS_ARRAYS
		for surface in mesh.get_surface_count():
			faces.append_array(collect(commit_arrays if commit_arrays is Array and surface == 0 else mesh.surface_get_arrays(surface), world))
		mesh.set_meta(RAISED, faces)
	if faces.is_empty(): return
	var body := StaticBody3D.new()
	body.name = "raised_carriageway"
	var cs := CollisionShape3D.new()
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(faces)
	shape.backface_collision = true
	cs.shape = shape
	body.add_child(cs)
	visual.add_child(body)
