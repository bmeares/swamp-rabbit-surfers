extends RefCounted
# Individual, host-scored street/trail racing. Players keep ordinary owned
# rider physics; the host alone validates continuous distance and awards supplies.
const ROUTES=preload("res://party/racing_routes.gd")
const VEHICLES=preload("res://party/vehicle_rules.gd")
const SKILLS=preload("res://party/racing_skills.gd")
const HANDLING=preload("res://party/racing_handling.gd")
const SUPPLIES=preload("res://party/racing_items.gd")
const ITEMS:=SUPPLIES.NAMES
const GRACE:=45.0 # b93: 3-4 lap races of ~2-2.5 min; trailing riders get room to finish
const RECOVER_COOLDOWN:=2.0
const MAX_TRACK_SPEED:=46.0 # host bound on tracked planar motion (ride model caps any ride at 40 m/s)
# Position samples (b93 review A1/A4). A sample may cover the time since the
# last one that moved, so one late packet or one long host frame is honest.
const SAMPLE_BURST:=.18        # seconds of motion credit always available
const SAMPLE_GAP_CAP:=.6       # longest gap one sample may make up for
const REACQUIRE_CAP:=1.2       # an untracked rider on the road is tracked again if pace x (time since its last accepted sample, at most this) covers the gain
const AUTO_RECOVER:=3.0        # seconds untracked before the host returns the rider to the road
const WALL_LEAD_CAP:=.034      # catch-up ticks credited ahead of the wall clock are taken back from later frames, up to this
const CORRIDOR_MARGIN:=2.75    # tracked samples stay within the drivable half width plus this
# Per-rider pace: what the host knows the ride can hold (vehicle, stacks, sprint
# ceiling, boost), plus a margin, averaged over a short window.
const PACE_MARGIN:=1.15
const PACE_WINDOW:=2.0
const PACE_DECAY:=1.5          # m/s² the bound eases down after a boost or the start turbo ends (boards coast for long)
const BOOST_TOP:=1.35          # competition.drive_config: x cruise while row.boost runs
const RIDE_TOP_CAP:=38.0       # Player._drive: party top speed before the sprint ceiling
const START_TURBO_WINDOW:=3.0  # seconds after GO in which a rocket start can still be burning
const POP_WINDUP:=.35
# Pads, rings, orbs and crates further than this from a rider are skipped before
# any per-item bookkeeping (the widest trigger is a pad: half width + 1.2 m).
const BROAD_PHASE2:=20.0*20.0
const TRACK_PATH:="res://party/race_track.gd"
const DRIVER=preload("res://party/racing_driver.gd")
const RIDE_FX=preload("res://party/racing_sprint_fx.gd")
const POWER=preload("res://party/racing_power.gd")
const KART=preload("res://party/racing_kart.gd")
const KART_RIDER=preload("res://party/racing_kart_rider.gd")
const JETPACK=preload("res://party/racing_jetpack.gd")
# Gentle catch-up for CPU riders only: a few percent of pace, never above the ride.
const RUBBER_LEAD:=45.0
const RUBBER_TRAIL:=70.0
const RUBBER_MAX_SLOW:=.06
const RUBBER_MAX_HELP:=.04
var party: Node
var points: Array[Vector3]=[]
var distances: Array[float]=[]
var features: Array[Dictionary]=[]
var skill_cuts: Array[Dictionary]=[]
var sequences: Array[Dictionary]=[]
var supplies: Array[int]=[]
var length:=0.0
var width:=7.0
var laps:=ROUTES.LAPS
var orbs: Array=[]   # [station, lane, lift, kind, roof] (racing_routes.orbs)
var _orb_positions: PackedVector3Array=PackedVector3Array()
var _supply_fractions: PackedFloat32Array=PackedFloat32Array()
var _supply_lanes: PackedFloat32Array=PackedFloat32Array()
var _round:=-1
var _course:=""
var _venue: Node
var line: Array[Vector3]=[]
var line_distances: Array[float]=[]
var _leg_lengths: Array[float]=[]
var _shot_shape:=SphereShape3D.new()
var _position_track_id:=0
var _followed:=false
var _tick_usec:=0
var _wall_lead:=0.0
## Off: only the simulated step sizes the motion credit (riders owned by this
## peer never use the wall clock, so hand-stepped fixtures are deterministic).
var wall_clock:=true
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
## The hub owns the round clock (cap_clock); the bare fixtures only have state.
func _cap_clock(seconds: float):
 if party.has_method("cap_clock"):party.cap_clock(seconds)
 else:party.state.remaining=minf(float(party.state.remaining),seconds)
