extends RefCounted
# Individual, host-scored street/trail racing. Players keep ordinary owned
# rider physics; the host alone validates continuous distance and awards supplies.
const ROUTES=preload("res://party/racing_routes.gd")
const VEHICLES=preload("res://party/vehicle_rules.gd")
const SKILLS=preload("res://party/racing_skills.gd")
const HANDLING=preload("res://party/racing_handling.gd")
const SUPPLIES=preload("res://party/racing_items.gd")
const ITEMS:=SUPPLIES.NAMES
const GRACE:=25.0
const RECOVER_COOLDOWN:=2.0
const MAX_TRACK_SPEED:=42.0
const POP_WINDUP:=.35
const TRACK_PATH:="res://party/race_track.gd"
var party: Node
var points: Array[Vector3]=[]
var distances: Array[float]=[]
var features: Array[Dictionary]=[]
var skill_cuts: Array[Dictionary]=[]
var sequences: Array[Dictionary]=[]
var supplies: Array[int]=[]
var length:=0.0
var width:=7.0
var _round:=-1
var _course:=""
var _venue: Node
var line: Array[Vector3]=[]
var line_distances: Array[float]=[]
var _leg_lengths: Array[float]=[]
var _shot_shape:=SphereShape3D.new()
var _position_track_id:=0
var _feature_positions: Array[Vector3]=[]
var _supply_positions: Array[Vector3]=[]

func _init(owner: Node): party=owner;_shot_shape.radius=.28
static func start_xz(course: String) -> Vector2: return ROUTES.start_xz(course)
static func series_routes() -> Array:
 return [{"kind":"greenville_race","course":"unity"},{"kind":"greenville_race","course":"downtown"},{"kind":"greenville_race","course":"falls"}]
static func series_points(place: int,count:=6) -> int:
 return [12,9,7,5,3,1][clampi(place,0,mini(5,maxi(0,count-1)))]
static func series_awards(order: Array,roster: Dictionary) -> Dictionary:
 var out: Dictionary={};var shared:=0
 for i in order.size():
  var id:=str(order[i]);var row: Dictionary=roster.get(id,{})
  if i>0:
   var before: Dictionary=roster.get(str(order[i-1]),{})
   var tied:=absf(float(row.get("finish",-1))-float(before.get("finish",-1)))<=.001 if float(row.get("finish",-1))>=0 and float(before.get("finish",-1))>=0 else float(row.get("finish",-1))<0 and float(before.get("finish",-1))<0 and absf(float(row.get("race",{}).get("progress",0))-float(before.get("race",{}).get("progress",0)))<.05
   if not tied: shared=i
  out[id]=series_points(shared,order.size())
 return out
func _host() -> bool: return party._authority()
func _playing() -> bool:
 return _host() and party.state.get("phase","")=="playing" and not party.state.get("circuit_paused",false) and not party.get_tree().paused and not (party.has_method("preparing_round") and party.preparing_round())
func _surface(xz: Vector2) -> Vector3:
 var track_y:=surface_y(xz)
 if is_finite(track_y):return Vector3(xz.x,track_y,xz.y)
 var at: Vector3=party._ground(xz)-Vector3.UP*1.2
 var world: Node=party.main.get_node_or_null("World") if party.main else null
 if world and world.has_method("ground_y"): at.y=world.ground_y(xz,_course=="unity")
 if party.main is Node3D and party.main.is_inside_tree() and is_finite(at.y):
  var excluded: Array[RID]=[]
  for actor in party._riders().values():
   if actor is CollisionObject3D: excluded.append(actor.get_rid())
  var query:=PhysicsRayQueryParameters3D.create(at+Vector3.UP*1.4,at-Vector3.UP*1.0,1,excluded)
  var hit: Dictionary=party.main.get_world_3d().direct_space_state.intersect_ray(query)
  if not hit.is_empty() and hit.normal.y>.65 and absf(hit.position.y-at.y)<1.35: at.y=hit.position.y
 return at+Vector3.UP*.12
func _surface_track() -> Node:
 if not is_instance_valid(_venue):return null
 var track: Variant=_venue.get("track")
 return track if is_instance_valid(track) and track.has_method("surface_y") else null
func _clear_position_cache():
 _position_track_id=0;_feature_positions.clear();_supply_positions.clear()
func _position_cache_ready() -> bool:
 var track:=_surface_track()
 var next_id:=0
 if track and track.get("data") is Dictionary and not track.data.is_empty() and str(track.data.get("course",""))==_course:
  next_id=track.get_instance_id()
 if next_id!=_position_track_id:
  _clear_position_cache();_position_track_id=next_id
  if next_id!=0:
   _feature_positions.resize(features.size());_feature_positions.fill(Vector3.INF)
   _supply_positions.resize(supplies.size());_supply_positions.fill(Vector3.INF)
 return next_id!=0
func surface_y(xz: Vector2) -> float:
 var track:=_surface_track()
 if track:return float(track.surface_y(xz))
 var best:=INF;var height:=NAN
 for i in line.size():
  var a:=line[i];var b:=line[(i+1)%line.size()];var edge:=Vector2(b.x-a.x,b.z-a.z)
  var t:=clampf((xz-Vector2(a.x,a.z)).dot(edge)/maxf(.00001,edge.length_squared()),0,1)
  var projected:=Vector2(a.x,a.z).lerp(Vector2(b.x,b.z),t);var gap:=xz.distance_squared_to(projected)
  if gap<best:best=gap;height=lerpf(a.y,b.y,t)
 if best<=pow(width*.5+.25,2):return height
 return NAN
