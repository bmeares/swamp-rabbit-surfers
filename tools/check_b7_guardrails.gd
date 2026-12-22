# Bridge edge collision checks without constructing the surrounding world.
extends SceneTree
func _initialize():call_deferred("run")
func run():
 var w: Node3D=load("res://world/world_builder.gd").new();w.async_boot=true;root.add_child(w)
 var bridge:=Node3D.new();root.add_child(bridge)
 w._span_rails(bridge,{"id":"","span_m":51.0})
 var L: GDScript=w.LIBERTY;var liberty:=Node3D.new();liberty.position=Vector3(0,0,100);root.add_child(liberty);liberty.add_child(L.guards())
 for frame in 2:await physics_frame
 var shape:=CapsuleShape3D.new();shape.radius=.3;shape.height=1.7
 var samples:=0;var failures:=0
 for x in [-23.0,0.0,23.0]:
  for z in [-2.08,0.0,2.08]:
   var q:=PhysicsShapeQueryParameters3D.new();q.shape=shape;q.transform.origin=Vector3(x,.9,z)
   var hit:=root.world_3d.direct_space_state.intersect_shape(q,4)
   if hit.is_empty() != (z==0.0):failures+=1
   samples+=1
 for t in [L.EAST*.9,0.0,L.WEST*.9]:
  for edge in [-1.85,0.0,1.85]:
   var p: Vector3=liberty.position+L.at(t,edge,.95)
   var q:=PhysicsShapeQueryParameters3D.new();q.shape=shape;q.transform.origin=p
   var hit:=root.world_3d.direct_space_state.intersect_shape(q,4)
   if hit.is_empty() != (edge==0.0):failures+=1
   samples+=1
 for point in [liberty.position+L.at(L.EAST+.3/L.RADIUS,0,.95),liberty.position+L.at(L.WEST-.3/L.RADIUS,0,.95)]: # both ends are open
  var q:=PhysicsShapeQueryParameters3D.new();q.shape=shape;q.transform.origin=point
  if not root.world_3d.direct_space_state.intersect_shape(q,4).is_empty():failures+=1
  samples+=1
 print("B7_GUARDRAILS ","PASS" if failures==0 else "FAIL"," samples=",samples," failures=",failures)
 quit(int(failures>0))
