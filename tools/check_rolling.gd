extends SceneTree
const Rolling=preload("res://player/rolling.gd")
var failures:=0
func _initialize(): call_deferred("run")
func check(ok: bool,label: String):
 print("ROLLING ","PASS " if ok else "FAIL ",label)
 if not ok: failures+=1
func simulate(start: float,input: float,normal: Vector3,seconds: float,rate:=60) -> float:
 var speed:=start
 for i in int(seconds*rate): speed=Rolling.step(speed,input,14,22,normal,Vector3.FORWARD,1.0/rate)
 return speed
func run():
 var downhill:=Vector3(0,cos(.25),-sin(.25))
 var uphill:=Vector3(0,cos(.25),sin(.25))
 var coast:=simulate(10,0,Vector3.UP,2)
 check(coast>5.5 and coast<7,"bike release sheds speed without abruptly stopping")
 check(simulate(10,0,Vector3.UP,8)<.1,"released bike settles instead of drifting across the arena")
 var board:=10.0
 for i in 120: board=Rolling.step(board,0,11,5,Vector3.UP,Vector3.FORWARD,1.0/60,"longboard")
 check(board>8 and board<9,"longboard retains its distinct longer glide")
 check(simulate(10,0,downhill,2)>10,"downhill gravity accelerates an unpowered rider")
 check(simulate(10,0,uphill,2)<coast-2,"uphill consumes momentum")
 check(absf(simulate(0,0,Vector3.UP,5))<.01,"stationary flat-ground rider stays still")
 check(simulate(0,0,downhill,2)>1,"steeper downhill can roll from rest")
 check(simulate(14,-1,downhill,.35)<1,"pull-back brakes decisively even downhill")
 check(simulate(0,1,Vector3.UP,2)>13.9,"powered flat acceleration still reaches normal top speed")
 check(simulate(14,1,downhill,30)<18,"downhill top speed remains bounded")
 check(simulate(30,0,downhill,.016)>29,"landing or item momentum is eased rather than clipped")
 check(absf(simulate(10,0,downhill,2,30)-simulate(10,0,downhill,2,120))<.1,"coasting is consistent across frame rates")
 check(not Rolling.board_push(.2,0,6,11) and not Rolling.board_push(.2,1,11,11),"no skateboard kicking while coasting or at cruise")
 check(Rolling.board_push(.2,1,6,11) and not Rolling.board_push(1,1,6,11),"skateboard alternates a short push with a long glide")
 # Exercise the production longitudinal model against an actual physics slope.
 var floor:=StaticBody3D.new(); var shape:=CollisionShape3D.new(); var box:=BoxShape3D.new()
 box.size=Vector3(100,1,100); shape.shape=box; floor.add_child(shape); floor.rotation.x=-.25; root.add_child(floor)
 var rider:=CharacterBody3D.new(); var capsule:=CollisionShape3D.new(); var cs:=CapsuleShape3D.new()
 cs.radius=.35; cs.height=1.4; capsule.shape=cs; rider.add_child(capsule); rider.position=Vector3(0,2,0); root.add_child(rider)
 rider.floor_snap_length=.5
 for i in 45:
  await physics_frame
  rider.velocity.y-=9.8/60; rider.move_and_slide()
 check(rider.is_on_floor(),"real collider establishes sloped floor contact")
 var contact:=rider.get_floor_normal(); var speed:=5.0; var start:=rider.position
 for i in 60:
  await physics_frame
  speed=Rolling.step(speed,0,14,22,rider.get_floor_normal(),Vector3.FORWARD,1.0/60)
  rider.velocity=Vector3(0,rider.velocity.y-9.8/60,-speed); rider.move_and_slide()
 check(contact.z<-.2 and rider.position.z<start.z-4 and speed>5,"real downhill contact normal accelerates coasting travel")
 rider.free(); floor.free()
 print("ROLLING DONE failures=",failures); quit(1 if failures else 0)
