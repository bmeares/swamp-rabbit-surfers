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
var _prop_bounce: Dictionary={}
var _baseball: RefCounted
func _init(owner: Node): party=owner
func center() -> Vector2: return party.venue_center() if party.has_method("venue_center") else CENTER
func baseball() -> RefCounted:
 if _baseball==null: _baseball=preload("res://party/bat_chaos.gd").new(party)
 return _baseball
func visual_time() -> float: return baseball().visual_time() if party.state.kind=="baseball" else float(party.state.get("elapsed",0))
func radius() -> float: return 12.0+minf(3,maxi(0,party.state.roster.size()-2)*.75)
func orbit() -> float: return radius()+7.2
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
 _ensure(); pads.clear(); targets.clear(); _bounce_ready.clear(); _prop_bounce.clear()
 if party.state.kind=="baseball": baseball().build_world(); return
 var world: Node=party.main.get_node_or_null("World")
 if world:
  var lease:=preload("res://party/scenery_lease.gd").new();lease.name="BounceSceneryLease";party._world.add_child(lease)
  lease.setup(world,Rect2(center()-Vector2.ONE*32,Vector2.ONE*64))
 for pad in ARENA.layout(center(),floor_y): _trampoline(pad.at,pad.radius,pad.color)
 for i in (4 if party.state.roster.size()==1 else 3 if party.state.roster.size()==2 else 2):
  var sphere:=SphereMesh.new(); sphere.radius=1.25; sphere.height=2.5
  targets.append(party._mesh(sphere,Vector3.ZERO,Color("ffe273"),party._world))
  var ring:=TorusMesh.new(); ring.inner_radius=1.4; ring.outer_radius=1.65
  party._mesh(ring,Vector3.ZERO,Color("f38eb9"),targets[-1])
 if party._authority() and party.has_method("toybox"):
  for i in clampi(party.state.roster.size()+2,4,8):
   var angle:=i*TAU/8
   party.toybox().spawn_prop("bounce_toy_"+str(i),"ball" if i%2==0 else "crate",Vector3(center().x+cos(angle)*6,floor_y+2,center().y+sin(angle)*6),{"radius":.65,"size":Vector3(1.2,1.2,1.2),"mass":1.2,"bounce":.8,"color":party.COLORS[i%6]})
 party._sign(Vector3(center().x,floor_y+19,center().y),"BOUNCE BLASTERS")
 for i in 4:
  var light:=OmniLight3D.new(); light.position=Vector3(center().x+cos(i*TAU/4)*15,floor_y+16,center().y+sin(i*TAU/4)*15)
  light.omni_range=55; light.light_energy=2.0; light.shadow_enabled=false; party._world.add_child(light)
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
 return party._authority() and party.state.get("phase","")=="playing" and not party.state.get("circuit_paused",false) and not party.get_tree().paused and party.state.roster.has(id) and not party.state.roster[id].get("eliminated",false)
func action(id: String,which: String) -> bool:
 _ensure()
 if party.state.kind=="baseball": return baseball().action(id,which)
 if not _allowed(id): return true
 var row: Dictionary=party.state.roster[id]
 if which in ["rescue","interact"]:
  if float(row.ready)<=party._clock:
   row.ready=party._clock+2; party._effect(id,"rescue",spawn(id,party.state.roster.keys().find(id)),Vector2.ZERO)
  return true
 if which!="use" or party._clock<float(row.ready): return true
 var rider: Node3D=party._riders().get(id)
 if not is_instance_valid(rider): return true
 row.ready=party._clock+.38
 var aim: Vector3=rider.get_meta("party_shot_aim",rider.get_meta("bot_aim",-rider.cam.global_basis.z if is_instance_valid(rider.cam) else -rider.global_basis.z))
 var origin:=rider.global_position+Vector3.UP
 # Shared camera has no per-seat crosshair: steer the body, with gentle vertical assist.
 if not rider.get_meta("party_bot",false): aim=_assisted_aim(id,rider,origin,aim)
 var airborne: bool=not rider.is_on_floor() and rider.global_position.y>floor_y+2.5
 row.shot_seq=int(row.get("shot_seq",0))+1
 party.projectiles.append({"owner":id,"at":origin,"vel":aim.normalized()*27,"life":2.0,"weapon":"foam","airborne":airborne}); party._shot(origin,aim.normalized(),"foam")
 return true
func _target_at(index: int) -> Vector3:
 var angle:=float(party.state.elapsed)*(.4 if index%2==0 else -.35)+index*TAU/maxi(1,targets.size())
 return Vector3(center().x+cos(angle)*radius()*.7,floor_y+8+sin(angle*1.7+index)*3,center().y+sin(angle)*radius()*.7)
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
   if party.state.roster.has(shot.owner): party.state.roster[shot.owner].points+=2 if shot.get("airborne",false) else 1
   party.state.arcade.targets[str(i)]=float(party.state.elapsed)+3.0; spent.append(shot); break
 for shot in spent: party.projectiles.erase(shot)
