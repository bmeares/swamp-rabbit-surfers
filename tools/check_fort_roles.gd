extends "res://../tools/check_b81_launch_off.gd"
# b93 Fort Fight roles: charger melee (blocks, riders, gunner dismount, immunity,
# friendly fire, one hit per swing, bat clash), gunner turret (mount ownership,
# rate limit, cadence, heat/overheat, pressure knockdown), slugger mortar splash,
# fort-down bonus + rebuild, and CPU role assignment. Real rigs and real bodies.
var game: RefCounted
func check(value: bool,label: String):
 checks+=1;print("FORT_ROLES ","PASS " if value else "FAIL ",label)
 if not value:failures+=1
func step(n: int,dt:=1.0/60):
 for index in n:
  party.state.elapsed+=dt;party._clock=party.state.elapsed
  party.toybox().tick(dt,party._riders());game.tick(dt,party._riders())
  for rider in party._riders().values():rider.knock_t=maxf(0,rider.knock_t-dt)
  await physics_frame
func team_ids(team: int) -> Array:
 return party.state.roster.keys().filter(func(id):return game.team_of(id)==team)
func place(id: String,at: Vector3,facing: Vector3):
 var rider: Node3D=party._riders()[id];rider.global_position=at;rider.velocity=Vector3.ZERO;rider.knock_t=0;rider.party_locked=false
 rider.rotation.y=atan2(-facing.x,-facing.z)
 party.state.roster[id].tag_immune_until=0.0;party.state.roster[id].down_until=-99.0 # time skip: knockdown over
## Real swing: admitted action + actual wrist shaft sweeps over the clip.
func swing(id: String) -> void:
 var row: Dictionary=party.state.roster[id];row.swing_ready=0;game.action(id,"use")
 var start:=float(party.state.elapsed)
 for frame in range(1,36):
  party.state.elapsed=start+frame*.02;party._clock=party.state.elapsed
  game._history_tick(party.state.elapsed,party._riders())
  game._bat_contacts(id,party._riders()[id],party.state.elapsed)
  game.melee.clash_tick(game._live_swings,party.state.elapsed);game._live_swings.clear()
func run():
 for node in root.get_children():node.process_mode=Node.PROCESS_MODE_DISABLED
 fx=load("res://../tools/party_bots_fixture.gd")
 await setup(4);game=party._game_module().baseball()
 var blocks:=int(party.state.longball.blocks.size())
 check(blocks==20 and party.state.toybox.props.size()==22,"two forts of 10 blocks plus two baseballs keep 22 RigidBodies (<=24)")
 check(party._world.find_children("FortCover*","StaticBody3D",true,false).size()==5 and party._world.find_children("TurretStand*","StaticBody3D",true,false).size()==2,"five sandbag covers and two turret stands are real colliders")
 await step(30)
 check(party.state.longball.blocks.values().all(func(row):return not row.scored),"bigger forts with three-high gate towers settle without collapsing")
 var a: String=team_ids(0)[0];var mate: String=team_ids(0)[1];var b: String=team_ids(1)[0];var b2: String=team_ids(1)[1]
 var mid: Vector3=game.ground(Vector3(0,0,game.BAG_Z))+Vector3.UP*.02;var east: Vector3=game.forward(0)
 await _melee(a,mate,b,b2,mid,east)
 await _turret(a,mate,b,b2,mid)
 await _mortar(a,mate,b,b2,mid)
 await _dodge(a,mid)
 await _rebuild(a,b)
 await clear()
 await _roles()
 await _bot_heat()
 print("FORT_ROLES RESULT ",checks," checks ",failures," failures");quit(1 if failures else 0)

