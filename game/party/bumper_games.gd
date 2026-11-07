extends RefCounted
# Bumper hazards and inventory are authoritative; the perforated roof has no floor under its holes.
const HOLES := [Vector2(-8,0),Vector2(8,0),Vector2(0,-8),Vector2(0,8)]
const HOLE_HALF := 3.0
const POSTS := [Vector2(-14,10),Vector2(14,-10),Vector2(-10,-14),Vector2(10,14)]
const PICKUPS := [Vector2(13,7.5),Vector2(0,15),Vector2(-13,7.5),Vector2(-13,-7.5),Vector2(0,-15),Vector2(13,-7.5)]
const ITEMS := ["bumper_boost","bumper_shield","bumper_ram","bumper_pulse"]
const NAMES := {"bumper_boost":"Turbo · speed burst","bumper_shield":"Bubble · block bumps","bumper_ram":"Ram · stronger shove","bumper_pulse":"Shockwave · push nearby rivals"}
const SWEEP_RATE := .58
const SWEEP_REACH := 16.0
var party: Node
var seen_round := -1
var sweep: Node3D
var bubbles: Dictionary={}
var ram_rings: Dictionary={}
var nav:=AStar2D.new()
var _last_snapshot:=-1.0
var _snapshot_msec:=0
func _init(owner: Node): party=owner
func origin() -> Vector3: return party.bumper_origin() if party.has_method("bumper_origin") else party.TOWER
func floor_y() -> float: return origin().y-.525
func _ensure():
 if party.state.get("kind","")!="bumper": return
 if seen_round==int(party.state.round): return
 seen_round=int(party.state.round)
 _last_snapshot=-1.0
 if not party._authority(): return
 if not party.state.has("bumper"):
  party.state.bumper={"pickups":[0.0,0.0,0.0,0.0,0.0,0.0]}
 for row in party.state.roster.values():
  if not row.has("ram_until"): row.ram_until=0.0
  if not row.has("sweep_ready"): row.sweep_ready=0.0
  if not row.has("bumper_picks"): row.bumper_picks=0
func spawn(index: int) -> Vector3:
 var angle:=PI/12+index*TAU/maxi(2,party.state.roster.size())
 return origin()+Vector3(cos(angle)*15,0,sin(angle)*15)
func _xz(at: Vector3) -> Vector2: return Vector2(at.x-origin().x,at.z-origin().z)
func _wide(z: float) -> float: return minf(18.0,28.0-absf(z))
func safe_planar(at: Vector2,margin:=.8) -> bool:
 if not at.is_finite() or absf(at.y)>18-margin or absf(at.x)>18-margin or absf(at.x)+absf(at.y)>28-margin*1.4: return false
 for hole: Vector2 in HOLES:
  if absf(at.x-hole.x)<HOLE_HALF+margin and absf(at.y-hole.y)<HOLE_HALF+margin: return false
 if at.length()<1.4+margin: return false
 for post: Vector2 in POSTS:
  if at.distance_to(post)<1.05+margin: return false
 return true
func _segment_safe(a: Vector2,b: Vector2) -> bool:
 var count:=maxi(1,ceili(a.distance_to(b)/.45))
 for i in count+1:
  if not safe_planar(a.lerp(b,float(i)/count)): return false
 return true
func _build_nav():
 nav.clear()
 var coords: Dictionary={}
 for x in range(-16,17,2):
  for z in range(-16,17,2):
   var at:=Vector2(x,z)
   if not safe_planar(at): continue
   var id:=nav.get_available_point_id(); nav.add_point(id,at); coords[Vector2i(x,z)]=id
 for cell: Vector2i in coords:
  for step in [Vector2i(2,0),Vector2i(0,2),Vector2i(2,2),Vector2i(2,-2)]:
   var next: Vector2i=cell+step
   if coords.has(next) and _segment_safe(Vector2(cell),Vector2(next)): nav.connect_points(coords[cell],coords[next])
