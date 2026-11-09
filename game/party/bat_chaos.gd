extends RefCounted
signal owned_shaft_sample(packet: Dictionary)
# Two physical baseballs, finite block forts, and unlimited wrist-driven swings.
# Only the host scores contacts; client wrist ownership/history checks stay bounded.
const SWING:=preload("res://party/baseball_swing.gd")
const VISUALS:=preload("res://party/fort_fight_visuals.gd")
const BALL_PREFIX:="fort_ball_"
const BALL_RADIUS:=.42
const BAY_X:=16.0
const BAG_Z:=18.0
const FORT_X:=12.0
const BLOCK_SIZE:=Vector3(1.20,1.35,1.75)
const SHOT_SPEED:=26.0
const FLIGHT_SECONDS:=4.5
const RETURN_SECONDS:=1.0
const TAG_IMMUNITY:=1.8
const TEAM_COLORS:=[Color("70baf0"),Color("e8c547")]
var party: Node
var field:=Transform3D.IDENTITY
var seen_round:=-1
var ball_ids: Array[String]=[]
var shafts: Dictionary={}
var _visual_elapsed:=-1.0
var _received:=0
var _shaft_epoch:=""
var _bag_history: Array=[]
var _owned_previous: Dictionary={}
var _send_buffer: Array=[]
var _sender_key:=""
var _sender_previous:=-99.0
var last_owned_contact: Dictionary={}
var owned_sample_count:=0
var last_sent_shaft: Dictionary={}
var _previous_balls: Dictionary={}
var _visuals: Node3D
func _init(owner: Node): party=owner
func toys() -> Node: return party.toybox()
func count() -> int: return int(party.state.get("longball",{}).get("count",party.state.roster.size()))
func team_of(id: String) -> int:
 return party.team_of(id) if party.has_method("team_of") else int(party.state.roster.get(id,{}).get("team",0))
func ground(local: Vector3) -> Vector3:
 var at: Vector3=field*local
 return party._ground(Vector2(at.x,at.z))-Vector3.UP*1.2
func _vec(raw: Variant) -> Vector3:
 if raw is Vector3: return raw
 return Vector3(float(raw[0]),float(raw[1]),float(raw[2])) if raw is Array and raw.size()==3 else Vector3.ZERO
func _array(at: Vector3) -> Array: return [at.x,at.y,at.z]
func bag_id(team: int) -> String: return BALL_PREFIX+str(clampi(team,0,1))
func forward(team: int) -> Vector3: return field.basis.x*(1 if team==0 else -1)
func anchor(team: int) -> Vector3: return ground(Vector3(-BAY_X if team==0 else BAY_X,0,BAG_Z))+Vector3.UP*1.12
func rally_center(team: int,_elapsed: float) -> Vector3: return anchor(team)
func _team_row(team: int) -> Dictionary: return party.state.get("longball",{}).get("teams",{}).get(str(clampi(team,0,1)),{})
func _rider_rows():
 var seats: Array=[0,0]
 for id in party.state.roster:
  var row: Dictionary=party.state.roster[id];var team:=team_of(id)
  if not row.has("batting_seat"):
   row.batting_seat=seats[team];row.swing_at=-99.0;row.swing_ready=0.0;row.swing_seq=0;row.hit_swing=-1;row.feedback="Aim at the rival fort";row.best=0;row.bat_hits=0
  for key in ["launches","fort_hits","rider_tags"]:row.get_or_add(key,0)
  row.get_or_add("tag_immune_until",0.0)
  seats[team]=maxi(int(seats[team]),int(row.batting_seat)+1)
func _ensure():
 if seen_round==int(party.state.round):
  _rider_rows();return
 seen_round=int(party.state.round);_shaft_epoch="";_bag_history.clear();_owned_previous.clear();_send_buffer.clear();last_owned_contact.clear();last_sent_shaft.clear();_previous_balls.clear();_visual_elapsed=-1;_received=Time.get_ticks_msec();shafts.clear()
 field=party.main.lmx.get("fluor_field",Transform3D.IDENTITY) if party.main.get("lmx") is Dictionary else Transform3D.IDENTITY
 if not party._authority(): return
 if not party.state.has("arcade"): party.state.arcade={"balls":2,"swings":0}
 if not party.state.has("longball"):
  # heat remains a fixed protocol epoch, not a repeated scoring round.
  party.state.longball={"fort_fight":true,"count":party.state.roster.size(),"heat":1,"phase":"attack","phase_at":0.0,"totals":[0,0],"teams":{},"blocks":{},"events":[],"event_seq":0,"hit_seq":0,"launch_seq":0,"land_seq":0,"fort_seq":0,"tag_seq":0,"event_at":[0,0,0],"event_strength":0.0}
  for team in 2:
   party.state.longball.teams[str(team)]={"team":team,"phase":"ready","ready_at":0.0,"last_hit_at":-99.0,"last_hitter":"","launch_at":-99.0,"return_at":0.0,"last_contact":-99.0,"launch_by":"","feedback":"Aim low at cover; loft at riders","contributors":{},"shot":0}
 _rider_rows()
