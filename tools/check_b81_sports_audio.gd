extends SceneTree
# Real semantic snapshot observer -> existing Audio autoload and pooled voices.
var SOUND: Script
const CUES:=["party_soccer_kick","party_soccer_bounce_soft","party_soccer_bounce_hard","party_soccer_goal","party_swing","party_bat_hit","party_bag_launch","party_bag_land","party_trail_warning","party_trail_penalty"]
var checks:=0
var failures:=0
var audio: Node
var sound: Node
var session: Node
var world: Node3D
class World extends Node3D:
 func local_riders() -> Array:return get_children()
class Session extends Node:
 var state: Dictionary={}
 var main: Node
 var panel: Control
 func _id(rider: Node) -> String:return str(rider.name)
func _initialize():call_deferred("run")
func check(value: bool,label: String):
 checks+=1; print("SPORTS_AUDIO81 ","PASS " if value else "FAIL ",label)
 if not value:failures+=1
func snapshot(kind: String,round_id:=10) -> Dictionary:
 var rows: Dictionary={}
 for id in ["1","local2","local3","local4","local5","local6"]: rows[id]={"kick_seq":0,"swing_seq":0,"ring":0,"points":0,"trail_off_time":0.0,"trail_off_returns":0}
 return {"round":round_id,"kind":kind,"phase":"playing","elapsed":5.0,"remaining":90.0,"countdown":0.0,"circuit_paused":false,"roster":rows,"team_game":{"kick_seq":0,"goal_seq":0,"goal_team":-1,"bounce_seq":0,"bounce_strength":.25,"bounce_at":[0.0,1.0,0.0],"kick_at_world":[0.0,1.0,0.0]},"longball":{"hit_seq":0,"launch_seq":0,"land_seq":0,"event_at":[2.0,1.0,0.0],"event_strength":.7}}
func baseline(value: Dictionary):
 sound.previous={}; sound.observe(value,value.roster.keys())
func process(value: Dictionary) -> Array:
 session.state=value; audio.played.clear(); sound._process(0)
 return audio.played.duplicate()
func cues_case(kind: String,path: String,key: String,cue: String,round_id: int):
 var value:=snapshot(kind,round_id); baseline(value)
 value[path][key]=1
 check(sound.observe(value,value.roster.keys())==[cue],cue+" follows one authoritative semantic event")
 check(sound.observe(value,value.roster.keys()).is_empty(),cue+" duplicate snapshot cannot repeat")
 value[path][key]=40
 check(sound.observe(value,value.roster.keys())==[cue],cue+" a late snapshot plays only one current event")
 var joined: Node=SOUND.new(); check(joined.observe(value,value.roster.keys()).is_empty(),cue+" mid-round join never replays history"); joined.free()
 baseline(value); value[path][key]+=1
 var actual:=process(value)
 check(actual==[cue],cue+" reaches the real bounded Audio event pool")
 var pool: Array=audio._pool2d+audio._pool3d; var valid:=false
 for voice in pool:
  if voice.stream==audio.stream(cue):valid=voice.bus=="SFX" and is_finite(voice.volume_db) and voice.volume_db<=0
 check(valid,cue+" uses effects volume with finite nonboosted gain")
