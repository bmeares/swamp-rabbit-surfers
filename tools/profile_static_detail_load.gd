extends SceneTree
func _initialize(): call_deferred("run")
func run():
	var args:=OS.get_cmdline_user_args()
	var path: String="res://data/static_detail_cache.json"
	for arg: String in args:
		if arg.begins_with("--manifest="): path=arg.trim_prefix("--manifest=")
	var data=JSON.parse_string(FileAccess.get_file_as_string(path))
	if not data is Dictionary: push_error("Missing authored recipes");quit(1);return
	var cache: Script=load("res://world/static_detail_cache.gd")
	var world_script: Script=load("res://world/world_builder.gd")
	for q: String in data.qualities:
		var recipe: Dictionary=data.qualities[q]
		var observer: RefCounted=cache.new();observer.manifest_path=path
		var begin:=Time.get_ticks_usec();observer.begin(q,float(recipe.density),true,"",recipe.get("profile",{}));observer.finish_read()
		var signature_ms: float=(Time.get_ticks_usec()-begin)/1000.0
		if not observer.io.has("scenes"): push_error("Authored signature failed: "+str(observer.io));quit(1);return
		var world: Node=world_script.new();world.async_boot=true;world.set_process(false);root.add_child(world)
		world.world_json=JSON.parse_string(FileAccess.get_file_as_string("res://data/world.json"))
		load("res://world/deck_clean.gd").clean(world.world_json)
		var timings: Dictionary={};var material_bind_ms:=0.0
		for key: String in recipe.scenes:
			begin=Time.get_ticks_usec();var group: Dictionary=observer.fetch(key,world)
			timings[key]=(Time.get_ticks_usec()-begin)/1000.0
			if key=="falls_district":
				begin=Time.get_ticks_usec();cache.bind_falls(world,group.nodes,group.state);material_bind_ms=(Time.get_ticks_usec()-begin)/1000.0
		print("STATIC_DETAIL_LOAD_PROFILE ",JSON.stringify({"quality":q,"signature_ms":signature_ms,"load_ms":timings,"binding_ms":material_bind_ms,"bench_count":world._bench_segs.size(),"stats":observer.stats}))
		world.free();await process_frame
	quit()
