extends "res://../tools/check_b81_sports_audio.gd"
# Saturate the actual Audio pools, then observe real party counters. This catches
# a meaningful cue being lost even when every individual sound works alone.
func run():
 for node in root.get_children():node.process_mode=Node.PROCESS_MODE_DISABLED
 audio=root.get_node("Audio")
 for cue in ["party_race_draft","party_race_carve","party_race_landing","party_spring"]:
  var stream: AudioStream=audio.stream(cue)
  check(cue in audio.EVENTS and stream!=null and stream.get_length()>.1 and stream.get_length()<1.0,"registered brief cue "+cue)
 var pew: AudioStream=audio.stream("party_blaster_pew")
 check(pew!=null and absf(pew.get_length()-.42)<.02 and float(audio.man.get("party_blaster_pew",{}).get("lufs",0))<=-26.5 and float(audio.man.get("party_blaster_pew",{}).get("tp",0))<=-15,"runtime imports the shorter softer cue with measured restrained peak")
 for spatial in [false,true]:
  var pool: Array=audio._pool3d if spatial else audio._pool2d
  for voice in pool:voice.stop()
  var at: Variant=Vector3.ZERO if spatial else null
  for voice in pool:check(audio.play_event("party_soccer_goal",at)!=null,"fill actual important voice "+str(spatial))
  var played: Array=audio.played.duplicate()
  check(audio.play_event("party_blaster_pew",at)==null and audio.played==played,"busy volley cannot cut a goal "+str(spatial))
  check(pool.all(func(voice):return voice.playing and voice.stream==audio.stream("party_soccer_goal")),"protected goals remain playing "+str(spatial))
  pool[0].stop()
  check(audio.play_event("party_blaster_pew",at)!=null,"free voice accepts normal feedback "+str(spatial))
  var replacement: Node=audio.play_event("party_race_guard",at)
  check(replacement==pool[0] and pool.slice(1).all(func(voice):return voice.stream==audio.stream("party_soccer_goal")),"block replaces incidental sound and preserves goals "+str(spatial))
  for voice in pool:voice.stop()
 SOUND=load("res://party/audio.gd");sound=SOUND.new();root.add_child(sound);sound.set_process(false)
 var value:=snapshot("greenville_race",88)
 value.racing={"event_seq":0,"events":[]};sound.observe(value,["1"])
 for kind in ["draft","landing","carve","hit","guard"]:
  value.racing.event_seq+=1
  value.racing.events.append({"seq":value.racing.event_seq,"kind":kind,"rider":"1"})
 check(sound.observe(value,["1"])==["party_race_hit","party_race_guard"],"hit and block stay clear over simultaneous handling rewards")
 check(sound.observe(value,["1"]).is_empty(),"discarded lower-priority cues cannot replay later")
 for pair in [["draft","party_race_draft"],["carve","party_race_carve"],["landing","party_race_landing"]]:
  value.racing.event_seq+=1;value.racing.events=[{"seq":value.racing.event_seq,"kind":pair[0],"rider":"1"}]
  check(sound.observe(value,["1"])==[pair[1]],"skill has distinct semantic cue "+str(pair[0]))
 value=snapshot("platform_climb",89);sound.observe(value,["1"])
 value.roster["1"].bounce_seq=1
 check(sound.observe(value,["1"])==["party_spring"],"trampoline contact uses its spring sound")
 check(sound.observe(value,["1"]).is_empty(),"held trampoline snapshot stays silent")
 for pair in [["bump_seq","party_bump"],["ringout_seq","party_fall"],["landing_seq","party_race_landing"]]:
  value.arcade={"bump_seq":0,"ringout_seq":0,"landing_seq":0};sound.observe(value,["1"])
  value.arcade[pair[0]]=1
  check(sound.observe(value,["1"])==[pair[1]],"physical bumper event has clear feedback "+str(pair[0]))
  check(sound.observe(value,["1"]).is_empty(),"held bumper event never repeats "+str(pair[0]))
 value.roster["1"].bounce_seq+=1;value.arcade.bump_seq+=1;value.arcade.landing_seq+=1
 var bumper_cues: Array=sound.observe(value,["1"])
 # 2.59.0 / b91: in Bounce the real collision outranks a simultaneous gold landing (party/audio.gd _cue_priority;
 # check_b91_bounce "a simultaneous landing cannot mask the actual collision"); the incidental spring is dropped.
 check(bumper_cues==["party_bump","party_race_landing"],"body contact, then gold landing, take priority over the incidental spring "+str(bumper_cues))
 for voice in audio._pool2d+audio._pool3d:voice.stop()
 # Cross-pool cap is real: local and remote feedback cannot each allocate a
 # separate full volley, and a busy blaster must never silence a goal.
 check(audio.play_event("party_blaster_pew")!=null and audio.play_event("party_blaster_pew",Vector3.ZERO)!=null,"two shots can share centered and positional pools")
 var before: Array=audio.played.duplicate()
 check(audio.play_event("party_blaster_pew")==null and audio.played==before,"third simultaneous shot is dropped across both pools")
 check(audio.play_event("party_soccer_goal")!=null,"meaningful cue remains audible during a capped volley")
 for voice in audio._pool2d+audio._pool3d:voice.stop()
 session=Session.new();root.add_child(session);sound.party=session
 session.state=snapshot("shootout",90);audio.played.clear()
 for seat in 6:sound.shot(Vector3(seat,0,0),"foam",seat>=3)
 await process_frame
 check(audio.played==["party_blaster_pew"],"six-player volley coalesces to one soft shot")
 check(audio._pool2d.any(func(voice):return voice.playing and voice.stream==audio.stream("party_blaster_pew")) and audio._pool3d.all(func(voice):return not voice.playing),"local shot wins over earlier remote requests and stays audible in split-screen")
 for seat in 6:sound.shot(Vector3.ZERO,"foam",true)
 await process_frame
 check(audio.played.size()==1,"held simultaneous fire respects the global cadence")
 var bounded:=true
 for burst in 12:
  await create_timer(.13).timeout
  for seat in 6:sound.shot(Vector3(seat,0,0),"foam",seat%2==0)
  await process_frame
  var active:=0
  for voice in audio._pool2d+audio._pool3d:
   if voice.playing and voice.stream==audio.stream("party_blaster_pew"):active+=1
  bounded=bounded and active<=2
 check(bounded and audio.played.size()>2,"sustained six-player fire stays responsive with at most two shot voices")
 audio.played.clear();sound._shot_at=-1000
 sound.shot(Vector3.ZERO,"foam",true);session.state.round+=1
 await process_frame
 check(audio.played.is_empty(),"round transition discards a pending old shot")
 sound.shot(Vector3.ZERO,"foam",true);session.state.circuit_paused=true
 await process_frame
 check(audio.played.is_empty(),"host pause discards pending feedback")
 session.state.circuit_paused=false;session.state.kind="platform_climb"
 sound.shot(Vector3.ZERO,"foam",true)
 await process_frame
 check(audio.played.is_empty(),"trampoline bumper game has no gun sound")
 for voice in audio._pool2d+audio._pool3d:voice.stop()
 for seat in 6:sound._timed_bounce(true)
 check(audio.played==["party_race_landing"],"six simultaneous timed pumps share one responsive cue")
 for voice in audio._pool2d+audio._pool3d:voice.stop()
 for seat in 6:audio.play_event("party_spring")
 var springs:=0
 for voice in audio._pool2d+audio._pool3d:
  if voice.playing and voice.stream==audio.stream("party_spring"):springs+=1
 check(springs==2,"repeated nearby pad contacts cannot fill every effects voice")
 sound.party=null;session.free()
 check(audio._pool2d.size()==audio.POOL_2D and audio._pool3d.size()==audio.POOL_3D,"feedback keeps bounded existing voice counts")
 sound.free()
 for voice in audio._pool2d+audio._pool3d:voice.stop();voice.stream=null
 await create_timer(.1).timeout
 print("B88_AUDIO_RESULT ",checks-failures,"/",checks);quit(int(failures>0))
