extends "res://../tools/check_b81_party_ui.gd"
# Native software-renderer review of the Foam Tag arena on a flat stand-in lawn:
# layout overview, the Shared arena camera and third-person cameras on the
# ground, on a stair, on a deck and under a deck. Run on an isolated X display:
#   DISPLAY=:193 LIBGL_ALWAYS_SOFTWARE=1 godot --path game --rendering-method gl_compatibility \
#     --resolution 1280x800 -s res://../tools/render_b93_foam.gd -- --out=../build/b93/foam/render
var output:="res://../build/b93/foam/render"
var game: RefCounted
func shot(label: String):
 await frames(6);await RenderingServer.frame_post_draw
 var path:=output.path_join(label+".png")
 check(root.get_texture().get_image().save_png(path)==OK,"capture "+label)
func place(rider: Node3D,local: Vector3,yaw: float):
 rider.global_position=game.arena.world(local);rider.rotation.y=yaw;rider.velocity=Vector3.ZERO
func settle(count:=30):
 for i in count:
  for rider in main.local_riders():rider._physics_process_body(1.0/60)
  await physics_frame
func follow(rider: Node3D,label: String,pitch:=.32):
 rider.cam_pitch=pitch;rider.cam_yaw=0.0;rider._cam_fresh=true
 for i in 4:rider._follow_cam(1.0/60)
 rider.cam.make_current();await shot(label)
 print("FOAM_RENDER93 ",label," rider=",game.bots.local3(rider.global_position)," cam=",game.bots.local3(rider.cam.global_position))
func run():
 for argument in OS.get_cmdline_user_args():
  if argument.begins_with("--out="):output=argument.trim_prefix("--out=")
 if DisplayServer.get_name()=="headless":quit(77);return
 for node in root.get_children():node.process_mode=Node.PROCESS_MODE_DISABLED
 DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(output))
 root.size=Vector2i(1280,800);root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
 fixture=load("res://../tools/party_bots_fixture.gd");await setup(4)
 var env:=WorldEnvironment.new();env.environment=Environment.new();env.environment.background_mode=Environment.BG_COLOR;env.environment.background_color=Color("a9c9d6")
 env.environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR;env.environment.ambient_light_color=Color("fff4e1");env.environment.ambient_light_energy=.6;main.add_child(env)
 var sun:=DirectionalLight3D.new();sun.rotation_degrees=Vector3(-52,-35,0);sun.light_energy=1.15;sun.shadow_enabled=true;main.add_child(sun)
 var crew: Array=[]
 for rider in main.local_riders():crew.append({"type":"human","id":party._id(rider)})
 var view:="shared"
 for argument in OS.get_cmdline_user_args():
  if argument=="--split":view="split"
 check(party.start_round("shootout","unity",{"format":"practice","arena_camera":view,"participants":crew}),"Foam Tag starts")
 freeze();party.state.phase="playing";party._clock=20;party.state.elapsed=12;party._prepare();freeze();game=party._game_module()
 for rider in main.local_riders():
  rider._build_visual();rider.cam=Camera3D.new();rider.cam.fov=70;rider.add_child(rider.cam);rider.party_locked=false
  party.state.roster[party._id(rider)].shield=0
 var riders: Array=main.local_riders();var H: float=game.ARENA.DECK_H
 # Blue on deck N and under it, Gold on the bridge and the middle lane.
 place(riders[0],Vector3(-6,H,-10.4),PI*.15);place(riders[1],Vector3(1.5,0,4),-PI*.6)
 place(riders[2],Vector3(-5,0,-12),-PI*.5);place(riders[3],Vector3(0,H,3),PI)
 await settle()
 party._arena_camera.sync();party._arena_camera.frame();await frames(3)
 var top:=Camera3D.new();top.fov=50;main.add_child(top)
 if party._arena_camera.enabled():
  await shot("shared-arena-camera")
 var middle: Vector3=game.arena.world(Vector3.ZERO)
 top.global_position=middle+Vector3(0,62,30);top.look_at(middle);top.make_current();await shot("overview-top")
 top.global_position=middle+Vector3(-46,30,40);top.look_at(middle+Vector3.UP*2);top.make_current();await shot("overview-blue-corner")
 top.global_position=middle+Vector3(30,14,-34);top.look_at(game.arena.world(Vector3(-4,2,-12)));top.make_current();await shot("deck-north-closeup")
 # Third-person: ground, stair, deck, under the deck.
 var me: Node3D=riders[0]
 place(me,Vector3(-20,0,-8),-PI*.62);await settle(10);await follow(me,"tp-ground")
 place(me,Vector3(-14,1.3,-13.5),-PI*.5);await settle(10);await follow(me,"tp-stair")
 place(me,Vector3(-4,H,-10.2),PI*.92);await settle(10);await follow(me,"tp-deck")
 place(me,Vector3(-5,0,-12.2),PI*.6);await settle(10);await follow(me,"tp-under-deck")
 place(me,Vector3(0,H,-6),PI);await settle(10);await follow(me,"tp-bridge")
 print("FOAM_RENDER93 datum=",game.floor_y," captures in ",output)
 await clear();print("FOAM_RENDER93_RESULT checks=",checks," failures=",failures);quit(1 if failures else 0)
