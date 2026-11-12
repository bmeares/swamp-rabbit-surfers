extends RefCounted
# Grounded sports delegate to their own helpers; Bounce Bump is a trampoline contact game.
const CENTER:=Vector2(-950,-455)
const ARENA=preload("res://party/bounce_arena.gd")
var party: Node
var _round:=-1
var floor_y:=0.0
var pads: Array=[]
var targets: Array=[]
var _bounce_ready: Dictionary={}
var _bot_routes: Dictionary={}
var _pad_neighbors: Array=[]
var _pad_pulses: Array=[]
var _seen_bounces: Dictionary={}
var _pump_serials: Dictionary={}
var _pump_until: Dictionary={}
var _baseball: RefCounted
var _bumps: RefCounted
var _goal_marker: Node3D
var _goal_label: Label3D
var _goal_seen:=-1
var _next_goal_marker: Node3D
var _impact: Node3D
var _rules: RefCounted # bounce_rules.gd: stomp + final double points (b93)
const GOLD_CONTEST_SECONDS:=4.0
const GOLD_ROUTE:=[0,1,7,2,0,4,10,5,0,3,9,4,0,6,12,1,0,2,8,3,0,5,11,6]
const ROOF_ROUTE:=[0,1,0,4,0,2,0,5,0,3,0,6]
func _init(owner: Node):
 party=owner;_bumps=preload("res://party/bounce_contacts.gd").new(self);_rules=preload("res://party/bounce_rules.gd").new(self)

func center() -> Vector2: return party.venue_center() if party.has_method("venue_center") else CENTER
# ---- hub lifecycle hooks (party/game_kinds.gd documents the module contract) ----
static func launch_xz(kind: String,course: String,round_index: int) -> Vector2:
 return Vector2(-680,380) if kind=="baseball" else ARENA.start_xz(round_index+1,course)
func action_aim(rider: Node,action: String) -> Vector3:
 return baseball().local_aim(rider) if party.state.kind=="baseball" and action=="use" else Vector3.INF
## A guest's swing travels on its own time-stamped endpoint so the host can place it on the pitch clock.
func remote_action(rider: Node,id: String,action: String,aim: Vector3) -> bool:
 if party.state.kind!="baseball" or action!="use" or id!=str(party.multiplayer.get_unique_id()):return false
 var estimated_elapsed: float=visual_time()
 var swing: Node=rider.get_node_or_null("PartyBatSwing")
 if swing and swing.has_method("predict_swing"):swing.predict_swing(estimated_elapsed)
 party.batting_swing_up.rpc_id(1,int(party.state.round),estimated_elapsed,aim)
 return true
## Bounce Bump owns its fall / bump effects; Fort Fight has none of its own.
func apply_effect(rider: Node,kind: String,_at: Vector3,push: Vector2,extra: String) -> bool:
 if party.state.kind!="platform_climb":return false
 if kind=="bounce_fall":
  preload("res://party/bounce_impact.gd").fall(rider,push);return true
 if kind=="bounce_bump" and rider.has_method("party_bump"):
  rider.party_bump(push,clampf(float(extra),0,8));return true
 if kind in ["rescue","respawn"]:
  preload("res://party/bounce_impact.gd").clear_fall(rider)
  if rider.is_multiplayer_authority() and rider.has_method("reset_party_bounce"):rider.reset_party_bounce()
 return false
## How long a "bonk" (knockdown), "hit" (shove) or "stagger" holds a rider in each of this module's games.
func knock_response(_kind: String,extra: String) -> Dictionary:
 if party.state.kind=="baseball":
  # Fort Fight passes the hold (bonk 1.3 s, mortar ~1 s, stagger .2-.35 s) in extra; plain hits stay .55 s.
  var hold:=clampf(float(extra),.2,2.0) if extra.is_valid_float() else .55
  return {"pose":hold,"knock":hold,"damp":.55 if hold<=.55 else .85}
 return {"pose":.45,"knock":.42,"damp":.4}
func hud_gauge(id: String,own: Node) -> Dictionary:
 return baseball().phase_info(id,own) if party.state.kind=="baseball" else {}
