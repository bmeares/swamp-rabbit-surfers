extends RefCounted
# Shared-screen pursuit has public routes and rotating hunters. Each rider
# gets the same hunter time; a tag returns a runner to play, never to spectating.
const HEAT_SECONDS:=30.0
# b93: runners snatch lanterns (+1 each, they hop to a far block) between
# refuges, so a runner has a choice every few seconds; the last heat counts x2.
const LANTERNS:=7
const LANTERN_RADIUS:=1.9      # m, horizontal pickup reach
const LANTERN_POINTS:=1
const LANTERN_MIN_HOP:=20.0    # m: a taken lantern reappears at least this far away
const LANTERN_CLEARANCE:=10.0  # m: a new lantern never appears closer than this to any rider
const LANTERN_IDEAL:=22.0      # m: preferred gap to the nearest rider (near the action, never on top of it)
const LANTERN_SAMPLES:=16
const FINAL_MULTIPLIER:=2      # runner scoring only (lanterns, refuges); hunter tags stay +3
const HUNTER_NEAR:=18.0        # m: with the hunter this close a refuge's protection counts extra
const REFUGE_SAFETY:=1.5       # value multiplier for a refuge while the hunter is near
const LANTERN_REFUGE_RADIUS:=26.0 # m: lantern spots this close to a refuge are preferred
const LANTERN_REFUGE_PULL:=12.0 # spot-score bonus for that
const MIN_TARGET_GAP:=4.0      # m: distance floor in the points-per-metre comparison
const REFUGE_POINTS:=2
const TAG_POINTS:=3
const MAX_EVENT_COUNTER:=1000000000
const REFUGES:=[Vector2(86.22,-340.27),Vector2(106,-426),Vector2(233,-434)]
const NAMES:=["Court Plaza","Laurens Alley","Poinsett Block"]
var _game: WeakRef
var game: RefCounted:
 get:return _game.get_ref()
var party: Node
var _lantern_nodes: Array=[]
var _rng:=RandomNumberGenerator.new()
var _ground_cache: Dictionary={}
func _init(owner: RefCounted):_game=weakref(owner);party=owner.party
static func should_use(owner: Node) -> bool:
 if owner.state.roster.size()<2:return false
 var locals: Array=owner.main.local_riders() if owner.main and owner.main.has_method("local_riders") else []
 return locals.size()>1 or owner.multiplayer.get_peers().is_empty()
func setup():
 var data: Dictionary=party.state.playground;var seats: Array=party.state.roster.keys()
 # Rotate who hunts first (and so who hunts the double-points last heat) every round.
 var shift:=posmod(int(party.state.get("round",1))-1,maxi(1,seats.size()))
 var ids: Array=seats.slice(shift)+seats.slice(0,shift)
 data.pursuit={"heat":1,"total":ids.size(),"left":HEAT_SECONDS,"order":ids.duplicate(),"hunter":str(ids[0]),"completed":[]}
 data.headstart=2.0
 for id: String in ids:
  var row: Dictionary=party.state.roster[id]
  row.searcher=id==str(ids[0]);row.pursuit_last_refuge=-1;row.pursuit_next=0.0;row.pursuit_tags=0;row.pursuit_escapes=0
  var at: Vector3=game.downtown().spawn(maxi(0,ids.find(id)-1),bool(row.searcher))
  for i in REFUGES.size():
   if at.distance_to(refuge(i))<15.0:row.pursuit_last_refuge=i
  row.lanterns=0
 _rng.seed=hash(int(party.state.get("round",1))*7919)
 data.pursuit.lanterns=[];data.pursuit.lantern_seq=0;data.pursuit.tag_seq=0;data.pursuit.escape_seq=0
 for i in LANTERNS:data.pursuit.lanterns.append(_lantern_spot(Vector2.INF,{}))
