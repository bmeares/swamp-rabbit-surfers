extends RefCounted
# Before the first note of Steve's concert: every button once, then Steve counts to four. A lane lights up, waits for its
# button and answers with a string of the song's first chord; a lane nobody presses gives way by itself. The four sticks
# are one recording, so nothing can come between them, and the song starts on the beat after "4".
# All of it plays on the Music bus: during the concert every other sound rests (audio.gd, solo_music).
const BEAT := 60.0 / 90.0
const FIRST_BEAT := .39                       # s into the recording (tools/audio/build_concert_sounds.py)
const COUNT_S := BEAT * 4.0 - FIRST_BEAT      # from "1" to the start of the recording
const SETTLE_S := .9                          # the stage comes into view before anything asks for a button
const WAIT_S := 7.0                           # so long a lane waits for its button
const BREATH_S := .8                          # between the last button and "1"
const TONES := [1.0, 1.2599, 1.4983, 2.0]     # G B D G
const STRING = preload("res://content/sounds/string.ogg")
const STICKS = preload("res://content/sounds/count_in.ogg")
const CREAM := Color("fff4dc")
const INK := Color("3b2417")
const RADIUS := 40.0

static var tried := false                     # once is enough: whoever tries the song again goes straight to the count
var track: Control
var phase := "try"                            # "try", "count", "song"
var lane := -1                                # the lane whose turn it is
var number := 0                               # what Steve has counted to
var _t := 0.0
var _strings: Array[AudioStreamPlayer] = []
var _sticks: AudioStreamPlayer

func _init(owner_track: Control):
	track = owner_track
	for i in track.lanes:
		var one := _voice(STRING, -5.0)
		one.pitch_scale = TONES[i % TONES.size()]
		_strings.append(one)
	_sticks = _voice(STICKS, -3.0)

func _voice(stream: AudioStream, db: float) -> AudioStreamPlayer:
	var one := AudioStreamPlayer.new()
	one.stream = stream
	one.bus = &"Music"
	one.volume_db = db
	track.add_child(one)
	return one

# The clock of the song decides: once it runs, all this is over.
func over() -> bool:
	return phase == "song" or track.life.concert_time > 0.0

# Seconds until the recording starts, so that the first notes are already on their way while Steve counts.
func lead() -> float:
	return 0.0 if over() else COUNT_S - _t if phase == "count" else COUNT_S

func tick(dt: float):
	var paused: bool = track.get_tree().paused
	_sticks.stream_paused = paused
	if paused or over(): return
	_t += dt
	if phase == "try":
		if lane < 0:
			if _t >= SETTLE_S: _turn(track.lanes if tried else 0)
		elif lane < track.lanes:
			if _t >= WAIT_S: _turn(lane + 1)
		elif _t >= BREATH_S:
			tried = true
			phase = "count"
			_t = 0.0
			_sticks.play()
	else:
		if _sticks.playing: _t = maxf(_t - dt, _sticks.get_playback_position() + AudioServer.get_time_since_last_mix())
		number = clampi(int(_t / BEAT) + 1, 1, 4)
		if _t >= COUNT_S:
			phase = "song"
			track.life.begin_story_song()

func _turn(next: int):
	lane = next
	_t = 0.0

func press(slot: int):
	if phase != "try" or lane < 0: return
	_strings[slot].play()
	track.sparkle(slot, slot == lane)
	if slot == lane: _turn(lane + 1)

func line() -> String:
	if phase != "try" or lane < 0: return ""
	if lane >= track.lanes: return "" if tried else "That's all of them."
	var key: String = track.lane_label(lane)
	if track.device_style == "touch": return ("Try the lanes. Tap %s." if lane == 0 else "Now %s.") % key
	return ("Try your buttons. First %s." if lane == 0 else "Now %s.") % key

# How brightly a lane shines: it breathes while it waits for its button.
func shine(slot: int) -> float:
	return .55 + .45 * sin(_t * 5.0 - 1.2) if phase == "try" and slot == lane else 0.0

# The number in a round card over Steve, a little larger the moment it comes.
func draw(font: Font, dp: float):
	if phase != "count" or number < 1 or over(): return
	var head: Vector2 = track.life.outdoor_stage.over_steve() if is_instance_valid(track.life.outdoor_stage) else Vector2.INF
	if not head.is_finite(): head = Vector2(track.size.x * .5, track.size.y * .45)
	var since := _t - (number - 1) * BEAT
	var r := RADIUS * dp * (1.0 + .28 * exp(-since * 9.0))
	var at := head - Vector2(0, r + 16.0 * dp)
	track.draw_circle(at + Vector2(0, 3.0 * dp), r + 3.0 * dp, Color(0, 0, 0, .28), true, -1.0, true)
	track.draw_circle(at, r + 3.0 * dp, INK, true, -1.0, true)
	track.draw_colored_polygon(PackedVector2Array([at + Vector2(-.30, .84) * r, at + Vector2(.30, .84) * r, at + Vector2(0, 1.36) * r]), INK)
	track.draw_circle(at, r, CREAM, true, -1.0, true)
	var px := int(r * 1.35)
	var text := str(number)
	var wide := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	track.draw_string(font, at + Vector2(-wide * .5, (font.get_ascent(px) - font.get_descent(px)) * .5), text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, INK)
