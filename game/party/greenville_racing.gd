extends RefCounted
# Individual, host-scored street/trail racing. Players keep ordinary owned
# rider physics; the host alone awards gates, supplies and bounded effects.
const ROUTES=preload("res://party/racing_routes.gd")
const VEHICLES=preload("res://party/vehicle_rules.gd")
const ITEMS:={"tailwind":"Tailwind","bubble":"Bubble guard","confetti":"Confetti tag"}
const GRACE:=25.0
const RECOVER_COOLDOWN:=2.0
var party: Node
var points: Array[Vector3]=[]
var distances: Array[float]=[]
var features: Array[Dictionary]=[]
var supplies: Array[int]=[]
var length:=0.0
var width:=7.0
var _round:=-1
var _course:=""
var _venue: Node

func _init(owner: Node): party=owner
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
func _ensure():
 if party.state.is_empty(): return
 var round_id:=int(party.state.get("round",0));var course:=ROUTES.clean_course(str(party.state.get("course","unity")))
 if _round==round_id and _course==course and not points.is_empty(): return
 _round=round_id;_course=course;points.clear();distances.clear();features.clear();supplies.clear();length=0.0
 if _host() and not party.state.has("racing"):
  var gates: Array=[]
  for xz: Vector2 in ROUTES.sampled(course):
   var at:=_surface(xz)
   if not at.is_finite(): return
   gates.append(at)
  if gates.size()<8 or gates.size()>ROUTES.MAX_GATES: return
  party.state.racing={"schema":1,"course":course,"name":ROUTES.TITLES[course],"laps":ROUTES.LAPS,"gates":gates,"widths":[],"length":0.0,"finished_at":-1.0,"event_seq":0,"events":[]}
  for _gate in gates: party.state.racing.widths.append(float(ROUTES.WIDTHS[course]))
 var data: Dictionary=party.state.get("racing",{})
 if int(data.get("schema",0))!=1 or str(data.get("course",""))!=course or data.get("gates",[]).size()<8 or data.gates.size()>ROUTES.MAX_GATES: return
 for value: Variant in data.gates:
  if not value is Vector3 or not value.is_finite(): points.clear();return
  points.append(value)
 width=float(ROUTES.WIDTHS[course]);distances.append(0.0)
 for i in points.size():
  length+=points[i].distance_to(points[(i+1)%points.size()])
  if i<points.size()-1: distances.append(length)
 features=ROUTES.feature_indices(points.size(),course)
 # Raised lines need a genuinely straight street with a full supported run-up.
 # Choose from the authored road centreline, never from a building roof or corner.
 for feature: Dictionary in features:
  if feature.kind!="roof":continue
  var best_index:=-1;var best_cost:=INF
  for i in range(2,points.size()-2):
   var incoming:=points[i]-points[i-1];var outgoing:=points[i+1]-points[i]
   if incoming.length()<17.5 or outgoing.length()<17.5 or absf(incoming.y)>1.7 or absf(outgoing.y)>1.7:continue
   if incoming.normalized().dot(outgoing.normalized())<.99:continue
   var crowded:=false
   for other: Dictionary in features:
    if other!=feature and points[i].distance_to(points[other.gate])<65:crowded=true;break
   if crowded:continue
   var cost:=absf(float(i)-float(feature.gate))
   if cost<best_cost:best_cost=cost;best_index=i
  if best_index>=0:feature.gate=best_index
  else:feature.kind="boost"
 for fraction: float in [.09,.36,.59,.91]: supplies.append(clampi(roundi(points.size()*fraction),1,points.size()-2))
 if _host():
  data.length=length
  for id: String in party.state.roster: _row(id)
func _row(id: String) -> Dictionary:
 var row: Dictionary=party.state.roster[id]
 if _host() and int(row.get("race",{}).get("round",-1))!=int(party.state.round):
  row.ring=1;row.finish=-1.0;row.points=0;row.item="";row.last=[]
  row.race={"round":int(party.state.round),"safe":0,"progress":0.0,"offtrack":0.0,"recoveries":0,"recover_at":-10.0,"pending":false,"expected":Vector3.ZERO,"pickup_ready":{},"feature_ready":{},"item_seq":0,"gate_seq":0,"wrongway":0.0}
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
 if selected=="cart":
  var lease: Node=rider.get_node_or_null("PartyRaceCart")
  if lease==null:
   lease=load("res://party/cart_visual.gd").new();lease.name="PartyRaceCart";rider.add_child(lease)
   lease.start(rider,party.COLORS[posmod(party.state.roster.keys().find(party._id(rider)),party.COLORS.size())],"racing")
