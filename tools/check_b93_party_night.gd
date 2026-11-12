extends "res://../tools/check_b81_party_ui.gd"
# b93 whole-product Party path on real fixed physics frames: real host CPUs, real rigid props,
# the normal countdown -> play -> results -> next-event loop, no phase is forced.
#   tools/run_check.sh --fps --timeout=1500 check_b93_party_night            every scenario
#   tools/run_check.sh --fps --timeout=900 check_b93_party_night -- --only=night_bots
# Scenarios (--only=a,b):
#   night_bots     full-length Party Games night (five events), one seat + five CPUs
#   night_shared2  the same night with two couch seats in the Shared view (clocks cut to CLOCK_CUT s)
#   night_split4   the same night with four couch seats in Split view (clocks cut)
#   cup            a full three-course Greenville Cup series (victory lap -> results board -> next race)
#   practice       one Practice round of each of the seven kinds (clocks cut), then Play again
#   switching      Party Games -> Cup -> Practice in one session, then Return (Story state restored)
# Between consecutive events it asserts that no rider carries state from the previous game:
# helper nodes, metas, party_stats flags, collision layers, hidden visuals, knock/ghost state,
# comic_fx pools, per-kind state keys, cameras and name tags. Evidence: build/b93/party-night/night.json
const CUP=preload("res://party/greenville_cup.gd")
const PLAYLIST=preload("res://party/playlist.gd")
const CLOCK_CUT:=14.0
const DT:=1.0/60.0
const PROBE=preload("res://../tools/party_night_probe.gd")
const GAME_KINDS=preload("res://party/game_kinds.gd")
var evidence: Dictionary={}
var only: Array=[]
var humans: Array=[]
var original: Dictionary={}

func check(value: bool,label: String,detail: Variant=""):
 checks+=1;failures+=int(not value)
 print("NIGHT93 ","PASS " if value else "FAIL ",label,"" if value else " "+str(detail))

func wanted(scenario: String) -> bool: return only.is_empty() or scenario in only

func step(count:=1):
 for index in count:
  await physics_frame
  for rider in humans:
   if is_instance_valid(rider): rider._physics_process_body(DT)

func begin_session(seats: int,shared: bool):
 await setup(seats);party.name="Party";party.set_physics_process(true)
 main.coop.shared=shared
 humans=main.players.get_children()
 for rider in humans: rider._build_visual()
 party.set_camera_view("shared" if shared else "split")
 original.clear()
 for rider in humans: original[party._id(rider)]=signature(rider)

func end_session():
 paused=false
 if not party.state.is_empty(): party.stop_round()
 humans.clear();main.free();await frames(2)

func crew(seats: int,total:=6) -> Array:
 var cards: Array=[]
 for rider in humans: cards.append({"type":"human","id":party._id(rider)})
 while cards.size()<total: cards.append({"type":"bot","difficulty":"normal","vehicle":["bike","skates","cart","bmx","scooter"][cards.size()%5]})
 return cards

func signature(rider: Node) -> Dictionary: return PROBE.signature(rider)
func leaks(kind: String) -> Array: return PROBE.leaks(party,kind,original)

func view_ok(shared: bool) -> Array:
 var bad: Array=[]
 var seats:=humans.size()
 var overview: bool=is_instance_valid(party._arena_camera) and party._arena_camera.enabled()
 if overview!=(shared and seats>1): bad.append(["arena overview",overview,"shared",shared,"seats",seats])
 if seats>1 and main.coop._party_view!=(1 if shared else 0): bad.append(["coop party view",main.coop._party_view])
 if party.camera_view()!=("shared" if shared else "split"): bad.append(["camera_view",party.camera_view()])
 return bad

func labels_ok() -> Array:
 var bad: Array=[]
 tags._process(DT)
 for id in party.state.roster:
  if party.participant_name(str(id)).strip_edges()=="": bad.append([id,"blank name"])
 return bad

