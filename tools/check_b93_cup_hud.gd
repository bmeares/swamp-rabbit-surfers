extends "res://../tools/check_b81_party_ui.gd"
# b93 Greenville Cup HUD: layout geometry for every view mode and seat count,
# synthetic state.racing snapshots through every HUD state, redraw gating,
# bounded draw cost, and a guest that renders from received snapshots alone.
#   tools/run_check.sh --timeout=400 check_b93_cup_hud
var dashboard: Control
var recorder: Control
var evidence: Dictionary={"checks":[],"layouts":[],"timing":{}}
const RECORDER:='extends "res://party/racing_dashboard.gd"\nvar calls: Array=[]\nvar cues: Array=[]\nfunc _countdown(a,s):calls.append("countdown")\nfunc _go(a,s):calls.append("go")\nfunc _final_lap(a,y,age,s):calls.append("final_lap")\nfunc _wrong_way(a,s,c):calls.append("wrong_way")\nfunc _finish_splash(a,m,age,s):calls.append("finish_splash")\nfunc _live_board(a,l,o,s):calls.append("live_board")\nfunc _banner(at,v,c,s,act,verb,alarm):calls.append("banner:"+v)\nfunc _draw_tower(r,e,s,g):calls.append("tower")\nfunc _chip(card,s):calls.append("chip")\nfunc _split_clock(c):calls.append("split_clock")\nfunc _cue(c):cues.append(c)\n'
func check(ok: bool,label: String,detail: Variant=""):
 checks+=1;failures+=int(not ok);evidence.checks.append({"ok":ok,"label":label,"detail":str(detail) if not ok else ""})
 print("CUP93_HUD ","PASS " if ok else "FAIL ",label," "+str(detail) if not ok else "")

func disjoint_inside(area: Rect2,rects: Array) -> bool:
 for i in rects.size():
  if not area.grow(.5).encloses(rects[i]):return false
  for j in range(i+1,rects.size()):
   if rects[i].intersects(rects[j]):return false
 return true

func geometry_cases():
 var script:=load("res://party/racing_dashboard.gd");var layout_helper: Node=load("res://coop/coop.gd").new()
 for screen: Vector2 in [Vector2(1280,800),Vector2(1920,1080)]:
  for count in range(1,7):
   var rects: Array=[Rect2(Vector2.ZERO,screen)] if count==1 else layout_helper._rects(count,screen)
   var ok:=true;var kinds: Array=[]
   for area: Rect2 in rects:
    var layout: Dictionary=script.view_layout(area);kinds.append(layout.kind)
    var parts: Array=[layout.item,layout.position,layout.gauge,layout.power]
    for key in ["clock","tower","map"]:
     if layout.has(key):parts.append(layout[key])
    ok=ok and disjoint_inside(area,parts)
    # Legibility floor: compact ordinal never below 44 px, labels never below 13.
    ok=ok and roundi((96 if layout.kind=="full" else 64)*layout.scale)>=44 and script.MIN_TEXT>=13
   check(ok,"split %d view(s) at %s: item/position/power/gauge/clock/tower/map inside each view and disjoint"%[count,screen],kinds)
   evidence.layouts.append({"screen":str(screen),"views":count,"kinds":kinds,"ok":ok})
  for count in range(2,7):
   var area:=Rect2(Vector2.ZERO,screen);var shared: Dictionary=script.shared_layout(area,count)
   var parts: Array=shared.cards.duplicate();parts.append_array([shared.map,shared.timer,shared.tower,shared.title])
   check(shared.cards.size()==count and disjoint_inside(area,parts) and shared.cards[0].size.y*1.0>=60,"Shared %d seats at %s: chips, clock, tower and map disjoint and on-screen"%[count,screen],shared)
 check(script.tier(Rect2(0,0,1280,800))=="full" and script.tier(Rect2(0,0,638,800))=="tall" and script.tier(Rect2(0,0,638,398))=="compact" and script.tier(Rect2(0,0,640,400))=="compact","view tiers: single screen full, 2-split tall, quadrant compact")
 var quad: Dictionary=script.view_layout(Rect2(0,0,640,400))
 check(not quad.has("map") and not quad.has("tower") and quad.has("item") and quad.has("position") and quad.has("gauge"),"640x400 quadrant keeps only position, lap, item, power and sprint/speed gauge")
 layout_helper.free()

