extends RefCounted
# Greenville Cup: a real trail sprint and a continuous team basket relay.
# Host snapshots contain all route heights and scoring; clients only draw them.
const ROUTES=preload("res://party/greenville_routes.gd")
const COLORS:=[Color("70baf0"),Color("e8c547")]
const TRAIL_SPEED:=14.0
const GATE_SPACING:=90.0
const TRAIL_HALF_WIDTH:=3.2
const OFF_TRAIL_GRACE:=2.0
const OFF_TRAIL_RETURN:=4.0
const OFF_TRAIL_PENALTY:=3.0
const BASKET_PREFIX:="market_basket_"
var party: Node
var _round:=-1
var points: Array[Vector3]=[]
var gates: Array[int]=[]
var distances: Array[float]=[]
var stops: Array[Vector3]=[]
var _bounds:=Rect2()
var _basket_labels: Dictionary={}
func _init(owner: Node): party=owner
static func start_xz(kind: String) -> Vector2: return ROUTES.start_xz(kind)
func _playing() -> bool:
 return party._authority() and party.state.get("phase","")=="playing" and not party.state.get("circuit_paused",false) and not party.get_tree().paused
func _team(id: String) -> int:
 return int(party.team_of(id)) if party.has_method("team_of") else int(party.state.roster.get(id,{}).get("team",0))
func _surface(xz: Vector2,trail:=false) -> Vector3:
 var world: Node=party.main.get_node_or_null("World") if party.main else null
 var ground: Vector3=party._ground(xz)-Vector3.UP*1.2
 if trail and world and world.has_method("ground_y"):
  ground=Vector3(xz.x,world.ground_y(xz,true),xz.y)
 if trail and party.main is Node3D and party.main.is_inside_tree():
  # Falls Park's authored slabs and the truss decks have real tops slightly
  # above their terrain/paint sample. Read that nearby walkable surface, never
  # an overhead bridge deck, so starts and arrows meet the actual ground.
  # The north Falls SRT slabs sit above their old raster sampling; this narrow
  # rectangle ends before Liberty Bridge and is far beyond S Main Street.
  var excluded: Array[RID]=[]
  if party.has_method("_riders"):
   for actor in party._riders().values():
    if actor is CollisionObject3D: excluded.append(actor.get_rid())
  var max_lift:=3.4 if Rect2(-35,-15,45,85).has_point(xz) else .85
  var query:=PhysicsRayQueryParameters3D.create(ground+Vector3.UP*(max_lift+.05),ground-Vector3.UP*1.0,1,excluded)
  var hit: Dictionary=party.main.get_world_3d().direct_space_state.intersect_ray(query)
  if not hit.is_empty() and hit.normal.y>.65 and absf(hit.position.y-ground.y)<max_lift: ground.y=hit.position.y
 return ground+Vector3.UP*.15

func _array(at: Vector3) -> Array: return [at.x,at.y,at.z]
func _vec(value: Variant) -> Vector3:
 if value is Vector3: return value
 return Vector3(value[0],value[1],value[2]) if value is Array and value.size()==3 else Vector3.INF
func _rows():
 var used: Array=[]
 for row in party.state.roster.values():
  if row.has("event_seat"): used.append(int(row.event_seat))
 for id in party.state.roster:
  var row: Dictionary=party.state.roster[id]
  if not row.has("event_seat"):
   var seat:=0
   while seat in used: seat+=1
   row.event_seat=seat;used.append(seat)
  if not row.has("trail_nav"): row.trail_nav=0;row.drafting=false;row.relay_deliveries=0;row.relay_stops=0;row.relay_drops=0;row.relay_passes=0
  if not row.has("trail_penalty"): row.trail_penalty=0.0;row.trail_off_time=0.0;row.trail_slow=false;row.trail_on_last=true;row.trail_off_returns=0;row.trail_penalty_until=0.0
