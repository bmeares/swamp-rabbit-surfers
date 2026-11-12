extends RefCounted
# Greenville Cup ride model. Pure state + static steps: no scene access, so a
# headless check can drive it without a world. Player._drive feeds it the
# owner's inputs and writes `planar` into the ordinary CharacterBody velocity
# before move_and_slide; the host still validates the resulting motion.
#
# Heading is the body yaw (rotation.y; forward = -Z). Velocity is separate, so a
# slip angle gives weight and slide. Steer > 0 turns left, as Player's input.
# The feel target is a maxed-out Story rider: a held Sprint meter (Reedy Rides
# sprint), momentum-keeping landings, real air control and fences you scrape
# along rather than stop at. Power stacks (racing_power.gd) scale the inputs.
const ROLLING=preload("res://player/rolling.gd")
const HANDLING=preload("res://party/racing_handling.gd")

# Steering ramp, identical for keys, stick and touch: a tap gives a partial turn,
# press and release ramp alike, so feathered keys average like a stick.
const STEER_IN:=11.0
const STEER_OUT:=11.0 # symmetric, so tapped keys average to the same line as a held stick
# Grip. Lateral slip decays toward the heading; most of its energy is redirected
# forward (SCRUB_KEEP), so cornering has weight without killing speed.
const GRIP_K:=11.0
const SLIDE_K:=3.0
const SLIDE_ANGLE:=.40
const SCRUB_KEEP:=.80
const COUNTER_GAIN:=1.5
const LAND_ALIGN:=.80
const BANK_GRIP:=2.4
# Air: the heading turns at AIR_TURN of the ground rate and the travel line
# follows it at stats.air rad/s (boards and BMX steer best in the air).
const AIR_TURN:=.85
const AIR_STEER:=1.4
# Sprint (held Sprint button): a meter in seconds, refilled when not sprinting.
const SPRINT_MULT:=1.22          # x top speed at sprint tier 0 (+ racing_power adds)
const SPRINT_ACCEL:=14.0
const SPRINT_SECONDS:=2.2        # meter capacity at tier 0 (x stats.sprint_capacity)
const SPRINT_REFILL:=.20         # meter fraction per second (x stats.sprint_refill)
const SPRINT_MIN:=.12            # fraction needed to (re)start a sprint
const SPRINT_RESUME:=.35         # after emptying it, held Sprint resumes only past this
# Slopes: soapbox-style rides keep more of a downhill's gravity.
const DOWNHILL_EXTRA:=4.0        # m/s² per unit of stats.downhill-1 on a 10% grade scale
# Hard ceiling for any ride (the host bounds tracked motion at MAX_TRACK_SPEED).
const SPEED_CAP:=40.0
# Fence contact: scrape and deflect along the wall instead of a dead stop.
const SCRAPE_KEEP_GLANCE:=.94
const SCRAPE_KEEP_HEAD_ON:=.40
const SCRAPE_BOUNCE:=.22
const SCRAPE_DEFLECT:=.55
# Start: holding throttle into GO for ROCKET_HOLD.x..y seconds is a rocket start;
# a press just after GO is a small one; holding much earlier stalls briefly.
const ROCKET_HOLD:=Vector2(.05,.65)
const ROCKET_LATE:=.14
const STALL_HOLD:=1.25
const STALL_SECONDS:=.65
const TURBO_SECONDS:=[0.0,.70,1.25]
const TURBO_KICK:=[0.0,2.2,3.6]
const TURBO_TOP:=.22
const TURBO_ACCEL:=18.0
const ROCKET_TIER:=2
const LATE_TIER:=1
# Replicated presentation code in Player.motion_hint.y (grounded is 0/1; the
# code adds code*HINT_STEP < .5 so every `motion_hint.y > .5` reader is intact).
const HINT_STEP:=.06
const HINT_SPRINT:=1
const HINT_TURBO:=2

var planar:=Vector2.ZERO        # world XZ velocity, m/s
var steer:=0.0                  # ramped steer, -1..1
var sprint:=1.0                 # sprint meter 0..1
var sprinting:=false
var exhausted:=false            # emptied: release Sprint (or refill a third) before the next burst
var turbo:=0.0                  # seconds of start turbo left
var stall:=0.0
var grounded:=true
var slip:=0.0                   # signed slip angle, rad (+ = travelling right of heading)
var scrape:=0.0                 # last wall impact speed, m/s (presentation)
var start_hold:=0.0
var locked_before:=true
var released_tier:=0            # tier of the most recent turbo (presentation)
var release_seq:=0
var boosts:=0
var scrapes:=0
var sprint_time:=0.0
var expect:=Vector2.INF         # velocity the owner body was left with (detects rescues/knocks)
var round_id:=-1                # a new round always starts from a clean ride

func reset():
 planar=Vector2.ZERO;steer=0.0;turbo=0.0;stall=0.0;slip=0.0;scrape=0.0;start_hold=0.0;locked_before=true;sprint=1.0;sprinting=false;exhausted=false;expect=Vector2.INF

