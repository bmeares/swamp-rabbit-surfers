extends SceneTree
# Real ENet test of StoryCoop's live node path, late snapshots, shared physical
# objectives, regroup, reconnect and reward/save isolation. Never uses player data.
class Rider extends CharacterBody3D:
 var mode:="walk"
 var parked:=false
 var knock_t:=0.0
 var speed:=0.0
 var _cam_fresh:=false
 func _init():
  var shape:=CollisionShape3D.new();var capsule:=CapsuleShape3D.new();capsule.radius=.4;capsule.height=1.8;shape.shape=capsule;shape.position.y=.9;add_child(shape)
class Content extends Node:
 var main: Node
 var talk=null
 var menu=null
 var log_panel=null
 var _world_entities_ready:=true
 var community_ride: Node
 var data: Dictionary={"quests":{"q_shared":{"title":"Greenville crew delivery","reward_bucks":100,"steps":[{"type":"go_to","place":"meet"},{"type":"ride_mode_distance","mode":"walk","meters":12.0},{"type":"deliver","from":"depot","to":"home","item":"pizza"}]}}}
 var rings: Array=[]
 func st() -> Dictionary: return main.save
 func step(id: String) -> Dictionary: return data.quests[id].steps[int(st().quests[id].step)]
 func quest_reward(_id: String) -> int: return 100
 func _objective_jingle(): pass
 func _name(id: String) -> String: return id
 func advance(id: String):
  st().quests[id].step+=1;st().quests[id].n=0.0
  if int(st().quests[id].step)>=data.quests[id].steps.size():
   st().quests.erase(id)
   if id not in st().done: st().done.append(id)
   st().bucks+=100
 func commit(_text: String): pass
 func place(id: String) -> Vector3: return Vector3({"meet":40.0,"depot":65.0,"home":100.0,"story:ty_trail_wayfinding":40.0,"story:calin_trail_connection":80.0}.get(id,0),0,0)
 func park(_id: String): return null
 func deliver_target(id: String) -> String: return "depot" if float(st().quests[id].get("n",0))==0 else "home"
 func deliver_vias(_id: String) -> Array: return []
 func story_marks() -> Array:
  if st().quests.is_empty(): return []
  if st().quests.has("q_community_ride"): return community_ride.marks()
  var sp:=step("q_shared");var target: Vector3=place(deliver_target("q_shared") if sp.type=="deliver" else str(sp.get("place","meet")))
  return [{"position":target,"xz":Vector2(target.x,target.z)}]
 func active_mission_summary() -> Dictionary:
  if st().quests.has("q_community_ride"): return {"id":"q_community_ride","title":"A Ride for Everyone","objective":"Check two path connections","step_text":"Step 1/4","progress":0.0,"progress_label":""}
  if not st().quests.has("q_shared"): return {}
  var index:=int(st().quests.q_shared.step);var sp:=step("q_shared")
  return {"id":"q_shared","title":"Greenville crew delivery","objective":"Deliver to "+deliver_target("q_shared") if sp.type=="deliver" else "Walk together" if sp.type=="ride_mode_distance" else "Meet at the marker","step_text":"Step %d/3" % (index+1),"progress":float(index)/3,"progress_label":""}
class Main extends Node3D:
 var players:=Node3D.new()
 var econ: Dictionary={}
 var save: Dictionary={}
 var content: Node
 var coop=null
 var menus=null
 var lifestyle=null
 var cutscenes=null
 var map=null
 var travel=null
 var menu=null
 var shop=null
 var party_session:=false
 var msg:=""
 var check_owner
 var finish_ride_on_disconnect:=false
 func _ready(): players.name="Players";add_child(players)
 func free_play() -> bool: return false
 func me() -> Node3D:
  var peer: MultiplayerPeer=multiplayer.multiplayer_peer
  if peer and not peer is OfflineMultiplayerPeer and peer.get_connection_status()!=MultiplayerPeer.CONNECTION_CONNECTED: return null
  return players.get_node_or_null(str(multiplayer.get_unique_id()))
 func ground(xz: Vector2,_a:=false,_b:=true,_c:=NAN) -> Vector3: return Vector3(xz.x,0,xz.y)
 @rpc("any_peer","call_remote","reliable")
 func account_up(account: Dictionary):
  if multiplayer.is_server(): econ[multiplayer.get_remote_sender_id()]=account.duplicate(true)
 @rpc("any_peer","call_remote","unreliable")
 func pose_up(at: Vector3):
  if not multiplayer.is_server(): return
  var actor:=players.get_node_or_null(str(multiplayer.get_remote_sender_id()))
  if actor: actor.position=at
 @rpc("authority","call_local","reliable")
 func set_save(account: Dictionary,text: String): save=account;msg=text
 @rpc("any_peer","call_remote","reliable")
 func restart_up():
  if multiplayer.is_server(): save.quests={"q_shared":{"step":2,"n":1.0,"cargo":1}}
 @rpc("any_peer","call_remote","reliable")
 func start_ride_up():
  if multiplayer.is_server():
   save.quests={"q_community_ride":{"step":0,"n":0.0}}
   finish_ride_on_disconnect=true
 @rpc("any_peer","call_remote","reliable")
 func done_up(report: Dictionary):
  if multiplayer.is_server(): check_owner.host_done(report,multiplayer.get_remote_sender_id())
