extends SceneTree
# Property checks of parking cell fitting: coverage, world UVs and physical
# terrain error, across deterministic saddles and triangles crossing grid lines.
const FIXTURE := preload("res://../tools/check_surface_layers.gd")
class SaddleTerrain extends FIXTURE.FlatTerrain:
 var amplitude := 0.0
 func vertex(x: float,z: float) -> float: return amplitude*sin(x*.71+z*.37)
func _initialize():
 var builder := "res://world/world_builder.gd"
 for arg in OS.get_cmdline_user_args():
  if arg.begins_with("--builder="): builder=arg.trim_prefix("--builder=")
 var w = load(builder).new()
 var terrain := SaddleTerrain.new()
 w.terrain=terrain
 var rng := RandomNumberGenerator.new()
 rng.seed=5262
 var ok := true
 var worst := 0.0
 var triangles := 0
 var t0 := Time.get_ticks_usec()
 var sliced := "--sliced" in OS.get_cmdline_user_args()
 var slices := 0
 for test in 42:
  terrain.amplitude=[0.0,.01,.08][test%3]
  var base := Vector2(rng.randf_range(-20,20),rng.randf_range(-20,20))
  var pa := base
  var pb := base+Vector2(rng.randf_range(8,28),rng.randf_range(-4,4))
  var pc := base+Vector2(rng.randf_range(-4,4),rng.randf_range(8,28))
  if test>=40:
   terrain.amplitude=0.0 if test==40 else .08
   pa=Vector2(-100,-100);pb=Vector2(200,-100);pc=Vector2(-100,200)
  var st := SurfaceTool.new()
  st.begin(Mesh.PRIMITIVE_TRIANGLES)
  var records := [[pa,pa.x,pa.y,0.0,0.0],[pb,pb.x,pb.y,0.0,0.0],[pc,pc.x,pc.y,0.0,0.0]]
  var emit_t0 := Time.get_ticks_usec()
  if sliced:
   var pending: Array=w._parking_emit(st,records,w.PARKING_LIFT,[],[],Time.get_ticks_usec()+1000)
   while not pending.is_empty():
    slices+=1
    pending=w._parking_emit(st,records,w.PARKING_LIFT,[],pending,Time.get_ticks_usec()+1000)
  else:
   w._tri_terrain_grid(st,records[0],records[1],records[2],w.PARKING_LIFT,false,false,true)
  var emit_ms := (Time.get_ticks_usec()-emit_t0)/1000.0
  var arrays := st.commit_to_arrays()
  var v: PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
  var uv: PackedVector2Array=arrays[Mesh.ARRAY_TEX_UV]
  triangles+=v.size()/3
  if test>=40: print("PARKING_FIT BENCH amplitude=",terrain.amplitude," emit_ms=",emit_ms," triangles=",v.size()/3)
  var area := 0.0
  for i in range(0,v.size(),3):
   area+=absf(Vector2(v[i+1].x-v[i].x,v[i+1].z-v[i].z).cross(Vector2(v[i+2].x-v[i].x,v[i+2].z-v[i].z)))*.5
   for j in 3: ok=ok and uv[i+j].distance_to(Vector2(v[i+j].x,v[i+j].z))<.0002
  var expected := absf((pb-pa).cross(pc-pa))*.5
  ok=ok and absf(area-expected)<maxf(.002,expected*.00001)
  for sample in 30:
   var u := rng.randf()
   var z := rng.randf()*(1-u)
   var p := pa+(pb-pa)*u+(pc-pa)*z
   var covered := false
   for i in range(0,v.size(),3):
    var a := Vector2(v[i].x,v[i].z)
    var b := Vector2(v[i+1].x,v[i+1].z)
    var c := Vector2(v[i+2].x,v[i+2].z)
    var d := (b-a).cross(c-a)
    if absf(d)<.0002: continue
    var q := (p-a).cross(c-a)/d
    var r := (b-a).cross(p-a)/d
    if q < -.00001 or r < -.00001 or q+r>1.00001: continue
    var error := absf(v[i].y+(v[i+1].y-v[i].y)*q+(v[i+2].y-v[i].y)*r-terrain.height(p.x,p.y)-w.PARKING_LIFT)
    worst=maxf(worst,error)
    ok=ok and error<=.01802
    covered=true
    break
   ok=ok and covered
 ok=ok and (not sliced or slices>0)
 print("PARKING_FIT ","PASS" if ok else "FAIL"," cases=42 sliced=",sliced," yields=",slices," sampled_error=",worst," triangles=",triangles," elapsed_ms=",(Time.get_ticks_usec()-t0)/1000.0)
 w.free();terrain.free()
 quit(0 if ok else 1)
