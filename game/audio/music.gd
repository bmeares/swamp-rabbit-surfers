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
# (festival set in D: ukulele + light cajon, inside downtown or on Main St; brushes over downtown if it has none) and `Audio.music.december` (a music box plays once in the pauses of the score).
extends Node

## Only the active request can finish. Cancellation and crossfade tails
## never turn a record over in the cottage.
signal cue_finished(id: String)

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
# b37 story / event tracks: ONE music source at a time. Audio.music.play(id, {fade, priority, loop, db}) pushes a track on a
# priority stack (highest priority, then latest, plays; the generative score and the mission loops duck away under it and
# come back when the stack empties), stop_story(fade) / stop(id, fade) pop it. Ids (STORY_DIR/<id>.ogg, tools/audio/b37_audio.py):
# calm_morning (generic calm BGM), finale_rise (ending swell, plays once), holiday_parade (Christmas parade, loops).
# Priorities used: parade 40, story 50, cutscene 60, ending 70. Old players (district ambience, cutscene music, concert
# backing) are detected in _external_active() and duck the score the same way.
const STORY_DIR := "res://assets/v3/audio/music/"
const STORY_DB := {"calm_morning": -10.0, "finale_rise": -8.0, "holiday_parade": -10.0}
const PARADE_NEAR := 70.0
const PARADE_FAR := 110.0
# River Band uses the existing two crossfading voices. Each neighborhood keeps its
# place when the rider crosses a boundary. The title always has its own theme.
const SCORE_B40 := true
const SCORE_DIR := "res://assets/v2/audio/music_b40/"
const SCORE_XFADE := 5.0
const SCORE_REST := Vector2(35.0, 68.0)
const LEAVE_FADE := 1.2       # the city is put away (Party Mode, another slot): clear the air for the next scene's music
const CLEAR_FADE := 0.2       # a third request: the oldest voice makes room this fast instead of being cut
const FAINT := 0.05           # linear gain under which a voice can be taken over unheard
const BOX := "layer_music_box"             # the ornament of December, 27 s
const SCORE_DB := {"porch_day": -7.0, "porch_soft": -5.0, "keys_day": -9.0, "keys_soft": -7.0,  # files -20.5 / -25.5 LUFS
	"trail_a": -7.0, "trail_b": -7.0, "winter": -6.5, "quiet": -5.5, "downtown": -9.0,
	"five_flowers": -7., "river_windows": -6.}
const SCORE_KIN := {"porch_day": ["trail_a", "trail_b"], "porch_soft": ["quiet"], "keys_day": ["downtown"], "keys_soft": ["river_windows"]}

static func score_kin(theme: String, h: float, season := "") -> Array:
	var kin: Array = SCORE_KIN.get(theme, []).duplicate()
	if theme == "porch_day":
		if season in ["spring","summer"]: kin.push_front("five_flowers")
		if h < 8.5 or h >= 18.0: kin.push_front("quiet")
		if season == "winter": kin.push_front("winter")
	return kin.filter(func(t): return ResourceLoader.exists(SCORE_DIR + t + ".ogg"))

# Rotate through every available piece before returning to the neighborhood theme.
static func score_next(theme: String, now: String, kin: Array, heard: Array) -> String:
	var next := theme
	var oldest := heard.size()
	for track in kin + [theme]:
		if track == now: continue
		var at := heard.rfind(track)
		if at < oldest:
			oldest = at
			next = track
	return next

# The score track for a moment: title screen = porch, pause menus = keys (day versions); else by place, soft at night
# or in wet weather.
static func score_track(place: String, h: float, wx := "", title := false, menu := false) -> String:
	if title:
		return "porch_day"
	if menu:
		return "keys_day"
	var soft: bool = h >= 21.5 or h < 5.5 or wx in WET
	return ("keys" if place == "downtown" else "porch") + ("_soft" if soft else "_day")

