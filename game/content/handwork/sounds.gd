extends RefCounted
# The sounds of work done by hand, made by tools/audio/build_handwork_sounds.py. Where something happens in the world it is
# heard from there; each player frees itself when it is done.
const DIR := "res://content/handwork/sounds/"
const LOUD := {"snip": -7.0, "take": -9.0, "click": -3.5, "pump": -9.0, "wipe": -11.0, "ready": -11.0, "match": -9.0, "not_mine": -8.0,
	"evening": -13.0, "pot": -7.0, "plant": -6.0, "splash": -9.0, "flutter": -12.0, "roll": -9.0, "press": -5.0, "peel": -8.0}

static func has(sound: String) -> bool:
	return LOUD.has(sound)

static func play(owner: Node, sound: String, at = null, db := 0.0, pitch := 1.0) -> Node:
	if owner == null or not owner.is_inside_tree() or not LOUD.has(sound): return null
	var player: Node = AudioStreamPlayer3D.new() if at is Vector3 else AudioStreamPlayer.new()
	player.stream = load(DIR + sound + ".ogg")
	player.volume_db = float(LOUD[sound]) + db
	player.pitch_scale = pitch
	if AudioServer.get_bus_index("SFX") >= 0: player.bus = &"SFX"
	if at is Vector3:
		player.unit_size = 9.0
		player.max_distance = 60.0
		player.max_db = player.volume_db
	owner.add_child(player)
	if at is Vector3: player.global_position = at
	player.finished.connect(player.queue_free)
	player.play()
	return player
