extends Node3D
# Playground toys in Free Play. Session-only inventory; the host owns hits and buffs. Nothing sticks to a passing rider:
# a toy is borrowed with Use, and it goes back to its stand by itself once she has ridden on.
var prompts: Script
const TOYS=preload("res://party/toy_visuals.gd")
const PICKUPS=preload("res://party/pickup_visuals.gd")
const TAG=preload("res://party/station_tag.gd")
const WAYSIDE=preload("res://interact/wayside.gd")
const WEAPONS={"foam":{"speed":24.0,"push":8.0,"delay":.5},"paint":{"speed":32.0,"push":10.0,"delay":.75},"pickleball":{"speed":20.0,"push":7.0,"delay":.4}}
const ITEMS=["bubble","tailwind","spring","confetti"]
const NAMES={"foam":"Foam blaster","paint":"Paint popper","pickleball":"Pickleball paddle","gift":"Picnic surprises","return":"Return toys","bubble":"Bubble shield","tailwind":"Tailwind","spring":"Spring bounce","confetti":"Confetti burst"}
const DOES={"foam":"shoot","paint":"splash","pickleball":"serve"}
const REACH:=4.0     # m from a stand
const BACK_M:=60.0   # m from its stand a borrowed toy goes back
const LABEL_S:=6.0   # how long the label names a new toy
const SITES=[Vector2(-946,-449),Vector2(-136.8,-185.),Vector2(13,-99)]
var main: Node
var inventory: Dictionary={}
var stations: Array=[]
var shots: Array=[]
var shields: Dictionary={}
var boosts: Dictionary={}
var cooldowns: Dictionary={}
var pickup_cooldowns: Dictionary={}
var homes: Dictionary={}  # rider -> the stand the toy belongs to
var _told: Dictionary={}  # rider -> {name, until}: what the label said last
var _look:=0.0
var clock:=0.0
var scenery: Node3D
var status: Label
var card: PanelContainer
var _sync:=0.0
var _pulse:=0
var _heard_items: Dictionary={}
var _bonks: RefCounted

func _ready():
 prompts=load("res://ui/input_prompts.gd")
 name="FreePlayToys"
 var layer:=CanvasLayer.new(); layer.layer=5; add_child(layer)
 card=PanelContainer.new(); card.position=Vector2(18,680); card.visible=false
 var style:=StyleBoxFlat.new(); style.bg_color=Color("273d47"); style.border_color=Color("b98d50")
 style.set_border_width_all(2); style.set_corner_radius_all(14)
 for edge in ["left","right","top","bottom"]: style.set("content_margin_"+edge,12.0)
 card.add_theme_stylebox_override("panel",style); layer.add_child(card)
 status=Label.new(); status.add_theme_color_override("font_color",Color("f5eacb")); status.add_theme_font_size_override("font_size",16)
 card.add_child(status)

func available() -> bool:
 return is_instance_valid(main) and main.world_ready and main.me()!=null and main.free_play() and not main.party_session and not main.competitive_party().engaged()

func active_for(r: Node) -> bool:
 return available() and is_instance_valid(r) and not r.parked and not r.indoors and r.mode!="plane" and not main.begin_pending and not main.travel_pending

func _authority() -> bool: return not multiplayer.has_multiplayer_peer() or multiplayer.is_server()
func _id(r: Node) -> String: return "local%d" % r.coop_index if r.coop_index>0 else str(r.name)
func _riders() -> Dictionary:
 var out: Dictionary={}
 for r in main.players.get_children():
  if r is CharacterBody3D: out[_id(r)]=r
 for r in main.local_riders(): out[_id(r)]=r
 return out

func _local_input_blocked(r: Node) -> bool:
 var controller: Node=get_node_or_null("/root/ControllerUI")
 if controller and controller.blocks_gameplay(): return true
 var selector: Variant=r.get("selector")
 return is_instance_valid(selector) and bool(selector.get("is_open"))

func _build():
 scenery=Node3D.new(); scenery.name="PlaygroundLoaners"; add_child(scenery)
 for site in SITES:
  var kinds=["foam","paint","pickleball","gift","return"]
  for i in kinds.size():
   var kind: String=kinds[i]
   # The RiverPlace tables sit on the lawn, parallel to the trail.
   var step:=Vector2(-.272,-.962) if site==SITES[1] else Vector2.RIGHT
   var at: Vector3=main.ground(site+step*((i-2)*2.8),site==SITES[1])
   var model: Node3D=TOYS.stand(kind) if WEAPONS.has(kind) else PICKUPS.station(kind)
   scenery.add_child(model); model.position=at
   var tag:=TAG.new(); model.add_child(tag); tag.position=Vector3(0,2.5,0); tag.configure(NAMES[kind])
   stations.append({"kind":kind,"at":at,"model":model,"tag":tag})