func _bounce_props():
 if not party.has_method("toybox"): return
 for i in clampi(party.state.roster.size()+2,4,8):
  var id: String="bounce_toy_"+str(i); var body: RigidBody3D=party.toybox().body(id)
  if not is_instance_valid(body): continue
  if body.global_position.y<floor_y-7:
   party.toybox().reset_prop(id,Vector3(center().x,floor_y+3,center().y)); continue
  if float(_prop_bounce.get(id,0))>party._clock or body.linear_velocity.y>1: continue
  for pad in pads:
   if Vector2(body.global_position.x-pad.at.x,body.global_position.z-pad.at.z).length()<float(pad.radius)-.4 and body.global_position.y<float(pad.at.y)+1.1 and body.global_position.y>float(pad.at.y)-.1:
    party.toybox().impulse_prop(id,Vector3.UP*(12-body.linear_velocity.y)*body.mass); _prop_bounce[id]=party._clock+.5; break
func tick(dt: float,riders: Dictionary):
 _ensure()
 if party.state.kind=="baseball": baseball().tick(dt,riders); return
 if party._authority() and party.state.get("phase","")=="playing":
  for id in party.state.roster:
   var rider: Node3D=riders.get(id)
   if not is_instance_valid(rider): continue
   if rider.global_position.y<floor_y-7:
    party.state.roster[id].hits+=1; party.state.roster[id].shield=1.2; party._effect(id,"rescue",spawn(id,party.state.roster.keys().find(id)),Vector2.ZERO)
   if party._clock<float(_bounce_ready.get(id,0)): continue
   for pad in pads:
    var at: Vector3=pad.at; var delta:=Vector2(rider.global_position.x-at.x,rider.global_position.z-at.z)
    if delta.length()<float(pad.radius)-.35 and rider.global_position.y>=at.y-.1 and rider.global_position.y<=at.y+1.35 and rider.velocity.y<=.2:
     _bounce_ready[id]=party._clock+.45
     party.state.roster[id].bounce_seq=int(party.state.roster[id].get("bounce_seq",0))+1
     party._effect(id,"trampoline",Vector3.ZERO,Vector2.ZERO,"16.5" if delta.length()>float(pad.radius)*.4 else "19.0"); break
  _targets_tick(dt); party._projectile_tick(dt,riders); _bounce_props()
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
func bot_goal(id: String,rider: Node3D) -> Vector3:
 if party.state.kind=="baseball": return baseball().bot_goal(id,rider)
 var target: Node3D; var nearest:=INF
 for other in party.state.roster:
  var r: Node3D=party._riders().get(other)
  if other==id or not is_instance_valid(r) or _teammate(id,other): continue
  var d:=rider.global_position.distance_squared_to(r.global_position)
  if d<nearest: target=r; nearest=d
 var goal:=Vector3(center().x,floor_y+1,center().y)
 var aim:=Vector3.ZERO
 if is_instance_valid(target): aim=target.global_position+Vector3.UP+target.velocity*(sqrt(nearest)/27.0)-(rider.global_position+Vector3.UP)
 else:
  for i in targets.size():
   if float(party.state.arcade.targets.get(str(i),0))<=float(party.state.elapsed): aim=_target_at(i)-rider.global_position-Vector3.UP; break
 if aim.length_squared()>.1: rider.set_meta("bot_aim",aim.normalized()); action(id,"use")
 # Close orbits preserve encounters rather than sending everybody to a distant satellite.
 goal.x+=sin(party._clock*.55+id.hash())*radius()*.65; goal.z+=cos(party._clock*.55+id.hash())*radius()*.65
 return goal
func guidance_target(id: String) -> Dictionary: return baseball().guidance_target(id) if party.state.kind=="baseball" else {}
func status(id: String) -> String:
 if party.state.kind=="baseball": return baseball().status(id)
 return "%d points · Air tags ×2" % int(party.state.roster[id].points)
func camera_points() -> Array:
 if party.state.kind=="baseball": return baseball().camera_points()
 return [Vector3(center().x-orbit()-6,floor_y,center().y-orbit()-6),Vector3(center().x+orbit()+6,floor_y+19,center().y+orbit()+6)]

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
 if party.camera_view()=="shared": forward=-rider.global_basis.z;forward.y=0;forward=forward.normalized()
 var best:=.68
 var chosen:=Vector3.ZERO
 var candidates: Array=[]
 for other in party.state.roster:
  var actor: Node3D=party._riders().get(other)
  if other!=id and not _teammate(id,other) and is_instance_valid(actor) and float(party.state.roster[other].shield)<=0:
   var distance:=origin.distance_to(actor.global_position+Vector3.UP)
   candidates.append(actor.global_position+Vector3.UP+actor.velocity*minf(.5,distance/27.0))
 for i in targets.size():
  if float(party.state.arcade.targets.get(str(i),0))<=float(party.state.elapsed): candidates.append(_target_at(i))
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
