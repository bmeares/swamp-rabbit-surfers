# Audio: the bus layout (Master with a hard limiter > Tunnel reverb, Ambience > Water low-pass, SFX, Vehicle, UI,
# Music) is the project default and loads; the Audio autoload is registered; every stream audio.gd references
# exists, loads and loops where it should; the ambience mix picks the expected beds for five time/season cases plus
# falls, downtown and Paris Mountain places; water is silent 300 m from the river and falls (Water bus <= -60 dB)
# and low-passed beyond 30 m; bird calls: none at night, at most 3 per 10 s at the dawn chorus; horns muted,
# NPC bells rate-limited, the trolley's bell mapped, event peaks clamped to -6 dBFS, a 20-event burst stays in
# the fixed voice pools; the rider state machine picks tire_boards on a "bridge"/"deck" node,
# breath_hard when sprinting, pedal/freehub/footsteps by mode; the Tunnel send switches; volume settings
# round-trip through user://settings.json without dropping other fields; music: fragments load, mood/key per
# place, time and season, festival, dawn accents stem, silence gaps 30-120 s, the pool from the manifest (sets,
# counts, tempo / length ranges), rotation (12-fragment memory, lead / progression change), sets by weather; then a runtime smoke run (incl. a phrase + hammock).
# Needs imported audio (tools/check_assets.sh imports; alone: godot --headless --path game --import).
# Run: godot --headless --path game -s ../tools/check_audio.gd
extends SceneTree

var bad := 0

func ok(cond: bool, text: String):
	print(("ok   " if cond else "FAIL ") + text)
	bad += int(not cond)

var pending := true