const FANFARE := {"party_soccer_goal":-6.0,"party_bag_launch":-3.0,"party_finish":-5.0,"party_cup":-6.0,"party_go":-3.0,"quest_complete": -12.0, "park_discovered": -10.0, "coin_pickup": -6.0, "church_bell_noon": -10.0}  # event -> duck dB

var festival := false
var december := false
var _box := 0                 # 0 none, 1 it plays in this pause as soon as the score has faded, 2 it plays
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
var _event_duck_db:=0.0
var _story_event_duck: Array[bool]=[false,false]
var _swell_until := 0.0
var _t := 1.0
var brushes: AudioStreamPlayer
var parade := false           # events.gd: the Christmas parade is on (holiday_parade near Main St)
var sp: Array[AudioStreamPlayer] = []   # story players (crossfade pair)
var sid := ["", ""]
var _voice_request := [0, 0]
var sgain := [0.0, 0.0]
var swant := [0.0, 0.0]
var srate := [0.4, 0.4]
var sdb := [-10.0, -10.0]
var scur := 0
var _stack: Array = []
var _seq := 0
var _xf := 2.5
var _parade_on := false
var cheer: AudioStreamPlayer
var _cheer_db := -80.0
var _cheer_want := -80.0
var _ext := false
var _ext_t := 0.0
var rng := RandomNumberGenerator.new()
var _score_theme := ""        # the theme whose family is playing
var _score_now := {}          # theme -> the piece of its family that is on
var _score_heard: Array = []
var score_on := false         # b40: the score (not the fragment pool) is playing now
var _score_pos := {}          # track -> playback position when it was faded out (resume there)
var _score_elapsed := {}
var _december_passes := 0
var _score_pass := 0.0        # s played of the current track since it (re)started
var _score_at := 0.0          # its playback position at the last look (_score_pass follows the mixer, not the frames)
var _swell_db := 0.0
var _story_talk_db := 0.0
var _turning := false         # a record has just ended by itself: the next side starts on its first note, not in a fade
var _world_id := 0            # the main scene the music belongs to, 0 = none
var _left := false            # that scene is gone and no other has come yet
var _score_rest := 0.0        # s of rest left (0 = playing)
var _score_files := {}        # track -> loaded stream
var _volume_paused := false

# A zero Music setting also gates the voices themselves. In particular, an
# area change must not start a new score while its bus is meant to be silent.
# Nonzero levels stay exclusively on the bus, avoiding double attenuation.
func apply_volume_settings() -> bool:
	var audio := get_parent()
	var silent: bool = audio != null and audio.get("vol") is Dictionary and (float(audio.vol.get("music",1.0)) <= 0.001 or audio.get("soundtrack") in [1, 2])
	if silent == _volume_paused: return silent
	if _volume_paused and not silent:
		# Story requests can finish/cancel during silence. Do not resume an
		# obsolete voice while the next tick reconciles the music stack.
		for i in sp.size():
			if sid[i] != "" and not _stack.any(func(entry): return entry.seq == _voice_request[i]):
				sp[i].stop()
				sid[i] = ""
				sgain[i] = 0.0
				swant[i] = 0.0
		# Nothing was heard, so a fade that was cut short by the mute has nothing left to finish.
		if gain[1 - cur] > 0.0 and want[1 - cur] == 0.0:
			players[1 - cur].stop()
			gain[1 - cur] = 0.0
		_t = 1.0  # choose the current area immediately on resuming
		_ext_t = 0.0
	_volume_paused = silent
	for voice in players + sp + [brushes,cheer]:
		if is_instance_valid(voice): voice.stream_paused = silent
	return silent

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
	for i in 2:
		var q := AudioStreamPlayer.new()
		q.bus = "Music"
		q.volume_db = -80.0
		q.process_mode = Node.PROCESS_MODE_ALWAYS
		q.finished.connect(_story_finished.bind(i))
		add_child(q)
		sp.append(q)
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

# --- b37 story music: the exclusive arbiter -------------------------------------------------------------

