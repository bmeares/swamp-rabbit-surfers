extends "res://../tools/check_b88_bounce_bump.gd"
# b93 Bounce Bump: STOMP (Dive onto a trampoline bucks rivals on it) and the
# FINAL double-points stretch. Real capsules, real pads, host authority.
func check(ok: bool,label: String,detail: Variant=""):
 checks+=1;failures+=int(not ok);evidence.append({"ok":ok,"label":label,"detail":detail})
 print("BOUNCE93 ","PASS " if ok else "FAIL ",label," "+str(detail) if not ok else "")
func land_on(actor: Node3D,pad: Dictionary,offset: Vector3):
 actor.reset_party_bounce();actor.party_locked=false;actor.parked=false;actor.knock_t=0
 actor.global_position=pad.at+offset;actor.velocity=Vector3(0,-6,0)
# A stomp-thrown rider whose loose (ragdoll) body falls onto another trampoline
# is relaunched as one piece: no joint separation, no drift or joint reset.
func thrown_landing(b: Node3D):
 var rag: Script=load("res://party/physical_ragdoll.gd")
 var pad: Dictionary=game.pads[1];party.state.arcade.goal_ready=999.0
 for row in party.state.roster.values():row.shield=0
 b.reset_party_bounce();b.party_locked=false;b.knock_t=0
 rag.sync(b);b.global_position=pad.at+Vector3(1.0,6.0,0);b.velocity=Vector3(4,-2,0)
 game._bumps.reset();game._bounce_ready.clear()
 party._effect(party._id(b),"bounce_bump",Vector3.ZERO,Vector2(9,0),"6.0")
 load("res://party/bounce_impact.gd").fall(b,Vector2(9,0))
 var pose: Node=rag.find_pose(b)
 var relaunched:=false;var peak:=0.0
 for i in 90:
  await physics_frame
  b._physics_process_body(1.0/30);party._clock+=1.0/30;party.state.elapsed+=1.0/30;game.tick(1.0/30,party._riders())
  if b.velocity.y>10:relaunched=true
  if pose and not pose.bodies.is_empty():
   for j in range(1,pose.records.size()):
    var record: Dictionary=pose.records[j]
    peak=maxf(peak,(pose.bodies[record.parent].global_transform*record.anchor_a).distance_to(pose.bodies[j].global_transform*record.anchor_b))
 check(pose!=null and relaunched,"a thrown loose rider lands on another trampoline and is relaunched",{"relaunched":relaunched})
 check(peak<rag.MAX_JOINT_DRIFT and int(pose.joint_resets)==0 and int(pose.drift_resets)==0,"the relaunched ragdoll keeps every joint together (no snap)",{"peak":peak,"joint":pose.joint_resets,"drift":pose.drift_resets})
