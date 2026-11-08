extends RefCounted
# Remember only successfully started settings, never scores, ballots or rider data.
const PATH := "user://party_config.json"
const MAX_BYTES := 8192

static func read_saved() -> Dictionary:
 var file := FileAccess.open(PATH,FileAccess.READ)
 if file==null or file.get_length()>MAX_BYTES: return {}
 var value: Variant=JSON.parse_string(file.get_as_text())
 if not value is Dictionary: return {}
 var schema: Variant=value.get("schema",0)
 if typeof(schema) not in [TYPE_INT,TYPE_FLOAT] or float(schema) not in [3.0,4.0,5.0]: return {}
 if value.get("kind","") in ["market_relay","trail_sprint"]: value.kind="greenville_race";value.config={"format":"racing"}
 if not value.get("kind",null) is String or value.kind not in ["soccer","shootout","baseball","platform_climb","manhunt","greenville_race"]: return {}
 if not value.get("course",null) is String or value.course not in ["falls","downtown","unity"]: return {}
 if not value.get("config",null) is Dictionary: return {}
 var config: Dictionary={}
 var types := {"format":[TYPE_STRING],"practice":[TYPE_BOOL],"build":[TYPE_STRING],"vehicle":[TYPE_STRING],"twist":[TYPE_STRING],"arena_camera":[TYPE_STRING],"duration":[TYPE_INT,TYPE_FLOAT],"score_target":[TYPE_INT,TYPE_FLOAT],"circuit_rounds":[TYPE_INT,TYPE_FLOAT],"gentle":[TYPE_BOOL],"course_vote":[TYPE_BOOL],"playlist":[TYPE_ARRAY],"items":[TYPE_BOOL],"crew_team":[TYPE_BOOL]}
 for key in types:
  if value.config.has(key) and typeof(value.config[key]) in types[key]: config[key]=value.config[key]
 return {"kind":value.kind,"course":value.course,"config":config}

static func write_saved(kind: String, course: String, config: Dictionary) -> bool:
 var saved := config.duplicate(true)
 # Participant identities and appearances belong to the current session only.
 saved.erase("participants")
 saved.erase("season")
 saved.erase("warmup")
 var content := JSON.stringify({"schema":5,"kind":kind,"course":course,"config":saved})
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