func build_world():
 _ensure()
 if points.is_empty(): return
 party.rings=points.duplicate()
 _venue=load("res://party/racing_venue.gd").new();_venue.name="RacingVenue";_venue.game=self;party._world.add_child(_venue);_venue.build()
 var closure:=preload("res://party/racing_street_lease.gd").new();closure.name="RaceStreetClosure";party._world.add_child(closure);closure.close_route(party,points,str(party.state.racing.name))
func _event(kind: String,id: String,at: Vector3,strength:=1.0):
 if not _playing() or not at.is_finite(): return
 var data: Dictionary=party.state.racing
 data.event_seq=posmod(int(data.event_seq)+1,1000000)
 data.events.append({"seq":data.event_seq,"kind":kind,"rider":id,"at":at,"strength":clampf(strength,0,1),"time":float(party.state.elapsed)})
 while data.events.size()>8: data.events.pop_front()
func _recover(id: String) -> bool:
 var row:=_row(id)
 if float(party._clock)-float(row.race.recover_at)<RECOVER_COOLDOWN: return false
 var gate:=posmod(int(row.ring)-1,points.size());var forward:=direction(gate)
 var at:=points[gate]+forward*.4+Vector3.UP*.45
 row.race.recover_at=float(party._clock);row.race.recoveries+=1;row.race.offtrack=0.0;row.race.pending=true;row.race.expected=at
 row.last=[at.x,at.y,at.z];row.shield=maxf(float(row.get("shield",0)),1.8);row.boost=0.0;row.slow=0.0
 party._effect(id,"rescue",at,Vector2.ZERO,str(atan2(-forward.x,-forward.z)))
 _event("recover",id,at,.6)
 return true
func action(id: String,which: String) -> bool:
 _ensure()
 if not _playing() or points.is_empty() or not party.state.roster.has(id): return true
 var row:=_row(id)
 if float(row.finish)>=0: return true
 if which in ["rescue","interact"]: _recover(id);return true
 if which!="use" or str(row.get("item",""))=="" or float(party._clock)<float(row.get("ready",0)): return true
 var actor: Node3D=party._riders().get(id)
 if not is_instance_valid(actor): return true
 var item:=str(row.item);row.item="";row.ready=float(party._clock)+.6;row.race.item_seq+=1
 match item:
  "tailwind": row.boost=maxf(float(row.get("boost",0)),1.8);_event("boost",id,actor.global_position)
  "bubble": row.shield=maxf(float(row.get("shield",0)),3.0);_event("guard",id,actor.global_position,.8)
  "confetti":
   var target: Node3D;var best:=INF;var forward: Vector3=-actor.global_basis.z
   for other: String in party.state.roster:
    if other==id or float(party.state.roster[other].get("finish",-1))>=0: continue
    var candidate: Node3D=party._riders().get(other)
    if not is_instance_valid(candidate): continue
    var delta:=candidate.global_position-actor.global_position;var distance:=delta.length()
    if distance<3 or distance>24 or absf(delta.y)>5 or delta.normalized().dot(forward)<.68: continue
    var excluded: Array[RID]=[]
    for rider in party._riders().values():
     if rider is CollisionObject3D:excluded.append(rider.get_rid())
    var sight:=PhysicsRayQueryParameters3D.create(actor.global_position+Vector3.UP,candidate.global_position+Vector3.UP,1,excluded)
    if not actor.get_world_3d().direct_space_state.intersect_ray(sight).is_empty():continue
    if distance<best:target=candidate;best=distance
   if is_instance_valid(target):
    var target_id: String=party._id(target);var victim: Dictionary=party.state.roster[target_id]
    if float(victim.get("shield",0))>0: victim.shield=0.0;_event("guard",target_id,target.global_position)
    else: victim.slow=maxf(float(victim.get("slow",0)),.75);_event("tag",target_id,target.global_position,.7)
   _event("confetti",id,actor.global_position,.6)
 return true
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
  if float(row.race.pickup_ready.get(key,0))>float(party._clock) or at.distance_to(points[supplies[index]])>width*.65+1:continue
  var cycle: Array=["tailwind","bubble","confetti"]
  var place:=0
  for other: String in party.state.roster:
   if float(party.state.roster[other].get("race",{}).get("progress",0))>float(row.race.progress):place+=1
  var choice:=posmod(int(row.race.item_seq)+index+int(party.state.round)+posmod(id.hash(),3),3)
  row.item="tailwind" if place>=maxi(1,party.state.roster.size()/2) and choice!=1 else cycle[choice]
  row.race.pickup_ready[key]=float(party._clock)+8.0;row.race.item_seq+=1;_event("pickup",id,at,.65)
  return
