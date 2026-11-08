extends SceneTree
# Named trail residents: actual asynchronous Story launch, native support rays,
# local split/shared conversation transitions, optional-gig guidance, a real pad
# postcard and once-only completion. --render also captures actual automatic portraits.
# Always use an isolated XDG_DATA_HOME; --out=DIR keeps QA artifacts together.
# XDG_DATA_HOME=/tmp/srs-trail-qa godot --headless --path game --audio-driver Dummy \
#   --script ../tools/check_b87_trail_people.gd -- --quality=Ultra --no-opening

var PEOPLE: GDScript
const KIT=preload("res://content/char_kit.gd")
const IDS=["ty_houck","calin_owens"]
var host: Node
var c: Node
var world: Node
var rider: Node3D
var checks:=0
var failures:=0
var output:="user://ty-qa"
var render:=false
var report: Dictionary={"checks":[],"contacts":{},"portraits":{}}
func _initialize():call_deferred("run")
func check(value: bool,label: String,detail: Variant=""):
 checks+=1;failures+=int(not value);print("TRAIL_NPC_QA ","PASS " if value else "FAIL ",label," "+str(detail) if not value else "");report.checks.append({"pass":value,"label":label,"detail":detail})
func frames(count:=3):
 for i in count:await process_frame
func until(test: Callable,seconds: float) -> bool:
 var deadline:=Time.get_ticks_msec()+seconds*1000
 while not test.call() and Time.get_ticks_msec()<deadline:await process_frame
 return test.call()
func text() -> String:
 var lines: Array=[]
 for node in c.talk.get_children():
  if node is Label or node is Button:lines.append(node.text)
 return "\n".join(lines)
func save_frame(name: String):
 if not render:return
 await RenderingServer.frame_post_draw
 root.get_texture().get_image().save_png(output.path_join(name+".png"))
 print("TRAIL_NPC_CAPTURE ",name)
func settle(at: Vector3):
 rider.global_position=at+Vector3.UP*.1;rider.velocity=Vector3.ZERO
 world.terrain.stream(Vector2(at.x,at.z));world.stream_focus=Vector2(at.x,at.z)
 world.stream([Vector2(at.x,at.z)]);world.update_colliders([at])
 var deadline:=Time.get_ticks_msec()+12000
 while world.ring_progress(Vector2(at.x,at.z),35,false)<.999 and Time.get_ticks_msec()<deadline:await process_frame
 for f in 5:await physics_frame
 c._settle_npcs()
func contact_proof(id: String):
 var npc: Node3D=c.npcs[id];var original: Vector3=npc.global_position
 var stand: Vector3=c.conversation_spot(npc,rider)
 await settle(stand)
 var space: PhysicsDirectSpaceState3D=host.get_world_3d().direct_space_state
 var ray:=PhysicsRayQueryParameters3D.create(npc.global_position+Vector3.UP*2,npc.global_position-Vector3.UP*3,1,[rider.get_rid()]);ray.hit_back_faces=true
 var hit: Dictionary=space.intersect_ray(ray)
 var shape:=CapsuleShape3D.new();shape.radius=.35;shape.height=1.8
 var query:=PhysicsShapeQueryParameters3D.new();query.shape=shape;query.collision_mask=1;query.exclude=[rider.get_rid()];query.transform=Transform3D(Basis.IDENTITY,stand+Vector3.UP*.97)
 var hits: Array=space.intersect_shape(query,8)
 var detail: Dictionary={"npc":npc.global_position,"original":original,"stand":stand,"floor":hit.get("position",Vector3.INF),"floor_name":str(hit.collider.get_path()) if not hit.is_empty() else "none","stand_hits":hits.map(func(h):return str(h.collider.get_path()))}
 report.contacts[id]=detail
 check(npc.global_position.is_finite() and stand.is_finite() and npc.global_position.distance_to(stand)<=3.0,id+" has a nearby finite conversation stand",detail)
 check(not hit.is_empty() and absf(npc.global_position.y-hit.position.y)<.45,id+" stands on genuine world support",detail)
 check(hits.is_empty(),id+" conversation capsule has a clear accessible contact spot",detail)
