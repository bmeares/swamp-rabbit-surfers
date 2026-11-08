extends "res://../tools/check_b81_party_ui.gd"
var game: RefCounted
var evidence: Array=[]
class ContactsOff extends "res://party/bounce_contacts.gd":
 func tick(_dt: float,_riders: Dictionary):pass
func check(ok: bool,label: String,detail: Variant=""):
 checks+=1;failures+=int(not ok);evidence.append({"ok":ok,"label":label,"detail":detail})
 print("BOUNCE_BUMP88 ","PASS " if ok else "FAIL ",label," "+str(detail) if not ok else "")
func clock_step(dt:=.02):
 party._clock+=dt;party.state.elapsed+=dt;game.tick(dt,party._riders())
func pair(at: Vector3,av: Vector3,bv: Vector3,spread:=1.1):
 var a: Node3D=main.me();var b: Node3D=main.players.get_node("local2")
 for actor in [a,b]:
  actor.reset_party_bounce();actor.party_locked=false;actor.parked=false;actor.knock_t=0
  var row: Dictionary=party.state.roster[party._id(actor)];row.shield=0;row.eliminated=false
 a.position=at-Vector3.RIGHT*spread*.5;b.position=at+Vector3.RIGHT*spread*.5;a.velocity=av;b.velocity=bv
 game._bumps.reset();party.state.arcade.goal_ready=999.0
