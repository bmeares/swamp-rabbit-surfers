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
	# Async activation retains the coarse scene until all fine buildings are
	# ready; one maintenance call must not activate the whole tile.
	world.dt_tiles[k].b = [b,b]
	var staged: Node3D = world._dt_detail(k, near_node, false)
	valid = valid and not staged.visible and world._dt_fill_q.size() == 1
	world._dt_fill(1.0)
	valid = valid and world._dt_fill_q.size() == 1 and world._dt_fill_q[0][2] == 1 and not staged.visible
	for mesh in near_node.find_children("*", "MeshInstance3D", true, false):
		if mesh.name.ends_with("_lod1"): valid = valid and mesh.visibility_range_begin == 0.0
	for i in 4: world._dt_fill(1.0)
	valid = valid and world._dt_fill_q.is_empty() and staged.visible
	valid = valid and near_node.find_children("*", "CollisionObject3D", true, false).size() == colliders_before
	staged.free()
	var cancelled: Node3D = world._dt_detail(k, near_node, false)
	world._dt_cancel_fill(cancelled); cancelled.free()
	valid = valid and world._dt_fill_q.is_empty()
	print("DETAIL_STAGING ", "PASS" if valid else "FAIL")
	near_node.free()
	world.free()
	quit(0 if valid else 1)
