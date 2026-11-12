extends RefCounted
signal owned_shaft_sample(packet: Dictionary)
# Fluor Field Fort Fight module facade. Three roles share one bat and two forts:
#  slugger  - hits the team's tethered tee ball; impacts explode (fort_mortar.gd)
#  charger  - every swing's bat shaft also bonks enemy riders and smashes enemy
#             blocks (fort_melee.gd)
#  gunner   - mans the team's rapid-fire pitching machine (fort_turret.gd)
# Layout/scoring/rebuild live in fort_rules.gd, CPU roles in fort_bots.gd and all
# presentation in fort_arena.gd / fort_fight_visuals.gd / comic_fx.gd.
# Only the host decides outcomes; guests stream owned wrist shafts (validated
# against a 0.4 s history) and turret refreshes through existing up-RPCs.
const SWING:=preload("res://party/baseball_swing.gd")
const VISUALS:=preload("res://party/fort_fight_visuals.gd")
const RULES:=preload("res://party/fort_rules.gd")
const ARENA:=preload("res://party/fort_arena.gd")
const BALL_PREFIX:="fort_ball_"
const BALL_RADIUS:=.42
const BAY_X:=RULES.BAY_X
const BAG_Z:=RULES.BAG_Z
const FORT_X:=RULES.FORT_X
const BLOCK_SIZE:=RULES.BLOCK_SIZE
const SHOT_SPEED:=26.0
const FLIGHT_SECONDS:=4.5
const RETURN_SECONDS:=1.55     # was 1.0; the exploding mortar out-scored chargers and gunners in CPU 3v3s (swing cadence unchanged)
const TAG_IMMUNITY:=RULES.KNOCK_IMMUNITY
const DIVE_COOLDOWN:=1.6
const DIRECT_BLOCK_IMPULSE:=4.2  # mortar square hit on a block (splash adds more); was 5.0 before the splash existed
const HAND_REACH:=1.75          # max wrist distance from the rider root during a swing
const UNCREDITED_FALL:=1.5     # a block knocked over without credit still counts as down
const BLOCK_MASS:=2.0          # was 1.5: forts fell every 15-20 s in CPU matches
const TEAM_COLORS:=[Color("70baf0"),Color("e8c547")]
var party: Node
var field:=Transform3D.IDENTITY
var seen_round:=-1
var ball_ids: Array[String]=[]
var shafts: Dictionary={}
var rules: RefCounted
var melee: RefCounted
var mortar: RefCounted
var turret: RefCounted
var bots: RefCounted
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
var _live_swings: Dictionary={}
var _visuals: Node3D
var _anchors: Array=[null,null]
var _anchor_round:=-1
var arena: Node3D
func _init(owner: Node):
 party=owner
 rules=RULES.new(self);melee=preload("res://party/fort_melee.gd").new(self);mortar=preload("res://party/fort_mortar.gd").new(self)
 turret=preload("res://party/fort_turret.gd").new(self);bots=preload("res://party/fort_bots.gd").new(self)
func toys() -> Node: return party.toybox()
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
## Tee positions never move within a round: one terrain query each, cached per round.
func anchor(team: int) -> Vector3:
 var key:=clampi(team,0,1)
 if _anchor_round!=int(party.state.get("round",-1)) or _anchors[key]==null:
  if _anchor_round!=int(party.state.get("round",-1)):_anchors=[null,null];_anchor_round=int(party.state.get("round",-1))
  _anchors[key]=ground(Vector3(-BAY_X if key==0 else BAY_X,0,BAG_Z))+Vector3.UP*1.12
 return _anchors[key]
func _team_row(team: int) -> Dictionary: return party.state.get("longball",{}).get("teams",{}).get(str(clampi(team,0,1)),{})
var _rows_stamp: Array=[]
func _rider_rows():
 # _ensure() runs from prepare_rider for every rider every tick: fill the rows once per physics
 # frame (and again whenever the roster or round changes), not six times.
 var stamp: Array=[Engine.get_physics_frames(),party.state.roster.size(),int(party.state.get("round",-1))]
 if stamp==_rows_stamp:return
 _rows_stamp=stamp
 var seats: Array=[0,0]
 for id in party.state.roster:
  var row: Dictionary=party.state.roster[id];var team:=team_of(id)
  if not row.has("batting_seat"):
   row.batting_seat=seats[team];row.swing_at=-99.0;row.swing_ready=0.0;row.swing_seq=0;row.hit_swing=-1;row.feedback="Aim at the rival fort";row.best=0;row.bat_hits=0
  for key in ["launches","fort_hits","rider_tags","bonks","splashes","turret_kos","pressure"]:row.get_or_add(key,0)
  row.get_or_add("tag_immune_until",0.0);row.get_or_add("down_until",-99.0);row.get_or_add("dive_ready",0.0);row.get_or_add("role","")
  seats[team]=maxi(int(seats[team]),int(row.batting_seat)+1)
