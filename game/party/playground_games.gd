extends RefCounted
# Downtown After Dark (kind "manhunt"). Contact, roles and the solo seeker are host-owned; replicas only draw snapshot data.
const HEADSTART := 12.0
const TAG_RADIUS := 1.7
var party: Node
var seen_round := -1
var markers := {}
var role_labels := {}
var hazards: Array = []
var _downtown: RefCounted
var _pursuit: RefCounted
const PROXIMITY=preload("res://party/chase_proximity.gd")
# ---- hub lifecycle hooks (party/game_kinds.gd documents the module contract) ----
static func launch_xz(_kind: String,_course: String,_round: int) -> Vector2: return Vector2(170,-390)
## The hunter waits out the runners' head start.
func rider_locked(_id: String,row: Dictionary) -> bool:
 return bool(row.get("searcher",false)) and float(party.state.get("playground",{}).get("headstart",0))>0
func stage_goal() -> String:
 return "Stay near the hunter to score · Grab lanterns · Reach refuges" if pursuit_mode() else "Stay near searchers to score · Escape tags · Caught hiders join RED"
func pursuit() -> RefCounted:
 if _pursuit==null:_pursuit=preload("res://party/downtown_pursuit.gd").new(self)
 return _pursuit
func pursuit_mode() -> bool:return bool(party.state.get("playground",{}).get("pursuit_mode",false))
func center() -> Vector2: return preload("res://party/downtown_manhunt.gd").CENTER
func half() -> Vector2:
 return preload("res://party/downtown_manhunt.gd").HALF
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
 party.state.playground = {"headstart":HEADSTART, "solo":ids.size()==1, "seeker":[center().x, center().y], "done":false}
 var start: Vector3=downtown().spawn(0,true)
 party.state.playground.seeker=[start.x,start.z]
 for id in ids:
  var row: Dictionary = party.state.roster[id]
  row.searcher = id==first and ids.size()>1
  row.tagged_at = -1.0
  row.dive_until = 0.0
  row.immunity = 0.0
  row.knock_until = 0.0
  row.proximity_points=0
  PROXIMITY.reset(row)
 party.state.playground.pursuit_mode=preload("res://party/downtown_pursuit.gd").should_use(party)
 if pursuit_mode():pursuit().setup()
func spawn(id: String, _index: int) -> Vector3:
 _ensure()
 var hiders: Array=party.state.roster.keys().filter(func(other): return not party.state.roster[other].searcher)
 return downtown().spawn(maxi(0,hiders.find(id)),bool(party.state.roster[id].searcher))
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
 if row.searcher:rider.party_stats.speed=7.15
 rider.air_hops_max = int(rider.party_stats.hops)
 if row.searcher and float(party.state.playground.headstart)>0: rider.party_locked=true
 # _prepare applies its generic lock after this hook; the speed override also holds searchers.
 if row.searcher and float(party.state.playground.headstart)>0: rider.party_stats.speed=0.0
func build_world():
 _ensure(); markers.clear(); role_labels.clear(); hazards.clear()
 downtown().build_world(pursuit_mode())
 if pursuit_mode():pursuit().build()
 for id in party.state.roster:
  var ring:=TorusMesh.new(); ring.inner_radius=.7; ring.outer_radius=.86
  markers[id]=party._mesh(ring,Vector3.ZERO,Color("5fc9b8"),party._world)
  var label:=Label3D.new(); label.billboard=BaseMaterial3D.BILLBOARD_ENABLED
  label.font_size=36; label.outline_size=12; label.pixel_size=.00085; label.fixed_size=true
  if pursuit_mode():label.font_size=24;label.pixel_size=.00075;label.outline_size=7
  party._world.add_child(label); role_labels[id]=label
 if bool(party.state.playground.solo):
  var ball:=SphereMesh.new(); ball.radius=.7; ball.height=1.4
  hazards.append(party._mesh(ball,Vector3.ZERO,Color("f08a6c"),party._world))
 sync_visuals()
func action(id: String, action_name: String) -> bool:
 if not party._authority(): return true
 _ensure()
 var row: Dictionary=party.state.roster[id]
 var rider: Node3D=party._riders().get(id)
 if not is_instance_valid(rider): return true
 if action_name=="use" and party._clock>=float(row.ready):
  if float(row.get("knock_until",0))>float(party.state.elapsed): return true
  if row.searcher and float(party.state.playground.headstart)>0: return true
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
 row.points=int(party.state.elapsed)+int(row.get("proximity_points",0))
 PROXIMITY.reset(row)
func _survivors() -> Array:
 return party.state.roster.keys().filter(func(id): return not party.state.roster[id].searcher)