func _melee(a: String,mate: String,b: String,b2: String,mid: Vector3,east: Vector3):
 var probe: Node3D=party._riders()[a];place(a,mid,east)
 # Find where the real bat passes at contact time, then stand the victim there.
 var pose: Node=probe.get_node("PartyBatSwing");var row: Dictionary=party.state.roster[a];row.swing_at=party.state.elapsed;pose.sync(party.state.elapsed+.30)
 var shaft: Array=pose.shaft();var tip: Vector3=shaft[0].lerp(shaft[1],.75);var spot:=Vector3(tip.x,mid.y,tip.z)
 for id in [mate,b2]:place(id,mid+game.field.basis.z*9,east)
 place(b,spot,-east)
 var score: float=game.team_score(0);var seq:=int(party.state.longball.bonk_seq)
 await swing(a)
 var victim: Node3D=party._riders()[b];var vrow: Dictionary=party.state.roster[b]
 check(victim.knock_t>1.0 and game.team_score(0)==score+2 and int(party.state.longball.bonk_seq)==seq+1,"real swing BONKs an enemy rider: ragdoll knockdown and +2")
 check(str(party.state.longball.bonk_word) in ["BONK!","POW!","BOP!"] and party.state.longball.events.back().kind=="bonk","bonk publishes a comic word and event for every peer")
 check(float(vrow.tag_immune_until)>=float(party.state.elapsed)+1.0,"victim gets knockdown + 1.8 s get-up immunity")
 check(int(party.state.longball.bonk_seq)==seq+1,"one swing bonks a target only once")
 var words: Array=[party.state.longball.bonk_word]
 victim.knock_t=0;place(b,spot,-east);vrow.tag_immune_until=float(party.state.elapsed)+3.0
 await swing(a)
 check(int(party.state.longball.bonk_seq)==seq+1 and game.team_score(0)==score+2,"immune rider cannot be bonk-farmed after an early recovery")
 vrow.tag_immune_until=0.0;place(b,mid+game.field.basis.z*9,east);place(mate,spot,-east)
 await swing(a)
 check(party._riders()[mate].knock_t<=0 and game.team_score(0)==score+2,"friendly fire is off for melee")
 place(mate,mid+game.field.basis.z*-9,east);place(b,spot,-east)
 for index in 3:
  place(b,spot,-east);party.state.roster[b].tag_immune_until=0.0
  await swing(a);words.append(party.state.longball.bonk_word)
 var repeat:=false
 for index in range(1,words.size()):repeat=repeat or words[index]==words[index-1]
 check(not repeat,"comic word never repeats twice in a row %s"%str(words))
 # Melee against an enemy fort block: strong push along the swing, credited to the charger.
 place(b,mid+game.field.basis.z*9,east)
 var blockid:="fort_1_0_0";var block: RigidBody3D=party.toybox().body(blockid);var front: Vector3=block.global_position-east*1.15
 front.y=mid.y;place(a,front-game.field.basis.z*.3,east)
 var smash:=int(party.state.longball.smash_seq)
 await swing(a)
 var entry: Dictionary=party.state.longball.blocks[blockid]
 var smashed=int(party.state.longball.smash_seq)-smash
 check(smashed>=1 and smashed<=2 and str(entry.attacker)==a and str(entry.source)=="block_melee","bat shaft smashes the struck stack once per block and credits the charger (%d)"%smashed)
 var before: float=game.team_score(0)
 await swing(a)
 await step(120)
 var down:=0
 for id in party.state.longball.blocks:
  if id.begins_with("fort_1_0_") or id.begins_with("fort_1_1_"):down+=int(party.state.longball.blocks[id].scored)
 print("FORT_ROLES_MELEE blocks_down=",down," by_source=",party.state.longball.by_source)
 check(down>=1 and int(party.state.longball.by_source.block_melee[0])>=1 and game.team_score(0)>before,"two good bat hits topple fort blocks for melee points")
 # Bat clash: two enemy bats meeting mid-swing stagger both.
 var clang:=int(party.state.longball.clang_seq)
 party.state.roster[a].swing_seq+=1;party.state.roster[b].swing_seq+=1
 game.shafts[a]=[mid+Vector3.UP,mid+Vector3.UP+east];game.shafts[b]=[mid+Vector3.UP+east*.5+game.field.basis.z*.4,mid+Vector3.UP+east*.5-game.field.basis.z*.4]
 game.melee.clash_tick({a:.3,b:.3},party.state.elapsed)
 check(int(party.state.longball.clang_seq)==clang+1,"crossing enemy bats CLANG and stagger both riders")
 for id in [a,b]:party._riders()[id].knock_t=0

