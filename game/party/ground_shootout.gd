extends RefCounted
# A ground-level team sport: one clear tool, readable cover, fair recovery.
# Authority owns darts and tags; each local camera owns its indicated aim.
const CENTER:=Vector2(-950,-455)
const HALF:=Vector2(32,23)
const SHOT_SPEED:=24.0
const RETURN_PROTECTION:=2.4
const RETURN_LANES:=[-12.0,0.0,12.0]
const COLORS:=[Color("70baf0"),Color("e8c547")]
const COVER:=[
 {"at":Vector2(-23,0),"size":Vector3(2.4,2.4,8)},
 {"at":Vector2(23,0),"size":Vector3(2.4,2.4,8)},
 {"at":Vector2(-23,-12),"size":Vector3(2.4,2.4,6.4)},
 {"at":Vector2(-23,12),"size":Vector3(2.4,2.4,6.4)},
 {"at":Vector2(23,-12),"size":Vector3(2.4,2.4,6.4)},
 {"at":Vector2(23,12),"size":Vector3(2.4,2.4,6.4)},
 {"at":Vector2(-12,-10),"size":Vector3(2.8,2.3,7)},
 {"at":Vector2(-12,10),"size":Vector3(2.8,2.3,7)},
 {"at":Vector2(12,-10),"size":Vector3(2.8,2.3,7)},
 {"at":Vector2(12,10),"size":Vector3(2.8,2.3,7)},
 {"at":Vector2(0,0),"size":Vector3(4.2,2.6,9)},
 {"at":Vector2(-2,-17),"size":Vector3(8,1.05,2)},
 {"at":Vector2(2,17),"size":Vector3(8,1.05,2)}
]
var party: Node
var targets: Array=[] # Same indicated-target query, with no floating targets.
var _round:=-1
var floor_y:=0.0
var _paths: Dictionary={}
var _navigation:=AStar2D.new()
var _cover_bounds: Array[AABB]=[]
func _init(owner: Node):
 party=owner
 for block: Dictionary in COVER:
  var half:=Vector2(block.size.x,block.size.z)*.5+Vector2.ONE*.9
  _cover_bounds.append(AABB(Vector3(block.at.x-half.x,-1,block.at.y-half.y),Vector3(half.x*2,2,half.y*2)))
func center() -> Vector2:return CENTER
func floor_at(at: Vector2) -> Vector3:return party._ground(at)-Vector3.UP*1.12
func _ensure():
 if _round==int(party.state.round):return
 _round=int(party.state.round);floor_y=floor_at(center()).y;_paths.clear()
 if party._authority():party.state.shootout={"name":"Unity Park Foam Tag"}
func spawn(id: String,index: int) -> Vector3:
 _ensure()
 var team: int=party.team_of(id);var slot:=0
 for other: String in party.state.roster:
  if other==id:break
  if party.team_of(other)==team:slot+=1
 return floor_at(center()+Vector2(-27 if team==0 else 27,RETURN_LANES[slot%3]))+Vector3.UP*.03
func return_spot(id: String,riders: Dictionary) -> Vector3:
 # Three separated pockets each have two exits. Prefer a sheltered pocket
 # away from opponents; a camper cannot force every return to the same lane.
 var team: int=party.team_of(id);var best:=-INF;var assigned:=spawn(id,0);var chosen:=assigned
 for lane: float in RETURN_LANES:
  var local:=Vector2(-27 if team==0 else 27,lane);var score:=0.0;var nearest:=24.0
  for other: String in riders:
   if other==id or not is_instance_valid(riders[other]):continue
   var rival: Node3D=riders[other];var offset:=Vector2(rival.global_position.x,rival.global_position.z)-center()
   var distance:=local.distance_to(offset)
   if _teammate(id,other):
    if distance<3.0:score-=24.0
    continue
   nearest=minf(nearest,distance)
   if _clear_line(local,offset):score-=18.0
  score+=nearest
  # The ordinary assigned seat wins a true tie, keeping a dispersed crew.
  if absf(assigned.z-center().y-lane)<.1:score+=.05
  if score>best:best=score;chosen=floor_at(center()+local)+Vector3.UP*.03
 return chosen