func _features(id: String,actor: Node3D):
 var row: Dictionary=party.state.roster[id]
 for i in features.size():
  var feature: Dictionary=features[i];var at: Vector3=points[feature.gate]
  if float(row.race.feature_ready.get(str(i),0))>float(party._clock):continue
  var delta:=actor.global_position-at
  if feature.kind=="roof":
   if Vector2(delta.x,delta.z).length()<3 and delta.y>=1.4 and delta.y<4.0 and actor.velocity.y<2.0:
    row.race.feature_ready[str(i)]=float(party._clock)+4;row.boost=maxf(float(row.get("boost",0)),2.0);_event("boost",id,actor.global_position)
   continue
  if Vector2(delta.x,delta.z).length()>3.2 or delta.y<-.8 or delta.y>2.3:continue
  row.race.feature_ready[str(i)]=float(party._clock)+3
  if feature.kind=="boost":row.boost=maxf(float(row.get("boost",0)),1.2);_event("boost",id,at,.7)
  elif actor.velocity.y<=2:
   party._effect(id,"trampoline",Vector3.ZERO,Vector2.ZERO,"9.5");_event("bounce",id,at,.8)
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
  var previous:=Vector3(row.last[0],row.last[1],row.last[2]) if row.get("last",[]).size()==3 else at
  if at.distance_to(previous)>maxf(10.0,45.0*dt):_recover(id);continue
  var next:=posmod(int(row.ring),points.size());var before:=posmod(next-1,points.size())
  var a:=points[before];var b:=points[next];var line:=Vector2(b.x-a.x,b.z-a.z)
  var t:=clampf(Vector2(at.x-a.x,at.z-a.z).dot(line)/maxf(line.length_squared(),.001),0,1)
  var nearest:=a.lerp(b,t);var distance:=Vector2(at.x-nearest.x,at.z-nearest.z).length()
  row.race.progress=floorf(float(int(row.ring)-1)/points.size())*length+distances[before]+a.distance_to(b)*t
  row.race.offtrack=float(row.race.offtrack)+dt if distance>maxf(12,width*1.8) or at.y<nearest.y-6.5 else maxf(0,float(row.race.offtrack)-dt*2)
  if at.y<nearest.y-10 or float(row.race.offtrack)>2.3:_recover(id);continue
  var forward:=direction(next);var delta:=at-previous
  row.race.wrongway=minf(2,float(row.race.wrongway)+dt) if delta.length_squared()>.002 and delta.dot(forward)<-.02 else maxf(0,float(row.race.wrongway)-dt*2)
  var fraction:=crossed(previous,at,points[next],forward,width*.5+1.0)
  if fraction>=0:
   row.ring+=1;row.race.safe=next;row.race.gate_seq+=1
   if next==0:
    if int(row.ring)>=points.size()*ROUTES.LAPS+1:
     row.finish=maxf(0,float(party.state.elapsed)-dt*(1-fraction));row.points=100;row.race.progress=length*ROUTES.LAPS
     if float(party.state.racing.finished_at)<0:party.state.racing.finished_at=row.finish;party.state.remaining=minf(float(party.state.remaining),GRACE)
     _event("finish",id,at)
    else:_event("lap",id,at)
  row.last=[at.x,at.y,at.z]
  if float(row.finish)<0:_pickups(id,at);_features(id,actor)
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
 var index:=posmod(int(row.ring),points.size());var forward:=direction(index)
 var memory: Dictionary=_rider.decisions
 if int(memory.get("race_gate",-1))!=int(row.ring):memory.race_gate=int(row.ring);memory.race_approach=false;memory.race_gate_time=0.0
 if not memory.get("race_approach",false) and (_rider.global_position-points[index]).dot(forward)>.6 and _rider.global_position.distance_to(points[index])<18:memory.race_approach=true
 if memory.get("race_approach",false) and (_rider.global_position-points[index]).dot(forward)<-2:memory.race_approach=false
 return points[index]+forward*(-4.0 if memory.get("race_approach",false) else .8)
