extends RefCounted
# Foam Tag CPU riders (host only). A layered AStar3D graph joins the floor grid
# and the deck/bridge grid through the stairs. Each bot has a standing role:
# high ground holder, flanker or hunter. Shared priorities: a ready power-up
# pad nearby, then dislodging a rival who camps on a deck via that deck's other
# stair. Bots never target protected or knocked-down riders and lead in 3D.
const ARENA=preload("res://party/foam_arena.gd")
const AIM=preload("res://party/bounce_aim.gd")
const CADENCE=preload("res://party/party_bots.gd")
const GRID:=3
const DECK_GRID:=2.5
const REPLAN:=.7 # seconds between objective/path decisions
const REACH:=1.25 # waypoint reached (planar metres)
const HOLD_RADIUS:=1.1 # objective reached: stand still
const STAIR_LEAD:=2.2 # near a stair, steer to the centre line this far ahead
const HOLD_HIGH:=5.0 # a high-ground bot holds its deck this long ...
const ROAM:=9.0 # ... then hunts on the floor this long
const CAMP_SECONDS:=3.5 # a rival on a deck this long gets flanked
const STANDOFF:=11.0
const UNDER_DECK_STANDOFF:=8.0 # shooting up at a deck from the floor
const FIRE_RANGE:=30.0
const FIRE_CYCLE:=3.4 # on the floor bots stop to aim for FIRE_OPEN of every cycle
const FIRE_OPEN:=1.4
const FIRE_OPEN_HIGH:=1.6 # holding a deck, bots aim a little longer
const SEE_EVERY:=.15
# Per difficulty: per-shot aim error (radians, yaw and pitch) and the pause
# before a newly spotted rival is fired on. Six normal bots land about 30-40
# knockdowns in 90 s; easy/hard scale that down/up.
const SKILL:={"easy":{"spread":.24,"react":1.4},"normal":{"spread":.18,"react":1.1},"hard":{"spread":.11,"react":.7}}
const PAD_RUSH:=20.0
var game: RefCounted
var arena: RefCounted
var nav:=AStar3D.new()
var node_level: Dictionary={}
var stair_nodes: Array=[]
var memory: Dictionary={}
var camp: Dictionary={}
var _ground_ids: Dictionary={}
var _stair_ends: Dictionary={} # Vector3 waypoint -> stair direction (Vector2); centre-line steering

func _init(owner: RefCounted):game=owner
func reset(next: RefCounted):
 arena=next;memory.clear();camp.clear()

# ---------------------------------------------------------------- navigation
func build_navigation():
 nav.clear();node_level.clear();stair_nodes.clear();_ground_ids.clear();_stair_ends.clear();memory.clear()
 var deck: Array=[]
 for x in range(-30,31,GRID):
  for z in range(-21,22,GRID):
   var p:=Vector2(x,z)
   if arena.ground_clear(p,p):_ground_ids[Vector2i(x,z)]=_add(Vector3(x,0,z),0)
 for cell: Vector2i in _ground_ids:
  for step: Vector2i in [Vector2i(GRID,0),Vector2i(0,GRID),Vector2i(GRID,GRID),Vector2i(GRID,-GRID)]:
   if _ground_ids.has(cell+step) and arena.ground_clear(Vector2(cell),Vector2(cell+step),.7):nav.connect_points(_ground_ids[cell],_ground_ids[cell+step])
 deck.append(_add(Vector3(ARENA.PAD.x,ARENA.DECK_H,ARENA.PAD.y),1))
 for rect: Rect2 in arena.walk_rects:
  var inner:=rect.grow(-.75)
  for x: float in _samples(inner.position.x,inner.end.x):
   for z: float in _samples(inner.position.y,inner.end.y):
    var point:=Vector3(x,ARENA.DECK_H,z)
    if deck.any(func(id):return nav.get_point_position(id).distance_to(point)<1.2):continue
    deck.append(_add(point,1))
 for i in deck.size():
  for j in range(i+1,deck.size()):
   var a:=nav.get_point_position(deck[i]);var b:=nav.get_point_position(deck[j])
   if a.distance_to(b)<=3.8 and arena.deck_clear(Vector2(a.x,a.z),Vector2(b.x,b.z),.45):nav.connect_points(deck[i],deck[j])
 for stair: Dictionary in arena.stairs:
  var bottom: Vector2=stair.bottom+stair.dir*1.0;var top: Vector2=stair.top-stair.dir*.9
  var ids:={"bottom":_add(Vector3(bottom.x,0,bottom.y),0),"top":_add(Vector3(top.x,ARENA.DECK_H,top.y),1)}
  nav.connect_points(ids.bottom,ids.top);stair_nodes.append(ids)
  _stair_ends[nav.get_point_position(ids.bottom)]=stair.dir;_stair_ends[nav.get_point_position(ids.top)]=stair.dir
  for id: int in _ground_ids.values():
   var p:=nav.get_point_position(id)
   if Vector2(p.x,p.z).distance_to(bottom)<=4.6 and arena.ground_clear(Vector2(p.x,p.z),bottom,.6):nav.connect_points(id,ids.bottom)
  for id: int in deck:
   var p:=nav.get_point_position(id)
   if Vector2(p.x,p.z).distance_to(top)<=4.0 and arena.deck_clear(Vector2(p.x,p.z),top,.4):nav.connect_points(id,ids.top)
