extends "res://../tools/check_b81_party_ui.gd"
# b93 Cup driving visuals: each circuit's rooftop line (real ride physics on the
# real round road), power orbs and the sprint flame, and the ghosted victory lap
# with its finish camera. Scripted staging; software-rendered evidence only.
#   python3 tools/render_b93_cup_ui.py tools/render_b93_cup_driving.gd build/b93/cup-driving/visual --display=:197
#   tools/run_check.sh render_b93_cup_driving   (headless: validation only)
var out:=""
var validation_only:=false
var live:=false
var review: Camera3D
var aim:=Callable()
func check(ok: bool,label: String,detail: Variant=""):
 checks+=1;failures+=int(not ok);print("CUP93_VISUAL ","PASS " if ok else "FAIL ",label," "+str(detail) if not ok else "")
func _physics_process(dt: float) -> bool:
 if live and is_instance_valid(main):
  for rider: Node3D in main.local_riders():rider._physics_process_body(dt)
 return false
func _process(_dt: float) -> bool:
 if aim.is_valid():aim.call()
 if is_instance_valid(review):review.make_current()
 return false
func ticks(count: int):
 for i in count:await physics_frame
func stage(actor: Node3D,game: RefCounted,distance: float,lane:=0.0,lift:=0.0,speed:=16.0):
 var row: Dictionary=party.state.roster[party._id(actor)];var forward: Vector3=game.forward_at(distance)
 game._sync_progress(row,distance);row.last=[];row.race.motion_credit=7.56;row.race.corner_credit=1;row.race.tracked=true
 var at: Vector3=game.at_distance(distance)+Vector3.UP.cross(forward)*lane
 var y: float=game.surface_y(Vector2(at.x,at.z))
 actor.position=Vector3(at.x,(y if is_finite(y) else at.y)+.1+lift,at.z)
 actor.rotation=Vector3(0,atan2(-forward.x,-forward.z),0);actor.velocity=forward*speed;actor.speed=speed;actor._cam_fresh=true;actor.reset_physics_interpolation()
 if actor.race_kart!=null:actor.race_kart.planar=Vector2(forward.x,forward.z)*speed;actor.race_kart.expect=Vector2.INF;actor.race_kart.locked_before=false
func capture(label: String):
 await ticks(2);await process_frame
 if not validation_only:
  await RenderingServer.frame_post_draw
  check(root.get_texture().get_image().save_png(out+"/"+label+".png")==OK,"save "+label)
func watch(target: Node3D,offset: Vector3,look_up:=1.0):
 aim=func():
  if not is_instance_valid(target) or not is_instance_valid(review):return
  var forward: Vector3=-target.global_basis.z;forward.y=0;forward=forward.normalized();var side:=forward.cross(Vector3.UP)
  review.global_position=target.global_position+side*offset.x+Vector3.UP*offset.y+forward*offset.z
  review.look_at(target.global_position+Vector3.UP*look_up)
func run():
 validation_only=DisplayServer.get_name()=="headless"
 out=ProjectSettings.globalize_path("res://../build/b93/cup-driving/visual")
 for arg: String in OS.get_cmdline_user_args():
  if arg.begins_with("--out="):out=arg.trim_prefix("--out=")
 DirAccess.make_dir_recursive_absolute(out)
 for child in root.get_children():child.process_mode=Node.PROCESS_MODE_DISABLED
 AudioServer.set_bus_mute(0,true);root.size=Vector2i(1280,800)
 fixture=load("res://../tools/party_bots_fixture.gd");await setup(1);party.name="Party"
 var environment:=WorldEnvironment.new();environment.environment=Environment.new();environment.environment.background_mode=Environment.BG_COLOR;environment.environment.background_color=Color("7fb2c4");environment.environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR;environment.environment.ambient_light_color=Color("d9ece3");environment.environment.ambient_light_energy=.85;main.add_child(environment)
 var light:=DirectionalLight3D.new();light.rotation_degrees=Vector3(-48,-35,0);light.light_energy=1.2;main.add_child(light)
 var ground:=MeshInstance3D.new();var plane:=PlaneMesh.new();plane.size=Vector2(6000,6000);ground.mesh=plane;var gm:=StandardMaterial3D.new();gm.albedo_color=Color("6f8f5c");ground.material_override=gm;ground.position.y=-.05;main.add_child(ground)
 review=Camera3D.new();review.fov=55;review.far=900;main.add_child(review)
 for course: String in ["downtown","unity","falls"]:
  await course_shots(course)
 FileAccess.open(out+"/report.json",FileAccess.WRITE).store_string(JSON.stringify({"checks":checks,"failures":failures,"validation_only":validation_only,"renderer":RenderingServer.get_video_adapter_name(),"scope":"Scripted staging on the real round road/rooftops with real Player bodies; no streamed city in this fixture; software visuals only."},"\t"))
 await clear();print("CUP93_VISUAL_RESULT ",checks," checks ",failures," failures");quit(int(failures>0))