func _poly_slab(poly: Array,body: StaticBody3D,color: Color):
 var points:=PackedVector3Array()
 for height in [-.175,.175]:
  for at: Vector2 in poly: points.append(Vector3(at.x,height,at.y))
 var shape:=ConvexPolygonShape3D.new(); shape.points=points
 var collision:=CollisionShape3D.new(); collision.shape=shape; body.add_child(collision)
 var tool:=SurfaceTool.new(); tool.begin(Mesh.PRIMITIVE_TRIANGLES)
 # Closed convex prisms: top, underside and all side faces are solid.
 for face in [[4,5,6,7],[3,2,1,0],[0,1,5,4],[1,2,6,5],[2,3,7,6],[3,0,4,7]]:
  var normal: Vector3=(points[face[1]]-points[face[0]]).cross(points[face[2]]-points[face[0]]).normalized()
  if face[0]==4: normal=Vector3.UP
  if face[0]==3 and face[1]==2: normal=Vector3.DOWN
  for index in [0,1,2,0,2,3]:
   tool.set_normal(normal); tool.add_vertex(points[face[index]])
 var mesh: MeshInstance3D=party._mesh(tool.commit(),Vector3.ZERO,color,body)
 mesh.material_override.cull_mode=BaseMaterial3D.CULL_DISABLED
 mesh.material_override.emission_enabled=false
func _box(size: Vector3,at: Vector3,color: Color,parent: Node,solid:=false) -> MeshInstance3D:
 var mesh:=BoxMesh.new(); mesh.size=size
 if solid:
  var body:=StaticBody3D.new(); body.position=at; parent.add_child(body)
  var shape:=CollisionShape3D.new(); var box:=BoxShape3D.new(); box.size=size; shape.shape=box; body.add_child(shape)
  return party._mesh(mesh,Vector3.ZERO,color,body)
 return party._mesh(mesh,at,color,parent)