func visual_time() -> float:
 var elapsed:=float(party.state.get("elapsed",0))
 if party._authority(): return elapsed
 var now:=Time.get_ticks_msec()
 if elapsed!=_visual_elapsed: _visual_elapsed=elapsed;_received=now
 if party.state.get("phase","")!="playing" or party.state.get("circuit_paused",false) or party.get_tree().paused: _received=now;return elapsed
 return elapsed+clampf((now-_received)/1000.0,0,.25)
func _seat_offset(team: int,seat: int) -> Vector3:
 var angle: float=[0.0,-.8,.8][posmod(seat,3)]
 return -forward(team)*cos(angle)*1.85+field.basis.z*sin(angle)*1.85
func spawn(id: String,index: int) -> Vector3:
 _ensure()
 var row: Dictionary=party.state.roster.get(id,{})
 var at:=anchor(team_of(id))+_seat_offset(team_of(id),int(row.get("batting_seat",index)))
 return party._ground(Vector2(at.x,at.z))-Vector3.UP*1.17
func prepare_rider(rider: Node3D):
 _ensure()
 if rider.mode!="walk": rider.mode="walk"
 rider.allowed=["walk"];rider.party_stats={"speed":6.6,"accel":26.0,"turn":260.0,"hops":1,"vehicles":false,"stationary":false};rider.air_hops_max=1
 var id: String=party._id(rider)
 if int(rider.get_meta("launch_round",-1))!=int(party.state.round):
  rider.set_meta("launch_round",int(party.state.round))
  var delta:=anchor(team_of(id))-rider.global_position
  rider.rotation.y=atan2(-delta.x,-delta.z)
 if not is_instance_valid(rider.get("rider_anim")) or not is_instance_valid(rider.get("rider_skel")): return
 var pose: Node=rider.get_node_or_null("PartyBatSwing")
 if pose!=null:
  var current: bool=not pose.skeletons.is_empty() and is_instance_valid(pose.skeletons[0]) and pose.skeletons[0]==rider.rider_skel
  for skeleton in pose.skeletons:
   if not is_instance_valid(skeleton): current=false
  if not current: pose.finish();pose=null
 if pose==null:
  pose=SWING.new();pose.name="PartyBatSwing";rider.add_child(pose);pose.setup(party,rider,id)
 pose.sync(visual_time())
func _paint(a: Vector3,b: Vector3,color: Color,width:=.10):
 var steps:=maxi(1,ceili(a.distance_to(b)/2))
 for i in steps:
  var first:=ground(a.lerp(b,float(i)/steps))+Vector3.UP*.04
  var last:=ground(a.lerp(b,float(i+1)/steps))+Vector3.UP*.04
  var delta:=last-first;var mesh:=BoxMesh.new();mesh.size=Vector3(width,.025,delta.length()+.02)
  var line: MeshInstance3D=party._mesh(mesh,(first+last)*.5,color,party._world);line.basis=Basis.looking_at(delta.normalized(),Vector3.UP)
func build_world():
 _ensure();ball_ids.clear();shafts.clear()
 for team in 2:
  var color: Color=TEAM_COLORS[team];var side: float=-1 if team==0 else 1
  # Painted home areas and a clear firing lane between real block towers.
  for z in [-7.0,7.0]:_paint(Vector3(side*9,0,BAG_Z+z),Vector3(side*23,0,BAG_Z+z),color,.13)
  _paint(Vector3(side*23,0,BAG_Z-7),Vector3(side*23,0,BAG_Z+7),color,.13)
  var tee:=CylinderMesh.new();tee.top_radius=.15;tee.bottom_radius=.23;tee.height=.7;tee.radial_segments=12
  party._mesh(tee,anchor(team)-Vector3.UP*.69,Color("303c48"),party._world)
  var ring:=TorusMesh.new();ring.inner_radius=1.5;ring.outer_radius=1.58;ring.rings=24;ring.ring_segments=4
  party._mesh(ring,anchor(team)-Vector3.UP*1.07,color,party._world)
  # Colored rings and cover identify each base without blocking the follow camera.
  var id:=bag_id(team);ball_ids.append(id)
  if not party._authority():continue
  var body: RigidBody3D=toys().spawn_prop(id,"ball",anchor(team),{"radius":BALL_RADIUS,"mass":2.4,"bounce":.24,"color":Color("fff6de"),"grabbable":false,"data":{"team":team}})
  # Use the same ballistic path as the visible aiming arc. Inheriting the
  # world's default air damping made honest low shots fall short of that arc.
  body.linear_damp_mode=RigidBody3D.DAMP_MODE_REPLACE;body.linear_damp=0;body.angular_damp=.12
  for rider in party._riders().values():body.add_collision_exception_with(rider)
  for column in 4:
   for level in 2:
    var blockid:="fort_%d_%d_%d"%[team,column,level]
    var z: float=[-4.2,-2.1,2.1,4.2][column]
    var at:=ground(Vector3(side*FORT_X,0,BAG_Z+z))+Vector3.UP*(BLOCK_SIZE.y*(level+.5)+.025)
    var block: RigidBody3D=toys().spawn_prop(blockid,"crate",at,{"size":BLOCK_SIZE,"mass":1.5,"bounce":.05,"grabbable":false,"fragile":false,"color":color,"data":{"team":team}})
    block.basis=field.basis;block.angular_damp=.45
    body.add_collision_exception_with(block)
    party.state.longball.blocks[blockid]={"team":team,"home":_array(at),"scored":false,"attacker":"","hit_at":-99.0,"fallen_at":-99.0}
 if party._authority() and is_instance_valid(toys().body(bag_id(0))) and is_instance_valid(toys().body(bag_id(1))):
  toys().body(bag_id(0)).add_collision_exception_with(toys().body(bag_id(1)))
 _visuals=VISUALS.new();_visuals.name="FortFightVisuals";party._world.add_child(_visuals);_visuals.setup(self)
 sync_visuals()
