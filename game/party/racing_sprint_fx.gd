extends Node3D
# Sprint / start-turbo presentation on every peer: the shared jetpack fire mesh
# behind the rider, a short cue when a sprint or rocket start fires, and pooled
# speed streaks. No particles or lights. The owner reads its kart; remote copies
# decode Player.motion_hint.y.
const KART=preload("res://party/racing_kart.gd")
const FLAME=preload("res://party/racing_boost_flame.gd")
const FEEL=preload("res://player/feel_prefs.gd")
const STREAKS:=8
var rider_ref: WeakRef
var game_ref: WeakRef
var code:=0
var _flame: Node3D
var _streaks: MultiMeshInstance3D
var _time:=0.0
var cues: Dictionary={"sprint":0,"turbo":0}
static var _streak_material: StandardMaterial3D

func setup(game: RefCounted,rider: Node3D):
 game_ref=weakref(game);rider_ref=weakref(rider);name="PartyRaceSprintFx"
 _flame=FLAME.new();_flame.name="SprintFlame";_flame.position=Vector3(0,.55,.48);_flame.rotation.x=-PI/2;_flame.visible=false;add_child(_flame)
 if _streak_material==null:
  _streak_material=StandardMaterial3D.new();_streak_material.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
  _streak_material.albedo_color=Color(1,1,1,.45);_streak_material.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
 var batch:=MultiMesh.new();batch.transform_format=MultiMesh.TRANSFORM_3D
 var line:=BoxMesh.new();line.size=Vector3(.03,.03,1.6);batch.mesh=line;batch.instance_count=STREAKS
 _streaks=MultiMeshInstance3D.new();_streaks.name="SprintStreaks";_streaks.multimesh=batch;_streaks.material_override=_streak_material
 _streaks.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;_streaks.visible=false;add_child(_streaks)

func _process(dt: float):
 var rider: Node3D=rider_ref.get_ref() if rider_ref else null
 if not is_instance_valid(rider):queue_free();return
 _time+=clampf(dt,0,.1)
 var before:=code
 var kart: RefCounted=rider.get("race_kart")
 # Only a rider that is racing has a sprint to show (Story reuses the same body).
 var stats: Variant=rider.get("party_stats")
 if not (stats is Dictionary and stats.get("racing",false)):code=0
 else:code=int(kart.hint_code()) if _owned(rider) and kart!=null else KART.code_of(float(rider.motion_hint.y))
 if code==KART.HINT_TURBO and before!=KART.HINT_TURBO:_cue("party_drift_boost",rider,-2.0);cues.turbo+=1
 elif code==KART.HINT_SPRINT and before==0:_cue("party_race_boost",rider,-8.0);cues.sprint+=1
 _flame.visible=code!=0
 var power: Dictionary=rider.get("race_power") if rider.get("race_power") is Dictionary else {}
 _flame.scale=Vector3.ONE*(1.0+.15*float(power.get("sprint",0)))
 _streaks.visible=code!=0 and not FEEL.reduce_motion()
 if not _streaks.visible:return
 for i in STREAKS:
  var phase:=fposmod(_time*3.0+float(i)*.37,1.0)
  var side:=(-1.0 if i%2==0 else 1.0)*(.55+.12*float(i/2))
  _streaks.multimesh.set_instance_transform(i,Transform3D(Basis.IDENTITY,Vector3(side,.4+.25*float(i%3),.6+phase*3.0)))

## Safe during peer teardown (no peer: the offline id 1 owns everything).
static func _owned(rider: Node) -> bool:
 if rider.multiplayer==null or not rider.multiplayer.has_multiplayer_peer():return rider.get_multiplayer_authority()==1
 return rider.is_multiplayer_authority()

func _cue(event: String,rider: Node3D,db: float):
 var audio:=get_node_or_null("/root/Audio")
 if audio==null or not audio.has_method("play_event") or not event in audio.get("EVENTS"):return
 var owned: bool=_owned(rider) and not rider.get_meta("party_bot",false)
 audio.play_event(event,null if owned else rider.global_position,db if owned else db-6.0,1.0,45 if owned else 12)
