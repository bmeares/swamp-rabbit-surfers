extends SceneTree
# Exercise real musical voices and regional switches after Music is muted.
# tools/run_check.sh supplies disposable settings; no world boot/GPU required.
var failed := false
class RegionEnvironment extends Node:
	var hour := 14.0
	var season := "fall"
class RegionMenus extends Node:
	var pause_ui = null
class RegionContent extends Node:
	var hammock := {}
	var talk_npc := ""
class RegionMain extends Node3D:
	var env := RegionEnvironment.new()
	var menus := RegionMenus.new()
	var content := RegionContent.new()
	var lifestyle = null
	var cutscenes = null
	var lm := {}
	var wj := {}
	var rider := Node3D.new()
	var at_title := false
	func _init():
		for node in [env,menus,content,rider]: add_child(node)
	func me() -> Node3D: return null if at_title else rider
func check(ok: bool,message: String):
	print("MUSIC_VOLUME %s %s" % ["PASS" if ok else "FAIL",message])
	failed=failed or not ok
func _initialize(): call_deferred("run")
func run():
	var audio: Node=root.get_node("Audio")
	audio.set_process(false)
	audio.music.set_process(false)
	audio.set_volume("music",0.0)
	var music_bus := AudioServer.get_bus_index("Music")
	check(AudioServer.is_bus_mute(music_bus) and AudioServer.get_bus_volume_db(music_bus)<=-79.9,"zero Music setting applies a hard bus mute")
	var fixture := Node3D.new()
	root.add_child(fixture)
	var life=load("res://content/lifestyle.gd").new()
	# Isolate the musical voices from the world/interior setup in _ready.
	fixture.add_child(life.singer)
	fixture.add_child(life.backing)
	life.active_beats=[0.0]
	life.concert_time=0.0
	life.sing()
	check(life.singer.playing and life.singer.bus=="Music","new synthesized concert melody honors Music rather than the SFX fallback")
	var mission=load("res://audio/mission_music.gd").new()
	mission.set_process(false)
	fixture.add_child(mission)
	mission.player.stream=load("res://assets/v3/audio/missions/gymnopedie.ogg")
	mission.player.play()
	var district=load("res://district/district.gd").new()
	district.set_process(false)
	fixture.add_child(district)
	district.play_ambience("res://assets/v3/audio/music/calm_morning.ogg")
	var voices: Array=audio.music.players+audio.music.sp+[audio.music.brushes,life.singer,life.backing,mission.player,district._amb]
	check(voices.all(func(p): return p.bus=="Music"),"all %d score, story, concert, mission and district voices route to Music after spawning" % voices.size())
	for track: String in ["porch_day","keys_day","porch_soft","keys_soft"]:
		audio.music._score_switch(track)
		check(not audio.music.players[audio.music.cur].playing and AudioServer.is_bus_mute(music_bus),"regional score %s cannot start while Music is zero" % track)
	audio.music.play("calm_morning")
	audio.music._story_tick(0.5,false)
	check(AudioServer.is_bus_mute(music_bus) and audio.music.sp[audio.music.scur].bus=="Music","starting story music preserves mute")
	# A settings change inside the pause menu must survive its bus restoration.
	paused=true
	audio._menu_audio(null)
	audio.set_volume("music",0.5)
	audio.set_volume("music",0.0)
	paused=false
	audio._menu_audio(null)
	check(AudioServer.is_bus_mute(music_bus) and not AudioServer.is_bus_mute(AudioServer.get_bus_index("SFX")),"leaving pause preserves Music=0 without silencing effects")
	audio.vol.music=0.5
	audio.apply_volumes()
	audio.load_settings()
	check(is_zero_approx(audio.vol.music) and AudioServer.is_bus_mute(music_bus),"settings reload keeps zero-volume music muted")
	audio.set_volume("music",0.5)
	check(not AudioServer.is_bus_mute(music_bus) and absf(AudioServer.get_bus_volume_db(music_bus)-linear_to_db(0.5))<0.001,"raising Music restores its requested level")
	# On a bench with a view sit.gd lowers the bus by 5 dB and adds 5 dB when she stands up. A pause in between must not lose it.
	var open_level: float=AudioServer.get_bus_volume_db(music_bus)
	AudioServer.set_bus_volume_db(music_bus,open_level-5.0)
	audio.apply_volumes()
	check(absf(AudioServer.get_bus_volume_db(music_bus)-(open_level-5.0))<0.01,"closing the pause menu keeps the quiet of a bench")
	AudioServer.set_bus_volume_db(music_bus,AudioServer.get_bus_volume_db(music_bus)+5.0)
	audio.apply_volumes()
	check(absf(AudioServer.get_bus_volume_db(music_bus)-open_level)<0.01,"and standing up restores exactly the level she chose")
	audio.music.stop("calm_morning",0.0)
	for voice in voices: voice.stop()
	voices.clear()
	life.layer.free()
	life.free()
	fixture.free()
	regional_changes(audio)
	# Let the mixer release freshly started/stopped streams before shutdown.
	await create_timer(0.15).timeout
	quit(1 if failed else 0)

