extends RefCounted
# b93 results-card MVP callouts. Pure: reads the roster counters each Party
# module already records and returns up to MAX_AWARDS distinct riders, e.g.
# [{"id":"bot2","title":"Brick Wall","value":3,"stat":"saves"}]. The host
# stores the list as state.fun_awards in _finish; every peer shows the same.
const MAX_AWARDS:=3
const KINDS:=preload("res://party/game_kinds.gd")
# Each kind's descriptor owns its ordered [roster key, title, unit] rows (party/kinds/<kind>.gd "awards").
# The first qualifying rider wins each callout; a rider is named at most once per results card.

static func compute(kind: String,roster: Dictionary) -> Array:
 var out: Array=[];var used: Dictionary={}
 for entry: Array in KINDS.of(kind).awards:
  if out.size()>=MAX_AWARDS:break
  var key: String=entry[0];var winner:="";var best:=0.0
  for id in roster:
   var row: Variant=roster[id]
   if not row is Dictionary or used.has(str(id)):continue
   var value: Variant=row.get(key,0)
   if typeof(value) not in [TYPE_INT,TYPE_FLOAT] or not is_finite(float(value)):continue
   if float(value)>best or float(value)==best and winner!="" and str(id)<winner:best=float(value);winner=str(id)
  if winner=="" or best<=0:continue
  used[winner]=true
  out.append({"id":winner,"title":str(entry[1]),"value":int(best),"stat":str(entry[2])})
 return out

static func lines(awards: Variant,name_of: Callable) -> Array:
 var out: Array=[]
 if not awards is Array:return out
 for award in awards.slice(0,MAX_AWARDS):
  if not award is Dictionary:continue
  out.append("★ %s · %s · %d %s" % [str(award.get("title","")),str(name_of.call(str(award.get("id","")))),int(award.get("value",0)),str(award.get("stat",""))])
 return out
