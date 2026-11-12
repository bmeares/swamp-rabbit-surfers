extends Node3D
# Presentation follows authoritative contact/return counters. Three reusable
# bursts, eighteen meshes total; no emitters, lights, colliders or extra rigs.
const CAPACITY:=3
const SPOKES:=5
const PHYSICAL=preload("res://party/physical_ragdoll.gd")
var party_ref: WeakRef
var slots: Array[Dictionary]=[]
var seen: Dictionary={"bump_seq":0,"ringout_seq":0,"stomp_seq":0,"final_seq":0}
const POP:=preload("res://party/party_pop.gd")
const BUMP_WORDS:=["BOP!","BONK!","BOOF!"]
const BIG_BUMP:=.8 # bump_strength above which the contact gets a comic word
var cursor:=0
var _round:=-1 # counters adopt the snapshot once per round, so a late joiner never replays old pops

static func fall(rider: Node3D,push: Vector2):
 if not bool(rider.party_stats.get("bounce_bump",false)) or not push.is_finite():return
 var pose:=PHYSICAL.find_pose(rider)
 # The same existing physical limbs go loose. A dive already has a physical
 # fall pose; never cancel its timer or add an impulse to the player capsule.
 if pose and pose.has_method("activate") and pose.state not in ["fall","dive"]:
  pose.activate("fall",push,.65)

static func clear_fall(rider: Node3D):
 var pose:=PHYSICAL.find_pose(rider)
 if pose and pose.has_method("reset_at_owner") and pose.state=="fall":pose.reset_at_owner()

func setup(party: Node):
 party_ref=weakref(party)
 process_mode=Node.PROCESS_MODE_PAUSABLE
 for key in seen:seen[key]=int(party.state.get("arcade",{}).get(key,0))
 _round=int(party.state.get("round",-1))
 physics_interpolation_mode=Node.PHYSICS_INTERPOLATION_MODE_OFF
 var fleck:=SphereMesh.new();fleck.radius=.5;fleck.height=1;fleck.radial_segments=8;fleck.rings=4
 var ring:=TorusMesh.new();ring.inner_radius=.84;ring.outer_radius=1.0;ring.rings=20;ring.ring_segments=4
 for index in CAPACITY:
  var root:=Node3D.new();root.name="Burst%d"%index;root.visible=false;add_child(root)
  var material:=StandardMaterial3D.new();material.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
  material.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA;material.disable_fog=true
  var pieces: Array[MeshInstance3D]=[]
  for piece in SPOKES+1:
   var mesh:=MeshInstance3D.new();mesh.mesh=ring if piece==0 else fleck
   mesh.material_override=material;mesh.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
   root.add_child(mesh);pieces.append(mesh)
  slots.append({"root":root,"pieces":pieces,"material":material,"age":1.0,"life":0.0,"fall":false,"calm":false,"color":Color.WHITE,"direction":Vector3.DOWN})
 set_process(false)

func observe(state: Dictionary):
 if state.get("kind","")!="platform_climb" or state.get("phase","")!="playing":return
 var arcade: Dictionary=state.get("arcade",{})
 if int(state.get("round",-1))!=_round:
  _round=int(state.get("round",-1))
  for key in seen:seen[key]=int(arcade.get(key,0))
  return
 for key in seen:
  var serial:=int(arcade.get(key,0))
  if serial<=int(seen[key]):continue
  seen[key]=serial
  if key in ["stomp_seq","final_seq"]:_comic(key,arcade);continue
  var is_fall: bool=key=="ringout_seq"
  if is_fall and not bool(arcade.get("ringout_fall",true)):continue
  var prefix: String="ringout" if is_fall else "bump"
  var at:=_vector(arcade.get(prefix+"_at_world",[]))
  var direction:=_vector(arcade.get(prefix+"_direction",[]))
  if not at.is_finite():continue
  if not direction.is_finite() or direction.length_squared()<.01:direction=Vector3.DOWN if is_fall else Vector3.RIGHT
  var color:=Color("70baf0") if int(arcade.get(prefix+"_team",0))==0 else Color("e8c547")
  burst(at,direction,color,is_fall)
  if not is_fall and float(arcade.get("bump_strength",0))>=BIG_BUMP:POP.pop(party_ref.get_ref(),at+Vector3.UP*.9,BUMP_WORDS[serial%BUMP_WORDS.size()],color,.85,"party_comic_bop",-2.0,false)

