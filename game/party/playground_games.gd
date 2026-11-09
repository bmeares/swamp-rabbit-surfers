extends RefCounted
# Contact, roles, waves and hazards are host-owned; replicas only draw snapshot data.
const KINDS := ["manhunt", "crown_chase", "bulldog"]
const CENTER := Vector2(-950, -455)
const HALF := Vector2(48, 30)
const SAFE_LINE := 41.0
const PADS := [Vector2(-28,-19),Vector2(28,19),Vector2(-8,20),Vector2(8,-20)]
const HEADSTART := 12.0
const TAG_RADIUS := 1.7
const BULLDOG_HEATS := 3
const HEAT_BREAK := 1.5
var party: Node
var seen_round := -1
var markers := {}
var role_labels := {}
var crown: Node3D
var hazards: Array = []
var end_zones: Array = []
var guide: Node3D
var pads: Array=[]
var _pad_ready: Dictionary={}
var _downtown: RefCounted
var _pursuit: RefCounted
func pursuit() -> RefCounted:
 if _pursuit==null:_pursuit=preload("res://party/downtown_pursuit.gd").new(self)
 return _pursuit
func pursuit_mode() -> bool:return bool(party.state.get("playground",{}).get("pursuit_mode",false))
func center() -> Vector2: return preload("res://party/downtown_manhunt.gd").CENTER if party.state.kind=="manhunt" else (party.venue_center() if party.has_method("venue_center") else CENTER)
func half() -> Vector2:
 if party.state.kind=="manhunt": return preload("res://party/downtown_manhunt.gd").HALF
 if party.state.kind=="crown_chase":
  var extra: int=maxi(0,party.state.roster.size()-2)
  return Vector2(22+minf(18,extra*4.5),16+minf(10,extra*2.5))
 return HALF
func crown_pads() -> Array[Vector2]:
 return [Vector2(-half().x*.75,-half().y*.72),Vector2(half().x*.75,half().y*.72),Vector2(-half().x*.25,half().y*.72),Vector2(half().x*.25,-half().y*.72)]
func downtown() -> RefCounted:
 if _downtown==null: _downtown=preload("res://party/downtown_manhunt.gd").new(party)
 return _downtown
func _init(owner: Node): party = owner
func _ensure():
 if seen_round == int(party.state.round): return
 seen_round = int(party.state.round)
 if party.state.has("playground"): return
 var ids: Array = party.state.roster.keys()
 var first: String = str(ids[posmod(int(party.state.round)-1, ids.size())])
 party.state.playground = {"holder":first if ids.size()>1 else "", "crown_at":[center().x, center().y], "headstart":HEADSTART, "wave":1, "wave_left":22.0, "wave_pause":3.0, "side":1, "lock":0.0, "solo":ids.size()==1, "seeker":[center().x, center().y], "hazards":[], "done":false,"heat":1,"total_heats":BULLDOG_HEATS,"heat_left":_heat_duration(),"heat_pause":0.0}
 if party.state.kind=="manhunt":
  var start: Vector3=downtown().spawn(0,true)
  party.state.playground.seeker=[start.x,start.z]
 for id in ids:
  var row: Dictionary = party.state.roster[id]
  row.searcher = id==first and ids.size()>1 and party.state.kind!="crown_chase"
  row.tagged_at = -1.0
  row.crossed = false
  row.crossings = 0
  row.dive_until = 0.0
  row.immunity = 0.0
  row.knock_until = 0.0
  row.heat_crossings = 0
  row.hold_time=0.0
 if party.state.kind=="manhunt":
  party.state.playground.pursuit_mode=preload("res://party/downtown_pursuit.gd").should_use(party)
  if pursuit_mode():pursuit().setup()
func spawn(id: String, index: int) -> Vector3:
 _ensure()
 if party.state.kind=="manhunt":
  var hiders: Array=party.state.roster.keys().filter(func(other): return not party.state.roster[other].searcher)
  return downtown().spawn(maxi(0,hiders.find(id)),bool(party.state.roster[id].searcher))
 if party.state.kind=="bulldog":
  return party._ground(center()+Vector2(0 if party.state.roster[id].searcher else -int(party.state.playground.side)*(SAFE_LINE+2), (index-2.5)*7.0))
 var angle: float = index*TAU/maxi(2,party.state.roster.size())
 return party._ground(center()+Vector2(cos(angle)*half().x*.78, sin(angle)*half().y*.76))