# Plays the current event from countdown to results on real frames; returns what happened.
func play_event(cut: bool,shared: bool,expect_kind: String,first: bool) -> Dictionary:
 var out: Dictionary={"kind":str(party.state.kind),"stage":int(party.state.stage_number),"round":int(party.state.round)}
 check(out.kind==expect_kind,"stage %d is %s" % [out.stage,expect_kind],out.kind)
 var countdown_frames:=0
 while party.state.get("phase","")=="countdown" and countdown_frames<600: await step();countdown_frames+=1
 out.countdown_s=snappedf(countdown_frames*DT,.05)
 check(party.state.get("phase","")=="playing","%s countdown hands over to play" % expect_kind,party.state.get("phase",""))
 check(absf(out.countdown_s-(3.0 if first else party.CONTINUE_COUNTDOWN))<.25,"%s countdown lasts %.1f s" % [expect_kind,3.0 if first else party.CONTINUE_COUNTDOWN],out.countdown_s)
 await step(3)
 var found:=leaks(expect_kind)
 check(found.is_empty(),"%s starts clean: no rider/state carry-over from the previous event" % expect_kind,found)
 check(view_ok(shared).is_empty(),"%s uses the chosen %s view" % [expect_kind,"Shared" if shared else "Split"],view_ok(shared))
 check(labels_ok().is_empty(),"%s name tags resolve for every rider" % expect_kind,labels_ok())
 var copy: Dictionary=GAME_KINDS.of(expect_kind)
 check(str(copy.get("title",""))!="" and str(copy.get("goal",""))!="","%s has descriptor copy" % expect_kind)
 if cut: party.state.remaining=minf(float(party.state.remaining),CLOCK_CUT)
 var frames_played:=0;var moved:=0.0;var previous: Dictionary={};var nonfinite:=false;var worst_down:=0.0;var down: Dictionary={}
 var limit:=roundi(260.0/DT)
 while party.state.get("phase","")=="playing" and frames_played<limit:
  await step();frames_played+=1
  if frames_played%6!=0: continue
  var riders: Dictionary=party._riders()
  for id in party.state.roster:
   var actor: Node3D=riders.get(id)
   if not is_instance_valid(actor): continue
   if not actor.global_position.is_finite(): nonfinite=true
   if previous.has(id) and actor.global_position.distance_to(previous[id])<8: moved+=actor.global_position.distance_to(previous[id])
   previous[id]=actor.global_position
   if actor.is_multiplayer_authority() and float(actor.knock_t)>0: down[id]=float(down.get(id,0))+6*DT
   else: down[id]=0.0
   worst_down=maxf(worst_down,float(down[id]))
 out.play_s=snappedf(frames_played*DT,.1);out.moved_m=snappedf(moved,.1);out.worst_down_s=snappedf(worst_down,.1)
 check(party.state.get("phase","")=="results","%s reaches results on its own" % expect_kind,[party.state.get("phase",""),out.play_s])
 check(not nonfinite and moved>8,"%s has finite, real movement (%.0f m)" % [expect_kind,moved])
 out.awards=party.state.get("fun_awards",[]).size()
 out.metrics=party.state.get("event_metrics",[])
 party._hud_text()
 out.headline=party.result_headline()
 out.card=str(party._label.text)
 return out

func results_checks(out: Dictionary,expect_mvp: bool):
 var kind: String=out.kind
 check(str(out.headline)!="" and not str(out.headline).contains("%"),"%s results card has a headline" % kind,out.headline)
 if kind!="greenville_race":
  check(party._result_card.visible and str(out.card).length()>8,"%s results card is shown with its score lines" % kind,out.card)
  if expect_mvp: check(int(out.awards)>=1 and str(out.card).contains("★"),"%s results card carries an MVP line" % kind,[out.awards,out.card])
 for decoration in [party._play_card,party._play_clock,party._play_controls]:
  if decoration.visible: check(false,"%s match HUD is hidden on the results card" % kind,decoration.name);break