func model_proof(id: String):
 var row: Dictionary=c.data_npc(id);var look: Dictionary=KIT.look(row);var path: String=PEOPLE.npc_glb(look)
 check(path.ends_with(id+"_male.glb") and ResourceLoader.exists(path),id+" uses its dedicated b40 reference model")
 var before: Dictionary=KIT.stats();var clone: Node3D=PEOPLE.npc_body(row);var lod: Node3D=clone.get_meta("lod1",null)
 var meshes: Array=clone.find_children("*","MeshInstance3D",true,false);var skeletons: Array=clone.find_children("*","Skeleton3D",true,false)
 var ap: AnimationPlayer=clone.get_meta("anim",null)
 check(clone.get_meta("kit",false) and meshes.size()==1 and lod!=null and lod.find_children("*","MeshInstance3D",true,false).size()==1,id+" preserves one merged skinned mesh per near/far LOD")
 check(skeletons.size()==1 and skeletons[0].get_bone_count()==18 and meshes[0].skin!=null,id+" retains the accepted18-bone skin contract")
 check(ap!=null and PEOPLE.NPC_CLIPS.all(func(name):return ap.has_animation(name)),id+" retains idle/walk/talk/sit/wave clips")
 check(int(KIT.stats().readbacks)==int(before.readbacks) and int(KIT.stats().stale_parts)==int(before.stale_parts),id+" loads fresh CPU array sidecars without a GPU readback")
 clone.remove_meta("lod1");clone.free();if lod:lod.free()
func portrait_proof():
 if not render:return
 var gallery:=CanvasLayer.new();gallery.layer=100;root.add_child(gallery)
 var panel:=PanelContainer.new();panel.position=Vector2(22,22);panel.add_theme_stylebox_override("panel",load("res://ui/menus.gd")._box(Color("11271f"),Color("71b6a0"),1,10,14,14));gallery.add_child(panel)
 var row:=HBoxContainer.new();row.add_theme_constant_override("separation",20);panel.add_child(row)
 var portraits: Node=load("res://debug/npc_portraits.gd").new();portraits.process_mode=Node.PROCESS_MODE_ALWAYS;root.add_child(portraits)
 var targets: Dictionary={}
 for id in IDS:
  var column:=VBoxContainer.new();row.add_child(column)
  var title:=Label.new();title.text=c.data_npc(id).name;title.add_theme_font_size_override("font_size",22);column.add_child(title)
  var texture:=TextureRect.new();texture.custom_minimum_size=Vector2(192,224);texture.expand_mode=TextureRect.EXPAND_IGNORE_SIZE;texture.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED;column.add_child(texture);targets[id]=texture;portraits.request(texture,c.data_npc(id))
 var complete:=await until(func():return not portraits.busy and portraits.queue.is_empty(),20)
 check(complete,"automatic in-game portrait queue finishes for both new residents")
 for id in IDS:
  var image: Image=targets[id].texture.get_image();var pixels:=0
  if image and not image.is_empty():
   image.save_png(output.path_join(id+"-portrait.png"))
   for y in range(0,image.get_height(),4):
    for x in range(0,image.get_width(),4):pixels+=int(image.get_pixel(x,y).a>.1)
  check(image!=null and image.get_size()==Vector2i(192,224) and pixels>300,id+" portrait contains the actual rendered character",pixels)
  report.portraits[id]={"pixels":pixels,"size":image.get_size() if image else Vector2i.ZERO}
 await save_frame("trail-people-portraits");gallery.free();portraits.free()
