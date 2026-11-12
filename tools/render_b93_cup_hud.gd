extends SceneTree
# b93 Cup HUD review driver (software renderer). Boots the real game, real coop
# split/shared views and the actual RaceDashboard, then FREEZES host rules and
# feeds synthetic state.racing / roster values for every presentation state.
# Visual evidence only: not gameplay, audio or frame-rate proof.
#   python3 tools/render_b93_cup_ui.py render_b93_cup_hud.gd build/b93/cup-ui/after/hud
#   ... -- --only=solo,split4 --sizes=1280x800
var host: Node
var party: Node
var game: RefCounted
var output:="/tmp/srs-b93-cup-hud"
var only: Array=[]
var sizes: Array=[Vector2i(1280,800),Vector2i(1920,1080)]
var report: Dictionary={"captures":[],"timings":[]}
const NAMES:=["River","Clover","Moss","Fern","Reedy","Sunny"]
const CASES:=[
 {"name":"solo","seats":1,"view":"split","states":["countdown3","countdown1","go","racing","roulette","powerup","powerdrop","sprintfull","sprinting","finallap","wrongway","incoming","finished","results","series"]},
 {"name":"shared2","seats":2,"view":"shared","states":["countdown1","racing","mixed","finished"]},
 {"name":"shared4","seats":4,"view":"shared","states":["racing","mixed"]},
 {"name":"split2","seats":2,"view":"split","states":["countdown1","racing","mixed","finished"]},
 {"name":"split3","seats":3,"view":"split","states":["racing","mixed"]},
 {"name":"split4","seats":4,"view":"split","states":["countdown1","racing","mixed","finished","results"]},
]
func _initialize():call_deferred("run")
func frames(count:=3):
 for i in count:await process_frame
func seconds(value: float):await create_timer(value).timeout
func dashboard() -> Control:return party._hud.get_node("RaceDashboard")
func refresh_cameras():
 for actor in host.local_riders():actor.reset_physics_interpolation();actor._cam_fresh=true;actor._follow_cam(1.0/60)
 party._arena_camera.sync();party._arena_camera.frame()
 if party._arena_camera.enabled():party._arena_camera.camera.make_current()
func capture(label: String):
 await frames(2);await RenderingServer.frame_post_draw
 var path:=output.path_join(label+".png")
 root.get_texture().get_image().save_png(path);report.captures.append(path);print("B93_HUD capture ",label)
func stage(base: float):
 var index:=0
 for id: String in party.state.roster:
  var actor: Node3D=party._riders().get(id)
  if not is_instance_valid(actor):continue
  var station:=base-index*6.0;var forward: Vector3=game.forward_at(station)
  actor.position=game.at_distance(station)+Vector3.UP*.08+forward.cross(Vector3.UP)*(index%2*2.4-1.2)
  actor.rotation.y=atan2(-forward.x,-forward.z);actor.speed=15.5-index*.6;actor.velocity=forward*actor.speed
  var row: Dictionary=party.state.roster[id];game._sync_progress(row,station);row.last=[actor.position.x,actor.position.y,actor.position.z]
  row.race.place=index+1;row.finish=-1.0;row.item="";row.boost=0.0;row.shield=0.0;row.race.wrongway=0.0;row.race.offtrack=0.0;row.race.lap_times=[];row.race.feedback={}
  actor.motion_hint=Vector2(0,1.0);actor.race_power={"speed":1+index%3,"sprint":index%2+1,"jump":2-index%3};actor.race_sprint=.35+.1*index
  actor.reset_physics_interpolation();index+=1
 party.state.racing.shots=[];party.state.racing.finished_at=-1.0
func local_rows() -> Array:
 return host.local_riders().map(func(actor):return party.state.roster[party._id(actor)])
