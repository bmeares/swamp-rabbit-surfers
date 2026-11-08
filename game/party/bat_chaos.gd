extends RefCounted
signal owned_shaft_sample(packet: Dictionary)
# Launch Off: follow a moving team bag, rally it together, then launch it.
# Real wrist-mounted bats hit real rigid bodies; distance is awarded once on landing.
const SWING:=preload("res://party/baseball_swing.gd")
const BAG:=preload("res://party/launch_bag.gd")
const BALL_PREFIX:="launch_bag_"
const BALL_RADIUS:=.55 # compatibility: the bag's horizontal collision radius
const PLATE_Z:=38.0
const BAG_Z:=34.8
const BAY_X:=9.5
const HEATS:=3
const RALLY_SECONDS:=14.0
const LAUNCH_SECONDS:=5.0
const FLIGHT_SECONDS:=6.5
const RESULT_SECONDS:=2.0
const BAY_RADIUS:=6.5
const BEAT_SECONDS:=.90
const CLEAN_BEAT:=.62
const PERFECT_BEAT:=.90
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
func anchor(team: int) -> Vector3: return ground(Vector3(-BAY_X if team==0 else BAY_X,0,BAG_Z))+Vector3.UP*1.05
func rally_center(team: int,elapsed: float) -> Vector3:
 var game: Dictionary=party.state.get("longball",{})
 if game.get("phase","")!="rally":return anchor(team)
 var phase:=clampf((elapsed-float(game.get("phase_at",0)))/RALLY_SECONDS,0,1)
 var angle:=phase*TAU
 var offset:=Vector3(sin(angle)*3.15,0,sin(angle*2)*1.70)
 if posmod(int(game.get("heat",1)),2)==0:offset=Vector3(offset.z,0,offset.x*.68)
 return anchor(team)+field.basis*offset
func _team_row(team: int) -> Dictionary: return party.state.get("longball",{}).get("teams",{}).get(str(clampi(team,0,1)),{})
func _rider_rows():
 var seats: Array=[0,0]
 for id in party.state.roster:
  var row: Dictionary=party.state.roster[id];var team:=team_of(id)
  if not row.has("batting_seat"):
   row.batting_seat=seats[team];row.swing_at=-99.0;row.swing_ready=0.0;row.swing_seq=0;row.hit_swing=-1;row.feedback="Follow the bag";row.best=0.0;row.bat_hits=0
  for key in ["rally_hits","team_links","launches"]:row.get_or_add(key,0)
  seats[team]=maxi(int(seats[team]),int(row.batting_seat)+1)
func _ensure():
 if seen_round==int(party.state.round):
  _rider_rows();return
 seen_round=int(party.state.round);_shaft_epoch="";_bag_history.clear();_owned_previous.clear();_send_buffer.clear();last_owned_contact.clear();last_sent_shaft.clear();_visual_elapsed=-1;_received=Time.get_ticks_msec();shafts.clear()
 field=party.main.lmx.get("fluor_field",Transform3D.IDENTITY) if party.main.get("lmx") is Dictionary else Transform3D.IDENTITY
 if not party._authority(): return
 if not party.state.has("arcade"): party.state.arcade={"balls":2,"swings":0}
 if not party.state.has("longball"):
  party.state.longball={"count":party.state.roster.size(),"heat":1,"phase":"rally","phase_at":0.0,"next_at":RALLY_SECONDS,"totals":[0.0,0.0],"teams":{},"hit_seq":0,"launch_seq":0,"land_seq":0,"result_seq":0,"event_at":[0,0,0],"event_strength":0.0}
  for team in 2:
   party.state.longball.teams[str(team)]={"team":team,"phase":"rally","power":0.0,"combo":0,"last_hit_at":-99.0,"last_hitter":"","launch_at":-99.0,"distance":0.0,"best":0.0,"quality":0.0,"history":[],"landed":false,"last_contact":-99.0,"launch_by":"","beat_index":-1,"beat_credit":0.0,"beat_hitters":{},"beat_base_combo":0,"beat_prior_hitter":"","beat_linked":false,"last_good_beat":-99,"last_grade":0.0,"last_gain":0.0,"feedback":"Follow the bag","clean_hits":0,"team_links":0}
 _rider_rows()