func _set_line(raw: Array) -> bool:
 line.clear();line_distances.clear();_leg_lengths.clear();length=0.0
 if raw.size()<8 or raw.size()>4096:return false
 for value: Variant in raw:
  if not value is Vector3 or not value.is_finite():line.clear();return false
  line.append(value)
 for i in line.size():
  line_distances.append(length)
  var span:=line[i].distance_to(line[(i+1)%line.size()])
  _leg_lengths.append(span);length+=span
 return length>50 and is_finite(length)
func _segment_at(distance: float) -> int:
 var wrapped:=fposmod(distance,length);var low:=0;var high:=line_distances.size()-1
 while low<high:
  var middle:=ceili(float(low+high)*.5)
  if line_distances[middle]<=wrapped:low=middle
  else:high=middle-1
 return low
func at_distance(distance: float) -> Vector3:
 if line.is_empty():return Vector3.ZERO
 var i:=_segment_at(distance);var t: float=(fposmod(distance,length)-line_distances[i])/maxf(.001,_leg_lengths[i])
 return line[i].lerp(line[(i+1)%line.size()],clampf(t,0,1))
func forward_at(distance: float) -> Vector3:
 var forward:=at_distance(distance+1.5)-at_distance(distance-1.5);forward.y=0
 return forward.normalized() if forward.length_squared()>.0001 else Vector3.FORWARD
func _projection(at: Vector3,cursor: float,window: float) -> Dictionary:
 var best: Dictionary={};var best_cost:=INF
 if line.is_empty():return best
 var index:=_segment_at(cursor)
 # Only nearby arc sections compete. A parallel street across the course cannot
 # steal progress just because it happens to be spatially close.
 var candidates: Array[int]=[index]
 for sign_value in [-1,1]:
  var offset:=1
  while offset<line.size():
   var i:=posmod(index+offset*sign_value,line.size())
   var start: float=line_distances[i]+round((cursor-line_distances[i])/length)*length
   if sign_value>0 and start>cursor+window or sign_value<0 and start+_leg_lengths[i]<cursor-window:break
   candidates.append(i);offset+=1
 for i in candidates:
  var start: float=line_distances[i]+round((cursor-line_distances[i])/length)*length
  if start>cursor+window or start+_leg_lengths[i]<cursor-window:continue
  var a:=line[i];var b:=line[(i+1)%line.size()];var flat:=Vector2(b.x-a.x,b.z-a.z)
  var t:=clampf(Vector2(at.x-a.x,at.z-a.z).dot(flat)/maxf(.000001,flat.length_squared()),0,1)
  var point:=a.lerp(b,t);var along:=start+_leg_lengths[i]*t
  var gap2:=Vector2(at.x-point.x,at.z-point.z).length_squared()
  var cost:=gap2+pow(along-cursor,2)*.0008
  if cost<best_cost:
   best_cost=cost;best={"at":point,"distance":along,"gap":sqrt(gap2),"segment":i}
 if not best.is_empty():best.forward=forward_at(float(best.distance))
 return best
func _ensure():
 if party.state.is_empty(): return
 var round_id:=int(party.state.get("round",0));var course:=ROUTES.clean_course(str(party.state.get("course","unity")))
 if _round==round_id and _course==course and not points.is_empty(): return
 _clear_position_cache()
 _round=round_id;_course=course;points.clear();distances.clear();features.clear();supplies.clear();line.clear();length=0.0
 if _host() and not party.state.has("racing"):
  if not ResourceLoader.exists(TRACK_PATH):return
  var profile: Dictionary=load(TRACK_PATH).profile(party,course)
  if not load(TRACK_PATH).valid(profile) or not _set_line(profile.get("center",[])):return
  var gates: Array=[]
  var count:=clampi(ceili(length/22.0),8,ROUTES.MAX_GATES)
  for i in count:gates.append(at_distance(float(i)*length/count))
  party.state.racing={"schema":1,"rules":2,"course":course,"name":ROUTES.TITLES[course],"laps":ROUTES.LAPS,"gates":gates,"widths":[],"length":length,"track":profile,"finished_at":-1.0,"event_seq":0,"events":[]}
  for _gate in gates: party.state.racing.widths.append(float(profile.get("width",12.0)))
 var data: Dictionary=party.state.get("racing",{})
 if int(data.get("schema",0))!=1 or str(data.get("course",""))!=course or data.get("gates",[]).size()<8 or data.gates.size()>ROUTES.MAX_GATES: return
 if not ResourceLoader.exists(TRACK_PATH) or not load(TRACK_PATH).valid(data.get("track",{})):return
 for value: Variant in data.gates:
  if not value is Vector3 or not value.is_finite(): points.clear();return
  points.append(value)
 if not _set_line(data.get("track",{}).get("center",data.gates)):points.clear();return
 width=float(data.get("track",{}).get("width",ROUTES.WIDTHS[course]))
 for i in points.size():distances.append(float(i)*length/points.size())
 features=ROUTES.feature_indices(points.size(),course)
 skill_cuts=ROUTES.skill_cuts(course,line,line_distances,length)
 sequences=ROUTES.corner_sequences(course,line,line_distances,length)
 for fraction: float in [.09,.36,.59,.91]: supplies.append(clampi(roundi(points.size()*fraction),1,points.size()-2))
 if _host():
  data.length=length
  if not data.has("shots"):data.shots=[]
  if not data.has("shot_seq"):data.shot_seq=0
  for id: String in party.state.roster: _row(id)
