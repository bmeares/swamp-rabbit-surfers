extends Node3D
# Local presentation only. Labels never modify replicated rider transforms.
const COLORS := [Color("e8c547"),Color("5fc9b8"),Color("f08a6c"),Color("b59cf0"),Color("70baf0"),Color("ef96bf")]
const CPU_COLOR := Color("b9bec5")
const FP := preload("res://player/first_person_visual.gd")
var party: Node
var labels: Dictionary = {}
var badges: Dictionary = {}
var _hidden: Dictionary = {}
var _owners: Dictionary = {}

static func identities(roster: Dictionary, local_ids: Array) -> Dictionary:
 var humans: Array=[]
 for id in local_ids:
  if roster.has(id) and not roster[id].get("bot",false) and id not in humans: humans.append(id)
 for id in roster:
  if not roster[id].get("bot",false) and id not in humans: humans.append(id)
 var out: Dictionary={}
 var cpu:=0
 for id in roster:
  if roster[id].get("bot",false):
   cpu+=1
   out[id]={"text":preload("res://party/profiles.gd").clean(roster[id].get("name",""),"CPU %d"%cpu).replace(" · CPU",""),"color":CPU_COLOR}
  else:
   var index: int=humans.find(id)
   var chosen:=preload("res://party/profiles.gd").clean(roster[id].get("name",""))
   out[id]={"text":chosen if chosen!="" and not chosen.begins_with("Player ") else "P%d"%(index+1),"color":COLORS[index%COLORS.size()]}
 return out

func _process(_dt: float):
 if not is_instance_valid(party): return
 sync(party.state.get("roster",{}),party._riders(),party.main.local_riders() if party.main else [])

