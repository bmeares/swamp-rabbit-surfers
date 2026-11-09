extends Node
# A temporary road-following assist on the existing owned CharacterBody3D.
# Only real collision movement earns race distance; no transform translation,
# gate awards, collision exceptions, Story flight or owner-changing RPCs.
const ITEMS=preload("res://party/racing_items.gd")
const FLAME=preload("res://party/racing_boost_flame.gd")
const PHYSICAL=preload("res://party/physical_ragdoll.gd")
const FIRST_PERSON=preload("res://player/first_person_visual.gd")
const TOP:=30.0
const LATERAL:=52.0
const TURN:=2.6
const HANDOFF:=.55
var game_ref: WeakRef
var rider_ref: WeakRef
var round_id:=-1
var _seen_elapsed:=-1.0
var _prediction:=0.0
var _sequence:=-1
var _age:=0.0
var _blocked:=0.0
var _cancelled:=-1
var _pack: BoneAttachment3D
var _pack_meshes: Array[MeshInstance3D]=[]

func setup(game: RefCounted,rider: Node3D):
 game_ref=weakref(game);rider_ref=weakref(rider);round_id=int(game.party.state.get("round",-1))
 process_mode=Node.PROCESS_MODE_ALWAYS

func _row() -> Dictionary:
 var game: RefCounted=game_ref.get_ref() if game_ref else null
 var rider: Node3D=rider_ref.get_ref() if rider_ref else null
 if not is_instance_valid(game) or not is_instance_valid(rider) or game.party.state.get("kind","")!="greenville_race" or int(game.party.state.get("round",-2))!=round_id:return {}
 return game.party.state.get("roster",{}).get(game.party._id(rider),{})

func _now() -> float:
 var game: RefCounted=game_ref.get_ref() if game_ref else null
 return float(game.party.state.get("elapsed",0))+minf(_prediction,.2) if is_instance_valid(game) else INF

func _clear_visual():
 if is_instance_valid(_pack):
  if _pack.get_parent():_pack.get_parent().remove_child(_pack)
  _pack.queue_free()
 _pack=null;_pack_meshes.clear()

static func render_skeleton(rider: Node3D) -> Skeleton3D:
 var physical: Node=PHYSICAL.find_pose(rider)
 if is_instance_valid(physical) and physical.get_script()==PHYSICAL and not physical.finished and is_instance_valid(physical.copy):
  # Both skin LODs use the same solved pose. One pack on the first render
  # skeleton remains visible across their mesh-distance switch, without a
  # duplicate pack or an attachment on the hidden animation/muscle source.
  for rig: Dictionary in physical.rig_maps:
   var sk: Skeleton3D=rig.skeleton
   if is_instance_valid(sk) and sk.find_bone("spine")>=0:return sk
 return rider.get("rider_skel")

func _sync_pack_layers(rider: Node3D):
 var layer:=FIRST_PERSON.head_layer(rider) if is_instance_valid(rider.visual) and rider.visual.get_meta("first_person_active",false) else 1
 if layer==0:layer=1
 for mesh in _pack_meshes:
  if is_instance_valid(mesh):mesh.layers=layer

