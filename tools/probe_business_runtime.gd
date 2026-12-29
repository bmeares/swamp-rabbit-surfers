# Focused P6 check: every measured frontage receives exactly one sign and one awning.
# It uses the source-matched frontage inventory without building the city again.
extends SceneTree

func _initialize() -> void:
	var input := ""
	var output := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--frontages="): input = arg.trim_prefix("--frontages=")
		if arg.begins_with("--report="): output = arg.trim_prefix("--report=")
	if input.is_empty() or output.is_empty(): quit(2); return
	var inventory: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(input))
	var world: Node3D = load("res://world/world_builder.gd").new()
	world._sf_load()
	var by_module := {}
	for row in inventory.frontages:
		var id: String = row.module
		var xz: Array = row.origin_xz
		var back := -Vector3(row.front_xz[0], 0, row.front_xz[1])
		var basis := Basis(Vector3.UP.cross(back), Vector3.UP, back)
		by_module.get_or_add(id, []).append(Transform3D(basis, Vector3(float(xz[0]), 0, float(xz[1]))))
	for id in by_module:
		var ts: Array = by_module[id]
		world.sf_cells[id] = []
		for _i in ts.size(): world.sf_cells[id].append([0,24])
		world._sf_parts(id, "res://assets/v2/buildings/%s.glb" % id, ts)
	var kinds := {"blank":0,"business":0,"awning":0}
	var pages := {}
	var textures_ok := true
	for spec in world._specs:
		var n: String = spec[0]
		if n.begins_with("sfbusiness_"):
			kinds.business += spec[8].size()
			var page := int(n.split("_")[1])
			pages[page] = int(pages.get(page,0)) + spec[8].size()
			var mat: ShaderMaterial = spec[5]
			textures_ok = textures_ok and mat.get_shader_parameter("atlas") != null and mat.get_shader_parameter("emissive") != null
		elif n.begins_with("sfsign_"): kinds.blank += spec[8].size()
		elif n.begins_with("sfawning_"): kinds.awning += spec[8].size()
	var total: int = int(inventory.frontage_count)
	var valid: bool = not world.sf_business_stats.stale and kinds.business == world.sf_business_assignments.size() and kinds.business + kinds.blank == total and kinds.awning == total and textures_ok
	var report := {"pass":valid,"frontages":total,"counts":kinds,"pages":pages,"textures_ok":textures_ok,
		"stats":world.sf_business_stats,"builder_sha256":FileAccess.get_sha256("res://world/world_builder.gd"),
		"catalog_sha256":FileAccess.get_sha256("res://assets/v3/business_signs/business_signs.json")}
	var f := FileAccess.open(output, FileAccess.WRITE)
	if f: f.store_string(JSON.stringify(report,"\t"))
	print("BUSINESS_RUNTIME %s %s" % ["PASS" if valid else "FAIL", JSON.stringify(report)])
	world.free()
	quit(0 if valid else 1)