func _return(id: String,riders: Dictionary):
 var row: Dictionary=party.state.roster[id]
 row.shield=RETURN_PROTECTION;row.shootout_returns=int(row.get("shootout_returns",0))+1
 row.shootout_notice={"text":"SAFE · CHOOSE AN EXIT","until":float(party.state.elapsed)+1.2}
 party._effect(id,"rescue",return_spot(id,riders),Vector2.ZERO)
func prepare_rider(rider: Node,_row: Dictionary):
 _ensure()
 # Preparation runs every physics tick. Assigning Player.mode rebuilds the
 # visual even when unchanged, invalidating the held-tool and physical poses.
 # Keep the live skeleton and body until an actual mode transition is needed.
 if rider.mode!="walk":rider.mode="walk"
 rider.allowed=["walk"]
 rider.party_stats={"speed":6.8,"accel":25.0,"turn":250.0,"hops":0};rider.air_hops_max=0
 var toy: Node3D=rider.get_node_or_null("PartyToy")
 if not is_instance_valid(toy):
  toy=preload("res://party/toy_visuals.gd").weapon("foam");toy.name="PartyToy";toy.set_meta("weapon","foam");toy.position=Vector3(.38,1.05,-.45);rider.add_child(toy)
func _cover(at: Vector2,size: Vector3,color: Color):
 var low:=INF;var high:=-INF
 for x in [-.5,0,.5]:
  for z in [-.5,0,.5]:
   var height:=floor_at(center()+at+Vector2(size.x*x,size.z*z)).y
   low=minf(low,height);high=maxf(high,height)
 # A deeper padded base is buried along the whole slope; no floating corners
 # or collider gaps under a long piece of cover.
 size.y+=high-low+.14
 var body:=StaticBody3D.new();body.position=Vector3(center().x+at.x,low-.12+size.y*.5,center().y+at.y);party._world.add_child(body)
 var collision:=CollisionShape3D.new();var shape:=BoxShape3D.new();shape.size=size;collision.shape=shape;body.add_child(collision)
 var art: Script=preload("res://party/arena_art.gd")
 art._batch(body,[art._part(art._box(size))],art.mat("foam",color))
 var trim: Array=[]
 for x in [-1,1]:
  for z in [-1,1]:trim.append(art._part(art._box(Vector3(.12,size.y+.04,.12)),Vector3(x*(size.x*.5-.025),0,z*(size.z*.5-.025))))
 art._batch(body,trim,art.mat("rubber",Color("284b49")))
 var bands: Array=[]
 for side in [-1,1]:bands.append(art._part(art._box(Vector3(size.x+.03,.09,size.z+.03)),Vector3(0,side*size.y*.31,0)))
 art._batch(body,bands,art.mat("fabric",Color("f5e6bd")))
func build_world():
 _ensure()
 var world: Node=party.main.get_node_or_null("World")
 if world:
  var lease:=preload("res://party/scenery_lease.gd").new();party._world.add_child(lease);lease.setup(world,Rect2(center()-HALF-Vector2.ONE*2,HALF*2+Vector2.ONE*4),true)
 # Follow the actual lawn, including a matching physical surface. This is
 # never a floating stage; the low boundary and cover sit on the same ground.
 var surface:=SurfaceTool.new();surface.begin(Mesh.PRIMITIVE_TRIANGLES)
 for x in 16:
  for z in 12:
   var a:=center()-HALF+Vector2(x*4,z*HALF.y/6);var b:=a+Vector2(4,0);var c:=b+Vector2(0,HALF.y/6);var d:=a+Vector2(0,HALF.y/6)
   for at: Vector2 in [a,b,c,a,c,d]:surface.set_uv((at-center())*.22);surface.add_vertex(floor_at(at))
 surface.generate_normals();var mesh:=surface.commit()
 var grass:=MeshInstance3D.new();grass.name="FoamTagLawn";grass.mesh=mesh;grass.material_override=preload("res://party/arena_art.gd").mat("grass",Color("688f57"));party._world.add_child(grass)
 var ground_body:=StaticBody3D.new();ground_body.name="FoamTagGround";var ground_shape:=CollisionShape3D.new();ground_shape.shape=mesh.create_trimesh_shape();ground_body.add_child(ground_shape);party._world.add_child(ground_body)
 for i in COVER.size():_cover(COVER[i].at,COVER[i].size,COLORS[0] if COVER[i].at.x< -18 else COLORS[1] if COVER[i].at.x>18 else Color("76a99a") if i%2==0 else Color("c99965"))
 for team in 2:
  for lane: float in RETURN_LANES:
   var ring:=TorusMesh.new();ring.inner_radius=1.05;ring.outer_radius=1.17;ring.rings=24;ring.ring_segments=4
   party._mesh(ring,floor_at(center()+Vector2(-27 if team==0 else 27,lane))+Vector3.UP*.025,COLORS[team],party._world)
 for side in [-1,1]:
  for x in range(-28,29,8):_cover(Vector2(x,side*HALF.y),Vector3(7.8,1.1,.6),Color("5e8472"))
  for z in [-18,-9,0,9,18]:_cover(Vector2(side*HALF.x,z),Vector3(.6,1.1,8.8),COLORS[0] if side<0 else COLORS[1])
 _build_navigation()
 var layer:=CanvasLayer.new();layer.name="ShootoutAimLayer";layer.layer=5;party._world.add_child(layer)
 var feedback:=preload("res://party/bounce_feedback.gd").new();feedback.name="ShootoutAimFeedback";feedback.game=self;layer.add_child(feedback)