## Every rider by id: the hub's per-tick snapshot when it offers one.
func _field() -> Dictionary:
 return party.riders() if party.has_method("riders") else party._riders()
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
 _position_track_id=0;_feature_positions.clear();_supply_positions.clear();_orb_positions.clear()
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
 var best_at:=Vector3.ZERO;var best_along:=0.0;var best_gap2:=0.0;var best_segment:=-1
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
   best_cost=cost;best_at=point;best_along=along;best_gap2=gap2;best_segment=i
 # One dictionary per query (several per rider per tick), built from the winner.
 if best_segment>=0:best={"at":best_at,"distance":best_along,"gap":sqrt(best_gap2),"segment":best_segment,"forward":forward_at(best_along)}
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
  party.state.racing={"schema":1,"rules":2,"course":course,"name":ROUTES.TITLES[course],"laps":ROUTES.laps(course),"gates":gates,"widths":[],"length":length,"track":profile,"finished_at":-1.0,"event_seq":0,"events":[]}
  for _gate in gates: party.state.racing.widths.append(float(profile.get("width",12.0)))
 var data: Dictionary=party.state.get("racing",{})
 if int(data.get("schema",0))!=1 or str(data.get("course",""))!=course or data.get("gates",[]).size()<8 or data.gates.size()>ROUTES.MAX_GATES: return
 if not ResourceLoader.exists(TRACK_PATH) or not load(TRACK_PATH).valid(data.get("track",{})):return
 for value: Variant in data.gates:
  if not value is Vector3 or not value.is_finite(): points.clear();return
  points.append(value)
 if not _set_line(data.get("track",{}).get("center",data.gates)):points.clear();return
 width=float(data.get("track",{}).get("width",ROUTES.WIDTHS[course]))
 laps=clampi(int(data.get("laps",ROUTES.laps(course))),1,5)
 for i in points.size():distances.append(float(i)*length/points.size())
 features=ROUTES.feature_indices(points.size(),course)
 orbs=ROUTES.orbs(course,length)
 for ring: Array in ROUTES.rings(course,length):
  features.append({"kind":"ring","fraction":float(ring[0])/length,"lane":float(ring[1]),"half":2.2,"height":float(ring[2]),"gate":clampi(roundi(points.size()*float(ring[0])/length),0,points.size()-1)})
 skill_cuts=ROUTES.skill_cuts(course,line,line_distances,length)
 sequences=ROUTES.corner_sequences(course,line,line_distances,length)
 # Rows of three crates before each decision point (a split, a hairpin, a straight).
 _supply_fractions.clear();_supply_lanes.clear()
 for metres: float in ROUTES.item_rows(course):
  var f:=ROUTES.fraction(course,metres)
  for lane: float in [-3.3,0.0,3.3]:
   supplies.append(clampi(roundi(points.size()*f),0,points.size()-1));_supply_fractions.append(f);_supply_lanes.append(lane)
 if _host():
  data.length=length
  if not data.has("shots"):data.shots=[]
  if not data.has("shot_seq"):data.shot_seq=0
  for id: String in party.state.roster: _row(id)
