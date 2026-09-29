# Generative ambient score on the Music bus (child "Music" of the Audio autoload). Plays one fragment from
# tools/audio/music_synth.py (music/manifest.json, 156 fragments in 8 sets) at a time, picked by place, hour,
# weather (Weather autoload) and season, then 30-120 s of silence; a change of set or key mid-phrase
# crossfades over 4 s to a fragment of the new one. Every fragment ends on its tonic, so any can follow any
# other of the same set and key. Rotation (pick): the last 12 fragments are not picked again (about 25-30
# minutes of play), and the next fragment changes lead instrument and progression from the previous one
# (never keeps both).
# Sets: mood_for() gives the base mood (trail / downtown / night) and set_for() refines it: festival (on Main
# St), night_city (downtown at night), rain (rain, storm or overcast skies), dawn (trail 05:30-08:30), winter
# (trail in winter); a set with no fragment in the current key falls back to the base mood.
# Ducks under dialogue and fanfares, swells a little at the title screen and after a park discovery, goes
# silent in a hammock. Downtown mood only inside the downtown outline; trail at dusk (18:00-21:30) plays
# the same fragments with the pad stem +2 dB and plucks -2 dB; trail at dawn (05:30-08:30) unmutes the third
# stem, glockenspiel or ukulele accents. Voices are sampled acoustic instruments (tools/audio/sampler.py). Hooks for other scripts: `Audio.music.festival`
# (festival set in D: ukulele + light cajon, inside downtown or on Main St; brushes over downtown if it has none) and `Audio.music.december` (music-box motif for the December lights).
extends Node

const DIR := "res://assets/v2/audio/music/"
const GAP := Vector2(30.0, 120.0)
const RECENT := 12            # fragments remembered (never repeated while remembered)
const XFADE := 4.0
# in-game level = file loudness + BASE_DB: trail -20.5 LUFS, downtown -20, night -28.5, dawn -23, rain -24,
# night_city -26, festival -21, winter -24, music box -20.5
const BASE_DB := {"trail": -7.0, "downtown": -9.0, "night": -4.0, "music_box": -6.0, "dawn": -6.0, "rain": -6.0, "night_city": -5.0,
	"festival": -7.0, "winter": -6.0}
const WET := ["rain", "storm", "overcast"]  # Weather.state values that bring the rain set
const KEY := {"spring": "D", "summer": "G", "fall": "G", "winter": "Am"}
const FANFARE := {"quest_complete": -12.0, "park_discovered": -10.0, "coin_pickup": -6.0, "church_bell_noon": -10.0}  # event -> duck dB

var festival := false
var december := false
var resting := false          # hammock: ambience only
var man := {}                 # fragment name -> {mood, key, bpm, bars, secs}
var players: Array[AudioStreamPlayer] = []
var gain := [0.0, 0.0]        # linear, per player
var want := [0.0, 0.0]
var cur := 0                  # index of the phrase player
var mood := ""
var key := ""
var last := ""                # last fragment name
var recent: Array = []        # the last RECENT fragment names, oldest first
var gap_left := 6.0           # first phrase shortly after start
var duck_db := 0.0
var _duck_until := 0.0
var _duck_to := 0.0
var _swell_until := 0.0
var _t := 1.0
var brushes: AudioStreamPlayer
var rng := RandomNumberGenerator.new()

func _init():
	var f := DIR + "manifest.json"
	var j = JSON.parse_string(FileAccess.get_file_as_string(f)) if FileAccess.file_exists(f) else null
	man = j if j is Dictionary else {}
	# a pack without part of the pool (the Android export drops fragments 7-12 of each set: export_presets.cfg): the
	# manifest keeps only the fragments whose file is there
	for n in man.keys():
		var probe: String = n + "_" + str(man[n].stems[0]) if man[n] is Dictionary and man[n].has("stems") else n
		if not ResourceLoader.exists(DIR + probe + ".ogg"):
			man.erase(n)

func _ready():
	rng.randomize()
	for i in 2:
		var p := AudioStreamPlayer.new()
		p.bus = "Music"
		p.volume_db = -80.0
		add_child(p)
		players.append(p)
	brushes = AudioStreamPlayer.new()
	brushes.bus = "Music"
	brushes.stream = _stream("layer_brushes", true)
	brushes.volume_db = -80.0
	add_child(brushes)

func _stream(n: String, loop := false) -> AudioStream:
	if man.get(n, {}).has("stems"):  # trail: pad + plucks stems on one timeline (index 0 = pad)
		var sy := AudioStreamSynchronized.new()
		sy.stream_count = man[n].stems.size()
		for i in sy.stream_count:
			var st := _stream("%s_%s" % [n, man[n].stems[i]])
			if st == null:
				return null
			sy.set_sync_stream(i, st)
		if sy.stream_count > 2:  # accents stem: heard only at dawn
			sy.set_sync_stream_volume(2, 0.0 if _dawn else -80.0)
		return sy
	var s: AudioStream = load(DIR + n + ".ogg") if ResourceLoader.exists(DIR + n + ".ogg") else null
	if s is AudioStreamOggVorbis:
		s.loop = loop
	return s

