extends RefCounted
# Three simultaneous, host-scored physics rounds. Props live in the shared toybox,
# so carrying, throws, stealing and fragile impacts are the same online and local.
const DEFAULT_CENTER := Vector2(-950,-455)
const DEFAULT_FLOOR := 64.0
const CART_WIDTH := 17.0
const CART_OFFSETS := [Vector3(0,52,28),Vector3(0,48,-8),Vector3(24,41,-55),Vector3(-24,34,-101),Vector3(0,27,-151),Vector3(30,20,-201),Vector3(0,12,-254),Vector3(0,8,-302)]
const FUSES := [6.2,5.6,6.8]
var party: Node
var _round := -1
var _styles: Dictionary = {}
var _potato_label: Label3D
var _parcel_labels: Dictionary = {}
var _last_potato := Vector3.INF
var _thrower := ""
var _thrown_at := -100.0
var _cart_points: Array = []

func _init(owner: Node): party=owner
func center() -> Vector2: return party.venue_center() if party.has_method("venue_center") else DEFAULT_CENTER
func floor_y() -> float: return party.venue_floor() if party.has_method("venue_floor") else DEFAULT_FLOOR
func _playing() -> bool:
 return party._authority() and party.state.get("phase","")=="playing" and not party.state.get("circuit_paused",false) and not party.get_tree().paused
func _ensure():
 if _round==int(party.state.round): return
 _round=int(party.state.round); _styles.clear(); _parcel_labels.clear(); _last_potato=Vector3.INF; _thrower=""; _thrown_at=-100
 _cart_points.clear()
 for offset in CART_OFFSETS: _cart_points.append(Vector3(center().x,floor_y(),center().y)+offset)
 if not party.state.has("mayhem"):
  party.state.mayhem={"cycle":0,"fuse":0.0,"potato":"","next_burst":0.0,"serial":0,"parcels":{},"event":"Ready!","event_until":0.0}
 var seat:=0
 for id in party.state.roster:
  var row: Dictionary=party.state.roster[id]
  if not row.has("mayhem_seat"): row.mayhem_seat=seat
  if not row.has("deliveries"): row.deliveries=0
  if not row.has("breakages"): row.breakages=0
  seat+=1
func _seat(id: String) -> int: return int(party.state.roster.get(id,{}).get("mayhem_seat",0))
func _color(id: String) -> Color: return party.COLORS[_seat(id)%party.COLORS.size()]
func _prop_at(state: Dictionary) -> Vector3:
 var at=state.get("position",state.get("at",[]))
 return at if at is Vector3 else Vector3(at[0],at[1],at[2]) if at.size()==3 else Vector3.INF
func _box() -> Node: return party.toybox()
func cart_points() -> Array: _ensure(); return _cart_points.duplicate()
func delivery_goal(id: String) -> Vector3:
 var count:=maxi(2,party.state.roster.size())
 var angle: float=-PI/2+_seat(id)*TAU/count
 return Vector3(center().x+cos(angle)*29,floor_y()+.04,center().y+sin(angle)*27)
func spawn(id: String,index: int) -> Vector3:
 _ensure()
 if party.state.kind=="cart_race": return _cart_points[0]+Vector3((index%3-1)*3,1.3,7+floorf(index/3.0)*3)
 if party.state.kind=="delivery_disaster":
  var goal:=delivery_goal(id)
  return goal.lerp(Vector3(center().x,floor_y(),center().y),.18)+Vector3.UP*1.2
 var angle:=index*TAU/maxi(2,party.state.roster.size())
 return Vector3(center().x+cos(angle)*16,floor_y()+1.2,center().y+sin(angle)*16)