func play(id: String, opts := {}) -> bool:
	var path := id if id.begins_with("res://") else STORY_DIR + id + ".ogg"
	if not ResourceLoader.exists(path):
		push_warning("Music.play: no track %s" % id)
		return false
	_stack = _stack.filter(func(e): return e.id != id)
	_seq += 1
	_xf = float(opts.get("fade", 2.5))
	_stack.append({"id": id, "path": path, "prio": int(opts.get("priority", 50)), "seq": _seq, "fade": _xf,
		"loop": bool(opts.get("loop", not id == "finale_rise")), "db": float(opts.get("db", STORY_DB.get(id, -10.0))),"event_duck":bool(opts.get("event_duck",false)), "open": _turning})
	return true

func stop(id: String, fade := 2.5):
	_xf = fade
	_stack = _stack.filter(func(e): return e.id != id)

func stop_story(fade := 2.5):  # pops the track that is playing (a lower-priority one waiting under it resumes)
	var t := _top()
	if not t.is_empty():
		stop(t.id, fade)

func story_id() -> String:
	var t := _top()
	return "" if t.is_empty() else str(t.id)

# Report the audible song position for the live band. A scene that
# takes the lead gives the band its free-running rhythm back.
func song_time(id: String) -> float:
	if sid[scur]!=id or not sp[scur].playing: return -1.
	return maxf(0.,sp[scur].get_playback_position()+AudioServer.get_time_since_last_mix()-AudioServer.get_output_latency())

func story_busy() -> bool:  # any story / external music wanted: the score and mission loops stay out of the way
	return not _stack.is_empty() or _external_active()

func _top() -> Dictionary:
	var best := {}
	for e in _stack:
		if best.is_empty() or e.prio > best.prio or (e.prio == best.prio and e.seq > best.seq):
			best = e
	return best

func _story_finished(i: int):  # a track that does not loop has ended: drop it from the stack
	if sid[i] != "":
		# The player can have a new request for the same cue by the time
		# finished arrives from an outgoing voice.
		var id: String = sid[i]
		var active := _stack.size()
		_stack = _stack.filter(func(e): return e.seq != _voice_request[i])
		sid[i] = ""
		swant[i] = 0.0
		if _stack.size() < active:
			_turning = true
			cue_finished.emit(id)
			_turning = false

func _external_active() -> bool:
	var A := get_parent()
	var m: Node = A._main() if A and A.has_method("_main") else null
	if m == null:
		return false
	var d := get_tree().get_first_node_in_group("district")
	var amb = d.get("_amb") if d else null
	if amb != null and is_instance_valid(amb) and amb.playing and amb.volume_db > -35.0:
		return true
	var cs = m.get("cutscenes")
	var cm = cs.get("_music") if cs else null
	if cm != null and is_instance_valid(cm) and cm.playing:
		return true
	var l = m.get("lifestyle")
	var bk = l.get("backing") if l else null
	return bk != null and is_instance_valid(bk) and bk.playing