# ------------------------------------------------------------------------------- scenarios
func night(label: String,seats: int,shared: bool,cut: bool):
 await begin_session(seats,shared)
 var rows: Array=[]
 var lineup: Array=PLAYLIST.party_games(0)
 check(lineup.size()==CUP.MAX_EVENTS and lineup.map(func(entry):return entry.kind)==["soccer","shootout","platform_climb","baseball","duck_derby"],label+": lineup is soccer, Foam Tag, Bounce Bump, Fort Fight, Duck Derby")
 check(party.start_round("soccer","unity",{"format":"cup","participants":crew(seats),"arena_camera":"shared" if shared else "split"}),label+": Party Games night starts from the lobby config")
 check(party.state.roster.size()==6 and party.state.starting_teams==[3,3],label+": six riders on even Blue/Gold teams",party.state.get("starting_teams"))
 for index in lineup.size():
  var kind: String=lineup[index].kind
  var before_cup: Dictionary=party.state.cup.duplicate(true)
  check(CUP.finale_next(before_cup)==(index==CUP.MAX_EVENTS-1),"%s: %s %s the finale" % [label,kind,"is" if index==CUP.MAX_EVENTS-1 else "is not"])
  var out: Dictionary=await play_event(cut,shared,kind,index==0)
  results_checks(out,not cut) # a 14 s event can end with no scoring play; full-length nights must name an MVP
  var event: Dictionary=party.state.cup.events.back() if party.state.cup.events.size()==index+1 else {}
  check(not event.is_empty() and str(event.id)=="%d:%s" % [index+1,kind],"%s: %s is recorded once in the ledger" % [label,kind],party.state.cup.get("events"))
  var top:=3*CUP.weight(index)
  check(not event.is_empty() and (int(event.points[0])+int(event.points[1])) in [top,2*CUP.weight(index)] and bool(event.get("finale",false))==(index==CUP.MAX_EVENTS-1),"%s: %s awards %s points" % [label,kind,"double" if index==CUP.MAX_EVENTS-1 else "single"],event)
  out.cup=CUP.totals(party.state.cup)
  if index<lineup.size()-1:
   check(not party.state.get("cup_complete",false) and str(party.state.next_kind)==lineup[index+1].kind,"%s: results announce %s next" % [label,lineup[index+1].kind])
   check(str(out.card).contains("FINALE x2")==(index==CUP.MAX_EVENTS-2),"%s: only the card before the finale announces FINALE x2" % label,out.card)
   var wait:=0
   var round_id:=int(party.state.round)
   while int(party.state.get("round",-1))==round_id and wait<900: await step();wait+=1
   out.results_s=snappedf(wait*DT,.05)
   check(absf(out.results_s-party.RESULTS_SECONDS)<.3,"%s: %s results hold %.1f s before the next countdown" % [label,kind,party.RESULTS_SECONDS],out.results_s)
  else:
   check(party.state.get("cup_complete",false) and CUP.normalized(party.state.cup).complete,"%s: the night ends after the Derby finale" % label)
   check(party.result_headline().contains("Party Games"),"%s: final card names the champions" % label,party.result_headline())
   await step(120)
   check(party.state.phase=="results" and party.state.get("cup_complete",false),"%s: the final podium waits for the host" % label)
  rows.append(out)
 evidence[label]=rows
 party.stop_round();await step(3)
 story_restored(label)
 await end_session()

func story_restored(label: String):
 var bad: Array=PROBE.unrestored(party,humans,original)
 check(bad.is_empty(),label+": Return hands every seat back as it was before Party",bad)
 check(party.state.is_empty() and not is_instance_valid(party._world) and (not is_instance_valid(party._arena_camera) or not party._arena_camera.enabled()),label+": stage, course and overview camera are released")
 check(not is_instance_valid(party._bots) or party._bots.actors.is_empty(),label+": CPUs leave with the round")

