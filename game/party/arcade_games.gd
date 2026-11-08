extends RefCounted
# Dense, simultaneous trampoline combat; baseball delegates to the real bat/ball playground.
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
var _baseball: RefCounted
func _init(owner: Node): party=owner
func center() -> Vector2: return party.venue_center() if party.has_method("venue_center") else CENTER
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
 if party._authority() and not party.state.has("arcade"): party.state.arcade={"targets":{}}
func spawn(id: String,index: int) -> Vector3:
 _ensure()
 if party.state.kind=="baseball": return baseball().spawn(id,index)
 var angle:=index*TAU/maxi(2,party.state.roster.size())
 return Vector3(center().x+cos(angle)*radius()*.55,floor_y+2,center().y+sin(angle)*radius()*.55)
func prepare_rider(rider: Node,row: Dictionary):
 _ensure()
 if party.state.kind=="baseball": baseball().prepare_rider(rider); return
 if rider.mode!="walk": rider.mode="walk"
 rider.allowed=["walk"]; rider.party_stats={"speed":10.5,"accel":30.0,"turn":280.0,"hops":3}; rider.air_hops_max=3
 var toy: Node3D=rider.get_node_or_null("PartyToy")
 if toy==null:
  toy=load("res://party/toy_visuals.gd").weapon("foam"); toy.name="PartyToy"; toy.position=Vector3(.38,1.05,-.45); rider.add_child(toy)
func build_world():
 _ensure(); pads.clear(); targets.clear(); _bounce_ready.clear(); _bot_routes.clear();_pad_neighbors.clear()
 if party.state.kind=="baseball": baseball().build_world(); return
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
 var target_count: int=(4 if party.state.roster.size()==1 else 3 if party.state.roster.size()==2 else 2) if _rooftop() else 5
 for i in target_count:
  var sphere:=SphereMesh.new(); sphere.radius=1.25; sphere.height=2.5
  targets.append(party._mesh(sphere,Vector3.ZERO,Color("ffe273"),party._world))
  var ring:=TorusMesh.new(); ring.inner_radius=1.4; ring.outer_radius=1.65
  party._mesh(ring,Vector3.ZERO,Color("f38eb9"),targets[-1])
 party._sign(Vector3(center().x,floor_y+(19 if _rooftop() else 25),center().y),"BOUNCE BLASTERS")
 for i in 4:
  var light:=OmniLight3D.new();var light_orbit:=15.0 if _rooftop() else 26.0
  light.position=Vector3(center().x+cos(i*TAU/4)*light_orbit,floor_y+16,center().y+sin(i*TAU/4)*light_orbit)
  light.omni_range=55 if _rooftop() else 85; light.light_energy=2.0; light.shadow_enabled=false; party._world.add_child(light)
 sync_visuals()
func _trampoline(at: Vector3,r: float,color: Color):
 var body:=StaticBody3D.new(); body.position=at-Vector3.UP*.2; party._world.add_child(body)
 var shape:=CollisionShape3D.new(); var cylinder:=CylinderShape3D.new(); cylinder.radius=r; cylinder.height=.4; shape.shape=cylinder; body.add_child(shape)
 var mesh:=CylinderMesh.new(); mesh.top_radius=r; mesh.bottom_radius=r; mesh.height=.4
 var membrane: MeshInstance3D=party._mesh(mesh,Vector3.ZERO,Color("273d47"),body)
 membrane.material_override=preload("res://party/arena_art.gd").mat("fabric",color.darkened(.6))
 var rim:=TorusMesh.new(); rim.inner_radius=r-.45; rim.outer_radius=r+.15
 party._mesh(rim,at+Vector3.UP*.03,color,party._world)
 var target:=TorusMesh.new(); target.inner_radius=r*.4; target.outer_radius=r*.4+.15
 party._mesh(target,at+Vector3.UP*.03,color,party._world)
 var tension: Array[Transform3D]=[]
 for i in 24: tension.append(Transform3D(Basis(Vector3.UP,-i*TAU/24),at+Vector3(cos(i*TAU/24)*(r-.4),.1,sin(i*TAU/24)*(r-.4))))
 var spring:=BoxMesh.new(); spring.size=Vector3(.14,.16,.6)
 preload("res://party/arena_kit.gd").instances(party,spring,tension,Color("f5eacb"))
 preload("res://party/arena_kit.gd").trampoline(party,at,r,color)
 pads.append({"at":at,"radius":r})
