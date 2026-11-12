extends RefCounted
# The firing device and its target bracket share this one selection query.
# Only the resolved direction crosses the network; collision/scoring stay host-owned.
const RANGE:=46.0
const INDIVIDUAL_DOT:=0.9781476 # Twelve degrees, including camera pitch.
const SHARED_DOT:=0.9510565 # Eighteen degrees either side of visible facing.
const SHARED_VERTICAL:=0.8660254 # Shared cameras cannot pitch; cap elevation at sixty degrees.
const HEAD:=1.5 # exposed-head aim point above the feet, for layered arenas

static func intercept(delta: Vector3,velocity: Vector3,speed: float) -> float:
 # Constant-velocity interception uses the dart's actual speed. A fixed short
 # lead cap consistently missed moving riders at ordinary lane distances.
 var a:=velocity.length_squared()-speed*speed;var b:=2.0*delta.dot(velocity);var c:=delta.length_squared()
 var time:=delta.length()/maxf(1,speed)
 var discriminant:=b*b-4*a*c
 if absf(a)>.001 and discriminant>=0:
  var first:=(-b-sqrt(discriminant))/(2*a);var second:=(-b+sqrt(discriminant))/(2*a)
  if first>0 and second>0:time=minf(first,second)
  elif first>0:time=first
  elif second>0:time=second
 elif absf(b)>.001:time=-c/b
 return clampf(time,0,1.95)

static func _within(raw: Vector3,direction: Vector3,shared: bool) -> bool:
 if not shared:return raw.dot(direction)>=INDIVIDUAL_DOT
 if absf(direction.y)>SHARED_VERTICAL:return false
 var a:=Vector3(raw.x,0,raw.z);var b:=Vector3(direction.x,0,direction.z)
 return a.length_squared()>.01 and b.length_squared()>.01 and a.normalized().dot(b.normalized())>=SHARED_DOT

static func query(game: RefCounted,id: String,rider: Node3D,origin: Vector3,raw: Vector3,shared: bool,camera: Camera3D=null) -> Dictionary:
 var forward:=raw.normalized() if raw.is_finite() and raw.length_squared()>.001 else Vector3.FORWARD
 var result: Dictionary={"raw":forward,"aim":forward,"target":"","at":Vector3.ZERO,"shared":shared}
 var party: Node=game.party
 if not party.state.get("roster",{}).has(id) or party.state.roster[id].get("eliminated",false):return result
 var candidates: Array=[];var riders: Dictionary=party._riders();var elapsed:=float(party.state.get("elapsed",0))
 var speed: float=game.projectile_speed()
 # Layered arenas (Foam Tag decks) report their own ray mask; their riders can
 # also be indicated by an exposed head above a parapet or low wall.
 var mask: int=game.aim_mask() if game.has_method("aim_mask") else 1
 var heights: Array=[1.0,HEAD] if game.has_method("aim_mask") else [1.0]
 var excluded: Array[RID]=[]
 for other: String in riders:
  var actor: Node3D=riders[other]
  if actor is CollisionObject3D:excluded.append(actor.get_rid())
  if other==id or not party.state.roster.has(other) or game._teammate(id,other):continue
  var row: Dictionary=party.state.roster[other]
  if row.get("eliminated",false) or float(row.get("shield",0))>0 or not actor.global_position.is_finite():continue
  var at:=actor.global_position+Vector3.UP;var time:=intercept(at-origin,actor.velocity,speed)
  candidates.append({"target":"rider:"+other,"at":at,"lead":at+actor.velocity*time})
 for i in game.targets.size():
  if float(party.state.get("arcade",{}).get("targets",{}).get(str(i),0))>elapsed:continue
  var at: Vector3=game._target_at(i);var time:=minf(1.95,origin.distance_to(at)/speed)
  candidates.append({"target":"balloon:"+str(i),"at":at,"lead":game._target_at(i,time)})
 var eligible: Array=[]
 for entry: Dictionary in candidates:
  var delta: Vector3=entry.lead-origin;var current: Vector3=entry.at-origin
  if not delta.is_finite() or delta.length()<1 or delta.length()>RANGE or current.length()>RANGE:continue
  if not _within(forward,current.normalized(),shared) or not _within(forward,delta.normalized(),shared):continue
  if camera and (camera.is_position_behind(entry.at) or not camera.is_position_in_frustum(entry.at)):continue
  if camera and not shared and not _within(-camera.global_basis.z,(entry.at-camera.global_position).normalized(),false):continue
  var alignment:=Vector3(forward.x,0,forward.z).normalized().dot(Vector3(delta.x,0,delta.z).normalized()) if shared else forward.dot(delta.normalized())
  entry.score=alignment-current.length()*.00005;entry.aim=delta.normalized();eligible.append(entry)
 eligible.sort_custom(func(a,b):return float(a.score)>float(b.score))
 var space: PhysicsDirectSpaceState3D=party.get_world_3d().direct_space_state
 for entry: Dictionary in eligible:
  var lift:=-1.0
  for height: float in (heights if str(entry.target).begins_with("rider:") else [1.0]):
   var raise:=Vector3.UP*(height-1.0)
   if not space.intersect_ray(PhysicsRayQueryParameters3D.create(origin,entry.lead+raise,mask,excluded)).is_empty():continue
   if camera and not space.intersect_ray(PhysicsRayQueryParameters3D.create(camera.global_position,entry.at+raise,mask,excluded)).is_empty():continue
   lift=height-1.0;break
  if lift<0:continue
  result.target=entry.target;result.at=entry.at+Vector3.UP*lift;result.aim=(entry.lead+Vector3.UP*lift-origin).normalized();break
 return result
