extends SceneTree
# Native visual review on isolated user data; pass -- --out=/absolute/build/path.
# Actual Player capsule, current wardrobe GLBs, current animation and contact IK.
var rider: Node3D
var camera: Camera3D
var output:=""
var captures: Array=[]
const DT:=1.0/60.0
func _initialize():call_deferred("run")
func frames(n: int):
 for i in n:await process_frame
func step(n: int):
 for i in n:
  await physics_frame
  rider._physics_process_body(DT)
func release():
 for a in ["move_forward","move_back","move_left","move_right","jump","gear","sprint"]:Input.action_release(a)
func place(at: Vector3,mode:="walk"):
 release()
 for n in ["PartyDivePose","PartyBonkPose"]:
  var pose: Node=rider.get_node_or_null(n)
  if pose:pose.finish()
 rider._dive_t=0;rider._dive_floor_time=-1;rider.knock_t=0;rider.mode=mode;rider.position=at;rider.velocity=Vector3.ZERO;rider.speed=0;rider.rotation=Vector3.ZERO
 await step(5)
func capture(label: String):
 var pose:=rider.get_node_or_null("PartyDivePose")
 if pose:pose.set_process(false)
 camera.position=rider.position+Vector3(4.2,2.35,3.8);camera.look_at(rider.position+Vector3(0,.8,-.2));camera.make_current()
 await frames(3);await RenderingServer.frame_post_draw
 var path:=output.path_join(label+".png")
 var ok:=root.get_texture().get_image().save_png(path)==OK
 var sk: Skeleton3D=rider.rider_skel
 var bones: Dictionary={}
 for name_value in ["hips","head","foot.L","foot.R","hand.L","hand.R"]:
  var index:=sk.find_bone(name_value)
  var at:=sk.get_bone_global_pose(index).origin
  bones[name_value]=[at.x,at.y,at.z]
 captures.append({"path":path,"ok":ok,"position":[rider.position.x,rider.position.y,rider.position.z],"velocity":[rider.velocity.x,rider.velocity.y,rider.velocity.z],"dive_left":rider._dive_t,"slide_age":rider._dive_floor_time,"bones":bones})
 print("MOVE88_CAPTURE ",label," ",ok)
 if pose:pose.set_process(true)
func run():
 for arg in OS.get_cmdline_user_args():
  if arg.begins_with("--out="):output=arg.trim_prefix("--out=")
 if output=="":output=ProjectSettings.globalize_path("user://movement-captures")
 DirAccess.make_dir_recursive_absolute(output)
 root.size=Vector2i(1280,800)
 for node in root.get_children():node.process_mode=Node.PROCESS_MODE_DISABLED
 AudioServer.set_bus_mute(0,true)
 var feel:=load("res://player/feel_prefs.gd");feel.set_reduce_motion(false);feel.set_first_person(false);feel.set_sprint_toggle(false)
 var environment:=WorldEnvironment.new();environment.environment=Environment.new()
 environment.environment.background_mode=Environment.BG_COLOR;environment.environment.background_color=Color("25383c")
 environment.environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR;environment.environment.ambient_light_color=Color("c2d0db");environment.environment.ambient_light_energy=.65
 environment.environment.tonemap_mode=Environment.TONE_MAPPER_FILMIC;root.add_child(environment)
 var sun:=DirectionalLight3D.new();sun.rotation_degrees=Vector3(-45,-35,0);sun.light_color=Color("fff0cd");sun.light_energy=1.3;sun.shadow_enabled=true;root.add_child(sun)
 var floor_body:=StaticBody3D.new();var shape:=CollisionShape3D.new();shape.shape=BoxShape3D.new();shape.shape.size=Vector3(80,1,80);shape.position.y=-.5;floor_body.add_child(shape);root.add_child(floor_body)
 var mesh:=MeshInstance3D.new();mesh.mesh=PlaneMesh.new();mesh.mesh.size=Vector2(80,80)
 var material:=StandardMaterial3D.new();material.albedo_color=Color("7b998c");material.roughness=.9;mesh.material_override=material;root.add_child(mesh)
 rider=load("res://player/player.gd").new();rider.name="1";root.add_child(rider);rider.set_physics_process(false)
 camera=Camera3D.new();camera.fov=47;root.add_child(camera)
 await place(Vector3(0,.03,0),"bike");await capture("bike-coast")
 Input.action_press("move_forward");await step(30);Input.action_press("jump");await step(1);Input.action_release("jump");await step(18);await capture("bike-hop")
 await place(Vector3(0,3.0,0),"bike");Input.action_press("move_forward")
 for i in 100:
  await step(1)
  if rider.grounded() and rider.get_node("BodyMotion").crouch>.2:break
 await capture("bike-contact")
 await place(Vector3(0,.03,0));rider.dive(Vector2(0,-10));await step(20);await capture("dive-leap")
 for i in 80:
  await step(1)
  if rider._dive_floor_time>.08:break
 await capture("dive-slide")
 Input.action_press("jump");await step(1);Input.action_release("jump");await step(14);await capture("dive-recovery")
 release();rider.free();await frames(2)
 FileAccess.open(output.path_join("captures.json"),FileAccess.WRITE).store_string(JSON.stringify(captures,"  "))
 quit(0 if captures.all(func(c):return c.ok) else 1)
