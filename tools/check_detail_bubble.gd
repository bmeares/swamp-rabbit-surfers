# Focused #143 collider/visual split on a real downtown model; no city build.
extends SceneTree

func _initialize() -> void:
	var catalog: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/v2/downtown/downtown_catalog.json"))
	var b: Dictionary = {}
	for candidate in catalog.buildings:
		if candidate.kind == "building" and candidate.under_landmark == null and candidate.slug != "dt_m0006_p0106":
			b = candidate
			break
	if b.is_empty(): quit(2); return
	var world: Node3D = load("res://world/world_builder.gd").new()
	world.set_detail_bubble(Vector2.ZERO, 0.0)
	var k := Vector2i(int(b.tile[0]), int(b.tile[1]))
	world.dt_tiles[k] = {"far":"","b":[b]}
	var near_node := Node3D.new()
	root.add_child(near_node)
	world._dt_add(k, near_node, 0)
	var colliders_before := near_node.find_children("*", "CollisionObject3D", true, false).size()
	var meshes_before := near_node.find_children("*", "MeshInstance3D", true, false).size()
	var detail: Node3D = world._dt_detail(k, near_node)
	var colliders_after := near_node.find_children("*", "CollisionObject3D", true, false).size()
	var meshes_after := near_node.find_children("*", "MeshInstance3D", true, false).size()
	var valid := colliders_before > 0 and colliders_after == colliders_before and meshes_after > meshes_before
	var report := {"pass":valid,"slug":b.slug,"colliders_before":colliders_before,
		"colliders_after":colliders_after,"lod1_meshes":meshes_before,"with_detail_meshes":meshes_after,
		"builder_sha256":FileAccess.get_sha256("res://world/world_builder.gd")}
	print("DETAIL_BUBBLE %s %s" % ["PASS" if valid else "FAIL",JSON.stringify(report)])
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--report="):
			var file := FileAccess.open(arg.trim_prefix("--report="), FileAccess.WRITE)
			if file: file.store_string(JSON.stringify(report,"\t"))
	detail.free()
	near_node.free()
	world.free()
	quit(0 if valid else 1)