func hud_entries(own: Node) -> Array: # b95: Fort Fight swaps in the turret's aim/fire/hop-off hints while mounted
 return baseball().hud_entries(own) if party.state.kind=="baseball" else preload("res://party/game_kinds.gd").of(str(party.state.kind)).hud.duplicate()
func release_rider(rider: Node):
 if rider.has_meta("launch_round"):rider.remove_meta("launch_round")
func baseball() -> RefCounted:
 if _baseball==null: _baseball=preload("res://party/bat_chaos.gd").new(party)
 return _baseball
func visual_time() -> float: return baseball().visual_time() if party.state.kind=="baseball" else float(party.state.get("elapsed",0))
func _rooftop() -> bool: return ARENA.rooftop(str(party.state.get("course","unity")),int(party.state.get("round",1)))
func radius() -> float: return ARENA.central_radius(str(party.state.get("course","unity")),int(party.state.get("round",1)))
func orbit() -> float: return ARENA.extent(str(party.state.get("course","unity")),int(party.state.get("round",1)))
func _ensure():
 if party.state.kind=="baseball": baseball()._ensure(); return
 if _round==int(party.state.round): return
 _round=int(party.state.round)
 floor_y=82.6 if ARENA.rooftop(str(party.state.get("course","unity")),_round) else party._ground(center()).y+12.0
 if party._authority():
  party.state.arcade={"goal_pad":0,"goal_step":0,"goal_ready":.65,"goal_until":18.0,"goal_closes":0.0,"goal_claims":{},"landing_seq":0,"bump_seq":0,"ringout_seq":0}
  for row: Dictionary in party.state.roster.values():
   row.bounce_last_hit="";row.bounce_last_hit_at=-99.0;row.bump_seq=0;row.bump_at=-99.0;row.gold_landings=0;row.air_bumps=0;row.ringouts=0;row.stomps=0;row.stomp_hits=0
   row.bounce_falling=false;row.erase("bounce_fall_at")

func spawn(id: String,index: int) -> Vector3:
 _ensure()
 if party.state.kind=="baseball": return baseball().spawn(id,index)
 var angle:=index*TAU/maxi(2,party.state.roster.size())
 return Vector3(center().x+cos(angle)*radius()*.55,floor_y+2,center().y+sin(angle)*radius()*.55)
func prepare_rider(rider: Node,row: Dictionary):
 _ensure()
 if party.state.kind=="baseball": baseball().prepare_rider(rider); return
 if rider.mode!="walk": rider.mode="walk"
 rider.allowed=["walk"]; rider.party_stats={"speed":10.5,"accel":30.0,"turn":280.0,"hops":3,"bounce":true,"bounce_bump":true,"bounce_steer_accel":28.0}; rider.air_hops_max=3
 var toy: Node=rider.get_node_or_null("PartyToy")
 if toy:rider.remove_child(toy);toy.queue_free()
 if not rider.has_node("PartyBounceBumper"):
  var bumper:=preload("res://party/bounce_bumper.gd").new();bumper.name="PartyBounceBumper";rider.add_child(bumper);bumper.setup(party,rider,party._id(rider))

