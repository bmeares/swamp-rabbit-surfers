# Focused bank heights around the Ellis stair switchback.
extends SceneTree

func _initialize() -> void:
	var output := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			output = arg.trim_prefix("--out=")
	var world: Node3D = load("res://world/world_builder.gd").new()
	root.add_child(world)
	await process_frame
	var rows := []
	for z in [75.5,76.0,76.5,82.5,83.0,83.5,84.0,84.5,85.0,85.5,86.0]:
		for x in [-27.0,-26.5,-26.0,-25.5,-25.0,-24.5,-24.0,-23.5,-23.0,-22.5,-22.0,-21.5,-21.0]:
			if z < 80.0 and (x < -25.0 or x > -22.5):
				continue
			var p := Vector2(x,z)
			rows.append({"xz":[x,z],"ground_y":world.ground_y(p),"falls_y":world.falls_y(p)})
	var f := FileAccess.open(output,FileAccess.WRITE)
	f.store_string(JSON.stringify({"rows":rows})+"\n")
	f.close()
	print("ELLIS_BEND_GRID points=%d" % rows.size())
	quit()
