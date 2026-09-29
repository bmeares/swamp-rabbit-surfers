# Every statue / bronze / sculpture landmark must stand off the carriageway (Bennett 2026-09-29: "statues must not be in the middle of the road").
# Run: gd --headless --path game -s res://../tools/check_statues_offroad.gd
extends SceneTree

const STATUE_HALF := 0.9  # m: footprint half-extent of the plinth (the glbs are ~1.5 m across)

func _initialize():
	var world: Node3D = load("res://world/world_builder.gd").new()
	root.add_child(world)
	await process_frame
	var lms: Array = JSON.parse_string(FileAccess.get_file_as_string("res://data/landmarks.json"))
	var bad := 0
	for lm in lms:
		if not (lm.get("statue", false)):
			continue
		var p := Vector2(lm.x, lm.z)
		var worst := INF
		var near := ""
		for sg in world._sg(world._cell(p)):
			# distance from the plinth's edge to the carriageway edge (clearance = road half width)
			var d: float = p.distance_to(Geometry2D.get_closest_point_to_segment(p, sg[0], sg[1])) - sg[2] - STATUE_HALF * 1.42
			if d < worst:
				worst = d
				near = "seg %s-%s hw=%.1f trail=%s" % [sg[0], sg[1], sg[2], sg[3]]
		var ok := worst >= 0.0
		if not ok:
			bad += 1
		print("STATUE %s (%.1f, %.1f) edge_gap=%.2f m %s %s" % [lm.id, p.x, p.y, worst, "OK" if ok else "ON_ROAD", near])
	print("STATUES_OFFROAD ", "PASS" if bad == 0 else "FAIL (%d)" % bad)
	quit(0 if bad == 0 else 1)
