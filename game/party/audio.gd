extends Node
# Presentation only: every peer observes authoritative Party snapshots. No extra RPCs,
# audio players or buses; cues use Audio's bounded pool and music's existing arbiter.
const PARTY_TRACK := "res://assets/v3/audio/missions/gymnopedie.ogg"
# Original Ben Lord recording, at its original tempo and the matched mission gain.
const PARTY_TRACK_DB := -3.0
const PLAYGROUND_TRACKS := {"manhunt":"res://assets/v2/audio/party/manhunt.ogg", "crown_chase":"res://assets/v2/audio/party/crown_chase.ogg", "bulldog":"res://assets/v2/audio/party/bulldog.ogg"}
const CHIP_TRACKS := ["res://assets/v2/audio/party/trail_dash.ogg", "res://assets/v2/audio/party/pixel_picnic.ogg", "res://assets/v2/audio/party/rabbit_rally.ogg"]
var _music_round := -1
var _music_kind := ""
var party: Node
var previous := {}
var track := ""
var _shot_at := -1000.0
var _impact_at := -1000.0

func _ready():
 process_mode=Node.PROCESS_MODE_ALWAYS
 if is_instance_valid(party):
  for script in [preload("res://party/participant_labels.gd"),preload("res://party/victory_feedback.gd")]:
   var feedback: Node=script.new()
   feedback.party=party
   feedback.process_mode=Node.PROCESS_MODE_PAUSABLE
   party.add_child.call_deferred(feedback)

func observe(s: Dictionary, local_ids: Array) -> Array:
 var cues: Array=[]
 if s.is_empty():
  previous={}
  return cues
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
   if int(now.get("ring",0))>int(old.get("ring",0)): cues.append("party_ring")
   elif now.get("item","")!="" and old.get("item","")=="": cues.append("party_pickup")
   if now.get("weapon","")!=old.get("weapon","") or float(now.get("pickup",0))>float(old.get("pickup",0)): cues.append("party_pickup")
   if int(now.get("points",0))>int(old.get("points",0)) and s.kind=="shootout": cues.append("party_tag")
 previous=s.duplicate(true)
 # Six local riders collecting together should not multiply perceived loudness.
 var unique: Array=[]
 for cue in cues:
  if cue not in unique: unique.append(cue)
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
   wanted=CHIP_TRACKS[posmod(round_number-1,CHIP_TRACKS.size())]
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
  if track!="": audio.music.play(track,{"priority":45,"fade":0.45,"loop":true,"db":PARTY_TRACK_DB if track==PARTY_TRACK else 0.0})
 if get_tree().paused: return
 var ids: Array=[]
 if party.main:
  for rider in party.main.local_riders(): ids.append(party._id(rider))
 for cue in observe(s,ids): audio.play_event(cue)

func shot(at: Vector3, weapon: String):
 var now:=Time.get_ticks_msec()/1000.0
 if now-_shot_at<0.08: return
 _shot_at=now
 var audio:=get_node_or_null("/root/Audio")
 if audio and not get_tree().paused:
  audio.play_toy_shot(weapon,at,-2.0)

func impact():
 var now:=Time.get_ticks_msec()/1000.0
 if now-_impact_at<0.12: return
 _impact_at=now
 var audio:=get_node_or_null("/root/Audio")
 if audio and not get_tree().paused: audio.play_event("party_bump",null,-2.0)

func _exit_tree():
 var audio:=get_node_or_null("/root/Audio")
 if audio and track!="": audio.music.stop(track,0.7)