func _ensure():
 _rows()
 if _round==int(party.state.round): return
 _round=int(party.state.round);points.clear();gates.clear();distances.clear();stops.clear();_basket_labels.clear()
 if not party.state.has("greenville"):
  var raw: Array=ROUTES.TRAIL if party.state.kind=="trail_sprint" else ROUTES.MARKET
  var route: Array=[]
  for xz in ROUTES.sampled(raw): route.append(_array(_surface(xz,party.state.kind=="trail_sprint")))
  var station_points: Array=[]
  for index in ROUTES.STOP_INDICES: station_points.append(_array(_surface(ROUTES.MARKET[index])))
  var launches: Array=[]
  var first:=_vec(route[0]);var direction:=(_vec(route[1])-first).normalized();var side:=direction.cross(Vector3.UP).normalized()
  for seat in 6:
   var at: Vector3=first-direction*(4+floorf(seat/2.0)*2.4)+side*((seat%2-.5)*1.5)
   launches.append(_array(_surface(Vector2(at.x,at.z),party.state.kind=="trail_sprint")-Vector3.UP*.12))
  party.state.greenville={"route":route,"stops":station_points,"launches":launches,"baskets":{},"serial":0,"relay_totals":[0,0]}
 for at in party.state.greenville.route: points.append(_vec(at))
 for at in party.state.greenville.stops: stops.append(_vec(at))
 if points.is_empty(): return
 _bounds=Rect2(Vector2(points[0].x,points[0].z),Vector2.ZERO)
 distances.append(0.0)
 var next_gate:=0.0
 for i in points.size():
  _bounds=_bounds.expand(Vector2(points[i].x,points[i].z))
  if i>0: distances.append(distances.back()+points[i-1].distance_to(points[i]))
  if distances[i]>=next_gate or i==points.size()-1:
   gates.append(i);next_gate=distances[i]+GATE_SPACING
 _bounds=_bounds.grow(26)
func spawn(id: String,index: int) -> Vector3:
 _ensure()
 var seat:=int(party.state.roster.get(id,{}).get("event_seat",index))
 return _vec(party.state.greenville.launches[clampi(seat,0,5)])
func prepare_rider(rider: Node,row: Dictionary):
 _ensure()
 var foot: bool=rider.mode=="walk"
 var speed: float=TRAIL_SPEED if party.state.kind=="trail_sprint" else 8.0 if foot else 10.5
 if party.state.kind=="trail_sprint":
  speed*=1.12 if row.get("drafting",false) else 1.0
  speed*=1.07 if row.get("catching_up",false) else 1.0
  speed*=.52 if row.get("trail_slow",false) else 1.0
 rider.party_stats={"speed":speed,"accel":22.0 if foot else 12.0,"turn":250.0 if foot else 130.0,"hops":1}
 rider.air_hops_max=1
func _paint_arrow(at: Vector3,direction: Vector3,color: Color):
 var mesh:=ImmediateMesh.new();mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
 for vertex in [Vector3(-.7,0,.55),Vector3(0,0,-.7),Vector3(.7,0,.55)]: mesh.surface_add_vertex(vertex)
 mesh.surface_end()
 var arrow: Node3D=party._mesh(mesh,at-Vector3.UP*.095,color,party._world)
 arrow.basis=Basis.looking_at(Vector3(direction.x,0,direction.z).normalized(),Vector3.UP)
 arrow.material_override.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED;arrow.material_override.cull_mode=BaseMaterial3D.CULL_DISABLED
func _post(at: Vector3,color: Color):
 at-=Vector3.UP*.12
 var pole:=CylinderMesh.new();pole.top_radius=.055;pole.bottom_radius=.065;pole.height=1.3
 party._mesh(pole,at+Vector3.UP*.65,color,party._world)
 var flag:=BoxMesh.new();flag.size=Vector3(.65,.30,.035)
 party._mesh(flag,at+Vector3(.28,1.2,0),color,party._world)
func _zone(at: Vector3,label: String,color: Color):
 var ring:=TorusMesh.new();ring.inner_radius=3.1;ring.outer_radius=3.25;ring.rings=32;ring.ring_segments=6
 party._mesh(ring,at-Vector3.UP*.10,color,party._world)
 var dir: Vector3=(stops.back()-stops[0]).normalized();var side:=dir.cross(Vector3.UP).normalized()
 _post(at+side*4.2,color);party._sign(at+side*4.2+Vector3.UP*.5,label)
