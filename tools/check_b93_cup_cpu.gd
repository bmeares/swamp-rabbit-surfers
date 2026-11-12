extends "res://../tools/check_b81_party_ui.gd"
# b93 Cup driving: real Player capsules (party_bot_rider.gd) driven by the CPU
# line follower through the kart model on every course, every ride, every
# difficulty. Reports lap times, sprint use, boosts, roof time, power, scrapes, recoveries.
#   tools/run_check.sh --timeout=1500 check_b93_cup_cpu [-- --course=unity --level=hard --vehicles=bike,cart --trace]
const RULES=preload("res://party/vehicle_rules.gd")
var rows: Array=[]
func check(value: bool,label: String,detail: Variant=""):
 checks+=1;failures+=int(not value)
 print("CUP93_CPU ","PASS " if value else "FAIL ",label,"" if value else " "+str(detail))

func arg(name: String,fallback: String) -> String:
 for value: String in OS.get_cmdline_user_args():
  if value.begins_with("--"+name+"="):return value.trim_prefix("--"+name+"=")
 return fallback

func run():
 for node in root.get_children():node.process_mode=Node.PROCESS_MODE_DISABLED
 fixture=load("res://../tools/party_bots_fixture.gd");await setup(1);party.name="Party"
 var courses: PackedStringArray=arg("course","unity,downtown,falls").split(",")
 var levels: PackedStringArray=arg("level","easy,normal,hard").split(",")
 var vehicles: Array=Array(arg("vehicles",",".join(RULES.RACE_CHOICES)).split(","))
 var trace:="--trace" in OS.get_cmdline_user_args()
 for course in courses:
  for level in levels:
   var index:=0
   while index<vehicles.size():
    var group: Array=vehicles.slice(index,index+5);index+=5
    await race(course,level,group,trace)
 summary()
 # b93 review A2: the kart's velocity clamp is a last resort that must never fire.
 var clamps: Variant=(load("res://party/racing_kart_rider.gd") as Script).get("clamps")
 check(clamps!=null and int(clamps)==0,"the kart velocity clamp never fired in any race",clamps)
 await clear();print("CUP93_CPU_RESULT ",checks," checks ",failures," failures");quit(1 if failures else 0)

