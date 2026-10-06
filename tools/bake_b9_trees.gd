extends SceneTree
func _initialize():call_deferred("run")
func run():
 var w:Node3D=load("res://world/world_builder.gd").new();w.force_quality="Ultra";root.add_child(w)
 await process_frame
 var trees:=[];var bad:=[];var checked:=0
 for species in w.nature:
  if not (species.ends_with("young") or species.ends_with("medium") or species.ends_with("mature")):continue
  for xf:Transform3D in w.nature[species]:
   var p:=Vector2(xf.origin.x,xf.origin.z)
   if p.distance_to(Vector2(0,95))<350:
    checked+=1
    if w._tree_on_walk(p):bad.append(p)
   trees.append({"species":species,"p":[xf.origin.x,xf.origin.y,xf.origin.z],"scale":xf.basis.get_scale().x,"yaw":xf.basis.get_euler().y})
 FileAccess.open("res://../build/b9-qa/render_trees.json",FileAccess.WRITE).store_string(JSON.stringify(trees))
 print("B9_TREES checked_falls=",checked," blocked=",bad)
 quit(int(not bad.is_empty()))
