extends SceneTree
# Real streamed Unity lawn and real Fluor Field support; no fixture floor.
var failures:=0
var main: Node
var party: Node
func _initialize(): call_deferred("run")
func check(value: bool,label: String):
 print("SPORTS_WORLD80 ","PASS " if value else "FAIL ",label)
 if not value: failures+=1
func frames(n:=3):
 for i in n: await physics_frame
func warm(at: Vector2):
 var world: Node=main.get_node("World"); main.me().position=main.ground(at)+Vector3.UP*2
 var camera: Camera3D=main.get_viewport().get_camera_3d()
 if camera: camera.global_position=main.ground(at)+Vector3(0,10,8)
 var began:=Time.get_ticks_msec()
 while Time.get_ticks_msec()-began<6000:
  world.terrain.stream(at); world.stream([at],1); await frames(2)
  if world.ring_progress(at,100,true)>=.999 and Time.get_ticks_msec()-began>1200: break
func run():
 load("res://world/env.gd").save_quality("Basic")
 main=load("res://main.tscn").instantiate(); root.add_child(main); current_scene=main; await process_frame; main._offline(); await process_frame
 if main.menus.title_ui: main.menus.hide_title()
 main.set_physics_process(false); main.me().set_physics_process(false)
 var world: Node=main.get_node("World")
 var soccer=load("res://party/team_games.gd"); var center: Vector2=soccer.CENTER; var hl: int=int(soccer.HALF_LENGTH); var hw: int=int(soccer.HALF_WIDTH)
 await warm(center)
 var points: Array=[]
 for x in range(-hl,hl+1,4):
  for z in range(-hw,hw+1,4): points.append(main.ground(center+Vector2(x,z)))
 world.update_colliders(points); await frames(5)
 var capsule:=CapsuleShape3D.new(); capsule.radius=.45; capsule.height=1.8
 var low:=INF; var high:=-INF; var obstructions: Array=[]; var tall_obstructions: Array=[]; var unsupported: Array=[]
 for at: Vector3 in points:
  low=minf(low,at.y); high=maxf(high,at.y)
  var query:=PhysicsShapeQueryParameters3D.new(); query.shape=capsule; query.transform=Transform3D(Basis.IDENTITY,at+Vector3.UP*1.02); query.exclude=[main.me().get_rid()]
  var hits: Array=main.get_world_3d().direct_space_state.intersect_shape(query,4)
  if not hits.is_empty():
   var shapes: Array=[]
   for hit in hits:
    var body: CollisionObject3D=hit.collider; var owner: int=body.shape_find_owner(hit.shape); var shape_owner: Node=body.shape_owner_get_owner(owner)
    shapes.append({"body":str(body.get_path()),"shape":str(shape_owner.get("shape")),"dimensions":shape_owner.shape.size if shape_owner.shape is BoxShape3D else Vector3.ZERO,"position":shape_owner.global_position})
   obstructions.append({"at":at,"hits":shapes})
   query.transform.origin.y+=.30
   if not main.get_world_3d().direct_space_state.intersect_shape(query,4).is_empty(): tall_obstructions.append(at)
  var ray:=PhysicsRayQueryParameters3D.create(at+Vector3.UP*.6,at-Vector3.UP*1.8,1,[main.me().get_rid()])
  if main.get_world_3d().direct_space_state.intersect_ray(ray).is_empty(): unsupported.append(at)
 print("SPORTS_WORLD80_LAWN center=",center," range=",high-low," obstruction=",obstructions," unsupported=",unsupported)
 check(tall_obstructions.is_empty() and unsupported.is_empty() and high-low<1.4,"entire Unity lawn has real support, fair grade, and no body-height obstacles")
 var parks: Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://data/places.json")); var ring:=PackedVector2Array()
 for park in parks.parks:
  if park.name=="Unity Park":
   for raw in park.rings[0]: ring.append(Vector2(raw[0],raw[1]))
 check([center+Vector2(-hl,-hw),center+Vector2(hl,-hw),center+Vector2(-hl,hw),center+Vector2(hl,hw)].all(func(at): return Geometry2D.is_point_in_polygon(at,ring)),"all four Soccer corners lie inside actual Unity Park polygon")
 # Drive the real human CharacterBody through native park collision. No jumps,
 # automatic rescues, module tick, or position corrections can conceal a wall.
 for descendant in main.find_children("*","Node",true,false):
  descendant.set_process(false); descendant.set_physics_process(false)
 var walker: CharacterBody3D=main.me(); walker.mode="walk"
 for z in [-hw+3,-8,0,8,hw-3]:
  await walk_lane(walker,center+Vector2(-hl+3,z),center+Vector2(hl-3,z))
 for x in [-hl+4,-14,0,14,hl-4]:
  await walk_lane(walker,center+Vector2(x,-hw+3),center+Vector2(x,hw-3))
 party=main.competitive_party(); party.set_physics_process(false)
 var crew: Array=[{"type":"human","id":"1"}]
 for i in 5: crew.append({"type":"bot","difficulty":"normal"})
 check(party.start_round("soccer","unity",{"participants":crew,"practice":true,"duration":120}),"real-world six-seat Soccer starts")
 for actor in party._riders().values(): actor.set_physics_process(false)
 var game: RefCounted=party._game_module(); var excludes: Array[RID]=[]
 for actor in party._riders().values(): excludes.append(actor.get_rid())
 for id in party.state.roster:
  var at: Vector3=game.spawn(id,0); world.update_colliders([at]); await frames(2)
  var query:=PhysicsShapeQueryParameters3D.new(); query.shape=capsule; query.transform=Transform3D(Basis.IDENTITY,at+Vector3.UP*.9); query.exclude=excludes
  var ray:=PhysicsRayQueryParameters3D.create(at+Vector3.UP*.3,at-Vector3.UP*2,1,excludes)
  check(main.get_world_3d().direct_space_state.intersect_shape(query,4).is_empty() and not main.get_world_3d().direct_space_state.intersect_ray(ray).is_empty(),"real Soccer spawn supported and clear: "+id)
 check(party._world.find_children("*","StaticBody3D",true,false).size()==6,"Soccer adds only goalposts, never floating collision floor")
 for rider in party._riders().values(): rider.position.y+=15
 party.state.phase="playing"; party.toybox().tick(0)
 # Standard kick-strength impulses are repeated without teleporting the ball.
 # These paths cross the detected low relief and both open goal mouths.
 for z in [-hw+3,0,hw-3]: await ball_lane(game,center+Vector2(-hl+3,z),center+Vector2(hl-3,z))
 for x in [-hl+4,0,hl-4]: await ball_lane(game,center+Vector2(x,-hw+3),center+Vector2(x,hw-3))
 party.stop_round(); await frames(3)
 var field: Transform3D=main.lmx.fluor_field; var at: Vector3=field*Vector3(0,0,28)
 await warm(Vector2(at.x,at.z))
 check(party.start_round("baseball","unity",{"participants":crew,"practice":true,"duration":120}),"real Fluor Field Longball starts")
 for actor in party._riders().values(): actor.set_physics_process(false)
 game=party._game_module().baseball(); excludes.clear()
 for actor in party._riders().values(): excludes.append(actor.get_rid())
 var floor_low:=INF; var floor_high:=-INF
 for id in party.state.roster:
  var seat: int=party.state.roster[id].batting_seat; var home: Vector3=game.spawn(id,seat); var start: Vector3=game.pitch_start(seat)
  world.update_colliders([home,start]); await frames(2)
  var ray:=PhysicsRayQueryParameters3D.create(home+Vector3.UP,home-Vector3.UP*2,1,excludes)
  var hit: Dictionary=main.get_world_3d().direct_space_state.intersect_ray(ray)
  var query:=PhysicsShapeQueryParameters3D.new(); query.shape=capsule; query.transform=Transform3D(Basis.IDENTITY,home+Vector3.UP*.9); query.exclude=excludes
  check(not hit.is_empty() and main.get_world_3d().direct_space_state.intersect_shape(query,4).is_empty(),"real Longball station has field support and rig clearance: "+id)
  if not hit.is_empty(): floor_low=minf(floor_low,float(hit.position.y)); floor_high=maxf(floor_high,float(hit.position.y))
 check(floor_high-floor_low<.15 and party._world.find_children("*","StaticBody3D",true,false).is_empty(),"Longball stands on level native Fluor turf without helper platform")
 for depth: float in game.ZONES:
  var point: Vector3=game.ground(Vector3(0,0,game.PLATE_Z-depth)); world.update_colliders([point]); await frames(2)
  var ray:=PhysicsRayQueryParameters3D.create(point+Vector3.UP*.8,point-Vector3.UP*2,1,excludes)
  check(not main.get_world_3d().direct_space_state.intersect_ray(ray).is_empty(),"distance scoring stripe lies on actual Fluor turf: "+str(depth))
 party.stop_round(); main.queue_free(); await process_frame
 print("SPORTS_WORLD80_RESULT failures=",failures); quit(failures)