func regional_changes(audio: Node):
	var main := RegionMain.new()
	main.wj=JSON.parse_string(FileAccess.get_file_as_string("res://data/world.json"))
	root.add_child(main)
	current_scene=main
	var music: Node=audio.music
	audio.set_volume("music",0.5)
	# The calendar can activate Ice on Main before the title has a world.
	# Reproduce the first tick before that switch as well as a return from a ride.
	var env=main.env
	main.env=null
	main.at_title=true
	music.december=false
	music._process_body(1.1)
	music.december=true
	for tick in 12:
		music._process_body(1.0)
	var title_voice: AudioStreamPlayer=music.players[music.cur]
	check(music.score_on and music.mood=="porch_day" and title_voice.playing and title_voice.volume_db > -12.0,
		"holiday events cannot silence the title during the fade-in")
	music._score_rest=38.0
	music._process_body(1.1)
	check(music.want[music.cur]>0 and music._score_rest==0.0,"title playback clears outdoor listening breaks")
	main.env=env
	main.at_title=false
	music._process_body(1.1)
	check(music.score_on and music.SCORE_DB.has(music.mood),"the everyday themes play in December too")
	for tick in 8: music._process_body(1.0)
	music._score_pass=9999.0
	music._process_body(.1)
	check(music._box==1 and music._score_rest>=30.0,"after a full pass in December the theme rests for a music box")
	var theme: int=music.cur
	for tick in 8: music._process_body(1.0)
	check(music._box==2 and music.players[1-theme].playing and music.players[1-theme].volume_db>-16.0 and music.gain[theme]==0.0,"the music box plays alone in the pause")
	music.players[1-theme].stop()
	for tick in 60: music._process_body(1.0)
	check(music._box==0 and music.players[music.cur].playing and music.want[music.cur]==1.0,"the theme comes back after the music box")
	main.env=null
	main.at_title=true
	music._process_body(1.1)
	check(music.score_on and music.players[music.cur].playing and music.mood=="porch_day","returning from a holiday ride restores the title")
	main.at_title=false
	main.env=env
	music.december=false
	main.rider.position=Vector3(-950,10,-455)
	audio._update_place(main,main.rider.global_position)
	music._t=1.0
	music._process_body(1.0)
	check(music.mood=="porch_day" and music.players[music.cur].playing,"real runtime place selection starts the trail score outside downtown")
	audio.set_volume("music",0.0)
	check((music.players+music.sp+[music.brushes]).all(func(p): return not p.playing or p.stream_paused),"setting Music=0 synchronously pauses every active score/story/brush voice")
	var prior_track: String=music.mood
	var prior_cur: int=music.cur
	var silent := true
	# Children's Museum sits on the west boundary of the downtown score;
	# the Orthodox church near (-205,-800) is outside that boundary.
	for i in 4:
		for at: Vector3 in [Vector3(66.6,10,-1155.3),Vector3(-205,10,-800),Vector3(-950,10,-455)]:
			main.rider.position=at
			audio._update_place(main,at)
			music._process_body(1.1)
			music._score_switch("keys_day")  # alternate entry point is gated too
			music._start("downtown","D")
			silent=silent and music.cur==prior_cur and music.mood==prior_track and (music.players+music.sp+[music.brushes]).all(func(p): return not p.playing or p.stream_paused)
	check(silent,"12 museum/church/trail transitions neither restart nor crossfade any muted musical voice")
	main.rider.position=Vector3(66.6,10,-1155.3)
	audio._update_place(main,main.rider.global_position)
	audio.set_volume("music",0.5)
	music._process_body(1.0)
	check(music.mood=="keys_day" and music.players[music.cur].playing and not music.players[music.cur].stream_paused,"restoring volume resumes the current downtown score after moving while muted")
	music.play("calm_morning")
	music._story_tick(0.5,false)
	var story: AudioStreamPlayer=music.sp[music.scur]
	check(story.playing,"story fixture starts through the actual music arbiter")
	audio.set_volume("music",0.0)
	music.stop("calm_morning",0.0)
	music._story_tick(0.5,false)
	audio.set_volume("music",0.5)
	check(not story.playing and music.story_id()=="","a story canceled while muted cannot resume a stale track")
	boundary_and_door(audio,main)
	for p in music.players+music.sp+[music.brushes]: p.stop()
	current_scene=null
	main.free()