func course_shots(course: String):
 check(party.start_round("greenville_race",course,{"format":"practice","arena_camera":"shared","participants":[{"type":"human","id":"1","vehicle":"bmx"},{"type":"bot","vehicle":"skates","difficulty":"hard"},{"type":"bot","vehicle":"ebike","difficulty":"hard"},{"type":"bot","vehicle":"cart","difficulty":"hard"}]}),course+" scene starts")
 freeze();party.state.phase="playing";party._prepare();freeze();party.state.elapsed=20;party._clock=20
 var game: RefCounted=party._game_module();var actor: Node3D=main.me()
 actor.cam=Camera3D.new();actor.cam.fov=65;actor.add_child(actor.cam);actor.set_physics_process(false)
 party._arena_camera.set_physics_process(false)
 check(game.skill_cuts.size()>=1,course+" has a rooftop run")
 var run: Dictionary=game.skill_cuts[0]
 var bots: Array=party._bots.actors.values()
 # 1. The high line: P1 riding the roof while CPU riders take the street.
 var roof_station:=float(run.start)+float(run.span)*.42
 var top: float=game.roof_height(roof_station,float(run.lane))
 check(top>3.0,course+" roof deck stands above the street",top)
 actor.race_kart=null
 stage(actor,game,roof_station-8.0,float(run.lane),0.0,18.0)
 for i in bots.size():stage(bots[i],game,roof_station-10.0+i*6.0,-float(run.side)*2.5,0.0,18.0);bots[i].set_physics_process(true)
 party.state.config.items=false;party.set_physics_process(true);party._bots.set_physics_process(true);live=true
 Input.action_press("move_forward");Input.action_press("sprint")
 watch(actor,Vector3(-float(run.side)*9.0,5.5,-6.0),1.0)
 await ticks(20)
 check(actor.global_position.y-game.at_distance(roof_station).y>2.5,course+" P1 rides on the rooftop",actor.global_position.y)
 check(actor.race_kart!=null and bool(actor.race_kart.sprinting),course+" held Sprint fires the meter")
 await capture(course+"-rooftop-line")
 watch(actor,Vector3(float(run.side)*1.5,2.6,-7.5),1.0);await ticks(10);await capture(course+"-sprint-flame")
 Input.action_release("sprint")
 # 2. Power orbs: a street line ahead of the camera.
 if not game.orbs.is_empty():
  var orb: Array=game.orbs[0]
  stage(actor,game,float(orb[0])-14.0,float(orb[1]),0.0,6.0)
  watch(actor,Vector3(2.5,3.0,-4.0),.5);await ticks(6);await capture(course+"-power-orbs")
 # 3. Victory lap: P1 finishes, keeps riding ghosted with a flag.
 live=false;party.set_physics_process(false)
 Input.action_release("move_forward")
 var row: Dictionary=party.state.roster["1"];stage(actor,game,game.length*game.laps-3.0,0.0,0.0,16.0)
 row.finish=60.0;game._sync_progress(row,game.length*game.laps)
 party._prepare();freeze()
 party.set_physics_process(true);live=true
 await ticks(90)
 var before:=actor.global_position;await ticks(60)
 check(actor.global_position.distance_to(before)>8.0,course+" the finisher keeps riding its victory lap",actor.global_position.distance_to(before))
 check(actor.collision_layer==0 and not actor.party_locked,course+" the finisher is an unlocked ghost")
 aim=Callable();review.make_current()
 watch(actor,Vector3(-4.0,3.0,-7.0),1.2);await capture(course+"-victory-lap-ghost")
 aim=Callable();review.global_transform=actor.cam_xf;await capture(course+"-victory-finish-camera")
 live=false;party.set_physics_process(false)
 party.stop_round();await frames(3)