func apply_state(state_name: String):
 var s: Dictionary=party.state;var rows:=local_rows();var actors: Array=host.local_riders()
 s.phase="playing";s.elapsed=47.3;party._clock=47.3;s.remaining=113.0
 stage(game.length*.42)
 match state_name:
  "countdown3","countdown1":
   stage(0.0);s.phase="countdown";s.countdown=2.7 if state_name=="countdown3" else .6;s.elapsed=0.0
  "go":stage(2.0);s.elapsed=.45
  "racing":
   rows[0].item="confetti"
   if rows.size()>1:rows[1].item="confetti"
  "roulette":
   rows[0].item="";await frames(3);rows[0].item="bubble";dashboard()._process(0);await seconds(.35)
  "powerup":
   actors[0].race_power={"speed":2,"sprint":1,"jump":2};await frames(3);dashboard()._process(0)
   actors[0].race_power={"speed":3,"sprint":1,"jump":2};dashboard()._process(0);await seconds(.12)
  "powerdrop":
   actors[0].race_power={"speed":3,"sprint":2,"jump":2};await frames(3);dashboard()._process(0)
   actors[0].race_power={"speed":3,"sprint":1,"jump":2};dashboard()._process(0);await seconds(.15)
  "sprintfull":actors[0].race_sprint=1.0
  "sprinting":
   var kart:=load("res://party/racing_kart.gd");actors[0].race_sprint=.55;actors[0].motion_hint=Vector2(0,1.0+kart.HINT_SPRINT*kart.HINT_STEP)
  "finallap":
   var laps: int=int(party.state.racing.laps);var station: float=game.length*(laps-1+.05);stage(station);rows=local_rows()
   rows[0].race.lap_times=[]
   for i in laps-2:rows[0].race.lap_times.append(39.0+i)
   await frames(3);rows[0].race.lap_times.append(38.4);dashboard()._process(0);await seconds(.4)
  "wrongway":rows[0].race.wrongway=1.4
  "incoming":
   var actor: Node3D=actors[0];var forward: Vector3=-actor.global_basis.z
   s.racing.shots=[{"id":1,"kind":"confetti","owner":party.state.roster.keys().back(),"at":actor.global_position-forward*9+Vector3.UP*.5,"forward":forward,"age":.5,"life":3.0,"target":party._id(actor),"windup":.35}]
  "mixed":
   rows[0].item="jetpack";actors[0].race_sprint=.2
   if rows.size()>1:rows[1].race.wrongway=1.4
   if rows.size()>2:rows[2].item="bubble";actors[2].race_sprint=1.0
   if rows.size()>3:
    var final_lap: int=int(s.racing.laps)-1;rows[3].race.lap_times=[]
    for i in final_lap:rows[3].race.lap_times.append(39.9+i)
    game._sync_progress(rows[3],float(game.length)*(final_lap+.02))
  "finished":
   s.elapsed=81.6;rows[0].finish=79.4;rows[0].race.place=1;rows[0].race.lap_times=[40.1,39.3];s.racing.finished_at=79.4;s.remaining=21.0
   var others:=0
   for id: String in s.roster:
    var row: Dictionary=s.roster[id]
    if row==rows[0]:continue
    others+=1;row.race.place=others+1;row.race.lap_times=[42.0]
    if others==1:row.finish=80.9;row.race.lap_times=[41.0,39.9]
  "results","series":
   var order: Array=s.roster.keys();var time:=79.4
   for id: String in order:
    s.roster[id].finish=time;s.roster[id].race.lap_times=[time*.51,time*.49];time+=1.7
   if state_name=="series":
    s.stage_number=3
    if s.has("race_series"):
     s.race_series.events=[]
     for course in ["unity","downtown"]:
      var points: Dictionary={};var ranked: Array=order.duplicate();ranked.shuffle()
      for i in ranked.size():points[ranked[i]]=[12,9,7,5,3,1][i];party.scores[ranked[i]]=int(party.scores.get(ranked[i],0))+points[ranked[i]]
      s.race_series.events.append({"course":course,"name":course,"ranking":ranked,"points":points})
   party._finish();await seconds(1.2)
 dashboard()._process(0.016);refresh_cameras()
