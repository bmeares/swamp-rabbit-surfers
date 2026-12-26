extends Node
## Sounds and music of the party. Its own few players, so nothing of the city's sound system has to run here.
const NAMES := {"hop": "party_spring", "bonk": "party_comic_bonk", "bop": "party_comic_bop", "pow": "party_comic_pow", "goal": "party_soccer_goal", "kick": "party_soccer_kick",
	"thud": "party_soccer_bounce_soft", "clang": "party_soccer_bounce_hard", "whoosh": "party_swing", "pick": "party_pickup", "drop": "party_bag_land", "throw": "party_bag_launch",
	"splash": "party_duck_splash", "quack": "party_duck_quack", "squeak": "party_duck_squeak", "count": "party_countdown", "urgent": "party_countdown_urgent", "go": "party_go", "end": "party_finish",
	"win": "party_crown", "coin": "coin_pickup", "power": "party_powerup", "boost": "party_race_boost", "drift": "party_drift", "lap": "party_race_lap", "last": "party_final_lap",
	"pop": "party_pop", "zap": "party_zap", "click": "ui_click", "yes": "ui_confirm", "no": "ui_back", "tick": "party_tick", "tag": "party_tag", "fall": "party_fall", "land": "party_race_landing", "crumble": "party_fort_down", "bump": "party_bump"}
const MUSIC := "res://assets/v2/audio/party/%s.ogg"
const LOBBY := "res://assets/v3/audio/missions/gymnopedie.ogg"      # played by Ben Lord, as it is
var _flat: Array[AudioStreamPlayer] = []
var _near: Array[AudioStreamPlayer3D] = []
var _last := {}
var _music: AudioStreamPlayer
var _track := ""
var _drums: AudioStreamPlayer
var _fade: Tween
var _drum_fade: Tween
var _tempos := {}
var _audio: Node

func _ready():
	process_mode = Node.PROCESS_MODE_ALWAYS
	_audio = get_node_or_null("/root/Audio")
	for i in 10:
		var p := AudioStreamPlayer.new()
		add_child(p); _flat.append(p)
	for i in 14:
		var p := AudioStreamPlayer3D.new()
		p.unit_size = 14; p.max_distance = 90
		add_child(p); _near.append(p)
	_music = AudioStreamPlayer.new()
	_music.bus = "Music" if AudioServer.get_bus_index("Music") >= 0 else "Master"
	add_child(_music)
	_drums = AudioStreamPlayer.new()
	_drums.bus = _music.bus
	add_child(_drums)
	var path := "res://assets/v2/audio/party/manifest.json"
	if FileAccess.file_exists(path):
		var songs = JSON.parse_string(FileAccess.get_file_as_string(path))
		if songs is Dictionary:
			for song in songs: _tempos[song] = float(songs[song].get("bpm", 120))


func play(id: String, at = null, db := 0.0, pitch := 1.0):
	if _audio == null or not is_inside_tree(): return
	var n: String = NAMES.get(id, id)
	var now := Time.get_ticks_msec()
	if now - int(_last.get(n, -1000)) < 45: return
	_last[n] = now
	if _audio.VARIANTS.has(n): n = "%s_%d" % [n, randi_range(1, _audio.VARIANTS[n])]
	var s: AudioStream = _audio.stream(n)
	# These players survive between rounds, so a looping effect would keep playing.
	if s == null or (s is AudioStreamOggVorbis and s.loop): return
	var pool: Array = _near if at is Vector3 else _flat
	var p = null
	for q in pool: if not q.playing: p = q; break
	if p == null: p = pool.pick_random()
	p.stream = s
	p.bus = "UI" if n.begins_with("ui_") else "SFX"
	p.volume_db = minf(_audio.gain(n) + db, -3.0)
	p.pitch_scale = pitch * (randf_range(.94, 1.06) if at is Vector3 else 1.0)
	if at is Vector3: p.global_position = at
	p.play()

func music(track: String, db := -9.0):
	if not is_inside_tree(): return
	if _audio and _audio.soundtrack != _audio.FULL and track != LOBBY: track = ""
	hurry(false)
	if track == _track: return
	_track = track
	var path := track if track.begins_with("res://") else MUSIC % track
	if _fade: _fade.kill()
	_fade = create_tween()
	if _music.playing: _fade.tween_property(_music, "volume_db", -50.0, .5)
	_fade.tween_callback(func():
		if not is_inside_tree(): return
		_music.stop()
		if track == "" or not ResourceLoader.exists(path): return
		var s: AudioStream = load(path)
		if s is AudioStreamOggVorbis: s.loop = true
		_music.stream = s
		_music.volume_db = db
		_music.play())

# Join the current eight-beat phrase with brushes and shaker. Never retune the song.
func hurry(on := true):
	if _drum_fade: _drum_fade.kill()
	if not on:
		if _drums.playing:
			_drum_fade = create_tween()
			_drum_fade.tween_property(_drums, "volume_db", -55.0, .45)
			_drum_fade.tween_callback(_drums.stop)
		return
	if not _music.playing or not _tempos.has(_track): return
	var path := MUSIC % "last_lap"
	if not ResourceLoader.exists(path): return
	var beat: AudioStreamOggVorbis = load(path)
	beat.loop = true
	_drums.stream = beat
	_drums.pitch_scale = _tempos[_track] / 120.0
	_drums.volume_db = -40.0
	_drums.play(fposmod(_music.get_playback_position() * _drums.pitch_scale, beat.get_length()))
	_drum_fade = create_tween()
	_drum_fade.tween_property(_drums, "volume_db", -6.0, .8)
