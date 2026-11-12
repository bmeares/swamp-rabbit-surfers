extends SceneTree
# b93 Party fun pass cues (tools/audio/build_party_b93.py): every name is registered, every
# variant resolves to an imported non-looping stream with measured manifest levels, rapid cues
# respect their cooldown / cross-pool voice caps, and round-state stings outrank a hit volley.
# Run: tools/run_check.sh check_b93_party_audio
const CUES := ["party_comic_bonk","party_comic_pow","party_comic_bop","party_explosion","party_turret_fire",
	"party_turret_overheat","party_knockdown","party_zap","party_powerup","party_drift","party_drift_boost",
	"party_final_lap","party_fort_down","party_overtime",
	"party_duck_squeak","party_duck_quack","party_duck_splash","party_falls_roar","party_duck_fanfare"]
const EXPECTED_VARIANTS := {"party_comic_bonk":3,"party_comic_pow":3,"party_comic_bop":3,"party_explosion":2,
	"party_turret_fire":4,"party_drift":3,"party_duck_squeak":3,"party_duck_splash":2}
# Seconds: the brief's length bounds per cue (max), all one-shots.
const MAX_SECS := {"party_comic_bonk":.45,"party_comic_pow":.45,"party_comic_bop":.45,"party_explosion":1.0,
	"party_turret_fire":.17,"party_turret_overheat":1.1,"party_knockdown":.7,"party_zap":.4,"party_powerup":.85,
	"party_drift":.4,"party_drift_boost":.65,"party_final_lap":1.3,"party_fort_down":1.8,"party_overtime":1.35,
	"party_duck_squeak":.35,"party_duck_quack":.32,"party_duck_splash":.62,"party_falls_roar":2.25,"party_duck_fanfare":2.0}
var checks := 0
var failures := 0
var audio: Node
var started_at := {}  # voice -> virtual start time (Audio processing is disabled; time is simulated)

func ok(on: bool, detail: String):
	checks += 1
	if not on: failures += 1
	print("B93_PARTY_AUDIO ", "PASS " if on else "FAIL ", detail)

func _initialize(): call_deferred("run")

func files_of(cue: String) -> Array:
	var names: Array = [cue]
	for i in int(audio.VARIANTS.get(cue, 0)): names.append("%s_%d" % [cue, i + 1])
	return names

func stop_all():
	for voice in audio._pool2d + audio._pool3d: voice.stop()
	audio._recent.clear()

func fire(cue: String, at = null) -> Node:
	var voice: Node = audio.play_event(cue, at)
	if voice: started_at[voice] = audio._now
	return voice

func advance(dt: float):
	audio._now += dt
	for voice in audio._pool2d + audio._pool3d:
		if voice.playing and voice.stream and audio._now - float(started_at.get(voice, -1e9)) >= voice.stream.get_length():
			voice.stop()

func active(cue: String) -> int:
	var n := 0
	for voice in audio._pool2d + audio._pool3d:
		if voice.playing and voice.get_meta("event_name", "") == cue: n += 1
	return n

func check_assets():
	for cue in CUES:
		ok(cue in audio.EVENTS, "registered in Audio.EVENTS: " + cue)
		ok(int(audio.VARIANTS.get(cue, 1)) == int(EXPECTED_VARIANTS.get(cue, 1)), "variant count: " + cue)
		ok(audio.EVENT_VOICE_LIMITS.has(cue), "cross-pool voice limit set: " + cue)
		for n in files_of(cue):
			var s: AudioStream = audio.stream(n)
			var row: Dictionary = audio.man.get(n, {})
			ok(s is AudioStreamOggVorbis and not s.loop and s.get_length() > .15 and s.get_length() <= MAX_SECS[cue],
				"imported one-shot %s %.3f s" % [n, s.get_length() if s else -1.0])
			ok(row.has("gain_db") and float(row.get("tp", 0)) < -6.0 and float(row.get("lufs", 0)) <= -21.0
				and float(row.get("lufs", -99)) >= -31.0, "manifest levels in Party range: %s %s LUFS %s dBTP" % [n, row.get("lufs"), row.get("tp")])
		ok(n_in_all_streams(cue), "all_streams lists every playable file: " + cue)

func n_in_all_streams(cue: String) -> bool:
	var all: Array = audio.all_streams()
	var names := files_of(cue)
	if audio.VARIANTS.has(cue): names.pop_front()
	return names.all(func(n): return n in all)