func _row(id: String) -> Dictionary:
 var row: Dictionary=party.state.roster[id]
 if _host() and int(row.get("race",{}).get("round",-1))!=int(party.state.round):
  row.ring=1;row.finish=-1.0;row.points=0;row.item="";row.last=[]
  row.race={"round":int(party.state.round),"safe":0,"progress":0.0,"cursor":0.0,"furthest":0.0,"tracked":true,"safe_at":at_distance(0),"safe_forward":forward_at(0),"motion_credit":MAX_TRACK_SPEED*.18,"corner_credit":1.0,"offtrack":0.0,"recoveries":0,"recover_at":-10.0,"pending":false,"expected":Vector3.ZERO,"pickup_ready":{},"feature_ready":{},"item_seq":0,"gate_seq":0,"wrongway":0.0,"lap":1,"place":1,"pickups":0,"items_used":0,"boosts":0,"overtakes":0,"best_lap":-1.0,"lap_times":[],"lap_started":0.0,"last_overtake":-10.0,"field_count":party.state.roster.size()}
 return row
func direction(index: int) -> Vector3:
 if points.size()<3: return Vector3.FORWARD
 var result:=points[(index+1)%points.size()]-points[posmod(index-1,points.size())];result.y=0
 return result.normalized() if result.length_squared()>.001 else Vector3.FORWARD
func spawn(_id: String,index: int) -> Vector3:
 _ensure()
 if points.is_empty(): return party._ground(start_xz(_course))
 var forward:=direction(0);var side:=forward.cross(Vector3.UP)
 var at:=points[0]-forward*(5.0+floorf(index/2.0)*2.7)+side*((index%2-.5)*1.9)
 var ground:=_surface(Vector2(at.x,at.z))
 return ground+Vector3.UP*.35
func prepare_rider(rider: Node,row: Dictionary):
 var selected:=str(row.get("tuning",{}).get("vehicle","bike"))
 rider.party_stats=VEHICLES.race_profile(selected);rider.air_hops_max=int(rider.party_stats.hops)
 if rider.get_node_or_null("PartyRacingHop")==null:
  var hop: Node=preload("res://party/racing_hop_pose.gd").new();hop.name="PartyRacingHop";rider.add_child(hop);hop.setup(self,rider)
 if rider.get_node_or_null("PartyRaceJetpack")==null:
  var assist: Node=preload("res://party/racing_jetpack.gd").new();assist.name="PartyRaceJetpack";rider.add_child(assist);assist.setup(self,rider)
 if selected=="cart":
  var lease: Node=rider.get_node_or_null("PartyRaceCart")
  if lease==null:
   lease=load("res://party/cart_visual.gd").new();lease.name="PartyRaceCart";rider.add_child(lease)
   lease.start(rider,party.COLORS[posmod(party.state.roster.keys().find(party._id(rider)),party.COLORS.size())],"racing")
 if is_instance_valid(_venue) and _venue.get("lease")!=null and _venue.lease.has_method("actor"):_venue.lease.actor(rider)
 preload("res://party/racing_finish.gd").prepare(self,rider,row)
func build_world():
 _ensure()
 if points.is_empty(): return
 party.rings=points.duplicate()
 _venue=load("res://party/racing_venue.gd").new();_venue.name="RacingVenue";_venue.game=self;party._world.add_child(_venue);_venue.build()
 if _venue.get("lease")!=null and _venue.lease.has_method("actor"):
  for actor in party._riders().values():_venue.lease.actor(actor)
 var closure:=preload("res://party/racing_street_lease.gd").new();closure.name="RaceStreetClosure";party._world.add_child(closure);closure.close_route(party,points,str(party.state.racing.name))
func _event(kind: String,id: String,at: Vector3,strength:=1.0,attacker:=""):
 if not _playing() or not at.is_finite(): return
 var data: Dictionary=party.state.racing
 data.event_seq=posmod(int(data.event_seq)+1,1000000)
 data.events.append({"seq":data.event_seq,"kind":kind,"rider":id,"at":at,"strength":clampf(strength,0,1),"time":float(party.state.elapsed),"attacker":attacker})
 while data.events.size()>8: data.events.pop_front()
func _notice(id: String,kind: String):
 if party.state.roster.has(id):party.state.roster[id].race.feedback={"kind":kind,"until":float(party.state.elapsed)+1.15}
func _recover(id: String,manual:=false) -> bool:
 var row:=_row(id)
 if float(party._clock)-float(row.race.recover_at)<RECOVER_COOLDOWN: return false
 var forward: Vector3=row.race.get("safe_forward",forward_at(float(row.race.get("cursor",0))))
 var at: Vector3=row.race.get("safe_at",at_distance(float(row.race.get("cursor",0))))+Vector3.UP*.45
 var retained:=0.0;var actor: Node3D=party._riders().get(id)
 if manual and is_instance_valid(actor):retained=clampf(actor.velocity.dot(forward),0,14)
 row.race.recover_at=float(party._clock);row.race.recoveries+=1;row.race.offtrack=0.0;row.race.pending=true;row.race.expected=at
 row.race.jetpack_until=0.0
 row.race.tracked=true;row.race.motion_credit=MAX_TRACK_SPEED*.18;row.race.corner_credit=1.0
 row.last=[at.x,at.y,at.z];row.shield=maxf(float(row.get("shield",0)),.6)
 row.race.recovery_until=maxf(float(row.race.get("recovery_until",0)),float(party.state.elapsed)+1.4)
 if not manual:row.boost=0.0;row.slow=0.0
 party._effect(id,"rescue",at,Vector2(forward.x,forward.z)*retained,str(atan2(-forward.x,-forward.z)))
 _event("recover",id,at,.6)
 return true
