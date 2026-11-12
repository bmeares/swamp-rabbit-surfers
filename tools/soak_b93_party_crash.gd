extends SceneTree
# b93 Party crash investigation (build/b93/review/party-crash-status.txt): the real game scene (main.tscn, real
# streamed city, real physics), one seat + five CPUs in lobby costumes, through the session that crashed on pop-os:
# Greenville Cup (three races) -> Party Games (soccer, Foam Tag, ...), looped. After every event it prints a census
# (nodes per subtree, orphans, active bodies) so a leak across events shows up. Not a pass/fail check: read the log.
#   headless:  tools/run_check.sh --fps --timeout=3000 soak_b93_party_crash -- --seq=cup,night --loops=1
#   renderer:  godot --path game --rendering-method mobile --fixed-fps 60 -s res://../tools/soak_b93_party_crash.gd -- ...
#   shipped binary (templates ignore -s): build/b93/review/party-crash/soak_node_autoload.gd is this file as a Node; an
#   override.cfg beside the binary adds it as an autoload and --crash-soak switches it on (poprel.sh in the same folder).
# Args: --seq=cup,night,foam,<kind> (foam = a Practice Foam Tag round)  --loops=N  --cut=S (cut arena clocks to S s)
#       --session (title -> Party lobby launch -> next formats from the results menu, as the player did)
#       --story=S (first play Story for S s with fast travel, quit to title, then the Party session on the same city)
#       --stages=N (Party Games events to play, default 2)  --quality=High  --orphans (debug builds: orphan breakdown)
#       --stress (extra knockdowns / visual rebuilds while down)  --human (the seat fires at the nearest rival)
#       --darts=N (N of the game's shot_visual per physics frame in Foam Tag)
const DT:=1.0/60.0
var host: Node
var party: Node
var seq: Array=["cup","night"]
var loops:=1
var cut:=0.0
var stages:=2
var quality:="High"
var stress:=false
var session:=false
var story:=0.0
var orphans:=false
var human_play:=false
var darts:=0
var played:=0.0
var frame:=0

func _initialize(): call_deferred("run")

func crew() -> Array:
 var cards: Array=[{"type":"human","id":"1"}]
 # CPU riders dressed as the lobby dresses them (lobby_cards.random_cpu: a Party costume and its hat).
 var player: Script=load("res://player/player.gd")
 var costumes: Array=load("res://player/gear_visuals.gd").PARTY_ITEMS.filter(func(entry): return entry.slot=="costume")
 while cards.size()<6:
  var costume: Dictionary=costumes[cards.size()%costumes.size()]
  var look: Dictionary=player.normalize({"build":["male","female"][cards.size()%2],"outfit":costume.outfit,"gear":{"costume":costume.id,"head":costume.hat}})
  cards.append({"type":"bot","difficulty":"normal","vehicle":["bike","skates","cart","bmx","scooter"][cards.size()%5],"appearance":look})
 return cards

func _count(node: Node) -> int:
 var total:=1
 for child in node.get_children(true): total+=_count(child)
 return total

# Where the nodes live: the streamed city (World), the riders (Players), the Party hub and everything else.
func census(label: String):
 var parts: Dictionary={}
 if is_instance_valid(host):
  for child in host.get_children(true):
   var key:=str(child.name) if str(child.name) in ["World","Players","Party","Crowd","Traffic","Content"] else "other"
   parts[key]=int(parts.get(key,0))+_count(child)
 print("SOAK93 CENSUS %s t=%.0f nodes=%d orphans=%d objects=%d phys_active=%d parts=%s" % [label,played,int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)),int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)),int(Performance.get_monitor(Performance.OBJECT_COUNT)),int(Performance.get_monitor(Performance.PHYSICS_3D_ACTIVE_OBJECTS)),JSON.stringify(parts)])

