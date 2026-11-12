extends Node3D
# Foam Tag presentation on every peer. Reads only replicated state: the host's
# event list (diffed by seq, so snapshots never replay a pop), roster shields
# and the power-up pad. Pooled meshes; no lights, particles or physics.
const COMIC_FX:="res://party/comic_fx.gd"
const POP_FRESH:=1.2 # seconds an event may arrive late and still be shown
const BUBBLE_ALPHA:=.24
const POWER_COLORS:={"triple":Color("ff6fb5"),"rapid":Color("5ff0e0")}
var game: RefCounted
var last_seq:=0
var bubbles: Array[MeshInstance3D]=[]
var pad_icon: Node3D
var pad_parts: Dictionary={}
var pad_label: Label3D
var pad_glow: MeshInstance3D

func setup(owner: RefCounted):
 game=owner
 last_seq=int(game.party.state.get("shootout",{}).get("event_seq",0))
 var sphere:=SphereMesh.new();sphere.radius=.62;sphere.height=1.95;sphere.radial_segments=16;sphere.rings=8
 for team in 2:
  var material:=StandardMaterial3D.new();material.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
  material.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA;material.albedo_color=Color(game.COLORS[team],BUBBLE_ALPHA);material.cull_mode=BaseMaterial3D.CULL_BACK
  sphere.set_meta("team%d"%team,material)
 for i in 6:
  var bubble:=MeshInstance3D.new();bubble.mesh=sphere;bubble.visible=false;bubble.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;add_child(bubble);bubbles.append(bubble)
 _build_pad(sphere)

func _glow(color: Color) -> StandardMaterial3D:
 var material:=StandardMaterial3D.new();material.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED;material.albedo_color=color;return material
func _build_pad(sphere: SphereMesh):
 pad_icon=Node3D.new();add_child(pad_icon);pad_icon.position=game.arena.pad_point()+Vector3.UP*1.35;pad_icon.scale=Vector3.ONE*1.3
 # Triple: three fanned darts. Rapid: a stacked double chevron.
 var triple:=Node3D.new();pad_icon.add_child(triple)
 var dart:=CapsuleMesh.new();dart.radius=.07;dart.height=.6;dart.radial_segments=8;dart.rings=2
 for yaw in [-.45,0.0,.45]:
  var piece:=MeshInstance3D.new();piece.mesh=dart;piece.material_override=_glow(POWER_COLORS.triple);piece.rotation=Vector3(0,0,-yaw);piece.position=Vector3(sin(yaw)*.3,0,0);triple.add_child(piece)
 var rapid:=Node3D.new();pad_icon.add_child(rapid)
 var chevron:=BoxMesh.new();chevron.size=Vector3(.5,.12,.12)
 for row in 2:
  for side in [-1,1]:
   var piece:=MeshInstance3D.new();piece.mesh=chevron;piece.material_override=_glow(POWER_COLORS.rapid);piece.position=Vector3(side*.17,row*.3-.15,0);piece.rotation.z=side*.7;rapid.add_child(piece)
 pad_parts={"triple":triple,"rapid":rapid}
 var disc:=CylinderMesh.new();disc.top_radius=.7;disc.bottom_radius=.7;disc.height=.04;disc.radial_segments=24
 pad_glow=MeshInstance3D.new();pad_glow.mesh=disc;pad_glow.position=game.arena.pad_point()+Vector3.UP*.05;pad_glow.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;add_child(pad_glow)
 pad_label=Label3D.new();pad_label.billboard=BaseMaterial3D.BILLBOARD_ENABLED;pad_label.font_size=40;pad_label.pixel_size=.012;pad_label.outline_size=9;pad_label.position=Vector3.UP*.75;pad_icon.add_child(pad_label)

func _process(_dt: float):
 if not game or not is_instance_valid(game.party) or game.party.state.is_empty():return
 var state: Dictionary=game.party.state;var row: Dictionary=state.get("shootout",{})
 var now:=float(state.get("elapsed",0))
 _events(row,now)
 _bubbles(state,now)
 _pad(row.get("power",{}),now)

func _events(row: Dictionary,now: float):
 if int(row.get("event_seq",0))<last_seq:last_seq=0 # a new round restarted the counter
 for event: Dictionary in row.get("events",[]):
  if int(event.seq)<=last_seq:continue
  last_seq=int(event.seq)
  if now-float(event.time)>POP_FRESH or game.party.get_tree().paused:continue
  var color: Color=game.COLORS[clampi(int(event.team),0,1)]
  match str(event.kind):
   "hit":
    _pop(event.at,str(event.word),color,1.0);_sound("party_zap",event.at,0.0);_sound("party_knockdown",event.at,-3.0)
   "double":_pop(event.at,str(event.word),Color("ffd84a"),1.25)
   "power":
    _pop(event.at,str(event.word),POWER_COLORS.get(str(event.word).trim_suffix("!").to_lower(),Color.WHITE),1.1);_sound("party_powerup",event.at,0.0)
func _pop(at: Vector3,word: String,color: Color,size: float):
 if not ResourceLoader.exists(COMIC_FX):return
 var comic: Node=load(COMIC_FX).ensure(game.party)
 if comic and comic.has_method("pop"):comic.pop(at,word,color,size)
func _sound(cue: String,at: Vector3,db: float):
 var audio: Node=get_node_or_null("/root/Audio")
 if audio and audio.has_method("play_event"):audio.play_event(cue,at,db)

# Protection reads as a soft team-coloured shell while the rider is up again.
func _bubbles(state: Dictionary,now: float):
 var index:=0;var riders: Dictionary=game.party._riders()
 for id: String in state.get("roster",{}):
  if index>=bubbles.size():break
  var row: Dictionary=state.roster[id];var rider: Node3D=riders.get(id)
  if not is_instance_valid(rider) or float(row.get("shield",0))<=0 or float(row.get("down_until",0))>now or row.get("eliminated",false):continue
  var bubble:=bubbles[index];index+=1
  bubble.visible=true;bubble.global_position=rider.global_position+Vector3.UP*.95
  bubble.material_override=bubble.mesh.get_meta("team%d"%clampi(game.party.team_of(id),0,1))
  var fade:=clampf(float(row.shield)/.4,0,1) # blinks out over the last moments
  bubble.scale=Vector3.ONE*(1.0+.04*sin(now*14.0))*lerpf(.85,1.0,fade)
 for i in range(index,bubbles.size()):bubbles[i].visible=false

func _pad(power: Dictionary,now: float):
 if power.is_empty():pad_icon.visible=false;pad_glow.visible=false;return
 var ready: bool=now>=float(power.get("ready_at",0))
 var kind:=str(power.get("kind","triple"))
 pad_icon.visible=ready;pad_glow.visible=true
 pad_glow.material_override=_pad_material(kind,ready)
 if not ready:return
 for key: String in pad_parts:pad_parts[key].visible=key==kind
 pad_icon.rotation.y=now*2.2;pad_icon.position.y=game.arena.pad_point().y+1.35+sin(now*3.0)*.12
 pad_label.text=kind.to_upper();pad_label.modulate=POWER_COLORS.get(kind,Color.WHITE)
var _pad_materials: Dictionary={} # kind -> [waiting, ready], built once
func _pad_material(kind: String,ready: bool) -> StandardMaterial3D:
 if not _pad_materials.has(kind):
  var color: Color=POWER_COLORS.get(kind,Color.WHITE)
  _pad_materials[kind]=[_glow(color.darkened(.75)),_glow(color.darkened(.35))]
 return _pad_materials[kind][int(ready)]
