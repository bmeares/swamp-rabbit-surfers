extends SceneTree
# b37 AUDIO: headless check that only one music source is audible at a time (story stack, crossfades, priorities) and
# that the demolition sfx ids load. godot --headless --path game -s ../tools/check_b37_audio.gd
var bad := 0
func ok(c: bool, msg: String):
	print(("PASS " if c else "FAIL ") + msg)
	if not c: bad += 1

func audible(M: Node) -> Array:
	var a := []
	for i in 2:
		if M.sp[i].playing and M.sp[i].volume_db > -40.0: a.append("story:" + M.sid[i])
	for i in 2:
		if M.players[i].playing and M.players[i].volume_db > -40.0: a.append("bgm")
	return a

func step(M: Node, secs: float):
	var t := 0.0
	while t < secs:
		M._process(0.1)
		t += 0.1

func _init():
	await process_frame
	var A: Node = root.get_node("Audio")
	var M: Node = A.music
	# a generative fragment playing first
	M._start("trail", "G")
	ok(M.players[M.cur].playing, "a generative fragment is playing (no env here, so it fades; the story must not overlap it)")
	ok(M.play("calm_morning", {"priority": 50}), "play calm_morning")
	step(M, 8.0)
	ok(audible(M) == ["story:calm_morning"] and M.duck_db <= -70.0, "story only after the crossfade (bgm ducked %.0f dB): %s" % [M.duck_db, audible(M)])
	M.play("holiday_parade", {"priority": 40})
	step(M, 4.0)
	ok(M.story_id() == "calm_morning" and audible(M) == ["story:calm_morning"], "lower priority waits: %s" % [audible(M)])
	M.play("finale_rise", {"priority": 70, "fade": 3.0})
	step(M, 1.5)
	step(M, 5.0)
	ok(audible(M) == ["story:finale_rise"], "ending replaces it: %s" % [audible(M)])
	M.stop_story(2.0)
	step(M, 4.0)
	ok(M.story_id() == "calm_morning" and audible(M) == ["story:calm_morning"], "after the ending the next track resumes: %s" % [audible(M)])
	M.stop("calm_morning", 2.0); M.stop("holiday_parade", 2.0)
	step(M, 4.0)
	ok(audible(M).is_empty() or audible(M) == ["bgm"], "story empty, nothing but bgm: %s" % [audible(M)])
	for id in ["demo_wrecking_ball_1", "demo_debris_crash_3", "demo_bulldozer_push_2", "demo_dump_truck_dump", "demo_bulldozer_loop", "demo_dump_truck_loop", "parade_crowd_cheer"]:
		var s: AudioStream = A.stream(id)
		ok(s != null and s.get_length() > 0.5 and A.gain(id) > -30.0, "%s loads (%.1f s, gain %.1f dB)" % [id, s.get_length() if s else 0.0, A.gain(id)])
	ok(A.stream("demo_bulldozer_loop").loop and A.stream("parade_crowd_cheer").loop, "loops loop")
	ok(A.sfx("demo_wrecking_ball", Vector3(0, 0, 0)) != null, "Audio.sfx plays a demolition one-shot")
	print("b37 audio: %s" % ("PASS" if bad == 0 else "%d FAILED" % bad))
	quit(bad)
