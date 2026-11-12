extends RefCounted
# A connected route network follows the real downtown sidewalks, plazas and streets.
# Buildings remain the hiding places; seekers only remember hiders they have seen.
const CENTER:=Vector2(127.5,-367.5)
const HALF:=Vector2(172.5,157.5)
const SPAWNS:=[Vector2(145,-451),Vector2(86.22,-340.27),Vector2(214,-304),Vector2(60,-495),Vector2(-20,-382),Vector2(233,-431)]
const HIDES:=[Vector2(95,-355),Vector2(106,-426),Vector2(218,-521),Vector2(31,-249),Vector2(-18,-391),Vector2(233,-434),Vector2(274,-371),Vector2(64,-498)]
const SCREENS:=[[Vector2(95,-355),Vector3(5,2.0,.35)],[Vector2(106,-426),Vector3(.35,2.0,4)]]
# b93 separate-screen hiding: every hider is pinged to the searchers on a
# timer that tightens through the round, so finding stays fair and the end
# builds. Hiders see the same countdown (status) and can relocate before it.
const PING_FIRST:=20.0
const PING_MIN:=7.0
const PING_SHRINK:=.78
const PING_SHOW:=2.5           # s a ping stays on searcher guidance
const PING_MEMORY:=5.0         # s a CPU searcher keeps heading for a ping
const MAX_EVENT_COUNTER:=1000000000
var party: Node
var graph:=AStar2D.new()
var memory: Dictionary={}
var points: Array=[]
var _routes: Dictionary={}
func _init(owner: Node):
 party=owner
 var catalog: Variant=JSON.parse_string(FileAccess.get_file_as_string("res://data/party_downtown.json"))
 if catalog is Dictionary:
  points=catalog.get("points",[])
  for i in points.size(): graph.add_point(i,Vector2(points[i][0],points[i][1]))
  for edge in catalog.get("edges",[]):
   if int(edge[0])!=int(edge[1]): graph.connect_points(int(edge[0]),int(edge[1]))
  _avoid_screens()
func ground(xz: Vector2) -> Vector3: return party._ground(xz)
func nearest(xz: Vector2) -> Vector2:
 var id:=graph.get_closest_point(xz)
 return graph.get_point_position(id) if id>=0 else CENTER
func safe_recovery(xz: Vector2) -> Vector3: return ground(nearest(xz))
func spawn(index: int,searcher: bool) -> Vector3:
 var point: Vector2=SPAWNS[0] if searcher else SPAWNS[1+posmod(index,SPAWNS.size()-1)]
 return safe_recovery(point)
func route(key: String,from: Vector2,to: Vector2) -> Vector3:
 var start:=graph.get_closest_point(from)
 var finish:=graph.get_closest_point(to)
 if start<0 or finish<0: return ground(from)
 var data: Dictionary=_routes.get(key,{})
 if data.get("finish",-1)!=finish or data.get("expires",0.0)<party._clock:
  data={"finish":finish,"expires":party._clock+.6,"path":graph.get_point_path(start,finish)}
  _routes[key]=data
 var path: PackedVector2Array=data.path
 # Pick the next nearby corner, rather than asking a walker to turn around at
 # the point behind them. Every later segment still belongs to a real path.
 while path.size()>1 and from.distance_to(path[0])<3.2: path.remove_at(0)
 data.path=path
 return ground(path[0]) if not path.is_empty() else ground(nearest(to))
func clear_between(from: Vector3,to: Vector3) -> bool:
 var query:=PhysicsRayQueryParameters3D.create(from+Vector3.UP*.9,to+Vector3.UP*.9,1)
 var excluded: Array[RID]=[]
 for rider in party._riders().values():
  if rider is CollisionObject3D: excluded.append(rider.get_rid())
 query.exclude=excluded
 return party.get_world_3d().direct_space_state.intersect_ray(query).is_empty()
func visible_targets(id: String,rider: Node3D,wants_searchers: bool) -> Array:
 var result: Array=[]
 for other in party.state.roster:
  if other==id or bool(party.state.roster[other].searcher)!=wants_searchers: continue
  var actor: Node3D=party._riders().get(other)
  if not is_instance_valid(actor) or rider.global_position.distance_squared_to(actor.global_position)>34*34: continue
  if clear_between(rider.global_position,actor.global_position): result.append(actor)
 result.sort_custom(func(a,b): return rider.global_position.distance_squared_to(a.global_position)<rider.global_position.distance_squared_to(b.global_position))
 return result