# Debug builds only: which detached subtrees hold the orphan nodes (by the detached root's class and name, digits folded).
func orphan_report(label: String):
 if not orphans or not ClassDB.class_has_method("Node","get_orphan_node_ids"): return
 var groups: Dictionary={}
 var digits:=RegEx.create_from_string("-?[0-9]+")
 for id in Node.get_orphan_node_ids():
  var node:=instance_from_id(id) as Node
  if node==null: continue
  var top:=node
  while top.get_parent()!=null: top=top.get_parent()
  var key:=top.get_class()+":"+digits.sub(str(top.name),"#",true)
  groups[key]=int(groups.get(key,0))+1
 var keys: Array=groups.keys()
 keys.sort_custom(func(a,b): return groups[a]>groups[b])
 var out: Array=[]
 for key in keys.slice(0,14): out.append("%s=%d" % [key,groups[key]])
 print("SOAK93 ORPHANS %s %s" % [label," ".join(out)])

func tick():
 await physics_frame
 played+=DT;frame+=1
 if stress and party.state.get("phase","")=="playing": _stress()
 if human_play and party.state.get("phase","")=="playing": _human_play()
 # Dart visual churn: the game's own shot_visual (two fresh meshes, two fresh materials, two mesh instances, freed by a tween
 # about 2 s later) N times per physics frame instead of about 12 times per second.
 if darts>0 and party.state.get("phase","")=="playing" and str(party.state.get("kind",""))=="shootout":
  var me: Node3D=party._riders().get("1")
  if is_instance_valid(me):
   for i in darts: party.shot_visual(me.global_position+Vector3(0,1.2+.02*i,0),Vector3(1,0,0).rotated(Vector3.UP,frame*.13+i*.7),"foam")

# The seat is not idle: in Foam Tag it aims at the nearest rival and fires on its cooldown, as a player holding the trigger would.
func _human_play():
 if str(party.state.get("kind",""))!="shootout" or frame%6!=0: return
 var riders: Dictionary=party._riders()
 var me: Node3D=riders.get("1")
 if not is_instance_valid(me): return
 var best: Node3D=null;var nearest:=INF
 for id in riders:
  var other: Node3D=riders[id]
  if id=="1" or not is_instance_valid(other) or party.team_of(str(id))==party.team_of("1"): continue
  var gap:=me.global_position.distance_squared_to(other.global_position)
  if gap<nearest: nearest=gap;best=other
 if best==null: return
 var aim:=(best.global_position-me.global_position).normalized()
 me.set_meta("party_shot_aim",aim)
 party._game_module().action("1","use")

# Ragdoll-heavy extras on top of the real match: frequent knockdowns on every rider, a second hit while down,
# and a visual rebuild (what a look/vehicle change does) while the body is loose.
func _stress():
 var riders: Dictionary=party._riders()
 var ids: Array=riders.keys()
 if ids.is_empty(): return
 if frame%23==0:
  var rider: Node3D=riders[ids[(frame/23)%ids.size()]]
  if is_instance_valid(rider): preload("res://party/bonks.gd").apply(rider,Vector2(6,0).rotated(frame*.37))
 if frame%61==0:
  var rider: Node3D=riders[ids[(frame/61)%ids.size()]]
  if is_instance_valid(rider): preload("res://party/bonks.gd").flop(rider,Vector2(4,3))
 if frame%197==0:
  var rider: Node3D=riders[ids[(frame/197)%ids.size()]]
  if is_instance_valid(rider) and rider.has_method("_build_visual"): rider._build_visual()

# Plays the current event from its countdown to the results card; returns false when the round vanished.
func play_event(label: String) -> bool:
 var kind:=str(party.state.get("kind","?"));var course:=str(party.state.get("course","?"))
 var guard:=0
 while party.state.get("phase","")=="countdown" and guard<1200: await tick();guard+=1
 if cut>0 and kind!="greenville_race": party.state.remaining=minf(float(party.state.remaining),cut)
 census("%s %s/%s start" % [label,kind,course])
 guard=0
 while party.state.get("phase","")=="playing" and guard<roundi(400/DT):
  await tick();guard+=1
  if guard%1800==0: census("%s %s/%s +%ds" % [label,kind,course,guard/60])
 census("%s %s/%s end phase=%s" % [label,kind,course,party.state.get("phase","")])
 orphan_report(label+" "+kind+"/"+course)
 return party.state.get("phase","")=="results"

func next_event() -> bool:
 var round_id:=int(party.state.get("round",-1));var wait:=0
 while int(party.state.get("round",-1))==round_id and wait<1200 and not party.state.get("cup_complete",false): await tick();wait+=1
 return int(party.state.get("round",-1))!=round_id