func sync(roster: Dictionary, riders: Dictionary, local_riders: Array):
 var local_ids: Array=[]
 for rider in local_riders: local_ids.append(party._id(rider))
 var active_owners: Dictionary={}
 for rider: Node3D in local_riders:
  if roster.has(party._id(rider)) and FP.head_layer(rider)!=0:active_owners[rider.get_instance_id()]=true
 for key in _owners.keys():
  if not active_owners.has(key):_release_owner(key)
 var names:=identities(roster,local_ids)
 var racing: bool=party.state.get("kind","")=="greenville_race"
 var race_order: Array=roster.keys() if racing else []
 var hide_hunt_names: bool=party.state.get("kind","")=="manhunt" and not party.state.get("playground",{}).get("pursuit_mode",false) and party.state.get("phase","") in ["countdown","playing"]
 var bounce: bool=party.state.get("kind","")=="platform_climb"
 var badge_event: bool=party.state.get("kind","") in ["platform_climb","shootout"]
 for id in badges.keys():
  if not badge_event or not names.has(id) or not is_instance_valid(riders.get(id)):
   badges[id].free();badges.erase(id)
 if roster.is_empty(): restore_tags()
 for id in labels.keys():
  if not names.has(id) or not is_instance_valid(riders.get(id)):
   labels[id].free()
   labels.erase(id)
 for id in names:
  var rider: Node3D=riders.get(id)
  if not is_instance_valid(rider): continue
  if badge_event:
   var team: int=party.team_of(str(id))
   if badges.has(id) and badges[id].team!=team:badges[id].free();badges.erase(id)
   if not badges.has(id):
    var badge:=preload("res://party/bounce_team_badge.gd").new();badge.name="BounceBadge_"+str(id);add_child(badge);badge.setup(team);badges[id]=badge
   badges[id].sync(rider)
  for tag_name in ["CoopTag","NameTag"]:
   var original: Node3D=rider.get_node_or_null(tag_name)
   if original:
    if not _hidden.has(original.get_instance_id()): _hidden[original.get_instance_id()]={"ref":weakref(original),"visible":original.visible}
    original.visible=false
  if not labels.has(id):
   var tag:=Label3D.new()
   tag.name="Participant_"+str(id)
   tag.physics_interpolation_mode=Node.PHYSICS_INTERPOLATION_MODE_OFF
   tag.font_size=36
   tag.pixel_size=0.0010
   tag.outline_size=10
   tag.outline_modulate=Color("17231f")
   tag.billboard=BaseMaterial3D.BILLBOARD_ENABLED
   # Fixed size remains legible in split views and the wide arena camera.
   tag.fixed_size=true
   tag.no_depth_test=false
   tag.shaded=false
   tag.visibility_range_end=180
   tag.visibility_range_end_margin=20
   tag.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
   add_child(tag)
   labels[id]=tag
  var label: Label3D=labels[id]
  if label.visible==hide_hunt_names:label.visible=not hide_hunt_names
  var bonus: Dictionary=roster[id].get("bounce_notice",{})
  var bonus_text:=str(bonus.get("text","")) if party.state.get("kind","")=="platform_climb" and party.state.get("phase","")=="playing" and float(bonus.get("until",0))>float(party.state.get("elapsed",0)) else ""
  if party.state.get("kind","")=="shootout":
   var safe: bool=float(roster[id].get("shield",0))>0
   var tagged: bool=float(roster[id].get("shootout_tagged_until",0))>float(party.state.get("elapsed",0))
   bonus_text="TAGGED · SAFE" if safe and tagged else "SAFE" if safe else "TAGGED" if tagged else ""
  if bonus_text=="" and bounce and party._game_module().pump_active(str(id)):bonus_text="PUMP!"
  # Racing already names everyone in the roster and recap. Small matching
  # map numbers keep a close pack readable without a pile of full-size names.
  var text: String=str(race_order.find(id)+1) if racing else str(names[id].text)
  if bonus_text!="":text+="\n"+bonus_text
  if label.text!=text: label.text=text
  var pixels:=28 if racing else 30 if bonus_text!="" else 36
  if label.font_size!=pixels:label.font_size=pixels
  var pixel_size:=.006 if racing else .001
  if label.pixel_size!=pixel_size:label.pixel_size=pixel_size
  if label.fixed_size==racing:label.fixed_size=not racing
  # A passing rival can be closer to a split camera than its own rider.
  # Cull the lens-adjacent marker per camera instead of letting it fill a view.
  var near_range:=3.0 if racing else 0.0
  if label.visibility_range_begin!=near_range:label.visibility_range_begin=near_range
  var outline:=6 if racing else 10
  if label.outline_size!=outline:label.outline_size=outline
  var reach:=80.0 if racing else 180.0
  if label.visibility_range_end!=reach:label.visibility_range_end=reach
  label.modulate=[Color("70baf0"),Color("e8c547")][party.team_of(str(id))] if party.state.get("kind","") in ["trail_sprint","soccer","baseball","platform_climb","shootout","market_relay"] else names[id].color
  if racing: label.modulate=COLORS[posmod(race_order.find(id),COLORS.size())]
  label.global_position=rider.get_global_transform_interpolated().origin+Vector3.UP*(2.25 if bonus_text!="" else 2.1)
  var own_layer: int=FP.head_layer(rider) if rider in local_riders and rider.get("coop_index")!=null else 0
  label.layers=own_layer if own_layer!=0 else 1
  if own_layer!=0:_claim_owner(rider,own_layer)

func _claim_owner(rider: Node3D,layer: int):
 var key:=rider.get_instance_id();_owners[key]=weakref(rider)
 var owners: Dictionary=rider.get_meta(FP.PARTY_LABEL_OWNERS,{})
 if int(owners.get(get_instance_id(),0))!=layer:
  owners=owners.duplicate();owners[get_instance_id()]=layer;rider.set_meta(FP.PARTY_LABEL_OWNERS,owners)
 if is_instance_valid(rider.get("cam")):rider.cam.cull_mask=FP.camera_mask(rider,rider.cam.cull_mask)

func _release_owner(key: int):
 var rider: Node=_owners[key].get_ref();_owners.erase(key)
 if not is_instance_valid(rider):return
 var owners: Dictionary=rider.get_meta(FP.PARTY_LABEL_OWNERS,{})
 owners=owners.duplicate();owners.erase(get_instance_id())
 if owners.is_empty():rider.remove_meta(FP.PARTY_LABEL_OWNERS)
 else:rider.set_meta(FP.PARTY_LABEL_OWNERS,owners)
 if is_instance_valid(rider.get("cam")):rider.cam.cull_mask=FP.camera_mask(rider,rider.cam.cull_mask)

func restore_tags():
 for key in _owners.keys():_release_owner(key)
 for entry in _hidden.values():
  var tag=entry.ref.get_ref()
  if is_instance_valid(tag): tag.visible=entry.visible
 _hidden.clear()

func _exit_tree():
 restore_tags()
