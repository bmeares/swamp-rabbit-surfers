extends RefCounted
const MAX_STAGES:=5
const CORE:=["soccer","shootout","platform_climb","baseball","duck_derby"]
const KINDS:=["soccer","shootout","platform_climb","baseball","duck_derby","manhunt","greenville_race"]
const COURSES:=["falls","downtown","unity"]
static func sanitize(value: Variant) -> Array:
 if not value is Array or value.size()!=MAX_STAGES: return []
 var stages: Array=[];var used: Dictionary={}
 for entry in value:
  if not entry is Dictionary: return []
  var kind:=str(entry.get("kind",""));var course:=str(entry.get("course","unity"))
  if kind not in CORE or used.has(kind) or course not in COURSES: return []
  used[kind]=true;stages.append({"kind":kind,"course":course})
 return stages
static func park_mix() -> Array:
 return [{"kind":"soccer","course":"unity"},{"kind":"shootout","course":"unity"},{"kind":"platform_climb","course":"unity"},{"kind":"baseball","course":"unity"},{"kind":"duck_derby","course":"falls"}]
static func party_games(series: int=0) -> Array:
 var stages:=park_mix()
 stages[2].course="downtown" if posmod(series,2)==1 else "unity"
 return stages
static func quick_mix() -> Array: return park_mix()
static func team_picnic() -> Array: return park_mix()
static func winner(_ballots: Dictionary,_roster: Dictionary,fallback: String) -> String: return fallback if fallback in COURSES else "unity"
