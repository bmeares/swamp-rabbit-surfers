extends SceneTree
var host: Node
var content: Node
var world: Node
var rider: Node3D
var checks:=0
var failures:=0
var render:=false
var output:="/tmp/srs-b92-city"
func _initialize():call_deferred("run")
func check(ok: bool,text: String,detail: Variant=""):
 checks+=1;failures+=int(not ok);print("B92_CITY ","PASS " if ok else "FAIL ",text," ",detail)
func frames(count:=3):
 for i in count:await process_frame
func until(test: Callable,seconds:=20.0) -> bool:
 var deadline:=Time.get_ticks_msec()+int(seconds*1000)
 while not test.call() and Time.get_ticks_msec()<deadline:await process_frame
 return test.call()
func stream(at: Vector3):
 rider.position=at+Vector3.UP*.1
 world.terrain.stream(Vector2(at.x,at.z));world.stream_focus=Vector2(at.x,at.z);world.stream([Vector2(at.x,at.z)]);world.update_colliders([at])
 await until(func():return world.ring_progress(Vector2(at.x,at.z),30,false)>=.999,25)
 for i in 5:await physics_frame
 content._settle_npcs()
func capture(name: String,focus: Vector3,offset: Vector3):
 if not render:return
 var previous:=root.get_camera_3d()
 var cam:=Camera3D.new();host.add_child(cam);cam.fov=55;cam.position=focus+offset;cam.look_at(focus);cam.make_current()
 await frames(5);await RenderingServer.frame_post_draw
 check(root.get_texture().get_image().save_png(output.path_join(name+".png"))==OK,"capture "+name)
 cam.free()
 if is_instance_valid(previous):previous.make_current()
func skip_scene():
 var scene: Node=host.cutscenes
 await until(func():return scene.active(),2)
 scene._skip=true
 await until(func():return not scene.active(),8)
 await create_timer(.8).timeout
func clear_ui():
 content.close_talk()
 if is_instance_valid(content.mission_complete):content.mission_complete.cancel()
 if host.lifestyle.director.panel:host.lifestyle.director.finish()
 host.lifestyle.director.queue.clear()
# b93: the tasks themselves are played in tools/check_b93_trail_network.gd; here each finishes through its real completion hook.
func finish_tasks(names: Array):
 for task_name in names:
  check(await until(func():return content.trail_network.task_name==task_name,5),"chapter task begins: "+task_name)
  content.trail_network.complete({"seconds":0.0})
  await frames(2)
func board_exchange(id: String):
 await until(func():return host.cutscenes.active() or (is_instance_valid(content.mission_complete) and content.mission_complete.active()),4)
 if is_instance_valid(content.mission_complete) and content.mission_complete.active():content.mission_complete.dismiss()
 # This fixture holds the director's own processing; step it by hand until the chapter's post scene is up.
 for i in 900:
  if host.cutscenes.active():break
  if is_instance_valid(content.mission_complete) and content.mission_complete.active() and i%60==30:content.mission_complete.dismiss()
  if host.lifestyle.director.panel and not host.lifestyle.director.borrowed and i%60==59:host.lifestyle.director.finish()
  if is_instance_valid(host.lifestyle.panel) and i%60==45:host.lifestyle.close_panel()
  host.lifestyle.director._process(1.0/60);await process_frame
 check(host.cutscenes.active() and host.cutscenes.actors.has("ty_houck") and host.cutscenes.actors.has("calin_owens"),"board exchange stages both collaborators: "+id,[host.cutscenes.playing,host.cutscenes.actors.keys(),host.cutscenes.played,host.lifestyle.director.queue.size(),content.st().quests.keys()])
 if render:
  await frames(4);await RenderingServer.frame_post_draw
  root.get_texture().get_image().save_png(output.path_join("conversation-"+id+".png"))
 await skip_scene()