func _row(id: String) -> Dictionary:
 var row: Dictionary=party.state.roster[id]
 if _host() and int(row.get("race",{}).get("round",-1))!=int(party.state.round):
  row.ring=1;row.finish=-1.0;row.points=0;row.item="";row.last=[]
  row.race={"round":int(party.state.round),"safe":0,"progress":0.0,"cursor":0.0,"furthest":0.0,"tracked":true,"safe_at":at_distance(0),"safe_forward":forward_at(0),"motion_credit":MAX_TRACK_SPEED*.18,"corner_credit":1.0,"offtrack":0.0,"recoveries":0,"recover_at":-10.0,"pending":false,"expected":Vector3.ZERO,"pickup_ready":{},"feature_ready":{},"item_seq":0,"gate_seq":0,"wrongway":0.0,"lap":1,"place":1,"pickups":0,"items_used":0,"boosts":0,"overtakes":0,"best_lap":-1.0,"lap_times":[],"lap_started":0.0,"last_overtake":-10.0,"field_count":party.state.roster.size(),"power":POWER.empty(),"orb_ready":{},"orbs":0,"knocked":0,"rejects":0}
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
 var power: Dictionary=POWER.clean(row.get("race",{}).get("power",{}))
 var stats:=VEHICLES.race_profile(selected);POWER.apply(stats,power)
 rider.party_stats=stats;rider.air_hops_max=int(stats.hops)
 if rider.get("race_power") is Dictionary and rider.race_power!=power:rider.race_power=power
 if rider.get_node_or_null("PartyRacingHop")==null:
  var hop: Node=preload("res://party/racing_hop_pose.gd").new();hop.name="PartyRacingHop";rider.add_child(hop);hop.setup(self,rider)
 if rider.get_node_or_null("PartyRaceJetpack")==null:
  var assist: Node=preload("res://party/racing_jetpack.gd").new();assist.name="PartyRaceJetpack";rider.add_child(assist);assist.setup(self,rider)
 if rider.get_node_or_null("PartyRaceSprintFx")==null:
  var fx: Node3D=RIDE_FX.new();rider.add_child(fx);fx.setup(self,rider)
 if not rider.has_meta("party_race_game"):rider.set_meta("party_race_game",weakref(self))
 KART_RIDER.guard_platform(rider)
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
 row.race.tracked=true;row.race.motion_credit=MAX_TRACK_SPEED*SAMPLE_BURST;row.race.corner_credit=1.0;row.race.gap=0.0
 row.last=[at.x,at.y,at.z]
 # Only the host's own rescue protects the rider while it lands; a manual Reset
 # is a choice and must not be a way to dodge an incoming Popper.
 if not manual:
  row.shield=maxf(float(row.get("shield",0)),.6)
  row.race.recovery_until=maxf(float(row.race.get("recovery_until",0)),float(party.state.elapsed)+1.4)
  row.boost=0.0;row.slow=0.0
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
  "bubble": row.shield=maxf(float(row.get("shield",0)),3.0);row.race.bubble_until=float(party.state.elapsed)+3.0;_event("guard",id,actor.global_position,.8)
  "confetti":
   _fire_pop(id,actor)
  "jetpack":
   var now:=float(party.state.elapsed)
   if SUPPLIES.eligible(party.state.roster,id,length,now,laps):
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
  var rival: Node3D=_field().get(other)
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
    _knock_loose(victim,where)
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
 var near:=_position_track_id!=0 # refreshed by tick(); no cache, no skipping
 for index in supplies.size():
  if near and _supply_positions[index].is_finite() and at.distance_squared_to(_supply_positions[index])>BROAD_PHASE2:continue
  var key:=str(index)
  if float(row.race.pickup_ready.get(key,0))>float(party._clock) or at.distance_to(supply_position(index))>2.6:continue
  row.item=SUPPLIES.choose(party.state.roster,id,length,float(party.state.elapsed),int(row.race.item_seq)+index+int(party.state.round),laps)
  row.race.pickups=mini(1000,int(row.race.get("pickups",0))+1)
  row.race.pickup_ready[key]=float(party._clock)+8.0;row.race.item_seq+=1;_event("pickup",id,at,.65)
  return
const PAD_BOOST:=1.2
const RING_BOOST:=1.4
const PAD_LENGTH:=2.2
func _features(id: String,actor: Node3D):
 var row: Dictionary=party.state.roster[id]
 var near:=_position_track_id!=0;var here: Vector3=actor.global_position
 for i in features.size():
  if near and _feature_positions[i].is_finite() and here.distance_squared_to(_feature_positions[i])>BROAD_PHASE2:continue
  if float(row.race.feature_ready.get(str(i),0))>float(party._clock):continue
  var feature: Dictionary=features[i];var at: Vector3=feature_position(i)
  var delta:=actor.global_position-at
  if str(feature.get("kind",""))=="ring":
   # Bonus rings over roof gaps: fly through for a boost.
   if (actor.global_position+Vector3.UP*.9).distance_to(at)<=float(feature.half):
    row.race.feature_ready[str(i)]=float(party._clock)+3
    row.boost=maxf(float(row.get("boost",0)),RING_BOOST);row.race.rings=int(row.race.get("rings",0))+1
    _notice(id,"ring");_event("ring",id,at,.8)
   continue
  var reach:=float(feature.get("half",1.9))+1.2
  if Vector2(delta.x,delta.z).length()>reach or delta.y<-.8 or delta.y>2.3:continue
  var forward:=forward_at(float(feature.get("fraction",0))*length);var side:=Vector3.UP.cross(forward)
  if absf(delta.dot(side))>float(feature.get("half",1.9)) or absf(delta.dot(forward))>PAD_LENGTH:continue
  var kind:=str(feature.get("kind","boost"))
  if kind in ["jump","kicker"]:
   if SUPPLIES.active(row,float(party.state.elapsed)) or not actor.has_method("grounded"):continue
   var grounded: bool=actor.grounded() if actor.is_multiplayer_authority() else actor.motion_hint.y>.5
   if not grounded:continue
   row.race.feature_ready[str(i)]=float(party._clock)+3
   party._effect(id,"trampoline",at,Vector2.ZERO,str(float(feature.get("lift",8.6))) if kind=="kicker" else "8.6");_event("jump",id,at,.7)
   continue
  row.race.feature_ready[str(i)]=float(party._clock)+3
  row.boost=maxf(float(row.get("boost",0)),PAD_BOOST);row.race.boosts=mini(1000,int(row.race.get("boosts",0))+1);_event("boost",id,at,.7)