func _turret(a: String,mate: String,b: String,b2: String,mid: Vector3):
 var turret: RefCounted=game.turret;var now:=float(party.state.elapsed)
 place(a,mid,game.forward(0))
 check(not turret.mount(a),"cannot mount the turret from midfield")
 place(a,turret.mount_point(0),game.forward(0))
 check(turret.mount(a) and turret.gunner_team(a)==0,"interact near your own stand mounts the gunner")
 place(mate,turret.mount_point(0),game.forward(0))
 check(not turret.mount(mate) and str(turret.row(0).gunner)==a,"only one gunner per turret")
 # Review M2: Use at a busy turret, or away from any turret, must not teleport home.
 var stand_by: Vector3=party._riders()[mate].global_position;party.state.roster[mate].swing_ready=0.0
 game.action(mate,"interact")
 check(party._riders()[mate].global_position.distance_to(stand_by)<.05,"Use at a teammate's turret does not teleport the rider home")
 var away: Vector3=mid+game.field.basis.z*3.0;place(mate,away,game.forward(0));party.state.roster[mate].swing_ready=0.0
 game.action(mate,"interact")
 check(party._riders()[mate].global_position.distance_to(away)<.05,"Use away from a turret is not an escape to the tee")
 place(b,turret.mount_point(0),game.forward(0))
 check(not turret.mount(b),"enemy riders cannot use the other team's turret")
 game.prepare_rider(party._riders()[a])
 var seated: Vector3=party._riders()[a].global_position
 check(absf(seated.y-turret.stand_top(0).y)<.05 and Vector2(seated.x-turret.stand_top(0).x,seated.z-turret.stand_top(0).z).length()<1.0 and party._riders()[a].party_stats.stationary,"mounted rider is pinned on the raised seat")
 now=float(party.state.elapsed)
 check(turret.request_fire(a,game.forward(0),now) and not turret.request_fire(a,game.forward(0),now+.01),"fire refreshes are rate limited on the host")
 check(not turret.request_fire(mate,game.forward(0),now+.2),"a non-gunner cannot fire the turret")
 # Pressure: an enemy charger standing in the stream is shoved, then knocked down by ~4 hits.
 var victim_at: Vector3=turret.pivot(0)+game.forward(0)*11;victim_at.y=mid.y
 place(b,victim_at,game.forward(1));place(b2,mid+game.field.basis.z*-8,game.forward(1))
 var aim: Vector3=(victim_at+Vector3.UP*1.0-turret.pivot(0)).normalized()
 var shots=int(turret.row(0).shot_seq);var score: float=game.team_score(0);var knocked:=-1.0
 for frame in 90:
  turret.request_fire(a,aim,float(party.state.elapsed))
  await step(1)
  if knocked<0 and party._riders()[b].knock_t>.5:knocked=float(party.state.elapsed)
 var fired=int(turret.row(0).shot_seq)-shots
 print("FORT_ROLES_TURRET fired=",fired," knocked_at=",knocked," score=",game.team_score(0)-score," heat=",turret.row(0).heat," events=",party.state.longball.events.slice(-4)," by_source=",party.state.longball.by_source)
 check(fired>=9 and fired<=12,"holding fire shoots ~7 balls per second (%d in 1.5 s)"%fired)
 check(knocked>0 and int(party.state.longball.by_source.turret[0])>=1,"sustained barrage knocks the charger down for +1")
 check(party.toybox()._bodies.size()<=24 and turret.balls.size()==turret.POOL,"turret balls are pooled kinematic sweeps, not bodies")
 # Heat: ~3.5 s of continuous fire overheats and locks for 2.5 s; idle cools.
 place(b,mid+game.field.basis.z*-8,game.forward(1))
 var overheat=int(turret.row(0).overheat_seq);var lock_at:=-1.0
 for frame in 200:
  turret.request_fire(a,game.forward(0),float(party.state.elapsed))
  await step(1)
  if lock_at<0 and int(turret.row(0).overheat_seq)>overheat:lock_at=float(party.state.elapsed)
 check(lock_at>0 and turret.overheated(0,float(party.state.elapsed)),"continuous fire overheats the turret")
 shots=int(turret.row(0).shot_seq)
 for frame in 30:
  turret.request_fire(a,game.forward(0),float(party.state.elapsed));await step(1)
 check(int(turret.row(0).shot_seq)==shots,"no balls leave an overheated barrel")
 await step(200)
 check(not turret.overheated(0,float(party.state.elapsed)) and float(turret.row(0).heat)<.2,"barrel cools while idle")
 # Charger bonks the gunner off the turret.
 game.melee.bonk(b,a,game.forward(1),float(party.state.elapsed))
 check(str(turret.row(0).gunner)=="" and party._riders()[a].knock_t>1.0,"bonking the gunner dismounts and knocks them down")
 var down_for: float=float(party.state.roster[a].down_until)-float(party.state.elapsed)
 place(a,turret.mount_point(0),game.forward(0));party.state.roster[a].down_until=float(party.state.elapsed)+.5
 check(down_for>1.0 and not turret.mount(a),"a knocked-down rider cannot mount, even standing at the ring (down %.2f s)"%down_for)
 party.state.roster[a].down_until=-99.0
 check(turret.mount(a),"remount after recovery")
 game.action(a,"interact")
 check(str(turret.row(0).gunner)=="","Use while mounted hops off instantly")

