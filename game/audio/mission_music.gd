extends Node
# Asset-level -18 LUFS normalization replaces the old Gymnopedie compensation.
const TRACK_TRIM_DB := {"gymnopedie": 0.0}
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
func _ready():
	player.bus = "Music"
	player.volume_db = -80
	add_child(player)
	player.finished.connect(func():
		if not _jukebox: return
		_recording = "liebestraume" if _recording == "gymnopedie" else "gymnopedie"
		selected = ""
		clock = 0.0)
	var audio := get_node_or_null("/root/Audio")
	if audio: audio.soundtrack_changed.connect(func():
		player.stop()
		selected = ""
		clock = 0.0)
func _process(dt):
	var au := get_node_or_null("/root/Audio")
	var artists: bool = au != null and au.soundtrack == au.ARTISTS
	clock -= dt
	if clock <= 0:
		clock = .5
		var wanted := ""
		var jukebox := false
		if main.me() and main.menus.title_ui == null and main.lifestyle.concert_return.is_empty():
			var q: Dictionary = main.save.get("quests",{})
			for id in MISSION_TRACKS:
				if q.has(id):
					wanted = MISSION_TRACKS[id]
					break
			if artists and wanted not in ["gymnopedie", "liebestraume"]:
				wanted = _recording
				jukebox = true
		if wanted != selected or jukebox != _jukebox:
			_jukebox = jukebox
			selected = wanted
			player.stop()
			if wanted != "":
				# The lobby uses the same recording, with a separate loop policy.
				player.stream = load("res://assets/v3/audio/missions/"+wanted+".ogg").duplicate()
				player.stream.loop = not jukebox
				player.play()
	var talking: bool = main.content and main.content.talk.visible
	var yield_to_story: bool = au != null and au.music != null and ((not artists and not au.music._stack.is_empty()) or au.music._external_active())  # b37: one music source at a time
	var target_db: float = (-19.0 if talking else -9.0) + float(TRACK_TRIM_DB.get(selected, 0.0))
	player.volume_db = move_toward(player.volume_db,-80 if yield_to_story else target_db,dt*(30 if yield_to_story else 20))
	player.stream_paused = get_tree().paused