func visual_time() -> float:
 var elapsed:=float(party.state.get("elapsed",0))
 if party._authority(): return elapsed
 var now:=Time.get_ticks_msec()
 if elapsed!=_visual_elapsed: _visual_elapsed=elapsed;_received=now
 if party.state.get("phase","")!="playing" or party.state.get("circuit_paused",false) or party.get_tree().paused: _received=now;return elapsed
 return elapsed+clampf((now-_received)/1000.0,0,.25)
func _seat_offset(seat: int) -> Vector3:
 var angle: float=[0.0,-1.00,1.00][posmod(seat,3)]
 return Vector3(sin(angle)*1.85,0,cos(angle)*1.85)
func spawn(id: String,index: int) -> Vector3:
 _ensure()
 var row: Dictionary=party.state.roster.get(id,{})
 var at:=anchor(team_of(id))+field.basis*_seat_offset(int(row.get("batting_seat",index)))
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
 for distance: float in [15.0,30.0,45.0,60.0,75.0]:
  var extent: float=18+distance*.25
  _paint(Vector3(-extent,0,BAG_Z-distance),Vector3(extent,0,BAG_Z-distance),Color("e0d9a7"),.12)
  for side in [-1,1]:
   var label:=Label3D.new();label.text="%d ft" % roundi(distance*3.28084);label.font_size=28;label.pixel_size=.014;label.outline_size=7;label.modulate=Color("e0d9a7");label.position=ground(Vector3(side*(extent+1),0,BAG_Z-distance))+Vector3.UP*.7;label.billboard=BaseMaterial3D.BILLBOARD_ENABLED;party._world.add_child(label)
 for team in 2:
  var x:= -BAY_X if team==0 else BAY_X;var color: Color=TEAM_COLORS[team]
  for index in 36:
   var angle:=index*TAU/36;var next:=(index+1)*TAU/36
   _paint(Vector3(x+sin(angle)*4.3,0,BAG_Z+cos(angle)*4.3),Vector3(x+sin(next)*4.3,0,BAG_Z+cos(next)*4.3),color,.12)
  for side in [-1,1]:
   var arrow:=PrismMesh.new();arrow.size=Vector3(.65,.03,.9)
   var guide: Node3D=party._mesh(arrow,ground(Vector3(x+side*2.9,0,BAG_Z-2))+Vector3.UP*.05,color,party._world);guide.basis=field.basis
  var id:=bag_id(team);ball_ids.append(id)
  if party._authority():
   var body: RigidBody3D=toys().spawn_prop(id,"launch_bag",anchor(team),{"radius":BALL_RADIUS,"size":Vector3(1.0,1.75,.85),"mass":2.8,"bounce":.18,"color":color,"grabbable":false,"data":{"team":team}})
   body.linear_damp=.06;body.angular_damp=.45;body.basis=field.basis
   for rider in party._riders().values(): body.add_collision_exception_with(rider)
 if party._authority() and is_instance_valid(toys().body(bag_id(0))) and is_instance_valid(toys().body(bag_id(1))):
  toys().body(bag_id(0)).add_collision_exception_with(toys().body(bag_id(1)))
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
 if which!="use" or float(row.swing_ready)>float(party.state.elapsed) or party.state.longball.phase not in ["rally","launch"]: return true
 var target: Dictionary=_team_row(team_of(id))
 if target.get("phase","") not in ["rally","launch"]: return true
 var aim: Vector3=actor.get_meta("party_shot_aim",actor.get_meta("bot_aim",-field.basis.z))
 if not aim.is_finite() or aim.length_squared()<.1: return true
 var at: float=float(actor.get_meta("party_batting_at",party.state.elapsed))
 if not is_finite(at): return true
 var body: RigidBody3D=toys().body(bag_id(team_of(id)))
 if is_instance_valid(body) and actor.global_position.distance_to(body.global_position)<3.3:
  var delta:=body.global_position-actor.global_position;actor.rotation.y=atan2(-delta.x,-delta.z)
 row.swing_aim=_array(aim);row.swing_at=clampf(at,float(party.state.elapsed)-.28,float(party.state.elapsed)+.04);row.swing_ready=float(party.state.elapsed)+SWING.LENGTH;row.swing_seq+=1
 row.swing_phase=str(party.state.longball.phase)
 if row.swing_phase=="launch" and float(row.swing_at)<float(party.state.longball.phase_at):row.swing_phase="rally"
 party.state.arcade.swings+=1;prepare_rider(actor)
 return true
