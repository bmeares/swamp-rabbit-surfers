extends "res://../tools/check_b81_party_ui.gd"
# Real two-venue playground, physical pads, scoring, routing and camera contracts.
func check(value: bool,label: String,detail: Variant=""):
 checks+=1;print("BOUNCE87 ","PASS " if value else "FAIL ",label," "+str(detail) if not value else "")
 if not value:failures+=1
func physical_cpu_round():
 main.coop.members.clear()
 for rider in main.players.get_children():
  if rider.name!="1":rider.free()
 var crew: Array=[{"type":"human","id":"1"}]
 for n in 5:crew.append({"type":"bot","difficulty":"normal"})
 check(party.start_round("platform_climb","unity",{"format":"practice","participants":crew}),"physical five-CPU Unity round starts")
 party.set_physics_process(false);party.state.phase="playing";party._prepare()
 var game: RefCounted=party._game_module()
 main.me().position=game.pads[0].at+Vector3.UP*7
 for bot in party._bots.actors.values():bot.set_physics_process(true)
 party._bots.set_physics_process(false)
 party.set_physics_process(true)
 var visited: Dictionary={};var sequences: Dictionary={};var launches:=0;var tags:=0
 var old_scale:=Engine.time_scale;Engine.time_scale=4.0
 for n in 675:
  await physics_frame
  for id: String in party._bots.actors:
   var bot: Node3D=party._bots.actors[id];var row: Dictionary=party.state.roster[id]
   var seq: int=row.get("bounce_seq",0)
   if seq>int(sequences.get(id,0)):
    launches+=seq-int(sequences.get(id,0));visited[game._nearest_pad(bot.global_position)]=true;sequences[id]=seq
   tags=maxi(tags,int(row.points))
 Engine.time_scale=old_scale;freeze()
 var all_finite:=true
 for bot in party._bots.actors.values():all_finite=all_finite and bot.position.is_finite()
 check(all_finite and launches>=15 and visited.size()>=4,"ordinary CPU physics repeatedly lands across multiple real islands",{"launches":launches,"pads":visited.keys()})
 check(visited.keys().any(func(i):return i>=7),"ordinary CPU physics reaches outer Unity islands",visited.keys())
 check(tags>0 and party.state.get("toybox",{}).get("props",{}).is_empty(),"CPUs encounter rivals/score balloons without any loose bouncing objects",tags)
 party.stop_round();await frames(3)
