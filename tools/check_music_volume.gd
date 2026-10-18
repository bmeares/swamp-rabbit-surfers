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
	func _init():
		for node in [env,menus,content,rider]: add_child(node)
	func me() -> Node3D: return rider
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
	for p in music.players+music.sp+[music.brushes]: p.stop()
	current_scene=null
	main.free()
