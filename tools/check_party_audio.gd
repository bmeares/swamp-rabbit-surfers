extends SceneTree
const SOUND=preload("res://party/audio.gd")
var checks:=0
var failures:=0
class PartyStub extends Node:
 var state: Dictionary={}
 var main: Node
 var panel: Control
func ok(on: bool, detail: String):
 checks+=1
 if not on: failures+=1
 print("PARTY_AUDIO ","PASS " if on else "FAIL ",detail)
func _initialize(): call_deferred("run")
func run():
 for child in root.get_children(): child.process_mode=Node.PROCESS_MODE_DISABLED
 var audio: Node=root.get_node("Audio")
 var sound:=SOUND.new()
 root.add_child(sound)
 sound.set_process(false)
 var s={"round":1,"phase":"countdown","countdown":3.0,"kind":"race","roster":{}}
 for id in ["1","local2","local3","local4","local5","local6"]: s.roster[id]={"ring":0,"item":"","weapon":"foam","pickup":0.0,"points":0}
 var ids: Array=s.roster.keys()
 ok(sound.observe(s,ids)==["party_tick"],"first countdown tick")
 ok(sound.observe(s,ids).is_empty(),"duplicate snapshots do not repeat cues")
 s.countdown=1.0
 ok(sound.observe(s,ids)==["party_tick"],"late snapshot plays current tick only")
 s.phase="playing"
 ok(sound.observe(s,ids)==["party_go"],"GO occurs once at authoritative start")
 sound.observe(s,ids)
 for d in s.roster.values(): d.ring=1; d.item="tailwind"
 ok(sound.observe(s,ids)==["party_ring"],"six simultaneous checkpoints deduplicate to one clear cue")
 s.phase="results"
 ok(sound.observe(s,ids)==["party_round"],"round results cue")
 ok(sound.observe(s,ids).is_empty(),"held results do not repeat fanfare")
 s.round=6; s.cup_complete=true
 ok(sound.observe(s,ids)==["party_cup"],"distinct cup finale")
 sound.observe({},ids)
 s.phase="playing"
 ok(sound.observe(s,ids).is_empty(),"joining mid-round does not replay countdown or old pickups")
 s.round=10; s.kind="manhunt"; s.playground={"headstart":5.0}; s.phase="playing"
 sound.observe(s,ids)
 s.playground.headstart=0.0
 ok(sound.observe(s,ids)==["party_seek"],"Manhunt search cue follows authoritative end of head start")
 ok(sound.observe(s,ids).is_empty(),"held search state does not repeat cue")
 for row in s.roster.values(): row.searcher=true
 ok(sound.observe(s,ids)==["party_seek"],"simultaneous local search-team joins deduplicate")
 s.round=11; s.kind="crown_chase"; s.playground={"holder":""}
 sound.observe(s,ids)
 s.playground.holder="1"
 ok(sound.observe(s,ids)==["party_crown"],"crown pickup has a distinct cue")
 s.playground.holder="local2"
 ok(sound.observe(s,ids)==["party_crown"],"crown transfer has a distinct cue")
 ok(sound.observe(s,ids).is_empty(),"held crown does not repeat cue")
 s.round=12; s.kind="bulldog"; s.playground={"wave":1}
 sound.observe(s,ids)
 s.playground.wave=2
 ok(sound.observe(s,ids)==["party_wave"],"Bulldog next wave follows host snapshot")
 ok(sound.observe(s,ids).is_empty(),"held wave does not repeat cue")
 sound.observe({},ids)
 ok(sound.observe(s,ids).is_empty(),"joining a playground game does not replay objective cues")
 var events: Array=[]
 for event in audio.EVENTS:
  if str(event).begins_with("party_"): events.append(event)
 ok(events.size()==12,"twelve Party cues registered in existing bounded event pool")
 for event in events:
  var stream: AudioStream=audio.stream(event)
  ok(stream!=null and stream.get_length()>0 and stream.get_length()<3 and not stream.loop,"cue stream loads once with no loop: "+event)
  var voice: Node=audio.play_event(event)
  ok(voice!=null and voice.bus=="SFX" and voice.volume_db<=0,"cue respects effects bus and measured gain: "+event)
 ok(audio.voices().total<=audio.MAX_VOICES,"voice count remains capped")
 var st: AudioStream=load(SOUND.PARTY_TRACK)
 ok(st!=null and st.get_length()>70,"Ben Lord original recording loads")
 var stub:=PartyStub.new()
 root.add_child(stub)
 stub.panel=Control.new()
 stub.add_child(stub.panel)
 sound.party=stub
 sound._process(0.0)
 ok(audio.music._top().id==SOUND.PARTY_TRACK,"staging uses Ben Lord through the music arbiter")
 var sequence: int=audio.music._seq
 for kind in ["race","bumper","shootout"]:
  stub.state=s.duplicate(true); stub.state.cup_complete=false; stub.state.kind=kind
  sound._process(0.0)
  ok(audio.music._top().id==SOUND.PARTY_TRACK and audio.music._seq==sequence,"music continues without restarting or speeding up: "+kind)
 audio.music._story_tick(0.1,false)
 var playing: AudioStreamPlayer=audio.music.sp[audio.music.scur]
 ok(playing.pitch_scale==1.0 and playing.bus=="Music" and is_equal_approx(audio.music._top().db,-3.0),"original tempo and matched gain respect Music bus")
 stub.state.cup_complete=true
 sound._process(0.0)
 ok(audio.music._top().id==SOUND.PARTY_TRACK,"podium retains Ben Lord music")
 stub.panel.free()
 stub.panel=null
 for kind in SOUND.PLAYGROUND_TRACKS:
  var path: String=SOUND.PLAYGROUND_TRACKS[kind]
  var theme: AudioStream=load(path)
  ok(theme!=null and theme.get_length()>30 and theme.get_length()<45,"new playground theme loads: "+kind)
  stub.state=s.duplicate(true); stub.state.kind=kind
  sound._process(0.0)
  ok(audio.music._top().id==path and audio.music._top().loop and is_zero_approx(audio.music._top().db),"new game requests its own seamless measured theme: "+kind)
  var requested: int=audio.music._seq
  sound._process(0.0)
  ok(audio.music._seq==requested,"same playground snapshot does not restart theme: "+kind)
 stub.panel=Control.new()
 stub.add_child(stub.panel)
 sound._process(0.0)
 ok(audio.music._top().id==SOUND.PARTY_TRACK,"opening staging restores original-tempo Ben Lord recording")
 stub.panel.free(); stub.panel=null
 stub.state={}
 sound._process(0.0)
 ok(audio.music._top().is_empty(),"return to exploration releases Party music")
 var spec={"mode":"longboard","speed":6.0,"top":11.0,"throttle":1.0,"floor":true,"surface":"brick","sprinting":false,"stamina":1.0}
 var roll: Dictionary=audio.rider_state(spec)
 ok(roll.tire=="tire_brick" and not roll.pedal and roll.step=="","longboard rolls instead of footsteps or chain")
 spec.mode="bmx"
 var pedal: Dictionary=audio.rider_state(spec)
 ok(pedal.pedal and pedal.cadence>0,"BMX has pedal cadence")
 spec.floor=false
 ok(audio.rider_state(spec).tire=="" and not audio.rider_state(spec).pedal,"airborne BMX wheels remain silent")
 sound.free(); stub.free()
 print("PARTY_AUDIO_CHECK ","PASS" if failures==0 else "FAIL"," ",checks," checks")
 quit(0 if failures==0 else 1)
