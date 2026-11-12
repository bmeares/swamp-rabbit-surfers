extends Node
# A finisher keeps riding: a victory lap at cruise pace on the shared line
# follower, celebrating, ghosted (no rider collision, translucent, flag over the
# head) and filmed from an orbiting front three-quarter camera. Placings and
# progress are untouched: the host stops scoring a rider once it has finished.
const FEEL=preload("res://player/feel_prefs.gd")
const DRIVER=preload("res://party/racing_driver.gd")
const GHOST_ALPHA:=.45
const GHOST_TINT:=Color(.82,.9,1.0,.62)
const CAMERA_BLEND:=1.8         # seconds to swing from the chase view to the front
const CAMERA_OFFSET:=Vector3(4.2,2.3,-6.6)
const CAMERA_FOV:=58.0
const WAVE_SECONDS:=3.4
var game_ref: WeakRef
var rider_ref: WeakRef
var round_id:=-1
var elapsed:=0.0
var started:=false
var cursor:=NAN
var laps_driven:=0.0
var _saved_clip:=""
var _wave:=false
var _controls: Dictionary={}
var _memory: Dictionary={}
var _ghosted: Array[GeometryInstance3D]=[]
var _ghost_check:=0.0
var _excepted: Array[WeakRef]=[]
var _flag: Node3D
var _cam_yaw:=NAN

static var _overlay: StandardMaterial3D
static func _ghost_overlay() -> StandardMaterial3D:
 if _overlay==null:
  _overlay=StandardMaterial3D.new();_overlay.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
  _overlay.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA;_overlay.albedo_color=GHOST_TINT
  _overlay.no_depth_test=false;_overlay.render_priority=1
 return _overlay

static func prepare(game: RefCounted,rider: Node,row: Dictionary):
 if float(row.get("finish",-1))<0:return
 var presenter: Node=rider.get_node_or_null("PartyRaceFinish")
 if presenter==null:
  presenter=load("res://party/racing_finish.gd").new()
  presenter.name="PartyRaceFinish";presenter.game_ref=weakref(game);presenter.rider_ref=weakref(rider)
  presenter.round_id=int(game.party.state.get("round",-1));rider.add_child(presenter)
 presenter._ghost_riders(game)

static func apply_camera(rider: Node3D,dt: float) -> bool:
 var presenter: Node=rider.get_node_or_null("PartyRaceFinish")
 return presenter.camera(dt) if is_instance_valid(presenter) else false

## Player._drive hook (owner only): victory-lap controls replace the inputs.
static func autopilot(rider: Node3D,drive: Dictionary,throttle: float,steer: float,dt: float) -> Dictionary:
 var presenter: Node=rider.get_node_or_null("PartyRaceFinish")
 if not is_instance_valid(presenter) or not presenter._valid():return {}
 return presenter.controls(drive,throttle,steer,dt)

func _valid() -> bool:
 var game: RefCounted=game_ref.get_ref() if game_ref else null
 var rider: Node=rider_ref.get_ref() if rider_ref else null
 return is_instance_valid(game) and is_instance_valid(game.party) and is_instance_valid(rider) and int(game.party.state.get("round",-2))==round_id and game.party.state.get("kind","")=="greenville_race" and float(game.party.state.get("roster",{}).get(game.party._id(rider),{}).get("finish",-1))>=0

func controls(drive: Dictionary,_throttle: float,_steer: float,_dt: float) -> Dictionary:
 var game: RefCounted=game_ref.get_ref();var rider: Node3D=rider_ref.get_ref()
 if game.line.is_empty():return {}
 if is_nan(cursor):
  var row: Dictionary=game.party.state.roster.get(game.party._id(rider),{})
  cursor=float(row.get("race",{}).get("cursor",0.0))
 var projected: Dictionary=game._projection(rider.global_position,cursor,maxf(30.0,game.width*3.0))
 if not projected.is_empty():
  laps_driven+=maxf(0.0,float(projected.distance)-cursor)/maxf(1.0,game.length)
  cursor=maxf(cursor,float(projected.distance)) if float(projected.distance)>cursor-20.0 else cursor
 if not _memory.has("seed"):_memory.seed=0.0
 var skill: Dictionary=DRIVER.skill("victory")
 DRIVER.drive(game,rider,cursor,skill,float(rider.party_stats.get("speed",16.0)),_controls,_memory)
 var forward:=float(_controls.get("move_forward",0))-float(_controls.get("move_back",0))
 var steer:=float(_controls.get("move_left",0))-float(_controls.get("move_right",0))
 return {"drive":drive,"throttle":forward,"steer":steer,"guided":true}

func _process(dt: float):
 if not _valid():finish();return
 var rider: Node=rider_ref.get_ref()
 if not started:
  started=true;_saved_clip=str(rider.hold_clip)
  if not FEEL.reduce_motion():rider.celebrate(WAVE_SECONDS)
  if rider.rider_anim and rider.rider_anim.has_animation("wave"):
   rider.hold_clip="wave";_wave=true
  _make_flag(rider)
 elapsed+=maxf(0,dt)
 if elapsed>=WAVE_SECONDS and _wave:_restore_clip()
 _ghost_check-=dt
 if _ghost_check<=0.0:_ghost_check=.5;_ghost_visuals(rider)
 if is_instance_valid(_flag):_flag.rotation.y=sin(elapsed*3.0)*.25