func tick(dt: float, riders: Dictionary):
 _ensure()
 if not party._authority(): sync_visuals(); return
 if party.state.phase!="playing" or party.state.get("circuit_paused",false) or party.get_tree().paused: sync_visuals(); return
 var game: Dictionary=party.state.playground
 var scoring_dt:=maxf(0,dt-minf(dt,float(game.headstart)))
 game.headstart=maxf(0,float(game.headstart)-dt)
 for id in party.state.roster:
  var row: Dictionary=party.state.roster[id]
  row.immunity=maxf(0,float(row.immunity)-dt)
  var rider: Node3D=riders.get(id)
  if not is_instance_valid(rider): continue
  var offset: Vector2=_at(rider)-center()
  if absf(offset.x)>half().x+2 or absf(offset.y)>half().y+2 or rider.global_position.y<party._ground(_at(rider)).y-8:
   var safe: Vector3=downtown().safe_recovery(_at(rider))
   party._effect(id,"rescue",safe,Vector2.ZERO)
 if pursuit_mode():
  pursuit().tick(dt,riders)
  PROXIMITY.tick(self,scoring_dt,riders,pursuit().multiplier())
  sync_visuals(riders);return
 if game.solo and float(game.headstart)<=0: _solo_seek(dt,riders)
 if not game.solo and float(game.headstart)<=0: downtown().ping_tick(dt,_survivors(),riders)
 if float(game.headstart)<=0: _contacts(riders)
 PROXIMITY.tick(self,scoring_dt,riders)
 var live:=_survivors()
 var has_tag: bool=party.state.roster.values().any(func(row): return float(row.tagged_at)>=0)
 var ended: bool=(live.size()<=1 and party.state.roster.size()>1 and has_tag) or (game.solo and live.is_empty())
 if ended: game.done=true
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
 # Freeze source roles for this tick: infection cannot cascade through a cluster instantly.
 var searchers: Array=party.state.roster.keys().filter(func(id): return party.state.roster[id].searcher)
 for id in _survivors():
  var rider: Node3D=riders.get(id)
  if not is_instance_valid(rider) or float(party.state.roster[id].immunity)>0: continue
  for source in searchers:
   var other: Node3D=riders.get(source)
   if not is_instance_valid(other) or float(party.state.roster[source].immunity)>0 or float(party.state.roster[source].get("knock_until",0))>float(party.state.elapsed): continue
   var radius:=TAG_RADIUS+(.65 if float(party.state.roster[source].dive_until)>float(party.state.elapsed) else 0.0)
   if rider.global_position.distance_to(other.global_position)<=radius and _clear_contact(rider,other):
    _tag(id)
    party.state.roster[source].tags_made=int(party.state.roster[source].get("tags_made",0))+1
    var push:=(_at(rider)-_at(other)).normalized()
    if push.length_squared()<.1: push=Vector2.RIGHT
    _soft_hit(id,push*(5.0 if float(party.state.roster[source].dive_until)>float(party.state.elapsed) else 3.5))
    break
func sync_visuals(riders: Dictionary={}):
 var game: Dictionary=party.state.playground
 if riders.is_empty(): riders=party._riders()
 if pursuit_mode(): pursuit().sync()
 for id in markers:
  var mesh: Node3D=markers[id]; var rider: Node3D=riders.get(id)
  if not is_instance_valid(mesh): continue
  mesh.visible=is_instance_valid(rider) and party.state.roster.has(id)
  if not mesh.visible: continue
  mesh.position=party._ground(_at(rider))-Vector3.UP*1.08
  var color:=Color("f08a6c") if party.state.roster[id].searcher else Color("5fc9b8")
  mesh.material_override.albedo_color=color; mesh.material_override.emission=color
  if role_labels.has(id):
   var label: Label3D=role_labels[id]
   label.position=rider.global_position+Vector3.UP*(3.05 if pursuit_mode() else 2.5); label.modulate=color
   label.text=("HUNTER" if party.state.roster[id].searcher else "RUNNER") if pursuit_mode() else ("SEARCHER" if party.state.roster[id].searcher else "HIDER")
 for i in hazards.size():
  if not is_instance_valid(hazards[i]): continue
  hazards[i].position=party._ground(Vector2(game.seeker[0],game.seeker[1]))
func finished() -> bool: return bool(party.state.playground.done)
func ahead(a: String,b: String) -> bool:
 var aa: Dictionary=party.state.roster[a]; var bb: Dictionary=party.state.roster[b]
 if pursuit_mode():return int(aa.points)>int(bb.points)
 if aa.searcher!=bb.searcher: return not aa.searcher
 if int(aa.get("proximity_points",0))!=int(bb.get("proximity_points",0)):return int(aa.get("proximity_points",0))>int(bb.get("proximity_points",0))
 return float(aa.tagged_at)>float(bb.tagged_at)
func bot_goal(id: String,rider: Node3D) -> Vector3:
 _ensure()
 return pursuit().bot_goal(id,rider) if pursuit_mode() else downtown().bot_goal(id,rider)
func camera_points() -> Array:
 return [party._ground(center()-half()),party._ground(center()+half())]
func status(id: String) -> String:
 _ensure()
 var game: Dictionary=party.state.playground; var row: Dictionary=party.state.roster[id]
 if pursuit_mode():return pursuit().status(id)
 var ping: String=" · Ping in %ds" % ceili(float(game.get("ping_left",downtown().PING_FIRST)))
 return ("Searcher · Wait %ds" % ceili(game.headstart) if float(game.headstart)>0 else "Searcher · Find hiders"+ping) if row.searcher else "%d pts · Hider · %s%s" % [int(row.points),PROXIMITY.status(row),ping]

func guidance_target(id: String) -> Dictionary:
 _ensure()
 if not party.state.roster.has(id): return {}
 var row: Dictionary=party.state.roster[id]
 if pursuit_mode():return pursuit().guidance(id)
 var actor: Node3D=party._riders().get(id)
 if not row.searcher or not is_instance_valid(actor): return {}
 var visible: Array=downtown().visible_targets(id,actor,false)
 if visible.is_empty():
  var ping: Vector3=downtown().nearest_ping(actor.global_position)
  return {"at":ping,"label":"PING!","color":Color("5fc9b8")} if ping.is_finite() else {}
 return {"at":visible[0].global_position,"label":"HIDER IN SIGHT","color":Color("5fc9b8")}
