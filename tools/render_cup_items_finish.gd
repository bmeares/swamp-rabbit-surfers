extends "res://../tools/check_b81_party_ui.gd"
# Small native scene using ordinary Player._physics_process_body, live rigs,
# actual Cup geometry/items and the production finish camera. Scripted staging
# and grants are explicit; this is visual evidence, never human-play/FPS proof.
var out:=""
var validation_only:=false
var live:=false
var follow: Node3D
var review_camera: Camera3D
var inspection_camera: Camera3D
var captures: Array=[]
func check(ok: bool,label: String,detail: Variant=""):
 checks+=1;failures+=int(not ok);print("CUP_ITEM_VISUAL ","PASS " if ok else "FAIL ",label," "+str(detail) if not ok else "")
func _physics_process(dt: float) -> bool:
 if live and is_instance_valid(main):
  for rider: Node3D in main.local_riders():rider._physics_process_body(dt)
 return false
func _process(_dt: float) -> bool:
 if is_instance_valid(inspection_camera):inspection_camera.make_current()
 if is_instance_valid(follow) and is_instance_valid(review_camera):
  var forward: Vector3=-follow.global_basis.z;var side:=forward.cross(Vector3.UP)
  review_camera.position=follow.position-forward*5.3+side*4.2+Vector3.UP*2.6
  review_camera.look_at(follow.position+Vector3.UP*1.0)
 return false
func ticks(count: int):
 for i in count:await physics_frame
func stage(actor: Node3D,game: RefCounted,distance: float,lane:=0.0):
 var row: Dictionary=party.state.roster[party._id(actor)];var forward: Vector3=game.forward_at(distance)
 game._sync_progress(row,distance);row.last=[];row.race.motion_credit=7.56;row.race.corner_credit=1;row.race.tracked=true
 actor.position=game.at_distance(distance)+forward.cross(Vector3.UP)*lane+Vector3.UP*.1
 actor.rotation=Vector3(0,atan2(-forward.x,-forward.z),0);actor.velocity=forward*12;actor.speed=12;actor._cam_fresh=true;actor.reset_physics_interpolation()
func capture(label: String):
 var before:=Engine.get_physics_frames();var clip:=str(main.me().rider_anim.current_animation) if main.me().rider_anim else ""
 await ticks(2);await process_frame
 if not validation_only:
  await RenderingServer.frame_post_draw
  check(root.get_texture().get_image().save_png(out+"/"+label+".png")==OK,"save "+label)
 check(Engine.get_physics_frames()>before and live and party.is_physics_processing(),label+" retains continuous real body/animation physics")
 captures.append({"label":label,"elapsed":party.state.elapsed,"clip":clip,"p1":str(main.me().position),"p2":str(main.local_riders()[1].position),"jetpack_until":party.state.roster["1"].race.get("jetpack_until",0),"camera":str(root.get_camera_3d().global_transform)})
func press(actor: Node,action: String):
 Input.action_press(actor._act(action));await ticks(2);Input.action_release(actor._act(action))
