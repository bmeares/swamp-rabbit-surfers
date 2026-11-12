extends "res://../tools/check_b81_party_ui.gd"
# b93 Cup high line / street line validation on the real round road of every
# course: riding a rooftop run (on its deck height) earns ordinary progress,
# so does the street beside it; leaving the corridor sideways, teleporting
# ahead, or exceeding the host speed bound earns nothing. Also checks that each
# roof step is reachable by every ride at tier 0 and that a missed leap lands on
# the street (a road surface exists under every gap).
#   tools/run_check.sh --timeout=400 check_b93_cup_lines
const POWER=preload("res://party/racing_power.gd")
const RULES=preload("res://party/vehicle_rules.gd")
const DT:=1.0/30.0
func check(value: bool,label: String,detail: Variant=""):
 checks+=1;failures+=int(not value)
 print("CUP93_LINES ","PASS " if value else "FAIL ",label,"" if value else " "+str(detail))

func run():
 for node in root.get_children():node.process_mode=Node.PROCESS_MODE_DISABLED
 fixture=load("res://../tools/party_bots_fixture.gd");await setup(1);party.name="Party"
 for course in ["unity","downtown","falls"]:await course_case(course)
 await clear();print("CUP93_LINES_RESULT ",checks," checks ",failures," failures");quit(1 if failures else 0)

func ride(game: RefCounted,actor: Node3D,row: Dictionary,from: float,to: float,lane: float,speed: float,roof:=true) -> Dictionary:
 game._sync_progress(row,from);row.race.motion_credit=game.MAX_TRACK_SPEED*.18;row.race.corner_credit=1.0;row.race.tracked=true
 var begin: Vector3=game.at_distance(from)+Vector3.UP.cross(game.forward_at(from))*lane
 row.last=[begin.x,begin.y,begin.z]
 var station:=from;var tracked:=true
 while station<to:
  station+=speed*DT
  var forward: Vector3=game.forward_at(station)
  var at: Vector3=game.at_distance(station)+Vector3.UP.cross(forward)*lane
  var y: float=game.surface_y(Vector2(at.x,at.z)) if roof else game.at_distance(station).y
  actor.global_position=Vector3(at.x,y+.05,at.z)
  party._clock+=DT;party.state.elapsed+=DT;game.tick(DT,party._riders())
  if tracked and not bool(row.race.tracked) and OS.get_cmdline_user_args().has("--debug"):print("CUP93_LINES_DEBUG station=",station," progress=",row.race.progress," credit=",row.race.motion_credit," corner=",row.race.corner_credit)
  tracked=tracked and bool(row.race.tracked)
 return {"progress":float(row.race.progress),"tracked":tracked}