func _story_tick(dt: float, talking: bool):
	if apply_volume_settings(): return
	_story_talk_db = move_toward(_story_talk_db, -8.0 if talking else 0.0, dt * 24.0)
	var clearing := -1
	var target_duck:=_duck_to if Time.get_ticks_msec()/1000.0<_duck_until else 0.0
	_event_duck_db=move_toward(_event_duck_db,target_duck,dt*(60.0 if target_duck<_event_duck_db else 9.0))
	var top := _top()
	if top.is_empty():
		swant = [0.0, 0.0]
	elif (sid[scur] != top.id or _voice_request[scur] != top.seq) and sp[1 - scur].playing and sgain[1 - scur] > FAINT:
		# Browsing the shelf quickly: both voices still sound. The older one leaves first, then the new record starts.
		clearing = 1 - scur
		swant = [0.0, 0.0]
	elif sid[scur] != top.id or _voice_request[scur] != top.seq:
		var old := scur
		scur = 1 - scur
		swant[old] = 0.0
		srate[old] = 1.0 / maxf(0.05, float(top.fade))
		var st: AudioStream = load(top.path)
		if st == null:
			_stack = _stack.filter(func(e): return e.id != top.id)
		else:
			st = st.duplicate()
			if "loop" in st:
				st.loop = top.loop
			sp[scur].stop()
			sp[scur].stream = st
			sid[scur] = top.id
			_voice_request[scur] = top.seq
			sdb[scur] = top.db
			_story_event_duck[scur]=bool(top.get("event_duck",false))
			srate[scur] = 1.0 / maxf(0.05, float(top.fade))
			sgain[scur] = 1.0 if top.get("open", false) else 0.0
			top.open = false  # coming back after a story it fades in like everything else
			swant[scur] = 1.0
			sp[scur].play()
	else:
		swant[scur] = 1.0
		srate[scur] = 1.0 / maxf(0.05, float(top.fade))
	for i in 2:
		if sid[i] != "" and swant[i] == 0.0 and (top.is_empty() or sid[i] != top.id):
			srate[i] = 1.0 / maxf(0.05, _xf)
		if i == clearing: srate[i] = 1.0 / CLEAR_FADE
		sgain[i] = move_toward(sgain[i], swant[i], dt * srate[i])
		sp[i].volume_db = sdb[i] + linear_to_db(maxf(sgain[i], 0.0001)) + _story_talk_db + (_event_duck_db if _story_event_duck[i] else 0.0)
		if sgain[i] <= 0.0001 and swant[i] == 0.0 and sp[i].playing:
			sp[i].stop()
			sid[i] = ""

# Christmas parade (events.gd sets `parade`): holiday_parade within PARADE_NEAR of Main St (until PARADE_FAR)
func _parade_tick(m: Node):
	var d := _main_dist(m) if parade else 1e9
	if parade and d < (PARADE_FAR if _parade_on else PARADE_NEAR):
		if not _parade_on:
			_parade_on = true
			play("holiday_parade", {"priority": 40, "fade": 3.0})
	elif _parade_on:
		_parade_on = false
		stop("holiday_parade", 3.0)
	_cheer_want = -80.0

func _cheer_tick(_dt: float):
	_cheer_db = -80.0
	_cheer_want = -80.0
	if is_instance_valid(cheer):
		cheer.stop()
		cheer.volume_db = -80.0

func _main_dist(m: Node) -> float:  # metres to North / South Main Street
	_on_main(m)  # builds _main_st
	var p: Node = m.me()
	if p == null:
		return 1e9
	var xz := Vector2(p.global_position.x, p.global_position.z)
	var best := 1e9
	for line in _main_st:
		for i in line.size() - 1:
			best = minf(best, xz.distance_to(Geometry2D.get_closest_point_to_segment(xz, line[i], line[i + 1])))
	return best

# --- events from Audio.play_event -------------------------------------------------------------------

func fanfare(n: String, secs: float):
	var now:=Time.get_ticks_msec()/1000.0
	_duck_to = minf(_duck_to,FANFARE[n]) if now<_duck_until else float(FANFARE[n])
	_duck_until = maxf(_duck_until,now+secs+0.5)
	if n == "park_discovered":  # a gentle lift after the chime, and a phrase soon if we were silent
		_swell_until = Time.get_ticks_msec() / 1000.0 + secs + 25.0
		gap_left = minf(gap_left, secs + 1.0)

# --- runtime --------------------------------------------------------------------------------------------

func _process(dt: float):
	var _pt := Time.get_ticks_usec()
	_process_body(dt)
	PerfTelemetry.add(&"music", Time.get_ticks_usec() - _pt)

