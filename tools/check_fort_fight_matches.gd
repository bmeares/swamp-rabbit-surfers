extends SceneTree
# b93 Fort Fight balance: full 90 s all-CPU matches (1v1, 2v2, 3v3) through the
# real Party manager, party_bots steering and rigid-body physics. Reports score
# by source and per-role share; asserts every role scores in team matches and no
# single role dominates. Writes build/b93/fort-fight/matches.json.
#   tools/run_check.sh --fps --timeout=1800 check_fort_fight_matches [-- --sizes=2,4 --repeat=1 --shares=24 --seed=93]
# Role shares are a statistic, so they are judged on the MEAN of --shares seeded 3v3 matches (each match seeds
# the global RNG and the turret's own RNG from --seed, so a run is repeatable), and the check reports the
# per-match spread and the standard error of that mean next to the band. Two-match averages (the old check)
# ranged slugger 0.32-0.50 across runs on identical code. Measured 2026-11-11 over 30 seeded 3v3 matches: one
# match's share has a standard deviation of 0.069 / 0.057 / 0.063 (slugger / charger / gunner; means 0.41 / 0.347 /
# 0.243), so 24 matches give a standard error of about 0.013 and six-match batches with other seeds ranged
# slugger 0.393-0.442, charger 0.313-0.387, gunner 0.220-0.268. About 20 min. --fps (fixed 60 fps frames) is part
# of the repeatability: two runs with the same seed give byte-identical match results.
var checks:=0
var failures:=0
var base_seed:=93
func _initialize():call_deferred("run")
func check(value: bool,label: String):
 checks+=1;print("FORT_MATCH ","PASS " if value else "FAIL ",label)
 if not value:failures+=1
func run():
 Engine.physics_ticks_per_second=240;Engine.max_physics_steps_per_frame=24;Engine.time_scale=4
 for node in root.get_children():node.process_mode=Node.PROCESS_MODE_DISABLED
 var sizes: Array=[2,4];var repeat:=1;var share_matches:=24
 for arg in OS.get_cmdline_user_args():
  if arg.begins_with("--sizes="):sizes=Array(arg.trim_prefix("--sizes=").split(",",false)).map(func(x):return int(x)).filter(func(x):return x>0)
  if arg.begins_with("--repeat="):repeat=int(arg.trim_prefix("--repeat="))
  if arg.begins_with("--shares="):share_matches=int(arg.trim_prefix("--shares="))
  if arg.begins_with("--seed="):base_seed=int(arg.trim_prefix("--seed="))
 var report: Array=[]
 var totals: Dictionary={"slugger":0.0,"charger":0.0,"gunner":0.0,"team":0.0}
 for size in sizes:
  for index in repeat:report.append(await _match(size,["easy","normal","hard"][(index+size)%3],index))
 # The full role triangle exists only with three per team: the share statistic uses 3v3 matches only,
 # cycling easy / normal / hard CPUs.
 var per_match: Array=[]
 for index in share_matches:
  var result: Dictionary=await _match(6,["easy","normal","hard"][index%3],index)
  report.append(result)
  for role in totals:totals[role]+=float(result.roles.get(role,0))
  var points:=float(result.roles.slugger)+float(result.roles.charger)+float(result.roles.gunner)
  if points>0:per_match.append({"slugger":float(result.roles.slugger)/points,"charger":float(result.roles.charger)/points,"gunner":float(result.roles.gunner)/points})
 var shares: Dictionary={};var spread: Dictionary={};var error: Dictionary={}
 var n:=maxi(1,per_match.size())
 for role in ["slugger","charger","gunner"]:
  var mean:=0.0
  for row in per_match:mean+=float(row[role])/n
  var variance:=0.0
  for row in per_match:variance+=pow(float(row[role])-mean,2)/maxi(1,n-1)
  shares[role]=snappedf(mean,.001);spread[role]=snappedf(sqrt(variance),.001);error[role]=snappedf(sqrt(variance/n),.001)
 print("FORT_MATCH_SHARES mean of %d seeded 3v3 matches (seed %d): %s  per-match sd %s  standard error of the mean %s  fort_down=%d"%[n,base_seed,str(shares),str(spread),str(error),int(totals.team)])
 check(per_match.size()==share_matches,"every seeded 3v3 match scores role points (%d of %d)"%[per_match.size(),share_matches])
 # Design target (b93 roles): slugger 33-44 %, charger 28-37 %, gunner 20-32 % of role points.
 var band:={"slugger":[.33,.44],"charger":[.28,.37],"gunner":[.20,.32]}
 var inside:=true
 for role in band:inside=inside and float(shares[role])>=band[role][0] and float(shares[role])<=band[role][1]
 check(inside,"3v3 mean role shares in band (slugger 33-44, charger 28-37, gunner 20-32%%) %s, standard error %s"%[str(shares),str(error)])
 # The verdict is only meaningful when the mean is precise: its standard error must be small next to the band.
 check(error.values().all(func(value):return float(value)<=.02),"3v3 share mean is precise: standard error <= 2 points per role %s"%str(error))
 var downs: Array=report.filter(func(result):return int(result.size)>=6).map(func(result):return int(result.fort_down))
 var mean:=0.0
 for value in downs:mean+=float(value)/maxf(1,downs.size())
 check(mean>=1.5 and mean<=4.5 and downs.all(func(value):return value<=5),"3v3: about 2-4 fort-downs per 90 s match %s"%str(downs))
 DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://../build/b93/fort-fight"))
 FileAccess.open("res://../build/b93/fort-fight/matches.json",FileAccess.WRITE).store_string(JSON.stringify({"seed":base_seed,"matches":report,"role_totals":totals,"shares":shares,"per_match_sd":spread,"standard_error":error},"  "))
 print("FORT_MATCH RESULT ",checks," checks ",failures," failures");quit(1 if failures else 0)

