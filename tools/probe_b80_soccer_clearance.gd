extends SceneTree
func _initialize(): call_deferred("run")
func run():
 load("res://world/env.gd").save_quality("Basic")
 var main=load("res://main.tscn").instantiate(); root.add_child(main); current_scene=main; await process_frame; main._offline(); await process_frame
 if main.menus.title_ui: main.menus.hide_title()
 main.set_physics_process(false); main.me().set_physics_process(false)
 var world: Node=main.get_node("World"); var focus:=Vector2(-1030,-880); main.me().position=main.ground(focus)+Vector3.UP*2
 for i in 20: world.terrain.stream(focus); world.stream([focus],1); await physics_frame
 var focuses: Array=[]
 for x in range(-1160,-899,32):
  for z in range(-1000,-779,32): focuses.append(main.ground(Vector2(x,z)))
 world.update_colliders(focuses)
 for i in 6: await physics_frame
 var capsule:=CapsuleShape3D.new(); capsule.radius=.45; capsule.height=1.8
 var grid: Dictionary={}; var details: Array=[]
 for x in range(-1160,-899,2):
  for z in range(-1000,-779,2):
   var point:=Vector2i(x,z); var foot: Vector3=main.ground(Vector2(point))
   var query:=PhysicsShapeQueryParameters3D.new(); query.shape=capsule; query.transform=Transform3D(Basis.IDENTITY,foot+Vector3.UP*1.02); query.exclude=[main.me().get_rid()]
   var hits: Array=main.get_world_3d().direct_space_state.intersect_shape(query,4)
   grid[point]={"bad":not hits.is_empty(),"y":foot.y}
   if not hits.is_empty() and x>=-1042 and x<=-968 and z>=-838 and z<=-792:
    for hit in hits:
     var body: CollisionObject3D=hit.collider; var owner: int=body.shape_find_owner(hit.shape); var shape_node: Node=body.shape_owner_get_owner(owner)
     details.append({"at":point,"body":str(body.get_path()),"shape":str(shape_node.get("shape")),"shape_at":shape_node.global_position if shape_node is Node3D else Vector3.ZERO})
 var source: Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://data/places.json")); var park:=PackedVector2Array()
 for row in source.parks:
  if row.name=="Unity Park":
   for p in row.rings[0]: park.append(Vector2(p[0],p[1]))
 var choices: Array=[]
 for x in range(-1120,-939,4):
  for z in range(-972,-803,4):
   var center:=Vector2(x,z)
   if not [center+Vector2(-36,-22),center+Vector2(36,-22),center+Vector2(-36,22),center+Vector2(36,22)].all(func(at): return Geometry2D.is_point_in_polygon(at,park)): continue
   var bad:=0; var low:=INF; var high:=-INF
   for dx in range(-36,37,2):
    for dz in range(-22,23,2):
     var cell: Dictionary=grid.get(Vector2i(x+dx,z+dz),{"bad":true,"y":0})
     if cell.bad: bad+=1
     low=minf(low,float(cell.y)); high=maxf(high,float(cell.y))
   if bad<=1: choices.append({"at":center,"bad":bad,"grade":high-low,"distance":center.distance_to(Vector2(-1088.7,-736.1))})
 choices.sort_custom(func(a,b):
  if a.bad!=b.bad: return a.bad<b.bad
  if a.grade<=1.4 and b.grade<=1.4: return a.distance<b.distance
  return a.grade<b.grade)
 print("SOCCER_CLEARANCE_OBSTACLES ",details)
 for choice in choices.slice(0,15): print("SOCCER_CLEARANCE_BEST ",choice)
 main.queue_free(); await process_frame; quit()