func race(course: String,level: String,group: Array,trace: bool):
 var crew: Array=[{"type":"human","id":"1"}]
 for ride in group:crew.append({"type":"bot","vehicle":ride,"difficulty":level})
 check(party.start_round("greenville_race",course,{"format":"practice","participants":crew,"items":true}),"CPU field starts "+course+" "+level)
 freeze();party.state.circuit_paused=false;party._prepare();freeze()
 # Real countdown: riders are locked (throttle timing into GO), then play.
 var count:=0
 # move_and_slide uses the engine's physics delta: step from inside a physics frame.
 await physics_frame
 while party.state.phase=="countdown" and count<600:
  for cpu in party._bots.actors.values():cpu._physics_process(1.0/60)
  party._physics_process(1.0/60);count+=1
  if count%120==0:await physics_frame
 check(party.state.phase=="playing","countdown hands over to play "+course)
 var game: RefCounted=party._game_module()
 # The fixture's human sits out (eliminated) so the field is CPU-only and unscaled.
 main.me().position+=Vector3(30,0,30);party.state.roster["1"].eliminated=true
 var stats: Dictionary={}
 for cpu: Node3D in party._bots.actors.values():stats[str(cpu.name)]={"vmax":0.0,"vehicle":cpu.get_meta("bot_card").vehicle}
 var frame:=0;var limit:=roundi(260.0*60)
 # move_and_slide uses the engine's physics delta: step from inside a physics frame.
 await physics_frame
 while frame<limit and party.state.phase=="playing":
  for cpu in party._bots.actors.values():cpu._physics_process(1.0/60)
  party._physics_process(1.0/60)
  for cpu: Node3D in party._bots.actors.values():
   var entry: Dictionary=stats[str(cpu.name)];entry.vmax=maxf(float(entry.vmax),Vector2(cpu.velocity.x,cpu.velocity.z).length())
   var cursor:=float(party.state.roster[str(cpu.name)].race.cursor)
   var base: Vector3=game.at_distance(cursor)
   if cpu.global_position.y-base.y>2.5 and game.roof_height(cursor,(cpu.global_position-base).dot(Vector3.UP.cross(game.forward_at(cursor))))>2.0:entry.roof=float(entry.get("roof",0.0))+1.0/60
  frame+=1
  for cpu: Node3D in party._bots.actors.values():
   var rrow: Dictionary=party.state.roster[str(cpu.name)]
   if int(rrow.race.recoveries)>int(stats[str(cpu.name)].get("recov",0)):
    stats[str(cpu.name)].recov=int(rrow.race.recoveries)
    print("CUP93_RECOVERY ",stats[str(cpu.name)].vehicle," t=",snappedf(party.state.elapsed,.1)," cursor=",snappedf(fposmod(float(rrow.race.cursor),game.length),.1)," last=",stats[str(cpu.name)].get("last_at",Vector3.ZERO))
   stats[str(cpu.name)].last_at=cpu.global_position
  if trace:
   for cpu: Node3D in party._bots.actors.values():
    var kart: RefCounted=cpu.race_kart
    if kart and int(kart.scrapes)>int(stats[str(cpu.name)].get("seen",0)) and (float(kart.scrape)>3.0 or int(kart.scrapes)%200==0):
     var row: Dictionary=party.state.roster[str(cpu.name)]
     print("CUP93_SCRAPE ",stats[str(cpu.name)].vehicle," t=",snappedf(party.state.elapsed,.1)," at=",cpu.global_position," rot=",snappedf(cpu.rotation.y,.01)," cursor=",snappedf(float(row.race.cursor),.1)," into=",snappedf(float(kart.scrape),.1)," v=",snappedf(kart.planar.length(),.1)," y=",snappedf(cpu.global_position.y,.1)," gap=",snappedf(game._projection(cpu.global_position,float(row.race.cursor),30).get("gap",-1),.1)," hw=",game.half_width_at(float(row.race.cursor)))
    if kart:stats[str(cpu.name)].seen=int(kart.scrapes)
  var watch:=arg("watch","")
  if watch!="" and frame%3==0:
   var cpu: Node3D=party._bots.actors.values()[0];var row: Dictionary=party.state.roster[str(cpu.name)];var c:=fposmod(float(row.race.cursor),game.length)
   var w:=watch.split(":")
   if c>=float(w[0]) and c<=float(w[1]):
    var at: Vector3=game.at_distance(float(row.race.cursor));var side: Vector3=Vector3.UP.cross(game.forward_at(float(row.race.cursor)))
    print("CUP93_WATCH c=",snappedf(c,.1)," vy=",snappedf(cpu.velocity.y,.1)," hops=",cpu.air_hops_used,"/",cpu.air_hops_max," gr=",cpu.grounded()," off=",snappedf((cpu.global_position-at).dot(side),.01)," line=",snappedf(float(cpu.decisions.get("line_offset",0)),.01)," v=",snappedf(cpu.race_kart.planar.length(),.1)," yaw=",snappedf(cpu.rotation.y,.01)," slip=",snappedf(rad_to_deg(cpu.race_kart.slip),.1)," steer=",snappedf(cpu.race_kart.steer,.01)," y=",snappedf(cpu.global_position.y,.1)," curv=",snappedf(load("res://party/racing_driver.gd").curvature(game,float(row.race.cursor)),.0001)," ctl=",cpu.controls)
  if trace and frame%120==0:
   var cpu: Node3D=party._bots.actors.values()[0];var row: Dictionary=party.state.roster[str(cpu.name)]
   print("CUP93_TRACE t=",snappedf(party.state.elapsed,.1)," cursor=",snappedf(float(row.race.cursor),.1)," y=",snappedf(cpu.global_position.y,.1)," v=",snappedf(Vector2(cpu.velocity.x,cpu.velocity.z).length(),.1)," sprint=",snappedf(cpu.race_sprint,.01)," power=",cpu.race_power," slip=",snappedf(rad_to_deg(cpu.race_kart.slip) if cpu.race_kart else 0.0,1)," scrapes=",cpu.race_kart.scrapes if cpu.race_kart else 0," controls=",cpu.controls)
  if frame%240==0:await physics_frame
 for cpu: Node3D in party._bots.actors.values():
  var id:=str(cpu.name);var row: Dictionary=party.state.roster[id];var kart: RefCounted=cpu.race_kart
  var entry: Dictionary={"course":course,"level":level,"vehicle":stats[id].vehicle,"finish":float(row.finish),"laps":row.race.get("lap_times",[]),"best":float(row.race.get("best_lap",-1)),"recoveries":int(row.race.recoveries),"sprint_s":snappedf(float(kart.sprint_time),.1) if kart else 0.0,"boosts":int(row.race.get("boosts",0)),"rings":int(row.race.get("rings",0)),"orbs":int(row.race.get("orbs",0)),"power":row.race.get("power",{}).duplicate(),"roof_s":snappedf(float(stats[id].get("roof",0.0)),.1),"scrapes":int(kart.scrapes) if kart else 0,"items":int(row.race.get("items_used",0)),"vmax":snappedf(float(stats[id].vmax),.1),"place":int(row.race.get("place",0))}
  rows.append(entry)
  print("CUP93_ROW ",JSON.stringify(entry))
  check(float(row.finish)>=0,"%s %s %s finishes"%[course,level,stats[id].vehicle],entry)
  check(int(row.race.recoveries)==0,"%s %s %s needs zero recoveries"%[course,level,stats[id].vehicle],entry)
  check(float(stats[id].vmax)<game.MAX_TRACK_SPEED,"%s %s %s stays inside the host speed bound"%[course,level,stats[id].vehicle],stats[id].vmax)
  # b93 review A4/A1: an honest ride never trips the per-rider pace bound or the sample credit.
  check(int(row.race.get("rejects",-1))==0,"%s %s %s is never rejected by the host (pace bound, sample credit)"%[course,level,stats[id].vehicle],row.race.get("rejects",-1))
 party.stop_round();await frames(2)

