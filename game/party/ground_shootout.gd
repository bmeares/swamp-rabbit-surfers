extends RefCounted
# Unity Park Foam Tag: two-storey laser tag. A dart hit physically knocks the
# rival down; getting up grants short protection. The host owns darts, tags,
# streaks and the power-up pad; every peer builds the arena (foam_arena.gd)
# and presents host events (foam_fx.gd). CPU riders live in foam_bots.gd.
const ARENA=preload("res://party/foam_arena.gd")
const BOTS=preload("res://party/foam_bots.gd")
const FX=preload("res://party/foam_fx.gd")
const PHYSICS=preload("res://party/physical_ragdoll.gd")
const CENTER:=Vector2(-950,-455)
const HALF:=ARENA.HALF
const ROUND_NAME:="Unity Park Foam Tag"
# Darts
const SHOT_SPEED:=24.0
const SHOT_LIFE:=1.95
const COOLDOWN:=.50
const MUZZLE:=1.0 # dart origin above the rider's feet
const HIT_RADIUS:=.62 # around the capsule axis (capsule radius .35 + a forgiving dart)
const AXIS_LOW:=.35
const AXIS_HIGH:=1.5
# Knockdown and recovery
const KNOCKDOWN:=1.3 # seconds on the ground in the physical ragdoll
const PROTECTION:=1.5 # seconds of visible protection after getting up; firing ends it
const KNOCK_PUSH:=7.5 # m/s along the shot: enough to slide through a parapet gap
const RETURN_PROTECTION:=2.4
const RETURN_COOLDOWN:=4.0
const FALL_LIMIT:=4.0 # below the arena floor counts as out of the arena
const UNDER_DECK_PITCH:=.07 # a flatter own orbit under a deck keeps the rider in frame
# Scoring
const STREAK_BONUS_FROM:=2 # the 2nd consecutive tag without being tagged scores +2
const COMEBACK_GAP:=5 # a team this far behind ...
const COMEBACK_COOLDOWN:=.8 # ... reloads 20% faster
# Power-up pad on the central bridge
const POWER_FIRST:=10.0
const POWER_RESPAWN:=18.0
const POWERS:={"triple":8.0,"rapid":6.0}
const RAPID_COOLDOWN:=.22
const TRIPLE_SPREAD:=.13 # radians either side
const PAD_REACH:=1.4
const EVENT_KEEP:=8
const HIT_WORDS:=["ZAP!","SPLAT!","POW!"]
const RETURN_LANES:=ARENA.RETURN_LANES
const COLORS:=ARENA.COLORS
var party: Node
var targets: Array=[] # Same indicated-target query as Bounce Bump, with no floating targets.
var arena: RefCounted
var bots: RefCounted
var floor_y:=0.0
var _round:=-1
var _exclude: Array[RID]=[]
var _ray:=PhysicsRayQueryParameters3D.new() # one reused query for darts and sight lines

func _init(owner: Node):
 party=owner
 _ray.collision_mask=ARENA.SHOT_MASK
 arena=ARENA.new(CENTER,0.0)
 bots=BOTS.new(self)
func center() -> Vector2:return CENTER
# ---- hub lifecycle hooks (party/game_kinds.gd documents the module contract) ----
static func launch_xz(_kind: String,_course: String,_round: int) -> Vector2:return CENTER
func spawn_yaw(id: String,_rider: Node) -> float:return -PI/2 if party.team_of(id)==0 else PI/2
## The local target bracket and the transmitted shot use the same query; the host still simulates the dart.
func action_aim(rider: Node,_action: String) -> Vector3:
 var aim: Vector3=local_aim_solution(rider).aim
 return aim.normalized() if aim.is_finite() and aim.length_squared()>.0001 else Vector3.FORWARD
## A foam tag is a full ragdoll knockdown on every peer; its duration lives here.
func apply_effect(rider: Node,kind: String,_at: Vector3,push: Vector2,_extra: String) -> bool:
 if kind!="foam_tag":return false
 preload("res://party/bonks.gd").apply(rider,push);knockdown_effect(rider)
 return true
func release_rider(rider: Node):
 for helper in ["PartyToy","PartyAim"]:
  var node: Node=rider.get_node_or_null(helper)
  if node:rider.remove_child(node);node.queue_free()
