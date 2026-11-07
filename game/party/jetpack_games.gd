extends RefCounted
# Host-owned flight games; all movement remains ordinary jetpack physics.
const KINDS:=["jetpack_race","jetpack_battle"]
const CEILING:=44.0
const FLIGHT_STATS:={"speed":8.0,"accel":14.0,"turn":130.0,"hops":0,"flight_float":true}
# Wide seven-hoop sky lanes, with no overlapping collection volumes. The original
# opening and return hoops were only four metres apart.
const OFFSETS:=[Vector3(0,0,0),Vector3(-75,0,-45),Vector3(-110,3,-125),Vector3(0,0,-190),Vector3(105,0,-130),Vector3(115,2,-35),Vector3(50,0,55)]
# Baked world-space lanes clear the complete gate and rider margin above the
# streamed buildings/crowns. Every peer and renderer gets identical coordinates.
const COURSE_HEIGHTS:={"unity":44.0,"falls":90.0,"downtown":76.0}
const ARENA_MARGIN:=45.0
const SKY_SPEED:=10.0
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
 var lane_y: float=float(COURSE_HEIGHTS.get(party.state.course,44.0))
 for offset: Vector3 in OFFSETS:
  points.append(Vector3(c.x+offset.x,lane_y+offset.y,c.y+offset.z))
 _points_key=key; _points=points; _ceiling_requests.clear()
 return points

func play_bounds() -> Rect2:
 var points:=flight_points()
 var bounds:=Rect2(Vector2(points[0].x,points[0].z),Vector2.ZERO)
 for point: Vector3 in points: bounds=bounds.expand(Vector2(point.x,point.z))
 return bounds.grow(ARENA_MARGIN)

func ceiling_y(at: Vector3) -> float:
 if party.state.kind!="jetpack_race": return party._ground(Vector2(at.x,at.z)).y+CEILING
 var top: float=flight_points()[0].y
 for point: Vector3 in flight_points(): top=maxf(top,point.y)
 return top+14.0

func spawn(_id: String,index: int) -> Vector3:
 var c:=center()
 var spread:=Vector2((index%3-1)*2.6,26+floorf(index/3.0)*3.0)
 if party.state.kind=="jetpack_race":
  # Launch level with the first hoop, directly facing the roomy opening.
  var first: Vector3=flight_points()[0]
  return first+Vector3(spread.x,-1.5,spread.y)
 return party._ground(c+spread)+Vector3.UP*.3
func prepare_rider(r: Node,row: Dictionary):
 if r.mode!="jetpack": r.mode="jetpack"
 r.allowed=["jetpack"]; r.party_stats=FLIGHT_STATS.duplicate(); r.air_hops_max=0
 if party.state.kind=="jetpack_race": r.party_stats.speed=SKY_SPEED
 r.free_play=true; r.fuel=1.0
 if party.state.phase=="countdown" and r.is_multiplayer_authority():
  var target: Vector3=flight_points()[0]
  r.rotation.y=atan2(-(target.x-r.global_position.x),-(target.z-r.global_position.z))
 # Each owner applies the boundary before movement; the host sends a bounded
 # correction only when a remote snapshot is materially above it.
 if r.is_multiplayer_authority():
  var top:=ceiling_y(r.global_position)
  if r.global_position.y>top:
   r.global_position.y=top; r.velocity.y=minf(r.velocity.y,0.0)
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
  var route=load("res://party/route_visuals.gd").new()
  route.build(party,party.rings,true,spawn("",0))
  for i in party.rings.size():
   if i in [2,5]: party._sign(party.rings[i]+Vector3.UP*5,"GOLD · 3 TREASURE")
  party._sign(party._ground(c)+Vector3.UP*15,"SKY TREASURE · ANY HOOP COUNTS")
 else:
  party._sign(party._ground(c)+Vector3.UP*12,"JETPACK TOY BATTLE\nClimb · Aim · Tag")
  for i in 3:
   var offset:=Vector2.from_angle(i*TAU/3)*12
   party._station(party._ground(c+offset),["foam","paint","pickleball"][i],["Foam darts","Paint tags","Pickleballs"][i])
func _recover(id: String,r: Node):
 var row: Dictionary=party.state.roster[id]
 row.shield=3.0
 var at: Vector3=spawn(id,party.state.roster.keys().find(id))
 # Return to the safe launch, never inside a missed ring.
 row.last=[at.x,at.y,at.z]
 party._effect(id,"rescue",at,Vector2.ZERO)