static func _segment_distance(point: Vector3,a: Vector3,b: Vector3) -> float:
 var delta:=b-a
 return point.distance_to(a+delta*clampf((point-a).dot(delta)/maxf(.00001,delta.length_squared()),0,1))
func pulse(at: float) -> float: return .5+.5*sin((at-float(party.state.longball.phase_at))*TAU/1.4-PI*.25)
func rally_pulse(at: float) -> float:
 var fraction:=fposmod(at-float(party.state.longball.phase_at),BEAT_SECONDS)/BEAT_SECONDS
 return clampf(1.0-absf(fraction-.5)*2.0,0.0,1.0)
static func launch_speed(drive: float,quality: float) -> float:
 # The safety ceiling is unreachable within an honest14second rally. Every
 # earned late hit still increases distance;100 is no longer a finish line.
 return minf(39.0,13.0+sqrt(maxf(0.0,drive))*1.60)*lerpf(.72,1.0,clampf(quality,0,1))
static func launch_angle(aim: Vector3) -> float:
 # A low camera aim gives a quick line drive; lifting the aim gives hang time
 # and more range near 45 degrees. Neither choice changes earned rally Drive.
 var pitch:=atan2(aim.y,maxf(.001,Vector2(aim.x,aim.z).length()))
 return deg_to_rad(clampf(35.0+rad_to_deg(pitch)*.60,20.0,52.0))
func local_aim(actor: Node3D) -> Vector3:
 var fallback: Vector3=-field.basis.z
 if not is_instance_valid(actor):return fallback
 if actor.has_meta("bot_aim"):return actor.get_meta("bot_aim")
 if is_instance_valid(actor.get("cam")):return -actor.cam.global_basis.z
 # Shared-camera seats still update their owned virtual look transform.
 # Keeping that pitch lets every seat choose loft without moving the overview.
 if actor.get("cam_xf") is Transform3D and actor.cam_xf.is_finite():return -actor.cam_xf.basis.z
 return fallback
func next_hitter(team: int) -> String:
 var target:=_team_row(team);var best:="";var fewest:=2147483647
 var contributions: Dictionary=target.get("contributors",{})
 for id: String in party.state.roster:
  if team_of(id)!=team or party.state.roster[id].get("eliminated",false) or id==str(target.get("last_hitter","")):continue
  var count_hits:=int(contributions.get(id,0))
  if count_hits<fewest:fewest=count_hits;best=id
 return best
# Owner-driven capsules and physical wrists share one input authority. Only
# the host tests these bounded samples against its own short bag history.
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
 if int(game.heat)!=heat or str(game.phase)!=phase_name or phase_name not in ["rally","launch"]:return false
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
 if int(row.get("hit_swing",-1))==seq or phase<.10 or target.get("phase","") not in ["rally","launch"] or now-float(target.last_contact)<.55:return true
 if root_at.distance_to(history.bag)>3.4:return true
 var distance:=_shaft_distance(history.bag,shaft,old)
 if distance>.62:return true
 var body: RigidBody3D=toys().body(bag_id(team_of(id)))
 if not is_instance_valid(body):return false
 row.hit_swing=seq;row.bat_hits+=1;target.last_contact=now
 last_owned_contact={"id":id,"seq":seq,"at":at,"phase":phase,"base":base,"tip":tip,"root":root_at,"bag":history.bag,"history_bracket":history.bracket,"history_bags":history.bags,"bag_now":body.global_position,"distance":distance,"received_at":now}
 _contact(id,body,clampf(1-absf(phase-SWING.CONTACT_TIME)/.24,.45,1),now)
 return true
static func _shaft_distance(bag: Vector3,shaft: Array,old: Array) -> float:
 var distance:=INF
 for height: float in [-.45,0.0,.45]:
  var point:=bag+Vector3.UP*height
  distance=minf(distance,_segment_distance(point,shaft[0],shaft[1]))
  for t in [0.0,.33,.66,1.0]:distance=minf(distance,_segment_distance(point,old[0].lerp(old[1],t),shaft[0].lerp(shaft[1],t)))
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
 if int(row.get("hit_swing",-1))==int(row.swing_seq) or target.get("phase","") not in ["rally","launch"] or phase<.10 or phase>.50: return
 if str(row.get("swing_phase",party.state.longball.phase))!=str(party.state.longball.phase):return
 if elapsed-float(target.last_contact)<.55: return
 var body: RigidBody3D=toys().body(bag_id(team))
 if not is_instance_valid(body) or rider.global_position.distance_to(body.global_position)>3.4: return
 var distance:=_shaft_distance(body.global_position,shaft,old)
 if distance>.62: return
 row.hit_swing=int(row.swing_seq);row.bat_hits+=1;target.last_contact=elapsed
 var timing:=clampf(1-absf(phase-SWING.CONTACT_TIME)/.24,.45,1)
 _contact(id,body,timing,elapsed)
