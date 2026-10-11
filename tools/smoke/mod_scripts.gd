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