func action(id: String,which: String) -> bool:
 _ensure()
 if not _playing() or points.is_empty() or not party.state.roster.has(id): return true
 var row:=_row(id)
 if float(row.finish)>=0: return true
 if which in ["rescue","interact"]: _recover(id,true);return true
 if which!="use" or str(row.get("item",""))=="" or float(party._clock)<float(row.get("ready",0)): return true
 var actor: Node3D=party._riders().get(id)
 if not is_instance_valid(actor): return true
 if SUPPLIES.active(row,float(party.state.elapsed)):return true
 if str(row.item)=="confetti" and party.state.racing.get("shots",[]).size()>=6:return true
 if str(row.item)=="jetpack":
  var ground:=surface_y(Vector2(actor.global_position.x,actor.global_position.z))
  if not is_finite(ground) or actor.global_position.y-ground>1.2 or actor.global_position.y-ground<-.5:
   _notice(id,"jetpack_wait");return true
 var item:=str(row.item);row.item="";row.ready=float(party._clock)+.6;row.race.item_seq+=1
 row.race.items_used=mini(1000,int(row.race.get("items_used",0))+1)
 match item:
  "tailwind": row.boost=maxf(float(row.get("boost",0)),1.8);row.race.boosts=mini(1000,int(row.race.get("boosts",0))+1);_event("boost",id,actor.global_position)
  "bubble": row.shield=maxf(float(row.get("shield",0)),3.0);row.race.bubble_until=float(party.state.elapsed)+3.0;_event("guard",id,actor.global_position,.8)
  "confetti":
   _fire_pop(id,actor)
  "snack":
   row.slow=0.0;row.boost=maxf(float(row.get("boost",0)),1.1);row.race.boosts=mini(1000,int(row.race.get("boosts",0))+1)
   _notice(id,"snack");_event("snack",id,actor.global_position,.65)
  "jetpack":
   var now:=float(party.state.elapsed)
   if SUPPLIES.eligible(party.state.roster,id,length,now):
    row.race.jetpack_start=now;row.race.jetpack_until=now+SUPPLIES.JET_SECONDS
    row.race.jetpack_origin=float(row.race.cursor);row.race.jetpack_ready=now+SUPPLIES.JET_COOLDOWN
    row.race.jetpack_last=float(row.race.cursor);row.race.jetpack_stall=0.0
    row.race.jetpack_seq=int(row.race.get("jetpack_seq",0))+1;row.race.jetpacks_used=int(row.race.get("jetpacks_used",0))+1
    row.slow=0.0;row.shield=maxf(float(row.get("shield",0)),SUPPLIES.JET_SECONDS);row.boost=maxf(float(row.get("boost",0)),SUPPLIES.JET_SECONDS)
    _event("jetpack",id,actor.global_position)
   else:
    row.boost=maxf(float(row.get("boost",0)),1.8);_notice(id,"jetpack_burst");_event("boost",id,actor.global_position)
 return true
func _fire_pop(id: String,actor: Node3D):
 var forward: Vector3=-actor.global_basis.z;forward.y=0;forward=forward.normalized()
 if forward.length_squared()<.1:forward=forward_at(float(party.state.roster[id].race.cursor))
 var target:="";var best:=INF
 for other: String in party.state.roster:
  if other==id or float(party.state.roster[other].get("finish",-1))>=0:continue
  var rival: Node3D=party._riders().get(other)
  if not is_instance_valid(rival):continue
  var delta:=rival.global_position-actor.global_position;delta.y=0;var distance:=delta.length()
  if distance>3 and distance<42 and delta.normalized().dot(forward)>.45 and distance<best:target=other;best=distance
 if target!="":
  var aim: Vector3=party._riders()[target].global_position-actor.global_position;aim.y=0
  var turn:=forward.signed_angle_to(aim.normalized(),Vector3.UP)
  forward=forward.rotated(Vector3.UP,clampf(turn,-.30,.30)).normalized()
 var at:=actor.global_position+forward*1.3;var floor_y:=surface_y(Vector2(at.x,at.z))
 at.y=(floor_y if is_finite(floor_y) else actor.global_position.y)+.55
 var data: Dictionary=party.state.racing;data.shot_seq=posmod(int(data.get("shot_seq",0))+1,1000000)
 data.shots.append({"id":int(data.shot_seq),"kind":"confetti","owner":id,"at":at,"forward":forward,"age":0.0,"life":3.0,"target":target,"windup":POP_WINDUP})
 _event("confetti",id,at,.75)