func build_world():
 _ensure(); bubbles.clear(); ram_rings.clear()
 var body:=StaticBody3D.new(); body.name="BumperPlatform"; body.position=Vector3(origin().x,floor_y()-.175,origin().z); party._world.add_child(body)
 var edges: Array=[-18.0,-11.0,-10.0,-5.0,-3.0,3.0,5.0,10.0,11.0,18.0]
 for band in edges.size()-1:
  var z0: float=edges[band]; var z1: float=edges[band+1]; var middle: float=(z0+z1)*.5
  var cuts: Array=[]
  for hole: Vector2 in HOLES:
   if middle>hole.y-HOLE_HALF and middle<hole.y+HOLE_HALF: cuts.append([hole.x-HOLE_HALF,hole.x+HOLE_HALF])
  cuts.sort_custom(func(a,b): return a[0]<b[0])
  var from: float=-100.0
  cuts.append([100.0,100.0])
  for cut: Array in cuts:
   var left0:=maxf(from,-_wide(z0)); var left1:=maxf(from,-_wide(z1))
   var right0:=minf(float(cut[0]),_wide(z0)); var right1:=minf(float(cut[0]),_wide(z1))
   if right0-left0>.01 and right1-left1>.01:
    _poly_slab([Vector2(left0,z0),Vector2(right0,z0),Vector2(right1,z1),Vector2(left1,z1)],body,Color("416e72") if band%2==0 else Color("355e66"))
   from=float(cut[1])
 for hole: Vector2 in HOLES:
  for side in [-1,1]:
   for axis in 2:
    var offset:=Vector2(side*(HOLE_HALF+.1),0) if axis==0 else Vector2(0,side*(HOLE_HALF+.1))
    var at:=Vector3(origin().x+hole.x+offset.x,floor_y()+.025,origin().z+hole.y+offset.y)
    _box(Vector3(.22,.06,6.4) if axis==0 else Vector3(6.4,.06,.22),at,Color("ffdf70"),party._world)
    _box(Vector3(.035,1.4,6) if axis==0 else Vector3(6,1.4,.035),at-Vector3.UP*.73,Color("18242a"),party._world)
  for stripe in range(-2,3):
   for side in [-1,1]:
    _box(Vector3(.45,.025,.35),Vector3(origin().x+hole.x+stripe,floor_y()+.08,origin().z+hole.y+side*3.13),Color("f08a6c"),party._world)
 for post: Vector2 in POSTS+[Vector2.ZERO]:
  var center: bool=post==Vector2.ZERO
  var at:=Vector3(origin().x+post.x,floor_y()+.8,origin().z+post.y)
  var obstacle:=StaticBody3D.new(); obstacle.position=at; party._world.add_child(obstacle)
  var shape:=CollisionShape3D.new(); var cylinder:=CylinderShape3D.new(); cylinder.radius=1.4 if center else 1.05; cylinder.height=1.6; shape.shape=cylinder; obstacle.add_child(shape)
  var mesh:=CylinderMesh.new(); mesh.top_radius=cylinder.radius; mesh.bottom_radius=cylinder.radius; mesh.height=1.6
  party._mesh(mesh,Vector3.ZERO,Color("f08a6c") if center else Color("b59cf0"),obstacle)
  var cap:=TorusMesh.new(); cap.inner_radius=cylinder.radius-.08; cap.outer_radius=cylinder.radius+.10
  party._mesh(cap,Vector3.UP*.78,Color("ffe77b"),obstacle)
 sweep=Node3D.new(); sweep.name="BumperSweeper"; sweep.position=Vector3(origin().x,floor_y()+.95,origin().z); party._world.add_child(sweep)
 for side in [-1,1]:
  _box(Vector3(14.5,.35,.60),Vector3(side*8.75,0,0),Color("f08a6c"),sweep)
  for stripe in 12: _box(Vector3(.35,.04,.68),Vector3(side*(2.2+stripe*1.1),.2,0),Color("ffe77b"),sweep)
 # Low hop ramps give a deliberate route over danger rather than a sealed corridor.
 for side in [-1,1]:
  var ramp: MeshInstance3D=_box(Vector3(3,.25,4),Vector3(origin().x+side*7,floor_y()+.36,origin().z-side*13),Color("70baf0"),party._world,true)
  ramp.get_parent().rotation.x=side*.18
 if party.state.config.get("items",true):
  for offset: Vector2 in PICKUPS:
   party._station(Vector3(origin().x+offset.x,floor_y()+1.2,origin().z+offset.y),"gift","Bumper surprise")
 for id in party.state.roster:
  var sphere:=SphereMesh.new(); sphere.radius=1.15; sphere.height=2.3
  var bubble: MeshInstance3D=party._mesh(sphere,Vector3.ZERO,Color(.3,.85,1,.16),party._world)
  bubble.material_override.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA; bubble.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
  bubbles[id]=bubble
  var ring:=TorusMesh.new(); ring.inner_radius=.85; ring.outer_radius=1.03
  ram_rings[id]=party._mesh(ring,Vector3.ZERO,Color("ff9b4b"),party._world)
 party._sign(Vector3(origin().x,floor_y()+6,origin().z),"BUMPER MAYHEM\nDodge holes · Hop the sweeper · Touch baskets for items")
 _build_nav(); sync_visuals()
func _visual_time() -> float:
 var elapsed:=float(party.state.get("elapsed",0))
 if party._authority(): return elapsed
 var now:=Time.get_ticks_msec()
 if not is_equal_approx(elapsed,_last_snapshot): _last_snapshot=elapsed; _snapshot_msec=now
 if party.state.get("phase","")!="playing" or party.state.get("circuit_paused",false) or party.get_tree().paused: return elapsed
 return elapsed+clampf((now-_snapshot_msec)/1000.0,0,.25)