func prepare_rider(rider: Node,row: Dictionary):
 _ensure()
 var cart: bool=party.state.kind=="cart_race"
 var mode: String="longboard" if cart else "walk"
 if rider.mode!=mode: rider.mode=mode
 rider.allowed=[mode]
 rider.party_stats={"speed":17.5 if cart else 8.4,"accel":9.0 if cart else 25.0,"turn":130.0 if cart else 240.0,"hops":1}
 rider.air_hops_max=1
 if cart and is_instance_valid(party._world):
  var id: String=party._id(rider)
  if not _styles.has(id) or not is_instance_valid(_styles[id]):
   var style=load("res://party/cart_visual.gd").new(); party._world.add_child(style); style.start(rider,party.COLORS[int(row.mayhem_seat)%6]); _styles[id]=style
func _slab(at: Vector3,size: Vector3,color: Color,direction:=Vector3.FORWARD) -> StaticBody3D:
 var body:=StaticBody3D.new(); body.position=at; body.basis=Basis.looking_at(direction.normalized(),Vector3.UP); party._world.add_child(body)
 var shape:=CollisionShape3D.new(); var box:=BoxShape3D.new(); box.size=size; shape.shape=box; body.add_child(shape)
 var mesh:=BoxMesh.new(); mesh.size=size; party._mesh(mesh,Vector3.ZERO,color,body)
 return body
func _ramp(a: Vector3,b: Vector3,width: float,color: Color):
 _slab((a+b)*.5-Vector3.UP*.18,Vector3(width,.36,a.distance_to(b)+.3),color,b-a)
func _arena(size: Vector2):
 _slab(Vector3(center().x,floor_y()-.5,center().y),Vector3(size.x,1,size.y),Color("355c64"))
 for side in [-1,1]:
  _slab(Vector3(center().x+side*size.x*.5,floor_y()+.65,center().y),Vector3(.5,1.3,size.y),Color("f5dc91"))
  _slab(Vector3(center().x,floor_y()+.65,center().y+side*size.y*.5),Vector3(size.x,1.3,.5),Color("f5dc91"))
 # Real cover with walkable ramps: escape routes, sight breaks and throw rebounds.
 for side in [-1,1]:
  var at:=Vector3(center().x+side*13,floor_y(),center().y+side*9)
  _slab(at+Vector3.UP*1.15,Vector3(7,2.3,3),Color("d27d65"))
  _ramp(at+Vector3(-8,0,0),at+Vector3(-3.5,2.3,0),3.2,Color("f4d582"))
  _ramp(at+Vector3(3.5,2.3,0),at+Vector3(8,0,0),3.2,Color("f4d582"))
 for at in [Vector3(-9,0,-17),Vector3(9,0,17)]:
  _slab(Vector3(center().x,floor_y()+.75,center().y)+at,Vector3(3,1.5,5),Color("6c91aa"))
func build_world():
 _ensure(); _parcel_labels.clear(); _styles.clear()
 if party.state.kind=="cart_race": _build_cart(); return
 _arena(Vector2(78,72) if party.state.kind=="delivery_disaster" else Vector2(66,60))
 if party.state.kind=="delivery_disaster":
  for id in party.state.roster:
   var goal:=delivery_goal(id); var color:=_color(id)
   var disc:=CylinderMesh.new(); disc.top_radius=4.0; disc.bottom_radius=4.0; disc.height=.08
   party._mesh(disc,goal,color,party._world)
   var rim:=TorusMesh.new(); rim.inner_radius=3.8; rim.outer_radius=4.1
   party._mesh(rim,goal+Vector3.UP*.06,Color("fff4cf"),party._world)
   party._sign(goal+Vector3.UP*2,"P%d · DELIVERY BAY\nCarry or throw parcels here" % (_seat(id)+1))
  party._sign(Vector3(center().x,floor_y()+7,center().y),"DELIVERY DISASTER\nGrab · Steal · Throw · Handle with maybe-care")
 else:
  party._sign(Vector3(center().x,floor_y()+7,center().y),"HOT POTATO\nCatch it · Throw it · Run from the POP!")
  _potato_label=Label3D.new(); _potato_label.name="PotatoFuse"; _potato_label.billboard=BaseMaterial3D.BILLBOARD_ENABLED; _potato_label.font_size=64; _potato_label.outline_size=12; party._world.add_child(_potato_label)