func _physics_process(dt):
 clock+=dt
 if not available():
  card.visible=false
  if is_instance_valid(scenery): scenery.queue_free(); scenery=null
  stations.clear(); shots.clear()
  var had_inventory: bool=not inventory.is_empty()
  _heard_items.clear()
  inventory.clear(); boosts.clear(); shields.clear(); cooldowns.clear(); pickup_cooldowns.clear(); homes.clear(); _told.clear()
  if had_inventory:
   if main:
    for r in _riders().values(): _refresh_visual(r,{})
  return
 if not is_instance_valid(scenery): _build()
 var riders:=_riders()
 for r in main.local_riders():
  if not active_for(r) or r.knock_t>0 or _local_input_blocked(r): continue
  if r._ijp("use") or r._ijp("interact"): request_action(_id(r),"borrow")
  if r.party_fire_pressed(): request_action(_id(r),"use")
 if _authority():
  _tick_shots(dt,riders)
  if _bonks==null: _bonks=load("res://party/bonks.gd").new()
  var eligible: Dictionary={}
  for id in riders:
   if active_for(riders[id]): eligible[id]=riders[id]
  for contact in _bonks.contacts(eligible,dt):
   _hit(contact.target,contact.push)
   if contact.stomp: _effect(contact.attacker,"spring",Vector2.ZERO)
  for id in inventory.keys():
   if not riders.has(id): _give_back(id); cooldowns.erase(id); pickup_cooldowns.erase(id)
  _sync-=dt
  if _sync<=0:
   _sync=.2
   if multiplayer.has_multiplayer_peer(): sync_inventory.rpc(inventory,boosts,shields,clock)
 for r in riders.values(): _refresh_visual(r,inventory.get(_id(r),{}))
 var local: Array=main.local_riders()
 if pickup_cue(local.map(func(rider): return _id(rider))):
  var audio:=get_node_or_null("/root/Audio")
  if audio: audio.play_event("party_pickup",null,-3.0)
 _look-=dt
 if _look<=0.0:
  _look=.25
  if _authority(): _return_strays(riders)
  _signs(local)
  _hud(local)

# The stand Use would serve this rider at now, or -1; who rides past only rings the bell. Only the nearest one counts, so a
# second press never reaches over to the next stand. A return table is only a table until there is something to return.
func stand_near(r: Node3D) -> int:
 if not active_for(r) or WAYSIDE.passing(r): return -1
 var best:=-1
 var nearest:=REACH
 for i in stations.size():
  var d:=r.global_position.distance_to(stations[i].at)
  if d<nearest: best=i; nearest=d
 if best<0: return -1
 var id:=_id(r)
 var item: Dictionary=inventory.get(id,{})
 var surprise: String=item.get("item","")
 match stations[best].kind:
  "return": return best if str(item.get("weapon",""))+surprise!="" else -1
  "gift": return best if surprise=="" and clock>=float(pickup_cooldowns.get(id,0.0)) else -1
 return best

# main.gd's Use chain: true when the button belongs to a stand here, and not to the bell.
func use(r: Node3D) -> bool:
 if stand_near(r)<0: return false
 request_action(_id(r),"borrow")
 return true

func _give_back(id: String):
 inventory.erase(id); boosts.erase(id); shields.erase(id); homes.erase(id)

# A surprise from the picnic table stays until it is used. A toy belongs to its stand.
func _return_strays(riders: Dictionary):
 for id in homes.keys():
  var toy: String=inventory.get(id,{}).get("weapon","")
  if toy=="": homes.erase(id); continue
  if riders.has(id) and riders[id].global_position.distance_to(homes[id])<BACK_M: continue
  inventory[id].weapon=""; homes.erase(id)
  if riders.has(id) and riders[id] in main.local_riders(): main.msg="The %s is back on its stand." % NAMES[toy].to_lower()

# Every stand close by shows its name, and the key only where Use would do something. People come first.
func _signs(local: Array):
 var offers: Array[int]=[]
 for r in local:
  var content: Node=main.get("content") if r==main.me() else null
  if content and content.nearby_speaker(r)!="": continue
  offers.append(stand_near(r))
 for i in stations.size():
  var station: Dictionary=stations[i]
  station.tag.visible=local.any(func(r): return active_for(r) and r.global_position.distance_to(station.at)<REACH)
  if not station.tag.visible: continue
  var carried: bool=local.any(func(r): return inventory.get(_id(r),{}).get("weapon","")==station.kind)
  station.tag.prompt(prompts.key("use"),"Take one" if station.kind=="gift" else "Give it back" if carried or station.kind=="return" else "Borrow",i in offers,prompts.pad())