func _ensure():
 if seen_round==int(party.state.round):
  _rider_rows();return
 seen_round=int(party.state.round);_shaft_epoch="";_bag_history.clear();_owned_previous.clear();_send_buffer.clear();last_owned_contact.clear();last_sent_shaft.clear();_previous_balls.clear();_visual_elapsed=-1;_received=Time.get_ticks_msec();shafts.clear();_live_swings.clear()
 melee.reset();turret.reset();bots.reset()
 field=party.main.lmx.get("fluor_field",Transform3D.IDENTITY) if party.main.get("lmx") is Dictionary else Transform3D.IDENTITY
 _anchor_round=-1
 if not party._authority(): return
 if not party.state.has("longball"):
  # heat remains a fixed protocol epoch, not a repeated scoring round.
  party.state.longball={"fort_fight":true,"heat":1,"phase":"attack","totals":[0,0],"teams":{},"blocks":{},"events":[],"event_seq":0,"hit_seq":0,"launch_seq":0,"land_seq":0,"fort_seq":0,"tag_seq":0,"event_at":[0,0,0],"event_strength":0.0,"turrets":turret.new_rows()}
  party.state.longball.merge(rules.new_state())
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
 var id: String=party._id(rider)
 var mounted: bool=turret.gunner_team(id)>=0
 rider.allowed=["walk"];rider.party_stats={"speed":0.0 if mounted else 6.6,"accel":26.0,"turn":0.0 if mounted else 260.0,"hops":0 if mounted else 1,"vehicles":false,"stationary":mounted};rider.air_hops_max=0 if mounted else 1
 if mounted:turret.pin(rider,id)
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
  var color: Color=TEAM_COLORS[team];var side: float=RULES.side(team)
  # Painted home halves; the dashed midline and cover come from the arena.
  for z in [-RULES.HALF_WIDTH,RULES.HALF_WIDTH]:_paint(Vector3(side*1.0,0,BAG_Z+z),Vector3(side*RULES.HALF_LENGTH,0,BAG_Z+z),color,.13)
  _paint(Vector3(side*RULES.HALF_LENGTH,0,BAG_Z-RULES.HALF_WIDTH),Vector3(side*RULES.HALF_LENGTH,0,BAG_Z+RULES.HALF_WIDTH),color,.13)
  var tee:=CylinderMesh.new();tee.top_radius=.15;tee.bottom_radius=.23;tee.height=.7;tee.radial_segments=12
  party._mesh(tee,anchor(team)-Vector3.UP*.69,Color("303c48"),party._world)
  var id:=bag_id(team);ball_ids.append(id)
  if not party._authority():continue
  var body: RigidBody3D=toys().spawn_prop(id,"ball",anchor(team),{"radius":BALL_RADIUS,"mass":2.4,"bounce":.24,"color":Color("fff6de"),"grabbable":false,"data":{"team":team}})
  # Use the same ballistic path as the visible aiming arc. Inheriting the
  # world's default air damping made honest low shots fall short of that arc.
  body.linear_damp_mode=RigidBody3D.DAMP_MODE_REPLACE;body.linear_damp=0;body.angular_damp=.12
  for rider in party._riders().values():body.add_collision_exception_with(rider)
  for column in RULES.column_count():
   for level in int(RULES.FORT_COLUMNS[column][1]):spawn_block(team,column,level)
 if party._authority() and is_instance_valid(toys().body(bag_id(0))) and is_instance_valid(toys().body(bag_id(1))):
  toys().body(bag_id(0)).add_collision_exception_with(toys().body(bag_id(1)))
 arena=ARENA.new();party._world.add_child(arena);arena.setup(self)
 _visuals=VISUALS.new();_visuals.name="FortFightVisuals";party._world.add_child(_visuals);_visuals.setup(self)
 sync_visuals()