func build_world():
 _ensure(); pads.clear(); targets.clear(); _bounce_ready.clear(); _bot_routes.clear();_pad_neighbors.clear();_pad_pulses.clear();_seen_bounces.clear();_pump_serials.clear();_pump_until.clear()
 if party.state.kind=="baseball": baseball().build_world(); return
 _impact=preload("res://party/bounce_impact.gd").new();_impact.name="BounceImpact";party._world.add_child(_impact);_impact.setup(party)
 var world: Node=party.main.get_node_or_null("World")
 if world:
  var lease:=preload("res://party/scenery_lease.gd").new();lease.name="BounceSceneryLease";party._world.add_child(lease)
  var reach:=orbit()+6.0
  lease.setup(world,Rect2(center()-Vector2.ONE*reach,Vector2.ONE*(reach*2)))
 for pad in ARENA.layout(center(),floor_y,str(party.state.get("course","unity")),_round): _trampoline(pad.at,pad.radius,pad.color)
 for i in pads.size():
  var neighbors: Array[int]=[]
  for j in pads.size():
   if i!=j and pads[i].at.distance_to(pads[j].at)<=32.0:neighbors.append(j)
  _pad_neighbors.append(neighbors)
 _goal_marker=Node3D.new();_goal_marker.name="GoldLanding";party._world.add_child(_goal_marker);_goal_seen=-1
 _next_goal_marker=Node3D.new();_next_goal_marker.name="NextGoldLanding";party._world.add_child(_next_goal_marker)
 var preview:=TorusMesh.new();preview.inner_radius=3.9;preview.outer_radius=4.02;preview.rings=32;preview.ring_segments=4
 party._mesh(preview,Vector3.UP*.10,Color("cadcc9"),_next_goal_marker)
 var next_label:=Label3D.new();next_label.text="NEXT";next_label.font_size=24;next_label.pixel_size=.014;next_label.modulate=Color("cadcc9");next_label.outline_size=6;next_label.billboard=BaseMaterial3D.BILLBOARD_ENABLED;next_label.position.y=.85;_next_goal_marker.add_child(next_label)
 _bumps.reset()
 party._sign(Vector3(center().x,floor_y+(19 if _rooftop() else 25),center().y),"BOUNCE BUMP")
 for i in 4:
  var light:=OmniLight3D.new();var light_orbit:=15.0 if _rooftop() else 26.0
  light.position=Vector3(center().x+cos(i*TAU/4)*light_orbit,floor_y+16,center().y+sin(i*TAU/4)*light_orbit)
  light.omni_range=55 if _rooftop() else 85; light.light_energy=2.0; light.shadow_enabled=false; party._world.add_child(light)
 for rider in party.main.local_riders():_pump_serials[party._id(rider)]=int(rider.bounce_pump_serial)
 sync_visuals()
func _trampoline(at: Vector3,r: float,color: Color):
 var body:=StaticBody3D.new(); body.position=at-Vector3.UP*.2; party._world.add_child(body)
 body.set_meta("party_trampoline",true)
 var shape:=CollisionShape3D.new(); var cylinder:=CylinderShape3D.new(); cylinder.radius=r; cylinder.height=.4; shape.shape=cylinder; body.add_child(shape)
 var surface:=SurfaceTool.new();surface.begin(Mesh.PRIMITIVE_TRIANGLES)
 for ring_index in 6:
  for segment in 48:
   var angle:=float(segment)*TAU/48;var next_angle:=float(segment+1)*TAU/48
   var inner:=r*float(ring_index)/6;var outer:=r*float(ring_index+1)/6
   var a:=Vector3(cos(angle)*inner,.20,sin(angle)*inner);var b:=Vector3(cos(next_angle)*inner,.20,sin(next_angle)*inner)
   var c:=Vector3(cos(next_angle)*outer,.20,sin(next_angle)*outer);var d:=Vector3(cos(angle)*outer,.20,sin(angle)*outer)
   for p: Vector3 in [a,c,b,a,d,c]:surface.set_normal(Vector3.UP);surface.set_uv(Vector2(p.x,p.z)/(r*2)+Vector2.ONE*.5);surface.add_vertex(p)
 var membrane:=MeshInstance3D.new();membrane.name="ResponsiveMembrane";membrane.mesh=surface.commit();body.add_child(membrane)
 var material:=ShaderMaterial.new();material.shader=preload("res://party/bounce_membrane.gdshader");material.set_shader_parameter("fabric_color",color.darkened(.55));material.set_shader_parameter("radius",r);material.set_shader_parameter("weave",preload("res://party/arena_art.gd")._texture("fabric"));membrane.material_override=material
 _pad_pulses.append({"material":material,"at":-99.0})
 var rim:=TorusMesh.new(); rim.inner_radius=r-.45; rim.outer_radius=r+.15
 party._mesh(rim,at+Vector3.UP*.03,color,party._world)
 var target:=TorusMesh.new(); target.inner_radius=r*.4; target.outer_radius=r*.4+.15
 party._mesh(target,at+Vector3.UP*.03,color,party._world)
 var tension: Array[Transform3D]=[]
 for i in 24: tension.append(Transform3D(Basis(Vector3.UP,-i*TAU/24),at+Vector3(cos(i*TAU/24)*(r-.4),.1,sin(i*TAU/24)*(r-.4))))
 var spring:=BoxMesh.new(); spring.size=Vector3(.14,.16,.6)
 preload("res://party/arena_kit.gd").instances(party,spring,tension,Color("f5eacb"))
 preload("res://party/arena_kit.gd").trampoline(party,at,r,color)
 _supports(at,r)
 pads.append({"at":at,"radius":r})
