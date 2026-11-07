extends RefCounted
# Three laps on a wide physical skyway above Unity Park. Host owns every gate/item.
const LAPS:=3
const GATES:=24
const CENTER:=Vector2(-950,-455)
const RADII:=Vector2(64,40)
const WIDTH:=12.0
var party: Node
var _round:=-1
var points: Array=[]
var base_y:=0.0
func _init(owner: Node): party=owner
func _ensure():
 if _round==int(party.state.round): return
 _round=int(party.state.round); points.clear()
 base_y=party._ground(CENTER).y+24.0
 for i in GATES:
  var angle:=i*TAU/GATES
  points.append(Vector3(CENTER.x+cos(angle)*RADII.x,base_y+sin(angle*2)*2.4,CENTER.y+sin(angle)*RADII.y))
func spawn(_id: String,index: int) -> Vector3:
 _ensure()
 var direction: Vector3=(points[1]-points[0]).normalized()
 var side: Vector3=direction.cross(Vector3.UP)
 return points[0]-direction*(8+floorf(index/3.0)*3)+side*((index%3-1)*3)+Vector3.UP*1.2
func prepare_rider(rider: Node,row: Dictionary):
 rider.party_stats=party.LOADOUTS[row.tuning.build].duplicate()
 rider.party_stats.speed*=1.18
 rider.air_hops_max=2
func _slab(at: Vector3,size: Vector3,direction: Vector3,color: Color) -> StaticBody3D:
 var body:=StaticBody3D.new(); party._world.add_child(body)
 body.position=at; body.basis=Basis.looking_at(direction,Vector3.UP)
 var box:=BoxShape3D.new(); box.size=size
 var shape:=CollisionShape3D.new(); shape.shape=box; body.add_child(shape)
 var mesh:=BoxMesh.new(); mesh.size=size; party._mesh(mesh,Vector3.ZERO,color,body)
 return body
func build_world():
 _ensure(); party.rings=points.duplicate()
 for i in GATES:
  var a: Vector3=points[i]; var b: Vector3=points[(i+1)%GATES]
  var direction: Vector3=(b-a).normalized()
  var road:=_slab((a+b)*.5-Vector3.UP*.25,Vector3(WIDTH,.5,a.distance_to(b)+.4),direction,Color("355c64") if i%2==0 else Color("416e70"))
  for side in [-1,1]:
   var rail_at: Vector3=road.to_global(Vector3(side*(WIDTH/2+.1),.5,0))
   _slab(rail_at,Vector3(.25,1.0,a.distance_to(b)+.4),direction,Color("f5eacb") if i%2==0 else Color("f08a6c"))
  if i%4==2:
   party._station(a+Vector3.UP*1.2,"gift","Rally surprise")
  if i%6==4:
   var boost:=BoxMesh.new(); boost.size=Vector3(8,.03,3)
   var mat: MeshInstance3D=party._mesh(boost,a+Vector3.UP*.05,Color("5fffe0"),party._world)
   mat.basis=Basis.looking_at(direction,Vector3.UP)
  if i%6==0:
   var support:=CylinderMesh.new(); support.top_radius=.8; support.bottom_radius=1.3; support.height=24
   party._mesh(support,a-Vector3.UP*12,Color("e8c547"),party._world)
 var route=load("res://party/route_visuals.gd").new()
 route.build(party,points,true,spawn("",0),3.0)
 party._sign(points[0]+Vector3.UP*9,"RABBIT RALLY · 3 LAPS\nBoost strips · Bumps · Picnic surprises")
func _recover(id: String):
 var row: Dictionary=party.state.roster[id]
 var gate:=maxi(0,int(row.ring)-1)%GATES
 var direction: Vector3=(points[(gate+1)%GATES]-points[gate]).normalized()
 var at: Vector3=points[gate]+Vector3.UP*1.3
 row.last=[at.x,at.y,at.z]; row.shield=2.5
 party._effect(id,"rescue",at,Vector2.ZERO)
 var r: Node3D=party._riders().get(id)
 if is_instance_valid(r) and r.is_multiplayer_authority(): r.rotation.y=atan2(-direction.x,-direction.z)
func action(id: String,which: String) -> bool:
 var row: Dictionary=party.state.roster[id]
 if which in ["interact","rescue"]:
  if float(row.ready)<=party._clock: row.ready=party._clock+2; _recover(id)
 elif which=="use": party.use_race_item(id)
 return true
func tick(dt: float,riders: Dictionary):
 if not party._authority(): return
 _ensure()
 for id in party.state.roster:
  var r: Node3D=riders.get(id); var row: Dictionary=party.state.roster[id]
  if not is_instance_valid(r) or float(row.finish)>=0: continue
  var at: Vector3=r.global_position
  if not at.is_finite() or at.y<base_y-8 or Vector2(at.x-CENTER.x,at.z-CENTER.y).length()>95:
   _recover(id); continue
  var previous:=Vector3(row.last[0],row.last[1],row.last[2]) if row.last.size()==3 else at
  row.last=[at.x,at.y,at.z]
  if at.distance_to(previous)>maxf(12,40*dt): continue
  party._race_pickup(id,at,previous)
  var target: Vector3=points[int(row.ring)%GATES]+Vector3.UP*1.2
  if Geometry3D.get_closest_point_to_segment(target,previous,at).distance_to(target)<6.0:
   row.ring+=1
   if int(row.ring)>=GATES*LAPS: row.finish=party.state.elapsed; row.points=100
  for strip in [4,10,16,22]:
   if at.distance_to(points[strip]+Vector3.UP*1.2)<5 and party._clock>=float(row.get("strip_ready",0)):
    row.boost=2.0; row.strip_ready=party._clock+3
func finished() -> bool: return party.race_complete()
func ahead(a: String,b: String) -> bool:
 var aa: Dictionary=party.state.roster[a]; var bb: Dictionary=party.state.roster[b]
 if float(aa.finish)>=0 or float(bb.finish)>=0: return float(aa.finish)>=0 and (float(bb.finish)<0 or float(aa.finish)<float(bb.finish))
 if int(aa.ring)!=int(bb.ring): return int(aa.ring)>int(bb.ring)
 var riders: Dictionary=party._riders()
 if not riders.has(a) or not riders.has(b): return false
 var target: Vector3=points[int(aa.ring)%GATES]
 return riders[a].global_position.distance_squared_to(target)<riders[b].global_position.distance_squared_to(target)
func bot_goal(id: String,_r: Node3D) -> Vector3:
 if party.state.roster[id].item!="": action(id,"use")
 return points[int(party.state.roster[id].ring)%GATES]+Vector3.UP*1.2
func guidance_target(id: String) -> Dictionary:
 _ensure()
 var row: Dictionary=party.state.roster[id]
 if float(row.finish)>=0: return {}
 return {"at":points[int(row.ring)%GATES]+Vector3.UP*3,"label":"LAP %d / %d · GATE %d" % [mini(LAPS,int(row.ring)/GATES+1),LAPS,int(row.ring)%GATES+1],"color":Color("5fffe0")}
func status(id: String) -> String:
 var row: Dictionary=party.state.roster[id]
 return "Finished!" if float(row.finish)>=0 else "Lap %d/%d · %s" % [mini(LAPS,int(row.ring)/GATES+1),LAPS,party.RACE_ITEMS.get(row.item,"Touch baskets · Use your item")]
func camera_points() -> Array: return points.duplicate()
