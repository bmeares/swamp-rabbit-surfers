extends RefCounted
# Line-following driver shared by CPU racers and finished riders' victory lap.
# It only produces the ordinary control inputs (move/turn/Hop/Sprint); the ride
# model and the host's progress validation treat them exactly like a human's.
# Harder CPU riders take the rooftop high line, hop the roof steps and gaps,
# pick the short side of a split and save the sprint meter for straights.
const KART=preload("res://party/racing_kart.gd")
const POWER=preload("res://party/racing_power.gd")
const HIGH_LINE_REACH:=4.5     # metres of hop reach a CPU wants before taking a rooftop run
const HANDLING=preload("res://party/racing_handling.gd")
const LOOK:=[0.0,6.0,12.0,20.0,30.0,42.0,56.0]
const STEER_GAIN:=2.1
const EDGE_MARGIN:=1.6
const OFFSET_RATE:=.30
const HOP_HOLD:=.30            # hold a hop this long for its full height (Player._party_jump_hold)
const STEP_CLEAR:=.35          # rise needed above the current floor before the face
const SPRINT_STRAIGHT:=.30     # rad of bend over 50 m that still counts as a straight
const REVERSE_SECONDS:=1.2     # unstick: reverse this long after 2 s pinned
const REVERSE_TURN:=.7         # radians the nose turns toward the open lane while backing off
const NO_PROGRESS_SECONDS:=3.0 # unstick: also reverse after this long without gaining NO_PROGRESS_METRES of course
const NO_PROGRESS_METRES:=1.5  # (wriggling at a face above the stall speed never trips the 2 s stall timer)
const GATE_SPEED:=15.0         # m/s a CPU needs before trying a gated face
const GATE_MARGIN:=1.5         # extra hop reach a CPU wants before trying a gated (no-ramp) face
# pace: fraction of the ride's own top speed; line: racing-line use; margin:
# fraction of available corner grip; high: chance to take a rooftop run / the
# short side of a split; sprint: how cleverly the meter is spent.
const SKILLS:={
 "easy":{"pace":.84,"line":.35,"margin":.84,"high":0.0,"brake":1.0,"sprint":.4},
 "normal":{"pace":.94,"line":.75,"margin":.92,"high":.4,"brake":1.12,"sprint":.75},
 "hard":{"pace":1.0,"line":1.0,"margin":.97,"high":.75,"brake":1.25,"sprint":1.0},
 "victory":{"pace":.70,"line":0.0,"margin":.78,"high":0.0,"brake":1.0,"sprint":0.0}
}

static func skill(level: String) -> Dictionary:return SKILLS.get(level,SKILLS.normal)

## Per-race driver scratch kept in a rider's memory. It is measured in this
## race's stations, so it must not survive into the next race of a series.
const RACE_MEMORY:=["line_cursor","line_offset","roof_seen","street_until","stalled","reverse_left","high_bucket","high","hop_hold","item_since","progress_mark","progress_wait"]
## Stamps `memory` with the round and clears the race scratch when it changes.
static func fresh(memory: Dictionary,round_id: int):
 if int(memory.get("race_round",-1))==round_id:return
 for key: String in RACE_MEMORY:memory.erase(key)
 memory.race_round=round_id

static func curvature(game: RefCounted,station: float) -> float:
 return game.forward_at(station-4.0).signed_angle_to(game.forward_at(station+4.0),Vector3.UP)/8.0

static func bend(game: RefCounted,from: float,to: float) -> float:
 return game.forward_at(from).signed_angle_to(game.forward_at(to),Vector3.UP)

## Lateral target (+ = left of travel): hug the inside of the current bend,
## set up on the outside of the next one.
static func line_offset(game: RefCounted,station: float,amount: float) -> float:
 if amount<=0.0:return 0.0
 var half: float=maxf(0.0,float(game.half_width_at(station))-EDGE_MARGIN-.4)
 var apex:=clampf(bend(game,station-4.0,station+14.0)/.9,-1,1)
 var entry:=clampf(bend(game,station+14.0,station+32.0)/.9,-1,1)
 return clampf((apex-entry*.45)*half*amount,-half,half)

## Fastest speed the bends ahead allow (independent of the ride's top speed, so
## a tick that asks about two top speeds scans the road once).
static func corner_limit(game: RefCounted,rider: Node3D,cursor: float,skill_row: Dictionary) -> float:
 var stats: Dictionary=rider.party_stats
 var lateral: float=HANDLING.grip(float(stats.get("turn",150.0)))*float(stats.get("grip",1.0))*float(skill_row.margin)
 var braking:=maxf(12.0,float(stats.get("accel",18.0))*1.25)*float(skill_row.brake)
 var limit:=INF
 for ahead: float in LOOK:
  var curve:=absf(curvature(game,cursor+ahead))
  var corner:=sqrt(lateral/maxf(curve,.0008))
  limit=minf(limit,sqrt(corner*corner+2.0*braking*maxf(0.0,ahead-6.0)))
 return limit

static func target_speed(game: RefCounted,rider: Node3D,cursor: float,top: float,skill_row: Dictionary) -> float:
 return minf(top,corner_limit(game,rider,cursor,skill_row))