## Fastest planar speed step() can hold for these inputs; the host sizes its
## per-rider bound from it. ROLLING's soft ceiling lets a descent run 10%
## (cycles) or 22% (boards, skates) over the limit before it is pulled back.
static func ceiling(top: float,cruise: float,sprint_mult: float,mode: String,with_turbo: bool) -> float:
 var limit:=top*sprint_mult
 if with_turbo:limit=maxf(limit,cruise)*(1.0+TURBO_TOP)
 return minf(limit*(1.10 if mode in ROLLING.CYCLES else 1.22),SPEED_CAP)

static func forward_of(yaw: float) -> Vector2: return Vector2(-sin(yaw),-cos(yaw))
static func right_of(yaw: float) -> Vector2: return Vector2(cos(yaw),-sin(yaw))

static func ramp(current: float,target: float,dt: float) -> float:
 var building:=absf(target)>absf(current) and target*current>=0
 return move_toward(current,clampf(target,-1,1),(STEER_IN if building else STEER_OUT)*dt)

## While Party controls are locked (countdown), count how long throttle is held.
func hold_start(throttle: float,dt: float):
 start_hold=start_hold+dt if throttle>.5 else 0.0
 locked_before=true;planar=Vector2.ZERO;turbo=0.0;stall=0.0;expect=Vector2.INF;sprint=1.0;sprinting=false;exhausted=false

## First unlocked tick: resolve the start. Returns "rocket", "stall", "pending" or "".
func resolve_start(throttle: float) -> String:
 if not locked_before:return ""
 var hold:=start_hold;locked_before=false;start_hold=0.0
 if hold>=STALL_HOLD:stall=STALL_SECONDS;return "stall"
 if hold>=ROCKET_HOLD.x and hold<=ROCKET_HOLD.y:_turbo(ROCKET_TIER);return "rocket"
 if throttle>.5 and hold<ROCKET_HOLD.x:start_hold=-ROCKET_LATE;return "pending"
 return ""

## A throttle press inside the short window after GO earns the small start.
func late_start(throttle: float,dt: float) -> bool:
 if start_hold>=0.0:return false
 start_hold=minf(0.0,start_hold+dt)
 if throttle>.5:
  start_hold=0.0;_turbo(LATE_TIER);return true
 return false

func _turbo(tier: int):
 tier=clampi(tier,1,2)
 turbo=maxf(turbo,TURBO_SECONDS[tier])
 var forward:=planar.length()
 planar=planar.normalized()*(forward+TURBO_KICK[tier]) if forward>.5 else planar
 released_tier=tier;release_seq+=1;boosts+=1

## Sprint meter: held Sprint while moving forward spends it for a higher ceiling.
func _sprint_step(sprint_held: bool,throttle: float,along: float,stats: Dictionary,dt: float) -> bool:
 var capacity:=SPRINT_SECONDS*float(stats.get("sprint_capacity",1.0))
 var wants:=sprint_held and throttle>.1 and along>2.0 and stall<=0.0
 if exhausted and (not sprint_held or sprint>=SPRINT_RESUME):exhausted=false
 if wants and not exhausted and (sprinting or sprint>=SPRINT_MIN) and sprint>0.0:
  sprinting=true;sprint=maxf(0.0,sprint-dt/maxf(.5,capacity));sprint_time+=dt
  if sprint<=0.0:exhausted=true
 else:
  sprinting=false;sprint=minf(1.0,sprint+SPRINT_REFILL*float(stats.get("sprint_refill",1.0))*dt)
 return sprinting