func cup_series():
 await begin_session(1,false)
 var rows: Array=[]
 check(party.start_round("greenville_race","unity",{"format":"racing","participants":crew(1)}),"cup: Greenville Cup series starts")
 var courses: Array=party.state.config.playlist.map(func(entry):return entry.course)
 check(courses==["unity","downtown","falls"] and int(party.state.config.circuit_rounds)==3,"cup: three courses in order",courses)
 for index in 3:
  check(str(party.state.course)==courses[index],"cup: race %d runs %s" % [index+1,courses[index]],party.state.course)
  var game: RefCounted=party._game_module()
  var out: Dictionary=await play_event(false,false,"greenville_race",index==0)
  results_checks(out,false)
  var finished: Array=party.state.roster.keys().filter(func(id):return float(party.state.roster[id].finish)>=0)
  out.finished=finished.size()
  check(finished.size()>=5,"cup: the CPU field finishes race %d" % (index+1),finished.size())
  check(party.state.race_series.events.size()==index+1 and party.state.race_series.events.back().course==courses[index],"cup: race %d is recorded once in the series" % (index+1))
  var total:=0
  for value in party.scores.values(): total+=int(value)
  out.points_total=total
  check(party.scores.size()==6 and total>0,"cup: series points carry across races",party.scores)
  var board: Node=party._hud.get_node_or_null("RaceDashboard")
  check(is_instance_valid(board) and board.visible,"cup: the racing dashboard owns the results board")
  for decoration in [party._result_card,party._label,party._play_card]:
   if decoration.visible: check(false,"cup: the generic results card stays hidden under the board",decoration.name);break
  # Victory lap: finishers are ghosted and input-locked but keep moving until the board hands over.
  var ghosts: Array=finished.filter(func(id):return int(party._riders()[id].collision_layer)==0)
  check(ghosts.size()==finished.size(),"cup: finishers are ghosted for the victory lap",[ghosts.size(),finished.size()])
  if index<2:
   check(str(party.state.next_kind)=="greenville_race" and str(party.state.scheduled_course)==courses[index+1],"cup: the board announces %s next" % courses[index+1],party.state.get("scheduled_course"))
   var wait:=0;var round_id:=int(party.state.round)
   while int(party.state.get("round",-1))==round_id and wait<900: await step();wait+=1
   out.results_s=snappedf(wait*DT,.05)
   check(absf(out.results_s-party.RESULTS_SECONDS)<.3,"cup: results hold %.1f s, then the next race counts down" % party.RESULTS_SECONDS,out.results_s)
   check(party._game_module()==game and str(party.state.course)==courses[index+1] and party.state.phase=="countdown","cup: the victory lap hands over to the next course")
  else:
   check(party.state.get("cup_complete",false) and party.result_headline().contains("Greenville Cup"),"cup: the third race crowns a champion",party.result_headline())
  rows.append(out)
 evidence["cup"]=rows
 party.stop_round();await step(3);story_restored("cup")
 await end_session()

func practice_each():
 await begin_session(2,true)
 var rows: Array=[]
 for kind: String in PLAYLIST.KINDS:
  var course:="downtown" if kind=="manhunt" else "falls" if kind=="duck_derby" else "unity"
  check(party.start_round(kind,course,{"format":"practice","participants":crew(2)}),"practice: %s starts" % kind)
  check(party.state.config.format=="practice" and int(party.state.config.circuit_rounds)==0 and party.state.config.playlist.is_empty(),"practice: %s is a single event" % kind)
  var out: Dictionary=await play_event(true,true,kind,true)
  results_checks(out,false)
  check(str(party.state.next_kind)==kind and not party.state.get("cup_complete",false),"practice: %s offers the same event again" % kind)
  out.rematch=party.rematch()
  check(out.rematch and party.state.phase=="countdown" and str(party.state.kind)==kind and int(party.state.stage_number)==1,"practice: Play again restarts %s" % kind)
  await step(5)
  check(leaks(kind).is_empty(),"practice: %s replay starts clean" % kind,leaks(kind))
  rows.append(out)
 evidence["practice"]=rows
 party.stop_round();await step(3);story_restored("practice")
 await end_session()

