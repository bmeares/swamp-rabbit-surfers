extends SceneTree
var world: Node3D
func _initialize(): call_deferred("run")
func run():
 world=load("res://world/world_builder.gd").new();root.add_child(world);await process_frame
 world.set_process(false);world.set_physics_process(false);world.pump_budget_ms=10000
 var doc=JSON.parse_string(FileAccess.get_file_as_string("res://../build/b28-qa/jank-city-retest.json"))
 var wanted=["park_1_-28_23"]
 var park5: Array=doc.points.filter(func(p):return p.id.begins_with("park_5_") and p.retest_result=="fall_through")
 
 var records=[]
 for point in doc.points:
  if point.id not in wanted: continue
  var at:=Vector2(point.x,point.z)
  world.terrain.cam.global_position=Vector3(at.x,point.expected_y+2,at.y)
  world.terrain.stream(at);world._stream_glbs([at],-1,-1,true)
  if not world._built.has(world._cell(at)):world._build_tile(world._cell(at))
  world._walk_step(10000);world.update_colliders([world.terrain.cam.global_position])
  for i in 5:await physics_frame
  var holes=[]
  for dx in [-8,-4,0,4,8]:
   for dz in [-8,-4,0,4,8]:
    var v:=Vector3(at.x+dx,0,at.y+dz)
    holes.append({"p":[v.x,v.z],"hole":world.terrain.t3d.data.get_control_hole(v),"data_height":world.terrain.t3d.data.get_height(v)})
  print("HOLE_NEIGHBORS ",JSON.stringify(holes)," falls_transform=",world.falls)
  world.terrain._collide_rebuild()
  for i in 8:await physics_frame
  var surfaces=[]
  for mesh: MeshInstance3D in world.find_children("*","MeshInstance3D",true,false):
   if mesh.mesh==null or not mesh.is_visible_in_tree():continue
   var box: AABB=mesh.global_transform*mesh.get_aabb()
   if at.x<box.position.x-.01 or at.x>box.end.x+.01 or at.y<box.position.z-.01 or at.y>box.end.z+.01:continue
   var faces:PackedVector3Array=mesh.mesh.get_faces()
   for i in range(0,faces.size(),3):
    var a:Vector3=mesh.global_transform*faces[i];var b:Vector3=mesh.global_transform*faces[i+1];var c:Vector3=mesh.global_transform*faces[i+2]
    var normal:Vector3=(b-a).cross(c-a)
    if absf(normal.y)<.00001:continue
    if not Geometry2D.is_point_in_polygon(at,PackedVector2Array([Vector2(a.x,a.z),Vector2(b.x,b.z),Vector2(c.x,c.z)])):continue
    var y:float=a.y-(normal.x*(at.x-a.x)+normal.z*(at.y-a.z))/normal.y
    if absf(y-float(point.expected_y))>15:continue
    surfaces.append({"y":y,"owner":str(mesh.get_path()),"normal_y":normal.normalized().y})
  surfaces.sort_custom(func(a,b):return a.y>b.y)
  var body:=CharacterBody3D.new();var cs:=CollisionShape3D.new();cs.shape=CapsuleShape3D.new();cs.shape.radius=.35;cs.shape.height=1.8;body.add_child(cs);root.add_child(body)
  body.position=Vector3(at.x,point.expected_y+2.9,at.y)
  for i in 240:
   body.velocity=Vector3(0,maxf(-20,body.velocity.y-9.8/60),0);body.move_and_slide();await physics_frame
  var rec={"id":point.id,"xz":[at.x,at.y],"expected_y":point.expected_y,"terrain_y":world.terrain.height(at.x,at.y),"ground_y":world.ground_y(at),"foot_y":body.position.y-.9,"on_floor":body.is_on_floor(),"visible_mesh_surfaces":surfaces,"hole":world.terrain.t3d.data.get_control_hole(Vector3(at.x,0,at.y)),"collider":str(body.get_slide_collision(0).get_collider().get_path()) if body.get_slide_collision_count()>0 else "none"}
  records.append(rec);print("B28_GEOMETRY ",JSON.stringify(rec));body.queue_free()
 FileAccess.open("res://../build/b28-qa/hole-contact.json",FileAccess.WRITE).store_string(JSON.stringify(records,"\t"))
 quit()