func prepare_rider(rider: Node, row: Dictionary):
 _ensure()
 if rider.mode!="walk": rider.mode = "walk"
 if rider.allowed!=["walk"]: rider.allowed = ["walk"]
 var hops:=1+int(party.state.config.get("twist","")=="extra_hop")
 if rider.party_stats.get("hops",0)!=hops or rider.party_stats.get("turn",0)!=240.0:
  rider.party_stats = {"speed":6.6,"accel":22.0,"turn":240.0,"hops":hops}
 rider.party_stats.speed=6.6
 # A small chase advantage rewards breaking sight instead of endless straight
 # running, in both the couch pursuit and separate-screen hiding rules.
 if party.state.kind=="manhunt" and row.searcher:rider.party_stats.speed=7.15
 rider.air_hops_max = int(rider.party_stats.hops)
 if party.state.kind=="manhunt" and row.searcher and float(party.state.playground.headstart)>0: rider.party_locked=true
 # _prepare applies its generic lock after this hook; the speed override also holds searchers.
 if party.state.kind=="manhunt" and row.searcher and float(party.state.playground.headstart)>0: rider.party_stats.speed=0.0
 if party.state.kind=="bulldog" and (float(party.state.playground.heat_pause)>0 or float(party.state.playground.wave_pause)>0 or (row.crossed and not row.searcher)): rider.party_stats.speed=0.0
func _box(at: Vector2, size: Vector3, color: Color, solid:=false):
 var ground: Vector3 = party._ground(at)-Vector3.UP*1.2
 if solid:
  var body:=StaticBody3D.new()
  var shape:=CollisionShape3D.new()
  var box:=BoxShape3D.new(); box.size=size; shape.shape=box
  body.position=ground+Vector3.UP*size.y*.5; body.add_child(shape); party._world.add_child(body)
  var mesh:=BoxMesh.new(); mesh.size=size; party._mesh(mesh,Vector3.ZERO,color,body)
  preload("res://party/arena_kit.gd").block(party,body,size,color)
 else:
  var mesh:=BoxMesh.new(); mesh.size=size; party._mesh(mesh,ground+Vector3.UP*size.y*.5,color,party._world)
func build_world():
 _ensure(); markers.clear(); role_labels.clear(); hazards.clear(); end_zones.clear(); pads.clear(); _pad_ready.clear()
 crown=null
 if party.state.kind=="manhunt": downtown().build_world(pursuit_mode())
 if pursuit_mode():pursuit().build()
 for x in ([] if party.state.kind=="manhunt" else [-half().x,half().x]): _box(center()+Vector2(x,0),Vector3(.15,.09,half().y*2),Color("5fc9b8"))
 for z in ([] if party.state.kind=="manhunt" else [-half().y,half().y]): _box(center()+Vector2(0,z),Vector3(half().x*2,.09,.15),Color("5fc9b8"))
 for id in party.state.roster:
  var ring:=TorusMesh.new(); ring.inner_radius=.7; ring.outer_radius=.86
  markers[id]=party._mesh(ring,Vector3.ZERO,Color("5fc9b8"),party._world)
  if party.state.kind in ["manhunt","bulldog"]:
   var label:=Label3D.new(); label.billboard=BaseMaterial3D.BILLBOARD_ENABLED
   label.font_size=36; label.outline_size=12; label.pixel_size=.00085; label.fixed_size=true
   if pursuit_mode():label.font_size=24;label.pixel_size=.00075;label.outline_size=7
   party._world.add_child(label); role_labels[id]=label
 if party.state.kind=="bulldog":
  for x in [-SAFE_LINE-2,SAFE_LINE+2]:
   var mesh:=BoxMesh.new(); mesh.size=Vector3(10,.035,half().y*2)
   end_zones.append(party._mesh(mesh,party._ground(center()+Vector2(x,0))-Vector3.UP*1.17,Color("70baf0") if x<0 else Color("e8c547"),party._world))
   party._sign(party._ground(center()+Vector2(x,0)),"BLUE SAFE END" if x<0 else "GOLD SAFE END")
  var arrow:=PrismMesh.new(); arrow.size=Vector3(2,.15,3)
  guide=party._mesh(arrow,party._ground(center())-Vector3.UP*1.05,Color("e8c547"),party._world)
  party._sign(party._ground(center()+Vector2(0,-half().y)),"RED SHARKS TAG · TEAL MINNOWS CROSS TO THE LIT END")
 else:
  if party.state.kind!="manhunt": _playground()
  if party.state.kind=="crown_chase":
   crown=preload("res://party/crown_follower.gd").new(); crown.party=party; crown.scale=Vector3.ONE*.70; party._world.add_child(crown)
   var velvet:=SphereMesh.new(); velvet.radius=.27; velvet.height=.32
   var cap: MeshInstance3D=party._mesh(velvet,Vector3(0,.09,0),Color("a6203c"),crown)
   cap.material_override.emission_enabled=false; cap.material_override.roughness=1.0
   var rim:=TorusMesh.new(); rim.inner_radius=.26; rim.outer_radius=.35
   party._mesh(rim,Vector3.ZERO,Color("e8c547"),crown)
   for i in 5:
    var peak:=PrismMesh.new(); peak.size=Vector3(.14,.26,.12)
    party._mesh(peak,Vector3(cos(i*TAU/5)*.29,.13,sin(i*TAU/5)*.29),Color("e8c547"),crown)
  elif bool(party.state.playground.solo):
   var ball:=SphereMesh.new(); ball.radius=.7; ball.height=1.4
   hazards.append(party._mesh(ball,Vector3.ZERO,Color("f08a6c"),party._world))
  if party.state.kind not in ["crown_chase","manhunt"]: party._sign(party._ground(center()),"RED SEARCHERS TAG · TEAL HIDERS RUN · TAGGED HIDERS TURN RED")
 sync_visuals()
