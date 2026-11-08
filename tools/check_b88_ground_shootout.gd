extends "res://../tools/check_b81_party_ui.gd"
# Real scene colliders, owner input and swept darts. Fixtures never award tags.
var game: RefCounted
var actor: Node3D
func check(value: bool,label: String,detail: Variant=""):
 checks+=1;print("FOAM_TAG88 ","PASS " if value else "FAIL ",label," "+str(detail) if not value else "")
 if not value:failures+=1
func shoot() -> Dictionary:
 party.projectiles.clear();party._clock+=1;party.state.roster["1"].ready=0
 var solution: Dictionary=game.local_aim_solution(actor);party.rider_action(actor,"use")
 check(party.projectiles.size()==1,"one owned input creates one foam dart")
 return solution
func travel() -> Dictionary:
 var dart: Dictionary=party.projectiles[0] if not party.projectiles.is_empty() else {}
 for i in 130:
  if party.projectiles.is_empty():break
  party._projectile_tick(1.0/60,party._riders())
 return dart
func run():
 for node in root.get_children():node.process_mode=Node.PROCESS_MODE_DISABLED
 fixture=load("res://../tools/party_bots_fixture.gd");await setup(4)
 var crew: Array=[]
 for rider in main.local_riders():crew.append({"type":"human","id":party._id(rider)})
 check(party.start_round("shootout","unity",{"format":"practice","arena_camera":"split","participants":crew}),"grounded Foam Tag starts as a selectable event")
 freeze();party.state.phase="playing";party._clock=20;party.state.elapsed=10;party._prepare();freeze();game=party._game_module();actor=main.me()
 for rider in main.local_riders():
  rider._build_visual();rider.cam=Camera3D.new();rider.add_child(rider.cam);rider.party_locked=false
  party.state.roster[party._id(rider)].shield=0
 await physics_frame;await physics_frame
 check(party.state.remaining==90 and not game.finished(),"the full 90-second team match uses score rather than a low individual cap")
 check(party.stations.is_empty() and party.projectiles.is_empty() and game.targets.is_empty(),"no weapon racks, mounts or floating target distractions")
 check(party._riders().values().all(func(rider):return rider.mode=="walk" and rider.allowed==["walk"] and rider.air_hops_max==0 and rider.has_node("PartyToy")),"all four riders get one blaster and grounded movement")
 check(not party._world.find_children("*","Node",true,false).any(func(node):return node.has_meta("party_trampoline")),"shootout has no automatic trampoline launches")
 var excluded: Array[RID]=[]
 for rider in main.local_riders():excluded.append(rider.get_rid())
 var lawn: Node=party._world.get_node("FoamTagGround");var point: Vector2=game.center()+Vector2(-18,0)
 var floor_hit: Dictionary=main.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(point.x,3,point.y),Vector3(point.x,-1,point.y),1,excluded))
 check(not floor_hit.is_empty() and floor_hit.collider==lawn and absf(floor_hit.position.y-game.floor_at(point).y)<.001,"visible lawn and physical capsule floor coincide",floor_hit)
 for rider in main.local_riders():rider.position=game.spawn(party._id(rider),0)+Vector3.UP*.3
 for i in 45:
  await physics_frame
  for rider in main.local_riders():rider._physics_process_body(1.0/60)
 check(main.local_riders().all(func(rider):return rider.is_on_floor() and absf(rider.position.y-game.floor_at(Vector2(rider.position.x,rider.position.z)).y)<.01),"real player capsules settle on all four ground spawns",main.local_riders().map(func(rider):return [rider.position.y,rider.is_on_floor(),game.floor_at(Vector2(rider.position.x,rider.position.z)).y]))
 var rival: Node3D=main.local_riders()[1];var friend: Node3D=main.local_riders()[2];var farther: Node3D=main.local_riders()[3]
 actor.position=game.floor_at(game.center()+Vector2(-18,5));rival.position=game.floor_at(game.center()+Vector2(-18,-5));friend.position=game.floor_at(game.center()+Vector2(-18,0));farther.position=game.floor_at(game.center()+Vector2(-18,-12))
 for rider in main.local_riders():rider.velocity=Vector3.ZERO
 actor.cam.global_position=actor.position+Vector3.UP;actor.cam.global_basis=Basis.looking_at(Vector3.FORWARD)
 await physics_frame;await physics_frame
 var selected:=shoot();party.rider_action(actor,"use")
 check(selected.target=="rider:local2" and party.projectiles.size()==1,"crosshair assistance selects the visible opponent and ignores duplicate input")
 var dart:=travel()
 check(party.state.roster["1"].points==1 and party.state.roster.local2.hits==1 and party.state.roster.local3.hits==0 and party.state.roster.local4.hits==0,"one nearest opposing contact scores once and passes harmlessly through a teammate")
 check(party.state.roster.local2.shield>=1.5 and rival.knock_t<=.21,"tagged riders receive recovery protection with only a short controllable reaction")
 var feedback: Control=party._world.find_child("ShootoutAimFeedback",true,false)
 check(feedback.entries()[0].confirmed and "+1 TAG" in game.status("1"),"confirmed contact gives the owner a small +1 cue and status")
 tags.sync(party.state.roster,party._riders(),main.local_riders())
 check(feedback.entries()[1].tagged and "TAGGED · SAFE" in tags.labels.local2.text and "TAGGED" in game.status("local2"),"tagged rivals show protection and the victim receives its own hit confirmation")
 farther.position.x+=8;shoot();travel()
 check(party.state.roster["1"].points==1 and party.state.roster.local2.hits==1,"successive darts cannot repeatedly score against recovery protection")
 for rider in [rival,friend,farther]:rider.position=game.floor_at(game.center()+Vector2(25,20))
 # Third-person rays must converge from the muzzle, including downward pitch.
 for sample in [
  {"rider":Vector2(-18,0),"camera":Vector3(2,3.2,5),"look":Vector3(-18,.08,-9)},
  {"rider":Vector2(-18,-10),"camera":Vector3(1.8,2.4,4),"look":Vector3(-13.4,1.15,-10)}]:
  actor.position=game.floor_at(game.center()+sample.rider);actor.velocity=Vector3.ZERO
  actor.cam.global_position=actor.position+sample.camera;actor.cam.look_at(Vector3(game.center().x,0,game.center().y)+sample.look)
  await physics_frame;await physics_frame
  selected=shoot();dart=travel()
  var projected: Vector2=actor.cam.unproject_position(selected.aim_point);var center: Vector2=actor.cam.get_viewport().get_visible_rect().size*.5
  check(selected.target=="" and projected.distance_to(center)<1,"unassisted crosshair projects to the actual pitched camera world intersection")
  check(not dart.is_empty() and dart.at.distance_to(selected.aim_point)<.035,"the actual dart meets the point indicated by the offset third-person crosshair",{"dart":dart.get("at"),"aim":selected.aim_point})
 actor.position=game.floor_at(game.center()+Vector2(-7,0));rival.position=game.floor_at(game.center()+Vector2(7,0));party.state.roster.local2.shield=0
 actor.cam.global_position=actor.position+Vector3.UP;actor.cam.global_basis=Basis.looking_at(Vector3.RIGHT)
 await physics_frame;await physics_frame
 selected=shoot();travel()
 check(selected.target=="" and party.state.roster["1"].points==1,"solid cover blocks both target assistance and authoritative tags")
 var shots:=int(party.state.roster["1"].shot_seq);paused=true;party.rider_action(actor,"use");paused=false
 check(int(party.state.roster["1"].shot_seq)==shots,"paused input cannot fire or score")
 party.state.elapsed+=2
 check(not feedback.entries()[0].confirmed and "+1 TAG" not in game.status("1"),"confirmed-tag feedback expires without replay")
 party.state.roster.local2.shield=.7;game.action("local2","use");tags.sync(party.state.roster,party._riders(),main.local_riders());party.projectiles.clear()
 check(party.state.roster.local2.shield==0 and "SAFE" not in tags.labels.local2.text and not feedback.entries()[1].tagged,"firing ends protection immediately and old victim cues expire")
 check(game.team_score(0)==1 and game.team_score(1)==0,"event metrics use persistent Blue and Gold assignments")
 for distance in [12.0,25.0]:
  actor.position=game.floor_at(game.center()+Vector2(-18,8));actor.velocity=Vector3.ZERO
  rival.position=actor.position+Vector3.FORWARD*distance;rival.velocity=Vector3.RIGHT*3;party.state.roster.local2.shield=0
  actor.cam.global_position=actor.position+Vector3.UP;actor.cam.global_basis=Basis.looking_at(Vector3.FORWARD)
  await physics_frame;await physics_frame
  var before:=int(party.state.roster["1"].points);selected=shoot()
  for i in 115:
   if party.projectiles.is_empty():break
   rival.position+=rival.velocity/60.0;party._projectile_tick(1.0/60,party._riders())
  check(selected.target=="rider:local2" and int(party.state.roster["1"].points)==before+1,"assisted dart actually intercepts a moving rival at %dm using its24m/s speed"%distance)
  rival.velocity=Vector3.ZERO
 var config: Dictionary=party.normalized_config({"format":"cup"})
 check(config.circuit_rounds==4 and config.playlist.map(func(row):return row.kind)==["soccer","shootout","platform_climb","baseball"],"Party Games contains four distinct sports with both separated modes")
 var cup: Dictionary=party.CUP.fresh()
 for i in 4:cup=party.CUP.award(cup,str(i),[1,1] if i==0 else [2,1])
 check(cup.complete and cup.events.size()==4 and cup.totals==[10,1],"all four team results survive the ledger including a shared tie")
 var lawn_ref: WeakRef=weakref(lawn);party.stop_round();await frames(3)
 check(not is_instance_valid(lawn_ref.get_ref()) and main.local_riders().all(func(rider):return not rider.has_node("PartyToy")),"leaving the round removes its floor and weapons from Story")
 main.free();game=null;actor=null;await frames(2);call_deferred("finish_check")
func finish_check():
 await frames(2);print("FOAM_TAG88_RESULT checks=",checks," failures=",failures);quit(1 if failures else 0)