func _contact(id: String,body: RigidBody3D,timing: float,elapsed: float):
 if not allowed(id) or not is_instance_valid(body):return
 var row: Dictionary=party.state.roster[id];var team:=team_of(id);var target:=_team_row(team);var game: Dictionary=party.state.longball
 game.hit_seq+=1;game.event_at=_array(body.global_position);game.event_strength=timing
 if game.phase=="launch":
  _launch(id,body,timing,elapsed);return
 if game.phase!="rally": return
 # Chase and make real bat contact. An invisible metronome no longer grades
 # the rally; a steady sequence and alternating teammates build the launch.
 var streak:=int(target.combo)+1 if elapsed-float(target.last_hit_at)<2.6 else 1
 var linked: bool=streak>1 and str(target.last_hitter)!="" and str(target.last_hitter)!=id
 var grade:=1.0
 var gain:=4.0+sqrt(float(streak))*.55+(1.35 if linked else 0.0)
 target.power=float(target.power)+gain;target.combo=streak;target.last_hitter=id;target.clean_hits+=1
 row.rally_hits=int(row.get("rally_hits",0))+1
 var contributions: Dictionary=target.get("contributors",{});contributions[id]=int(contributions.get(id,0))+1;target.contributors=contributions
 if linked:target.team_links+=1;row.team_links=int(row.get("team_links",0))+1
 target.last_hit_at=elapsed;target.last_grade=grade;target.last_gain=gain
 var feedback: String="Team link!" if linked else "Rally %d!"%streak
 target.feedback=feedback;row.feedback=feedback
 game.event_strength=clampf(.20+grade*.80,.20,1)
 var actor: Node3D=party._riders().get(id)
 var away: Vector3=(body.global_position-actor.global_position).normalized() if is_instance_valid(actor) else -field.basis.z
 toys().impulse_prop(bag_id(team),(away*lerpf(2.1,3.8,grade)+Vector3.UP*lerpf(.6,1.2,grade))*body.mass)
 body.angular_velocity=Vector3(away.z*1.7,0,-away.x*1.7)
func _launch(id: String,body: RigidBody3D,timing: float,elapsed: float):
 var team:=team_of(id);var target:=_team_row(team);var row: Dictionary=party.state.roster[id];var game: Dictionary=party.state.longball
 var strike_at:=float(row.get("swing_at",-99))+SWING.CONTACT_TIME
 if absf(strike_at-elapsed)>.32:strike_at=elapsed
 var quality:=clampf(.50+pulse(minf(strike_at,float(game.next_at)-.001))*.50,.5,1)
 var raw:=_vec(row.get("swing_aim",_array(-field.basis.z)));var local: Vector3=field.basis.inverse()*raw.normalized()
 var yaw:=clampf(atan2(local.x,-local.z),-.25,.25)
 var speed:=launch_speed(float(target.power),quality)
 var angle:=launch_angle(local)
 var direction:=field.basis*Vector3(sin(yaw),0,-cos(yaw))
 var velocity:=direction*cos(angle)*speed+Vector3.UP*sin(angle)*speed
 body.linear_velocity=velocity;body.angular_velocity=field.basis*Vector3(3.5,1.0,2.5);body.sleeping=false
 target.phase="flight";target.launch_at=elapsed;target.distance=0.0;target.quality=quality;target.launch_by=id;target.last_hit_at=elapsed;target.last_grade=quality
 target.launch_angle=rad_to_deg(angle);row.launches=int(row.get("launches",0))+1
 row.feedback="Perfect launch!" if quality>.90 else "Launched!"
 game.launch_seq+=1;game.event_at=_array(body.global_position);game.event_strength=quality