func _jetpack_tick(id: String,row: Dictionary,_actor: Node3D,dt:=1.0/60.0):
 var now:=float(party.state.elapsed)
 if not SUPPLIES.active(row,now):return
 if not bool(row.race.tracked) or row.race.pending:
  row.race.jetpack_until=now;return
 var moved:=float(row.race.cursor)-float(row.race.get("jetpack_last",row.race.cursor))
 row.race.jetpack_last=float(row.race.cursor)
 row.race.jetpack_stall=float(row.race.get("jetpack_stall",0))+dt if moved<.02 and now-float(row.race.jetpack_start)>.5 else 0.0
 if float(row.race.jetpack_stall)>.4:row.race.jetpack_until=now;return
 if float(row.race.cursor)-float(row.race.get("jetpack_origin",row.race.cursor))>SUPPLIES.JET_DISTANCE or SUPPLIES.leader_gap(party.state.roster,id)<12 or length*laps-float(row.race.cursor)<25:
  row.race.jetpack_until=minf(float(row.race.jetpack_until),now+.55)
 row.shield=maxf(float(row.get("shield",0)),maxf(0,float(row.race.jetpack_until)-now))
 row.slow=0.0
func feature_position(index: int) -> Vector3:
 # These eight course positions are fixed by the immutable physical road.
 # Pre-venue centreline estimates stay uncached; a new road owns new samples.
 var cached:=_position_cache_ready()
 if cached and _feature_positions[index].is_finite():return _feature_positions[index]
 var feature: Dictionary=features[index]
 var station:=float(feature.get("fraction",float(feature.gate)/maxf(1,points.size())))*length
 var at: Vector3=at_distance(station)+Vector3.UP.cross(forward_at(station))*float(feature.get("lane",0))
 var y:=surface_y(Vector2(at.x,at.z))
 if is_finite(y):
  at.y=y+float(feature.get("height",0.0))
  if cached:_feature_positions[index]=at
 return at
## Power orbs: on the road (lift above the surface) or floating over a roof.
func orb_position(index: int) -> Vector3:
 var cached:=_position_cache_ready()
 if cached and _orb_positions.size()==orbs.size() and _orb_positions[index].is_finite():return _orb_positions[index]
 var orb: Array=orbs[index];var station:=float(orb[0])
 var at:=at_distance(station)+Vector3.UP.cross(forward_at(station))*float(orb[1])
 var y:=surface_y(Vector2(at.x,at.z))
 if not is_finite(y):return at+Vector3.UP*float(orb[2])
 at.y=y+(ROUTES.ROOF_ORB_LIFT if bool(orb[4]) else float(orb[2]))
 if cached:
  if _orb_positions.size()!=orbs.size():_orb_positions.resize(orbs.size());_orb_positions.fill(Vector3.INF)
  _orb_positions[index]=at
 return at
func _power_cap(row: Dictionary) -> int:
 return POWER.lap_cap(int(row.race.get("lap",1)),laps)
func _trailing(id: String) -> bool:
 return int(party.state.roster[id].race.get("place",1))>ceili(float(party.state.roster.size())*.5)
func _orbs(id: String,row: Dictionary,at: Vector3):
 var power: Dictionary=row.race.get("power",{})
 if power.is_empty():return
 var near:=_position_track_id!=0 and _orb_positions.size()==orbs.size()
 for i in orbs.size():
  if near and _orb_positions[i].is_finite() and at.distance_squared_to(_orb_positions[i])>BROAD_PHASE2:continue
  if (at+Vector3.UP*.9).distance_to(orb_position(i))>POWER.ORB_RADIUS:continue
  var key:=str(i)
  if float(row.race.orb_ready.get(key,0))>float(party._clock):continue
  row.race.orb_ready[key]=float(party._clock)+POWER.ORB_RESPAWN
  # Rooftop orbs and trailing riders' grabs are worth a second stack.
  var bonus:=(1 if bool(orbs[i][4]) else 0)+(1 if _trailing(id) else 0)
  var gained:=POWER.grant(power,str(orbs[i][3]),_power_cap(row),bonus)
  row.race.orbs=int(row.race.orbs)+1
  if not gained.is_empty():_event("power",id,orb_position(i),.7)
## A Popper hit knocks the victim's highest stack loose as a grabbable orb.
func _knock_loose(id: String,where: Vector3):
 var row: Dictionary=party.state.roster[id]
 var actor: Node=party._riders().get(id)
 var stats: Variant=actor.get("party_stats") if is_instance_valid(actor) else null
 if stats is Dictionary and bool(stats.get("sturdy",false)):_notice(id,"sturdy");return
 var kind:=POWER.knock(row.race.get("power",{}))
 if kind=="":return
 row.race.knocked=int(row.race.knocked)+1
 var data: Dictionary=party.state.racing
 if not data.has("drops"):data.drops=[]
 data.drop_seq=int(data.get("drop_seq",0))+1
 var floor_y:=surface_y(Vector2(where.x,where.z))
 var at:=Vector3(where.x,(floor_y if is_finite(floor_y) else where.y)+.9,where.z)
 data.drops.append({"id":int(data.drop_seq),"kind":kind,"at":at,"until":float(party.state.elapsed)+POWER.DROP_LIFE,"from":id,"armed":float(party.state.elapsed)+.8})
 while data.drops.size()>POWER.MAX_DROPS:data.drops.pop_front()
