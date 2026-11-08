extends Node
# Presentation only: every peer observes authoritative Party snapshots. No extra RPCs,
# audio players or buses; cues use Audio's bounded pool and music's existing arbiter.
const PARTY_TRACK := "res://assets/v3/audio/missions/gymnopedie.ogg"
# Both supplied Ben Lord recordings and new original loops measure -18 LUFS.
const PARTY_TRACK_DB := 0.0
const BEN_TRACK := "res://assets/v3/audio/missions/liebestraume.ogg"
const BEN_STAGES := ["ctf", "soccer", "crown_chase"]
const PLAYGROUND_TRACKS := {"manhunt":"res://assets/v2/audio/party/manhunt.ogg", "crown_chase":"res://assets/v2/audio/party/crown_chase.ogg", "bulldog":"res://assets/v2/audio/party/bulldog.ogg"}
# Legacy constant name retained for integration checks; these are entirely new original songs.
const CHIP_TRACKS := ["res://assets/v2/audio/party/boardwalk_bounce.ogg", "res://assets/v2/audio/party/alleycat_shuffle.ogg", "res://assets/v2/audio/party/cloud_candy.ogg", "res://assets/v2/audio/party/ballpark_soda.ogg"]
const STAGE_TRACKS := {"trail_sprint":0,"market_relay":1,"manhunt":1,"jetpack_race":2,"jetpack_battle":2,"baseball":3,"rabbit_rally":0,"platform_climb":0,"shootout":1}
const RACING_TRACKS:={"unity":0,"downtown":1,"falls":3}
const CUE_CLOCK := {"round":-1,"phase":"","countdown":0.0,"remaining":999.0}
const CUE_RIDER := {"searcher":false,"ring":0,"item":"","weapon":"","pickup":0.0,"points":0,"kick_seq":0,"swing_seq":0,"trail_off_returns":0,"trail_off_time":0.0,"bounce_seq":0}
const CUE_GAMES := {"playground":{"headstart":0.0,"holder":"","wave":1},"team_game":{"goal_seq":0,"kick_seq":0,"bounce_seq":0},"longball":{"launch_seq":0,"land_seq":0,"hit_seq":0},"racing":{"event_seq":0},"arcade":{"bump_seq":0,"ringout_seq":0,"landing_seq":0}}
var _music_round := -1
var _music_kind := ""
var party: Node
var previous := {}
var track := ""
var _shot_at := -1000.0
var _shot_pending: Dictionary={}
var _shot_scheduled:=false
var _shot_sequence:=0
var _pump_at:=-1000.0
var _impact_at := -1000.0
var _race_at: Dictionary={}
var _bounce_connections: Dictionary={}

func _ready():
 process_mode=Node.PROCESS_MODE_ALWAYS
 if is_instance_valid(party):
  for script in [preload("res://party/participant_labels.gd"),preload("res://party/victory_feedback.gd")]:
   var feedback: Node=script.new()
   feedback.party=party
   feedback.process_mode=Node.PROCESS_MODE_PAUSABLE
   party.add_child.call_deferred(feedback)

static func _cue_fields(source: Dictionary, fields: Dictionary) -> Dictionary:
 if source.is_empty(): return {}
 var out: Dictionary={}
 for key in fields:
  var value: Variant=source.get(key,fields[key])
  out[key]=value.duplicate(true) if value is Array or value is Dictionary else value
 return out

static func _cue_snapshot(s: Dictionary) -> Dictionary:
 if s.is_empty(): return {}
 # Only previous-frame cue inputs belong here. Routes, outfits, props and Cup
 # ledgers can be large and are never compared by the observer. Keep every
 # rider's counters so a newly local seat has the same history as before.
 var out:=_cue_fields(s,CUE_CLOCK)
 var riders: Dictionary={}
 for id in s.get("roster",{}): riders[id]=_cue_fields(s.roster[id],CUE_RIDER)
 out.roster=riders
 for key in CUE_GAMES: out[key]=_cue_fields(s.get(key,{}),CUE_GAMES[key])
 return out