func allowed(id: String) -> bool:
 return party._authority() and party.state.get("phase","")=="playing" and not party.state.get("circuit_paused",false) and not party.get_tree().paused and party.state.roster.has(id) and not party.state.roster[id].get("eliminated",false)
func action(id: String,which: String) -> bool:
 _ensure()
 if not allowed(id): return true
 var actor: Node3D=party._riders().get(id);var row: Dictionary=party.state.roster[id]
 if not is_instance_valid(actor) or actor.get("party_locked")==true or float(actor.get("knock_t"))>0: return true
 if which in ["rescue","interact"]:
  if float(row.swing_ready)<=float(party.state.elapsed): party._effect(id,"rescue",spawn(id,0),Vector2.ZERO);row.swing_ready=float(party.state.elapsed)+.8
  return true
 if which!="use" or float(row.swing_ready)>float(party.state.elapsed) or party.state.longball.phase!="attack": return true
 # Swings remain available while a ball is flying; only a ready ball can launch.
 var aim: Vector3=actor.get_meta("party_shot_aim",actor.get_meta("bot_aim",forward(team_of(id))))
 if not aim.is_finite() or aim.length_squared()<.1: return true
 var at: float=float(actor.get_meta("party_batting_at",party.state.elapsed))
 if not is_finite(at): return true
 var body: RigidBody3D=toys().body(bag_id(team_of(id)))
 if is_instance_valid(body) and _team_row(team_of(id)).phase=="ready" and actor.global_position.distance_to(body.global_position)<3.3:
  var delta:=body.global_position-actor.global_position;actor.rotation.y=atan2(-delta.x,-delta.z)
 row.swing_aim=_array(aim);row.swing_at=clampf(at,float(party.state.elapsed)-.28,float(party.state.elapsed)+.04);row.swing_ready=float(party.state.elapsed)+SWING.LENGTH;row.swing_seq+=1;row.swing_phase="attack"
 party.state.arcade.swings+=1;prepare_rider(actor)
 return true
static func _segment_distance(point: Vector3,a: Vector3,b: Vector3) -> float:
 var delta:=b-a
 return point.distance_to(a+delta*clampf((point-a).dot(delta)/maxf(.00001,delta.length_squared()),0,1))
static func launch_angle(aim: Vector3) -> float:
 var pitch:=atan2(aim.y,maxf(.001,Vector2(aim.x,aim.z).length()))
 return deg_to_rad(clampf(22.0+rad_to_deg(pitch)*.65,10.0,44.0))
func launch_velocity(team: int,aim: Vector3) -> Vector3:
 var axis:=forward(team);var across:=Vector3.UP.cross(axis)
 var yaw:=clampf(atan2(aim.dot(across),maxf(.1,aim.dot(axis))),-.42,.42)
 var angle:=launch_angle(aim)
 return (axis*cos(yaw)+across*sin(yaw))*cos(angle)*SHOT_SPEED+Vector3.UP*sin(angle)*SHOT_SPEED
func local_aim(actor: Node3D) -> Vector3:
 var fallback:=forward(team_of(party._id(actor))) if is_instance_valid(actor) else forward(0)
 if not is_instance_valid(actor):return fallback
 if actor.has_meta("bot_aim"):return actor.get_meta("bot_aim")
 # Shared co-op moves P1's actual Camera3D to the overview. Each rider's
 # virtual look transform still carries that seat's independent right stick.
 if actor.get("cam_xf") is Transform3D and actor.cam_xf.is_finite():return -actor.cam_xf.basis.z
 if is_instance_valid(actor.get("cam")):return -actor.cam.global_basis.z
 return fallback
func next_hitter(team: int) -> String:
 var target:=_team_row(team);var best:="";var fewest:=2147483647
 var contributions: Dictionary=target.get("contributors",{})
 for id: String in party.state.roster:
  if team_of(id)!=team or party.state.roster[id].get("eliminated",false) or id==str(target.get("last_hitter","")):continue
  var count_hits:=int(contributions.get(id,0))
  if count_hits<fewest:fewest=count_hits;best=id
 return best