func controlled_cases(course: String):
 var crew: Array=[]
 for rider in main.local_riders():crew.append({"type":"human","id":party._id(rider)})
 check(party.prepare_round("platform_climb",course,{"format":"practice","participants":crew,"arena_camera":"shared"}),course+" contact arena prepares")
 game=party._game_module();var held: Dictionary=party.state.duplicate(true);game.tick(.1,party._riders());game.action("1","use")
 check(party.state==held and party.projectiles.is_empty(),course+" preparation cannot score, launch or fire")
 party.commit_prepared_round();freeze();party.state.phase="playing";party._clock=10;party.state.elapsed=10;party._prepare();freeze()
 var a: Node3D=main.me();var b: Node3D=main.players.get_node("local2");a._build_visual();game.prepare_rider(a,party.state.roster["1"])
 if "--negative=contacts-off" in OS.get_cmdline_user_args():
  game._bumps=ContactsOff.new(game)
  pair(game.pads[0].at+Vector3.UP*7,Vector3.RIGHT*10,Vector3.ZERO);clock_step()
  check(party.state.roster["1"].points==1,"negative control detects missing contact score")
  check(b.velocity.x>=6,"negative control detects missing physical recoil")
  await clear();game=null;quit(int(failures>0));return
 check(a.has_node("PartyBounceBumper") and not a.has_node("PartyToy") and game.targets.is_empty() and party.projectiles.is_empty(),course+" riders wear team bumpers with no guns or floating targets")
 game.action("1","use");game.action("local2","use")
 check(party.projectiles.is_empty() and int(party.state.roster["1"].points)==0,"fire is inert in contact competition")
 var at: Vector3=game.pads[0].at+Vector3.UP*7
 pair(at,Vector3.RIGHT*10,Vector3.ZERO);clock_step()
 var score:=int(party.state.roster["1"].points)
 check(score==1 and party.state.roster.local2.points==0,"real approaching air contact scores only its initiator")
 check(b.velocity.x>=6 and b.velocity.y>=3 and b.knock_t==0 and b._bounce_air_control,"victim receives actual steerable momentum without a long control lock",b.velocity)
 check(party.state.arcade.bump_seq==1 and party.state.roster["1"].bounce_notice.text=="+1 AIR BUMP","contact publishes one bounded feedback event")
 clock_step(.1);clock_step(.1)
 check(int(party.state.roster["1"].points)==score,"continuous overlapping contact cannot farm points")
 pair(at,Vector3.RIGHT*10,Vector3.LEFT*10);clock_step(1.0)
 check(int(party.state.roster["1"].points)==score and party.state.roster.local2.points==0 and party.state.roster["1"].bounce_notice.text=="CLASH!","equal head-on contacts recoil without giving either seat a scoring advantage")
 check(is_equal_approx(a.velocity.y,b.velocity.y) and is_equal_approx(absf(a._contact_push.x),absf(b._contact_push.x)) and is_equal_approx(party.state.roster["1"].shield,party.state.roster.local2.shield),"equal clash gives both seats equal lift, recoil and grace")
 pair(game.pads[0].at+Vector3.UP*.2,Vector3.ZERO,Vector3.ZERO);clock_step(1.0)
 check(int(party.state.roster["1"].points)==score,"stationary grounded rubbing cannot score")
 pair(at,Vector3.RIGHT*10,Vector3.ZERO);party.state.roster.local2.shield=1;clock_step(1.0)
 check(int(party.state.roster["1"].points)==score and b.velocity==Vector3.ZERO,"protected return blocks both score and physical attack")
 var team: int=party.state.roster.local2.team
 pair(at,Vector3.RIGHT*10,Vector3.ZERO);party.state.roster.local2.team=party.state.roster["1"].team;clock_step(1.0)
 check(int(party.state.roster["1"].points)==score and b.velocity==Vector3.ZERO,"teammates cannot farm points or knock each other out")
 party.state.roster.local2.team=team
 pair(at,Vector3.RIGHT*10,Vector3.ZERO);party.state.circuit_paused=true;held=party.state.duplicate(true);game.tick(.1,party._riders())
 check(party.state==held and b.velocity==Vector3.ZERO,"paused arena keeps contact and points frozen")
 party.state.circuit_paused=false
 pair(at,Vector3.RIGHT*10,Vector3.ZERO,5);clock_step(1.0);a.position+=Vector3.RIGHT*30;clock_step()
 check(int(party.state.roster["1"].points)==score,"teleport-sized movement cannot manufacture swept contact")
 pair(at,Vector3.RIGHT*12,Vector3.ZERO,4);clock_step(1.0);a.position+=Vector3.RIGHT*4.2;clock_step(.1)
 check(int(party.state.roster["1"].points)==score+1,"a fast swept crossing still finds the real rival contact")
 score=int(party.state.roster["1"].points)
 party.state.roster.local2.shield=0;b._dive_t=.4;b.position.y=game.floor_y-8;clock_step(.1)
 check(party.state.roster["1"].points==score+2 and b.position.y>game.floor_y and b._dive_t==0,"recent rival ring-out awards a bonus and immediately returns the fallen player")
 check(party.state.roster.local2.shield>=1.3 and not party.state.roster.local2.eliminated and b.get_node_or_null("PartyDivePose")==null,"safe return restores control with protection and no elimination")
 var ringouts:=int(party.state.arcade.ringout_seq);clock_step(.1)
 check(int(party.state.arcade.ringout_seq)==ringouts,"one fall cannot repeat ring-out credit")
 for recovery in ["return","fall"]:
  pair(at,Vector3.RIGHT*10,Vector3.ZERO);clock_step(1.0)
  score=int(party.state.roster["1"].points)
  a.position=game.pads[0].at+Vector3.UP*8;a.velocity=Vector3.ZERO
  b.position=game.pads[1].at+Vector3.UP*.2;b.velocity=Vector3.DOWN
  clock_step(.5)
  check(party.state.roster.local2.bounce_last_hit=="" and b.velocity.y>16,"safe pad landing clears old opponent attribution before the next jump")
  if recovery=="return":game.action("local2","interact")
  else:b.position.y=game.floor_y-8;clock_step(.5)
  check(int(party.state.roster["1"].points)==score,"a later unrelated "+recovery+" cannot credit the hit before a safe landing")
 b.position=game.pads[1].at+Vector3.UP*8;b.velocity=Vector3.ZERO
 var row: Dictionary=party.state.roster["1"];row.shield=0;party.state.arcade.goal_pad=0;party.state.arcade.goal_step=0;party.state.arcade.goal_ready=0
 a.position=game.pads[0].at+Vector3.UP*.2;a.velocity=Vector3.DOWN;a.air_hops_used=3;game._bounce_ready.clear();score=int(row.points);clock_step(1.0)
 check(row.points==score+1 and party.state.arcade.goal_pad==0 and a.velocity.y>=19 and a.air_hops_used==0,"gold landing awards once, holds the contested pad and automatically launches")
 check(is_equal_approx(float(party.state.arcade.goal_closes),float(party.state.elapsed)+4.0) and game._goal_label.text=="GOLD +1 · 4s" and game.guidance_target("1").label.begins_with("Gold claimed"),"gold contest shows its four-second window and personal claim state")
 var pad:=int(party.state.arcade.goal_pad);a.velocity=Vector3.DOWN;clock_step(.5)
 check(row.points==score+1 and party.state.arcade.goal_pad==pad,"repeated automatic bounce cannot farm a second claim on the active gold pad")
 a.position+=Vector3.UP*6;a.velocity=Vector3.ZERO
 b.position=game.pads[0].at+Vector3.UP*.2;b.velocity=Vector3.DOWN;party.state.roster.local2.shield=0;game._bounce_ready.erase("local2");clock_step(.5)
 check(party.state.roster.local2.points==1 and party.state.arcade.goal_pad==0 and party.state.arcade.goal_claims.size()==2,"a rival still has time to contest and claim the same gold pad")
 clock_step(2.9)
 check(party.state.arcade.goal_pad==0,"gold stays contested through the complete window")
 clock_step(.11);pad=int(party.state.arcade.goal_pad)
 check(pad==1 and party.state.arcade.goal_claims.is_empty(),"the expired contest moves to a reachable pad and renews every player's claim")
 a.position=game.pads[pad].at+Vector3.UP*.2;a.velocity=Vector3.DOWN;a._bounce_press_age=.08;clock_step(1.0)
 check(row.points==score+2 and a.velocity.y>20,"the next actual gold contact scores and optional pump preserves higher launch")
 check(party.state.arcade.landing_seq==3 and is_instance_valid(game._goal_marker) and game._goal_marker.get_child_count()==2,"one static gold destination publishes clear landing events")
 var floor_ok:=true;var exclude: Array[RID]=[]
 for actor in party._riders().values():exclude.append(actor.get_rid())
 await physics_frame;await physics_frame
 for entry: Dictionary in game.pads:
  var query:=PhysicsRayQueryParameters3D.create(entry.at+Vector3.UP*2,entry.at-Vector3.UP,1,exclude)
  var hit:=main.get_world_3d().direct_space_state.intersect_ray(query)
  floor_ok=floor_ok and not hit.is_empty() and absf(hit.position.y-entry.at.y)<.05
 check(floor_ok,course+" every trampoline retains physical landing collision")
 a.reset_party_bounce();a.velocity=Vector3.ZERO
 var original_stats: Dictionary=a.party_stats;a.party_stats={};a.party_bump(Vector2.RIGHT*10,3)
 check(a.velocity==Vector3.ZERO and a._contact_push==Vector2.ZERO,"bounce impulse cannot affect ordinary Story movement")
 a.party_stats=original_stats;a.party_bump(Vector2(NAN,1),3);a.party_bump(Vector2.RIGHT,INF)
 check(a.velocity==Vector3.ZERO and a._contact_push==Vector2.ZERO,"malformed impulses cannot poison the capsule")
 a.dive(Vector2(10,0));var pose: Node=a.get_node("PartyDivePose");pose.set_process(false);pose._process(.2)
 var badge:=preload("res://party/bounce_team_badge.gd").new();a.add_child(badge);badge.setup(0);badge.sync(a)
 var rig: Skeleton3D=pose.skeletons[0];var bone:=rig.find_bone("upper_arm.L");var arm:=rig.get_bone_global_pose(bone)
 var expected: Vector3=rig.global_transform*(arm.origin+arm.basis*rig.get_bone_global_rest(bone).basis.inverse()*Vector3(.10,-.075,.035))
 check(badge.mounts[0].global_position.distance_to(expected)<.001,"team shoulder badge follows the actual diving rig")
 var bumper: Node3D=a.get_node("PartyBounceBumper");bumper._process(0)
 var hips:=rig.get_bone_global_pose(rig.find_bone("hips"));expected=rig.global_transform*(hips.origin-Vector3.UP*.03)
 check(bumper.global_position.distance_to(expected)<.001,"inflatable bumper stays attached to the actual diving hips")
 a.visual.set_meta("first_person_active",true);badge.sync(a);bumper._process(0)
 var layer:=preload("res://player/first_person_visual.gd").head_layer(a)
 check(badge.pieces.all(func(piece):return piece.layers==layer) and bumper.pieces.all(func(piece):return piece.layers==layer),"both attachments preserve owner-only first-person masking")
 a.visual.set_meta("first_person_active",false);badge.free();a.reset_party_bounce()
 a.party_bump(Vector2.RIGHT*9,3)
 party.stop_round();await frames(3)
 check(not a.has_node("PartyBounceBumper") and not b.has_node("PartyBounceBumper") and a.party_stats.is_empty(),"round teardown removes bumper models and returns ordinary movement")
 check(a._contact_push==Vector2.ZERO and a._bounce_horizontal==Vector2.ZERO and not a._bounce_air_control,"a live bumper impulse cannot leak into Story after teardown")
