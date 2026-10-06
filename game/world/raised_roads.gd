# South Main Street has a road level above the trail cut. Give only elevated
# carriageway triangles their rendered contact surface; ordinary draped roads
# continue to share Terrain3D collision.
extends RefCounted
const DISTRICT := Rect2(-160, -180, 340, 290)
static func install(visual: MeshInstance3D, world: Node3D):
 var box := visual.mesh.get_aabb()
 if not DISTRICT.intersects(Rect2(Vector2(box.position.x,box.position.z),Vector2(box.size.x,box.size.z))): return
 var faces := PackedVector3Array()
 for surface in visual.mesh.get_surface_count():
  var arrays := visual.mesh.surface_get_arrays(surface)
  var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
  var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
  if colors.size() != vertices.size(): continue
  var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] is PackedInt32Array else PackedInt32Array()
  var count := indices.size() if not indices.is_empty() else vertices.size()
  for i in range(0,count-2,3):
   var a: int = indices[i] if not indices.is_empty() else i
   var b: int = indices[i+1] if not indices.is_empty() else i+1
   var c: int = indices[i+2] if not indices.is_empty() else i+2
   var kind: String = world.STREET_KINDS[clampi(roundi(colors[a].a*255),0,world.STREET_KINDS.size()-1)]
   if not kind.begins_with("roads_") and kind not in ["main_st","crosswalk","crosswalk_brick","junction","plaza","court_brick"]: continue
   var centre := (vertices[a]+vertices[b]+vertices[c])/3.0
   if not DISTRICT.has_point(Vector2(centre.x,centre.z)): continue
   if centre.y-world.terrain._base_height(centre.x,centre.z) <= .25: continue
   if (vertices[b]-vertices[a]).cross(vertices[c]-vertices[a]).length_squared() < .00000001: continue
   faces.append_array(PackedVector3Array([vertices[a],vertices[b],vertices[c]]))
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