func _checks():  # on the first frame: the autoloads are in the tree and ready
	var path: String = ProjectSettings.get_setting("audio/buses/default_bus_layout", "")
	var layout = load(path) if path else null
	ok(layout is AudioBusLayout and path == "res://audio/default_bus_layout.tres", "bus layout %s" % path)
	var names := []
	for i in AudioServer.bus_count:
		names.append("%s>%s" % [AudioServer.get_bus_name(i), AudioServer.get_bus_send(i)])
	print("buses: ", ", ".join(names))
	for b in ["Ambience", "SFX", "Vehicle", "UI", "Music", "Tunnel"]:
		ok(AudioServer.get_bus_index(b) > 0 and AudioServer.get_bus_send(AudioServer.get_bus_index(b)) == "Master", "bus %s sends to Master" % b)
	var ti := AudioServer.get_bus_index("Tunnel")
	ok(ti > 0 and AudioServer.get_bus_effect_count(ti) == 1 and AudioServer.get_bus_effect(ti, 0) is AudioEffectReverb, "Tunnel bus has a reverb")
	for b in ["SFX", "Vehicle"]:  # a send must go to a bus mixed after it (lower index), or the tunnel drops audio
		ok(AudioServer.get_bus_index(b) > ti, "bus %s (%d) sends to Tunnel (%d) from the right" % [b, AudioServer.get_bus_index(b), ti])
	var wi := AudioServer.get_bus_index("Water")
	ok(wi > AudioServer.get_bus_index("Ambience") and AudioServer.get_bus_send(wi) == "Ambience" and AudioServer.get_bus_effect(wi, 0) is AudioEffectLowPassFilter, "Water bus > Ambience with a low-pass")
	ok(AudioServer.get_bus_effect_count(0) == 1 and AudioServer.get_bus_effect(0, 0) is AudioEffectHardLimiter and AudioServer.get_bus_effect(0, 0).ceiling_db <= -1.0, "Master bus hard limiter (ceiling %.1f dB): no clipping crackle" % (AudioServer.get_bus_effect(0, 0).ceiling_db if AudioServer.get_bus_effect_count(0) else 0.0))
	var lat: int = ProjectSettings.get_setting("audio/driver/output_latency", 15)
	var lat_m = null
	for prop in ProjectSettings.get_property_list():
		if prop.name == "audio/driver/output_latency.mobile":
			lat_m = ProjectSettings.get_setting(prop.name)
	ok(lat >= 30 and lat_m != null and int(lat_m) >= 50, "output latency %d ms, mobile override %s ms" % [lat, lat_m])
	ok(ProjectSettings.get_setting("autoload/Audio", "") == "*res://audio/audio.gd", "autoload Audio registered")
	var A: Node = root.get_node_or_null("Audio")
	ok(A != null, "Audio autoload in the tree")
	if A == null:
		quit(1)
		return

	var missing := []
	var looped := 0
	var names_all: Array = A.all_streams()
	for n in names_all:
		var s: AudioStream = A.stream(n)
		if s == null or s.get_length() <= 0.0:
			missing.append(n)
		elif s is AudioStreamOggVorbis and s.loop:
			looped += 1
	ok(missing.is_empty(), "%d streams load (%d looping); missing: %s" % [names_all.size() - missing.size(), looped, missing])
	ok(looped == A.BEDS.size() + A.LOOPS.size() + A.OPTIONAL.filter(func(k): return ResourceLoader.exists(A.DIR % k)).size(), "every bed and loop has loop on")
	var nogain: Array = names_all.filter(func(n): return not A.man.has(n) or not A.man[n].has("gain_db"))
	ok(nogain.is_empty(), "every stream has a manifest gain (tools/audio/mix.json targets); missing: %s" % [nogain])
	var gone: Array = ["horn_1", "horn_2", "bus_engine_loop", "birds_dawn", "birds_day"].filter(func(n): return ResourceLoader.exists(A.DIR % n))
	ok(gone.is_empty(), "retired sounds gone (horns, diesel bus, bird beds): %s" % [gone])

	var away := {"falls_m": 5000.0, "river_m": 5000.0, "downtown_m": 5000.0, "elev_m": 300.0}
	var cases := [[6.5, "spring", ["wind_light"], ["cicadas_summer_evening", "crickets_night", "spring_peepers_night", "river_reach", "river_falls_far"]],
		[14.0, "summer", ["wind_light"], ["cicadas_summer_evening", "crickets_night", "river_falls_near"]],
		[19.5, "summer", ["cicadas_summer_evening"], ["spring_peepers_night", "leaves_rustle_fall"]],
		[23.0, "fall", ["crickets_night"], ["cicadas_summer_evening", "spring_peepers_night"]],
		[23.0, "spring", ["spring_peepers_night"], ["cicadas_summer_evening", "leaves_rustle_fall"]]]
	for c in cases:
		var m: Dictionary = A.mix(c[0], c[1], away)
		var on := m.keys().filter(func(k): return m[k] > 0.01)
		on.sort_custom(func(a, b): return m[a] > m[b])
		ok(c[2].all(func(k): return m[k] >= 0.5) and c[3].all(func(k): return m[k] == 0.0),
			"%05.2f %-6s -> %s" % [c[0], c[1], ", ".join(on.map(func(k): return "%s %.2f" % [k, m[k]]))])
	var falls: Dictionary = A.mix(14.0, "fall", {"falls_m": 10.0, "river_m": 5.0, "downtown_m": 0.0, "elev_m": 280.0})
	ok(falls.river_falls_near > 0.99 and falls.river_reach < 0.01 and falls.city_hum_day == 1.0 and falls.wind_mountain == 0.0, "Falls Park plunge pool at 14:00: falls_near %.2f far %.2f reach %.2f city_day %.2f" % [falls.river_falls_near, falls.river_falls_far, falls.river_reach, falls.city_hum_day])
	var curve := []
	for d in [10.0, 20.0, 50.0, 75.0, 100.0, 300.0]:
		var w: Dictionary = A.water({"falls_m": d, "river_m": 1e9})
		curve.append("%d m %.2f/%.2f (%.0f Hz)" % [d, w.river_falls_near, w.river_falls_far, A.water_cutoff({"falls_m": d, "river_m": 1e9})])
	var w100: Dictionary = A.water({"falls_m": A.FALLS_FAR_M, "river_m": 1e9})  # b40: the far roar reaches FALLS_FAR_M
	var r30: Dictionary = A.water({"falls_m": 1e9, "river_m": 30.0})
	var r10: Dictionary = A.water({"falls_m": 1e9, "river_m": 10.0})
	ok(w100.values().max() == 0.0 and r30.values().max() == 0.0 and r10.river_reach > 0.3 and A.water_cutoff({"falls_m": 15.0, "river_m": 1e9}) >= 16000.0 and A.water_cutoff({"falls_m": 100.0, "river_m": 1e9}) < 2500.0,
		"water curve (falls near/far, low-pass): %s; river 10 m %.2f, 30 m %.2f (silent from FALLS_FAR_M / 30 m)" % [", ".join(curve), r10.river_reach, r30.river_reach])
	var rh: float = A.gain("river_reach") + float(A.man.get("river_reach", {}).get("lufs", -99.0))
	ok(absf(rh + 34.0) < 1.5, "river bank bed heard %.1f LUFS (target -34)" % rh)
	A.target = A.mix(14.0, "summer", {"falls_m": 300.0, "river_m": 300.0, "downtown_m": 900.0, "elev_m": 290.0})
	for i in 30:
		A._fade_beds(0.5)
	var wdb := AudioServer.get_bus_volume_db(AudioServer.get_bus_index("Water"))
	ok(wdb <= -60.0 and A.voices().beds <= A.MAX_BEDS, "trail point 300 m from the river and the falls: Water bus %.0f dB, beds playing %s" % [wdb, A.beds.keys().filter(func(k): return A.beds[k].playing)])
	A.target = A.mix(14.0, "summer", {"falls_m": 8.0, "river_m": 8.0, "downtown_m": 0.0, "elev_m": 280.0})
	for i in 30:
		A._fade_beds(0.5)
	wdb = AudioServer.get_bus_volume_db(AudioServer.get_bus_index("Water"))
	var heard: float = A.gain("river_falls_near") + float(A.man.get("river_falls_near", {}).get("lufs", -99.0))
	ok(wdb > -1.0 and A.beds.has("river_falls_near") and A.beds.river_falls_near.playing and absf(heard + 26.0) < 1.5, "at the plunge pool (8 m): Water bus %.1f dB, river_falls_near playing, heard %.1f LUFS (target -26)" % [wdb, heard])
	A.target = {}
	for i in 30:
		A._fade_beds(0.5)
	ok(A.bird_window(3.0, "summer").is_empty() and A.bird_window(23.0, "spring").is_empty() and not A.bird_window(6.5, "spring").is_empty() and not A.bird_window(12.0, "fall").is_empty(), "birds: none at night, calls at dawn and by day")
	var spots := []
	for i in 12:
		spots.append([i, Vector3(i * 3.0, 6.0, 0.0), ["cardinal", "blue_jay", "mockingbird"][i % 3]])
	for c in [[6.5, "spring", "dawn chorus"], [12.0, "summer", "midday"], [2.0, "summer", "night"]]:
		var times := []
		var per := {}
		var gap := 1e9
		A.bird_log.clear()
		A._bird_next.clear()
		var t := 0.0
		while t < 300.0:
			for call in A.bird_tick(t, c[0], c[1], spots, true):
				times.append(t)
				if per.has(call[2]):
					gap = minf(gap, t - per[call[2]])
				per[call[2]] = t
			t += 0.25
		var worst := 0
		for t0 in times:
			worst = maxi(worst, times.filter(func(x): return x >= t0 and x < t0 + 10.0).size())
		var night: bool = c[2] == "night"
		ok(worst <= 2 and gap >= 20.0 and per.size() <= 2 and (times.size() == 0 if night else times.size() >= 4),
			"birds, %s (12 perched birds, 300 s): %d calls from %d birds, at most %d per 10 s, one bird at most every %.0f s" % [c[2], times.size(), per.size(), worst, gap if gap < 1e8 else 0.0])
	var bg: float = A.man.bird_cardinal_1.lufs + A.gain("bird_cardinal_1")
	ok(A.man.bird_cardinal_1.tp + A.gain("bird_cardinal_1") <= -24.0 + 0.05, "bird calls 6 dB softer: cardinal peak %.1f dBFS (%.1f LUFS)" % [A.man.bird_cardinal_1.tp + A.gain("bird_cardinal_1"), bg])
	# people ("trail life")
	var pi := AudioServer.get_bus_index("People")
	ok(pi > AudioServer.get_bus_index("Ambience") and AudioServer.get_bus_send(pi) == "Ambience" and is_equal_approx(AudioServer.get_bus_volume_db(pi), A.PEOPLE_BUS_DB), "People bus > Ambience at %.0f dB" % AudioServer.get_bus_volume_db(pi))
	var ploud := []
	var pmax := -99.0
	for k in A.man:
		if k == "people_murmur" or A.PEOPLE.any(func(f): return k.begins_with(f + "_")):
			var hl: float = A.man[k].lufs + A.gain(k)
			pmax = maxf(pmax, hl)
			if hl > -28.0 or A.man[k].tp + A.gain(k) > -6.0:
				ploud.append(k)
	var nppl: int = A.man.keys().filter(func(k): return A.PEOPLE.any(func(f): return k.begins_with(f + "_"))).size()
	ok(nppl >= 12 and A.man.has("people_murmur") and ploud.is_empty(), "people: %d one-shots + murmur, loudest %.1f LUFS within 5 m (limit -28); too loud: %s" % [nppl, pmax, ploud])
	var lp: Node = A.play_event("laugh", Vector3(3, 1, 3))
	ok(lp is AudioStreamPlayer3D and lp.bus == "People" and lp.unit_size == 5.0 and is_equal_approx(lp.max_db, lp.volume_db), "laugh (positional) -> %s on People, unit 5 m, max_db = volume (no boost inside 5 m)" % [lp.stream.resource_path.get_file() if lp else "-"])
	if lp:
		lp.stop()
	var grp := [[Vector3(10, 1, 0), 4]]
	for c in [[10.0, "day, a group + a dog", grp, [Vector3(20, 0.5, 0)]], [23.0, "23:00", grp, [Vector3(20, 0.5, 0)]], [10.0, "nobody near", [], []]]:
		A.people_log.clear()
		A._people_next.clear()
		var pt := []
		var kinds := {}
		var t := 0.0
		while t < 300.0:
			for call in A.people_tick(t, c[0], c[2], [], c[3], true):
				pt.append(t)
				kinds[call[0]] = kinds.get(call[0], 0) + 1
			t += 0.25
		var worst := 0
		for t0 in pt:
			worst = maxi(worst, pt.filter(func(x): return x >= t0 and x < t0 + 10.0).size())
		var want_none: bool = c[1] != "day, a group + a dog"
		ok(worst <= A.PEOPLE_CAP and (pt.is_empty() if want_none else (not kinds.has("laugh") and not kinds.has("chatter") and kinds.has("dog_bark") and pt.size() <= 40)),
			"people, %s (300 s): %s, at most %d per 10 s" % [c[1], kinds, worst])
	A.people_log.clear()
	A._people_next.clear()
	# tyres: surface -> loop, loudness by speed
	var tmap := {}
	for sf in ["asphalt", "grass", "gravel", "mulch", "boards", "brick"]:
		tmap[sf] = A.rider_state({"mode": "bike", "speed": 5.0, "top": 9.0, "throttle": 1.0, "sprinting": false, "stamina": 1.0, "floor": true, "surface": sf}).tire
	ok(tmap.asphalt == "tire_asphalt" and tmap.grass == "tire_grass" and tmap.gravel == "tire_gravel" and tmap.mulch == "tire_gravel" and tmap.boards == "tire_boards" and tmap.brick == "tire_brick", "tyres by surface: %s" % tmap)
	var tl := []
	var tbad := []
	for tn in ["tire_asphalt", "tire_brick", "tire_grass", "tire_gravel", "tire_boards"]:
		var base: float = A.man[tn].lufs + A.gain(tn)
		var walk: float = base + linear_to_db(A.tire_gain(1.4))
		var fast: float = base + linear_to_db(A.tire_gain(12.0))
		tl.append("%s %.1f / %.1f" % [tn.trim_prefix("tire_"), walk, fast])
		if walk > -30.0 or fast > -24.0 + 0.05:
			tbad.append(tn)
	ok(tbad.is_empty(), "tyre loudness at walking pace (1.4 m/s) / sprint (limit -30 / -24 LUFS): %s" % ", ".join(tl))
	A.bird_log.clear()
	A._bird_next.clear()
	var ball: Dictionary = A.mix(20.0, "summer", {"falls_m": 900.0, "river_m": 500.0, "downtown_m": 0.0, "elev_m": 280.0, "fluor_m": 90.0, "ballgame": true})
	var noball: Dictionary = A.mix(20.0, "fall", {"falls_m": 900.0, "river_m": 500.0, "downtown_m": 0.0, "elev_m": 280.0, "fluor_m": 90.0, "ballgame": false})
	ok(ball.crowd_stadium == 0.0 and noball.crowd_stadium == 0.0, "Fluor Field 90 m, game night: crowd_stadium %.2f; no game: %.2f" % [ball.crowd_stadium, noball.crowd_stadium])
	var fw: Node = A.play_event("fireworks_burst", Vector3(0, 30, 0))
	ok(fw is AudioStreamPlayer3D and fw.stream.resource_path.get_file().begins_with("fireworks_burst_") and fw.max_distance >= 3000.0, "fireworks_burst at a position -> %s, heard to %.0f m" % [fw.stream.resource_path.get_file() if fw else "-", fw.max_distance if fw else 0.0])
	if fw:
		fw.stop()
	# b95 (owner: "Change the 'victory' sound effect to a happy chime tune rather than the fireworks sound"): a won
	# mission chimes (victory_chime, tools/audio/build_victory_chime.py); fireworks_burst is kept for real fireworks only.
	var chime: Node = A.play_event("victory_chime")
	var chime_m: Dictionary = A.man.get("victory_chime", {})
	ok(chime is AudioStreamPlayer and chime.stream.resource_path.get_file() == "victory_chime.ogg" and chime.stream.get_length() >= 1.5 and chime.stream.get_length() <= 2.5 and A.event_priority("victory_chime") == 100 and chime.volume_db + float(chime_m.get("tp", 0.0)) <= -6.0 + 0.01,
		"victory_chime (non-positional, %.2f s, priority %d, heard peak %.1f dBFS)" % [chime.stream.get_length() if chime else 0.0, A.event_priority("victory_chime"), (chime.volume_db + float(chime_m.get("tp", 0.0))) if chime else 0.0])
	if chime:
		chime.stop()
	var bangs := []
	for f in ["res://content/content.gd", "res://ui/mission_complete.gd", "res://content/trail_network_mission.gd", "res://content/room_to_grow/opening_beat.gd",
			"res://district/jobs/lap_job.gd", "res://district/jobs/finale.gd"]:
		if FileAccess.get_file_as_string(f).contains("fireworks_burst"): bangs.append(f.get_file())
	ok(bangs.is_empty() and FileAccess.get_file_as_string("res://content/content.gd").contains("\"victory_chime\" if won"), "mission victories chime, no fireworks bang (content victory card, trail network opening, opening day, district lap and medal): %s" % [bangs])
	var th: Node = A.play_event("thunder_distant")
	ok(th is AudioStreamPlayer and th.stream.resource_path.get_file().begins_with("thunder_distant_") and th.stream.get_length() >= 4.0, "thunder_distant (non-positional) -> %s, %.1f s" % [th.stream.resource_path.get_file() if th else "-", th.stream.get_length() if th else 0.0])
	if th:
		th.stop()
	ok(A.play_event("horn", Vector3(5, 1, 5)) == null, "horn (traffic.gd) muted")
	var tb: Node = A.play_event("trolley_bell", Vector3(5, 1, 5))
	ok(tb is AudioStreamPlayer3D and tb.stream.resource_path.get_file().begins_with("trolley_bell_"), "trolley_bell (positional) -> %s" % [tb.stream.resource_path.get_file() if tb else "-"])
	A._now += 10.0
	var tm: Node = A.play_event("bicycle_bell", Vector3(9, 1, 5), 0.0, 0.55)
	ok(tm != null and tm.stream.resource_path.get_file().begins_with("trolley_bell_") and is_equal_approx(tm.pitch_scale, 1.0), "trolley.gd's bicycle_bell at pitch 0.55 -> %s" % [tm.stream.resource_path.get_file() if tm else "-"])
	var b1: Node = A.play_event("bicycle_bell", Vector3(20, 1, 5))
	var b2: Node = A.play_event("bicycle_bell", Vector3(22, 1, 5))
	A._now += 11.0
	var b3: Node = A.play_event("bicycle_bell", Vector3(22, 1, 5))
	ok(b1 != null and b2 == null and b3 != null and b1.bus == "People" and b1.max_distance <= 50.0, "NPC cyclist bells: at most one per 10 s, on People, heard to %.0f m" % (b1.max_distance if b1 else 0.0))
	var loud: Node = A.play_event("church_bell_noon", null, 30.0)
	ok(loud != null and loud.volume_db + float(A.man.church_bell_noon.tp) <= -6.0 + 0.01, "event peak clamp: church_bell_noon +30 dB -> %.1f dB (peak %.1f dBFS)" % [loud.volume_db, loud.volume_db + float(A.man.church_bell_noon.tp)])
	var kids := A.get_child_count()
	for i in 20:
		A.play_event("step_grass_%d" % (i % 4 + 1))
		A.play_event("bird_cardinal", Vector3(i, 5, 0))
	var vc: Dictionary = A.voices()
	ok(A.get_child_count() == kids and vc.events <= A.POOL_2D + A.POOL_3D, "40-event burst: no new players (%d children), %d event voices playing" % [A.get_child_count(), vc.events])
	for p in A._pool2d + A._pool3d:
		p.stop()
	A._recent.clear()
	var mtn: Dictionary = A.mix(14.0, "fall", {"falls_m": 9000.0, "river_m": 900.0, "downtown_m": 8000.0, "elev_m": 600.0})
	ok(mtn.wind_mountain == 1.0 and mtn.city_hum_day == 0.0 and mtn.river_falls_far == 0.0, "Paris Mountain (600 m): wind_mountain %.2f" % mtn.wind_mountain)

	var world := Node3D.new()
	var bridge := Node3D.new()
	bridge.name = "liberty_bridge"
	var body := StaticBody3D.new()
	body.name = "colliders"
	bridge.add_child(body)
	world.add_child(bridge)
	var deck := StaticBody3D.new()
	deck.name = "Unity_Deck_2"
	world.add_child(deck)
	var terrain := StaticBody3D.new()
	terrain.name = "Terrain"
	world.add_child(terrain)
	var base := {"mode": "bike", "speed": 7.0, "top": 9.0, "throttle": 1.0, "sprinting": false, "stamina": 1.0, "floor": true, "surface": "asphalt"}
	for n in [body, deck, terrain, world]:
		var s: String = A.surface_of(n)
		var st: Dictionary = A.rider_state(base.merged({"surface": s}, true))
		ok((st.tire == "tire_boards") == (n in [body, deck]), "surface under %s/%s -> %s -> %s" % [n.get_parent().name if n.get_parent() else "", n.name, s if s else "(unknown: asphalt)", st.tire])
	world.free()
	var st: Dictionary = A.rider_state(base.merged({"mode": "walk", "speed": 9.0, "sprinting": true, "stamina": 0.7, "surface": "grass"}, true))
	ok(st.breath == "" and st.step == "grass" and st.tire == "", "walk sprint -> %s %.1f dB, steps %s" % [st.breath, st.breath_db, st.step])
	var calm: Dictionary = A.rider_state(base.merged({"mode": "walk", "speed": 1.5}, true))
	ok(calm.breath == "" and calm.step == "asphalt", "walk slow -> no breath, steps %s" % calm.step)
	var tired: Dictionary = A.rider_state(base.merged({"mode": "walk", "speed": 5.0, "stamina": 0.1}, true))
	ok(tired.breath == "", "stamina 0.1 -> %s %.1f dB" % [tired.breath, tired.breath_db])
	var ped: Dictionary = A.rider_state(base)
	var coast: Dictionary = A.rider_state(base.merged({"throttle": 0.0}, true))
	ok(ped.pedal and not ped.freehub and ped.cadence > 60 and ped.cadence < 90 and coast.freehub and not coast.pedal, "bike 7 m/s pedal cadence %.0f rpm; coasting -> freehub" % ped.cadence)
	var pl: Dictionary = A.rider_state(base.merged({"mode": "plane", "thr": 0.8}, true))
	ok(pl.prop == 0.8 and pl.tire == "", "plane throttle 0.8 -> prop %.1f" % pl.prop)

	A.set_reverb(true)
	var sends := [str(AudioServer.get_bus_send(AudioServer.get_bus_index("SFX"))), str(AudioServer.get_bus_send(AudioServer.get_bus_index("Vehicle")))]
	A.set_reverb(false)
	ok(sends == ["Tunnel", "Tunnel"] and AudioServer.get_bus_send(AudioServer.get_bus_index("SFX")) == "Master", "tunnel send on %s, off Master" % [sends])

	var f := "user://settings.json"
	var keep: String = FileAccess.get_file_as_string(f) if FileAccess.file_exists(f) else ""
	FileAccess.open(f, FileAccess.WRITE).store_string(JSON.stringify({"quality": "Medium"}))
	var before: Dictionary = A.vol.duplicate()
	A.set_volume("sfx", 0.35)
	A.set_volume("ambience", 0.6)
	A.vol.sfx = 1.0
	A.vol.ambience = 1.0
	A.load_settings()
	var saved = JSON.parse_string(FileAccess.get_file_as_string(f))
	var db := AudioServer.get_bus_volume_db(AudioServer.get_bus_index("SFX"))
	ok(is_equal_approx(A.vol.sfx, 0.35) and is_equal_approx(A.vol.ambience, 0.6) and saved.get("quality") == "Medium" and absf(db - linear_to_db(0.35)) < 0.01,
		"settings round trip: sfx %.2f ambience %.2f (SFX bus %.1f dB), quality kept: %s" % [A.vol.sfx, A.vol.ambience, db, saved.get("quality")])
	var sl: Node = A.sliders()
	ok(sl.find_children("vol_*", "HSlider", true, false).size() == 6, "6 volume sliders")
	sl.free()
	if keep:
		FileAccess.open(f, FileAccess.WRITE).store_string(keep)
	else:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(f))
	A.vol = before
	A.apply_volumes()

	var mu: Node = A.music
	var MU: Script = load("res://audio/music.gd")
	var frags: Array = mu.man.keys().filter(func(n): return mu.man[n].has("mood"))
	var unloaded: Array = mu.man.keys().filter(func(n): return mu._stream(n) == null)
	ok(frags.size() >= 30 and unloaded.is_empty(), "music: %d fragments + %d layers load; missing: %s" % [frags.size(), mu.man.size() - frags.size(), unloaded])
	for c in [["trail", 9.0, "spring", "trail", "D", false], ["downtown", 19.0, "fall", "downtown", "G", false], ["park", 23.0, "summer", "night", "G", false],
			["mountain", 14.0, "fall", "trail", "Am", false], ["trail", 19.0, "fall", "trail", "G", true], ["water", 20.5, "summer", "trail", "G", true]]:
		var md: String = MU.mood_for(c[0], c[1], false)
		var k: String = MU.key_for(c[0], c[2], false)
		var n: String = MU.pick(mu.man, md, k, "", RandomNumberGenerator.new())
		var dk: bool = md == "trail" and MU.dusk(c[1])
		ok(md == c[3] and k == c[4] and dk == c[5] and n.begins_with("%s_%s_" % [md, k]), "music: %-8s %05.2f %-6s -> %s%s in %s (%s)" % [c[0], c[1], c[2], md, " (dusk: pad +2, plucks -2)" if dk else "", k, n])
	var tr: AudioStream = mu._stream("trail_G_1")
	ok(tr is AudioStreamSynchronized and tr.stream_count == 3 and absf(tr.get_sync_stream(0).get_length() - tr.get_sync_stream(1).get_length()) < 0.01 and absf(tr.get_sync_stream(0).get_length() - tr.get_sync_stream(2).get_length()) < 0.01, "music: trail fragments play as synchronized pad + plucks + accents stems")
	# b40 score: A (porch) on the trail / title, C (keys) downtown / menus, soft versions at night and in wet weather
	var played: Array = []
	var turn: Array = ["porch_day"]
	for n in 6:
		turn.append(MU.score_next("porch_day", turn[-1], ["a", "b", "c"], played))
		played.erase(turn[-1])
		played.append(turn[-1])
	ok(turn == ["porch_day", "a", "b", "c", "porch_day", "a", "b"], "score companions take turns with the theme: %s" % [turn])
	var kin_all: Array = ["porch_day", "porch_soft", "keys_day"].reduce(func(a, t): return a + MU.score_kin(t, 7.0, "winter"), [])
	ok(["trail_a", "trail_b", "winter", "quiet", "downtown"].all(func(t): return t in kin_all and MU.SCORE_DB.has(t)), "every companion has its file, level and place: %s" % [kin_all])
	ok(MU.score_next("keys_soft", "keys_soft", MU.score_kin("keys_soft", 23.0), []) == "river_windows", "downtown after dark takes turns with Windows on the Reedy")
	ok(MU.score_next("keys_soft", "keys_soft", [], []) == "keys_soft", "a theme without companions goes on")
	var sc_ok: bool = MU.score_track("trail", 12.0) == "porch_day" and MU.score_track("park", 23.0) == "porch_soft" and MU.score_track("downtown", 14.0) == "keys_day" \
		and MU.score_track("downtown", 14.0, "rain") == "keys_soft" and MU.score_track("downtown", 14.0, "", true) == "porch_day" and MU.score_track("trail", 2.0, "", false, true) == "keys_day"
	var sc_files := ["porch_day", "porch_soft", "keys_day", "keys_soft"].filter(func(t):
		var sst = load(MU.SCORE_DIR + t + ".ogg") if ResourceLoader.exists(MU.SCORE_DIR + t + ".ogg") else null
		return sst is AudioStreamOggVorbis and sst.get_length() > 120.0)
	ok(sc_ok and sc_files.size() == 4, "music: b40 score tracks by place / hour / weather / title / menu; 4 loops over 2 min load (%s)" % [sc_files])
	ok(MU.dawn(6.5) and not MU.dawn(5.0) and not MU.dawn(12.0) and not MU.dawn(19.0), "music: dawn accents 05:30-08:30 only")
	ok(MU.mood_for("downtown", 14.0, true) == "downtown" and MU.key_for("downtown", "fall", true) == "D", "music: festival on Main St -> brighter downtown mood in D")
	ok(MU.place_of({"downtown_m": 0.0}) == "downtown" and MU.place_of({"elev_m": 500.0}) == "mountain" and MU.place_of({"falls_m": 50.0}) == "water" and MU.place_of({"park": true}) == "park" and MU.place_of({}) == "trail", "music: place_of downtown / mountain / water / park / trail")
	var r := RandomNumberGenerator.new()
	r.seed = 7
	var gaps := []
	for i in 1000:
		gaps.append(MU.next_gap(r))
	ok(gaps.min() >= 30.0 and gaps.max() <= 120.0 and gaps.max() - gaps.min() > 80.0, "music: 1000 silence gaps in %.1f .. %.1f s" % [gaps.min(), gaps.max()])
	# the pool, read from the manifest: every set, fragments per set and key, tempo and length ranges
	var per := {}
	var bad_rng := []
	for n in frags:
		var e: Dictionary = mu.man[n]
		var sk := "%s_%s" % [e.mood, e.key]
		per[sk] = per.get(sk, 0) + 1
		if e.bpm < 58 or e.bpm > 84 or e.secs < 40.0 or e.secs > 110.0 or not e.has("lead") or not e.has("prog"):
			bad_rng.append(n)
	var sets := {}
	for sk in per:
		sets[sk.rsplit("_", true, 1)[0]] = true
	var legacy_ok := ["trail", "downtown", "night"].all(func(md): return ["D", "G", "Am"].all(func(k): return per.get("%s_%s" % [md, k], 0) >= 12))
	ok(frags.size() >= 120 and sets.size() == 8 and legacy_ok and bad_rng.is_empty(), "music: pool %d fragments in %d sets %s, >= 12 per trail / downtown / night key, all 58-84 bpm and 40-110 s with lead + prog (off: %s)" % [frags.size(), sets.size(), sets.keys(), bad_rng])
	# rotation as music.gd runs it: 12-fragment memory, and consecutive fragments never share lead or progression
	var hist := []
	var recent := []
	var prev := ""
	var clash := 0
	var either := 0
	for i in 60:
		var nx: String = MU.pick(mu.man, "trail", "G", prev, r, recent, mu.man.get(prev, {}))
		if prev != "":
			clash += int(mu.man[nx].lead == mu.man[prev].lead and mu.man[nx].prog == mu.man[prev].prog)
			either += int(mu.man[nx].lead == mu.man[prev].lead or mu.man[nx].prog == mu.man[prev].prog)
		hist.append(nx)
		recent.append(nx)
		if recent.size() > MU.RECENT:
			recent.pop_front()
		prev = nx
	var repeats := 0
	for i in hist.size():
		for j in range(maxi(0, i - MU.RECENT + 1), i):  # any RECENT picks in a row are all different
			repeats += int(hist[i] == hist[j])
	var seen := {}
	for n in hist:
		seen[n] = true
	ok(repeats == 0 and clash == 0 and either <= 6 and seen.size() == per.get("trail_G", 0), "music: 60 picks over all %d trail_G fragments, any %d in a row all different, never lead + progression back to back (%d shared one of them)" % [seen.size(), MU.RECENT, either])
	var sf := [["trail", "trail", 14.0, "clear", "fall", false, "trail"], ["trail", "trail", 6.5, "clear", "spring", false, "dawn"], ["trail", "park", 14.0, "rain", "summer", false, "rain"],
		["night", "downtown", 23.0, "clear", "fall", false, "night_city"], ["night", "trail", 23.0, "rain", "fall", false, "night"], ["downtown", "downtown", 14.0, "clear", "fall", true, "festival"],
		["trail", "mountain", 14.0, "clear", "winter", false, "winter"], ["downtown", "downtown", 14.0, "overcast", "fall", false, "rain"]]
	ok(sf.all(func(c): return MU.set_for(c[0], c[1], c[2], c[3], c[4], c[5]) == c[6] and MU.has_set(mu.man, c[6], MU.key_for(c[1], c[4], c[5]))),
		"music: sets by place / hour / weather / season: trail, dawn, rain, night_city, night, festival, winter all present in their keys")
	_smoke_setup(A)