func build_world():
 _ensure()
 if party.state.kind=="market_relay":
  var closure=preload("res://party/greenville_street_lease.gd").new();party._world.add_child(closure);closure.close_street(party)
  for i in stops.size(): _zone(stops[i],["MARKET DEPOT","PRODUCE","FLOWERS"][i],[Color("ead9a8"),Color("8cbf80"),Color("bc9dd7")][i])
  var direction: Vector3=(stops[1]-stops[0]).normalized();var side:=direction.cross(Vector3.UP).normalized()
  for at in [stops[0]-direction*15,stops.back()+direction*15]:
   for n in [-1,1]:
    _post(at+side*n*3.3,Color("f1b775"))
   party._sign(at+side*5,"MAIN STREET")
 else:
  party.rings=[]
  for n in gates.size():
   var index:=gates[n];var at: Vector3=points[index]
   var dir: Vector3=points[mini(index+1,points.size()-1)]-points[maxi(index-1,0)]
   var side:=dir.normalized().cross(Vector3.UP).normalized()
   for sign in [-1,1]: _post(at+side*2.4*sign,Color("f1d173"))
   if n in [0,gates.size()-1] or n%3==0: party._sign(at+side*5,"FALLS PARK FINISH" if n==gates.size()-1 else "UNITY PARK NORTH" if n==0 else "CHECKPOINT %d" % n)
 var next_arrow:=0.0
 for i in range(points.size()-1):
  if distances[i]<next_arrow: continue
  _paint_arrow(points[i],points[i+1]-points[i],Color("eac75d"));next_arrow=distances[i]+24
func _recover(id: String,penalized:=false):
 var row: Dictionary=party.state.roster[id]
 if party.state.kind=="trail_sprint":
  if penalized:
   row.trail_penalty=float(row.get("trail_penalty",0.0))+OFF_TRAIL_PENALTY
   row.trail_off_returns=int(row.get("trail_off_returns",0))+1
   row.trail_penalty_until=float(party.state.elapsed)+3.0
  row.trail_off_time=0.0;row.trail_slow=false;row.trail_on_last=false
 var index:=gates[maxi(0,mini(int(row.ring)-1,gates.size()-1))] if party.state.kind=="trail_sprint" else 0
 var at: Vector3=points[index]-Vector3.UP*.12
 if party.state.kind=="market_relay":
  var held:=str(party.toybox().held_prop(id))
  if held.begins_with(BASKET_PREFIX): party.toybox().release(id)
 row.last=_array(at);row.event_recovery=party._clock+.6;row.trail_nav=mini(index+1,points.size()-1)
 if party.state.kind=="trail_sprint": row.trail_progress=distances[index]
 row.relay_last=_array(at)
 party._effect(id,"rescue",at,Vector2.ZERO)
 var rider: Node3D=party._riders().get(id)
 if is_instance_valid(rider) and rider.is_multiplayer_authority():
  var direction: Vector3=points[mini(index+1,points.size()-1)]-points[index]
  rider.rotation.y=atan2(-direction.x,-direction.z)
func action(id: String,which: String) -> bool:
 _ensure()
 if not _playing() or not party.state.roster.has(id): return true
 var row: Dictionary=party.state.roster[id]
 if which=="rescue" or (party.state.kind=="trail_sprint" and which=="interact"):
  if party._clock>=float(row.ready): row.ready=party._clock+2;_recover(id,float(row.get("trail_off_time",0))>OFF_TRAIL_GRACE)
  return true
 if party.state.kind=="trail_sprint": return true
 if which not in ["interact","use"] or party._clock<float(row.ready): return true
 row.ready=party._clock+.35
 _relay_action(id)
 return true
func _nearest(at: Vector3) -> Dictionary:
 var best:=INF;var index:=0;var point:=points[0]
 var planar:=Vector2(at.x,at.z)
 for i in range(points.size()-1):
  var a:=Vector2(points[i].x,points[i].z);var b:=Vector2(points[i+1].x,points[i+1].z)
  var near:=Geometry2D.get_closest_point_to_segment(planar,a,b);var distance:=near.distance_squared_to(planar)
  if distance>=best: continue
  best=distance;index=i;point=points[i].lerp(points[i+1],a.distance_to(near)/maxf(.001,a.distance_to(b)))
 return {"index":index,"at":point,"distance":sqrt(best)}
func tick(dt: float,riders: Dictionary):
 _ensure()
 if _playing():
  if party.state.kind=="trail_sprint": _trail_tick(dt,riders)
  else: _relay_tick(dt,riders)
 if party.state.kind=="market_relay": _basket_visuals()