func _build_cart():
 party.rings=_cart_points.duplicate()
 for i in range(_cart_points.size()-1):
  var a: Vector3=_cart_points[i]; var b: Vector3=_cart_points[i+1]; var dir: Vector3=(b-a).normalized()
  var road:=_slab((a+b)*.5-Vector3.UP*.35,Vector3(CART_WIDTH,.7,a.distance_to(b)+1.2),Color("456f78") if i%2 else Color("3b6069"),dir)
  for side in [-1,1]:
   _slab(road.to_global(Vector3(side*(CART_WIDTH*.5+.1),.7,0)),Vector3(.3,1.3,a.distance_to(b)+1.2),Color("f5dc91") if i%2 else Color("ef9776"),dir)
  if i in [1,4]:
   var side: Vector3=dir.cross(Vector3.UP).normalized()*5.0
   var start: Vector3=a.lerp(b,.40)+side
   var end: Vector3=a.lerp(b,.64)+side+Vector3.UP*2.0
   _ramp(start,end,5.0,Color("f2bf62"))
  if i in [2,5]:
   # Wide enough to coast around; a hop and the outside lane both work.
   var at: Vector3=a.lerp(b,.46)+dir.cross(Vector3.UP)*-4.8
   _slab(at+Vector3.UP*.65,Vector3(4.3,1.3,1.4),Color("d98169"),dir)
   if party._authority():
    for n in 3:
     _box().spawn_prop("cart_loose_%d_%d" % [i,n],"ball",a.lerp(b,.65)+dir.cross(Vector3.UP)*(float(n)-1)*2.4+Vector3.UP*1.0,{"mass":2.0,"radius":.55,"grabbable":false,"color":party.COLORS[(i+n)%6]})
 var first: Vector3=_cart_points[0]
 _slab(first+Vector3(0,-.3,10),Vector3(22,.6,22),Color("456f78"))
 var last: Vector3=_cart_points.back()
 _slab(last+Vector3(0,-.3,-10),Vector3(24,.6,26),Color("6b937e"))
 _slab(last+Vector3(0,1,-23),Vector3(24,2,.6),Color("f5dc91"))
 # A narrow, unguarded diagonal cuts the switchback. It has its own legitimate
 # alternative checkpoint, so ordered scoring never asks riders to drive back.
 _ramp(_cart_points[2],_cart_points[4],7.0,Color("77aa8f"))
 var shortcut: Vector3=(_cart_points[2]+_cart_points[4])*.5
 party._sign(shortcut+Vector3.UP*2,"RISKY SHORTCUT\nHop the rail · Keep it straight")
 var route=load("res://party/route_visuals.gd").new(); route.build(party,_cart_points,false,spawn("",0),2.5)
 party._sign(first+Vector3.UP*7,"CART DOWNHILL\nCoast · Brake for turns · Jump ramps · Use = turbo")
 party._sign(last+Vector3.UP*4,"CHECKOUT!")
func _rescue(id: String):
 var row: Dictionary=party.state.roster[id]
 _box().release(id)
 var at:=spawn(id,_seat(id))
 if party.state.kind=="cart_race":
  var index:=maxi(0,int(row.ring)-1)
  at=_cart_points[mini(index,_cart_points.size()-1)]+Vector3.UP*1.3
 row.last=[at.x,at.y,at.z]; row.shield=1.5
 if party.state.kind=="cart_race": row.cart_rescue_until=party._clock+.4
 party._effect(id,"rescue",at,Vector2.ZERO)
 var rider: Node3D=party._riders().get(id)
 if is_instance_valid(rider) and rider.is_multiplayer_authority() and party.state.kind=="cart_race":
  var next: Vector3=_cart_points[mini(int(row.ring),_cart_points.size()-1)]
  var direction: Vector3=next-at
  if Vector2(direction.x,direction.z).length()<2: direction=Vector3.FORWARD
  rider.rotation.y=atan2(-direction.x,-direction.z)