func action(id: String, action_name: String) -> bool:
 if not party._authority(): return true
 _ensure()
 var row: Dictionary=party.state.roster[id]
 var rider: Node3D=party._riders().get(id)
 if not is_instance_valid(rider): return true
 if party.state.kind=="bulldog" and (float(party.state.playground.heat_pause)>0 or float(party.state.playground.wave_pause)>0 or row.crossed): return true
 if action_name=="use" and party._clock>=float(row.ready):
  if float(row.get("knock_until",0))>float(party.state.elapsed): return true
  if party.state.kind=="manhunt" and row.searcher and float(party.state.playground.headstart)>0: return true
  row.ready=party._clock+1.7
  row.dive_until=float(party.state.elapsed)+1.05
  var direction: Vector3=-rider.global_basis.z
  party._effect(id,"dive",Vector3.ZERO,Vector2(direction.x,direction.z).normalized()*10.0)
 elif action_name in ["rescue","interact"] and party._clock>=float(row.ready):
  row.ready=party._clock+3.0
  # Rescue never grants survival/crossing progress or protection.
  party._effect(id,"rescue",spawn(id,party.state.roster.keys().find(id)),Vector2.ZERO)
 return true
func _at(rider: Node3D) -> Vector2: return Vector2(rider.global_position.x,rider.global_position.z)
func _tag(id: String):
 var row: Dictionary=party.state.roster[id]
 if row.searcher: return
 row.searcher=true; row.tagged_at=float(party.state.elapsed); row.immunity=1.2
 if party.state.kind!="bulldog": row.points=int(party.state.elapsed)
func _survivors() -> Array:
 return party.state.roster.keys().filter(func(id): return not party.state.roster[id].searcher)
func tick(dt: float, riders: Dictionary):
 _ensure()
 if not party._authority(): sync_visuals(); return
 if party.state.phase!="playing" or party.state.get("circuit_paused",false) or party.get_tree().paused: sync_visuals(); return
 var game: Dictionary=party.state.playground
 game.lock=maxf(0,float(game.lock)-dt)
 game.headstart=maxf(0,float(game.headstart)-dt)
 _bounce_tick(riders)
 if party.state.kind=="bulldog":
  if float(game.heat_pause)>0:
   game.heat_pause=maxf(0,float(game.heat_pause)-dt)
   if float(game.heat_pause)<=0: _begin_heat(riders)
   sync_visuals(riders); return
  game.heat_left=maxf(0,float(game.heat_left)-dt)
 for id in party.state.roster:
  var row: Dictionary=party.state.roster[id]
  row.immunity=maxf(0,float(row.immunity)-dt)
  var rider: Node3D=riders.get(id)
  if not is_instance_valid(rider): continue
  var offset: Vector2=_at(rider)-center()
  if absf(offset.x)>half().x+2 or absf(offset.y)>half().y+2 or rider.global_position.y<party._ground(_at(rider)).y-8:
   var safe: Vector3=downtown().safe_recovery(_at(rider)) if party.state.kind=="manhunt" else party._ground(center()+offset.clamp(-half()+Vector2.ONE,half()-Vector2.ONE))
   party._effect(id,"rescue",safe,Vector2.ZERO)
 if pursuit_mode():pursuit().tick(dt,riders);sync_visuals(riders);return
 if party.state.kind=="crown_chase": _crown_tick(dt,riders)
 else:
  if party.state.kind=="bulldog": _wave_tick(dt,riders)
  if party.state.kind=="manhunt" and game.solo and float(game.headstart)<=0: _solo_seek(dt,riders)
  if (party.state.kind=="bulldog" and float(game.wave_pause)<=0) or (party.state.kind=="manhunt" and float(game.headstart)<=0): _contacts(riders)
  var live:=_survivors()
  var has_tag: bool=party.state.roster.values().any(func(row): return float(row.tagged_at)>=0)
  var ended: bool=(live.size()<=1 and party.state.roster.size()>1 and has_tag) or (game.solo and live.is_empty())
  if party.state.kind=="bulldog":
   if ended or float(game.heat_left)<=0: _end_heat()
  elif ended: game.done=true
 sync_visuals(riders)
