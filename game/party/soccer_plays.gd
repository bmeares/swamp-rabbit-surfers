extends RefCounted
# Unity Park Soccer rules added in b93, host-authoritative and owned by the
# soccer module: the slide tackle (Dive into whoever is on the ball), golden-goal
# overtime on a tied whistle, CPU tackling and CPU diving saves. Every result is
# a state counter (`tackle_seq`, `save_seq`, `overtime_seq`) that each peer's
# soccer_fx.gd presents; nothing here draws or plays audio.
const TACKLE_WINDOW:=.75        # s after a Dive starts in which contact counts
const TACKLE_REACH:=1.75        # m between diver and target capsules
const CARRIER_RADIUS:=3.1       # m: only a rider this close to the ball can be tackled
const TACKLE_PUSH:=8.5          # ragdoll push on the tackled rider
const TACKLE_BALL_SPEED:=7.5    # loose-ball pop along the dive
const TACKLE_BALL_LIFT:=3.2
const TACKLE_GRACE:=1.6         # tackled rider cannot be tackled again for this long
const DIVE_COOLDOWN:=1.6        # competition.gd generic dive cooldown (dive_ready)
const OVERTIME_SECONDS:=60.0    # golden goal cap; a tie that survives it stands
const OVERTIME_KICKOFF:=1.2
const BOT_TACKLE_RANGE:=3.4
const BOT_TACKLE_THINK:=5.0     # s between one CPU's tackle attempts
const KEEPER_REACH_LINE:=6.0    # m from its goal line a CPU must stand to attempt a diving save
const KEEPER_DIVE_RANGE:=9.0    # m from the goal line at which a CPU commits to a save
const KEEPER_MIN_SHOT:=9.0      # m/s toward goal before the keeper reads it as a shot
const COVER_ZONE:=.65           # third CPU covers while the ball is within this share of the half length
const COVER_DEPTH:=.43          # cover spot, as a share of the half length toward its own goal
const SAVE_ZONE:=13.0           # m from a rider's own goal line in which a diving parry counts as a save
const RUSH_SECONDS:=3.0         # comeback: the conceding team's kickoff sprint after the hold
const RUSH_SPEED:=1.3           # walking speed multiplier during the rush (6.6 -> 8.6 m/s)
const MAX_EVENT_COUNTER:=1000000000
var _game: WeakRef
var game: RefCounted:
 get:return _game.get_ref()
var party: Node
var _bot_think: Dictionary={}
func _init(owner: RefCounted):_game=weakref(owner);party=owner.party

func reset():_bot_think.clear()

func _bump(state: Dictionary,key: String):state[key]=mini(MAX_EVENT_COUNTER,int(state.get(key,0))+1)

# Seconds since this rider's current Dive began, from the host's own cooldown
# stamp (works for bots, couch seats and guests alike), or INF if not diving.
func dive_age(row: Dictionary) -> float:
 var ready:=float(row.get("dive_ready",-99))
 var age:=float(party._clock)-(ready-DIVE_COOLDOWN)
 return age if age>=0 and age<=DIVE_COOLDOWN else INF

func carrier(riders: Dictionary,ball: Vector3) -> String:
 var best:="";var nearest:=CARRIER_RADIUS
 for id: String in party.state.roster:
  var rider: Node3D=riders.get(id)
  if not is_instance_valid(rider):continue
  var gap:=Vector2(rider.global_position.x-ball.x,rider.global_position.z-ball.z).length()
  if gap<nearest:nearest=gap;best=id
 return best