func _trail_distance(at: Vector3,near: Dictionary) -> float:
 # Starting rows extend the real trail centerline behind its first timing line.
 # Six riders can leave the grid without a false grass excursion.
 if int(near.index)==0:
  var forward:=Vector2(points[1].x-points[0].x,points[1].z-points[0].z).normalized()
  var offset:=Vector2(at.x-points[0].x,at.z-points[0].z)
  var along:=offset.dot(forward)
  if along<0 and along>-14: return absf(offset.cross(forward))
 return float(near.distance)
func _trail_tick(dt: float,riders: Dictionary):
 var lead:=0
 for row in party.state.roster.values(): lead=maxi(lead,int(row.ring))
 for id in party.state.roster:
  var row: Dictionary=party.state.roster[id];var rider: Node3D=riders.get(id)
  if not is_instance_valid(rider) or float(row.finish)>=0: continue
  var at: Vector3=rider.global_position
  if not at.is_finite(): _recover(id,true);continue
  var near:=_nearest(at)
  var previous:=_vec(row.last) if row.last.size()==3 else at
  row.last=_array(at)
  if party._clock<float(row.get("event_recovery",-1)): continue
  if at.distance_to(previous)>maxf(10,45*dt): _recover(id,true);continue
  if float(near.distance)>25 or at.y<float(near.at.y)-5 or at.y>float(near.at.y)+25: _recover(id,true);continue
  var on_trail: bool=_trail_distance(at,near)<=TRAIL_HALF_WIDTH
  if not on_trail:
   row.trail_off_time=float(row.trail_off_time)+maxf(0,dt)
   row.trail_slow=float(row.trail_off_time)>=OFF_TRAIL_GRACE
   row.trail_on_last=false;row.drafting=false;row.catching_up=false
   prepare_rider(rider,row)
   if float(row.trail_off_time)>=OFF_TRAIL_RETURN: _recover(id,true)
   continue # Grass shortcuts never collect gates or update earned progress.
  var was_on_trail: bool=bool(row.trail_on_last)
  row.trail_off_time=0.0;row.trail_slow=false;row.trail_on_last=true
  var nav:=clampi(int(row.trail_nav),0,points.size()-1)
  for _step in 3:
   if nav>=points.size()-1 or at.distance_to(points[nav])>4: break
   nav+=1
  row.trail_nav=nav
  var gate:=mini(int(row.ring),gates.size()-1);var target: Vector3=points[gates[gate]]
  # After re-entry, contact must be real: a segment swept over the grass cannot
  # collect a timing gate on its return frame.
  var contact:=at if not was_on_trail else Geometry3D.get_closest_point_to_segment(target,previous,at)
  if contact.distance_to(target)<4.8:
   row.ring+=1
   if int(row.ring)>=gates.size(): row.finish=float(party.state.elapsed)
  var path_index:=int(near.index)
  var progress: float=distances[path_index]+points[path_index].distance_to(near.at)
  var low:=distances[gates[maxi(0,int(row.ring)-1)]]
  var high:=distances[gates[mini(int(row.ring),gates.size()-1)]]
  row.trail_progress=clampf(progress,low,high)
  row.drafting=false
  var forward: Vector3=-rider.global_basis.z
  for other in riders:
   if other==id or not party.state.roster.has(other): continue
   var ahead: Vector3=riders[other].global_position-at
   if ahead.length()>13 or ahead.length()<3 or absf(ahead.y)>2: continue
   if forward.dot(ahead.normalized())>.92 and forward.dot(-riders[other].global_basis.z)>.8: row.drafting=true;break
  row.catching_up=lead-int(row.ring)>=2
  prepare_rider(rider,row)
 for id in party.state.roster: party.state.roster[id].points=_race_points(id)

func _basket_count(team: int) -> int:
 var n:=0
 for id in party.state.roster:
  if _team(id)==team: n+=1
 return maxi(1,n-1) if n>0 else 0
func _seed_baskets():
 var game: Dictionary=party.state.greenville
 for team in [0,1]:
  for i in _basket_count(team):
   var id: String=BASKET_PREFIX+str(team)+"_"+str(i)
   if game.baskets.has(id): continue
   var direction: Vector3=(stops[1]-stops[0]).normalized();var side:=direction.cross(Vector3.UP).normalized()
   var at: Vector3=stops[0]+side*((team-.5)*2.0)-direction*(i*1.8)+Vector3.UP*.6
   party.toybox().spawn_prop(id,"basket",at,{"mass":1.2,"size":Vector3(.72,.55,.58),"radius":.4,"fragile":false,"hold_seconds":180.0,"color":COLORS[team],"data":{"team":team,"leg":0}})
   game.baskets[id]={"team":team,"leg":0,"holder":"","drop_until":0.0,"last":_array(at)}
