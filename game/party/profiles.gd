extends RefCounted
# Party identities and outfits are separate from Story saves and network peer IDs.
const PATH:="user://party_profiles.json"
const PLAYER=preload("res://player/player.gd")
static func clean(value: Variant,fallback:="") -> String:
 if not value is String: return fallback
 var out:=""
 for character in value:
  var code: int=str(character).unicode_at(0)
  if code<32 or code in range(127,160) or code in [0x2028,0x2029] or code in range(0x202a,0x202f) or code in range(0x2066,0x206a): continue
  out+=character
 out=" ".join(out.strip_edges().split(" ",false)).left(18).strip_edges()
 return out if out!="" else fallback
static func read_saved() -> Dictionary:
 var file:=FileAccess.open(PATH,FileAccess.READ)
 if file==null or file.get_length()>16384: return {}
 var raw: Variant=JSON.parse_string(file.get_as_text())
 if not raw is Dictionary or raw.get("schema",0)!=1 or not raw.get("profiles",{}) is Dictionary: return {}
 var out: Dictionary={}
 for key in raw.profiles:
  if key not in ["1","local2","local3","local4","local5","local6","bot1","bot2","bot3","bot4","bot5","bot6"]: continue
  var row: Variant=raw.profiles[key]
  if row is Dictionary:
   var prefs: Array=preload("res://party/session_config.gd").clean_crew([{"type":"human","vehicle":row.get("vehicle","bike"),"build":row.get("build","balanced")}])
   out[key]={"name":clean(row.get("name","")),"appearance":PLAYER.normalize(row.get("appearance",{}) if row.get("appearance",{}) is Dictionary else {}),"vehicle":prefs[0].vehicle,"build":prefs[0].build}
 return out
static func save(key: String,display_name: String,look: Dictionary,vehicle: String="",build: String="") -> bool:
 if key not in ["1","local2","local3","local4","local5","local6","bot1","bot2","bot3","bot4","bot5","bot6"]: return false
 var data:=read_saved()
 var prior: Dictionary=data.get(key,{})
 var prefs: Array=preload("res://party/session_config.gd").clean_crew([{"type":"human","vehicle":vehicle if vehicle!="" else prior.get("vehicle","bike"),"build":build if build!="" else prior.get("build","balanced")}])
 data[key]={"name":clean(display_name),"appearance":PLAYER.normalize(look),"vehicle":prefs[0].vehicle,"build":prefs[0].build}
 var file:=FileAccess.open(PATH+".tmp",FileAccess.WRITE)
 if file==null: return false
 file.store_string(JSON.stringify({"schema":1,"profiles":data}));file.flush();var error:=file.get_error();file.close()
 return error==OK and DirAccess.rename_absolute(ProjectSettings.globalize_path(PATH+".tmp"),ProjectSettings.globalize_path(PATH))==OK