func summary():
 # b93 escalation: laps are short and fast (22-40 s) so circuits run 3-4 laps;
 # judge the winning race time instead (90-150 s keeps a race a race).
 var best: Dictionary={}
 for entry: Dictionary in rows:
  if entry.best>0 and (not best.has(entry.course) or entry.best<best[entry.course]):best[entry.course]=entry.best
 for course: String in best:
  print("CUP93_BEST_LAP ",course," ",snappedf(best[course],.01))
  var fastest:=INF
  for entry: Dictionary in rows:
   if entry.course==course and entry.finish>=0:fastest=minf(fastest,entry.finish)
  print("CUP93_BEST_RACE ",course," ",snappedf(fastest,.01))
  check(fastest>=80.0 and fastest<=150.0,course+" winning CPU race time sits in the 80-150 s window",fastest)
 var by_level: Dictionary={}
 for entry: Dictionary in rows:
  var key:=str(entry.course)+"/"+str(entry.level)
  var bucket: Dictionary=by_level.get_or_add(key,{"time":0.0,"n":0,"sprint":0.0,"boosts":0,"roof":0.0})
  if entry.finish>=0:bucket.time+=entry.finish;bucket.n+=1
  bucket.sprint+=entry.sprint_s;bucket.boosts+=entry.boosts;bucket.roof+=entry.roof_s
 for key: String in by_level:
  var bucket: Dictionary=by_level[key]
  print("CUP93_LEVEL ",key," mean_finish=",snappedf(bucket.time/maxi(1,bucket.n),.01)," sprint_s=",snappedf(bucket.sprint,.1)," boosts=",bucket.boosts," roof_s=",snappedf(bucket.roof,.1))
