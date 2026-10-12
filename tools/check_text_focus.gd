extends SceneTree
func _initialize(): call_deferred("run")
func run():
 var env: Node3D=load("res://world/env.gd").new()
 root.add_child(env)
 env.set_process(false)
 var fails:=0
 for tier in ["Basic","Low","High","Ultra"]:
  for renderer in ["mobile","forward_plus"]:
   env.apply(tier,renderer)
   var attrs: CameraAttributesPractical=env.world_env.camera_attributes
   var ok:=not attrs.dof_blur_far_enabled and not attrs.dof_blur_near_enabled and is_zero_approx(attrs.dof_blur_amount)
   print("TEXT_FOCUS ","PASS " if ok else "FAIL ",tier," ",renderer)
   if not ok: fails+=1
 env.free()
 quit(0 if fails==0 else 1)