# The host compares owned wrist samples with its own short physical ball history.
func _history_tick(elapsed: float,riders: Dictionary):
 var game: Dictionary=party.state.longball
 var epoch:=str(party.state.round)+":"+str(game.heat)+":"+str(game.phase)
 if epoch!=_shaft_epoch:
  _shaft_epoch=epoch;_bag_history.clear();_owned_previous.clear()
 var roots: Dictionary={}
 for id in riders:
  if is_instance_valid(riders[id]):roots[str(id)]=riders[id].global_position
 var bags: Dictionary={}
 for team in 2:
  var body: RigidBody3D=toys().body(bag_id(team))
  if is_instance_valid(body):bags[team]=body.global_position
 _bag_history.append({"at":elapsed,"bags":bags,"roots":roots})
 while _bag_history.size()>16 or (not _bag_history.is_empty() and elapsed-float(_bag_history[0].at)>.40):_bag_history.pop_front()
func _history_at(at: float,team: int,id: String) -> Dictionary:
 for index in range(1,_bag_history.size()):
  var a: Dictionary=_bag_history[index-1];var b: Dictionary=_bag_history[index]
  if at<float(a.at)-.00001 or at>float(b.at)+.00001:continue
  if not a.bags.has(team) or not b.bags.has(team) or not a.roots.has(id) or not b.roots.has(id):return {}
  var weight:=clampf((at-float(a.at))/maxf(.00001,float(b.at)-float(a.at)),0,1)
  return {"bag":Vector3(a.bags[team]).lerp(b.bags[team],weight),"root":Vector3(a.roots[id]).lerp(b.roots[id],weight),"bracket":[a.at,b.at],"bags":[a.bags[team],b.bags[team]]}
 return {}
func _send_owned_shaft():
 if party._authority() or not party.multiplayer.has_multiplayer_peer() or party.state.get("phase","")!="playing" or party.state.get("circuit_paused",false):return
 var id:=str(party.multiplayer.get_unique_id());var actor: Node3D=party._riders().get(id)
 if not is_instance_valid(actor) or not actor.is_multiplayer_authority() or not party.state.roster.has(id):return
 var pose: Node=actor.get_node_or_null("PartyBatSwing")
 if pose==null:return
 var row: Dictionary=party.state.roster[id];var seq:=int(row.get("swing_seq",0));var started:=float(row.get("swing_at",-99))
 if not pose._prediction.is_empty():seq=int(pose._prediction.seq);started=float(pose._prediction.at)
 var at:=visual_time();var phase:=at-started
 if seq<1 or phase<0 or phase>.50:return
 var shaft: Array=pose.shaft()
 if shaft.size()!=2:_send_buffer.clear();_sender_previous=-99;return
 var key:=str(party.state.round)+":"+str(party.state.longball.heat)+":"+str(seq)
 if key!=_sender_key:_sender_key=key;_sender_previous=-99;_send_buffer.clear()
 var packet: Dictionary={"previous_at":_sender_previous,"round":int(party.state.round),"heat":int(party.state.longball.heat),"seq":seq,"phase":str(party.state.longball.phase),"at":at,"base":shaft[0],"tip":shaft[1],"root":actor.global_position}
 _sender_previous=at
 _send_buffer.append(packet)
 while _send_buffer.size()>9:_send_buffer.pop_front()
 # Send the actual predicted wrist pose immediately. The host still requires
 # an admitted swing with this exact sequence and all normal contact checks.
 # Waiting for a 5 Hz snapshot acknowledgment adds a needless round trip.
 # Retain the bounded samples for one chronological retry when it arrives;
 # the host rejects duplicate/older samples without awarding a second hit.
 if not pose._prediction.is_empty():
  _send_shaft_packet(packet)
  return
 for sample: Dictionary in _send_buffer:
  if int(sample.seq)!=int(row.swing_seq) or at-float(sample.at)>.25:continue
  _send_shaft_packet(sample)
 _send_buffer.clear()
func _send_shaft_packet(sample: Dictionary):
 last_sent_shaft=sample.duplicate()
 owned_shaft_sample.emit(sample.duplicate())
 party.batting_shaft_up.rpc_id(1,sample.round,sample.heat,sample.seq,sample.phase,sample.at,sample.base,sample.tip,sample.root,sample.previous_at)
