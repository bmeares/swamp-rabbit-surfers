extends "res://../tools/check_b81_party_ui.gd"
# Foam Tag b93 rules on the real two-storey arena colliders: knockdown,
# protection without chain hits, streaks, the power-up pad, comeback reloads,
# shots up to and down from the decks in Split and Shared aim, partial cover,
# screened return pockets, fall/out-of-arena handling and deterministic rebuild.
const PHYSICS=preload("res://party/physical_ragdoll.gd")
var game: RefCounted
var riders: Array=[]
var H:=0.0
func check(value: bool,label: String,detail: Variant=""):
 checks+=1;print("FOAM_RULES93 ","PASS " if value else "FAIL ",label," "+str(detail) if not value else "")
 if not value:failures+=1
func at(local: Vector3) -> Vector3:return game.arena.world(local)
func reset_rows():
 party.projectiles.clear()
 for rider in riders:
  var row: Dictionary=party.state.roster[party._id(rider)]
  row.shield=0.0;row.down_until=0.0;row.ready=0.0;row.power="";row.power_until=0.0;rider.knock_t=0.0;rider.velocity=Vector3.ZERO
func fly(steps:=130,moving:=false):
 for i in steps:
  if party.projectiles.is_empty():break
  game.projectile_tick(1.0/60,party._riders())
func aim_camera(rider: Node3D,target: Vector3):
 rider.cam.global_position=rider.global_position+Vector3.UP*1.6-(target-rider.global_position).normalized()*.01
 rider.cam.look_at(target)
func fire(rider: Node3D) -> Dictionary:
 party._clock+=1;party.state.roster[party._id(rider)].ready=0
 var solution: Dictionary=game.local_aim_solution(rider);party.rider_action(rider,"use");return solution
func physics(count:=2):
 for i in count:await physics_frame
func run():
 for node in root.get_children():node.process_mode=Node.PROCESS_MODE_DISABLED
 fixture=load("res://../tools/party_bots_fixture.gd");await setup(4)
 var crew: Array=[]
 for rider in main.local_riders():crew.append({"type":"human","id":party._id(rider)})
 check(party.start_round("shootout","unity",{"format":"practice","arena_camera":"split","participants":crew}),"Foam Tag starts")
 freeze();party.state.phase="playing";party._clock=20;party.state.elapsed=20;party._prepare();freeze();game=party._game_module();H=game.ARENA.DECK_H
 riders=main.local_riders()
 for rider in riders:
  rider._build_visual();rider.cam=Camera3D.new();rider.add_child(rider.cam);rider.party_locked=false
 check(party.team_of("1")==0 and party.team_of("local2")==1 and party.team_of("local3")==0 and party.team_of("local4")==1,"fixture teams alternate Blue/Gold",[party.team_of("1"),party.team_of("local2")])
 reset_rows();await physics()
 await knockdown();await streaks();await powerup();await comeback()
 await deck_shots();await shared_shots();await cover_and_floor();await returns();await rebuild();await camera_teardown()
 await clear();print("FOAM_RULES93_RESULT checks=",checks," failures=",failures);quit(1 if failures else 0)