# Requests belong to the city that made them. When it is put away nobody is left to stop them, and a parade or a
# score kept sounding under the first song of the party.
func _follow_world(m: Node):
	var id := m.get_instance_id() if m else 0
	if id == _world_id: return
	_left = id == 0
	if _world_id != 0:
		_parade_on = false
		_swell_until = 0.0
		if not _stack.is_empty():
			_stack.clear()
			_xf = LEAVE_FADE
	_world_id = id

func _process_body(dt: float):
	var A := get_parent()
	var m: Node = A._main() if A and A.has_method("_main") else null
	_follow_world(m)
	if apply_volume_settings():
		# Keep proximity-owned story requests current without starting any
		# audio, so leaving a parade while muted does not leave it queued.
		_t += dt
		if m != null and _t >= 1.0:
			_t = 0.0
			_parade_tick(m)
		return
	var env = m.get("env") if m else null
	var now := Time.get_ticks_msec() / 1000.0
	var c = m.get("content") if m else null
	resting = c != null and not c.hammock.is_empty()
	var talking: bool = c != null and c.get("talk_npc") != null and c.talk_npc != ""
	var title: bool = m != null and m.me() == null
	_t += dt
	if SCORE_B40 and m != null and _t >= 1.0 and _score_tick(m, env, title):
		_t = 0.0  # b40 score: _score_tick picked the track (false: the old sets below, for a festival / December)
	elif env and _t >= 1.0:
		_t = 0.0
		var ctx: Dictionary = A.place.duplicate()
		ctx.park = _in_park(m, A)
		var place := place_of(ctx)
		var fest := festival and (place == "downtown" or _on_main(m))
		var md := mood_for(place, env.hour, fest)
		var k := key_for(place, env.season, fest)
		var W := get_node_or_null("/root/Weather")
		var st := set_for(md, place, env.hour, str(W.state) if W else "", env.season, fest)
		if st != md and has_set(man, st, k):
			md = st
		_dusk = md == "trail" and dusk(env.hour)
		_dawn = md == "trail" and dawn(env.hour)
		if players[cur].playing and (md != mood or k != key) and not resting:
			_start(md, k)  # crossfade to the new mood / key
		mood = md
		key = k
	if score_on:
		if title:
			# The quiet breaks are for listening to the city while riding.
			_score_rest = 0.0
			_score_pass = 0.0
			_score_advance()
			want[cur] = 1.0
		else:
			_score_rest_tick(dt, resting or env == null)
	elif env == null or resting:
		want = [0.0, 0.0]
		gap_left = maxf(gap_left, 10.0)
	elif not players[cur].playing and _stack.is_empty() and not _ext:
		want[cur] = 0.0
		gap_left -= dt
		if gap_left <= 0.0 and mood != "":
			_start(mood, key)
	_ext_t -= dt
	if _ext_t <= 0.0:
		_ext_t = 0.25
		_ext = _external_active()
	_story_tick(dt, talking)
	if m != null and _t == 0.0:
		_parade_tick(m)
	_cheer_tick(dt)
	var story_on: bool = not _stack.is_empty() or _ext
	var mission_score: bool = story_on or m != null and m.get("lifestyle") != null and (not m.lifestyle.concert_return.is_empty() or (m.lifestyle.mission_music and m.lifestyle.mission_music.selected != ""))
	var target := (-80.0 if mission_score else 0.0) + (_duck_to if now < _duck_until else 0.0) + (-10.0 if talking else 0.0)
	if _left: target = minf(target, duck_db)  # a score hidden under a mission must not surface while it fades out
	# Out of the way quickly, back gently: a row of coins or a short word must not pump the song.
	duck_db = move_toward(duck_db, target, (30.0 if target < duck_db or duck_db < -24.0 else 10.0) * dt)
	_swell_db = move_toward(_swell_db, 3.0 if title or now < _swell_until else 0.0, 1.5 * dt)
	for i in 2:
		gain[i] = move_toward(gain[i], want[i], dt / (LEAVE_FADE if _left else SCORE_XFADE if score_on else XFADE))
		var p := players[i]
		var base: float = BASE_DB.music_box if _box == 2 and i != cur else SCORE_DB.get(_score_name(i), -9.0) if score_on else BASE_DB.get(mood, -9.0)
		p.volume_db = base + _swell_db + duck_db + linear_to_db(maxf(gain[i], 0.0001))
		if gain[i] <= 0.0001 and p.playing and want[i] == 0.0 and not (score_on and i == cur):  # b40: a resting score keeps time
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

