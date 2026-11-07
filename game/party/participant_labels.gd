extends Node3D
# Local presentation only. Labels never modify replicated rider transforms.
const COLORS := [Color("e8c547"),Color("5fc9b8"),Color("f08a6c"),Color("b59cf0"),Color("70baf0"),Color("ef96bf")]
const CPU_COLOR := Color("b9bec5")
var party: Node
var labels: Dictionary = {}
var _hidden: Dictionary = {}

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
 var names:=identities(roster,local_ids)
 if roster.is_empty(): restore_tags()
 for id in labels.keys():
  if not names.has(id) or not is_instance_valid(riders.get(id)):
   labels[id].free()
   labels.erase(id)
 for id in names:
  var rider: Node3D=riders.get(id)
  if not is_instance_valid(rider): continue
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
  if label.text!=names[id].text: label.text=names[id].text
  label.modulate=[Color("70baf0"),Color("e8c547")][party.team_of(str(id))] if party.state.get("kind","") in ["trail_sprint","soccer","baseball","platform_climb","market_relay"] else names[id].color
  label.global_position=rider.get_global_transform_interpolated().origin+Vector3.UP*2.1
  var own_layer: int=preload("res://player/first_person_visual.gd").head_layer(rider) if rider.get("coop_index")!=null else 0
  label.layers=own_layer if own_layer!=0 and is_instance_valid(rider.get("visual")) and rider.visual.get_meta("first_person_active",false) else 1

func restore_tags():
 for entry in _hidden.values():
  var tag=entry.ref.get_ref()
  if is_instance_valid(tag): tag.visible=entry.visible
 _hidden.clear()

func _exit_tree():
 restore_tags()
