extends SceneTree
# Bake the existing hero-massing cleanup into scenes instead of rewriting mesh
# arrays and uploading replacement surfaces when a rider enters downtown.
# godot --headless --path game -s ../tools/bake_prepared_city.gd -- --write
# --check validates source hashes and outputs without writing anything.
const DIR := "res://assets/v3/prepared_city"
const MANIFEST := "res://data/prepared_city.json"
const ARENA = preload("res://world/wellness_arena.gd")
const INPUTS := ["res://world/wellness_arena.gd", "res://world/civic_mesh.gd", "res://assets/v2/downtown/downtown_catalog.json",
	"res://assets/v2/downtown/dt_p0875_m0804_lod1.glb",
	"res://data/hero_massing_cull.json", "res://data/v3_hero_facades.json", "res://world/world_builder.gd"]
func _initialize(): call_deferred("run")
func run():
	var args:=OS.get_cmdline_user_args()
	if "--check" in args:
		var data=JSON.parse_string(FileAccess.get_file_as_string(MANIFEST)) if FileAccess.file_exists(MANIFEST) else null
		if not data is Dictionary or data.get("version") != 1: fail("Missing prepared city manifest; run bake_prepared_city.gd -- --write"); return
		if not data.inputs.has("res://world/wellness_arena.gd"): fail("Missing arena bake; regenerate the prepared city"); return
		for path in data.inputs:
			if FileAccess.get_md5(path) != data.inputs[path]: fail("Prepared city input changed: "+path); return
		for path in data.scenes:
			var record: Dictionary=data.scenes[path]
			if FileAccess.get_md5(path) != record.source_md5 or FileAccess.get_md5(record.path) != record.output_md5:
				fail("Prepared city scene is stale: "+path); return
		print("PREPARED_CITY_CHECK PASS scenes=",data.scenes.size()); quit(); return
	if "--write" not in args and OS.get_environment("SRS_ALLOW_DATA_WRITE") != "1":
		fail("Generator requires --write; see docs/TESTING.md"); return
	var world: Node=load("res://world/world_builder.gd").new()
	world._dt_load()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DIR))
	var data:={"version":1,"inputs":{},"scenes":{}}
	for path in INPUTS + load(ARENA.TERRAIN).startup_sources(): data.inputs[path]=FileAccess.get_md5(path)
	for b in world.dt_list:
		var arena: bool = b.slug == ARENA.SLUG
		if not arena and (b.slug == "dt_p0051_m0087" or not world.dt_hero_skins.has(b.slug) or not world.dt_hero_skins[b.slug].any(func(h): return h.style != "curtain")): continue
		for path: String in ([b.path] if arena else [b.path,b.lod1]):
			var host: Node3D=load(path).instantiate()
			if arena: ARENA.prepare(b,host)
			else: world._dt_hero_inset(b,host)
			var prepared:=PackedScene.new()
			var error:=prepared.pack(host)
			var target:=DIR.path_join(path.get_file().get_basename()+".scn")
			if error == OK: error=ResourceSaver.save(prepared,target,ResourceSaver.FLAG_COMPRESS)
			host.free()
			if error != OK: world.free(); fail("Could not save "+target); return
			data.scenes[path]={"path":target,"source_md5":FileAccess.get_md5(path),"output_md5":FileAccess.get_md5(target)}
			if arena: data.scenes[path].native_only = true
	FileAccess.open(MANIFEST,FileAccess.WRITE).store_string(JSON.stringify(data,"\t")+"\n")
	print("PREPARED_CITY_BAKE PASS scenes=",data.scenes.size())
	world.free(); quit()
func fail(message: String):
	push_error(message); quit(1)