var role:="host"
var port:=0
var failures:=0
var main: Main
var helper: Node
var _pose_timer:=0.0
var _done:=false
var multiplayer: MultiplayerAPI
func _initialize():
 for arg in OS.get_cmdline_user_args():
  if arg.begins_with("--role="): role=arg.trim_prefix("--role=")
  if arg.begins_with("--port="): port=int(arg.trim_prefix("--port="))
 call_deferred("run")
func check(ok: bool,label: String):
 print("STORY_COOP_",role.to_upper()," ","PASS " if ok else "FAIL ",label)
 if not ok: failures+=1
func _physics_process(dt: float) -> bool:
 if role!="client" or not is_instance_valid(main) or not multiplayer.multiplayer_peer or multiplayer.multiplayer_peer.get_connection_status()!=MultiplayerPeer.CONNECTION_CONNECTED: return false
 _pose_timer-=dt
 if _pose_timer<=0 and main.me(): _pose_timer=.04;main.pose_up.rpc_id(1,main.me().position)
 return false
func _actor(id: int,at: Vector3) -> Node3D:
 var actor:=Rider.new();actor.name=str(id);actor.set_multiplayer_authority(id);main.players.add_child(actor);actor.position=at;return actor
func _wait(condition: Callable,seconds:=6.0) -> bool:
 var deadline:=Time.get_ticks_msec()+int(seconds*1000)
 while not condition.call() and Time.get_ticks_msec()<deadline: await process_frame
 return bool(condition.call())
func _walk_to(x: float):
 while absf(main.me().position.x-x)>.1:
  main.me().position.x=move_toward(main.me().position.x,x,.5)
  await physics_frame
func connect_client():
 var peer:=ENetMultiplayerPeer.new();check(peer.create_client("127.0.0.1",port)==OK,"ENet client opens")
 multiplayer.multiplayer_peer=peer
 check(await _wait(func(): return peer.get_connection_status()==MultiplayerPeer.CONNECTION_CONNECTED),"ENet transport connects")
 var id:=multiplayer.get_unique_id()
 if not main.players.has_node(str(id)): _actor(id,Vector3.ZERO)
 main.account_up.rpc_id(1,main.save)