func _match(size: int,difficulty: String,index: int) -> Dictionary:
 var match_seed:=base_seed*100000+size*1000+index
 seed(match_seed)
 var sports=load("res://../tools/check_b80_sports.gd");var fx=load("res://../tools/party_bots_fixture.gd")
 var main=sports.SportsWorld.new();main.name="Main";root.add_child(main);current_scene=main
 var floor:=StaticBody3D.new();var shape:=CollisionShape3D.new();var box:=BoxShape3D.new();box.size=Vector3(120,.4,100);shape.shape=box;floor.add_child(shape);floor.position=Vector3(0,-.2,18);main.add_child(floor)
 # One parked human spectator seat keeps the real lobby contract; it is moved off the field.
 var human=fx.Human.new();human.name="1";main.players.add_child(human);human._build_visual()
 var party=load("res://party/competition.gd").new();party.name="Party";party.main=main;main.party=party;main.add_child(party)
 var crew: Array=[]
 for i in size:crew.append({"type":"bot","difficulty":difficulty})
 var started: bool=party.start_round("baseball","unity",{"format":"practice","participants":crew,"camera_view":"shared"})
 if not started:
  crew[0]={"type":"human","id":"1"};started=party.start_round("baseball","unity",{"format":"practice","participants":crew,"camera_view":"shared"})
 check(started,"%dv%d %s match starts"%[size/2,size/2,difficulty])
 party.state.phase="playing";party._prepare()
 var game: RefCounted=party._game_module().baseball();var finite:=true
 game.turret._rng.seed=match_seed;var max_bodies:=0;var travel: Dictionary={};var previous: Dictionary={}
 for id in party._riders():previous[id]=party._riders()[id].global_position;travel[id]=0.0
 var human_row: Dictionary=party.state.roster.get("1",{})
 if not human_row.is_empty():human_row.bot=true
 for frame in 5800:
  if party.state.phase=="results":break
  await physics_frame
  if party.state.roster.has("1"):_drive_seat(party,game,human)
  for id in party._riders():
   var rider: Node3D=party._riders()[id];travel[id]+=rider.global_position.distance_to(previous[id]);previous[id]=rider.global_position
  max_bodies=maxi(max_bodies,party.toybox()._bodies.size())
  for prop in party.toybox()._bodies.values():finite=finite and prop.position.is_finite() and prop.linear_velocity.is_finite()
  if frame%600==300:_log_roles(party,game,frame)
 var lb: Dictionary=party.state.longball;var roles: Dictionary=_role_points(lb,game.RULES.ROLE_OF_SOURCE)
 var result: Dictionary={"size":size,"difficulty":difficulty,"seed":match_seed,"score":lb.totals,"by_source":lb.by_source,"roles":roles,"bonks":lb.bonk_seq,"booms":lb.boom_seq,"fort_down":lb.fort_down_seq,"launches":lb.launch_seq,"turret_shots":[lb.turrets["0"].shot_seq,lb.turrets["1"].shot_seq],"overheats":[lb.turrets["0"].overheat_seq,lb.turrets["1"].overheat_seq],"max_bodies":max_bodies,"travel":travel,"seat_roles":party.state.roster.keys().map(func(id):return [id,party.state.roster[id].get("role",""),party.state.roster[id].get("points",0)])}
 print("FORT_MATCH_RESULT ",JSON.stringify(result))
 check(finite and max_bodies<=24 and party.state.phase=="results","%dv%d full 90 s match finishes finite within the body budget (max %d)"%[size/2,size/2,max_bodies])
 if size>=6:
  check(float(roles.slugger)>0 and float(roles.charger)>0 and float(roles.gunner)>0,"3v3: slugger, charger and gunner all score %s"%str(roles))
 elif size>=4:
  check(float(roles.slugger)>0 and float(roles.charger)>0 and int(lb.totals[0])>5 and int(lb.totals[1])>5,"2v2: sluggers and chargers both score for both teams %s"%str(lb.totals))
  check(int(lb.turrets["0"].shot_seq)+int(lb.turrets["1"].shot_seq)>0,"2v2: a raided pair mans its turret")
 party.stop_round();main.free();await process_frame
 return result