func rows() -> Array:
 return main.local_riders().map(func(actor):return party.state.roster[party._id(actor)])

func reset_rows():
 var game: RefCounted=party._game_module();var index:=0
 for actor in main.local_riders():
  var row: Dictionary=party.state.roster[party._id(actor)];game._sync_progress(row,200.0-index*5)
  row.finish=-1.0;row.item="";row.boost=0.0;row.shield=0.0;row.race.wrongway=0.0;row.race.offtrack=0.0;row.race.lap_times=[];row.race.feedback={};row.race.place=index+1
  actor.position=game.at_distance(200.0-index*5);actor.race_sprint=1.0;actor.motion_hint=Vector2.ZERO;index+=1
 party.state.racing.shots=[];party.state.racing.finished_at=-1.0;party.state.phase="playing";party.state.elapsed=30.0;party._clock=30.0

func frame(dt:=.05):
 # Real redraw cycle: the engine calls _draw (drawing outside it is invalid).
 recorder.calls.clear();recorder._process(dt);recorder.queue_redraw();await process_frame

func state_cases():
 var source:=GDScript.new();source.source_code=RECORDER
 check(source.reload()==OK,"dashboard draw recorder compiles")
 recorder=source.new();recorder.party=party;root.add_child(recorder);recorder.set_process(false)
 main.coop.set_party_view(0)
 party.state.racing.laps=3;reset_rows()
 var local: Array=recorder.views();var me: String=local[0].id;var row: Dictionary=party.state.roster[me]
 var before: Dictionary=party.state.duplicate(true)
 await frame()
 var m: Dictionary=recorder.model.view(me,local[0].rider)
 check(m.laps==3 and m.lap==1 and m.place==1 and m.field==6,"model reads laps from state.racing (3) and authoritative place",m)
 check(party.state==before,"building and drawing the HUD never mutates the replicated race state")
 party.state.phase="countdown";party.state.countdown=2.4;await frame()
 check("countdown" in recorder.calls and recorder.calls.count("countdown")==6,"countdown draws a 3-2-1 graphic in every separate view",recorder.calls)
 party.state.phase="playing";party.state.elapsed=.3;await frame()
 check("go" in recorder.calls,"GO! burst for the first second of racing")
 party.state.elapsed=30.0;row.item="bubble";await frame()
 check(float(recorder._ages[me].item)<.1 and recorder._animating(),"newly held item starts the roulette reveal (animated)")
 for i in 30:recorder._process(.05)
 check(not recorder._animating(),"roulette settles; nothing animates while steady")
 # Power stacks and sprint meter (driving-side Player contract).
 var rider: Node3D=local[0].rider
 rider.race_power={"speed":2,"sprint":1,"jump":0};rider.race_sprint=.4
 await frame()
 m=recorder.model.view(me,rider)
 check(m.power.speed==2 and is_equal_approx(m.sprint,.4) and recorder.model.power_max("jump")==3,"power stacks and sprint meter read from the rider; max tier is racing_power.MAX_TIER (3)",m)
 rider.race_power={"speed":3,"sprint":1,"jump":0};await frame()
 check(float(recorder._power_ages[me].speed)<.1 and int(recorder._power_ages[me].speed_delta)==1 and recorder._animating(),"collecting a Speed tier ticks the stack up (animated)")
 for i in 20:recorder._process(.05)
 rider.race_power={"speed":2,"sprint":1,"jump":0};await frame()
 check(int(recorder._power_ages[me].speed_delta)==-1 and recorder._animating(),"a knocked-loose tier shows a visible drop")
 # Held sprint is replicated as a motion_hint code (racing_kart.code_of).
 var kart:=load("res://party/racing_kart.gd")
 rider.motion_hint=Vector2(0,1.0+kart.HINT_SPRINT*kart.HINT_STEP);m=recorder.model.view(me,rider)
 var sprinting: bool=m.motion==kart.HINT_SPRINT
 rider.motion_hint=Vector2(0,1.0+kart.HINT_TURBO*kart.HINT_STEP);m=recorder.model.view(me,rider)
 check(sprinting and m.motion==kart.HINT_TURBO,"sprinting and start-turbo states decode from motion_hint like remote riders")
 rider.motion_hint=Vector2.ZERO
 # Loose orbs knocked off a rider show on the minimap until they expire.
 party.state.racing.drops=[{"id":1,"kind":"speed","at":rider.global_position,"until":party.state.elapsed+5.0},{"id":2,"kind":"jump","at":rider.global_position,"until":party.state.elapsed-1.0}]
 recorder._update_maps()
 check(recorder.minimap.maps.all(func(entry):return entry.get("drops",[]).size()==1),"live loose orbs (not expired ones) appear on every minimap")
 party.state.racing.drops=[]
 check(not recorder.minimap.route(recorder.minimap.maps[0].rect).get("roofs",[]).is_empty() if not recorder.minimap.maps.is_empty() else true,"minimap marks the course's rooftop runs from racing_routes")
 # A rider node without the contract properties and a roster without power.
 var bare:=Node3D.new();root.add_child(bare);var saved: Variant=row.race.get("power");row.race.erase("power")
 m=recorder.model.view(me,bare)
 check(m.power.is_empty() and m.sprint<0 and m.speed==0,"a rider node without the contract fields is tolerated (nothing drawn)",m)
 if saved!=null:row.race.power=saved
 bare.free()
 row.race.lap_times=[40.0];await frame()
 check(not recorder.cues.has("party_final_lap") and float(recorder._ages[me].lap)>5,"finishing lap 1 of 3 is not a final lap")
 row.race.lap_times=[40.0,39.2];game_sync(row,2.05);await frame()
 check(float(recorder._ages[me].lap)<.1 and "final_lap" in recorder.calls and recorder.cues.count("party_final_lap")==1,"entering lap 3/3 shows FINAL LAP and requests party_final_lap once",[recorder.calls,recorder.cues])
 m=recorder.model.view(me,local[0].rider)
 check(m.final and m.lap==3 and is_equal_approx(m.last_lap,39.2) and m.lap_delta<0,"final-lap model: lap 3/3, last split 39.2 s, faster delta",m)
 for i in 60:recorder._process(.05)
 row.race.wrongway=1.3;await frame()
 check("wrong_way" in recorder.calls,"wrong-way indicator")
 row.race.wrongway=0.0
 var shooter: Node3D=local[1].rider;var target: Node3D=local[0].rider;var forward: Vector3=-target.global_basis.z
 party.state.racing.shots=[{"id":9,"kind":"confetti","owner":party._id(shooter),"at":target.global_position-forward*8,"forward":forward,"age":.5,"life":3.0,"target":me,"windup":.35}]
 await frame()
 check(recorder.calls.any(func(c):return str(c).begins_with("banner:Popper incoming")) and recorder._animating(),"incoming popper warning pulses for its target",recorder.calls)
 party.state.racing.shots=[]
 # Larger views so every rival seat has a standings tower (tall tier).
 var boxes: Array=[main.coop._p1.box]
 for member in main.coop.members:boxes.append(member.view.box)
 for i in boxes.size():boxes[i].position=Vector2.ZERO;boxes[i].size=Vector2(1280,800) if i==0 else Vector2(638,800)
 row.finish=80.0;row.race.place=1;party.state.racing.finished_at=80.0;await frame()
 check("finish_splash" in recorder.calls,"FINISH! splash on crossing the line")
 for i in 60:recorder._process(.05)
 await frame()
 check(recorder.calls.count("live_board")==1 and recorder.calls.count("tower")==5,"after the splash a non-blocking finish board replaces the finisher's tower while rivals keep racing",recorder.calls)
 main.coop.set_party_view(1);await frame()
 check(recorder.calls.count("chip")==6 and recorder.calls.count("tower")==1 and "split_clock" not in recorder.calls,"Shared view draws one tower and six per-player chips",recorder.calls)
 main.coop.set_party_view(0);await frame()
 check("split_clock" in recorder.calls,"split views share one centre race clock instead of six")