func action(id: String,which: String) -> bool:
 _ensure()
 if not _playing() or not party.state.roster.has(id): return true
 var row: Dictionary=party.state.roster[id]
 if which=="rescue":
  if float(row.ready)<=party._clock: row.ready=party._clock+1.5; _rescue(id)
  return true
 if which not in ["use","interact"]: return true
 if party.state.kind=="cart_race":
  if which=="interact":
   if float(row.ready)<=party._clock: row.ready=party._clock+1.5; _rescue(id)
  elif float(row.ready)<=party._clock:
   row.ready=party._clock+5; row.boost=1.1
  return true
 if party._clock<float(row.get("grab_ready",0)): return true
 row.grab_ready=party._clock+.28
 var rider: Node3D=party._riders().get(id)
 if not is_instance_valid(rider): return true
 var held: String=_box().held_prop(id)
 var aim: Vector3=rider.get_meta("bot_aim",rider.get_meta("party_shot_aim",-rider.cam.global_basis.z if is_instance_valid(rider.get("cam")) else -rider.global_basis.z))
 if _box().grab_or_throw(id,aim) and held!="" and party.state.kind=="hot_potato":
  _thrower=id; _thrown_at=float(party.state.elapsed); _last_potato=Vector3.INF
 return true
func tick(dt: float,riders: Dictionary):
 _ensure()
 if _playing():
  _rescue_tick(riders)
  if party.state.kind=="hot_potato": _tick_potato(riders)
  elif party.state.kind=="delivery_disaster": _tick_delivery(riders)
  else: _tick_cart(dt,riders)
 _sync_visuals()
func _rescue_tick(riders: Dictionary):
 for id in party.state.roster:
  var rider: Node3D=riders.get(id)
  if not is_instance_valid(rider): continue
  var at: Vector3=rider.global_position
  var outside: bool=not at.is_finite()
  if not outside and party.state.kind=="cart_race":
   var support:=_cart_support(at)
   outside=at.y<support.y-6 or absf(at.x-center().x)>90 or at.z<center().y-335 or at.z>center().y+60
  elif not outside: outside=at.y<floor_y()-5 or absf(at.x-center().x)>43 or absf(at.z-center().y)>40
  if outside: _rescue(id)
func _new_potato(riders: Dictionary):
 var game: Dictionary=party.state.mayhem
 var ids: Array=party.state.roster.keys().filter(func(id): return is_instance_valid(riders.get(id)) and not party.state.roster[id].eliminated)
 if ids.is_empty(): return
 var holder: String=ids[int(game.cycle)%ids.size()]
 var rider: Node3D=riders[holder]
 var id: String="mayhem_potato_%d" % int(game.cycle)
 _box().spawn_prop(id,"potato",rider.global_position+Vector3(.7,1.1,0),{"mass":2.0,"radius":.48,"grabbable":true,"throw_strength":17.0,"color":Color("f09553"),"data":{"label":"HOT POTATO"}})
 _box().grab_prop(holder,id,true)
 game.potato=id; game.fuse=float(party.state.elapsed)+FUSES[int(game.cycle)%FUSES.size()]
 game.event="P%d starts the potato!" % (_seat(holder)+1); game.event_until=float(party.state.elapsed)+1.6
 _last_potato=Vector3.INF; _thrower=""; _thrown_at=-100