func request_action(id: String, action: String):
 var rider: Node=_riders().get(id)
 var aim:=Vector3.ZERO
 if is_instance_valid(rider) and action=="use" and preload("res://player/feel_prefs.gd").first_person() and is_instance_valid(rider.cam): aim=-rider.cam.global_basis.z
 if _authority(): _aimed_action(id,action,aim)
 elif id==str(multiplayer.get_unique_id()): action_up.rpc_id(1,action,aim)

func _aimed_action(id: String, action: String, aim: Vector3):
 if not aim.is_finite() or (aim!=Vector3.ZERO and (aim.length_squared()<.8 or aim.length_squared()>1.2)): return
 var rider: Node=_riders().get(id)
 if not is_instance_valid(rider): return
 if aim!=Vector3.ZERO: rider.set_meta("toy_shot_aim",aim.normalized())
 _action(id,action)
 if rider.has_meta("toy_shot_aim"): rider.remove_meta("toy_shot_aim")

@rpc("any_peer","call_remote","reliable")
func action_up(action: String, aim:=Vector3.ZERO):
 if _authority(): _aimed_action(str(multiplayer.get_remote_sender_id()),action,aim)

func _action(id: String, action: String):
 if not available() or get_tree().paused: return
 var riders:=_riders()
 var r: Node3D=riders.get(id)
 if r==null or not active_for(r) or r.knock_t>0 or clock<float(cooldowns.get(id,0.0)): return
 var item: Dictionary=inventory.get(id,{"weapon":"","item":""})
 if action=="borrow":
  var at:=stand_near(r)
  if at<0: return
  cooldowns[id]=clock+.35
  var kind: String=stations[at].kind
  if kind=="return": _give_back(id); return
  if kind==item.weapon: item.weapon=""; homes.erase(id); inventory[id]=item; return  # its own stand takes it back
  if kind=="gift":
   item.item=ITEMS[_pulse%ITEMS.size()]; _pulse+=1
   pickup_cooldowns[id]=clock+3.0
  else:
   item.weapon=kind
   homes[id]=stations[at].at
  inventory[id]=item
 elif action=="use":
  if item.get("item","")!="":
   var kind: String=item.item; item.item=""; inventory[id]=item; cooldowns[id]=clock+.6
   if kind=="bubble": shields[id]=clock+8.0
   elif kind=="tailwind": boosts[id]=clock+5.0
   elif kind=="spring": _effect(id,"spring",Vector2.ZERO)
   elif kind=="confetti":
    for other in riders:
     if other!=id and active_for(riders[other]) and r.global_position.distance_to(riders[other].global_position)<9.0:
      _hit(other,Vector2(riders[other].global_position.x-r.global_position.x,riders[other].global_position.z-r.global_position.z).normalized()*6.0)
   _burst(r.global_position+Vector3.UP)
   if multiplayer.has_multiplayer_peer(): burst_remote.rpc(r.global_position+Vector3.UP)
   return
  var weapon: String=item.get("weapon","")
  if not WEAPONS.has(weapon) or shots.size()>=48: return
  cooldowns[id]=clock+WEAPONS[weapon].delay
  var dir: Vector3=r.get_meta("toy_shot_aim",-r.global_basis.z)
  var at: Vector3=r.global_position+Vector3.UP*1.2+dir*.7
  shots.append({"owner":id,"at":at,"velocity":dir*WEAPONS[weapon].speed,"life":1.8,"weapon":weapon})
  shot_visual(at,dir,weapon)
  if multiplayer.has_multiplayer_peer(): shot_visual.rpc(at,dir,weapon)

func drive_config(r: Node, base: Dictionary) -> Dictionary:
 if clock>=float(boosts.get(_id(r),0.0)): return base
 var result:=base.duplicate(); result.speed*=1.25; result.accel*=1.2; return result

func _tick_shots(dt: float,riders: Dictionary):
 for shot in shots.duplicate():
  var from: Vector3=shot.at
  shot.at+=shot.velocity*dt; shot.life-=dt
  var query:=PhysicsRayQueryParameters3D.create(from,shot.at,1)
  var exclude: Array[RID]=[]
  for r in riders.values(): exclude.append(r.get_rid())
  query.exclude=exclude
  var wall:=get_world_3d().direct_space_state.intersect_ray(query)
  if not wall.is_empty(): shot.at=wall.position; shot.life=0.0
  for id in riders:
   if id==shot.owner or not active_for(riders[id]): continue
   var target: Vector3=riders[id].global_position+Vector3.UP
   if Geometry3D.get_closest_point_to_segment(target,from,shot.at).distance_to(target)>1.0: continue
   # A target's generous hit radius must never reach through a nearby wall.
   var sight:=PhysicsRayQueryParameters3D.create(from,target,1)
   sight.exclude=exclude
   if not get_world_3d().direct_space_state.intersect_ray(sight).is_empty(): continue
   _hit(id,Vector2(shot.velocity.x,shot.velocity.z).normalized()*WEAPONS[shot.weapon].push)
   shot.life=0.0; break
  if shot.life<=0: shots.erase(shot)

