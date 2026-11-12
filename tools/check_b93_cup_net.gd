extends "res://../tools/check_b87_racing_net.gd"
# b93 review A1 over two real ENet peers, in real time: a guest riding at 38 m/s
# (a stacked, boosted ride) through (1) a 250 ms burst of late position samples
# and (2) a 250 ms host frame. The host must keep tracking it: no reject, no
# recovery, the cursor at the rider. Movement reaches the host only through the
# guest rider's real MultiplayerSynchronizer.
#   tools/run_check.sh check_b93_cup_net.py
const SPEED93:=38.0
const TICK93:=1.0/60
const STALL_MSEC:=250
func check(value: bool,label: String):
 print("CUP93_NET ",role," ","PASS " if value else "FAIL ",label)
 if not value:failures+=1
func note(id: String,text: String):FileAccess.open(work+"/"+id,FileAccess.WRITE).store_string(text)
func read(id: String) -> String:return FileAccess.get_file_as_string(work+"/"+id)
func run():
 for node in root.get_children():node.process_mode=Node.PROCESS_MODE_DISABLED
 var peer: MultiplayerPeer=await create_peer();get_multiplayer().multiplayer_peer=peer
 check(await until(func():return peer.get_connection_status()==MultiplayerPeer.CONNECTION_CONNECTED and (not get_multiplayer().get_peers().is_empty() if role=="host" else true)),"two actual peers connect")
 var guest: int=get_multiplayer().get_peers()[0] if role=="host" else get_multiplayer().get_unique_id();var gid:=str(guest)
 var world=SessionWorld.new();world.name="Main";root.add_child(world);current_scene=world
 var fx=load("res://../tools/party_bots_fixture.gd")
 for id in [1,guest]:
  var rider=fx.Human.new();rider.name=str(id);world.players.add_child(rider);rider.set_multiplayer_authority(id);rider._build_visual()
 party=load("res://party/competition.gd").new();party.name="Party";party.main=world;world.party=party;world.add_child(party);party.set_physics_process(false)
 if role=="host":
  mark("host_ready");await barrier("guest_ready")
  check(party.start_round("greenville_race","unity",{"format":"practice","participants":[{"type":"human","id":"1"},{"type":"human","id":gid}],"items":false}),"host starts a two-rider race")
  freeze();party.state.phase="playing";party.state.circuit_paused=false;party.state.elapsed=10.0;party._clock=10
  var game: RefCounted=party._game_module();game._ensure()
  # A fully stacked, boosted ride: 38 m/s is inside what the host knows it can do.
  party.state.roster[gid].race.power={"speed":3,"sprint":3,"jump":3}
  party._publish();mark("go")
  await host_side(game,gid)
 else:
  await barrier("host_ready");mark("guest_ready");await barrier("go")
  check(await until(func():return party.state.get("phase","")=="playing" and party.state.has("racing")),"guest sees the race start")
  freeze()
  var game: RefCounted=party._game_module();game._ensure()
  await guest_side(game,world.players.get_node(gid))
 await barrier("done_host" if role=="guest" else "done_guest")
 if role=="host":party.stop_round();await barrier("stopped")
 else:
  check(await until(func():return party.state.is_empty()),"stop clears the guest's race state");mark("stopped")
 get_multiplayer().multiplayer_peer=null;world.queue_free();await process_frame
 var audio: Node=root.get_node("Audio")
 for voice in audio._pool2d+audio._pool3d:voice.stop();voice.stream=null
 for voice in audio.music.sp:voice.stop();voice.stream=null
 await create_timer(.15).timeout
 print("CUP93_NET_RESULT ",role," failures=",failures);quit(failures)