func _land(team: int,missed:=false):
 var target:=_team_row(team);var game: Dictionary=party.state.longball
 if target.get("landed",false): return
 var distance:=0.0 if missed else roundf(maxf(0,float(target.distance))*3.28084)/3.28084
 target.landed=true;target.phase="landed";target.distance=distance;target.best=maxf(float(target.best),distance);target.history.append(distance)
 game.totals[team]=float(game.totals[team])+distance;game.land_seq+=1;game.event_strength=clampf(distance/75,0,1)
 var body: RigidBody3D=toys().body(bag_id(team))
 if is_instance_valid(body): game.event_at=_array(body.global_position)
 var id:=str(target.get("launch_by",""))
 if party.state.roster.has(id):
  var row: Dictionary=party.state.roster[id];row.best=maxf(float(row.best),distance);row.points=roundi(float(row.points)+distance);row.feedback="%d ft launch" % roundi(distance*3.28084)
func _tether_tick(team: int,dt: float,elapsed: float):
 var body: RigidBody3D=toys().body(bag_id(team));var target:=_team_row(team)
 if not is_instance_valid(body): return
 var wanted:=rally_center(team,elapsed)
 if not body.global_position.is_finite() or body.global_position.distance_to(wanted)>4:
  toys().reset_prop(bag_id(team),wanted);body.basis=field.basis
 body.apply_central_force(((wanted-body.global_position)*31-body.linear_velocity*9+Vector3.UP*9.8)*body.mass)
 body.angular_velocity=body.angular_velocity.lerp(Vector3.ZERO,1-exp(-7*dt))
 body.rotation=body.rotation.lerp(field.basis.get_euler(),1-exp(-5*dt))
func _flight_tick(team: int,elapsed: float):
 var target:=_team_row(team);var body: RigidBody3D=toys().body(bag_id(team))
 if not is_instance_valid(body): _land(team,true);return
 if not body.global_position.is_finite(): _land(team,true);toys().reset_prop(bag_id(team),anchor(team));return
 var local: Vector3=field.affine_inverse()*body.global_position
 var forward:=BAG_Z-local.z
 target.distance=maxf(float(target.distance),maxf(0,forward))
 var floor: Vector3=ground(local)
 var age:=elapsed-float(target.launch_at)
 var landed: bool=age>.35 and not body.get_colliding_bodies().is_empty() and body.global_position.y<=floor.y+1.5 and body.linear_velocity.y<4.5
 if landed or age>=FLIGHT_SECONDS: _land(team)
func _new_heat(elapsed: float):
 var game: Dictionary=party.state.longball
 game.heat+=1;game.phase="rally";game.phase_at=elapsed;game.next_at=elapsed+RALLY_SECONDS
 for team in 2:
  var target:=_team_row(team)
  target.phase="rally";target.power=0.0;target.combo=0;target.last_hit_at=-99.0;target.last_hitter="";target.launch_at=-99.0;target.distance=0.0;target.quality=0.0;target.landed=false;target.last_contact=-99.0;target.launch_by=""
  target.beat_index=-1;target.beat_credit=0.0;target.beat_hitters={};target.beat_base_combo=0;target.beat_prior_hitter="";target.beat_linked=false;target.last_good_beat=-99;target.last_grade=0.0;target.last_gain=0.0;target.feedback="Follow the bag";target.clean_hits=0;target.team_links=0
  target.contributors={}
  toys().reset_prop(bag_id(team),anchor(team));var body: RigidBody3D=toys().body(bag_id(team))
  if is_instance_valid(body): body.basis=field.basis
 for id in party.state.roster:
  var row: Dictionary=party.state.roster[id];row.swing_at=-99.0;row.swing_ready=elapsed+.15;row.feedback="Follow the bag"
  party._effect(id,"rescue",spawn(id,0),Vector2.ZERO)
 shafts.clear()
func _flow(elapsed: float):
 var game: Dictionary=party.state.longball
 if game.phase=="rally" and elapsed>=float(game.next_at):
  game.phase="launch";game.phase_at=elapsed;game.next_at=elapsed+LAUNCH_SECONDS
  for target in game.teams.values(): target.phase="launch"
 elif game.phase=="launch":
  var all_released: bool=game.teams.values().all(func(target):return target.phase in ["flight","landed"])
  if elapsed>=float(game.next_at) or all_released:
   for team in 2:
    if _team_row(team).phase=="launch": _land(team,true)
   game.phase="flight";game.phase_at=elapsed;game.next_at=elapsed+FLIGHT_SECONDS
 elif game.phase=="flight" and game.teams.values().all(func(target):return target.landed):
  game.phase="result";game.phase_at=elapsed;game.next_at=elapsed+RESULT_SECONDS;game.result_seq+=1
 elif game.phase=="result" and elapsed>=float(game.next_at):
  if int(game.heat)>=HEATS: game.phase="complete";game.phase_at=elapsed;game.next_at=elapsed
  else: _new_heat(elapsed)
