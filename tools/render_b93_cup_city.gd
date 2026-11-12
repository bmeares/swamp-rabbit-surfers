extends "res://../tools/render_b88_competition.gd"
# b93 Greenville Cup in the actual streamed city (main.tscn, real World), seen
# from the rider's own chase camera: the start grid, the street beside a
# rooftop run, on the high line, and mid-leap over a gap; plus an overview.
# Run on a software display:  SRS_RACING_SHOTS=<dir> python3 tools/render_b93_cup_ui.py tools/render_b93_cup_city.gd <dir> --display=:213
# Output default: build/b93/cup-driving/city
func pose(actor: Node3D,game: RefCounted,station: float,lane: float,lift: float,speed:=16.0):
 var forward: Vector3=game.forward_at(station)
 var at: Vector3=game.at_distance(station)+Vector3.UP.cross(forward)*lane
 var y: float=game.surface_y(Vector2(at.x,at.z))
 actor.global_position=Vector3(at.x,(y if is_finite(y) else at.y)+.06+lift,at.z)
 actor.rotation=Vector3(0,atan2(-forward.x,-forward.z),0);actor.velocity=forward*speed;actor.speed=speed
 actor.reset_physics_interpolation()
func shot(label: String):
 refresh_cameras()
 for i in 3:
  for actor in host.local_riders():actor._follow_cam(1.0/30)
  await frames(1)
 await capture(label)
func run():
 if DisplayServer.get_name()=="headless":quit(64);return
 shots=OS.get_environment("SRS_RACING_SHOTS")
 if shots=="":shots=ProjectSettings.globalize_path("res://../build/b93/cup-driving/city")
 for arg: String in OS.get_cmdline_user_args():
  if arg.begins_with("--out="):shots=arg.trim_prefix("--out=")
 DirAccess.make_dir_recursive_absolute(shots)
 var courses:=["downtown","unity","falls"]
 for arg: String in OS.get_cmdline_user_args():
  if arg.begins_with("--course="):courses=[arg.trim_prefix("--course=")]
 load("res://ui/display_prefs.gd").write("fullscreen",false);load("res://world/env.gd").save_quality("High")
 load("res://player/feel_prefs.gd").set_first_person(false);load("res://ui/input_prompts.gd").last_device="pad"
 host=load("res://main.tscn").instantiate();root.add_child(host);current_scene=host;await frames();host.begin_party()
 check(await host.launch_party("soccer","unity",{"format":"practice","participants":[{"type":"human","id":"1"},{"type":"bot"}]}),"native fast Party boot")
 if host.menus.title_ui:host.menus.hide_title()
 if host.cutscenes:host.cutscenes.set_process(false)
 root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED;root.size=Vector2i(1280,800);DisplayServer.window_set_size(root.size);root.disable_3d=false
 party=host.competitive_party()
 for course: String in courses:
  if not await stage(course,1):continue
  party.state.phase="playing";party.state.elapsed=30.0;party._prepare();freeze()
  var game: RefCounted=party._game_module();var actor: Node3D=host.me()
  var world: Node=host.get_node("World")
  await capture(course+"-0-start-grid")
  if game.get("_venue")!=null and game._venue.get("lease")!=null:print("CUP93_LEASE ",course," start ",JSON.stringify(game._venue.lease.stats))
  var runs: Array=game.skill_cuts
  check(not runs.is_empty(),course+" has rooftop runs")
  var index:=0
  for run: Dictionary in runs:
   var start:=float(run.start);var span:=float(run.span)
   # Stream the city around this run before looking at it.
   var middle: Vector3=game.at_distance(start+span*.5);var began:=Time.get_ticks_msec()
   while Time.get_ticks_msec()-began<12000:
    world.terrain.stream(Vector2(middle.x,middle.z));world.stream([Vector2(middle.x,middle.z)],2);await frames(3)
    if Time.get_ticks_msec()-began>1500 and world.ring_progress(Vector2(middle.x,middle.z),100,true)>.999:break
   pose(actor,game,start+span*.35,-float(run.side)*2.6,0.0)
   await shot("%s-%d-street-beside-high-line"%[course,index])
   # Kerb camera: hugging the block's street-side wall, nosed 0.35 rad toward it,
   # so the chase camera swings across the storefront dressing.
   pose(actor,game,start+span*.55,float(run.side)*.2,0.0)
   actor.rotation.y+=float(run.side)*.35;actor.reset_physics_interpolation()
   await shot("%s-%d-kerb-beside-block"%[course,index])
   pose(actor,game,start+span*.45,float(run.lane),0.0)
   await shot("%s-%d-on-high-line"%[course,index])
   # Mid-leap: over the first gap between two roof blocks (if any).
   var leap:=-1.0
   for s in range(int(start),int(start+span),1):
    if game.roof_height(float(s),float(run.lane))<.1 and game.roof_height(float(s)-3.0,float(run.lane))>2.0:leap=float(s)+1.5;break
   if leap>0:
    var top: float=maxf(game.roof_height(leap-4.0,float(run.lane)),game.roof_height(leap+6.0,float(run.lane)))
    pose(actor,game,leap,float(run.lane),top+1.4)
    await shot("%s-%d-mid-leap"%[course,index])
   var above: Vector3=game.at_distance(start+span*.5)
   var side: Vector3=Vector3.UP.cross(game.forward_at(start+span*.5))*float(run.side)
   await overview("%s-%d-overview"%[course,index],above-side*6-game.forward_at(start)*34+Vector3.UP*26,above+Vector3.UP*5)
   index+=1
   if game.get("_venue")!=null and game._venue.get("lease")!=null:print("CUP93_LEASE ",course," run ",index," trees=",game._venue.lease.stats.get("trees",0)," instances=",game._venue.lease.stats.instances," flush_max_us=",game._venue.lease.stats.flush_max_us)
 FileAccess.open(shots.path_join("report.json"),FileAccess.WRITE).store_string(JSON.stringify(report,"  "))
 print("CUP93_CITY_RESULT failures=",failures);quit(1 if failures else 0)
