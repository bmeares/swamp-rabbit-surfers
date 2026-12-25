extends RefCounted
# Every game script parses and compiles (addons and the abandoned web_demo excluded); the entry scenes load.

const SKIP_DIRS := ["res://addons", "res://.godot", "res://web_demo", "res://android", "res://build"]
func _walk(path: String, out: Array):
	for d in SKIP_DIRS: if path.begins_with(d): return
	var da := DirAccess.open(path)
	if da == null: return
	for f in da.get_files():
		if f.ends_with(".gd"): out.append(path.path_join(f))
	for sub in da.get_directories():
		if sub.begins_with("."): continue
		_walk(path.path_join(sub), out)

func run(s) -> void:
	var files: Array = []
	_walk("res://", files)
	if s.broke("script"): files.append("res://__smoke_missing_script__.gd")
	var bad: Array = []
	for p in files:
		var sc = load(p) if ResourceLoader.exists(p) else null
		if not (sc is Script) or not sc.can_instantiate():
			# an abstract base / static-only helper can't be instantiated by design; it must still have compiled
			if sc is GDScript and (FileAccess.get_file_as_string(p).contains("@abstract")): continue
			bad.append(p)
	s.check(files.size() > 120 and bad.is_empty(), "%d game scripts load and compile%s" % [files.size(), s.list(bad)])
	var scenes: Array = []
	for p in ["res://main.tscn", "res://compact_main.tscn", "res://launcher/main.tscn"]:
		if not ResourceLoader.exists(p): continue
		var ps = load(p)
		if not (ps is PackedScene) or not ps.can_instantiate(): scenes.append(p)
	s.check(scenes.is_empty(), "entry scenes load (main, compact_main, launcher)%s" % s.list(scenes))

	s.check(files.has("res://ui/party_door.gd") and load("res://games/show.tscn") is PackedScene and not files.any(func(p): return p.begins_with("res://party/")), "Party Mode is its own scene; nothing of the old one is left")
	var audio=load("res://audio/audio.gd")
	s.check(["party_blaster_pew","party_race_boost","party_race_launch","party_race_hit","party_race_guard","party_race_pickup","party_race_lap","party_race_draft","party_race_carve","party_race_landing","party_spring"].all(func(cue): return cue in audio.EVENTS and ResourceLoader.exists("res://assets/v2/audio/"+cue+".ogg")) and audio.event_priority("party_soccer_goal")>audio.event_priority("party_blaster_pew"), "Physical actions have distinct bounded cues; important outcomes take priority")
	var photo=load("res://ui/photo_mode.gd")
	s.check(is_equal_approx(photo.fov_for(photo.MM_MIN),player_fov()), "Photo wide angle matches gameplay FOV")

	var player = load("res://player/player.gd")
	s.check(player.MODES.has("bmx") and player.MODES.has("longboard") and player.drive_acceleration("longboard",5.0,0.0,10.0,0.0) < 1.0, "BMX and longboard available with low-friction board coasting")
	var catalog: Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://data/lifestyle.json"))
	s.check(catalog.store.any(func(item): return item.id=="bmx" and item.kind=="vehicle") and catalog.store.any(func(item): return item.id=="longboard" and item.kind=="vehicle"), "Both new rides remain purchasable in Story")

func player_fov() -> float:
	return load("res://player/player.gd").CAM_FOV
