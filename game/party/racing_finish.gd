extends Node
# A finisher has a camera and celebration of their own while others keep racing.
# No position/progress changes or extra viewport; split views mirror cam_xf as usual.
const FEEL=preload("res://player/feel_prefs.gd")
var game_ref: WeakRef
var rider_ref: WeakRef
var round_id:=-1
var elapsed:=0.0
var started:=false
var _saved_clip:=""
var _wave:=false

static func prepare(game: RefCounted,rider: Node,row: Dictionary):
 if float(row.get("finish",-1))<0:return
 var presenter: Node=rider.get_node_or_null("PartyRaceFinish")
 if presenter==null:
  presenter=load("res://party/racing_finish.gd").new()
  presenter.name="PartyRaceFinish";presenter.game_ref=weakref(game);presenter.rider_ref=weakref(rider)
  presenter.round_id=int(game.party.state.get("round",-1));rider.add_child(presenter)

static func apply_camera(rider: Node3D,dt: float) -> bool:
 var presenter: Node=rider.get_node_or_null("PartyRaceFinish")
 return presenter.camera(dt) if is_instance_valid(presenter) else false

func _valid() -> bool:
 var game: RefCounted=game_ref.get_ref() if game_ref else null
 var rider: Node=rider_ref.get_ref() if rider_ref else null
 return is_instance_valid(game) and is_instance_valid(game.party) and is_instance_valid(rider) and int(game.party.state.get("round",-2))==round_id and game.party.state.get("kind","")=="greenville_race" and float(game.party.state.get("roster",{}).get(game.party._id(rider),{}).get("finish",-1))>=0

func _process(dt: float):
 if not _valid():finish();return
 var rider: Node=rider_ref.get_ref()
 if not started:
  started=true;_saved_clip=str(rider.hold_clip)
  if not FEEL.reduce_motion():rider.celebrate(3.4)
  if rider.rider_anim and rider.rider_anim.has_animation("wave"):
   rider.hold_clip="wave";_wave=true
 elapsed+=maxf(0,dt)
 if elapsed>=3.4 and _wave:_restore_clip()

func _restore_clip():
 var rider: Node=rider_ref.get_ref() if rider_ref else null
 if is_instance_valid(rider) and _wave and rider.hold_clip=="wave":rider.hold_clip=_saved_clip
 _wave=false

func camera(dt: float) -> bool:
 if not _valid():return false
 var rider: Node3D=rider_ref.get_ref()
 preload("res://player/first_person_visual.gd").apply(rider,false)
 var focus:=rider.global_position+Vector3.UP*1.25
 var orbit:=0.0 if FEEL.reduce_motion() else sin(minf(elapsed,12.0)*.12)*.22
 var desired:=focus+Basis(Vector3.UP,rider.rotation.y+orbit)*Vector3(4.0,2.5,-6.5)
 var ray:=PhysicsRayQueryParameters3D.create(focus,desired,int(rider.collision_mask)|1,[rider.get_rid()])
 var hit:=rider.get_world_3d().direct_space_state.intersect_ray(ray)
 if not hit.is_empty():desired=hit.position+(focus-hit.position).normalized()*.4
 var target:=Transform3D(Basis.looking_at(focus-desired,Vector3.UP),desired)
 # Ease out of the driving view, then hold the racer rather than snapping back.
 rider.cam_xf=target if not rider.cam_xf.is_finite() or rider.cam_xf.origin.distance_squared_to(rider.global_position)>80*80 else rider.cam_xf.interpolate_with(target,1-exp(-maxf(0,dt)*2.4))
 rider.cam_fov=lerpf(rider.cam_fov,58.0,1-exp(-maxf(0,dt)*2.4))
 if is_instance_valid(rider.cam):rider.cam.global_transform=rider.cam_xf;rider.cam.fov=rider.cam_fov
 rider._cam_fresh=true
 rider._mouse_look=Vector2.ZERO
 return true

func finish():
 _restore_clip()
 var rider: Node=rider_ref.get_ref() if rider_ref else null
 if is_instance_valid(rider):rider._cam_fresh=true
 queue_free()

func _exit_tree():_restore_clip()
