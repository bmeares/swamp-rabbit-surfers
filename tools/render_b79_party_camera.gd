extends "res://../tools/render_b57_party_camera.gd"
# Native GPU proof: real local riders, real shared/split viewports, real venue
# geometry and real grab/throw effects. Only controller joins are synthetic.
var camera_evidence: Array=[]
func visible_in(cam: Camera3D,point: Vector3) -> bool:
 if not is_instance_valid(cam) or cam.is_position_behind(point): return false
 return cam.get_viewport().get_visible_rect().grow(-2).has_point(cam.unproject_position(point))
func clear_line(cam: Camera3D,rider: Node3D) -> bool:
 var exclude: Array[RID]=[]
 for actor in party._riders().values(): exclude.append(actor.get_rid())
 var ray:=PhysicsRayQueryParameters3D.create(cam.global_position,rider.global_position+Vector3.UP*1.4,1,exclude)
 return rider.get_world_3d().direct_space_state.intersect_ray(ray).is_empty()
func local_views() -> Array:
 var views: Array=[]
 if not host.coop._p1.is_empty(): views.append(host.coop._p1)
 for member in host.coop.members:
  if member.has("view") and member.has("cam"): views.append({"vp":member.view.vp,"cam":member.cam})
 return views
func place_humans():
 var center:=Vector3(party.venue_center().x,party.venue_floor()+1.25,party.venue_center().y)
 var humans: Array=host.local_riders()
 for i in humans.size():
  var rider: Node3D=humans[i]
  rider.global_position=center+Vector3((i%3-1)*4,0,(-1 if i<3 else 1)*3)
  if humans.size()==2: rider.global_position=center+Vector3(-2 if i==0 else 2,0,0)
  rider.velocity=Vector3.ZERO; rider.speed=0; rider.rotation.y=0; rider._cam_fresh=true; rider.reset_physics_interpolation(); rider._follow_cam(1.0/60)
