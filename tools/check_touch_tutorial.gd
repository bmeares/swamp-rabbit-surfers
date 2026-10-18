extends SceneTree
# Exercise the real Android touch button, player physics and tutorial latch.
class Host extends Node3D:
 var rider: Node
 var menus={"title_ui":null,"pause_ui":null}
 var save={}
 var content=null
 var map=null
 var begin_pending:=false
 var lifestyle=null
 func me(): return rider
var failures:=0
func check(ok: bool, message: String):
 print("TOUCH_TUTORIAL ","PASS " if ok else "FAIL ",message)
 failures+=int(not ok)
func _initialize(): call_deferred("run")
func frames(n: int):
 for i in n: await physics_frame
func run():
 for child in root.get_children(): child.process_mode=Node.PROCESS_MODE_DISABLED
 var host:=Host.new(); root.add_child(host)
 var ground:=StaticBody3D.new(); var shape:=CollisionShape3D.new(); shape.shape=BoxShape3D.new(); shape.shape.size=Vector3(30,1,30); ground.add_child(shape); ground.position.y=-.5; root.add_child(ground)
 var p: Node=load("res://player/player.gd").new(); p.name="1"; host.add_child(p); host.rider=p
 var ob: Node=load("res://ui/onboarding.gd").new(); ob.main=host; host.add_child(ob); ob.auto_check=false
 var touch: Node=load("res://ui/touch_controls.gd").new(); root.add_child(touch)
 root.size=Vector2i(1280,800); touch._layout()
 await frames(20)
 check(p.grounded(),"real rider starts grounded")
 ob.start_tips(); ob.index=1; ob._reset_counters(); ob._gap=0.0; ob._render(); ob.tick(.1)
 check(ob.panel.visible and not ob._jumped,"Jump card is visible and waits for a jump")
 var down:=InputEventScreenTouch.new(); down.index=2; down.pressed=true; down.position=touch.button("jump").c
 touch._unhandled_input(down)
 check(Input.is_action_pressed("jump") and not ob._jumped,"touch sets input state without sending a keyboard action event")
 await frames(3)
 check(not p.grounded() and p.velocity.y>0 and ob._jumped,"actual touch takeoff completes the tutorial action")
 var up:=InputEventScreenTouch.new(); up.index=2; up.position=down.position; touch._unhandled_input(up)
 check(not Input.is_action_pressed("jump"),"touch release clears the action")
 ob.tick(ob.READ_S); check(ob._done_t>0,"Jump card shows its completion tick")
 ob.tick(ob.DONE_S+.1); ob.tick(ob.GAP_S+.1); ob.tick(.1)
 check(ob.index==2 and ob.title.text=="Open the map","tutorial advances to the map")
 ob.index=1; ob._reset_counters(); ob._gap=1.0; ob.tick(.1); ob.jump_taken()
 check(not ob._jumped,"a jump before the card appears cannot complete it")
 ob._gap=0; ob.tick(.1); host.begin_pending=true; ob.jump_taken()
 check(not ob._jumped,"loading cannot complete a tutorial action")
 touch.free(); host.free(); ground.free()
 print("TOUCH_TUTORIAL DONE failures=",failures); quit(1 if failures else 0)
