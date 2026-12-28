extends Node
# Ben Lord's recordings are mastered at -18 LUFS. The pizza loop is at -25.9 with 12 dB of headroom, and
# used to disappear under the street.
const TRACK_TRIM_DB := {"gymnopedie": 0.0, "pizza_pedal": 7.9}
# Story mission -> looping score, first active match wins. Ben Lord's two recordings alternate along the
# story chain so consecutive chapters change mood: Liebestraume (b93 looped recording) and Gymnopedie.
const MISSION_TRACKS := {
	"q_mike_pizza": "pizza_pedal",
	"q_ty_trail_connections": "liebestraume",
	"q_shannon_tour": "gymnopedie",
	"q_mary_parade": "gymnopedie",
	"q_tima_daycare": "liebestraume",
	"q_knox_district": "liebestraume",
}
var main: Node
var player := AudioStreamPlayer.new()
var selected := ""
var clock := 0.0
var _recording := "gymnopedie"
var _jukebox := false

# Keep the last note under the opening of the next chapter. A linear gain
# ramp reaches a useful level quickly even when starting from silence.
const FADE_SECONDS := 1.25
var _outgoing := AudioStreamPlayer.new()
var _gain := 0.
var _tail := 0.
var _turned := false          # the last recording ended by itself: the next one opens at the same level
var _tail_from := 0.          # its gain when it was relieved: every song leaves in FADE_SECONDS, loud or soft

func _ready():
	# Like the score and the record player, a mission's song plays on while the game is paused: the pause page
	# names it, and the Music slider can be heard.
	process_mode = Node.PROCESS_MODE_ALWAYS
	for voice: AudioStreamPlayer in [player, _outgoing]:
		voice.bus = "Music"
		voice.volume_db = -80
		add_child(voice)
		voice.finished.connect(_finished.bind(voice))
	var audio := get_node_or_null("/root/Audio")
	if audio: audio.soundtrack_changed.connect(_changed)

func _finished(voice: AudioStreamPlayer):
	if voice != player or not _jukebox: return
	_recording = "liebestraume" if _recording == "gymnopedie" else "gymnopedie"
	selected = ""
	clock = 0.
	_turned = true

func _changed():
	clock = 0.
	var au := get_node_or_null("/root/Audio")
	if au and au.soundtrack != au.FULL:
		# A preference change takes effect immediately, even during a
		# chapter crossfade or while the player is still in Settings.
		_outgoing.stop()
		_tail = 0.
		if au.soundtrack == au.NATURE or selected not in ["gymnopedie", "liebestraume"]:
			player.stop()
			_gain = 0.
			selected = ""

func _switch(wanted: String, jukebox: bool):
	_jukebox = jukebox
	if wanted == selected and player.playing:
		# The current recording has just become a mission (or vice versa).
		player.stream.loop = not jukebox
		return
	selected = wanted
	if player.playing:
		var old := player
		player = _outgoing
		_outgoing = old
		_tail = db_to_linear(_outgoing.volume_db)
		_tail_from = _tail
	player.stop()
	if not (_turned and jukebox): _gain = 0.
	_turned = false
	if wanted.is_empty(): return
	# The lobby uses the same recording with a separate loop policy.
	var path := "res://assets/v3/audio/missions/" + wanted + ".ogg"
	if not ResourceLoader.exists(path):
		selected = ""
		return
	player.stream = load(path).duplicate()
	player.stream.loop = not jukebox
	player.volume_db = -80.
	player.play()

# A ride is on: its scene is complete (it is built and put away in steps), no title and no concert.
func _riding() -> bool:
	if not is_instance_valid(main) or not main.me(): return false
	var menus = main.menus
	var life = main.lifestyle
	return menus != null and menus.title_ui == null and life != null and life.concert_return.is_empty()

func _process(dt):
	# Playing on through a pause (ALWAYS) also ignores a scene that was put to sleep on purpose; that one stays asleep.
	if not is_instance_valid(main) or main.process_mode == Node.PROCESS_MODE_DISABLED: return
	var au := get_node_or_null("/root/Audio")
	if au and au.soundtrack == au.NATURE: return
	var artists: bool = au != null and au.soundtrack == au.ARTISTS
	clock -= dt
	if clock <= 0:
		clock = .5
		var wanted := ""
		var jukebox := false
		if _riding():
			var q: Dictionary = main.save.get("quests",{})
			for id in MISSION_TRACKS:
				if q.has(id):
					wanted = MISSION_TRACKS[id]
					break
			if artists and wanted not in ["gymnopedie", "liebestraume"]:
				wanted = _recording
				jukebox = true
		if wanted != selected or jukebox != _jukebox:
			if wanted != selected and player.playing and _outgoing.playing and _tail > .02:
				clock = 0.  # the chapter before last still sounds: let it finish its fade
			else: _switch(wanted, jukebox)
	var talk = main.content.get("talk") if is_instance_valid(main) and is_instance_valid(main.content) else null
	var talking: bool = is_instance_valid(talk) and talk.visible
	var yield_to_story: bool = au != null and au.music != null and ((not artists and not au.music._stack.is_empty()) or au.music._external_active())
	var trim: float = -9. + float(TRACK_TRIM_DB.get(selected, 0.))
	var level := db_to_linear(trim)
	# Make room for a chime at a beacon, as the score does.
	var chime := 0.
	if au and au.music and Time.get_ticks_msec() / 1000. < au.music._duck_until: chime = au.music._duck_to
	var target := 0. if yield_to_story else level * minf(.316 if talking else 1., db_to_linear(chime))
	_gain = move_toward(_gain, target, dt * level / (.45 if talking or yield_to_story or target < _gain else FADE_SECONDS))
	if player.playing:
		player.volume_db = linear_to_db(maxf(.0001, _gain))
	if _outgoing.playing:
		_tail = move_toward(_tail, 0., dt * maxf(_tail_from, .01) / FADE_SECONDS)
		_outgoing.volume_db = linear_to_db(maxf(.0001, _tail))
		if _tail <= .0001: _outgoing.stop()