func spawn_block(team: int,column: int,level: int) -> RigidBody3D:
 var blockid:=RULES.block_id(team,column,level);var local:=RULES.block_local(team,column,level)
 var at:=ground(Vector3(local.x,0,local.z))+Vector3.UP*local.y
 var block: RigidBody3D=toys().spawn_prop(blockid,"crate",at,{"size":BLOCK_SIZE,"mass":BLOCK_MASS,"bounce":.05,"grabbable":false,"fragile":false,"color":TEAM_COLORS[team],"data":{"team":team}})
 if not is_instance_valid(block):return null
 block.basis=field.basis;block.angular_damp=.45
 # The team's own ball passes through its own fort (the sweep handles enemies).
 var own: RigidBody3D=toys().body(bag_id(team))
 if is_instance_valid(own):own.add_collision_exception_with(block)
 party.state.longball.blocks[blockid]={"team":team,"home":_array(at),"scored":false,"attacker":"","source":"","hit_at":-99.0,"fallen_at":-99.0,"loose_at":-1.0}
 return block
func allowed(id: String) -> bool:
 return party._authority() and party.state.get("phase","")=="playing" and not party.state.get("circuit_paused",false) and not party.get_tree().paused and party.state.roster.has(id) and not party.state.roster[id].get("eliminated",false)
func action(id: String,which: String) -> bool:
 _ensure()
 if not allowed(id): return true
 var actor: Node3D=party._riders().get(id);var row: Dictionary=party.state.roster[id]
 # down() is host-owned: a guest's own knock_t never reaches the host.
 if not is_instance_valid(actor) or actor.get("party_locked")==true or down(id): return true
 var now:=float(party.state.elapsed)
 if which=="interact":
  # Use only mans or leaves the turret; it is never an escape back to the tee.
  if turret.gunner_team(id)>=0:turret.dismount(id)
  else:turret.mount(id)
  return true
 if which=="rescue":
  if float(row.swing_ready)<=now: party._effect(id,"rescue",spawn(id,0),Vector2.ZERO);row.swing_ready=now+.8
  return true
 if which=="dive":
  if turret.gunner_team(id)>=0 or float(row.dive_ready)>now:return true
  row.dive_ready=now+DIVE_COOLDOWN
  var facing: Vector3=-actor.global_basis.z
  party._effect(id,"dive",Vector3.ZERO,Vector2(facing.x,facing.z)*10)
  return true
 if which!="use":return true
 var aim: Vector3=actor.get_meta("party_shot_aim",actor.get_meta("bot_aim",forward(team_of(id))))
 if turret.gunner_team(id)>=0:
  turret.request_fire(id,aim,now);return true
 if float(row.swing_ready)>now or party.state.longball.phase!="attack": return true
 # Swings remain available while a ball is flying; only a ready ball can launch.
 if not aim.is_finite() or aim.length_squared()<.1: return true
 var at: float=float(actor.get_meta("party_batting_at",now))
 if not is_finite(at): return true
 var body: RigidBody3D=toys().body(bag_id(team_of(id)))
 if is_instance_valid(body) and _team_row(team_of(id)).phase=="ready" and actor.global_position.distance_to(body.global_position)<3.3:
  var delta:=body.global_position-actor.global_position;actor.rotation.y=atan2(-delta.x,-delta.z)
 row.swing_aim=_array(aim);row.swing_at=clampf(at,now-.28,now+.04);row.swing_ready=now+SWING.LENGTH;row.swing_seq+=1
 prepare_rider(actor)
 return true

## The one path for every knockdown (bonk, mortar, turret pressure). Host only.
func knockdown(victim: String,attacker: String,push: Vector2,hold: float) -> bool:
 var row: Dictionary=party.state.roster.get(victim,{});var now:=float(party.state.elapsed)
 if row.is_empty() or row.get("eliminated",false) or float(row.get("tag_immune_until",0))>now:return false
 if party.state.roster.has(attacker) and team_of(attacker)==team_of(victim):return false
 var rider: Node3D=party._riders().get(victim)
 # A brief turret stagger (knock_t <= .3) does not protect a rider from a real knockdown.
 if not is_instance_valid(rider) or rider.get("party_locked")==true or down(victim):return false
 if turret.gunner_team(victim)>=0:turret.dismount(victim,false)
 row.tag_immune_until=now+hold+TAG_IMMUNITY;row.pressure=0;row.down_until=now+hold
 row.feedback="Knocked down · Up in a sec"
 party._effect(victim,"bonk",rider.global_position,push if push.is_finite() else Vector2.ZERO,str(snappedf(hold,.01)))
 return true

