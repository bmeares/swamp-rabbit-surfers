extends RefCounted
# Pure session rules: callers retain movement/network authority; no saves or scene state.
const EVENTS:=["soccer","shootout","platform_climb","baseball","duck_derby"]
const MAX_EVENTS:=5 # the finale (FINALE_WEIGHT) is always the last event: index MAX_EVENTS-1
const MAX_ASSIGNMENTS:=32 # Twelve active seats; retained identities survive reconnects during a Cup.
const TEAM_NAMES:=["Blue","Gold"]
# b93: the last event of a Party Games series is the finale and counts double
# (win 6, tie 2 each), so a two-event lead is never safe going into it.
const FINALE_WEIGHT:=2
static func _team(value: Variant) -> int:
 return value if typeof(value)==TYPE_INT and value in [0,1] else -1
static func _id(value: Variant) -> String:
 if not (value is String or value is StringName or value is int): return ""
 var id:=str(value)
 return id if id!="" and id.length()<=80 else ""
static func _assignments(existing: Dictionary) -> Dictionary:
 var out: Dictionary={}
 for key in existing:
  var id:=_id(key); var team:=_team(existing[key])
  if id!="" and team>=0: out[id]=team
  if out.size()>=MAX_ASSIGNMENTS: break
 return out
static func assign(roster: Dictionary,existing: Dictionary={}) -> Dictionary:
 var out:=_assignments(existing)
 var rows: Dictionary={}
 for key in roster:
  var id:=_id(key)
  if id!="" and roster[key] is Dictionary: rows[id]=roster[key]
  if rows.size()>=preload("res://coop/seat_limits.gd").MAX_PLAYERS: break
 var members: Array[int]=[0,0]
 for id in rows:
  if out.has(id): members[out[id]]+=1
 var pending: Array=[]
 for id in rows:
  if not out.has(id): pending.append(id)
 pending.sort_custom(func(a,b):
  var left: bool=bool(rows[a].get("bot",str(a).begins_with("bot")))
  var right: bool=bool(rows[b].get("bot",str(b).begins_with("bot")))
  return not left if left!=right else str(a).naturalnocasecmp_to(str(b))<0)
 for id in pending:
  if out.size()>=MAX_ASSIGNMENTS:
   # Active seats take precedence over the oldest disconnected identity at the cap.
   for old in out.keys():
    if not rows.has(old): out.erase(old); break
  var team:=0 if members[0]<=members[1] else 1
  out[id]=team; members[team]+=1
 return out
static func result(eventmetrics: Variant) -> Dictionary:
 var invalid: Dictionary={"valid":false,"metrics":[0.0,0.0],"winner":-1,"points":[0,0],"tie":false}
 if not eventmetrics is Array or eventmetrics.size()!=2: return invalid
 var values: Array=[]
 for metric in eventmetrics:
  if not (typeof(metric) in [TYPE_INT,TYPE_FLOAT]) or not is_finite(float(metric)): return invalid
  values.append(clampf(float(metric),-1000000,1000000))
 var tie: bool=absf(values[0]-values[1])<=.000001
 var winner: int=-1 if tie else 0 if values[0]>values[1] else 1
 return {"valid":true,"metrics":values,"winner":winner,"points":[1,1] if tie else [3,0] if winner==0 else [0,3],"tie":tie}
static func fresh(assignments: Dictionary={}) -> Dictionary:
 return {"assignments":_assignments(assignments),"events":[],"totals":[0,0],"complete":false}
static func normalized(cup: Dictionary) -> Dictionary:
 var state:=fresh(cup.get("assignments",{}) if cup.get("assignments",{}) is Dictionary else {})
 var seen: Dictionary={}
 var incoming: Variant=cup.get("events",[])
 if not incoming is Array: return state
 for event in incoming.slice(0,MAX_EVENTS):
  if not event is Dictionary: continue
  var id:=_id(event.get("id",""))
  if id=="" or seen.has(id): continue
  var row:=_weighted(result(event.get("metrics",[])),state.events.size())
  if not row.valid: continue
  row.id=id; state.events.append(row); seen[id]=true
  for team in 2: state.totals[team]+=int(row.points[team])
 state.complete=state.events.size()==MAX_EVENTS
 return state
static func award(cup: Dictionary,event_id: Variant,eventmetrics: Variant) -> Dictionary:
 var state:=normalized(cup); var id:=_id(event_id)
 if id=="" or state.complete: return state
 for event in state.events:
  if event.id==id: return state
 var row:=_weighted(result(eventmetrics),state.events.size())
 if not row.valid: return state
 row.id=id; state.events.append(row)
 for team in 2: state.totals[team]+=int(row.points[team])
 state.complete=state.events.size()==MAX_EVENTS
 return state
static func weight(index: int) -> int: return FINALE_WEIGHT if index==MAX_EVENTS-1 else 1
static func finale_next(cup: Dictionary) -> bool: return normalized(cup).events.size()==MAX_EVENTS-1
static func _weighted(row: Dictionary,index: int) -> Dictionary:
 if row.valid and weight(index)!=1: row.points=[int(row.points[0])*weight(index),int(row.points[1])*weight(index)];row.finale=true
 return row
static func totals(cup: Dictionary) -> Array: return normalized(cup).totals
static func standings(cup: Dictionary) -> Array:
 var state:=normalized(cup)
 var rows: Array=[]
 for team in 2:
  var row: Dictionary={"team":team,"name":TEAM_NAMES[team],"points":state.totals[team],"played":state.events.size(),"wins":0,"ties":0,"losses":0,"place":1}
  for event in state.events:
   if event.tie: row.ties+=1
   elif int(event.winner)==team: row.wins+=1
   else: row.losses+=1
  if int(state.totals[team])<int(state.totals[1-team]): row.place=2
  rows.append(row)
 rows.sort_custom(func(a,b): return a.points>b.points if a.points!=b.points else a.team<b.team)
 return rows
static func scoreboard(cup: Dictionary) -> Array: return standings(cup)
static func champions(cup: Dictionary) -> Array:
 var state:=normalized(cup)
 if not state.complete: return []
 return [0,1] if state.totals[0]==state.totals[1] else [0] if state.totals[0]>state.totals[1] else [1]
static func aggregate(roster: Dictionary,key:="points") -> Array:
 var values: Array=[0.0,0.0]
 for row in roster.values():
  if not row is Dictionary: continue
  var team:=_team(row.get("team")); var metric: Variant=row.get(key,0)
  if team>=0 and typeof(metric) in [TYPE_INT,TYPE_FLOAT] and is_finite(float(metric)): values[team]=clampf(values[team]+float(metric),-1000000,1000000)
 return values