func tick(dt: float,riders: Dictionary):
 _ensure();sync_visuals()
 if not party._authority():_send_owned_shaft()
 if not party._authority() or party.state.get("phase","")!="playing" or party.state.get("circuit_paused",false) or party.get_tree().paused: return
 var elapsed:=float(party.state.elapsed)
 _history_tick(elapsed,riders)
 _flow(elapsed)
 for team in 2:
  var target:=_team_row(team)
  if target.phase=="rally" and elapsed-float(target.last_hit_at)>2.6:target.combo=0
  if target.phase in ["rally","launch"]: _tether_tick(team,dt,elapsed)
  elif target.phase=="flight": _flight_tick(team,elapsed)
 for id in party.state.roster:
  var rider: Node3D=riders.get(id)
  if not is_instance_valid(rider): continue
  var at:=anchor(team_of(id));var offset:=rider.global_position-at
  if not rider.global_position.is_finite() or Vector2(offset.x,offset.z).length()>BAY_RADIUS or offset.y< -4 or offset.y>5:
   party._effect(id,"rescue",spawn(id,0),Vector2.ZERO);party.state.roster[id].swing_ready=elapsed+.75;shafts.erase(id)
  _bat_contacts(id,rider,elapsed)
 _flow(elapsed)
func sync_visuals():
 var elapsed:=visual_time()
 for rider in party._riders().values():
  var pose: Node=rider.get_node_or_null("PartyBatSwing")
  if pose: pose.sync(elapsed)
 for team in 2:
  var body: RigidBody3D=toys().body(bag_id(team));var target:=_team_row(team)
  if not is_instance_valid(body): continue
  var model:=body.get_node_or_null("LaunchBagModel")
  if model==null:
   for child in body.get_children():
    if child is Node3D and not child is CollisionShape3D: child.visible=false
   model=BAG.new();model.name="LaunchBagModel";body.add_child(model);model.setup(TEAM_COLORS[team])
  model.animate(str(target.get("phase","rally")),float(target.get("power",0)),elapsed-float(target.get("last_hit_at",-99)),elapsed,float(target.get("last_grade",0)))
func team_score(team: int) -> float:
 var game: Dictionary=party.state.get("longball",{});var score: float=game.get("totals",[0.0,0.0])[clampi(team,0,1)]
 var target: Dictionary=game.get("teams",{}).get(str(clampi(team,0,1)),{})
 # A timeout/forfeit still keeps the distance already physically reached.
 if target.get("phase","")=="flight": score+=roundf(maxf(0,float(target.get("distance",0)))*3.28084)/3.28084
 return score
func finished() -> bool: return party.state.get("longball",{}).get("phase","")=="complete"
func bot_goal(id: String,rider: Node3D) -> Vector3:
 _ensure()
 var row: Dictionary=party.state.roster[id];var team:=team_of(id);var target:=_team_row(team);var elapsed:=float(party.state.elapsed)
 var body: RigidBody3D=toys().body(bag_id(team));var goal:=spawn(id,0)
 if not is_instance_valid(body) or target.get("phase","") not in ["rally","launch"]: return goal
 var follow: Vector3=body.global_position+body.linear_velocity*.12+field.basis*_seat_offset(int(row.get("batting_seat",0)))
 goal=party._ground(Vector2(follow.x,follow.z))-Vector3.UP*1.17
 var delta:=body.global_position-rider.global_position
 if delta.length()<3.2:
  rider.rotation.y=atan2(-delta.x,-delta.z);rider.set_meta("bot_aim",(-field.basis.z+Vector3.UP*.1).normalized())
  var difficulty: String=str(row.get("bot_card",{}).get("difficulty","normal"))
  if party.state.longball.phase=="rally":
   # A teammate who has had fewer contacts gets a brief opening, while every
   # player keeps unlimited swings and CPUs can keep an unattended bag alive.
   var next_id:=next_hitter(team)
   if next_id!="" and next_id!=id and elapsed-float(target.last_contact)<1.15:return goal
   var interval: float=1.18 if difficulty=="easy" else .72 if difficulty=="hard" else .90
   var next: float=float(row.get("cpu_next_swing",.35+int(row.batting_seat)*.22))
   if elapsed>=next and elapsed-float(target.last_contact)>.40 and delta.length()<2.4:
    var before:=int(row.swing_seq);action(id,"use")
    if int(row.swing_seq)>before:row.cpu_next_swing=elapsed+interval
   return goal
  var threshold: float=.52 if difficulty=="easy" else .90 if difficulty=="hard" else .73
  var launch_ready: bool=pulse(elapsed+SWING.CONTACT_TIME)>=threshold
  # CPU teammates help charge, then leave the launch moment to their humans.
  # A late safety swing keeps a missed prompt from stranding the whole team.
  if party.state.longball.phase=="launch":
   var humans: bool=party.state.roster.values().any(func(member):return int(member.get("team",0))==team and not bool(member.get("bot",false)))
   if humans and elapsed<float(party.state.longball.phase_at)+3.0: return goal
  var interval: float=1.05 if difficulty=="easy" else .74 if difficulty=="hard" else .88
  var slot:=int(row.batting_seat)
  var next: float=float(row.get("cpu_next_swing",.4+slot*.25))
  if elapsed>=next and (party.state.longball.phase=="rally" or launch_ready):
   var before:=int(row.swing_seq);action(id,"use")
   if int(row.swing_seq)>before: row.cpu_next_swing=elapsed+interval+slot*.04
 return goal
