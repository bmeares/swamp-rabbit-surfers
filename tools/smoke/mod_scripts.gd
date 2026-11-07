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

	var party = load("res://party/competition.gd")
	var safe: Dictionary = party.normalized_config({"build":"unfair", "vehicle":"plane", "duration":9999})
	s.check(safe.build == "balanced" and safe.vehicle == "bike" and safe.duration == 120.0 and party.LOADOUTS.nimble.hops == 3, "Competitive loadouts constrain vehicles, duration and hop budget")
	s.check(party.CIRCUIT.size() == 6 and ["trail_sprint","soccer","baseball","platform_climb","manhunt","greenville_race"].all(func(kind): return party.CIRCUIT.has(kind)) and ["market_relay","race","crown_chase","hot_potato","delivery_disaster","cart_race","bumper","jetpack_race","rabbit_rally","shootout","ctf","jetpack_battle","bulldog","cornhole","balloon_pop"].all(func(kind): return not party.CIRCUIT.has(kind)), "Party catalog includes city racing, trampoline tags and Greenville events")
	s.check(["res://party/greenville_cup.gd","res://party/scenery_lease.gd","res://party/baseball_swing.gd","res://party/bat_chaos.gd","res://party/arena_kit.gd","res://party/physics_toybox.gd","res://party/physics_prop.gd"].all(func(path): return path in files), "Greenville scoring, sports and physical basket helpers compile")
	var cup=load("res://party/greenville_cup.gd")
	s.check(cup.result([3,3]).points==[1,1] and cup.result([4,2]).points==[3,0] and cup.result([1,5]).points==[0,3], "Greenville event ties and wins award consistent team Cup points")
	var cup_rules: Dictionary=party.normalized_config({"format":"cup","circuit_rounds":99,"twist":"extra_hop","items":true,"course_vote":true})
	s.check(cup_rules.circuit_rounds==3 and cup_rules.playlist.size()==3 and cup_rules.duration==120.0 and cup_rules.twist=="standard" and not cup_rules.items and not cup_rules.course_vote, "Party Games uses three team events with authored clocks")
	var practice_rules: Dictionary=party.normalized_config({"format":"practice","playlist":[{"kind":"baseball","course":"falls"},{"kind":"soccer","course":"unity"}]})
	s.check(practice_rules.circuit_rounds==0 and practice_rules.playlist.is_empty(), "Practice stays independent of Cup progression and removed custom playlists")
	var playlist=load("res://party/playlist.gd")
	s.check(playlist.party_games(0).map(func(stage):return stage.kind)==["trail_sprint","platform_climb","baseball"] and playlist.party_games(1).map(func(stage):return stage.kind)==["trail_sprint","soccer","baseball"], "Party Games rotates bounce and soccer between three-event sets")
	var race_rules: Dictionary=party.normalized_config({"format":"racing"})
	var racing=load("res://party/greenville_racing.gd")
	var vehicles=load("res://party/vehicle_rules.gd")
	s.check(race_rules.circuit_rounds==3 and race_rules.items and race_rules.arena_camera=="split" and race_rules.playlist.map(func(row):return row.course)==["unity","downtown","falls"] and racing.series_awards(["a","b"],{"a":{"finish":10},"b":{"finish":10}})=={"a":12,"b":12}, "Greenville Cup has three individual two-lap races and fair tied points")
	s.check(vehicles.RACE_CHOICES.size()==9 and vehicles.race_profile("bmx").hops==3 and vehicles.race_profile("ebike").speed>vehicles.race_profile("bmx").speed, "Racing vehicles trade speed, handling and air hops")
	var atmosphere=load("res://party/round_atmosphere.gd")
	s.check(atmosphere.look_for(1,"soccer").season!=atmosphere.look_for(2,"soccer").season and atmosphere.look_for(5,"manhunt").hour==21.0, "Match atmosphere cycles automatically and Manhunt stays after dark")
	var photo=load("res://ui/photo_mode.gd")
	s.check(is_equal_approx(photo.fov_for(photo.MM_MIN),player_fov()), "Photo wide angle matches gameplay FOV")
	s.check(playlist.winner({"a":"unity","b":"falls","spectator":"falls"},{"a":{},"b":{}},"unity")=="unity", "Course ties preserve the scheduled race and exclude spectators")

	var player = load("res://player/player.gd")
	s.check(player.MODES.has("bmx") and player.MODES.has("longboard") and player.drive_acceleration("longboard",5.0,0.0,10.0,0.0) < 1.0, "BMX and longboard available with low-friction board coasting")
	var catalog: Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://data/lifestyle.json"))
	s.check(catalog.store.any(func(item): return item.id=="bmx" and item.kind=="vehicle") and catalog.store.any(func(item): return item.id=="longboard" and item.kind=="vehicle"), "Both new rides remain purchasable in Story")

func player_fov() -> float:
	return load("res://player/player.gd").CAM_FOV
