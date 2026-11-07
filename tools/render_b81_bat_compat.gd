extends "res://../tools/check_b81_launch_off.gd"
var shots:=""
func capture(label: String):
 for frame in 5: await process_frame
 await RenderingServer.frame_post_draw
 root.get_texture().get_image().save_png(shots.path_join(label+".png"))
func run():
 shots=ProjectSettings.globalize_path("res://../build/b81-bat-compat")
 for arg in OS.get_cmdline_user_args():
  if arg.begins_with("--shots="):shots=arg.trim_prefix("--shots=")
 DirAccess.make_dir_recursive_absolute(shots)
 for node in root.get_children():node.process_mode=Node.PROCESS_MODE_DISABLED
 root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED;root.size=Vector2i(1280,800);DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED);DisplayServer.window_set_size(root.size)
 fx=load("res://../tools/party_bots_fixture.gd");await setup(1)
 var environment:=WorldEnvironment.new();environment.environment=Environment.new();environment.environment.background_mode=Environment.BG_COLOR;environment.environment.background_color=Color("6d99b0");environment.environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR;environment.environment.ambient_light_color=Color.WHITE;environment.environment.ambient_light_energy=.8;main.add_child(environment)
 var light:=DirectionalLight3D.new();light.rotation_degrees=Vector3(-45,-35,0);main.add_child(light)
 var actor: Node3D=party._riders()["1"];var game: RefCounted=party._game_module().baseball();var floor:=MeshInstance3D.new();var plane:=PlaneMesh.new();plane.size=Vector2(80,80);floor.mesh=plane;floor.position=actor.position-Vector3.UP*.04;var material:=StandardMaterial3D.new();material.albedo_color=Color("5d8647");floor.material_override=material;main.add_child(floor)
 var camera:=Camera3D.new();camera.fov=58;main.add_child(camera);camera.position=actor.position+game.field.basis*Vector3(0,2.4,5.5);camera.look_at(actor.position+Vector3.UP);camera.make_current()
 var pose: Node=actor.get_node("PartyBatSwing");var row: Dictionary=party.state.roster["1"]
 for entry in [[-.2,"ready"],[.05,"windup"],[.28,"contact"],[.45,"follow"]]:
  party.state.elapsed=30+float(entry[0]);row.swing_at=30.0;pose.sync(party.state.elapsed);await capture(str(entry[1]))
 var meshes: Array=actor.visual.find_children("*","MeshInstance3D",true,false)
 for mesh: MeshInstance3D in meshes:
  if mesh.skin!=null:mesh.visible=false
 pose.sync(30.28);await capture("bat-only")
 print("BAT_COMPAT_RESULT images=5 rig_meshes=",meshes.size())
 await clear();quit(0)