func switching():
 await begin_session(2,true)
 check(party.start_round("soccer","unity",{"format":"cup","participants":crew(2)}),"switch: Party Games starts")
 await play_event(true,true,"soccer",true)
 var wait:=0;var round_id:=int(party.state.round)
 while int(party.state.get("round",-1))==round_id and wait<900: await step();wait+=1
 check(str(party.state.kind)=="shootout" and int(party.state.stage_number)==2,"switch: night advances to Foam Tag")
 await step(200)
 # Host opens the lobby mid-night and starts the Cup instead (Split), exactly as launch_choice does.
 party.set_camera_view("split");main.coop.shared=false
 check(party.start_round("greenville_race","unity",{"format":"racing","participants":crew(2),"arena_camera":"split"}),"switch: Cup starts over a running Party Games night")
 check(int(party.state.stage_number)==1 and not party.state.has("shootout") and party.state.cup.events.is_empty() and party.scores.is_empty(),"switch: the Cup starts a fresh series (no Party Games ledger or scores)",[party.state.get("stage_number"),party.scores])
 while party.state.phase=="countdown": await step()
 await step(5)
 check(leaks("greenville_race").is_empty(),"switch: Cup riders carry nothing from Foam Tag",leaks("greenville_race"))
 check(view_ok(false).is_empty(),"switch: Cup uses Split after the Shared night",view_ok(false))
 await step(300)
 party.set_camera_view("shared");main.coop.shared=true
 check(party.start_round("platform_climb","downtown",{"format":"practice","participants":crew(2),"arena_camera":"shared"}),"switch: Practice Bounce Bump starts over a running Cup race")
 check(not party.state.has("race_series") and not party.state.has("racing") and party.scores.is_empty() or party.state.config.format=="practice","switch: Practice has no series state")
 while party.state.phase=="countdown": await step()
 await step(5)
 check(leaks("platform_climb").is_empty(),"switch: Bounce riders carry nothing from the Cup",leaks("platform_climb"))
 check(view_ok(true).is_empty(),"switch: Practice returns to the Shared view",view_ok(true))
 await step(120)
 # Story <-> Party: Return restores the Story rider; a second Party entry starts clean.
 party.stop_round();await step(3);story_restored("switch")
 check(party.start_round("duck_derby","falls",{"format":"practice","participants":crew(2)}),"switch: Party can be re-entered after Return")
 while party.state.phase=="countdown": await step()
 await step(5)
 check(leaks("duck_derby").is_empty(),"switch: re-entry starts clean",leaks("duck_derby"))
 party.stop_round();await step(3);story_restored("switch re-entry")
 await end_session()

func run():
 for node in root.get_children(): node.process_mode=Node.PROCESS_MODE_DISABLED
 for arg: String in OS.get_cmdline_user_args():
  if arg.begins_with("--only="): only=Array(arg.trim_prefix("--only=").split(","))
 fixture=load("res://../tools/party_bots_fixture.gd")
 if wanted("night_bots"): await night("night_bots",1,false,false)
 if wanted("night_shared2"): await night("night_shared2",2,true,true)
 if wanted("night_split4"): await night("night_split4",4,false,true)
 if wanted("cup"): await cup_series()
 if wanted("practice"): await practice_each()
 if wanted("switching"): await switching()
 DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://../build/b93/party-night"))
 var path:="res://../build/b93/party-night/night%s.json" % ("" if only.is_empty() else "-"+"-".join(only))
 FileAccess.open(path,FileAccess.WRITE).store_string(JSON.stringify(evidence,"  "))
 print("NIGHT93_RESULT ",checks," checks ",failures," failures");quit(1 if failures else 0)