# --- pure rules (tools/check_audio.gd) ----------------------------------------------------------

# c: Audio.place (falls_m, river_m, downtown_m, elev_m) + park (bool)
static func place_of(c: Dictionary) -> String:
	if c.get("elev_m", 0.0) > 420.0:
		return "mountain"
	if c.get("downtown_m", 1e9) <= 0.0:
		return "downtown"
	if c.get("falls_m", 1e9) < 200.0 or c.get("river_m", 1e9) < 40.0:
		return "water"
	return "park" if c.get("park", false) else "trail"

# Downtown mood only inside the downtown outline, or at a festival on Main St (fest = festival here);
# trail, park, water and mountain keep the trail mood until the night switch (dusk only rebalances it).
static func mood_for(place: String, h: float, fest := false) -> String:
	if fest:
		return "downtown"
	if h >= 21.5 or h < 5.5:
		return "night"
	return "downtown" if place == "downtown" else "trail"

static func dusk(h: float) -> bool:  # trail at dusk: pad stem +2 dB, plucks -2 dB
	return h >= 18.0 and h < 21.5

static func dawn(h: float) -> bool:  # trail at dawn: the accents stem (glockenspiel / ukulele) plays
	return h >= 5.5 and h < 8.5

# The set within a base mood (wx: Weather.state, season: env.season); music.gd falls back to md when the
# manifest has nothing for the set in the current key.
static func set_for(md: String, place: String, h: float, wx := "", season := "", fest := false) -> String:
	if fest:
		return "festival"
	if md == "night":
		return "night_city" if place == "downtown" else "night"
	if wx in WET:
		return "rain"
	if md == "trail" and dawn(h):
		return "dawn"
	if md == "trail" and season == "winter":
		return "winter"
	return md

static func key_for(place: String, season: String, fest := false) -> String:
	if fest:
		return "D"
	return "Am" if place == "mountain" else KEY.get(season, "G")

static func next_gap(r: RandomNumberGenerator) -> float:
	return r.randf_range(GAP.x, GAP.y)

# A fragment of set md in key k, never avoid (the one just played) and never one of the recent names; of
# those, one that shares neither lead nor progression with prev (the previous manifest entry), else one that
# at least does not share both. Only when no remembered-free fragment passes that is the oldest memory
# forgotten (a pool no larger than the memory then cycles, each fragment exactly RECENT picks apart).
static func pick(m: Dictionary, md: String, k: String, avoid: String, r: RandomNumberGenerator, recent: Array = [], prev: Dictionary = {}) -> String:
	var pool: Array = m.keys().filter(func(n): return m[n].get("mood") == md and m[n].get("key") == k and n != avoid)
	if pool.is_empty():
		return ""
	pool.sort()
	var pl = prev.get("lead", "?")
	var pp = prev.get("prog", -2)
	var mem := recent.duplicate()
	while true:
		var c: Array = pool.filter(func(n): return not n in mem)
		var fresh: Array = c.filter(func(n): return m[n].get("lead", "") != pl and m[n].get("prog", -1) != pp)
		if fresh.is_empty():
			fresh = c.filter(func(n): return not (m[n].get("lead", "") == pl and m[n].get("prog", -1) == pp))
		if not fresh.is_empty():
			return fresh[r.randi() % fresh.size()]
		if mem.is_empty():
			break
		mem.pop_front()
	return pool[r.randi() % pool.size()]

static func has_set(m: Dictionary, md: String, k: String) -> bool:
	return m.keys().any(func(n): return m[n].get("mood") == md and m[n].get("key") == k)

# --- events from Audio.play_event -------------------------------------------------------------------

func fanfare(n: String, secs: float):
	_duck_to = FANFARE[n]
	_duck_until = Time.get_ticks_msec() / 1000.0 + secs + 0.5
	if n == "park_discovered":  # a gentle lift after the chime, and a phrase soon if we were silent
		_swell_until = Time.get_ticks_msec() / 1000.0 + secs + 25.0
		gap_left = minf(gap_left, secs + 1.0)

# --- runtime --------------------------------------------------------------------------------------------

func _process(dt: float):
	var _pt := Time.get_ticks_usec()
	_process_body(dt)
	PerfTelemetry.add(&"music", Time.get_ticks_usec() - _pt)

