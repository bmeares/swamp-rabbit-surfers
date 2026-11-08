extends SceneTree
var rider: Node3D
var toy: Node3D
var camera: Camera3D
var output:=""
var captures: Array=[]
func _initialize():
 var overlay:=OS.get_environment("SRS_JANK_OVERLAY")
 if overlay!="" and not ProjectSettings.load_resource_pack(overlay,true):quit(1);return
 call_deferred("run")
func frames(count:=4):
 for i in count:await process_frame
func capture(label: String):
 await frames(3);await RenderingServer.frame_post_draw
 var path:=output.path_join(label+".png")
 var ok:=root.get_texture().get_image().save_png(path)==OK
 var count: int=toy.modifiers[0].applied_frames if not toy.modifiers.is_empty() else 0
 captures.append({"path":path,"ok":ok,"modifier_frames":count,"gun_position":[toy.position.x,toy.position.y,toy.position.z],"pose_enabled":toy.pose_enabled})
 print("HELD88_NATIVE ",label," saved=",ok," frames=",count)
func run():
 for arg: String in OS.get_cmdline_user_args():
  if arg.begins_with("--out="):output=arg.trim_prefix("--out=")
 if output=="":output=ProjectSettings.globalize_path("user://held-review")
 DirAccess.make_dir_recursive_absolute(output)
 root.size=Vector2i(1280,800);DisplayServer.window_set_size(root.size)
 for node in root.get_children():node.process_mode=Node.PROCESS_MODE_DISABLED
 AudioServer.set_bus_mute(0,true)
 var feel:=load("res://player/feel_prefs.gd");feel.set_reduce_motion(false);feel.set_first_person(false)
 var environment:=WorldEnvironment.new();environment.environment=Environment.new()
 environment.environment.background_mode=Environment.BG_COLOR;environment.environment.background_color=Color("25383c")
 environment.environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR;environment.environment.ambient_light_color=Color("c2d0db");environment.environment.ambient_light_energy=.65
 environment.environment.tonemap_mode=Environment.TONE_MAPPER_FILMIC;root.add_child(environment)
 var sun:=DirectionalLight3D.new();sun.rotation_degrees=Vector3(-45,-35,0);sun.light_color=Color("fff0cd");sun.light_energy=1.3;sun.shadow_enabled=true;root.add_child(sun)
 var mesh:=MeshInstance3D.new();mesh.mesh=PlaneMesh.new();mesh.mesh.size=Vector2(80,80)
 var material:=StandardMaterial3D.new();material.albedo_color=Color("7b998c");material.roughness=.9;mesh.material_override=material;root.add_child(mesh)
 rider=load("res://player/player.gd").new();rider.name="1";root.add_child(rider);rider.set_physics_process(false)
 toy=load("res://party/toy_visuals.gd").weapon("foam");toy.name="PartyToy";toy.set_meta("weapon","foam");rider.add_child(toy)
 camera=Camera3D.new();camera.fov=38;root.add_child(camera);camera.position=Vector3(-2.7,2.0,-4.1);camera.look_at(Vector3(0,1.0,-.1));camera.make_current()
 rider.rider_anim.play("idle",0);rider.rider_anim_lod1.play("idle",0);toy.set_aim(Vector3.FORWARD);await frames(8)
 await capture("held-idle")
 toy.set_aim(Vector3(.35,.28,-1).normalized());await frames(10);await capture("held-aim")
 toy.fire(Vector3.FORWARD);await capture("held-recoil")
 rider.rider_anim.play("motion/run",0);rider.rider_anim_lod1.play("motion/run",0);toy.set_aim(Vector3.FORWARD);await frames(12);await capture("held-running")
 rider.rider_anim.play("idle",0);rider.rider_anim_lod1.play("idle",0);rider.dive(Vector2(0,-8));var pose:=rider.get_node("PartyDivePose");pose.set_process(false);pose._process(.2)
 await capture("held-dive")
 rider.reset_party_bounce();rider.appearance=rider.normalize({"build":"female","outfit":"casual"});rider._build_visual();rider.rider_anim.play("idle",0);toy.set_aim(Vector3.FORWARD);await frames(8);await capture("held-female")
 rider.free();await frames(3)
 FileAccess.open(output.path_join("report.json"),FileAccess.WRITE).store_string(JSON.stringify({"captures":captures},"  "))
 print("HELD88_NATIVE_RESULT ",captures.size()," captures");quit(0 if captures.all(func(c):return c.ok and c.modifier_frames>0) else 1)