func _drop_tick():
 var data: Dictionary=party.state.racing
 if not data.has("drops") or data.drops.is_empty():return
 var now:=float(party.state.elapsed);var keep: Array=[];var field:=_field()
 for drop: Dictionary in data.drops:
  if now>float(drop.until):continue
  var taken:=false
  if now>=float(drop.armed):
   for id: String in party.state.roster:
    # The rider who lost the stack cannot simply turn round and take it back.
    if id==str(drop.get("from","")):continue
    var row: Dictionary=party.state.roster[id];var actor: Node3D=field.get(id)
    if float(row.finish)>=0 or not is_instance_valid(actor):continue
    if (actor.global_position+Vector3.UP*.9).distance_to(drop.at)<=POWER.ORB_RADIUS:
     var gained:=POWER.grant(row.race.power,str(drop.kind),_power_cap(row)+1,0)
     if not gained.is_empty():taken=true;_event("power",id,drop.at,.8);break
  if not taken:keep.append(drop)
 data.drops=keep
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
 var station:=float(_supply_fractions[index])*length if index<_supply_fractions.size() else float(supplies[index])*length/maxf(1,points.size())
 var lane:=float(_supply_lanes[index]) if index<_supply_lanes.size() else 0.0
 var at:=at_distance(station)+Vector3.UP.cross(forward_at(station))*lane
 var y:=surface_y(Vector2(at.x,at.z))
 if is_finite(y):
  at.y=y
  if cached:_supply_positions[index]=at
 return at
func _lap_time(row: Dictionary,at: float):
 var duration:=maxf(0,at-float(row.race.get("lap_started",0)))
 var times: Array=row.race.get("lap_times",[])
 if times.size()<laps and duration>0:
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
 row.race.lap=clampi(1+floori(maxf(0,cursor)/length),1,laps)
 row.ring=maxi(1,floori(maxf(0,cursor)/length*points.size())+1)
 row.race.safe=posmod(int(row.ring)-1,points.size());row.race.gate_seq=maxi(int(row.race.gate_seq),int(row.ring)-1)
## Seconds a remote rider's sample may cover this tick: the simulated step, or
## the wall clock when the host itself stalled (one long frame delays every
## guest's samples at once). Several physics ticks in one rendered frame (a 30
## fps host, a catch-up burst) are not credited twice: what they were given
## ahead of the wall clock (_wall_lead) comes off the next frame, and a stall
## longer than SAMPLE_GAP_CAP is simply dropped, so a hitching or resuming host
## never hands out more than the time that passed.
func _real_step(dt: float) -> float:
 var now:=Time.get_ticks_usec()
 if not wall_clock or _tick_usec<=0:
  _tick_usec=now;_wall_lead=0.0
  return dt
 var wall:=float(now-_tick_usec)*.000001*Engine.time_scale;_tick_usec=now
 var real:=clampf(wall-_wall_lead,dt,SAMPLE_GAP_CAP)
 _wall_lead=clampf(_wall_lead+real-wall,0.0,WALL_LEAD_CAP)
 return real
## The fastest this rider can honestly be going, from what the host knows:
## vehicle, Speed/Sprint stacks, an active boost or jetpack, the start turbo.
## Eases down (PACE_DECAY) so a rider coasting out of a boost stays inside it.
func _pace_bound(row: Dictionary,dt: float) -> float:
 var race: Dictionary=row.race
 var profile: Dictionary=VEHICLES.RACING.get(str(row.get("tuning",{}).get("vehicle","bike")),VEHICLES.RACING.bike)
 var power: Dictionary=race.get("power",{})
 var now:=float(party.state.get("elapsed",0.0))
 var cruise:=POWER.cruise(profile,power)
 if SUPPLIES.active(row,now):cruise=maxf(cruise,JETPACK.TOP)
 var top:=minf(cruise*(BOOST_TOP if float(row.get("boost",0))>0 else 1.0),RIDE_TOP_CAP)
 var target:=KART.ceiling(top,cruise,POWER.sprint_ceiling(profile,power),str(profile.mode),now<START_TURBO_WINDOW)*PACE_MARGIN
 var bound:=maxf(target,float(race.get("bound",0.0))-PACE_DECAY*dt)
 race.bound=bound
 return bound
## Lateral room for a tracked sample at a station: the drivable road there
## (pinches narrow it, rooftop lanes widen it) plus a margin for Sync jitter.
func _corridor(station: float) -> float:
 return half_width_at(station)+CORRIDOR_MARGIN
func _on_course(projected: Dictionary,sample: Vector3) -> bool:
 return not projected.is_empty() and float(projected.gap)<=_corridor(float(projected.distance)) and sample.y>=float(projected.at.y)-3.0 and sample.y<=float(projected.at.y)+32.0
