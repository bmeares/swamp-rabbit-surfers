# Focused #143 deferred visual tile proof. Does not build the city.
extends SceneTree

func _initialize() -> void:
	var world: Node3D = load("res://world/world_builder.gd").new()
	world.set_detail_bubble(Vector2.ZERO, 150.0)
	var position := Vector3(1000, 0, 1000)
	var box := BoxShape3D.new()
	box.size = Vector3.ONE
	world._collide(box, Transform3D(Basis(), position))
	var colliders_before: int = world._cols.size()
	world._multimesh("props_bubble_control", "res://assets/v2/props/bcycle_bike.glb",
		[Transform3D(Basis(), position)], "props", [0.0, 250.0, 0.0])
	var k: Vector2i = world._mms.keys()[0]
	var far_calls: Array = world._mms_emit(k)
	world._built[k] = true
	world._tile(k)
	world.set_detail_bubble(Vector2(1000,1000), 150.0)
	world._detail_mm_update(true)
	var on_count: int = world.tiles[k].get_child_count()
	var grouped: bool = on_count == 1 and world.tiles[k].get_child(0).is_in_group("detail_bubble_visual")
	world.set_detail_bubble(Vector2.ZERO, 150.0)
	world._detail_mm_update(true)
	var off_count: int = world.tiles[k].get_child_count()
	var valid: bool = far_calls.is_empty() and grouped and off_count == 0 and world._cols.size() == colliders_before
	var report := {"pass":valid,"deferred_far":far_calls.is_empty(),"visuals_near":on_count,
		"visuals_far_again":off_count,"collider_tiles_before":colliders_before,
		"collider_tiles_after":world._cols.size(),"builder_sha256":FileAccess.get_sha256("res://world/world_builder.gd")}
	print("DETAIL_MULTIMESH %s %s" % ["PASS" if valid else "FAIL",JSON.stringify(report)])
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--report="):
			var f := FileAccess.open(arg.trim_prefix("--report="), FileAccess.WRITE)
			if f: f.store_string(JSON.stringify(report,"\t"))
	world.free()
	quit(0 if valid else 1)
