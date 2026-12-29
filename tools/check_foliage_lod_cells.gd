extends SceneTree

# Focused batching regression: close tree LODs use 64 m cells so their range checks do not follow
# one species' lopsided 128 m AABB; far cards retain the 128 m batching.
func _initialize():
	var world: Node3D = load("res://world/world_builder.gd").new()
	var transforms := [Transform3D(Basis(), Vector3(4, 0, 4)), Transform3D(Basis(), Vector3(70, 0, 4))]
	var tree_path := "res://assets/v2/foliage/willow_oak_mature.glb"
	world._multimesh("nature_probe", tree_path, transforms, "trees", [0.0, 30.0, 0.0])
	var near_spec: Array = world._specs[0]
	var near_cells: Array = world._mms.keys()
	var near_count := 0
	for tile_key in near_cells:
		for call: Callable in world._mms_emit(tile_key):
			call.call()
			near_count += 1
	var card_xf := [Transform3D(Basis(), Vector3(4, 0, 4)), Transform3D(Basis(), Vector3(70, 0, 4))]
	world._multimesh("nature_probe_card", tree_path, card_xf, "trees", [110.0, 380.0, 80.0])
	var card_spec: Array = world._specs[1]
	var card_count := 0
	for tile_key in world._mms.keys():
		var entries: Array = world._mms_unpack(tile_key)
		for i in range(0, entries.size(), 3):
			var spec: Array = world._specs[entries[i]]
			if spec[0] == "nature_probe_card":
				world._mm_build(spec, entries[i + 1], entries[i + 2])
				card_count += 1
	var method := RenderingServer.get_current_rendering_method()
	var card_node: MultiMeshInstance3D = world.find_child("nature_probe_card_0_0", true, false)
	var mode_ok := card_node != null and (card_node.visibility_range_fade_mode == GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF if method == "forward_plus" else card_node.visibility_range_fade_mode == GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED)
	var ok: bool = near_spec[9] == 64.0 and card_spec[9] == 128.0 and near_count == 2 and card_count == 1 and mode_ok
	print("foliage LOD batching: renderer=%s near-cell=%s mmis=%d card-cell=%s mmis=%d range-fade=%s %s" % [method, near_spec[9], near_count, card_spec[9], card_count, card_node.visibility_range_fade_mode if card_node else -1, "PASS" if ok else "FAIL"])
	world.free()
	quit(0 if ok else 1)
