extends RefCounted
# Host-owned flight games; all movement remains ordinary jetpack physics.
const KINDS:=["jetpack_race","jetpack_battle"]
const CEILING:=44.0
const FLIGHT_STATS:={"speed":9.0,"accel":18.0,"turn":110.0,"hops":0}
const OFFSETS:=[Vector3(0,7,12),Vector3(-22,15,-8),Vector3(-34,24,-36),Vector3(0,32,-58),Vector3(35,24,-36),Vector3(28,15,-4),Vector3(0,8,16)]
# Baked course clearances cover the entire 4.7 m ring plus a 1 m rider margin,
# including foliage without physics colliders. Keep the rim below the flight ceiling.
const COURSE_ALTITUDES:={
 "unity":[7.0,15.0,24.0,32.0,24.0,36.0,20.0],
 "falls":[28.0,28.0,28.0,32.0,28.0,28.0,39.0],
 "downtown":[7.0,27.0,34.0,32.0,34.0,28.0,20.0]
}
var party: Node
var _ceiling_requests: Dictionary={}
var _points_key: String=""
var _points: Array=[]
func _init(owner: Node): party=owner
func center() -> Vector2:
 return {"unity":Vector2(-950,-455),"falls":Vector2(-40,50),"downtown":Vector2(75,-280)}.get(party.state.course,Vector2(-950,-455))
func flight_points() -> Array:
 var key: String="%s:%s" % [party.state.course,party.state.get("round",0)]
 if key==_points_key and not _points.is_empty(): return _points
 var points: Array=[]
 var c:=center()
 for index in OFFSETS.size():
  var offset: Vector3=OFFSETS[index]
  # The third downtown gate follows Main Street, clear of the retained west block.
  if party.state.course=="downtown" and index==2: offset.x=21.0
  var ground: Vector3=party._ground(c+Vector2(offset.x,offset.z))
  var altitude: float=COURSE_ALTITUDES.get(party.state.course,COURSE_ALTITUDES.unity)[index]
  points.append(ground+Vector3.UP*altitude)
 _points_key=key; _points=points
 return points
func spawn(_id: String,index: int) -> Vector3:
 var c:=center()
 var spread:=Vector2((index%3-1)*2.6,24+floorf(index/3.0)*3.0)
 var at: Vector3=party._ground(c+spread)+Vector3.UP*0.3
 if party.state.kind=="jetpack_race":
  # Launch already airborne facing the first gate, rather than beneath it.
  at.y=maxf(at.y,float(flight_points()[0].y)-4.0)
 return at
func prepare_rider(r: Node,row: Dictionary):
 if r.mode!="jetpack": r.mode="jetpack"
 r.allowed=["jetpack"]; r.party_stats=FLIGHT_STATS.duplicate(); r.air_hops_max=0
 r.free_play=true; r.fuel=1.0
 if party.state.phase=="countdown" and r.is_multiplayer_authority():
  var target: Vector3=flight_points()[0]
  r.rotation.y=atan2(-(target.x-r.global_position.x),-(target.z-r.global_position.z))
 # Each owner applies the boundary before movement; the host sends a bounded
 # correction only when a remote snapshot is materially above it.
 if r.is_multiplayer_authority():
  var support: Vector3=party._ground(Vector2(r.global_position.x,r.global_position.z))
  if r.global_position.y>support.y+CEILING:
   r.global_position.y=support.y+CEILING; r.velocity.y=minf(r.velocity.y,0.0)
 if party.state.kind=="jetpack_battle":
  var toy: Node=r.get_node_or_null("PartyToy")
  if toy and toy.get_meta("weapon","")!=row.weapon:
   r.remove_child(toy); toy.queue_free(); toy=null
  if toy==null:
   toy=load("res://party/toy_visuals.gd").weapon(row.weapon)
   toy.set_meta("weapon",row.weapon)
   toy.name="PartyToy"; toy.position=Vector3(0.38,1.05,-0.45); r.add_child(toy)
  if r.is_multiplayer_authority() and not r.get_meta("party_bot",false): _aim_guide(r)

