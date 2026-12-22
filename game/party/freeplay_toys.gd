extends Node3D
# Playground toys in Free Play. Session-only inventory; the host owns hits and buffs.
var prompts: Script
const TOYS=preload("res://party/toy_visuals.gd")
const PICKUPS=preload("res://party/pickup_visuals.gd")
const TAG=preload("res://party/station_tag.gd")
const WEAPONS={"foam":{"speed":24.0,"push":8.0,"delay":.5},"paint":{"speed":32.0,"push":10.0,"delay":.75},"pickleball":{"speed":20.0,"push":7.0,"delay":.4}}
const ITEMS=["bubble","tailwind","spring","confetti"]
const NAMES={"foam":"Foam blaster","paint":"Paint popper","pickleball":"Pickleball paddle","gift":"Picnic surprises","return":"Return toys","bubble":"Bubble shield","tailwind":"Tailwind","spring":"Spring bounce","confetti":"Confetti burst"}
const SITES=[Vector2(-946,-449),Vector2(-136.8,-185.),Vector2(13,-99)]
var main: Node
var inventory: Dictionary={}
var stations: Array=[]
var shots: Array=[]
var shields: Dictionary={}
var boosts: Dictionary={}
var cooldowns: Dictionary={}
var pickup_cooldowns: Dictionary={}
var pickup_positions: Dictionary={}
var weapon_contacts: Dictionary={}
var weapon_cooldowns: Dictionary={}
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
  inventory.clear(); boosts.clear(); shields.clear(); cooldowns.clear(); pickup_cooldowns.clear(); pickup_positions.clear(); weapon_contacts.clear(); weapon_cooldowns.clear()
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
  _touch_pickups(riders,dt)
  _tick_shots(dt,riders)
  if _bonks==null: _bonks=load("res://party/bonks.gd").new()
  var eligible: Dictionary={}
  for id in riders:
   if active_for(riders[id]): eligible[id]=riders[id]
  for contact in _bonks.contacts(eligible,dt):
   _hit(contact.target,contact.push)
   if contact.stomp: _effect(contact.attacker,"spring",Vector2.ZERO)
  for id in inventory.keys():
   if not riders.has(id): inventory.erase(id); boosts.erase(id); shields.erase(id); cooldowns.erase(id)
  for id in pickup_positions.keys():
   if not riders.has(id): pickup_positions.erase(id); pickup_cooldowns.erase(id); weapon_contacts.erase(id); weapon_cooldowns.erase(id)
  _sync-=dt
  if _sync<=0:
   _sync=.2
   if multiplayer.has_multiplayer_peer(): sync_inventory.rpc(inventory,boosts,shields,clock)
 for r in riders.values(): _refresh_visual(r,inventory.get(_id(r),{}))
 var local: Array=main.local_riders()
 if pickup_cue(local.map(func(rider): return _id(rider))):
  var audio:=get_node_or_null("/root/Audio")
  if audio: audio.play_event("party_pickup",null,-3.0)
 for station in stations:
  var near:=false
  for r in local:
   if active_for(r) and r.global_position.distance_to(station.at)<4.0: near=true
  var automatic: bool=station.kind=="gift" or WEAPONS.has(station.kind)
  var verb: String="Touch to collect" if automatic else "Return"
  if station.kind=="gift":
   for r in local:
    if r.global_position.distance_to(station.at)<4.0 and inventory.get(_id(r),{}).get("item","")!="": verb="Collected · %s to use" % prompts.key("gear"); break
  station.tag.visible=near
  station.tag.prompt("" if automatic else prompts.key("interact"),verb,near,prompts.pad())
 _hud(local)

func _touch_pickups(riders: Dictionary, dt: float):
 if not _authority() or not available() or get_tree().paused: return
 for id in riders:
  var rider: Node3D=riders[id]
  var at: Vector3=rider.global_position
  var previous: Vector3=pickup_positions.get(id,at)
  var old: Array=weapon_contacts.get(id,[])
  var touching: Array=[]
  pickup_positions[id]=at
  var item: Dictionary=inventory.get(id,{"weapon":"","item":""})
  var eligible: bool=active_for(rider) and rider.knock_t<=0 and at.distance_to(previous)<=maxf(12.0,40.0*dt)
  if rider.is_multiplayer_authority() and _local_input_blocked(rider): eligible=false
  var chosen: Dictionary={}
  var nearest:=INF
  for index in stations.size():
   var station: Dictionary=stations[index]
   if WEAPONS.has(station.kind) and at.distance_to(station.at)<=2.0: touching.append(index)
   if not eligible: continue
   var contact:=Geometry3D.get_closest_point_to_segment(station.at,previous,at)
   var distance: float=station.at.distance_to(contact)
   if distance>2.0: continue
   if station.kind=="gift" and item.get("item","")=="" and clock>=float(pickup_cooldowns.get(id,0.0)):
    item.item=ITEMS[_pulse%ITEMS.size()]; _pulse+=1
    inventory[id]=item
    pickup_cooldowns[id]=clock+3.0
   elif WEAPONS.has(station.kind) and index not in old and distance<nearest:
    chosen=station; nearest=distance
  weapon_contacts[id]=touching
  if not chosen.is_empty() and clock>=float(weapon_cooldowns.get(id,0.0)) and item.get("weapon","")!=chosen.kind:
   item.weapon=chosen.kind
   inventory[id]=item
   weapon_cooldowns[id]=clock+1.0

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
  var closest: Dictionary={}
  var distance:=4.0
  for station in stations:
   if station.kind=="gift": continue
   var d:=r.global_position.distance_to(station.at)
   if d<distance: closest=station; distance=d
  if closest.is_empty(): return
  cooldowns[id]=clock+.35
  if closest.kind=="return": inventory.erase(id); boosts.erase(id); shields.erase(id); return
  item.weapon=closest.kind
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

func _hud(local: Array):
 var lines:=[]
 for r in local:
  var item: Dictionary=inventory.get(_id(r),{})
  if item.is_empty(): continue
  var name: String=item.get("item","") if item.get("item","")!="" else item.get("weapon","")
  if name!="": lines.append("P%d · %s · %s %s" % [r.coop_index if r.coop_index>0 else 1,NAMES.get(name,name),prompts.key("party_fire"),"Use" if item.get("item","")!="" else "Fire"])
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