func run():
 if DisplayServer.get_name()=="headless": quit(1); return
 shots=ProjectSettings.globalize_path("res://../build/b79-review/local-cameras")
 for arg in OS.get_cmdline_user_args():
  if arg.begins_with("--shots="): shots=arg.trim_prefix("--shots=")
 DirAccess.make_dir_recursive_absolute(shots)
 load("res://ui/display_prefs.gd").write("fullscreen",false)
 load("res://world/env.gd").save_quality("High")
 load("res://player/feel_prefs.gd").set_first_person(false)
 host=load("res://main.tscn").instantiate(); root.add_child(host); current_scene=host; await frames()
 host._offline(); await frames()
 if host.menus.title_ui: host.menus.hide_title()
 if host.cutscenes: host.cutscenes.set_process(false)
 root.disable_3d=false; host.get_node("World").visible=true
 DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED); root.size=Vector2i(1280,800); DisplayServer.window_set_size(root.size)
 host.env.set_hour(14); host.env.frozen=true
 party=host.competitive_party(); var coop: Node=host.local_coop(); coop.shared=false; coop.set_party_view(-1); freeze()
 var environment_before: Dictionary=host.env.state()
 var world_before: bool=host.get_node("World").visible
 for count in [2,6]:
  while host.local_riders().size()<count:
   var member: Dictionary=coop.join(76+host.local_riders().size(),0)
   check(not member.is_empty(),"synthetic controller joins actual local human "+str(host.local_riders().size()))
   if member.is_empty(): quit(1); return
   await frames(3)
  freeze(); coop._process(0); await frames(3)
  var split_before: bool=coop.split_active(); var root_before: bool=root.disable_3d
  for stage in [2,3,5]:
   var crew: Array=[]
   for rider in host.local_riders(): crew.append({"type":"human","id":party._id(rider)})
   while crew.size()<6: crew.append({"type":"open"})
   party._stage_number=stage-1
   check(party.start_round("crown_chase","unity",{"participants":crew,"arena_camera":"shared","practice":true,"course_vote":false},true),"native local round starts "+str(count)+" humans stage"+str(stage))
   party.state.phase="playing"; party.state.elapsed=5; party._prepare(); freeze(); place_humans(); await frames(3)
   party.set_camera_view("shared"); party._arena_camera.sync(); party._arena_camera.frame(); coop._process(0); await frames(4)
   var theme: String=party.state.venue.theme; var label: String=theme+"-"+str(count)+"humans"
   var arena: Node=party._arena_camera
   var all_seen: bool=arena.enabled(); var no_roof: bool=arena.enabled()
   for rider in host.local_riders():
    all_seen=all_seen and visible_in(arena.camera,rider.global_position+Vector3.UP*.3) and visible_in(arena.camera,rider.global_position+Vector3.UP*2.1)
    no_roof=no_roof and clear_line(arena.camera,rider)
   check(arena.enabled() and not coop.split_active() and not root.disable_3d and root.get_camera_3d()==arena.camera,label+" shared view renders actual root 3D")
   check(all_seen and no_roof,label+" shared camera sees every human without roof occlusion")
   check(local_views().all(func(view): return view.vp.render_target_update_mode==SubViewport.UPDATE_DISABLED),label+" shared view suspends redundant split renderers")
   camera_evidence.append({"theme":theme,"humans":count,"view":"shared","all_visible":all_seen,"clear":no_roof,"root_3d":not root.disable_3d,"camera":str(arena.camera.global_transform) if arena.enabled() else "fallback"})
   await capture(label+"-shared")
   party.set_camera_view("split"); arena.sync()
   for rider in host.local_riders(): rider._cam_fresh=true; rider._follow_cam(1.0/60)
   coop._process(0); await frames(5); coop._mirror_p1()
   var views:=local_views(); var split_seen: bool=views.size()==count; var split_clear: bool=split_seen
   for i in mini(views.size(),host.local_riders().size()):
    var cam: Camera3D=views[i].cam; var rider: Node3D=host.local_riders()[i]
    split_seen=split_seen and visible_in(cam,rider.global_position+Vector3.UP*1.2) and views[i].vp.render_target_update_mode!=SubViewport.UPDATE_DISABLED
    split_clear=split_clear and clear_line(cam,rider)
   check(not arena.enabled() and coop.split_active() and root.disable_3d and views.size()==count,label+" split uses "+str(count)+" actual rendering viewports")
   check(split_seen and split_clear,label+" every split camera sees its own human without roof occlusion")
   camera_evidence.append({"theme":theme,"humans":count,"view":"split","all_visible":split_seen,"clear":split_clear,"viewports":views.size()})
   await capture(label+"-split")
   if count==6 and theme=="opera":
    # Collect genuine visual history, then grab and throw an actual local player.
    party.set_camera_view("shared"); arena.sync(); place_humans(); arena.frame(); await frames(2)
    var humans: Array=host.local_riders(); var actor: Node3D=humans[0]; var target: Node3D=humans[1]
    target.global_position=actor.global_position+Vector3.RIGHT*1.6; target.velocity=Vector3.ZERO
    for i in 8: party.moments().tick(.15,party._riders())
    var box: Node=party.toybox(); var a: String=party._id(actor); var b: String=party._id(target)
    check(box.grab_player(a,b) and box.held_by(b)==a,"native actual player is grabbed by another local human")
    target._physics_process_body(1.0/60); arena.frame(); await capture("opera-6humans-player-grab")
    box.release(a,true,Vector3(1,.15,-1).normalized())
    check(box.held_by(b)=="" and target.velocity.length()>8,"native throw gives the actual player ballistic velocity")
    for i in 24:
     party.state.elapsed+=1.0/60; target._physics_process_body(1.0/60); party.moments().tick(1.0/60,party._riders()); arena.frame(); await process_frame
    await capture("opera-6humans-player-throw")
    party._finish(); check(party.state.replay.get("frames",[]).size()>=4 and party.state.replay.get("frames",[]).size()<=18,"actual throw produces bounded results replay")
    party._observe_replay(); await frames(3)
    check(is_instance_valid(party._replay) and not party._replay._copies.is_empty(),"results replay uses actual rider visuals")
    await capture("opera-6humans-results-replay")
   party.stop_round(); await frames(5); coop._process(0); await frames(3)
   check(not arena.enabled() and coop._party_view==-1 and coop.split_active()==split_before and root.disable_3d==root_before,label+" clear restores borrowed local view state")
   check(host.get_node("World").visible==world_before and host.env.state().season==environment_before.season and host.env.state().frozen==environment_before.frozen,label+" clear restores world visibility and exploration environment")
   check(host.local_riders().all(func(rider): return rider.visible and rider.toybox_holder==""),label+" clear releases carried/replay humans")
   if is_instance_valid(party._replay): check(party._replay._copies.is_empty() and party._replay._camera==null,"clear removes replay visuals and replay camera")
 var file:=FileAccess.open(shots.path_join("local-camera-evidence.json"),FileAccess.WRITE); file.store_string(JSON.stringify(camera_evidence,"  ")); file.close()
 print("B79_LOCAL_CAMERA_NATIVE_RESULT failures=",failures)
 coop.leave_all(); host.queue_free(); await frames(3); quit(failures)