## Walks the cursor along the line under a plausible sample and returns how far
## it got. _followed is false when the path left the road or gained more arc
## than the distance ridden allows (the part before that still counts).
func _follow(row: Dictionary,previous: Vector3,at: Vector3,moved: float) -> float:
 var cursor:=float(row.race.cursor);_followed=false
 var corner_credit:=float(row.race.get("corner_credit",0));var last_sample:=previous
 var steps:=clampi(ceili(moved/2.0),1,16)
 for i in steps:
  var sample:=previous.lerp(at,float(i+1)/steps)
  var traveled:=Vector2(sample.x-last_sample.x,sample.z-last_sample.z).length();last_sample=sample
  corner_credit=minf(width*1.75,corner_credit+traveled*1.5)
  var projected:=_projection(sample,cursor,maxf(30.0,width*3.0))
  if not _on_course(projected,sample) or float(projected.distance)-cursor>corner_credit+.05:
   row.race.corner_credit=corner_credit;return cursor
  corner_credit=maxf(0,corner_credit-maxf(0,float(projected.distance)-cursor));cursor=float(projected.distance)
  row.race.safe_at=projected.at;row.race.safe_forward=projected.forward
 row.race.corner_credit=corner_credit;_followed=true
 return cursor
## An untracked rider who is on the road is tracked again when the distance
## fits the time since its last accepted sample at its own pace (a stall of up
## to REACQUIRE_CAP seconds); anything further waits for the automatic return.
func _reacquire(row: Dictionary,at: Vector3,cursor: float,allowance: float) -> float:
 var projected:=_projection(at,cursor,maxf(maxf(30.0,width*3.0),minf(allowance,120.0)+width))
 if not _on_course(projected,at) or absf(float(projected.distance)-cursor)>allowance+.05:return NAN
 row.race.safe_at=projected.at;row.race.safe_forward=projected.forward
 row.race.motion_credit=MAX_TRACK_SPEED*SAMPLE_BURST;row.race.corner_credit=1.0
 return float(projected.distance)
## `real` is the time the sample may cover (_real_step); `gap` counts the time
## since the last accepted sample that moved and sizes the motion credit.
func _advance(row: Dictionary,previous: Vector3,at: Vector3,dt: float,real:=0.0) -> Dictionary:
 var race: Dictionary=row.race
 real=maxf(real,dt)
 var old:=float(race.cursor);var was_tracked:=bool(race.tracked)
 var moved:=Vector2(at.x-previous.x,at.z-previous.z).length()
 var bound:=_pace_bound(row,dt)
 var gap:=minf(float(race.get("gap",0.0))+real,REACQUIRE_CAP)
 var motion_credit:=minf(MAX_TRACK_SPEED*clampf(gap,SAMPLE_BURST,SAMPLE_GAP_CAP),float(race.get("motion_credit",0))+MAX_TRACK_SPEED*real)
 var pace:=minf(bound*PACE_WINDOW,float(race.get("pace",bound*PACE_WINDOW))+bound*real)
 var cursor:=old;var followed:=false
 if moved<=motion_credit+.05:
  race.motion_credit=maxf(0,motion_credit-moved)
  cursor=_follow(row,previous,at,moved);followed=_followed
  # Pace covers the distance ridden and the arc gained, whichever is larger.
  var spend:=maxf(moved,cursor-old)
  if spend>pace+.05:followed=false;cursor=old
  else:pace=maxf(0.0,pace-spend)
 else:
  race.motion_credit=0.0;race.corner_credit=0.0
 var tracked:=followed
 if not followed:
  var regained:=_reacquire(row,at,cursor,minf(bound*gap,pace))
  if is_finite(regained):pace=maxf(0.0,pace-absf(regained-cursor));cursor=regained;tracked=true
 race.pace=pace
 race.gap=0.0 if tracked and (moved>.01 or not followed) else gap
 if was_tracked and not tracked:race.rejects=int(race.get("rejects",0))+1
 race.tracked=tracked
 _sync_progress(row,cursor)
 return {"advanced":cursor>old,"old":old,"new":cursor}