func run():
 for node in root.get_children():node.process_mode=Node.PROCESS_MODE_DISABLED
 fixture=load("res://../tools/party_bots_fixture.gd");await setup(3);party.name="Party"
 var crew: Array=[]
 for rider in main.local_riders():crew.append({"type":"human","id":party._id(rider)})
 check(party.start_round("platform_climb","unity",{"format":"practice","arena_camera":"shared","participants":crew}),"bounce arena starts")
 freeze();party.state.phase="playing";party._clock=10;party.state.elapsed=10;party.state.remaining=80;party._prepare();freeze();game=party._game_module()
 var ids: Array=party.state.roster.keys();var stomper:=str(ids[0]);var rival:="";var mate:=""
 for id in ids:
  if id==stomper:continue
  if game._teammate(stomper,id):mate=id
  elif rival=="":rival=id
 if mate=="":
  for id in ids:
   if id!=stomper and id!=rival:party.state.roster[id].team=party.state.roster[stomper].team;mate=id
 var riders: Dictionary=party._riders();var a: Node3D=riders[stomper];var b: Node3D=riders[rival];var c: Node3D=riders[mate]
 for actor in [a,b,c]:actor._build_visual();game.prepare_rider(actor,party.state.roster[party._id(actor)])
 for row in party.state.roster.values():row.shield=0
 var pad: Dictionary=game.pads[0];game._bumps=ContactsOff.new(game);party.state.arcade.goal_ready=999.0
 # Rival and teammate stand low on the pad; the stomper dives and lands.
 land_on(b,pad,Vector3(3.0,.6,0));b.velocity=Vector3.ZERO;land_on(c,pad,Vector3(-3.0,.6,0));c.velocity=Vector3.ZERO
 land_on(a,pad,Vector3(0,3,0));party._action(stomper,"dive")
 check(float(a._dive_t)>0,"Dive works in the air over a trampoline")
 a.global_position=pad.at+Vector3(0,.1,0);a.velocity=Vector3(0,-8,0)
 var points: int=int(party.state.roster[stomper].points);var seq: int=int(party.state.arcade.get("stomp_seq",0))
 clock_step(.02)
 check(int(party.state.arcade.get("stomp_seq",0))==seq+1 and int(party.state.roster[stomper].stomps)==1,"landing a Dive on a pad is one STOMP")
 check(int(party.state.roster[stomper].points)==points+1 and int(party.state.roster[stomper].stomp_hits)==1,"each bucked rival scores +1 (teammates never)",party.state.roster[stomper].points-points)
 check(b.velocity.y>=6 and Vector2(b.velocity.x,b.velocity.z).dot(Vector2.RIGHT)>4,"the rival on the pad is launched up and outward",b.velocity)
 check(c.velocity.length()<1,"the stomper's teammate is not launched",c.velocity)
 check(str(party.state.roster[rival].bounce_last_hit)==stomper,"a stomp-launched rival who falls off credits the stomper's ring-out")
 check(a.velocity.y>19,"the stomper earns a power rebound",a.velocity.y)
 clock_step(.5)
 check(int(party.state.arcade.get("stomp_seq",0))==seq+1,"one dive slams only once")
 # A plain landing (no dive) never stomps.
 for row in party.state.roster.values():row.shield=0
 party._clock+=2;land_on(b,pad,Vector3(3,.6,0));b.velocity=Vector3.ZERO;land_on(a,pad,Vector3(0,.1,0))
 game._bounce_ready.clear();clock_step(.02)
 check(int(party.state.arcade.get("stomp_seq",0))==seq+1 and b.velocity.length()<1,"an ordinary landing never stomps")
 # Review: a landing while the dive cooldown runs, but after the dive ended, is ordinary.
 for row in party.state.roster.values():row.shield=0
 party._clock+=2;party.state.roster[stomper].dive_ready=party._clock+.8;land_on(b,pad,Vector3(3,.6,0));b.velocity=Vector3.ZERO;land_on(a,pad,Vector3(0,.1,0));a._dive_t=0
 game._bounce_ready.clear();clock_step(.02)
 check(int(party.state.arcade.get("stomp_seq",0))==seq+1,"a landing during the dive cooldown without an active dive is not a stomp")
 # Final stretch doubles every score once announced.
 party.state.remaining=game._rules.FINAL_SECONDS+1;var final_seq: int=int(party.state.arcade.get("final_seq",0))
 clock_step(.02)
 check(int(party.state.arcade.get("final_seq",0))==final_seq and game._rules.multiplier()==1,"before the final stretch scores are single")
 party.state.remaining=game._rules.FINAL_SECONDS-1;clock_step(.02);clock_step(.02)
 check(int(party.state.arcade.get("final_seq",0))==final_seq+1 and game._rules.multiplier()==2,"the final stretch is announced once and doubles scores")
 points=int(party.state.roster[stomper].points);game.award(stomper,1,"AIR BUMP")
 check(int(party.state.roster[stomper].points)==points+2 and game.status(stomper).contains("+2"),"an air bump is worth +2 in the final stretch")
 game.award(stomper,2,"RING-OUT")
 check(int(party.state.roster[stomper].points)==points+6,"a ring-out is worth +4 in the final stretch")
 party.state.config.warmup=true
 check(game._rules.multiplier()==1,"warm-up never doubles")
 party.state.config.warmup=false
 # CPU: slam when dropping onto a pad with a rival low on it.
 for row in party.state.roster.values():row.shield=0
 land_on(b,pad,Vector3(2,.2,0));b.velocity=Vector3.ZERO;a.global_position=pad.at+Vector3(0,3,0);a.velocity=Vector3(0,-3,0);a._dive_t=0
 check(game.bot_dive_hint(stomper,a),"a CPU dropping onto an occupied pad chooses to stomp")
 b.global_position=pad.at+Vector3(40,0,0)
 check(not game._rules.bot_wants_stomp(stomper,a),"a CPU does not stomp an empty pad")
 # Presentation counters reach the impact observer once.
 var impact: Node=game._impact;var observed: Dictionary=impact.seen.duplicate()
 var late: Node=load("res://party/bounce_impact.gd").new();party._world.add_child(late);late.setup(party);late._round=-1
 late.observe(party.state)
 check(late.seen.final_seq==int(party.state.arcade.final_seq) and late.slots.all(func(slot):return not slot.root.visible),"a late joiner adopts counters without replaying old pops or the banner")
 late.queue_free()
 game.sync_visuals();game.sync_visuals()
 check(int(impact.seen.stomp_seq)==int(party.state.arcade.stomp_seq) and int(impact.seen.final_seq)==int(party.state.arcade.final_seq),"stomp and final-stretch counters reach every peer's observer",observed)
 await thrown_landing(b)
 await clear();game=null
 print("BOUNCE93_RESULT checks=",checks," failures=",failures);quit(int(failures>0))