func _supports(at: Vector3,radius: float):
 if _rooftop():return
 var parts: Array=[]
 var art: Script=preload("res://party/arena_art.gd")
 for i in 8:
  var angle:=float(i)*TAU/8
  var top:=at+Vector3(cos(angle)*(radius-.7),-1.65,sin(angle)*(radius-.7))
  var foot: Vector3=party._ground(Vector2(top.x,top.z))-Vector3.UP*1.13
  var span:=top.y-foot.y
  if span<=.1:continue
  var post:=CylinderMesh.new();post.top_radius=.12;post.bottom_radius=.22;post.height=span;post.radial_segments=8
  parts.append(art._part(post,(top+foot)*.5))
  parts.append(art._part(art._box(Vector3(.65,.12,.65)),foot))
 art._batch(party._world,parts,art.mat("metal",Color("506e67")))
func _allowed(id: String) -> bool:
 return party._authority() and party.state.get("phase","")=="playing" and not party.state.get("circuit_paused",false) and not party.get_tree().paused and not (party.has_method("preparing_round") and party.preparing_round()) and party.state.roster.has(id) and not party.state.roster[id].get("eliminated",false)
func action(id: String,which: String) -> bool:
 _ensure()
 if party.state.kind=="baseball": return baseball().action(id,which)
 if not _allowed(id): return true
 if which in ["rescue","interact"] and party._clock>=float(party.state.roster[id].ready):
  party.state.roster[id].ready=party._clock+2.0;_recover(id,party._riders(),false)
 # Fire has no meaning in a contact sport. It cannot emit shots or award points.
 return true

func tick(dt: float,riders: Dictionary):
 _ensure()
 if party.state.kind=="baseball": baseball().tick(dt,riders); return
 if party._authority() and party.state.get("phase","")=="playing" and not party.state.get("circuit_paused",false) and not party.get_tree().paused and not (party.has_method("preparing_round") and party.preparing_round()):
  var closes:=float(party.state.arcade.get("goal_closes",0))
  if closes>0 and float(party.state.elapsed)>=closes:_advance_goal()
  elif closes<=0 and float(party.state.elapsed)>=float(party.state.arcade.get("goal_until",INF)):_advance_goal(true)
  _bumps.tick(dt,riders);_rules.tick()
  for id: String in party.state.roster:
   var rider: Node3D=riders.get(id)
   if not is_instance_valid(rider): continue
   var row: Dictionary=party.state.roster[id]
   var fall_speed: float=rider.velocity.y if rider.is_multiplayer_authority() else rider.motion_hint.x
   if rider.global_position.is_finite() and rider.global_position.y<floor_y-1 and fall_speed< -2 and not bool(row.get("bounce_falling",false)):
    row.bounce_falling=true
    row.bounce_fall_at=[rider.global_position.x,floor_y-1,rider.global_position.z]
    party._effect(id,"bounce_fall",rider.global_position,Vector2(rider.velocity.x,rider.velocity.z))
   elif rider.global_position.y>floor_y+.5:row.bounce_falling=false;row.erase("bounce_fall_at")
   if not rider.global_position.is_finite() or rider.global_position.y<floor_y-7:
    _recover(id,riders);continue
   if party._clock<float(_bounce_ready.get(id,0)): continue
   for index in pads.size():
    var pad: Dictionary=pads[index];var at: Vector3=pad.at;var delta:=Vector2(rider.global_position.x-at.x,rider.global_position.z-at.z)
    if delta.length()<float(pad.radius)-.35 and rider.global_position.y>=at.y-.1 and rider.global_position.y<=at.y+.35 and rider.velocity.y<=.2:
     _bounce_ready[id]=party._clock+.45
     row.bounce_seq=int(row.get("bounce_seq",0))+1;row.bounce_pad=index;row.bounce_at=float(party.state.elapsed)
     # Reaching a pad completes the recovery. A later fall belongs to the new
     # jump, rather than an opponent who hit this rider before a safe landing.
     row.bounce_last_hit="";row.bounce_last_hit_at=-99.0
     row.bounce_falling=false;row.erase("bounce_fall_at")
     _gold_landing(id,index,delta.length())
     var slam: String=_rules.landing(id,index,riders)
     party._effect(id,"trampoline",Vector3.ZERO,Vector2.ZERO,slam if slam!="" else "16.5" if delta.length()>float(pad.radius)*.4 else "19.0");break
 sync_visuals()

