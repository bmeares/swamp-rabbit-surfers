extends "res://../tools/check_b81_party_ui.gd"
# The renderer consumes recap_model directly; assert actual completed ledgers.
var dashboard: Control
const IDS87:=["1","local2","local3"]
func check(value: bool,label: String,detail: Variant=""):
 checks+=1;print("RACE87_PRESENT ","PASS " if value else "FAIL ",label," "+str(detail) if not value else "")
 if not value:failures+=1
func columns(model: Dictionary) -> Array:
 var out: Array=[]
 for column: Array in model.columns:out.append(column[1])
 return out
func entry(model: Dictionary,id: String) -> Dictionary:
 for row: Dictionary in model.rows:
  if row.id==id:return row
 return {}
func finish(times: Array):
 freeze();party.state.phase="playing";party.state.circuit_paused=false
 for i in IDS87.size():party.state.roster[IDS87[i]].finish=float(times[i])
 party._finish();dashboard.set_process(false)
func next_race():
 check(party.advance_stage(),"actual Cup advances to next race");freeze();dashboard.set_process(false)
func audio_cases():
 var sound: Node=load("res://party/audio.gd").new()
 var game: RefCounted=party._game_module()
 for kind in ["tag","guard"]:
  for seat in ["1","local2","local3"]:
   sound.previous={};sound.observe(party.state,[seat])
   game._event(kind,"local2",main.me().position,.8,"1")
   var wanted: Array=[] if seat=="local3" else ["party_race_hit" if kind=="tag" else "party_race_guard"]
   check(sound.observe(party.state,[seat])==wanted,kind+" semantic cue belongs to attacker and victim · "+seat)
   check(sound.observe(party.state,[seat]).is_empty(),kind+" duplicate snapshot never repeats · "+seat)
 sound.free()
