extends SceneTree
func _initialize():call_deferred("run")
func run():
 var w:Node3D=load("res://world/world_builder.gd").new();w.force_quality="Basic";root.add_child(w)
 await process_frame
 var b:Node3D=w.landmarks.unity_park_bridge_west
 var centre:=Vector2(b.position.x,b.position.z)
 w.stream([centre],-1)
 for i in 4:await physics_frame
 var shape:=CapsuleShape3D.new();shape.radius=.34;shape.height=1.8
 var errors:=[];var samples:=0
 var data:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://data/world.json"))
 for line in data.trail:
  for i in line.size()-1:
   var a:=Vector2(line[i][0],line[i][1]);var z:=Vector2(line[i+1][0],line[i+1][1])
   if centre.distance_to(Geometry2D.get_closest_point_to_segment(centre,a,z))>34:continue
   for j in int(a.distance_to(z))+1:
    var p:=a.lerp(z,float(j)/maxf(1.,a.distance_to(z)))
    if p.distance_to(centre)>34:continue
    var y:float=w.ground_y(p)
    var query:=PhysicsShapeQueryParameters3D.new();query.shape=shape;query.collision_mask=1
    query.transform=Transform3D(Basis(),Vector3(p.x,y+1.02,p.y))
    var hits:=root.world_3d.direct_space_state.intersect_shape(query,8)
    samples+=1
    if not hits.is_empty():
     var names:=[]
     for hit in hits:names.append(str(hit.collider.get_path()))
     errors.append({"at":[p.x,y,p.y],"local":b.to_local(Vector3(p.x,y,p.y)),"bodies":names})
 print("B9_SPINKS ",JSON.stringify({"samples":samples,"blocked":errors}))
 quit(int(not errors.is_empty()))
