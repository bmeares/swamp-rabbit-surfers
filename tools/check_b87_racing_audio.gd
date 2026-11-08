extends "res://../tools/check_b81_sports_audio.gd"
# Actual snapshot observer and Audio pool: success, defence, and visual-only misses.
class LocalWorld extends Node3D:
	var ids: Array=[]
	func local_riders() -> Array:
		var actors: Array=[]
		for id: String in ids:actors.append(get_node(id))
		return actors
func race(round_id:=87) -> Dictionary:
	var value:=snapshot("greenville_race",round_id)
	value.racing={"event_seq":0,"events":[]}
	return value
func seed_observer(value: Dictionary,ids: Array):
	world.ids=ids;session.state=value;sound.previous={};sound.observe(value,ids)
func event(value: Dictionary,kind: String,rider:="local2",attacker:="1",at:=Vector3(2,1,0)):
	value.racing.event_seq=posmod(int(value.racing.event_seq)+1,1000000)
	value.racing.events.append({"seq":value.racing.event_seq,"kind":kind,"rider":rider,"attacker":attacker,"at":at,"strength":.8})
	if value.racing.events.size()>8:value.racing.events.pop_front()
func actual(value: Dictionary) -> Array:
	session.state=value;audio.played.clear();sound._process(0)
	return audio.played.duplicate()
func check(value: bool,label: String):
	checks+=1;failures+=int(not value);print("RACE87_AUDIO ","PASS " if value else "FAIL ",label)
func run():
	for child in root.get_children():child.process_mode=Node.PROCESS_MODE_DISABLED
	SOUND=load("res://party/audio.gd");audio=root.get_node("Audio")
	sound=SOUND.new();root.add_child(sound);sound.set_process(false)
	world=LocalWorld.new();root.add_child(world)
	for index in 6:
		var rider:=Node3D.new();rider.name="1" if index==0 else "local%d"%(index+1);world.add_child(rider);rider.position=Vector3(index*6,0,0)
	world.get_node("local6").position=Vector3(200,0,0)
	session=Session.new();session.main=world;root.add_child(session);sound.party=session
	for kind: String in ["tag","hit","guard","impact"]:
		for seat: String in ["1","local2","local3","local6"]:
			var value:=race();seed_observer(value,[seat])
			event(value,kind,"1" if kind=="impact" else "local2","" if kind=="impact" else "1")
			var expected: Array=[] if kind=="impact" or seat=="local6" else ["party_race_guard" if kind=="guard" else "party_race_hit"]
			check(sound.observe(value,[seat])==expected,kind+" retains owner/victim/nearby rules · "+seat)
			check(sound.observe(value,[seat]).is_empty(),kind+" repeated snapshot stays silent · "+seat)
	# Real Audio playback must distinguish the successful tag from shield interception.
	for pair: Array in [["tag","party_race_hit"],["guard","party_race_guard"]]:
		var value:=race();seed_observer(value,["1"]);event(value,pair[0])
		check(actual(value)==[pair[1]],str(pair[0])+" reaches its distinct actual Audio cue")
		check(actual(value).is_empty(),str(pair[0])+" actual playback is idempotent")
	for where: Vector3 in [Vector3(2,1,0),Vector3(25,1,0)]:
		var value:=race();seed_observer(value,["1"]);event(value,"impact","1","",where)
		check(actual(value).is_empty(),"rail collision / track-edge miss never plays a successful-tag sound · "+str(where))
	var value:=race();seed_observer(value,["local3"]);event(value,"tag")
	check(actual(value)==["party_race_hit"] and sound._race_at.get("party_race_hit")==Vector3(2,1,0),"nearby observer retains positional hit feedback")
	var positional:=false
	for voice in audio._pool3d:
		if voice.stream==audio.stream("party_race_hit"):positional=voice.global_position==Vector3(2,1,0) and voice.volume_db<=0 and is_finite(voice.volume_db)
	check(positional,"nearby feedback uses a finite spatial SFX voice")
	value=race();seed_observer(value,["1"]);world.get_node("1").position=Vector3(2000,0,0);event(value,"guard")
	check(actual(value)==["party_race_guard"],"owned shield feedback remains audible even when the event is distant")
	world.get_node("1").position=Vector3.ZERO
	value=race();seed_observer(value,value.roster.keys())
	for index in 6:event(value,"tag")
	check(actual(value)==["party_race_hit"],"six simultaneous local successes produce one hit cue")
	value=race();seed_observer(value,value.roster.keys());event(value,"impact","1","");event(value,"tag");event(value,"guard");event(value,"boost","1","")
	check(actual(value)==["party_race_hit","party_race_guard"],"a miss cannot steal either slot from bounded success/guard feedback")
	check(actual(value).is_empty(),"a consumed multi-event snapshot cannot repeat any discarded cues")
	value=race();value.racing.event_seq=999999;seed_observer(value,["1"]);event(value,"tag")
	check(actual(value)==["party_race_hit"] and actual(value).is_empty(),"bounded sequence wrap retains exactly-once playback")
	var joined: Node=SOUND.new();check(joined.observe(value,["1"]).is_empty(),"joining a round does not replay historical tag feedback");joined.free()
	value=race();seed_observer(value,["1"]);value.circuit_paused=true;event(value,"tag")
	check(actual(value).is_empty(),"host pause consumes new race history silently")
	value.circuit_paused=false;check(actual(value).is_empty(),"host resume does not replay a stale tag")
	paused=true;event(value,"guard");check(actual(value).is_empty(),"local menu pause suppresses shield playback")
	paused=false;check(actual(value).is_empty(),"local resume does not replay a stale shield")
	value=race();seed_observer(value,["1"]);value.phase="results";event(value,"tag")
	check(actual(value)==["party_finish"],"results retain the whistle without playing a new offensive tag")
	check(actual(value).is_empty(),"held results remain silent")
	check(audio.voices().total<=audio.MAX_VOICES and audio._pool2d.size()==audio.POOL_2D and audio._pool3d.size()==audio.POOL_3D,"all racing feedback stays inside the existing voice pools")
	sound.party=null;sound.track="";sound.free();session.free();world.free()
	for voice in audio._pool2d+audio._pool3d:voice.stop();voice.stream=null
	for voice in audio.music.sp:voice.stop();voice.stream=null
	await create_timer(.2).timeout
	print("RACE87_AUDIO_RESULT ",checks-failures,"/",checks);quit(int(failures>0))
