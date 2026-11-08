extends SceneTree
var rows: Array=[]
func _initialize():Engine.physics_ticks_per_second=30;call_deferred("run")
func run():
 for node in root.get_children():node.process_mode=Node.PROCESS_MODE_DISABLED
 var wall:=StaticBody3D.new();var shape:=CollisionShape3D.new();shape.shape=BoxShape3D.new();shape.shape.size=Vector3(12,3,.4);wall.add_child(shape);root.add_child(wall);wall.position=Vector3(0,1.5,-7)
 for i in 4:
  var body:=RigidBody3D.new();body.gravity_scale=0;body.mass=1.3;body.linear_damp=0;body.collision_layer=0 if i%2==0 else 1048576;body.collision_mask=1;body.continuous_cd=i<2;body.max_contacts_reported=4
  var col:=CollisionShape3D.new();col.shape=SphereShape3D.new();col.shape.radius=.17;body.add_child(col);root.add_child(body);body.position=Vector3(i-1.5,1.3,0);body.linear_velocity=Vector3(0,0,-12)
  rows.append({"body":body,"layer":body.collision_layer,"ccd":body.continuous_cd,"minimum_z":0.0,"contacts":0})
 for tick in 60:
  await physics_frame;await create_timer(0).timeout
  for row in rows:
   row.minimum_z=minf(row.minimum_z,row.body.position.z)
   row.contacts+=row.body.get_contact_count()
 for row in rows:row.erase("body")
 print("RAG88_CCD ",JSON.stringify(rows));quit(0)