func run():
 for child in root.get_children():child.process_mode=Node.PROCESS_MODE_DISABLED
 SOUND=load("res://party/audio.gd")
 audio=root.get_node("Audio"); sound=SOUND.new();root.add_child(sound);sound.set_process(false)
 world=World.new();root.add_child(world)
 for id in ["1","local2","local3","local4","local5","local6"]:
  var rider:=Node3D.new();rider.name=id;world.add_child(rider)
 session=Session.new();session.main=world;root.add_child(session);sound.party=session
 var manifest: Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://assets/v2/audio/manifest.json"))
 for cue in CUES:
  var stream: AudioStream=audio.stream(cue)
  check(cue in audio.EVENTS and stream!=null and stream.get_length()>.04 and stream.get_length()<3.0 and not stream.loop,cue+" is a registered finite one-shot")
  check(manifest.has(cue) and is_finite(float(manifest[cue].get("tp",NAN))) and float(manifest[cue].get("gain_db",99))<=0,cue+" has measured nonboosted mix metadata")
  var output: Array=[]
  var code:=OS.execute("ffprobe",PackedStringArray(["-v","error","-show_entries","stream=codec_name,sample_rate,channels,bit_rate","-of","json",ProjectSettings.globalize_path("res://assets/v2/audio/"+cue+".ogg")]),output)
  var report: Variant=JSON.parse_string(str(output[0])) if code==0 and not output.is_empty() else null
  var spec: Dictionary=report.get("streams",[{}])[0] if report is Dictionary else {}
  check(spec.get("codec_name","")=="vorbis" and int(spec.get("sample_rate",0))==48000 and int(spec.get("channels",0)) in [1,2] and int(spec.get("bit_rate",0))==(64000 if int(spec.get("channels",0))==1 else 128000),cue+" uses the common 48 kHz channel-appropriate Vorbis profile")
 cues_case("soccer","team_game","kick_seq","party_soccer_kick",11)
 cues_case("soccer","team_game","goal_seq","party_soccer_goal",12)
 cues_case("soccer","team_game","bounce_seq","party_soccer_bounce_soft",13)
 cues_case("baseball","longball","hit_seq","party_bat_hit",14)
 cues_case("baseball","longball","launch_seq","party_bag_launch",15)
 cues_case("baseball","longball","land_seq","party_bag_land",16)
 var value:=snapshot("soccer",17);value.team_game.bounce_strength=.9;baseline(value);value.team_game.bounce_seq=1
 check(process(value)==["party_soccer_bounce_hard"],"hard real bounces select their distinct impact cue")
 value=snapshot("soccer",18);baseline(value)
 for row in value.roster.values():row.kick_seq+=1
 check(process(value)==["party_swing"],"six simultaneous kick whiffs deduplicate to one leg-swish cue")
 value=snapshot("soccer",19);baseline(value);value.team_game.kick_seq=1;value.team_game.bounce_seq=1;value.team_game.goal_seq=1
 var cues: Array=process(value)
 check(cues==["party_soccer_goal","party_soccer_kick"] and cues.size()<=2,"a goal and kick take precedence over incidental contact noise")
 value=snapshot("baseball",20);baseline(value)
 for row in value.roster.values():row.swing_seq+=1
 check(process(value)==["party_swing"],"six batters share one bounded swing cue")
 value=snapshot("trail_sprint",21);baseline(value)
 for row in value.roster.values():row.trail_off_time=1.99
 check(process(value).is_empty(),"brief trail excursions do not nag with warning sounds")
 for row in value.roster.values():row.trail_off_time=2.01
 check(process(value)==["party_trail_warning"],"grace expiry produces one warning across six local riders")
 check(process(value).is_empty(),"held off-trail warning never repeats each frame")
 for row in value.roster.values():row.trail_off_returns+=1;row.trail_off_time=0
 check(process(value)==["party_trail_penalty"],"an actual return penalty has distinct shared feedback")
 check(process(value).is_empty(),"a held penalty snapshot stays silent")
 value=snapshot("baseball",22);baseline(value);value.phase="results";value.longball.land_seq=1
 cues=process(value)
 check("party_bag_land" in cues and "party_finish" in cues and cues.size()==2,"a final landing and whistle both retain their feedback")
 value.longball.land_seq=2
 check(process(value).is_empty(),"results cannot generate new physical action sounds")
 value=snapshot("baseball",23);baseline(value);value.phase="results";value.longball.land_seq=1;value.cup_complete=true
 cues=process(value)
 check("party_bag_land" in cues and cues.any(func(cue):return str(cue).begins_with("party_cup_")) and cues.size()<=2,"Cup finale preserves climactic landing and Cup fanfare within the two-cue cap")
 value=snapshot("soccer",24);baseline(value);value.circuit_paused=true;value.team_game.kick_seq=1
 check(process(value).is_empty(),"host-paused snapshots stay silent")
 value.circuit_paused=false
 check(process(value).is_empty(),"resuming a host pause does not replay an old kick")
 value=snapshot("soccer",25);baseline(value);session.state=value;audio.played.clear();paused=true;value.team_game.goal_seq=1;sound._process(0)
 check(audio.played.is_empty(),"local menu pause cannot play a goal cue")
 paused=false
 check(process(value).is_empty(),"resuming local pause consumes history without replaying stale goals")
 for strength in [NAN,INF,-INF,-20.0,20.0]:
  value=snapshot("soccer",26);baseline(value);value.team_game.bounce_seq=1;value.team_game.bounce_strength=strength;value.team_game.bounce_at=[NAN,0,0]
  process(value)
  var finite:=true
  for voice in audio._pool2d+audio._pool3d:finite=finite and is_finite(voice.volume_db) and (not voice is AudioStreamPlayer3D or voice.global_position.is_finite())
  check(finite,"malformed bounce strength/position never enters Audio with nonfinite values: "+str(strength))
 value=snapshot("soccer",27);baseline(value)
 for index in 80:value.team_game.kick_seq+=1;process(value)
 check(audio.voices().total<=audio.MAX_VOICES and audio._pool2d.size()==audio.POOL_2D and audio._pool3d.size()==audio.POOL_3D,"sustained action never creates per-event audio players")
 sound.party=null;sound.track="";sound.free();session.free();world.free()
 for voice in audio._pool2d+audio._pool3d:voice.stop();voice.stream=null
 for voice in audio.music.sp:voice.stop();voice.stream=null
 await process_frame
 print("SPORTS_AUDIO81_RESULT checks=",checks," failures=",failures);quit(failures)