# Runtime smoke: a stand-in main (me(), env, lm, wj, save, content, World) around the real player.gd and
# env.gd, then a few frames: pedal loop + deck surface from the raycast, tunnel send, coin/photo/bus door
# events, bus engine, and the noon bells.
var A: Node
var M: Node3D
var P: Node3D
var frame := 0
var waited := 0

func _mock(src: String, base := "Node3D") -> Node:
	var g := GDScript.new()
	g.source_code = "extends %s\n%s" % [base, src]
	g.reload()
	return g.new()

func _smoke_setup(a: Node):
	A = a
	M = _mock("var detail_radius_m := 160.0\nvar env\nvar content\nvar p\nvar lm := {}\nvar wj := {}\nvar save := {\"bucks\": 20, \"done\": [], \"found\": []}\nfunc me(): return p\nfunc ground(c, _under = false, _lift = true, _near_y = NAN): return Vector3(c.x, 0, c.y)")
	var W := _mock("var landmarks := {}\nvar jets := []\nvar market_tents := []\nvar seg_grid := {}\nvar terrain = null")  # terrain: interact/explore.gd binds only to a built world
	W.name = "World"
	M.add_child(W)
	var tunnel := Node3D.new()
	tunnel.name = "springer_street_tunnel"
	tunnel.position = Vector3(500, 0, 500)
	W.add_child(tunnel)
	W.landmarks = {"springer_street_tunnel": tunnel}
	var deck := StaticBody3D.new()
	deck.name = "unity_deck"
	var cs := CollisionShape3D.new()
	cs.shape = BoxShape3D.new()
	cs.shape.size = Vector3(4, 0.2, 4)
	deck.add_child(cs)
	deck.position = Vector3(500, -0.1, 500)
	W.add_child(deck)
	M.lm = {"reedy_river_falls": Vector3(21, 0, 116), "furman_bell_tower": Vector3(510, 0, 510)}
	M.wj = {"river": [[[0, 0], [100, 0]]], "buildings": [], "trail": [], "sidewalks": [], "roads": [], "parks": []}  # other autoloads (Crowd) read these too
	M.content = _mock("var photos := 0\nvar hammock := {}\nvar buses := []\nvar talk := Control.new()\nfunc _ready(): add_child(talk); talk.hide()", "Node")
	M.add_child(M.content)
	var bus := Node3D.new()
	bus.position = Vector3(520, 0, 500)
	W.add_child(bus)
	M.content.buses = [{"node": bus, "pause": 0.0}]
	root.add_child(M)
	current_scene = M
	M.env = load("res://world/env.gd").new()
	M.add_child(M.env)
	M.env.set_season("fall")
	M.env.set_hour(11.95)
	M.env.frozen = true
	P = load("res://player/player.gd").new()
	P.name = "1"
	P.position = Vector3(500, 0, 500)
	M.add_child(P)
	P.set_physics_process(false)
	P.parked = false
	P.mode = "bike"
	M.p = P