func sync_visuals():
 if party.state.kind=="baseball": baseball().sync_visuals(); return
 if is_instance_valid(_impact):_impact.observe(party.state)
 for rider in party.main.local_riders():
  var id: String=party._id(rider);var serial:=int(rider.bounce_pump_serial)
  if serial>int(_pump_serials.get(id,serial)):_pump_until[id]=float(party.state.get("elapsed",0))+.9
  _pump_serials[id]=serial
 _sync_gold()
 for id: String in party.state.get("roster",{}):
  var row: Dictionary=party.state.roster[id];var seq:=int(row.get("bounce_seq",0))
  if seq<=int(_seen_bounces.get(id,0)):continue
  _seen_bounces[id]=seq
  var pad:=int(row.get("bounce_pad",-1))
  if pad>=0 and pad<_pad_pulses.size():_pad_pulses[pad].at=float(row.get("bounce_at",party.state.get("elapsed",0)))
 for pulse: Dictionary in _pad_pulses:
  pulse.material.set_shader_parameter("pulse_age",clampf(float(party.state.get("elapsed",0))-float(pulse.at),0,10))
  pulse.material.set_shader_parameter("motion_scale",0.0 if preload("res://player/feel_prefs.gd").reduce_motion() else 1.0)
func finished() -> bool:
 if party.state.kind=="baseball": return baseball().finished()
 return false # A full ninety-second round leaves time to master the movement.
func ahead(a: String,b: String) -> bool:
 var aa: Dictionary=party.state.roster[a]; var bb: Dictionary=party.state.roster[b]
 if int(aa.points)!=int(bb.points): return int(aa.points)>int(bb.points)
 return int(aa.get("best",0))>int(bb.get("best",0)) if party.state.kind=="baseball" else int(aa.hits)<int(bb.hits)
func _nearest_pad(at: Vector3) -> int:
 var chosen:=0;var nearest:=INF
 for i in pads.size():
  var distance:=Vector2(at.x-pads[i].at.x,at.z-pads[i].at.z).length()
  # Prefer the membrane under the rider, rather than a closer centre outside
  # its landing radius. This remains stable throughout the vertical bounce.
  var cost:=maxf(0,distance-float(pads[i].radius))*.9+distance*.1
  if cost<nearest:nearest=cost;chosen=i
 return chosen
func _path_next(from: int,to: int) -> int:
 if from==to:return from
 var queue: Array[int]=[from];var previous: Dictionary={from:-1}
 while not queue.is_empty():
  var at: int=queue.pop_front()
  for neighbor: int in _pad_neighbors[at]:
   if previous.has(neighbor):continue
   previous[neighbor]=at;queue.append(neighbor)
   if neighbor==to:
    var next:=to
    while int(previous[next])!=from:next=int(previous[next])
    return next
 return from
func _next_pad(id: String,current: int,target: Node3D,memory: Dictionary) -> int:
 if is_instance_valid(target) and Vector2(target.position.x-pads[current].at.x,target.position.z-pads[current].at.z).length()>42:
  return _path_next(current,_nearest_pad(target.global_position))
 var seed:=posmod(id.hash()+int(memory.visits)/4,6)
 if current==0:return 1+seed
 if current>=7:
  var best: int=_pad_neighbors[current][0];var distance:=INF
  var toward: Vector3=target.global_position if is_instance_valid(target) else pads[0].at
  for neighbor: int in _pad_neighbors[current]:
   var candidate: float=pads[neighbor].at.distance_squared_to(toward)
   if candidate<distance:distance=candidate;best=neighbor
  return best
 if int(memory.previous)>=7:return 0
 var outer: Array[int]=[]
 for neighbor: int in _pad_neighbors[current]:
  if neighbor>=7:outer.append(neighbor)
 if not outer.is_empty():return outer[posmod(seed+int(memory.visits),outer.size())]
 # Rooftop routes keep the smaller, familiar playground coherent.
 return 1+posmod(current,6) if int(memory.previous)==0 else 0
