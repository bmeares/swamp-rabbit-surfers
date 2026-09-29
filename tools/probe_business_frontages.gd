# Read-only P6 inventory of the storefront sign positions actually placed by the world builder.
# Run from game/ with -- --report=/absolute/path.json on frozen source/assets.
extends SceneTree

func _initialize() -> void:
	var world: Node3D = load("res://world/world_builder.gd").new()
	root.add_child(world)
	world._bc_late_step(1e9)
	await process_frame
	var rows := []
	for id in world.kit.keys():
		if not world.sf_catalog.has(id):
			continue
		var module: Dictionary = world.sf_catalog[id]
		var marker: Array = module.get("markers_godot_m", {}).get("sign", [0.0, 2.9, -float(module.footprint_m[1])*0.5])
		var sign_local := Vector3(float(marker[0]),float(marker[1]),float(marker[2]))
		var transforms: Array = world.kit[id]
		for index in transforms.size():
			var xf: Transform3D = transforms[index]
			var sign_world := xf*sign_local
			var origin := xf.origin
			var key := "%s|%d|%d" % [id,roundi(origin.x*100.0),roundi(origin.z*100.0)]
			rows.append({"key":key,"module":id,"index":index,"origin_xz":[origin.x,origin.z],
				"sign_xz":[sign_world.x,sign_world.z],"sign_y":sign_world.y,
				"front_xz":[-xf.basis.z.x,-xf.basis.z.z]})
	rows.sort_custom(func(a,b): return a.key < b.key)
	var result := {"schema_version":1,"frontages":rows,"frontage_count":rows.size(),
		"builder_sha256":FileAccess.get_sha256("res://world/world_builder.gd"),
		"catalog_sha256":FileAccess.get_sha256("res://assets/v2/buildings/storefront_catalog.json"),
		"search_sha256":FileAccess.get_sha256("res://data/search_index.json")}
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--report="):
			var file := FileAccess.open(arg.trim_prefix("--report="),FileAccess.WRITE)
			if file: file.store_string(JSON.stringify(result,"\t"))
	print("BUSINESS_FRONTAGES count=%d builder=%s" % [rows.size(),result.builder_sha256])
	quit(0)