func observe(s: Dictionary, local_ids: Array) -> Array:
 var cues: Array=[]
 _race_at.clear()
 if s.is_empty():
  previous={}
  return cues
 if s.get("circuit_paused",false): previous=_cue_snapshot(s);return cues
 var fresh: bool=previous.is_empty() or previous.get("round",-1)!=s.round
 var before_phase: String=str(previous.get("phase",""))
 if s.phase=="countdown":
  var tick:=ceili(float(s.countdown))
  if tick>0 and (fresh or ceili(float(previous.get("countdown",0)))!=tick): cues.append("party_tick")
 elif s.phase=="playing" and not fresh and before_phase=="countdown": cues.append("party_go")
 elif s.phase=="results" and (fresh or before_phase!="results"):
  cues.append("party_finish")
  if s.get("cup_complete",false): cues.append("party_cup")
 if not fresh and s.phase=="playing" and before_phase=="playing":
  var seconds:=ceili(float(s.get("remaining",999)))
  var old_seconds:=ceili(float(previous.get("remaining",999)))
  if seconds>0 and seconds<=10 and seconds<old_seconds:
   cues.append("party_countdown_urgent" if seconds<=3 else "party_countdown")
 if not fresh and s.phase=="playing" and before_phase=="playing":
  var game: Dictionary=s.get("playground",{})
  var old_game: Dictionary=previous.get("playground",{})
  if not game.is_empty() and not old_game.is_empty():
   if s.kind=="manhunt" and float(old_game.get("headstart",0))>0 and float(game.get("headstart",0))<=0: cues.append("party_seek")
   if s.kind=="crown_chase" and str(game.get("holder",""))!="" and game.get("holder","")!=old_game.get("holder",""): cues.append("party_crown")
   if s.kind=="bulldog" and int(game.get("wave",1))>int(old_game.get("wave",1)): cues.append("party_wave")
  for id in local_ids:
   var now: Dictionary=s.roster.get(id,{})
   var old: Dictionary=previous.get("roster",{}).get(id,{})
   if now.is_empty() or old.is_empty(): continue
   if s.kind=="manhunt" and bool(now.get("searcher",false)) and not bool(old.get("searcher",false)): cues.append("party_seek")
   if s.kind!="greenville_race" and int(now.get("ring",0))>int(old.get("ring",0)): cues.append("party_ring")
   elif s.kind!="greenville_race" and now.get("item","")!="" and old.get("item","")=="": cues.append("party_pickup")
   if now.get("weapon","")!=old.get("weapon","") or float(now.get("pickup",0))>float(old.get("pickup",0)): cues.append("party_pickup")
   if int(now.get("points",0))>int(old.get("points",0)) and s.kind=="shootout": cues.append("party_tag")
   if s.kind=="platform_climb" and int(now.get("bounce_seq",0))>int(old.get("bounce_seq",0)): cues.append("party_spring")
  if s.kind=="platform_climb":
   var arcade: Dictionary=s.get("arcade",{})
   var old_arcade: Dictionary=previous.get("arcade",{})
   for pair in [["bump_seq","party_bump"],["ringout_seq","party_fall"],["landing_seq","party_race_landing"]]:
    if int(arcade.get(pair[0],0))>int(old_arcade.get(pair[0],0)):cues.append(pair[1])
  if s.kind=="greenville_race":
   var old_seq:=int(previous.get("racing",{}).get("event_seq",0))
   for event in s.get("racing",{}).get("events",[]):
    var advance:=posmod(int(event.get("seq",0))-old_seq,1000000)
    if advance==0 or advance>=500000: continue
    var kind: String=str(event.get("kind",""))
    var own: bool=str(event.get("rider","")) in local_ids or str(event.get("attacker","")) in local_ids
    var nearby:=own
    if not own and is_instance_valid(party) and party.main and event.get("at") is Vector3:
     for rider in party.main.local_riders():
      if rider.global_position.distance_squared_to(event.at)<48*48: nearby=true;break
    if not own and (kind in ["lap","finish","recover"] or not nearby):continue
    # Rail/edge misses use projectile visuals; hit and guard sounds follow rider contact.
    var cue: String={"pickup":"party_race_pickup","boost":"party_race_boost","draft":"party_race_draft","carve":"party_race_carve","landing":"party_race_landing","recovery":"party_race_guard","hit":"party_race_hit","tag":"party_race_hit","confetti":"party_race_launch","guard":"party_race_guard","bounce":"party_pop","recover":"party_trail_penalty","lap":"party_race_lap","finish":"party_finish"}.get(kind,"")
    if cue!="":
     cues.append(cue)
     if not own and event.get("at") is Vector3:_race_at[cue]=event.at
 # Authoritative semantic counters keep physical feedback owner-safe and idempotent.
 var sports: Array=[]
 if not fresh and s.get("phase","") in ["playing","results"] and before_phase=="playing":
  if s.kind=="soccer":
   var game: Dictionary=s.get("team_game",{});var old: Dictionary=previous.get("team_game",{})
   if int(game.get("goal_seq",0))>int(old.get("goal_seq",0)): sports.append("party_soccer_goal")
   if int(game.get("kick_seq",0))>int(old.get("kick_seq",0)): sports.append("party_soccer_kick")
   if sports.is_empty() and int(game.get("bounce_seq",0))>int(old.get("bounce_seq",0)): sports.append("party_soccer_bounce_hard" if float(game.get("bounce_strength",0))>.5 else "party_soccer_bounce_soft")
  elif s.kind=="baseball":
   var game: Dictionary=s.get("longball",{});var old: Dictionary=previous.get("longball",{})
   for entry in [["launch_seq","party_bag_launch"],["land_seq","party_bag_land"],["hit_seq","party_bat_hit"]]:
    if int(game.get(entry[0],0))>int(old.get(entry[0],0)): sports.append(entry[1])
  for id in local_ids:
   var row: Dictionary=s.get("roster",{}).get(id,{});var old: Dictionary=previous.get("roster",{}).get(id,{})
   if row.is_empty() or old.is_empty(): continue
   if s.kind in ["soccer","baseball"] and int(row.get("kick_seq" if s.kind=="soccer" else "swing_seq",0))>int(old.get("kick_seq" if s.kind=="soccer" else "swing_seq",0)) and sports.is_empty(): sports.append("party_swing")
   if s.kind=="trail_sprint":
    if int(row.get("trail_off_returns",0))>int(old.get("trail_off_returns",0)): sports.append("party_trail_penalty")
    elif float(row.get("trail_off_time",0))>=2 and float(old.get("trail_off_time",0))<2: sports.append("party_trail_warning")
 cues=sports+cues
 if "party_cup" in cues: cues.erase("party_cup");cues.erase("party_finish");cues.push_front("party_cup")
 elif "party_finish" in cues: cues.erase("party_finish");cues.push_front("party_finish")
 previous=_cue_snapshot(s)
 # Six local riders collecting together should not multiply perceived loudness.
 var unique: Array=[]
 for cue in cues:
  if cue in unique:continue
  # Keep the two most informative simultaneous sounds. Equal priorities retain
  # event order; a clean landing must not mask an approaching hit or a block.
  var index:=unique.size()
  for i in unique.size():
   if Audio.event_priority(cue)>Audio.event_priority(unique[i]):index=i;break
  unique.insert(index,cue)
 return unique.slice(0,2)