func run():
 var profile:=ProjectSettings.globalize_path("user://")
 if not (profile.begins_with("/tmp/") or "/build/" in profile):
  printerr("TRAIL_NPC_QA requires isolated XDG_DATA_HOME under /tmp or build; no player files changed");quit(2);return
 PEOPLE=load("res://content/content.gd")
 for arg: String in OS.get_cmdline_user_args():
  if arg.begins_with("--out="):output=arg.trim_prefix("--out=")
 render="--render" in OS.get_cmdline_user_args() and DisplayServer.get_name()!="headless"
 DirAccess.make_dir_recursive_absolute(output)
 load("res://world/env.gd").save_quality("Ultra")
 host=load("res://main.tscn").instantiate();host.SAVE="user://trail_people_fixture.json";root.add_child(host);await frames(2)
 host.save.free_play=false;host.save.new_slot=false;host.save.quests={};host.save.done=[];host.save.story_completed=[];host.save.flags=[];host.save.bucks=123;host.save.difficulty=0
 await host.begin(false);host.set_physics_process(false);host.set_process(false)
 world=host.get_node("World");world.set_process(false);world.set_physics_process(false);await frames(2)
 var ready:=await until(func():return host.world_ready and host.me()!=null and host.content!=null,120)
 check(ready,"real Main boots Story with the current NPC registry")
 if not ready:quit(1);return
 if host.menus.title_ui:host.menus.hide_title()
 if render:
  DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED);root.size=Vector2i(1170,540) if "--touch" in OS.get_cmdline_user_args() else Vector2i(1280,800);await frames(3)
 root.disable_3d=false;host.env.set_hour(11.5);host.env.frozen=true;host.lifestyle.director.set_process(false)
 host.set_physics_process(false);host.set_process(false);c=host.content;world=host.get_node("World");rider=host.me();rider.set_physics_process(false)
 c.zones_enabled=false;c.set_process(false);c.set_physics_process(false)
 var ev:=root.get_node_or_null("Events")
 if ev:ev.active=[];ev.set_process(false)
 check(not host.party_session and c._world_entities_ready and IDS.all(func(id):return c.npcs.has(id)),"both named residents spawn through Story content")
 check(world.terrain.t3d!=null and world.fx_quality=="Ultra","Story contact proof uses actual native Ultra Terrain3D")
 var saved_done: Array=host.save.done.duplicate()
 var coop: Node=host.coop;coop.set_shared(false);var member: Dictionary=coop.join(1,0)
 check(not member.is_empty() and is_instance_valid(member.get("rider")),"real Story local guest joins beside host")
 await frames(6)
 check(coop.split_active(),"two Story riders begin with their own split views")
 for id in IDS:
  var row: Dictionary=c.data_npc(id);var accessible:=true
  for chapter_count in range(c.STORY_CHAIN.size()+1):
   host.save.done=c.STORY_CHAIN.slice(0,chapter_count);host.save.story_completed=host.save.done.duplicate();accessible=accessible and c.npc_available(row)
  host.save.done=saved_done.duplicate();host.save.story_completed=saved_done.duplicate()
  check(accessible and row.story and row.schedule.size()==1 and row.schedule[0].start_hour==0 and row.schedule[0].end_hour==24,id+" remains available for professional chat through every story chapter")
  for test_hour in [0.0,12.0,23.5]:
   host.env.set_hour(test_hour);check(c.slot(row)==row.home,id+" stays at its accessible meeting spot at hour"+str(test_hour))
  host.env.set_hour(11.5)
  model_proof(id);await contact_proof(id)
  var npc: Node3D=c.npcs[id];rider.global_position=c.conversation_spot(npc,rider);rider.mode="walk"
  c.open_talk(id,true);await frames(4)
  check(c.talk.visible and c.talk_npc==id and c.talk.get_children().any(func(node):return node is Button),id+" opens actual playable professional dialogue")
  var footer: Control=c.talk.footer;var leave: Button=footer.get_child(1)
  report.get_or_add("conversation_ui",{})[id]={"frame":c.talk.frame.get_global_rect(),"footer":footer.get_global_rect(),"leave":leave.get_global_rect(),"leave_visible":leave.is_visible_in_tree(),"leave_text":leave.text}
  check(leave.is_visible_in_tree() and c.talk.frame.get_global_rect().encloses(leave.get_global_rect()),id+" actual Leave button stays visible inside the card",report.conversation_ui[id])
  check(is_instance_valid(coop._pill_layer) and not coop._pill_layer.visible,id+" shared status pills yield to the conversation")
  var exploration: Node=root.get_node("Interact").explore;exploration.show_toast("Seasonal event","QA announcement","This announcement waits while the conversation owns the view",3.0)
  check(not exploration.toast.visible and exploration._toast_modal_held,id+" announcement arriving during dialogue waits offscreen")
  check(not coop.split_active() and not root.disable_3d,id+" professional chat uses a full shared Story view")
  check(not c.st().quests.has("q_ty_trail_connections"),id+" conversation never autoaccepts the optional gig")
  var pad_ui: Node=root.get_node("ControllerUI");pad_ui.pad_active=true;pad_ui.focus_screen(c.talk);await frames(2)
  var focused: Control=root.gui_get_focus_owner()
  check(pad_ui.screen()==c.talk and focused!=null and c.talk.is_ancestor_of(focused),id+" conversation offers controller-owned focus")
  await save_frame(id+"-conversation");c.close_talk();await frames(6)
  check(coop.split_active() and root.disable_3d,id+" leaving chat restores both actual split views")
  var view: Dictionary=member.get("view",{});var box: Control=view.get("box")
  check(is_instance_valid(box) and box.get_node("Pill").visible and box.get_node("Note").visible and not coop._pill_layer.visible,id+" split status returns to its ordinary visible state after the modal")
  check(not exploration._toast_modal_held and exploration.toast.visible and exploration._toast_tw.is_running(),id+" leaving chat resumes the pending announcement")
 check(not c.quest_available(c.data.quests.q_ty_trail_connections),"optional observation gig waits for Mike without blocking either conversation")
 c.st().done=["q_mike_pizza"];c.st().story_completed=["q_mike_pizza"];c.st().quests={}
 check(c.quest_available(c.data.quests.q_ty_trail_connections) and c.next_mission().id=="q_community_ride" and c.next_chapter().id=="q_steve_concert","optional observation gig remains available beside the visible opening adventure and original next chapter")
 rider.global_position=c.conversation_spot(c.npcs.ty_houck,rider);c.open_talk("ty_houck");await frames(3)
 check(c.talk.get_children().any(func(node):return node is Button and node.text=="Just chat") and not c.st().quests.has("q_ty_trail_connections"),"Ty's offer retains Just chat and requires explicit acceptance")
 c.close_talk();c.start_quest("q_ty_trail_connections")
 check(c.st().quests.get("q_ty_trail_connections",{}).get("step",-1)==0,"optional gig starts only after explicit request")
 check(c.active_mission_summary().id=="q_ty_trail_connections" and not c.story_marks().is_empty() and c.story_marks()[0].position.distance_to(c.place("story:ty_trail_wayfinding"))<.1,"accepted optional gig exposes its actual arrival target and mission card")
 var story: Node=host.get_node("StoryCoop");story._build_snapshot(c)
 check(story.shared() and story.summary().kind=="go_to" and story.summary().can_help and story.summary().target.size()==3,"shared Story guidance identifies the arrival that every rider can help reach")
 var guest: Node3D=member.rider;guest.global_position=c.place("story:ty_trail_wayfinding")+Vector3.UP*.1;guest.velocity=Vector3.ZERO;guest.speed=0;guest.parked=false;story._samples.erase("local2")
 check(c.st().quests.q_ty_trail_connections.step==0,"guest arrival retains the normal anti-teleport grace")
 check(await until(func():return c.st().quests.q_ty_trail_connections.step==1,4),"actual guest arrival completes the shared wayfinding observation after grace")
 check(int(story._contributions.get("local2",0))>0,"shared Story credits the guest who reached the new observation stop")
 rider.global_position=c.place("story:calin_trail_connection");rider.parked=false
 check(c.story_marks()[0].position.distance_to(c.place("story:calin_trail_connection"))<.1,"photo task exposes the actual Honor Tower connection target")
 story._build_snapshot(c);check(story.summary().kind=="photo" and not story.summary().can_help and story.summary().hint.contains("host"),"shared photo step clearly keeps the camera with the host")
 var ph: Node=c._photo();var entered: bool=ph.enter();await frames(4)
 check(entered and ph._photo_objective().contains("Ready") and ph._photo_objective().contains("Honor Tower"),"actual camera names the observation target and reports Ready on arrival")
 var old_photos: int=c.photos
 var trigger:=InputEventJoypadMotion.new();trigger.device=0;trigger.axis=JOY_AXIS_TRIGGER_RIGHT;trigger.axis_value=1.0;Input.parse_input_event(trigger);await frames(5)
 trigger=InputEventJoypadMotion.new();trigger.device=0;trigger.axis=JOY_AXIS_TRIGGER_RIGHT;trigger.axis_value=0.0;Input.parse_input_event(trigger)
 check(await until(func():return c.st().quests.q_ty_trail_connections.step==2,4) and c.photos==old_photos+1,"actual host-pad trigger saves a postcard and advances the connection objective")
 ph.exit(true);await frames(3)
 rider.global_position=c.conversation_spot(c.npcs.calin_owens,rider);c.open_talk("calin_owens",true);await frames(2)
 check(c.st().quests.q_ty_trail_connections.step==3,"actual Calin conversation completes the comparison step")
 c.close_talk();var before:=int(c.st().bucks);rider.global_position=c.conversation_spot(c.npcs.ty_houck,rider);c.open_talk("ty_houck");await frames(2)
 var finish: Button
 for node in c.talk.get_children():
  if node is Button and node.text.begins_with("Finish:"):finish=node
 check(finish!=null,"returning to Ty offers an explicit completion button")
 if finish:finish.pressed.emit()
 check(c.quest_completed("q_ty_trail_connections") and not c.st().quests.has("q_ty_trail_connections") and int(c.st().bucks)==before+60,"gig completes once and pays exactly60RabbitBucks")
 var paid:=int(c.st().bucks);c.start_quest("q_ty_trail_connections")
 check(not c.st().quests.has("q_ty_trail_connections") and int(c.st().bucks)==paid,"completed optional gig cannot be farmed or restarted")
 if is_instance_valid(c.mission_complete):c.mission_complete.queue.clear();c.mission_complete.dismiss()
 coop.leave_all();await frames(3)
 await portrait_proof()
 report.failures=failures;report.count=checks;report.rendered=render;report.native_terrain=world.terrain.t3d!=null
 FileAccess.open(output.path_join("report.json"),FileAccess.WRITE).store_string(JSON.stringify(report,"\t"))
 print("TRAIL_NPC_QA_RESULT checks=",checks," failures=",failures," out=",output)
 host.free();await frames(2);quit(int(failures>0))