func _allowed(id: String) -> bool:
 return party._authority() and party.state.get("phase","")=="playing" and not party.state.get("circuit_paused",false) and not party.get_tree().paused and not (party.has_method("preparing_round") and party.preparing_round()) and party.state.roster.has(id) and not party.state.roster[id].get("eliminated",false)
func action(id: String,which: String) -> bool:
 _ensure()
 if party.state.kind=="baseball": return baseball().action(id,which)
 if not _allowed(id): return true
 var row: Dictionary=party.state.roster[id]
 if which in ["rescue","interact"]:
  if float(row.ready)<=party._clock:
   _bot_routes.erase(id)
   row.ready=party._clock+2; party._effect(id,"rescue",spawn(id,party.state.roster.keys().find(id)),Vector2.ZERO)
  return true
 if which!="use" or party._clock<float(row.ready): return true
 var rider: Node3D=party._riders().get(id)
 if not is_instance_valid(rider): return true
 row.ready=party._clock+.38
 var aim: Vector3=rider.get_meta("party_shot_aim",rider.get_meta("bot_aim",-rider.cam.global_basis.z if is_instance_valid(rider.cam) else -rider.global_basis.z))
 var origin:=rider.global_position+Vector3.UP
 # Human aim was resolved on the firing device before its authoritative RPC.
 if not rider.get_meta("party_bot",false): aim=_assisted_aim(id,rider,origin,aim)
 var airborne: bool=not rider.is_on_floor() and rider.global_position.y>floor_y+2.5
 row.shot_seq=int(row.get("shot_seq",0))+1
 party.projectiles.append({"owner":id,"at":origin,"vel":aim.normalized()*27,"life":2.0,"weapon":"foam","airborne":airborne}); party._shot(origin,aim.normalized(),"foam")
 return true
func _target_at(index: int,ahead:=0.0) -> Vector3:
 var angle: float=(float(party.state.elapsed)+ahead)*((.4 if index%2==0 else -.35) if _rooftop() else (.14 if index%2==0 else -.12))+index*TAU/maxi(1,targets.size())
 var reach: float=radius()*.7 if _rooftop() else [11.0,27.0,43.0,27.0,43.0][index%5]
 return Vector3(center().x+cos(angle)*reach,floor_y+8+sin(angle*1.7+index)*3,center().y+sin(angle)*reach)
func _targets_tick(dt: float):
 var spent: Array=[]
 for i in targets.size():
  if float(party.state.arcade.targets.get(str(i),0))>float(party.state.elapsed): continue
  var at:=_target_at(i)
  for shot in party.projectiles:
   if shot in spent: continue
   var delta: Vector3=shot.vel*dt
   var closest: Vector3=shot.at+delta*clampf((at-shot.at).dot(delta)/maxf(.0001,delta.length_squared()),0,1)
   if closest.distance_to(at)>1.5: continue
   award(str(shot.owner),bool(shot.get("airborne",false)),"balloon")
   party.state.arcade.targets[str(i)]=float(party.state.elapsed)+3.0; spent.append(shot); break
 for shot in spent: party.projectiles.erase(shot)
func tick(dt: float,riders: Dictionary):
 _ensure()
 if party.state.kind=="baseball": baseball().tick(dt,riders); return
 if party._authority() and party.state.get("phase","")=="playing" and not party.state.get("circuit_paused",false) and not party.get_tree().paused and not (party.has_method("preparing_round") and party.preparing_round()):
  for id in party.state.roster:
   var rider: Node3D=riders.get(id)
   if not is_instance_valid(rider): continue
   if rider.global_position.y<floor_y-7:
    _bot_routes.erase(id)
    party.state.roster[id].hits+=1; party.state.roster[id].shield=1.2; party._effect(id,"rescue",spawn(id,party.state.roster.keys().find(id)),Vector2.ZERO)
   if party._clock<float(_bounce_ready.get(id,0)): continue
   for pad in pads:
    var at: Vector3=pad.at; var delta:=Vector2(rider.global_position.x-at.x,rider.global_position.z-at.z)
    if delta.length()<float(pad.radius)-.35 and rider.global_position.y>=at.y-.1 and rider.global_position.y<=at.y+1.35 and rider.velocity.y<=.2:
     _bounce_ready[id]=party._clock+.45
     party.state.roster[id].bounce_seq=int(party.state.roster[id].get("bounce_seq",0))+1
     party._effect(id,"trampoline",Vector3.ZERO,Vector2.ZERO,"16.5" if delta.length()>float(pad.radius)*.4 else "19.0"); break
  _targets_tick(dt); party._projectile_tick(dt,riders)
 sync_visuals()