# --- b40 score ---------------------------------------------------------------------------------------------------

func _score_name(i: int) -> String:
	var st = players[i].stream
	return str(st.get_meta("score", "")) if st else ""

func _score_stream(track: String) -> AudioStream:
	if not _score_files.has(track):
		var path := SCORE_DIR + track + ".ogg"
		var st: AudioStream = load(path) if ResourceLoader.exists(path) else null
		if st is AudioStreamOggVorbis:
			st = st.duplicate()
			st.loop = true
			st.set_meta("score", track)
		_score_files[track] = st
	return _score_files[track]

# Once a second: is the score in charge, and which track? false = the old sets run (festival here, or no files).
func _score_tick(m: Node, env, title: bool) -> bool:
	if apply_volume_settings(): return true
	var A := get_parent()
	var ctx: Dictionary = A.place.duplicate() if A and A.get("place") is Dictionary else {}
	var place := "trail"
	var fest := false
	if env and not title:
		ctx.park = _in_park(m, A)
		place = place_of(ctx)
		fest = festival and (place == "downtown" or _on_main(m))
	var W := get_node_or_null("/root/Weather")
	var track := score_track(place, env.hour if env else 12.0, str(W.state) if W and env else "", title)
	if fest or _score_stream(track) == null:
		if score_on:  # hand back to the old sets: fade the score out, the fragment logic picks up
			score_on = false
			_score_fade_out()
			mood = ""
			gap_left = 2.0
		return false
	if not score_on:
		score_on = true
		mood = ""
		_score_rest = 0.0
		want = [0.0, 0.0]
	if title:
		_score_now.erase(track)
		if _box:
			_box = 0
			want[1 - cur] = 0.0
	var piece: String = _score_now.get(track, track)
	_score_hour = env.hour if env else 12.0
	_score_season = str(env.season) if env else ""
	var stays := _score_theme == track
	_score_theme = track
	if piece != mood and (title or _score_rest <= 0.0) and _box < (1 if stays else 2):   # the music box may finish its tune first
		_score_switch(piece)
	return true

func _score_fade_out():
	_box = 0
	for i in 2:
		var nm := _score_name(i)
		if nm != "" and players[i].playing and (want[i] > 0.0 or i == cur):
			_score_pos[nm] = players[i].get_playback_position()
		want[i] = 0.0

func _score_switch(track: String):
	if apply_volume_settings(): return
	var spare := 1 - cur
	var sounding: bool = players[spare].playing and gain[spare] > FAINT
	if sounding and _score_name(spare) != track: return  # two pieces sound already: _score_tick asks again in a second
	if mood != "": _score_elapsed[mood] = _score_pass
	if sounding:
		# Back over the boundary before the last piece had gone: it swells again from where it is.
		var left_at: float = _score_pos.get(track, 0.0)
		_score_fade_out()
		cur = spare
		want[cur] = 0.0 if _score_rest > 0.0 else 1.0
		mood = track
		_score_at = players[cur].get_playback_position()
		_score_pass = _score_elapsed.get(track, 0.0) + fposmod(_score_at - left_at, maxf(1.0, players[cur].stream.get_length()))
		return
	var silence: bool = not players[cur].playing or gain[cur] <= FAINT
	_score_fade_out()
	cur = spare
	players[cur].stream = _score_stream(track)
	var at: float = _score_pos.get(track, -1.0)
	if at < 0.0:  # first time: start on a bar line somewhere in the first half, so a new game does not always open the same
		var info: Dictionary = _score_manifest().get(track, {})
		var bar_s: float = 60. * float(info.get("beats_per_bar", 4)) / float(info.get("bpm", 80))
		at = bar_s * 8.0 * float(rng.randi_range(0, maxi(0, int(float(info.get("bars", 8)) / 16.0))))
	players[cur].play(at)
	_score_at = at
	# After a break the opening notes are heard; over another piece it fades in from nothing.
	gain[cur] = 0.35 if silence and at == 0.0 and _score_rest <= 0.0 else 0.0
	want[cur] = 0.0 if _score_rest > 0.0 else 1.0
	mood = track
	_score_pass = _score_elapsed.get(track, 0.0)