func _tick_potato(riders: Dictionary):
 var game: Dictionary=party.state.mayhem
 if str(game.potato)=="":
  if float(party.state.elapsed)>=float(game.next_burst): _new_potato(riders)
  return
 var prop: Dictionary=_box().prop_state(str(game.potato))
 if prop.is_empty(): game.potato=""; game.next_burst=float(party.state.elapsed)+.3; return
 var at:=_prop_at(prop)
 var holder: String=str(prop.get("holder",""))
 if holder=="" and at.is_finite() and float(party.state.elapsed)-_thrown_at<3.5:
  for id in riders:
   if not party.state.roster.has(id) or (id==_thrower and float(party.state.elapsed)-_thrown_at<.7): continue
   var target: Vector3=riders[id].global_position+Vector3.UP*1.1
   var near: bool=at.distance_to(target)<1.6
   if _last_potato.is_finite() and at.distance_to(_last_potato)<12:
    near=near or Geometry3D.get_closest_point_to_segment(target,_last_potato,at).distance_to(target)<1.5
   if near and _box().grab_prop(id,str(game.potato)): break
 _last_potato=at
 if float(party.state.elapsed)<float(game.fuse): return
 if not at.is_finite(): at=Vector3(center().x,floor_y()+1,center().y)
 var hit_count:=0; var rival_hits:=0
 for id in party.state.roster:
  var rider: Node3D=riders.get(id)
  if not is_instance_valid(rider): continue
  var row: Dictionary=party.state.roster[id]
  var delta: Vector3=rider.global_position+Vector3.UP-at
  if delta.length()<7.0:
   row.hits+=1; hit_count+=1
   if id!=_thrower: rival_hits+=1
   var push:=Vector2(delta.x,delta.z).normalized()*11
   if push.length()<1: push=Vector2.RIGHT*11
   party._effect(id,"hit",Vector3.ZERO,push)
  else: row.points+=2
 if _thrower!="" and party.state.roster.has(_thrower) and holder!=_thrower:
  party.state.roster[_thrower].points+=rival_hits*3
  if rival_hits>0 and party.has_method("record_fun"): party.record_fun(_thrower,"potato_hit",rival_hits)
 _burst(at,Color("ffba6b"),7.0)
 _box().record_fun("potato_pop",_thrower,holder)
 _box().remove_prop(str(game.potato))
 game.cycle+=1; game.potato=""; game.next_burst=float(party.state.elapsed)+.55
 game.event="POP! %d caught in the burst" % hit_count; game.event_until=float(party.state.elapsed)+1.5
func _parcel_spawn(serial: int) -> Vector3:
 return Vector3(center().x+(serial%3-1)*6,floor_y()+1.1,center().y+(int(serial/3)%3-1)*6)
func _new_parcel():
 var game: Dictionary=party.state.mayhem
 var serial:=int(game.serial); game.serial=serial+1
 var id: String="mayhem_parcel_%d" % serial
 _box().spawn_prop(id,"parcel",_parcel_spawn(serial),{"mass":2.4,"size":Vector3(.8,.7,.8),"radius":.48,"fragile":true,"durability":26.0,"grabbable":true,"throw_strength":13.0,"color":party.COLORS[serial%6],"data":{"label":"FRAGILE"}})
 game.parcels[id]={"holder":"","respawn":-1.0}
func _tick_delivery(_riders: Dictionary):
 var game: Dictionary=party.state.mayhem
 while game.parcels.size()<clampi(party.state.roster.size()+2,4,8): _new_parcel()
 for id in game.parcels.keys():
  var cargo: Dictionary=game.parcels[id]
  if float(cargo.respawn)>=0:
   if float(party.state.elapsed)>=float(cargo.respawn): game.parcels.erase(id)
   continue
  var prop: Dictionary=_box().prop_state(id)
  if prop.is_empty(): cargo.respawn=float(party.state.elapsed)+.7; continue
  var at:=_prop_at(prop)
  if str(prop.get("holder",""))!="": cargo.holder=str(prop.holder)
  elif str(prop.get("last_thrower",""))!="": cargo.holder=str(prop.last_thrower)
  var owner: String=str(cargo.holder)
  if bool(prop.get("broken",false)) or not at.is_finite() or at.y<floor_y()-4 or absf(at.x-center().x)>45 or absf(at.z-center().y)>43:
   if party.state.roster.has(owner): party.state.roster[owner].breakages+=1
   if at.is_finite(): _burst(at,Color("e8ce9b"),1.5)
   _box().remove_prop(id); cargo.respawn=float(party.state.elapsed)+.8
   continue
  if owner=="" or not party.state.roster.has(owner): continue
  var goal:=delivery_goal(owner)
  if Vector2(at.x-goal.x,at.z-goal.z).length()<3.8 and at.y>=floor_y()-.2 and at.y<floor_y()+3:
   var row: Dictionary=party.state.roster[owner]
   row.deliveries+=1; row.points+=3
   game.event="P%d delivered! +3" % (_seat(owner)+1); game.event_until=float(party.state.elapsed)+1.4
   _burst(goal+Vector3.UP*.5,_color(owner),2.0)
   _box().record_fun("delivery",owner)
   _box().remove_prop(id); cargo.respawn=float(party.state.elapsed)+.5
