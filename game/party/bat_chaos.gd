extends RefCounted
# Launch Off: two shared team bags, three short build/launch/watch heats.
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
func _team_row(team: int) -> Dictionary: return party.state.get("longball",{}).get("teams",{}).get(str(clampi(team,0,1)),{})
func _rider_rows():
 var seats: Array=[0,0]
 for id in party.state.roster:
  var row: Dictionary=party.state.roster[id];var team:=team_of(id)
  if not row.has("batting_seat"):
   row.batting_seat=seats[team];row.swing_at=-99.0;row.swing_ready=0.0;row.swing_seq=0;row.hit_swing=-1;row.feedback="Swing on green";row.best=0.0;row.bat_hits=0
  seats[team]=maxi(int(seats[team]),int(row.batting_seat)+1)
func _ensure():
 if seen_round==int(party.state.round):
  _rider_rows();return
 seen_round=int(party.state.round);_visual_elapsed=-1;_received=Time.get_ticks_msec();shafts.clear()
 field=party.main.lmx.get("fluor_field",Transform3D.IDENTITY) if party.main.get("lmx") is Dictionary else Transform3D.IDENTITY
 if not party._authority(): return
 if not party.state.has("arcade"): party.state.arcade={"balls":2,"swings":0}
 if not party.state.has("longball"):
  party.state.longball={"count":party.state.roster.size(),"heat":1,"phase":"rally","phase_at":0.0,"next_at":RALLY_SECONDS,"totals":[0.0,0.0],"teams":{},"hit_seq":0,"launch_seq":0,"land_seq":0,"result_seq":0,"event_at":[0,0,0],"event_strength":0.0}
  for team in 2:
   party.state.longball.teams[str(team)]={"team":team,"phase":"rally","power":0.0,"combo":0,"last_hit_at":-99.0,"last_hitter":"","launch_at":-99.0,"distance":0.0,"best":0.0,"quality":0.0,"history":[],"landed":false,"last_contact":-99.0,"launch_by":"","beat_index":-1,"beat_credit":0.0,"beat_hitters":{},"beat_base_combo":0,"beat_prior_hitter":"","beat_linked":false,"last_good_beat":-99,"last_grade":0.0,"last_gain":0.0,"feedback":"Swing on green","clean_hits":0,"team_links":0}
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
 # earned late beat still increases distance;100 is no longer a finish line.
 return minf(39.0,13.0+sqrt(maxf(0.0,drive))*1.60)*lerpf(.72,1.0,clampf(quality,0,1))