func floor_at(at: Vector2) -> Vector3:return Vector3(at.x,floor_y,at.y)
func elapsed() -> float:return float(party.state.get("elapsed",0))
func aim_mask() -> int:return ARENA.SHOT_MASK
func projectile_speed() -> float:return SHOT_SPEED
func _teammate(a: String,b: String) -> bool:return party.team_of(a)==party.team_of(b)

# --------------------------------------------------------------- round setup
func _ensure():
 if _round==int(party.state.get("round",-1)):return
 var row: Dictionary=party.state.get("shootout",{})
 if party._authority() and int(row.get("round",-1))!=int(party.state.round):
  var levels:=_survey()
  row={"name":ROUND_NAME,"round":int(party.state.round),"datum":levels.x,"low":levels.y,"event_seq":0,"events":[],"power":{"kind":"triple","ready_at":POWER_FIRST},"tally":{}}
  party.state.shootout=row
 if not row.has("datum"):
  # A guest without the host snapshot yet: build nothing permanent from a guess.
  floor_y=_survey().x;arena=ARENA.new(CENTER,floor_y);return
 _round=int(party.state.round);floor_y=float(row.datum)
 arena=ARENA.new(CENTER,floor_y);bots.reset(arena)
# The park lawn is not flat. One level datum at its highest sampled point keeps
# both teams' floor, decks and sight lines identical; the plinth fills below.
func _survey() -> Vector2:
 var high:=-INF;var low:=INF
 for x in range(-int(HALF.x),int(HALF.x)+1,4):
  for z in range(-int(HALF.y),int(HALF.y)+1,4):
   var height: float=party._ground(CENTER+Vector2(x,z)).y-1.2
   if is_finite(height):high=maxf(high,height);low=minf(low,height)
 if not is_finite(high):high=0.0;low=0.0
 return Vector2(high+.08,low)

func spawn(id: String,_index: int) -> Vector3:
 _ensure()
 var team: int=party.team_of(id);var slot:=0
 for other: String in party.state.roster:
  if other==id:break
  if party.team_of(other)==team:slot+=1
 return arena.return_point(team,RETURN_LANES[slot%3])+Vector3.UP*.03
func return_spot(id: String,riders: Dictionary) -> Vector3:
 # Three screened pockets each have two exits. Prefer one no rival can see
 # (including from the decks), so a camper cannot force every return.
 var team: int=party.team_of(id);var best:=-INF;var assigned:=spawn(id,0);var chosen:=assigned
 for lane: float in RETURN_LANES:
  var at: Vector3=arena.return_point(team,lane);var score:=0.0;var nearest:=24.0
  for other: String in riders:
   if other==id or not is_instance_valid(riders[other]):continue
   var rival: Node3D=riders[other];var distance:=Vector2(rival.global_position.x-at.x,rival.global_position.z-at.z).length()
   if _teammate(id,other):
    if distance<3.0:score-=24.0
    continue
   nearest=minf(nearest,distance)
   if sight(rival.global_position+Vector3.UP*MUZZLE,at+Vector3.UP*MUZZLE):score-=18.0
  score+=nearest
  if absf(assigned.z-at.z)<.1:score+=.05 # the ordinary seat wins a true tie
  if score>best:best=score;chosen=at+Vector3.UP*.03
 return chosen
func _return(id: String,riders: Dictionary):
 var row: Dictionary=party.state.roster[id]
 row.shield=RETURN_PROTECTION;row.down_until=0.0;row.shootout_returns=int(row.get("shootout_returns",0))+1
 row.shootout_notice={"text":"SAFE · CHOOSE AN EXIT","until":elapsed()+1.2}
 party._effect(id,"rescue",return_spot(id,riders),Vector2.ZERO)

func prepare_rider(rider: Node,_row: Dictionary):
 _ensure()
 # Preparation runs every physics tick. Assigning Player.mode rebuilds the
 # visual even when unchanged, invalidating the held-tool and physical poses.
 if rider.mode!="walk":rider.mode="walk"
 rider.allowed=["walk"]
 # Ground jumps (1.9 m) clear low walls and drop off decks; no air hops.
 rider.party_stats={"speed":6.8,"accel":25.0,"turn":250.0,"hops":0};rider.air_hops_max=0
 if not rider.get_meta("party_waiting",false):rider.collision_mask|=ARENA.DECK_LAYER
 _under_deck_camera(rider)
 var toy: Node3D=rider.get_node_or_null("PartyToy")
 if not is_instance_valid(toy):
  toy=preload("res://party/toy_visuals.gd").weapon("foam");toy.name="PartyToy";toy.set_meta("weapon","foam");toy.position=Vector3(.38,1.05,-.45);rider.add_child(toy)