func _samples(low: float,high: float) -> Array:
 if high-low<1.6:return [(low+high)*.5]
 var count:=maxi(1,ceili((high-low)/DECK_GRID));var out: Array=[]
 for i in count+1:out.append(lerpf(low,high,float(i)/count))
 return out
func _add(at: Vector3,level: int) -> int:
 var id:=nav.get_available_point_id();nav.add_point(id,at);node_level[id]=level;return id

func local3(at: Vector3) -> Vector3:return Vector3(at.x-arena.center.x,at.y-arena.datum,at.z-arena.center.y)
func on_stair(local: Vector3) -> int:
 if local.y<.12:return -1
 for i in arena.stairs.size():
  var stair: Dictionary=arena.stairs[i];var offset: Vector2=Vector2(local.x,local.z)-stair.top
  var along: float=offset.dot(stair.dir);var across: float=absf(offset.dot(Vector2(-stair.dir.y,stair.dir.x)))
  if along>=-.2 and along<=ARENA.STAIR_RUN+.3 and across<=ARENA.STAIR_W*.5+.3:return i
 return -1
func level(local: Vector3) -> int:return 1 if local.y>ARENA.DECK_H*.55 and arena.on_walk(Vector2(local.x,local.z),-.4) else 0
func _direct(a: Vector3,b: Vector3) -> bool:
 if on_stair(a)>=0:return false
 var la:=level(a);var lb:=1 if b.y>ARENA.DECK_H*.55 else 0
 if la!=lb:return false
 return arena.deck_clear(Vector2(a.x,a.z),Vector2(b.x,b.z),.45) if la==1 else arena.ground_clear(Vector2(a.x,a.z),Vector2(b.x,b.z),.55)
func _node_for(local: Vector3,toward: Vector3) -> int:
 var stair:=on_stair(local)
 if stair>=0:return stair_nodes[stair].top if toward.y>ARENA.DECK_H*.5 else stair_nodes[stair].bottom
 var want:=level(local)
 var near: Array=[]
 for id: int in node_level:
  if int(node_level[id])!=want:continue
  var p:=nav.get_point_position(id);var d:=Vector2(p.x-local.x,p.z-local.z).length()
  if d<6.5:near.append([d,id])
 near.sort_custom(func(a,b):return a[0]<b[0])
 for entry: Array in near.slice(0,4):
  if _direct(local,nav.get_point_position(entry[1])):return entry[1]
 return near[0][1] if not near.is_empty() else nav.get_closest_point(local)

# ---------------------------------------------------------------- decisions
func observe(dt: float,riders: Dictionary):
 for id: String in game.party.state.roster:
  var rider: Node3D=riders.get(id)
  camp[id]=float(camp.get(id,0))+dt if is_instance_valid(rider) and level(local3(rider.global_position))==1 else 0.0