func tackle_tick(riders: Dictionary):
 var body: RigidBody3D=game.soccer_body()
 if not is_instance_valid(body) or not body.global_position.is_finite():return
 var ball:=body.global_position;var now:=float(party.state.elapsed)
 for id: String in party.state.roster:
  var row: Dictionary=party.state.roster[id];var diver: Node3D=riders.get(id)
  if not is_instance_valid(diver) or float(diver.get("_dive_t"))<=0 or dive_age(row)>TACKLE_WINDOW or float(row.get("tackle_used",-99))==float(row.get("dive_ready",-1)):continue
  for other: String in party.state.roster:
   if other==id or game.team_of(other)==game.team_of(id):continue
   var target: Node3D=riders.get(other);var victim: Dictionary=party.state.roster[other]
   if not is_instance_valid(target) or float(victim.get("tackle_grace",0))>now:continue
   var gap:=diver.global_position.distance_to(target.global_position)
   var on_ball:=Vector2(target.global_position.x-ball.x,target.global_position.z-ball.z).length()<CARRIER_RADIUS
   if gap>TACKLE_REACH or not on_ball:continue
   _tackle(id,other,diver,target,body)
   break

func _tackle(id: String,other: String,diver: Node3D,target: Node3D,body: RigidBody3D):
 var row: Dictionary=party.state.roster[id];var victim: Dictionary=party.state.roster[other]
 var now:=float(party.state.elapsed)
 row.tackle_used=float(row.get("dive_ready",-1));row.tackles=int(row.get("tackles",0))+1
 victim.tackle_grace=now+TACKLE_GRACE;victim.tackled=int(victim.get("tackled",0))+1
 victim.kick_charging_at=-1.0;victim.kick_pending=false
 var along:=Vector2(target.global_position.x-diver.global_position.x,target.global_position.z-diver.global_position.z)
 if along.length_squared()<.01:along=Vector2(-diver.global_basis.z.x,-diver.global_basis.z.z)
 along=along.normalized()
 party._effect(other,"bonk",Vector3.ZERO,along*TACKLE_PUSH)
 # The ball squirts loose past the tackled rider, never straight back to them.
 var velocity:=Vector3(along.x*TACKLE_BALL_SPEED,TACKLE_BALL_LIFT,along.y*TACKLE_BALL_SPEED)
 game.toys().impulse_prop(game.BALL_ID,(velocity-body.linear_velocity)*body.mass)
 var state: Dictionary=party.state.team_game
 # The tackle breaks any pass/assist chain; touch credit stays proximity-based.
 state.last_kicker="";state.assist_by=""
 _bump(state,"tackle_seq");state.tackle_at=[target.global_position.x,target.global_position.y+1.4,target.global_position.z]
 state.tackle_team=game.team_of(id);state.tackle_by=id
 if party.has_method("record_fun"):party.record_fun(id,"prop_hit",1)

# Golden goal: a tied whistle keeps the round alive until the next goal.
# Called from tick after the hub has already counted the clock down.
# Comeback: whoever just conceded sprints into the kickoff (state.row.rush_until),
# so the team behind usually wins the restart. Visible as a RUSH! pop.
func kickoff_rush(team: int,hold: float):
 var until:=float(party.state.elapsed)+hold+RUSH_SECONDS
 for id: String in party.state.roster:
  if game.team_of(id)==team:party.state.roster[id].rush_until=until
 var state: Dictionary=party.state.team_game;state.rush_team=team;_bump(state,"rush_seq")

static func speed_for(row: Dictionary,base: float,now: float) -> float:
 return base*RUSH_SPEED if float(row.get("rush_until",-1))>now else base

## Hub overtime hook (the round clock reached zero): a tied match plays golden goal.
## Returns the seconds to keep playing, or 0 to let the round end.
func overtime() -> float:
 var state: Dictionary=party.state.team_game
 if bool(party.state.config.get("warmup",false)) or bool(state.get("overtime",false)):return 0.0
 var scores: Array=state.scores
 if int(scores[0])!=int(scores[1]):return 0.0
 state.overtime=true;_bump(state,"overtime_seq")
 game._restart(OVERTIME_KICKOFF,"Golden goal")
 var riders: Dictionary=party._riders()
 for id in party.state.roster:
  if is_instance_valid(riders.get(id)):party._effect(id,"rescue",game.spawn(id,0),Vector2.ZERO)
 return OVERTIME_SECONDS

func decided() -> bool:
 var state: Dictionary=party.state.get("team_game",{})
 if not bool(state.get("overtime",false)):return false
 var scores: Array=state.get("scores",[0,0])
 return int(scores[0])!=int(scores[1])

