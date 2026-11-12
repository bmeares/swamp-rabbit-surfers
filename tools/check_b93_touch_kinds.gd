extends SceneTree
# b93: touch controls read each Party kind's layout from its descriptor (party/kinds/<kind>.gd
# "touch"). For all seven reachable kinds: every control hint the HUD promises has a touch
# button, the fire button enters Party gameplay (never the Story bell), and riders whose body is
# parked or is the vehicle keep the inputs their game needs:
#   - Duck Derby (party_stats.stationary) keeps the stick (steer) and Jump (hop rocks)
#   - a Fort Fight turret seat keeps Use (hop off)
#   - the Greenville Cup has an Item button on wheels
#   - every captioned button (fire / mode / use) says the same word as the HUD hint of the action it
#     actually sends (found by pressing it), for all seven kinds; Duck Derby's dynamic hints (toss and
#     race phase) come from the real module's hud_entries()
#   tools/run_check.sh check_b93_touch_kinds
const KINDS=preload("res://party/game_kinds.gd")
const PLAYLIST=preload("res://party/playlist.gd")
class Rider extends Node3D:
 var mode:="walk"
 var coop_index:=0
 var party_stats: Dictionary={}
class Party extends Node:
 var state: Dictionary={}
 func engaged(): return not state.is_empty()
 func _id(r: Node): return str(r.name)
class Main extends Node:
 var rider: Node
 var lifestyle: Node
 var rings:=0
 func me(): return rider
 func ring_bell_action(): rings+=1
var fails:=0
var checks:=0
func _initialize(): call_deferred("run")
func ok(condition: bool,label: String,detail: Variant=""):
 checks+=1
 print("TOUCH93 ","PASS " if condition else "FAIL ",label,"" if condition else " "+str(detail))
 if not condition: fails+=1
func tap(touch: Node,button: String,pressed: bool,index:=3):
 var event:=InputEventScreenTouch.new();event.index=index;event.pressed=pressed;event.position=touch.button(button).c
 touch._unhandled_input(event)
## The input action a touch button holds while pressed ("" = none).
func sent(touch: Node,button_name: String) -> String:
 for a in ["gear","bell","use","cycle_mode","jump","sprint"]: Input.action_release(a)
 tap(touch,button_name,true,7)
 var action:=""
 for a in ["gear","bell","use","cycle_mode","jump","sprint"]:
  if Input.is_action_pressed(a): action=a
 tap(touch,button_name,false,7)
 return action
## A hint label without its live gauge (Duck Derby's burst pips).
func word(label: String) -> String: return label.replace("●","").replace("○","").strip_edges()
var duck_hints: Array=[]
func shown(touch: Node) -> Array:
 return touch.buttons.filter(func(b):return touch._shown(b)).map(func(b):return str(b.name))