func incoming(id: String) -> Dictionary:
 var actor: Node3D=party._riders().get(id)
 if not is_instance_valid(actor):return {}
 var best: Dictionary={};var soonest:=INF
 for shot: Dictionary in party.state.get("racing",{}).get("shots",[]):
  if str(shot.get("owner",""))==id:continue
  var at: Vector3=shot.get("at",Vector3.INF);var direction: Vector3=shot.get("forward",Vector3.ZERO)
  if not at.is_finite() or not direction.is_finite():continue
  var delta:=actor.global_position-at;delta.y=0
  var distance:=delta.length()
  if distance>42 or delta.dot(direction)<-.5:continue
  var targeted:=str(shot.get("target",""))==id
  if not targeted and (delta-direction*delta.dot(direction)).length()>2.5:continue
  var seconds:=maxf(0,float(shot.get("windup",0))-float(shot.get("age",0)))+distance/26.0
  if seconds<soonest:soonest=seconds;best={"at":at,"seconds":seconds,"id":int(shot.get("id",0))}
 return best
func _shot_tick(dt: float,riders: Dictionary):
 if not _playing():return
 var data: Dictionary=party.state.racing;var shots: Array=data.get("shots",[]);var keep: Array=[]
 var excluded: Array[RID]=[]
 for actor in riders.values():
  if actor is CollisionObject3D:excluded.append(actor.get_rid())
 for shot: Dictionary in shots.slice(0,6):
  var prior_age:=float(shot.age)
  shot.age=float(shot.age)+dt
  if float(shot.age)>3.0:continue
  var at: Vector3=shot.at;var forward: Vector3=shot.forward
  var windup:=float(shot.get("windup",0))
  if prior_age<windup:
   var owner: Node3D=riders.get(str(shot.owner))
   if is_instance_valid(owner):
    at=owner.global_position+forward*1.3
    var y:=surface_y(Vector2(at.x,at.z));at.y=(y if is_finite(y) else owner.global_position.y)+.55
   shot.at=at
   if float(shot.age)<=windup:keep.append(shot);continue
  var travel_dt:=minf(dt,maxf(0,float(shot.age)-windup))
  var rival: Node3D=riders.get(str(shot.get("target","")))
  if is_instance_valid(rival) and float(party.state.roster.get(str(shot.target),{}).get("finish",-1))<0:
   var toward: Vector3=rival.global_position+rival.velocity*.25-at;toward.y=0
   if toward.length_squared()>1 and toward.length_squared()<2500 and toward.normalized().dot(forward)>-.1:
    var turn:=forward.signed_angle_to(toward.normalized(),Vector3.UP)
    forward=forward.rotated(Vector3.UP,clampf(turn,-.95*travel_dt,.95*travel_dt)).normalized()
  var next:=at+forward*26.0*travel_dt;var floor_y:=surface_y(Vector2(next.x,next.z))
  if is_finite(floor_y):next.y=floor_y+.55
  var query:=PhysicsShapeQueryParameters3D.new();query.shape=_shot_shape;query.collision_mask=16384;query.exclude=excluded
  query.transform=Transform3D(Basis.IDENTITY,at);query.motion=next-at
  var hit: PackedFloat32Array=party.main.get_world_3d().direct_space_state.cast_motion(query)
  var wall_fraction:=float(hit[0]) if hit.size()>0 else 1.0
  var victim:="";var victim_fraction:=wall_fraction
  for id: String in party.state.roster:
   if id==str(shot.owner) or float(party.state.roster[id].get("finish",-1))>=0:continue
   if float(party.state.roster[id].get("race",{}).get("recovery_until",0))>float(party.state.elapsed):continue
   var actor: Node3D=riders.get(id)
   if not is_instance_valid(actor):continue
   var pair:=Geometry3D.get_closest_points_between_segments(at,next,actor.global_position+Vector3.UP*.3,actor.global_position+Vector3.UP*1.45)
   if pair.size()<2 or pair[0].distance_to(pair[1])>.72:continue
   var fraction:=clampf((pair[0]-at).dot(next-at)/maxf(.00001,(next-at).length_squared()),0,1)
   if fraction<=victim_fraction:victim=id;victim_fraction=fraction
  if victim!="":
   var row: Dictionary=party.state.roster[victim];var where:=at.lerp(next,victim_fraction)
   if float(row.get("shield",0))>0:
    row.shield=0.0;row.race.blocks=mini(1000,int(row.race.get("blocks",0))+1)
    _notice(victim,"block");_notice(str(shot.owner),"blocked");_event("guard",victim,where,.85,str(shot.owner))
   else:
    row.slow=maxf(float(row.get("slow",0)),.85);row.boost=0.0
    row.race.recovery_until=float(party.state.elapsed)+2.0
    _notice(victim,"tagged");_notice(str(shot.owner),"hit")
    if party.state.roster.has(str(shot.owner)):
     var sender: Dictionary=party.state.roster[str(shot.owner)].race;sender.poppers_hit=mini(1000,int(sender.get("poppers_hit",0))+1)
    _event("tag",victim,where,.8,str(shot.owner))
   continue
  if wall_fraction<.999 or not is_finite(floor_y):_event("impact",str(shot.owner),at.lerp(next,wall_fraction),.55);continue
  shot.at=next;shot.forward=forward;keep.append(shot)
 data.shots=keep
static func crossed(previous: Vector3,at: Vector3,gate: Vector3,forward: Vector3,half_width: float) -> float:
 var motion:=at-previous
 if motion.length_squared()<.00001 or Vector2(motion.x,motion.z).dot(Vector2(forward.x,forward.z))<=.01:return -1.0
 var before: float=(previous-gate).dot(forward);var after: float=(at-gate).dot(forward)
 if before>.3 or after<-.12 or after-before<.0001:return -1.0
 var fraction:=clampf(-before/(after-before),0,1);var crossing:=previous.lerp(at,fraction)
 if Vector2(crossing.x-gate.x,crossing.z-gate.z).length()>half_width or absf(crossing.y-gate.y)>14:return -1.0
 return fraction