func run():
 validation_only=DisplayServer.get_name()=="headless"
 out=ProjectSettings.globalize_path("res://../build/b91/cup-items-finish-native")
 for arg: String in OS.get_cmdline_user_args():
  if arg.begins_with("--out="):out=arg.trim_prefix("--out=")
 DirAccess.make_dir_recursive_absolute(out)
 for child in root.get_children():child.process_mode=Node.PROCESS_MODE_DISABLED
 AudioServer.set_bus_mute(0,true);root.size=Vector2i(1280,800)
 fixture=load("res://../tools/party_bots_fixture.gd");await setup(2);party.name="Party"
 check(party.start_round("greenville_race","unity",{"format":"practice","arena_camera":"shared","participants":[{"type":"human","id":"1","vehicle":"bike"},{"type":"human","id":"local2","vehicle":"bmx"},{"type":"bot","vehicle":"ebike"},{"type":"bot","vehicle":"skates"}]}),"native item/finish scene starts")
 freeze();party.state.phase="playing";party._prepare();freeze();party.state.elapsed=20;party._clock=20
 var game: RefCounted=party._game_module();var actor: Node3D=main.me();var guest: Node3D=main.local_riders()[1]
 var environment:=WorldEnvironment.new();environment.environment=Environment.new();environment.environment.background_mode=Environment.BG_COLOR;environment.environment.background_color=Color("507e8c");environment.environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR;environment.environment.ambient_light_color=Color("d9ece3");environment.environment.ambient_light_energy=.85;main.add_child(environment)
 var light:=DirectionalLight3D.new();light.rotation_degrees=Vector3(-42,-25,0);light.light_energy=1.2;main.add_child(light)
 review_camera=Camera3D.new();review_camera.fov=48;review_camera.far=800;main.add_child(review_camera)
 for rider: Node3D in main.local_riders():
  rider.cam=Camera3D.new();rider.cam.fov=65;rider.add_child(rider.cam)
  rider.set_physics_process(false)
 party._arena_camera.set_physics_process(false)
 # This fixture has one inspection viewport, not actual couch SubViewports.
 # Use the real shared dashboard so P1/P2 cards never borrow the same split rect.
 main.coop.set_party_view(1)
 party._camera_view_override="shared"
 follow=actor;inspection_camera=review_camera;review_camera.make_current()
 stage(actor,game,80);stage(guest,game,150)
 var offset:=180.0
 for cpu: Node3D in party._bots.actors.values():stage(cpu,game,offset);cpu.set_physics_process(true);offset+=25
 party.state.config.items=false;party.set_physics_process(true);party._bots.set_physics_process(true);live=true
 Input.action_press("move_forward")
 await ticks(8)
 party.state.roster["1"].item="tailwind";party.state.roster["1"].ready=0
 await press(actor,"gear");await ticks(24)
 check(float(party.state.roster["1"].boost)>0,"owned Use input activates Tailwind")
 await capture("tailwind-real-jet-fire")
 live=false;party.set_physics_process(false)
 stage(actor,game,110);stage(guest,game,230);offset=240
 for cpu: Node3D in party._bots.actors.values():stage(cpu,game,offset);offset+=35
 party.state.roster["1"].boost=0;party.state.roster["1"].item="jetpack";party.state.roster["1"].ready=0
 live=true;party.set_physics_process(true);await ticks(8);await press(actor,"gear");await ticks(24)
 check(float(party.state.roster["1"].race.get("jetpack_until",0))>party.state.elapsed,"owned Use input activates eligible Jetpack")
 var assist: Node=actor.get_node("PartyRaceJetpack")
 var pack: BoneAttachment3D=assist._pack
 check(is_instance_valid(pack) and pack.is_visible_in_tree() and pack.get_parent().get_meta("party_physical_render",false),"guided rider wears its imported pack on the visible physical spine")
 await capture("guided-jetpack-start");await ticks(75);await capture("guided-jetpack-turn")
 await ticks(160)
 check(not is_instance_valid(assist._pack),"expired pack removes its bone attachment and fire")
 await capture("jetpack-control-return")
 Input.action_release("move_forward")
 live=false;party.set_physics_process(false)
 stage(actor,game,game.length*2-2,-1.6);stage(guest,game,game.length*2-2,1.6)
 for rider: Node3D in [actor,guest]:
  var row: Dictionary=party.state.roster[party._id(rider)];row.finish=45.0 if rider==actor else 45.3;row.boost=0;row.shield=0;game._sync_progress(row,game.length*2)
 party._prepare();freeze()
 main.coop.set_party_view(1)
 for cpu: Node3D in party._bots.actors.values():cpu.set_physics_process(true)
 party.set_physics_process(true);live=true;follow=actor;review_camera.make_current()
 await ticks(24);await capture("two-finishers-live-wave")
 check(actor.hold_clip=="wave" and guest.hold_clip=="wave" and actor.party_locked and guest.party_locked,"both real rigs wave while independently locked at the finish")
 follow=null;inspection_camera=actor.cam;actor.cam.make_current();await ticks(45);await capture("p1-finish-camera")
 inspection_camera=guest.cam;guest.cam.make_current();await ticks(35);await capture("p2-finish-camera")
 live=false
 FileAccess.open(out+"/report.json",FileAccess.WRITE).store_string(JSON.stringify({"checks":checks,"failures":failures,"validation_only":validation_only,"captures":captures,"renderer":RenderingServer.get_video_adapter_name(),"scope":"Scripted grants/staging, real Player body updates and live rigs; software-rendered visual proof only when a display is present. One inspection viewport uses the actual two-seat Shared dashboard; it is not a split-view layout test."},"\t"))
 await clear();print("CUP_ITEM_VISUAL_RESULT ",checks," checks ",failures," failures");quit(int(failures>0))