func _process(_dt: float) -> bool:
	if pending:
		pending = false
		_checks()
		return false
	if A == null:
		print("audio: %s" % ("PASS" if bad == 0 else "%d FAILED" % bad))
		quit(1 if bad else 0)
		return false
	frame += 1
	# Audio listens for the bells four times a second, by the clock. Frames can pass faster than that: wait until it has
	# heard 11:57 before noon comes, and then until it has noticed noon and the bus at the kerb.
	if waited < 900 and (frame == 30 and not A._last.has("hour") or frame == 60 and not ("church_bell_noon" in A.played and "bus_door" in A.played)):
		waited += 1
		frame -= 1
	if frame == 1:
		A._recent.clear()  # the static tests above played church_bell_noon/bus_door; cooldowns must not block the runtime run
	P.velocity = Vector3(0, -2, 0)
	P.move_and_slide()
	P.speed = 7.0
	P.throttle = 1.0
	if frame == 20:
		A.music.gap_left = 0.0  # start a phrase now
	if frame == 45:
		M.content.hammock = {"cloth": true}
	if frame == 28:
		var roll: Node = M.content.buses[0].node.get_node_or_null("audio_roll")
		ok(roll != null and roll.playing and roll.stream.resource_path.get_file() == "bus_roll_loop.ogg", "runtime: soft roll on the moving bus 20 m away (no engine)")
	if frame == 30:
		if A.music.SCORE_B40:  # b40: the long "Front Porch" loop on the trail at noon
			ok(A.music.score_on and A.music.players[A.music.cur].playing and A.music.mood == "porch_day", "runtime: b40 score %s playing (noon, fall, trail)" % A.music.mood)
		else:
			ok(A.music.players[A.music.cur].playing and A.music.last.begins_with("trail_G_"), "runtime: music phrase %s playing (noon, fall, trail)" % A.music.last)
		M.save = {"bucks": 45, "done": [], "found": []}
		M.content.photos = 1
		M.content.buses[0].pause = 5.0
		M.env.set_hour(12.02)
	if frame < 60:
		return false
	var pedal: AudioStreamPlayer = A.loops.chain_pedal_loop
	ok(A.surface == "boards" and pedal.playing and pedal.volume_db > -60.0 and absf(pedal.pitch_scale - 71.4 / 80.0) < 0.02, "runtime: surface %s, chain_pedal_loop playing=%s %.0f dB pitch %.2f" % [A.surface, pedal.playing, pedal.volume_db, pedal.pitch_scale])
	ok(not A.loops.freehub_click_loop.playing and pedal.playing, "runtime: pedalling -> no freehub clicks (playing: %s)" % [A.loops.keys().filter(func(k): return A.loops[k].playing)])
	var coast: Dictionary = A.rider_state({"mode": "bike", "speed": 6.0, "top": 9.0, "throttle": 0.0, "sprinting": false, "stamina": 1.0, "floor": true, "surface": "grass"})
	ok(coast.freehub and not coast.pedal and coast.tire == "tire_grass", "coasting on grass -> freehub + tire_grass, no pedal")
	A._recent.erase("bicycle_bell")
	var r1: bool = A.ring_bell(P)
	var bl: Node = A._pool2d.filter(func(q): return q.playing and q.stream and q.stream.resource_path.get_file() == "bicycle_bell.ogg").front() if r1 else null
	var r2: bool = A.ring_bell(P)
	A._now += 0.45
	var r3: bool = A.ring_bell(P)
	P.mode = "walk"
	var r4: bool = A.ring_bell(P)
	P.mode = "bike"
	ok(r1 and bl != null and is_equal_approx(bl.pitch_scale, 1.0) and not r2 and r3 and not r4 and InputMap.has_action("bell"),
		"player bell (\"bell\" action): rings at pitch 1.0, 0.4 s cooldown (again at once: %s, after 0.45 s: %s), not on foot: %s" % [r2, r3, r4])
	ok(A.reverb and str(AudioServer.get_bus_send(AudioServer.get_bus_index("Vehicle"))) == "Tunnel", "runtime: in the tunnel -> Vehicle sends to Tunnel")
	var eng: Node = M.content.buses[0].node.get_node_or_null("audio_roll")
	ok(eng != null and eng.volume_db < -40.0, "runtime: bus stopped at the kerb -> roll fading (%.0f dB), no idling engine" % (eng.volume_db if eng else 0.0))
	for e in ["coin_pickup", "photo_shutter", "bus_door", "church_bell_noon"]:
		ok(e in A.played, "runtime: event %s" % e)
	var on: Array = A.beds.keys().filter(func(k): return A.beds[k].playing)
	ok("wind_light" in on and "leaves_rustle_fall" in on and "crickets_night" not in on and on.size() <= A.MAX_BEDS, "runtime: beds playing at noon in fall: %s" % ", ".join(on))
	ok(A.water_db <= -60.0 and AudioServer.get_bus_volume_db(AudioServer.get_bus_index("Water")) <= -60.0, "runtime: 600 m from the falls and river -> Water bus %.0f dB" % A.water_db)
	var vc: Dictionary = A.voices()
	var dup := {}
	for k in A.beds:
		if A.beds[k].playing:
			dup[A.beds[k].stream] = dup.get(A.beds[k].stream, 0) + 1
	ok(vc.total <= A.MAX_VOICES and dup.values().all(func(c): return c == 1), "runtime: %d voices playing (beds %d, loops %d, points %d, events %d; max %d), no bed twice" % [vc.total, vc.beds, vc.loops, vc.points, vc.events, A.MAX_VOICES])
	ok(A.music.resting and A.music.want == [0.0, 0.0] and A.music.duck_db < 0.0, "runtime: hammock -> music fading to silence (want %s), ducked %.1f dB for the coin" % [A.music.want, A.music.duck_db])
	print("played: ", A.played)
	print("audio: %s" % ("PASS" if bad == 0 else "%d FAILED" % bad))
	current_scene = null
	M.queue_free()
	A = null
	quit(1 if bad else 0)
	return false
