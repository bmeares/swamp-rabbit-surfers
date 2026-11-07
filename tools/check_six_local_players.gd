extends SceneTree
# Six synthetic pad devices exercise production join/spawn, Player input helpers,
# camera ownership, split rectangles, HUD pills, carry, leave and online rejection.
# This does not assert six physical controllers or city rendering performance.
var fails := 0
class Host extends Node3D:
 var world_ready := true
 var begin_pending := false
 var party_session := false
 var travel_pending := false
 var freecam := false
 var save := {}
 var SAVE := "user://slot_1.json"
 var msg := ""
 var menus: Node
 var cutscenes: Node
 var map: Control
 var lifestyle: Node
 var content: Node
 var env: Node
 var travel: Control
 var menu: Control
 var shop: Control
 var players := Node3D.new()
 var coop: Node
 func _ready(): players.name="Players"; add_child(players)
 func me(): return players.get_child(0) if players.get_child_count()>0 else null
 func local_riders() -> Array: return players.get_children()+coop.riders() if coop else players.get_children()
 func slots(): return []
 func free_play(): return true
 func _apply_play(p): p.allowed=["walk","bike","trishaw","jetpack"]
 func ground(p: Vector2,_under:=false,_safe:=false,_near:=NAN): return Vector3(p.x,0,p.y)
class Hud extends Node:
 var area := Rect2()
 func set_area(r: Rect2): area=r
func ok(value: bool,label: String):
 print(("PASS " if value else "FAIL ")+label)
 if not value: fails+=1
func _initialize(): call_deferred("run")
func button(device: int,down: bool):
 var e:=InputEventJoypadButton.new()
 e.device=device; e.button_index=JOY_BUTTON_X; e.pressed=down
 Input.parse_input_event(e)
 Input.flush_buffered_events()
