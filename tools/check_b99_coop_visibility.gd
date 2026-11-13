extends SceneTree
var failures:=0
var checks:=0
var output:=""
func _initialize():call_deferred("run")
func check(ok: bool,label: String):
 checks+=1;failures+=int(not ok);print("VISIBLE99 ","PASS " if ok else "FAIL ",label)
func run():
 for argument in OS.get_cmdline_user_args():
  if argument.begins_with("--out="):output=argument.trim_prefix("--out=")
 if output!="":
  DirAccess.make_dir_recursive_absolute(output);root.size=Vector2i(1280,800)
 for node in root.get_children():node.process_mode=Node.PROCESS_MODE_DISABLED
 var fixture: Script=load("res://../tools/b99_visibility_fixture.gd")
 var player_script: Script=load("res://player/player.gd")
 var fp: Script=load("res://player/first_person_visual.gd")
 var feel: Script=load("res://player/feel_prefs.gd");feel.set_first_person(false)
 var main: Node=fixture.Host.new();main.name="Main";root.add_child(main)
 var host: Node=player_script.new();host.name="1";host.position=Vector3(-950,0,-455);main.add_child(host);main.player=host;host.set_physics_process(false)
 host.cam=Camera3D.new();host.add_child(host.cam);host.cam.make_current()
 var coop: Node=fixture.Crew.new();coop.main=main;main.coop=coop;main.add_child(coop);coop.set_physics_process(false);coop._claim_host(0)
 var member: Dictionary=coop.join(1,0);var p2: Node=member.rider;p2.set_physics_process(false)
 if output!="":
  var environment:=WorldEnvironment.new();environment.environment=Environment.new();environment.environment.background_mode=Environment.BG_COLOR;environment.environment.background_color=Color("668a9a");environment.environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR;environment.environment.ambient_light_color=Color.WHITE;environment.environment.ambient_light_energy=1.0;main.add_child(environment)
  var light:=DirectionalLight3D.new();light.rotation_degrees=Vector3(-45,25,0);main.add_child(light)
  var ground:=MeshInstance3D.new();var plane:=PlaneMesh.new();plane.size=Vector2(30,30);ground.mesh=plane;ground.position=host.position;main.add_child(ground)
  coop._set_split(true);coop._layout()
  host.mode="bike";host._follow_cam(.1)

 check(is_instance_valid(p2.visual) and p2.visual.is_visible_in_tree() and is_instance_valid(member.cam),"real Free Play P2 spawn builds a visible rider and their own camera")
 for mode in ["walk","bike","skates","scooter","jetpack"]:
  p2.mode=mode;p2._follow_cam(.1);coop._mirror_p1()
  var meshes: Array=p2.visual.find_children("*","MeshInstance3D",true,false)
  check(p2.visual.is_visible_in_tree() and meshes.any(func(mesh):return mesh.is_visible_in_tree() and mesh.layers & host.cam.cull_mask and mesh.layers & member.cam.cull_mask),"P2 remains drawable from both cameras after switching to %s" % mode)
  check(meshes.all(func(mesh):return mesh.lod_bias>=8),"%s meshes keep full split-screen detail immediately after rebuild" % mode)
  if output!="":
   for n in 6:await process_frame
   await RenderingServer.frame_post_draw
   root.get_texture().get_image().save_png(output.path_join("p2-"+mode+".png"))
 coop.regroup_local_players()
 check(p2.global_position.distance_to(host.global_position)<10 and is_instance_valid(member.cam),"Friends regroup restores the local rider and camera beside P1")
 p2.mode="walk";p2.position=Vector3(-947,-8,-455);p2.velocity=Vector3.ZERO
 coop._physics_process(.016);p2.set_physics_process(false)
 check(p2.global_position.y>=0,"P2 stranded underneath terrain is recovered even after vertical motion stops")
 p2.position=Vector3(-947,-8,-455);p2.velocity=Vector3(0,-20,0)
 coop._physics_process(.016);p2.set_physics_process(false)
 check(p2.global_position.y>=0 and p2.velocity==Vector3.ZERO and p2._cam_fresh,"fall-through recovery also resets P2's camera and movement")
 # All 12 local owner masks must show every other rider in first person.
 var owners: Array=[host,p2]
 for index in range(3,13):
  var rider: Node=player_script.new();rider.coop_index=index;main.add_child(rider);rider.set_physics_process(false);owners.append(rider)
 var unique: Dictionary={};var all_visible:=true
 for rider in owners:
  fp.apply(rider,true);unique[fp.head_layer(rider)]=true
  var mask: int=fp.camera_mask(rider,host.cam.cull_mask)
  for other in owners:
   if other!=rider:all_visible=all_visible and (mask & fp.head_layer(other))!=0
 check(unique.size()==12 and not unique.has(0) and all_visible,"12 first-person owner layers never hide another player's rig")
 for rider in owners:fp.apply(rider,false)
 check(p2.visual.get_meta("first_person_heads",[]).all(func(row):return row[0].layers==row[1]),"returning to third person restores P2's original mesh layers")
 main.free();await process_frame;await process_frame
 print("VISIBLE99 RESULT checks=",checks," failures=",failures)
 quit(0 if failures==0 else 1)