func sync_visuals():
 if party.state.get("kind","")!="bumper" or not party.state.has("bumper"): return
 var elapsed:=_visual_time()
 if is_instance_valid(sweep): sweep.rotation.y=-elapsed*SWEEP_RATE
 var riders: Dictionary=party._riders()
 for id in bubbles:
  var rider: Node3D=riders.get(id); var row: Dictionary=party.state.roster.get(id,{})
  if not is_instance_valid(bubbles[id]): continue
  var active: bool=is_instance_valid(rider) and not row.is_empty() and not row.eliminated
  bubbles[id].visible=active and float(row.get("shield",0))>0
  ram_rings[id].visible=active and float(row.get("ram_until",0))>float(party.state.elapsed)
  if active:
   bubbles[id].position=rider.global_position+Vector3.UP*.9
   ram_rings[id].position=rider.global_position+Vector3.UP*.08
 for index in mini(party.stations.size(),PICKUPS.size()):
  var ready: bool=float(party.state.bumper.pickups[index])<=float(party.state.elapsed)
  party.stations[index].model.visible=ready
  party.stations[index].tag.visible=ready
func _allowed(id: String) -> bool:
 return party._authority() and party.state.get("kind","")=="bumper" and party.state.get("phase","")=="playing" and not party.get_tree().paused and not party.state.get("circuit_paused",false) and party.state.roster.has(id) and not party.state.roster[id].eliminated
func _clear_between(a: Node3D,b: Node3D) -> bool:
 var excluded: Array[RID]=[]
 for rider in party._riders().values():
  if rider is CollisionObject3D: excluded.append(rider.get_rid())
 var query:=PhysicsRayQueryParameters3D.create(a.global_position+Vector3.UP*.9,b.global_position+Vector3.UP*.9,1,excluded)
 return party.get_world_3d().direct_space_state.intersect_ray(query).is_empty()
func action(id: String,which: String) -> bool:
 _ensure()
 if not _allowed(id) or not party.state.config.get("items",true): return true
 var row: Dictionary=party.state.roster[id]
 if which!="use" or party._clock<float(row.ready) or row.item not in ITEMS: return true
 var rider: Node3D=party._riders().get(id)
 if not is_instance_valid(rider): return true
 var item: String=row.item; row.item=""; row.ready=party._clock+.65
 match item:
  "bumper_boost": row.boost=3.0
  "bumper_shield": row.shield=maxf(float(row.shield),5.0)
  "bumper_ram": row.ram_until=float(party.state.elapsed)+6.0
  "bumper_pulse":
   for other in party.state.roster:
    var target: Node3D=party._riders().get(other); var enemy: Dictionary=party.state.roster[other]
    if other==id or enemy.eliminated or float(enemy.shield)>0 or not is_instance_valid(target): continue
    var delta: Vector3=target.global_position-rider.global_position
    if delta.length()>8 or not _clear_between(rider,target): continue
    var push:=Vector2(delta.x,delta.z).normalized()
    if push.length_squared()<.1: push=Vector2.RIGHT
    party._effect(other,"hit",Vector3.ZERO,push*(19.0 if party.state.config.gentle else 26.0)); enemy.shield=1.0
 sync_visuals(); return true