func _basket_target(cargo: Dictionary) -> Vector3: return stops[1] if int(cargo.leg)==0 else stops[2] if int(cargo.leg)==1 else stops[0]
func _relay_action(id: String):
 var rider: Node3D=party._riders().get(id)
 if not is_instance_valid(rider) or rider.party_locked or float(rider.knock_t)>0: return
 var box: Node=party.toybox();var held:=str(box.held_prop(id));var game: Dictionary=party.state.greenville
 if held.begins_with(BASKET_PREFIX) and game.baskets.has(held):
  var recipient:="";var best:=3.0
  for other in party._riders():
   if other==id or not party.state.roster.has(other) or _team(other)!=_team(id) or box.held_prop(other)!="": continue
   var teammate: Node3D=party._riders()[other]
   if teammate.party_locked or float(teammate.knock_t)>0: continue
   var d:=rider.global_position.distance_to(teammate.global_position)
   if d<best: best=d;recipient=other
  if recipient!="":
   var target: Node3D=party._riders()[recipient]
   var ray:=PhysicsRayQueryParameters3D.create(rider.global_position+Vector3.UP,target.global_position+Vector3.UP,1,[rider.get_rid(),target.get_rid(),box.body(held).get_rid()])
   if not rider.get_world_3d().direct_space_state.intersect_ray(ray).is_empty(): return
   box.release(id)
   if box.grab_prop(recipient,held,true):
    game.baskets[held].holder=recipient;party.state.roster[id].relay_passes+=1
    party.state.roster[recipient].ready=party._clock+1.0
    if party.has_method("record_fun"): party.record_fun(id,"relay_pass",1)
  return
 if held!="": return
 var nearest:="";var best:=2.85
 for prop_id in game.baskets:
  var cargo: Dictionary=game.baskets[prop_id];var prop: Dictionary=box.prop_state(prop_id)
  if int(cargo.team)!=_team(id) or prop.is_empty() or str(prop.get("holder",""))!="" or float(cargo.drop_until)>float(party.state.elapsed): continue
  var body: RigidBody3D=box.body(prop_id)
  if not is_instance_valid(body): continue
  var d:=rider.global_position.distance_to(body.global_position)
  if d<best: best=d;nearest=prop_id
 if nearest!="" and box.grab_prop(id,nearest): game.baskets[nearest].holder=id
func _relay_tick(dt: float,riders: Dictionary):
 _seed_baskets()
 var game: Dictionary=party.state.greenville;var box: Node=party.toybox();var now:=float(party.state.elapsed)
 for id in party.state.roster:
  var rider: Node3D=riders.get(id)
  if not is_instance_valid(rider): continue
  var at: Vector3=rider.global_position
  if not at.is_finite() or not _bounds.has_point(Vector2(at.x,at.z)):
   _recover(id);continue
  var row: Dictionary=party.state.roster[id]
  var previous:=_vec(row.get("relay_last",[]))
  if previous.is_finite() and at.distance_to(previous)>maxf(10,45*dt): row.event_recovery=party._clock+.75
  row.relay_last=_array(at)
  var near:=_nearest(at)
  if at.y<float(near.at.y)-5: _recover(id)
 for id in game.baskets:
  var cargo: Dictionary=game.baskets[id];var prop: Dictionary=box.prop_state(id);var body: RigidBody3D=box.body(id)
  if prop.is_empty() or not is_instance_valid(body): continue
  var holder:=str(prop.get("holder",""));var previous:=str(cargo.holder)
  if holder=="" and previous!="":
   cargo.drop_until=now+1.0
   if party.state.roster.has(previous): party.state.roster[previous].relay_drops+=1
  cargo.holder=holder
  var at: Vector3=body.global_position
  if not at.is_finite() or not _bounds.grow(5).has_point(Vector2(at.x,at.z)) or at.y<_nearest(at).at.y-4:
   box.reset_prop(id,_vec(cargo.last));cargo.drop_until=now+1.0;continue
  if holder=="" or not party.state.roster.has(holder): continue
  if _team(holder)!=int(cargo.team): box.release(holder);continue
  if not is_instance_valid(riders.get(holder)):
   box.release(holder);cargo.drop_until=now+1.0;continue
  cargo.last=_array(riders[holder].global_position+Vector3.UP*.7)
  var row: Dictionary=party.state.roster[holder]
  if now<float(cargo.drop_until) or party._clock<float(row.get("event_recovery",-1)): continue
  var target:=_basket_target(cargo);var rider: Node3D=riders.get(holder)
  if not is_instance_valid(rider) or Vector2(rider.global_position.x-target.x,rider.global_position.z-target.z).length()>3.7 or absf(rider.global_position.y-target.y)>3: continue
  var earned:=1 if int(cargo.leg)<2 else 3
  game.relay_totals[int(cargo.team)]+=earned
  if int(cargo.leg)<2: cargo.leg+=1;row.points+=1;row.relay_stops+=1
  else:
   cargo.leg=0;row.points+=3;row.relay_deliveries+=1
   if party.has_method("record_fun"): party.record_fun(holder,"market_delivery",1)
  prop.data.leg=int(cargo.leg);cargo.drop_until=now+.65