func sync_visuals():
 if party.state.kind=="baseball": baseball().sync_visuals(); return
 for i in targets.size():
  targets[i].position=_target_at(i); targets[i].visible=float(party.state.get("arcade",{}).get("targets",{}).get(str(i),0))<=float(party.state.elapsed)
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
 var target: Node3D; var nearest:=INF
 for other in party.state.roster:
  var r: Node3D=party._riders().get(other)
  if other==id or not is_instance_valid(r) or _teammate(id,other): continue
  var d:=rider.global_position.distance_squared_to(r.global_position)
  if d<nearest: target=r; nearest=d
 var aim:=Vector3.ZERO
 if is_instance_valid(target) and nearest<=46.0*46.0: aim=target.global_position+Vector3.UP+target.velocity*minf(.8,sqrt(nearest)/27.0)-(rider.global_position+Vector3.UP)
 else:
  var best:=INF
  for i in targets.size():
   if float(party.state.arcade.targets.get(str(i),0))>float(party.state.elapsed):continue
   var at:=_target_at(i);var distance:=rider.global_position.distance_squared_to(at)
   if distance<best and distance<=46.0*46.0:best=distance;aim=_target_at(i,minf(.9,sqrt(distance)/27.0))-rider.global_position-Vector3.UP
 if aim.length_squared()>.1: rider.set_meta("bot_aim",aim.normalized()); action(id,"use")
 return _bot_pad_goal(id,rider,target)
func guidance_target(id: String) -> Dictionary: return baseball().guidance_target(id) if party.state.kind=="baseball" else {}
func status(id: String) -> String:
 if party.state.kind=="baseball": return baseball().status(id)
 var row: Dictionary=party.state.roster[id]
 var notice: Dictionary=row.get("bounce_notice",{})
 var text:=str(notice.get("text","")) if party.state.get("phase","")=="playing" and float(notice.get("until",0))>float(party.state.get("elapsed",0)) else "Air shots ×2"
 return "%d points · %s" % [int(row.points),text]

func award(id: String,airborne: bool,kind: String) -> bool:
 if kind not in ["tag","balloon"] or not _allowed(id):return false
 var row: Dictionary=party.state.roster[id]
 var value:=2 if airborne else 1
 row.points=int(row.get("points",0))+value
 row.bounce_notice={"text":"+%d %s%s"%[value,"AIR " if airborne else "",kind.to_upper()],"until":float(party.state.get("elapsed",0))+1.3}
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
func phase_info(id: String) -> Dictionary:
 return baseball().phase_info(id) if party.state.kind=="baseball" else {}

func _teammate(a: String,b: String) -> bool:
 return party.team_of(a)==party.team_of(b)
func _assisted_aim(id: String,rider: Node3D,origin: Vector3,raw: Vector3) -> Vector3:
 var forward:=raw.normalized()
 var best:=.68
 var chosen:=Vector3.ZERO
 var candidates: Array=[]
 for other in party.state.roster:
  var actor: Node3D=party._riders().get(other)
  if other!=id and not _teammate(id,other) and is_instance_valid(actor) and float(party.state.roster[other].shield)<=0:
   var distance:=origin.distance_to(actor.global_position+Vector3.UP)
   candidates.append(actor.global_position+Vector3.UP+actor.velocity*minf(.5,distance/27.0))
 for i in targets.size():
  if float(party.state.arcade.targets.get(str(i),0))<=float(party.state.elapsed):
   var distance: float=origin.distance_to(_target_at(i))
   candidates.append(_target_at(i,minf(.9,distance/27.0)))
 var exclude: Array[RID]=[]
 for actor in party._riders().values():
  if actor is CollisionObject3D: exclude.append(actor.get_rid())
 for at: Vector3 in candidates:
  var delta:=at-origin
  if delta.length()<1 or delta.length()>46: continue
  var horizontal:=Vector3(delta.x,0,delta.z).normalized()
  var facing:=Vector3(forward.x,0,forward.z).normalized()
  var alignment:=facing.dot(horizontal)
  if alignment<=best: continue
  var query:=PhysicsRayQueryParameters3D.create(origin,at,1);query.exclude=exclude
  if not party.get_world_3d().direct_space_state.intersect_ray(query).is_empty(): continue
  best=alignment;chosen=delta.normalized()
 return chosen if chosen!=Vector3.ZERO else forward