func boot_case(entry: Dictionary,size: Vector2i):
 party.stop_round();host.coop.leave_all();await frames(4)
 root.size=size;DisplayServer.window_set_size(size);await frames(3)
 for index in range(1,int(entry.seats)):host.coop.join(80+index,0)
 await frames(3)
 var crew: Array=[]
 for actor in host.local_riders():crew.append({"type":"human","id":party._id(actor),"vehicle":["bike","bmx","scooter","skates"][crew.size()%4],"name":NAMES[crew.size()]})
 while crew.size()<6:crew.append({"type":"bot","difficulty":"normal","vehicle":["ebike","cart","longboard"][crew.size()%3],"name":NAMES[crew.size()]})
 party._camera_view_override=entry.view
 var ok: bool=party.start_round("greenville_race","unity",{"format":"racing","arena_camera":entry.view,"participants":crew})
 if not ok:push_error("start_round failed");return false
 for i in crew.size():
  var id: String=party.state.roster.keys()[i];party.state.roster[id].name=NAMES[i]
 game=party._game_module();var world: Node=host.get_node("World")
 var start: Vector3=game.at_distance(game.length*.42);var began:=Time.get_ticks_msec()
 while Time.get_ticks_msec()-began<9000:
  world.terrain.stream(Vector2(start.x,start.z));world.stream([Vector2(start.x,start.z)],2);await frames()
  if Time.get_ticks_msec()-began>800 and world.ring_progress(Vector2(start.x,start.z),100,true)>.999:break
 party.state.phase="playing";party._prepare()
 party.set_physics_process(false)
 if is_instance_valid(party._bots):
  party._bots.set_physics_process(false)
  for bot in party._bots.actors.values():bot.set_physics_process(false)
 for actor in host.local_riders():actor.set_physics_process(false)
 return true
func run():
 for arg: String in OS.get_cmdline_user_args():
  if arg.begins_with("--out="):output=arg.trim_prefix("--out=")
  elif arg.begins_with("--only="):only=Array(arg.trim_prefix("--only=").split(","))
  elif arg.begins_with("--sizes="):
   sizes=[]
   for text in arg.trim_prefix("--sizes=").split(","):sizes.append(Vector2i(int(text.get_slice("x",0)),int(text.get_slice("x",1))))
 if DisplayServer.get_name()=="headless" or not OS.get_environment("XDG_DATA_HOME").begins_with("/tmp/"):quit(64);return
 DirAccess.make_dir_recursive_absolute(output)
 load("res://world/env.gd").save_quality("Medium");load("res://player/feel_prefs.gd").set_first_person(false);load("res://ui/input_prompts.gd").last_device="pad"
 root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
 host=load("res://main.tscn").instantiate();root.add_child(host);current_scene=host;await frames(4);host.begin_party()
 await host.launch_party("greenville_race","unity",{"format":"practice","participants":[{"type":"human","id":"1"},{"type":"bot"}]})
 if host.menus.title_ui:host.menus.hide_title()
 if host.cutscenes:host.cutscenes.set_process(false)
 root.disable_3d=false;party=host.competitive_party()
 for size: Vector2i in sizes:
  for entry: Dictionary in CASES:
   if not only.is_empty() and entry.name not in only:continue
   if size.x>1280 and entry.name in ["shared2","split3"]:continue
   if not await boot_case(entry,size):continue
   for state_name: String in entry.states:
    if size.x>1280 and state_name in ["countdown3","go","incoming","roulette","powerdrop","sprintfull"]:continue
    var began:=Time.get_ticks_usec()
    await apply_state(state_name);await frames(3)
    await capture("%s-%s-%dx%d"%[entry.name,state_name,size.x,size.y])
    report.timings.append({"case":entry.name,"state":state_name,"ms":(Time.get_ticks_usec()-began)/1000.0})
 FileAccess.open(output.path_join("report.json"),FileAccess.WRITE).store_string(JSON.stringify(report,"\t"))
 party.stop_round();host.coop.leave_all();await frames(4);host.queue_free();await frames(10)
 print("B93_HUD_RESULT captures=",report.captures.size());quit(0)