static func travel_yaw(rider: Node3D) -> float:
 var planar:=Vector2(rider.velocity.x,rider.velocity.z)
 return atan2(-planar.x,-planar.y) if planar.length()>3.0 else rider.rotation.y

## Fills `controls` (move_forward/back/left/right, jump, sprint) for one tick.
## `memory` is per-rider scratch; `top` is the ride's current top speed.
static func drive(game: RefCounted,rider: Node3D,cursor: float,skill_row: Dictionary,top: float,controls: Dictionary,memory: Dictionary,dt:=1.0/60.0):
 # Bot think() clears controls before driving: last tick's press lives in
 # _previous_controls (else every hop would be released at once, a minimum tap).
 var before: Variant=rider.get("_previous_controls")
 var held_jump:=float((before if before is Dictionary else controls).get("jump",0.0))>.5
 controls.clear()
 var speed:=absf(float(rider.speed))
 var look:=clampf(5.0+speed*.42,7.0,15.0)
 var station:=cursor+look
 var forward: Vector3=game.forward_at(station)
 # Riders who can't yet hop a gap comfortably (weak hoppers before a Jump
 # stack) keep to the street; the rest take the high line by skill.
 var reach_now: float=POWER.reach(float(rider.party_stats.get("hop_scale",1.0)),int(rider.party_stats.get("hops",1)))
 var high:=_wants_high(cursor,skill_row,memory) and reach_now>=HIGH_LINE_REACH
 # Dropped into a gap (or stalled at a face): finish this run on the street.
 var base_y: float=game.at_distance(cursor).y
 var under: float=game.roof_height(cursor,float(memory.get("line_offset",0.0)))
 var on_run: bool=game.roof_side(cursor)!=0.0
 if not on_run:memory.roof_seen=-INF
 elif under>.2 and rider.global_position.y-base_y>under-.6:memory.roof_seen=cursor
 if high and on_run and rider.global_position.y-base_y<1.0 and float(memory.get("roof_seen",-INF))>-INF and cursor>float(memory.roof_seen)+2.0:
  memory.street_until=cursor+90.0
 # Missed the climb (beside the block at street level): ride the street at once
 # rather than steer into the wall.
 if high and on_run and rider.global_position.y-base_y<1.0 and under>2.0:memory.street_until=cursor+90.0
 if cursor<float(memory.get("street_until",-INF)):high=false
 # Gated roofs (no ramp) only for riders whose Jump stacks can reach them.
 # CPU riders want a comfortable margin before they try a gated face.
 # A gated face is only tried at speed (a standing hop bounces off the wall).
 if high and rider.global_position.y-base_y<1.0 and not (game.can_reach_roof(rider,station+14.0,GATE_MARGIN) and game.can_reach_roof(rider,station+28.0,GATE_MARGIN)):high=false
 if high and rider.global_position.y-base_y<1.0 and speed<GATE_SPEED and not (game.can_reach_roof(rider,station+14.0,INF) and game.can_reach_roof(rider,station+28.0,INF)):high=false
 if speed<3.0:memory.stalled=float(memory.get("stalled",0.0))+dt
 else:memory.stalled=0.0
 if float(memory.get("stalled",0.0))>1.0:memory.street_until=cursor+60.0
 # Moving but getting nowhere (sliding to and fro along a face): same way out.
 if cursor>float(memory.get("progress_mark",-INF))+NO_PROGRESS_METRES:memory.progress_mark=cursor;memory.progress_wait=0.0
 else:memory.progress_wait=float(memory.get("progress_wait",0.0))+dt
 if float(memory.progress_wait)>NO_PROGRESS_SECONDS:
  memory.stalled=2.1;memory.progress_wait=-REVERSE_SECONDS
 # Pinned against a face for 2 s: back off at an angle, then go again.
 if float(memory.get("stalled",0.0))>2.0:
  memory.reverse_left=REVERSE_SECONDS;memory.stalled=0.0;memory.street_until=cursor+90.0;memory.line_offset=0.0
 if float(memory.get("reverse_left",0.0))>0.0:
  memory.reverse_left=float(memory.reverse_left)-dt
  controls.clear();controls.move_back=1.0
  # Back off turning the nose toward the open street lane (away from a face).
  var heading_now: Vector3=game.forward_at(cursor)
  var open_lane: Vector2=game.lane_window(cursor+20.0,false)
  var offset_now: float=(rider.global_position-game.at_distance(cursor)).dot(Vector3.UP.cross(heading_now))
  var toward:=signf((open_lane.x+open_lane.y)*.5-offset_now)
  var away:=wrapf(atan2(-heading_now.x,-heading_now.z)+toward*REVERSE_TURN-rider.rotation.y,-PI,PI)
  if away<0.0:controls.move_left=1.0
  else:controls.move_right=1.0
  return
 # The line moves across the road at most OFFSET_RATE metres per metre ridden,
 # inside the lane this rider has chosen (street, roof, split side).
 var window: Vector2=game.lane_window(station,high)
 # Look far enough ahead to cross the road before a run this rider won't climb
 # (a gated face stands across half the road).
 for ahead: float in [14.0,maxf(26.0,speed*1.4)]:
  var ahead_window: Vector2=game.lane_window(station+ahead,high)
  if ahead_window.y-ahead_window.x<window.y-window.x:window=ahead_window
 var wanted:=clampf(line_offset(game,station,float(skill_row.line)),window.x,window.y)
 var travelled:=clampf(cursor-float(memory.get("line_cursor",cursor)),0.0,5.0)
 memory.line_cursor=cursor
 var line:=move_toward(float(memory.get("line_offset",0.0)),wanted,OFFSET_RATE*travelled+.02)
 line=clampf(line,window.x,window.y)
 memory.line_offset=line
 var goal: Vector3=game.at_distance(station)+Vector3.UP.cross(forward)*line
 var delta:=goal-rider.global_position
 var desired:=atan2(-delta.x,-delta.z)
 var error:=wrapf(desired-travel_yaw(rider),-PI,PI)
 var steer:=clampf(error*STEER_GAIN,-1,1)
 var sprint_mult:=float(rider.party_stats.get("sprint_mult",KART.SPRINT_MULT))
 var bends:=corner_limit(game,rider,cursor,skill_row)
 var want:=minf(top*float(skill_row.pace),bends)
 var throttle:=1.0
 if speed>want+.8 or (absf(error)>.85 and speed>5.0):throttle=-.7
 elif speed>want:throttle=.0
 # Sprint on a straight with room to use it (better CPU riders wait for one).
 var kart: RefCounted=rider.get("race_kart")
 if float(skill_row.sprint)>0.0 and kart!=null and throttle>0.0:
  var straight:=absf(bend(game,cursor,cursor+50.0))<SPRINT_STRAIGHT/float(skill_row.sprint)
  var room:=minf(top*sprint_mult,bends)>top*1.05
  if room and (straight or bool(kart.sprinting)):controls.sprint=1.0
 _hops(game,rider,cursor,line,speed,controls,memory,held_jump,dt)
 controls.move_forward=maxf(throttle,0.0);controls.move_back=maxf(-throttle,0.0)
 controls.move_left=maxf(steer,0.0);controls.move_right=maxf(-steer,0.0)