func _mem(id: String) -> Dictionary:
 if not memory.has(id):memory[id]={"replan":-1.0,"objective":Vector3.ZERO,"path":PackedVector3Array(),"index":0,"seen":-1.0,"target":"","point_height":1.0,"shot":-1.0,"shot_count":0,"fire_round":-1,"hop":1.0+posmod(id.hash(),5)*.35,"acquired":-99.0}
 return memory[id]
func goal(id: String,rider: Node3D) -> Vector3:
 var mem:=_mem(id);var local:=local3(rider.global_position)
 if float(game.party._clock)>=float(mem.replan):
  mem.replan=float(game.party._clock)+REPLAN;mem.objective=_objective(id,rider,local)
  var from:=_node_for(local,mem.objective);var to:=_node_for(mem.objective,mem.objective)
  mem.path=nav.get_point_path(from,to) if from>=0 and to>=0 else PackedVector3Array();mem.index=0
 return arena.world(_follow(mem,local))
func _follow(mem: Dictionary,local: Vector3) -> Vector3:
 var objective: Vector3=mem.objective
 # Holding a spot: stand still. Past party_bots' 1 m stop radius, so Split
 # steering never turns in place short of it; Shared steering never stops by itself.
 if Vector2(objective.x-local.x,objective.z-local.z).length()<HOLD_RADIUS and absf(objective.y-local.y)<1.0:return local
 if _direct(local,objective):return objective
 var path: PackedVector3Array=mem.path
 while int(mem.index)<path.size() and _reached(local,path[mem.index]):mem.index=int(mem.index)+1
 # Skip ahead when a later waypoint is already straight-line reachable.
 if int(mem.index)+1<path.size() and not _stair_ends.has(path[mem.index]) and _direct(local,path[mem.index+1]):mem.index=int(mem.index)+1
 var next: Vector3=path[mem.index] if int(mem.index)<path.size() else objective
 return _stair_line(local,next) if _stair_ends.has(next) else next
# Heading for a stair end: aim at the stair's centre line a little ahead, so
# steering riders (which stop throttling within 1 m of a goal) never orbit the
# foot or rub a handrail end, and climb or descend straight down the middle.
func _stair_line(local: Vector3,end: Vector3) -> Vector3:
 for stair: Dictionary in arena.stairs:
  if not arena.stair_rect(stair).grow(2.5).has_point(Vector2(local.x,local.z)):continue
  var dir: Vector2=stair.dir;var along: float=(Vector2(local.x,local.z)-stair.top).dot(dir)
  var end_along: float=(Vector2(end.x,end.z)-stair.top).dot(dir)
  var flat:=Vector2(local.x,local.z);var lateral: float=(flat-stair.top).dot(Vector2(-dir.y,dir.x))
  if absf(lateral)>.5:
   # Well off the centre line: cut in steeply, but keep the goal 2 m away so
   # steering riders keep their throttle (party_bots stops within 1 m).
   var centre: Vector2=stair.top+dir*(along+signf(end_along-along)*.5)
   var cut: Vector2=flat+(centre-flat).normalized()*2.0
   return Vector3(cut.x,end.y,cut.y)
  if absf(end_along-along)<STAIR_LEAD:return end
  var target: float=along+signf(end_along-along)*STAIR_LEAD
  var at: Vector2=stair.top+dir*target
  return Vector3(at.x,end.y,at.y)
 return end
func _reached(local: Vector3,point: Vector3) -> bool:
 return Vector2(point.x-local.x,point.z-local.z).length()<=REACH and absf(point.y-local.y)<1.3