# b93 stomp shockwave and the double-points announcement (comic_fx + cue).
func _comic(key: String,arcade: Dictionary):
 var party: Node=party_ref.get_ref() if party_ref else null
 if not is_instance_valid(party):return
 if key=="final_seq":
  var at:=Vector3(party._game_module().center().x,party._game_module().floor_y+7.0,party._game_module().center().y)
  POP.pop(party,at,"DOUBLE POINTS!",Color("ffe789"),2.2,"party_overtime",0.0,false);return
 var at:=_vector(arcade.get("stomp_at_world",[]))
 if not at.is_finite():return
 var color:=Color("70baf0") if int(arcade.get("stomp_team",0))==0 else Color("e8c547")
 POP.explode(party,at,clampf(float(arcade.get("stomp_radius",4))*.4,1.8,3.6),color)
 POP.pop(party,at+Vector3.UP*2.2,"BOING!",color,1.5 if int(arcade.get("stomp_hits",0))>0 else 1.1,"party_comic_bop",0.0,false)

static func _vector(raw: Variant) -> Vector3:
 if not raw is Array or raw.size()!=3:return Vector3(NAN,NAN,NAN)
 for value in raw:
  if typeof(value) not in [TYPE_FLOAT,TYPE_INT] or not is_finite(float(value)):return Vector3(NAN,NAN,NAN)
 return Vector3(raw[0],raw[1],raw[2])

func burst(at: Vector3,direction: Vector3,color: Color,is_fall: bool):
 if slots.is_empty() or not at.is_finite() or not direction.is_finite():return
 var slot: Dictionary=slots[cursor];cursor=(cursor+1)%CAPACITY
 slot.root.position=at;slot.root.visible=true;slot.age=0.0
 slot.calm=preload("res://player/feel_prefs.gd").reduce_motion()
 slot.life=.42 if slot.calm else .72 if is_fall else .26
 slot.fall=is_fall;slot.color=color.lightened(.24)
 slot.direction=direction.normalized() if direction.length_squared()>.01 else Vector3.DOWN
 _draw(slot);set_process(true)

func _draw(slot: Dictionary):
 var t:=clampf(float(slot.age)/float(slot.life),0,1)
 slot.material.albedo_color=Color(slot.color,(1.0-t)*(.60 if slot.calm else .85))
 var normal: Vector3=slot.direction
 var across:=normal.cross(Vector3.UP).normalized()
 if across.length_squared()<.01:across=Vector3.RIGHT
 var other:=normal.cross(across).normalized()
 var ring: MeshInstance3D=slot.pieces[0]
 ring.basis=Basis(Quaternion(Vector3.UP,normal))
 ring.scale=Vector3.ONE*(1.3 if slot.calm else lerpf(.65,2.4 if slot.fall else 1.5,t))
 for i in SPOKES:
  var piece: MeshInstance3D=slot.pieces[i+1]
  piece.visible=not slot.calm
  if slot.calm:continue
  var angle:=TAU*float(i)/SPOKES
  var ray: Vector3=(normal*(1.4 if slot.fall else .18)+across*cos(angle)+other*sin(angle)).normalized()
  piece.position=ray*(.35+t*(3.8 if slot.fall else 1.65))
  piece.basis=Basis(Quaternion(Vector3.UP,ray))
  piece.scale=Vector3(.24*(1-t),(.8 if slot.fall else .45)*(1-t),.24*(1-t))

func _process(dt: float):
 var party: Node=party_ref.get_ref() if party_ref else null
 if not is_instance_valid(party):queue_free();return
 if party.state.get("circuit_paused",false):return
 var active:=false
 for slot: Dictionary in slots:
  if not slot.root.visible:continue
  slot.age=float(slot.age)+maxf(0,dt)
  if float(slot.age)>=float(slot.life):slot.root.visible=false;continue
  _draw(slot);active=true
 set_process(active)