func _allowed(id: String) -> bool:
 return party._authority() and party.state.get("phase","")=="playing" and not party.state.get("circuit_paused",false) and not party.get_tree().paused and not party.preparing_round() and party.state.roster.has(id) and not party.state.roster[id].get("eliminated",false)
func action(id: String,which: String) -> bool:
 if not _allowed(id):return true
 var row: Dictionary=party.state.roster[id];var rider: Node3D=party._riders().get(id)
 if not is_instance_valid(rider):return true
 if which in ["interact","rescue"]:
  if party._clock>=float(row.get("return_ready",0)):
   row.return_ready=party._clock+4;_return(id,party._riders())
  return true
 if which!="use" or party._clock<float(row.ready):return true
 var aim: Vector3=rider.get_meta("party_shot_aim",rider.get_meta("bot_aim",-rider.global_basis.z))
 if not aim.is_finite() or aim.length_squared()<.001:return true
 row.ready=party._clock+.50;row.shield=0.0;row.shot_seq=int(row.get("shot_seq",0))+1
 if str(row.get("shootout_notice",{}).get("text","")).begins_with("SAFE"):row.erase("shootout_notice")
 var origin:=rider.global_position+Vector3.UP
 party.projectiles.append({"owner":id,"at":origin,"vel":aim.normalized()*SHOT_SPEED,"life":1.95,"weapon":"foam"});party._shot(origin,aim.normalized(),"foam")
 return true
func award_tag(attacker: String,target: String):
 if not _allowed(attacker) or not party.state.roster.has(target) or _teammate(attacker,target):return
 var row: Dictionary=party.state.roster[attacker]
 row.points=int(row.points)+1;row.shootout_notice={"text":"+1 TAG","until":float(party.state.elapsed)+1.0}
 party.state.roster[target].shootout_tagged_until=float(party.state.elapsed)+.8
func tick(dt: float,riders: Dictionary):
 if not party._authority():return
 for id: String in party.state.roster:
  var rider: Node3D=riders.get(id)
  if not is_instance_valid(rider):continue
  var at:=Vector2(rider.global_position.x,rider.global_position.z)
  if not rider.global_position.is_finite() or rider.global_position.y<floor_y-6 or not Rect2(center()-HALF-Vector2.ONE*5,HALF*2+Vector2.ONE*10).has_point(at):
   _return(id,riders)
 party._projectile_tick(dt,riders)
func sync_visuals():pass
func finished() -> bool:return false
func ahead(a: String,b: String) -> bool:return int(party.state.roster[a].points)>int(party.state.roster[b].points)
func team_score(team: int) -> float:
 var score:=0.0
 for id: String in party.state.roster:
  if party.team_of(id)==team:score+=int(party.state.roster[id].points)
 return score
func status(id: String) -> String:
 var row: Dictionary=party.state.roster[id];var notice: Dictionary=row.get("shootout_notice",{})
 var elapsed:=float(party.state.get("elapsed",0));var cue:="TAGGED" if float(row.get("shootout_tagged_until",0))>elapsed else str(notice.get("text","")) if float(notice.get("until",0))>elapsed else "SAFE" if float(row.get("shield",0))>0 else ""
 return "%s · %d tags"%["Blue" if party.team_of(id)==0 else "Gold",int(row.points)]+(" · "+cue if cue!="" else "")