func _solo_seek(dt: float, riders: Dictionary):
 var game: Dictionary=party.state.playground
 var live:=_survivors()
 if live.is_empty() or not riders.has(live[0]): return
 var rider: Node3D=riders[live[0]]
 var seeker:=Vector2(game.seeker[0],game.seeker[1])
 var goal: Vector3=downtown().solo_goal(seeker,_at(rider))
 seeker=seeker.move_toward(Vector2(goal.x,goal.z),dt*(4.3+minf(1.5,float(party.state.elapsed)*.025)))
 game.seeker=[seeker.x,seeker.y]
 if seeker.distance_to(_at(rider))<1.45 and downtown().clear_between(party._ground(seeker),rider.global_position): _tag(live[0])
func _clear_contact(a: Node3D,b: Node3D) -> bool:
 var query:=PhysicsRayQueryParameters3D.create(a.global_position+Vector3.UP*.9,b.global_position+Vector3.UP*.9,1)
 var excluded: Array[RID]=[]
 for rider in party._riders().values():
  if rider is CollisionObject3D: excluded.append(rider.get_rid())
 query.exclude=excluded
 return party.get_world_3d().direct_space_state.intersect_ray(query).is_empty()
func _soft_hit(id: String, push: Vector2):
 # Recovery lives in the authoritative snapshot: remote physics does not sync knock_t.
 party.state.roster[id].knock_until=float(party.state.elapsed)+1.9
 party._effect(id,"hit",Vector3.ZERO,push)
func _contacts(riders: Dictionary):
 var game: Dictionary=party.state.playground
 # Freeze source roles for this tick: infection cannot cascade through a cluster instantly.
 var searchers: Array=party.state.roster.keys().filter(func(id): return party.state.roster[id].searcher)
 for id in _survivors():
  var rider: Node3D=riders.get(id)
  if not is_instance_valid(rider) or float(party.state.roster[id].immunity)>0: continue
  if party.state.kind=="bulldog" and (party.state.roster[id].crossed or absf((_at(rider)-center()).x)>=SAFE_LINE): continue
  for source in searchers:
   var other: Node3D=riders.get(source)
   if not is_instance_valid(other) or float(party.state.roster[source].immunity)>0 or float(party.state.roster[source].get("knock_until",0))>float(party.state.elapsed): continue
   var radius:=TAG_RADIUS+(.65 if float(party.state.roster[source].dive_until)>float(party.state.elapsed) else 0.0)
   if rider.global_position.distance_to(other.global_position)<=radius and _clear_contact(rider,other):
    _tag(id)
    if party.state.kind=="bulldog": party.state.roster[source].points+=1
    var push:=(_at(rider)-_at(other)).normalized()
    if push.length_squared()<.1: push=Vector2.RIGHT
    _soft_hit(id,push*(5.0 if float(party.state.roster[source].dive_until)>float(party.state.elapsed) else 3.5))
    break