func course_case(course: String):
 check(party.start_round("greenville_race",course,{"format":"practice","participants":[{"type":"human","id":"1"}],"items":false}),course+" starts")
 freeze();party.state.phase="playing";party.state.circuit_paused=false;party._prepare();freeze();party._clock=50;party.state.elapsed=50
 var game: RefCounted=party._game_module();var actor: Node3D=main.me();var row: Dictionary=party.state.roster["1"]
 actor.set_physics_process(false)
 var track: Node=game._venue.track
 for run: Dictionary in game.skill_cuts:
  var start:=float(run.start)+2.0;var end:=float(run.start)+float(run.span)-2.0
  var high:=ride(game,actor,row,start,end,float(run.lane),30.0)
  var lifted:=0.0
  for f in 10:lifted=maxf(lifted,float(game.roof_height(start+(end-start)*f/9.0,float(run.lane))))
  check(lifted>3.0 and high.tracked and high.progress>end-3.0,course+" "+str(run.name)+": riding the rooftop deck earns ordinary progress",[lifted,high])
  var low:=ride(game,actor,row,start,end,-float(run.side)*3.0,30.0,false)
  check(low.tracked and low.progress>end-3.0,course+" "+str(run.name)+": the street beside it earns the same progress",low)
  # Every roof step can be climbed by every ride at tier 0 (hop + air hops).
  # Steps are measured roof to roof (a leap across a gap keeps the last deck height).
  var worst:=0.0;var previous:=0.0;var station:=start-2.0
  while station<end+4.0:
   var h: float=game.roof_height(station,float(run.lane))
   if h>.05:
    if h-previous>.6:worst=maxf(worst,h-previous)
    previous=h
   station+=.5
  if int(run.get("gate",0))>0:
   # A gate roof: nobody reaches it from the street below Jump tier 2; the
   # best hoppers can at tier 2, everyone with a fully stacked Jump.
   var tier1:=0.0;var bike2:=0.0;var tier3_min:=INF
   for vehicle in RULES.RACE_CHOICES:
    var one:=RULES.race_profile(vehicle);POWER.apply(one,{"speed":0,"sprint":0,"jump":1});tier1=maxf(tier1,POWER.reach(float(one.hop_scale),int(one.hops)))
    var three:=RULES.race_profile(vehicle);POWER.apply(three,{"speed":0,"sprint":0,"jump":3});tier3_min=minf(tier3_min,POWER.reach(float(three.hop_scale),int(three.hops)))
   var bike:=RULES.race_profile("bike");POWER.apply(bike,{"speed":0,"sprint":0,"jump":2});bike2=POWER.reach(float(bike.hop_scale),int(bike.hops))
   check(worst>tier1 and worst<=bike2-.2,course+" "+str(run.name)+": the %.1f m gate roof needs Jump stacks >= 2 (tier-1 best reach %.1f m, bike at tier 2 %.1f m)"%[worst,tier1,bike2])
   print("CUP93_LINES_GATE ",course," ",run.name," height=",worst," tier3_weakest=",snappedf(tier3_min,.1))
  else:
   var weakest:=INF;var weakest_but_ebike:=INF
   for vehicle in RULES.RACE_CHOICES:
    var stats:=RULES.race_profile(vehicle);POWER.apply(stats,{"speed":0,"sprint":0,"jump":1})
    weakest=minf(weakest,POWER.reach(float(stats.hop_scale),int(stats.hops)))
    var base:=RULES.race_profile(vehicle)
    if vehicle!="ebike":weakest_but_ebike=minf(weakest_but_ebike,POWER.reach(float(base.hop_scale),int(base.hops)))
   check(worst<=weakest-.5 and worst<=weakest_but_ebike,course+" "+str(run.name)+": the tallest step (%.1f m) needs at most one Jump stack (tier 0 for all but the e-bike)"%worst)
 # The high line is a large share of the lap with a genuinely high point.
 var covered:=0.0;var peak:=0.0
 for element: Dictionary in track.roofs:covered+=float(element.span);peak=maxf(peak,float(element.h1))
 print("CUP93_LINES_COVERAGE ",course," runs=",game.skill_cuts.size()," roof_m=",snappedf(covered,.1)," lap_m=",snappedf(game.length,.1)," share=",snappedf(covered/game.length,.01)," peak=",peak)
 check(game.skill_cuts.size()>=3 and covered/game.length>=.24 and peak>=11.0,course+" has 3+ rooftop runs over a quarter-plus of the lap and an 11 m+ high point",[covered/game.length,peak])
 # Every roof gap is open street: a missed leap lands on road, not a void.
 var voids:=0
 for element in range(track.roofs.size()-1):
  var gap_from:=float(track.roofs[element].start)+float(track.roofs[element].span)
  var gap_to:=float(track.roofs[element+1].start)
  var lane:=float(track.roofs[element].side)*3.4
  var s:=gap_from+.5
  while s<gap_to-.5:
   var at: Vector3=game.at_distance(s)+Vector3.UP.cross(game.forward_at(s))*lane
   if not is_finite(float(track.surface_y(Vector2(at.x,at.z)))):voids+=1
   s+=1.0
 check(voids==0,course+" every rooftop gap drops onto street, never out of bounds",voids)
 # Cheats: sideways beyond the fence line, a teleport ahead, an impossible speed.
 var sideways:=ride(game,actor,row,100.0,140.0,14.0,20.0,false)
 check(not sideways.tracked and sideways.progress<104.0,course+" riding outside the fence line earns no progress",sideways)
 game._sync_progress(row,200.0);row.last=[];row.race.tracked=true;row.race.motion_credit=game.MAX_TRACK_SPEED*.18
 actor.global_position=game.at_distance(200.0);party._clock+=DT;party.state.elapsed+=DT;game.tick(DT,party._riders())
 actor.global_position=game.at_distance(280.0);party._clock+=DT;party.state.elapsed+=DT;game.tick(DT,party._riders())
 check(float(row.race.progress)<205.0,course+" an 80 m teleport earns no progress",row.race.progress)
 var too_fast:=ride(game,actor,row,300.0,360.0,0.0,game.MAX_TRACK_SPEED*1.4,false)
 check(too_fast.progress<330.0 and not too_fast.tracked,course+" sustained motion beyond the %.0f m/s host bound stops earning (only the bounded 0.18 s credit)"%game.MAX_TRACK_SPEED,too_fast)
 var legal:=ride(game,actor,row,300.0,360.0,0.0,38.0,false)
 check(legal.tracked and legal.progress>355.0,course+" a maxed sprint (38 m/s) is accepted",legal)
 party.stop_round();await frames(2)