# A rider outside the standings tower (not local, not top 3) changing lap or
# finishing must still repaint the finish board.
func stale_board_case():
 reset_rows();dashboard.set_process(false)
 var extra: Dictionary=party.state.roster[party._id(main.me())].duplicate(true)
 extra.race.place=7;extra.finish=-1.0;extra.race.lap_times=[];party.state.roster["bot97"]=extra
 for i in 60:dashboard._process(.05)
 dashboard._process(.05);var steady: bool=dashboard._needs_redraw()
 extra.race.lap_times=[41.0];dashboard._begin_frame()
 var lap_redraw: bool=dashboard._needs_redraw();dashboard._process(.05)
 extra.finish=90.0;dashboard._begin_frame()
 var finish_redraw: bool=dashboard._needs_redraw()
 check(not steady and lap_redraw and finish_redraw,"finish board repaints when a rider outside the tower completes a lap or finishes",[steady,lap_redraw,finish_redraw,dashboard._animating()])
 party.state.roster.erase("bot97")

# Results: a moment replay longer than the 1.6 s results animation must not
# leave the recap blank, and its countdown must tick with reduced motion on.
func results_cases():
 var feel:=load("res://player/feel_prefs.gd")
 var stub_source:=GDScript.new();stub_source.source_code="extends Node\nvar on:=true\nfunc active() -> bool:return on\n";stub_source.reload()
 var replay: Node=stub_source.new();root.add_child(replay)
 var saved_replay: Node=party._replay;party._replay=replay
 party.state.phase="results";party.state.ranking=party.state.roster.keys();party.state.next_in=7.0
 dashboard.set_process(false)
 for i in 25:dashboard._process(.1);dashboard.queue_redraw();await process_frame
 var during: int=dashboard.recap_count
 replay.on=false;dashboard._process(.1);await process_frame;await process_frame
 check(during==0 and dashboard.recap_count>=1,"recap paints as soon as a 2.5 s moment replay ends (none during it)",[during,dashboard.recap_count])
 feel.set_reduce_motion(true);party._replay=saved_replay
 for i in 20:dashboard._process(.1);await process_frame
 var ticks:=0
 for second in 3:
  party.state.next_in=4.0-second;var before: int=dashboard.recap_count
  dashboard._process(.1);await process_frame
  ticks+=int(dashboard.recap_count>before)
 check(ticks==3,"with reduced motion the 'Next … in Ns' recap repaints every second (%d of 3)"%ticks)
 feel.set_reduce_motion(false);replay.free();party.state.phase="playing"