func refuge(index: int) -> Vector3:return game.downtown().safe_recovery(REFUGES[index])
func build():
 var art: Script=preload("res://party/arena_art.gd")
 for i in REFUGES.size():
  var at:=refuge(i)-Vector3.UP*1.14
  var ring:=TorusMesh.new();ring.inner_radius=2.2;ring.outer_radius=2.42;ring.rings=32;ring.ring_segments=6
  var visual: MeshInstance3D=party._mesh(ring,at,Color("7cdfb7"),party._world);visual.name="PursuitRefuge"+str(i)
  var parts: Array=[]
  for side in [-1,1]:
   parts.append(art._part(art._box(Vector3(.12,2.7,.12)),at+Vector3(side*2.6,1.35,0)))
   parts.append(art._part(art._box(Vector3(.65,.62,.08)),at+Vector3(side*2.6,2.25,0)))
  art._batch(party._world,parts,art.mat("metal",Color("5aa992")))
  var sign:=Label3D.new();sign.name="PursuitRefugeName"+str(i);sign.text=NAMES[i];sign.font_size=36;sign.pixel_size=.005;sign.position=at+Vector3(2.6,3.1,0);sign.modulate=Color("eaf5da");sign.outline_modulate=Color("234b41");sign.outline_size=5;sign.billboard=BaseMaterial3D.BILLBOARD_ENABLED
  sign.visibility_range_begin=12;sign.visibility_range_begin_margin=3;sign.visibility_range_end=55;sign.visibility_range_end_margin=10;sign.visibility_range_fade_mode=GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
  party._world.add_child(sign)
 _build_lanterns()
func _advance_heat():
 var data: Dictionary=party.state.playground;var run: Dictionary=data.pursuit
 if str(run.hunter) not in run.completed:run.completed.append(str(run.hunter))
 var hunter:=""
 for candidate: String in run.order:
  if party.state.roster.has(candidate) and candidate not in run.completed:hunter=candidate;break
 if hunter=="":data.done=true;return
 run.heat=int(run.heat)+1;run.left=HEAT_SECONDS
 if final_heat():run.final_seq=int(run.get("final_seq",0))+1
 run.hunter=hunter;data.headstart=2.0
 for id: String in party.state.roster:
  var row: Dictionary=party.state.roster[id];row.searcher=id==hunter;row.immunity=2.0;row.tagged_at=-1.0
  preload("res://party/chase_proximity.gd").reset(row)
func tick(dt: float,riders: Dictionary):
 var data: Dictionary=party.state.playground;var run: Dictionary=data.pursuit
 if data.done:return
 if not party.state.roster.has(str(run.hunter)):_advance_heat();return
 if float(data.headstart)>0:return
 run.left=maxf(0,float(run.left)-dt)
 if float(run.left)<=0:_advance_heat();return
 var hunter_id:=str(run.hunter);var hunter: Node3D=riders.get(hunter_id)
 for id: String in party.state.roster:
  var row: Dictionary=party.state.roster[id];var rider: Node3D=riders.get(id)
  if row.searcher or not is_instance_valid(rider):continue
  if is_instance_valid(hunter) and float(row.immunity)<=0 and float(party.state.roster[hunter_id].immunity)<=0:
   var reach: float=game.TAG_RADIUS+(.65 if float(party.state.roster[hunter_id].dive_until)>float(party.state.elapsed) else 0.0)
   if rider.global_position.distance_to(hunter.global_position)<=reach and game._clear_contact(rider,hunter):
    party.state.roster[hunter_id].points+=TAG_POINTS;party.state.roster[hunter_id].pursuit_tags+=1
    _seq(run,"tag_seq");run.tag_at=[rider.global_position.x,rider.global_position.y+1.6,rider.global_position.z]
    row.hits+=1;row.immunity=2.0;row.pursuit_next=float(party.state.elapsed)+3.0
    preload("res://party/chase_proximity.gd").reset(row)
    var escape:=0;var farthest:=-1.0
    for i in REFUGES.size():
     var distance:=refuge(i).distance_squared_to(hunter.global_position)
     if distance>farthest:farthest=distance;escape=i
    row.pursuit_last_refuge=escape
    party._effect(id,"rescue",refuge(escape),Vector2.ZERO)
    continue
  if float(row.get("pursuit_next",0))>float(party.state.elapsed):continue
  for i in REFUGES.size():
   if int(row.get("pursuit_last_refuge",-1))==i:continue
   if rider.global_position.distance_to(refuge(i))>3.2:continue
   row.points+=REFUGE_POINTS*multiplier();row.pursuit_escapes+=1;row.pursuit_last_refuge=i;row.pursuit_next=float(party.state.elapsed)+5.0;row.immunity=maxf(float(row.immunity),1.0)
   _seq(run,"escape_seq");var safe: Vector3=refuge(i);run.escape_at=[safe.x,safe.y+2.2,safe.z]
   break
 _lantern_tick(riders)
func final_heat() -> bool:
 var run: Dictionary=party.state.get("playground",{}).get("pursuit",{})
 return not run.is_empty() and int(run.get("heat",1))>=int(run.get("total",1)) and int(run.get("total",1))>1