## Decide once per stretch of course whether this rider goes high.
static func _wants_high(cursor: float,skill_row: Dictionary,memory: Dictionary) -> bool:
 var chance:=float(skill_row.high)
 if chance<=0.0:return false
 if chance>=1.0:return true
 var bucket:=floori(cursor/120.0)
 if int(memory.get("high_bucket",-1))!=bucket:
  memory.high_bucket=bucket
  memory.high=fposmod(float(bucket)*.618+float(memory.get("seed",0.0)),1.0)<chance
 return bool(memory.get("high",false))

## Rooftop hops: jump at a step-up face, air-hop until high enough, and leap
## the gap at a roof's edge. Holds each hop long enough for its full height.
static func _hops(game: RefCounted,rider: Node3D,cursor: float,line: float,speed: float,controls: Dictionary,memory: Dictionary,held: bool,dt: float):
 var hold:=float(memory.get("hop_hold",0.0))
 if held and hold>0.0:
  memory.hop_hold=hold-dt;controls.jump=1.0;return
 memory.hop_hold=0.0
 if held:return # release for one tick so the next press registers
 var base: Vector3=game.at_distance(cursor)
 var above:=rider.global_position.y-base.y
 var here: float=game.roof_height(cursor,line)
 var reach:=maxf(5.0,speed*2.1)
 # Faces only: a ramp's gentle rise never needs a hop.
 var rise:=0.0;var previous:=here;var step:=1.5;var face_at:=INF
 while step<=reach:
  var h: float=game.roof_height(cursor+step,line)
  if h-previous>.6:
   rise=maxf(rise,h);face_at=minf(face_at,step)
  previous=h;step+=1.5
 var grounded: bool=rider.grounded() if rider.has_method("grounded") else true
 var need:=rise>above+STEP_CLEAR
 # At a roof edge with another roof within jumping range: leap the gap.
 var edge:=here>.5 and float(game.roof_height(cursor+maxf(2.5,speed*.2),line))<.5 and rise>.5
 # Time the take-off ~0.5 s before the face, hold it for full height, then
 # air-hop as the first hop fades (or at once if the face is very close).
 var time_to_face:=face_at/maxf(speed,1.0)
 # Taller faces need an earlier take-off to fit the air hops in.
 # A gated 9.5 m face takes ~1.6 s of hops at speed, so tall rises add lead.
 var take_off:=clampf(.3+.09*(rise-above)+.14*maxf(0.0,rise-above-6.0),.55,2.0)
 if grounded and ((need and time_to_face<take_off) or edge):
  controls.jump=1.0;memory.hop_hold=HOP_HOLD;return
 var urgent: bool=time_to_face<.25 and rider.velocity.y<5.0
 if not grounded and need and (rider.velocity.y<2.5 or urgent) and int(rider.air_hops_used)<int(rider.air_hops_max):
  controls.jump=1.0;memory.hop_hold=HOP_HOLD