func receive_owned_shaft(sender: int,round_id: int,heat: int,seq: int,phase_name: String,at: float,base: Vector3,tip: Vector3,root_at: Vector3,previous_at: float=-99.0) -> bool:
 var id:=str(sender)
 if sender<=1 or not allowed(id) or int(party.state.round)!=round_id:return false
 var game: Dictionary=party.state.longball;var row: Dictionary=party.state.roster[id]
 if int(game.heat)!=heat or str(game.phase)!=phase_name or phase_name!="attack":return false
 if seq<1 or int(row.swing_seq)!=seq or str(row.get("swing_phase",""))!=phase_name:return false
 var rider: Node3D=party._riders().get(id)
 if not is_instance_valid(rider) or rider.get_multiplayer_authority()!=sender or rider.party_locked or rider.knock_t>0:return false
 if _shaft_epoch!=str(round_id)+":"+str(heat)+":"+phase_name:return false
 var now:=float(party.state.elapsed)
 if not is_finite(previous_at) or previous_at>=at:return false
 if not is_finite(at) or at>now+.00001 or now-at>.28 or not base.is_finite() or not tip.is_finite() or not root_at.is_finite():return false
 var phase:=at-float(row.swing_at)
 if phase<0 or phase>.50 or absf(base.distance_to(tip)-(SWING.REACH-.18))>.06:return false
 var history:=_history_at(at,team_of(id),id)
 if history.is_empty() or root_at.distance_to(history.root)>1.25 or base.distance_to(root_at)>2.3 or tip.distance_to(root_at)>3.7:return false
 var previous: Dictionary=_owned_previous.get(id,{})
 if not previous.is_empty() and int(previous.seq)==seq and at<=float(previous.at)+.00001:return false
 var shaft: Array=[base,tip];var old: Array=shaft
 if not previous.is_empty() and int(previous.seq)==seq:
  var gap:=at-float(previous.at)
  if base.distance_to(previous.base)>minf(2.0,.12+60*gap) or tip.distance_to(previous.tip)>minf(2.0,.12+60*gap):return false
  if gap<=.08 and absf(previous_at-float(previous.at))<.00001:old=[previous.base,previous.tip]
 owned_sample_count+=1
 _owned_previous[id]={"seq":seq,"at":at,"base":base,"tip":tip}
 shafts[id]=shaft
 var target:=_team_row(team_of(id))
 if int(row.get("hit_swing",-1))==seq or phase<.10 or target.get("phase","")!="ready" or now-float(target.last_contact)<.55:return true
 if root_at.distance_to(history.bag)>3.4:return true
 var distance:=_shaft_distance(history.bag,shaft,old)
 if distance>BALL_RADIUS+.10:return true
 var body: RigidBody3D=toys().body(bag_id(team_of(id)))
 if not is_instance_valid(body):return false
 row.hit_swing=seq;row.bat_hits+=1;target.last_contact=now
 last_owned_contact={"id":id,"seq":seq,"at":at,"phase":phase,"base":base,"tip":tip,"root":root_at,"bag":history.bag,"history_bracket":history.bracket,"history_bags":history.bags,"bag_now":body.global_position,"distance":distance,"received_at":now}
 _contact(id,body,clampf(1-absf(phase-SWING.CONTACT_TIME)/.24,.45,1),now)
 return true
static func _shaft_distance(ball: Vector3,shaft: Array,old: Array) -> float:
 var distance:=_segment_distance(ball,shaft[0],shaft[1])
 for t in [0.0,.25,.5,.75,1.0]:distance=minf(distance,_segment_distance(ball,old[0].lerp(old[1],t),shaft[0].lerp(shaft[1],t)))
 return distance
func _bat_contacts(id: String,rider: Node3D,elapsed: float):
 if party.multiplayer.has_multiplayer_peer() and rider.get_multiplayer_authority()!=1:return
 var pose: Node=rider.get_node_or_null("PartyBatSwing")
 if pose==null: return
 pose.sync(elapsed);var shaft: Array=pose.shaft()
 if shaft.size()!=2:
  # Recovery must not sweep from a stale segment across an invalid pose.
  shafts.erase(id)
  return
 var old: Array=shafts.get(id,shaft);shafts[id]=shaft
 if shaft[0].distance_to(old[0])>4: old=shaft
 var row: Dictionary=party.state.roster[id];var team:=team_of(id);var target:=_team_row(team)
 var phase:=elapsed-float(row.swing_at)
 if int(row.get("hit_swing",-1))==int(row.swing_seq) or target.get("phase","")!="ready" or phase<.10 or phase>.50: return
 if str(row.get("swing_phase",party.state.longball.phase))!=str(party.state.longball.phase):return
 if elapsed-float(target.last_contact)<.55: return
 var body: RigidBody3D=toys().body(bag_id(team))
 if not is_instance_valid(body) or rider.global_position.distance_to(body.global_position)>3.4: return
 var distance:=_shaft_distance(body.global_position,shaft,old)
 if distance>BALL_RADIUS+.10: return
 row.hit_swing=int(row.swing_seq);row.bat_hits+=1;target.last_contact=elapsed
 var timing:=clampf(1-absf(phase-SWING.CONTACT_TIME)/.24,.45,1)
 _contact(id,body,timing,elapsed)
func _contact(id: String,body: RigidBody3D,timing: float,elapsed: float):
 if not allowed(id) or not is_instance_valid(body):return
 var row: Dictionary=party.state.roster[id];var team:=team_of(id);var target:=_team_row(team);var game: Dictionary=party.state.longball
 if game.phase!="attack" or target.phase!="ready" or body!=toys().body(bag_id(team)):return
 var aim:=_vec(row.get("swing_aim",_array(forward(team))))
 if not aim.is_finite() or aim.length_squared()<.1:return
 body.linear_velocity=launch_velocity(team,aim);body.angular_velocity=field.basis*Vector3(3.5,1.0,2.5);body.sleeping=false
 target.phase="flight";target.launch_at=elapsed;target.launch_by=id;target.last_hitter=id;target.last_hit_at=elapsed;target.shot+=1
 target.feedback="Ball away · Dodge the return shot!"
 target.contributors[id]=int(target.contributors.get(id,0))+1
 _previous_balls[team]=body.global_position
 row.launches=int(row.get("launches",0))+1;row.feedback="Ball away!"
 game.hit_seq+=1;game.launch_seq+=1;game.event_at=_array(body.global_position);game.event_strength=clampf(timing,.5,1)
