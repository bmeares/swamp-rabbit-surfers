# Verify the transformed Falls height sampler on its entire closed footprint.
extends SceneTree

func _initialize() -> void:
	var output := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="): output = arg.trim_prefix("--out=")
	if output.is_empty():
		push_error("FALLS_Y_CLOSED_RECT requires --out=PATH")
		quit(2)
		return
	var world: Node3D = load("res://world/world_builder.gd").new()
	root.add_child(world)
	await process_frame
	var misses := []
	var by_area := {}
	var samples := 0
	# The integer interior and half-metre edge positions cover every edge
	# cell and the four exact transformed corners without probing outside.
	for xi in range(-62, 63):
		for zi in range(-40, 41):
			var local := Vector2(float(xi), float(zi))
			var p3: Vector3 = world.falls * Vector3(local.x, 0.0, local.y)
			var y: float = world.falls_y(Vector2(p3.x, p3.z))
			samples += 1
			if not is_finite(y):
				var area := "interior"
				if absf(local.x) == 62.0 and absf(local.y) == 40.0:
					area = "corner"
				elif absf(local.x) == 62.0:
					area = "east_west_edge"
				elif absf(local.y) == 40.0:
					area = "north_south_edge"
				by_area[area] = int(by_area.get(area, 0)) + 1
				misses.append({"local_xz": [local.x, local.y], "world_xz": [p3.x, p3.z], "area": area})
	for side in [-1.0, 1.0]:
		for step in range(-124, 125):
			var along := float(step) * 0.5
			if absf(along) > 62.0: continue
			var local := Vector2(along, side * 40.0)
			var p3: Vector3 = world.falls * Vector3(local.x, 0.0, local.y)
			var y: float = world.falls_y(Vector2(p3.x, p3.z))
			samples += 1
			if not is_finite(y):
				by_area["north_south_half_m"] = int(by_area.get("north_south_half_m", 0)) + 1
				misses.append({"local_xz": [local.x, local.y], "world_xz": [p3.x, p3.z], "area": "north_south_half_m"})
		for step in range(-80, 81):
			var along := float(step) * 0.5
			var local := Vector2(side * 62.0, along)
			var p3: Vector3 = world.falls * Vector3(local.x, 0.0, local.y)
			var y: float = world.falls_y(Vector2(p3.x, p3.z))
			samples += 1
			if not is_finite(y):
				by_area["east_west_half_m"] = int(by_area.get("east_west_half_m", 0)) + 1
				misses.append({"local_xz": [local.x, local.y], "world_xz": [p3.x, p3.z], "area": "east_west_half_m"})
	var report := {"schema": 1, "samples": samples, "nonfinite": misses.size(),
		"nonfinite_by_area": by_area, "misses": misses}
	var file := FileAccess.open(output, FileAccess.WRITE)
	file.store_string(JSON.stringify(report) + "\n")
	file.close()
	print("FALLS_Y_CLOSED_RECT samples=%d nonfinite=%d areas=%s report=%s" % [samples, misses.size(), by_area, output])
	quit(int(not misses.is_empty()))