func tick(dt: float,riders: Dictionary):
 if not party._authority() or party.state.get("phase","")!="playing" or party.get_tree().paused or party.state.get("circuit_paused",false): return
 var c:=center()
 for id in party.state.roster:
  var r: Node=riders.get(id)
  if not is_instance_valid(r): continue
  var at: Vector3=r.global_position
  if not at.is_finite():
   _recover(id,r); continue
  var floor: Vector3=party._ground(Vector2(at.x,at.z))
  var outside: bool=not play_bounds().has_point(Vector2(at.x,at.z)) if party.state.kind=="jetpack_race" else Vector2(at.x,at.z).distance_to(c)>110
  if at.y<floor.y-5 or outside:
   _recover(id,r); continue
  var top:=ceiling_y(at)
  if at.y>top:
   if r.is_multiplayer_authority():
    r.global_position.y=top; r.velocity.y=minf(r.velocity.y,0.0)
   elif at.y>top+2 and party._clock>=float(_ceiling_requests.get(id,0)):
    _ceiling_requests[id]=party._clock+0.25
    party._effect(id,"flight_ceiling",Vector3(0,top,0),Vector2.ZERO)
  var row: Dictionary=party.state.roster[id]
  if party.state.kind=="jetpack_race":
   if float(row.get("set_ready",0))>float(party.state.elapsed): continue
   var collected: Array=row.get("collected",[])
   var previous:=Vector3(row.last[0],row.last[1],row.last[2]) if row.last.size()==3 else at
   row.last=[at.x,at.y,at.z]
   if at.distance_to(previous)>maxf(12.0,40.0*dt): continue
   for index in party.rings.size():
    if index in collected: continue
    var closest:=Geometry3D.get_closest_point_to_segment(party.rings[index],previous,at)
    if party.rings[index].distance_to(closest)<5.5:
     collected.append(index); row.ring+=1; row.points+=3 if index in [2,5] else 1
     break # A physical pass collects one hoop, even after a correction rebases it.
   row.collected=collected
   if collected.size()==party.rings.size():
    row.points+=3; row.collected=[]; row.set_ready=float(party.state.elapsed)+2.0

 if party.state.kind=="jetpack_battle": party._projectile_tick(dt,riders)
func action(id: String,which: String) -> bool:
 if not party._authority() or party.state.get("phase","")!="playing" or party.get_tree().paused or party.state.get("circuit_paused",false) or not party.state.roster.has(id): return true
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
 if party.state.kind=="jetpack_race": return false
 return party.state.roster.values().any(func(row): return int(row.points)>=int(party.state.config.score_target))
func ahead(a: String,b: String) -> bool:
 var aa: Dictionary=party.state.roster[a]; var bb: Dictionary=party.state.roster[b]
 if party.state.kind in KINDS: return aa.points>bb.points or aa.points==bb.points and aa.hits<bb.hits
 if aa.finish>=0 or bb.finish>=0: return aa.finish>=0 and (bb.finish<0 or aa.finish<bb.finish)
 return aa.ring>bb.ring
func bot_goal(id: String,r: Node) -> Vector3:
 if party.state.kind=="jetpack_race": return treasure_target(id,r)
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
 var points: Array=flight_points().duplicate()
 points.append(Vector3(center().x,ceiling_y(points[0]),center().y))
 return points

func treasure_target(id: String,r: Node3D) -> Vector3:
 var collected: Array=party.state.roster[id].get("collected",[])
 var best: Vector3=flight_points()[0]; var distance:=INF
 # The first objective is always the hoop directly ahead of the launch.
 if int(party.state.roster[id].ring)==0: return best
 for i in flight_points().size():
  if i in collected: continue
  var d: float=r.global_position.distance_squared_to(flight_points()[i])
  if d<distance: best=flight_points()[i]; distance=d
 return best
func guidance_target(id: String) -> Dictionary:
 if party.state.kind!="jetpack_race": return {}
 var rider: Node3D=party._riders().get(id)
 if not is_instance_valid(rider): return {}
 return {"at":treasure_target(id,rider),"label":"TREASURE · ANY HOOP COUNTS","color":Color("5fffe0")}
func status(id: String) -> String:
 var row: Dictionary=party.state.roster[id]
 return "%d treasure · %d / %d hoops · Gold = 3" % [int(row.points),row.get("collected",[]).size(),flight_points().size()] if party.state.kind=="jetpack_race" else "%d tags" % int(row.points)