func check_playback():
	stop_all()
	for cue in CUES:
		audio._recent.clear()
		var voice: Node = audio.play_event(cue, Vector3.ZERO)
		ok(voice != null and voice.bus == "SFX" and voice.volume_db <= 0.0, "plays positionally on SFX: " + cue)
		if voice: voice.stop()
	# Variants: over many plays every variant file is picked.
	for cue in EXPECTED_VARIANTS:
		var seen := {}
		for i in 60:
			audio._recent.clear(); stop_all()
			audio.play_event(cue)
			seen[audio.played.back()] = true
		ok(seen.size() == int(EXPECTED_VARIANTS[cue]), "all %d variants heard: %s" % [EXPECTED_VARIANTS[cue], cue])
	stop_all()

func check_rapid_fire():
	# A turret at ~7 shots/s (two turrets interleaved: 14/s) stays a rattle: never more than two voices.
	stop_all()
	var started := 0
	var bounded := true
	for step in 28:
		advance(1.0 / 14.0)
		if fire("party_turret_fire", Vector3(step % 2, 0, 0)) != null: started += 1
		bounded = bounded and active("party_turret_fire") <= 3
	ok(bounded, "turret fire never exceeds three simultaneous voices")
	ok(started == 28, "rapid fire stays audible as a rattle (%d of 28 shots started)" % started)
	stop_all()
	ok(fire("party_turret_fire") != null and fire("party_turret_fire") == null, "cooldown drops a same-instant duplicate")
	# Six players bonking at once: at most three comic voices, and a final-lap sting still lands.
	stop_all()
	for seat in 6:
		fire("party_comic_bonk", Vector3(seat, 0, 0)); advance(.06)
	ok(active("party_comic_bonk") <= 3, "six simultaneous bonks capped at three voices")
	for voice in audio._pool2d:
		fire("party_comic_pow"); fire("party_comic_bop"); advance(.06)
	ok(fire("party_final_lap") != null, "final lap sting outranks a full pool of comic hits")
	ok(audio.event_priority("party_fort_down") > audio.event_priority("party_comic_pow")
		and audio.event_priority("party_explosion") > audio.event_priority("party_turret_fire"), "priority tiers")
	stop_all()
	# Drift retriggered every 0.3 s for 3 s: every retrigger starts and at most two scrubs overlap.
	var drift_ok := true
	for step in 10:
		advance(.3)
		drift_ok = drift_ok and fire("party_drift") != null and active("party_drift") <= 2
	ok(drift_ok, "drift retriggers every 0.3 s with at most two overlapping voices")
	stop_all()
	check_duck_derby()

func check_duck_derby():
	# Six ducks squeaking and splashing at once stay at three voices each; the falls roar and winner's
	# fanfare never double up and still land over a full pool of squeaks.
	stop_all()
	for seat in 6:
		fire("party_duck_squeak", Vector3(seat, 0, 0)); fire("party_duck_splash", Vector3(seat, 0, 1)); advance(.07)
	ok(active("party_duck_squeak") <= 3 and active("party_duck_splash") <= 3, "six ducks capped at three squeaks and three splashes")
	stop_all()
	ok(fire("party_duck_squeak") != null and fire("party_duck_squeak") == null, "squeak cooldown drops a same-instant duplicate")
	advance(.07)
	ok(fire("party_duck_squeak") != null, "squeak retriggers after its 0.06 s cooldown")
	stop_all()
	for voice in audio._pool2d:
		fire("party_duck_squeak"); fire("party_duck_quack"); advance(.07)
	ok(fire("party_falls_roar") != null and active("party_falls_roar") == 1, "falls roar outranks a full pool of squeaks")
	advance(.1)
	ok(fire("party_falls_roar") == null, "falls roar never doubles up")
	ok(fire("party_duck_fanfare") != null, "duck fanfare lands over the roar and squeaks")
	ok(audio.event_priority("party_duck_fanfare") > audio.event_priority("party_duck_squeak")
		and audio.event_priority("party_falls_roar") > audio.event_priority("party_duck_splash"), "duck priority tiers")
	stop_all()

func run():
	for child in root.get_children(): child.process_mode = Node.PROCESS_MODE_DISABLED
	audio = root.get_node("Audio")
	check_assets()
	check_playback()
	check_rapid_fire()
	for voice in audio._pool2d + audio._pool3d: voice.stop(); voice.stream = null
	await create_timer(.1).timeout
	print("B93_PARTY_AUDIO_RESULT ", checks - failures, "/", checks)
	quit(int(failures > 0))
