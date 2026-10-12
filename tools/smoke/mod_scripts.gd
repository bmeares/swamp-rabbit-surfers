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
	s.check(safe.build == "balanced" and safe.vehicle == "bike" and safe.duration == 300.0 and party.LOADOUTS.nimble.hops == 3, "Competitive loadouts constrain vehicles, duration and hop budget")
	s.check(party.CIRCUIT.size() == 13 and party.CIRCUIT.has("ctf") and party.CIRCUIT.has("soccer") and party.CIRCUIT.has("jetpack_race") and party.CIRCUIT.has("jetpack_battle") and party.CIRCUIT.has("manhunt") and party.CIRCUIT.has("crown_chase") and party.CIRCUIT.has("bulldog") and party.CIRCUIT.has("cornhole") and party.CIRCUIT.has("balloon_pop") and party.CIRCUIT.has("platform_climb"), "Party includes team, playground, flight and fairground games")
	var round_fixture = party.new()
	round_fixture.state={"kind":"race","roster":{"a":{"ring":0,"finish":-1.0},"b":{"ring":0,"finish":-1.0}},"ranking":["a","b"]}
	s.check(not round_fixture._ahead("a","b") and not round_fixture._ahead("b","a") and round_fixture._place(1)==1, "Unfinished party racers share first place without arbitrary tie rewards")
	round_fixture.free()
	var cup_rules: Dictionary=party.normalized_config({"circuit_rounds":6,"twist":"extra_hop","vehicle":"longboard"})
	s.check(cup_rules.circuit_rounds==6 and cup_rules.twist=="extra_hop" and cup_rules.vehicle=="longboard", "Six-round cup and new ride rules remain available through normalized Party settings")
	var playlist_rules: Dictionary=party.normalized_config({"playlist":[{"kind":"shootout","course":"falls"},{"kind":"race","course":"unity"}],"course_vote":false})
	s.check(playlist_rules.circuit_rounds==2 and playlist_rules.playlist[1].course=="unity" and not playlist_rules.course_vote and party.RESULTS_SECONDS==4.0, "Custom Cups preserve authored order and fast results timing")
	var playlist=load("res://party/playlist.gd")
	s.check(playlist.winner({"a":"unity","b":"falls","spectator":"falls"},{"a":{},"b":{}},"unity")=="unity", "Course ties preserve the scheduled race and exclude spectators")

	var player = load("res://player/player.gd")
	s.check(player.MODES.has("bmx") and player.MODES.has("longboard") and player.drive_acceleration("longboard",5.0,0.0,10.0,0.0) < 1.0, "BMX and longboard available with low-friction board coasting")
	var catalog: Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://data/lifestyle.json"))
	s.check(catalog.store.any(func(item): return item.id=="bmx" and item.kind=="vehicle") and catalog.store.any(func(item): return item.id=="longboard" and item.kind=="vehicle"), "Both new rides remain purchasable in Story")