# The third-person spring arm would collapse into the rider's head under a deck.
# While a local rider is under one, flatten their orbit; restore it on leaving
# unless they looked around meanwhile. Presentation only, on the owning device.
func _under_deck_camera(rider: Node):
 if not rider.is_multiplayer_authority() or rider.get_meta("party_bot",false) or rider.get("cam_pitch")==null or rider.get("_first_person_was")==true:return
 var at: Vector3=rider.global_position
 var under: bool=at.y<floor_y+1.0 and arena.on_walk(arena.local2(at),-.6)
 if under:
  if not rider.has_meta("foam_saved_pitch"):rider.set_meta("foam_saved_pitch",rider.cam_pitch)
  rider.cam_pitch=minf(rider.cam_pitch,UNDER_DECK_PITCH)
 elif rider.has_meta("foam_saved_pitch"):
  if is_equal_approx(rider.cam_pitch,UNDER_DECK_PITCH):rider.cam_pitch=float(rider.get_meta("foam_saved_pitch"))
  rider.remove_meta("foam_saved_pitch")

# Hub teardown (competition._clear_stage): give back any flattened camera.
func teardown():
 for entry: Dictionary in party.participants.values():
  var rider: Node=entry.ref.get_ref()
  if is_instance_valid(rider) and rider.has_meta("foam_saved_pitch"):
   rider.cam_pitch=float(rider.get_meta("foam_saved_pitch"));rider.remove_meta("foam_saved_pitch")

func build_world():
 _ensure()
 var world: Node=party.main.get_node_or_null("World")
 if world:
  var lease:=preload("res://party/scenery_lease.gd").new();party._world.add_child(lease);lease.setup(world,Rect2(center()-HALF-Vector2.ONE*2,HALF*2+Vector2.ONE*4),true)
 arena.build(party._world,float(party.state.get("shootout",{}).get("low",floor_y)))
 if party._authority():bots.build_navigation() # CPU riders think on the host only
 var fx:=FX.new();fx.name="FoamTagFx";party._world.add_child(fx);fx.setup(self)
 var layer:=CanvasLayer.new();layer.name="ShootoutAimLayer";layer.layer=5;party._world.add_child(layer)
 var feedback:=preload("res://party/bounce_feedback.gd").new();feedback.name="ShootoutAimFeedback";feedback.game=self;layer.add_child(feedback)

# --------------------------------------------------------------------- rules
func _allowed(id: String) -> bool:
 return party._authority() and party.state.get("phase","")=="playing" and not party.state.get("circuit_paused",false) and not party.get_tree().paused and not party.preparing_round() and party.state.roster.has(id) and not party.state.roster[id].get("eliminated",false)
func down(id: String) -> bool:return float(party.state.roster.get(id,{}).get("down_until",0))>elapsed()
func protected(id: String) -> bool:return float(party.state.roster.get(id,{}).get("shield",0))>0
func power_of(id: String) -> String:
 var row: Dictionary=party.state.roster.get(id,{})
 return str(row.get("power","")) if float(row.get("power_until",0))>elapsed() else ""
func cooldown(id: String) -> float:
 var seconds:=RAPID_COOLDOWN if power_of(id)=="rapid" else COOLDOWN
 var team: int=party.team_of(id)
 if team_score(1-team)-team_score(team)>=COMEBACK_GAP:seconds*=COMEBACK_COOLDOWN
 return seconds