func _bat_contacts(id: String,rider: Node3D,elapsed: float):
 var pose: Node=rider.get_node_or_null("PartyBatSwing")
 if pose==null: return
 pose.sync(elapsed);var shaft: Array=pose.shaft()
 if shaft.size()!=2: return
 var old: Array=shafts.get(id,shaft);shafts[id]=shaft
 if shaft[0].distance_to(old[0])>4: old=shaft
 var row: Dictionary=party.state.roster[id];var team:=team_of(id);var target:=_team_row(team)
 var phase:=elapsed-float(row.swing_at)
 if int(row.get("hit_swing",-1))==int(row.swing_seq) or target.get("phase","") not in ["rally","launch"] or phase<.10 or phase>.50: return
 if str(row.get("swing_phase",party.state.longball.phase))!=str(party.state.longball.phase):return
 if elapsed-float(target.last_contact)<.25: return
 var body: RigidBody3D=toys().body(bag_id(team))
 if not is_instance_valid(body) or rider.global_position.distance_to(body.global_position)>3.4: return
 var distance:=INF
 for height: float in [-.45,0.0,.45]:
  var point:=body.global_position+Vector3.UP*height
  distance=minf(distance,_segment_distance(point,shaft[0],shaft[1]))
  for t in [0.0,.33,.66,1.0]: distance=minf(distance,_segment_distance(point,old[0].lerp(old[1],t),shaft[0].lerp(shaft[1],t)))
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
 # Grade the authored wrist-contact time, not whichever physics tick first
 # intersects the swept shaft. Displayed green timing predicts this instant.
 var strike_at:=float(row.get("swing_at",-99))+SWING.CONTACT_TIME
 if absf(strike_at-elapsed)>.32:strike_at=elapsed
 strike_at=minf(strike_at,float(game.next_at)-.001)
 # Outfit proportions can change the first intersection tick. They must not
 # change scoring: timing is the player's authored strike instant for all rigs.
 var grade:=rally_pulse(strike_at)
 var beat:=maxi(0,floori((strike_at-float(game.phase_at))/BEAT_SECONDS))
 var eligible:=beat>=int(target.get("beat_index",-1))
 if beat>int(target.get("beat_index",-1)):
  target.beat_index=beat;target.beat_credit=0.0;target.beat_hitters={};target.beat_linked=false
  target.beat_base_combo=int(target.combo) if int(target.get("last_good_beat",-99))==beat-1 else 0
  target.beat_prior_hitter=str(target.last_hitter)
 var clean:=grade>=CLEAN_BEAT
 var streak:=int(target.beat_base_combo)+1 if clean else 0
 var linked: bool=clean and int(target.beat_base_combo)>0 and str(target.beat_prior_hitter)!="" and str(target.beat_prior_hitter)!=id
 var credit: float=(1.0+5.0*grade*grade)*(1.0+.055*streak)*(1.12 if linked else 1.0)
 var gain:=0.0
 # Each team has the same beat opportunities with one, two or three batters.
 # A teammate can improve a weak contact, but repeated same-beat hits cannot
 # manufacture more scoring slots or grow a streak by mashing.
 if eligible and not target.beat_hitters.has(id):
  target.beat_hitters[id]=true
  gain=maxf(0,credit-float(target.beat_credit))
  if gain>0:
   target.beat_credit=credit;target.power=float(target.power)+gain;target.last_hitter=id
   if clean:
    if int(target.get("last_good_beat",-99))!=beat:target.clean_hits+=1
    target.last_good_beat=beat;target.combo=streak
    if linked and not target.get("beat_linked",false):target.team_links+=1;target.beat_linked=true
 target.last_hit_at=elapsed;target.last_grade=grade;target.last_gain=gain
 var feedback: String="Next beat" if gain<=.001 else "Perfect!" if grade>=PERFECT_BEAT else "Clean hit" if clean else "Off beat · Find green"
 if linked and gain>.001:feedback="Team link!" if grade<PERFECT_BEAT else "Perfect team link!"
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
 var angle:=deg_to_rad(35.0+quality*8.0)
 var direction:=field.basis*Vector3(sin(yaw),0,-cos(yaw))
 var velocity:=direction*cos(angle)*speed+Vector3.UP*sin(angle)*speed
 body.linear_velocity=velocity;body.angular_velocity=field.basis*Vector3(3.5,1.0,2.5);body.sleeping=false
 target.phase="flight";target.launch_at=elapsed;target.distance=0.0;target.quality=quality;target.launch_by=id;target.last_hit_at=elapsed;target.last_grade=quality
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
 var wanted:=anchor(team)
 # Later heats add a small, readable sway without creating more targets.
 if int(party.state.longball.heat)>1: wanted+=field.basis.x*sin(elapsed*2.1)*(.16 if int(party.state.longball.heat)==2 else .28)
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
  target.beat_index=-1;target.beat_credit=0.0;target.beat_hitters={};target.beat_base_combo=0;target.beat_prior_hitter="";target.beat_linked=false;target.last_good_beat=-99;target.last_grade=0.0;target.last_gain=0.0;target.feedback="Swing on green";target.clean_hits=0;target.team_links=0
  toys().reset_prop(bag_id(team),anchor(team));var body: RigidBody3D=toys().body(bag_id(team))
  if is_instance_valid(body): body.basis=field.basis
 for id in party.state.roster:
  var row: Dictionary=party.state.roster[id];row.swing_at=-99.0;row.swing_ready=elapsed+.15;row.feedback="Swing on green"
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
 if not party._authority() or party.state.get("phase","")!="playing" or party.state.get("circuit_paused",false) or party.get_tree().paused: return
 var elapsed:=float(party.state.elapsed)
 _flow(elapsed)
 for team in 2:
  var target:=_team_row(team)
  if target.phase=="rally" and floori((elapsed-float(party.state.longball.phase_at))/BEAT_SECONDS)>int(target.get("last_good_beat",-99))+1:target.combo=0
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
 var delta:=body.global_position-rider.global_position
 if delta.length()<3.2:
  rider.rotation.y=atan2(-delta.x,-delta.z);rider.set_meta("bot_aim",(-field.basis.z+Vector3.UP*.1).normalized())
  var difficulty: String=str(row.get("bot_card",{}).get("difficulty","normal"))
  if party.state.longball.phase=="rally":
   var members: Array=[]
   for candidate in party.state.roster:
    if team_of(candidate)==team and party._riders().has(candidate):members.append(candidate)
   members.sort_custom(func(a,b):return int(party.state.roster[a].batting_seat)<int(party.state.roster[b].batting_seat))
   var beat:=maxi(0,floori((elapsed+SWING.CONTACT_TIME-float(party.state.longball.phase_at))/BEAT_SECONDS))
   if members.is_empty() or str(members[posmod(beat,members.size())])!=id:return goal
   if int(row.get("cpu_last_beat",-1))==beat:return goal
   if int(target.get("beat_index",-1))==beat and float(target.get("last_grade",0))>=CLEAN_BEAT:return goal
   var center: float=float(party.state.longball.phase_at)+(beat+.5)*BEAT_SECONDS
   var error: float=.16 if difficulty=="easy" else .025 if difficulty=="hard" else .08
   var press_at:=center-SWING.CONTACT_TIME+sin((beat*13+team*3+int(row.batting_seat))*1.37)*error
   if elapsed>=press_at and elapsed<center+.12:
    var before:=int(row.swing_seq);action(id,"use")
    if int(row.swing_seq)>before:row.cpu_last_beat=beat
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
 return {"heat":int(game.get("heat",1)),"heats":HEATS,"phase":phase,"target_phase":str(target.get("phase",phase)),"seconds":maxf(0,float(game.get("next_at",0))-visual_time()),"power":float(target.get("power",0)),"combo":int(target.get("combo",0)),"timing":pulse(visual_time()+SWING.CONTACT_TIME) if phase=="launch" else rally_pulse(visual_time()+SWING.CONTACT_TIME) if phase=="rally" else 0.0,"distance":float(target.get("distance",0)),"team":team_of(id),"feedback":str(target.get("feedback","Swing on green")),"grade":float(target.get("last_grade",0)),"gain":float(target.get("last_gain",0))}
func status(id: String) -> String:
 var info:=phase_info(id)
 if info.target_phase=="flight": return "Watch it fly · %d ft" % roundi(info.distance*3.28084)
 if info.target_phase=="landed" and info.phase in ["launch","flight"]: return "%d ft · Other team finishing" % roundi(info.distance*3.28084)
 match str(info.phase):
  "rally": return "Heat %d/%d · Drive %d · %s" % [info.heat,HEATS,roundi(info.power),info.feedback if visual_time()-float(_team_row(team_of(id)).get("last_hit_at",-99))<.85 else "Swing on green"]
  "launch": return "LAUNCH! · %ds · Swing on the bright beat" % ceili(info.seconds)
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