func _cart_targets(index: int) -> Array:
 var out: Array=[_cart_points[index]+Vector3.UP*.8]
 if index==3: out.append((_cart_points[2]+_cart_points[4])*.5+Vector3.UP*.8)
 return out
func _cart_support(at: Vector3) -> Vector3:
 var best:=INF; var support: Vector3=_cart_points[0]
 var segments: Array=[]
 for i in range(_cart_points.size()-1): segments.append([_cart_points[i],_cart_points[i+1]])
 segments.append([_cart_points[2],_cart_points[4]])
 for pair in segments:
  var a: Vector3=pair[0]; var b: Vector3=pair[1]
  var point:=Geometry2D.get_closest_point_to_segment(Vector2(at.x,at.z),Vector2(a.x,a.z),Vector2(b.x,b.z))
  var d:=point.distance_squared_to(Vector2(at.x,at.z))
  if d>=best: continue
  best=d
  var length:=Vector2(a.x-b.x,a.z-b.z).length()
  var t:=Vector2(a.x,a.z).distance_to(point)/maxf(length,.01)
  support=a.lerp(b,t)
 return support
func _tick_cart(dt: float,riders: Dictionary):
 for id in party.state.roster:
  var row: Dictionary=party.state.roster[id]; var rider: Node3D=riders.get(id)
  if not is_instance_valid(rider) or float(row.finish)>=0: continue
  var at: Vector3=rider.global_position
  if party._clock<float(row.get("cart_rescue_until",-1)):
   row.last=[at.x,at.y,at.z];continue
  var previous:=Vector3(row.last[0],row.last[1],row.last[2]) if row.last.size()==3 else at
  row.last=[at.x,at.y,at.z]
  if not at.is_finite() or at.distance_to(previous)>maxf(12,55*dt): continue
  var index:=mini(int(row.ring),_cart_points.size()-1)
  for target: Vector3 in _cart_targets(index):
   if Geometry3D.get_closest_point_to_segment(target,previous,at).distance_to(target)>8.5: continue
   row.ring+=1; row.points=int(row.ring)*10
   if int(row.ring)>=_cart_points.size():
    row.finish=float(party.state.elapsed); row.points=100
    if party.has_method("record_fun"): party.record_fun(id,"cart_finish",1)
   break
func _burst(at: Vector3,color: Color,radius: float):
 if not is_instance_valid(party._world): return
 var sphere:=SphereMesh.new(); sphere.radius=1; sphere.height=2
 var mesh: MeshInstance3D=party._mesh(sphere,at,color,party._world)
 mesh.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
 mesh.material_override.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA; mesh.material_override.albedo_color.a=.5
 mesh.scale=Vector3.ONE*.2
 var tween:=party.create_tween().set_parallel(true)
 tween.tween_property(mesh,"scale",Vector3.ONE*radius,.35)
 tween.tween_property(mesh,"material_override:albedo_color:a",0.0,.4)
 tween.chain().tween_callback(mesh.queue_free)