func _basket_visuals():
 if not is_instance_valid(party._world): return
 var game: Dictionary=party.state.greenville
 for id in _basket_labels.keys():
  if not game.baskets.has(id) or not is_instance_valid(_basket_labels[id]): _basket_labels.erase(id)
 for id in game.baskets:
  var prop: Dictionary=party.toybox().prop_state(id)
  if prop.is_empty(): continue
  if not _basket_labels.has(id):
   var label:=Label3D.new();label.billboard=BaseMaterial3D.BILLBOARD_ENABLED;label.font_size=24;label.outline_size=6;party._world.add_child(label);_basket_labels[id]=label
  var cargo: Dictionary=game.baskets[id];var label: Label3D=_basket_labels[id]
  var wait:=maxf(0,float(cargo.drop_until)-float(party.state.elapsed))
  label.text="RECOVER IN %.1f" % wait if wait>0 and str(prop.get("holder",""))=="" else (["PRODUCE","FLOWERS","RETURN TO DEPOT"])[int(cargo.leg)]
  label.modulate=COLORS[int(cargo.team)];label.position=_vec(prop.get("at",[]))+Vector3.UP*.7
func finished() -> bool: return party.race_complete() if party.state.kind=="trail_sprint" else false
func ahead(a: String,b: String) -> bool:
 var aa: Dictionary=party.state.roster[a];var bb: Dictionary=party.state.roster[b]
 if party.state.kind=="market_relay": return int(aa.points)>int(bb.points)
 if float(aa.finish)>=0 or float(bb.finish)>=0: return float(aa.finish)>=0 and (float(bb.finish)<0 or _finish_time(aa)<_finish_time(bb)-.0001)
 if int(aa.ring)!=int(bb.ring): return int(aa.ring)>int(bb.ring)
 return float(aa.get("trail_progress",0))>float(bb.get("trail_progress",0))+.1
func _finish_time(row: Dictionary) -> float: return float(row.finish)+float(row.get("trail_penalty",0))
func _race_points(id: String) -> int:
 var place:=0
 for other in party.state.roster:
  if other!=id and ahead(other,id): place+=1
 return party.state.roster.size()-place
func team_score(team: int) -> float:
 if party.state.kind=="market_relay": return float(party.state.get("greenville",{}).get("relay_totals",[0,0])[clampi(team,0,1)])
 var score:=0.0;var count:=0
 for id in party.state.roster:
  if _team(id)!=team: continue
  var row: Dictionary=party.state.roster[id];count+=1
  score+=_race_points(id)
 return score