func _crown_tick(dt: float, riders: Dictionary):
 var game: Dictionary=party.state.playground
 var holder: Node3D=riders.get(str(game.holder))
 if not is_instance_valid(holder): game.holder=""
 if is_instance_valid(holder):
  game.crown_at=[holder.global_position.x,holder.global_position.z]
  var held:=party.has_method("toybox") and str(party.toybox().held_by(str(game.holder)))!=""
  if held or float(holder.get("knock_t"))>.15:
   game.holder=""; game.lock=.5
 if game.holder=="" and float(game.lock)<=0:
  for id in party.state.roster:
   if riders.has(id) and _at(riders[id]).distance_to(Vector2(game.crown_at[0],game.crown_at[1]))<2:
    game.holder=id; game.lock=1.2; break
 elif float(game.lock)<=0:
  for id in party.state.roster:
   if id==game.holder or not riders.has(id) or float(party.state.roster[id].get("knock_until",0))>float(party.state.elapsed): continue
   var radius:=TAG_RADIUS+(.8 if float(party.state.roster[id].dive_until)>float(party.state.elapsed) else 0.0)
   if riders[id].global_position.distance_to(holder.global_position)<=radius and _clear_contact(riders[id],holder):
    var previous: String=str(game.holder)
    game.holder=id; game.lock=1.2
    var push:=(_at(holder)-_at(riders[id])).normalized()
    if push.length_squared()<.1: push=Vector2.RIGHT
    _soft_hit(previous,push*(5.0 if float(party.state.roster[id].dive_until)>float(party.state.elapsed) else 3.5))
    break
 if party.state.roster.has(game.holder):
  var row: Dictionary=party.state.roster[game.holder]
  row.hold_time=float(row.get("hold_time",0))+dt; row.points=floori(float(row.hold_time)*10)
  game.crown_at=[riders[game.holder].global_position.x,riders[game.holder].global_position.z]
func _heat_duration() -> float:
 var remaining_heats:=maxi(1,BULLDOG_HEATS-int(party.state.get("playground",{}).get("heat",1))+1)
 return maxf(0.1,(float(party.state.get("remaining",party.state.config.get("duration",60)))-HEAT_BREAK*(remaining_heats-1))/remaining_heats)
func _end_heat():
 var game: Dictionary=party.state.playground
 if float(game.heat_pause)>0 or game.done: return
 for id in _survivors(): party.state.roster[id].points+=3
 if int(game.heat)>=BULLDOG_HEATS: game.done=true
 else: game.heat_pause=HEAT_BREAK
func _begin_heat(riders: Dictionary):
 var game: Dictionary=party.state.playground
 game.heat+=1; game.heat_left=_heat_duration(); game.wave=1; game.wave_left=22.0; game.wave_pause=3.0; game.side=1
 var ids: Array=party.state.roster.keys()
 var first: String=str(ids[posmod(int(party.state.round)+int(game.heat)-2,ids.size())])
 for index in ids.size():
  var id: String=str(ids[index]); var row: Dictionary=party.state.roster[id]
  row.searcher=id==first and ids.size()>1; row.tagged_at=-1.0; row.crossed=false; row.heat_crossings=0
  row.immunity=1.5; row.knock_until=0.0; row.dive_until=0.0; row.ready=0.0
  if riders.has(id): party._effect(id,"rescue",spawn(id,index),Vector2.ZERO)
func _wave_tick(dt: float, riders: Dictionary):
 var game: Dictionary=party.state.playground
 game.wave_pause=maxf(0,float(game.wave_pause)-dt)
 if float(game.wave_pause)>0: return
 game.wave_left=maxf(0,float(game.wave_left)-dt)
 game.hazards=[]
 for id in _survivors():
  var rider: Node3D=riders.get(id)
  if not is_instance_valid(rider): continue
  var row: Dictionary=party.state.roster[id]
  if row.crossed: continue
  if (_at(rider).x-center().x)*int(game.side)>=SAFE_LINE:
   row.crossed=true; row.crossings+=1; row.heat_crossings+=1; row.points+=2
 var live:=_survivors()
 if float(game.wave_left)<=0:
  for id in live:
   if not party.state.roster[id].crossed: _tag(id)
  live=_survivors()
 if not live.is_empty() and live.all(func(id): return party.state.roster[id].crossed):
  game.wave+=1; game.side=-int(game.side); game.wave_left=maxf(17,22-int(game.wave)*.3); game.wave_pause=3.0
  for id in live: party.state.roster[id].crossed=false; party.state.roster[id].immunity=1.5
