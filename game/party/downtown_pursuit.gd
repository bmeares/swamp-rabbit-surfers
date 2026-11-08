extends RefCounted
# Shared-screen pursuit has public routes and rotating hunters. Each rider
# gets the same hunter time; a tag returns a runner to play, never to spectating.
const HEAT_SECONDS:=36.0
const REFUGES:=[Vector2(86.22,-340.27),Vector2(106,-426),Vector2(233,-434)]
const NAMES:=["Court Plaza","Laurens Alley","Poinsett Block"]
var _game: WeakRef
var game: RefCounted:
 get:return _game.get_ref()
var party: Node
func _init(owner: RefCounted):_game=weakref(owner);party=owner.party
static func should_use(owner: Node) -> bool:
 if owner.state.roster.size()<2:return false
 var locals: Array=owner.main.local_riders() if owner.main and owner.main.has_method("local_riders") else []
 return locals.size()>1 or owner.multiplayer.get_peers().is_empty()
func setup():
 var ids: Array=party.state.roster.keys();var data: Dictionary=party.state.playground
 data.pursuit={"heat":1,"total":ids.size(),"left":HEAT_SECONDS,"order":ids.duplicate(),"hunter":str(ids[0]),"completed":[]}
 data.headstart=2.0
 for id: String in ids:
  var row: Dictionary=party.state.roster[id]
  row.searcher=id==str(ids[0]);row.pursuit_last_refuge=-1;row.pursuit_next=0.0;row.pursuit_tags=0;row.pursuit_escapes=0
  var at: Vector3=game.downtown().spawn(maxi(0,ids.find(id)-1),bool(row.searcher))
  for i in REFUGES.size():
   if at.distance_to(refuge(i))<15.0:row.pursuit_last_refuge=i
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
func _advance_heat():
 var data: Dictionary=party.state.playground;var run: Dictionary=data.pursuit
 if str(run.hunter) not in run.completed:run.completed.append(str(run.hunter))
 var hunter:=""
 for candidate: String in run.order:
  if party.state.roster.has(candidate) and candidate not in run.completed:hunter=candidate;break
 if hunter=="":data.done=true;return
 run.heat=int(run.heat)+1;run.left=HEAT_SECONDS
 run.hunter=hunter;data.headstart=2.0
 for id: String in party.state.roster:
  var row: Dictionary=party.state.roster[id];row.searcher=id==hunter;row.immunity=2.0;row.tagged_at=-1.0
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
    party.state.roster[hunter_id].points+=3;party.state.roster[hunter_id].pursuit_tags+=1
    row.hits+=1;row.immunity=2.0;row.pursuit_next=float(party.state.elapsed)+3.0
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
   row.points+=2;row.pursuit_escapes+=1;row.pursuit_last_refuge=i;row.pursuit_next=float(party.state.elapsed)+5.0;row.immunity=maxf(float(row.immunity),1.0)
   break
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
  return game.downtown().route(id,game._at(rider),REFUGES[destination(id,rider)])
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
 return "%d pts · %s · %ds"%[int(row.points),"Hunter: tags +3" if row.searcher else "Runner: refuges +2",ceili(float(data.left))]
func guidance(id: String) -> Dictionary:
 var rider: Node3D=party._riders().get(id)
 if not is_instance_valid(rider):return {}
 if not party.state.roster[id].searcher:
  var index:=destination(id,rider)
  return {"at":refuge(index),"label":NAMES[index].to_upper(),"color":Color("7cdfb7")}
 return {}
