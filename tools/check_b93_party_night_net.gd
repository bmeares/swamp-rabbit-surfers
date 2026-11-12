extends "res://../tools/check_b81_party_net.gd"
# b93 two-peer Party night over real ENet (run through check_b93_party_night_net.py, real time, no
# --fixed-fps): the host runs the unforced countdown -> play -> results -> next-event loop for all
# five Party Games events and then a three-race Greenville Cup; the guest only ever sees snapshots.
# Play clocks are cut to CLOCK_CUT s after each event starts (transitions are what is under test).
# The guest asserts, for every event: the stage arrives in order, its own rider carries nothing
# from the previous game, exactly one course/world exists, the results card and MVP list match the
# host's, the ledger matches, the finale is the last event, and Return restores its rider.
const PROBE=preload("res://../tools/party_night_probe.gd")
const PLAYLIST=preload("res://party/playlist.gd")
const CLOCK_CUT:=10.0
const DT:=1.0/60.0
var world: Node
var own: Node3D
var original: Dictionary={}

func check(value: bool,label: String,detail: Variant=""):
 print("NIGHT93_NET ",role," ","PASS " if value else "FAIL ",label,"" if value else " "+str(detail))
 if not value:failures+=1

func wait(test: Callable,seconds:=40.0) -> bool:
 var end:=Time.get_ticks_msec()+int(seconds*1000)
 while not test.call() and Time.get_ticks_msec()<end:
  await physics_frame
  if is_instance_valid(own): own._physics_process_body(DT)
 return bool(test.call())

func barrier(key: String,seconds:=40.0): check(await wait(func():return seen(key),seconds),"barrier "+key)
func put(key: String,value: Variant): FileAccess.open(work+"/"+key+".json",FileAccess.WRITE).store_string(JSON.stringify(value));mark(key)
func take(key: String) -> Variant: return JSON.parse_string(FileAccess.get_file_as_string(work+"/"+key+".json"))

func summary() -> Dictionary:
 var cup: Dictionary=CUP.normalized(party.state.get("cup",{}))
 return {"kind":str(party.state.kind),"course":str(party.state.course),"round":int(party.state.round),"stage":int(party.state.stage_number),"events":cup.events.map(func(event):return [str(event.id),event.points]),"totals":cup.totals,"awards":party.state.get("fun_awards",[]).map(func(award):return [str(award.id),str(award.title),int(award.value)]),"headline":party.result_headline(),"next":str(party.state.get("next_kind","")),"complete":bool(party.state.get("cup_complete",false)),"races":party.state.get("race_series",{}).get("events",[]).size(),"scores":party.scores.size()}

# One event from the host's side: real countdown, cut clock, real results; the guest acknowledges each phase.
func host_event(tag: String,kind: String) -> Dictionary:
 check(str(party.state.kind)==kind and party.state.phase=="countdown",tag+" host counts down "+kind,[party.state.get("kind"),party.state.get("phase")])
 check(await wait(func():return party.state.get("phase","")=="playing",8.0),tag+" host reaches play")
 check(PROBE.leaks(party,kind,original).is_empty(),tag+" host riders start clean",PROBE.leaks(party,kind,original))
 mark(tag+"_playing");await barrier(tag+"_guest_playing")
 party.state.remaining=minf(float(party.state.remaining),CLOCK_CUT)
 check(await wait(func():return party.state.get("phase","")=="results",CLOCK_CUT+20.0),tag+" host reaches results on its own")
 var out:=summary();put(tag+"_results",out)
 return out

func guest_event(tag: String,kind: String,round_before: int) -> Dictionary:
 check(await wait(func():return int(party.state.get("round",-1))>round_before and str(party.state.get("kind",""))==kind,30.0),tag+" guest receives "+kind,[party.state.get("kind"),party.state.get("round")])
 await barrier(tag+"_playing")
 check(await wait(func():return party.state.get("phase","")=="playing",10.0),tag+" guest sees play")
 await wait(func():return false,.4)
 var found:=PROBE.leaks(party,kind,original,true)
 check(found.is_empty(),tag+" guest rider and state start clean",found)
 check(party._riders().size()==party.state.roster.size() and party.state.roster.size()==6,tag+" guest has all six riders (remote CPUs included)",[party._riders().size(),party.state.roster.size()])
 mark(tag+"_guest_playing")
 await barrier(tag+"_results",CLOCK_CUT+40.0)
 var host: Dictionary=take(tag+"_results")
 check(await wait(func():return party.state.get("phase","")=="results" and int(party.state.round)==int(host.round),10.0),tag+" guest sees results")
 var mine:=summary()
 for key in ["kind","stage","events","totals","awards","headline","next","complete","races","scores"]:
  # The host's summary went through a JSON file (ints come back as floats): compare both sides after the same round trip.
  check(JSON.stringify(JSON.parse_string(JSON.stringify(mine[key])))==JSON.stringify(host[key]),tag+" guest "+key+" matches the host",[mine[key],host[key]])
 party._hud_text()
 if kind=="greenville_race": check(is_instance_valid(party._hud.get_node_or_null("RaceDashboard")) and not party._result_card.visible,tag+" guest shows the racing board, not the generic card")
 else: check(party._result_card.visible and str(party._label.text).length()>8,tag+" guest shows the results card",party._label.text)
 return mine