func _sync_visuals():
 if party.state.kind=="hot_potato" and is_instance_valid(_potato_label):
  var prop: Dictionary=_box().prop_state(str(party.state.mayhem.potato))
  _potato_label.visible=not prop.is_empty()
  if not prop.is_empty():
   _potato_label.position=_prop_at(prop)+Vector3.UP*1.8
   var left:=maxf(0,float(party.state.mayhem.fuse)-float(party.state.elapsed))
   _potato_label.text="HOT! %.1f" % left
   _potato_label.modulate=Color("ff6f6f") if left<2.2 else Color("fff0a1")
 elif party.state.kind=="delivery_disaster":
  for id in _parcel_labels.keys():
   if not party.state.mayhem.parcels.has(id) or _box().prop_state(id).is_empty():
    if is_instance_valid(_parcel_labels[id]): _parcel_labels[id].queue_free()
    _parcel_labels.erase(id)
  for id in party.state.mayhem.parcels:
   var prop: Dictionary=_box().prop_state(id)
   if prop.is_empty(): continue
   if not _parcel_labels.has(id):
    var label:=Label3D.new(); label.text="FRAGILE"; label.font_size=28; label.billboard=BaseMaterial3D.BILLBOARD_ENABLED; label.outline_size=6; label.modulate=Color("fff0c0"); party._world.add_child(label); _parcel_labels[id]=label
   _parcel_labels[id].position=_prop_at(prop)+Vector3.UP*.9
func finished() -> bool: return party.race_complete() if party.state.kind=="cart_race" else false
func ahead(a: String,b: String) -> bool:
 var aa: Dictionary=party.state.roster[a]; var bb: Dictionary=party.state.roster[b]
 if party.state.kind=="cart_race":
  if float(aa.finish)>=0 or float(bb.finish)>=0: return float(aa.finish)>=0 and (float(bb.finish)<0 or float(aa.finish)<float(bb.finish))
  if int(aa.ring)!=int(bb.ring): return int(aa.ring)>int(bb.ring)
  var riders: Dictionary=party._riders()
  if not riders.has(a) or not riders.has(b): return false
  var target: Vector3=_cart_points[mini(int(aa.ring),_cart_points.size()-1)]
  return riders[a].global_position.distance_squared_to(target)<riders[b].global_position.distance_squared_to(target)
 if int(aa.points)!=int(bb.points): return int(aa.points)>int(bb.points)
 return int(aa.breakages)<int(bb.breakages) if party.state.kind=="delivery_disaster" else int(aa.hits)<int(bb.hits)
func _nearest_rival(id: String,rider: Node3D) -> Node3D:
 var out: Node3D=null; var best:=INF
 for other in party._riders():
  if other==id or not party.state.roster.has(other): continue
  var candidate: Node3D=party._riders()[other]
  var d:=rider.global_position.distance_squared_to(candidate.global_position)
  if d<best: best=d; out=candidate
 return out