func bot_controls(id: String,rider: Node3D,controls: Dictionary,dt: float,level: Dictionary):
 if not _playing() or points.is_empty():return
 var row:=_row(id)
 if float(row.finish)>=0:controls.clear();return
 var goal:=bot_goal(id,rider);var delta:=goal-rider.global_position;var desired:=atan2(-delta.x,-delta.z);var error:=wrapf(desired-rider.rotation.y,-PI,PI)
 var next:=posmod(int(row.ring),points.size())
 var incoming:=points[next]-points[posmod(next-1,points.size())];incoming.y=0
 var outgoing:=points[(next+1)%points.size()]-points[next];outgoing.y=0
 var bend:=absf(incoming.normalized().signed_angle_to(outgoing.normalized(),Vector3.UP))
 var pace:=clampf(float(level.get("pace",.82))+.15,.78,1.0)
 controls.clear();controls.move_left=maxf(clampf(error*1.65,-1,1),0);controls.move_right=maxf(-clampf(error*1.65,-1,1),0)
 if absf(error)>.8 and absf(rider.speed)>4.5 or bend>.35 and delta.length()<maxf(10,absf(rider.speed)*1.1) and absf(rider.speed)>maxf(4.8,10.5-bend*3.2):controls.move_back=.85
 else:controls.move_forward=pace*clampf(1.2-absf(error)*.4,.22,1)
 var memory: Dictionary=rider.decisions
 memory.race_jump=maxf(0,float(memory.get("race_jump",0))-dt)
 if memory.race_jump<=0:
  for feature: Dictionary in features:
   if feature.kind=="roof" and rider.global_position.distance_to(points[feature.gate])<10:controls.jump=1.0;memory.race_jump=1.0;break
 if str(row.item)!="" and float(party._clock)>=float(row.get("ready",0))+.2:action(id,"use")
func guidance_target(id: String) -> Dictionary:
 _ensure()
 if points.is_empty() or not party.state.roster.has(id):return {}
 var row: Dictionary=party.state.roster[id]
 if float(row.get("finish",-1))>=0:return {}
 var next:=posmod(int(row.ring),points.size());var lap:=mini(ROUTES.LAPS,1+int((int(row.ring)-1)/points.size()))
 return {"at":points[next]+Vector3.UP*1.4,"label":("TURN AROUND · " if float(row.get("race",{}).get("wrongway",0))>.5 else "")+"LAP %d / %d"%[lap,ROUTES.LAPS],"color":Color("70ead0")}
func status(id: String) -> String:
 var row: Dictionary=party.state.roster[id]
 var place:=1;var finish:=float(row.get("finish",-1));var progress:=float(row.get("race",{}).get("progress",0))
 for other: Dictionary in party.state.roster.values():
  var other_finish:=float(other.get("finish",-1))
  if other_finish>=0 and (finish<0 or other_finish<finish-.001):place+=1
  elif finish<0 and other_finish<0 and float(other.get("race",{}).get("progress",0))>progress+.05:place+=1
 if finish>=0:return "%d/%d · FINISH %.1fs"%[place,party.state.roster.size(),finish]
 return "%d/%d · Lap %d/%d · %s"%[place,party.state.roster.size(),mini(ROUTES.LAPS,1+int((int(row.get("ring",1))-1)/maxi(1,points.size()))),ROUTES.LAPS,ITEMS.get(str(row.get("item","")),"Supplies ahead")]
func camera_points() -> Array:
 _ensure();return points.duplicate()
