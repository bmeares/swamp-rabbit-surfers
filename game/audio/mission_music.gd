extends Node
# Ben Lord's recording is quieter than the ambient score after the mission mix gain.
# +6 dB brings it to about -29.8 LUFS before the user's Music/Master settings.
const TRACK_TRIM_DB := {"gymnopedie": 6.0}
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
			if q.has("q_mike_pizza"): wanted = "pizza_pedal"
			elif q.has("q_mary_parade"): wanted = "parade_roll"
			elif q.has("q_tima_daycare") or q.has("q_shannon_tour") or q.has("q_knox_district"): wanted = "gymnopedie"  # b48: Ben Lord's Gymnopedie loop for the gentle neighborhood missions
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