func _bot_pad_goal(id: String,rider: Node3D,target: Node3D) -> Vector3:
 if pads.is_empty():return Vector3(center().x,floor_y+1,center().y)
 var current:=_nearest_pad(rider.global_position)
 var memory: Dictionary=_bot_routes.get(id,{"goal":-1,"previous":-1,"visits":0,"until":0.0})
 var index: int=memory.goal
 var arrived: bool=index>=0 and index<pads.size() and Vector2(rider.global_position.x-pads[index].at.x,rider.global_position.z-pads[index].at.z).length()<float(pads[index].radius)*.5 and rider.global_position.y<=float(pads[index].at.y)+3 and rider.velocity.y<=1
 if index<0 or index>=pads.size() or arrived or float(party._clock)>=float(memory.until):
  memory.visits=int(memory.visits)+1
  var next:=_next_pad(id,current,target,memory)
  memory.previous=current;memory.goal=next;memory.until=float(party._clock)+8.0
  _bot_routes[id]=memory;index=next
 return pads[index].at+Vector3.UP
func bot_goal(id: String,rider: Node3D) -> Vector3:
 if party.state.kind=="baseball": return baseball().bot_goal(id,rider)
 if pads.is_empty():return Vector3(center().x,floor_y+1,center().y)
 var current:=_nearest_pad(rider.global_position);var goal:=clampi(int(party.state.arcade.get("goal_pad",0)),0,pads.size()-1)
 var next:=_path_next(current,goal)
 for other: String in party.state.roster:
  var rival: Node3D=party._riders().get(other)
  if other==id or _teammate(id,other) or not is_instance_valid(rival) or float(party.state.roster[other].get("shield",0))>0:continue
  var delta:=rival.global_position-rider.global_position
  if Vector2(delta.x,delta.z).length()<5 and absf(delta.y)<2.8 and airborne(rider):return rival.global_position+rival.velocity*.12
 return pads[next].at+Vector3.UP

func guidance_target(id: String) -> Dictionary:
 if party.state.kind=="baseball":return baseball().guidance_target(id)
 if pads.is_empty():return {}
 var index:=clampi(int(party.state.get("arcade",{}).get("goal_pad",0)),0,pads.size()-1)
 var claimed: bool=party.state.get("arcade",{}).get("goal_claims",{}).has(id)
 return {"at":pads[index].at+Vector3.UP*.4,"label":"Gold claimed · Bump rivals" if claimed else "Gold landing +1"}

func status(id: String) -> String:
 if party.state.kind=="baseball": return baseball().status(id)
 var row: Dictionary=party.state.roster[id];var notice: Dictionary=row.get("bounce_notice",{})
 var claimed: bool=party.state.get("arcade",{}).get("goal_claims",{}).has(id)
 var text:=str(notice.get("text","")) if party.state.get("phase","")=="playing" and float(notice.get("until",0))>float(party.state.get("elapsed",0)) else "PUMP!" if pump_active(id) else "FINAL · DOUBLE POINTS" if _rules.final_stretch() else "Gold claimed · Bump rivals away" if claimed else "Land on gold · Bump rivals away"
 return "%s · %d points · %s" % ["Blue" if party.team_of(id)==0 else "Gold",int(row.points),text]

func pump_active(id: String) -> bool:
 return party.state.get("phase","")=="playing" and float(_pump_until.get(id,-1))>float(party.state.get("elapsed",0))

func award(id: String,value: int,kind: String) -> bool:
 if kind not in ["AIR BUMP","GOLD LANDING","RING-OUT","STOMP"] or not _allowed(id):return false
 var row: Dictionary=party.state.roster[id]
 value=clampi(value,1,2)*_rules.multiplier();row.points=mini(99999,int(row.get("points",0))+value)
 var key: String={"AIR BUMP":"air_bumps","GOLD LANDING":"gold_landings","RING-OUT":"ringouts","STOMP":"stomp_hits"}[kind]
 row[key]=int(row.get(key,0))+1
 row.bounce_notice={"text":"+%d %s"%[value,kind],"until":float(party.state.get("elapsed",0))+1.2}
 return true