func _seat(id: String) -> int:return posmod(id.hash(),97)
func _objective(id: String,rider: Node3D,local: Vector3) -> Vector3:
 var party: Node=game.party;var team: int=party.team_of(id);var seat:=_seat(id);var role:=seat%3;var now: float=game.elapsed()
 var pad:=Vector3(ARENA.PAD.x,ARENA.DECK_H,ARENA.PAD.y)
 var power: Dictionary=party.state.get("shootout",{}).get("power",{})
 if not power.is_empty() and now>=float(power.ready_at)-2.0 and (role==0 or Vector2(local.x-pad.x,local.z-pad.z).length()<PAD_RUSH):return pad
 var camper:=_camper(team)
 if camper!="" and role==1:return _flank(local,local3(party._riders()[camper].global_position))
 if role==0 and fposmod(now+seat*1.7,HOLD_HIGH+ROAM)<HOLD_HIGH:return _hold_point(team,seat)
 var target: Node3D=game.opponent(id,rider)
 if not is_instance_valid(target):return Vector3.ZERO
 return _hunt(local,local3(target.global_position),seat,float(camp.get(id,0))<HOLD_HIGH)
func _camper(team: int) -> String:
 var best:="";var longest:=CAMP_SECONDS;var riders: Dictionary=game.party._riders()
 for other: String in camp:
  if game.party.team_of(other)==team or not riders.has(other) or game.protected(other):continue
  if float(camp[other])>=longest:longest=float(camp[other]);best=other
 return best
# Climb the stair on the camper's deck that is farther from them, then close in.
func _flank(local: Vector3,camper: Vector3) -> Vector3:
 if level(local)==1:return camper+Vector3(signf(local.x-camper.x),0,signf(local.z-camper.z))*2.0
 var best: Vector3=camper;var far:=-INF
 for i in arena.stairs.size():
  var stair: Dictionary=arena.stairs[i]
  if not arena.decks[stair.deck].grow(.5).has_point(Vector2(camper.x,camper.z)):continue
  var top: Vector3=nav.get_point_position(stair_nodes[i].top);var distance:=Vector2(top.x-camper.x,top.z-camper.z).length()
  if distance>far:far=distance;best=top
 return best
func _hold_point(team: int,seat: int) -> Vector3:
 var spot:=Vector2(-6,-10.0) if seat%2==0 else Vector2(-9.6,-12.8)
 if team==1:spot=-spot
 return Vector3(spot.x,ARENA.DECK_H,spot.y)
func _hunt(local: Vector3,target: Vector3,seat: int,may_stay_high:=true) -> Vector3:
 var from:=Vector2(local.x,local.z);var to:=Vector2(target.x,target.z);var delta:=to-from
 if delta.length()<.1:delta=Vector2.RIGHT
 var side:=Vector2(-delta.y,delta.x).normalized()*(5.0 if seat%2==0 else -5.0)
 var high_target:=level(target)==1
 if level(local)==1 and not high_target and may_stay_high:
  # Briefly high: work along the deck edge nearest the rival, then come down.
  var best:=local;var nearest:=INF
  for id: int in node_level:
   if int(node_level[id])!=1:continue
   var p:=nav.get_point_position(id);var d:=Vector2(p.x,p.z).distance_to(to)
   if d<nearest:nearest=d;best=p
  return best
 var desired:=to-delta.normalized()*(UNDER_DECK_STANDOFF if high_target else STANDOFF)+side*(.4 if high_target else 1.0)
 desired=desired.clamp(-ARENA.HALF+Vector2.ONE*3,ARENA.HALF-Vector2.ONE*3)
 return Vector3(desired.x,0,desired.y)