## Ghost: every other rider ignores this body, on every peer, both ways.
func _ghost_riders(game: RefCounted):
 var rider: Node=rider_ref.get_ref() if rider_ref else null
 if not rider is CollisionObject3D:return
 rider.collision_layer=0
 for other: Node in game._field().values(): # the hub's per-tick snapshot: this runs every tick per finisher
  if other==rider or not other is CollisionObject3D:continue
  var known:=false
  for ref: WeakRef in _excepted:
   if ref.get_ref()==other:known=true;break
  if known:continue
  rider.add_collision_exception_with(other);other.add_collision_exception_with(rider);_excepted.append(weakref(other))

func _ghost_visuals(rider: Node):
 for mesh: Node in rider.find_children("*","GeometryInstance3D",true,false):
  if mesh in _ghosted or (is_instance_valid(_flag) and _flag.is_ancestor_of(mesh)):continue
  if mesh is GeometryInstance3D and mesh.transparency<GHOST_ALPHA:
   # transparency works on Forward+/Mobile; the overlay pass is what the
   # Compatibility (web) renderer shows: a pale, washed-out ghost.
   mesh.transparency=GHOST_ALPHA;mesh.material_overlay=_ghost_overlay();_ghosted.append(mesh)

func _make_flag(rider: Node):
 if is_instance_valid(_flag) or not rider is Node3D:return
 _flag=Node3D.new();_flag.name="FinishedFlag";_flag.position=Vector3(0,2.45,0)
 var pole:=MeshInstance3D.new();var stick:=CylinderMesh.new();stick.top_radius=.025;stick.bottom_radius=.025;stick.height=.9;pole.mesh=stick;pole.position=Vector3(0,-.2,0)
 var dark:=StandardMaterial3D.new();dark.albedo_color=Color("1d2b33");dark.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED;dark.cull_mode=BaseMaterial3D.CULL_DISABLED;pole.material_override=dark;_flag.add_child(pole)
 var white:=StandardMaterial3D.new();white.albedo_color=Color("fff7e4");white.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED;white.cull_mode=BaseMaterial3D.CULL_DISABLED
 var square:=QuadMesh.new();square.size=Vector2(.14,.14)
 for x in 4:
  for y in 3:
   var cell:=MeshInstance3D.new();cell.mesh=square;cell.material_override=white if (x+y)%2==0 else dark
   cell.position=Vector3(.07+x*.14,.13-y*.14,0);_flag.add_child(cell)
 var word:=Label3D.new();word.text="FINISHED";word.font_size=40;word.pixel_size=.006;word.outline_size=10;word.modulate=Color("fff2c4");word.outline_modulate=Color("1d2b33");word.billboard=BaseMaterial3D.BILLBOARD_ENABLED;word.position=Vector3(0,-.32,0);_flag.add_child(word)
 rider.add_child(_flag)

func _restore_clip():
 var rider: Node=rider_ref.get_ref() if rider_ref else null
 if is_instance_valid(rider) and _wave and rider.hold_clip=="wave":rider.hold_clip=_saved_clip
 _wave=false

func camera(dt: float) -> bool:
 if not _valid():return false
 var rider: Node3D=rider_ref.get_ref()
 preload("res://player/first_person_visual.gd").apply(rider,false)
 var focus:=rider.global_position+Vector3.UP*1.25
 # Swing from behind the rider round to a front three-quarter view, then a
 # slow orbit; the rig is rebuilt from the rider each frame so it never lags.
 var swing:=clampf(elapsed/CAMERA_BLEND,0,1);swing=swing*swing*(3.0-2.0*swing)
 var orbit:=0.0 if FEEL.reduce_motion() else sin(minf(elapsed,40.0)*.15)*.28
 var behind:=Vector3(0,2.6,6.2)
 var offset:=behind.lerp(CAMERA_OFFSET,swing)
 if is_nan(_cam_yaw):_cam_yaw=rider.rotation.y
 _cam_yaw=lerp_angle(_cam_yaw,rider.rotation.y,1.0-exp(-maxf(0,dt)*3.0))
 var desired:=focus+Basis(Vector3.UP,_cam_yaw+orbit*swing)*offset
 # World geometry and the storefront camera blockers (never inside a shell).
 var ray:=PhysicsRayQueryParameters3D.create(focus,desired,1|preload("res://party/race_track.gd").CAMERA_LAYER,[rider.get_rid()])
 var hit:=rider.get_world_3d().direct_space_state.intersect_ray(ray)
 if not hit.is_empty():desired=hit.position+(focus-hit.position).normalized()*.4
 rider.cam_xf=Transform3D(Basis.looking_at(focus-desired,Vector3.UP),desired)
 rider.cam_fov=lerpf(rider.cam_fov,CAMERA_FOV,1-exp(-maxf(0,dt)*2.4))
 if is_instance_valid(rider.cam):rider.cam.global_transform=rider.cam_xf;rider.cam.fov=rider.cam_fov
 rider._cam_fresh=true
 rider._mouse_look=Vector2.ZERO
 return true

func finish():
 _restore_clip()
 var rider: Node=rider_ref.get_ref() if rider_ref else null
 for mesh in _ghosted:
  if is_instance_valid(mesh):mesh.transparency=0.0;mesh.material_overlay=null
 _ghosted.clear()
 if is_instance_valid(rider):
  for ref: WeakRef in _excepted:
   var other: Node=ref.get_ref()
   if is_instance_valid(other):rider.remove_collision_exception_with(other);other.remove_collision_exception_with(rider)
  rider._cam_fresh=true
 _excepted.clear()
 if is_instance_valid(_flag):_flag.queue_free()
 queue_free()

func _exit_tree():
 _restore_clip()
 for mesh in _ghosted:
  if is_instance_valid(mesh):mesh.transparency=0.0;mesh.material_overlay=null
