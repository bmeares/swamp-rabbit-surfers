extends RefCounted
# Server-owned close-call points, shared by rotating pursuit and online hiding.
const NEAR_RADIUS:=40.0*.3048
const CLOSE_RADIUS:=20.0*.3048
const INTERVAL:=2.0
const MAX_COUNTER:=1000000000
static func reset(row: Dictionary):
 row.proximity_time=0.0;row.proximity_rate=0

static func tick(game: RefCounted,dt: float,riders: Dictionary,multiplier:=1):
 var party: Node=game.party
 if not party._authority() or party.state.get("phase","")!="playing" or party.get_tree().paused or party.state.get("circuit_paused",false) or not is_finite(dt) or dt<=0:return
 var data: Dictionary=party.state.playground
 var eligible:=not bool(data.get("done",false)) and float(data.get("headstart",0))<=0
 for id in party.state.roster:
  var row: Dictionary=party.state.roster[id];var rider: Node3D=riders.get(id)
  if not eligible or row.get("searcher",false) or not is_instance_valid(rider) or rider.get("parked")==true or float(row.get("immunity",0))>0:
   reset(row);continue
  var nearest:=INF
  for other in party.state.roster:
   var searcher: Dictionary=party.state.roster[other]
   if not searcher.get("searcher",false) or float(searcher.get("immunity",0))>0:continue
   var hunter: Node3D=riders.get(other)
   if not is_instance_valid(hunter) or hunter.get("parked")==true:continue
   var distance:=rider.global_position.distance_to(hunter.global_position)
   var tag_reach: float=game.TAG_RADIUS+(.65 if float(searcher.get("dive_until",0))>float(party.state.elapsed) else 0.0)
   if distance<=tag_reach:
    nearest=INF;break # Contact always wins, even if another searcher is farther away.
   if distance<=NEAR_RADIUS and distance<nearest and game.downtown().clear_between(rider.global_position,hunter.global_position):nearest=distance
  if data.get("solo",false):
   var point: Vector3=party._ground(Vector2(data.seeker[0],data.seeker[1]))
   var distance:=rider.global_position.distance_to(point)
   if distance>game.TAG_RADIUS and distance<=NEAR_RADIUS and game.downtown().clear_between(rider.global_position,point):nearest=distance
  var rate:=2 if nearest<=CLOSE_RADIUS else 1 if nearest<=NEAR_RADIUS else 0
  if rate==0:reset(row);continue
  row.proximity_rate=rate*multiplier
  var held:=float(row.get("proximity_time",0))+minf(dt,INTERVAL)
  if held+.000001<INTERVAL:
   row.proximity_time=held;continue
  row.proximity_time=maxf(0,held-INTERVAL)
  var gained:=rate*multiplier
  row.points=int(row.get("points",0))+gained
  row.proximity_points=mini(MAX_COUNTER,int(row.get("proximity_points",0))+gained)
  data.proximity_seq=mini(MAX_COUNTER,int(data.get("proximity_seq",0))+1)
  data.proximity_at=[rider.global_position.x,rider.global_position.y+2.2,rider.global_position.z]
  data.proximity_award=gained;data.proximity_player=str(id)

static func status(row: Dictionary,multiplier:=1) -> String:
 var rate:=int(row.get("proximity_rate",0))
 if rate>0:return "Close call: +%d in %.1fs" % [rate,maxf(0,INTERVAL-float(row.get("proximity_time",0)))]
 return "Stay close: +%d–%d / 2s" % [multiplier,2*multiplier]