## The fixture's one human seat has no input device; walk it like a CPU (kinematic, 6.6 m/s).
func _drive_seat(party: Node,game: RefCounted,human: Node3D):
 human.knock_t=maxf(0,human.knock_t-1.0/60)
 if human.knock_t>0 or human.party_locked:return
 var goal: Vector3=game.bot_goal("1",human)
 if game.turret.gunner_team("1")>=0 or game.bot_swinging("1"):return
 var delta:=goal-human.global_position;delta.y=0
 if delta.length()<.2:return
 human.global_position+=delta.limit_length(6.6/60.0);human.rotation.y=atan2(-delta.x,-delta.z)

func _log_roles(party: Node,game: RefCounted,frame: int):
 var parts: Array=[]
 for id in party.state.roster:
  var rider: Node3D=party._riders().get(id)
  if not is_instance_valid(rider):continue
  var local: Vector3=game.field.affine_inverse()*rider.global_position
  parts.append("%s:%s@(%.1f,%.1f) sw%d k%.1f"%[id,party.state.roster[id].get("role","?"),local.x,local.z-game.BAG_Z,int(party.state.roster[id].get("swing_seq",0)),float(rider.knock_t)])
 print("FORT_MATCH_T ",frame/60," ",parts," score=",party.state.longball.totals)

## Points per role over the match ({"slugger","charger","gunner","team"}).
static func _role_points(lb: Dictionary,role_of: Dictionary) -> Dictionary:
 var totals: Dictionary={"slugger":0.0,"charger":0.0,"gunner":0.0,"team":0.0}
 for source in lb.get("by_source",{}):
  var bucket: Array=lb.by_source[source]
  totals[role_of.get(source,"team")]+=float(bucket[0])+float(bucket[1])
 return totals