func tick(dt: float,riders: Dictionary):
 _ensure()
 if not party._authority() or party.state.get("kind","")!="bumper" or party.state.get("phase","")!="playing" or party.get_tree().paused or party.state.get("circuit_paused",false): return
 var elapsed:=float(party.state.elapsed)
 for id in party.state.roster:
  var row: Dictionary=party.state.roster[id]; var rider: Node3D=riders.get(id)
  if not is_instance_valid(rider) or row.eliminated: continue
  var at: Vector3=rider.global_position
  if not at.is_finite(): continue
  var offset:=_xz(at); var rotation:=elapsed*SWEEP_RATE
  var local:=offset.rotated(-rotation)
  if absf(local.y)<1.05 and absf(local.x)>1.7 and absf(local.x)<SWEEP_REACH and at.y-floor_y()<1.15 and at.y>=floor_y()-.1 and elapsed>=float(row.sweep_ready) and float(row.shield)<=0:
   row.sweep_ready=elapsed+1.6
   var tangent:=Vector2(-offset.y,offset.x).normalized()
   party._effect(id,"hit",Vector3.ZERO,tangent*(12.0 if party.state.config.gentle else 17.0))
  if not party.state.config.get("items",true): continue
  var previous:=Vector3(row.bumper_last[0],row.bumper_last[1],row.bumper_last[2]) if row.get("bumper_last",[]).size()==3 else at
  row.bumper_last=[at.x,at.y,at.z]
  if row.item!="" or party._clock<float(row.pickup) or at.distance_to(previous)>maxf(12,40*dt): continue
  for index in PICKUPS.size():
   if elapsed<float(party.state.bumper.pickups[index]): continue
   var pos:=Vector3(origin().x+PICKUPS[index].x,floor_y()+.8,origin().z+PICKUPS[index].y)
   if Geometry3D.get_closest_point_to_segment(pos,previous,at).distance_to(pos)>2.0: continue
   row.item=ITEMS[(index+int(row.bumper_picks)+int(party.state.round))%ITEMS.size()]
   row.bumper_picks+=1; row.pickup=party._clock+.8
   party.state.bumper.pickups[index]=elapsed+9.0
   break
 sync_visuals()
func bot_goal(id: String,rider: Node3D,target: Node3D) -> Vector3:
 _ensure()
 var row: Dictionary=party.state.roster[id]
 var at:=_xz(rider.global_position)
 var goal:=Vector2.ZERO
 var distance: float=rider.global_position.distance_to(target.global_position) if is_instance_valid(target) else INF
 if is_instance_valid(target): goal=_xz(target.global_position+target.velocity*.15)
 if row.item=="" and distance>7 and party.state.config.get("items",true):
  var nearest:=INF
  for index in PICKUPS.size():
   if float(party.state.bumper.pickups[index])>float(party.state.elapsed): continue
   var d: float=at.distance_squared_to(PICKUPS[index])
   if d<nearest: nearest=d; goal=PICKUPS[index]
 elif row.item!="" and (row.item=="bumper_boost" and distance>7 or row.item in ["bumper_shield","bumper_ram"] and distance<13 or row.item=="bumper_pulse" and distance<7.5): action(id,"use")
 if nav.get_point_count()==0: return spawn(0)
 var first:=nav.get_closest_point(at); var last:=nav.get_closest_point(goal)
 var path:=nav.get_point_path(first,last)
 var aim: Vector2=nav.get_point_position(first)
 for index in range(1,path.size()):
  if _segment_safe(at,path[index]): aim=path[index]
  else: break
 return Vector3(origin().x+aim.x,floor_y()+.1,origin().z+aim.y)
func status(id: String) -> String:
 var row: Dictionary=party.state.roster[id]
 if row.eliminated: return "Out · Watch the remaining riders"
 if not party.state.config.get("items",true): return "Dodge holes · Hop over the sweep arm"
 return NAMES.get(str(row.item),"Touch a basket · Dodge holes and the sweeper")

func finished() -> bool:
 var alive: int=party.state.roster.values().filter(func(row): return not row.eliminated).size()
 return alive==0 or (int(party.state.get("starting_count",party.state.roster.size()))>1 and alive<=1)

func should_hop(rider: Node3D) -> bool:
 var offset:=_xz(rider.global_position)
 if offset.length()<1.7 or offset.length()>SWEEP_REACH+.5 or not rider.is_on_floor(): return false
 var next_arm:=fposmod(offset.angle()-float(party.state.elapsed)*SWEEP_RATE,PI)
 return next_arm<.32
