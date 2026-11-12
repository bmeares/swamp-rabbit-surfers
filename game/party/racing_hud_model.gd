extends RefCounted
# Pure presentation model for the Greenville Cup HUD. Reads only the replicated
# `party.state` snapshot and the local rider's own visible properties, so a guest
# that has never run host rules builds exactly the same HUD. Never writes state.
const ROUTES=preload("res://party/racing_routes.gd")
const ITEMS=preload("res://party/racing_items.gd")
const MPH:=2.236936
const GAP_BIN:=4.0 # metres per leader-timing sample (the interval clock).
const MAX_GAP_BINS:=2400
# Warning priority: highest first. Kinds index WARN_COPY in the dashboard.
const FEEDBACK_KINDS:=["hit","tagged","block","blocked","ring","sturdy","landing","jetpack_wait","jetpack_burst"]
const DRIVING_KINDS:=["rocket","late","stall","turbo"]
# Driving-side HUD contract (rider properties / state keys). Integration with a
# renamed field is a one-line change here; every reader tolerates null.
const POWER_FIELD:="race_power"      # rider: {speed, sprint, jump} each 0..MAX_TIER
const SPRINT_FIELD:="race_sprint"    # rider: 0..1, valid on the owner's own rider
const POWER_KINDS:=["speed","sprint","jump"]
const POWER=preload("res://party/racing_power.gd")
const KART=preload("res://party/racing_kart.gd")
const ELEVATED_M:=2.0                # above the road centreline = on a rooftop
var party: Node
var _round:=-1
var _lead_times:=PackedFloat32Array()
var _lead_filled:=0
var _models: Dictionary={}
var _standings: Array=[]
var _order: Array=[]

func _init(owner: Node):party=owner

# "Race 2 of 3": the stage number and the configured series length.
func race_label() -> String:
 var total: int=party.state.get("config",{}).get("playlist",[]).size()
 if total<=0:total=int(party.state.get("config",{}).get("circuit_rounds",1))
 return "Race %d of %d"%[int(party.state.get("stage_number",1)),maxi(1,total)]

func laps() -> int:
 return maxi(1,int(party.state.get("racing",{}).get("laps",ROUTES.laps(str(party.state.get("course","unity"))))))

func length() -> float:
 return maxf(1.0,float(party.state.get("racing",{}).get("length",1.0)))

func place(id: String) -> int:
 return clampi(int(party.state.roster.get(id,{}).get("race",{}).get("place",1)),1,maxi(1,party.state.roster.size()))

func lap_of(row: Dictionary) -> int:
 var race: Dictionary=row.get("race",{})
 var by_progress:=1+floori(maxf(0,float(race.get("progress",0)))/length())
 return clampi(maxi(by_progress,1+race.get("lap_times",[]).size()) if float(row.get("finish",-1))<0 else laps(),1,laps())

# Interval timing like a real timing loop: remember when the leader passed each
# few metres of the race; a rider's gap is how long ago the leader was here.
func begin_frame():
 var round_id:=int(party.state.get("round",-1))
 if round_id!=_round:
  _round=round_id;_lead_filled=0
  _lead_times.resize(clampi(ceili(length()*laps()/GAP_BIN)+2,8,MAX_GAP_BINS));_lead_times.fill(-1.0)
 var lead:=0.0
 for row: Dictionary in party.state.roster.values():lead=maxf(lead,float(row.get("race",{}).get("progress",0)))
 var target:=mini(_lead_times.size(),floori(lead/GAP_BIN)+1)
 var now:=float(party.state.get("elapsed",0))
 if _lead_filled==0 and target>1:
  # Joined (or reconnected) mid-race: the leader's earlier passing times were
  # never observed here, so assume an even pace from the start instead of
  # stamping them all "now" (which would understate every gap).
  for bin in target:_lead_times[bin]=now*float(bin)/float(target)
  _lead_filled=target;return
 while _lead_filled<target:_lead_times[_lead_filled]=now;_lead_filled+=1

func gap(id: String) -> float:
 var row: Dictionary=party.state.roster.get(id,{})
 var finish:=float(row.get("finish",-1))
 if finish>=0:
  var best:=INF
  for other: Dictionary in party.state.roster.values():
   if float(other.get("finish",-1))>=0:best=minf(best,float(other.finish))
  return finish-best
 if _lead_times.is_empty():return 0.0
 var bin:=clampi(floori(float(row.get("race",{}).get("progress",0))/GAP_BIN),0,_lead_times.size()-1)
 var passed:=_lead_times[bin] if bin<_lead_filled else -1.0
 return maxf(0,float(party.state.get("elapsed",0))-passed) if passed>=0 else 0.0