func action(id: String,which: String) -> bool:
 if not _allowed(id):return true
 var row: Dictionary=party.state.roster[id];var rider: Node3D=party._riders().get(id)
 if not is_instance_valid(rider):return true
 # Knocked down: no shooting and no Return (the out-of-arena auto-return in tick stays).
 if down(id):return true
 if which in ["interact","rescue"]:
  if party._clock>=float(row.get("return_ready",0)):
   row.return_ready=party._clock+RETURN_COOLDOWN;_return(id,party._riders())
  return true
 if which!="use" or party._clock<float(row.ready):return true
 var aim: Vector3=rider.get_meta("party_shot_aim",rider.get_meta("bot_aim",-rider.global_basis.z))
 if not aim.is_finite() or aim.length_squared()<.001:return true
 row.ready=party._clock+cooldown(id);row.shield=0.0;row.shot_seq=int(row.get("shot_seq",0))+1
 if str(row.get("shootout_notice",{}).get("text","")).begins_with("SAFE"):row.erase("shootout_notice")
 var origin:=rider.global_position+Vector3.UP*MUZZLE;aim=aim.normalized()
 var spread: Array=[0.0,-TRIPLE_SPREAD,TRIPLE_SPREAD] if power_of(id)=="triple" else [0.0]
 for yaw: float in spread:
  var direction:=aim.rotated(Vector3.UP,yaw) if yaw!=0.0 else aim
  party.projectiles.append({"owner":id,"at":origin,"vel":direction*SHOT_SPEED,"life":SHOT_LIFE,"weapon":"foam"});party._shot(origin,direction,"foam")
 return true

func tick(dt: float,riders: Dictionary):
 if not party._authority():return
 _ensure()
 for id: String in party.state.roster:
  var rider: Node3D=riders.get(id)
  if not is_instance_valid(rider):continue
  var at: Vector3=rider.global_position
  if not at.is_finite() or at.y<floor_y-FALL_LIMIT or not arena.inside(at,3.0):_return(id,riders)
 _power_tick(riders)
 bots.observe(dt,riders)
 projectile_tick(dt,riders)

func _power_tick(riders: Dictionary):
 var power: Dictionary=party.state.shootout.power
 if elapsed()<float(power.ready_at):return
 var pad: Vector3=arena.pad_point()
 for id: String in party.state.roster:
  var rider: Node3D=riders.get(id)
  if not is_instance_valid(rider) or down(id) or party.state.roster[id].get("eliminated",false):continue
  var offset: Vector3=rider.global_position-pad
  if Vector2(offset.x,offset.z).length()>PAD_REACH or absf(offset.y)>1.2:continue
  var kind: String=power.kind;var row: Dictionary=party.state.roster[id]
  row.power=kind;row.power_until=elapsed()+float(POWERS[kind])
  row.shootout_notice={"text":kind.to_upper()+"!","until":elapsed()+1.2}
  power.kind="rapid" if kind=="triple" else "triple";power.ready_at=elapsed()+POWER_RESPAWN
  _event("power",rider.global_position+Vector3.UP*2.2,party.team_of(id),kind.to_upper()+"!")
  return

# Darts sweep against the arena (floor, cover, decks and railings) and each
# rival's capsule axis. A dart stopped by a panel cannot tag the rider behind it.
func projectile_tick(dt: float,riders: Dictionary):
 _refresh_exclude(riders)
 var space: PhysicsDirectSpaceState3D=party.get_world_3d().direct_space_state
 for index in range(party.projectiles.size()-1,-1,-1):
  var p: Dictionary=party.projectiles[index]
  if not party.state.roster.has(p.owner):party.projectiles.remove_at(index);continue
  var before: Vector3=p.at
  p.at=before+p.vel*dt;p.life=float(p.life)-dt
  var blocked:=_cast(space,before,p.at)
  if not blocked.is_empty():p.at=blocked.position;p.life=0.0
  var victim:=_dart_contact(p,before,riders,space,not blocked.is_empty())
  if victim!="":
   tag(str(p.owner),victim,p.vel);p.life=0.0
  if float(p.life)<=0:party.projectiles.remove_at(index)
func _refresh_exclude(riders: Dictionary):
 _exclude.clear()
 for rider: Node in riders.values():
  if rider is CollisionObject3D:_exclude.append(rider.get_rid())
 _ray.exclude=_exclude
func _cast(space: PhysicsDirectSpaceState3D,from: Vector3,to: Vector3) -> Dictionary:
 _ray.from=from;_ray.to=to;return space.intersect_ray(_ray)
