extends Node
## The sound of a conversation: the soft blip of the story scenes (ui/cutscene_player.gd _make_voice), pitched for each person
## and once for every second letter, and a warm chime when a heart fills. Both are made here, there is no recorded voice.
const COMFORT = preload("res://ui/comfort_prefs.gd")
const RATE := 22050
static var _blip_wav: AudioStreamWAV
static var _chime_wav: AudioStreamWAV
static var _pitches := {}
var _blips: Array[AudioStreamPlayer] = []
var _chime: AudioStreamPlayer
var _i := 0

func _ready():
	if _blip_wav == null:
		_blip_wav = _wav(0.07, func(t): return minf(1.0, t / 0.006) * exp(-t * 38.0) * (sin(TAU * 330.0 * t) * 0.6 + sin(TAU * 660.0 * t) * 0.25 + sin(TAU * 990.0 * t) * 0.12))
		_chime_wav = _wav(1.5, func(t): return _bell(t, 587.33) + _bell(t - 0.13, 739.99) + _bell(t - 0.26, 880.0))   # D, F sharp, A: one after the other
	for k in 3: _blips.append(_player(_blip_wav, -13.0))
	_chime = _player(_chime_wav, -11.0)

static func _bell(t: float, hz: float) -> float:
	if t < 0.0: return 0.0
	return minf(1.0, t / 0.012) * (exp(-t * 4.2) * sin(TAU * hz * t) + exp(-t * 7.5) * 0.28 * sin(TAU * hz * 2.0 * t) + exp(-t * 13.0) * 0.1 * sin(TAU * hz * 3.01 * t)) * 0.36

static func _wav(seconds: float, at: Callable) -> AudioStreamWAV:
	var data := PackedByteArray()
	var n := int(RATE * seconds)
	data.resize(n * 2)
	for k in n: data.encode_s16(k * 2, int(clampf(at.call(float(k) / RATE), -1.0, 1.0) * 22000.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = RATE
	wav.data = data
	return wav

func _player(wav: AudioStreamWAV, db: float) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.stream = wav
	p.bus = "UI" if AudioServer.get_bus_index("UI") >= 0 else "Master"
	p.volume_db = db
	add_child(p)
	return p

# One person, one pitch: children high, old men low, and a little of their own in between.
static func pitch(npc: Dictionary) -> float:
	var id := str(npc.get("id", ""))
	if not _pitches.has(id):
		var own := float(absi(hash(id)) % 100) / 100.0
		var base := {"male": 0.84, "female": 1.12}.get(str(npc.get("sex", "")), 0.98) as float
		match str(npc.get("age_band", "")):
			"child": base = 1.48
			"teen": base += 0.12
			"senior": base -= 0.09
		_pitches[id] = base + own * 0.2
	return _pitches[id]

func blip(at: float):
	if not COMFORT.on("talk_voice"): return
	var p := _blips[_i % _blips.size()]
	_i += 1
	p.pitch_scale = at * randf_range(0.9, 1.13)
	p.play()

func chime(at := 1.0):
	_chime.pitch_scale = at
	_chime.play()