func tick(dt: float,riders: Dictionary):
 if not is_finite(dt) or dt<=0:return
 dt=minf(dt,.25)
 _ensure()
 if not _playing() or points.is_empty():
  _tick_usec=0
  if is_instance_valid(_venue):_venue.sync_visuals()
  return
 var real:=_real_step(dt)
 _position_cache_ready() # once per tick: the broad phase below trusts _position_track_id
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
  # Riders this peer simulates move one physics step per tick; only a remote
  # rider's samples follow the wall clock.
  var progress:=_advance(row,previous,at,dt,dt if actor.is_multiplayer_authority() else real)
  _jetpack_tick(id,row,actor,dt)
  SKILLS.tick(self,id,actor,riders,dt,progress)
  row.race.offtrack=0.0 if row.race.tracked else float(row.race.offtrack)+dt
  # Untracked for good (off the road, or somewhere it cannot have ridden to):
  # put the rider back on the last accepted road position.
  if float(row.race.offtrack)>=AUTO_RECOVER and _recover(id):continue
  row.race.wrongway=minf(2,float(row.race.wrongway)+dt) if float(progress.new)<float(progress.old)-.02 else maxf(0,float(row.race.wrongway)-dt*2)
  if float(progress.new)>=length*laps and float(progress.old)<length*laps:
   var fraction:=clampf((length*laps-float(progress.old))/maxf(.0001,float(progress.new)-float(progress.old)),0,1)
   row.finish=maxf(0,float(party.state.elapsed)-dt*(1-fraction));row.points=100;_sync_progress(row,length*laps);_lap_time(row,float(row.finish))
   if float(party.state.racing.finished_at)<0:party.state.racing.finished_at=row.finish;_cap_clock(GRACE)
   _event("finish",id,at)
  elif floori(furthest/length)<floori(float(row.race.furthest)/length):
   var boundary:=floorf(float(row.race.furthest)/length)*length
   var fraction:=clampf((boundary-float(progress.old))/maxf(.0001,float(progress.new)-float(progress.old)),0,1)
   _lap_time(row,maxf(0,float(party.state.elapsed)-dt*(1-fraction)));_event("lap",id,at)
  row.last=[at.x,at.y,at.z]
  # Only a rider the host is tracking can collect: a teleport earns nothing.
  if float(row.finish)<0 and bool(row.race.tracked) and not bool(row.race.pending):_pickups(id,at);_features(id,actor);_orbs(id,row,at)
 _shot_tick(dt,riders);_drop_tick();_update_places()
 if is_instance_valid(_venue):_venue.sync_visuals()
# ---- hub lifecycle hooks (party/game_kinds.gd documents the module contract) ----
static func launch_xz(_kind: String,course: String,_round: int) -> Vector2: return ROUTES.start_xz(course)
func spawn_yaw(_id: String,_rider: Node) -> float:
 var forward:=forward_at(0.0)
 return atan2(-forward.x,-forward.z)
## "Finished but still playing": a finisher rides its ghosted victory lap (racing_finish.gd) and cannot obstruct racers.
func rider_ghost(_id: String,row: Dictionary) -> bool: return float(row.get("finish",-1))>=0
func result_place(id: String) -> int: return _place(id)
## The stage is ending for this rider (next race, Return, abort, another game):
## take back everything the Cup put on it that the hub does not already remove.
## Called on every peer, before the hub's own cleanup; safe to call twice.
func release_rider(rider: Node):
 if not is_instance_valid(rider):return
 var fx: Node=rider.get_node_or_null("PartyRaceSprintFx")
 if fx:rider.remove_child(fx);fx.queue_free()
 if rider.get("race_kart")!=null:rider.race_kart=null
 if rider.get("race_sprint")!=null:rider.race_sprint=1.0
 if rider.has_meta("party_race_game"):rider.remove_meta("party_race_game")
 KART_RIDER.release_platform(rider)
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
static func level_name(level: Dictionary) -> String:
 var pace:=float(level.get("pace",.82))
 return "easy" if pace<.72 else "normal" if pace<.92 else "hard"
func _rubber(id: String) -> float:
 # Compare with the best still-racing human only; bots never chase each other.
 var own:=float(party.state.roster[id].race.get("progress",0));var best:=-INF;var field:=_field()
 for other: String in party.state.roster:
  var row: Dictionary=party.state.roster[other]
  if other==id or float(row.get("finish",-1))>=0 or bool(row.get("eliminated",false)):continue
  var actor: Node=field.get(other)
  if is_instance_valid(actor) and actor.get_meta("party_bot",false):continue
  best=maxf(best,float(row.get("race",{}).get("progress",0)))
 if not is_finite(best):return 1.0
 var gap:=own-best
 if gap>RUBBER_LEAD:return 1.0-minf(RUBBER_MAX_SLOW,(gap-RUBBER_LEAD)/600.0)
 if gap<-RUBBER_TRAIL:return 1.0+minf(RUBBER_MAX_HELP,(-gap-RUBBER_TRAIL)/800.0)
 return 1.0
