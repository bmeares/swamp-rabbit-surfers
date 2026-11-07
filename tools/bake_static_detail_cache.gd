extends SceneTree
# Real authored-geometry bake. Run after prepared-city and launch-cache bakes:
# godot --headless --path game -s ../tools/bake_static_detail_cache.gd -- --write
# --check only verifies exact inputs and every cooked output without modifying.
class EnvironmentClock:
	extends Node
	signal changed
	var hour:=12.0
class Host:
	extends Node3D
	var env: Node
	var wj: Dictionary={}
func _initialize(): call_deferred("run")
func fail(message: String): push_error(message);quit(1)
func run():
	var args:=OS.get_cmdline_user_args()
	var cache: Script=load("res://world/static_detail_cache.gd")
	var manifest_path: String=cache.MANIFEST
	var directory: String=cache.DIRECTORY
	var qualities: Array=["Basic","Low","High","Ultra"]
	for arg: String in args:
		if arg.begins_with("--quality="): qualities=[arg.trim_prefix("--quality=")]
		if arg.begins_with("--directory="): directory=arg.trim_prefix("--directory=")
		if arg.begins_with("--manifest="): manifest_path=arg.trim_prefix("--manifest=")
	if "--check" in args:
		var existing=JSON.parse_string(FileAccess.get_file_as_string(manifest_path)) if FileAccess.file_exists(manifest_path) else null
		if not existing is Dictionary or existing.get("qualities",{}).is_empty(): fail("Missing static-detail recipes");return
		var checked_world: Script=load("res://world/world_builder.gd")
		for input: String in checked_world.CACHE_DATA+cache.INPUTS:
			if not existing.get("inputs",{}).has(input): fail("Missing cooked input provenance: "+input);return
		for requested: String in qualities:
			if not existing.qualities.has(requested): fail("Missing cooked quality: "+requested);return
		for q: String in existing.qualities:
			var out: Dictionary={};cache._validate(manifest_path,q,float(existing.qualities[q].density),out)
			if not out.has("scenes"): fail(str(out.get("reason","Invalid static detail")));return
			if not ["falls_district","bank_rails","plazas"].all(func(key): return out.scenes.has(key)):
				fail("Incomplete static-detail quality "+q);return
		print("STATIC_DETAIL_CHECK PASS qualities=",existing.qualities.size());quit();return
	if "--write" not in args and OS.get_environment("SRS_ALLOW_DATA_WRITE")!="1": fail("Generator requires --write; see docs/TESTING.md");return
	var world_script: Script=load("res://world/world_builder.gd")
	var inputs: Array=world_script.CACHE_DATA.duplicate()
	for input: String in cache.INPUTS:
		if not input in inputs: inputs.append(input)
	var data: Dictionary={"version":cache.VERSION,"inputs":{},"qualities":{}}
	for path: String in inputs:
		if not FileAccess.file_exists(path): fail("Missing static-detail input: "+path);return
		data.inputs[path]=FileAccess.get_md5(path)
	for q: String in qualities:
		if not q in ["Basic","Low","High","Ultra"]: fail("Unknown quality "+q);return
		var host:=Host.new();host.env=EnvironmentClock.new();host.add_child(host.env);root.add_child(host)
		var world: Node=world_script.new();world.name="World";world.async_boot=true;world.force_quality=q
		world.physics_interpolation_mode=Node.PHYSICS_INTERPOLATION_MODE_OFF
		world.world_json=JSON.parse_string(FileAccess.get_file_as_string("res://data/world.json"))
		load("res://world/deck_clean.gd").clean(world.world_json) # Match Main's shared parse before all grading/build calls.
		# Authored geometry is world-wide; include the complete core material
		# source while baking, regardless of the first Party venue.
		world.stream_focus=Vector2.ZERO;world.detail_cook_dir=directory;host.add_child(world)
		await world.build();world.set_process(false)
		var records: Dictionary=world._static_detail.records
		if not ["falls_district","bank_rails","plazas"].all(func(key): return records.has(key)):
			host.free();fail("Incomplete authored bake for "+q);return
		for path: String in data.inputs:
			if FileAccess.get_md5(path)!=data.inputs[path]: host.free();fail("Source changed during static-detail bake: "+path);return
		data.qualities[q]={"density":world.density,"profile":world._static_detail.profile.duplicate(true),"scenes":records.duplicate(true)}
		if "--verify" in args:
			var verifier: RefCounted=load("res://../tools/verify_static_detail.gd").new()
			if not await verifier.run(world,records): host.free();fail("Authored geometry parity failed for "+q);return
		print("STATIC_DETAIL_BAKE_QUALITY ",JSON.stringify({"quality":q,"records":records,"stages_ms":world.stats.ms}))
		host.free();await process_frame
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(manifest_path.get_base_dir()))
	FileAccess.open(manifest_path,FileAccess.WRITE).store_string(JSON.stringify(data,"\t")+"\n")
	print("STATIC_DETAIL_BAKE PASS qualities=",data.qualities.size());quit()