func _event(kind: String,at: Vector3,team: int,actor: String,victim: String=""):
 var game: Dictionary=party.state.longball
 game.event_seq+=1
 game.events.append({"seq":game.event_seq,"kind":kind,"at":_array(at),"team":team,"actor":actor,"victim":victim,"time":float(party.state.elapsed)})
 while game.events.size()>8:game.events.pop_front()
func _return_ball(team: int,elapsed: float):
 var target:=_team_row(team)
 if target.phase!="flight":return
 target.phase="return";target.return_at=elapsed+RETURN_SECONDS
 party.state.longball.land_seq+=1
func _reset_ball(team: int,elapsed: float):
 toys().reset_prop(bag_id(team),anchor(team))
 var target:=_team_row(team);target.phase="ready";target.ready_at=elapsed;target.launch_by=""
 target.feedback="Ball ready · Aim low or loft"
 _previous_balls[team]=anchor(team)
func _tether_tick(team: int,dt: float,_elapsed: float):
 var body: RigidBody3D=toys().body(bag_id(team))
 if not is_instance_valid(body):return
 var wanted:=anchor(team)
 if not body.global_position.is_finite() or body.global_position.distance_to(wanted)>2:toys().reset_prop(bag_id(team),wanted)
 var gravity:=9.8*clampf(float(party.venue_gravity()),.3,1) if party.has_method("venue_gravity") else 9.8
 body.apply_central_force(((wanted-body.global_position)*60-body.linear_velocity*15+Vector3.UP*gravity)*body.mass)
 body.angular_velocity=body.angular_velocity.lerp(Vector3.ZERO,1-exp(-7*dt))
func _mark_block(id: String,attacker: String,elapsed: float):
 var entry: Dictionary=party.state.longball.blocks.get(id,{})
 if entry.is_empty() or entry.scored or not party.state.roster.has(attacker) or team_of(attacker)==int(entry.team):return
 entry.attacker=attacker;entry.hit_at=elapsed
func _strike_block(team: int,id: String,body: RigidBody3D,elapsed: float):
 var target:=_team_row(team);var block: RigidBody3D=toys().body(id)
 if not is_instance_valid(block):return
 _mark_block(id,str(target.launch_by),elapsed)
 # The ball supplies the initial collision. A small off-center follow-through
 # makes a direct square hit topple the same finite block, without fake shards.
 var direction:=forward(team)
 toys().impulse_prop(id,direction*5.0+Vector3.UP*.7,Vector3.UP*.38)
 body.linear_velocity*=.32
 _return_ball(team,elapsed)
func _tag_rider(team: int,id: String,body: RigidBody3D,elapsed: float) -> bool:
 var row: Dictionary=party.state.roster.get(id,{});var target:=_team_row(team)
 var actor:=str(target.launch_by)
 if not allowed(actor) or target.phase!="flight" or not is_instance_valid(body):return false
 if row.is_empty() or team_of(id)==team or float(row.get("tag_immune_until",0))>elapsed or row.get("eliminated",false) or not party.state.roster.has(actor):return false
 var rider: Node3D=party._riders().get(id)
 if not is_instance_valid(rider) or rider.party_locked or rider.knock_t>0:return false
 row.tag_immune_until=elapsed+TAG_IMMUNITY;row.feedback="Tagged · Recover and dodge"
 party.state.longball.totals[team]+=3
 var scoring: Dictionary=party.state.roster[actor];scoring.points=int(scoring.points)+3;scoring.rider_tags+=1;scoring.best=int(scoring.points);scoring.feedback="Rider tag +3"
 target.feedback="Rider tag +3";target.last_hit_at=elapsed
 var push:=Vector2(body.linear_velocity.x,body.linear_velocity.z).normalized()*7.0
 party._effect(id,"hit",rider.global_position,push)
 var game: Dictionary=party.state.longball;game.tag_seq+=1;game.tag_at=_array(rider.global_position+Vector3.UP);game.tag_strength=1.0
 _event("tag",rider.global_position+Vector3.UP,team,actor,id)
 body.linear_velocity*=.25
 _return_ball(team,elapsed)
 return true