func _human_aim(r: Node) -> Vector3:
 if r.has_meta("party_shot_aim"): return r.get_meta("party_shot_aim")
 return (-r.cam.global_basis.z if is_instance_valid(r.cam) else -r.global_basis.z).normalized()

func _aim_guide(r: Node):
 var guide: Node3D=r.get_node_or_null("PartyAim")
 if guide==null:
  guide=Node3D.new(); guide.name="PartyAim"; r.add_child(guide)
  guide.top_level=true
  var shaft:=CylinderMesh.new(); shaft.top_radius=0.025; shaft.bottom_radius=0.025; shaft.height=10
  var line: MeshInstance3D=party._mesh(shaft,Vector3.ZERO,Color("5fc9b8"),guide)
  line.name="Beam"; line.material_override.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
  var ring:=TorusMesh.new(); ring.inner_radius=0.18; ring.outer_radius=0.23
  var sight: MeshInstance3D=party._mesh(ring,Vector3.ZERO,Color("e8c547"),guide)
  sight.name="Sight"; sight.material_override.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
 var origin: Vector3=r.global_position+Vector3.UP
 var aim: Vector3=_human_aim(r)
 var endpoint: Vector3=origin+aim*10
 var line: Node3D=guide.get_node("Beam")
 line.look_at_from_position(origin+aim*5,endpoint); line.rotate_object_local(Vector3.RIGHT,PI/2)
 var sight: Node3D=guide.get_node("Sight")
 sight.look_at_from_position(endpoint,endpoint+aim); sight.rotate_object_local(Vector3.RIGHT,PI/2)
func build_world():
 var c:=center()
 if party.state.kind=="jetpack_race":
  party.rings=flight_points()
  for i in party.rings.size():
   var torus:=TorusMesh.new(); torus.inner_radius=4.3; torus.outer_radius=4.7
   var ring: Node3D=party._mesh(torus,party.rings[i],party.COLORS[i%6],party._world)
   ring.rotation.x=PI/2
   if i+1<party.rings.size():
    var f: Vector3=(party.rings[i+1]-party.rings[i]).normalized()
    ring.look_at(ring.global_position+f); ring.rotate_object_local(Vector3.RIGHT,PI/2)
   party._sign(party.rings[i]+Vector3.UP*5,"FLIGHT %d"%(i+1))
 else:
  party._sign(party._ground(c)+Vector3.UP*12,"JETPACK TOY BATTLE\nClimb · Aim · Tag")
  for i in 3:
   var offset:=Vector2.from_angle(i*TAU/3)*12
   party._station(party._ground(c+offset),["foam","paint","pickleball"][i],["Foam darts","Paint tags","Pickleballs"][i])
func _recover(id: String,r: Node):
 var row: Dictionary=party.state.roster[id]
 row.shield=3.0
 var at: Vector3=spawn(id,party.state.roster.keys().find(id))
 if party.state.kind=="jetpack_race" and int(row.ring)>0: at=party.rings[int(row.ring)-1]
 row.last=[at.x,at.y,at.z]
 party._effect(id,"rescue",at,Vector2.ZERO)