func run():
 for node in root.get_children(): node.process_mode=Node.PROCESS_MODE_DISABLED
 var host:=Host.new()
 host.name="Main"
 root.add_child(host)
 var hud:=Hud.new()
 hud.name="HUD"
 host.add_child(hud)
 var player_script=load("res://player/player.gd")
 var p1=player_script.new()
 p1.name="1"
 host.players.add_child(p1)
 p1.process_mode=Node.PROCESS_MODE_DISABLED
 if p1.cam==null:
  p1.cam=Camera3D.new(); p1.add_child(p1.cam); p1.cam.make_current()
 var coop=load("res://coop/coop.gd").new()
 coop.main=host; host.coop=coop; host.add_child(coop)
 coop.set_process(false); coop.set_physics_process(false)
 coop.shared=false
 ok(coop.max_players()==6,"six local seats")
 ok(coop.join(0,0).is_empty(),"player one's pad cannot become another rider")
 for device in range(1,6):
  var m: Dictionary=coop.join(device,0)
  ok(not m.is_empty() and m.index==device+1 and m.rider.input_prefix=="p%d_"%(device+1),"device %d joins rider %d"%[device,device+1])
  if not m.is_empty(): m.rider.process_mode=Node.PROCESS_MODE_DISABLED
 ok(coop.riders().size()==5 and not coop.why_not().is_empty() and coop.join(6,0).is_empty(),"seventh local rider rejected")
 for index in range(2,7):
  var prefix: String="p%d_"%index
  ok(InputMap.has_action(prefix+"jump") and InputMap.has_action(prefix+"use"),"P%d gameplay bindings exist"%index)
  ok(InputMap.action_get_events(prefix+"use").all(func(e): return e.device==index-1 and (e is InputEventJoypadButton or e is InputEventJoypadMotion)),"P%d owns only its device"%index)
 ok(not InputMap.get_actions().any(func(a): return (str(a).begins_with("p5_") and coop._local_action(str(a).trim_prefix("p5_"))) or (str(a).begins_with("p6_") and coop._local_action(str(a).trim_prefix("p6_")))),"no recursively cloned local bindings")
 coop._set_split(true)
 coop._layout()
 coop._sync_views()
 coop._mirror_p1()
 coop._tick_pills()
 await process_frame
 var size: Vector2=root.get_visible_rect().size
 for count in [5,6]:
  for bounds in [Vector2(1920,1080),Vector2(1280,800),Vector2(800,1280),Vector2(390,844)]:
   var rects: Array=coop._rects(count,bounds)
   var good: bool=rects.size()==count
   for i in rects.size():
    good=good and rects[i].has_area() and Rect2(Vector2.ZERO,bounds).encloses(rects[i])
    for j in range(i+1,rects.size()): good=good and not rects[i].intersects(rects[j])
   ok(good,"%d views fit without overlap at %s"%[count,bounds])
 var cameras := {}
 for m in coop.members:
  cameras[m.cam]=true
  ok(m.cam.get_viewport()==m.view.vp and m.view.vp.get_camera_3d()==m.cam,"P%d owns current split camera"%m.index)
  ok(m.view.box.get_node("Pill/Text").text.begins_with("P%d"%m.index),"P%d HUD pill exists"%m.index)
 ok(cameras.size()==5 and coop._p1.cam not in cameras and hud.area.has_area(),"six distinct views and primary HUD area")
 var party=load("res://party/competition.gd").new()
 party.main=host
 host.add_child(party)
 party.process_mode=Node.PROCESS_MODE_DISABLED
 var roster: Dictionary={}
 for m in coop.members:
  roster[party._id(m.rider)]={"ring":m.index,"item":"bubble","eliminated":false,"points":m.index,"weapon":"foam"}
 party.state={"kind":"race","course":"falls","phase":"playing","roster":roster,"config":{"items":true}}
 var old_hud: String=coop.hud_size()
 coop.set_hud_size("Normal")
 for bounds in [Vector2(1920,1080),Vector2(1280,800),Vector2(390,844)]:
  var rects: Array=coop._rects(6,bounds)
  for i in coop.members.size():
   var m: Dictionary=coop.members[i]
   m.view.box.position=rects[i+1].position
   m.view.box.size=rects[i+1].size
  coop._tick_pills()
  await process_frame
  coop._tick_pills()
  var fit:=true
  var own:=true
  for m in coop.members:
   var pill: Control=m.view.box.get_node("Pill")
   fit=fit and Rect2(Vector2.ZERO,m.view.box.size).encloses(Rect2(pill.position,pill.size*pill.scale))
   var text: String=m.view.box.get_node("Pill/Text").text
   own=own and text=="P%d\n%s"%[m.index,party.rider_status(m.rider)] and not text.contains("Bucks") and not text.contains("Guest")
  ok(fit,"six Party pills fit pane bounds at %s with Normal HUD"%bounds)
  ok(own,"each guest receives own Party status at %s"%bounds)
 party.state.phase="results"
 coop._tick_pills()
 ok(coop.members.all(func(m):return not m.view.box.get_node("Pill").visible),"Party standings hide guest pills")
 party.state={}
 coop._tick_pills()
 ok(coop.members.all(func(m):return m.view.box.get_node("Pill").visible and m.view.box.get_node("Pill/Text").text.contains("Bucks")),"exploration restores guest Bucks pills")
 host.remove_child(party)
 party.queue_free()
 coop.set_hud_size(old_hud)
 coop._layout()
 var seat_row: Control=coop.pad_row()
 ok(seat_row.get_child_count()==6 and seat_row.get_children().all(func(seat): return seat.joined),"six seat glyphs filled")
 seat_row.free()
 for device in [4,5]:
  button(device,true)
  await process_frame
  var readings: Array=[p1._ip("use")]
  for m in coop.members: readings.append(m.rider._ip("use"))
  ok(readings[device] and readings.filter(func(on):return on).size()==1,"synthetic device %d drives only P%d"%[device,device+1])
  button(device,false)
 # Carry is independently indexed; P6 uses its own Interact action to board P5.
 var p5=coop.members[3].rider
 var p6=coop.members[4].rider
 p5.mode="trishaw"; p6.mode="walk"
 p5.global_position=Vector3(20,0,20); p6.global_position=Vector3(21,0,20)
 button(5,true)
 var carried: bool=load("res://player/carry.gd").tick(p6,0.016)
 ok(carried and p6.carried_by==p5 and p5.carrying==p6,"P6 boards P5 trishaw with isolated input")
 button(5,false)
 load("res://player/carry.gd").release(p6)
 ok(p6.carried_by==null and p5.carrying==null,"P6 releases its trishaw seat")
 coop.leave(5)
 await process_frame
 ok(not InputMap.has_action("p5_use") and InputMap.has_action("p6_use") and coop._free_index()==5,"leave releases P5 while preserving P6 and its index")
 var rejoin: Dictionary=coop.join(4,0)
 ok(not rejoin.is_empty() and rejoin.index==5,"vacated fifth seat can rejoin")
 if not rejoin.is_empty(): rejoin.rider.process_mode=Node.PROCESS_MODE_DISABLED
 coop.leave_all()
 await process_frame
 ok(not root.disable_3d and not Engine.has_meta("coop_pads") and not InputMap.has_action("p6_use"),"leave all restores primary view and bindings")
 var peer:=ENetMultiplayerPeer.new()
 var error:=peer.create_server(0,6)
 if error==OK:
  get_multiplayer().multiplayer_peer=peer
  ok(coop.join(5,0).is_empty() and coop.why_not().contains("online"),"online remains one rider per device")
  get_multiplayer().multiplayer_peer=OfflineMultiplayerPeer.new()
  peer.close()
 else: ok(false,"synthetic online fixture starts")
 host.queue_free()
 await process_frame
 print("SIX_LOCAL_CHECK ","PASS" if fails==0 else "FAIL")
 quit(0 if fails==0 else 1)