func multiplier() -> int:return FINAL_MULTIPLIER if final_heat() else 1
func _seq(run: Dictionary,key: String):run[key]=mini(MAX_EVENT_COUNTER,int(run.get(key,0))+1)

func _lantern_spot(old: Vector2,riders: Dictionary) -> Array:
 var graph: AStar2D=game.downtown().graph;var ids: PackedInt64Array=graph.get_point_ids()
 var best:=Vector2(game.downtown().CENTER);var score:=-INF
 if ids.is_empty():return [best.x,best.y]
 var bounds:=Rect2(game.downtown().CENTER-game.downtown().HALF*.85,game.downtown().HALF*1.7)
 for i in LANTERN_SAMPLES:
  var point: Vector2=graph.get_point_position(ids[_rng.randi_range(0,ids.size()-1)])
  if not bounds.has_point(point) or graph.is_point_disabled(graph.get_closest_point(point)):continue
  var clearance:=INF
  for rider in riders.values():
   if is_instance_valid(rider):clearance=minf(clearance,point.distance_to(Vector2(rider.global_position.x,rider.global_position.z)))
  var near_refuge:=INF
  for spot: Vector2 in REFUGES:near_refuge=minf(near_refuge,point.distance_to(spot))
  # Lanterns gather around refuges, so snatching one also sets up a refuge run.
  var value:=-absf(minf(clearance,200.0)-LANTERN_IDEAL)+(LANTERN_REFUGE_PULL if near_refuge<LANTERN_REFUGE_RADIUS else 0.0)+(0.0 if not old.is_finite() or point.distance_to(old)>=LANTERN_MIN_HOP else -100.0)+(0.0 if clearance>=LANTERN_CLEARANCE else -50.0)+_rng.randf()*4.0
  if value>score:score=value;best=point
 return [best.x,best.y]

func lantern(index: int) -> Vector3:
 var spots: Array=party.state.get("playground",{}).get("pursuit",{}).get("lanterns",[])
 if index<0 or index>=spots.size():return Vector3.INF
 # Ground heights resolve once per lantern spot (when it moves), not every frame.
 var key:=Vector2(spots[index][0],spots[index][1])
 if not _ground_cache.has(key):
  if _ground_cache.size()>=64:_ground_cache.clear()
  _ground_cache[key]=game.downtown().ground(key)
 return _ground_cache[key]

func _lantern_tick(riders: Dictionary):
 var run: Dictionary=party.state.playground.pursuit;var spots: Array=run.get("lanterns",[])
 for id: String in party.state.roster:
  var row: Dictionary=party.state.roster[id];var rider: Node3D=riders.get(id)
  if row.searcher or not is_instance_valid(rider):continue
  for index in spots.size():
   var spot:=Vector2(spots[index][0],spots[index][1])
   if spot.distance_to(game._at(rider))>LANTERN_RADIUS or absf(rider.global_position.y-lantern(index).y)>2.5:continue
   row.points+=LANTERN_POINTS*multiplier();row.lanterns=int(row.get("lanterns",0))+1
   var at: Vector3=lantern(index);run.lantern_at=[at.x,at.y+1.4,at.z];_seq(run,"lantern_seq")
   spots[index]=_lantern_spot(spot,riders)
   break

func _build_lanterns():
 _lantern_nodes.clear();_ground_cache.clear()
 var glass:=StandardMaterial3D.new();glass.albedo_color=Color("ffd56a");glass.emission_enabled=true;glass.emission=Color("ffbf3a");glass.emission_energy_multiplier=2.2
 var cap:=StandardMaterial3D.new();cap.albedo_color=Color("3b2a1c")
 for i in LANTERNS:
  var root:=Node3D.new();root.name="PursuitLantern%d"%i;party._world.add_child(root)
  var body:=MeshInstance3D.new();var orb:=CylinderMesh.new();orb.top_radius=.26;orb.bottom_radius=.32;orb.height=.62;orb.radial_segments=8;body.mesh=orb;body.material_override=glass;body.position.y=1.15;root.add_child(body)
  var top:=MeshInstance3D.new();var lid:=CylinderMesh.new();lid.top_radius=.06;lid.bottom_radius=.36;lid.height=.18;lid.radial_segments=8;top.mesh=lid;top.material_override=cap;top.position.y=1.54;root.add_child(top)
  var halo:=MeshInstance3D.new();var ring:=TorusMesh.new();ring.inner_radius=1.25;ring.outer_radius=1.45;ring.rings=24;ring.ring_segments=4;halo.mesh=ring;halo.material_override=glass;halo.position.y=.05;halo.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;root.add_child(halo)
  _lantern_nodes.append(root)
 sync()

