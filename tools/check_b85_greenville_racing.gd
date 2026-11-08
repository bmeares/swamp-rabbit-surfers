extends "res://../tools/check_b81_party_ui.gd"
const RACE=preload("res://party/greenville_racing.gd")
const ROUTES=preload("res://party/racing_routes.gd")
const WHEELS=preload("res://party/vehicle_rules.gd")
func playing():
 freeze();party.state.phase="playing";party.state.circuit_paused=false;party._prepare();freeze()
func step_actor(game: RefCounted,id: String,at: Vector3,dt:=.05):
 party._clock+=dt;party.state.elapsed+=dt
 party._riders()[id].global_position=at;game.tick(dt,party._riders())
func run():
 for node in root.get_children():node.process_mode=Node.PROCESS_MODE_DISABLED
 fixture=load("res://../tools/party_bots_fixture.gd");await setup(6)
 var events: Node=root.get_node("Events")
 var prior_holds: int=events.closure_holds.size()
 events.hold_closure("racing_fixture_festival",PackedVector2Array([Vector2(1800,1800),Vector2(1820,1800)]))
 var crew: Array=[]
 for actor in main.local_riders():crew.append({"type":"human","id":party._id(actor),"vehicle":"cart" if actor.name=="1" else "bike"})
 for course in ROUTES.COURSES:
  var xzs: Array=ROUTES.sampled(course)
  check(xzs.size()<=96 and xzs.size()>30 and ROUTES.description(course).length>850,"real closed route is long, finite and snapshot-bounded "+course)
  var maximum:=0.0;var reverse:=false
  for i in xzs.size():
   maximum=maxf(maximum,xzs[i].distance_to(xzs[(i+1)%xzs.size()]))
   var a: Vector2=xzs[i]-xzs[posmod(i-1,xzs.size())];var b: Vector2=xzs[(i+1)%xzs.size()]-xzs[i]
   if a.normalized().dot(b.normalized())<-.95:reverse=true
  check(maximum<=22.01 and not reverse,"continuous marked route has no mandatory retraced dead-end "+course)
  check(party.prepare_round("greenville_race",course,{"format":"practice","participants":crew}),"six actual riders prepare under loading hold "+course)
  var game: RefCounted=party._game_module();var initial: Dictionary=party.state.duplicate(true)
  var route_closed:=true
  for i in range(0,game.points.size(),8):route_closed=route_closed and events.is_road_closed(Vector2(game.points[i].x,game.points[i].z))
  check(route_closed and events.closure_holds.size()==prior_holds+2,"race closes the actual loop while keeping another closure "+course)
  game.tick(.2,party._riders());game.action("1","interact")
  check(party.state==initial and main.me().is_physics_processing()==false,"prepared route awards no early gates/actions "+course)
  check(game.points.size()==xzs.size() and game.camera_points().size()==xzs.size(),"actual event exists before camera warmup "+course)
  var cart: Node=main.me().get_node_or_null("PartyRaceCart")
  check(main.me().party_stats.get("race_vehicle","")=="cart" and main.me().mode=="longboard" and cart!=null and cart.cart!=null and cart.cart.name=="GreenvilleSoapbox" and cart._wheels.size()==4,"selected cart has real racing stats and its detailed four-wheel model "+course)
  check(party.commit_prepared_round() and party.state.countdown==3.0 and party.state.elapsed==0,"commit starts a fresh three-second countdown "+course)
  playing()
  var spawns: Array=[]
  for i in 6:spawns.append(game.spawn(str(crew[i].id),i))
  var distinct:=true
  for i in 6:
   for j in i:distinct=distinct and spawns[i].distance_to(spawns[j])>1.5
  check(distinct,"six grid positions do not overlap "+course)
  var row: Dictionary=party.state.roster["1"];var actor: Node3D=main.me()
  var gate: Vector3=game.points[1];var forward: Vector3=game.direction(1)
  row.last=[gate.x+forward.x,gate.y,gate.z+forward.z]
  step_actor(game,"1",gate-forward)
  check(row.ring==1,"reverse checkpoint crossing earns no gate "+course)
  row.last=[gate.x-forward.x,gate.y,gate.z-forward.z]
  step_actor(game,"1",gate+forward)
  check(row.ring==2 and row.race.gate_seq==1,"forward swept crossing awards exactly one gate "+course)
  var before: int=row.ring
  row.last=[actor.position.x,actor.position.y,actor.position.z]
  step_actor(game,"1",game.points[8])
  check(row.ring==before and row.race.recoveries==1,"teleport cannot skip gates and recovers to earned progress "+course)
  actor.position=row.race.expected;row.race.pending=false;party._clock+=3
  game.action("1","interact");var recovery_count: int=row.race.recoveries;game.action("1","interact")
  check(row.race.recoveries==recovery_count,"recovery has a bounded cooldown "+course)
  # Physical path crossings, including interpolated finish time, without changing gate order.
  row.race.pending=false
  for n in range(int(row.ring),game.points.size()*2+1):
   var index:=posmod(n,game.points.size());var at: Vector3=game.points[index];var dir: Vector3=game.direction(index)
   row.last=[at.x-dir.x*.3,at.y,at.z-dir.z*.3]
   step_actor(game,"1",at+dir*.3)
  check(row.finish>=0 and row.ring==game.points.size()*2+1 and party.state.remaining<=25,"two ordered laps finish and start a twenty-five-second grace period "+course)
  check(game.guidance_target("1").is_empty() and "FINISH" in game.status("1") and game.status("1").begins_with("1/6"),"finished riders receive place and finish feedback "+course)
  row.finish=-1;row.ring=1;row.race.pending=false;row.item="";row.race.pickup_ready={}
  for station in game.supplies:
   row.item="";game._pickups("1",game.points[station])
   check(row.item in ["tailwind","bubble","confetti"],"every supplies station is usable "+course+" "+str(station))
  row.item="tailwind";row.ready=0;var previous: int=party.state.racing.event_seq
  game.action("1","use");game.action("1","use")
  check(row.boost>=1.8 and row.item=="" and party.state.racing.event_seq==previous+1,"one item press consumes one pickup and emits one semantic event "+course)
  for i in 20:game._event("boost","1",actor.position)
  check(party.state.racing.events.size()==8,"feedback history remains bounded "+course)
  for feature: Dictionary in game.features:
   if feature.kind!="roof":continue
   var center: Vector3=game.points[feature.gate]
   var query:=PhysicsRayQueryParameters3D.create(center+Vector3.UP*5,center+Vector3.UP,1)
   await physics_frame
   var hit: Dictionary=main.get_world_3d().direct_space_state.intersect_ray(query)
   check(not hit.is_empty() and absf(hit.position.y-center.y-2.4)<.2,"optional high line has real supported roof collision "+course)
  if course=="unity":
   for other in party._riders().values():other.position=Vector3(200,0,200)
   actor.position=Vector3(-950,.2,-492);actor.rotation.y=0
   var target: Node3D=party._riders()["local2"];target.position=actor.position+Vector3.FORWARD*9
   var victim: Dictionary=party.state.roster["local2"];victim.slow=0;victim.shield=0
   var blocker:=StaticBody3D.new();var shape:=BoxShape3D.new();shape.size=Vector3(3,3,1)
   var collision:=CollisionShape3D.new();collision.shape=shape;blocker.add_child(collision);main.add_child(blocker);blocker.position=actor.position+Vector3.FORWARD*4+Vector3.UP
   await physics_frame;await physics_frame
   row.item="confetti";row.ready=0;game.action("1","use")
   check(victim.slow==0,"confetti cannot tag through actual world collision")
   blocker.free();await physics_frame;await physics_frame
   victim.shield=2;row.item="confetti";row.ready=0;game.action("1","use")
   check(victim.shield==0 and victim.slow==0,"guard absorbs one direct confetti hit")
   row.item="confetti";row.ready=0;game.action("1","use")
   check(victim.slow==.75,"clear direct hit applies a bounded slowdown")
  party.state.circuit_paused=true;var paused_state: Dictionary=party.state.duplicate(true)
  game.action("1","interact");game.tick(.2,party._riders())
  check(party.state==paused_state,"pause freezes gates, items, recovery and sounds "+course)
  party.stop_round();await frames(3)
  check(main.me().get_node_or_null("PartyRaceCart")==null,"round-scoped cart appearance restores after event "+course)
  check(events.closure_holds.size()==prior_holds+1 and events.closure_holds.has("racing_fixture_festival"),"teardown restores traffic while preserving unrelated festival hold "+course)
 var profiles: Array=[]
 for id in WHEELS.RACE_CHOICES:
  var profile: Dictionary=WHEELS.race_profile(id);profiles.append(Vector3(profile.speed,profile.turn,profile.hops))
  check(profile.speed>=15.0 and profile.speed<=17.5 and profile.hops>=1 and profile.hops<=3 and profile.hop_scale>=.9 and profile.hop_scale<=1.2,"distinct vehicle stays in competitive handling bounds "+id)
 check(profiles.size()==9 and profiles[0]!=profiles[1] and profiles[2]!=profiles[3],"nine choices use distinct real movement profiles")
 var standings: Dictionary={"a":{"finish":10.0},"b":{"finish":10.0},"c":{"finish":11.0}}
 check(RACE.series_awards(["a","b","c"],standings)=={"a":12,"b":12,"c":7},"photo ties share best place points without hidden ID wins")
 check(RACE.crossed(Vector3(0,0,1),Vector3(0,0,-1),Vector3.ZERO,Vector3.FORWARD,3)==.5 and RACE.crossed(Vector3(0,0,-1),Vector3(0,0,1),Vector3.ZERO,Vector3.FORWARD,3)<0,"checkpoint math accepts forward motion and rejects reverse")
 events.release_closure("racing_fixture_festival")
 await clear()
 print("RACING85_RESULT ",checks," checks ",failures," failures")
 quit(1 if failures else 0)