var _score_hour := 12.0
var _score_season := ""
var _score_man := {}
func _score_manifest() -> Dictionary:
	if _score_man.is_empty() and FileAccess.file_exists(SCORE_DIR + "manifest.json"):
		var j = JSON.parse_string(FileAccess.get_file_as_string(SCORE_DIR + "manifest.json"))
		_score_man = j if j is Dictionary else {}
	return _score_man

# Seconds the mixer really played since the last look. Frame time falls behind it in a hitch, and the piece then
# faded some way into its repeat instead of on the turn.
func _score_advance() -> float:
	var p := players[cur]
	if not p.playing or p.stream == null: return 0.0
	var at := p.get_playback_position()
	var length := maxf(1.0, p.stream.get_length())
	var step := fposmod(at - _score_at, length)
	_score_at = at
	return step if step < length * 0.5 else 0.0

# Give the city a turn between tunes. December adds a music box to one break in four.
func _score_rest_tick(dt: float, hush: bool):
	if mood == "":
		return
	if _box > 0: _box_tick(hush)
	var secs: float = float(_score_manifest().get(mood, {}).get("secs", 180.0))
	var step := _score_advance()
	if hush:
		want[cur] = 0.0
		if _score_rest <= 0.0: _score_pass = fmod(_score_pass + step, secs)  # it runs on unheard in the hammock
		return
	if _score_rest > 0.0:
		_score_rest -= dt
		want[cur] = 0.0
		if _score_rest <= 0.0:
			# Start the next piece at its downbeat after the break.
			_t = 1.0
			if _score_now.get(_score_theme, _score_theme) == mood: want[cur] = 1.0
			_score_pass = 0.0
		return
	want[cur] = 1.0
	_score_pass += step
	if _score_pass >= secs:
		_score_pass = 0.0
		var piece := score_next(_score_theme, mood, score_kin(_score_theme, _score_hour, _score_season), _score_heard)
		if _score_theme != "" and piece != mood and _score_stream(piece) != null:
			_score_heard.erase(piece)
			_score_heard.append(piece)
			_score_now[_score_theme] = piece
			_score_pos.erase(mood)
			_score_pos[piece] = 0.0   # a new piece begins at its beginning
			_score_elapsed[piece] = 0.0
		_score_rest = rng.randf_range(SCORE_REST.x, SCORE_REST.y)
		if december: _december_passes += 1
		if december and _december_passes % 4 == 1:
			_box = 1
			_score_rest = SCORE_XFADE * 1.6 + float(man.get(BOX, {}).get("secs", 27.0)) + rng.randf_range(12.0, 22.0)

# On the player the score leaves free. It comes in when the theme has gone, plays its tune once and makes room again.
func _box_tick(hush: bool):
	var other := 1 - cur
	if _box == 1:
		if hush or gain[cur] > .02: return
		_box = 2
		players[other].stream = _stream(BOX)
		players[other].play()
		gain[other] = .4
		want[other] = 1.0
	elif not players[other].playing:
		_box = 0
		gain[other] = 0.0
		want[other] = 0.0
	else: want[other] = 0.0 if hush else 1.0

func _start(md: String, k: String):
	if apply_volume_settings(): return
	var n := pick(man, md, k, last, rng, recent, man.get(last, {}))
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
