extends Node3D
# Snapshot-driven confetti and winner badges; no rider pose, physics or network changes.
const FEEL=preload("res://player/feel_prefs.gd")
const LABELS=preload("res://party/participant_labels.gd")
const DURATION:=2.8
const MAX_CONFETTI:=48
var party: Node
var _round: int=-1
var _elapsed:=0.0
var _bits: MultiMeshInstance3D
var _badges: Dictionary={}
var _origins: Array[Vector3]=[]
var _calm:=false
var _poses: Array=[]

func _process(dt: float):
 if not is_instance_valid(party): return
 if is_instance_valid(party.get("_replay")) and party._replay.active():
  clear();_round=-1;return
 var state: Dictionary=party.state
 if state.get("phase","")!="results" or (state.get("kind","") in ["trail_sprint","soccer","baseball","market_relay"] and not state.get("cup_complete",false)):
  clear()
  _round=-1
  return
 if int(state.get("round",0))!=_round:
  _round=int(state.get("round",0))
  celebrate(winners(),party._riders(),bool(state.get("cup_complete",false)),FEEL.reduce_motion())
 if _badges.is_empty(): return
 _elapsed+=dt
 var riders: Dictionary=party._riders()
 for id in _badges:
  var rider: Node3D=riders.get(id)
  if is_instance_valid(rider):
   _badges[id].global_position=rider.global_position+Vector3.UP*(3.0+(0.12*sin(_elapsed*5) if not _calm and _elapsed<DURATION else 0.0))
 if not is_instance_valid(_bits): return
 if _elapsed>=DURATION:
  _bits.free(); _bits=null
  return
 for i in _bits.multimesh.instance_count:
  var angle:=float(i)*2.39996
  var t:=_elapsed/DURATION
  var center: Vector3=_origins[i%_origins.size()]
  var spread:=0.5+2.8*t
  var at:=center+Vector3(cos(angle)*spread,2.2+3.0*sin(t*PI)-1.1*t,sin(angle)*spread)
  var basis:=Basis.from_euler(Vector3(angle+t*8,angle+t*5,t*9)).scaled(Vector3.ONE*(1.0-t*0.7))
  _bits.multimesh.set_instance_transform(i,Transform3D(basis,at))

func winners() -> Array:
 var out: Array=[]
 var ranked: Array=party._result_ranking()
 for i in ranked.size():
  if party._result_place(i)>1: break
  out.append(ranked[i])
 return out

func celebrate(ids: Array, riders: Dictionary, cup: bool, calm: bool):
 clear()
 _elapsed=0.0
 _calm=calm
 for id in ids.slice(0,6):
  var rider: Node3D=riders.get(id)
  if not is_instance_valid(rider): continue
  _origins.append(rider.global_position)
  var source: Variant=rider.get("visual")
  if not calm and source is Node3D and is_instance_valid(source):
   var bonk: Node=preload("res://party/physical_ragdoll.gd").find_pose(rider)
   if bonk and bonk.has_method("finish"): bonk.finish()
   var pose:=preload("res://party/victory_pose.gd").new()
   add_child(pose)
   pose.begin(source,rider,int(party.state.get("round",0))+_origins.size())
   _poses.append(pose)
  var badge:=Label3D.new()
  badge.text="★ CHAMPION ★" if cup else "★ WINNER ★"
  badge.font_size=48
  badge.pixel_size=0.0008
  badge.fixed_size=true
  badge.outline_size=12
  badge.modulate=Color("f4ce89")
  badge.outline_modulate=Color("17231f")
  badge.billboard=BaseMaterial3D.BILLBOARD_ENABLED
  badge.visibility_range_end=180
  badge.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
  add_child(badge)
  badge.global_position=rider.global_position+Vector3.UP*3.0
  _badges[id]=badge
 if calm or _origins.is_empty(): return
 _bits=MultiMeshInstance3D.new()
 _bits.name="VictoryConfetti"
 var multimesh:=MultiMesh.new()
 multimesh.transform_format=MultiMesh.TRANSFORM_3D
 multimesh.use_colors=true
 var mesh:=BoxMesh.new()
 mesh.size=Vector3(0.12,0.04,0.2)
 var material:=StandardMaterial3D.new()
 material.vertex_color_use_as_albedo=true
 material.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
 mesh.material=material
 multimesh.mesh=mesh
 multimesh.instance_count=MAX_CONFETTI if cup else MAX_CONFETTI/2
 _bits.multimesh=multimesh
 _bits.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
 add_child(_bits)
 for i in multimesh.instance_count:
  multimesh.set_instance_color(i,LABELS.COLORS[i%LABELS.COLORS.size()])
  multimesh.set_instance_transform(i,Transform3D(Basis.IDENTITY,_origins[i%_origins.size()]+Vector3.UP*2.2))

func clear():
 for pose in _poses:
  if is_instance_valid(pose): pose.free()
 _poses.clear()
 for badge in _badges.values():
  if is_instance_valid(badge): badge.free()
 _badges.clear()
 _origins.clear()
 if is_instance_valid(_bits): _bits.free()
 _bits=null