func _pickups(id: String,at: Vector3):
 var row: Dictionary=party.state.roster[id]
 if not party.state.config.get("items",true) or str(row.item)!="":return
 for index in supplies.size():
  var key:=str(index)
  if float(row.race.pickup_ready.get(key,0))>float(party._clock) or at.distance_to(supply_position(index))>2.6:continue
  row.item=SUPPLIES.choose(party.state.roster,id,length,float(party.state.elapsed),int(row.race.item_seq)+index+int(party.state.round))
  row.race.pickups=mini(1000,int(row.race.get("pickups",0))+1)
  row.race.pickup_ready[key]=float(party._clock)+8.0;row.race.item_seq+=1;_event("pickup",id,at,.65)
  return
func _features(id: String,actor: Node3D):
 var row: Dictionary=party.state.roster[id]
 for i in features.size():
  if float(row.race.feature_ready.get(str(i),0))>float(party._clock):continue
  var feature: Dictionary=features[i];var at: Vector3=feature_position(i)
  var delta:=actor.global_position-at
  if Vector2(delta.x,delta.z).length()>3.2 or delta.y<-.8 or delta.y>2.3:continue
  if str(feature.get("kind","boost"))=="jump":
   var forward:=direction(int(feature.gate));var side:=forward.cross(Vector3.UP)
   if absf(delta.dot(side))>1.6 or absf(delta.dot(forward))>2.0 or SUPPLIES.active(row,float(party.state.elapsed)):continue
   if not actor.has_method("grounded"):continue
   var grounded: bool=actor.grounded() if actor.is_multiplayer_authority() else actor.motion_hint.y>.5
   if not grounded:continue
   row.race.feature_ready[str(i)]=float(party._clock)+3
   party._effect(id,"trampoline",at,Vector2.ZERO,"8.6");_event("jump",id,at,.7)
   continue
  row.race.feature_ready[str(i)]=float(party._clock)+3
  row.boost=maxf(float(row.get("boost",0)),1.2);row.race.boosts=mini(1000,int(row.race.get("boosts",0))+1);_event("boost",id,at,.7)
func _jetpack_tick(id: String,row: Dictionary,_actor: Node3D,dt:=1.0/60.0):
 var now:=float(party.state.elapsed)
 if not SUPPLIES.active(row,now):return
 if not bool(row.race.tracked) or row.race.pending:
  row.race.jetpack_until=now;return
 var moved:=float(row.race.cursor)-float(row.race.get("jetpack_last",row.race.cursor))
 row.race.jetpack_last=float(row.race.cursor)
 row.race.jetpack_stall=float(row.race.get("jetpack_stall",0))+dt if moved<.02 and now-float(row.race.jetpack_start)>.5 else 0.0
 if float(row.race.jetpack_stall)>.4:row.race.jetpack_until=now;return
 if float(row.race.cursor)-float(row.race.get("jetpack_origin",row.race.cursor))>SUPPLIES.JET_DISTANCE or SUPPLIES.leader_gap(party.state.roster,id)<12 or length*ROUTES.LAPS-float(row.race.cursor)<25:
  row.race.jetpack_until=minf(float(row.race.jetpack_until),now+.55)
 row.shield=maxf(float(row.get("shield",0)),maxf(0,float(row.race.jetpack_until)-now))
 row.slow=0.0
func feature_position(index: int) -> Vector3:
 # These eight course positions are fixed by the immutable physical road.
 # Pre-venue centreline estimates stay uncached; a new road owns new samples.
 var cached:=_position_cache_ready()
 if cached and _feature_positions[index].is_finite():return _feature_positions[index]
 var feature: Dictionary=features[index]
 var at: Vector3=points[feature.gate]+direction(int(feature.gate)).cross(Vector3.UP)*float(feature.get("lane",0))
 var y:=surface_y(Vector2(at.x,at.z))
 if is_finite(y):
  at.y=y
  if cached:_feature_positions[index]=at
 return at
func cut_position(cut: Dictionary,distance: float) -> Vector3:
 var t:=clampf(distance/float(cut.span),0,1)
 var station:=float(cut.start)+distance
 var at:=at_distance(station)+forward_at(station).cross(Vector3.UP)*float(cut.lane)*pow(sin(t*PI),2)
 var y:=surface_y(Vector2(at.x,at.z))
 if is_finite(y):at.y=y
 return at
func landmark_ahead(cursor: float) -> Dictionary:
 var best: Dictionary={};var distance:=INF
 for cut: Dictionary in skill_cuts:
  var ahead:=fposmod(float(cut.start)+float(cut.span)*.5-cursor,length)
  if ahead<distance and ahead<65:distance=ahead;best={"name":cut.name,"distance":ahead}
 return best
func supply_position(index: int) -> Vector3:
 var cached:=_position_cache_ready()
 if cached and _supply_positions[index].is_finite():return _supply_positions[index]
 var gate:=supplies[index];var lane: float=[-2.6,2.6,2.6,-2.6][index%4]
 var at:=points[gate]+direction(gate).cross(Vector3.UP)*lane
 var y:=surface_y(Vector2(at.x,at.z))
 if is_finite(y):
  at.y=y
  if cached:_supply_positions[index]=at
 return at
