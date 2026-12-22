extends SceneTree
var fails:=0
class MainStub extends Node3D:
 var party_session:=true
 var world_ready:=false
 var begin_pending:=false
 var SAVE:="user://slot_1.json"
 var save:={}
 var msg:=""
 var env: Node
 func me(): return null
class Interaction extends Node:
 var p: CharacterBody3D
 func ground_y(at: Vector2, top: float) -> float:
  var query:=PhysicsRayQueryParameters3D.create(Vector3(at.x,top,at.y),Vector3(at.x,-3,at.y),1,[p.get_rid()])
  var hit:=p.get_world_3d().direct_space_state.intersect_ray(query)
  return hit.position.y if not hit.is_empty() else -INF
func ok(value: bool, detail: String):
 print("B77_CONTROLS ","PASS " if value else "FAIL ",detail)
 if not value: fails+=1
func _initialize(): call_deferred("run")
func run():
 for child in root.get_children(): child.process_mode=Node.PROCESS_MODE_DISABLED
 var main:=MainStub.new(); root.add_child(main)
 var coop=load("res://coop/coop.gd").new(); coop.main=main; main.add_child(coop)
 coop.set_process(false); coop.set_physics_process(false); coop._claim_host(0)
 var start:=InputEventJoypadButton.new(); start.device=1; start.button_index=JOY_BUTTON_START; start.pressed=true
 coop._input(start)
 ok(coop.members.size()==1 and coop.guest_wardrobe==null,"Start joins Party immediately without a wardrobe detour")
 var member: Dictionary=coop.members[0]
 var appearance: Dictionary=member.appearance.duplicate(true)
 coop._joy_connection_changed(1,false)
 ok(coop.members.size()==1 and member.disconnected,"unplugged controller keeps its seat")
 start.device=7; coop._input(start)
 ok(not member.disconnected and member.device==7 and member.appearance==appearance,"replacement controller reclaims the same rider and appearance")
 var events: Array=InputMap.action_get_events("p2_move_forward")
 ok(not events.is_empty() and events.all(func(event): return event.device==7),"guest controls bind exclusively to the replacement controller")
 coop.leave_all(); main.free()
 var world:=Node3D.new(); root.add_child(world)
 var rider:=CharacterBody3D.new(); world.add_child(rider)
 var ix:=Interaction.new(); ix.p=rider; world.add_child(ix)
 var swim=load("res://../tools/fixtures/b77_swim.gd").new(); swim.ix=ix; world.add_child(swim)
 var bank:=StaticBody3D.new(); var col:=CollisionShape3D.new(); col.shape=BoxShape3D.new(); col.shape.size=Vector3(4,2,8); bank.position=Vector3(4,0,0); bank.add_child(col); world.add_child(bank)
 await physics_frame; await physics_frame
 var swimmer=load("res://interact/swimmer.gd").new(swim,rider)
 var exit: Vector3=swimmer.exit_spot(Vector2.ZERO,0,Vector2.RIGHT)
 ok(exit.is_finite() and exit.x>=2 and exit.x<=3.2 and exit.y>1,"swimmer reaches a dry bank beyond the old 1.6-meter range")
 bank.position.y=4
 await physics_frame; await physics_frame
 ok(swimmer.exit_spot(Vector2.ZERO,0,Vector2.RIGHT)==Vector3.INF,"climb assistance rejects a wall above reach")
 world.free()
 quit(1 if fails else 0)