## Host-owned "is this rider knocked down": the knockdown clock in the roster, or a
## real knock on a host-owned capsule. A brief turret stagger (<= STAGGER) is not down.
func down(id: String) -> bool:
 var row: Dictionary=party.state.roster.get(id,{})
 if float(row.get("down_until",-99.0))>float(party.state.get("elapsed",0)):return true
 var rider: Node3D=party._riders().get(id)
 return is_instance_valid(rider) and float(rider.get("knock_t"))>RULES.STAGGER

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
func gravity() -> float:
 return 9.8*clampf(float(party.venue_gravity()),.3,1) if party.has_method("venue_gravity") else 9.8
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
## Lag-compensated rider roots at a past host time (for a guest's melee sweep).
func roots_at(at: float) -> Dictionary:
 for index in range(1,_bag_history.size()):
  var a: Dictionary=_bag_history[index-1];var b: Dictionary=_bag_history[index]
  if at<float(a.at)-.00001 or at>float(b.at)+.00001:continue
  var weight:=clampf((at-float(a.at))/maxf(.00001,float(b.at)-float(a.at)),0,1);var roots: Dictionary={}
  for id in b.roots:
   if a.roots.has(id):roots[id]=Vector3(a.roots[id]).lerp(b.roots[id],weight)
  return roots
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
 if seq<1 or phase<0 or phase>.55:return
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
 if seq<1 or int(row.swing_seq)!=seq:return false
 var rider: Node3D=party._riders().get(id)
 if not is_instance_valid(rider) or rider.get_multiplayer_authority()!=sender or rider.party_locked or down(id):return false
 if _shaft_epoch!=str(round_id)+":"+str(heat)+":"+phase_name:return false
 var now:=float(party.state.elapsed)
 if not is_finite(previous_at) or previous_at>=at:return false
 if not is_finite(at) or at>now+.00001 or now-at>.28 or not base.is_finite() or not tip.is_finite() or not root_at.is_finite():return false
 var phase:=at-float(row.swing_at)
 if phase<0 or phase>.55 or absf(base.distance_to(tip)-(SWING.REACH-.18))>.06:return false
 var history:=_history_at(at,team_of(id),id)
 # Hands reach ~1.7 m from the root; the tip adds the bat (REACH-.18): bound both tightly.
 if history.is_empty() or root_at.distance_to(history.root)>1.25 or base.distance_to(root_at)>HAND_REACH+.18 or tip.distance_to(root_at)>HAND_REACH+SWING.REACH:return false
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
 # Melee uses the same validated owned shaft against lag-compensated riders.
 melee.sweep(id,shaft,old,phase,at,roots_at(at))
 if melee.live(phase):_live_swings[id]=phase
 var target:=_team_row(team_of(id))
 if int(row.get("hit_swing",-1))==seq or phase<.10 or phase>.50 or target.get("phase","")!="ready" or now-float(target.last_contact)<.55:return true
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
 if melee.live(phase) and not down(id):
  melee.sweep(id,shaft,old,phase,elapsed)
  _live_swings[id]=phase
 if int(row.get("hit_swing",-1))==int(row.swing_seq) or target.get("phase","")!="ready" or phase<.10 or phase>.50: return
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
 target.feedback="Mortar away!"
 target.contributors[id]=int(target.contributors.get(id,0))+1
 _previous_balls[team]=body.global_position
 row.launches=int(row.get("launches",0))+1;row.feedback="Mortar away!"
 game.hit_seq+=1;game.launch_seq+=1;game.event_at=_array(body.global_position);game.event_strength=clampf(timing,.5,1)
func _event(kind: String,at: Vector3,team: int,actor: String,victim: String="",word: String=""):
 var game: Dictionary=party.state.longball
 game.event_seq+=1
 game.events.append({"seq":game.event_seq,"kind":kind,"at":_array(at),"team":team,"actor":actor,"victim":victim,"word":word,"time":float(party.state.elapsed)})
 while game.events.size()>12:game.events.pop_front()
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
 body.apply_central_force(((wanted-body.global_position)*60-body.linear_velocity*15+Vector3.UP*gravity())*body.mass)
 body.angular_velocity=body.angular_velocity.lerp(Vector3.ZERO,1-exp(-7*dt))