func _lap_time(row: Dictionary,at: float):
 var duration:=maxf(0,at-float(row.race.get("lap_started",0)))
 var times: Array=row.race.get("lap_times",[])
 if times.size()<ROUTES.LAPS and duration>0:
  times.append(duration);row.race.lap_times=times
  row.race.best_lap=duration if float(row.race.get("best_lap",-1))<0 else minf(float(row.race.best_lap),duration)
 row.race.lap_started=at
func _place(id: String) -> int:
 var row: Dictionary=party.state.roster[id];var place:=1
 var finish:=float(row.get("finish",-1));var progress:=float(row.get("race",{}).get("progress",0))
 for other: Dictionary in party.state.roster.values():
  var other_finish:=float(other.get("finish",-1))
  if other_finish>=0 and (finish<0 or other_finish<finish-.001):place+=1
  elif finish<0 and other_finish<0 and float(other.get("race",{}).get("progress",0))>progress+.05:place+=1
 return place
func _update_places():
 for id: String in party.state.roster:
  var row: Dictionary=party.state.roster[id];var race: Dictionary=row.race;var place:=_place(id)
  var old_place:=int(race.get("place",place));var old_progress:=float(race.get("rank_progress",race.progress))
  if int(race.get("field_count",0))==party.state.roster.size() and row.finish<0 and race.tracked and old_progress>5 and float(race.progress)>old_progress+.2 and place<old_place and float(party._clock)-float(race.last_overtake)>3:
   race.overtakes=mini(1000,int(race.overtakes)+old_place-place);race.last_overtake=float(party._clock)
  race.place=place;race.rank_progress=float(race.progress);race.field_count=party.state.roster.size()
func _sync_progress(row: Dictionary,cursor: float):
 row.race.cursor=cursor;row.race.progress=cursor
 row.race.furthest=maxf(float(row.race.get("furthest",0)),cursor)
 row.race.lap=clampi(1+floori(maxf(0,cursor)/length),1,ROUTES.LAPS)
 row.ring=maxi(1,floori(maxf(0,cursor)/length*points.size())+1)
 row.race.safe=posmod(int(row.ring)-1,points.size());row.race.gate_seq=maxi(int(row.race.gate_seq),int(row.ring)-1)
func _advance(row: Dictionary,previous: Vector3,at: Vector3,dt: float) -> Dictionary:
 var moved:=Vector2(at.x-previous.x,at.z-previous.z).length()
 var motion_credit:=minf(MAX_TRACK_SPEED*.18,float(row.race.get("motion_credit",0))+MAX_TRACK_SPEED*dt)
 if moved>motion_credit+.05:
  row.race.motion_credit=0.0;row.race.corner_credit=0.0;row.race.tracked=false
  return {"advanced":false,"old":float(row.race.cursor),"new":float(row.race.cursor)}
 row.race.motion_credit=maxf(0,motion_credit-moved)
 var old:=float(row.race.cursor);var cursor:=old
 var corner_credit:=float(row.race.get("corner_credit",0));var last_sample:=previous
 var steps:=clampi(ceili(moved/2.0),1,16);var tracked:=true
 for i in steps:
  var sample:=previous.lerp(at,float(i+1)/steps)
  var traveled:=Vector2(sample.x-last_sample.x,sample.z-last_sample.z).length();last_sample=sample
  corner_credit=minf(width*1.75,corner_credit+traveled*1.5)
  var projected:=_projection(sample,cursor,maxf(30.0,width*3.0))
  if projected.is_empty() or float(projected.gap)>width*.5+2.75 or sample.y<float(projected.at.y)-3.0 or sample.y>float(projected.at.y)+32.0:
   tracked=false;break
  var gain:=float(projected.distance)-cursor
  if gain>corner_credit+.05:tracked=false;break
  corner_credit=maxf(0,corner_credit-maxf(0,gain));cursor=float(projected.distance)
  row.race.safe_at=projected.at;row.race.safe_forward=projected.forward
 row.race.corner_credit=corner_credit;row.race.tracked=tracked
 _sync_progress(row,cursor)
 return {"advanced":cursor>old,"old":old,"new":cursor}