# Every peer places the lanterns from the snapshot; a bob makes them findable.
func sync():
 var t:=float(party.state.get("elapsed",0));var calm: bool=preload("res://player/feel_prefs.gd").reduce_motion()
 for i in _lantern_nodes.size():
  var node: Node3D=_lantern_nodes[i]
  if not is_instance_valid(node):continue
  var at:=lantern(i);node.visible=at.is_finite()
  if node.visible:node.position=at-Vector3.UP*1.15+Vector3.UP*(0.0 if calm else .12*sin(t*3.0+i));node.rotation.y=t*1.2+i

# CPU runners and runner guidance: the closest lantern the hunter is not
# nearer to; otherwise the next refuge.
func runner_target(id: String,rider: Node3D) -> Dictionary:
 var hunter: Node3D=party._riders().get(str(party.state.playground.pursuit.hunter))
 var best:=-1;var nearest:=INF
 for i in party.state.playground.pursuit.get("lanterns",[]).size():
  var at:=lantern(i);var mine:=rider.global_position.distance_to(at)
  if is_instance_valid(hunter) and hunter.global_position.distance_to(at)<mine*.8:continue
  if mine<nearest:nearest=mine;best=i
 var index:=destination(id,rider)
 # Points per metre: a lantern is +1, a scoring refuge +2. With the hunter near,
 # the refuge's protection makes it worth more still; on cooldown it scores nothing.
 var refuge_gap:=maxf(MIN_TARGET_GAP,rider.global_position.distance_to(refuge(index)))
 var refuge_points:=float(REFUGE_POINTS) if float(party.state.roster[id].get("pursuit_next",0))<=float(party.state.elapsed) else 0.0
 if is_instance_valid(hunter) and hunter.global_position.distance_to(rider.global_position)<HUNTER_NEAR:refuge_points=maxf(refuge_points,1.0)*REFUGE_SAFETY
 if best>=0 and LANTERN_POINTS/maxf(MIN_TARGET_GAP,nearest)>refuge_points/refuge_gap:
  return {"at":lantern(best),"label":"LANTERN +%d"%(LANTERN_POINTS*multiplier()),"color":Color("ffd56a")}
 return {"at":refuge(index),"label":NAMES[index].to_upper(),"color":Color("7cdfb7")}

func destination(id: String,rider: Node3D) -> int:
 var row: Dictionary=party.state.roster[id];var chosen:=0;var nearest:=INF
 for i in REFUGES.size():
  if i==int(row.get("pursuit_last_refuge",-1)):continue
  var gap:=rider.global_position.distance_squared_to(refuge(i))
  if gap<nearest:nearest=gap;chosen=i
 return chosen
func bot_goal(id: String,rider: Node3D) -> Vector3:
 var row: Dictionary=party.state.roster[id]
 if not row.searcher:
  var goal: Vector3=runner_target(id,rider).at
  return game.downtown().route(id,game._at(rider),Vector2(goal.x,goal.z))
 var target: Node3D;var nearest:=INF
 for other: String in party.state.roster:
  if other==id:continue
  var candidate: Node3D=party._riders().get(other)
  if not is_instance_valid(candidate) or float(party.state.roster[other].immunity)>0:continue
  var gap:=rider.global_position.distance_squared_to(candidate.global_position)
  if gap<nearest:target=candidate;nearest=gap
 if not is_instance_valid(target):return rider.global_position
 if nearest<9 and float(row.ready)<=party._clock:game.action(id,"use")
 if nearest<70 and game.downtown().clear_between(rider.global_position,target.global_position):return target.global_position
 return game.downtown().route(id,game._at(rider),game._at(target))
func status(id: String) -> String:
 var data: Dictionary=party.state.playground.pursuit;var row: Dictionary=party.state.roster[id]
 var bonus:=" · FINAL HEAT x2" if final_heat() else ""
 return "%d pts · %s · %ds%s"%[int(row.points),"Hunter: tags +3" if row.searcher else preload("res://party/chase_proximity.gd").status(row,multiplier())+" · Lanterns +1 · Refuges +2",ceili(float(data.left)),bonus]
func guidance(id: String) -> Dictionary:
 var rider: Node3D=party._riders().get(id)
 if not is_instance_valid(rider):return {}
 if not party.state.roster[id].searcher:
  return runner_target(id,rider)
 return {}