func bot_goal(id: String,rider: Node3D) -> Vector3:
 _ensure()
 var at: Vector3=rider.global_position
 if party.state.kind=="cart_race":
  var row: Dictionary=party.state.roster[id]
  var index:=mini(int(row.ring),_cart_points.size()-1)
  if absf(rider.speed)>8 and index in [1,4,6]: action(id,"use")
  return _cart_points[index]+Vector3.UP*.8
 if party.state.kind=="hot_potato":
  var potato: String=str(party.state.mayhem.potato)
  var prop: Dictionary=_box().prop_state(potato)
  if prop.is_empty(): return Vector3(center().x+sin(party._clock+_seat(id))*18,floor_y(),center().y+cos(party._clock+_seat(id))*18)
  var rival:=_nearest_rival(id,rider)
  if str(prop.get("holder",""))==id:
   var aim: Vector3=(rival.global_position+Vector3.UP-(at+Vector3.UP)) if rival else Vector3(sin(_seat(id)+1),.2,-1)*15
   rider.set_meta("bot_aim",(aim.normalized()+Vector3.UP*.12).normalized())
   if float(party.state.mayhem.fuse)-float(party.state.elapsed)<5.5: action(id,"use")
   return at-aim.normalized()*8
  var danger:=_prop_at(prop)
  var away: Vector3=at-danger; away.y=0
  if away.length()<.1: away=Vector3.RIGHT
  var goal: Vector3=at+away.normalized()*12+Vector3(-away.z,0,away.x).normalized()*4
  goal.x=clampf(goal.x,center().x-26,center().x+26); goal.z=clampf(goal.z,center().y-23,center().y+23); goal.y=floor_y()
  return goal
 var held: String=_box().held_prop(id)
 if held!="":
  var goal:=delivery_goal(id)
  var delta:=goal-at
  if delta.length()<8.5 and delta.length()>5:
   rider.set_meta("bot_aim",(delta.normalized()+Vector3.UP*.18).normalized()); action(id,"use")
  return goal
 var nearest:=INF; var target: Vector3=Vector3(center().x,floor_y(),center().y)
 for prop_id in party.state.mayhem.parcels:
  var prop: Dictionary=_box().prop_state(prop_id)
  if prop.is_empty() or bool(prop.get("broken",false)): continue
  var pos:=_prop_at(prop); var distance:=at.distance_squared_to(pos)
  if distance<nearest: nearest=distance; target=pos
 if nearest<8:
  rider.set_meta("bot_aim",(target-at).normalized()); action(id,"use")
 return target
func guidance_target(id: String) -> Dictionary:
 _ensure()
 if party.state.kind=="cart_race":
  var row: Dictionary=party.state.roster.get(id,{})
  if float(row.get("finish",-1))>=0: return {}
  var index:=mini(int(row.get("ring",0)),_cart_points.size()-1)
  return {"at":_cart_points[index]+Vector3.UP*2,"label":"CHECKPOINT %d / %d" % [index+1,_cart_points.size()],"color":Color("8ee5c4")}
 if party.state.kind=="delivery_disaster":
  if _box().held_prop(id)!="": return {"at":delivery_goal(id)+Vector3.UP,"label":"YOUR DELIVERY BAY","color":_color(id)}
  var riders: Dictionary=party._riders(); var nearest:=INF; var target:=Vector3.INF
  for prop_id in party.state.mayhem.parcels:
   var prop: Dictionary=_box().prop_state(prop_id)
   if prop.is_empty() or bool(prop.get("broken",false)): continue
   var at:=_prop_at(prop)
   var distance: float=riders[id].global_position.distance_squared_to(at) if riders.has(id) else 0
   if distance<nearest: nearest=distance; target=at
  return {"at":target,"label":"GRAB A PARCEL","color":Color("ffe69c")} if target.is_finite() else {}
 var prop: Dictionary=_box().prop_state(str(party.state.mayhem.potato))
 return {"at":_prop_at(prop),"label":"THROW IT!" if str(prop.get("holder",""))==id else "DANGER · AVOID THE POP!","color":Color("ffad72")} if not prop.is_empty() else {}
func status(id: String) -> String:
 _ensure()
 var row: Dictionary=party.state.roster[id]
 if party.state.kind=="cart_race": return "Checked out!" if float(row.finish)>=0 else "Checkpoint %d/%d · Use = turbo · Brake for turns" % [mini(int(row.ring)+1,_cart_points.size()),_cart_points.size()]
 if party.state.kind=="delivery_disaster": return "%d deliveries · %d pts · Use = grab / steal / throw" % [int(row.deliveries),int(row.points)]
 var left:=maxf(0,float(party.state.mayhem.fuse)-float(party.state.elapsed))
 return "%d pts · POP in %.1fs · Use = grab / throw" % [int(row.points),left] if str(party.state.mayhem.potato)!="" else "%d pts · %s" % [int(row.points),str(party.state.mayhem.event)]
func camera_points() -> Array:
 _ensure()
 return _cart_points.duplicate() if party.state.kind=="cart_race" else [Vector3(center().x-34,floor_y(),center().y-30),Vector3(center().x+34,floor_y()+8,center().y+30)]
