extends "res://../tools/check_b81_launch_off.gd"
# b93 Fort Fight stills (software renderer via tools/render_b93_cup_ui.py):
#   python3 tools/render_b93_cup_ui.py render_b93_fort_fight.gd build/b93/fort-fight/visual --display=:194
# arena overview, a melee BONK pop, a mortar KA-BOOM, a manned turret mid-burst and a FORT DOWN.
var output:="/tmp/srs-fort-b93"
var view_cam: Camera3D
var game: RefCounted
func shot(name: String):
 await RenderingServer.frame_post_draw
 root.get_texture().get_image().save_png(output.path_join(name+".png"))
func advance(frames: int,dt:=1.0/60):
 for index in frames:
  party.state.elapsed+=dt;party._clock=party.state.elapsed
  party.toybox().tick(dt,party._riders());party._prepare();game.tick(dt,party._riders());party._hud_text()
  for rider in party._riders().values():rider.knock_t=maxf(0,rider.knock_t-dt)
  await process_frame
func look(from_local: Vector3,at_local: Vector3,fov:=50.0):
 view_cam.fov=fov;view_cam.global_position=game.field*from_local;view_cam.look_at(game.field*at_local,Vector3.UP)
func place(id: String,local: Vector3,facing: Vector3):
 var rider: Node3D=party._riders()[id];rider.global_position=game.ground(local)+Vector3.UP*.02;rider.rotation.y=atan2(-facing.x,-facing.z);rider.knock_t=0;rider.velocity=Vector3.ZERO
 party.state.roster[id].tag_immune_until=0.0
func run():
 if not OS.get_environment("XDG_DATA_HOME").begins_with("/tmp/"):quit(2);return
 if DisplayServer.get_name()=="headless":quit(77);return
 for arg in OS.get_cmdline_user_args():
  if arg.begins_with("--out="):output=arg.trim_prefix("--out=")
 DirAccess.make_dir_recursive_absolute(output)
 for node in root.get_children():node.process_mode=Node.PROCESS_MODE_DISABLED
 fx=load("res://../tools/party_bots_fixture.gd")
 root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED;root.size=Vector2i(1280,800)
 await setup(6);game=party._game_module().baseball()
 var stage: Node3D=load("res://assets/v2/landmarks/fluor_field.glb").instantiate();stage.transform=game.field;main.add_child(stage)
 var lawn:=MeshInstance3D.new();var plane:=PlaneMesh.new();plane.size=Vector2(150,150);lawn.mesh=plane;lawn.position=game.field.origin-Vector3.UP*.01
 var material:=StandardMaterial3D.new();material.albedo_color=Color("579044");lawn.material_override=material;main.add_child(lawn)
 var environment:=WorldEnvironment.new();var sky:=Environment.new();sky.background_mode=Environment.BG_COLOR;sky.background_color=Color("93bdd2");sky.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR;sky.ambient_light_color=Color("e4f1fc");sky.ambient_light_energy=.65;environment.environment=sky;main.add_child(environment)
 var light:=DirectionalLight3D.new();light.rotation_degrees=Vector3(-55,-35,0);light.light_energy=1.1;main.add_child(light)
 view_cam=Camera3D.new();main.add_child(view_cam);view_cam.current=true
 for rider in main.local_riders():rider.cam=view_cam;rider.cam_xf=Transform3D(Basis.looking_at(game.forward(game.team_of(party._id(rider))),Vector3.UP),rider.position+Vector3.UP*3)
 party.state.countdown=0;party.state.remaining=90;party._hud.visible=true;party._label.visible=true;party._hud_text()
 var blue: Array=party.state.roster.keys().filter(func(id):return game.team_of(id)==0)
 var gold: Array=party.state.roster.keys().filter(func(id):return game.team_of(id)==1)
 # 1. Arena overview with every role in place.
 place(blue[0],Vector3(-16,0,game.BAG_Z+1.6),game.forward(0))
 place(blue[1],game.field.affine_inverse()*game.turret.mount_point(0),game.forward(0));game.turret.mount(blue[1])
 place(blue[2],Vector3(-3.0,0,game.BAG_Z-4.4),game.forward(0))
 place(gold[0],Vector3(16,0,game.BAG_Z-1.6),game.forward(1))
 place(gold[1],game.field.affine_inverse()*game.turret.mount_point(1),game.forward(1));game.turret.mount(gold[1])
 place(gold[2],Vector3(5.0,0,game.BAG_Z+2.0),game.forward(1))
 await advance(20)
 look(Vector3(0,26,game.BAG_Z+34),Vector3(0,0,game.BAG_Z+1),52)
 await advance(4);await shot("fort-arena")
 # 2. Manned turret mid-burst at a charger.
 var gun: String=blue[1];var aim: Vector3=(party._riders()[gold[2]].global_position+Vector3.UP-game.turret.pivot(0)).normalized()
 for frame in 26:
  game.turret.request_fire(gun,aim,float(party.state.elapsed));party._riders()[gun].set_meta("bot_aim",aim)
  await advance(1)
 var pivot_local: Vector3=game.field.affine_inverse()*game.turret.pivot(0)
 look(pivot_local+Vector3(-5.5,3.2,4.5),pivot_local+Vector3(3.5,-.6,-2.5),55)
 await advance(2);await shot("fort-turret")
 # 3. Melee BONK on the charger near the enemy fort.
 place(blue[2],Vector3(4.2,0,game.BAG_Z+2.0),game.forward(0));place(gold[2],Vector3(5.6,0,game.BAG_Z+2.0),game.forward(1))
 game.melee.bonk(blue[2],gold[2],game.forward(0),float(party.state.elapsed))
 look(Vector3(4.9,3.2,game.BAG_Z+8.5),Vector3(4.9,1.4,game.BAG_Z+2.0),55)
 await advance(7);await shot("fort-bonk")
 # 4. Mortar KA-BOOM on the gold fort.
 var block: RigidBody3D=party.toybox().body("fort_1_1_0");var impact: Vector3=block.global_position-game.forward(0)*.9
 impact.y=game.ground(game.field.affine_inverse()*impact).y+.4
 game.mortar.explode(0,impact,blue[0],"","fort_1_1_0")
 look(Vector3(5.0,4.5,game.BAG_Z+10.0),Vector3(11.5,1.2,game.BAG_Z-1.0),55)
 await advance(8);await shot("fort-boom")
 await advance(20);await shot("fort-boom-after")
 # 5. FORT DOWN: level the remaining gold blocks with credited hits.
 for id in party.state.longball.blocks:
  var entry: Dictionary=party.state.longball.blocks[id]
  if int(entry.team)==1 and not entry.scored and is_instance_valid(party.toybox().body(id)):
   game._mark_block(id,blue[2],float(party.state.elapsed),"block_melee");party.toybox().impulse_prop(id,game.forward(0)*9+Vector3.UP*2,Vector3.UP*.6)
 look(Vector3(0,9,game.BAG_Z+16),Vector3(10,1.5,game.BAG_Z),55)
 for frame in 240:
  if int(party.state.longball.fort_down_seq)>0:break
  await advance(1)
 await advance(8);await shot("fort-down")
 FileAccess.open(output.path_join("fort-b93.json"),FileAccess.WRITE).store_string(JSON.stringify({"bodies":party.toybox()._bodies.size(),"score":party.state.longball.totals,"by_source":party.state.longball.by_source,"fort_down":party.state.longball.fort_down_seq,"events":party.state.longball.events},"  "))
 await clear()
 quit()