func begin_event(first: bool,kind: String,course: String,config: Dictionary) -> bool:
 if session and first:
  var ok: bool=await host.launch_party(kind,course,config)
  print("SOAK93 launch_party ",kind," ok=",ok," renderer=",DisplayServer.get_name(),"/",RenderingServer.get_current_rendering_method()," adapter=",RenderingServer.get_video_adapter_name()," 3d_off=",root.disable_3d," world_visible=",host.get_node("World").visible)
  return ok
 return party.start_round(kind,course,config)

func finish(label: String):
 if session:
  # Results -> the host picks another format from the menu: the next start_round replaces the stage.
  for i in 60: await tick()
  census(label+" over")
  return
 party.stop_round()
 for i in 30: await tick()
 census(label+" returned")

func run():
 for arg: String in OS.get_cmdline_user_args():
  if arg.begins_with("--seq="): seq=Array(arg.trim_prefix("--seq=").split(","))
  if arg.begins_with("--loops="): loops=int(arg.trim_prefix("--loops="))
  if arg.begins_with("--cut="): cut=float(arg.trim_prefix("--cut="))
  if arg.begins_with("--stages="): stages=int(arg.trim_prefix("--stages="))
  if arg.begins_with("--quality="): quality=arg.trim_prefix("--quality=")
  if arg=="--stress": stress=true
  if arg=="--human": human_play=true
  if arg.begins_with("--darts="): darts=int(arg.trim_prefix("--darts="))
  if arg=="--orphans": orphans=true
  if arg=="--session": session=true
  if arg.begins_with("--story="): story=float(arg.trim_prefix("--story="));session=true
 load("res://world/env.gd").save_quality(quality)
 host=load("res://main.tscn").instantiate();root.add_child(host)
 var first:=true
 if session:
  # The player's path: title -> Party -> lobby launch (loading cover, prepared round, pipeline warm-up).
  for i in 10: await process_frame
  if story>0:
   # The crashed session played Story for 45 minutes first; Party then reused that city (no "Building Greenville").
   await host.begin(true)
   census("story begun")
   var stops: Array=[Vector2(170,-540),Vector2(-90,-140),Vector2(-950,-455),Vector2(-350,180),Vector2(-1008,-800),Vector2(-545,415),Vector2(60,-380)]
   var steps:=roundi(story/DT)
   for i in steps:
    await physics_frame;played+=DT
    if i%roundi(15/DT)==roundi(5/DT): host.map_travel(stops[(i/roundi(15/DT))%stops.size()])
   census("story played")
   host.to_title()
   for i in 30: await process_frame
   census("back at title")
  host.begin_party()
  for i in 10: await process_frame
 else:
  host._offline()
  if host.menus.title_ui: host.menus.hide_title()
  host.set_free_play(true)
  var waited:=0
  while not host.world_ready and waited<20000: await process_frame;waited+=1
 party=host.competitive_party()
 if not session:
  for i in 120: await tick()
  census("story baseline")
 for loop in loops:
  for part: String in seq:
   var label:="L%d %s" % [loop+1,part]
   if part=="cup":
    if not await begin_event(first,"greenville_race","unity",{"format":"racing","participants":crew()}): print("SOAK93 FAIL cup start");continue
    first=false
    for index in 3:
     if not await play_event(label): break
     if index<2 and not await next_event(): break
    await finish(label)
   elif part=="night":
    if not await begin_event(first,"soccer","unity",{"format":"cup","participants":crew(),"arena_camera":"shared"}): print("SOAK93 FAIL night start");continue
    first=false
    for index in stages:
     if not await play_event(label): break
     if index<stages-1 and not await next_event(): break
    await finish(label)
   else:
    var kind:="shootout" if part=="foam" else part
    if not await begin_event(first,kind,"unity",{"format":"practice","participants":crew()}): print("SOAK93 FAIL practice start ",kind);continue
    first=false
    await play_event(label)
    await finish(label)
 print("SOAK93 DONE game_seconds=%.0f" % played)
 host.queue_free();await process_frame;await process_frame
 quit(0)
