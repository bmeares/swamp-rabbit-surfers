extends RefCounted
const SEATS=preload("res://coop/seat_limits.gd")
const KINDS := preload("res://party/game_kinds.gd")
const PLAYLIST := preload("res://party/playlist.gd")
# Remember successfully started settings and local seat choices, never scores,
# ballots, controller device IDs or network identities. Looks live in profiles.
const PATH := "user://party_config.json"
const MAX_BYTES := 8192

static func read_saved() -> Dictionary:
 var file := FileAccess.open(PATH,FileAccess.READ)
 if file==null or file.get_length()>MAX_BYTES: return {}
 var value: Variant=JSON.parse_string(file.get_as_text())
 if not value is Dictionary: return {}
 var schema: Variant=value.get("schema",0)
 if typeof(schema) not in [TYPE_INT,TYPE_FLOAT] or float(schema) not in [3.0,4.0,5.0,6.0]: return {}
 if value.get("kind","") in ["market_relay","trail_sprint"]: value.kind="greenville_race";value.config={"format":"racing"}
 if not value.get("kind",null) is String or not KINDS.has(value.kind): return {}
 if not value.get("course",null) is String or value.course not in PLAYLIST.COURSES: return {}
 if not value.get("config",null) is Dictionary: return {}
 var config: Dictionary={}
 var types := {"format":[TYPE_STRING],"practice":[TYPE_BOOL],"build":[TYPE_STRING],"vehicle":[TYPE_STRING],"twist":[TYPE_STRING],"arena_camera":[TYPE_STRING],"duration":[TYPE_INT,TYPE_FLOAT],"score_target":[TYPE_INT,TYPE_FLOAT],"circuit_rounds":[TYPE_INT,TYPE_FLOAT],"gentle":[TYPE_BOOL],"course_vote":[TYPE_BOOL],"playlist":[TYPE_ARRAY],"items":[TYPE_BOOL],"crew_team":[TYPE_BOOL]}
 for key in types:
  if value.config.has(key) and typeof(value.config[key]) in types[key]: config[key]=value.config[key]
 return {"kind":value.kind,"course":value.course,"config":config,"crew":clean_crew(value.get("crew",[]))}

static func clean_crew(value: Variant) -> Array:
 var out: Array=[]
 if not value is Array:return out
 for raw in value.slice(0,SEATS.MAX_PLAYERS):
  if not raw is Dictionary or raw.get("type","") not in ["human","bot"]:continue
  var vehicle: String=str(raw.get("vehicle","bike"))
  if vehicle not in ["bike","ebike","skates","scooter","cargo_bike","trishaw","longboard","bmx","cart"]:vehicle="bike"
  var build: String=str(raw.get("build","balanced"))
  if build not in ["balanced","nimble","cruiser"]:build="balanced"
  var difficulty: String=str(raw.get("difficulty","normal"))
  if difficulty not in ["easy","normal","hard"]:difficulty="normal"
  out.append({"type":raw.type,"vehicle":vehicle,"build":build,"difficulty":difficulty})
 return out

static func write_saved(kind: String, course: String, config: Dictionary) -> bool:
 var saved := config.duplicate(true)
 # Participant identities and appearances belong to the current session only.
 saved.erase("participants")
 saved.erase("season")
 saved.erase("warmup")
 var local_cards: Array=[]
 for card in config.get("participants",[]):
  if card is Dictionary and (card.get("type","")=="bot" or SEATS.local_id(str(card.get("id","")))):local_cards.append(card)
 var content := JSON.stringify({"schema":6,"kind":kind,"course":course,"config":saved,"crew":clean_crew(local_cards)})
 if content.to_utf8_buffer().size()>MAX_BYTES: return false
 var temporary := PATH+".tmp"
 var file := FileAccess.open(temporary,FileAccess.WRITE)
 if file==null: return false
 file.store_string(content)
 file.flush()
 var error := file.get_error()
 file.close()
 if error!=OK: return false
 return DirAccess.rename_absolute(ProjectSettings.globalize_path(temporary),ProjectSettings.globalize_path(PATH))==OK