func guidance_target(_id: String) -> Dictionary: return {} # Never cover the bag with a P1 dot.
func phase_info(id: String) -> Dictionary:
 var game: Dictionary=party.state.get("longball",{});var target:=_team_row(team_of(id));var phase: String=str(game.get("phase","rally"))
 var actor: Node3D=party._riders().get(id);var aim:=local_aim(actor)
 if is_instance_valid(actor):aim=actor.get_meta("party_shot_aim",aim)
 var angle:=rad_to_deg(launch_angle(field.basis.inverse()*aim)) if aim.is_finite() else 35.0
 return {"heat":int(game.get("heat",1)),"heats":HEATS,"phase":phase,"target_phase":str(target.get("phase",phase)),"seconds":maxf(0,float(game.get("next_at",0))-visual_time()),"power":float(target.get("power",0)),"combo":int(target.get("combo",0)),"timing":pulse(visual_time()+SWING.CONTACT_TIME) if phase=="launch" else 0.0,"distance":float(target.get("distance",0)),"team":team_of(id),"feedback":str(target.get("feedback","Follow the bag")),"grade":float(target.get("last_grade",0)),"gain":float(target.get("last_gain",0)),"angle":angle,"launch_style":"FLAT" if angle<29 else "LOFT" if angle>40 else "DRIVE","next_hitter":next_hitter(team_of(id))}
func status(id: String) -> String:
 var info:=phase_info(id)
 var next_id:=str(info.get("next_hitter",""));var rally_hint:="Follow the bag · Trade hits"
 if next_id!="":rally_hint="Trade hits · "+str(party.state.roster[next_id].get("name","Teammate")).left(18)
 if info.target_phase=="flight": return "Watch it fly · %d ft" % roundi(info.distance*3.28084)
 if info.target_phase=="landed" and info.phase in ["launch","flight"]: return "%d ft · Other team finishing" % roundi(info.distance*3.28084)
 match str(info.phase):
  "rally": return "Heat %d/%d · Drive %d · %s" % [info.heat,HEATS,roundi(info.power),info.feedback if visual_time()-float(_team_row(team_of(id)).get("last_hit_at",-99))<.85 else rally_hint]
  "launch": return "LAUNCH · %ds · %s %d° · Swing on green" % [ceili(info.seconds),info.launch_style,roundi(info.angle)]
  "result": return "Final launch · %d ft" % roundi(info.distance*3.28084) if int(info.heat)==HEATS else "Heat %d · %d ft · Next launch soon" % [info.heat,roundi(info.distance*3.28084)]
 return "Three launches complete"
func camera_target(id: String) -> Vector3:
 var body: RigidBody3D=toys().body(bag_id(team_of(id)))
 return body.global_position if is_instance_valid(body) else anchor(team_of(id))
func camera_points() -> Array:
 var points: Array=[]
 for team in 2:
  var body: RigidBody3D=toys().body(bag_id(team))
  points.append(body.global_position if is_instance_valid(body) else anchor(team))
 return points
