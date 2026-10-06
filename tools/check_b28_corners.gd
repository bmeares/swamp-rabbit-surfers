extends SceneTree
var failures: Array[String]=[]
func check(ok:bool,label:String):
 if not ok:failures.append(label);push_error(label)
func _initialize():call_deferred("run")
func run():
 var w=load("res://world/world_builder.gd").new();root.add_child(w);await process_frame
 w.set_process(false);w.pump_budget_ms=10000
 var districts=w.find_children("*","FallsDistrict",true,false)
 var district:Node3D=null
 for child in w.get_children():
  if child.get_script()==load("res://world/falls_district.gd"):district=child
 check(district!=null,"Falls district exists")
 if district==null:quit(1);return
 var bank: MeshInstance3D=district.get_node("planted_bank_perimeter")
 var faces:PackedVector3Array=bank.mesh.get_faces()
 var samples:=0;var max_gap:=0.0;var capsule_count:=0
 for sx in [-1.0,1.0]:
  for sz in [-1.0,1.0]:
   var centre:Vector3=district._perimeter_corner(sx,sz,2,2)
   w.terrain.cam.global_position=centre+Vector3.UP*2;w.terrain.stream(Vector2(centre.x,centre.z));w.update_colliders([centre])
   for i in 5:await physics_frame
   for dx in [.1,1.0,2.0,3.0,4.0,5.9]:
    for dz in [.1,1.0,2.0,3.0,4.0,5.9]:
     var point:Vector3=district._perimeter_corner(sx,sz,dx,dz)
     var drawn_y:=mesh_height(bank,faces,Vector2(point.x,point.z))
     check(is_finite(drawn_y),"corner has independently sampled visible triangles")
     point.y=drawn_y
     var ray:=PhysicsRayQueryParameters3D.create(point+Vector3.UP*.03,point-Vector3.UP*.03)
     ray.exclude=[w.terrain.t3d.get_collision().get_rid()]
     var hit=root.get_world_3d().direct_space_state.intersect_ray(ray)
     samples+=1
     check(not hit.is_empty(),"visible corner has support "+str([sx,sz,dx,dz]))
     if hit:
      var gap:float=absf(hit.position.y-point.y);max_gap=maxf(max_gap,gap)
      check(gap<.001,"corner collider follows visible bank "+str([sx,sz,dx,dz,gap]))
   for distance in [0.0,1.0,2.0,3.0,4.0,5.0,6.0]:
    var a:Vector3=district._perimeter_corner(sx,sz,0,distance)
    var b:Vector3=district._perimeter_point(true,sz,40,sx*62,.4+distance/10)
    var c:Vector3=district._perimeter_corner(sx,sz,distance,0)
    var d:Vector3=district._perimeter_point(false,sx,62,sz*40,.4+distance/10)
    check(a.distance_to(b)<.0001 and c.distance_to(d)<.0001,"shared strip seams have no height step "+str([sx,sz,distance]))
   var body:=CharacterBody3D.new();body.floor_snap_length=.5
   var cs:=CollisionShape3D.new();cs.shape=CapsuleShape3D.new();cs.shape.radius=.35;cs.shape.height=1.8;body.add_child(cs);root.add_child(body)
   body.position=centre+Vector3.UP*2
   for i in 120:
    body.velocity=Vector3(0,maxf(-20,body.velocity.y-9.8/60),0);body.move_and_slide();await physics_frame
   check(body.is_on_floor(),"capsule stands on corner "+str([sx,sz,body.position]))
   var gx:float=district._perimeter_corner(sx,sz,2.5,2).y-district._perimeter_corner(sx,sz,1.5,2).y
   var gz:float=district._perimeter_corner(sx,sz,2,2.5).y-district._perimeter_corner(sx,sz,2,1.5).y
   var local_direction:=Vector3(-sx*gx,0,-sz*gz).normalized()
   if local_direction.length()<.1:local_direction=Vector3(sx,0,sz).normalized()
   var direction:Vector3=w.falls.basis*local_direction
   var start:Vector3=body.position
   for i in 90:
    body.velocity=direction*1.5+Vector3.DOWN;body.move_and_slide();await physics_frame
   check((body.position-start).dot(direction)>1.8,"capsule traverses fitted corner "+str([sx,sz,body.position]))
   check(body.is_on_floor(),"capsule stays supported across corner "+str([sx,sz]))
   capsule_count+=1;body.queue_free()
 print("B28_CORNERS ","PASS" if failures.is_empty() else "FAIL"," ray_samples=",samples," capsule_traversals=",capsule_count," max_surface_gap=",max_gap," failures=",failures)
 quit(int(not failures.is_empty()))

func mesh_height(mesh:MeshInstance3D,faces:PackedVector3Array,at:Vector2)->float:
 var top:float=-INF
 for i in range(0,faces.size(),3):
  var a:Vector3=mesh.global_transform*faces[i];var b:Vector3=mesh.global_transform*faces[i+1];var c:Vector3=mesh.global_transform*faces[i+2]
  var den:float=(b.z-c.z)*(a.x-c.x)+(c.x-b.x)*(a.z-c.z)
  if absf(den)<.000001:continue
  var u:float=((b.z-c.z)*(at.x-c.x)+(c.x-b.x)*(at.y-c.z))/den
  var v:float=((c.z-a.z)*(at.x-c.x)+(a.x-c.x)*(at.y-c.z))/den
  var t:float=1-u-v
  if u>=-.00001 and v>=-.00001 and t>=-.00001:top=maxf(top,u*a.y+v*b.y+t*c.y)
 return top
