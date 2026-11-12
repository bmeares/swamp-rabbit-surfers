extends RefCounted
# Bounce Bump rules added in b93 (host-authoritative; arcade_games.gd hooks in):
#  * STOMP: Dive onto a trampoline and its membrane bucks every rival standing
#    or bouncing low on it outward (+1 each). They stay credited to the stomper
#    for the ordinary ring-out bonus.
#  * FINAL STRETCH: the last FINAL_SECONDS score double, so a trailing team
#    always has a real way back.
# Results are counters in state.arcade (stomp_seq, final_seq) that every peer
# presents through bounce_impact.gd; no drawing or audio here.
const DIVE_COOLDOWN:=1.6       # competition.gd generic dive cooldown (dive_ready)
const STOMP_WINDOW:=1.1        # s after a Dive starts that a landing still slams (shorter than the cooldown)
const STOMP_REACH:=1.2         # m beyond the pad rim that still feels the slam
const STOMP_HEIGHT:=2.6        # m above the membrane a rival can be and still be bucked
const STOMP_PUSH:=12.0         # party_bump push (player clamps at 12)
const STOMP_LIFT:="8.0"        # party_bump lift (player clamps at 8)
const STOMP_BOUNCE:="21.5"     # the stomper's own power rebound (ordinary: 16.5 / 19.0)
const STOMP_MAX_SCORE:=2       # points from one slam, however crowded the pad
const FINAL_SECONDS:=20.0
const BOT_STOMP_MIN:=1.2       # m above a pad before a CPU commits to a slam
const BOT_STOMP_MAX:=6.0
const MAX_EVENT_COUNTER:=1000000000
var _game: WeakRef
var game: RefCounted:
 get:return _game.get_ref()
var party: Node
func _init(owner: RefCounted):_game=weakref(owner);party=owner.party

func _bump(state: Dictionary,key: String):state[key]=mini(MAX_EVENT_COUNTER,int(state.get(key,0))+1)

func dive_age(row: Dictionary) -> float:
 var age:=float(party._clock)-(float(row.get("dive_ready",-99))-DIVE_COOLDOWN)
 return age if age>=0 and age<=DIVE_COOLDOWN else INF

func final_stretch() -> bool:
 return party.state.get("phase","")=="playing" and not bool(party.state.get("config",{}).get("warmup",false)) and float(party.state.get("remaining",999))<=FINAL_SECONDS

func multiplier() -> int:return 2 if final_stretch() else 1

# Announce the double-points stretch once per round.
func tick():
 var state: Dictionary=party.state.arcade
 if final_stretch() and not bool(state.get("final_on",false)):
  state.final_on=true;_bump(state,"final_seq")

# Called by the pad-landing check. Returns the rebound strength for the
# stomper ("" keeps the ordinary bounce).
func landing(id: String,pad: int,riders: Dictionary) -> String:
 var row: Dictionary=party.state.roster[id];var rider: Node3D=riders.get(id)
 # A stomp needs a dive that is still active, not merely a dive cooldown: the host's
 # accepted-dive stamp within STOMP_WINDOW (< cooldown), and for bodies this peer
 # simulates (host seats, CPUs) a live dive timer. Guest replicas carry no timer.
 var live: bool=not rider.is_multiplayer_authority() or float(rider.get("_dive_t"))>0
 if not is_instance_valid(rider) or not live or float(rider.get("knock_t"))>0 or dive_age(row)>STOMP_WINDOW or float(row.get("stomp_used",-99))==float(row.get("dive_ready",-1)):return ""
 row.stomp_used=float(row.get("dive_ready",-1))
 var at: Vector3=game.pads[pad].at;var reach: float=float(game.pads[pad].radius)+STOMP_REACH
 var now:=float(party.state.elapsed);var scored:=0;var bucked:=0
 for other: String in party.state.roster:
  if other==id or game._teammate(id,other):continue
  var target: Node3D=riders.get(other);var victim: Dictionary=party.state.roster[other]
  if not is_instance_valid(target) or float(victim.get("shield",0))>.5 or bool(victim.get("eliminated",false)):continue
  var offset:=Vector2(target.global_position.x-at.x,target.global_position.z-at.z)
  var height:=target.global_position.y-at.y
  if offset.length()>reach or height< -.6 or height>STOMP_HEIGHT:continue
  var away:=offset.normalized() if offset.length_squared()>.04 else Vector2.from_angle(float(bucked)*2.4)
  party._effect(other,"bounce_bump",Vector3.ZERO,away*STOMP_PUSH,STOMP_LIFT)
  victim.shield=maxf(float(victim.get("shield",0)),.38);victim.bounce_last_hit=id;victim.bounce_last_hit_at=now
  victim.bump_seq=int(victim.get("bump_seq",0))+1;victim.bump_at=now;bucked+=1
  if scored<STOMP_MAX_SCORE and game.award(id,1,"STOMP"):scored+=1
 var state: Dictionary=party.state.arcade
 _bump(state,"stomp_seq");state.stomp_at_world=[at.x,at.y+.4,at.z];state.stomp_team=int(row.get("team",0));state.stomp_hits=bucked
 state.stomp_radius=reach
 row.stomps=int(row.get("stomps",0))+1
 return STOMP_BOUNCE

# CPU: slam a pad that has rivals low on it while this CPU drops onto it.
func bot_wants_stomp(id: String,rider: Node3D) -> bool:
 if rider.velocity.y>0 or float(rider.get("_dive_t"))>0:return false
 var riders: Dictionary=party._riders()
 for pad: Dictionary in game.pads:
  var at: Vector3=pad.at;var height:=rider.global_position.y-at.y
  if height<BOT_STOMP_MIN or height>BOT_STOMP_MAX:continue
  if Vector2(rider.global_position.x-at.x,rider.global_position.z-at.z).length()>float(pad.radius)*.7:continue
  for other: String in party.state.roster:
   var rival: Node3D=riders.get(other)
   if other==id or game._teammate(id,other) or not is_instance_valid(rival) or float(party.state.roster[other].get("shield",0))>.5:continue
   var low:=rival.global_position.y-at.y
   if low> -.4 and low<STOMP_HEIGHT*.8 and Vector2(rival.global_position.x-at.x,rival.global_position.z-at.z).length()<float(pad.radius):
    var lead: Vector3=rival.global_position-rider.global_position
    if Vector2(lead.x,lead.z).length_squared()>.04:rider.rotation.y=atan2(-lead.x,-lead.z)
    return true
 return false
