extends "res://../tools/soccer_check_base.gd"
# Real capsules and ball share the displayed pitch, including both goal mouths.
var records: Array=[]
var negative:=false
func check(value: bool,label: String):
 checks+=1;failures+=int(not value);print("SOCCER_SURFACE88 ","PASS " if value else "FAIL ",label)
func step(count:=1):
 for i in count:
  await physics_frame
  for actor in party._riders().values():actor._physics_process_body(1.0/60)
func ray(point: Vector2) -> Dictionary:
 var query:=PhysicsRayQueryParameters3D.create(Vector3(point.x,4,point.y),Vector3(point.x,-1,point.y),1)
 var excluded: Array[RID]=[]
 for actor in party._riders().values():excluded.append(actor.get_rid())
 excluded.append(party._game_module().soccer_body().get_rid());query.exclude=excluded
 return main.get_world_3d().direct_space_state.intersect_ray(query)
func sole(sk: Skeleton3D) -> float:
 var lowest:=INF
 for mi: MeshInstance3D in main.me().visual.find_children("*","MeshInstance3D",true,false):
  if mi.skin==null or not mi.is_visible_in_tree() or mi.get_node_or_null(mi.skeleton)!=sk:continue
  var transforms: Array=[];var support: Array=[]
  for bind in mi.skin.get_bind_count():
   var bone:=sk.find_bone(mi.skin.get_bind_name(bind))
   if bone<0:bone=mi.skin.get_bind_bone(bind)
   transforms.append(sk.get_bone_global_pose(bone)*mi.skin.get_bind_pose(bind));support.append(sk.get_bone_name(bone) in ["foot.L","toe.L"])
  for surface in mi.mesh.get_surface_count():
   var arrays:=mi.mesh.surface_get_arrays(surface)
   var vertices: PackedVector3Array=arrays[Mesh.ARRAY_VERTEX];var bones: PackedInt32Array=arrays[Mesh.ARRAY_BONES];var weights: PackedFloat32Array=arrays[Mesh.ARRAY_WEIGHTS]
   if vertices.is_empty() or bones.is_empty():continue
   var stride:=bones.size()/vertices.size()
   for vertex in vertices.size():
    var at:=Vector3.ZERO;var amount:=0.0
    for influence in stride:
     var index:=vertex*stride+influence;var weight:=weights[index];var bone:=bones[index]
     at+=(transforms[bone]*vertices[vertex])*weight
     if support[bone]:amount+=weight
    if amount>.75:lowest=minf(lowest,(sk.global_transform*at).y)
 return lowest
func run():
 negative="--negative=no-turf-collider" in OS.get_cmdline_user_args()
 for node in root.get_children():node.process_mode=Node.PROCESS_MODE_DISABLED
 fixture=load("res://../tools/party_bots_fixture.gd");await build(6)
 var game: RefCounted=party._game_module();var ground: StaticBody3D=party._world.get_node_or_null("SoccerPitchGround")
 if negative and ground:ground.get_child(0).disabled=true
 var ball: RigidBody3D=game.soccer_body()
 for actor in party._riders().values():actor.party_locked=false;actor.parked=false
 await step(75)
 var point: Vector2=game.center()+Vector2(-2,0)
 var hit:=ray(point)
 check(not hit.is_empty() and hit.collider==ground and absf(hit.position.y-game.floor_at(point).y)<.001,"physical ray and declared Soccer floor equal the visible turf")
 check(party._riders().values().all(func(actor):return actor.grounded() and absf(actor.position.y-game.floor_at(Vector2(actor.position.x,actor.position.z)).y)<.003),"all six real capsules stand on the pitch instead of below its paint")
 check(absf(ball.position.y-game.floor_at(game.center()).y-game.BALL_RADIUS)<.025,"the real rigid ball rests on the same displayed floor")
 if negative:
  print("SOCCER_SURFACE88_NEGATIVE failures=",failures);await clear();quit(int(failures>0));return
 var actor: Node3D=main.me();var row: Dictionary=party.state.roster["1"]
 actor.position=game.floor_at(point)+Vector3.UP*.03
 for gender in ["male","female"]:
  actor.appearance=actor.normalize({"build":gender});actor._build_visual();game.prepare_rider(actor,row);await step(15)
  row.kick_at=-99;game.prepare_rider(actor,row);actor.rider_anim.play("idle",0);actor.rider_anim.seek(0,true);await frames(2)
  var idle:=sole(actor.rider_skel)
  row.kick_at=10;party.state.elapsed=10+game.KICK.CONTACT;game.prepare_rider(actor,row);await step(3);await frames(2)
  var support:=sole(actor.rider_skel)
  records.append({"build":gender,"idle_sole":idle,"kick_sole":support,"floor":game.floor_at(point).y})
  check(idle>game.floor_at(point).y-.015 and support>game.floor_at(point).y-.015,"actual skinned standing and planted kicking shoes stay above turf within15mm: "+gender)
  check(not actor.get_node("BodyMotion").enabled,"contact modifier yields to the explicit kick clip: "+gender)
  row.kick_at=-99;game.prepare_rider(actor,row)
 for side in [-1,1]:
  var start: Vector2=game.center()+Vector2(side*(game.HALF_LENGTH-1),0)
  actor.position=game.floor_at(start)+Vector3.UP*.03;actor.rotation.y=-side*PI/2;actor.speed=0;actor.velocity=Vector3.ZERO
  # Shared-view arena controls are screen-relative (forward = -z) since b88/b90: walk with left/right.
  var out: String="move_left" if side<0 else "move_right";var back: String="move_right" if side<0 else "move_left"
  Input.action_press(out);await step(36);Input.action_release(out)
  check(side*(actor.position.x-game.center().x)>game.HALF_LENGTH+1 and actor.grounded(),"real capsule crosses goal mouth without a lip or snag: "+str(side))
  actor.rotation.y+=PI;Input.action_press(back);await step(50);Input.action_release(back)
  check(side*(actor.position.x-game.center().x)<game.HALF_LENGTH-1 and actor.grounded(),"real capsule returns from goal without a lip or snag: "+str(side))
  var pocket: Vector2=game.center()+Vector2(side*(game.HALF_LENGTH+game.GOAL_DEPTH*.5),0)
  var goal_hit:=ray(pocket)
  check(not goal_hit.is_empty() and goal_hit.collider==ground and absf(goal_hit.position.y-game.floor_at(pocket).y)<.001,"goal pocket uses the same physical turf: "+str(side))
 var ground_ref: WeakRef=weakref(ground);party.stop_round();await frames(3)
 check(not is_instance_valid(ground_ref.get_ref()),"leaving Soccer removes the temporary turf collider from Story")
 FileAccess.open("res://../build/b88/movement/soccer-surface.json",FileAccess.WRITE).store_string(JSON.stringify({"checks":checks,"failures":failures,"soles":records},"  "))
 main.free();await process_frame
 print("SOCCER_SURFACE88_RESULT checks=",checks," failures=",failures);quit(int(failures>0))
