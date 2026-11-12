extends RefCounted
# b93 shared presentation helper for the Soccer, Bounce Bump and Downtown
# After Dark observers: one comic word (comic_fx.gd, created by the Fort Fight
# pass; skipped if absent) plus one pooled Audio cue (missing samples are
# silent in Audio.play_event). Local presentation only: callers diff host
# `*_seq` counters, so a snapshot repeat can never pop twice.
const COMIC_PATH:="res://party/comic_fx.gd"

static func comic(party: Node) -> Node:
 if not is_instance_valid(party) or not ResourceLoader.exists(COMIC_PATH):return null
 var fx_script: Script=load(COMIC_PATH)
 return fx_script.ensure(party) if fx_script else null

static func pop(party: Node,at: Variant,word: String,color: Color,size:=1.0,cue:="",db:=0.0,spatial:=true):
 var fx:=comic(party)
 if fx and at is Vector3 and at.is_finite() and fx.has_method("pop"):fx.pop(at,word,color,size)
 if cue!="":
  var audio: Node=party.get_node_or_null("/root/Audio") if is_instance_valid(party) and party.is_inside_tree() else null
  if audio and not party.get_tree().paused:
   var voice: Node=audio.play_event(cue,at if spatial and at is Vector3 else null,db)
   if voice is AudioStreamPlayer3D:voice.unit_size=24.0;voice.max_distance=180.0

static func explode(party: Node,at: Vector3,radius: float,color: Color):
 var fx:=comic(party)
 if fx and at.is_finite() and fx.has_method("explode"):fx.explode(at,radius,color)

static func position(raw: Variant) -> Variant:
 if not raw is Array or raw.size()!=3:return null
 for value in raw:
  if typeof(value) not in [TYPE_FLOAT,TYPE_INT] or not is_finite(float(value)):return null
 return Vector3(raw[0],raw[1],raw[2])