func run():
 for node in root.get_children():node.process_mode=Node.PROCESS_MODE_DISABLED
 fixture=load("res://../tools/party_bots_fixture.gd");await setup(3)
 var crew: Array=[]
 for id: String in IDS87:crew.append({"type":"human","id":id,"vehicle":"bmx"})
 check(party.start_round("greenville_race","unity",{"format":"racing","participants":crew}),"actual three-rider Cup starts")
 freeze();dashboard=party._hud.get_node("RaceDashboard");dashboard.set_process(false)
 party.state.roster.local3.race.progress=party._game_module().length*.5
 finish([38.2,40.1,-1.0])
 var model: Dictionary=dashboard.recap_model()
 check(model.series and not model.complete and columns(model)==["TIME","EARNED","TOTAL"],"mid-Cup recap distinguishes time, earned points and cumulative total")
 check(entry(model,"1").values==["38.2s","+12","12"] and entry(model,"local2").values==["40.1s","+9","9"],"mid-Cup cells reflect actual authoritative event awards")
 var laps: int=int(party.state.racing.laps)
 check(entry(model,"local3").values==["DNF · %d%%"%roundi(50.0/laps),"+7","7"],"unfinished racer's DNF percentage uses the published lap count (%d) and earned points"%laps)
 next_race();finish([35.0,42.0,39.0]);model=dashboard.recap_model()
 check(model.ranking==["1","local3","local2"] and entry(model,"1").values==["35.0s","+12","24"] and entry(model,"local3").values==["39.0s","+9","16"],"race-two order and earned/+total come from current ledger")
 next_race();finish([43.0,37.0,40.0]);model=dashboard.recap_model()
 check(model.complete and columns(model)==["R1","R2","R3","TOTAL"],"completed Cup exposes per-race points and total rather than current times")
 check(party.state.ranking==["local2","local3","1"] and model.ranking==["1","local2","local3"],"Cup champion stays first after finishing third in the last race")
 check(entry(model,"1").values==["12","12","7","31"] and entry(model,"local2").values==["9","7","12","28"] and entry(model,"local3").values==["7","9","9","25"],"final cells exactly reconcile all three authoritative race ledgers")
 check(entry(model,"1").place==1 and entry(model,"local2").place==2 and entry(model,"local3").place==3,"final recap uses Cup placement rather than final-race placement")
 check(party.rematch(),"shared-tie scenario starts a fresh actual Cup");freeze();dashboard.set_process(false)
 finish([35.0,38.0,40.0]);next_race();finish([38.0,35.0,40.0]);next_race();finish([40.0,40.0,35.0]);model=dashboard.recap_model()
 check(party.scores=={"1":30,"local2":30,"local3":26} and entry(model,"1").place==1 and entry(model,"local2").place==1 and entry(model,"local3").place==3,"real tied race awards produce shared champions and shared placement")
 check("2 champions" in party.result_headline() and entry(model,"1").values==["12","9","9","30"] and entry(model,"local2").values==["9","12","9","30"],"shared champion recap retains each racer's exact score history")
 party.stop_round();await frames(2)
 check(party.start_round("greenville_race","unity",{"format":"practice","participants":crew}),"actual practice race starts")
 freeze();dashboard.set_process(false);party.state.roster.local3.race.progress=party._game_module().length
 finish([36.0,39.0,-1.0]);model=dashboard.recap_model()
 check(not model.series and not model.complete and columns(model)==["TIME"] and entry(model,"1").values==["36.0s"] and entry(model,"local3").values==["DNF · %d%%"%roundi(100.0/int(party.state.racing.laps))],"practice has times and DNF labels without Cup columns")
 party.state.phase="playing";party.state.cup_complete=false
 var row: Dictionary=party.state.roster["1"];row.finish=-1;row.race.lap_times=[]
 dashboard._previous.clear();dashboard._ages.clear();dashboard._process(0)
 row.race.place=3;row.ring=100000
 check(dashboard._place("1")==3,"live placement follows authoritative race.place rather than row iteration or ring")
 # Final lap begins after laps-1 completed laps (state.racing.laps per course).
 var final_laps: int=int(party.state.racing.laps)-1
 row.race.lap_times=[]
 for i in final_laps-1:row.race.lap_times.append(50.0+i)
 dashboard._process(0)
 check(final_laps<=1 or dashboard._ages["1"].lap>1,"an earlier lap is not a final-lap celebration")
 row.race.lap_times.append(50.0);dashboard._process(0)
 check(dashboard._ages["1"].lap==0,"completing lap %d of %d starts one final-lap celebration"%[final_laps,final_laps+1])
 dashboard._process(.75)
 var game: RefCounted=party._game_module()
 game._sync_progress(row,game.length*final_laps-.1);dashboard._process(.1)
 game._sync_progress(row,game.length*final_laps+.1);dashboard._process(.1)
 check(dashboard._ages["1"].lap>.9,"reversing and recrossing start cannot replay final-lap celebration")
 row.race.lap_times.append(51.0);dashboard._process(.1)
 check(dashboard._ages["1"].lap>1,"finishing the last lap does not restart the final-lap celebration")
 var max_hops: Array=[3,1,2];var used_hops: Array=[2,0,2]
 var budgets: Array=[{"maximum":3,"remaining":1},{"maximum":1,"remaining":1},{"maximum":2,"remaining":0}]
 for i in 3:main.players.get_node(IDS87[i]).air_hops_max=max_hops[i];main.players.get_node(IDS87[i]).air_hops_used=used_hops[i]
 var own_budgets:=true
 for view: Dictionary in dashboard.views():
  var i: int=IDS87.find(view.id)
  own_budgets=own_budgets and view.rider==main.players.get_node(view.id) and view.rider.air_hops_max==max_hops[i] and view.rider.air_hops_used==used_hops[i] and view.hops==budgets[i]
 check(own_budgets,"each seat renders its own exact maximum/remaining hop pips")
 main.me().air_hops_used=99
 check(dashboard.hop_state(main.me())=={"maximum":3,"remaining":0},"exhausted hop budget never produces negative pips")
 main.me().air_hops_used=-1
 check(dashboard.hop_state(main.me())=={"maximum":3,"remaining":3},"hop-pip model remains bounded by the chosen vehicle budget")
 audio_cases()
 await clear()
 var audio: Node=root.get_node("Audio")
 for voice in audio._pool2d+audio._pool3d:voice.stop();voice.stream=null
 for voice in audio.music.sp:voice.stop();voice.stream=null
 await create_timer(.15).timeout
 print("RACE87_PRESENT_RESULT checks=",checks," failures=",failures);quit(1 if failures else 0)