func _process_body(dt: float):
	var A := get_parent()
	var m: Node = A._main() if A and A.has_method("_main") else null
	var env = m.get("env") if m else null
	var now := Time.get_ticks_msec() / 1000.0
	var c = m.get("content") if m else null
	resting = c != null and not c.hammock.is_empty()
	var talking: bool = c != null and c.get("talk_npc") != null and c.talk_npc != ""
	var title: bool = m != null and m.me() == null
	_t += dt
	if env and _t >= 1.0:
		_t = 0.0
		var ctx: Dictionary = A.place.duplicate()
		ctx.park = _in_park(m, A)
		var place := place_of(ctx)
		var fest := festival and (place == "downtown" or _on_main(m))
		var md := "music_box" if december else mood_for(place, env.hour, fest)
		var k := "D" if december else key_for(place, env.season, fest)
		var W := get_node_or_null("/root/Weather")
		var st := "music_box" if december else set_for(md, place, env.hour, str(W.state) if W else "", env.season, fest)
		if st != md and has_set(man, st, k):
			md = st
		_dusk = md == "trail" and dusk(env.hour)
		_dawn = md == "trail" and dawn(env.hour)
		if players[cur].playing and (md != mood or k != key) and not resting:
			_start(md, k)  # crossfade to the new mood / key
		mood = md
		key = k
	if env == null or resting:
		want = [0.0, 0.0]
		gap_left = maxf(gap_left, 10.0)
	elif not players[cur].playing:
		want[cur] = 0.0
		gap_left -= dt
		if gap_left <= 0.0 and mood != "":
			_start(mood, key)
	var target := (_duck_to if now < _duck_until else 0.0) + (-10.0 if talking else 0.0)
	duck_db = move_toward(duck_db, target, 30.0 * dt)
	var swell := 3.0 if title or now < _swell_until else 0.0
	for i in 2:
		gain[i] = move_toward(gain[i], want[i], dt / XFADE)
		var p := players[i]
		p.volume_db = BASE_DB.get(mood, -9.0) + swell + duck_db + linear_to_db(maxf(gain[i], 0.0001))
		if gain[i] <= 0.0001 and p.playing and want[i] == 0.0:
			p.stop()
	var ss = players[cur].stream
	if ss is AudioStreamSynchronized:
		for i in ss.stream_count:
			var db: float = ((2.0 if i == 0 else -2.0) if _dusk else 0.0) if i < 2 else (0.0 if _dawn else -80.0)
			ss.set_sync_stream_volume(i, move_toward(ss.get_sync_stream_volume(i), db, (2.0 if i < 2 else 20.0) * dt))
	var drums: bool = festival and mood == "downtown" and players[cur].playing and not resting
	brushes.volume_db = move_toward(brushes.volume_db, (-9.0 + duck_db) if drums else -80.0, 20.0 * dt)
	if brushes.volume_db > -79.0 and not brushes.playing and brushes.stream:
		brushes.play()
	elif brushes.volume_db <= -79.0 and brushes.playing:
		brushes.stop()

func _start(md: String, k: String):
	var n := "layer_music_box" if md == "music_box" else pick(man, md, k, last, rng, recent, man.get(last, {}))
	if n == "":
		return
	var old := cur
	cur = 1 - cur
	want[old] = 0.0
	players[cur].stream = _stream(n)
	players[cur].play()
	gain[cur] = 0.0 if players[old].playing else 0.35  # from silence: a softer 2.6 s fade-in
	want[cur] = 1.0
	last = n
	recent.append(n)
	while recent.size() > RECENT:
		recent.pop_front()
	gap_left = next_gap(rng)

var _dusk := false
var _dawn := false
var _main_st := []
func _on_main(m: Node) -> bool:  # within 25 m of North / South Main Street
	if _main_st.is_empty() and m.get("wj") is Dictionary:
		for r in m.wj.get("roads", []):
			if r.get("name", "") in ["North Main Street", "South Main Street"]:
				_main_st.append(PackedVector2Array(r.pts.map(func(q): return Vector2(q[0], q[1]))))
	var p: Node = m.me()
	if p == null:
		return false
	var xz := Vector2(p.global_position.x, p.global_position.z)
	for line in _main_st:
		for i in line.size() - 1:
			if xz.distance_to(Geometry2D.get_closest_point_to_segment(xz, line[i], line[i + 1])) < 25.0:
				return true
	return false

var _parks := []
func _in_park(m: Node, _A: Node) -> bool:
	if _parks.is_empty() and m.get("wj") is Dictionary:
		for poly in m.wj.get("parks", []):
			var pts = poly.get("pts", poly) if poly is Dictionary else poly
			_parks.append(PackedVector2Array(pts.map(func(q): return Vector2(q[0], q[1]))))
	var p: Node = m.me()
	var cam := get_viewport().get_camera_3d()
	var pos: Vector3 = p.global_position if p else (cam.global_position if cam else Vector3.ZERO)
	var xz := Vector2(pos.x, pos.z)
	return _parks.any(func(poly): return Geometry2D.is_point_in_polygon(xz, poly))