func _process(_dt: float):
 if not is_instance_valid(party): return
 var audio:=get_node_or_null("/root/Audio")
 if audio==null: return
 var s: Dictionary=party.state
 var wanted := ""
 var round_number:=int(s.get("round",-1))
 var kind:=str(s.get("kind",""))
 if not s.is_empty():
  # One loop per authoritative round; ending a song never selects another song.
  # Hold the same request through countdown, play and results, even under overlays.
  if round_number!=_music_round or kind!=_music_kind:
   _music_round=round_number
   _music_kind=kind
   wanted=CHIP_TRACKS[int(RACING_TRACKS.get(s.get("course","unity"),0))] if kind=="greenville_race" else BEN_TRACK if kind in BEN_STAGES else CHIP_TRACKS[int(STAGE_TRACKS.get(kind,posmod(round_number-1,CHIP_TRACKS.size())))]
  else: wanted=track
 elif is_instance_valid(party.panel):
  wanted=PARTY_TRACK
  _music_round=-1
  _music_kind=""
 else:
  _music_round=-1
  _music_kind=""
 if wanted!=track:
  if track!="": audio.music.stop(track,0.45)
  track=wanted
  if track!="": audio.music.play(track,{"priority":45,"fade":0.45,"loop":true,"db":PARTY_TRACK_DB if track==PARTY_TRACK else 0.0,"event_duck":true})
 if get_tree().paused: previous=_cue_snapshot(s);return
 var ids: Array=[]
 if party.main:
  for rider in party.main.local_riders():
   ids.append(party._id(rider))
   if s.get("kind","")=="platform_climb" and rider.has_signal("trampoline_launched") and not _bounce_connections.has(rider.get_instance_id()):
    rider.trampoline_launched.connect(_timed_bounce)
    _bounce_connections[rider.get_instance_id()]=weakref(rider)
  for id in _bounce_connections.keys():
   if not is_instance_valid(_bounce_connections[id].get_ref()):_bounce_connections.erase(id)
 for cue in observe(s,ids):
  var at: Variant=_race_at.get(cue);var volume:=0.0
  if cue=="party_soccer_kick": at=_position(s.get("team_game",{}).get("kick_at_world",[]))
  elif cue.begins_with("party_soccer_bounce"):
   var game: Dictionary=s.get("team_game",{});at=_position(game.get("bounce_at",[]));volume=lerpf(-3,0,clampf(float(game.get("bounce_strength",0)),0,1))
  elif cue in ["party_bat_hit","party_bag_launch","party_bag_land"]:
   var game: Dictionary=s.get("longball",{});at=_position(game.get("event_at",[]));volume=lerpf(-4,0,clampf(float(game.get("event_strength",1)),0,1))
  elif cue=="party_swing": volume=-4 if s.kind=="soccer" else 0
  elif s.kind=="platform_climb" and cue in ["party_bump","party_fall","party_race_landing"]:
   var field: String={"party_bump":"bump_at_world","party_fall":"ringout_at_world","party_race_landing":"landing_at_world"}[cue]
   at=_position(s.get("arcade",{}).get(field,[]));volume=-5.0 if cue=="party_bump" else -4.0
  var voice: Node=audio.play_event(cue,at,volume)
  if at is Vector3 and voice is AudioStreamPlayer3D: voice.unit_size=24.0;voice.max_distance=180.0

