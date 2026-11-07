extends RefCounted
const MAX_STAGES:=3
const CORE:=["trail_sprint","soccer","baseball","platform_climb"]
const KINDS:=["trail_sprint","soccer","baseball","platform_climb","manhunt","greenville_race"]
const COURSES:=["falls","downtown","unity"]
static func sanitize(value: Variant) -> Array:
 if not value is Array or value.size()!=3: return []
 var stages: Array=[];var used: Dictionary={}
 for entry in value:
  if not entry is Dictionary: return []
  var kind:=str(entry.get("kind",""));var course:=str(entry.get("course","unity"))
  if kind not in CORE or used.has(kind) or course not in COURSES: return []
  used[kind]=true;stages.append({"kind":kind,"course":course})
 return stages
static func park_mix() -> Array:
 return [{"kind":"trail_sprint","course":"unity"},{"kind":"soccer","course":"unity"},{"kind":"baseball","course":"unity"}]
static func party_games(series: int=0) -> Array:
 # Every three-event series retains a ride and a physical sports finale;
 # alternate the middle event to give bouncing a regular place in the night.
 var stages:=park_mix()
 if posmod(series,2)==0: stages[1]={"kind":"platform_climb","course":"downtown" if posmod(series,4)==2 else "unity"}
 return stages
static func quick_mix() -> Array: return park_mix()
static func team_picnic() -> Array: return park_mix()
static func winner(_ballots: Dictionary,_roster: Dictionary,fallback: String) -> String: return fallback if fallback in COURSES else "unity"