## One owner physics tick. `stats` is the racing party_stats (speed/accel/turn,
## air, sprint_mult...); `top`/`accel` already include items. Returns the yaw change.
func step(yaw: float,throttle: float,steer_input: float,sprint_held: bool,on_floor: bool,top: float,accel: float,stats: Dictionary,normal: Vector3,mode: String,dt: float) -> float:
 if dt<=0.0:return 0.0
 var landed:=on_floor and not grounded
 grounded=on_floor
 steer=ramp(steer,steer_input,dt)
 if stall>0.0:stall=maxf(0.0,stall-dt);throttle=minf(throttle,0.0)
 var forward:=forward_of(yaw);var right:=right_of(yaw)
 var along:=planar.dot(forward);var lateral:=planar.dot(right)
 var turn_degrees:=float(stats.get("turn",150.0))
 var bank:=Vector2(normal.x,normal.z).dot(right)
 var banked:=1.0+BANK_GRIP*maxf(0.0,-bank*signf(steer)) if on_floor else 1.0
 var yaw_rate:=HANDLING.turn_rate(turn_degrees,along,throttle,true)*steer*banked*float(stats.get("grip",1.0))
 if not on_floor:yaw_rate=HANDLING.turn_rate(turn_degrees,maxf(along,8.0),throttle,true)*steer*AIR_TURN*clampf(float(stats.get("air",AIR_STEER))/AIR_STEER,.7,1.8)
 elif absf(slip)>.10 and steer*lateral<0.0:yaw_rate*=COUNTER_GAIN
 var turn:=yaw_rate*dt
 yaw+=turn
 forward=forward_of(yaw);right=right_of(yaw)
 along=planar.dot(forward);lateral=planar.dot(right)
 if landed and absf(atan2(lateral,maxf(absf(along),.01)))<LAND_ALIGN and along>0.0:
  # Landing square-ish keeps the whole carried speed on the new heading.
  along=planar.length();lateral=0.0
 var sprint_on:=_sprint_step(sprint_held,throttle,along,stats,dt)
 if on_floor:
  var limit:=top
  var push:=accel;var input:=throttle
  if sprint_on:limit*=float(stats.get("sprint_mult",SPRINT_MULT));push+=SPRINT_ACCEL;input=maxf(input,1.0)
  if turbo>0.0:
   limit=maxf(limit,float(stats.get("speed",top)))*(1.0+TURBO_TOP);push+=TURBO_ACCEL;input=maxf(input,1.0)
  along=ROLLING.step(along,input,limit,push,normal,Vector3(forward.x,0,forward.y),dt,mode)
  # Downhill riders (soapbox, longboard) keep extra of the slope's pull.
  var downhill:=float(stats.get("downhill",1.0))-1.0
  if downhill>0.0 and normal.y>.45:
   var grade:=Vector2(normal.x,normal.z).dot(forward)
   if grade>.01:along+=grade*DOWNHILL_EXTRA*10.0*downhill*dt
  var speed:=Vector2(along,lateral).length()
  var k:=SLIDE_K if absf(slip)>SLIDE_ANGLE else GRIP_K
  if absf(slip)>.10 and steer*lateral<0.0:k*=1.6
  var new_lateral:=lateral*exp(-k*dt)
  # Redirect most of the scrubbed slip into the heading instead of losing it.
  var kept_speed:=lerpf(sqrt(maxf(0.0,along*along+new_lateral*new_lateral)),speed,SCRUB_KEEP)
  if absf(along)>.05:along=signf(along)*sqrt(maxf(0.0,kept_speed*kept_speed-new_lateral*new_lateral))
  lateral=new_lateral
  lateral+=Vector2(normal.x,normal.z).dot(right)*9.8*.35*dt
 else:
  # Air control: the travel line swings toward the heading, keeping its speed.
  var air:=float(stats.get("air",AIR_STEER))
  var travel:=atan2(lateral,maxf(absf(along),.01))
  var swing:=clampf(travel,-air*dt,air*dt)
  var speed_air:=Vector2(along,lateral).length()
  var angle:=travel-swing
  if along>0.0:along=cos(angle)*speed_air;lateral=sin(angle)*speed_air
  if turbo>0.0 or sprint_on:along+=TURBO_ACCEL*.25*dt
 turbo=maxf(0.0,turbo-dt)
 planar=forward*along+right*lateral
 if planar.length()>SPEED_CAP:planar=planar.normalized()*SPEED_CAP
 slip=atan2(lateral,maxf(absf(along),1.0))
 return turn

## Fence contact after move_and_slide: `before` is the intended planar velocity,
## `wall` the collision normal (XZ). Boards wall-ride (keep more). Returns a yaw nudge.
func scrape_wall(before: Vector2,wall: Vector2,yaw: float,wall_ride:=1.0) -> float:
 if wall.length_squared()<.0001:return 0.0
 wall=wall.normalized()
 var speed:=before.length();var into:=-before.dot(wall)
 if speed<.5 or into<=.2:return 0.0
 var incidence:=clampf(into/speed,0,1)
 var tangent:=before+wall*into
 if tangent.length_squared()<.0004:
  var heading:=forward_of(yaw)
  tangent=Vector2(-wall.y,wall.x)
  if tangent.dot(heading)<0:tangent=-tangent
 tangent=tangent.normalized()
 var keep:=lerpf(SCRAPE_KEEP_GLANCE,SCRAPE_KEEP_HEAD_ON,incidence*incidence)
 keep=minf(.98,keep+(1.0-keep)*clampf(wall_ride-1.0,0,1)*(1.0-incidence))
 planar=tangent*speed*keep+wall*minf(into*SCRAPE_BOUNCE,3.0)
 scrape=into;scrapes+=1
 # Nudge the nose toward the wall line so the rider continues along the fence.
 var heading:=forward_of(yaw)
 var away:=heading.angle_to(tangent)
 return clampf(away,-PI*.5,PI*.5)*SCRAPE_DEFLECT*incidence

## Presentation code for Player.motion_hint.y (see HINT_STEP).
func hint_code() -> int:
 return HINT_TURBO if turbo>0.0 else HINT_SPRINT if sprinting else 0

static func code_of(hint_y: float) -> int:
 return clampi(roundi((hint_y-(1.0 if hint_y>.5 else 0.0))/HINT_STEP),0,HINT_TURBO)
