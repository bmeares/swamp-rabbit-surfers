extends SceneTree
# ARCHIVED b93: peer of check_party_round_transport.py: hands off through hot_potato and cart_race Moon venues (unreachable kinds, fantasy venues gone); see check_b93_party_net.py, check_party_lobby_online.py
class World extends Node3D:
 var players:=Node3D.new()
 var party: Node
 var save: Dictionary={"free_play":true}
 var menus=null
 var content=null
 var lifestyle=null
 var cutscenes=null
 var world_missions=null
 var trial: Dictionary={}
 var ride: Dictionary={}
 var env=null
 var freecam=null
 var travel_pending:=false
 var map=null
 var travel=null
 var menu=null
 var shop=null
 var msg:=""
 func me() -> Node: return players.get_node_or_null("1")
 func local_riders() -> Array: return players.get_children()
 func ground(xz: Vector2,_a:=false,_b:=true,_c:=NAN) -> Vector3: return Vector3(xz.x,0,xz.y)
 func free_play() -> bool: return true
 var lease: Node
 var backdrop:=Node3D.new()
 func _ready():
  players.name="Players";add_child(players);backdrop.name="World";add_child(backdrop)
 func fantasy_venue() -> bool: return is_instance_valid(party) and party.engaged() and party.state.get("venue",{}).get("theme","greenville")!="greenville"
 func sync_party_world() -> bool:
  if not is_instance_valid(lease):
   lease=load("res://party/fantasy_world.gd").new();lease.name="FantasyWorldLease";lease.main=self;add_child(lease)
  return lease.sync()
var role:=""
var work:=""
var port:=0
var failures:=0
func _initialize():
 for arg in OS.get_cmdline_user_args():
  if arg.begins_with("--role="): role=arg.trim_prefix("--role=")
  if arg.begins_with("--work="): work=arg.trim_prefix("--work=")
  if arg.begins_with("--port="): port=int(arg.trim_prefix("--port="))
 call_deferred("run")
func check(ok: bool,label: String):
 print("ROUND_NET ",role," ","PASS " if ok else "FAIL ",label)
 if not ok: failures+=1
func mark(label: String): FileAccess.open(work+"/"+label,FileAccess.WRITE).store_string("ok")
func seen(label: String) -> bool: return FileAccess.file_exists(work+"/"+label)
func until(test: Callable) -> bool:
 var end:=Time.get_ticks_msec()+9000
 while not test.call() and Time.get_ticks_msec()<end: await process_frame
 return bool(test.call())
