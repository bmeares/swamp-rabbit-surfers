extends SceneTree
const SERVICE=preload("res://party/freeplay_toys.gd")
var fails:=0
class MatchStub extends Node:
 var on:=false
 func engaged() -> bool: return on
class Host extends Node3D:
 var world_ready:=true
 var party_session:=false
 var begin_pending:=false
 var travel_pending:=false
 var free_mode:=true
 var msg:=""
 var players:=Node3D.new()
 var party:=MatchStub.new()
 func _ready(): add_child(players); add_child(party)
 func me() -> Node: return players.get_node_or_null("1")
 func free_play() -> bool: return free_mode
 func competitive_party() -> Node: return party
 func local_riders() -> Array: return players.get_children()
 func ground(at: Vector2,_under:=false) -> Vector3: return Vector3(at.x,0,at.y)
class Rider extends CharacterBody3D:
 var coop_index:=0
 var parked:=false
 var indoors:=false
 var mode:="bike"
 var knock_t:=0.0
 var speed:=0.0
 var visual: Node3D
 var hits:=0
 func _init():
  var shape:=CollisionShape3D.new(); shape.shape=CapsuleShape3D.new(); shape.position.y=1; add_child(shape)
 func _ijp(_action: String) -> bool: return false
 func party_fire_pressed() -> bool: return false
 func knock(push: Vector2): hits+=1; knock_t=1; velocity=Vector3(push.x,0,push.y)
func check(ok: bool,label: String):
 print("FREEPLAY_TOYS ","PASS " if ok else "FAIL ",label)
 if not ok: fails+=1
func _initialize(): call_deferred("run")
func run():
 for child in root.get_children(): child.process_mode=Node.PROCESS_MODE_DISABLED
 var host:=Host.new(); root.add_child(host); current_scene=host
 var a:=Rider.new(); a.name="1"; host.players.add_child(a)
 var b:=Rider.new(); b.name="2"; b.coop_index=2; host.players.add_child(b)
 var service:=SERVICE.new(); service.main=host; host.add_child(service); service.set_physics_process(false)
 service._build()
 check(service.stations.size()==15,"three public toy stations have weapons, surprises and returns")
 a.position=service.stations[0].at
 for i in 8: service._physics_process(.1)
 check(service.inventory.is_empty(),"standing at a rack takes nothing by itself")
 a.speed=9.0
 check(not service.use(a) and service.inventory.is_empty(),"Use stays the bell for a rider who is passing")
 a.speed=0.0
 check(service.use(a) and service.inventory.get("1",{}).get("weapon","")=="foam","Use at the rack borrows the foam toy")
 service.clock=2
 check(service.use(a) and service.inventory["1"].weapon=="","Use at the same rack gives it back, a double press swaps nothing")
 service.clock=3
 service.use(a)
 service.clock=4
 a.position=service.stations[3].at
 check(service.use(a) and service.inventory["1"].item!="" and service.inventory["1"].weapon=="foam","Use at the picnic table takes a surprise and keeps the toy")
 var collected: String=service.inventory["1"].item
 service.clock=6
 check(not service.use(a) and service.inventory["1"].item==collected,"a held surprise stays until it is used")
 service.inventory["1"].item=""
 service.pickup_cooldowns["1"]=service.clock+3
 check(not service.use(a),"the table takes a moment to refill")
 service.clock=10
 a.position=service.stations[1].at
 check(service.use(a) and service.inventory["1"].weapon=="paint","another rack swaps the toy")
 a.position=service.stations[1].at+Vector3.RIGHT*(service.BACK_M-1.0)
 service._return_strays(service._riders())
 check(service.inventory["1"].weapon=="paint","the toy may be carried round the lawn")
 a.position=service.stations[1].at+Vector3.RIGHT*(service.BACK_M+1.0)
 service._return_strays(service._riders())
 check(service.inventory["1"].weapon=="" and host.msg.contains("back on its stand"),"ridden far away, it goes back to its stand by itself")
 service.inventory["1"].weapon="paint"
 service.cooldowns.clear()
 a.position=Vector3.ZERO; b.position=Vector3(0,0,-6)
 service.clock=1
 service._action("1","use")
 check(service.shots.size()==1,"equipped toy emits authoritative projectile")
 service._tick_shots(.22,service._riders())
 check(b.hits==1,"swept toy projectile bonks another player")
 service._hit("local2",Vector2.RIGHT*8)
 check(b.hits==1,"post-hit immunity prevents repeated knockdown")
 service.clock=4
 service.inventory["1"].item="bubble"
 service._action("1","use")
 var hits:=a.hits
 service._hit("1",Vector2.RIGHT*8)
 check(a.hits==hits and float(service.shields["1"])>service.clock,"bubble item blocks a bonk")
 service.clock=5
 service.inventory["1"].item="tailwind"
 service._action("1","use")
 var normal={"speed":14.0,"accel":18.0,"turn":120.0}
 check(service.drive_config(a,normal).speed>normal.speed,"tailwind increases actual drive settings")
 service.clock=11
 check(service.drive_config(a,normal)==normal,"temporary speed returns to baseline")
 service.inventory["1"].item="spring"
 service._action("1","use")
 check(a.velocity.y==9.0,"spring gives the owner a harmless upward bounce")
 service.clock=12
 a.position=service.stations[4].at
 service._action("1","borrow")
 check(not service.inventory.has("1"),"return rack puts borrowed toys away")
 host.party.on=true
 service._action("1","borrow")
 check(not service.available() and service.inventory.is_empty(),"Party suspends Free Play items")
 host.party.on=false; host.free_mode=false
 check(not service.available(),"Story mode does not enable playground combat")
 host.free_mode=true
 service.clock=100
 service.sync_inventory({"1":{"weapon":"foam","item":""}},{"1":25.0},{"1":27.0},20.0)
 check(service.boosts["1"]==105.0 and service.shields["1"]==107.0,"network buffs convert host expiry to local clock")
 host.free_mode=false
 service._physics_process(.01)
 check(service.inventory.is_empty() and service.stations.is_empty(),"leaving Free Play removes toys and session inventory")
 host.free()
 print("FREEPLAY_TOYS DONE failures=",fails)
 quit(0 if fails==0 else 1)
