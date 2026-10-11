extends SceneTree
# Many disjoint/interior convex obstacles must not change pavement area or UVs.
# Keep the terrain flat to isolate clipping work and fragmentation.
const FIXTURE := preload("res://../tools/check_surface_layers.gd")
func _initialize():
 var builder := "res://world/world_builder.gd"
 var stride := 3
 for arg in OS.get_cmdline_user_args():
  if arg.begins_with("--builder="): builder=arg.trim_prefix("--builder=")
  if arg.begins_with("--stride="): stride=int(arg.trim_prefix("--stride="))
 var w = load(builder).new()
 var terrain := FIXTURE.FlatTerrain.new()
 w.terrain=terrain
 var clips := []
 var removed := 0.0
 # Grid includes obstacles outside the source triangle but inside its AABB.
 for x in range(2,99,stride):
  for z in range(2,99,stride):
   clips.append(PackedVector2Array([Vector2(x,z),Vector2(x+1,z),Vector2(x+1,z+1),Vector2(x,z+1)]))
   if x+z+2<100: removed+=1.0
   elif x+z+2==100: removed+=1.0
   elif x+z==99: removed+=.5
   elif x+z==100: pass
 var a := [Vector2(0,0),0.0,0.0,0.0,0.0]
 var b := [Vector2(100,0),100.0,0.0,0.0,0.0]
 var c := [Vector2(0,100),0.0,100.0,0.0,0.0]
 var st := SurfaceTool.new()
 st.begin(Mesh.PRIMITIVE_TRIANGLES)
 var t0 := Time.get_ticks_usec()
 w._surface_clip_tri(st,a,b,c,.025,clips,true)
 var elapsed := (Time.get_ticks_usec()-t0)/1000.0
 var arrays := st.commit_to_arrays()
 var vertices: PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
 var uv: PackedVector2Array=arrays[Mesh.ARRAY_TEX_UV]
 var area := 0.0
 var untouched := PackedVector2Array([Vector2(0,0),Vector2(10,0),Vector2(0,10)])
 var disjoint := PackedVector2Array([Vector2(8,8),Vector2(9,8),Vector2(8,9)])
 var residue: Array=w._subtract_walk_quad(untouched,disjoint)
 var ok: bool=residue.size()==1 and residue[0]==untouched
 for i in range(0,vertices.size(),3):
  var pa := Vector2(vertices[i].x,vertices[i].z)
  var pb := Vector2(vertices[i+1].x,vertices[i+1].z)
  var pc := Vector2(vertices[i+2].x,vertices[i+2].z)
  area+=absf((pb-pa).cross(pc-pa))*.5
  ok=ok and (vertices[i+1]-vertices[i]).cross(vertices[i+2]-vertices[i]).y<0.0
  for j in 3: ok=ok and uv[i+j].distance_to(Vector2(vertices[i+j].x,vertices[i+j].z))<.0001
 ok=ok and absf(area-(5000.0-removed))<.01
 print("SURFACE_CLIP ","PASS" if ok else "FAIL"," obstacles=",clips.size()," area=",area," expected=",5000.0-removed," triangles=",vertices.size()/3," elapsed_ms=",elapsed)
 w.free();terrain.free()
 quit(0 if ok else 1)