func run():
 for node in root.get_children():node.process_mode=Node.PROCESS_MODE_DISABLED
 var peer:=ENetMultiplayerPeer.new()
 var err:=peer.create_server(port,1) if role=="host" else peer.create_client("127.0.0.1",port)
 check(err==OK,"ENet socket opens");get_multiplayer().multiplayer_peer=peer
 check(await until(func():return peer.get_connection_status()==MultiplayerPeer.CONNECTION_CONNECTED and (not get_multiplayer().get_peers().is_empty() if role=="host" else true)),"two real peers connect")
 var guest: int=get_multiplayer().get_peers()[0] if role=="host" else get_multiplayer().get_unique_id();var gid:=str(guest)
 world=SessionWorld.new();world.name="Main";root.add_child(world);current_scene=world
 var fx: Script=load("res://../tools/party_bots_fixture.gd")
 for id: int in [1,guest]:
  var rider: Node3D=fx.Human.new();rider.name=str(id);world.players.add_child(rider);rider.set_multiplayer_authority(id);rider._build_visual()
 var floor_body:=StaticBody3D.new();var shape:=CollisionShape3D.new();var box:=BoxShape3D.new();box.size=Vector3(5000,1,5000);shape.shape=box;floor_body.position.y=-.5;floor_body.add_child(shape);world.add_child(floor_body)
 party=load("res://party/competition.gd").new();party.name="Party";party.main=world;world.party=party;world.add_child(party)
 own=world.me()
 for rider in world.players.get_children(): original[str(rider.name)]=PROBE.signature(rider)
 var crew: Array=[{"type":"human","id":"1"},{"type":"human","id":gid}]
 for index in 4:crew.append({"type":"bot","difficulty":"normal","vehicle":["bike","skates","cart","bmx"][index]})
 var lineup: Array=PLAYLIST.party_games(0).map(func(entry):return entry.kind)
 # ---------------------------------------------------------------- Party Games night
 if role=="host":
  await barrier("guest_ready")
  check(party.start_round("soccer","unity",{"format":"cup","participants":crew}),"host starts the Party Games night")
  for index in lineup.size():
   var tag:="night%d" % (index+1)
   var out: Dictionary=await host_event(tag,lineup[index])
   check(out.events.size()==index+1 and out.complete==(index==lineup.size()-1),tag+" ledger has one entry per event; only the finale completes the night",out)
   await barrier(tag+"_guest_results")
   if index<lineup.size()-1:
    var round_id:=int(party.state.round)
    check(await wait(func():return int(party.state.get("round",-1))>round_id,party.RESULTS_SECONDS+6.0),tag+" host advances automatically after the results hold")
  check(party.state.get("cup_complete",false),"host: the night ends on the Derby finale")
  party.stop_round();mark("night_stopped")
 else:
  mark("guest_ready")
  var round_before:=-1
  for index in lineup.size():
   var tag:="night%d" % (index+1)
   var mine: Dictionary=await guest_event(tag,lineup[index],round_before)
   round_before=int(mine.round)
   check(mine.stage==index+1,tag+" is stage %d on the guest" % (index+1))
   if index==lineup.size()-2: check(str(party._label.text).contains("FINALE x2"),tag+" guest card announces the double-points finale",party._label.text)
   if index==lineup.size()-1:
    var last: Array=mine.events.back()
    check(mine.complete and str(last[0])=="5:duck_derby" and (int(last[1][0])+int(last[1][1])) in [6,4],"guest: the Derby is the last event and scores double",last)
   mark(tag+"_guest_results")
  await barrier("night_stopped")
  check(await wait(func():return party.state.is_empty(),10.0),"guest: Return reaches the guest")
  await wait(func():return false,.3)
  check(PROBE.unrestored(party,[own],original).is_empty(),"guest: Return hands its rider back as it was",PROBE.unrestored(party,[own],original))
  check(not is_instance_valid(party._world) and (not is_instance_valid(party._bots) or party._bots.actors.is_empty()),"guest: course and remote CPUs are released")
  mark("guest_between")
 # ---------------------------------------------------------------- Greenville Cup series
 var courses:=["unity","downtown","falls"]
 if role=="host":
  await barrier("guest_between")
  check(party.start_round("greenville_race","unity",{"format":"racing","participants":crew}),"host starts the Greenville Cup after the night")
  check(party.state.cup.events.is_empty() and party.scores.is_empty(),"host: the Cup series starts with an empty ledger")
  for index in 3:
   var tag:="cup%d" % (index+1)
   check(str(party.state.course)==courses[index],tag+" host course is "+courses[index],party.state.get("course"))
   var out: Dictionary=await host_event(tag,"greenville_race")
   check(int(out.races)==index+1 and int(out.scores)==6 and out.complete==(index==2),tag+" series records the race; the third completes the Cup",out)
   await barrier(tag+"_guest_results")
   if index<2:
    var round_id:=int(party.state.round)
    check(await wait(func():return int(party.state.get("round",-1))>round_id,party.RESULTS_SECONDS+6.0),tag+" host starts the next race after the board")
  party.stop_round();mark("cup_stopped")
 else:
  var round_before:=-1
  for index in 3:
   var tag:="cup%d" % (index+1)
   var mine: Dictionary=await guest_event(tag,"greenville_race",round_before)
   round_before=int(mine.round)
   check(str(mine.course)==courses[index],tag+" guest races "+courses[index],mine.course)
   mark(tag+"_guest_results")
  await barrier("cup_stopped")
  check(await wait(func():return party.state.is_empty(),10.0),"guest: the Cup Return reaches the guest")
  await wait(func():return false,.3)
  check(PROBE.unrestored(party,[own],original).is_empty(),"guest: rider restored after the Cup",PROBE.unrestored(party,[own],original))
  mark("all_done")
 if role=="host":await barrier("all_done")
 get_multiplayer().multiplayer_peer=null;world.queue_free();await process_frame
 var audio: Node=root.get_node("Audio")
 for voice in audio._pool2d+audio._pool3d:voice.stop();voice.stream=null
 for voice in audio.music.sp:voice.stop();voice.stream=null
 await create_timer(.15).timeout
 print("NIGHT93_NET_RESULT ",role," failures=",failures);quit(failures)
