extends "res://../tools/check_b82_party_hud_perf.gd"
# ARCHIVED b93: audits the Launch Off flight / watch camera (bag flight phases); Fort Fight replaced Launch Off in b91 and the b93 hub refactor removed the dead flight path from arena_camera.gd; Shared-view framing is covered by check_b57_party_camera, check_fort_shared_aim and check_b93_party_night.
# Real humans/bags/physics queries on an isolated floor. CPU timings are not GPU/Deck claims.
var camera_rows: Array=[]
func vectors(points: Array) -> Array:
 return points.map(func(point):return [point.x,point.y,point.z])
func basis_values(t: Transform3D) -> Array:
 return [t.basis.x.x,t.basis.x.y,t.basis.x.z,t.basis.y.x,t.basis.y.y,t.basis.y.z,t.basis.z.x,t.basis.z.y,t.basis.z.z,t.origin.x,t.origin.y,t.origin.z]
func configure_case(label: String):
 var game: RefCounted=party._game_module().baseball()
 var phases: Array=["rally","rally"]
 var global_phase:="rally"
 if label.begins_with("mixed") or label=="far_mixed": phases=["landed" if label=="mixed_landed" else "flight","launch"];global_phase="launch"
 elif label=="flight": phases=["flight","flight"];global_phase="flight"
 elif label=="landed": phases=["landed","landed"];global_phase="result"
 party.state.longball.phase=global_phase
 for team in 2:
  game._team_row(team).phase=phases[team]
  var body: RigidBody3D=party.toybox().body(game.bag_id(team));body.freeze=true
  var travel:=Vector3(0,9,-14) if phases[team]=="flight" else Vector3(0,0,-24) if phases[team]=="landed" else Vector3.ZERO
  if label=="far_mixed" and team==0: travel=Vector3(0,12,-200)
  body.global_position=game.anchor(team)+travel
 for id in party.state.roster:
  var actor: Node3D=party._riders()[id];var row: Dictionary=party.state.roster[id]
  actor.global_position=game.anchor(game.team_of(id))+Vector3((int(row.batting_seat)-1)*1.4,-1.05,2)
  actor.velocity=Vector3.ZERO;row.eliminated=false
 party._prepare()
func view_case(count: int,label: String,view: String):
 var arena: Node=party._arena_camera
 arena.stop();party.set_camera_view(view);arena.sync()
 arena.frame(1.0/60.0)
 var points: Array=arena.frame_points()
 var row: Dictionary={"case":str(count)+"/"+label+"/"+view,"enabled":arena.enabled(),"flying":arena.launch_flight(),"watch":arena.launch_watch_only(),"points":vectors(points),"fallback":arena.fallback_reason,"coop_view":main.coop._party_view,"camera":basis_values(arena.camera.global_transform) if arena.enabled() else [],"locked":party.state.roster.keys().map(func(id):return party._riders()[id].party_locked)}
 camera_rows.append(row)
 var prefix: String=row.case
 check(arena.launch_flight()==(label!="rally"),prefix+" flight detection follows local teams")
 var watch: bool=label in ["flight","landed"] or count==1 and label!="rally"
 check(arena.launch_watch_only()==watch,prefix+" mixed-phase watch policy keeps active local batters")
 var expected: bool=view=="shared" and (count>1 or label!="rally")
 check(arena.enabled()==expected,prefix+" shared/split/readability policy preserved")
 if arena.enabled():
  var valid:=true
  var safe:=Rect2(Vector2.ZERO,root.get_visible_rect().size).grow(1)
  for point: Vector3 in points: valid=valid and not arena.camera.is_position_behind(point) and safe.has_point(arena.camera.unproject_position(point))
  check(valid,prefix+" every weighted rider/bag silhouette projects inside the viewport")
 if label in ["mixed_flight","mixed_landed","far_mixed"] and count==6:
  var active:=0;var locked:=0
  for id in party.state.roster:
   if game_team(id)==0: locked+=int(party._riders()[id].party_locked)
   else: active+=int(not party._riders()[id].party_locked)
  check(active==3 and locked==3,prefix+" own-team flight/landed lock leaves other team active")
 check(arena.walk_direction(Vector2(1,-.4)).is_equal_approx(Vector3(1,0,-.4).limit_length(1)),prefix+" fixed world heading retains movement mapping")
 if arena.enabled():
  measure(prefix+"/frame",func():arena.frame(1.0/60.0),120)
 measure(prefix+"/sync",func():arena.sync(),120)
func game_team(id: String) -> int: return party.team_of(id)
func obstruction_cases():
 var path: String="res://../build/b82-qa/camera/arena_camera.before.gd"
 if not ResourceLoader.exists(path): return
 configure_case("rally")
 var arena: Node=party._arena_camera
 var legacy: Node=load(path).new();legacy.name="LegacyArenaProof";party.add_child(legacy);legacy.start(party);legacy.set_physics_process(false)
 arena.stop();party._camera_view_override="shared";arena.sync();legacy.sync()
 var target: Vector3=main.me().global_position+Vector3.UP*1.4
 var sphere:=StaticBody3D.new();var shape:=CollisionShape3D.new();var ball:=SphereShape3D.new();ball.radius=1.2;shape.shape=ball;sphere.add_child(shape)
 sphere.position=arena.camera.global_position.lerp(target,.5);main.add_child(sphere)
 await physics_frame;await physics_frame
 arena._pitch_until=0;legacy._pitch_until=0;arena.frame();legacy.frame()
 check(arena.enabled() and legacy.enabled() and arena._pitch>45 and arena._pitch==legacy._pitch,"real obstructing scenery raises the same camera elevation")
 check(arena.camera.global_transform.is_equal_approx(legacy.camera.global_transform),"deduplicated occlusion rays preserve the unobstructed camera transform")
 var raised: float=arena._pitch
 sphere.free();await physics_frame;await physics_frame
 arena.frame();legacy.frame()
 check(arena._pitch==raised and legacy._pitch==raised,"cleared scenery retains the existing elevation hysteresis")
 arena._pitch_until=0;legacy._pitch_until=0;arena.frame();legacy.frame()
 check(arena._pitch==45 and legacy._pitch==45 and arena.camera.global_transform.is_equal_approx(legacy.camera.global_transform),"expired hysteresis returns both cameras to the original heading and fit")
 var ceiling:=StaticBody3D.new();var ceiling_shape:=CollisionShape3D.new();var box:=BoxShape3D.new();box.size=Vector3(2000,.4,2000);ceiling_shape.shape=box;ceiling.add_child(ceiling_shape)
 var high:=-INF
 for point: Vector3 in arena.frame_points(): high=maxf(high,point.y)
 ceiling.position=Vector3(0,high+.5,0);main.add_child(ceiling)
 await physics_frame;await physics_frame
 arena.frame();legacy.frame()
 check(arena.enabled() and not legacy.enabled(),"actual all-angle obstruction retains the explicit shared choice while the legacy view splits")
 ceiling.free();legacy.stop();legacy.free()