# ------------------------------------------------------------------- combat
func combat(id: String,rider: Node3D,dt: float,skill: Dictionary) -> Dictionary:
 var mem:=_mem(id);var party: Node=game.party;var out: Dictionary={"pace":1.0,"target":null}
 if int(mem.fire_round)!=int(party.state.round):mem.fire_round=int(party.state.round);mem.shot=.75+posmod(int(rider.coop_index),6)*.18;mem.shot_count=0
 mem.shot=maxf(0,float(mem.shot)-dt)
 var origin: Vector3=rider.global_position+Vector3.UP*game.MUZZLE
 if float(party._clock)>=float(mem.seen):mem.seen=float(party._clock)+SEE_EVERY;_spot(id,rider,origin,mem)
 var actor: Node3D=party._riders().get(str(mem.target)) if str(mem.target)!="" else null
 if not is_instance_valid(actor) or game.protected(str(mem.target)) or game.down(str(mem.target)):mem.target="";return out
 out.target=actor
 var point: Vector3=actor.global_position+Vector3.UP*float(mem.point_height)
 var delta:=point-origin;var lead: Vector3=delta+actor.velocity*AIM.intercept(delta,actor.velocity,game.SHOT_SPEED)
 var aim: Vector3=lead.normalized().rotated(Vector3.UP,sin(float(party._clock)*1.7+float(rider.coop_index))*float(skill.aim))
 var yaw:=atan2(-aim.x,-aim.z)
 rider.set_meta("bot_aim",aim)
 var high:=level(local3(rider.global_position))==1
 # Evasive hops on the floor while a rival is close.
 mem.hop=float(mem.hop)-dt
 if mem.hop<=0 and not high and on_stair(local3(rider.global_position))<0 and origin.distance_to(point)<16.0:
  rider.controls.jump=1.0;mem.hop=2.8+posmod(int(rider.coop_index),5)*.3
 # Stop, turn and shoot inside the aiming window; move freely outside it.
 # Never stop on a stair: aiming waits until the rider is off it.
 if on_stair(local3(rider.global_position))>=0:return out
 var window: bool=fposmod(float(party._clock)+float(rider.coop_index)*.67,FIRE_CYCLE)<(FIRE_OPEN_HIGH if high else FIRE_OPEN)
 if not window:return out
 out.pace=0.0;out.goal=rider.global_position+Vector3(aim.x,0,aim.z).normalized()*.4
 rider.rotation.y=lerp_angle(rider.rotation.y,yaw,1-exp(-8.0*dt))
 var difficulty:=str(rider.get_meta("bot_card",{}).get("difficulty","normal"));var tune: Dictionary=SKILL.get(difficulty,SKILL.normal)
 if mem.shot<=0 and float(party._clock)>=float(mem.acquired)+float(tune.react) and absf(wrapf(yaw-rider.rotation.y,-PI,PI))<.22:
  mem.shot_count=int(mem.shot_count)+1;mem.shot=CADENCE.shot_delay(difficulty,int(mem.shot_count),int(rider.coop_index))
  rider.set_meta("bot_aim",_scatter(aim,int(mem.shot_count)+_seat(id)*31,float(tune.spread)))
  game.action(id,"use")
 return out
# Deterministic per-shot aim error in yaw and pitch, within +-spread.
static func _scatter(aim: Vector3,seed: int,spread: float) -> Vector3:
 var a:=fposmod(sin(seed*12.9898)*43758.547,1.0)*2.0-1.0;var b:=fposmod(sin(seed*78.233)*24634.634,1.0)*2.0-1.0
 var side:=aim.cross(Vector3.UP)
 if side.length_squared()<.001:side=Vector3.RIGHT
 return aim.rotated(Vector3.UP,a*spread).rotated(side.normalized(),b*spread*.6).normalized()
# Nearest rival that can be tagged and is in sight: body first, else the head
# above a parapet or low wall (partial cover).
func _spot(id: String,rider: Node3D,origin: Vector3,mem: Dictionary):
 var previous: String=str(mem.target);mem.target="";var nearest:=FIRE_RANGE;var riders: Dictionary=game.party._riders()
 for other: String in game.party.state.roster:
  if other==id or game._teammate(id,other) or game.protected(other) or game.down(other) or game.party.state.roster[other].get("eliminated",false):continue
  var actor: Node3D=riders.get(other)
  if not is_instance_valid(actor):continue
  var distance:=origin.distance_to(actor.global_position+Vector3.UP)
  if distance>=nearest:continue
  for height: float in [game.MUZZLE,AIM.HEAD]:
   if game.sight(origin,actor.global_position+Vector3.UP*height):nearest=distance;mem.target=other;mem.point_height=height;break
 if str(mem.target)!="" and str(mem.target)!=previous:mem.acquired=float(game.party._clock)
