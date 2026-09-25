# Audio: the bus layout (Master > Ambience, SFX, Vehicle, UI, Music + a reverb "Tunnel" bus) is the project
# default and loads; the Audio autoload is registered; every stream audio.gd references exists, loads and
# loops where it should; the ambience mix picks the expected beds for five time/season cases plus falls,
# downtown and Paris Mountain places; the rider state machine picks tire_boards on a "bridge"/"deck" node,
# breath_hard when sprinting, pedal/freehub/footsteps by mode; the Tunnel send switches; volume settings
# round-trip through user://settings.json without dropping other fields; music: fragments load, mood/key per
# place, time and season, festival, dawn accents stem, silence gaps 20-90 s; then a runtime smoke run (incl. a phrase + hammock).
# Needs imported audio (tools/check_assets.sh imports; alone: godot --headless --path game --import).
# Run: godot --headless --path game -s ../tools/check_audio.gd
extends SceneTree

var bad := 0

func ok(cond: bool, text: String):
	print(("ok   " if cond else "FAIL ") + text)
	bad += int(not cond)

func _initialize():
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
	ok(looped == A.BEDS.size() + A.LOOPS.size(), "every bed and loop has loop on")

	var away := {"falls_m": 5000.0, "river_m": 5000.0, "downtown_m": 5000.0, "elev_m": 300.0}
	var cases := [[6.5, "spring", ["birds_dawn"], ["cicadas_summer_evening", "crickets_night", "spring_peepers_night"]],
		[14.0, "summer", ["birds_day", "wind_light"], ["birds_dawn", "cicadas_summer_evening", "crickets_night"]],
		[19.5, "summer", ["cicadas_summer_evening"], ["birds_dawn", "spring_peepers_night", "leaves_rustle_fall"]],
		[23.0, "fall", ["crickets_night"], ["cicadas_summer_evening", "spring_peepers_night", "birds_dawn", "birds_day"]],
		[23.0, "spring", ["spring_peepers_night"], ["cicadas_summer_evening", "birds_dawn", "birds_day", "leaves_rustle_fall"]]]
	for c in cases:
		var m: Dictionary = A.mix(c[0], c[1], away)
		var on := m.keys().filter(func(k): return m[k] > 0.01)
		on.sort_custom(func(a, b): return m[a] > m[b])
		ok(c[2].all(func(k): return m[k] >= 0.5) and c[3].all(func(k): return m[k] == 0.0),
			"%05.2f %-6s -> %s" % [c[0], c[1], ", ".join(on.map(func(k): return "%s %.2f" % [k, m[k]]))])
	var falls: Dictionary = A.mix(14.0, "fall", {"falls_m": 20.0, "river_m": 5.0, "downtown_m": 0.0, "elev_m": 280.0})
	ok(falls.river_falls_near > 0.9 and falls.river_reach < 0.2 and falls.city_hum_day == 1.0 and falls.wind_mountain == 0.0, "Falls Park at 14:00: falls_near %.2f far %.2f reach %.2f city_day %.2f" % [falls.river_falls_near, falls.river_falls_far, falls.river_reach, falls.city_hum_day])
	var ball: Dictionary = A.mix(20.0, "summer", {"falls_m": 900.0, "river_m": 500.0, "downtown_m": 0.0, "elev_m": 280.0, "fluor_m": 90.0, "ballgame": true})
	var noball: Dictionary = A.mix(20.0, "fall", {"falls_m": 900.0, "river_m": 500.0, "downtown_m": 0.0, "elev_m": 280.0, "fluor_m": 90.0, "ballgame": false})
	ok(ball.crowd_stadium > 0.9 and noball.crowd_stadium == 0.0, "Fluor Field 90 m, game night: crowd_stadium %.2f; no game: %.2f" % [ball.crowd_stadium, noball.crowd_stadium])
	var fw: Node = A.play_event("fireworks_burst", Vector3(0, 30, 0))
	ok(fw is AudioStreamPlayer3D and fw.stream.resource_path.get_file().begins_with("fireworks_burst_") and fw.max_distance >= 3000.0, "fireworks_burst at a position -> %s, heard to %.0f m" % [fw.stream.resource_path.get_file() if fw else "-", fw.max_distance if fw else 0.0])
	if fw:
		fw.free()
	var th: Node = A.play_event("thunder_distant")
	ok(th is AudioStreamPlayer and th.stream.resource_path.get_file().begins_with("thunder_distant_") and th.stream.get_length() >= 4.0, "thunder_distant (non-positional) -> %s, %.1f s" % [th.stream.resource_path.get_file() if th else "-", th.stream.get_length() if th else 0.0])
	if th:
		th.free()
	for e in ["horn", "trolley_bell"]:
		var h: Node = A.play_event(e, Vector3(5, 1, 5))
		ok(h is AudioStreamPlayer3D and h.stream.resource_path.get_file().begins_with(e + "_"), "%s (positional) -> %s" % [e, h.stream.resource_path.get_file() if h else "-"])
		if h:
			h.free()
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
	ok(st.breath == "breath_hard_loop" and st.step == "grass" and st.tire == "", "walk sprint -> %s %.1f dB, steps %s" % [st.breath, st.breath_db, st.step])
	var calm: Dictionary = A.rider_state(base.merged({"mode": "walk", "speed": 1.5}, true))
	ok(calm.breath == "" and calm.step == "asphalt", "walk slow -> no breath, steps %s" % calm.step)
	var tired: Dictionary = A.rider_state(base.merged({"mode": "walk", "speed": 5.0, "stamina": 0.1}, true))
	ok(tired.breath == "breath_hard_loop" and tired.breath_db > st.breath_db - 2.0, "stamina 0.1 -> %s %.1f dB" % [tired.breath, tired.breath_db])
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
	ok(sl.get_child_count() == 12, "6 volume sliders")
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
	ok(MU.dawn(6.5) and not MU.dawn(5.0) and not MU.dawn(12.0) and not MU.dawn(19.0), "music: dawn accents 05:30-08:30 only")
	ok(MU.mood_for("downtown", 14.0, true) == "downtown" and MU.key_for("downtown", "fall", true) == "D", "music: festival on Main St -> brighter downtown mood in D")
	ok(MU.place_of({"downtown_m": 0.0}) == "downtown" and MU.place_of({"elev_m": 500.0}) == "mountain" and MU.place_of({"falls_m": 50.0}) == "water" and MU.place_of({"park": true}) == "park" and MU.place_of({}) == "trail", "music: place_of downtown / mountain / water / park / trail")
	var r := RandomNumberGenerator.new()
	r.seed = 7
	var gaps := []
	for i in 1000:
		gaps.append(MU.next_gap(r))
	ok(gaps.min() >= 20.0 and gaps.max() <= 90.0 and gaps.max() - gaps.min() > 60.0, "music: 1000 silence gaps in %.1f .. %.1f s" % [gaps.min(), gaps.max()])
	var seen := {}
	var prev := ""
	for i in 50:
		prev = MU.pick(mu.man, "trail", "G", prev, r)
		seen[prev] = true
	ok(seen.size() == 4, "music: picks rotate over all 4 trail_G fragments, never the same twice in a row")
	_smoke_setup(A)

