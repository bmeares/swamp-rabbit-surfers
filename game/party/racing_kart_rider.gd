extends RefCounted
# Glue between the pure kart model (racing_kart.gd) and an owned Player body.
# Player._drive calls these only when party_stats.racing is set; Story riding
# never reaches this file.
const KART=preload("res://party/racing_kart.gd")
const RIDER_LAYER:=16384
const PLATFORM_META:=&"party_race_platform"
## Times after_move had to discard an absurd slide velocity (checks assert zero).
static var clamps:=0

static func ensure(rider: Node) -> RefCounted:
 if rider.race_kart==null:rider.race_kart=KART.new()
 return rider.race_kart

static func _game(rider: Node) -> RefCounted:
 if not rider.has_meta("party_race_game"):return null
 var ref: Variant=rider.get_meta("party_race_game")
 return ref.get_ref() if ref is WeakRef else null

## Racing riders ignore moving platforms: a rider resting on another rider's
## capsule must not be carried by that rider's rescue teleport or Sync jitter.
## The rider's own settings are kept in PLATFORM_META until release_platform.
static func guard_platform(rider: Node):
 if not rider is CharacterBody3D or rider.has_meta(PLATFORM_META):return
 rider.set_meta(PLATFORM_META,[int(rider.platform_floor_layers),int(rider.platform_on_leave)])
 rider.platform_floor_layers=0;rider.platform_on_leave=CharacterBody3D.PLATFORM_ON_LEAVE_DO_NOTHING
static func release_platform(rider: Node):
 if not rider.has_meta(PLATFORM_META):return
 var saved: Array=rider.get_meta(PLATFORM_META);rider.remove_meta(PLATFORM_META)
 rider.platform_floor_layers=int(saved[0]);rider.platform_on_leave=int(saved[1])

## Party controls are locked. Only the countdown arms the start (how long
## throttle is held into GO); a mid-race lock (the host paused) changes nothing.
static func locked(rider: Node,dt: float):
 var kart:=ensure(rider)
 var game:=_game(rider)
 if game and str(game.party.state.get("phase",""))!="countdown":
  # The lock stopped the body, not a knock: the ride resumes as it was paused.
  if kart.expect.is_finite():kart.expect=Vector2.ZERO
  return
 if game:kart.round_id=int(game.party.state.get("round",-1))
 kart.hold_start(rider._iax("move_back","move_forward"),dt)
 _publish(rider,kart)

## Runs the owner's ride tick: start resolution and the slip/sprint step.
## Updates rotation.y and speed; the caller composes velocity from kart.planar.
static func drive(rider: Node,throttle: float,steer: float,top: float,accel: float,on_floor: bool,sprint_held: bool,dt: float):
 var kart:=ensure(rider)
 if rider.get_meta("party_bot",false):sprint_held=rider._ip("sprint") # CPU riders hold, never toggle
 var game:=_game(rider)
 if game and int(kart.round_id)!=int(game.party.state.get("round",-1)):
  kart.reset();kart.round_id=int(game.party.state.get("round",-1));kart.locked_before=false
 var actual:=Vector2(rider.velocity.x,rider.velocity.z)
 if not kart.expect.is_finite() or actual.distance_squared_to(kart.expect)>.0025:kart.planar=actual # adopt rescues, knocks, staging
 var start: String=kart.resolve_start(throttle)
 if start in ["rocket","stall"] and game:game.start_result(rider,start)
 if kart.late_start(throttle,dt) and game:game.start_result(rider,"late")
 var normal: Vector3=rider.get_floor_normal() if rider.is_on_floor() else Vector3.UP
 var before_seq:int=kart.release_seq
 var turn: float=kart.step(rider.rotation.y,throttle,steer,sprint_held,on_floor,top,accel,rider.party_stats,normal,str(rider.mode),dt)
 rider.rotation.y+=turn
 rider.speed=kart.planar.dot(KART.forward_of(rider.rotation.y))
 if kart.release_seq!=before_seq and game:game.start_result(rider,"turbo")
 _publish(rider,kart)

## After move_and_slide: scrape along fences, keep rider bumps physical.
static func after_move(rider: Node,before: Vector2,push: Vector2):
 var kart:=ensure(rider)
 # A crevice between colliders can make move_and_slide return an absurd
 # velocity; the ride never keeps more than its own model allows.
 if Vector2(rider.velocity.x,rider.velocity.z).length()>KART.SPEED_CAP*1.5:
  rider.velocity.x=before.x+push.x;rider.velocity.z=before.y+push.y;clamps+=1
 rider.velocity.y=clampf(rider.velocity.y,-60.0,40.0)
 var wall:=Vector2.ZERO;var deepest:=0.2
 for i in rider.get_slide_collision_count():
  var hit:KinematicCollision3D=rider.get_slide_collision(i)
  var normal:=hit.get_normal()
  if normal.y>.55 or hit.get_collider() is CharacterBody3D:continue
  var flat:=Vector2(normal.x,normal.z)
  if flat.length_squared()<.0001:continue
  var into:=-before.dot(flat.normalized())
  if into>deepest:deepest=into;wall=flat
 if wall!=Vector2.ZERO:
  rider.rotation.y+=kart.scrape_wall(before,wall,rider.rotation.y,float(rider.party_stats.get("wall_ride",1.0)))
  rider.velocity.x=kart.planar.x;rider.velocity.z=kart.planar.y
  rider.speed=kart.planar.dot(KART.forward_of(rider.rotation.y))
 else:
  var post:=Vector2(rider.velocity.x,rider.velocity.z)-push
  # Another rider (or a step) changed the slide: the kart keeps what really moved.
  if post.distance_squared_to(kart.planar)>.01 and post.length()<kart.planar.length():kart.planar=post
 kart.expect=Vector2(rider.velocity.x,rider.velocity.z)

static func hint(rider: Node) -> float:
 return float(rider.race_kart.hint_code())*KART.HINT_STEP if rider.race_kart!=null else 0.0

static func _publish(rider: Node,kart: RefCounted):
 rider.race_sprint=kart.sprint