func _mortar(a: String,mate: String,b: String,b2: String,mid: Vector3):
 var at=mid+game.forward(0)*6
 for id in [a,mate,b,b2]:party._riders()[id].knock_t=0;party.state.roster[id].tag_immune_until=0.0
 place(b,at+game.field.basis.z*1.2,game.forward(1));place(b2,at+game.field.basis.z*4.0,game.forward(1));place(mate,at-game.field.basis.z*1.0,game.forward(0))
 place(a,mid-game.forward(0)*8,game.forward(0))
 var boom:=int(party.state.longball.boom_seq);var splash:=int(party.state.longball.by_source.splash[0])
 var result: Dictionary=game.mortar.explode(0,at,a)
 check(int(party.state.longball.boom_seq)==boom+1 and party._riders()[b].knock_t>.5,"mortar impact explodes and knocks down a nearby enemy")
 check(party._riders()[b2].knock_t<=0 and party._riders()[mate].knock_t<=0,"splash spares far enemies and teammates")
 check(int(party.state.longball.by_source.splash[0])==splash+1 and int(result.riders)==1,"splash knockdown pays +1 to the slugger")
 # Splash pushes enemy blocks near the impact.
 var block: RigidBody3D=party.toybox().body("fort_1_3_0");var impact: Vector3=block.global_position-game.forward(0)*1.0
 var resting: Vector3=block.global_position
 game.mortar.explode(0,impact,a)
 await step(6)
 check(block.global_position.distance_to(resting)>.01 and str(party.state.longball.blocks["fort_1_3_0"].source)=="block_mortar","explosion shoves enemy blocks in range and credits the slugger")
 # A real ball landing on turf detonates.
 var body: RigidBody3D=party.toybox().body(game.bag_id(0));var target: Dictionary=game._team_row(0)
 target.phase="flight";target.launch_by=a;target.launch_at=float(party.state.elapsed)-1.0
 body.global_position=mid+Vector3.UP*.43-game.forward(0)*3;body.linear_velocity=Vector3.DOWN*3
 boom=int(party.state.longball.boom_seq);game._previous_balls[0]=body.global_position+Vector3.UP*.2
 game._flight_tick(0,float(party.state.elapsed))
 check(int(party.state.longball.boom_seq)==boom+1 and target.phase=="return","a landing tee ball explodes on the ground")
 await step(80)

func _dodge(a: String,mid: Vector3):
 var rider: Node3D=party._riders()[a];place(a,mid,game.forward(0));rider._dive_t=0.0
 party._action(a,"dive")
 check(rider._dive_t>0 and float(party.state.roster[a].dive_ready)>float(party.state.elapsed),"Dodge (dive) is enabled for chargers with a cooldown")
 var first: float=rider._dive_t;rider._dive_t=0.0;party._action(a,"dive")
 check(rider._dive_t==0.0,"dodge cooldown blocks an immediate second roll (%.2f)"%first)
 party.state.roster[a].dive_ready=0.0;place(a,game.turret.mount_point(0),game.forward(0));game.turret.mount(a);rider._dive_t=0.0
 party._action(a,"dive")
 check(rider._dive_t==0.0,"a mounted gunner cannot dodge-roll off the stand")
 game.turret.dismount(a,false)