func run():
 multiplayer=root.get_multiplayer()
 for node in root.get_children(): node.process_mode=Node.PROCESS_MODE_DISABLED
 check(load("res://ui/mission_guide.gd")!=null and load("res://coop/coop.gd")!=null,"story guide and local co-op integration compile with autoloads")
 main=Main.new();main.name="Main";main.check_owner=self;root.add_child(main)
 var floor:=StaticBody3D.new();var col:=CollisionShape3D.new();var shape:=BoxShape3D.new();shape.size=Vector3(1000,1,1000);col.shape=shape;floor.position.y=-.5;floor.add_child(col);main.add_child(floor)
 main.save={"bucks":50,"quests":{"q_shared":{"step":0,"n":0.0}},"done":[]}
 var content:=Content.new();content.name="Content";content.main=main;main.content=content;main.add_child(content)
 content.data.quests.q_community_ride={"title":"A Ride for Everyone","reward_bucks":240,"steps":[{"type":"community_ride","activity":"scout","place":"story:ty_trail_wayfinding"},{"type":"talk_to","npc":"calin_owens"},{"type":"community_ride","activity":"banner","place":"story:ride_supply"},{"type":"community_ride","activity":"lead","place":"story:ride_meetup"}]}
 helper=load("res://coop/story_session.gd").new();helper.main=main;main.add_child(helper)
 content.community_ride=load("res://content/community_ride.gd").new();content.community_ride.content=content;content.add_child(content.community_ride)
 if role=="host":
  multiplayer.peer_connected.connect(func(id): _actor(id,Vector3.ZERO))
  multiplayer.peer_disconnected.connect(func(id):
   var actor:=main.players.get_node_or_null(str(id))
   if actor: actor.queue_free()
   if main.finish_ride_on_disconnect and main.save.quests.has("q_community_ride"):
    main.finish_ride_on_disconnect=false
    main.save.quests.erase("q_community_ride");main.save.done.append("q_community_ride")
    main.save.community_ride_reward=300)
  _actor(1,Vector3(-30,0,0))
  var peer:=ENetMultiplayerPeer.new();check(peer.create_server(port,3)==OK,"ENet host listens");multiplayer.multiplayer_peer=peer
  print("STORY_COOP_HOST_READY")
  check(await _wait(func(): return _done,60),"client completes live co-op and reconnect sequence")
  quit(failures)
 else:
  main.save={"bucks":50,"quests":{"q_personal":{"step":2,"n":4.0}},"done":["q_old"]}
  await connect_client()
  check(await _wait(func(): return helper.remote.get("active",false)),"late guest receives host's current shared objective")
  check(helper.remote.get("id","")=="q_shared" and helper.remote.get("step",-1)==0,"snapshot identifies host chapter and step")
  await _walk_to(32)
  check(await _wait(func(): return helper.remote.get("step",-1)==1),"guest reaching marker advances host's go-to objective")
  await _walk_to(51)
  check(await _wait(func(): return helper.remote.get("step",-1)==2),"guest's real movement contributes shared ride distance")
  await _walk_to(65)
  check(await _wait(func(): return helper.remote.get("objective","")=="Deliver to home"),"guest can pick up shared story delivery")
  await _walk_to(100)
  check(await _wait(func(): return main.save.get("coop_story_completed",[]).has("q_shared")),"shared delivery completion grants assist acknowledgment")
  check(main.save.bucks==150 and main.save.quests=={"q_personal":{"step":2,"n":4.0}} and main.save.done==["q_old"],"assist rewards preserve guest's exact personal story progress")
  var old_peer: MultiplayerPeer=multiplayer.multiplayer_peer;old_peer.close();multiplayer.multiplayer_peer=OfflineMultiplayerPeer.new()
  await physics_frame;await physics_frame
  check(not helper.shared() and helper.remote.is_empty(),"disconnect removes stale shared guidance")
  await create_timer(.3).timeout
  await connect_client();main.restart_up.rpc_id(1)
  check(await _wait(func(): return helper.remote.get("active",false) and helper.remote.get("step",-1)==2),"reconnect restores the current host objective without restarting it")
  check(helper.request_regroup(),"guest can request a safe regroup with the host")
  check(await _wait(func(): return main.me().position.distance_to(Vector3(-30,0,0))<10),"host-authorized regroup moves guest to clear ground beside the host")
  main.me().position=Vector3(100,0,0)
  await create_timer(2.5).timeout
  check(await _wait(func(): return not helper.remote.get("active",true)),"reconnected guest can finish the shared objective")
  check(main.save.bucks==150 and main.save.coop_story_log.size()==1,"reconnect and repeated acknowledgment cannot duplicate assist rewards")
  main.start_ride_up.rpc_id(1)
  check(await _wait(func():return helper.remote.get("id","")=="q_community_ride"),"new opening adventure arrives through the real shared-objective snapshot")
  check(helper.remote.get("can_help",false) and helper.remote.has("world_ride"),"guest sees physical work state and a useful shared role")
  await _walk_to(40)
  check(await _wait(func():return main.save.get("coop_story_pending",{}).has("q_community_ride")),"actual guest route scouting persists an assist receipt over ENet")
  check(await _wait(func():return helper.remote.get("world_ride",{}).get("scouted",[false,false])[0]),"host shares the authoritative checked connection")
  var ride_peer: MultiplayerPeer=multiplayer.multiplayer_peer;ride_peer.close();multiplayer.multiplayer_peer=OfflineMultiplayerPeer.new()
  await create_timer(.5).timeout
  await connect_client()
  check(await _wait(func():return main.save.get("coop_story_completed",[]).has("q_community_ride")),"returning guest receives acknowledgment after host completed while disconnected")
  check(main.save.bucks==450 and main.save.quests=={"q_personal":{"step":2,"n":4.0}} and main.save.done==["q_old"],"late assist uses actual host reward and preserves the guest's exact story")
  check(await _wait(func():return helper.remote.get("world_ride",{}).get("complete",false)),"returning guest sees the persistent completed meet-up")
  helper.request_snapshot.rpc_id(1);helper.request_snapshot.rpc_id(1)
  await create_timer(.4).timeout
  check(main.save.bucks==450 and main.save.coop_story_log.size()==2 and main.save.coop_story_pending.is_empty(),"snapshot retries cannot duplicate the completed adventure reward")
  main.done_up.rpc_id(1,{"failures":failures,"save":main.save})
  await create_timer(.3).timeout
  print("STORY_COOP_CLIENT_RESULT failures=",failures)
  quit(failures)
func host_done(report: Dictionary,id: int):
 check(int(report.get("failures",1))==0,"guest transport assertions all pass")
 check(main.save.done.has("q_shared") and main.save.quests.is_empty(),"host alone owns completed shared quest state")
 check(main.econ.get(id,{}).get("bucks",0)==450,"host ledger keeps idempotent guest assist rewards")
 _done=true