func ranked() -> Array:
 _order.clear();_order.append_array(party.state.roster.keys())
 _order.sort_custom(func(a,b):
  var pa:=place(a);var pb:=place(b)
  return pa<pb if pa!=pb else str(a).naturalnocasecmp_to(str(b))<0)
 return _order

# Top three plus every local rider outside it; the reused rows hold ids only.
func standings(local_ids: Array,limit:=3) -> Array:
 _standings.clear()
 for id: String in ranked():
  if _standings.size()<limit or id in local_ids:_standings.append(id)
 return _standings

func warning(id: String,row: Dictionary,elapsed: float) -> String:
 var race: Dictionary=row.get("race",{})
 if float(row.get("finish",-1))>=0:return ""
 var module: RefCounted=party._game_module() if party.has_method("_game_module") else null
 # Popper lookups walk the rider table; skip them entirely with no shots live.
 if not party.state.get("racing",{}).get("shots",[]).is_empty() and module and module.has_method("incoming") and not module.incoming(id).is_empty():return "incoming_guarded" if float(row.get("shield",0))>0 else "incoming"
 if float(race.get("wrongway",0))>.7:return "wrongway"
 if float(race.get("offtrack",0))>1:return "offtrack"
 if module and module.has_method("driving_notice"):
  var notice: Dictionary=module.driving_notice(id)
  if str(notice.get("kind","")) in DRIVING_KINDS:return str(notice.kind)
 if float(race.get("feedback",{}).get("until",-1))>elapsed:
  var kind:=str(race.feedback.get("kind",""))
  if kind in FEEDBACK_KINDS:return kind
 if float(race.get("recovery_until",0))>elapsed:return "recovery"
 return ""

func power_max(_kind: String) -> int:return POWER.MAX_TIER

# On a rooftop run: height above the road centreline at the rider's station.
func elevated(rider: Node3D,row: Dictionary) -> bool:
 var module: RefCounted=party._game_module() if party.has_method("_game_module") else null
 if module==null or not is_instance_valid(rider) or not module.has_method("at_distance"):return false
 var road: Vector3=module.at_distance(float(row.get("race",{}).get("cursor",0)))
 return rider.global_position.y-road.y>ELEVATED_M

func view(id: String,rider: Node) -> Dictionary:
 var row: Dictionary=party.state.roster.get(id,{});var race: Dictionary=row.get("race",{})
 var elapsed:=float(party.state.get("elapsed",0))
 var model: Dictionary=_models.get(id,{})
 _models[id]=model
 var times: Array=race.get("lap_times",[])
 model.id=id;model.place=place(id);model.field=party.state.roster.size()
 model.lap=lap_of(row);model.laps=laps();model.final=model.lap==model.laps and model.laps>1
 model.finish=float(row.get("finish",-1));model.finished=model.finish>=0
 model.item=str(row.get("item",""));model.boost=float(row.get("boost",0));model.shield=float(row.get("shield",0))
 model.guided=ITEMS.active(row,elapsed)
 model.guided_left=maxf(0,float(race.get("jetpack_until",0))-elapsed) if model.guided else 0.0
 model.speed=roundi(absf(float(rider.get("speed"))) *MPH) if is_instance_valid(rider) and rider.get("speed")!=null else 0
 var valid:=is_instance_valid(rider)
 var sprint: Variant=rider.get(SPRINT_FIELD) if valid else null
 model.sprint=clampf(float(sprint),0,1) if sprint!=null else -1.0
 # Sprinting/turbo state is replicated in motion_hint.y (any rider).
 var hint: Variant=rider.get("motion_hint") if valid else null
 model.motion=KART.code_of(float(hint.y)) if hint is Vector2 else 0
 # The owner's property, else the host roster copy (for every rider).
 var power: Variant=rider.get(POWER_FIELD) if valid else null
 if not power is Dictionary or power.is_empty():power=race.get("power",null)
 model.power=power if power is Dictionary else {}
 model.last_lap=float(times.back()) if not times.is_empty() else -1.0
 model.lap_delta=NAN
 if times.size()>=2:model.lap_delta=float(times.back())-float(times[times.size()-2])
 model.warning=warning(id,row,elapsed)
 return model
