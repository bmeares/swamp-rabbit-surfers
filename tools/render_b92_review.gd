extends SceneTree
class FlatMain extends Node:
 func ground(xz: Vector2) -> Vector3:return Vector3(xz.x,0,xz.y)
class Content extends Node:
 var main: Node
var output:="/tmp/srs-b92-review"
func _initialize():call_deferred("run")
func frames(count:=8):
 for i in count:await process_frame
func capture(name: String):
 await frames();await RenderingServer.frame_post_draw
 root.get_texture().get_image().save_png(output.path_join(name+".png"))
func run():
 for arg in OS.get_cmdline_user_args():
  if arg.begins_with("--out="):output=arg.trim_prefix("--out=")
 if DisplayServer.get_name()=="headless":quit(77);return
 root.size=Vector2i(1280,800);root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
 DirAccess.make_dir_recursive_absolute(output)
 var world:=Node3D.new();root.add_child(world)
 var env:=WorldEnvironment.new();env.environment=Environment.new();env.environment.background_mode=Environment.BG_COLOR;env.environment.background_color=Color("a6c6cf");env.environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR;env.environment.ambient_light_color=Color("fff4e1");env.environment.ambient_light_energy=.65;world.add_child(env)
 var sun:=DirectionalLight3D.new();sun.rotation_degrees=Vector3(-45,-25,0);sun.light_energy=1.1;world.add_child(sun)
 var ground:=MeshInstance3D.new();ground.mesh=PlaneMesh.new();ground.mesh.size=Vector2(1000,1000);var mat:=StandardMaterial3D.new();mat.albedo_color=Color("738b5a");ground.material_override=mat;world.add_child(ground)
 var cam:=Camera3D.new();world.add_child(cam);cam.fov=50;cam.current=true
 var content:=Content.new();content.main=FlatMain.new();content.add_child(content.main);world.add_child(content)
 var park: Node3D=load("res://world/unity_destinations.gd").new();park.content=content;content.add_child(park);await frames()
 for key in park.sites:
  for candidate in park.sites:park.sites[candidate].visible=candidate==key
  var site: Node3D=park.sites[key];ground.position=site.position
  var target:=site.to_global(Vector3(0,0,-25)) if key=="mayberry_field" else site.position
  cam.position=target+(Vector3(65,65,75) if key=="mayberry_field" else Vector3(60,70,90) if key=="pkl_park" else Vector3(23,18,27) if key=="southernside" else Vector3(0,2,5));cam.look_at(target+Vector3.UP)
  await capture(key)
 park.free()
 var kit=load("res://content/char_kit.gd");var rows: Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://data/content/npcs.json"));var record: Dictionary={}
 for row in rows.npcs:
  if row.id=="cameron_campbell":record=kit.look(row)
 var actor: Node3D=kit.dress("res://assets/characters/npc/average_female.glb",record,Color(record.outfit_colour),[0,100],[],[]);world.add_child(actor);ground.position=Vector3.ZERO
 var animation: AnimationPlayer=actor.get_meta("anim");animation.play("idle");animation.seek(.12,true)
 for angle in [0.0,PI*.5,PI,PI*1.5]:
  cam.position=Vector3(sin(angle)*2.3,2.4,cos(angle)*2.3);cam.look_at(Vector3(0,1,0));await capture("clipboard-"+str(roundi(rad_to_deg(angle))))
 world.queue_free();await frames()
 for party in [false,true]:
  var screen: Control=load("res://ui/wardrobe.gd").new(null,{"build":"female","hair":"bob","skin_tone":3},{"new_game":true,"party_mode":party});root.add_child(screen)
  await capture("party-wardrobe" if party else "story-wardrobe")
  if party:screen.select_tab(false);await capture("party-face-hair")
  screen.free()
 print("B92_REVIEW rendered")
 quit()
