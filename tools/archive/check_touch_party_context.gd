extends SceneTree
# ARCHIVED b93: touch context per kind for race, bumper, ctf, jetpack_race / jetpack_battle and the weapon-rack shootout (Mount / wheel chooser); see check_b93_touch_kinds
class Rider extends Node3D:
 var mode:="walk"
 var coop_index:=0
class Party extends Node:
 var state: Dictionary={}
 func engaged(): return not state.is_empty()
class Toys extends Node:
 var inventory: Dictionary={}
 var calls:=0
 var last_id:=""
 var last_action:=""
 func _id(r: Node): return str(r.name)
 func active_for(_r: Node): return get_parent().get_node("Party").state.is_empty()
 func request_action(id: String, action: String): calls+=1; last_id=id; last_action=action
class Main extends Node:
 var rider: Node
 var lifestyle: Node
 var rings:=0
 func me(): return rider
 func ring_bell_action(): rings+=1
var fails:=0
func _initialize(): call_deferred("run")
func ok(condition: bool,label: String):
 print("TOUCH_PARTY_CONTEXT ","PASS " if condition else "FAIL ",label)
 if not condition: fails+=1
func press(touch: Node,index:=3):
 var event:=InputEventScreenTouch.new()
 event.index=index
 event.pressed=true
 event.position=touch.button("bell").c
 touch._unhandled_input(event)
func release(touch: Node,index:=3):
 var event:=InputEventScreenTouch.new()
 event.index=index
 event.pressed=false
 event.position=touch.button("bell").c
 touch._unhandled_input(event)
func run():
 for node in root.get_children(): node.process_mode=Node.PROCESS_MODE_DISABLED
 var host:=Main.new()
 host.name="Main"
 root.add_child(host)
 var rider:=Rider.new()
 rider.name="1"
 host.add_child(rider)
 host.rider=rider
 var party:=Party.new()
 party.name="Party"
 host.add_child(party)
 var toys:=Toys.new()
 toys.name="FreePlayToys"
 host.add_child(toys)
 var touch: Node=load("res://ui/touch_controls.gd").new()
 root.add_child(touch)
 root.size=Vector2i(390,844)
 touch._layout()
 for kind in ["race","bumper","shootout","ctf","soccer","jetpack_race","jetpack_battle","manhunt","crown_chase","bulldog"]:
  party.state={"kind":kind,"phase":"playing","config":{"items":true}}
  var expected: String={"race":"Item","shootout":"Fire","soccer":"Kick","jetpack_battle":"Fire","manhunt":"Dive","crown_chase":"Dive","bulldog":"Dive"}.get(kind,"")
  ok(touch._bell_caption()==expected and touch._shown(touch.button("bell"))==(expected!=""),kind+" shows only its meaningful action")
  ok(touch._shown(touch.button("mode"))==(kind in ["ctf","soccer"]),kind+" has correct wheel chooser visibility")
  if kind=="shootout": ok(touch._use_caption()=="Mount","shootout deliberate touch action is labeled Mount")
  if kind=="jetpack_battle": ok(not touch._shown(touch.button("use")),"jetpack battle hides unnecessary weapon borrowing action")
  if expected!="":
   press(touch)
   ok(Input.is_action_pressed("bell") and host.rings==0,kind+" touch action enters Party gameplay without ringing a bell")
   release(touch)
   ok(not Input.is_action_pressed("bell"),"touch release clears the Party action")
 party.state={"kind":"race","phase":"playing","config":{"items":false}}
 ok(not touch._shown(touch.button("bell")),"item-disabled race hides the unused Item button")
 party.state={"kind":"soccer","phase":"results"}
 ok(not touch._shown(touch.button("bell")) and touch._shown(touch.button("pause")),"results retain only pause")
 party.state={}
 toys.inventory["1"]={"weapon":"foam","item":""}
 ok(rider.mode=="walk" and touch._shown(touch.button("bell")) and touch._bell_caption()=="Fire","borrowed toys expose Fire on foot")
 press(touch)
 ok(toys.calls==1 and toys.last_id=="1" and toys.last_action=="use" and host.rings==0 and not Input.is_action_pressed("bell") and not Input.is_action_pressed("gear"),"touch fires the owned toy exactly once without bell or duplicate polled input")
 release(touch)
 toys.inventory["1"]={"weapon":"foam","item":"bubble"}
 ok(touch._bell_caption()=="Use","a surprise takes precedence over the retained toy")
 press(touch)
 ok(toys.calls==2 and host.rings==0,"touch uses a surprise once without ringing")
 release(touch)
 toys.inventory.clear()
 ok(not touch._shown(touch.button("bell")),"an empty-handed walker has no bell button")
 rider.mode="bike"
 ok(touch._shown(touch.button("bell")) and touch._bell_caption()=="","normal bike keeps its bell")
 press(touch)
 release(touch)
 ok(host.rings==1 and toys.calls==2 and not Input.is_action_pressed("bell"),"ordinary bike tap rings once and clears without using a toy")
 touch.free()
 host.free()
 print("TOUCH_PARTY_CONTEXT failures=",fails)
 quit(1 if fails else 0)