func _process(dt: float):
 var row:=_row()
 if row.is_empty():_clear_visual();queue_free();return
 var game: RefCounted=game_ref.get_ref();var rider: Node3D=rider_ref.get_ref()
 var elapsed:=float(game.party.state.get("elapsed",0))
 if not is_equal_approx(elapsed,_seen_elapsed):_seen_elapsed=elapsed;_prediction=0.0
 elif not get_tree().paused and game.party.state.get("phase","")=="playing":_prediction+=maxf(0,dt)
 var sequence:=int(row.get("race",{}).get("jetpack_seq",0))
 if sequence!=_sequence:_sequence=sequence;_age=0.0;_blocked=0.0
 if not get_tree().paused and not game.party.state.get("circuit_paused",false):_age+=maxf(0,dt)
 var active: bool=ITEMS.active(row,_now()) and game.party.state.get("phase","")=="playing" and _age<=ITEMS.JET_SECONDS+.2
 if not active:
  if is_instance_valid(_pack):_clear_visual()
  return
 var skeleton:=render_skeleton(rider)
 if is_instance_valid(_pack) and _pack.get_parent()==skeleton:_sync_pack_layers(rider);return
 _clear_visual()
 var path:="res://assets/v2/vehicles/jetpack.glb"
 if not is_instance_valid(skeleton) or skeleton.find_bone("spine")<0 or not ResourceLoader.exists(path):return
 _pack=BoneAttachment3D.new();_pack.name="RaceJetpack";_pack.bone_name="spine";skeleton.add_child(_pack)
 var model: Node3D=load(path).instantiate();model.name="JetpackModel"
 model.transform=skeleton.get_bone_global_rest(skeleton.find_bone("spine")).affine_inverse()*Transform3D(Basis.IDENTITY,Vector3(0,1.12,.26));_pack.add_child(model)
 var flames:=FLAME.new();flames.name="JetpackThrust";model.add_child(flames)
 for mesh: MeshInstance3D in model.find_children("*","MeshInstance3D",true,false):_pack_meshes.append(mesh)
 _sync_pack_layers(rider)

func controls(base: Dictionary,throttle: float,steer: float,dt: float) -> Dictionary:
 var row:=_row()
 if row.is_empty():return {}
 var game: RefCounted=game_ref.get_ref();var rider: Node3D=rider_ref.get_ref()
 var now:=_now();var sequence:=int(row.get("race",{}).get("jetpack_seq",0))
 if not ITEMS.active(row,now) or sequence==_cancelled or game.party.state.get("phase","")!="playing" or game.party.state.get("circuit_paused",false) or get_tree().paused or _age>ITEMS.JET_SECONDS+.2:return {}
 var projected: Dictionary=game._projection(rider.global_position,float(row.race.cursor),maxf(30,game.width*3))
 if projected.is_empty() or float(projected.gap)>game.width*.5-1 or rider.global_position.y<float(projected.at.y)-1.5 or rider.global_position.y>float(projected.at.y)+4:
  _cancelled=sequence;return {}
 var planar:=Vector2(rider.velocity.x,rider.velocity.z).length()
 _blocked=_blocked+dt if absf(rider.speed)>6 and planar<1.0 else 0.0
 if _blocked>.3:_cancelled=sequence;return {}
 var remaining:=float(row.race.jetpack_until)-now
 var blend:=minf(clampf((now-float(row.race.jetpack_start))/.28,0,1),clampf(remaining/HANDOFF,0,1))
 var cursor:=float(projected.distance);var desired_speed:=TOP
 for ahead: float in [0,5,11,18,27]:
  var station:=cursor+ahead
  var curvature:=absf(game.forward_at(station-3).signed_angle_to(game.forward_at(station+3),Vector3.UP))/6.0
  var corner:=sqrt(LATERAL/maxf(curvature,.001))
  desired_speed=minf(desired_speed,sqrt(corner*corner+2*42*maxf(0,ahead-5)))
 var goal: Vector3=game.at_distance(cursor+clampf(5+absf(rider.speed)*.22,7,12))
 var delta:=goal-rider.global_position;delta.y=0
 var error:=wrapf(atan2(-delta.x,-delta.z)-rider.rotation.y,-PI,PI)
 if absf(error)>.65:desired_speed=minf(desired_speed,13.0)
 rider.rotation.y+=clampf(error,-TURN*dt,TURN*dt)*blend
 var assisted:=(-.75 if absf(rider.speed)>desired_speed+.6 else desired_speed/TOP)
 var drive:=base.duplicate();drive.speed=lerpf(float(base.speed),TOP,blend);drive.accel=lerpf(float(base.accel),36.0,blend)
 return {"drive":drive,"throttle":lerpf(throttle,assisted,blend),"steer":steer*(1-blend),"guided":true,"blend":blend,"target_speed":desired_speed}

func _exit_tree():_clear_visual()