func _dart_contact(p: Dictionary,before: Vector3,riders: Dictionary,space: PhysicsDirectSpaceState3D,stopped: bool) -> String:
 var contact:="";var first:=INF;var segment: Vector3=p.at-before
 for id: String in party.state.roster:
  if id==p.owner or not riders.has(id) or _teammate(id,str(p.owner)) or protected(id) or party.state.roster[id].get("eliminated",false):continue
  var feet: Vector3=riders[id].global_position
  var closest:=Geometry3D.get_closest_points_between_segments(before,p.at,feet+Vector3.UP*AXIS_LOW,feet+Vector3.UP*AXIS_HIGH)
  if closest[0].distance_to(closest[1])>HIT_RADIUS:continue
  var t:=before.distance_to(closest[0])/maxf(segment.length(),.001)
  if t>=first:continue
  if stopped:
   var back: Vector3=closest[0]-segment.normalized()*.06
   if not _cast(space,back,closest[1]).is_empty():continue
  contact=id;first=t
 return contact
func tag(attacker: String,target: String,velocity: Vector3):
 if not _allowed(attacker) or not party.state.roster.has(target) or _teammate(attacker,target) or protected(target):return
 var source: Dictionary=party.state.roster[attacker];var victim: Dictionary=party.state.roster[target];var now:=elapsed()
 source.foam_streak=int(source.get("foam_streak",0))+1
 var bonus: bool=int(source.foam_streak)>=STREAK_BONUS_FROM
 source.points=int(source.points)+(2 if bonus else 1)
 source.shootout_notice={"text":"+2 DOUBLE!" if bonus else "+1 TAG","until":now+1.0}
 victim.foam_streak=0;victim.hits=int(victim.get("hits",0))+1
 victim.shield=KNOCKDOWN+PROTECTION;victim.down_until=now+KNOCKDOWN;victim.shootout_tagged_until=now+KNOCKDOWN
 var riders: Dictionary=party._riders();var hit_rider: Node3D=riders.get(target);var shooter: Node3D=riders.get(attacker)
 var push:=Vector2(velocity.x,velocity.z)
 if push.length()<.3 and is_instance_valid(hit_rider) and is_instance_valid(shooter):
  push=Vector2(hit_rider.global_position.x-shooter.global_position.x,hit_rider.global_position.z-shooter.global_position.z)
 push=push.normalized()*KNOCK_PUSH if push.length()>.01 else Vector2.ZERO
 party._effect(target,"foam_tag",Vector3.ZERO,push)
 var at: Vector3=hit_rider.global_position+Vector3.UP*1.3 if is_instance_valid(hit_rider) else arena.pad_point()
 var shooter_level: int=arena.level_of(shooter.global_position) if is_instance_valid(shooter) else 0
 var victim_level: int=arena.level_of(hit_rider.global_position) if is_instance_valid(hit_rider) else 0
 var tally: Dictionary=party.state.shootout.tally;var key:="%s>%s"%["deck" if shooter_level==1 else "ground","deck" if victim_level==1 else "ground"]
 tally[key]=int(tally.get(key,0))+1
 _event("hit",at,party.team_of(attacker),HIT_WORDS[posmod(int(party.state.shootout.event_seq),HIT_WORDS.size())])
 if bonus and is_instance_valid(shooter):_event("double",shooter.global_position+Vector3.UP*2.3,party.team_of(attacker),"DOUBLE!")
func _event(kind: String,at: Vector3,team: int,word: String):
 var row: Dictionary=party.state.shootout
 row.event_seq=int(row.event_seq)+1
 var events: Array=row.events
 events.append({"seq":row.event_seq,"kind":kind,"at":at,"team":team,"word":word,"time":elapsed()})
 while events.size()>EVENT_KEEP:events.remove_at(0)

# The knockdown presentation on every peer (competition.apply_effect hook).
# bonks.apply has already toppled the rider into the physical ragdoll.
static func knockdown_effect(rider: Node):
 var pose: Node=PHYSICS.find_pose(rider)
 if pose and pose.get("duration")!=null:pose.duration=KNOCKDOWN
 if rider.is_multiplayer_authority() and float(rider.knock_t)>0:
  rider.knock_t=minf(float(rider.knock_t),KNOCKDOWN);rider._knock_duration=KNOCKDOWN

func sync_visuals():pass
func finished() -> bool:return false
func ahead(a: String,b: String) -> bool:return int(party.state.roster[a].points)>int(party.state.roster[b].points)
func team_score(team: int) -> float:
 var score:=0.0
 for id: String in party.state.roster:
  if party.team_of(id)==team:score+=int(party.state.roster[id].points)
 return score