func _timed_bounce(pumped: bool):
 if not pumped or not is_instance_valid(party) or party.state.get("kind","")!="platform_climb" or party.state.get("phase","")!="playing" or party.state.get("circuit_paused",false) or get_tree().paused:return
 var now:=Time.get_ticks_msec()/1000.0
 if now-_pump_at<.15:return
 _pump_at=now
 var audio:=get_node_or_null("/root/Audio")
 if audio:audio.play_event("party_race_landing",null,-4.0,1.18,40)

func shot(at: Vector3, weapon: String, owned:=false):
 if not _shots_allowed() or not at.is_finite():return
 # Coalesce a frame's volley and prefer a local player's shot regardless of
 # network iteration order. Muzzle flashes/projectiles remain per player.
 if _shot_pending.is_empty() or (owned and not bool(_shot_pending.get("owned",false))):
  _shot_pending={"at":at,"owned":owned,"weapon":weapon,"round":party.state.get("round",-1),"kind":party.state.get("kind","")}
 if not _shot_scheduled:
  _shot_scheduled=true
  _flush_shot.call_deferred()

func _shots_allowed() -> bool:
 return is_instance_valid(party) and not get_tree().paused and party.state.get("phase","")=="playing" and not party.state.get("circuit_paused",false) and party.state.get("kind","") in ["shootout","jetpack_battle"]

func _flush_shot():
 var shot_data:=_shot_pending
 _shot_pending={};_shot_scheduled=false
 if shot_data.is_empty() or not _shots_allowed():return
 if shot_data.round!=party.state.get("round",-1) or shot_data.kind!=party.state.get("kind",""):return
 var owned:=bool(shot_data.owned)
 var now:=Time.get_ticks_msec()/1000.0
 if now-_shot_at<(.12 if owned else .20):return
 var audio:=get_node_or_null("/root/Audio")
 if audio:
  var voice: Node=audio.play_event("party_blaster_pew",null if owned else shot_data.at,-1.0 if owned else -7.0,1.0+float(_shot_sequence%5-2)*.012,35 if owned else 15)
  if voice:
   _shot_at=now;_shot_sequence+=1
  if voice is AudioStreamPlayer3D:voice.unit_size=12.0;voice.max_distance=72.0;voice.max_db=-7.0

func impact():
 var now:=Time.get_ticks_msec()/1000.0
 if now-_impact_at<0.12: return
 _impact_at=now
 var audio:=get_node_or_null("/root/Audio")
 if audio and not get_tree().paused: audio.play_event("party_bump",null,-2.0)

func _exit_tree():
 var audio:=get_node_or_null("/root/Audio")
 if audio and track!="": audio.music.stop(track,0.7)

func _position(raw: Variant) -> Variant:
 if not raw is Array or raw.size()!=3: return null
 for value in raw:
  if typeof(value) not in [TYPE_FLOAT,TYPE_INT] or not is_finite(float(value)): return null
 return Vector3(raw[0],raw[1],raw[2])