func knockdown():
 var me: Node3D=riders[0];var rival: Node3D=riders[1]
 me.global_position=at(Vector3(-20,0,2));rival.global_position=at(Vector3(-10,0,2))
 riders[2].global_position=at(Vector3(25,0,20));riders[3].global_position=at(Vector3(25,0,-20))
 aim_camera(me,rival.global_position+Vector3.UP);await physics()
 var solution:=fire(me);fly()
 var row: Dictionary=party.state.roster.local2;var pose: Node=PHYSICS.find_pose(rival)
 check(solution.target=="rider:local2" and row.hits==1 and game.down("local2"),"a swept dart knocks the rival down",solution.target)
 check(is_instance_valid(pose) and pose.state=="bonk" and absf(rival.knock_t-game.KNOCKDOWN)<.02,"full physical ragdoll knockdown of %.1fs on the owner"%game.KNOCKDOWN,{"knock":rival.knock_t,"state":pose.state if pose else null})
 check(rival._knock_vel.x>game.KNOCK_PUSH*.9 and absf(rival._knock_vel.y)<.5,"the push follows the shot direction",rival._knock_vel)
 var events: Array=party.state.shootout.events
 check(not events.is_empty() and events.back().kind=="hit" and str(events.back().word) in game.HIT_WORDS,"a comic hit event is published for every peer",events)
 var seq:=int(party.state.shootout.event_seq);var fx: Node=party._world.get_node("FoamTagFx");fx._process(0)
 check(fx.last_seq==seq and party._world.get_node_or_null("ComicFX")!=null,"local presentation consumes the hit once and pops a comic word")
 # While down: cannot fire. Protected: cannot be indicated or tagged again.
 var shots:=int(row.get("shot_seq",0));party._clock+=1;row.ready=0;game.action("local2","use")
 check(int(row.get("shot_seq",0))==shots and party.projectiles.is_empty(),"a knocked-down rider cannot fire")
 var returns:=int(row.get("shootout_returns",0));party._clock+=5;game.action("local2","rescue");game.action("local2","interact")
 check(game.down("local2") and int(row.get("shootout_returns",0))==returns and rival.knock_t>1.0,"Return cannot skip a knockdown (no instant protected respawn)",{"returns":row.get("shootout_returns"),"knock":rival.knock_t})
 aim_camera(me,rival.global_position+Vector3.UP);solution=fire(me);fly()
 check(solution.target=="" and row.hits==1,"no chain knockdown: protection removes assistance and swept contact")
 check(not is_instance_valid(game.opponent("1",me)) or game.opponent("1",me)!=rival,"CPU opponent selection skips the protected rider")
 # The owner's capsule stays down for the knockdown, then moves again under protection.
 for i in int(game.KNOCKDOWN*60)+4:rival._physics_process_body(1.0/60)
 party.state.elapsed+=game.KNOCKDOWN+.05
 check(rival.knock_t<=0 and not game.down("local2") and game.protected("local2") and "SAFE" in game.status("local2"),"getting up leaves visible protection while moving",[rival.knock_t,game.status("local2")])
 fx._process(0);check(fx.bubbles.any(func(bubble):return bubble.visible and bubble.global_position.distance_to(rival.global_position)<1.5),"a protection shell is drawn around the recovering rider")
 row.ready=0;party._clock+=1;game.action("local2","use")
 check(row.shield==0 and party.projectiles.size()==1,"firing ends protection early (the getting-up rider chooses)")
 reset_rows()

func streaks():
 var me: Node3D=riders[0];var rival: Node3D=riders[1];var other: Node3D=riders[3]
 var start:=int(party.state.roster["1"].points);party.state.roster["1"].foam_streak=0
 me.global_position=at(Vector3(-20,0,2));rival.global_position=at(Vector3(-10,0,2));other.global_position=at(Vector3(-10,0,-1))
 aim_camera(me,rival.global_position+Vector3.UP);await physics();fire(me);fly()
 check(int(party.state.roster["1"].points)==start+1 and party.state.roster["1"].foam_streak==1,"the first tag of a streak scores 1")
 aim_camera(me,other.global_position+Vector3.UP);await physics();fire(me);fly()
 check(int(party.state.roster["1"].points)==start+3 and "DOUBLE" in str(party.state.roster["1"].shootout_notice.text) and party.state.shootout.events.back().kind=="double","the 2nd consecutive tag scores +2 DOUBLE!",party.state.roster["1"])
 reset_rows()
 aim_camera(rival,me.global_position+Vector3.UP);await physics();fire(rival);fly()
 check(int(party.state.roster["1"].foam_streak)==0 and int(party.state.roster.local2.foam_streak)==1,"being tagged ends the streak")
 reset_rows()