func run():
 for child in root.get_children(): child.process_mode=Node.PROCESS_MODE_DISABLED
 var peer:=ENetMultiplayerPeer.new();var guest:=0
 if role=="guest":
  check(peer.create_client("127.0.0.1",port)==OK,"client opens real ENet transport")
  guest=peer.get_unique_id();FileAccess.open(work+"/guest-id",FileAccess.WRITE).store_string(str(guest))
 else:
  check(await until(func():return seen("guest-id")),"host obtains connecting peer identity")
  guest=int(FileAccess.get_file_as_string(work+"/guest-id"));check(peer.create_server(port,1)==OK,"host opens real ENet transport")
 get_multiplayer().multiplayer_peer=peer
 var world:=World.new();world.name="Main";root.add_child(world);current_scene=world
 var fx=load("res://../tools/party_bots_fixture.gd")
 for id in [1,guest]:
  var rider=fx.Human.new();rider.name=str(id);rider.set_multiplayer_authority(id);world.players.add_child(rider);rider._build_visual()
 var party=load("res://party/competition.gd").new();party.name="Party";party.main=world;world.party=party;world.add_child(party);party.set_physics_process(false)
 var crew: Array=[{"type":"human","id":"1"},{"type":"human","id":str(guest)}]
 var local: Node3D=world.players.get_node(str(guest));var host: Node3D=world.players.get_node("1")
 if role=="host":
  # Start before the connecting guest's first state request. Its first snapshot
  # must reconstruct an already-running Moon round, never restart the countdown.
  party._stage_number=1
  check(party.start_round("hot_potato","unity",{"participants":crew},true),"host starts Moon before guest enters the round")
  party.state.phase="playing";party.state.elapsed=8.5;party._prepare()
  local.position=party._game_module().spawn(str(guest),1)
  party.state.mayhem.cycle=1;party._game_module().tick(.016,party._riders());party.toybox().tick(.016,party._riders())
  party.state.circuit_paused=true;party._publish();mark("seeded")
  check(await until(func():return get_multiplayer().get_peers().size()==1),"guest transport connects to live host")
  check(await until(func():return seen("snapshot")),"late guest reconstructs paused live Moon snapshot")
  var potato: String=str(party.state.mayhem.potato)
  await create_timer(.15).timeout
  check(party.toybox().held_prop(str(guest))==potato,"host pause rejects actual central throw RPC")
  party.state.circuit_paused=false;party._publish()
  check(await until(func():return seen("invalid")),"guest sends stale, spoofed and nonfinite central requests")
  await create_timer(.15).timeout
  check(party.toybox().held_prop(str(guest))==potato and party.toybox().held_prop("1")=="","host rejects wrong round, rider ownership and invalid aim")
  mark("validated")
  check(await until(func():return party.toybox().prop_state(potato).get("last_thrower","")==str(guest)),"owned guest throw reaches actual host-simulated potato")
  check(party.toybox().held_prop(str(guest))=="" and party.toybox().body(potato).linear_velocity.length()>8,"central action launches real potato body")
  party.toybox().tick(.016,party._riders());party._publish()
  check(await until(func():return seen("thrown")),"guest observes host-owned throw and frozen proxy")
  check(party.start_round("soccer","unity",{"participants":crew}),"stage change starts Soccer")
  party.state.phase="playing";party._prepare()
  var soccer: RefCounted=party._game_module();var ball: RigidBody3D=soccer.soccer_body()
  local.position=ball.position+Vector3(0,-.6,2);party._publish()
  check(await until(func():return int(party.state.roster[str(guest)].get("kicks",0))==1),"owned central guest action kicks actual Soccer body")
  await physics_frame;await physics_frame
  check(ball.linear_velocity.length()>5 and party.state.team_game.last_touch==str(guest),"Soccer kick changes real velocity and authoritative last touch")
  party.toybox().tick(.016,party._riders());party._publish()
  check(await until(func():return seen("soccer")),"guest sees stage cleanup and physical kick snapshot")
  check(party.start_round("baseball","unity",{"participants":crew}),"stage change starts simultaneous batting")
  party.state.phase="playing";party._prepare();party._publish()
  check(await until(func():return int(party.state.roster[str(guest)].get("swing_seq",0))==1),"owned central action starts authoritative batting animation")
  var bats: RefCounted=party._game_module().baseball()
  var pose: Node=local.get_node_or_null("PartyBatSwing")
  check(pose!=null and pose.shaft().size()==2,"server owns the same actual wrist-attached bat shaft used for contact")
  party.state.elapsed=float(party.state.roster[str(guest)].swing_at)+.18
  pose.sync(float(party.state.elapsed));var shaft: Array=pose.shaft()
  var ball_id: String=bats.ball_ids[0]
  party.toybox().reset_prop(ball_id,shaft[0].lerp(shaft[1],.60))
  bats.tick(.016,party._riders());await physics_frame;await physics_frame
  check(int(party.state.roster[str(guest)].bat_hits)>0 and party.toybox().body(ball_id).linear_velocity.length()>5,"guest swing causes actual posed-bat collision and physical ball launch")
  party.toybox().tick(.016,party._riders());party._publish()
  check(await until(func():return seen("baseball")),"guest observes actual rig swing and ball hit credit")
  party._stage_number=1
  check(party.start_round("cart_race","unity",{"participants":crew},true),"host starts Moon cart course")
  party.state.phase="playing";party.state.elapsed=17.25;party.state.roster[str(guest)].ring=3;party._publish()
  check(await until(func():return seen("cart")),"guest receives gate progress and preserves its owned pose on resnapshot")
  party.stop_round()
  check(await until(func():return seen("stopped")),"guest receives stop and removes all stage props")
  check(world.backdrop.visible and world.backdrop.process_mode==Node.PROCESS_MODE_INHERIT,"stop restores underlying Greenville world flags")
 else:
  check(await until(func():return peer.get_connection_status()==MultiplayerPeer.CONNECTION_CONNECTED and seen("seeded")),"guest joins already-running Moon host")
  party.request_state.rpc_id(1)
  check(await until(func():return party.state.get("venue",{}).get("theme","")=="moon" and party.state.get("elapsed",0)==8.5),"late-join snapshot preserves Moon venue, active round and elapsed time")
  var toys: Node=party.toybox();var toys_id:=toys.get_instance_id();var potato: String=str(party.state.mayhem.potato)
  check(toys.get_path()==NodePath("/root/Main/Party/PhysicsToybox") and toys.held_prop(str(guest))==potato,"late-join held prop reconstructs at identical RPC child path")
  check(not world.backdrop.visible and toys.body(potato).freeze,"Moon isolates Greenville while guest keeps inert prop proxy")
  party.round_action_up.rpc_id(1,str(guest),"interact",int(party.state.round),Vector3.FORWARD);mark("snapshot")
  check(await until(func():return not party.state.get("circuit_paused",true)),"host resume arrives")
  var round_id:=int(party.state.round)
  party.round_action_up.rpc_id(1,str(guest),"interact",round_id-1,Vector3.FORWARD)
  party.round_action_up.rpc_id(1,"1","interact",round_id,Vector3.FORWARD)
  party.round_action_up.rpc_id(1,str(guest),"interact",round_id,Vector3(NAN,0,0))
  party.round_action_up.rpc_id(1,str(guest),"interact",round_id,Vector3.ZERO)
  mark("invalid");check(await until(func():return seen("validated")),"host validates malformed requests before ordinary play")
  party.rider_action(local,"interact")
  check(await until(func():return toys.prop_state(potato).get("last_thrower","")==str(guest)),"ordinary owned guest throw receives authoritative credit")
  check(toys.body(potato).freeze and toys._vec(toys.prop_state(potato).velocity).length()>8,"client proxy receives real throw velocity without simulating scoring")
  mark("thrown")
  check(await until(func():return party.state.get("kind","")=="soccer" and party.state.get("phase","")=="playing"),"Soccer round replaces Moon stage")
  check(toys.get_instance_id()==toys_id and toys.prop_state(potato).is_empty() and not is_instance_valid(toys.body(potato)),"stage cleanup reuses exact toybox node and removes old potato references")
  check(world.backdrop.visible and party.state.venue.theme=="greenville","return to Greenville restores world during stage handoff")
  local.position=party._game_module().ball_start()+Vector3(0,-.6,2)
  await create_timer(.25).timeout
  party.round_action_up.rpc_id(1,str(guest),"use",int(party.state.round),Vector3.LEFT)
  check(await until(func():return int(party.state.roster[str(guest)].get("kicks",0))==1),"Soccer kick result replicates to owner")
  check(toys._vec(toys.prop_state("soccer_ball").velocity).length()>5,"Soccer physical ball velocity replicates")
  mark("soccer")
  check(await until(func():return party.state.get("kind","")=="baseball" and party.state.get("phase","")=="playing"),"batting round arrives")
  # A real replicated appearance update replaces both skeletons after the bat
  # was installed. The next swing must bind to that live rig on both peers.
  var look: Dictionary=local.appearance.duplicate(true)
  look.build="female" if str(look.get("build","male"))=="male" else "male"
  local.appearance=look
  await create_timer(.25).timeout
  party.round_action_up.rpc_id(1,str(guest),"use",int(party.state.round),Vector3.FORWARD)
  check(await until(func():return int(party.state.roster[str(guest)].get("bat_hits",0))>0),"actual posed-bat hit credit reaches guest")
  check(local.get_node_or_null("PartyBatSwing")!=null and toys.prop_state("bat_ball_0").get("data",{}).get("batter","")==str(guest),"guest reconstructs wrist rig and authoritative struck-ball ownership")
  mark("baseball")
  check(await until(func():return party.state.get("kind","")=="cart_race" and party.state.get("elapsed",0)==17.25),"late cart snapshot preserves live race clock")
  check(int(party.state.roster[str(guest)].ring)==3 and party.state.venue.theme=="moon","gate progress and Moon layout reconstruct together")
  var points: Array=party._game_module().cart_points();local.position=points[3]+Vector3.UP
  var before: Vector3=local.position
  party.request_state.rpc_id(1);await create_timer(.15).timeout
  check(local.position.distance_to(before)<.05 and int(party.state.roster[str(guest)].ring)==3,"same-round resnapshot preserves remote owner's pose and gate progress")
  check(toys.prop_state("soccer_ball").is_empty() and toys.prop_state("bat_ball_0").is_empty(),"cart stage leaves no old sports bodies")
  mark("cart")
  check(await until(func():return party.state.is_empty()),"stop snapshot exits the current round")
  check(toys._state().is_empty() and world.backdrop.visible,"stop clears proxy/hold state and restores Greenville")
  mark("stopped")
 await create_timer(.15).timeout
 get_multiplayer().multiplayer_peer=null
 world.free();await process_frame;peer.close()
 print("ROUND_NET_RESULT ",role," failures=",failures)
 quit(failures)