func _hit(id: String,push: Vector2):
 if clock<float(shields.get(id,0.0)): return
 shields[id]=clock+2.5
 _effect(id,"bonk",push)

func _effect(id: String,kind: String,push: Vector2):
 apply_effect(id,kind,push)
 if multiplayer.has_multiplayer_peer(): apply_effect.rpc(id,kind,push)

@rpc("authority","call_remote","reliable")
func apply_effect(id: String,kind: String,push: Vector2):
 var r: Node=_riders().get(id)
 if r==null or not active_for(r): return
 if r.is_multiplayer_authority():
  if kind=="spring": r.velocity.y=maxf(r.velocity.y,9.0)
  else: r.knock(push)
 if kind=="bonk" and ResourceLoader.exists("res://party/bonks.gd"):
  load("res://party/bonks.gd").flop(r,push)

@rpc("authority","call_remote","unreliable")
func sync_inventory(items: Dictionary,wind: Dictionary,bubbles: Dictionary,host_clock: float):
 inventory=items.duplicate(true)
 boosts.clear(); shields.clear()
 for id in wind: boosts[id]=clock+maxf(0.0,float(wind[id])-host_clock)
 for id in bubbles: shields[id]=clock+maxf(0.0,float(bubbles[id])-host_clock)

func _refresh_visual(r: Node,item: Dictionary):
 var weapon: String=item.get("weapon","")
 var prior: Node=r.get_node_or_null("FreePlayToy")
 if prior and prior.get_meta("weapon","")==weapon: return
 if prior: r.remove_child(prior); prior.queue_free()
 if WEAPONS.has(weapon):
  var model:=TOYS.weapon(weapon); model.name="FreePlayToy"; model.set_meta("weapon",weapon)
  r.add_child(model); model.position=Vector3(.35,1.1,-.5)

@rpc("authority","call_remote","unreliable")
func shot_visual(at: Vector3,dir: Vector3,weapon: String):
 if not available() or not WEAPONS.has(weapon): return
 var ball:=MeshInstance3D.new(); ball.mesh=TOYS._ball(.18)
 var mat:=StandardMaterial3D.new(); mat.albedo_color=TOYS.COLORS.get(weapon,Color("e8c547")); ball.material_override=mat
 add_child(ball); ball.global_position=at
 var tween:=ball.create_tween(); tween.tween_property(ball,"global_position",at+dir*WEAPONS[weapon].speed*1.8,1.8); tween.tween_callback(ball.queue_free)
 var audio:=get_node_or_null("/root/Audio")
 if audio: audio.play_toy_shot(weapon,at,-3.0)

@rpc("authority","call_remote","unreliable")
func burst_remote(at: Vector3): _burst(at)
func _burst(at: Vector3):
 if DisplayServer.get_name()=="headless": return
 for i in 8:
  var bit:=MeshInstance3D.new(); bit.mesh=TOYS._box(Vector3(.13,.05,.19))
  var mat:=StandardMaterial3D.new(); mat.albedo_color=[Color("e8c547"),Color("5fc9b8"),Color("f08a6c")][i%3]; bit.material_override=mat
  add_child(bit); bit.global_position=at
  var tween:=bit.create_tween(); tween.tween_property(bit,"global_position",at+Vector3(cos(i*TAU/8)*2.0,-.8,sin(i*TAU/8)*2.0),.7); tween.tween_callback(bit.queue_free)

# Names what she has just taken, and its key. After a moment the road is hers again.
func _hud(local: Array):
 var lines: Array[String]=[]
 for r in local:
  var id:=_id(r)
  var item: Dictionary=inventory.get(id,{})
  var name: String=item.get("item","") if item.get("item","")!="" else item.get("weapon","")
  if name!=str(_told.get(id,{}).get("name","")): _told[id]={"name":name,"until":clock+LABEL_S}
  if name=="" or clock>=float(_told[id].until): continue
  var line:="%s  ·  %s to %s" % [NAMES.get(name,name),prompts.key("party_fire"),DOES.get(name,"use")]
  lines.append(line if local.size()==1 else "P%d  ·  %s" % [maxi(1,r.coop_index),line])
 status.text="\n".join(lines)
 card.visible=not lines.is_empty()
 card.position.y=maxf(20,get_viewport().get_visible_rect().size.y-card.size.y-18)

# Local inventory transitions work identically for host collection and guest snapshots.
func pickup_cue(local_ids: Array) -> bool:
 var changed:=false
 for id in local_ids:
  var held: String=str(inventory.get(id,{}).get("item",""))
  if held!="" and str(_heard_items.get(id,""))=="": changed=true
  _heard_items[id]=held
 for id in _heard_items.keys():
  if id not in local_ids: _heard_items.erase(id)
 return changed