func sync_visuals(riders: Dictionary={}):
 var game: Dictionary=party.state.playground
 if party.state.kind=="bulldog":
  for index in end_zones.size():
   var active: bool=(index==1)==(int(game.side)>0)
   var color:=Color("e8c547") if index==1 else Color("70baf0")
   end_zones[index].material_override.albedo_color=color if active else color.darkened(.65)
  if is_instance_valid(guide):
   guide.rotation.y=-PI/2 if int(game.side)>0 else PI/2
   guide.material_override.albedo_color=Color("e8c547") if int(game.side)>0 else Color("70baf0")
 if riders.is_empty(): riders=party._riders()
 for id in markers:
  var mesh: Node3D=markers[id]; var rider: Node3D=riders.get(id)
  if not is_instance_valid(mesh): continue
  mesh.visible=is_instance_valid(rider) and party.state.roster.has(id)
  if not mesh.visible: continue
  mesh.position=party._ground(_at(rider))-Vector3.UP*1.08
  var color:=Color("e8c547") if party.state.kind=="crown_chase" and game.holder==id else Color("f08a6c") if party.state.roster[id].searcher else Color("5fc9b8")
  mesh.material_override.albedo_color=color; mesh.material_override.emission=color
  if role_labels.has(id):
   var label: Label3D=role_labels[id]
   label.position=rider.global_position+Vector3.UP*(3.05 if pursuit_mode() else 2.5); label.modulate=color
   label.text=("HUNTER" if party.state.roster[id].searcher else "RUNNER") if pursuit_mode() else (("SHARK" if party.state.roster[id].searcher else "SAFE" if party.state.roster[id].crossed else "MINNOW") if party.state.kind=="bulldog" else ("SEARCHER" if party.state.roster[id].searcher else "HIDER"))
 if is_instance_valid(crown):
  var holder: Node3D=riders.get(str(game.holder))
  crown.global_transform=head_transform(holder) if is_instance_valid(holder) else Transform3D(Basis.IDENTITY,party._ground(Vector2(game.crown_at[0],game.crown_at[1]))+Vector3.UP)
  crown.basis=crown.basis.orthonormalized()*.70
 for i in hazards.size():
  if not is_instance_valid(hazards[i]): continue
  if party.state.kind=="bulldog" and i<game.hazards.size(): hazards[i].position=party._ground(Vector2(game.hazards[i][0],game.hazards[i][1]))-Vector3.UP*(1.2 if i==3 else .55)
  elif party.state.kind=="manhunt": hazards[i].position=party._ground(Vector2(game.seeker[0],game.seeker[1]))
func finished() -> bool: return bool(party.state.playground.done)
func ahead(a: String,b: String) -> bool:
 var game: Dictionary=party.state.playground
 var aa: Dictionary=party.state.roster[a]; var bb: Dictionary=party.state.roster[b]
 if pursuit_mode():return int(aa.points)>int(bb.points)
 if party.state.kind=="crown_chase":
  return float(aa.get("hold_time",0))>float(bb.get("hold_time",0))
 if party.state.kind=="bulldog": return int(aa.points)>int(bb.points)
 if aa.searcher!=bb.searcher: return not aa.searcher
 return float(aa.tagged_at)>float(bb.tagged_at)
func bot_goal(id: String,rider: Node3D) -> Vector3:
 _ensure()
 var game: Dictionary=party.state.playground; var row: Dictionary=party.state.roster[id]
 if party.state.kind=="manhunt": return pursuit().bot_goal(id,rider) if pursuit_mode() else downtown().bot_goal(id,rider)
 var riders: Dictionary=party._riders()
 var target: Node3D=null; var nearest:=INF
 for other in party.state.roster:
  if other==id or not riders.has(other): continue
  var wants: bool=other==game.holder if party.state.kind=="crown_chase" else party.state.roster[other].searcher!=row.searcher
  if not wants: continue
  var distance: float=rider.global_position.distance_squared_to(riders[other].global_position)
  if distance<nearest: nearest=distance; target=riders[other]
 if party.state.kind=="crown_chase" and game.holder=="": return party._ground(Vector2(game.crown_at[0],game.crown_at[1]))
 if party.state.kind=="bulldog" and (float(game.heat_pause)>0 or float(game.wave_pause)>0): return rider.global_position
 if party.state.kind=="bulldog" and not row.searcher:
  # Distinct lanes spread minnows across the field on outbound and return waves.
  var lane: float=(-23.0 if posmod(id.hash(),2)==0 else 23.0)
  if absf(_at(rider).y-center().y-lane)>1.5 and (_at(rider).x-center().x)*int(game.side)<-5: return party._ground(center()+Vector2(-int(game.side)*5,lane))
  if row.crossed or float(game.wave_pause)>0: return rider.global_position
  return party._ground(center()+Vector2(int(game.side)*(SAFE_LINE+3),lane))
 if is_instance_valid(target):
  if row.searcher or (party.state.kind=="crown_chase" and game.holder!=id):
   if nearest<9 and float(row.ready)<=party._clock: action(id,"use")
   return target.global_position+target.velocity*.22
  var away:=(_at(rider)-_at(target)).normalized()
  var goal:=(_at(rider)+away*7-center()).clamp(-half()+Vector2(3,3),half()-Vector2(3,3))
  if goal.distance_to(_at(rider)-center())<2: goal=Vector2(-goal.y,goal.x*.45).clamp(-half()+Vector2(3,3),half()-Vector2(3,3))
  return party._ground(center()+goal)
 return party._ground(center()+Vector2(cos(float(party.state.elapsed)*.6+id.hash())*half().x*.74,sin(float(party.state.elapsed)*.6+id.hash())*half().y*.72))
