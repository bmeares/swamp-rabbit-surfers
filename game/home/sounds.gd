extends RefCounted
# The small sounds of her cottage, made by tools/audio/build_home_sounds.py. Each player frees itself when it is done.
const FILES := {
	"cushion": preload("res://home/sounds/cushion.ogg"), "chair": preload("res://home/sounds/chair.ogg"),
	"quilt": preload("res://home/sounds/quilt.ogg"), "switch": preload("res://home/sounds/switch.ogg"),
	"purr": preload("res://home/sounds/purr.ogg"), "seeds": preload("res://home/sounds/seeds.ogg"),
	"pour": preload("res://home/sounds/pour.ogg"), "snip": preload("res://home/sounds/snip.ogg"), "vase": preload("res://home/sounds/vase.ogg"),
}
# Seven notes that go together in any order, so nothing she plays is wrong.
const PIANO := [preload("res://home/sounds/piano_0.ogg"), preload("res://home/sounds/piano_1.ogg"), preload("res://home/sounds/piano_2.ogg"),
	preload("res://home/sounds/piano_3.ogg"), preload("res://home/sounds/piano_4.ogg"), preload("res://home/sounds/piano_5.ogg"), preload("res://home/sounds/piano_6.ogg")]

static func play(owner: Node, sound: String, db := 0.0, pitch := 1.0) -> AudioStreamPlayer:
	return start(owner, FILES[sound], db, pitch)

static func note(owner: Node, index: int, db := -5.0) -> AudioStreamPlayer:
	return start(owner, PIANO[clampi(index, 0, PIANO.size() - 1)], db)

static func start(owner: Node, stream: AudioStream, db := 0.0, pitch := 1.0) -> AudioStreamPlayer:
	if owner == null or not owner.is_inside_tree(): return null
	var player := AudioStreamPlayer.new()
	player.stream = stream
	player.volume_db = db
	player.pitch_scale = pitch
	if AudioServer.get_bus_index("SFX") >= 0: player.bus = &"SFX"
	owner.add_child(player)
	player.finished.connect(player.queue_free)
	player.play()
	return player