# CPU defence. Returns a goal position when the rider should keep goal or a
# tackle was attempted, otherwise Vector3.INF to keep ordinary play.
func bot_defend(id: String,rider: Node3D,ball: Vector3,mates: Array) -> Vector3:
 var riders: Dictionary=party._riders();var now:=float(party._clock)
 var holder:=carrier(riders,ball)
 # CPUs tackle to defend: only against a carrier in their own half.
 if holder!="" and game.team_of(holder)!=game.team_of(id) and now>=float(_bot_think.get(id,0)) and own_half(id,ball):
  var target: Node3D=riders.get(holder)
  # Commit only when losing the race to the ball, so CPUs still play it first.
  var mine:=Vector2(rider.global_position.x-ball.x,rider.global_position.z-ball.z).length()
  var theirs:=Vector2(target.global_position.x-ball.x,target.global_position.z-ball.z).length() if is_instance_valid(target) else INF
  if is_instance_valid(target) and mine>theirs+.4 and rider.global_position.distance_to(target.global_position)<BOT_TACKLE_RANGE and float(rider.get("knock_t"))<=0:
   _bot_think[id]=now+BOT_TACKLE_THINK
   var lead: Vector3=target.global_position+target.velocity*.12-rider.global_position
   rider.rotation.y=atan2(-lead.x,-lead.z)
   party._action(id,"dive")
 # Any rider near its own goal may dive at a shot it can reach (CPU save).
 shot_dive(id,rider,ball)
 # The third of three covers between ball and goal while play is central
 # (the pre-b93 shape, which kept scoring alive), never parking in the net.
 if mates.size()>=3 and mates.find(id)>=2 and absf(ball.x-game.center().x)<game.HALF_LENGTH*COVER_ZONE:
  var side:=-1.0 if game.team_of(id)==0 else 1.0
  return game.floor_at(game.center()+Vector2(side*game.HALF_LENGTH*COVER_DEPTH,clampf(ball.z-game.center().y,-9,9)))
 return Vector3.INF

# Dive across a fast shot's predicted crossing when this rider stands near it.
func shot_dive(id: String,rider: Node3D,ball: Vector3) -> bool:
 if not now_ok(id) or float(rider.get("knock_t"))>0 or float(rider.get("_dive_t"))>0:return false
 var side:=-1.0 if game.team_of(id)==0 else 1.0
 var line: float=game.center().x+side*game.HALF_LENGTH
 var body: RigidBody3D=game.soccer_body()
 if not is_instance_valid(body) or absf(rider.global_position.x-line)>KEEPER_REACH_LINE:return false
 var velocity: Vector3=body.linear_velocity;var toward:=velocity.x*side
 if toward<KEEPER_MIN_SHOT or absf(ball.x-line)>KEEPER_DIVE_RANGE:return false
 var travel: float=absf(line-ball.x)/maxf(toward,.1)
 var cross: float=ball.z+velocity.z*travel-game.center().y
 if absf(cross)>game.GOAL_HALF_WIDTH+.6:return false
 var keeper: Vector2=Vector2(rider.global_position.x,rider.global_position.z)
 var block: Vector2=Vector2(line-side*.9,game.center().y+clampf(cross,-game.GOAL_HALF_WIDTH,game.GOAL_HALF_WIDTH))
 if keeper.distance_to(block)>4.2:return false
 var lead: Vector2=block-keeper
 if lead.length_squared()>.04:rider.rotation.y=atan2(-lead.x,-lead.y)
 _bot_think[id]=float(party._clock)+BOT_TACKLE_THINK;party._action(id,"dive")
 return true

func own_half(id: String,at: Vector3) -> bool:
 return (at.x-game.center().x)*(-1.0 if game.team_of(id)==0 else 1.0)>0

func in_save_zone(id: String,at: Vector3) -> bool:
 var side:=-1.0 if game.team_of(id)==0 else 1.0
 return (at.x-(game.center().x+side*game.HALF_LENGTH))*side> -SAVE_ZONE

func now_ok(id: String) -> bool:return float(party._clock)>=float(_bot_think.get(id,0))