func camera_points() -> Array:
 return [party._ground(center()-half()),party._ground(center()+half())]
func status(id: String) -> String:
 _ensure()
 var game: Dictionary=party.state.playground; var row: Dictionary=party.state.roster[id]
 if pursuit_mode():return pursuit().status(id)
 if party.state.kind=="crown_chase": return "%.1fs held%s" % [float(row.get("hold_time",0))," · CROWN" if game.holder==id else ""]
 if party.state.kind=="manhunt": return ("Searcher · Wait %ds" % ceili(game.headstart) if float(game.headstart)>0 else "Searcher · Search alleys; hiders appear only in sight") if row.searcher else "Downtown hider · %d left · Break sight and hide!" % _survivors().size()
 var prefix: String="Heat %d/%d · %d pts · " % [int(game.heat),int(game.total_heats),int(row.points)]
 if float(game.heat_pause)>0: return prefix+"Rejoin in %ds" % ceili(game.heat_pause)
 var destination: String="GOLD →" if int(game.side)>0 else "← BLUE"
 if float(game.wave_pause)>0: return prefix+"Ready %ds · Next: %s" % [ceili(game.wave_pause),destination]
 return prefix+("RED Shark · Tag TEAL minnows in middle" if row.searcher else "TEAL Minnow · Safe! Wait for next crossing" if row.crossed else "Cross to %s · %ds" % [destination,ceili(game.wave_left)])

func guidance_target(id: String) -> Dictionary:
 _ensure()
 if not party.state.roster.has(id): return {}
 var game: Dictionary=party.state.playground
 var row: Dictionary=party.state.roster[id]
 if pursuit_mode():return pursuit().guidance(id)
 if party.state.kind=="bulldog" and not row.searcher:
  if row.crossed: return {}
  return {"at":party._ground(center()+Vector2(int(game.side)*(SAFE_LINE+3),0)),"label":"GOLD SAFE END →" if int(game.side)>0 else "← BLUE SAFE END","color":Color("e8c547") if int(game.side)>0 else Color("70baf0")}
 if party.state.kind=="manhunt":
  var actor: Node3D=party._riders().get(id)
  if not row.searcher or not is_instance_valid(actor): return {}
  var visible: Array=downtown().visible_targets(id,actor,false)
  if visible.is_empty(): return {}
  return {"at":visible[0].global_position,"label":"HIDER IN SIGHT","color":Color("5fc9b8")}
 if party.state.kind=="crown_chase":
  if game.holder==id: return {}
  var holder: Node3D=party._riders().get(str(game.holder))
  return {"at":holder.global_position if is_instance_valid(holder) else party._ground(Vector2(game.crown_at[0],game.crown_at[1])),"label":"CHASE THE CROWN","color":Color("e8c547")}
 var rider: Node3D=party._riders().get(id)
 if not is_instance_valid(rider): return {}
 var target: Node3D=null
 var nearest:=INF
 for other in _survivors():
  if other==id or (party.state.kind=="bulldog" and party.state.roster[other].crossed): continue
  var runner: Node3D=party._riders().get(other)
  if not is_instance_valid(runner): continue
  var distance: float=rider.global_position.distance_squared_to(runner.global_position)
  if distance<nearest: nearest=distance; target=runner
 if not is_instance_valid(target): return {}
 return {"at":target.global_position,"label":"TAG TEAL RUNNERS","color":Color("5fc9b8")}