func guest_side(game: RefCounted,actor: Node3D):
 var distance: float=game._projection(actor.position,0,40).get("distance",0.0)
 var frame:=0;var phase:="ride";var phase_from:=0;var held:=0
 # Line up on the road and let the host see it before the ride starts.
 actor.position=game.at_distance(distance)+Vector3.UP*.35;actor.velocity=Vector3.ZERO
 note("placed",str(distance));await barrier("tracking")
 while frame<1500:
  await physics_frame
  frame+=1;distance+=SPEED93*TICK93
  # The rider keeps riding; during the burst its samples simply arrive late.
  if phase=="burst" and held<roundi(STALL_MSEC*.06):held+=1
  else:
   actor.position=game.at_distance(distance)+Vector3.UP*.35;actor.velocity=game.forward_at(distance)*SPEED93
  var since:=frame-phase_from
  if phase=="ride" and since>=120:phase="burst";phase_from=frame
  elif phase=="burst" and since>=90:
   note("burst_done",str(distance));phase="wait_stall";phase_from=frame;mark("stall_please")
  elif phase=="wait_stall" and seen("stalled"):phase="after";phase_from=frame
  elif phase=="after" and since>=120:break
 check(phase=="after","guest rode through the late burst and the host frame at %.0f m/s"%SPEED93)
 note("ridden",str(distance))
 check(await until(func():return seen("done_host")),"host finished judging")
 mark("done_guest")

func host_side(game: RefCounted,gid: String):
 var row: Dictionary=party.state.roster[gid];var frame:=0;var stalled:=false;var tail:=0;var worst:=0.0;var burst_checked:=false
 var puppet: Node3D=party._riders()[gid]
 await barrier("placed")
 var lined: Vector3=game.at_distance(float(read("placed")))+Vector3.UP*.35
 check(await until(func():return puppet.position.distance_to(lined)<.5),"the guest's rider reaches the host through real Sync")
 for n in 30:
  await physics_frame
  party._clock+=TICK93;party.state.elapsed+=TICK93;game.tick(TICK93,party._riders())
 check(bool(row.race.tracked) and int(row.race.get("rejects",0))==0,"the guest starts tracked on the road (cursor %.1f)"%float(row.race.cursor))
 mark("tracking")
 while frame<2400 and tail<40:
  await physics_frame
  frame+=1
  row.boost=5.0
  party._clock+=TICK93;party.state.elapsed+=TICK93;game.tick(TICK93,party._riders())
  worst=maxf(worst,float(row.race.get("offtrack",0.0)))
  if "--trace" in OS.get_cmdline_user_args() and (not bool(row.race.tracked) or frame%30==0):
   print("CUP93_NET_TRACE f=",frame," tracked=",row.race.tracked," cursor=",snappedf(float(row.race.cursor),.1)," at=",snappedf(float(game._projection(puppet.position,float(row.race.cursor),200).get("distance",-1)),.1)," credit=",snappedf(float(row.race.motion_credit),.1)," pace=",snappedf(float(row.race.get("pace",0)),.1)," bound=",snappedf(float(row.race.get("bound",0)),.1)," gap=",snappedf(float(row.race.get("gap",0)),.01)," corner=",snappedf(float(row.race.corner_credit),.1))
  if frame%12==0:party._publish()
  if seen("burst_done") and not burst_checked:
   burst_checked=true
   check(bool(row.race.tracked) and int(row.race.get("rejects",0))==0 and int(row.race.recoveries)==0,"A1: a 250 ms burst of late samples at 38 m/s leaves the guest tracked (cursor %.1f, guest %s, rejects %d)"%[float(row.race.cursor),read("burst_done"),int(row.race.get("rejects",0))])
  if seen("stall_please") and not stalled:
   stalled=true;OS.delay_msec(STALL_MSEC);mark("stalled")
  if seen("ridden"):tail+=1
 var ridden:=float(read("ridden")) if seen("ridden") else -1.0
 check(stalled and ridden>0,"host stalled one %d ms frame while the guest rode on"%STALL_MSEC)
 check(bool(row.race.tracked) and int(row.race.get("rejects",0))==0,"A1: the guest is still tracked after the host frame (rejects %d, longest untracked %.2f s)"%[int(row.race.get("rejects",0)),worst])
 check(int(row.race.recoveries)==0 and not party.state.racing.events.any(func(e):return e.kind=="recover"),"A1: no recovery or teleport was issued")
 check(absf(float(row.race.cursor)-ridden)<4.0,"A1: the host's cursor is at the guest (cursor %.1f m, guest rode to %.1f m)"%[float(row.race.cursor),ridden])
 check(int(row.race.lap)==clampi(1+floori(ridden/float(game.length)),1,int(game.laps)),"A1: laps keep counting (lap %d)"%int(row.race.lap))
 mark("done_host")
