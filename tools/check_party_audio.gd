extends SceneTree
var SOUND: Script
var checks:=0
var failures:=0
class FallRider extends Node3D:
 var knock_t:=0.0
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
 SOUND=load("res://party/audio.gd")
 for child in root.get_children(): child.process_mode=Node.PROCESS_MODE_DISABLED
 var audio: Node=root.get_node("Audio")
 var sound: Node=SOUND.new()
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
 s.remaining=10.1
 sound.observe(s,ids)
 s.remaining=10.0
 ok(sound.observe(s,ids)==["party_countdown"],"ten second warning follows authoritative timer boundary")
 ok(sound.observe(s,ids).is_empty(),"held timer snapshot never repeats countdown")
 s.remaining=6.8
 ok(sound.observe(s,ids)==["party_countdown"],"late timer snapshot emits current second only")
 s.remaining=3.0
 ok(sound.observe(s,ids)==["party_countdown_urgent"],"last three seconds have a stronger distinct tone")
 s.remaining=0.0
 ok(sound.observe(s,ids).is_empty(),"zero waits for actual results instead of guessing a finish")
 s.phase="results"
 ok(sound.observe(s,ids)==["party_finish"],"round finish cue")
 ok(sound.observe(s,ids).is_empty(),"held results do not repeat fanfare")
 s.round=6; s.cup_complete=true
 ok(sound.observe(s,ids)==["party_cup"],"cup finale takes priority over duplicate round finish")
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
 ok(events.size()>=19,"nineteen Party cues registered in existing bounded event pool")
 for voice in audio._pool2d+audio._pool3d:voice.stop()
 audio._recent.clear()
 for event in events:
  var stream: AudioStream=audio.stream(event)
  ok(stream!=null and stream.get_length()>0 and stream.get_length()<3 and not stream.loop,"cue stream loads once with no loop: "+event)
  var voice: Node=audio.play_event(event)
  ok(voice!=null and voice.bus=="SFX" and voice.volume_db<=0,"cue respects effects bus and measured gain: "+event)
  if voice:voice.stop()
 ok(audio.voices().total<=audio.MAX_VOICES,"voice count remains capped")
 var st: AudioStream=load(SOUND.PARTY_TRACK)
 ok(st!=null and st.get_length()>70,"Ben Lord original recording loads")
 var stub:=PartyStub.new()
 root.add_child(stub)
 stub.panel=Control.new(); stub.add_child(stub.panel)
 sound.party=stub
 sound._process(0.0)
 ok(audio.music._top().id==SOUND.PARTY_TRACK and audio.music._top().loop,"staging holds original Ben Lord recording")
 audio.music._story_tick(0.1,false)
 var playing: AudioStreamPlayer=audio.music.sp[audio.music.scur]
 ok(playing.pitch_scale==1.0 and playing.bus=="Music" and is_zero_approx(audio.music._top().db),"Ben recording retains original tempo and Music gain")
 for index in SOUND.BEN_TRACKS.size():
  var path: String=SOUND.BEN_TRACKS[index]
  var theme: AudioStream=load(path)
  ok(theme!=null and theme.get_length()>130,"Ben Lord recording loads: "+path.get_file())
  stub.state=s.duplicate(true); stub.state.round=index+1; stub.state.kind="race"; stub.state.phase="countdown"
  sound._process(0.0)
  ok(audio.music._top().id==path and audio.music._top().loop and is_zero_approx(audio.music._top().db),"new round rotates to one looping song: "+path.get_file())
  audio.music._story_tick(0.1,false)
  var sequence: int=audio.music._seq
  for phase in ["playing","results"]:
   stub.state.phase=phase
   sound._process(0.0)
   ok(audio.music._seq==sequence and sound.track==path,"phase change holds the round's song: "+phase)
  # A loop completion must retain both its request and song selection.
  sound._process(theme.get_length()+1.0)
  ok(audio.music._seq==sequence and audio.music._top().id==path,"a long round never cycles to another song")
  ok(audio.music.sp[audio.music.scur].bus=="Music" and audio.music.sp[audio.music.scur].pitch_scale==1.0,"Ben Lord recording uses composed tempo and Music slider")
 stub.state.round=5; sound._process(0.0)
 ok(audio.music._top().id==SOUND.BEN_TRACKS[0],"fifth round returns to the first supplied Ben recording")
 var held_track: String=sound.track
 var overlay: String="res://assets/v3/audio/missions/pizza_pedal.ogg"
 audio.music.play(overlay,{"priority":90,"loop":true})
 sound._process(0.0)
 ok(sound.track==held_track,"higher-priority music never skips the round's queued song")
 audio.music.stop(overlay)
 stub.panel.free(); stub.panel=null; stub.state.kind="manhunt"
 sound._process(0.0)
 ok(sound.track in SOUND.BEN_TRACKS,"Manhunt uses the supplied Ben Lord soundtrack")
 stub.state.round=99; stub.state.kind="ctf"
 sound._process(0.0)
 ok(sound.track==SOUND.BEN_TRACK and load(SOUND.BEN_TRACK).get_length()>130,"team stage plays the supplied Liebestraume recording")
 stub.state={}; sound._process(0.0)
 ok(audio.music._top().is_empty(),"return to exploration releases Party music request")
 var shot_paths: Dictionary={}
 for weapon in ["foam","paint","pickleball"]:
  var voice: Node=audio.play_toy_shot(weapon,Vector3.ZERO)
  shot_paths[voice.stream.resource_path]=true
  ok(voice.bus=="SFX" and voice.pitch_scale==1.0 and voice.volume_db<=-2.0,"soft toy shot respects SFX slider without pitch-only reuse: "+weapon)
 ok(shot_paths.size()==3,"each toy uses a distinct synthesized sound")
 var fall:=FallRider.new(); root.add_child(fall)
 ok(audio.rider_fall(fall,5.0)==null,"ordinary hop landing has no quick-fall cue")
 fall.knock_t=1.0
 ok(audio.rider_fall(fall,12.0)==null,"Party bonk landing has no actual-fall cue")
 fall.knock_t=0.0
 ok(audio.rider_fall(fall,12.0)!=null,"hard actual landing gets quick-fall cue")
 ok(audio.rider_fall(fall,12.0)==null,"fall cue debounces per rider")
 fall.set_meta("fall_sound_at",-1000.0)
 ok(audio.rider_fall(fall,0.0,true)!=null,"real traffic tumble gets quick-fall cue")
 fall.free()
 var toys=load("res://party/freeplay_toys.gd").new()
 toys.inventory={"1":{"item":"bubble"},"remote":{"item":"confetti"}}
 ok(toys.pickup_cue(["1"]),"local Free Play pickup confirms collection")
 ok(not toys.pickup_cue(["1"]),"held or repeated inventory snapshots remain quiet")
 toys.inventory["1"].item=""; toys.pickup_cue(["1"])
 toys.inventory["1"].item="spring"
 ok(toys.pickup_cue(["1"]),"new pickup after use confirms again")
 ok(not toys.pickup_cue(["1"]),"remote player's inventory never produces a local pickup cue")
 toys.free()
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