func tick(dt: float,riders: Dictionary):
 if not is_finite(dt) or dt<=0:return
 dt=minf(dt,.25)
 _ensure()
 if not _playing() or points.is_empty():
  if is_instance_valid(_venue):_venue.sync_visuals()
  return
 for id: String in party.state.roster:
  var row:=_row(id);var actor: Node3D=riders.get(id)
  if not is_instance_valid(actor) or float(row.finish)>=0 or bool(row.get("eliminated",false)):continue
  var at:=actor.global_position
  if not at.is_finite():_recover(id);continue
  if row.race.pending:
   if at.distance_to(row.race.expected)<5:row.race.pending=false
   elif float(party._clock)-float(row.race.recover_at)<.8:continue
   else:row.race.pending=false
  var safe_at: Vector3=row.race.get("safe_at",at_distance(float(row.race.cursor)))
  if at.y<safe_at.y-8.0:
   var floor_at:=_surface(Vector2(at.x,at.z))
   if floor_at.is_finite() and at.y<floor_at.y-9.0 or not floor_at.is_finite() and at.y<safe_at.y-30.0:_recover(id);continue
  var previous:=Vector3(row.last[0],row.last[1],row.last[2]) if row.get("last",[]).size()==3 else at
  var furthest:=float(row.race.get("furthest",0))
  var progress:=_advance(row,previous,at,dt)
  _jetpack_tick(id,row,actor,dt)
  SKILLS.tick(self,id,actor,riders,dt,progress)
  row.race.offtrack=0.0 if row.race.tracked else float(row.race.offtrack)+dt
  row.race.wrongway=minf(2,float(row.race.wrongway)+dt) if float(progress.new)<float(progress.old)-.02 else maxf(0,float(row.race.wrongway)-dt*2)
  if float(progress.new)>=length*ROUTES.LAPS and float(progress.old)<length*ROUTES.LAPS:
   var fraction:=clampf((length*ROUTES.LAPS-float(progress.old))/maxf(.0001,float(progress.new)-float(progress.old)),0,1)
   row.finish=maxf(0,float(party.state.elapsed)-dt*(1-fraction));row.points=100;_sync_progress(row,length*ROUTES.LAPS);_lap_time(row,float(row.finish))
   if float(party.state.racing.finished_at)<0:party.state.racing.finished_at=row.finish;party.state.remaining=minf(float(party.state.remaining),GRACE)
   _event("finish",id,at)
  elif furthest<length and float(row.race.furthest)>=length:
   var fraction:=clampf((length-float(progress.old))/maxf(.0001,float(progress.new)-float(progress.old)),0,1)
   _lap_time(row,maxf(0,float(party.state.elapsed)-dt*(1-fraction)));_event("lap",id,at)
  row.last=[at.x,at.y,at.z]
  if float(row.finish)<0:_pickups(id,at);_features(id,actor)
 _shot_tick(dt,riders);_update_places()
 if is_instance_valid(_venue):_venue.sync_visuals()
func finished() -> bool:
 if party.state.roster.is_empty():return false
 for row: Dictionary in party.state.roster.values():
  if not bool(row.get("eliminated",false)) and float(row.get("finish",-1))<0:return false
 return true
func ahead(a: String,b: String) -> bool:
 var aa: Dictionary=party.state.roster[a];var bb: Dictionary=party.state.roster[b]
 if float(aa.get("finish",-1))>=0 or float(bb.get("finish",-1))>=0:
  if float(aa.get("finish",-1))<0:return false
  if float(bb.get("finish",-1))<0:return true
  if not is_equal_approx(float(aa.finish),float(bb.finish)):return float(aa.finish)<float(bb.finish)
 var pa:=float(aa.get("race",{}).get("progress",0));var pb:=float(bb.get("race",{}).get("progress",0))
 return pa>pb if not is_equal_approx(pa,pb) else a.naturalnocasecmp_to(b)<0
func bot_goal(id: String,_rider: Node3D) -> Vector3:
 _ensure()
 if points.is_empty():return party._ground(start_xz(_course))
 var row:=_row(id)
 var cursor:=float(row.race.get("cursor",row.race.get("progress",0)))
 return at_distance(cursor+clampf(4.0+absf(_rider.speed)*.35,5.0,12.0))
func bot_controls(id: String,rider: Node3D,controls: Dictionary,dt: float,level: Dictionary):
 if not _playing() or points.is_empty():return
 var row:=_row(id)
 if float(row.finish)>=0:controls.clear();return
 var goal:=bot_goal(id,rider);var delta:=goal-rider.global_position;var desired:=atan2(-delta.x,-delta.z);var error:=wrapf(desired-rider.rotation.y,-PI,PI)
 var pace:=clampf(float(level.get("pace",.82))+.15,.78,1.0)
 var cursor:=float(row.race.get("cursor",0))
 var top:=float(rider.party_stats.get("speed",16.0))*pace
 top*=1.35 if float(row.get("boost",0))>0 else .72 if float(row.get("slow",0))>0 else 1.0
 # Read individual bends, not their net heading: a left-right sequence can
 # point straight ahead overall and still require a real braking decision.
 # Brake distance is physical v²= u²+2as, with room for the input easing.
 var braking:=maxf(12.0,float(rider.party_stats.get("accel",18))*1.25)
 for ahead_distance: float in [0.0,6.0,12.0,20.0,30.0,42.0]:
  var station:=cursor+ahead_distance
  var curvature:=forward_at(station-4).signed_angle_to(forward_at(station+4),Vector3.UP)/8.0
  var corner:=HANDLING.corner_speed(float(rider.party_stats.get("turn",150)),curvature)
  top=minf(top,sqrt(corner*corner+2.0*braking*maxf(0,ahead_distance-6.0)))
 controls.clear();controls.move_left=maxf(clampf(error*1.65,-1,1),0);controls.move_right=maxf(-clampf(error*1.65,-1,1),0)
 if absf(error)>.8 and absf(rider.speed)>4.5 or absf(rider.speed)>top+.8:controls.move_back=.65
 else:controls.move_forward=pace*clampf(1.15-absf(error)*.35,.2,1)
 if str(row.item)!="" and float(party._clock)>=float(row.get("ready",0))+.2:action(id,"use")
func guidance_target(_id: String) -> Dictionary:
 return {}
func status(id: String) -> String:
 var row: Dictionary=party.state.roster[id]
 var place:=_place(id);var finish:=float(row.get("finish",-1))
 if finish>=0:return "%d/%d · FINISH %.1fs"%[place,party.state.roster.size(),finish]
 return "%d/%d · Lap %d/%d · %s"%[place,party.state.roster.size(),int(row.get("race",{}).get("lap",1)),ROUTES.LAPS,ITEMS.get(str(row.get("item","")),"Supplies ahead")]
func camera_points() -> Array:
 _ensure();return points.duplicate()
