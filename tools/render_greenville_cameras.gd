extends "res://../tools/render_greenville_cup.gd"
# Separate native pass: genuine 1/2/6-player shared and split views, then current lobbies.
# -- --shots=/absolute/output [--only=soccer,trail_sprint,market_relay]
var camera_rows: Array=[]
var include_previews:=false
const CANOPY=preload("res://camera/canopy.gd")
func visible_in(camera: Camera3D,point: Vector3) -> bool:
 return is_instance_valid(camera) and not camera.is_position_behind(point) and camera.get_viewport().get_visible_rect().grow(-2).has_point(camera.unproject_position(point))
func local_views() -> Array:
 var views: Array=[]
 if not host.coop._p1.is_empty(): views.append(host.coop._p1)
 for member in host.coop.members:
  if member.has("view") and member.has("cam"): views.append({"vp":member.view.vp,"cam":member.cam})
 return views
func sightline(camera: Camera3D,rider: Node3D) -> Dictionary:
 var exclude: Array[RID]=[]
 for actor in party._riders().values(): exclude.append(actor.get_rid())
 for prop in party.toybox()._bodies.values():
  if is_instance_valid(prop): exclude.append(prop.get_rid())
 var target:=rider.global_position+Vector3.UP*1.4
 var ray:=PhysicsRayQueryParameters3D.create(camera.global_position,target,1,exclude)
 var world: Node=host.get_node("World")
 return {"physical_clear":camera.get_world_3d().direct_space_state.intersect_ray(ray).is_empty(),"canopy_lens":CANOPY.is_in_canopy(camera.global_position,world),"canopy_sightline":CANOPY.occluded_by_canopy(camera.global_position,target,world)}
func camera_case(kind: String,count: int,requested: String):
 party.set_camera_view(requested); party._arena_camera.sync()
 for rider in host.local_riders():
  rider._cam_fresh=true; rider._follow_cam(1.0/60); rider.reset_physics_interpolation()
 if party._arena_camera.enabled(): party._arena_camera.frame()
 host.coop._process(0); await frames(6)
 if host.coop.split_active(): host.coop._mirror_p1()
 party._hud_text(); await frames(3)
 var arena: Node=party._arena_camera
 var row: Dictionary={"kind":kind,"humans":count,"requested":requested,"split":host.coop.split_active(),"overview":arena.enabled(),"root_3d":not root.disable_3d,"fallback":arena.fallback_reason,"actors":[]}
 var seen:=true; var physical_clear:=true
 if arena.enabled():
  check(requested=="shared" and not host.coop.split_active() and not root.disable_3d,kind+" "+str(count)+" shared uses actual root camera")
  for rider in host.local_riders():
   var visible: bool=visible_in(arena.camera,rider.position+Vector3.UP*.3) and visible_in(arena.camera,rider.position+Vector3.UP*2)
   var sight:=sightline(arena.camera,rider); physical_clear=physical_clear and sight.physical_clear
   seen=seen and visible; row.actors.append({"id":party._id(rider),"visible":visible,"at":str(rider.position),"sightline":sight})
 elif host.coop.split_active():
  var views:=local_views(); seen=views.size()==count
  check(root.disable_3d and views.size()==count,kind+" "+str(count)+" split has actual rendering viewports")
  for index in mini(views.size(),host.local_riders().size()):
   var rider: Node3D=host.local_riders()[index]; var view: Dictionary=views[index]
   var visible: bool=visible_in(view.cam,rider.position+Vector3.UP*1.1) and view.vp.render_target_update_mode!=SubViewport.UPDATE_DISABLED
   var sight:=sightline(view.cam,rider); physical_clear=physical_clear and sight.physical_clear
   seen=seen and visible; row.actors.append({"id":party._id(rider),"visible":visible,"at":str(rider.position),"viewport":str(view.vp.size),"sightline":sight})
 else:
  var rider: Node3D=host.me(); seen=count==1 and visible_in(rider.cam,rider.position+Vector3.UP*1.1)
  check(count==1 and not root.disable_3d,kind+" solo keeps real follow view")
  var sight:=sightline(rider.cam,rider); physical_clear=sight.physical_clear
  row.actors.append({"id":party._id(rider),"visible":seen,"at":str(rider.position),"sightline":sight})
 check(seen,kind+" "+str(count)+" "+requested+" every local actor stays in its actual camera")
 check(physical_clear,kind+" "+str(count)+" "+requested+" actual scenery does not block actor sightlines")
 # Canopy catalog flags accompany images: leased hidden trees and shader clearance
 # can make those geometric flags differ from visible foliage, so native review decides.
 check(party.state.venue.theme=="greenville" and host.get_node("World").visible,kind+" leaves actual Greenville visible")
 camera_rows.append(row)
 await capture(kind+"-"+str(count)+"humans-"+requested)
 FileAccess.open(shots.path_join("camera-evidence.json"),FileAccess.WRITE).store_string(JSON.stringify(camera_rows,"  "))
func capture_lobby(count: int):
 root.size=Vector2i(1280,800); DisplayServer.window_set_size(root.size); await frames(3)
 party._last_config={}; party.open_menu()
 var cards=party.panel.get_meta("participant_cards"); var deadline:=Time.get_ticks_msec()+20000
 while Time.get_ticks_msec()<deadline and (cards.portraits.busy or not cards.portraits.queue.is_empty()): await process_frame
 await capture("lobby-"+str(count)+"humans-1280x800")
 for size in [Vector2i(390,844),Vector2i(844,390)]:
  root.size=size; DisplayServer.window_set_size(size); await frames(5); party._fit_lobby_panel()
  await capture("lobby-"+str(count)+"humans-"+str(size.x)+"x"+str(size.y))
 party._close_menu(); root.size=Vector2i(1280,800); DisplayServer.window_set_size(root.size); await frames(3)
func run():
 include_previews="--previews" in OS.get_cmdline_user_args()
 if not await boot(): quit(1); return
 for count in [1,2,6]:
  if not await humans(count): quit(1); return
  for kind in ["trail_sprint","soccer","market_relay"]:
   if not selected.is_empty() and kind not in selected: continue
   await begin_event(kind)
   for view in ["shared","split"]: await camera_case(kind,count,view)
   if include_previews and count==2: await preview(kind)
   party.stop_round(); await frames(3)
  if include_previews and count==2:
   for kind in ["baseball","manhunt"]:
    if not selected.is_empty() and kind not in selected: continue
    await begin_event(kind); await preview(kind); party.stop_round(); await frames(3)
  await capture_lobby(count)
 print("GREENVILLE_CAMERA_RENDER_RESULT failures=",failures)
 party.stop_round(); host.coop.leave_all(); host.queue_free(); await frames(4); quit(failures)