func game_sync(row: Dictionary,laps: float):
 var game: RefCounted=party._game_module();game._sync_progress(row,game.length*laps)

func redraw_and_cost():
 reset_rows();dashboard.set_process(false)
 for i in 40:dashboard._process(.05)
 dashboard._process(.05)
 var animating: bool=dashboard._animating();var first: PackedInt64Array=dashboard._last_signature.duplicate()
 var steady: bool=dashboard._needs_redraw()
 party.state.roster[party._id(main.me())].item="bubble";dashboard._begin_frame()
 check(not steady and dashboard._needs_redraw(),"steady HUD skips re-recording; a changed value triggers one redraw",{"animating":animating,"before":first,"after":dashboard._last_signature})
 main.coop.set_party_view(0)
 var worst:=0;var total:=0
 for i in 30:
  party.state.elapsed=31.0+i*.1;dashboard._process(.033);dashboard.queue_redraw();await process_frame
  var cost: int=dashboard.draw_usec;worst=maxi(worst,cost);total+=cost
 evidence.timing={"views":6,"mean_usec":total/30,"worst_usec":worst}
 check(total/30<6000,"six-view HUD draw stays bounded (mean %d µs, worst %d µs, headless CPU)"%[total/30,worst],evidence.timing)

func guest_case():
 # Real guest path: snapshot -> wire bytes -> receive_state() on a peer whose
 # _authority() is false. The HUD must build the same model from it alone.
 reset_rows();var me: String=party._id(main.me());var row: Dictionary=party.state.roster[me]
 row.item="confetti";row.race.lap_times=[41.0];row.race.place=3;party.state.roster[party._id(main.local_riders()[1])].finish=70.0
 dashboard._process(0)
 var host_model: Dictionary=dashboard.model.view(me,main.me()).duplicate()
 var wire: PackedByteArray=var_to_bytes(party.state);var totals: Dictionary=party.scores.duplicate()
 var peer:=ENetMultiplayerPeer.new();peer.create_client("127.0.0.1",1)
 party.multiplayer.multiplayer_peer=peer
 check(not party._authority(),"fixture peer is a non-authoritative guest")
 party.receive_state(bytes_to_var(wire),totals)
 var guest: Control=load("res://party/racing_dashboard.gd").new();guest.party=party;root.add_child(guest);guest.set_process(false)
 guest._process(0);var guest_model: Dictionary=guest.model.view(me,main.me())
 var same:=true
 for key in ["place","field","lap","laps","item","finished","last_lap","warning"]:same=same and str(guest_model[key])==str(host_model[key])
 check(same,"guest HUD model from the received snapshot equals the host's",[host_model,guest_model])
 guest.queue_redraw();await process_frame;check(guest.draw_count>=1 and guest.draw_usec>0,"guest dashboard draws from snapshots without host rules")
 guest.free();party.multiplayer.multiplayer_peer=OfflineMultiplayerPeer.new();peer.close()

