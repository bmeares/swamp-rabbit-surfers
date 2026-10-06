extends SceneTree
func _initialize():call_deferred("run")
func run():
 var w: Node3D=load("res://world/world_builder.gd").new()
 w.force_quality="Ultra"
 root.add_child(w)
 await process_frame
 for pose in [{"name":"falls","at":Vector2(-25,45)},{"name":"unity","at":Vector2(-1060,-710)},{"name":"mchan","at":Vector2(-292,911)}]:
  var h:=PackedFloat32Array()
  for j in 326:
   for i in 326:
    var p: Vector2=pose.at-Vector2.ONE*325+Vector2(i,j)*2
    h.append(w.terrain.height(p.x,p.y)-.14)
  var f:=FileAccess.open("res://../build/b7-qa/%s_heights.bin" % pose.name,FileAccess.WRITE)
  f.store_buffer(h.to_byte_array())
  print("B7_HEIGHTS ",pose.name)
 quit()