# Runtime smoke: a stand-in main (me(), env, lm, wj, save, content, World) around the real player.gd and
# env.gd, then a few frames: pedal loop + deck surface from the raycast, tunnel send, coin/photo/bus door
# events, bus engine, and the noon bells.
var A: Node
var M: Node3D
var P: Node3D
var frame := 0

func _mock(src: String, base := "Node3D") -> Node:
	var g := GDScript.new()
	g.source_code = "extends %s\n%s" % [base, src]
	g.reload()
	return g.new()

func _smoke_setup(a: Node):
	A = a
	M = _mock("var env\nvar content\nvar p\nvar lm := {}\nvar wj := {}\nvar save := {\"bucks\": 20, \"done\": [], \"found\": []}\nfunc me(): return p\nfunc ground(c, _under = false): return Vector3(c.x, 0, c.y)")
	var W := _mock("var landmarks := {}\nvar jets := []\nvar market_tents := []\nvar seg_grid := {}")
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
	M.content = _mock("var photos := 0\nvar hammock := {}\nvar buses := []", "Node")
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
	P.parked = true
	P.mode = "bike"
	M.p = P

func _process(_dt: float) -> bool:
	if A == null:
		return true
	frame += 1
	P.speed = 7.0
	P.throttle = 1.0
	if frame == 20:
		A.music.gap_left = 0.0  # start a phrase now
	if frame == 45:
		M.content.hammock = {"cloth": true}
	if frame == 30:
		ok(A.music.players[A.music.cur].playing and A.music.last.begins_with("trail_G_"), "runtime: music phrase %s playing (noon, fall, trail)" % A.music.last)
		M.save = {"bucks": 45, "done": [], "found": []}
		M.content.photos = 1
		M.content.buses[0].pause = 5.0
		M.env.set_hour(12.02)
	if frame < 60:
		return false
	var pedal: AudioStreamPlayer = A.loops.chain_pedal_loop
	ok(A.surface == "boards" and pedal.playing and pedal.volume_db > -60.0 and absf(pedal.pitch_scale - 71.4 / 80.0) < 0.02, "runtime: surface %s, chain_pedal_loop playing=%s %.0f dB pitch %.2f" % [A.surface, pedal.playing, pedal.volume_db, pedal.pitch_scale])
	ok(A.reverb and str(AudioServer.get_bus_send(AudioServer.get_bus_index("Vehicle"))) == "Tunnel", "runtime: in the tunnel -> Vehicle sends to Tunnel")
	var eng: Node = M.content.buses[0].node.get_node_or_null("audio_bus_engine")
	ok(eng != null and eng.playing, "runtime: bus engine playing on the bus")
	var cr := root.get_node_or_null("Crowd")
	var tr = cr.get("trolley") if cr else null
	if tr and tr.get("t") is Dictionary and tr.t.get("node") is Node3D:
		var te: Node = tr.t.node.get_node_or_null("audio_bus_engine")
		ok(te != null and te.playing, "runtime: engine loop on the Crowd trolley")
	else:
		print("skip runtime trolley: Crowd.trolley.t has no node in the stand-in world")
	for e in ["coin_pickup", "photo_shutter", "bus_door", "church_bell_noon"]:
		ok(e in A.played, "runtime: event %s" % e)
	var on: Array = A.beds.keys().filter(func(k): return A.beds[k].playing)
	ok("birds_day" in on and "leaves_rustle_fall" in on and "crickets_night" not in on, "runtime: beds playing at noon in fall: %s" % ", ".join(on))
	ok(A.music.resting and A.music.want == [0.0, 0.0] and A.music.duck_db < 0.0, "runtime: hammock -> music fading to silence (want %s), ducked %.1f dB for the coin" % [A.music.want, A.music.duck_db])
	print("played: ", A.played)
	print("audio: %s" % ("PASS" if bad == 0 else "%d FAILED" % bad))
	current_scene = null
	M.queue_free()
	A = null
	quit(1 if bad else 0)
	return false
