extends "res://../tools/check_b81_party_ui.gd"
# b93 Cup: a "human-like keyboard" lap. One real Player capsule is driven by the
# CPU line follower, but every control is quantised to keys (0/1) with tapped
# steering (duty cycle over 12-frame, 0.2 s windows, as a player feathers A/D) and a
# held Sprint key; it must finish with zero recoveries within 12% of the same
# ride on an analog stick (unquantised).
#   tools/run_check.sh --timeout=900 check_b93_cup_digital
const RUNS:=3
const WINDOW:=12 # 0.2 s tap windows: how a player feathers A/D at speed
var rows: Dictionary={}
func check(value: bool,label: String,detail: Variant=""):
 checks+=1;failures+=int(not value)
 print("CUP93_DIGITAL ","PASS " if value else "FAIL ",label,"" if value else " "+str(detail))

func quantise(controls: Dictionary,frame: int):
 var steer:=float(controls.get("move_left",0))-float(controls.get("move_right",0))
 var duty:=clampi(roundi(absf(steer)*WINDOW),0,WINDOW)
 var on:=frame%WINDOW<duty
 controls.move_left=1.0 if on and steer>0 else 0.0
 controls.move_right=1.0 if on and steer<0 else 0.0
 for key in ["move_forward","move_back","jump","sprint"]:controls[key]=1.0 if float(controls.get(key,0))>.4 else 0.0

func run():
 for node in root.get_children():node.process_mode=Node.PROCESS_MODE_DISABLED
 fixture=load("res://../tools/party_bots_fixture.gd");await setup(1);party.name="Party"
 var courses:=["unity","downtown","falls"]
 for value: String in OS.get_cmdline_user_args():
  if value.begins_with("--course="):courses=[value.trim_prefix("--course=")]
 for course in courses:
  var sums:={"analog":0.0,"digital":0.0}
  for attempt in (int(OS.get_cmdline_user_args()[OS.get_cmdline_user_args().find("--runs")+1]) if "--runs" in OS.get_cmdline_user_args() else RUNS):
   for digital in [false,true]:
    await race(course,digital,attempt)
    sums["digital" if digital else "analog"]+=float(rows[course+("/digital" if digital else "/analog")])
  var a: float=sums.analog/RUNS;var d: float=sums.digital/RUNS
  print("CUP93_DIGITAL_TIME ",course," runs=",RUNS," analog_mean=",snappedf(a,.01)," digital_mean=",snappedf(d,.01)," ratio=",snappedf(d/maxf(a,.01),.001))
  check(d>0 and a>0 and d<=a*1.12,course+" keyboard-style input averages within 12%% of the stick over %d runs"%RUNS,[a,d])
 await clear();print("CUP93_DIGITAL_RESULT ",checks," checks ",failures," failures");quit(1 if failures else 0)

func label_of(course: String,digital: bool) -> String:return course+("/digital" if digital else "/analog")
func race(course: String,digital: bool,attempt:=0):
 check(party.start_round("greenville_race",course,{"format":"practice","participants":[{"type":"human","id":"1"},{"type":"bot","vehicle":["bike","skates","scooter"][attempt%3],"difficulty":"hard"}],"items":false}),course+" starts")
 freeze();party.state.phase="playing";party.state.circuit_paused=false;party._prepare();freeze()
 main.me().position+=Vector3(30,0,30);party.state.roster["1"].eliminated=true
 var cpu: Node3D=party._bots.actors.values()[0];var row: Dictionary=party.state.roster[str(cpu.name)]
 var frame:=0;var slow:=0
 # move_and_slide uses the engine's physics delta: step from inside a physics frame.
 await physics_frame
 while frame<roundi(300.0*60) and row.finish<0:
  cpu._previous_controls=cpu.controls.duplicate()
  party._bots.think(cpu,1.0/60)
  if digital:quantise(cpu.controls,frame)
  cpu._physics_process_body(1.0/60)
  party._physics_process(1.0/60)
  frame+=1
  if "--trace" in OS.get_cmdline_user_args() and cpu.race_kart and float(cpu.race_kart.scrape)>4.0 and int(cpu.race_kart.scrapes)!=int(row.get("_seen",-1)):
   row._seen=int(cpu.race_kart.scrapes);print("CUP93_DIGITAL_SCRAPE ",label_of(course,digital)," t=",snappedf(party.state.elapsed,.1)," cursor=",snappedf(fposmod(float(row.race.cursor),party._game_module().length),.1)," into=",snappedf(float(cpu.race_kart.scrape),.1)," y=",snappedf(cpu.global_position.y,.1))
  if "--approach" in OS.get_cmdline_user_args() and frame%2==0:
   var c:=fposmod(float(row.race.cursor),party._game_module().length)
   if c>420.0 and c<464.0:print("CUP93_APPROACH c=",snappedf(c,.1)," off=",snappedf(float(party._game_module()._venue.track.nearest(Vector2(cpu.global_position.x,cpu.global_position.z)).offset),.1)," line=",snappedf(float(cpu.decisions.get("line_offset",0)),.1)," v=",snappedf(Vector2(cpu.velocity.x,cpu.velocity.z).length(),.1)," vy=",snappedf(cpu.velocity.y,.1)," y=",snappedf(cpu.global_position.y,.2)," road=",snappedf(party._game_module().at_distance(c).y,.1)," high=",cpu.decisions.get("high")," L=",cpu.controls.get("move_left",0)," R=",cpu.controls.get("move_right",0)," F=",cpu.controls.get("move_forward",0)," B=",cpu.controls.get("move_back",0)," J=",cpu.controls.get("jump",0)," gr=",cpu.grounded()," hops=",cpu.air_hops_used,"/",cpu.air_hops_max," roofh=",party._game_module().roof_height(c+20.0,float(cpu.decisions.get("line_offset",0))))
  if "--trace" in OS.get_cmdline_user_args():
   if Vector2(cpu.velocity.x,cpu.velocity.z).length()<4.0:slow+=1
   else:
    if slow>45:print("CUP93_DIGITAL_STALL ",label_of(course,digital)," t=",snappedf(party.state.elapsed,.1)," frames=",slow," cursor=",snappedf(fposmod(float(row.race.cursor),party._game_module().length),.1)," pos=",cpu.global_position.snapped(Vector3.ONE*.1)," off=",snappedf(float(party._game_module()._venue.track.nearest(Vector2(cpu.global_position.x,cpu.global_position.z)).offset),.1)," side=",party._game_module().roof_side(fposmod(float(row.race.cursor),party._game_module().length))," line=",snappedf(float(cpu.decisions.get("line_offset",0)),.1)," street_until=",cpu.decisions.get("street_until",-1)," hops=",cpu.party_stats.get("hops")," yaw=",snappedf(cpu.rotation.y,.01)," fwd=",party._game_module().forward_at(float(row.race.cursor)).snapped(Vector3.ONE*.01))
    slow=0
  if frame%240==0:await physics_frame
 var label:=course+("/digital" if digital else "/analog")
 rows[label]=float(row.finish) if float(row.finish)>=0 else 300.0
 check(float(row.finish)>=0 and int(row.race.recoveries)==0,label+" finishes with zero recoveries",[row.finish,row.race.recoveries])
 print("CUP93_DIGITAL_ROW ",label," finish=",snappedf(float(row.finish),.01)," laps=",row.race.lap_times," scrapes=",cpu.race_kart.scrapes if cpu.race_kart else -1)
 party.stop_round();await frames(2)