func first_person_cases():
 var arena: Node=party._arena_camera
 load("res://player/feel_prefs.gd").set_first_person(true)
 configure_case("rally");arena.stop();party.set_camera_view("shared");arena.sync()
 check(not arena.enabled(),"single human first-person rally retains the preferred rider camera")
 configure_case("mixed_flight");arena.stop();arena.sync()
 check(arena.enabled() and arena.launch_watch_only(),"single human first-person launch still gets a readable bag watch view")
 load("res://player/feel_prefs.gd").set_first_person(false)
func other_games(crew: Array):
 var path: String="res://../build/b82-qa/camera/arena_camera.before.gd"
 if not ResourceLoader.exists(path): return
 for kind in ["soccer"]: # b93: trail_sprint is unreachable (dropped from this loop)
  party.start_round(kind,"unity",{"format":"practice","participants":crew,"arena_camera":"shared"});party.state.phase="playing";party._prepare();freeze()
  var arena: Node=party._arena_camera;arena.set_physics_process(false);arena.stop();party.set_camera_view("shared");arena.sync()
  var legacy: Node=load(path).new();party.add_child(legacy);legacy.start(party);legacy.set_physics_process(false);legacy.sync();legacy.frame();arena.frame()
  check(arena.enabled() and legacy.enabled() and arena.frame_points()==legacy.frame_points() and arena.camera.global_transform.is_equal_approx(legacy.camera.global_transform),kind+" preserves the ordinary shared rider fit")
  measure(kind+"/6/legacy_frame",func():legacy.frame(),240)
  measure(kind+"/6/optimized_frame",func():arena.frame(),240)
  legacy.stop();legacy.free()
func compare_baseline():
 var path:=ProjectSettings.globalize_path("res://../build/b82-qa/camera/before-views.json")
 if not FileAccess.file_exists(path): return
 var before: Array=JSON.parse_string(FileAccess.get_file_as_string(path))
 var exact:=before.size()==camera_rows.size();var max_error:=0.0
 for index in mini(before.size(),camera_rows.size()):
  var old: Dictionary=before[index];var now: Dictionary=camera_rows[index]
  for key in ["case","enabled","flying","watch","fallback","coop_view","locked"]: exact=exact and old[key]==now[key]
  if old.points.size()!=now.points.size(): exact=false
  for point in mini(old.points.size(),now.points.size()):
   for axis in 3: max_error=maxf(max_error,absf(float(old.points[point][axis])-float(now.points[point][axis])))
  if old.camera.size()!=now.camera.size(): exact=false
  for component in mini(old.camera.size(),now.camera.size()): max_error=maxf(max_error,absf(float(old.camera[component])-float(now.camera[component])))
 check(exact and max_error<.0001,"all baseline policies, weighted points, input locks and actual camera transforms remain identical",{"exact":exact,"max_transform_error":max_error})
func run():
 for node in root.get_children(): node.process_mode=Node.PROCESS_MODE_DISABLED
 root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED;root.size=Vector2i(1280,800)
 load("res://player/feel_prefs.gd").set_first_person(false)
 fixture=load("res://../tools/party_bots_fixture.gd")
 for count in [1,6]:
  await setup(count)
  var crew: Array=[]
  for rider in main.local_riders(): crew.append({"type":"human","id":party._id(rider)})
  check(party.start_round("baseball","unity",{"format":"practice","participants":crew,"arena_camera":"shared"}),"real "+str(count)+" human Launch Off camera fixture")
  freeze();party.state.phase="playing";party._prepare();party._arena_camera.set_physics_process(false);await frames(2)
  for label in ["rally","mixed_flight","mixed_landed","flight","landed","far_mixed"]:
   configure_case(label)
   for view in ["shared","split"]: view_case(count,label,view)
  if "--baseline" not in OS.get_cmdline_user_args():
   if count==1: first_person_cases()
   else:
    await obstruction_cases()
    other_games(crew)
  await clear()
 var suffix: String="before" if "--baseline" in OS.get_cmdline_user_args() else "after"
 if suffix=="after": compare_baseline()
 var dir:=ProjectSettings.globalize_path("res://../build/b82-qa/camera/")
 FileAccess.open(dir+suffix+".json",FileAccess.WRITE).store_string(JSON.stringify(timings,"  "))
 FileAccess.open(dir+suffix+"-views.json",FileAccess.WRITE).store_string(JSON.stringify(camera_rows,"  "))
 print("ARENA_CAMERA82_RESULT checks=",checks," failures=",failures);quit(failures)