func powerup():
 var me: Node3D=riders[0];var power: Dictionary=party.state.shootout.power
 power.kind="triple";power.ready_at=float(party.state.elapsed)
 me.global_position=game.arena.pad_point()+Vector3(.4,0,.2);game.tick(1.0/60,party._riders())
 var row: Dictionary=party.state.roster["1"]
 check(game.power_of("1")=="triple" and power.kind=="rapid" and absf(float(power.ready_at)-float(party.state.elapsed)-game.POWER_RESPAWN)<.05,"the bridge pad grants TRIPLE, rotates to RAPID and respawns later",power)
 check(party.state.shootout.events.back().kind=="power","the pickup is a replicated event (party_powerup on every peer)")
 party.projectiles.clear();row.ready=0;party._clock+=1;me.set_meta("party_shot_aim",Vector3.RIGHT);game.action("1","use");me.remove_meta("party_shot_aim")
 var spread: Array=party.projectiles.map(func(p):return rad_to_deg(Vector3.RIGHT.signed_angle_to(p.vel.normalized(),Vector3.UP)))
 check(party.projectiles.size()==3 and spread.any(func(a):return a>5) and spread.any(func(a):return a< -5),"TRIPLE fires a three-dart spread",spread)
 party.state.elapsed=float(power.ready_at);game.tick(1.0/60,party._riders())
 check(game.power_of("1")=="rapid" and absf(game.cooldown("1")-game.RAPID_COOLDOWN)<.001,"RAPID shortens the reload")
 party.state.elapsed+=game.POWERS.rapid+.1
 check(game.power_of("1")=="" and absf(game.cooldown("1")-game.COOLDOWN)<.001,"powers expire")
 party.state.elapsed=20.0;power.ready_at=999.0;reset_rows()

func comeback():
 for id in party.state.roster:party.state.roster[id].points=0
 party.state.roster.local2.points=game.COMEBACK_GAP
 check(absf(game.cooldown("1")-game.COOLDOWN*game.COMEBACK_COOLDOWN)<.001 and absf(game.cooldown("local2")-game.COOLDOWN)<.001,"a team behind by %d reloads faster"%game.COMEBACK_GAP)
 party.state.roster.local2.points=game.COMEBACK_GAP-1
 check(absf(game.cooldown("1")-game.COOLDOWN)<.001,"the comeback reload stops when the gap closes")

# Split aim: the individual camera can pitch; assistance indicates riders above and below.
func deck_shots():
 var me: Node3D=riders[0];var high: Node3D=riders[1]
 me.global_position=at(Vector3(-5.5,0,1));high.global_position=at(Vector3(-4.5,H,-9.7))
 aim_camera(me,high.global_position+Vector3.UP*1.4);await physics()
 var hits:=int(party.state.roster.local2.hits);var solution:=fire(me);fly()
 check(solution.target=="rider:local2" and int(party.state.roster.local2.hits)==hits+1 and solution.aim.y>.2,"Split: a floor rider shoots up and knocks down a deck rider",solution)
 reset_rows()
 var low: Node3D=riders[1];high=riders[0]
 high.global_position=at(Vector3(-7.25,H,-10.2));low.global_position=at(Vector3(-6.5,0,0))
 aim_camera(high,low.global_position+Vector3.UP);await physics()
 hits=int(party.state.roster.local2.hits);solution=fire(high);fly()
 check(solution.target=="rider:local2" and int(party.state.roster.local2.hits)==hits+1 and solution.aim.y< -.1,"Split: a deck rider shoots down past the parapet gap",solution)
 reset_rows()