func walk_lane(actor: CharacterBody3D,start: Vector2,finish: Vector2):
 actor.position=main.ground(start)+Vector3.UP*.04; actor.velocity=Vector3.ZERO; actor._floor_grace=0
 var reached:=false; var minimum:=INF; var max_air:=0.0
 for step in 850:
  var offset:=finish-Vector2(actor.position.x,actor.position.z); minimum=minf(minimum,offset.length())
  if offset.length()<.8: reached=true; break
  var horizontal:=offset.normalized()*6.6; var was_grounded:=actor.is_on_floor()
  actor.velocity.x=horizontal.x; actor.velocity.z=horizontal.y; actor.velocity.y-=9.8/60
  actor._move_with_curb_step(1.0/60,was_grounded)
  max_air=maxf(max_air,actor.position.y-main.ground(Vector2(actor.position.x,actor.position.z)).y)
  await physics_frame
 print("SPORTS_WORLD80_WALK start=",start," finish=",finish," end=",actor.position," nearest=",minimum," max_air=",max_air)
 check(reached and actor.position.is_finite() and max_air<.8,"human walks native lawn without jumping or rescue: "+str(start)+" -> "+str(finish))

func ball_lane(game: RefCounted,start: Vector2,finish: Vector2):
 var body: RigidBody3D=game.soccer_body(); party.toybox().reset_prop(game.BALL_ID,main.ground(start)+Vector3.UP*(game.BALL_RADIUS+.1))
 var reached:=false; var minimum:=INF; var stalled:=0
 for step in 700:
  var offset:=finish-Vector2(body.position.x,body.position.z); minimum=minf(minimum,offset.length())
  if offset.length()<2: reached=true; break
  if step%48==0:
   var direction:=offset.normalized(); var speed:=Vector3(direction.x*21,2.5,direction.y*21)
   body.apply_central_impulse((speed-body.linear_velocity)*body.mass)
  if body.linear_velocity.length()<1: stalled+=1
  await physics_frame
 print("SPORTS_WORLD80_BALL start=",start," finish=",finish," end=",body.position," nearest=",minimum," stalled_frames=",stalled)
 check(reached and body.position.is_finite(),"physical large ball traverses native lawn with standard kicks: "+str(start)+" -> "+str(finish))
