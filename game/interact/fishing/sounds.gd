extends RefCounted
# The sounds of fishing, made by tools/audio/build_fishing_sounds.py. They are heard from where they happen; each player
# frees itself when it is done.
const DIR := "res://interact/fishing/sounds/"
const LOUD := {"cast": -11.0, "plop": -9.0, "nibble": -8.0, "bite": -4.0, "reel": -13.0, "splash": -8.0, "catch": -10.0, "new": -9.0, "great": -8.0}
static var _heard := {}

# Read from the disk once, before anybody casts.
static func prepare():
	for sound in LOUD: _heard[sound] = load(DIR + sound + ".ogg")

static func play(owner: Node, sound: String, at = null, pitch := 1.0):
	if owner == null or not owner.is_inside_tree(): return
	if _heard.is_empty(): prepare()
	var player: Node = AudioStreamPlayer3D.new() if at is Vector3 else AudioStreamPlayer.new()
	player.stream = _heard[sound]
	player.volume_db = LOUD[sound]
	player.pitch_scale = pitch
	if AudioServer.get_bus_index("SFX") >= 0: player.bus = &"SFX"
	if at is Vector3:
		player.unit_size = 11.0
		player.max_distance = 60.0
		player.max_db = player.volume_db
	owner.add_child(player)
	if at is Vector3: player.global_position = at
	player.finished.connect(player.queue_free)
	player.play()