# Shared aim has no pitch: assistance elevates to an indicated rider inside the cone.
func shared_shots():
 var saved: Node=party._arena_camera;var camera:=Camera3D.new();main.add_child(camera)
 var fake:=SharedCamera.new();fake.camera=camera;party._arena_camera=fake
 var me: Node3D=riders[0];var high: Node3D=riders[1]
 me.global_position=at(Vector3(-5.5,0,1));high.global_position=at(Vector3(-4.5,H,-9.7))
 var flat:=high.global_position-me.global_position;me.rotation.y=atan2(-flat.x,-flat.z)
 camera.global_position=me.global_position+Vector3(0,30,20);camera.look_at(me.global_position);await physics()
 var hits:=int(party.state.roster.local2.hits);var solution:=fire(me);fly()
 check(solution.shared and solution.target=="rider:local2" and solution.aim.y>.2 and int(party.state.roster.local2.hits)==hits+1,"Shared: a floor rider's flat facing auto-elevates onto a deck rider",solution)
 reset_rows()
 high=riders[0];var low: Node3D=riders[1]
 high.global_position=at(Vector3(-7.25,H,-10.2));low.global_position=at(Vector3(-6.5,0,0))
 flat=low.global_position-high.global_position;high.rotation.y=atan2(-flat.x,-flat.z);await physics()
 hits=int(party.state.roster.local2.hits);solution=fire(high);fly()
 check(solution.shared and solution.target=="rider:local2" and solution.aim.y< -.1 and int(party.state.roster.local2.hits)==hits+1,"Shared: a deck rider's flat facing auto-depresses onto a floor rider",solution)
 party._arena_camera=saved;camera.free();fake.free();reset_rows()
class SharedCamera extends Node:
 var camera: Camera3D
 func enabled() -> bool:return true

func cover_and_floor():
 var me: Node3D=riders[0];var high: Node3D=riders[1]
 # Parapet: the body is screened, the head above it is not.
 high.global_position=at(Vector3(-4.6,H,-9.6));me.global_position=at(Vector3(-4.6,0,-1))
 aim_camera(me,high.global_position+Vector3.UP*1.4);await physics()
 var solution:=fire(me);fly()
 var body_ray: bool=game.sight(me.global_position+Vector3.UP,high.global_position+Vector3.UP*.7)
 check(not body_ray and solution.target=="rider:local2" and solution.at.y-high.global_position.y>1.3,"a parapet hides the body; assistance takes the exposed head",{"body":body_ray,"at":solution.get("at")})
 reset_rows()
 # Decks are solid floors: no hits straight through them.
 high.global_position=at(Vector3(-6,H,-12));me.global_position=at(Vector3(-6,0,-12.3))
 aim_camera(me,high.global_position+Vector3.UP);await physics()
 var hits:=int(party.state.roster.local2.hits);solution=fire(me);fly()
 check(solution.target=="" and int(party.state.roster.local2.hits)==hits,"a deck blocks darts from directly below",solution.target)
 reset_rows()