func _rebuild(a: String,b: String):
 var now:=float(party.state.elapsed);var score: float=game.team_score(0)
 for id in party.state.longball.blocks:
  var entry: Dictionary=party.state.longball.blocks[id]
  if int(entry.team)!=1 or entry.scored:continue
  game._mark_block(id,a,now,"block_mortar");party.toybox().body(id).global_position+=Vector3.UP*6
 game._fort_tick(now)
 check(int(party.state.longball.fort_down_seq)==1 and int(party.state.longball.by_source.fort_down[0])==5,"levelling a fort shouts FORT DOWN and pays +5")
 check(game.team_score(0)>=score+5 and float(party.state.longball.rebuild_at[1])>now,"fort rebuild is scheduled")
 var intruder: Node3D=party._riders()[a];place(a,game.ground(Vector3(10,0,game.BAG_Z))+Vector3.UP*.02,game.forward(0))
 party.state.elapsed=now+game.RULES.FORT_REBUILD_DELAY+.1;game.rules.rebuild_tick(party.state.elapsed)
 var fresh:=0
 for id in party.state.longball.blocks:
  if int(party.state.longball.blocks[id].team)==1 and not party.state.longball.blocks[id].scored and is_instance_valid(party.toybox().body(id)):fresh+=1
 check(fresh==10 and party.toybox()._bodies.size()<=24,"the levelled fort rebuilds all 10 blocks within the body budget")
 check((game.field.affine_inverse()*intruder.global_position).x<0,"attackers in the rebuilt half are pushed back to their own half")

## Bot gunners obey the same heat: easy holds the trigger into overheats, hard feathers it.
func _bot_heat():
 var result: Dictionary={}
 for level in ["easy","hard"]:
  await setup(2);game=party._game_module().baseball()
  var gunner: String=team_ids(0)[0];var target: String=team_ids(1)[0]
  for row in party.state.roster.values():row.bot=true
  party._riders()[gunner].set_meta("bot_card",{"difficulty":level});party.state.roster[gunner].role="gunner"
  place(gunner,game.turret.mount_point(0),game.forward(0));game.turret.mount(gunner)
  game.bots._next_assign=INF
  var at=game.turret.pivot(0)+game.forward(0)*12;at.y=game.ground(game.field.affine_inverse()*at).y+.02
  var shots:=0
  for frame in 900:
   place(target,at,game.forward(1));party.state.roster[target].pressure=0;game.turret._pressure.clear()
   game.bots.goal(gunner,party._riders()[gunner])
   party.state.elapsed+=1.0/60;party._clock=party.state.elapsed;game.turret.tick(1.0/60,party.state.elapsed)
   if frame%3==0:await physics_frame
  result[level]=int(game.turret.row(0).overheat_seq);shots=int(game.turret.row(0).shot_seq)
  print("FORT_ROLES_BOT_HEAT ",level," overheats=",result[level]," shots=",shots)
  await clear()
 check(int(result.easy)>=1,"an easy bot gunner holds the trigger into an overheat (%d in 15 s)"%int(result.easy))
 check(int(result.hard)==0,"a hard bot gunner feathers its bursts and never overheats")

func _roles():
 await setup(6);game=party._game_module().baseball()
 for row in party.state.roster.values():row.bot=true
 game.bots.assign(0.0,true)
 var ok:=true
 for team in 2:
  var roles: Array=[]
  for id in team_ids(team):roles.append(party.state.roster[id].role)
  roles.sort();ok=ok and roles==["charger","gunner","slugger"]
 check(ok,"each 3-bot team fills gunner, slugger and charger")
 var human: String=team_ids(0)[0];party.state.roster[human].bot=false
 place(human,game.turret.mount_point(0),game.forward(0));game.turret.mount(human)
 game.bots.assign(0.0,true)
 var others: Array=[]
 for id in team_ids(0):
  if id!=human:others.append(party.state.roster[id].role)
 others.sort()
 check(others==["charger","slugger"],"bots fill around a human gunner %s"%str(others))
 await clear()
 await setup(2);game=party._game_module().baseball()
 for row in party.state.roster.values():row.bot=true
 game.bots.assign(0.0,true)
 check(party.state.roster.values().all(func(row):return row.role=="slugger"),"a lone 1v1 bot slugs from its tee")
 await clear()