# Use the currently visible posed skeleton, including a dive/bonk clone.
static func head_transform(rider: Node3D) -> Transform3D:
 var sk: Skeleton3D=rider.get("rider_skel")
 for pose_name in ["PartyDivePose","PartyBonkPose","PartyBodyPhysics"]:
  var pose: Node=rider.get_node_or_null(pose_name)
  if pose and is_instance_valid(pose.copy):
   var posed: Array=pose.copy.find_children("*","Skeleton3D",true,false)
   if not posed.is_empty(): sk=posed[0]
 if is_instance_valid(sk):
  var bone:=sk.find_bone("head")
  if bone>=0:
   var rest:=sk.get_bone_global_rest(bone)
   var fit: Transform3D=sk.get_meta("kit_head_fit",Transform3D.IDENTITY)
   var frame:=sk.global_transform if sk.get_meta("party_physical_render",false) else sk.get_global_transform_interpolated()
   return frame*sk.get_bone_global_pose(bone)*rest.affine_inverse()*fit*Transform3D(Basis.IDENTITY,Vector3(0,1.79,0))
 return rider.global_transform*Transform3D(Basis.IDENTITY,Vector3(0,1.79,0))

func _playground():
 # Crown: a jumpable central dais with four approach ramps and outer juking lanes.
 # Manhunt: staggered hideouts with two exits, no sealed corners or narrow slots.
 var hide: bool=party.state.kind=="manhunt"
 for side in [-1,1]:
  for lane in [-1,1]:
   var offset:=Vector2(side*half().x*.56,lane*half().y*.48)
   _box(center()+offset,Vector3(9,2.4 if hide else 1.1,2.5),Color("70baf0"),true)
   _box(center()+offset+Vector2(side*5,lane*4),Vector3(2.5,2.4 if hide else 1.1,6),Color("b59cf0"),true)
 if hide:
  for x in [-9,9]: _box(center()+Vector2(x,0),Vector3(3,3.0,12),Color("f08a6c"),true)
 else:
  _box(center(),Vector3(12,1.2,12),Color("e8c547"),true)
  for side in [-1,1]:
   for axis in 2:
    var ramp:=StaticBody3D.new(); party._world.add_child(ramp)
    var at:=Vector2(side*9,0) if axis==0 else Vector2(0,side*9)
    ramp.position=party._ground(center()+at)-Vector3.UP*.6
    ramp.rotation.z=-side*atan(.2) if axis==0 else 0.0
    ramp.rotation.x=side*atan(.2) if axis==1 else 0.0
    var mesh:=BoxMesh.new(); mesh.size=Vector3(6,.25,5) if axis==0 else Vector3(5,.25,6)
    var shape:=CollisionShape3D.new(); var box:=BoxShape3D.new(); box.size=mesh.size; shape.shape=box; ramp.add_child(shape)
    party._mesh(mesh,Vector3.ZERO,Color("f08a6c"),ramp)
 for at: Vector2 in crown_pads():
  var ground: Vector3=party._ground(center()+at)-Vector3.UP*1.13
  var disc:=CylinderMesh.new(); disc.top_radius=2.4; disc.bottom_radius=2.4; disc.height=.12
  var pad: MeshInstance3D=party._mesh(disc,ground,Color("ef96bf"),party._world)
  pads.append(pad)
  party._sign(ground,"BOING!")
 if party.state.kind=="crown_chase" and party._authority() and party.has_method("toybox"):
  for i in clampi(party.state.roster.size()+2,4,8):
   var offset:=Vector2((-1 if i%2==0 else 1)*half().x*.32,(-1 if i%4<2 else 1)*half().y*.72)
   offset.x+=(i/4)*3
   party.toybox().spawn_prop("crown_toy_"+str(i),"ball" if i%3==0 else "crate",party._ground(center()+offset),{"radius":.6,"size":Vector3(1.2,1.2,1.2),"mass":1.5,"bounce":.6,"color":party.COLORS[i%6]})
 # Floodlights keep spring dusk games readable.
 for x in [-half().x*.85,half().x*.85]:
  var light:=OmniLight3D.new(); light.position=party._ground(center()+Vector2(x,0))+Vector3.UP*12
  light.omni_range=65; light.light_energy=3.0; light.light_color=Color("fff1d4"); light.shadow_enabled=false
  party._world.add_child(light)

func _bounce_tick(riders: Dictionary):
 if party.state.kind in ["bulldog","manhunt"]: return
 for id in party.state.roster:
  var rider: Node3D=riders.get(id)
  if not is_instance_valid(rider) or party._clock<float(_pad_ready.get(id,0)): continue
  for at: Vector2 in crown_pads():
   var ground: Vector3=party._ground(center()+at)
   if _at(rider).distance_to(center()+at)<2.5 and rider.global_position.y<ground.y+1.0 and rider.velocity.y<=1:
    _pad_ready[id]=party._clock+1.0
    party._effect(id,"trampoline",Vector3.ZERO,Vector2.ZERO,"10.5")
    break
