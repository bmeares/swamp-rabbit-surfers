extends SceneTree
# Real imported loops, settings, mission player and Party transitions in a disposable profile.
class Ride extends Node:
	var env = null
	var menus := {"title_ui": null}
	var lifestyle := {"concert_return": {}, "backing": null, "mission_music": null}
	var save := {"quests": {}}
	var content = null
	func me(): return self

# A city still being built, or a fixture without menus.
class Unfinished extends Node:
	var menus = null
	var lifestyle = null
	var content = null
	var asked := 0
	var save := {"quests": {"q_mike_pizza": {}}}
	func me():
		asked += 1
		return self

var failures := 0
func check(value: bool, what: String):
	print("SOUNDTRACK ", "PASS " if value else "FAIL ", what)
	if not value: failures += 1

func _initialize(): run.call_deferred()

func run():
	var audio := root.get_node("Audio")
	audio.set_process(false)
	audio.music.set_process(false)
	var bus := AudioServer.get_bus_index("Music")
	var ride := Ride.new()
	root.add_child(ride)
	var mission := preload("res://audio/mission_music.gd").new()
	ride.lifestyle.mission_music = mission
	mission.main = ride
	ride.add_child(mission)
	mission.set_process(false)
	var party := preload("res://games/snd.gd").new()
	ride.add_child(party)
	party.play("cheer")  # Older party hosts can still send this cue.
	party.play("parade_crowd_cheer", Vector3.ZERO)
	check(party._flat.all(func(p): return p.stream == null) and party._near.all(func(p): return p.stream == null), "crowd loops stay out of both party effect pools")
	party.play("goal")
	party.play("coin", Vector3.ZERO)
	check(party._flat.any(func(p): return p.playing and p.stream == audio.stream("party_soccer_goal")), "goals keep their sound")
	check(party._near.any(func(p): return p.playing and p.stream == audio.stream("coin_pickup")), "positional rewards keep their sound")
	audio.set_volume("music", .6)
	audio.set_soundtrack(audio.ARTISTS)
	audio.soundtrack = audio.FULL
	audio.load_settings()
	check(audio.soundtrack == audio.ARTISTS and audio.music.apply_volume_settings(), "recordings only survives settings reload and suppresses the score")
	mission._process(.6)
	check(mission.selected == "gymnopedie" and mission.player.playing and not mission.player.stream.loop, "Ben Lord starts on a free ride")
	check(audio.now_playing(ride).contains("Ben Lord"), "pause credit")
	mission.player.finished.emit()
	mission._process(.6)
	check(mission.selected == "liebestraume", "artist pieces alternate")
	check(mission.player.volume_db > -20., "the second recording opens on its first notes")
	ride.save.quests = {"q_mike_pizza": {}}
	mission._process(.6)
	check(mission.selected != "pizza_pedal", "pizza quest respects artist mode")
	party.music("trail_dash")
	await process_frame
	check(not party._music.playing, "racing respects artist mode")
	party.music(party.LOBBY)
	await process_frame
	await process_frame
	await create_timer(.1).timeout
	check(party._music.playing and not AudioServer.is_bus_mute(bus), "lobby recording stays audible")
	audio.set_soundtrack(audio.NATURE)
	audio.set_volume("music", .8)
	check(AudioServer.is_bus_mute(bus) and not AudioServer.is_bus_mute(AudioServer.get_bus_index("Ambience")), "nature keeps ambient sound and mutes musical backing at any slider position")
	audio.set_soundtrack(audio.FULL)
	mission._process(.6)
	check(mission.selected == "pizza_pedal" and not AudioServer.is_bus_mute(bus), "switching back restores the active quest")
	var pizza: AudioStreamPlayer = mission.player
	var original_score := pizza.stream
	audio.set_soundtrack(audio.ARTISTS)
	mission._process(.1)
	check(not pizza.playing or pizza.stream != original_score, "a score cannot bleed into artist recordings")
	audio.set_soundtrack(audio.FULL)
	mission._process(.6)
	# Keep the outgoing voice until the first notes of the new chapter.
	var last_voice: AudioStreamPlayer = mission.player
	mission._process(.5)
	ride.save.quests = {"q_ty_trail_connections": {}}
	mission.clock = 0.
	mission._process(.02)
	check(mission.player != last_voice and mission.player.playing and last_voice.playing,"missions crossfade without stopping the previous note")
	for i in 20: mission._process(.1)
	check(not last_voice.playing and mission.player.volume_db > -10., "old player released after the fade")
	# A third chapter within the fade waits its turn; it does not cut the first one off.
	ride.save.quests = {"q_mike_pizza": {}}
	mission.clock = 0.
	mission._process(.2)
	var leaving: AudioStreamPlayer = mission._outgoing
	ride.save.quests = {"q_shannon_tour": {}}
	mission.clock = 0.
	mission._process(.05)
	check(leaving.playing and mission.selected == "pizza_pedal", "a quick third chapter waits for the first to fade")
	for i in 40: mission._process(.1)
	check(mission.selected == "gymnopedie" and not mission._outgoing.playing, "then the third chapter plays alone")
	audio.music._duck_to = -12.
	audio.music._duck_until = Time.get_ticks_msec() / 1000. + 60.
	for i in 10: mission._process(.1)
	check(absf(mission.player.volume_db + 21.) < .5, "a mission's song makes room for the chime at a beacon")
	audio.music._duck_until = 0.
	for i in 20: mission._process(.1)
	check(absf(mission.player.volume_db + 9.) < .5, "and comes back after it")
	paused = true
	await process_frame
	await process_frame
	await create_timer(.15).timeout
	var heard: float = mission.player.get_playback_position()
	await create_timer(.3).timeout
	check(mission.can_process() and mission.player.get_playback_position() > heard, "a mission's song plays on behind the pause page that names it")
	paused = false
	audio.set_soundtrack(audio.NATURE)
	mission._process(.6)
	check(not mission.player.playing and mission.selected.is_empty(), "nature stops mission decoding too")
	audio.set_soundtrack(audio.FULL)
	var half := Unfinished.new()
	root.add_child(half)
	var early: Node = load("res://audio/mission_music.gd").new()
	early.main = half
	half.add_child(early)
	early.set_process(false)
	early._process(.6)
	check(half.asked == 1 and early.selected.is_empty() and not early.player.playing, "a scene without its menus yet has no mission music and no error")
	half.process_mode = Node.PROCESS_MODE_DISABLED
	early._process(.6)
	check(half.asked == 1, "a scene put to sleep keeps its mission music asleep")
	half.free()
	var music: Node = audio.music
	check("five_flowers" in music.score_kin("porch_day",14.,"spring") and "river_windows" in music.score_kin("keys_soft",23.),"morning waltz and night music in their neighborhoods")
	var records: Array = load("res://home/records.gd").RECORDS
	for record in records:
		check(music.play(record.path,{"priority":15,"loop":true}) and audio.now_playing(ride) == record.title, "pause uses the sleeve title for " + record.title)
		music.stop(record.path)
	# Loudness of the masters (ebur128) plus the level each is played at: no song jumps out or disappears.
	var album: Dictionary = music._score_manifest()
	var sides: Array = records.filter(func(r): return album.has(r.path.get_file().get_basename())) \
		.map(func(r): return float(album[r.path.get_file().get_basename()].lufs) + r.db)
	check(sides.size() == 6 and sides.max() - sides.min() <= 2.01, "Play all stays within 2 dB from sleeve to sleeve")
	check(absf(-25.9 + mission.TRACK_TRIM_DB.pizza_pedal + 18.) < .5, "the pizza ride is as loud as the other missions")
	var menus = load("res://ui/menus.gd").new()
	menus.main = ride
	ride.add_child(menus)
	music.play(records[5].path, {"priority":15,"loop":false})
	music._story_tick(.25, false)
	var card: Control = menus._pause_landscape(1., null)
	menus.add_child(card)
	var credit := card.find_child("NowPlaying", true, false)
	paused = true
	check(credit.text.ends_with(records[5].title), "the pause page credits the current record")
	music.sp[music.scur].finished.emit()
	music.play(records[6].path, {"priority":15,"loop":false})
	await create_timer(.75).timeout
	check(credit.text.ends_with(records[6].title), "the credit follows a track change while paused")
	paused = false
	music.stop(records[6].path)
	menus.queue_free()
	var ends := []
	check(music.has_signal("cue_finished"), "the record player can listen for the next side")
	if music.has_signal("cue_finished"): music.cue_finished.connect(func(id): ends.append(id))
	music.play("finale_rise",{"loop":false})
	music._story_tick(.8,false)
	var over := int(music.scur)
	music.stop("finale_rise")
	music.play("finale_rise",{"loop":false})
	music.sp[over].finished.emit()
	check(music.story_id() == "finale_rise", "an old ending cannot pop a newer request for the same track")
	check(ends.is_empty(), "stopping a track never advances the shelf")
	music._story_tick(.15,false)
	music.sp[music.scur].finished.emit()
	check(music.story_id().is_empty() and ends == ["finale_rise"], "the latest play still ends exactly once")
	# Play all over a real ending: the next record opens on its first note.
	var turned := []
	var next_side := func(_id):
		music.play(records[6].path, {"priority":15,"fade":1.15,"loop":false})
		turned.append(true)
	music.cue_finished.connect(next_side)
	music.play(records[5].path, {"priority":15,"fade":1.15,"loop":false})
	for i in 13: music._story_tick(.1, false)
	var side: AudioStreamPlayer = music.sp[music.scur]
	side.seek(side.stream.get_length() - .3)
	var gap := 0
	for i in 200:
		await process_frame
		music._story_tick(.016, false)
		if turned.is_empty(): continue
		gap += 1
		if music.sid[music.scur] == records[6].path: break
	music.cue_finished.disconnect(next_side)
	check(turned.size() == 1 and gap == 1 and music.sp[music.scur].playing and music.sgain[music.scur] == 1., "play all turns the record over without a gap and without fading over its opening")
	music.stop(records[6].path)
	music._story_tick(5., false)
	# Three records in a second: the oldest one fades in a moment instead of being cut, then the last pick starts.
	music._story_tick(5., false)
	music.play(records[1].path, {"priority":15,"fade":1.15})
	for i in 13: music._story_tick(.1, false)
	music.play(records[2].path, {"priority":15,"fade":1.15})
	for i in 4: music._story_tick(.1, false)
	var first: int = 1 - music.scur
	music.play(records[3].path, {"priority":15,"fade":1.15})
	music._story_tick(.05, false)
	check(music.sp[first].playing and music.sid[first] == records[1].path and music.sgain[first] > .1, "browsing the shelf quickly never cuts a record off")
	for i in 20: music._story_tick(.1, false)
	check(music.sid[music.scur] == records[3].path and music.sgain[music.scur] == 1. and not music.sp[1 - music.scur].playing, "the last pick is the one that plays")
	var level: float = music.sp[music.scur].volume_db
	music._story_tick(.05, true)
	check(level - music.sp[music.scur].volume_db < 2., "a record steps back for a conversation without a jump")
	music.stop(records[3].path)
	music._story_tick(5., false)
	party.music("trail_dash")
	await create_timer(.8).timeout
	party.hurry()
	await create_timer(.1).timeout
	check(party._music.playing and is_equal_approx(party._music.pitch_scale, 1.0) and party._drums.playing and is_equal_approx(party._drums.pitch_scale, 138./120.), "final lap adds the timed rhythm without retuning the song")
	party.hurry(false)
	await create_timer(.7).timeout
	check(not party._drums.playing and party._music.playing, "drums leave the music playing at the finish")
	ride.queue_free()
	await process_frame
	quit(1 if failures else 0)
