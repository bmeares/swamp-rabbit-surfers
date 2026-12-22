extends SceneTree
# Exercise the actual contact/push paths at overlapping XZ on separate decks.
const CONTACT = preload("res://player/vehicle_contact.gd")
class Rider extends CharacterBody3D:
 var party_stats:={}
 var parked:=false
 var mode:="walk"
 var on_roof:=false
 var knock_t:=0.0
 var knocks:=0
 func knock(_push:Vector2,_side:float): knocks+=1
class Traffic extends Node3D:
 var cars:=[]
 func contact_bounds(car:Dictionary)->Vector3:
  return load("res://crowd/traffic.gd").contact_bounds(car)
 var held:=0
 func _gy(car:Dictionary,_threshold:float)->float:return car.gy
 func player_down(_xz:Vector2,_seconds:float,_y:float):held+=1
var failures:=0
func check(ok:bool,label:String):
 print("BRIDGE_CONTACT ","PASS " if ok else "FAIL ",label)
 if not ok:failures+=1
func _initialize():call_deferred("run")
func run():
 var crowd:=root.get_node("Crowd")
 var traffic:=Traffic.new()
 root.add_child(traffic)
 crowd.traffic=traffic
 var rider:=Rider.new()
 root.add_child(rider)
 var contact=CONTACT.new(rider)
 var car:Dictionary={"id":123,"dead":false,"xz":Vector2.ZERO,"yaw":0.0,"v":5.0,"gy":10.0}
 traffic.cars=[car]
 for mode in ["walk","bike"]:
  rider.mode=mode
  for feet in [0.0,10.0,20.0]:
   car.v=5.0
   rider.position=Vector3(0,feet,-2.5)
   rider.velocity=Vector3.ZERO
   contact.cooldown=0.0
   contact._list_frame=-1
   contact.carry(.016)
   var knocks:=rider.knocks
   contact.after_move(.016)
   var same:bool=feet==10.0
   check((rider.knocks>knocks)==same,"%s at %.0f m: only the car's deck can knock"%[mode,feet])
   var pushed:Vector2=crowd.push_out(Vector2(0,-2.5),.35,feet)
   check((pushed.length()>0)==same,"%s at %.0f m: only the car's deck can push"%[mode,feet])
 check(traffic.held==2,"separate decks never trigger a traffic hold")
 rider.mode="walk"
 var roof:float=car.gy+traffic.contact_bounds(car).y
 rider.position=Vector3(0,roof+.15,0)
 rider.velocity=Vector3(0,-1,0)
 contact._list_frame=-1
 contact.carry(.016)
 rider.position.y=roof-.04
 contact.after_move(.016)
 check(rider.on_roof and is_equal_approx(rider.position.y,roof),"falling onto a vehicle still lands on its roof")
 traffic.cars=[]
 var trolley:=Node3D.new()
 var body:=Node3D.new()
 root.add_child(body)
 body.position.y=10
 trolley.set_script(load("res://crowd/trolley.gd"))
 root.add_child(trolley)
 trolley.t={"xz":Vector2.ZERO,"node":body}
 crowd.trolley=trolley
 for feet in [0.0,10.0,20.0]:
  check((crowd.push_out(Vector2.ZERO,.35,feet).length()>0)==(feet==10.0),"trolley push respects deck at %.0f m"%feet)
 crowd.trolley=null
 crowd.traffic=null
 rider.free()
 traffic.free()
 trolley.free()
 body.free()
 quit(1 if failures else 0)