func run():
 for node in root.get_children():node.process_mode=Node.PROCESS_MODE_DISABLED
 geometry_cases();fixture=load("res://../tools/party_bots_fixture.gd");await setup(6)
 var crew: Array=[]
 for actor in main.local_riders():crew.append({"type":"human","id":party._id(actor),"vehicle":"bmx"})
 check(party.start_round("greenville_race","unity",{"format":"racing","arena_camera":"split","participants":crew}),"actual six-local Cup starts")
 freeze();dashboard=party._hud.get_node("RaceDashboard");dashboard.set_process(false)
 var layer:=CanvasLayer.new();main.add_child(layer);var boxes: Array=[]
 for i in 6:
  var box:=Control.new();layer.add_child(box);boxes.append(box)
  if i==0:main.coop._p1={"box":box}
  else:main.coop.members[i-1].view={"box":box}
 var rects: Array=main.coop._rects(6,Vector2(1280,800))
 for i in 6:boxes[i].position=rects[i].position;boxes[i].size=rects[i].size
 await state_cases();await redraw_and_cost();await stale_board_case();await results_cases();await guest_case()
 if is_instance_valid(recorder):recorder.free()
 main.coop._p1={}
 await clear();evidence.check_count=checks;evidence.failures=failures
 DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://../build/b93/cup-ui"))
 FileAccess.open("res://../build/b93/cup-ui/hud-check.json",FileAccess.WRITE).store_string(JSON.stringify(evidence,"\t"))
 print("CUP93_HUD_RESULT checks=",checks," failures=",failures);quit(int(failures>0))