func bot_goal(id: String,rider: Node3D) -> Vector3:
 var row: Dictionary=party.state.roster[id]
 var at:=Vector2(rider.global_position.x,rider.global_position.z)
 var entry: Dictionary=memory.get(id,{"seen_until":0.0,"target":nearest(at),"next_hide":0.0})
 var visible:=visible_targets(id,rider,not bool(row.searcher))
 if row.searcher:
  if not visible.is_empty():
   var target: Node3D=visible[0]
   entry.target=Vector2(target.global_position.x,target.global_position.z)
   entry.seen_until=party._clock+5.0
   if rider.global_position.distance_squared_to(target.global_position)<9 and float(row.ready)<=party._clock: party._game_module().action(id,"use")
   memory[id]=entry
   return target.global_position if rider.global_position.distance_squared_to(target.global_position)<9*9 else route(id,at,entry.target)
  var ping:=nearest_ping(rider.global_position)
  if ping.is_finite():entry.target=Vector2(ping.x,ping.z);entry.seen_until=party._clock+PING_MEMORY
  elif party._clock>float(entry.seen_until):
   # Patrol different blocks, not the exact coordinates of an unseen human.
   entry.target=HIDES[posmod(floori(party._clock/12)+id.hash(),HIDES.size())]
  memory[id]=entry
  return route(id,at,entry.target)
 if not visible.is_empty():
  var searcher: Node3D=visible[0]
  var from:=Vector2(searcher.global_position.x,searcher.global_position.z)
  var best: Vector2=HIDES[0]; var score:=-INF
  for candidate: Vector2 in HIDES:
   var value: float=candidate.distance_to(from)-candidate.distance_to(at)*.45
   if value>score: best=candidate; score=value
  entry.target=best; entry.next_hide=party._clock+9.0
 elif party._clock>float(entry.next_hide):
  entry.target=HIDES[posmod(floori(party._clock/18)+id.hash(),HIDES.size())]
  entry.next_hide=party._clock+18.0
 memory[id]=entry
 if at.distance_to(nearest(entry.target))<2.0: return rider.global_position
 return route(id,at,entry.target)
func solo_goal(from: Vector2,to: Vector2) -> Vector3: return route("solo",from,to)

func ping_tick(dt: float,survivors: Array,riders: Dictionary):
 var game: Dictionary=party.state.playground
 game.ping_left=float(game.get("ping_left",PING_FIRST))-dt
 if float(game.ping_left)>0:return
 game.ping_every=maxf(PING_MIN,float(game.get("ping_every",PING_FIRST))*PING_SHRINK);game.ping_left=game.ping_every
 var spots: Array=[]
 for id in survivors:
  var rider: Node3D=riders.get(id)
  if is_instance_valid(rider) and rider.global_position.is_finite():spots.append([rider.global_position.x,rider.global_position.y,rider.global_position.z])
 game.pings=spots;game.ping_until=float(party.state.elapsed)+PING_SHOW
 game.ping_seq=mini(MAX_EVENT_COUNTER,int(game.get("ping_seq",0))+1)

func nearest_ping(from: Vector3) -> Vector3:
 var game: Dictionary=party.state.get("playground",{})
 if float(game.get("ping_until",-1))<float(party.state.get("elapsed",0)):return Vector3.INF
 var best:=Vector3.INF
 for raw in game.get("pings",[]):
  var at:=Vector3(raw[0],raw[1],raw[2])
  if not best.is_finite() or from.distance_squared_to(at)<from.distance_squared_to(best):best=at
 return best
func build_world(public_pursuit:=false):
 memory.clear(); _routes.clear()
 var fx:=preload("res://party/downtown_fx.gd").new();fx.name="DowntownFX";fx.party=party;party._world.add_child(fx)
 # Short boundary pennants follow the ground; no enormous floating field line.
 for axis in 2:
  var span: float=HALF.x if axis==0 else HALF.y
  var count:=ceili(span*2/24)
  for side in [-1,1]:
   for i in count+1:
    var d:=lerpf(-span,span,float(i)/count)
    var offset:=Vector2(d,side*HALF.y) if axis==0 else Vector2(side*HALF.x,d)
    var pole:=CylinderMesh.new(); pole.top_radius=.045; pole.bottom_radius=.045; pole.height=2.2
    var at:=ground(CENTER+offset)
    party._mesh(pole,at-Vector3.UP*.1,Color("f5eacb"),party._world)
    var pennant:=PrismMesh.new(); pennant.size=Vector3(.7,.5,.08)
    party._mesh(pennant,at+Vector3.UP*.7,Color("f08a6c"),party._world)
 for i in ([] if public_pursuit else range(1,SPAWNS.size())):
  var at:=safe_recovery(SPAWNS[i])
  party._sign(at,["COURT PLAZA","BROWN STREET","McBEE CORNER","LAURENS ALLEY","POINSETT BLOCK"][i-1])
 # Lean open plaza screens add close cover; each has several metres of escape
 # space around both ends. Keep the central pedestrian route unobstructed.
 for entry in SCREENS:
  var at: Vector2=entry[0]; var size: Vector3=entry[1]
  var position: Vector3=ground(at)-Vector3.UP*1.2+Vector3.UP*size.y*.5
  var body:=StaticBody3D.new(); body.name="PlazaHideScreen"; body.position=position
  var shape:=CollisionShape3D.new(); var box:=BoxShape3D.new(); box.size=size; shape.shape=box; body.add_child(shape); party._world.add_child(body)
  var mesh:=BoxMesh.new(); mesh.size=size; party._mesh(mesh,Vector3.ZERO,Color("3f6660"),body)

func _avoid_screens():
 for entry in SCREENS:
  var at: Vector2=entry[0]; var size: Vector3=entry[1]
  var rect:=Rect2(at-Vector2(size.x,size.z)*.5-Vector2.ONE*.7,Vector2(size.x,size.z)+Vector2.ONE*1.4)
  for id in graph.get_point_ids():
   if rect.has_point(graph.get_point_position(id)): graph.set_point_disabled(id)
