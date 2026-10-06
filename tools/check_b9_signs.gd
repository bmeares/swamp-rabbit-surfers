extends SceneTree
func _initialize():call_deferred("run")
func run():
 var w:Node3D=load("res://world/world_builder.gd").new()
 w.set_process(false)
 # Exercise the real emitter without constructing the entire city.
 w._main_signal_specs={Vector2i.ZERO:[[Transform3D.IDENTITY,"Main Street"]]}
 w._main_signal_emit(Vector2i.ZERO)
 var signal_root=w.tiles[Vector2i.ZERO].get_child(0)
 var labels:=[]
 for child in signal_root.get_children():
  if child is Label3D:labels.append(child)
 assert(labels.size()==2)
 for label in labels:
  var facing:Vector3=label.transform.basis.z
  assert(facing.z*label.position.z>0,"Lettering must face out of the sign board")
  assert(not label.double_sided,"Backside must never mirror the text")
  assert(label.font_size==32 and label.text=="Main Street")
 print("B9_SIGNS PASS two outward readable faces")
 w.free();quit()