func returns():
 var me: Node3D=riders[0]
 # The deck parapets and spawn screens keep return pockets out of deck sight lines.
 var seen:=0;var total:=0
 for rect: Rect2 in game.arena.decks:
  for x in range(int(rect.position.x)+1,int(rect.end.x),2):
   for z in range(int(rect.position.y)+1,int(rect.end.y),2):
    for team in 2:
     for lane in game.RETURN_LANES:
      total+=1
      if game.sight(at(Vector3(x,H+1.5,z)),game.arena.return_point(team,lane)+Vector3.UP):seen+=1
 check(seen*10<total,"return pockets are screened from nearly every deck position",{"seen":seen,"total":total})
 var rival: Node3D=riders[1];rival.global_position=at(Vector3(-19,0,0))
 var spot: Vector3=game.return_spot("1",party._riders())
 check(not game.sight(rival.global_position+Vector3.UP,spot+Vector3.UP),"a return avoids pockets a rival can see",spot)
 # Falling off a deck is not a penalty; leaving the arena returns safely.
 reset_rows();var points:=int(party.state.roster["1"].points);var returns_before:=int(party.state.roster["1"].get("shootout_returns",0))
 me.global_position=at(Vector3(-7.25,H,-9.8));me.velocity=Vector3.ZERO;await physics()
 party._effect("1","foam_tag",Vector3.ZERO,Vector2(0,game.KNOCK_PUSH))
 for i in 150:
  me._physics_process_body(1.0/60);game.tick(1.0/60,party._riders())
  if i%10==0:await physics_frame
 check(absf(me.global_position.y-game.floor_y)<.05 and game.bots.local3(me.global_position).z>-9 and int(party.state.roster["1"].get("shootout_returns",0))==returns_before and int(party.state.roster["1"].points)==points,"a knockdown at a parapet gap tumbles the rider off the deck with no return or penalty",game.bots.local3(me.global_position))
 me.global_position=at(Vector3(-10,-6,0));game.tick(1.0/60,party._riders())
 check(int(party.state.roster["1"].shootout_returns)==returns_before+1 and party.state.roster["1"].shield>=game.RETURN_PROTECTION-.01,"leaving the arena returns to a screened pocket with protection")
 reset_rows()

func rebuild():
 # Every peer builds the same arena from the host datum: compare two builds.
 var shapes: Array=[]
 for pass_index in 2:
  var parent:=Node3D.new();main.add_child(parent)
  var arena: RefCounted=game.ARENA.new(game.center(),game.floor_y);arena.build(parent,game.floor_y-1.0)
  var rows: Array=[]
  for shape: CollisionShape3D in parent.find_children("*","CollisionShape3D",true,false):rows.append([shape.global_transform,shape.shape.size])
  shapes.append(rows);parent.free()
 check(shapes[0].size()>40 and shapes[0].size()<140 and str(shapes[0])==str(shapes[1]),"two builds from the same datum are identical; collider count stays modest",shapes[0].size())
 var bodies: int=party._world.find_children("*","StaticBody3D",true,false).size()
 check(bodies<=4,"the arena uses a handful of static bodies",bodies)
 var nodes: int=game.bots.nav.get_point_count();var deck_nodes: int=game.bots.node_level.values().count(1)
 check(nodes>150 and deck_nodes>20 and game.bots.stair_nodes.size()==4,"CPU navigation has floor, deck and four stair links",{"nodes":nodes,"deck":deck_nodes})
 for i in game.bots.stair_nodes.size():
  var link: Dictionary=game.bots.stair_nodes[i];var start: int=game.bots._ground_ids.values()[0]
  print("FOAM_RULES93 stair ",i," ",link," connected=",game.bots.nav.are_points_connected(link.bottom,link.top)," from_floor=",game.bots.nav.get_id_path(start,link.bottom).size()," bottom_links=",game.bots.nav.get_point_connections(link.bottom).size()," top_links=",game.bots.nav.get_point_connections(link.top).size())
  check(game.bots.nav.are_points_connected(link.bottom,link.top) and game.bots.nav.get_id_path(start,link.bottom).size()>1 and game.bots.nav.get_id_path(link.top,game.bots.nav.get_closest_point(Vector3(0,H,0))).size()>1,"stair %d links the floor graph to the deck graph"%i)

# Ending the round while standing under a deck must give the camera back.
func camera_teardown():
 var me: Node3D=riders[0];me.cam_pitch=.2;me.set("_first_person_was",false)
 me.global_position=at(Vector3(-5,0,-12));game.prepare_rider(me,party.state.roster["1"])
 check(is_equal_approx(me.cam_pitch,game.UNDER_DECK_PITCH) and me.has_meta("foam_saved_pitch"),"under a deck the own orbit flattens")
 party.stop_round();await frames(2)
 check(is_equal_approx(me.cam_pitch,.2) and not me.has_meta("foam_saved_pitch"),"ending the round under a deck restores the camera pitch and clears its lease",me.cam_pitch)
