extends "res://../tools/check_b81_party_ui.gd"
const RACE=preload("res://party/greenville_racing.gd")
const ROUTES=preload("res://party/racing_routes.gd")
const WHEELS=preload("res://party/vehicle_rules.gd")
func playing():
 freeze();party.state.phase="playing";party.state.circuit_paused=false;party._prepare();freeze()
func step_actor(game: RefCounted,id: String,at: Vector3,dt:=.05):
 party._clock+=dt;party.state.elapsed+=dt
 party._riders()[id].global_position=at;game.tick(dt,party._riders())
func pop_flight(game: RefCounted):
 for i in 60:
  party._clock+=.025;party.state.elapsed+=.025;game._shot_tick(.025,party._riders())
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
  # b93 shortened the West End (falls) lap to ~680 m and runs it for 4 laps (3-4 lap races of ~2-2.5 min,
  # greenville_racing.GRACE); the race distance, not the lap, is what stays long.
  var described: Dictionary=ROUTES.description(course)
  check(xzs.size()<=96 and xzs.size()>20 and described.length>600 and described.length*int(described.laps)>2500,"real closed route is long, finite and snapshot-bounded "+course)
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
  check(RACE.crossed(game.points[1]+game.direction(1),game.points[1]-game.direction(1),game.points[1],game.direction(1),6)<0,"reverse checkpoint crossing earns no gate "+course)
  # The b85 gate-crossing model (ring / gate_seq, teleport-to-gate recovery, two laps, 25 s grace) was replaced by
  # continuous distance tracking (b87) and 3-4 lap races with a 45 s grace (b93). Laps, finish, grace, teleports,
  # manual Return and its cooldown: check_b87_racing_progress; late samples, pace and corridor: check_b93_cup_rules.
  row.race.pending=false;row.item="";row.race.pickup_ready={}
  # b93: each supply row is three crates across the road (racing_items.NAMES: Bubble, Trail Popper, Jetpack).
  for index in game.supplies.size():
   row.item="";row.race.pickup_ready={};game._pickups("1",game.supply_position(index))
   check(row.item in RACE.ITEMS.keys(),"every supplies station is usable "+course+" "+str(index))
  row.item="bubble";row.ready=0;row.shield=0;var previous: int=party.state.racing.event_seq
  game.action("1","use");game.action("1","use")
  check(row.shield>=3.0 and float(row.race.bubble_until)>float(party.state.elapsed) and row.item=="" and party.state.racing.event_seq==previous+1,"one item press consumes one pickup and emits one semantic event "+course)
  row.shield=0
  for i in 20:game._event("boost","1",actor.position)
  check(party.state.racing.events.size()==8,"feedback history remains bounded "+course)
  # The b85 roof "features" became b93 rooftop runs; their real collision is check_b93_cup_lines.
  # Trail Popper (b89+): a travelling shot after a windup, stopped by world collision on the racing layer.
  for other in party._riders().values():other.position=Vector3(4000,0,4000)
  var station: float=float(game.length)*.5;var ahead: Vector3=game.forward_at(station)
  actor.global_position=game.at_distance(station);actor.global_basis=Basis.looking_at(ahead)
  var target: Node3D=party._riders()["local2"];target.global_position=game.at_distance(station+9.0)
  var victim: Dictionary=party.state.roster["local2"];victim.slow=0;victim.shield=0;victim.race.recovery_until=0.0
  var blocker:=StaticBody3D.new();blocker.collision_layer=16384;var shape:=BoxShape3D.new();shape.size=Vector3(6,3,1)
  var collision:=CollisionShape3D.new();collision.shape=shape;blocker.add_child(collision);main.add_child(blocker)
  blocker.global_transform=Transform3D(Basis.looking_at(ahead),actor.global_position+ahead*4.5+Vector3.UP)
  await physics_frame;await physics_frame
  row.item="confetti";row.ready=0;game.action("1","use");pop_flight(game)
  check(victim.slow==0 and party.state.racing.shots.is_empty(),"Trail Popper cannot tag through actual world collision "+course)
  blocker.free();await physics_frame;await physics_frame
  victim.shield=2;row.item="confetti";row.ready=0;game.action("1","use");pop_flight(game)
  check(victim.shield==0 and victim.slow==0 and int(victim.race.get("blocks",0))==1,"guard absorbs one direct Popper hit "+course)
  row.item="confetti";row.ready=0;game.action("1","use");pop_flight(game)
  check(victim.slow==.85 and float(victim.race.recovery_until)>float(party.state.elapsed),"clear direct hit applies a bounded slowdown and a brief re-tag grace "+course)
  party.state.circuit_paused=true;var paused_state: Dictionary=party.state.duplicate(true)
  game.action("1","interact");game.tick(.2,party._riders())
  check(party.state==paused_state,"pause freezes gates, items, recovery and sounds "+course)
  party.stop_round();await frames(3)
  check(main.me().get_node_or_null("PartyRaceCart")==null,"round-scoped cart appearance restores after event "+course)
  check(events.closure_holds.size()==prior_holds+1 and events.closure_holds.has("racing_fixture_festival"),"teardown restores traffic while preserving unrelated festival hold "+course)
 var profiles: Array=[]
 for id in WHEELS.RACE_CHOICES:
  var profile: Dictionary=WHEELS.race_profile(id);profiles.append(Vector3(profile.speed,profile.turn,profile.hops))
  # 2.59.0 (b91) raised every Cup cruise speed by 25% (docs/CHECKPOINT-b91-cup.md: 19.25-21.625 m/s); b93 gave the
  # e-bike its 22 m/s street-line motor. Relative strengths stay inside one narrow competitive band.
  check(profile.speed>=19.0 and profile.speed<=22.0 and profile.hops>=1 and profile.hops<=3 and profile.hop_scale>=.9 and profile.hop_scale<=1.2,"distinct vehicle stays in competitive handling bounds "+id)
 check(profiles.size()==9 and profiles[0]!=profiles[1] and profiles[2]!=profiles[3],"nine choices use distinct real movement profiles")
 var standings: Dictionary={"a":{"finish":10.0},"b":{"finish":10.0},"c":{"finish":11.0}}
 check(RACE.series_awards(["a","b","c"],standings)=={"a":12,"b":12,"c":7},"photo ties share best place points without hidden ID wins")
 check(RACE.crossed(Vector3(0,0,1),Vector3(0,0,-1),Vector3.ZERO,Vector3.FORWARD,3)==.5 and RACE.crossed(Vector3(0,0,-1),Vector3(0,0,1),Vector3.ZERO,Vector3.FORWARD,3)<0,"checkpoint math accepts forward motion and rejects reverse")
 events.release_closure("racing_fixture_festival")
 await clear()
 print("RACING85_RESULT ",checks," checks ",failures," failures")
 quit(1 if failures else 0)