func camera_points() -> Array:
 if party.state.kind=="baseball": return baseball().camera_points()
 return [Vector3(center().x-orbit(),floor_y,center().y-orbit()),Vector3(center().x+orbit(),floor_y+25,center().y+orbit())]

func team_score(team: int) -> float:
 if party.state.kind=="baseball": return baseball().team_score(team)
 var points:=0.0
 for id in party.state.roster:
  if party.team_of(id)==team: points+=float(party.state.roster[id].points)
 return points

func camera_target(id: String) -> Vector3:
 return baseball().camera_target(id) if party.state.kind=="baseball" else Vector3.INF
func phase_info(id: String,rider: Node3D=null) -> Dictionary:
 return baseball().phase_info(id,rider) if party.state.kind=="baseball" else {}

func _teammate(a: String,b: String) -> bool:
 return party.team_of(a)==party.team_of(b)

func airborne(rider: Node3D) -> bool:
 if float(rider.get("_dive_t"))>0:return true
 for pad: Dictionary in pads:
  var at: Vector3=pad.at
  if Vector2(rider.position.x-at.x,rider.position.z-at.z).length()<float(pad.radius):
   if absf(rider.position.y-at.y)<.65 and absf(rider.velocity.y)<3:return false
 return true

func _return_spot(id: String,riders: Dictionary) -> Vector3:
 var chosen:=Vector3(center().x,floor_y+2,center().y)
 var best:=-INF
 for i in 12:
  var angle:=float(i)*TAU/12
  var at:=Vector3(center().x+cos(angle)*radius()*.75,floor_y+2,center().y+sin(angle)*radius()*.75)
  var distance:=INF
  for other: String in riders:
   if other==id or not is_instance_valid(riders[other]):continue
   distance=minf(distance,at.distance_squared_to(riders[other].global_position))
  if distance>best:best=distance;chosen=at
 return chosen

func _recover(id: String,riders: Dictionary,fell:=true):
 var row: Dictionary=party.state.roster[id];var now:=float(party.state.elapsed)
 if float(row.get("bounce_return_at",-99))>now-.4:return
 var attacker:=str(row.get("bounce_last_hit",""))
 if attacker!="" and party.state.roster.has(attacker) and not _teammate(id,attacker) and now-float(row.get("bounce_last_hit_at",-99))<=4.0:award(attacker,2,"RING-OUT")
 var origin: Vector3=riders[id].global_position if is_instance_valid(riders.get(id)) else spawn(id,0)
 if not origin.is_finite():origin=Vector3(center().x,floor_y,center().y)
 party.state.arcade.ringout_seq=int(party.state.arcade.get("ringout_seq",0))+1
 party.state.arcade.ringout_at_world=row.get("bounce_fall_at",[origin.x,origin.y,origin.z])
 var horizontal: Vector3=riders[id].velocity if is_instance_valid(riders.get(id)) else Vector3.ZERO
 if not horizontal.is_finite():horizontal=Vector3.ZERO
 var direction:=Vector3(horizontal.x,-maxf(6,absf(horizontal.y)),horizontal.z).normalized()
 party.state.arcade.ringout_direction=[direction.x,direction.y,direction.z]
 party.state.arcade.ringout_team=int(row.get("team",0));party.state.arcade.ringout_fall=fell
 row.bounce_falling=false;row.erase("bounce_fall_at")
 row.bounce_return_at=now;row.bounce_last_hit="";row.bounce_last_hit_at=-99.0;row.hits=int(row.get("hits",0))+1;row.shield=1.4
 row.bounce_notice={"text":"BACK IN!","until":now+1.0}
 _bumps.reset(id);_bot_routes.erase(id);_bounce_ready[id]=party._clock+.3
 party._effect(id,"rescue",_return_spot(id,riders),Vector2.ZERO)

func _gold_landing(id: String,index: int,distance: float):
 var state: Dictionary=party.state.arcade;var now:=float(party.state.elapsed)
 if index!=int(state.get("goal_pad",0)) or now<float(state.get("goal_ready",0)) or distance>gold_radius(index) or float(party.state.roster[id].get("shield",0))>0:return
 var claimed: Dictionary=state.get("goal_claims",{})
 if claimed.has(id):return
 if not award(id,1,"GOLD LANDING"):return
 claimed[id]=true;state.goal_claims=claimed
 # Stay together for another bounce cycle. Each rival gets one landing claim,
 # while contact remains useful throughout the short contest.
 if float(state.get("goal_closes",0))<=0:state.goal_closes=now+GOLD_CONTEST_SECONDS
 state.landing_seq=int(state.get("landing_seq",0))+1
 var at: Vector3=pads[index].at;state.landing_at_world=[at.x,at.y,at.z]
