extends SceneTree
# Real imported loops, settings, mission player and Party transitions in a disposable profile.
class Ride extends Node:
	var menus := {"title_ui": null}
	var lifestyle := {"concert_return": {}, "backing": null, "mission_music": null}
	var save := {"quests": {}}
	var content = null
	func me(): return self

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