## Credits a block to `attacker`. A weak mark (turret pelts) never steals fresh credit.
func _mark_block(id: String,attacker: String,elapsed: float,source:="block_mortar",weak:=false):
 var entry: Dictionary=party.state.longball.blocks.get(id,{})
 if entry.is_empty() or entry.scored or not party.state.roster.has(attacker) or team_of(attacker)==int(entry.team):return
 if weak and str(entry.attacker)!="" and str(entry.attacker)!=attacker and elapsed-float(entry.hit_at)<1.5:return
 entry.attacker=attacker;entry.hit_at=elapsed;entry.source=source
func _strike_block(team: int,id: String,body: RigidBody3D,elapsed: float):
 var target:=_team_row(team);var block: RigidBody3D=toys().body(id)
 if not is_instance_valid(block):return
 _mark_block(id,str(target.launch_by),elapsed,"block_mortar")
 # The ball supplies the initial collision. A small off-center follow-through
 # makes a direct square hit topple the same finite block, without fake shards.
 toys().impulse_prop(id,forward(team)*DIRECT_BLOCK_IMPULSE+Vector3.UP*.7,Vector3.UP*.38)
 var impact:=body.global_position
 body.linear_velocity*=.32
 mortar.explode(team,impact,str(target.launch_by),"",id)
 _return_ball(team,elapsed)
func _tag_rider(team: int,id: String,body: RigidBody3D,elapsed: float) -> bool:
 var row: Dictionary=party.state.roster.get(id,{});var target:=_team_row(team)
 var actor:=str(target.launch_by)
 if not allowed(actor) or target.phase!="flight" or not is_instance_valid(body):return false
 if row.is_empty() or team_of(id)==team or float(row.get("tag_immune_until",0))>elapsed or row.get("eliminated",false) or not party.state.roster.has(actor):return false
 var rider: Node3D=party._riders().get(id)
 if not is_instance_valid(rider) or rider.party_locked or rider.knock_t>0:return false
 var push:=Vector2(body.linear_velocity.x,body.linear_velocity.z).normalized()*7.0
 if not knockdown(id,actor,push,mortar.DIRECT_HOLD):return false
 rules.award(actor,RULES.SCORE_TAG,"tag","Direct hit +%d"%RULES.SCORE_TAG)
 party.state.roster[actor].rider_tags+=1
 var game: Dictionary=party.state.longball;game.tag_seq+=1;game.tag_at=_array(rider.global_position+Vector3.UP);game.tag_strength=1.0
 _event("tag",rider.global_position+Vector3.UP,team,actor,id)
 mortar.explode(team,body.global_position,actor,id)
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
 var nearest:="";var distance:=INF;var touching: Array=body.get_colliding_bodies()
 for id in party.state.longball.blocks:
  var blockrow: Dictionary=party.state.longball.blocks[id]
  if blockrow.scored or int(blockrow.team)==team:continue
  var block: RigidBody3D=toys().body(str(id))
  if not is_instance_valid(block):continue
  var inverse:=block.global_transform.affine_inverse()
  var extent:=BLOCK_SIZE*.5+Vector3.ONE*BALL_RADIUS
  var hit: Variant=AABB(-extent,extent*2).intersects_segment(inverse*before,inverse*at)
  if hit==null and block not in touching:continue
  var impact: Vector3=block.global_transform*hit if hit is Vector3 else at
  var d:=before.distance_squared_to(impact)
  if d<distance:distance=d;nearest=str(id)
 if nearest!="":_strike_block(team,nearest,body,elapsed);return
 if age>.12 and body.linear_velocity.length()>4:
  for id in party.state.roster:
   if team_of(id)==team:continue
   var rider: Node3D=party._riders().get(id)
   if not is_instance_valid(rider):continue
   var closest:=Geometry3D.get_closest_points_between_segments(before,at,rider.global_position+Vector3.UP*RULES.RIDER_FEET,rider.global_position+Vector3.UP*RULES.RIDER_HEAD)
   if closest[0].distance_to(closest[1])<=BALL_RADIUS+RULES.TAG_REACH and _tag_rider(team,id,body,elapsed):return
 # Any landing (turf, cover, a stand) detonates the mortar where it touched down.
 var landed: bool=age>.2 and not touching.is_empty() and body.linear_velocity.y<2
 if landed or (age>.2 and at.y<=ground(local).y+BALL_RADIUS+.05):
  mortar.explode(team,at,str(target.launch_by));_return_ball(team,elapsed);return
 if age>=FLIGHT_SECONDS or absf(local.x)>34 or absf(local.z-BAG_Z)>19 or at.y<ground(local).y-3:_return_ball(team,elapsed)