func _flight_tick(team: int,elapsed: float):
 var target:=_team_row(team);var body: RigidBody3D=toys().body(bag_id(team))
 if not is_instance_valid(body):return
 var at:=body.global_position;var before: Vector3=_previous_balls.get(team,at);_previous_balls[team]=at
 if not at.is_finite():_return_ball(team,elapsed);return
 var local: Vector3=field.affine_inverse()*at
 var age:=elapsed-float(target.launch_at)
 # A fort or wall ends the attacking portion before a rider behind it can be tagged.
 var nearest:="";var distance:=INF
 for id in party.state.longball.blocks:
  var blockrow: Dictionary=party.state.longball.blocks[id]
  if blockrow.scored or int(blockrow.team)==team:continue
  var block: RigidBody3D=toys().body(str(id))
  if not is_instance_valid(block):continue
  var inverse:=block.global_transform.affine_inverse()
  var extent:=BLOCK_SIZE*.5+Vector3.ONE*BALL_RADIUS
  var hit: Variant=AABB(-extent,extent*2).intersects_segment(inverse*before,inverse*at)
  if hit==null and block not in body.get_colliding_bodies():continue
  var impact: Vector3=block.global_transform*hit if hit is Vector3 else at
  var d:=before.distance_squared_to(impact)
  if d<distance:distance=d;nearest=str(id)
 if nearest!="":_strike_block(team,nearest,body,elapsed);return
 var grounded: bool=age>.2 and not body.get_colliding_bodies().is_empty() and at.y<=ground(local).y+BALL_RADIUS+.16 and body.linear_velocity.y<2
 if grounded:_return_ball(team,elapsed);return
 if age>.12 and body.linear_velocity.length()>4:
  for id in party.state.roster:
   if team_of(id)==team:continue
   var rider: Node3D=party._riders().get(id)
   if not is_instance_valid(rider):continue
   var closest:=Geometry3D.get_closest_points_between_segments(before,at,rider.global_position+Vector3.UP*.40,rider.global_position+Vector3.UP*1.5)
   if closest[0].distance_to(closest[1])<=BALL_RADIUS+.38 and _tag_rider(team,id,body,elapsed):return
 if age>=FLIGHT_SECONDS or absf(local.x)>34 or absf(local.z-BAG_Z)>19 or at.y<ground(local).y-3:_return_ball(team,elapsed)
func _fort_tick(elapsed: float):
 var blocks: Dictionary=party.state.longball.blocks
 for id in blocks:
  var entry: Dictionary=blocks[id];var block: RigidBody3D=toys().body(str(id))
  if not is_instance_valid(block):continue
  if entry.scored:
   if elapsed-float(entry.fallen_at)>3.0:toys().remove_prop(str(id))
   continue
  var attacker:=str(entry.attacker)
  if attacker=="" or elapsed-float(entry.hit_at)>2.5 or not party.state.roster.has(attacker):continue
  # Falling supports can credit the blocks they physically strike, once each.
  if block.linear_velocity.length()>1.2 or block.angular_velocity.length()>1.5:
   for other in block.get_colliding_bodies():
    if other is RigidBody3D and other.get("prop_id")!=null and blocks.has(str(other.prop_id)):_mark_block(str(other.prop_id),attacker,elapsed)
  var fallen: bool=block.global_position.distance_to(_vec(entry.home))>.70 or block.global_basis.y.normalized().dot(Vector3.UP)<.65
  if not fallen:continue
  entry.scored=true;entry.fallen_at=elapsed
  var team:=team_of(attacker);var row: Dictionary=party.state.roster[attacker];var game: Dictionary=party.state.longball
  game.totals[team]+=1;row.points=int(row.points)+1;row.fort_hits+=1;row.best=int(row.points);row.feedback="Fort block +1"
  var target:=_team_row(team);target.feedback="Fort block +1";target.last_hit_at=elapsed
  game.fort_seq+=1;game.fort_at=_array(block.global_position);game.fort_strength=.8
  _event("block",block.global_position,team,attacker)
func tick(dt: float,riders: Dictionary):
 _ensure();sync_visuals()
 if not party._authority():_send_owned_shaft()
 if not party._authority() or party.state.get("phase","")!="playing" or party.state.get("circuit_paused",false) or party.get_tree().paused:return
 var elapsed:=float(party.state.elapsed)
 _history_tick(elapsed,riders)
 for team in 2:
  var target:=_team_row(team)
  if target.phase=="ready":_tether_tick(team,dt,elapsed)
  elif target.phase=="flight":_flight_tick(team,elapsed)
  elif target.phase=="return" and elapsed>=float(target.return_at):_reset_ball(team,elapsed)
 _fort_tick(elapsed)
 for id in party.state.roster:
  var rider: Node3D=riders.get(id)
  if not is_instance_valid(rider):continue
  var local: Vector3=field.affine_inverse()*rider.global_position
  if not rider.global_position.is_finite() or absf(local.x)>29 or absf(local.z-BAG_Z)>13 or rider.global_position.y<ground(local).y-4:
   party._effect(id,"rescue",spawn(id,0),Vector2.ZERO);party.state.roster[id].swing_ready=elapsed+.75;shafts.erase(id)
  _bat_contacts(id,rider,elapsed)
func sync_visuals():
 var elapsed:=visual_time()
 for rider in party._riders().values():
  var pose: Node=rider.get_node_or_null("PartyBatSwing")
  if pose:pose.sync(elapsed)
 if is_instance_valid(_visuals):_visuals.tick(elapsed)