func cpu_case(course: String):
 main.coop.members.clear()
 for actor in main.players.get_children():
  if actor.name!="1":actor.free()
 var crew: Array=[{"type":"human","id":"1"}]
 for i in 5:crew.append({"type":"bot","difficulty":"normal"})
 check(party.start_round("platform_climb",course,{"format":"practice","participants":crew}),course+" physical CPU match starts")
 freeze();party.state.phase="playing";party._prepare();game=party._game_module();main.me().position=game.pads[0].at+Vector3.UP*8
 var visited: Dictionary={};var sequences: Dictionary={};var launches:=0
 for bot in party._bots.actors.values():bot.set_physics_process(true)
 party.set_physics_process(true)
 for frame in 2400:
  await physics_frame
  for id: String in party._bots.actors:
   var row: Dictionary=party.state.roster[id];var seq:=int(row.get("bounce_seq",0))
   if seq>int(sequences.get(id,0)):
    launches+=seq-int(sequences.get(id,0));visited[int(row.bounce_pad)]=true;sequences[id]=seq
 freeze()
 var state: Dictionary=party.state.arcade
 var report: Dictionary={"course":course,"seconds":40,"launches":launches,"pads":visited.keys(),"gold":state.landing_seq,"bumps":state.bump_seq,"falls":state.ringout_seq,"score":game.team_score(0)+game.team_score(1)}
 print("BOUNCE_BUMP88_CPU ",JSON.stringify(report))
 check(launches>=25 and visited.size()>=3 and state.landing_seq>=3,course+" ordinary CPU physics reaches successive gold pads",report)
 check(state.bump_seq>=2 and party._bots.actors.values().all(func(actor):return actor.position.is_finite()),course+" ordinary CPU physics produces real body bumps and remains finite",report)
 check(party.projectiles.is_empty() and party.state.get("toybox",{}).get("props",{}).is_empty(),course+" CPU play never spawns guns, darts or loose clutter")
 party.stop_round();await frames(3)
func run():
 for node in root.get_children():node.process_mode=Node.PROCESS_MODE_DISABLED
 fixture=load("res://../tools/party_bots_fixture.gd");await setup(2);party.name="Party"
 await controlled_cases("unity")
 if "--negative=contacts-off" in OS.get_cmdline_user_args():return
 await controlled_cases("downtown")
 await cpu_case("unity");await cpu_case("downtown")
 await clear();game=null
 FileAccess.open("res://../build/b88/movement/bounce-bump.json",FileAccess.WRITE).store_string(JSON.stringify({"checks":checks,"failures":failures,"evidence":evidence},"  "))
 print("BOUNCE_BUMP88_RESULT checks=",checks," failures=",failures);quit(int(failures>0))