func camera_points() -> Array:return []
func camera_target(_id: String) -> Vector3:return Vector3.INF
func _teammate(a: String,b: String) -> bool:return party.team_of(a)==party.team_of(b)
func projectile_speed() -> float:return SHOT_SPEED
func local_aim_solution(rider: Node3D) -> Dictionary:
 var shared: bool=is_instance_valid(party.get("_arena_camera")) and party._arena_camera.enabled()
 var camera: Camera3D=local_aim_camera(rider)
 var raw: Vector3=-rider.global_basis.z if shared or not is_instance_valid(camera) else -camera.global_basis.z
 if shared:raw.y=0
 var origin:=rider.global_position+Vector3.UP;var point:=origin+raw*46.0
 if not shared and is_instance_valid(camera):
  var exclusions: Array[RID]=[]
  for actor: Node3D in party._riders().values():
   if actor is CollisionObject3D:exclusions.append(actor.get_rid())
  # The over-shoulder camera and muzzle are not at the same position. Trace
  # the center crosshair first, then converge the dart onto that world point.
  # Parallel muzzle rays made downward aim hit the ground too early.
  point=camera.global_position+raw*(46.0+camera.global_position.distance_to(origin))
  var hit: Dictionary=party.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(camera.global_position,point,1,exclusions))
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
func opponent(id: String,rider: Node3D) -> Node3D:
 var best: Node3D;var nearest:=INF
 for other: String in party.state.roster:
  if other==id or _teammate(id,other) or party.state.roster[other].get("eliminated",false):continue
  var actor: Node3D=party._riders().get(other)
  if not is_instance_valid(actor):continue
  var distance:=rider.global_position.distance_squared_to(actor.global_position)
  if distance<nearest:nearest=distance;best=actor
 return best
func _clear_line(a: Vector2,b: Vector2) -> bool:
 var start:=Vector3(a.x,0,a.y);var finish:=Vector3(b.x,0,b.y)
 for bounds: AABB in _cover_bounds:
  if bounds.has_point(start) or bounds.has_point(finish) or bounds.intersects_segment(start,finish)!=null:return false
 return true
func _build_navigation():
 _navigation.clear()
 for x in range(-27,28,6):
  for z in range(-18,19,6):
   var at:=Vector2(x,z)
   if _clear_line(at,at):_navigation.add_point(_navigation.get_available_point_id(),at)
 var ids:=_navigation.get_point_ids()
 for i in ids.size():
  for j in range(i+1,ids.size()):
   var a:=_navigation.get_point_position(ids[i]);var b:=_navigation.get_point_position(ids[j])
   if a.distance_to(b)<9 and _clear_line(a,b):_navigation.connect_points(ids[i],ids[j])
func bot_goal(id: String,rider: Node3D) -> Vector3:
 var target: Node3D=opponent(id,rider)
 if not is_instance_valid(target):return floor_at(center())
 var from:=Vector2(rider.global_position.x,rider.global_position.z)-center();var to:=Vector2(target.global_position.x,target.global_position.z)-center()
 var delta: Vector2=to-from;var side:=Vector2(-delta.y,delta.x).normalized()
 var desired:=to-delta.normalized()*12+side*(5 if posmod(id.hash(),2)==0 else -5)
 desired=desired.clamp(-HALF+Vector2.ONE*4,HALF-Vector2.ONE*4)
 if _clear_line(from,desired):return floor_at(center()+desired)
 if _navigation.get_point_count()==0:_build_navigation()
 var memory: Dictionary=_paths.get(id,{"until":-1.0,"path":PackedVector2Array(),"index":0})
 if float(party._clock)>=float(memory.until):
  memory.path=_navigation.get_point_path(_navigation.get_closest_point(from),_navigation.get_closest_point(desired));memory.index=0;memory.until=float(party._clock)+.8;_paths[id]=memory
 var path: PackedVector2Array=memory.path
 while int(memory.index)<path.size() and from.distance_to(path[int(memory.index)])<=1.5:memory.index=int(memory.index)+1
 if int(memory.index)<path.size() and _clear_line(from,path[int(memory.index)]):return floor_at(center()+path[int(memory.index)])
 return floor_at(center()+(_navigation.get_point_position(_navigation.get_closest_point(from))))