func status(id: String) -> String:
 var row: Dictionary=party.state.roster[id];var notice: Dictionary=row.get("shootout_notice",{});var now:=elapsed()
 var cue:="DOWN" if down(id) else str(notice.get("text","")) if float(notice.get("until",0))>now else ""
 var power:=power_of(id)
 if cue=="" and power!="":cue="%s %ds"%[power.to_upper(),ceili(float(row.power_until)-now)]
 if cue=="" and protected(id):cue="SAFE"
 return "%s · %d tags"%["Blue" if party.team_of(id)==0 else "Gold",int(row.points)]+(" · "+cue if cue!="" else "")
func camera_points() -> Array:return []
func camera_target(_id: String) -> Vector3:return Vector3.INF

# ---------------------------------------------------------------------- aim
func sight(from: Vector3,to: Vector3) -> bool:
 if not party.is_inside_tree():return false
 # Rider capsules never block sight. projectile_tick refreshes the reused list.
 if _exclude.is_empty():_refresh_exclude(party._riders())
 return _cast(party.get_world_3d().direct_space_state,from,to).is_empty()
func local_aim_solution(rider: Node3D) -> Dictionary:
 var shared: bool=is_instance_valid(party.get("_arena_camera")) and party._arena_camera.enabled()
 var camera: Camera3D=local_aim_camera(rider)
 var raw: Vector3=-rider.global_basis.z if shared or not is_instance_valid(camera) else -camera.global_basis.z
 if shared:raw.y=0
 var origin:=rider.global_position+Vector3.UP*MUZZLE;var point:=origin+raw*46.0
 if not shared and is_instance_valid(camera):
  var exclusions: Array[RID]=[]
  for actor: Node3D in party._riders().values():
   if actor is CollisionObject3D:exclusions.append(actor.get_rid())
  # The over-shoulder camera and muzzle are not at the same position. Trace
  # the centre crosshair first (decks and railings included), then converge.
  point=camera.global_position+raw*(46.0+camera.global_position.distance_to(origin))
  var hit: Dictionary=party.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(camera.global_position,point,ARENA.SHOT_MASK,exclusions))
  if not hit.is_empty():point=hit.position
  if origin.distance_squared_to(point)>.001:raw=(point-origin).normalized()
 var solution:=target_query(party._id(rider),rider,origin,raw,shared,camera)
 solution.aim_point=point;solution.origin=origin
 var toy: Node=rider.get_node_or_null("PartyToy")
 if rider.is_multiplayer_authority() and toy and toy.has_method("set_aim"):toy.set_aim(solution.aim)
 return solution
func local_aim_camera(rider: Node3D) -> Camera3D:
 if is_instance_valid(party.get("_arena_camera")) and party._arena_camera.enabled():return party._arena_camera.camera
 var coop: Node=party.main.get("coop") if is_instance_valid(party.main) else null
 if coop and not coop.effective_shared() and not coop._p1.is_empty() and party.main.me()==rider and coop._p1.get("cam") is Camera3D:return coop._p1.cam
 return rider.get("cam")
func target_query(id: String,rider: Node3D,origin: Vector3,raw: Vector3,shared:=false,camera: Camera3D=null) -> Dictionary:
 return preload("res://party/bounce_aim.gd").query(self,id,rider,origin,raw,shared,camera)
# Nearest rival who can actually be tagged; protected riders are never chosen.
func opponent(id: String,rider: Node3D) -> Node3D:
 var best: Node3D;var nearest:=INF;var riders: Dictionary=party._riders()
 for other: String in party.state.roster:
  if other==id or _teammate(id,other) or party.state.roster[other].get("eliminated",false) or protected(other):continue
  var actor: Node3D=riders.get(other)
  if not is_instance_valid(actor):continue
  var distance:=rider.global_position.distance_squared_to(actor.global_position)
  if distance<nearest:nearest=distance;best=actor
 return best

# ---------------------------------------------------------------------- bots
func bot_goal(id: String,rider: Node3D) -> Vector3:return bots.goal(id,rider)
func bot_combat(id: String,rider: Node3D,dt: float,level: Dictionary) -> Dictionary:return bots.combat(id,rider,dt,level)