func run():
 for node in root.get_children(): node.process_mode=Node.PROCESS_MODE_DISABLED
 var host:=Main.new();host.name="Main";root.add_child(host)
 var rider:=Rider.new();rider.name="1";host.add_child(rider);host.rider=rider
 var party:=Party.new();party.name="Party";host.add_child(party)
 var touch: Node=load("res://ui/touch_controls.gd").new();root.add_child(touch)
 # Which touch button serves each HUD hint action.
 var serves:={"party_fire":"bell","jump":"jump","use":"use","sprint":"sprint"}
 for size in [Vector2i(390,844),Vector2i(844,390),Vector2i(1280,800)]:
  root.size=size
  for kind: String in PLAYLIST.KINDS:
   if kind=="duck_derby":
    # The real module's hints in both phases (they replace the descriptor's static hud).
    var duck_party:=Party.new();var duck: RefCounted=load(KINDS.module_path(kind)).new(duck_party)
    duck_party.state={"duck":{"phase":"toss"}};duck_hints=duck.hud_entries(null).duplicate()
    duck_party.state={"duck":{"phase":"race"}};duck_hints.append_array(duck.hud_entries(null))
    duck_party.free()
   var copy: Dictionary=KINDS.of(kind)
   var tag:="%s %dx%d" % [kind,size.x,size.y]
   rider.mode="walk" if copy.foot else "bike"
   rider.party_stats={"speed":6.0}
   party.state={"kind":kind,"phase":"playing","config":{"items":true}}
   touch._layout_kind="";touch._layout()
   var visible: Array=shown(touch)
   ok("pause" in visible,tag+" keeps Pause")
   # Every static control hint has a button (a "bell" hint is Dive: the bell on wheels-free kinds, or the Mode slot).
   for entry in copy.hud:
    var action: String=str(entry[0])
    var needed: String=serves.get(action,"")
    if action=="bell": ok("bell" in visible or "mode" in visible,tag+" has a button for "+str(entry[1]),visible);continue
    if needed!="": ok(needed in visible,tag+" has a button for "+str(entry[1]),visible)
   if str(copy.touch.bell)!="":
    ok("bell" in visible and touch._bell_caption()==str(copy.touch.bell),tag+" fire button is labelled "+str(copy.touch.bell),[visible,touch._bell_caption()])
    Input.action_release("gear");Input.action_release("bell");host.rings=0
    tap(touch,"bell",true)
    ok(host.rings==0 and (Input.is_action_pressed("gear") or Input.is_action_pressed("bell")),tag+" fire press enters Party gameplay without ringing the Story bell")
    tap(touch,"bell",false)
    ok(not Input.is_action_pressed("gear") and not Input.is_action_pressed("bell"),tag+" fire release lets go")
   # Same word per action: press each captioned button, see which input action it sends, and compare its
   # caption with the HUD hint label of that action (party_fire and gear are the same Party fire input).
   var hints: Array=copy.hud if kind!="duck_derby" else duck_hints
   for button_name in ["bell","mode","use"]:
    if button_name not in visible: continue
    var caption: String=touch._bell_caption() if button_name=="bell" else touch._mode_caption() if button_name=="mode" else touch._use_caption()
    if caption=="": continue
    var action:=sent(touch,button_name)
    var labels: Array=hints.filter(func(e):return str(e[0])==action or (action=="gear" and str(e[0])=="party_fire")).map(func(e):return word(str(e[1])))
    ok(not labels.is_empty(),tag+" "+button_name+" ("+caption+") sends an action the HUD names",[action,hints])
    var parts: Array=Array(caption.split(" / "))
    # One button, one word: a caption equals the HUD label; Duck Derby's one Use button names its two phases.
    var same: bool=labels.all(func(l):return l in parts) and parts.all(func(p):return p in labels) if kind=="duck_derby" else labels.size()==1 and labels[0]==caption
    ok(same,tag+" "+button_name+" caption "+caption+" == HUD hint for "+action,labels)
   # Every captionable HUD hint (fire, dive/dodge, use) is served by a visible captioned button with the same word.
   for entry in hints:
    var hint_action: String=str(entry[0])
    if hint_action not in ["party_fire","bell","use"]: continue
    var served:=false
    for button_name in ["bell","mode","use"]:
     if button_name in visible:
      var sends:=sent(touch,button_name)
      if sends==hint_action or (sends=="gear" and hint_action=="party_fire"): served=true
    ok(served,tag+" HUD hint "+word(str(entry[1]))+" ("+hint_action+") has a touch button that sends it",visible)
   # No two visible buttons share a slot.
   var seen: Dictionary={};var overlap:=""
   for b in touch.buttons:
    if not touch._shown(b): continue
    for other in seen:
     if b.c.distance_to(seen[other])<b.r: overlap=str(b.name)+"/"+str(other)
    seen[b.name]=b.c
   ok(overlap=="",tag+" visible buttons do not overlap",overlap)
   ok(not touch._stick_blocked(),tag+" keeps the move stick")
 root.size=Vector2i(844,390)
 # Duck Derby: the body is the duck (stationary), but the stick steers and Jump hops.
 rider.mode="walk";rider.party_stats={"duck_derby":true,"stationary":true,"speed":0.0}
 party.state={"kind":"duck_derby","phase":"playing","config":{}};touch._layout_kind="";touch._layout()
 ok(not touch._stick_blocked(),"Duck Derby keeps the stick while the rider body is stationary")
 ok("jump" in shown(touch) and "use" in shown(touch) and touch._use_caption()=="Toss / Burst","Duck Derby shows Toss / Burst (Use) and Jump",shown(touch))
 ok(sent(touch,"use")=="use","Duck Derby's Toss / Burst sends Use, the action its HUD hints name")
 for b in touch.buttons:
  if touch._shown(b) and b.c.distance_to(touch.stick_home)<b.r+touch.STICK_R: ok(false,"Duck Derby button "+str(b.name)+" clears the stick")
 var stick:=InputEventScreenTouch.new();stick.index=1;stick.pressed=true;stick.position=Vector2(root.size.x*.15,root.size.y*.7)
 touch._unhandled_input(stick)
 ok(touch.stick_touch==1,"Duck Derby accepts a stick touch (steer / paddle)",touch.stick_touch)
 stick.pressed=false;touch._unhandled_input(stick)
 # Fort Fight turret seat: stationary, stick off, Use still there to hop off.
 rider.party_stats={"stationary":true,"speed":0.0}
 party.state={"kind":"baseball","phase":"playing","config":{}};touch._layout_kind="";touch._layout()
 ok(touch._stick_blocked(),"a Fort Fight turret seat has no move stick")
 ok("use" in shown(touch) and "bell" in shown(touch) and touch._use_caption()=="Turret","a turret seat keeps Use (hop off) and Swing (fire)",shown(touch))
 # Fort Fight on foot: Dodge (the HUD's bell hint) has its own button, which sends the dive input.
 rider.party_stats={"speed":6.0};touch._layout_kind="";touch._layout()
 ok("mode" in shown(touch) and touch._mode_caption()=="Dodge" and sent(touch,"mode")=="bell","Fort Fight on foot has a Dodge button that sends the dive input",shown(touch))
 # Greenville Cup on wheels: Item button.
 rider.mode="bike";rider.party_stats={"racing":true}
 party.state={"kind":"greenville_race","phase":"playing","config":{"items":true}};touch._layout_kind="";touch._layout()
 ok("bell" in shown(touch) and touch._bell_caption()=="Item","the Cup has an Item button on touch",shown(touch))
 # Results: only Pause.
 party.state.phase="results"
 ok(shown(touch)==["pause"],"results show only Pause",shown(touch))
 party.state={}
 touch.free();host.free();await process_frame
 print("TOUCH93_RESULT ",checks," checks ",fails," failures");quit(1 if fails else 0)
