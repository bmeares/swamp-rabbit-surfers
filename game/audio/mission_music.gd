extends Node
# Asset-level -18 LUFS normalization replaces the old Gymnopedie compensation.
const TRACK_TRIM_DB := {"gymnopedie": 0.0}
# Story mission -> looping score, first active match wins. Ben Lord's two recordings alternate along the
# story chain so consecutive chapters change mood: Liebestraume (b93 looped recording) and Gymnopedie.
const MISSION_TRACKS := {
	"q_mike_pizza": "pizza_pedal",
	"q_community_ride": "liebestraume",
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
func _ready():
	player.bus = "Music"
	player.volume_db = -80
	add_child(player)
func _process(dt):
	clock -= dt
	if clock <= 0:
		clock = .5
		var wanted := ""
		if main.me() and main.menus.title_ui == null and main.lifestyle.concert_return.is_empty():
			var q: Dictionary = main.save.get("quests",{})
			for id in MISSION_TRACKS:
				if q.has(id):
					wanted = MISSION_TRACKS[id]
					break
		if wanted != selected:
			selected = wanted
			player.stop()
			if wanted != "":
				player.stream = load("res://assets/v3/audio/missions/"+wanted+".ogg")
				player.stream.loop = true
				player.play()
	var talking: bool = main.content and main.content.talk.visible
	var au := get_node_or_null("/root/Audio")
	var yield_to_story: bool = au != null and au.music != null and (not au.music._stack.is_empty() or au.music._ext)  # b37: one music source at a time
	var target_db: float = (-19.0 if talking else -9.0) + float(TRACK_TRIM_DB.get(selected, 0.0))
	player.volume_db = move_toward(player.volume_db,-80 if yield_to_story else target_db,dt*(30 if yield_to_story else 20))
	player.stream_paused = get_tree().paused