func run():
 for node in root.get_children():node.process_mode=Node.PROCESS_MODE_DISABLED
 fixture=load("res://../tools/party_bots_fixture.gd");await setup(6)
 root.size=Vector2i(1280,800)
 var crew: Array=[]
 for rider in main.local_riders():crew.append({"type":"human","id":party._id(rider)})
 var arena: Script=load("res://party/bounce_arena.gd")
 for course in ["unity","downtown"]:
  check(party.prepare_round("platform_climb",course,{"format":"practice","arena_camera":"shared","participants":crew}),course+" actual round prepares")
  var game: RefCounted=party._game_module();var expected:=13 if course=="unity" else 7
  check(game.pads.size()==expected,course+" has correct authored trampoline count")
  check(is_equal_approx(game.orbit()*2,114.0 if course=="unity" else 55.6),course+" has coherent full play extent")
  check(game.targets.size()==(5 if course=="unity" else 2),course+" keeps deliberate score balloons")
  check(party.state.get("toybox",{}).get("props",{}).is_empty() and party.toybox().get_children().filter(func(n):return n is RigidBody3D).is_empty(),course+" spawns no loose balls, crates or bouncing props")
  var finite:=true;var reachable:=true
  for i in game.pads.size():
   var pad: Dictionary=game.pads[i]
   finite=finite and pad.at.is_finite() and float(pad.radius)>=6.8 and float(pad.radius)<=16
   reachable=reachable and not game._pad_neighbors[i].is_empty()
   for other: int in game._pad_neighbors[i]:
    var next: Dictionary=game.pads[other]
    var rise: float=maxf(0,next.at.y-pad.at.y)
    var flight: float=(16.5+sqrt(16.5*16.5-2*9.8*rise))/9.8
    var delta: Vector3=next.at-pad.at
    # Conservative CPU pace, landing in the destination's broad membrane.
    reachable=reachable and Vector2(delta.x,delta.z).length()-float(next.radius)*.5<=10.5*.82*flight
  var visited: Dictionary={0:true};var queue: Array[int]=[0]
  while not queue.is_empty():
   var i: int=queue.pop_front()
   for other: int in game._pad_neighbors[i]:
    if not visited.has(other):visited[other]=true;queue.append(other)
  check(finite and reachable and visited.size()==expected,course+" finite pads form a connected reachable hop network")
  var held: Dictionary=party.state.duplicate(true);game.tick(.2,party._riders());game.action("1","use")
  check(party.state==held and party.projectiles.is_empty(),course+" preparation forbids bounce/scoring/shots")
  check(party.commit_prepared_round(),course+" commits the prepared arena")
  freeze();party.state.phase="playing";party._clock=20;party.state.elapsed=10;party._prepare();freeze()
  var rider: Node3D=main.me();var row: Dictionary=party.state.roster["1"]
  var bounces:=true;var collisions:=true
  await physics_frame;await physics_frame
  for i in game.pads.size():
   var pad: Dictionary=game.pads[i]
   rider.position=pad.at+Vector3.UP*.2;rider.velocity=Vector3.DOWN;rider.air_hops_used=3
   var seq: int=row.get("bounce_seq",0);party._clock+=.5;game.tick(.016,party._riders())
   bounces=bounces and int(row.get("bounce_seq",0))==seq+1 and rider.velocity.y>=16.5 and rider.air_hops_used==0
   rider.velocity=Vector3.DOWN;party._clock+=.5;game.tick(.016,party._riders())
   bounces=bounces and int(row.get("bounce_seq",0))==seq+2
   var exclude: Array[RID]=[]
   for actor in party._riders().values():exclude.append(actor.get_rid())
   var query:=PhysicsRayQueryParameters3D.create(pad.at+Vector3.UP*2,pad.at-Vector3.UP,1,exclude)
   var hit: Dictionary=main.get_world_3d().direct_space_state.intersect_ray(query)
   collisions=collisions and not hit.is_empty() and absf(hit.position.y-pad.at.y)<.05
  check(bounces,course+" every island repeatedly launches real riders and refreshes three air hops")
  check(collisions,course+" every landing has real membrane collision at authored height")
  var target: Vector3=game._target_at(2 if course=="unity" else 0)
  var before: int=row.points
  party.projectiles=[{"owner":"1","at":target-Vector3.RIGHT*3,"vel":Vector3.RIGHT*27,"life":2.0,"weapon":"foam","airborne":true}]
  game._targets_tick(.2)
  check(row.points==before+2 and party.projectiles.is_empty(),course+" a real swept dart tags a score balloon for two airborne points")
  if course=="unity":
   var radii: Array=[]
   for i in game.targets.size():
    var at: Vector3=game._target_at(i);radii.append(Vector2(at.x-game.center().x,at.z-game.center().y).length())
   check(radii.any(func(r):return r>40) and radii.any(func(r):return r>24 and r<32),"Unity balloons encourage inner and outer island encounters")
  party.state.circuit_paused=true;rider.position=game.pads[0].at+Vector3.UP*.2;rider.velocity=Vector3.DOWN
  var paused_state: Dictionary=party.state.duplicate(true);game.tick(.2,party._riders());game.action("1","use")
  check(party.state==paused_state and rider.velocity.y<0,course+" pause freezes pad launches, scores and shots")
  party.state.circuit_paused=false
  # Deterministic landing-to-landing itinerary verifies CPU route selection;
  # actual rider flight reach was checked above against conservative speed.
  var route: Dictionary={};var neighbors_ok:=true
  rider.position=game.pads[0].at+Vector3.UP*.2;rider.velocity=Vector3.ZERO
  var rival: Node3D=main.players.get_node("local2");rival.position=game.pads[0].at+Vector3.UP*.2
  var current:=0
  for n in 16:
   var goal: Vector3=game._bot_pad_goal("route_probe",rider,rival)
   var next: int=game._bot_routes.route_probe.goal
   neighbors_ok=neighbors_ok and next in game._pad_neighbors[current]
   route[next]=true;rider.position=game.pads[next].at+Vector3.UP*.2;rider.velocity=Vector3.ZERO;current=next;party._clock+=3.5
  check(neighbors_ok and route.size()>=4 and (route.keys().any(func(i):return i>=7) if course=="unity" else true),course+" CPU itineraries visit multiple reachable islands and return toward rivals")
  for actor in main.local_riders():actor.position=game.pads[0].at+Vector3(actor.coop_index*.3,1,0)
  var camera: Node=party._arena_camera;camera.sync();camera.frame()
  var points: Array=camera.frame_points();var minimum:=Vector3.INF;var maximum:=-Vector3.INF
  for at: Vector3 in points:minimum=minimum.min(at);maximum=maximum.max(at)
  check(camera.enabled() and (maximum-minimum).length()<8,course+" shared camera frames nearby humans instead of entire arena")
  if course=="unity":
   main.players.get_node("1").position=game.pads[7].at+Vector3.UP*10
   main.players.get_node("local2").position=game.pads[10].at+Vector3.UP*10
   camera._retry_at=0;camera.sync();camera.frame()
   check(not camera.enabled() and camera.fallback_reason!="","far-separated humans get close follow/split views rather than tiny silhouettes")
  check(party.state.get("toybox",{}).get("props",{}).is_empty(),course+" gameplay never introduces removed loose props")
  party.stop_round();await frames(3)
 await physical_cpu_round()
 await clear()
 var audio: Node=root.get_node("Audio")
 for voice in audio._pool2d+audio._pool3d:voice.stop();voice.stream=null
 for voice in audio.music.sp:voice.stop();voice.stream=null
 await create_timer(.15).timeout
 print("BOUNCE87_RESULT checks=",checks," failures=",failures);quit(1 if failures else 0)