func team_score(team: int) -> float: return float(party.state.get("longball",{}).get("totals",[0,0])[clampi(team,0,1)])
func finished() -> bool:return false # The normal90second round clock owns the finish.
func _bot_aim(team: int,at: Vector3) -> Vector3:
 var delta:=at-anchor(team);var horizontal:=Vector2(delta.x,delta.z).length();var speed2:=SHOT_SPEED*SHOT_SPEED
 var gravity:=9.8*clampf(float(party.venue_gravity()),.3,1) if party.has_method("venue_gravity") else 9.8
 var discriminant:=speed2*speed2-gravity*(gravity*horizontal*horizontal+2*delta.y*speed2)
 var angle:=atan2(speed2-sqrt(maxf(0,discriminant)),gravity*maxf(.1,horizontal))
 var pitch:=deg_to_rad((clampf(rad_to_deg(angle),10,44)-22.0)/.65)
 return Vector3(delta.x,0,delta.z).normalized()*cos(pitch)+Vector3.UP*sin(pitch)
func bot_swinging(id: String) -> bool:
 var row: Dictionary=party.state.roster.get(id,{})
 var phase:=float(party.state.elapsed)-float(row.get("swing_at",-99))
 return phase>=0 and phase<SWING.LENGTH
func bot_goal(id: String,rider: Node3D) -> Vector3:
 _ensure()
 var row: Dictionary=party.state.roster[id];var team:=team_of(id);var target:=_team_row(team);var elapsed:=float(party.state.elapsed)
 var goal:=spawn(id,0)
 var incoming: RigidBody3D=toys().body(bag_id(1-team))
 if is_instance_valid(incoming) and _team_row(1-team).phase=="flight":
  var projected:=incoming.global_position+incoming.linear_velocity*.25
  if _segment_distance(rider.global_position+Vector3.UP,incoming.global_position,projected)<2.0:
   return rider.global_position+field.basis.z*(3.5 if int(row.batting_seat)%2==0 else -3.5)
 if target.phase!="ready":return goal+field.basis.z*sin(elapsed*1.5+float(row.batting_seat)*2)*2.0
 var delta:=anchor(team)-rider.global_position
 if Vector2(delta.x,delta.z).length()>2.05:return goal
 var next:=next_hitter(team)
 if next!="" and next!=id and elapsed-float(target.ready_at)<1.2:return goal
 var humans: bool=party.state.roster.values().any(func(member):return int(member.get("team",0))==team and not bool(member.get("bot",false)))
 if humans and elapsed-float(target.ready_at)<1.4:return goal
 var aim_at:=anchor(1-team)
 var candidates: Array=[]
 for blockid in party.state.longball.blocks:
  var blockrow: Dictionary=party.state.longball.blocks[blockid]
  if int(blockrow.team)!=team and not blockrow.scored and is_instance_valid(toys().body(str(blockid))):candidates.append(toys().body(str(blockid)).global_position)
 if not candidates.is_empty() and int(target.shot)%3!=2:aim_at=candidates[posmod(int(target.shot)+team,candidates.size())]
 else:
  for other in party.state.roster:
   if team_of(other)!=team and is_instance_valid(party._riders().get(other)):
    var victim: Node3D=party._riders()[other];aim_at=victim.global_position+Vector3.UP*1.0+victim.velocity*.35;break
 rider.set_meta("bot_aim",_bot_aim(team,aim_at))
 rider.rotation.y=atan2(-delta.x,-delta.z)
 if elapsed>=float(row.get("cpu_next_swing",.3+int(row.batting_seat)*.2)) and elapsed-float(target.last_contact)>.60:
  var before:=int(row.swing_seq);action(id,"use")
  if int(row.swing_seq)>before:row.cpu_next_swing=elapsed+.86
 return goal
func guidance_target(_id: String) -> Dictionary:return {} # Keep the baseball and aim arc unobstructed.
func phase_info(id: String) -> Dictionary:
 var target:=_team_row(team_of(id));var actor: Node3D=party._riders().get(id);var aim:=local_aim(actor)
 var angle:=rad_to_deg(launch_angle(aim)) if aim.is_finite() else 25.0
 var left:=0
 for block in party.state.get("longball",{}).get("blocks",{}).values():
  if int(block.team)==team_of(id) and not block.scored:left+=1
 return {"phase":"attack","target_phase":"attack","ball_phase":str(target.get("phase","ready")),"seconds":maxf(0,float(target.get("return_at",0))-visual_time()),"team":team_of(id),"feedback":str(target.get("feedback","Aim at the rival fort")),"angle":angle,"launch_style":"LOW" if angle<23 else "LOFT","fort_left":left,"score":team_score(team_of(id)),"next_hitter":next_hitter(team_of(id))}
func status(id: String) -> String:
 var info:=phase_info(id);var target:=_team_row(team_of(id))
 if visual_time()-float(target.get("last_hit_at",-99))<1.0:return str(info.feedback)
 if info.ball_phase=="flight":return "Ball away · Dodge! · %d cover blocks"%info.fort_left
 if info.ball_phase=="return":return "Ball returns in %.1fs · %d cover blocks"%[info.seconds,info.fort_left]
 return "%s %d° · Break cover +1 · Tag +3"%[info.launch_style,roundi(info.angle)]
func camera_target(id: String) -> Vector3:return anchor(team_of(id))
func camera_points() -> Array:return [anchor(0),anchor(1)]