func gold_radius(index: int) -> float:
 # Keep the broad membrane forgiving while bringing scoring approaches
 # through one shared landing circle, even on the central trampoline.
 return minf(4.2,float(pads[index].radius)*.55)
func next_goal_pad() -> int:
 var route: Array=ROOF_ROUTE if _rooftop() else GOLD_ROUTE
 return int(route[posmod(int(party.state.arcade.get("goal_step",0))+1,route.size())])

func _advance_goal(return_center:=false):
 var state: Dictionary=party.state.arcade;var route: Array=ROOF_ROUTE if _rooftop() else GOLD_ROUTE
 var step:=posmod(int(state.get("goal_step",0))+1,route.size())
 if return_center:
  while int(route[step])!=0:step=(step+1)%route.size()
 state.goal_step=step;state.goal_pad=int(route[step]);state.goal_ready=float(party.state.elapsed)+.65;state.goal_until=float(party.state.elapsed)+18.0
 state.goal_closes=0.0;state.goal_claims={}

func _sync_gold():
 if not is_instance_valid(_goal_marker) or pads.is_empty():return
 var index:=clampi(int(party.state.get("arcade",{}).get("goal_pad",0)),0,pads.size()-1)
 var left:=maxf(0,float(party.state.get("arcade",{}).get("goal_closes",0))-float(party.state.get("elapsed",0)))
 if is_instance_valid(_next_goal_marker):
  _next_goal_marker.visible=left>0
  if left>0:_next_goal_marker.position=pads[clampi(next_goal_pad(),0,pads.size()-1)].at
 var words: String="GOLD +1 · %ds" % ceili(left) if left>0 else "LAND +1"
 if is_instance_valid(_goal_label):_goal_label.text=words
 if index==_goal_seen:return
 _goal_seen=index
 for child in _goal_marker.get_children():child.free()
 var at: Vector3=pads[index].at;_goal_marker.position=at
 var ring:=TorusMesh.new();ring.inner_radius=gold_radius(index)-.16;ring.outer_radius=gold_radius(index)+.16;ring.rings=48;ring.ring_segments=8
 var edge: MeshInstance3D=party._mesh(ring,Vector3.UP*.14,Color("ffe789"),_goal_marker)
 edge.material_override.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
 _goal_label=Label3D.new();_goal_label.text=words;_goal_label.font_size=42;_goal_label.pixel_size=.017;_goal_label.modulate=Color("ffe789");_goal_label.outline_modulate=Color("183b39");_goal_label.outline_size=9;_goal_label.billboard=BaseMaterial3D.BILLBOARD_ENABLED;_goal_label.position=Vector3(0,1.25,0);_goal_marker.add_child(_goal_label)
 for i in _pad_pulses.size():
  _pad_pulses[i].material.set_shader_parameter("fabric_color",Color("94701f") if i==index else Color("204c50"))

func bot_jump_hint(rider: Node3D) -> bool:
 if rider.velocity.y> -3 or rider._dive_t>0:return false
 for pad: Dictionary in pads:
  var at: Vector3=pad.at;var height:=rider.position.y-at.y
  if height>.45 and height<1.35 and Vector2(rider.position.x-at.x,rider.position.z-at.z).length()<float(pad.radius)-.5:return true
 return false

func bot_dive_hint(id: String,rider: Node3D) -> bool:
 if rider._dive_t>0 or not airborne(rider):return false
 if _rules.bot_wants_stomp(id,rider):return true
 for other: String in party.state.roster:
  var rival: Node3D=party._riders().get(other)
  if other==id or _teammate(id,other) or not is_instance_valid(rival) or float(party.state.roster[other].get("shield",0))>0:continue
  var delta:=rival.global_position-rider.global_position
  if delta.y<.3 and delta.y> -2.3 and Vector2(delta.x,delta.z).length()<3.4 and -rider.global_basis.z.dot(delta.normalized())>.6:return true
 return false