func bot_goal(id: String,rider: Node3D) -> Vector3:
 _ensure()
 if party.state.kind=="trail_sprint": return points[clampi(int(party.state.roster[id].trail_nav),0,points.size()-1)]
 var box: Node=party.toybox();var held:=str(box.held_prop(id));var game: Dictionary=party.state.greenville
 if game.baskets.has(held):
  # Hand off only to a free teammate already farther along this same leg.
  var target:=_basket_target(game.baskets[held])
  for other in party._riders():
   if other==id or _team(other)!=_team(id) or box.held_prop(other)!="": continue
   var teammate: Node3D=party._riders()[other]
   if teammate.global_position.distance_to(target)+1<rider.global_position.distance_to(target) and rider.global_position.distance_to(teammate.global_position)<2.8: action(id,"interact");break
  return target
 var nearest:=INF;var target:=stops[0];var follow:=INF
 for prop_id in game.baskets:
  var cargo: Dictionary=game.baskets[prop_id];var prop: Dictionary=box.prop_state(prop_id)
  if int(cargo.team)!=_team(id) or prop.is_empty(): continue
  if str(prop.get("holder",""))!="":
   var ahead:=_basket_target(cargo);var d:=rider.global_position.distance_squared_to(ahead)
   if nearest==INF and d<follow: follow=d;target=ahead
   continue
  var at:=_vec(prop.get("at",[]));var d:=rider.global_position.distance_squared_to(at)
  if d<nearest: nearest=d;target=at
 if nearest<7.5: action(id,"interact")
 return target
func guidance_target(id: String) -> Dictionary:
 _ensure()
 if party.state.kind=="trail_sprint":
  var row: Dictionary=party.state.roster[id]
  if float(row.finish)>=0: return {}
  return {"at":points[gates[mini(int(row.ring),gates.size()-1)]]+Vector3.UP,"label":"FALLS PARK FINISH" if int(row.ring)==gates.size()-1 else "TRAIL CHECKPOINT %d / %d" % [mini(int(row.ring)+1,gates.size()),gates.size()],"color":COLORS[_team(id)%2]}
 var held:=str(party.toybox().held_prop(id));var game: Dictionary=party.state.greenville
 if game.baskets.has(held):
  var cargo: Dictionary=game.baskets[held]
  return {"at":_basket_target(cargo)+Vector3.UP,"label":"PRODUCE" if int(cargo.leg)==0 else "FLOWERS" if int(cargo.leg)==1 else "RETURN TO MARKET DEPOT","color":COLORS[_team(id)%2]}
 var riders: Dictionary=party._riders();var nearest:=INF;var at:=stops[0];var follow:=INF
 for prop_id in game.baskets:
  var cargo: Dictionary=game.baskets[prop_id];var prop: Dictionary=party.toybox().prop_state(prop_id)
  if int(cargo.team)!=_team(id) or prop.is_empty(): continue
  if str(prop.get("holder",""))!="":
   var destination:=_basket_target(cargo)
   var d: float=riders[id].global_position.distance_squared_to(destination) if riders.has(id) else 0.0
   if nearest==INF and d<follow: follow=d;at=destination
   continue
  var candidate:=_vec(prop.get("at",[]));var d: float=riders[id].global_position.distance_squared_to(candidate) if riders.has(id) else 0.0
  if d<nearest:nearest=d;at=candidate
 return {"at":at+Vector3.UP,"label":"PICK UP YOUR TEAM'S BASKET" if nearest<INF else "RUN AHEAD · RECEIVE A TEAM PASS","color":COLORS[_team(id)%2]}
func status(id: String) -> String:
 var row: Dictionary=party.state.roster[id]
 if party.state.kind=="trail_sprint":
  var penalty:=float(row.get("trail_penalty",0))
  if float(row.finish)>=0: return "Finished · %.1fs%s" % [_finish_time(row)," · +%.0fs penalty" % penalty if penalty>0 else ""]
  if float(party.state.elapsed)<float(row.get("trail_penalty_until",0)): return "Off trail · +3s penalty · Back on course"
  var off_time:=float(row.get("trail_off_time",0))
  if off_time>=OFF_TRAIL_GRACE: return "OFF TRAIL · Slowdown · Return in %.1fs" % maxf(0,OFF_TRAIL_RETURN-off_time)
  if off_time>.25: return "Return to the trail · %.1fs grace" % maxf(0,OFF_TRAIL_GRACE-off_time)
  return "Checkpoint %d/%d · %s%s" % [mini(int(row.ring)+1,gates.size()),gates.size(),"Drafting" if row.get("drafting",false) else "Catch-up pace" if row.get("catching_up",false) else "Falls Park finish"," · +%.0fs" % penalty if penalty>0 else ""]
 var held:=str(party.toybox().held_prop(id))
 return "%d team pts · %d returns · %s" % [roundi(team_score(_team(id))),int(row.relay_deliveries),"Pass near a free teammate" if held.begins_with(BASKET_PREFIX) else "Pick up a team basket"]
func camera_points() -> Array:
 _ensure();return points.duplicate()