func bot_controls(id: String,rider: Node3D,controls: Dictionary,_dt: float,level: Dictionary):
 # (Sprint uses the kart's own meter; Hop/air hops follow the roof profile.)
 if not _playing() or points.is_empty():return
 var row:=_row(id)
 # Finished CPU riders are driven by their victory-lap autopilot in Player._drive.
 if float(row.finish)>=0:controls.clear();return
 var memory: Dictionary=rider.get("decisions") if rider.get("decisions") is Dictionary else {}
 DRIVER.fresh(memory,int(party.state.get("round",-1))) # a series reuses the same CPU riders
 if not memory.has("seed"):memory.seed=float(posmod(id.hash(),997))/997.0
 var skill: Dictionary=DRIVER.skill(level_name(level))
 var top:=float(rider.party_stats.get("speed",16.0))*_rubber(id)
 top*=1.35 if float(row.get("boost",0))>0 else .72 if float(row.get("slow",0))>0 else 1.0
 var kart: RefCounted=rider.get("race_kart")
 if kart!=null and float(kart.turbo)>0:top*=1.0+preload("res://party/racing_kart.gd").TURBO_TOP
 if kart!=null and bool(kart.sprinting):top*=float(rider.party_stats.get("sprint_mult",1.22))
 DRIVER.drive(self,rider,float(row.race.get("cursor",0)),skill,top,controls,memory,_dt)
 _bot_item(id,row,memory)
func _bot_item(id: String,row: Dictionary,memory: Dictionary):
 var item:=str(row.get("item",""))
 if item=="":memory.item_since=-1.0;return
 var now:=float(party._clock)
 if float(memory.get("item_since",-1))<0:memory.item_since=now
 if now<float(row.get("ready",0))+.2:return
 var held:=now-float(memory.item_since)
 var cursor:=float(row.race.get("cursor",0))
 var straight:=absf(DRIVER.bend(self,cursor,cursor+40.0))<.35
 var use:=false
 match item:
  "bubble":use=not incoming(id).is_empty() or held>7.0
  "confetti":
   for other: String in party.state.roster:
    var gap:=float(party.state.roster[other].get("race",{}).get("progress",0))-float(row.race.get("progress",0))
    if other!=id and float(party.state.roster[other].get("finish",-1))<0 and gap>5.0 and gap<34.0:use=true;break
   use=use or held>8.0
  _:use=true
 if use:action(id,"use")
## Kart hooks (owner side). Half width of the drivable road at a station.
func half_width_at(station: float) -> float:
 var track:=_surface_track()
 return float(track.half_at(station)) if track else width*.5
## Rooftop height above the road at (station, offset); 0 on the street.
func roof_side(station: float) -> float:
 var track:=_surface_track()
 return float(track.roof_side(station)) if track else 0.0
## Whether this rider could get onto the roof element at a station: ramps are
## open to all; a gate run (no ramp) needs the reach of the rider's Jump stacks.
func can_reach_roof(rider: Node3D,station: float,margin:=0.0) -> bool:
 var track:=_surface_track()
 if track==null:return false
 var element: Dictionary=track.roof_run(station)
 if element.is_empty() or int(element.get("gate",0))<=0:return true
 var stats: Dictionary=rider.party_stats
 return POWER.reach(float(stats.get("hop_scale",1.0)),int(stats.get("hops",1)))>=float(element.h1)+.6+margin
func roof_height(station: float,offset: float) -> float:
 var track:=_surface_track()
 return float(track.roof_height(station,offset)) if track else 0.0
const LANE_MARGIN:=1.3
## Lateral window (Vector2(lo, hi), + = left) a CPU rider keeps to at a station:
## the roof lane or the street beside it.
func lane_window(station: float,high: bool) -> Vector2:
 var half:=half_width_at(station)
 var window:=Vector2(-half+LANE_MARGIN,half-LANE_MARGIN)
 var track:=_surface_track()
 if track==null:return window
 var side:=float(track.roof_side(station))
 if side!=0.0:
  var inner:=ROUTES.ROOF_INNER
  var lane:=Vector2(inner+LANE_MARGIN,half-LANE_MARGIN) if high else Vector2(-half+LANE_MARGIN,inner-LANE_MARGIN-.4)
  window=lane if side>0 else Vector2(-lane.y,-lane.x)
 return window
## Start results are owner-side presentation; the host's scoring never
## depends on them. Recent ones are kept per rider for the HUD (driving_notice).
var _driving_notices: Dictionary={}
func start_result(rider: Node,kind: String):
 _driving_notices[party._id(rider)]={"kind":kind,"time":float(party.state.get("elapsed",0)),"clock":Time.get_ticks_msec()}
func driving_notice(id: String) -> Dictionary:
 var notice: Dictionary=_driving_notices.get(id,{})
 if notice.is_empty() or Time.get_ticks_msec()-int(notice.clock)>1600:return {}
 return notice
func guidance_target(_id: String) -> Dictionary:
 return {}
func status(id: String) -> String:
 var row: Dictionary=party.state.roster[id]
 var place:=_place(id);var finish:=float(row.get("finish",-1))
 if finish>=0:return "%d/%d · FINISH %.1fs"%[place,party.state.roster.size(),finish]
 return "%d/%d · Lap %d/%d · %s"%[place,party.state.roster.size(),int(row.get("race",{}).get("lap",1)),laps,ITEMS.get(str(row.get("item","")),"Supplies ahead")]
func camera_points() -> Array:
 _ensure();return points.duplicate()