func tick(dt: float,riders: Dictionary):
 if not party._authority(): return
 var c:=center()
 for id in party.state.roster:
  var r: Node=riders.get(id)
  if not is_instance_valid(r): continue
  var at: Vector3=r.global_position
  var floor: Vector3=party._ground(Vector2(at.x,at.z))
  if not at.is_finite() or at.y<floor.y-5 or Vector2(at.x,at.z).distance_to(c)>110:
   _recover(id,r); continue
  if at.y>floor.y+CEILING:
   if r.is_multiplayer_authority():
    r.global_position.y=floor.y+CEILING; r.velocity.y=minf(r.velocity.y,0.0)
   elif at.y>floor.y+CEILING+2 and party._clock>=float(_ceiling_requests.get(id,0)):
    _ceiling_requests[id]=party._clock+0.25
    party._effect(id,"flight_ceiling",Vector3(0,floor.y+CEILING,0),Vector2.ZERO)
  var row: Dictionary=party.state.roster[id]
  if party.state.kind=="jetpack_race" and float(row.finish)<0 and not party.rings.is_empty():
   var target: Vector3=party.rings[mini(int(row.ring),party.rings.size()-1)]
   var previous:=Vector3(row.last[0],row.last[1],row.last[2]) if row.last.size()==3 else at
   row.last=[at.x,at.y,at.z]
   # Corrections rebase the next sample instead of sweeping through a gate.
   if at.distance_to(previous)>maxf(12.0,40.0*dt): continue
   var closest:=Geometry3D.get_closest_point_to_segment(target,previous,at)
   if target.distance_to(closest)<5.0:
    row.ring+=1
    if row.ring>=party.rings.size(): row.finish=party.state.elapsed; row.points=100
 if party.state.kind=="jetpack_battle": party._projectile_tick(dt,riders)
func action(id: String,which: String) -> bool:
 var r: Node=party._riders().get(id)
 if not is_instance_valid(r): return true
 var row: Dictionary=party.state.roster[id]
 if which=="rescue" or which=="interact" and party.state.kind=="jetpack_race":
  if party._clock>=float(row.ready): row.ready=party._clock+3; _recover(id,r)
  return true
 if which=="interact":
  if party._clock<float(row.pickup): return true
  for station in party.stations:
   if station.kind in party.WEAPONS and r.global_position.distance_to(station.at)<4.5:
    row.weapon="foam" if party.state.config.get("twist","")=="foam_only" else station.kind
    row.pickup=party._clock+1
    var toy: Node=r.get_node_or_null("PartyToy")
    if toy: r.remove_child(toy); toy.queue_free()
    break
  return true
 if which!="use" or party.state.kind!="jetpack_battle" or party._clock<float(row.ready): return true
 var weapon: Dictionary=party.WEAPONS[row.weapon]
 var direction: Vector3=-r.global_basis.z
 if r.get_meta("party_bot",false): direction=r.get_meta("bot_aim",direction)
 else: direction=_human_aim(r)
 direction=direction.normalized()
 row.ready=party._clock+float(weapon.cooldown)
 var origin: Vector3=r.global_position+Vector3.UP
 party.projectiles.append({"owner":id,"at":origin,"vel":direction*float(weapon.speed),"life":2.0,"weapon":row.weapon})
 party._shot(origin,direction,row.weapon)
 return true
func finished() -> bool:
 if party.state.kind=="jetpack_race": return party.state.roster.values().any(func(row): return float(row.finish)>=0)
 return party.state.roster.values().any(func(row): return int(row.points)>=int(party.state.config.score_target))
func ahead(a: String,b: String) -> bool:
 var aa: Dictionary=party.state.roster[a]; var bb: Dictionary=party.state.roster[b]
 if party.state.kind=="jetpack_battle": return aa.points>bb.points or aa.points==bb.points and aa.hits<bb.hits
 if aa.finish>=0 or bb.finish>=0: return aa.finish>=0 and (bb.finish<0 or aa.finish<bb.finish)
 return aa.ring>bb.ring
func bot_goal(id: String,r: Node) -> Vector3:
 if party.state.kind=="jetpack_race": return party.rings[mini(int(party.state.roster[id].ring),party.rings.size()-1)] if not party.rings.is_empty() else spawn(id,0)
 var target: Node=null; var nearest:=INF
 for other in party.state.roster:
  if other==id: continue
  var rider: Node=party._riders().get(other)
  if not is_instance_valid(rider): continue
  var distance: float=r.global_position.distance_squared_to(rider.global_position)
  if distance<nearest: target=rider; nearest=distance
 if target: return target.global_position+Vector3.UP*2
 return party._ground(center())+Vector3.UP*18

func camera_points() -> Array:
 var points:=flight_points()
 points.append(party._ground(center())+Vector3.UP*CEILING)
 return points