func _fort_tick(elapsed: float):
 var blocks: Dictionary=party.state.longball.blocks
 for id in blocks:
  var entry: Dictionary=blocks[id];var block: RigidBody3D=toys().body(str(id))
  if not is_instance_valid(block):continue
  if entry.scored:
   if elapsed-float(entry.fallen_at)>3.0:toys().remove_prop(str(id))
   continue
  var fallen: bool=block.global_position.distance_to(_vec(entry.home))>.70 or block.global_basis.y.normalized().dot(Vector3.UP)<.65
  var attacker:=str(entry.attacker)
  var credited: bool=attacker!="" and elapsed-float(entry.hit_at)<=2.5 and party.state.roster.has(attacker)
  if credited and (block.linear_velocity.length()>1.2 or block.angular_velocity.length()>1.5):
   # Falling supports can credit the blocks they physically strike, once each.
   for other in block.get_colliding_bodies():
    if other is RigidBody3D and other.get("prop_id")!=null and blocks.has(str(other.prop_id)):_mark_block(str(other.prop_id),attacker,elapsed,str(entry.source))
  if not fallen:
   entry.loose_at=-1.0
   continue
  if not credited:
   # Toppled with no live credit: it still counts toward levelling the fort.
   if float(entry.loose_at)<0:entry.loose_at=elapsed
   if elapsed-float(entry.loose_at)<UNCREDITED_FALL:continue
   entry.scored=true;entry.fallen_at=elapsed
   rules.check_fort_down(int(entry.team),"",elapsed)
   continue
  entry.scored=true;entry.fallen_at=elapsed
  var team:=team_of(attacker);var game: Dictionary=party.state.longball
  rules.award(attacker,RULES.SCORE_BLOCK,str(entry.source) if str(entry.source)!="" else "block_mortar","Fort block +%d"%RULES.SCORE_BLOCK)
  party.state.roster[attacker].fort_hits+=1
  game.fort_seq+=1;game.fort_at=_array(block.global_position);game.fort_strength=.8
  _event("block",block.global_position,team,attacker)
  rules.check_fort_down(int(entry.team),attacker,elapsed)
func tick(dt: float,riders: Dictionary):
 _ensure();sync_visuals()
 var playing: bool=party.state.get("phase","")=="playing" and not party.state.get("circuit_paused",false) and not party.get_tree().paused
 if playing:turret.steer_local(dt) # W/A/S/D aim for a mounted local seat (host and guest owners alike)
 if not party._authority():
  _send_owned_shaft()
  if playing:turret.poll_local(visual_time());turret.cosmetic_tick(dt,visual_time())
  return
 if not playing:return
 var elapsed:=float(party.state.elapsed)
 _history_tick(elapsed,riders)
 for team in 2:
  var target:=_team_row(team)
  if target.phase=="ready":_tether_tick(team,dt,elapsed)
  elif target.phase=="flight":_flight_tick(team,elapsed)
  elif target.phase=="return" and elapsed>=float(target.return_at):_reset_ball(team,elapsed)
 _fort_tick(elapsed)
 rules.rebuild_tick(elapsed)
 turret.poll_local(elapsed)
 turret.tick(dt,elapsed)
 for id in party.state.roster:
  var rider: Node3D=riders.get(id)
  if not is_instance_valid(rider):continue
  var local: Vector3=field.affine_inverse()*rider.global_position
  if not rider.global_position.is_finite() or absf(local.x)>29 or absf(local.z-BAG_Z)>13 or rider.global_position.y<ground(local).y-4:
   if turret.gunner_team(id)>=0:turret.dismount(id,false)
   party._effect(id,"rescue",spawn(id,0),Vector2.ZERO);party.state.roster[id].swing_ready=elapsed+.75;shafts.erase(id)
  _bat_contacts(id,rider,elapsed)
 melee.clash_tick(_live_swings,elapsed);_live_swings.clear()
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
 var g:=gravity()
 var discriminant:=speed2*speed2-g*(g*horizontal*horizontal+2*delta.y*speed2)
 var angle:=atan2(speed2-sqrt(maxf(0,discriminant)),g*maxf(.1,horizontal))
 var pitch:=deg_to_rad((clampf(rad_to_deg(angle),10,44)-22.0)/.65)
 return Vector3(delta.x,0,delta.z).normalized()*cos(pitch)+Vector3.UP*sin(pitch)