# Along Main Street she crosses the edge of downtown again and again, and Party Mode takes the city away under the music.
func boundary_and_door(audio: Node,main: Node):
	var music: Node=audio.music
	var go:=func(x: Vector3):
		main.rider.position=x
		audio._update_place(main,x)
		music._t=1.0
	var trail:=Vector3(-950,10,-455)
	var city:=Vector3(66.6,10,-1155.3)
	music._score_rest=0.0
	go.call(trail)
	for tick in 120: music._process_body(0.1)
	var voice: int=music.cur
	check(music.mood=="porch_day" and music.gain[voice]==1.0,"the trail score has settled")
	go.call(city)
	for tick in 20: music._process_body(0.1)
	var fading: float=music.gain[voice]
	go.call(trail)
	music._process_body(0.1)
	check(fading>0.4 and music.cur==voice and music.mood=="porch_day" and music.gain[voice]>=fading,"back over the boundary the same voice swells again, never cut to silence")
	for tick in 60: music._process_body(0.1)
	check(music.gain[voice]==1.0 and not music.players[1-voice].playing,"and the other neighborhood's score has gone")
	# A hitch: the mixer plays ten seconds while the frames count almost none.
	music._process_body(0.01)
	var passed: float=music._score_pass
	music.players[voice].seek(music.players[voice].get_playback_position()+10.0)
	music._process_body(0.01)
	check(absf(music._score_pass-passed-10.0)<0.5,"a piece is measured by what was played, so it ends on its turn")
	# The next piece after a break begins with its first notes.
	music._score_pass=9999.0
	music._process_body(0.01)
	for tick in 60: music._process_body(0.1)
	check(music._score_rest>0.0 and music.gain[music.cur]==0.0,"then the city has its turn")
	music._score_rest=0.05
	music._process_body(0.1)
	music._process_body(0.01)
	check(music.mood!="porch_day" and music.gain[music.cur]>=0.35,"the next piece opens with its first notes")
	for tick in 60: music._process_body(0.1)
	var before: float=music.players[music.cur].volume_db
	music._swell_until=Time.get_ticks_msec()/1000.0+60.0
	music._process_body(0.1)
	check(absf(music.players[music.cur].volume_db-before)<0.5,"the lift after a park is a swell, not a step")
	music.play("holiday_parade",{"priority":40,"fade":0.1})
	for tick in 60: music._process_body(0.1)
	check(music.sp[music.scur].playing and music.duck_db<=-79.0,"a parade is on")
	current_scene=null
	var loudest:=-80.0
	for tick in 14:
		music._process_body(0.1)
		loudest=maxf(loudest,music.players[music.cur].volume_db)
	check(music.story_id()=="" and not music._parade_on and not music.sp.any(func(p): return p.playing),"no parade follows her into Party Mode")
	check(loudest<-35.0,"and the score under it does not surface on the way out")
	check(music.gain==[0.0,0.0],"the city's music has gone 1.4 s after the city")
	current_scene=main