func SITES_position(site: Node3D) -> Vector2:return Vector2(site.global_position.x,site.global_position.z)
func run():
 render="--render" in OS.get_cmdline_user_args() and DisplayServer.get_name()!="headless"
 for arg in OS.get_cmdline_user_args():
  if arg.begins_with("--out="):output=arg.trim_prefix("--out=")
 DirAccess.make_dir_recursive_absolute(output)
 root.size=Vector2i(1280,800)
 load("res://world/env.gd").save_quality("High")
 host=load("res://main.tscn").instantiate();host.SAVE="user://b92-fixture.json";root.add_child(host);await frames(2)
 host.save.free_play=false;host.save.new_slot=false;host.save.quests={};host.save.done=["q_mike_pizza"];host.save.story_completed=["q_mike_pizza"];host.save.owned=["bike"];host.save.bucks=400;host.save.difficulty=0
 await host.begin(false)
 check(await until(func():return host.world_ready and host.me()!=null and host.content!=null,120),"real Story boots")
 if host.me()==null:quit(1);return
 if host.menus.title_ui:host.menus.hide_title()
 host.set_process(false);host.set_physics_process(false)
 host.env.set_hour(16);host.env.frozen=true;host.lifestyle.director.set_process(false)
 content=host.content;content.zones_enabled=false;content.set_process(false);content.set_physics_process(false)
 world=host.get_node("World");world.set_process(false);world.set_physics_process(false)
 rider=host.me();rider.set_physics_process(false)
 content.community_ride.set_physics_process(false);content.community_ride._neighbors.set_physics_process(false)
 var park: Node3D=content.get_node_or_null("UnityDestinations")
 check(park!=null and park.sites.size()==4 and park.screens.size()==2 and park.lights.size()==40,"all three destinations and the shared trail board exist")
 check(park.sites.pkl_park.get_meta("court_count")==8 and park.sites.southernside.get_meta("picnic_tables")==12,"eight courts and twelve picnic tables")
 for key in ["mayberry_field","pkl_park","southernside"]:
  var site: Node3D=park.sites[key];await stream(site.position)
  check(content.place("story:"+key)!=null,"map destination "+key)
  if key=="pkl_park":
   print("B92_CITY COURT_GROUND_VARIATION ",site.get_meta("court_ground_variation"))
   for point: Vector3 in site.get_meta("court_floor_tests"):
    var at: Vector3=site.to_global(point)
    var query:=PhysicsRayQueryParameters3D.create(at+Vector3.UP*2,at-Vector3.UP,1,[rider.get_rid()])
    var hit: Dictionary=host.get_world_3d().direct_space_state.intersect_ray(query)
    check(not hit.is_empty() and absf(hit.position.y-at.y)<.1,"court floor is reachable and clear of a building",[at,hit.get("position",Vector3.INF)])
  var clearing: PackedVector2Array=load("res://world/unity_destination_layout.gd").clearings()[0 if key=="mayberry_field" else 1 if key=="pkl_park" else 2]
  var intrusions:=0
  for index in world.trees_near(SITES_position(site),90):
   if Geometry2D.is_point_in_polygon(world.tree_spots[index],clearing):intrusions+=1
  check(intrusions==0,"playing / gathering area has no tree trunks: "+key,intrusions)
  await capture(key,site.position+Vector3(0,1,0),Vector3(65,64,70) if key=="mayberry_field" else Vector3(45,42,55))
 await stream(content.place("story:ty_trail_hub"))
 var ty: Node3D=content.npcs.ty_houck;var calin: Node3D=content.npcs.calin_owens
 check(ty.position.distance_to(calin.position)<3.5,"Ty and Calin stand together",[ty.position,calin.position])
 check(not content._name("story:ty_trail_hub").contains("Ty Houck"),"meeting location no longer repeats the person's name")
 for actor in [ty,calin]:
  var at: Vector3=actor.global_position
  var query:=PhysicsRayQueryParameters3D.create(at+Vector3.UP,at-Vector3.UP*2,1,[rider.get_rid()])
  var hit: Dictionary=host.get_world_3d().direct_space_state.intersect_ray(query)
  check(not hit.is_empty() and absf(hit.position.y-at.y)<.35,"collaborator stands on a physical surface",[actor.name,hit.get("position")])
 await capture("ty-and-calin",(ty.position+calin.position)*.5+Vector3.UP,Vector3(7,3,-7))
 check(content.next_mission().id=="q_community_ride" and content.is_chapter("q_community_ride") and content.is_chapter("q_ty_trail_connections"),"both new missions are ordered Story chapters")
 # b93: the chapters are played (trail count, blazes, trishaw ride, race), each ending in a board conversation.
 check(content.data.quests.q_community_ride.steps.map(func(step):return step.get("task",step.type))==["count","blaze","talk_to"] and content.data.quests.q_ty_trail_connections.steps.map(func(step):return step.get("task",step.type))==["trishaw","race","talk_to"],"played tasks replace the talk-only exchanges")
 var briefing: String=load("res://content/mission_briefing.gd").instruction(host,"q_community_ride")
 check(briefing.contains("Meet Ty Houck at Unity Park") and not briefing.contains("at Ty Houck"),"actual guidance names person and place once",briefing)
 rider.position=content.conversation_spot(ty,rider);content.open_talk("ty_houck");await skip_scene()
 check(content.st().quests.has("q_community_ride"),"Ty's real opening scene accepts the first chapter")
 await finish_tasks(["count","blaze"])
 rider.position=content.conversation_spot(content.npcs.ty_houck,rider);content.open_talk("ty_houck");await board_exchange("ty_houck")
 check(content.quest_completed("q_community_ride") and content.next_mission().id=="q_ty_trail_connections","first chapter hands off to Calin")
 clear_ui();calin=content.npcs.calin_owens;ty=content.npcs.ty_houck;rider.position=content.conversation_spot(calin,rider);content.open_talk("calin_owens");await skip_scene()
 check(content.st().quests.has("q_ty_trail_connections"),"Calin's actual opening starts the second chapter")
 await finish_tasks(["trishaw","race"])
 rider.position=content.conversation_spot(content.npcs.calin_owens,rider);content.open_talk("calin_owens");await board_exchange("calin_owens")
 check(content.quest_completed("q_ty_trail_connections") and content.next_mission().id=="q_steve_concert","both chapters finish once and hand off to Steve")
 var all_text:=""
 for key in host.cutscenes.scenes:
  if str(key).contains("q_ty_trail_connections") or str(key).contains("q_community_ride"):
   for line in host.cutscenes.scenes[key].get("lines",[]):all_text+=line.text+" "
 # b93: exact phrases from the shortened board scenes (the themes are now played as tasks).
 for phrase in ["subway network: Green, Blue, Orange and Gold Lines","county greenways","Calin's with the city","Transportation, connectivity, accessibility and health","the city and county keep planning it together"]:check(all_text.contains(phrase),"story includes "+phrase)
 clear_ui()
 var before: Dictionary=host.save.duplicate(true)
 host.save.quests={"q_community_ride":{"step":3,"v":88,"n":2},"q_ty_trail_connections":{"step":2,"v":88,"n":0}}
 host.save.done=["q_mike_pizza"];host.save.story_completed=["q_mike_pizza"];content._repaired={};content.st()
 check(int(host.save.quests.q_community_ride.step)==0 and int(host.save.quests.q_community_ride.v)==93 and not host.save.quests.has("q_ty_trail_connections"),"old in-progress errands restart at the first played task; the early photo errand waits for chapter one")
 host.save.assign(before);content._repaired={};content.st()
 check(content.quest_completed("q_community_ride") and content.quest_completed("q_ty_trail_connections"),"completed story and earned rewards remain complete")
 if render:
  await stream(content.place("story:cameron_court_square"))
  var cameron: Node3D=content.npcs.cameron_campbell
  await capture("cameron-clipboard",cameron.position+Vector3(0,1.05,0),Vector3(1.8,1.3,2.2))
  await capture("cameron-clipboard-back",cameron.position+Vector3(0,1.05,0),Vector3(-1.8,1.3,-2.2))
 for path in host.BOOT_SCRIPTS:
  while ResourceLoader.load_threaded_get_status(path)==ResourceLoader.THREAD_LOAD_IN_PROGRESS:await process_frame
 host.free();await frames()
 print("B92_CITY RESULT ",checks," checks ",failures," failures")
 quit(int(failures>0))