func bot_swinging(id: String) -> bool:
 var row: Dictionary=party.state.roster.get(id,{})
 var phase:=float(party.state.elapsed)-float(row.get("swing_at",-99))
 return phase>=0 and phase<SWING.LENGTH
func bot_goal(id: String,rider: Node3D) -> Vector3:
 _ensure()
 return bots.goal(id,rider)
func guidance_target(_id: String) -> Dictionary:return {} # Keep the baseball and aim arc unobstructed.
## What this seat is doing now: "gunner", "slugger" (near the tee) or "charger".
func role_of(id: String,rider: Node3D=null) -> String:
 if turret.gunner_team(id)>=0:return "gunner"
 if rider==null:rider=party._riders().get(id)
 if is_instance_valid(rider) and rider.global_position.distance_to(anchor(team_of(id)))<bots.TEE_RANGE:return "slugger"
 return "charger"
## `actor` is optional: callers that already hold the rider skip the _riders() rebuild.
func phase_info(id: String,actor: Node3D=null) -> Dictionary:
 if actor==null:actor=party._riders().get(id)
 var team:=team_of(id);var target:=_team_row(team);var aim:=local_aim(actor)
 var angle:=rad_to_deg(launch_angle(aim)) if aim.is_finite() else 25.0
 var own:=0;var enemy:=0
 for block in party.state.get("longball",{}).get("blocks",{}).values():
  if block.scored:continue
  if int(block.team)==team:own+=1
  else:enemy+=1
 var gun: Dictionary=turret.row(team);var now:=visual_time()
 return {"phase":"attack","target_phase":"attack","ball_phase":str(target.get("phase","ready")),"seconds":maxf(0,float(target.get("return_at",0))-now),"team":team,"feedback":str(target.get("feedback","Aim at the rival fort")),"angle":angle,"launch_style":"LOW" if angle<23 else "LOFT","fort_left":own,"enemy_left":enemy,"fort_total":RULES.blocks_per_team(),"score":team_score(team),"next_hitter":next_hitter(team),
  "role":role_of(id,actor),"mounted":turret.gunner_team(id)>=0,"heat":float(gun.get("heat",0)),"overheated":now<float(gun.get("locked_until",-99)),"near_turret":turret.near_station(id,actor) and str(gun.get("gunner",""))=="","rebuilding":float(party.state.get("longball",{}).get("rebuild_at",[-1,-1])[team])>=0}
func status(id: String) -> String:
 var info:=phase_info(id);var target:=_team_row(team_of(id))
 if visual_time()-float(target.get("last_hit_at",-99))<1.0:return str(info.feedback)
 if info.rebuilding:return "FORT DOWN · Rebuilding · Hold them off!"
 if info.mounted:return "OVERHEATED · Cooling…" if info.overheated else "%s aim · Hold Swing to fire · Use to hop off"%load("res://ui/input_prompts.gd").key("turret_aim") # load, not preload: input_prompts -> menus needs the ControllerUI autoload (b89 diagnostic preloads this file)
 if info.near_turret:return "Use: man the turret"
 match str(info.role):
  "slugger":
   if info.ball_phase=="flight":return "Mortar away · %d enemy blocks"%info.enemy_left
   if info.ball_phase=="return":return "Ball returns in %.1fs"%info.seconds
   return "%s %d° · Swing the tee ball · Loft to bomb"%[info.launch_style,roundi(info.angle)]
 return "Charge! Swing to BONK riders, smash blocks · Dodge to roll"
## Control hints: a mounted gunner sees its aim keys (W A S D on keyboard), Fire and Hop off.
func hud_entries(own: Node) -> Array:
 if is_instance_valid(own) and turret.gunner_team(party._id(own))>=0:
  return ([] if load("res://ui/input_prompts.gd").device()=="touch" else [["turret_aim","Aim"]])+[["party_fire","Fire"],["use","Hop off"]]
 return preload("res://party/game_kinds.gd").of("baseball").hud.duplicate()
func camera_target(id: String) -> Vector3:return anchor(team_of(id))
func camera_points() -> Array:return [anchor(0),anchor(1),turret.pivot(0),turret.pivot(1)]
